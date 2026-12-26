-- PBZ | MiaoShouFeiDao / extension (visuals only).
-- No input binding, inventory writes, weapon socket adjustments or shared asset edits.
-- R5: player-held bullets, both clone hands, and the two flight classes.
local rt=...
local target='MiaoShouFeiDao'
local cfg=rt.load('Bindings.lua').projectile
local key,profile,model,finish=cfg.id,cfg.da,cfg.mesh,cfg.material
assert(key and key~='' and profile and model and finish,'configure projectile in Bindings.lua first')
local function object(root,n) return root..n..'.'..n end
local root='/PBZCombatAsset/ActorData/Players/Hun/ShaqiWeapon/'..target..'/'
local native=object('/HuaShira/Characters/Monster/FeiZei/Weapon/','FeiZei_Normal_Weapon')
local hand=object(root,'BP_ShaqiWeapon_'..target)..'_C'
local ghost=object('/PBZVFXPack/VFX/BattleFX/Weapon/MiaoShouFeiDao/Assets/','MI_FX_PhantomMode_Hun_FeiDao_001')
local routes={
 {kind='normal',class=object(root,'BP_Weapon_'..target..'_Bullet')..'_C',field='SkeletalMesh'},
 {kind='phantom',class=object(root,'BP_Weapon_'..target..'_Bullet_Phantom')..'_C',field='SkeletalMesh1'}
}
local cloneClass=object(root..'UpgradeData/','BP_MiaoShouFeiDao_Phantom')..'_C'
local cloneMesh=object('/HuaShira/Characters/Hero/Hero_Hun/','Hun_Clone')
local hands={
 {kind='cloneL',class=cloneClass,field='WeaponL',socket='weapon_l_socket'},
 {kind='cloneR',class=cloneClass,field='WeaponR',socket='weapon_r_socket'}
}
local I={Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}}
local current,known,said={},{},{}
local function say(k,s)
 if not said[k] then said[k]=true;rt:log(k..' '..tostring(s)) end
end
local function valid(o) return o and o:IsValid() end
local function addr(o) return tostring(o:GetAddress()) end
local function same(o,p) return valid(o) and valid(p) and addr(o)==addr(p) end
local function path(o) return valid(o) and o:GetFullName():match('^%S+ (.+)$') or '' end
local function get(o,k) return o:GetPropertyValue(k) end
local function unwrap(o)
 if not o then return nil end
 local ok,v=pcall(function()return o:get() end)
 if ok and v then return v end
 return o
end
local function text(s)
 if type(s)=='string' then return s end
 local ok,v=pcall(function()return s:ToString()end)
 return ok and v or ''
end
local function equal(a,b) return text(a):lower()==b:lower() end
local function each(arr,fn)
 if type(arr)=='table' then for _,v in ipairs(arr) do fn(unwrap(v)) end
 elseif arr then arr:ForEach(function(_,v)fn(unwrap(v))end) end
end
local function find(k)
 local r=known[k]
 if not valid(r) then r=StaticFindObject(k);known[k]=r end
 return r
end
local function actors(k,fn)rt.frame:actors(find(k),fn)end
local defaults={extent=27.974789,center=14.5028,yaw=90,held=true,flight=true,drop=true,hands=true}
local cachedOwner,cachedRule
local function flightRule()
 local c=rt:component()
 if not c then return defaults end
 local owner=addr(c)
 if owner==cachedOwner then return cachedRule end
 local entry=get(c,'FlightRule')
 if not valid(entry) or not equal(get(entry,'ModKey'),key) or not equal(get(entry,'TargetKey'),target) then
  say('rule','missing/mismatched; keeping native blade');return
 end
 local def={extent=get(entry,'NativeExtentZ'),center=get(entry,'NativeCenterZ'),yaw=get(entry,'RotationYaw'),
  held=get(entry,'AllowHeld')==true,hands=get(entry,'AllowCloneHands')==true,
  flight=get(entry,'AllowFlight')==true,drop=get(entry,'AllowDrop')==true}
 if not (def.extent>0.1 and def.extent<500 and math.abs(def.center)<500 and math.abs(def.yaw)<=360)then
  say('rule','outside safe range; keeping native blade');return
 end
 cachedOwner=owner;cachedRule=def
 return def
