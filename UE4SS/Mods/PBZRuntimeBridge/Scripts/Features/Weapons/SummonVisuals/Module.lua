-- A46 + LinkedVisuals. Renderer leases and spawn classification stay in one game-thread module.
local rt=...
local cfg=rt.load('Bindings.lua')
local swordId=cfg.sword.id or false
local hammerId=cfg.hammer.id or false
local profiles=rt.load('Features/Weapons/SummonVisuals/Rules.lua',cfg)
local slots,classes,reports={},{},{}
local FX={}
local function report(k,v)
 if reports[k] then return end
 reports[k]=true; rt:log(k..' '..tostring(v))
end
local function valid(x)return x and x:IsValid() end
local function id(x)return tostring(x:GetAddress())end
local function same(x,y)return valid(x) and valid(y) and id(x)==id(y)end
local function path(x)return valid(x) and x:GetFullName():match('^%S+ (.+)$') or '' end
local function prop(x,k)return x:GetPropertyValue(k) end
local function name(x)return valid(x) and x:GetFName():ToString() or '' end
local function cls(k)
 local a=classes[k]
 if not valid(a) then
  local now=os.time()
  if (classes['retry:'..k] or 0)>now then return end
  a=StaticFindObject(k);classes[k]=a;classes['retry:'..k]=now+2
 end
 return a
end
local function unwrap(x)
 if not x then return end
 local ok,v=pcall(function()return x:get()end)
 if ok and v then return v end
 return x
end
local function each(arr,f)
 if type(arr)=='userdata' then arr:ForEach(function(_,v)f(unwrap(v))end)
 elseif type(arr)=='table' then for i=1,#arr do f(unwrap(arr[i]))end end
end
local function actors(cl,f)rt.frame:actors(cl,f,true)end
-- A46: resolve linked summons from *the same local manager*. A link is a visual
-- lookup only. Never equip a weapon, load a DA by name, or move a hitbox.
local R46={native=profiles.__linked,renderers={},maxTargets=32,byPath={},linked={},byName={}}
local rule46=R46.native.rule
for path46,entry in pairs(rule46.route) do
 R46.byPath[path46:lower()]=path46
 R46.byName[path46:match('%.([^%.]+)$'):lower()]=true
 if entry.linked then R46.linked[rule46.links[path46].target]=true end
end
local function canon(o)
 local v=path(o)
 return R46.byPath[v:lower()] or v
end
local function equal(a,b)
 return type(a)=='string' and type(b)=='string' and a:lower()==b:lower()
end
local function text46(x)
 if x==nil then return '' end
 if type(x)=='string' then return x end
 local ok,t=pcall(function()return x:ToString() end)
 if ok and type(t)=='string' then return t end
 return ''
end
local function slot46(x,k)
 local ok,v=pcall(function()return x[k]end)
 if ok then return v end
end
local function length46(arr)
 if type(arr)=='table' then return #arr end
 return arr:GetArrayNum()
end
local function isMesh(x)
 return valid(x) and name(x:GetClass())=='StaticMesh'
end
local function readPart(da,q)
 assert(prop(da,'AllowStaticVisualReplacement')==true,'not a static profile')
 local required=prop(da,'RequiredRuntimeClassPaths')
 local matched=false
 if required and length46(required)>0 then
  each(required,function(x) if text46(x):lower()==q.native then matched=true end end)
  assert(matched,'class restriction')
 end
 local mesh,parts=nil,prop(da,'Parts')
 local count=parts and length46(parts) or 0
 if count==0 then
  mesh=prop(da,'ReplacementStatic')
 else
  local n=0
  each(parts,function(part)
   local idx=slot46(part,'SourcePartIndex_2_AF66611341250EBDFE54DCA62AB8474E')
   if idx~=q.index then return end
   local c=text46(slot46(part,'SourceComponentName_4_A1FDD20645DC609692D1C699C974B6EB')):lower()
   if c~='' and c~='none' then return end
   assert(not valid(slot46(part,'SkeletalMesh_8_9B9F6C58405C30717BE6EEB08AAB8783')),'skinned component')
   n=n+1;mesh=slot46(part,'StaticMesh_6_E67D1ED344713855258852BA6189D348')
  end)
  assert(n==1,'missing or ambiguous main part')
 end
 assert(isMesh(mesh),'main mesh unavailable')
 assert(length46(prop(mesh,'StaticMaterials'))==1 and valid(mesh:GetMaterial(0)),'need one material section')
 local b=mesh:GetBounds()
 local half,center=b.BoxExtent.Z,b.Origin.Z
 local tf=prop(da,'StaticVisualTransform')
 local scale=tf and tf.Scale3D
 local x,y,z=scale and scale.X or 1,scale and scale.Y or 1,scale and scale.Z or 1
 assert(q.axis=='Z' and half>0.01 and half<10000 and math.abs(center)<10000,'bad dimensions')
 assert(z>0 and x>0 and y>0 and x/z<8 and y/z<8 and half*z>math.max(b.BoxExtent.X*x,b.BoxExtent.Y*y),'unknown longitudinal axis')
 local rot=tf and tf.Rotation
 if rot then assert(math.abs(rot.X or 0)<0.0001 and math.abs(rot.Y or 0)<0.0001,'non-axial DA rotation') end
 -- The hand translation belongs to the grip, not to the moving particle.
 return {da=da,mesh=mesh,key=text46(prop(da,'ModId')),half=half,center=center,sx=x/z,sy=y/z}
end
local function pick(ctx,asset)
 local q=ctx.spec.rule.links[asset]
 if not q or ctx.key~=swordId then return nil end
 local da=ctx.targets[q.target]
 if not valid(da) or text46(prop(da,'ModId'))~=hammerId then return nil end
 local ok,v=pcall(readPart,da,q)
 if not ok then report('link fallback '..q.role..' '..path(da),v);return nil end
 if not cfg.hammer.mesh or path(v.mesh)~=cfg.hammer.mesh then return nil end
 return v
end
local function current(p,body)
 local manager,cards=rt.frame:weapon()
 if not manager then return end
 local result,conflict,standby
 local function choose(m)
  local selected,links,selectedMain={},{},nil
  each(cards,function(da)
   if not valid(da)then return end
   local target=text46(prop(da,'TargetWeaponId')):lower()
   if R46.linked[target] then
    if links[target]==nil then links[target]=da
    elseif not same(links[target],da) then links[target]=false;report('ambiguous link '..target,'native mesh')end
   elseif target==rule46.target:lower() then
    if selectedMain and not same(selectedMain,da)then conflict=true end
    selectedMain=da
    local key=text46(prop(da,'ModId'))
    local spec=profiles[key]
    if spec and spec.da and path(da)==spec.da then selected[spec.mesh]={key=key,spec=spec}end
   end
  end)
  for _,da in pairs(links)do
   if valid(da)then
    standby={manager=m,body=body,pawn=p,spec=R46.native,key='ZiMing/native',targets=links,onlyLink=true}
    break
   end
  end
  if not next(selected)then return end
  report('selected','known local DA detected')
  each(prop(m,'Instances'),function(i)
   if not valid(i) or prop(i,'Applied')~=true or prop(i,'VisualActive')~=true then return end
   local proxy,src=prop(i,'VisualProxy'),prop(i,'Source')
   if not valid(proxy) or not valid(src)then return end
   local mesh=prop(proxy,'StaticMesh')
   local row=selected[path(mesh)]
   if not row then return end
   local a=src:GetOwner()
   if not valid(a) or path(a:GetClass())~=row.spec.rule.weapon or not same(a:GetOwner(),p)then return end
   if result and (row.key~=result.key or not same(result.source,src))then conflict=true;return end
   result={manager=m,source=src,body=body,pawn=p,mesh=mesh,spec=row.spec,key=row.key,weapon=a,targets=links}
  end)
 end
 choose(manager)
 if not conflict then return result or standby end
end
local function allowedAttachment(c,ctx)
 local owner=c:GetOwner()
 if not valid(owner) then return false end
 if same(owner,ctx.weapon) or same(owner,ctx.pawn)then return true end
 local cl=cls('/Script/Engine.WorldSettings')
 return valid(cl) and owner:IsA(cl)
end
-- R4: no new C acquisitions outside the montage. Reprove every retained
-- component through the same player tree. Never keep a renderer lease alive.
local function cfinish(ctx,asset)
 local cfg=ctx.spec.overrides.CFinish
 if asset==ctx.spec.rule.finishAsset and FX.enabled(ctx) and type(cfg)=='table' then return cfg end
