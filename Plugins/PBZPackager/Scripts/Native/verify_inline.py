"""Validate, never patch, UE 5.7 inline D3D ShaderCodeResources.

Format sources: RHIResources.h FShaderResourceTable; RHIDefinitions.h
FRHIResourceTableEntry; ShaderCompilerCommon.cpp BuildResourceTableTokenStream;
D3D12Shaders.cpp RHICreateRayTracingShader; ShaderCore.h FShaderCodeReader.
The byte-pattern inventory is bounded to the 12-byte UE 5.7 ShaderCodeResource
header followed by its FSharedBuffer and FCompressedBuffer symbol record.
"""
from __future__ import annotations
import argparse
import collections
import ctypes
import hashlib
import json
import os
import re
import struct
import uuid
from pathlib import Path

HEADER = struct.pack('<Q', 12)
SYMBOL_MAGIC = bytes.fromhex('b7756362')
STAGES = ['Vertex', 'Mesh', 'Amplification', 'Pixel', 'Geometry', 'Compute',
          'RayGen', 'RayMiss', 'RayHitGroup', 'RayCallable', 'WorkGraphRoot', 'WorkGraphComputeNode']
ARRAYS = ['srv', 'sampler', 'uav', 'layout_hashes', 'texture', 'resource_collection']
MAP_TYPES = {'srv': {6, 12, 13, 17}, 'sampler': {8}, 'uav': {7, 14, 18},
             'texture': {5, 9}, 'resource_collection': {24}}


class FormatError(ValueError):
    pass


class Reader:
    def __init__(self, data: bytes, pos: int = 0, end: int | None = None):
        self.data, self.pos, self.end = data, pos, len(data) if end is None else end

    def take(self, n: int) -> bytes:
        if n < 0 or self.pos + n > self.end:
            raise FormatError('Serialized field exceeds bounds')
        result = self.data[self.pos:self.pos+n]
        self.pos += n
        return result

    def u32(self) -> int:
        return struct.unpack('<I', self.take(4))[0]

    def i32(self) -> int:
        return struct.unpack('<i', self.take(4))[0]

    def string(self) -> str:
        count = self.i32()
        if abs(count) > 65536:
            raise FormatError('FString count exceeds supported bounds')
        if count == 0:
            return ''
        data = self.take(abs(count) * (2 if count < 0 else 1))
        null = b'\0\0' if count < 0 else b'\0'
        if not data.endswith(null):
            raise FormatError('FString missing null terminator')
        try:
            return data[:-len(null)].decode('utf-16le' if count < 0 else 'utf8')
        except UnicodeError as error:
            raise FormatError(f'Invalid FString encoding: {error}') from error

    def array(self) -> list[int]:
        count = self.i32()
        if not 0 <= count <= 1_000_000:
            raise FormatError('Invalid array count')
        return list(struct.unpack('<' + 'I'*count, self.take(4*count)))


def optional_data(raw: bytes, code_size: int) -> dict[str, bytes]:
    if len(raw) < 4:
        raise FormatError('Shader has no optional-data footer')
    size = struct.unpack_from('<i', raw, len(raw)-4)[0]
    if not 4 <= size <= len(raw) or len(raw)-size != code_size:
        raise FormatError('ShaderCodeSize and optional footer disagree')
    reader = Reader(raw, code_size, len(raw)-4)
    result = {}
    while reader.pos < reader.end:
        key = chr(reader.take(1)[0])
        value = reader.take(reader.u32())
        if key in result:
            raise FormatError(f'Duplicate optional key {key!r}')
        result[key] = value
    return result


def uniform_names(data: bytes) -> list[str]:
    reader = Reader(data)
    count = reader.i32()
    if not 0 <= count <= 256:
        raise FormatError('Invalid optional uniform-name count')
    result = [reader.string() for _ in range(count)]
    if reader.pos != reader.end:
        raise FormatError('Trailing uniform-name bytes')
    return result