end
local function selected(p,da)
 local body=get(p,'Mesh')
 if not valid(body) or not equal(get(da,'ModId'),key) or not equal(get(da,'TargetWeaponId'),target)
    or get(da,'AllowStaticVisualReplacement')~=true then return end
 local manager,cards=rt.frame:weapon()
 if not manager then return end
 local chosen,hits=false,0
 for _,a in ipairs(cards) do
  if equal(get(a,'TargetWeaponId'),target)then hits=hits+1;chosen=same(a,da) and path(a)==profile end
 end
 if hits~=1 or not chosen then return end
 local classes,match=0,false
 each(get(da,'RequiredRuntimeClassPaths'),function(x)classes=classes+1;match=equal(x,hand) end)
 if not match or classes~=1 then return end
 local mesh,parts=nil,0
 each(get(da,'Parts'),function(part)
  parts=parts+1
  if part.SourcePartIndex_2_AF66611341250EBDFE54DCA62AB8474E==0
    and equal(part.SourceComponentName_4_A1FDD20645DC609692D1C699C974B6EB,'Weapon Mesh')
    and not valid(part.SkeletalMesh_8_9B9F6C58405C30717BE6EEB08AAB8783) then
   mesh=part.StaticMesh_6_E67D1ED344713855258852BA6189D348
  end
 end)
 if parts~=1 or path(mesh)~=model or path(mesh:GetMaterial(0))~=finish then return end
 -- Flight pivots around the native blade, not the palm. Do not copy a user's
 -- hand offset or move the trail. Native Z = [-13.471989,42.477589] cm.
 local b=mesh:GetBounds()
 local h,z=b.BoxExtent.Z,b.Origin.Z
 if not (math.abs(h-37.080227)<.1 and math.abs(z-16.163059)<.1) then return end
 return {p=p,body=body,mesh=mesh,h=h,z=z}
end
-- Resolve only for an eligible local projectile. Both paths use the same calibrated pivot.
local function fitFor(ctx,r,state)
 if not ctx.rule then
  local def=flightRule()
  if not def then return end
  local k=def.extent/ctx.h
  local half=math.rad(def.yaw)*.5
  ctx.tf={Translation={X=0,Y=0,Z=def.center-ctx.z*k},
   Rotation={X=0,Y=0,Z=math.sin(half),W=math.cos(half)},Scale3D={X=k,Y=k,Z=k}}
  ctx.rule=def
 end
 local q=ctx.rule
 if r.socket then return q.hands end
 if state=='physical' then return q.drop end
 if state=='flight' then return q.flight end
 return q.held
end
local function nativeMesh(c)
 local m=get(c,'SkinnedAsset')
 if not valid(m) then m=c:GetSkeletalMeshAsset() end
 return path(m)==native
end
local function live(a,c,old)
 return valid(c) and same(c:GetOwner(),a) and nativeMesh(c) and not get(c,'bHiddenInGame')
  and (c:IsVisible() or (old and old.muted and same(old.src,c)))
end
local function anchor(c)
 local parent=c:GetAttachParent()
 if not valid(parent) then return nil,'' end
 return parent,text(c:GetAttachSocketName()):lower()
end
local function localClone(a,p)
 return valid(a) and same(a:GetWorld(),p:GetWorld()) and path(a:GetClass())==cloneClass
  and same(unwrap(get(a,'BulletOwnerAvatar')),p)
end
local function phase(a,r,ctx,c)
 local p=ctx.p
 if not valid(a) or not same(a:GetWorld(),p:GetWorld()) or path(a:GetClass())~=r.class or get(a,'bHidden') then return end
 local who=unwrap(get(a,'BulletOwnerAvatar'))
 local mine=same(who,p)
 if r.socket then
  if not mine then return end
  local parent,socket=anchor(c)
  if socket==r.socket and same(parent,get(a,'SkeletalMesh')) and same(parent:GetOwner(),a)
   and path(get(parent,'SkinnedAsset'))==cloneMesh then return r.field end
  return
 end
 local base=a:K2_GetRootComponent()
 if not valid(base) then return end
 local parent,socket=anchor(base)
 if valid(parent) then
  if socket~='weapon_l_socket' and socket~='weapon_r_socket' then return end
  if r.kind=='normal' then
   if not same(parent,ctx.body) or not same(parent:GetOwner(),p) then return end
   if not mine and (valid(who) or not (same(a:GetOwner(),p) or same(a:GetInstigator(),p))) then return end
  else
   local emitter=parent:GetOwner()
   if not localClone(emitter,p) or not same(parent,get(emitter,'SkeletalMesh')) or (not mine and not same(who,emitter)) then return end
  end
  return socket
 end
 if not mine and not (r.kind=='phantom' and localClone(who,p)) then return end
 local status=get(a,'BulletStatus')
 if type(status)~='number' then status=a:GetStatus() end
 if status==2 then return 'flight' end
 -- The local owner check above also covers the player's phantom emitter.
 -- Only the detached, simulating SkeletalMesh1 can enter phantom physical.
 if status==3 and r.kind=='phantom' and not valid(c:GetAttachParent())
  and c:IsSimulatingPhysics(FName('None')) then return 'physical' end
 -- Normal knives can leave Root Collision and simulate on their own mesh.
 -- Require current local ownership even for first observation after an impact.
 if status==3 and r.kind=='normal' and mine and not valid(c:GetAttachParent())
  and c:IsSimulatingPhysics(FName('None')) then return 'physical' end