end
local function cchain(ctx,parent,r)
 if not valid(parent) or name(parent)~=r.parent then return false end
 local root=ctx.pawn:K2_GetRootComponent()
 local node=parent
 for j=1,12 do
  if not valid(node) then return false end
  if same(node,ctx.body) or same(node,root) or same(node,ctx.source) then return true end
  local a=node:GetOwner()
  if valid(a) and a:IsA(cls('/Script/Engine.Pawn')) and not same(a,ctx.pawn)then return false end
  if valid(a) and a:IsA(cls('/Script/SGameCombatSystem.BulletActorBase')) and
   not same(unwrap(prop(a,'BulletOwnerAvatar')),ctx.pawn)then return false end
  node=node:GetAttachParent()
 end
 return false
end
local function owned(s)
 local a,c=s.ctx,s.c
 if not valid(c) or not valid(a.pawn) or not same(a.pawn:GetWorld(),s.world)
  or not same(prop(a.pawn,'Mesh'),a.body) or not valid(a.source) or not valid(a.weapon)
  or not same(a.source:GetOwner(),a.weapon) or not same(a.weapon:GetOwner(),a.pawn)
  or not same(c:GetOwner(),s.actor) or not same(c:GetAttachParent(),s.parent)
  or not same(prop(c,'Asset'),s.system) then return false end
 local r=a.spec.rule.tree[s.asset]
 return allowedAttachment(c,a) and c:GetAttachSocketName():ToString()==r.socket and cchain(a,s.parent,r)
end
local function matches(s,ctx)
 local a=s.ctx
 return a.key==ctx.key and same(a.manager,ctx.manager) and same(a.mesh,ctx.mesh)
  and same(a.pawn,ctx.pawn) and same(a.body,ctx.body) and same(a.source,ctx.source)
  and same(a.weapon,ctx.weapon) and same(s.world,ctx.pawn:GetWorld())
end
-- A46. Candidates are local bullet components, its *direct* pooled children,
-- a proved action spawn return, or the existing gated attachment trees.
local attack
local function isLocalBullet(a,p)
 if not valid(a) or prop(a,'bHidden') or not same(unwrap(prop(a,'BulletOwnerAvatar')),p)
  or not same(a:GetWorld(),p:GetWorld()) then return false end
 local o=a:GetOwner()
 if valid(o) and not same(o,p) and o:IsA(cls('/Script/Engine.Pawn'))then return false end
 return true
end
local function contains46(r,cl)
 if r.actors[cl] then return true end
 for k in pairs(r.actors)do if equal(k,cl)then return true end end
 return false
end
local function childOfBullet(c,a,p,root)
 if not valid(c) or not same(c:GetWorld(),p:GetWorld()) then return false end
 local o=c:GetOwner()
 if same(o,a) then return true end
 return valid(root) and same(root:GetOwner(),a) and same(c:GetAttachParent(),root)
  and valid(o) and o:IsA(cls('/Script/Engine.WorldSettings'))
