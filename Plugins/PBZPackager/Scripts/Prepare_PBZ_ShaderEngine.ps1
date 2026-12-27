param([Parameter(Mandatory=$true)][string]$EngineRoot, [Parameter(Mandatory=$true)][string]$ProjectRoot,
      [string]$ProfilePath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Resources\profile.json'))
$ErrorActionPreference = 'Stop'
$EngineRoot = (Resolve-Path -LiteralPath $EngineRoot).Path.TrimEnd('\')
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')
$ProfilePath = (Resolve-Path -LiteralPath $ProfilePath).Path
$profileHash = (Get-FileHash -LiteralPath $ProfilePath -Algorithm SHA256).Hash
$sources = @('Private\Common.ush','Private\Lumen\LumenRadianceCacheInterpolation.ush')
$sourceHashes = @{}; $modified = @{}; $modifiedHashes = @{}
$hashAlgorithm = [Security.Cryptography.SHA256]::Create()
function Get-TextHash([string]$Value) {
 return ([BitConverter]::ToString($hashAlgorithm.ComputeHash([Text.UTF8Encoding]::new($false).GetBytes($Value)))).Replace('-','')
}
try {
 foreach ($relative in $sources) {
  $source = Join-Path (Join-Path $EngineRoot 'Shaders') $relative
  $text = [IO.File]::ReadAllText($source)
  $sourceHashes[$relative] = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
  if ($relative -eq 'Private\Common.ush') {
   $text = "// PBZ compiler metadata profile $profileHash`n#define PBZ_SHADER_COMPATIBILITY_PROFILE 0x$($profileHash.Substring(0,8))`n" + $text
  } else {
   $old = '#define InvProbeFinalIrradianceAtlasResolution  RadianceCacheInterpolation.InvProbeFinalIrradianceAtlasResolution'
   $new = '#define InvProbeFinalIrradianceAtlasResolution (rcp(float2(ProbeAtlasResolutionInProbes) * float(IrradianceProbeResolution + 2u * (1u << FinalRadianceAtlasMaxMip))))'
   if ([regex]::Matches($text,[regex]::Escape($old)).Count -ne 1) { throw 'Unexpected Lumen shader source. Revalidate the compatibility profile.' }
   $text = $text.Replace($old,$new)
  }
  $modified[$relative] = $text; $modifiedHashes[$relative] = Get-TextHash $text
 }
 $identity = Get-TextHash ($EngineRoot.ToLowerInvariant() + $profileHash + ($sources | ForEach-Object { $sourceHashes[$_] + $modifiedHashes[$_] }) -join '|')
 $cacheRoot = Join-Path ([IO.Path]::GetPathRoot($ProjectRoot)) 'PBZShaderCache'
 $cache = Join-Path $cacheRoot ('s2-' + $identity.Substring(0,16))
 $shadow = Join-Path $cache 'Engine';$marker = Join-Path $cache 'pbz-shadow.json'
 if (Test-Path -LiteralPath $cache) {
  if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) { throw "Incomplete PBZ compiler cache: $cache" }
  $meta = Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($meta.version -ne 2 -or $meta.profileHash -ne $profileHash -or $meta.engineRoot -ne $EngineRoot) { throw "PBZ compiler cache identity mismatch: $cache" }
  foreach ($relative in $sources) {
   if ((Get-FileHash -LiteralPath (Join-Path (Join-Path $shadow 'Shaders') $relative)).Hash -ne $modifiedHashes[$relative]) { throw "PBZ compiler cache integrity mismatch: $relative" }
  }
 } else {
  New-Item -ItemType Directory -Path $cacheRoot -Force | Out-Null
  $temp = Join-Path $cacheRoot ('.creating-' + [Guid]::NewGuid().ToString('N'))
  $tempEngine = Join-Path $temp 'Engine';New-Item -ItemType Directory -Path $tempEngine -Force | Out-Null
  foreach ($item in Get-ChildItem -LiteralPath $EngineRoot -Force) {
   $dst = Join-Path $tempEngine $item.Name
   if (-not $item.PSIsContainer) { Copy-Item -LiteralPath $item.FullName -Destination $dst }
   elseif ($item.Name -eq 'Shaders') {
    & robocopy $item.FullName $dst /E /XJ /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Shader source copy failed ($LASTEXITCODE): $temp" }
   } elseif ($item.Name -in @('Saved','Intermediate','DerivedDataCache')) { New-Item -ItemType Directory -Path $dst | Out-Null }
   else { New-Item -ItemType Junction -Path $dst -Target $item.FullName | Out-Null }
  }
  $modules = Join-Path $EngineRoot 'Intermediate\ScriptModules'
  if (-not (Test-Path -LiteralPath $modules -PathType Container)) { throw 'AutomationTool script module records not found.' }
  & robocopy $modules (Join-Path $tempEngine 'Intermediate\ScriptModules') /E /XJ /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "AutomationTool module copy failed ($LASTEXITCODE): $temp" }
  foreach ($relative in $sources) { [IO.File]::WriteAllText((Join-Path (Join-Path $tempEngine 'Shaders') $relative),$modified[$relative],[Text.UTF8Encoding]::new($false)) }
  @{version=2;engineRoot=$EngineRoot;profileHash=$profileHash;sourceHashes=$sourceHashes;modifiedHashes=$modifiedHashes} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $temp 'pbz-shadow.json') -Encoding UTF8
  Move-Item -LiteralPath $temp -Destination $cache
 }
 if ((Get-Item -LiteralPath (Join-Path $shadow 'Shaders')).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'PBZ compiler Shaders directory must be an isolated copy.' }
 # All three legacy VT aliases must be absent. The native metadata profile now supplies their real offsets.
 $vt = [IO.File]::ReadAllText((Join-Path $shadow 'Shaders\Private\VirtualTextureCommon.ush'))
 if ($vt.Contains('PBZGameMipBias') -or $vt.Contains('asuint(View.HairRenderInfo.x)')) { throw 'Legacy VT aliases would double-remap the metadata profile.' }
 Write-Output $shadow
} finally { $hashAlgorithm.Dispose() }