end
local function incoming(a,r,ctx,old)
 local c=get(a,r.field)
 if not live(a,c,old) then return end
 local state=phase(a,r,ctx,c)
 if not state then return end
 local base=a:K2_GetRootComponent()
 local extra,mat
 if r.kind~='normal' then
  mat=c:GetMaterial(0)
  if path(mat)~=ghost and (not valid(mat) or path(get(mat,'Parent'))~=ghost) then
   say('skip '..r.kind,'unrecognized phantom material');return
  end
 end
 if r.kind=='phantom' then
  local pivot=get(a,'Scene')
  if state~='physical' and (not same(c:GetAttachParent(),pivot) or not same(pivot:GetAttachParent(),base)) then return end
  local alt=get(a,'SkeletalMesh')
  if valid(alt) and not same(alt,c) and live(a,alt) and same(alt:GetAttachParent(),base) then extra=alt end
 elseif state~='physical' and not r.socket and not same(c:GetAttachParent(),base) then return end
 if not fitFor(ctx,r,state) then return end
 return {actor=a,src=c,extra=extra,mat=mat,route=r,mesh=ctx.mesh,tf=ctx.tf,changed={},phase=state}
end
-- Rewind records bVisible even if render passes are off. Mask just the held
-- renderer, never propagate to the proxy, hitbox, trail or a sibling.
local function held(s,on)
 local c=s.src
 if not valid(c) or not same(c:GetOwner(),s.actor) then return end
 if on and get(c,'bVisible')==true then
  s.muted=true;c:SetVisibility(false,false)
 elseif not on and s.muted then
  if get(c,'bVisible')==false then c:SetVisibility(true,false) end
  s.muted=false
 end
end
local function report(s)
 say('R5 '..s.route.kind..' '..s.phase,'proxy='..model..' source='..s.route.field..' nativeMain='..tostring(get(s.src,'bRenderInMainPass')))
end
local function release(s)
 pcall(held,s,false)
 rt.visual.restore(s.changed,s.actor,say)
 local n=s.node
 if n then
  local ok,e=pcall(function()
   if valid(n) and same(n:GetOwner(),s.actor) then
    n:SetVisibility(false,false)
    n:K2_DestroyComponent(s.actor)
   end
  end)
  if not ok then say('retire',e) end
 end
end
-- Phantom only: compare physical angles (q and -q represent the same rotation).
local failuresByPart={}
local function fitPhantom(s,t)
 local function delta(v,w)
  local x,y,z=v.X-w.X,v.Y-w.Y,v.Z-w.Z
  return math.sqrt(x*x+y*y+z*z)
 end
 local q,r=t.Rotation,s.tf.Rotation
 local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z+a.W*b.W end
 local den=math.sqrt(dot(q,q)*dot(r,r))
 local cosine=den>0 and math.abs(dot(q,r))/den or 0
 local angle=cosine==cosine and math.deg(2*math.acos(math.min(1,cosine))) or 180
 local pos=delta(t.Translation,s.tf.Translation)
 local sc=delta(t.Scale3D,s.tf.Scale3D)
 if pos<=0.1 and sc<=0.005 and angle<=1 and math.abs(den-1)<=0.01 then return true end
 s.fitError=string.format('phase=%s cm=%.5f deg=%.4f scale=%.6f norm=%.5f',s.phase,pos,angle,sc,den)
 return false
end

local function clear()
 failuresByPart={}
 for _,s in pairs(current) do release(s) end
 current={}