def parse_native(reader: Reader, frequency: int) -> dict:
    extra = {}
    if 6 <= frequency <= 9:
        entry, any_hit, intersection = (reader.string() for _ in range(3))
        payload_type, payload_size = reader.u32(), reader.u32()
        if not entry or payload_type == 0 or (frequency != 6 and payload_type.bit_count() != 1):
            raise FormatError('Invalid ray-tracing entry point or payload type')
        extra.update(entry_point=entry, any_hit_entry_point=any_hit,
                     intersection_entry_point=intersection, payload_type=payload_type,
                     payload_size=payload_size)
        if reader.data[reader.pos:reader.pos+4] == b'SPTR':
            raise FormatError('Precompiled ray-tracing PSO payload is unsupported')
    elif frequency >= 10:
        raise FormatError('Work-graph ShaderCode prefix is not yet supported')
    start = reader.pos
    if reader.take(4) != b'DXBC':
        raise FormatError('Expected DXBC/DXIL container after stage-specific prefix')
    reader.take(16)  # container digest
    version, size, chunks = reader.u32(), reader.u32(), reader.u32()
    if version != 1 or not 0 < chunks <= 128 or size < 32 + 4*chunks or start+size != reader.end:
        raise FormatError('Invalid DXBC container size/header')
    offsets = [reader.u32() for _ in range(chunks)]
    chunk_types = []
    for offset in offsets:
        if offset < 32+4*chunks or offset+8 > size:
            raise FormatError('DXBC chunk offset outside container')
        chunk = Reader(reader.data, start+offset, start+size)
        fourcc, count = chunk.take(4), chunk.u32()
        chunk.take(count)
        chunk_types.append(fourcc.decode('ascii', 'replace'))
    if not ({'DXIL', 'SHDR', 'SHEX'} & set(chunk_types)):
        raise FormatError('Container has no supported native shader code chunk')
    extra.update(native_offset=start, native_size=size,
                 model='SM6/DXIL' if 'DXIL' in chunk_types else 'SM5/DXBC', chunks=chunk_types,
                 native_sha256=hashlib.sha256(reader.data[start:start+size]).hexdigest())
    return extra


def parse_dxil_cbuffers(text: str) -> list[dict]:
    """Read only the CB list reachable from DXIL's !dx.resources metadata."""
    nodes = dict(re.findall(r'^!(\d+) = !\{(.*)\}\s*$', text, re.M))
    roots = re.findall(r'^!dx\.resources = !\{!(\d+)\}\s*$', text, re.M)
    if len(roots) != 1 or roots[0] not in nodes:
        raise FormatError('DXIL has no unique resource metadata root')
    groups = [part.strip() for part in nodes[roots[0]].split(',')]
    if len(groups) != 4:
        raise FormatError('Unsupported DXIL resource-list shape')
    if groups[2] == 'null':
        return []
    if not re.fullmatch(r'!\d+', groups[2]) or groups[2][1:] not in nodes:
        raise FormatError('Invalid DXIL constant-buffer list')
    refs = [part.strip() for part in nodes[groups[2][1:]].split(',')]
    if len(refs) > 256:
        raise FormatError('DXIL constant-buffer count exceeds supported bounds')
    result = []
    pattern = (r'i32 (\d+), %(?:"([^"\n]+)"|([\w.$]+))\* undef, !"(?:[^"\\]|\\.)*", '
               r'i32 (\d+), i32 (\d+), i32 (\d+), i32 (\d+), (?:null|!\d+)')
    for ref in refs:
        value = nodes.get(ref[1:]) if re.fullmatch(r'!\d+', ref) else None
        match = re.fullmatch(pattern, value or '')
        if not match:
            raise FormatError('Unsupported DXIL constant-buffer metadata record')
        _, quoted, plain, space, register, count, size = match.groups()
        result.append(dict(type=quoted or plain, space=int(space), register=int(register),
                           count=int(count), size=int(size)))
    return result