end
local function collect(ctx,mt)
 local targets,seen,resolved={},{},{}
 local p,body=ctx.pawn,ctx.body
 local rule=ctx.spec.rule
 local nc=cls('/Script/Niagara.NiagaraComponent')
 if not valid(nc)then return targets end
 local color=FX.enabled(ctx)
 local function accept(c,role,actor,ticket)
  if not valid(c) or not c:IsActive() or prop(c,'bVisible')~=true or seen[id(c)] or #targets>=R46.maxTargets then return end
  if not same(c:GetWorld(),p:GetWorld()) then return end
  local asset=canon(prop(c,'Asset'))
  local link
  if rule.links[asset] then
   if not actor or not equal(path(actor:GetClass()),rule.links[asset].class) or not isLocalBullet(actor,p) then return end
   if resolved[asset]==nil then resolved[asset]=pick(ctx,asset) or false end
   link=resolved[asset]
   if not link then return end
  elseif ctx.onlyLink then return end
  local ref=link and id(link.da)..'/'..id(link.mesh) or ''
  seen[id(c)]=true
  targets[#targets+1]={c=c,role=role,asset=asset,parent=c:GetAttachParent(),actor=actor,link=link,signature=ref,ticket=ticket}
 end
 -- Native sword standby: away from ZiMing montages, query only the verified
 -- base projectile (its enhanced subclass is included), not the whole combat world.
 local filter='/Script/SGameCombatSystem.BulletActorBase'
 if ctx.onlyLink and not ctx.fxMotion and rule.standbyClass then filter=rule.standbyClass end
 actors(cls(filter),function(a)
  if not valid(a)then return end
  local cl=path(a:GetClass())
  local r=rule.projectiles[cl]
  if not r then
   local alt=R46.byClass[cl:lower()]
   if alt then r=rule.projectiles[alt] end
  end
  if ctx.onlyLink and not (r and r.target) then return end
  if not r and not color then return end
  if not isLocalBullet(a,p) then return end
  local root
  local function part(c)
   if not valid(c) or seen[id(c)] or not c:IsA(nc) then return end
   local k=canon(prop(c,'Asset'))
   local layer=rule.route[k]
   if not layer or not childOfBullet(c,a,p,root) then return end
   if (cl:find('/Mobs/',1,true) or cl:find('/Monster/',1,true)) and not ctx.fxMotion then return end
   if r and k==r.asset then
    accept(c,r.role,a)
   elseif color and not layer.linked and not layer.dedicated and (contains46(layer,cl) or layer.particle) then
    if layer.particle and k:find('MobMan',1,true) and not ctx.jinMotion then return end
    accept(c,layer.role,a)
   end
  end
  if r or R46.actors[cl:lower()] then
   local ok,cs=pcall(function()return a:K2_GetComponentsByClass(nc)end)
   if ok and cs then each(cs,part) else part(a:GetComponentByClass(nc)) end
  elseif color then
   part(a:GetComponentByClass(nc))
  end
  -- The FX may belong to WorldSettings, but the parent must be the exact root
  -- of this actor, verified both ways, not a sibling or a scene at the same spot.
  if r or (color and (R46.actors[cl:lower()] or ctx.fxMotion or cl:lower():find('particlebullet',1,true))) then
   root=a:K2_GetRootComponent()
   if valid(root) and same(root:GetOwner(),a) then
    local children={}
    root:GetChildrenComponents(false,children)
    each(children.Children or children,part)
   end
  end
 end)
 if ctx.onlyLink then return targets end
 if attack and attack.tickets then
  local queue=attack.tickets;attack.tickets={}
  for _,v in ipairs(queue)do
   local c=v.c
   if valid(c) and same(c:GetWorld(),p:GetWorld()) and same(v.system,prop(c,'Asset'))
    and v.owner==R46.id(c:GetOwner()) and v.parent==R46.id(c:GetAttachParent())
    and (not v.actor or isLocalBullet(v.actor,p)) and attack.key==ctx.key and same(attack.src,ctx.source)
    and os.clock()-v.at<=.18 then
    accept(c,v.role,v.actor,true)
   end
  end
 end
 if color then
  local function attached(parent,weapon)
   local children={};parent:GetChildrenComponents(false,children)
   each(children.Children or children,function(c)
    if not valid(c) or seen[id(c)] or not c:IsA(nc) or not same(c:GetAttachParent(),parent) then return end
    local k=canon(prop(c,'Asset'))
    local socket=c:GetAttachSocketName():ToString()
    local r=weapon and rule.extra[k]
    if r and equal(socket,r.socket) then
     if r.ownerWeapon then
      if not same(c:GetOwner(),ctx.weapon)then return end
     elseif not allowedAttachment(c,ctx)then return end
     accept(c,r.role)
    else
     local entry=rule.route[k]
     if entry and not entry.dedicated and not entry.linked and entry.sockets[socket:lower()]
      and allowedAttachment(c,ctx) then accept(c,entry.left and 'Right' or entry.role)end
    end
   end)
  end
  attached(ctx.source,true)
  if ctx.fxMotion then attached(ctx.body,false)end
 end
 local need=false
 local retained={}
 for _,s in pairs(slots) do if s.finish then need=true;break end end
 for _,r in pairs(rule.tree)do if r.motions[mt]then need=true;break end end
 if not need then return targets end
 local children={};p:K2_GetRootComponent():GetChildrenComponents(true,children)
 each(children.Children or children,function(c)
  if not valid(c) or not c:IsA(nc) then return end
  local r=rule.tree[canon(prop(c,'Asset'))]
  if not r or not allowedAttachment(c,ctx) then return end
  local old=slots[id(c)]
  local admission=r.motions[mt]
  if not admission and not (r.anchor=='tree' and old and old.finish) then return end
  local parent=c:GetAttachParent()
  if not valid(parent) or c:GetAttachSocketName():ToString()~=r.socket then return end
  if r.anchor=='tree' then
   if not cchain(ctx,parent,r) then return end
   if admission then accept(c,r.role)
   elseif matches(old,ctx) and same(old.c,c) and same(old.system,prop(c,'Asset'))
    and same(old.parent,parent) and same(old.actor,c:GetOwner()) and c:IsActive()
    and prop(c,'bVisible')==true and cfinish(ctx,old.asset) then
    retained[id(c)]=old
   end
  elseif same(parent,ctx[r.anchor])then accept(c,r.role)end
 end)
 return targets,retained
end
-- R3. Preserve the native particle simulation, material overrides and visibility.
-- A renderer template belongs to the system, NOT to a component. Limit writes
-- to a single refresh interval and veto other active users before any mutation.
local leases,backoff={},{}
local signal='User.PBZSummonRefresh'
local function single(r)
 local one,n=nil,0
 each(prop(r,'Meshes'),function(s)n=n+1;one=s end)
 assert(n==1,'expected one mesh slot')
 return one
end
local function read(s)
 local v,a,b=s.Scale,s.Rotation,s.PivotOffset
 return {s.Mesh,v.X,v.Y,v.Z,a.Pitch,a.Yaw,a.Roll,b.X,b.Y,b.Z}
end
local function check(r,values)
 local got=read(single(r))
 assert(same(got[1],values[1]),'mesh write not visible')
 for i=2,10 do assert(math.abs(got[i]-values[i])<0.0005,'transform readback '..i) end
end
local function write(r,values)
 local s=single(r)
 s.Mesh=values[1]
 local v,a,b=s.Scale,s.Rotation,s.PivotOffset
 v.X,v.Y,v.Z=values[2],values[3],values[4]
 a.Pitch,a.Yaw,a.Roll=values[5],values[6],values[7]
 b.X,b.Y,b.Z=values[8],values[9],values[10]
 check(r,values)
end
-- Cooked FNames can change case or acquire a different object suffix.
-- Repair only inside this system, under an exact emitter handle, type + material.
local function renderer46(asset,em,slot,alias,expected)
 local key=asset..':'..em..'.'..slot
 local class=slot:match('^(.+)_%d+$')
 local function match(c)
  return valid(c) and name(c:GetClass())==class
 end
 local function exact(c)
  return match(c) and equal(path(c),key) and (not expected or equal(path(prop(c,'Material')),expected))
 end
 local r=R46.renderers[key]
 if exact(r)then return r end
 r=StaticFindObject(key)
 if exact(r)then R46.renderers[key]=r;return r end
 local found,ambiguous
 local function offer(c,handle)
  if not match(c)then return end
  local p=path(c)
  if not equal(p:sub(1,#asset+1),asset..':')then return end
  local owner,leaf=p:sub(#asset+2):match('^([^.]+)%.([^.]+)$')
  if not owner or not equal(leaf:gsub('_%d+$',''),class) then return end
  if not equal(owner,em) and not(handle and alias and equal(handle,alias))then return end
  if expected and not equal(path(prop(c,'Material')),expected)then return end
  if found and not same(found,c)then ambiguous=true else found=c end
 end
 -- Cheap exact-emitter suffix lookup, followed by the actual cooked handle,
 -- never FindAllOf(renderer), a wildcard by material, or a different emitter.
 if expected then
  for suffix=0,3 do
   local k=key:gsub('_%d+$','_'..suffix)
   if k~=key then offer(StaticFindObject(k))end
  end
 end
 if not found then
  local ok,why=pcall(function()
   local sys=StaticFindObject(asset)
   if not valid(sys) or not equal(path(sys),asset)then return end
   each(prop(sys,'EmitterHandles'),function(h)
    local v=h.VersionedInstance
    local emitter=v and v.Emitter
    if not valid(emitter)then return end
    local real=name(emitter)
    local handle=text46(slot46(h,'Name'))
    if handle=='' then handle=text46(prop(emitter,'UniqueEmitterName')) end
    if not equal(real,em) and not(alias and equal(handle,alias))then return end
    each(prop(emitter,'VersionData'),function(version)
     each(version.RendererProperties,function(c)offer(c,handle)end)
    end)
   end)
  end)
  if not ok then report('emitter lookup '..em,why)end
 end
 assert(found and not ambiguous,'renderer not unique '..key..' observed='..path(r))
 report('A46 resolved '..em,path(found))
 return found
end
local function meshDefault(r,expect)
 local m=single(r).Mesh
 local src=m:GetMaterial(0)
 assert(valid(src) and equal(path(src),expect),'mesh surface differs')
 local n=length46(prop(r,'OverrideMaterials'))
 assert(n==0,'nonempty native override table')
 return src
end
local function stage(ctx,asset,link)
 local list={}
 local defs=ctx.spec.rule.renderers[asset] or {}
 if link then defs={ctx.spec.rule.links[asset]} end
 for _,cfg in ipairs(defs)do
  local r=renderer46(asset,cfg.emitter,'NiagaraMeshRendererProperties_0')
  assert(prop(r,'bOverrideMaterials')==true,'renderer/material mismatch')
  local old=read(single(r))
  assert(equal(path(old[1]),cfg.mesh),'unexpected source '..path(old[1]))
  assert(old[5]==0 and old[6]==0 and (old[7]==0 or old[7]==90) and old[9]==0 and old[10]==0,'unknown basis')
  local look=link or ctx.spec.overrides
  local k=cfg.half/look.half
  local side=old[7]==90
  local pivot=old[8]+cfg.center*old[2]-look.center*old[2]*k
  local after={link and link.mesh or ctx.mesh,old[4]*k*(look.sx or 1),old[3]*k*(look.sy or 1),old[2]*k,side and 0 or -90,side and -90 or 0,old[7],0,0,pivot}
  local row={r=r,before=old,after=after,label=cfg.emitter}
  if link then
   assert(not side and math.abs(old[8]+75)<.01 and old[2]==1 and old[3]==1 and old[4]==1,'hammer origin changed')
   row.default=meshDefault(r,cfg.material)
   -- Empty overrides: use the linked mesh surface.
  end
  list[#list+1]=row
 end
 return list
end
local function material(r)
 local m,n=nil,0
 each(prop(r,'OverrideMaterials'),function(it)m=it;n=n+1 end)
 assert(n==1,'override count changed')
 return m
end

-- FXColor: a private MID per local manager/card/system/renderer.
-- A made-up Niagara User.* material key is not a GC reference in cooked UE 5.7.
-- Use an EMPTY, hidden, non-ticking, non-colliding component on the mod manager.
-- It holds only material references, has no mesh and never draws or follows particles.
do
 local identity={Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}}
 local bank=nil
 function FX.reset() bank=nil;R46.renderers={} end
 local function rgb(v)
  if type(v)~='table' then return false end
  for i=1,3 do
   local x=v[i]
   if type(x)~='number' or x~=x or x<0 or x>1 then return false end
  end
  return v
 end
 function FX.enabled(ctx)
  return rgb(ctx.spec.overrides.FXColor)~=false
 end
 local function choose(style,part)
  local global=rgb(style.FXColor)
  if not global then return false end
  local t=style.FXOverrides
  if type(t)~='table' then return global end
  local v=t[part]
  if v==nil and (part=='CoreTrail' or part=='Slash')then v=t.Trail end
  if v==nil then return global end
  return rgb(v) -- false explicitly opts a layer out
 end
 local function pool(ctx)
  local owner=ctx.manager
  assert(valid(owner) and same(owner:GetWorld(),ctx.pawn:GetWorld()),'invalid local manager')
  if not bank or not same(bank.owner,owner) or not valid(bank.holder) then
   bank=nil
   local cl=cls('/Script/Engine.StaticMeshComponent')
   assert(valid(cl),'no material holder class')
   local node=owner:AddComponentByClass(cl,true,identity,false)
   assert(valid(node) and same(node:GetOwner(),owner),'no local material holder')
   bank={owner=owner,holder=node,items={},count=0,ready=false}
   node:SetVisibility(false,false)
   node:SetHiddenInGame(true,false)
   node:SetComponentTickEnabled(false)
   node:SetCollisionEnabled(0)
   node:SetGenerateOverlapEvents(false)
   node:SetCastShadow(false)
   assert(not valid(prop(node,'StaticMesh')) and prop(node,'bVisible')==false and node:GetCollisionEnabled()==0,'not an empty cache')
   bank.ready=true
  end
  assert(bank.ready,'material holder unavailable')
  return bank
 end
 local function apply(mid,field,color)
  if not color then return 0 end
  local key=FName(field)
  local ok,v=pcall(function()return mid:K2_GetVectorParameterValue(key)end)
  if not ok or not v then report('A46 no vector '..field,'leaving it native');return 0 end
  local hi=math.max(v.R,v.G,v.B)
  if hi<=0 or hi~=hi or hi>65504 then return 0 end
  local goal={R=hi*color[1],G=hi*color[2],B=hi*color[3],A=v.A}
  mid:SetVectorParameterValue(key,goal)
  local readback=mid:K2_GetVectorParameterValue(key)
  for _,k in ipairs({'R','G','B','A'})do
   assert(math.abs(readback[k]-goal[k])<.001,'MID channel '..field..'.'..k)
  end
  return 1
 end
 local function loaded(p)
  local o=StaticFindObject(p)
  assert(valid(o) and path(o)==p,'not resident '..p)
  return o
 end
 local function texture(mid,field,tex)
  local k=FName(field)
  mid:SetTextureParameterValue(k,tex)
  assert(same(mid:K2_GetTextureParameterValue(k),tex),'texture '..field)
 end
 local function maskCore(mid)
  -- Two C ribbon cores have CameraFade but no color, unlike their parallel rims.
  -- Keep their native ribbon geometry, timing, UV settings and source textures.
  -- Use the masked, ribbon-capable master already resident in this very C system.
  -- This is an approximation of the shading, not an edit to the shared shader.
  local p='/PBZVFXPack/VFX/A_Textures/'
  local mask=loaded(p..'T_FX_Mask_002_DQ.T_FX_Mask_002_DQ')
  local tex=loaded(p..'T_FX_Turbulence_012_DQ.T_FX_Turbulence_012_DQ')
  texture(mid,'MainTex',tex);texture(mid,'MaskTex',mask)
 end
 function FX.instance(ctx,asset,cfg,src)
  local style=ctx.spec.overrides
  local body=choose(style,cfg.part)
  local edge=cfg.part=='Body' and choose(style,'Edge') or nil
  if not body and not edge then return end
  local k=ctx.key..'/'..asset..':'..cfg.em..'.'..cfg.slot
  local b=pool(ctx)
  local slot=b.items[k]
  if slot and same(slot.src,src) and valid(slot.mid) and same(b.holder:GetMaterial(slot.i),slot.mid)then
   return slot.mid,slot.n
  end
  local core=cfg.part=='CoreTrail'
  local parent=core and loaded(ctx.spec.rule.coreTemplate) or src
  if core then
   -- This MID's parent is a different material. Pin the original too so
   -- a GC during the brief renderer refresh cannot take away our restore target.
   if b.originalIndex==nil then
    assert(b.count<384,'per-world palette capacity')
    b.originalIndex=b.count;b.count=b.count+1
   end
   if not same(b.holder:GetMaterial(b.originalIndex),src)then
    b.holder:SetMaterial(b.originalIndex,src)
    assert(same(b.holder:GetMaterial(b.originalIndex),src),'C ribbon original retention')
   end
  end
  if not slot then
   assert(b.count<384,'per-world palette capacity')
   slot={i=b.count};b.count=b.count+1;b.items[k]=slot
  end
  slot.mid=nil
  local mid=b.holder:CreateDynamicMaterialInstance(slot.i,parent,FName('None'))
  assert(valid(mid) and name(mid:GetClass())=='MaterialInstanceDynamic' and not same(mid,parent) and
   same(prop(mid,'Parent'),parent) and same(b.holder:GetMaterial(slot.i),mid),'private MID or retention failed')
  if core then maskCore(mid)end
  local changes=0
  for _,field in ipairs(cfg.mat.fields)do
   local color=body
   if cfg.part=='Body' and (field=='EdgeColor' or field=='Color_0' or field=='Color_2')then color=edge end
   changes=changes+apply(mid,field,color)
  end
  if changes==0 then return end
  -- R4.2. The emitter rewrites FresnelColor. Never chase that binding.
  -- Test only the two unbound emission gains of this private lit opening MID.
  -- This also attenuates any other light emitted by this one material.
  local f=cfinish(ctx,asset)
  if f and f.hideGoldRim==true and f.remap==false and edge and cfg.em==ctx.spec.rule.finishEmitter
   and cfg.part=='Body' and path(src):match('%.MI_FX_C2_ZuoShang_Weapon_003b$') then
   local a,b=FName('EmissiveIntensity'),FName('Emissive_Multiplier')
   local va,vb,started
   local ok,err=pcall(function()
    va=mid:K2_GetScalarParameterValue(a);vb=mid:K2_GetScalarParameterValue(b)
    assert(va==1 and vb==1,'unexpected 003b gains')
    started=true
    mid:SetScalarParameterValue(a,0.0);mid:SetScalarParameterValue(b,0.0)
    assert(mid:K2_GetScalarParameterValue(a)==0 and mid:K2_GetScalarParameterValue(b)==0,'gain readback')
   end)
   if not ok and started then
    mid:SetScalarParameterValue(a,va);mid:SetScalarParameterValue(b,vb)
    assert(mid:K2_GetScalarParameterValue(a)==va and mid:K2_GetScalarParameterValue(b)==vb,'gain restore')
   end
   report(ctx.key..'/C42/'..cfg.em,ok and '003b private gain=0/0' or ('R4.1 fallback '..tostring(err)))
  end
  slot.mid=mid;slot.src=src;slot.n=changes
  return mid,changes
 end
 function FX.get(row)
  if row.default and length46(prop(row.r,'OverrideMaterials'))==0 then return row.default end
  if row.meshSlot then return material(row.r).ExplicitMat end
  return prop(row.r,'Material')
 end
 -- Mesh renderers like DB.006/101 have zero overrides. Preserve their original
 -- Niagara-capable illusion surface across a geometry change, without touching
 -- the weapon asset. Acquire index 1 only from a verified empty array.
 function FX.bindDefault(row,mat)
  assert(valid(mat) and row.default,'missing source surface')
  local r=row.r
  local arr=prop(r,'OverrideMaterials')
  assert(length46(arr)==0,'default slot occupied')
  row.wasOverride=prop(r,'bOverrideMaterials')==true
  row.newSurface=mat
  row.arrayDirty=true
  if type(arr)=='table' then
   arr[1]={ExplicitMat=mat}
  else
   -- UE4SS TArray is 1-based. Element 1 in this *empty* reflected array
   -- is initialized by its normal property accessor. No native memory access.
   local entry=arr[1]
   assert(entry and length46(arr)==1,'no reflected material slot')
   entry.ExplicitMat=mat
  end
  assert(same(material(r).ExplicitMat,mat),'explicit material readback')
  if not row.wasOverride then
   row.flagDirty=true
   r:SetPropertyValue('bOverrideMaterials',true)
  end
  assert(prop(r,'bOverrideMaterials')==true,'override disabled')
 end
 function FX.dropDefault(row)
  if not row.arrayDirty and not row.flagDirty then return end
  if not valid(row.r)then row.arrayDirty=false;row.flagDirty=false;return end
  local arr=prop(row.r,'OverrideMaterials')
  local n=length46(arr)
  if n>0 then
   local now=n==1 and material(row.r).ExplicitMat
   if n~=1 or (valid(now) and not same(now,row.newSurface)) then
    report('external slot '..row.label,'left intact')
    row.arrayDirty=false;row.flagDirty=false;return
   end
  end
  if row.flagDirty then
   row.r:SetPropertyValue('bOverrideMaterials',false)
   assert(prop(row.r,'bOverrideMaterials')==false,'restore override flag')
   row.flagDirty=false
  end
  if n==1 then
   if type(arr)=='table' then arr[1]=nil else arr:Empty()end
  end
  assert(length46(prop(row.r,'OverrideMaterials'))==0,'restore empty override array')
  row.arrayDirty=false
 end
 function FX.set(row,mat)
  assert(valid(mat),'invalid material')
  if row.meshSlot then material(row.r).ExplicitMat=mat
  else row.r:SetPropertyValue('Material',mat)end
  assert(same(FX.get(row),mat),'material readback '..row.label)
 end
 local function extra(asset,cfg)
  local r=renderer46(asset,cfg.em,cfg.slot,cfg.alias,not cfg.geometry and cfg.mat.path or nil)
  local row={r=r,label=cfg.em,meshSlot=cfg.geometry~=nil}
  if cfg.geometry then
   local n=0
   each(prop(r,'Meshes'),function(item)
    n=n+1
    assert(equal(path(item.Mesh),cfg.geometries[n]),'unexpected mesh item '..n)
   end)
   assert(n==#cfg.geometries,'mesh count changed')
   if cfg.source=='mesh' then row.default=meshDefault(r,cfg.mat.path)
   else assert(prop(r,'bOverrideMaterials')==true,'missing override flag') end
  end
  return row
 end
 -- Only GPU001 binds native Emitter.PE_FresnelCol every frame. Its private
 -- masked material receives the source overrides, but *doesn't shade* from that
 -- binding. Read its envelope into an unbound channel, never fight Niagara.
 local function setupPulse(ctx,src,base)
  local style=ctx.spec.overrides
  local edge,body=choose(style,'Edge'),choose(style,'Body')
  if not edge or not body then return end
  local b=pool(ctx)
  local slot=b.pulse
  if slot and slot.key==ctx.key and same(slot.src,src) and valid(slot.mid)
   and same(b.holder:GetMaterial(slot.i),slot.mid) then
   slot.mid:SetVectorParameterValue(FName('Main_Color'),slot.base)
   slot.prev=0
   return slot
  end
  local p='/PBZVFXPack/VFX/A_Textures/'
  local mask=loaded(p..'T_FX_Mask_001_HQ.T_FX_Mask_001_HQ')
  local tex=loaded(p..'T_FX_Turbulence_012_DQ.T_FX_Turbulence_012_DQ')
  local parent=loaded(ctx.spec.rule.coreTemplate)
  if not slot then
   assert(b.count<384,'C material capacity')
   slot={i=b.count};b.count=b.count+1;b.pulse=slot
  end
  slot.mid=nil
  local m=b.holder:CreateDynamicMaterialInstance(slot.i,parent,FName('None'))
  assert(valid(m) and name(m:GetClass())=='MaterialInstanceDynamic' and same(prop(m,'Parent'),parent)
   and not same(m,parent) and same(b.holder:GetMaterial(slot.i),m),'C private material')
  -- 003b supplies the mask, texture coordinates, channel selection and dissolve.
  -- Copy original overrides only on construction, never during the live pulse.
  m:CopyParameterOverrides(src)
  texture(m,'MainTex',tex);texture(m,'MaskTex',mask)
  m:SetScalarParameterValue(FName('UseFresnel'),1.0)
  m:SetScalarParameterValue(FName('Turbulence_Strength_U'),0.0)
  m:SetScalarParameterValue(FName('Turbulence_Strength_V'),0.0)
  assert(math.abs(m:K2_GetScalarParameterValue(FName('Dissolve_Position'))+.1)<.001 and
   math.abs(m:K2_GetVectorParameterValue(FName('MaskChannel')).G-1)<.001,'C mask copy')
  local init
  for _,field in ipairs({'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2','EdgeColor'}) do
   local key=FName(field)
   local v=base:K2_GetVectorParameterValue(key)
   local value={R=v.R,G=v.G,B=v.B,A=v.A}
   m:SetVectorParameterValue(key,value)
   if field=='Main_Color' then init=value end
  end
  assert(math.abs(m:K2_GetVectorParameterValue(FName('Main_Color')).G-init.G)<.001,'C base color')
  slot.mid=m;slot.src=src;slot.key=ctx.key;slot.base=init;slot.edge=edge;slot.prev=0
  return slot
 end
 function FX.pulse(s)
  local t=s.pulse
  if not t then return end
  local ok,why=pcall(function()
   assert(valid(t.mid) and bank and same(bank.owner,s.ctx.manager) and valid(bank.holder)
    and same(bank.holder:GetMaterial(t.i),t.mid),'C pulse holder')
   local v=t.mid:K2_GetVectorParameterValue(FName('FresnelColor'))
   local n=math.max(v.R,v.G,v.B)*math.max(0,math.min(1,v.A))
   if n~=n or n<0 or n>65504 then return end
   n=math.min(n,15)
   s.peak=math.max(s.peak,n);s.last=n
   if math.abs(n-t.prev)<.002 then return end
   local a,e=t.base,t.edge
   t.mid:SetVectorParameterValue(FName('Main_Color'),{R=a.R+e[1]*n,G=a.G+e[2]*n,B=a.B+e[3]*n,A=a.A})
   t.prev=n;s.writes=s.writes+1
  end)
  if not ok then s.pulse=nil;report('C pulse stopped',why)end
 end
 function FX.prepare(ctx,asset,list)
  if not FX.enabled(ctx) then return end
  local byName={}
  for _,row in ipairs(list)do byName[row.label]=row;row.meshSlot=true end
  for _,cfg in ipairs(ctx.spec.rule.colors[asset] or {})do
   local ok,err=pcall(function()
    if not choose(ctx.spec.overrides,cfg.part) and not (cfg.part=='Body' and choose(ctx.spec.overrides,'Edge'))then return end
    local row=byName[cfg.em] or extra(asset,cfg)
    local src=FX.get(row)
    assert(equal(path(src),cfg.mat.path),'native material differs '..path(src))
    local mid,n=FX.instance(ctx,asset,cfg,src)
    if mid then
     local f=cfinish(ctx,asset)
     if f and f.remap==true and cfg.em==ctx.spec.rule.finishEmitter then
      local ok,pulse=pcall(setupPulse,ctx,src,mid)
      if ok and pulse then row.pulse=pulse;mid=pulse.mid
      elseif not ok then report('C pulse fallback',pulse)end
     end
     row.mat=src;row.mid=mid;row.part=cfg.part;row.changes=n
     if not byName[cfg.em]then list[#list+1]=row end
    else report('FX skip '..cfg.em,cfg.mat.path..' no live color')end
   end)
   if not ok then report('FX fallback '..asset..'/'..cfg.em,err)end
  end
 end
end


-- Release independently; a failed color restore must not strand a sword mesh.
local function restore(asset)
 local list=leases[asset]
 if not list then return true end
 local done=true
 for _,row in ipairs(list)do
  if row.arrayDirty or row.flagDirty then
   local ok,why=pcall(FX.dropDefault,row)
   if not ok then done=false;report('RESTORE surface '..row.label,why) end
  end
  if row.matDirty then
   local ok,why=pcall(function()
    if not valid(row.r)then return end
    local now=FX.get(row)
    if same(now,row.mid)then FX.set(row,row.mat)
    elseif not same(now,row.mat)then report('external material '..row.label,'left intact')end
   end)
   if ok then row.matDirty=false else done=false;report('RESTORE material '..row.label,why)end
  end
  if row.dirty then
   local ok,why=pcall(function()
    if not valid(row.r)then return end
    local m=single(row.r).Mesh
    if same(m,row.after[1])then write(row.r,row.before)
    elseif same(m,row.before[1])then check(row.r,row.before)
    else report('external mesh '..row.label,'left intact')end
   end)
   if ok then row.dirty=false else done=false;report('RESTORE mesh '..row.label,why)end
  end
 end
 if done then leases[asset]=nil;report('restored '..asset,#list)end
 return done
end
local function drain()
 for k in pairs(leases)do restore(k)end
end
local function cnote(s,msg)
 -- One report per phase/card/world; no per-cast object addresses in normal play.
 report('C4 '..s.key..' '..(msg:match('^%w+') or 'event'),msg)
end
local primed={}
-- LinkedVisuals: only the two local FlyingHammer classes. Never refresh the live projectile.
do
 local function source(s)
  return valid(s.c) and valid(s.host) and valid(s.bullet) and same(s.c:GetWorld(),s.world)
   and same(s.c:GetOwner(),s.host) and same(prop(s.c,'Asset'),s.system)
   and same(s.c:GetAttachParent(),s.parent) and same(unwrap(prop(s.bullet,'BulletOwnerAvatar')),s.pawn)
 end
 local function live(s)
  return source(s) and isLocalBullet(s.bullet,s.pawn) and s.c:IsActive()
   and prop(s.c,'bVisible')==true and prop(s.c,'bRenderingEnabled')~=false
   and valid(s.parent) and same(s.parent:GetOwner(),s.bullet)
   and s.c:GetAttachSocketName():ToString()==s.socket
 end
 local function ready(s)
  local n=s.node
  return live(s) and valid(s.holder) and valid(n) and same(n:GetOwner(),s.holder)
   and same(n:GetWorld(),s.world) and R46.id(n:GetAttachParent())==s.parentId
   and n:GetAttachSocketName():ToString()==s.socket and same(prop(n,'Asset'),s.system)
   and n:IsActive() and n:IsVisible() and prop(n,'bHiddenInGame')~=true
 end
 function FX.dropHammer(s)
  if s.retired and FX.dropHammer(s.retired) then s.retired=nil end
  -- Keep a tombstone until the original disappears: a failed/cancelled copy
  -- must never be restarted on each sample. Only undo our own hide on that owner.
  s.spent=true
  local ok,why=pcall(function()
   if s.hidden and source(s) and prop(s.c,'bHiddenInGame')==true then
    s.c:SetHiddenInGame(false,false)
    assert(prop(s.c,'bHiddenInGame')==false,'visibility restore')
   end
   s.hidden=false
  end)
  if not ok then report('LinkedVisuals unhide '..s.role,why)end
  local done,msg=pcall(function()
   if valid(s.holder) and same(s.holder:GetWorld(),s.world) then s.holder:K2_DestroyActor()end
   s.holder=nil;s.node=nil
  end)
  if not done then report('LinkedVisuals remove '..s.role,msg)end
  return ok and done
 end
 local function prepare(s,old)
  assert(live(s) and prop(s.c,'bHiddenInGame')==(old~=nil),'source hidden or changed')
  local ac,nc=cls('/Script/Engine.Actor'),cls('/Script/Niagara.NiagaraComponent')
  assert(valid(ac) and valid(nc),'component classes')
  local c=s.c
  s.holder=s.world:SpawnActor(ac,c:K2_GetComponentLocation(),{Pitch=0,Yaw=0,Roll=0})
  local h=s.holder
  assert(valid(h) and same(h:GetWorld(),s.world),'visual owner')
  -- A sibling is important: even non-propagating SetHiddenInGame dirties
  -- render states of attached children. Never parent the copy to the original.
  local xf=c:GetRelativeTransform()
  local a,b,d=xf.Translation,xf.Rotation,xf.Scale3D
  -- Copy out of the UFunction return storage before making more calls.
  local rel={Translation={X=a.X,Y=a.Y,Z=a.Z},Rotation={X=b.X,Y=b.Y,Z=b.Z,W=b.W},Scale3D={X=d.X,Y=d.Y,Z=d.Z}}
  assert(math.abs(d.X*d.Y*d.Z)>1e-9 and math.abs(b.X*b.X+b.Y*b.Y+b.Z*b.Z+b.W*b.W-1)<.01,'invalid relative transform')
  local n=h:AddComponentByClass(nc,true,rel,true)
  s.node=n
  assert(valid(n) and same(n:GetOwner(),h) and not n:IsActive(),'non-deferred component')
  n:SetAutoActivate(true);n:SetAutoDestroy(false)
  n:SetCollisionEnabled(0);n:SetGenerateOverlapEvents(false)
  return rel
 end
 local function bind(s)
  local n,c=s.node,s.c
  local bridged=rt:invoke('PBZ_BindSummon',n,c,s.parent,s.system)
  if not bridged then
   n:SetAsset(s.system,true)
   n:SetRandomSeedOffset(c:GetRandomSeedOffset())
  end
  assert(same(prop(n,'Asset'),s.system) and not n:IsActive(),'asset binding')
  for _,key in ipairs({'UE_EjectionTime','UE_Speed'}) do
   local name,out=FName('User.'..key),{}
   local ok,v=pcall(function()return c:GetVariableFloat(name,out)end)
   if ok and out.bIsValid~=false and type(v)=='number' and math.abs(v)<1e7 and (out.bIsValid or v~=0) then
    n:SetVariableFloat(name,v)
   end
  end
  if not bridged then assert(n:K2_AttachToComponent(s.parent,c:GetAttachSocketName(),0,0,0,false),'manual attach')end
  assert(same(n:GetAttachParent(),s.parent) and not n:IsActive(),'deferred sibling')
 end
 function FX.watchHammer(s)
  if s.spent then
   if s.hidden or s.holder then FX.dropHammer(s) end
   return
  end
  local ok,v=pcall(ready,s)
  if not ok or not v or not prop(s.c,'bHiddenInGame') then FX.dropHammer(s) end
 end
 function FX.hammer(ctx,asset,group,now)
  for k,t in pairs(group)do
   local old=t.replaceHammer
   if not slots[k] or (old and old==slots[k]) then
    local c=t.c
    local s={hammer=true,asset=asset,role=t.role,system=prop(c,'Asset'),c=c,key=ctx.key,
     bullet=t.actor,host=c:GetOwner(),pawn=ctx.pawn,world=ctx.pawn:GetWorld(),ownerId=R46.id(c:GetOwner()),
     parent=t.parent,parentId=R46.id(t.parent),socket=c:GetAttachSocketName():ToString(),signature=t.signature}
    if not old then slots[k]=s else old.refitAt=nil end
    local ok,e=pcall(function()
     if old then
      assert(old.hidden and not old.spent and same(old.c,c) and ready(old),'old visual changed')
     end
     assert(t.link and not leases[asset],'link unavailable')
     local list=stage(ctx,asset,t.link)
     local row=list[1]
     assert(#list==1 and valid(t.link.mesh:GetMaterial(0)),'hammer surface missing')
     local rel=prepare(s,old)
     check(row.r,row.before)
     leases[asset]=list;row.dirty=true;write(row.r,row.after)
     -- Bind *after* staging: a cold system can sample its mesh during SetAsset.
     bind(s)
     s.holder:FinishAddComponent(s.node,true,rel)
     assert(restore(asset),'restore pending')
     check(row.r,row.before)
     s.late=valid(s.node) and not s.node:IsActive()
     assert(ready(s) and prop(c,'bHiddenInGame')==(old~=nil),'visual unavailable')
     if old then
      -- Transfer the existing hide only after the replacement is live.
      assert(ready(old) and old.hidden and slots[k]==old,'stale owner')
      old.hidden=false;s.hidden=true;slots[k]=s
     else
      s.hidden=true
      if not rt:invoke('PBZ_CommitSibling',s.node,c,s.parent) then c:SetHiddenInGame(true,false) end
      assert(prop(c,'bHiddenInGame')==true and ready(s),'visibility check')
     end
    end)
    if not ok then
     local clean=restore(asset)
     local removed=FX.dropHammer(s)
     if old then report('Hammer2 retained '..s.role,e);return end
     if clean and removed and s.late and not t.second then
      s.tryAt=now+.04;s.stopAt=now+.24
     end
     report('LinkedVisuals native '..s.role,e);return
    end
    local key='hammer:'..asset
    if old then
     primed[key]=true
     if not FX.dropHammer(old) and old.holder then s.retired=old end
     report('Hammer2 swap '..s.role,path(t.link.mesh))
    elseif not primed[key] then
     s.refitAt=now+.06;s.deadline=now+.25
    end
    report('LinkedVisuals '..s.role,path(t.link.mesh))
   end
  end
 end
end
local function release(s)
 if s.hammer then return FX.dropHammer(s) end
 if s.ticket then return end
 if s.bullet and not isLocalBullet(s.bullet,s.pawn)then return end
 if s.role=='A3Stab' then return end -- no writes into pooled location objects
 if not s.bullet and s.role=='A5Wave' and (not valid(s.c) or not valid(s.c:GetOwner()) or not same(unwrap(prop(s.c:GetOwner(),'BulletOwnerAvatar')),s.pawn)) then return end
 if s.finish and not owned(s) then return end
 -- No changes to a pooled object if it now belongs to a different actor.
 if not valid(s.c) or not same(prop(s.c,'Asset'),s.system) or not valid(s.original)then return end
 local actor=s.c:GetOwner()
 if (valid(actor) and id(actor) or '')~=s.ownerId then return end
 if (s.role=='Aim' or s.role=='Shoot') and not same(unwrap(prop(actor,'BulletOwnerAvatar')),s.pawn) then return end
 local p=s.c:GetAttachParent()
 if (valid(p) and id(p) or '')~=s.parentId then return end
 s.c:SetVariableStaticMesh(FName(signal),s.original)
 return true
end
local function forget(k,s,why,now,noRestore)
 local ok,e=true,false
 if not noRestore then ok,e=pcall(release,s) end
 if s.finish then
  local dt=s.tailAt and now and math.max(0,now-s.tailAt)*1000 or -1
  cnote(s,string.format('end=%s tailMs=%.0f original=%s peak=%.3f last=%.3f writes=%d',
   why or 'clear',dt,tostring(ok and e==true),s.peak,s.last,s.writes))
 end
 if not ok then report('release '..s.role,e)end
 slots[k]=nil
end
local function clear()
 attack=nil
 drain()
 for k,s in pairs(slots)do forget(k,s)end
end
-- C43: the initial native refresh may be superseded during system initialization.
-- Retry only on live, independently re-admitted instances, never on a retained tail.


local function attach(ctx,asset,group,now)
 local _,first=next(group)
 if ctx.spec.rule.links[asset] then return FX.hammer(ctx,asset,group,now) end
 local list=stage(ctx,asset,nil)
 local count=#list
 -- Build material instances before changing any renderer. A missing layer is
 -- local to that layer, never an excuse for proxy creation or mesh loss.
 FX.prepare(ctx,asset,list)
 if ctx.key==swordId and asset==ctx.spec.rule.finishAsset then
  local ok,mat=pcall(function()return ctx.mesh:GetMaterial(0)end)
  if ok and valid(mat) then
   for _,row in ipairs(list)do
    if row.label=='PE_Tip_GPU001_0' or row.label=='PE_Tip_GPU_0' then
     row.meshSlot=true
     local found,orig=pcall(FX.get,row)
     if found and valid(orig) and equal(path(orig),'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_003b.MI_FX_C2_ZuoShang_Weapon_003b') then
      row.mat=orig;row.mid=mat;row.changes=0
      report('LinkedVisuals C '..row.label,path(mat))
     end
    end
   end
  end
 end
 if #list==0 then backoff[asset]=now+.4;return end
 -- The refresh is independent of any user mesh binding; material-only systems
 -- use the current local profile's mesh for the recache signal, not a mesh slot.
 local refreshMesh=ctx.mesh
 assert(valid(refreshMesh),'no live mesh')
 local original=count>0 and list[1].before[1] or ctx.mesh
 local changed,params,cores,pulse=0,0,0,nil
 leases[asset]=list
 for _,row in ipairs(list)do
  if row.default and (row.keep or row.mid) then
   local ok,why=pcall(FX.bindDefault,row,row.mid or row.default)
   if not ok then
    FX.dropDefault(row)
    if row.keep then error(why)end
    report('surface fallback '..asset..'/'..row.label,why)
   elseif row.mid then changed=changed+1;params=params+row.changes end
  end
  if row.before then
   row.dirty=true;write(row.r,row.after)
   report(ctx.key..'/'..row.label,'slot readback OK '..path(row.after[1]))
  end
  if row.mid and not row.default then
   local ok,why=pcall(function()
    assert(same(FX.get(row),row.mat),'material changed before commit')
    row.matDirty=true;FX.set(row,row.mid)
   end)
   if ok then
    changed=changed+1;params=params+row.changes
    if row.pulse then pulse=row.pulse end
    if row.part=='CoreTrail' then cores=cores+1 end
   else
    if row.matDirty and same(FX.get(row),row.mid) then FX.set(row,row.mat)end
    row.matDirty=false
    report('FX write fallback '..row.label,why)
   end
  end
 end
 if changed==0 and count==0 then restore(asset);backoff[asset]=now+.4;return end
 for k,t in pairs(group)do
  if not slots[k] then
   local owner=t.c:GetOwner()
   slots[k]={key=ctx.key,pawn=ctx.pawn,asset=asset,system=prop(t.c,'Asset'),c=t.c,original=original,role=t.role,bullet=t.actor,signature=t.signature,ticket=t.ticket,
    ownerId=valid(owner) and id(owner) or '',parentId=valid(t.parent) and id(t.parent) or ''}
   local f=cfinish(ctx,asset)
   if ctx.key==swordId and asset==ctx.spec.rule.finishAsset and t.role=='Array' and not primed[ctx.key] then
    local s=slots[k]
    s.coldHong=true;s.coldAt=now;s.pass=0;s.cid=k
    s.ctx=ctx;s.parent=t.parent;s.actor=owner;s.world=ctx.pawn:GetWorld()
   end
   if f and t.role=='Array' then
    local s=slots[k]
    s.finish=math.min(1.5,math.max(0,tonumber(f.tailSeconds) or 0))
    s.ctx=ctx;s.parent=t.parent;s.actor=owner;s.world=ctx.pawn:GetWorld()
    if ctx.spec.overrides.refreshOnFirst==true and not primed[ctx.key] then
     s.coldAt=now;s.pass=0
    end
    s.cid=k;s.pulse=pulse;s.writes=0;s.peak=0;s.last=0
    cnote(s,'start pulse='..tostring(pulse~=nil)..' limit='..s.finish)
   end
   local key=signal
   if ctx.spec.overrides.refreshOnFirst==true and (t.role=='Slash2' or t.role=='A3Stab' or t.role=='A5Wave') then
    -- Pooled components can already contain the previous value. Use a
    -- dedicated refresh tag on the first A44 activation, distinct from C.
    key=signal..'A44'
    if t.role=='A5Wave' then
     report('A44 wave',name(t.c:GetOwner())..' parent='..name(t.parent)..' MID='..changed)
    end
   end
   if key==signal and ctx.spec.rule.route[asset] and not ctx.spec.rule.route[asset].dedicated and t.role~='Left' then key=signal..'FX46' end
   local channel=FName(key)
   if not rt:invoke('PBZ_RefreshMesh',t.c,channel,refreshMesh) then t.c:SetVariableStaticMesh(channel,refreshMesh) end
   report(ctx.key..'/'..t.role,'requested native renderer recache; slots='..count)
  elseif t.recheck and slots[k]==t.recheck then
   local old=t.recheck
   if owned(old) and same(old.c,t.c) and t.c:IsActive() then
    old.pass=old.pass+1
    -- A distinct user parameter avoids an identical value being treated as unchanged.
    local channel=FName(signal..old.pass)
    if not rt:invoke('PBZ_RefreshMesh',t.c,channel,ctx.mesh) then t.c:SetVariableStaticMesh(channel,ctx.mesh) end
    cnote(old,string.format('C43 retry=%d age=%.3f MID=%d mesh=%d',old.pass,now-old.coldAt,changed,count))
    if old.pass>=2 then
     if count==2 and ((old.coldHong and changed==2) or changed==#ctx.spec.rule.colors[asset]) then primed[ctx.key]=true end
     old.coldAt=nil
    end
   end
  end
 end
 if FX.enabled(ctx) then
  report(ctx.key..'/FXColor/'..first.role..'/'..changed,'MID='..changed..'/'..#(ctx.spec.rule.colors[asset] or {})..' fields='..params..' core='..cores)
 end
end


local function reconcile(ctx,targets,now,retained)
 local groups,seen,needed={},{},{}
 for _,t in ipairs(targets)do
  local k=id(t.c)
  seen[k]=t
  groups[t.asset]=groups[t.asset] or {};groups[t.asset][k]=t
 end
 for k,s in pairs(slots)do
  local t=seen[k]
  if s.finish and retained and retained[k]==s then
   if not s.tailAt then
    s.tailAt=now
    cnote(s,string.format('tail keep=local last=%.3f',s.last))
   end
   if now<s.tailAt or now-s.tailAt>=s.finish then
    forget(k,s,'limit',now)
   else FX.pulse(s) end
  elseif not t or s.key~=ctx.key or s.asset~=t.asset or not same(s.system,prop(t.c,'Asset')) or
   s.role~=t.role or s.signature~=t.signature or (s.bullet and not same(s.bullet,t.actor))
   or s.ownerId~=R46.id(t.c:GetOwner()) or (valid(t.parent) and id(t.parent) or '')~=s.parentId or
   (s.finish and (not matches(s,ctx) or not same(s.actor,t.c:GetOwner()))) then
   forget(k,s,s.key~=ctx.key and 'card' or 'inactive-or-left',now)
  elseif s.hammer then
   FX.watchHammer(s)
   if not s.spent and s.refitAt and now>=s.refitAt and now<=s.deadline
    and same(s.c,t.c) and t.link and s.hidden and valid(s.node) then
    t.replaceHammer=s
   end
   if s.tryAt and now>=s.tryAt and now<=s.stopAt and not s.hidden and not s.holder then
    -- Re-enter the full census; never replay a healthy or completed proxy.
    t.second=true;slots[k]=nil
   end
  elseif s.coldHong and s.coldAt then
   local age=now-s.coldAt
   if not matches(s,ctx) or not same(s.c,t.c) or age<0 or age>.65 then s.coldAt=nil
   elseif age>=(s.pass==0 and .08 or .24) then t.recheck=s end
  elseif s.finish and s.tailAt then
   -- The pool can hand the same component to the next cast. Re-run admission
   -- and the foreign-user veto; don't flash the native sword in between.
   forget(k,s,'new-cast',now,true)
  elseif s.finish then
   FX.pulse(s)
   if s.coldAt and same(t.c,s.c) and not primed[s.key] then
    local age=now-s.coldAt
    if age<0 or age>.65 then s.coldAt=nil
    elseif age>=(s.pass==0 and .10 or .32) then t.recheck=s end
   end
  end
 end
 for k,t in pairs(seen)do
  if (not slots[k] or t.recheck or t.replaceHammer) and not leases[t.asset] and (backoff[t.asset] or 0)<=now then
   local system=prop(t.c,'Asset')
   if valid(system)then needed[id(system)]=t.asset end
  end
 end
 if not next(needed)then return end
 -- One world census per activation batch, not per renderer/particle. Compare
 -- asset addresses first: IsActive is a UFunction; avoid it for unrelated FX.
 local active,other,own={},{},{}
 for _,t in pairs(seen)do
  local s=t.replaceHammer
  if s then own[id(s.node)]=s end
 end
 local all=FindAllOf('NiagaraComponent')
 if not all then
  for _,a in pairs(needed)do backoff[a]=now+1 end
  report('guard','no component census');return
 end
 each(all,function(c)
  if not valid(c)then return end
  local system=prop(c,'Asset')
  local a=valid(system) and needed[id(system)]
  if a and c:IsActive()then
   local k=id(c)
   local s=own[k]
   if groups[a][k] and same(groups[a][k].c,c)then active[k]=true
   elseif not (s and s.asset==a and same(s.node,c) and same(c:GetOwner(),s.holder)) then other[a]=true end
  end
 end)
 for _,a in pairs(needed)do
  for k in pairs(groups[a])do if not active[k]then other[a]=true end end
  if other[a]then
   report('veto '..a,'foreign/unclassified user; native retained');backoff[a]=now+.75
  else
   local ok,e=pcall(attach,ctx,a,groups[a],now)
   if not ok then
    restore(a)
    for k,s in pairs(slots)do if s.asset==a then forget(k,s) end end
    backoff[a]=now+2;report('native fallback '..a,e)
   end
  end
 end
end



-- Event gates are arm-on-card and otherwise inert. No renderer edits in hooks.
-- A location ticket lasts one work queue only. Camera proximity is never proof.
local registered=false
R46.actors={};R46.byClass={}
for _,r in pairs(rule46.route)do
 for k in pairs(r.actors)do R46.actors[k:lower()]=true end
end
for cl in pairs(rule46.projectiles)do R46.byClass[cl:lower()]=cl end
function R46.id(x)return valid(x) and id(x) or '' end
local function playerActor(a,r,o)
 if not valid(o)then return end
 local cl=path(o:GetClass())
 if (cl:find('/Mobs/',1,true) or cl:find('/Monster/',1,true)) and not a.motion then return end
 if not R46.actors[cl:lower()] and not (r.particle and cl:lower():find('particlebullet',1,true)) then return end
 if (contains46(r,cl) or r.particle) and isLocalBullet(o,a.pawn)then return o end
end
local function routeSpawn(a,mode,ret,src,sys)
 local system=unwrap(sys)
 if not valid(system) or not R46.byName[name(system):lower()] then return end
 local key=canon(system);local r=a.rule.route[key]
 if not r or r.linked or r.dedicated and r.role~='Slash3' then return end
 local c,source=unwrap(ret),unwrap(src)
 if not valid(source) or not valid(c) or not same(prop(c,'Asset'),system)
  or not same(c:GetWorld(),a.pawn:GetWorld()) or #a.tickets>=16 then return end
 local owner,parent=c:GetOwner(),c:GetAttachParent()
 local bullet,proved
 if mode=='location' then
  local keyName=name(source):gsub('_%d+$','')
  if r.actions[keyName] then
   proved=same(source:GetAvatarActor(),a.pawn)
  else
   bullet=playerActor(a,r,source)
   proved=bullet~=nil
  end
 else
  if mode=='attach' and not same(source,parent)then return end
  if not same(source,a.body) and not same(source,a.src) then
   local ok,o=pcall(function()return source:GetOwner()end)
   if ok then bullet=playerActor(a,r,o) end
   if not bullet then bullet=playerActor(a,r,source)end
   proved=bullet~=nil
  elseif same(parent,source) then
   local socket=c:GetAttachSocketName():ToString():lower()
   proved=r.sockets[socket] or (r.role=='Slash3' and same(source,a.src) and (socket=='none' or socket=='root'))
  end
 end
 if not proved then return end
 if r.left and (same(parent,a.body) and c:GetAttachSocketName():ToString():lower()=='weapon_l') then return end
 if not valid(owner) or not (same(owner,bullet) or same(owner,a.pawn) or same(owner,a.weapon)
  or owner:IsA(cls('/Script/Engine.WorldSettings'))) then return end
 -- Never classify a detached shot by a foreign attachment, even for a local call.
 if valid(parent) and not (same(parent,a.src) or same(parent,a.body) or same(parent,a.root)
  or (bullet and same(parent:GetOwner(),bullet)))then return end
 a.tickets[#a.tickets+1]={c=c,system=system,owner=R46.id(owner),parent=R46.id(parent),at=os.clock(),role=r.role,actor=bullet}
end
local function arm(ctx,mt)
 local lower=mt:lower()
 ctx.jinMotion=lower:find('summon_jingua',1,true)~=nil
 ctx.fxMotion=lower:find('ziming',1,true)~=nil or lower:find('tang',1,true)~=nil or lower:find('perfectdodge',1,true)~=nil
 if not FX.enabled(ctx) then attack=nil;return end
 if not attack or attack.key~=ctx.key or not same(ctx.pawn,attack.pawn) or not same(ctx.source,attack.src) then
  attack={key=ctx.key,pawn=ctx.pawn,weapon=ctx.weapon,body=ctx.body,src=ctx.source,root=ctx.pawn:K2_GetRootComponent(),rule=ctx.spec.rule,tickets={}}
 end
 attack.motion=ctx.fxMotion
 if registered then return end
 registered=true
 local function tap(api,kind,parse)
  local ok,h=rt:hook(api,function(...)
   if not attack or attack.busy then return end
   local a=attack
   a.busy=true
   local good,why=pcall(parse,a,...)
   a.busy=nil
   if not good then report('A46 skip '..kind,why)end
  end)
  if not ok or h==false then report('A46 unavailable '..kind,h)end
 end
 local fn='/Script/Niagara.NiagaraFunctionLibrary:'
 tap(fn..'SpawnSystemAttached','attached',function(a,_,ret,sys,src)
  routeSpawn(a,'attach',ret,src,sys)
 end)
 -- Bullet-event FX may pass a World instead of a component. Reject World-only calls.
 tap('/Script/SGameUtils.EffectUtils:SpawnEffectsUniversal','universal',function(a,_,sys,_,source,_,_,_,out)
  routeSpawn(a,'universal',out,source,sys)
 end)
 tap(fn..'SpawnSystemAtLocation','location',function(a,_,ret,world,sys)
  routeSpawn(a,'location',ret,world,sys)
 end)
end
-- Resolve only the selected player's systems, at most one per sample.
-- No particles, shared writes or forced refresh during preload.
local function warmHong(ctx)
 if ctx.key~=swordId or type(LoadAsset)~='function' then return end
 local rule=ctx.spec.rule
 local function once(asset)
  if primed[asset] then return false end
  primed[asset]=true
  local ok,v=pcall(function()
   local n=StaticFindObject(asset)
   if valid(n) then return n end
   return LoadAsset(asset)
  end)
  report('FirstCast '..asset,ok and valid(v) and 'resident' or 'defer to cast')
  return true
 end
 if once(rule.finishAsset) then return end
 for asset in pairs(rule.links)do
  if not primed[asset] and pick(ctx,asset) and once(asset) then return end
 end
end
local function run()
 drain()
 if next(leases) then return 0 end
 local gs,p=rt.frame.gs,rt.frame.pawn
 local body=prop(p,'Mesh')
 if not valid(body)then clear();return 6 end
 local ctx=current(p,body)
 if not ctx then clear();backoff={};return 6 end
 local ai=body:GetAnimInstance()
 local mt=valid(ai) and name(ai:GetCurrentActiveMontage()) or ''
 if not reports[ctx.key] then report(ctx.key,ctx.onlyLink and 'linked visual standby' or 'active '..path(ctx.mesh)) end
 arm(ctx,mt)
 local targets,retained=collect(ctx,mt)
 reconcile(ctx,targets,gs:GetTimeSeconds(p),retained)
 if not next(leases) and not next(slots) and #targets==0 then warmHong(ctx) end
end
local function drop()
 -- Post-only world changes must not dereference old handles. The shared hooks stay registered.
 primed={};attack=nil;FX.reset()
 leases={};backoff={};classes={};slots={};reports={}
end
return {version='A46/LinkedVisuals',run=run,drain=drain,needsDrain=function()return next(leases)~=nil end,release=clear,drop=drop}