end
local function create(s,ctx)
 local a,c=s.actor,s.src
 if get(c,'bRenderInMainPass')~=true then return false end
 local cl=find('/Script/Engine.StaticMeshComponent')
 if not valid(cl) then return false end
 local n=a:AddComponentByClass(cl,true,I,false);s.node=n
 assert(valid(n) and same(n:GetOwner(),a),'proxy creation')
 local shadow=get(c,'CastShadow')==true
 local surface=s.mat or s.mesh:GetMaterial(0)
 if not rt:invoke('PBZ_BindProjectile',n,c,s.mesh,surface,shadow,ctx.h,ctx.z) then
  n:SetVisibility(false,false);n:SetComponentTickEnabled(false)
  n:SetMobility(2);n:SetCollisionEnabled(0);n:SetGenerateOverlapEvents(false);n:SetCastShadow(shadow)
  n:SetStaticMesh(s.mesh)
  if s.mat then n:SetMaterial(0,s.mat)end
  assert(n:K2_AttachToComponent(c,FName('None'),0,0,0,false),'attach')
  n:K2_SetRelativeTransform(s.tf,false,{},true)
 end
 assert(same(n:GetAttachParent(),c) and same(get(n,'StaticMesh'),s.mesh) and same(n:GetMaterial(0),surface),'projectile binding')
 assert(n:GetCollisionEnabled()==0 and get(n,'bGenerateOverlapEvents')~=true,'must be cosmetic')
 local stored=n:GetRelativeTransform()
 if s.route.kind=='normal' then
 assert(math.abs(stored.Translation.Z-s.tf.Translation.Z)<.005 and math.abs(stored.Scale3D.Z-s.tf.Scale3D.Z)<.001
  and math.abs(math.abs(stored.Rotation.Z*s.tf.Rotation.Z+stored.Rotation.W*s.tf.Rotation.W)-1)<.00004,'flight fit')
 elseif not fitPhantom(s,stored) then return false end
 assert(phase(a,s.route,ctx,c)==s.phase and live(a,c),'bullet changed owner or state')
 rt.visual.mask(s.changed,c,rt,n)
 if s.extra and get(s.extra,'bRenderInMainPass')==true then rt.visual.mask(s.changed,s.extra,rt) end
 assert(get(c,'bRenderInMainPass')==false,'native still rendering')
 held(s,s.phase~='flight' and s.phase~='physical');report(s)
 return true
end
local function keep(old,next)
 if not same(old.actor,next.actor) or not same(old.src,next.src) or old.route~=next.route
  or not same(old.mesh,next.mesh) or ((old.extra or next.extra) and not same(old.extra,next.extra))
  or ((old.mat or next.mat) and not same(old.mat,next.mat)) then return false end
 local n=old.node
 if not valid(n) or not same(n:GetOwner(),old.actor) or not same(n:GetAttachParent(),old.src)
  or not same(get(n,'StaticMesh'),old.mesh) or (not n:IsVisible() and not get(n,'bHiddenInGame')) then return false end
 for _,q in ipairs(old.changed) do if not valid(q.c) or get(q.c,q.name)~=false then return false end end
 return true
end
local function update(ctx)
 local eligible={}
 local seen={}
 local function visit(a,r)
  local k=addr(a)..':'..r.field
  if seen[k] then return end
  local old=current[k]
  local s=incoming(a,r,ctx,old);if not s then return end
  if old then
   if keep(old,s) then
    held(old,s.phase~='flight' and s.phase~='physical')
    if old.phase~=s.phase then old.phase=s.phase;report(old) end
    seen[k]=true;return
   end
   release(old);current[k]=nil
  end
  local attemptKey
  if r.kind~='normal' then
   -- Do not consume fit retries against a singular parent transform.
   local scale=s.src:K2_GetComponentScale()
   if math.min(math.abs(scale.X),math.abs(scale.Y),math.abs(scale.Z))<0.0001 then
    say('R5 defer '..r.kind,'zero source scale; waiting for nonzero scale')
    return
   end
   attemptKey=k..':'..addr(s.src)..':'..s.phase
   eligible[attemptKey]=true
   if (failuresByPart[attemptKey] or 0)>=3 then return end
  end
  local ok,attached=pcall(create,s,ctx)
  if ok and attached then
   if attemptKey and failuresByPart[attemptKey] then
    say('R5 recovered '..r.kind,'after retries='..failuresByPart[attemptKey])
    failuresByPart[attemptKey]=nil
   end
   current[k]=s;seen[k]=true
  else
   release(s)
   if attemptKey and s.fitError then
    local n=(failuresByPart[attemptKey] or 0)+1
    failuresByPart[attemptKey]=n
    say('R5 fit '..r.kind..' '..n..'/3',s.fitError..(n==3 and ' native fallback' or ' retry next tick'))
   elseif not ok then say('R5 reject '..r.kind,attached) end
  end
 end
 local function guarded(a,r)
  local ok,e=pcall(visit,a,r)
  if not ok then say('R5 skip '..r.kind,e) end
 end
 for _,r in ipairs(routes) do actors(r.class,function(a)guarded(a,r)end) end
 actors(cloneClass,function(a)for _,r in ipairs(hands) do guarded(a,r) end end)
 for k in pairs(failuresByPart) do if not eligible[k] then failuresByPart[k]=nil end end
 for k,s in pairs(current) do if not seen[k] then release(s);current[k]=nil end end
end
local function run()
 local da=find(profile)
 if not valid(da) then clear();return 49 end
 local ctx=selected(rt.frame.pawn,da)
 if not ctx then clear();return 9 end
 say('selected','local projectile')
 update(ctx)
 return 0
end
local function drop()
 failuresByPart={};current={};known={};said={}
 cachedOwner=nil;cachedRule=nil
end
return {version='R5',run=run,release=clear,drop=drop}