class _DxcGUID(ctypes.Structure):
    _fields_ = [('a', ctypes.c_uint32), ('b', ctypes.c_uint16),
                ('c', ctypes.c_uint16), ('d', ctypes.c_ubyte * 8)]


class _DxcBuffer(ctypes.Structure):
    _fields_ = [('ptr', ctypes.c_void_p), ('size', ctypes.c_size_t), ('encoding', ctypes.c_uint32)]


class DxcCBufferReflection:
    """Lazy, read-only disassembly via the selected engine's installed DXC."""
    def __init__(self, engine_root: Path):
        self.folder = engine_root/'Binaries/ThirdParty/ShaderConductor/Win64'
        self.compiler = None
        self.cache = {}

    @staticmethod
    def _guid(value):
        return _DxcGUID.from_buffer_copy(uuid.UUID(value).bytes_le)

    @staticmethod
    def _method(ptr, index, result, *arguments):
        table = ctypes.cast(ptr, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
        return ctypes.WINFUNCTYPE(result, ctypes.c_void_p, *arguments)(table[index])

    @staticmethod
    def _check(status):
        if status < 0:
            raise FormatError(f'DXC binding-space inspection failed: HRESULT {status & 0xffffffff:08x}')

    def _initialize(self):
        if self.compiler is not None:
            return
        self.cookie = os.add_dll_directory(str(self.folder))
        self.library = ctypes.WinDLL(str(self.folder/'dxcompiler.dll'))
        create = self.library.DxcCreateInstance
        create.argtypes = [ctypes.POINTER(_DxcGUID), ctypes.POINTER(_DxcGUID), ctypes.POINTER(ctypes.c_void_p)]
        create.restype = ctypes.c_long
        compiler = ctypes.c_void_p()
        self._check(create(ctypes.byref(self._guid('73e22d93-e6ce-47f3-b5bf-f0664f39c1b0')),
                           ctypes.byref(self._guid('228b4687-5a6a-4730-900c-9702b2203f54')),
                           ctypes.byref(compiler)))
        self.compiler = compiler

    def __call__(self, native: bytes) -> list[dict]:
        key = hashlib.sha256(native).hexdigest()
        if key in self.cache:
            return self.cache[key]
        try:
            self._initialize()
            memory = ctypes.create_string_buffer(native)
            buffer = _DxcBuffer(ctypes.cast(memory, ctypes.c_void_p), len(native), 0)
            result, blob = ctypes.c_void_p(), ctypes.c_void_p()
            try:
                disassemble = self._method(self.compiler, 4, ctypes.c_long,
                    ctypes.POINTER(_DxcBuffer), ctypes.POINTER(_DxcGUID), ctypes.POINTER(ctypes.c_void_p))
                self._check(disassemble(self.compiler, ctypes.byref(buffer),
                    ctypes.byref(self._guid('58346cda-dde7-4497-9461-6f87af5e0659')), ctypes.byref(result)))
                status = ctypes.c_long()
                self._check(self._method(result, 3, ctypes.c_long, ctypes.POINTER(ctypes.c_long))(result, ctypes.byref(status)))
                self._check(status.value)
                self._check(self._method(result, 4, ctypes.c_long, ctypes.POINTER(ctypes.c_void_p))(result, ctypes.byref(blob)))
                pointer = self._method(blob, 3, ctypes.c_void_p)(blob)
                size = self._method(blob, 4, ctypes.c_size_t)(blob)
                if not pointer or not 0 < size <= 128*1024*1024:
                    raise FormatError('DXC disassembly size exceeds supported bounds')
                text = ctypes.string_at(pointer, size).rstrip(b'\0').decode('utf8')
                bindings = parse_dxil_cbuffers(text)
            finally:
                if blob.value:
                    self._method(blob, 2, ctypes.c_ulong)(blob)
                if result.value:
                    self._method(result, 2, ctypes.c_ulong)(result)
        except OSError as error:
            raise FormatError(f'DXC binding-space inspection unavailable: {error}') from error
        self.cache[key] = bindings
        return bindings

    def close(self):
        if self.compiler is not None:
            self._method(self.compiler, 2, ctypes.c_ulong)(self.compiler)
            self.compiler = None
        if hasattr(self, 'cookie'):
            self.cookie.close()


def binding_uniform_names(shader: dict, known: dict) -> list[str]:
    """Correct the specific debug-name collision only with two native-space proofs.

    No hash-based aliases: mismatching View hashes still fail the existing checks.
    The optional debug names and all bytecode/SRT bytes remain untouched.
    """
    names = list(shader['uniform_names'])
    corrections = []
    cbuffers = shader.get('native_cbuffers', [])
    if shader.get('model') == 'SM6/DXIL' and shader.get('frequency') == 5 and names and names[0] == 'UERootConstants':
        ordinary = [b for b in cbuffers if b['space'] == 0 and b['register'] == 0]
        roots = [b for b in cbuffers if b['type'] == 'UERootConstants']
        view = known.get('View')
        if (view and len(ordinary) == 1 and len(roots) == 1
                and ordinary[0] == dict(type='hostlayout.View', space=0, register=0, count=1, size=view['size'])
                and roots[0] == dict(type='UERootConstants', space=3, register=0, count=1, size=16)):
            names[0] = 'View'
            corrections.append(dict(slot=0, debug_name='UERootConstants', resolved_name='View',
                                    ordinary_binding=ordinary[0], root_constants_binding=roots[0]))
    shader['binding_uniform_names'] = names
    shader['uniform_name_corrections'] = corrections
    return names


def parse_shader(raw: bytes, frequency: int, code_size: int, reflect_cbuffers=None) -> dict:
    options = optional_data(raw, code_size)
    reader = Reader(raw, 0, code_size)
    bits = reader.u32()
    arrays = {name: reader.array() for name in ARRAYS}
    result = dict(frequency=frequency, stage=STAGES[frequency], resource_table_bits=f'{bits:08x}',
                  arrays=arrays, raw_sha256=hashlib.sha256(raw).hexdigest())
    result.update(parse_native(reader, frequency))
    if 'u' not in options and arrays['layout_hashes']:
        raise FormatError('Uniform-buffer debug names are missing; cannot validate layout identities')
    result['uniform_names'] = uniform_names(options['u']) if 'u' in options else []
    result['debug_name'] = options.get('n', b'').decode('utf8', 'replace').rstrip('\0')
    result['optional_keys'] = sorted(options)
    # UE 5.7's debug-name table ignores register spaces. Nanite root constants
    # (cb0, space3) can overwrite View's debug name at cb0, space0.
    if (reflect_cbuffers is not None and frequency == 5 and result['model'] == 'SM6/DXIL'
            and result['uniform_names'] and result['uniform_names'][0] == 'UERootConstants'):
        start = result['native_offset']
        result['native_cbuffers'] = reflect_cbuffers(raw[start:start+result['native_size']])
    return result


def hash_value(value) -> int:
    return int(value, 16) if isinstance(value, str) else int(value)


def profile_index(profile: dict) -> tuple[dict, dict]:
    names, hashes = {}, collections.defaultdict(set)
    for entry in profile.get('reference_buffers', []) + profile['buffers']:
        name = entry['name']
        normalized = dict(entry, expected_hash=hash_value(entry['expected_hash']))
        if 'ue_hash' in normalized:
            normalized['ue_hash'] = hash_value(normalized['ue_hash'])
        names[name] = normalized
    for name, entry in names.items():
        for key in ('expected_hash', 'ue_hash'):
            if key in entry and entry[key]:
                hashes[entry[key]].add(name)
    return names, hashes


def validate_shader(shader: dict, known: dict, known_hashes: dict, strict: bool = False) -> list[str]:
    errors, bindings, tokens, unchecked = [], [], [], []
    hashes, names = shader['arrays']['layout_hashes'], binding_uniform_names(shader, known)
    bits = int(shader['resource_table_bits'], 16)
    width = bits.bit_length()
    if width > len(hashes):
        errors.append('Resource-table bits reference a slot beyond layout-hash array')
    if len(names) < len(hashes):
        errors.append('Uniform-name array is shorter than layout-hash array')
    for slot, value in enumerate(hashes):
        name = names[slot] if slot < len(names) else None
        entry = known.get(name)
        item = {'slot': slot, 'name': name, 'hash': f'{value:08x}'}
        if entry:
            item['expected_hash'] = f"{entry['expected_hash']:08x}"
            item['resource_count'] = len(entry['expected_resources'])
            item['classification'] = 'profiled_global'
            if value and value != entry['expected_hash']:
                errors.append(f'UB slot {slot} {name}: hash {value:08x} != game {entry["expected_hash"]:08x}')
        elif name == 'Material':
            item['classification'] = 'dynamic_material'
        elif value:
            item['classification'] = 'outside_profile'
            unchecked.append(item)
            if value in known_hashes:
                errors.append(f'UB slot {slot} {name}: hash belongs to {sorted(known_hashes[value])}, not this name')
            elif strict:
                errors.append(f'UB slot {slot} {name}: nonzero global hash absent from complete reference profile')
        else:
            item['classification'] = 'no_global_resource_layout'
        bindings.append(item)
    for map_name, allowed in MAP_TYPES.items():
        stream = shader['arrays'][map_name]
        if not stream:
            continue
        if width == 0 or len(stream) < width+1 or stream[-1] != 0xffffffff:
            errors.append(f'{map_name}: invalid token-stream header/end marker')
            continue
        expected_offsets = [0]*width
        previous = -1
        for pos in range(width, len(stream)-1):
            token = stream[pos]
            slot, index, bind = token >> 24, (token >> 8) & 0xffff, token & 0xff
            if token == 0xffffffff or token < previous:
                errors.append(f'{map_name}: unsorted or premature end token at {pos}')
            previous = token
            if slot >= width or slot >= len(hashes) or not bits & (1 << slot):
                errors.append(f'{map_name}: token slot {slot} is not an active resource table')
                continue
            if not expected_offsets[slot]:
                expected_offsets[slot] = pos
            name = names[slot] if slot < len(names) else None
            item = dict(map=map_name, stream_offset=pos, slot=slot, uniform_name=name,
                        resource_index=index, bind_index=bind, token=f'{token:08x}')
            entry = known.get(name)
            if not hashes[slot]:
                errors.append(f'{map_name}: slot {slot} has resource tokens but a zero layout hash')
            if entry:
                resources = entry['expected_resources']
                if index >= len(resources):
                    errors.append(f'{map_name}: {name} resource {index} >= game count {len(resources)}')
                    item['bounds'] = 'out_of_range'
                else:
                    resource = resources[index]
                    item.update(bounds='verified', resource_names=resource.get('names', []),
                                resource_type=resource['type'], resource_offset=resource['offset'])
                    if resource['type'] not in allowed:
                        errors.append(f'{map_name}: {name}[{index}] game type {resource["type"]} belongs to another map')
            else:
                item['bounds'] = 'dynamic_material' if name == 'Material' else 'outside_profile'
            tokens.append(item)
        if stream[:width] != expected_offsets:
            errors.append(f'{map_name}: per-UB offsets do not match decoded token positions')
    shader.update(bindings=bindings, tokens=tokens, unchecked_bindings=unchecked, validation_errors=errors)
    return errors


class Oodle:
    def __init__(self, engine_root: Path):
        self.library = ctypes.WinDLL(str(engine_root/'Binaries/DotNET/AutomationTool/oo2core_9_win64.dll'))
        self.fn = self.library.OodleLZ_Decompress
        self.fn.restype = ctypes.c_longlong
        self.fn.argtypes = [ctypes.c_void_p, ctypes.c_longlong, ctypes.c_void_p, ctypes.c_longlong,
            ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.c_longlong,
            ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_longlong, ctypes.c_int]

    def __call__(self, data: bytes, size: int) -> bytes:
        destination = ctypes.create_string_buffer(size)
        result = self.fn(ctypes.create_string_buffer(data), len(data), destination, size,
                         1, 0, 0, None, 0, None, None, None, 0, 3)
        if result != size:
            raise FormatError('Oodle decompression failed for a strongly identified ShaderCodeResource')
        return destination.raw


def shader_candidates(data: bytes):
    pos = 0
    while (offset := data.find(HEADER, pos)) >= 0:
        pos = offset+1
        if offset+28 > len(data):
            continue
        size, code_size, frequency = struct.unpack_from('<IIB', data, offset+8)
        packed_size = struct.unpack_from('<Q', data, offset+20)[0]
        end = offset+28+packed_size
        # A full header plus the following UE compressed-buffer symbol record is
        # much stronger than a byte-pattern match inside arbitrary asset data.
        if not (32 < code_size < size <= 64*1024*1024 and frequency < len(STAGES)
                and data[offset+17:offset+20] == bytes(3) and 0 < packed_size <= size
                and end+4 <= len(data) and data[end:end+4] == SYMBOL_MAGIC):
            continue
        yield offset, size, code_size, frequency, data[offset+28:end]
        pos = end


def exported_assets(root: Path, project: str) -> tuple[list[Path], list[Path], list[str]]:
    manifests = sorted(m for m in (root/project/'Metadata/ChunkManifest').glob('pakchunk*.txt')
                       if re.fullmatch(r'pakchunk[1-9]\d*\.txt', m.name, re.I))
    if not manifests:
        raise FormatError('No nonzero numeric Chunk manifests found')
    assets, errors = set(), []
    for manifest in manifests:
        for line in manifest.read_text(encoding='utf-8-sig').splitlines():
            normalized = line.strip().replace('\\', '/')
            if not normalized:
                continue
            marker = '/saved/cooked/windows/'
            index = normalized.lower().find(marker)
            if index < 0:
                errors.append(f'Unrecognized manifest line in {manifest.name}: {line}')
                continue
            path = (root/(normalized[index+len(marker):]+'.uexp')).resolve()
            if not path.is_relative_to(root):
                errors.append(f'Manifest asset escapes cooked root: {line}')
            elif not path.is_file():
                errors.append(f'Missing cooked export: {path}')
            else:
                assets.add(path)
    return sorted(assets), manifests, errors


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cooked-root', type=Path, required=True)
    parser.add_argument('--project-name', required=True)
    parser.add_argument('--engine-root', type=Path, required=True)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--profile', type=Path)
    parser.add_argument('--asset-list', type=Path, help='UTF-8 JSON array of selected cooked .uexp paths relative to cooked root')
    args = parser.parse_args(argv)
    root, output = args.cooked_root.resolve(), args.output_dir.resolve()
    if output.is_relative_to(root):
        parser.error('--output-dir must be outside the read-only cooked tree')
    if args.profile is None:
        here = Path(__file__).resolve().parent
        choices = [here.parent/'Resources/profile.json', here/'PBZShaderCompatibility/Resources/profile.json']
        args.profile = next((p for p in choices if p.is_file()), choices[0])
    report = {'success': False, 'read_only': True, 'scope': 'Nonzero Chunk inline UE 5.7 D3D ShaderCodeResources only; no game-wide permutation coverage claim.',
              'profile': str(args.profile.resolve()), 'cooked_root': str(root), 'assets': [], 'errors': []}
    reflect_cbuffers = DxcCBufferReflection(args.engine_root)
    try:
        profile_bytes = args.profile.read_bytes()
        profile = json.loads(profile_bytes)
        reference_path = args.profile.parent/'reference-buffers.json'
        reference_bytes = reference_path.read_bytes()
        reference = json.loads(reference_bytes)
        if reference.get('game_sha256') != profile.get('game_sha256'):
            raise FormatError('Reference-buffer inventory and compiler profile target different game builds')
        if not reference.get('buffers'):
            raise FormatError('Complete game reference-buffer inventory is empty')
        profile['reference_buffers'] = reference['buffers']
        known, known_hashes = profile_index(profile)
        strict = True
        report.update(profile_sha256=hashlib.sha256(profile_bytes).hexdigest(),
                      reference_path=str(reference_path.resolve()),
                      reference_sha256=hashlib.sha256(reference_bytes).hexdigest(),
                      full_reference_profile=strict, profiled_global_buffers=len(known))
        if args.asset_list is None:
            paths, manifests, errors = exported_assets(root, args.project_name)
        else:
            names = json.loads(args.asset_list.read_text(encoding='utf-8-sig'))
            if not isinstance(names, list) or not names:
                raise FormatError('Selected export list is empty or invalid')
            paths, manifests, errors = [], [], []
            content_root = (root/args.project_name/'Content').resolve()
            for name in names:
                path = (root/name).resolve()
                if not path.is_relative_to(content_root) or path.suffix not in {'.uexp', '.uasset', '.umap'} or not path.is_file():
                    raise FormatError(f'Invalid selected cooked export: {name}')
                paths.append(path)
            paths = sorted(set(paths))
            report['scope'] = 'Explicit selected cooked exports; inline UE 5.7 D3D shaders'
            report['asset_list'] = str(args.asset_list.resolve())
        report['manifests'] = [str(p) for p in manifests]
        report['errors'].extend(errors)
        decompress = Oodle(args.engine_root)
        total = 0
        stages = collections.Counter()
        for path in paths:
            before = path.stat()
            data = path.read_bytes()
            record = {'path': str(path.relative_to(root)), 'sha256': hashlib.sha256(data).hexdigest(),
                      'strong_candidates': 0, 'shaders': [], 'errors': []}
            for offset, size, code_size, frequency, packed in shader_candidates(data):
                record['strong_candidates'] += 1
                try:
                    raw = packed if len(packed) == size else decompress(packed, size)
                    shader = parse_shader(raw, frequency, code_size, reflect_cbuffers)
                    shader['offset'] = hex(offset)
                    validate_shader(shader, known, known_hashes, strict)
                    record['shaders'].append(shader)
                    stages[shader['stage']] += 1
                    total += 1
                    for error in shader['validation_errors']:
                        record['errors'].append(f'{offset:#x} {shader["stage"]}: {error}')
                except (FormatError, UnicodeError, struct.error) as error:
                    record['errors'].append(f'{offset:#x} {STAGES[frequency]}: unsupported/malformed shader: {error}')
            after = path.stat()
            if (before.st_mtime_ns, before.st_size) != (after.st_mtime_ns, after.st_size):
                record['errors'].append('Cooked export changed during validation')
            report['assets'].append(record)
            report['errors'].extend(f'{record["path"]}: {error}' for error in record['errors'])
        if total == 0:
            report['errors'].append('No supported inline shaders were found; validation cannot establish compatibility')
        report.update(exports=len(paths), shaders=total, stages=dict(stages),
                      strong_candidates=sum(a['strong_candidates'] for a in report['assets']),
                      unchecked_global_bindings=sum(len(s['unchecked_bindings']) for a in report['assets'] for s in a['shaders']),
                      binding_space_name_corrections=sum(len(s['uniform_name_corrections']) for a in report['assets'] for s in a['shaders']))
        report['success'] = not report['errors']
    except (OSError, ValueError, KeyError, TypeError) as error:
        report['errors'].append(f'Validation could not complete: {error}')
    finally:
        reflect_cbuffers.close()
    output.mkdir(parents=True, exist_ok=True)
    (output/'shader-validation.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf8')
    (output/'shader-patches.json').write_text('[]\n', encoding='utf8')
    print(f"PBZ shader validation {'PASS' if report['success'] else 'FAIL'}: {report.get('shaders',0)} shaders, {report.get('exports',0)} exports, {len(report['errors'])} errors; {output/'shader-validation.json'}")
    for error in report['errors'][:20]:
        print(error)
    return 0 if report['success'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
