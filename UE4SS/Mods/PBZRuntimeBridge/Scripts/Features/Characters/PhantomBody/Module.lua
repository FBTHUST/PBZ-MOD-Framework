-- DA5 / R1. Reuse only the validated card's animation class, not its live instance.
local rt=...
local cfg=rt.load('Bindings.lua')
local classPath='/PBZCombatAsset/ActorData/Players/Hun/ShaqiWeapon/MiaoShouFeiDao/UpgradeData/BP_MiaoShouFeiDao_Phantom.BP_MiaoShouFeiDao_Phantom_C'
local sourcePath='/HuaShira/Characters/Hero/Hero_Hun/Hun_Clone.Hun_Clone'
local identity={Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}}
local live,failed,reported={},{},{}
local skip,binding,confirmed,warm=0,nil,false,0
local function note(k,v)
 if not reported[k] then reported[k]=true; rt:log(k..' '..tostring(v)) end
end
local function valid(o) return o and o:IsValid() end
local function addr(o) return tostring(o:GetAddress()) end
local function same(a,b) return valid(a) and valid(b) and addr(a)==addr(b) end
local function path(o) return valid(o) and o:GetFullName():match('^%S+ (.+)$') or '' end
local function get(o,k) return o:GetPropertyValue(k) end
local function unwrap(o)
 if not o then return end
 local ok,r=pcall(function()return o:get()end)
 if ok then return r end
 return o
end
local function mesh(c)
 local v=get(c,'SkinnedAsset')
 if valid(v) then return v end
 return c:GetSkeletalMeshAsset()
end
-- Use only a DA whose validated pair is already running on the player.
-- Share the class, never the player AnimInstance, its pose, or its owner.
local function profile(h)
 local da=get(h,'AppliedProfile')
 if not valid(da) then da=get(h,'CurrentProfile') end
 local c=get(h,'ReplacementMesh')
 if not valid(da) or not valid(c) or get(da,'ProfileEnabled')~=true then return end
 local asset,anim=get(da,'Mesh'),get(da,'AnimationClass')
 if not same(asset,get(da,'ValidatedMesh')) or not same(anim,get(da,'ValidatedAnimationClass')) then return end
 local ai=c:GetAnimInstance()
 if not same(mesh(c),asset) or not valid(ai) or not same(ai:GetClass(),anim) then return end
 local sc=c:K2_GetComponentScale()
 if not (sc.X>0 and sc.X<100 and sc.Y>0 and sc.Y<100 and sc.Z>0 and sc.Z<100) then return end
 return {card=da,playerMesh=c,asset=asset,anim=anim,scale={X=sc.X,Y=sc.Y,Z=sc.Z},
         key=addr(da)..':'..addr(asset)..':'..addr(anim)}
end
local function active()
 local host=rt.frame:character()
 if host then return profile(host) end
end
-- Only probe a hand on this target. Never assume a shared bone index.
local witnesses={'Bip001_R_Hand','SC_wp_r','hand_r','Bip001-R-Hand','Bip001_L_Hand','SC_wp_l','hand_l','Bip001-L-Hand'}
local function motionSocket(n)
 for _,bone in ipairs(witnesses) do
  local key=FName(bone)
  if n:DoesSocketExist(key) then return key end
 end
end
-- Do not hide the actor or propagate visibility into the two original hand children.
-- Stage 3: already resident FeiDao instances. No blocking loads, no edits on Hun or the card.
local fxRoot='/PBZVFXPack/VFX/BattleFX/Weapon/MiaoShouFeiDao/Assets/'
local function fx(name)return fxRoot..name..'.'..name end
local bodyPath=fx('MT_CharacterPhatomMode_FeiDao')
local cutPath=fx('MI_FX_PhantomMode_Hun_Hair_FeiDao')
local dissolve=FName('Dissolve_ExtraDissolve')
local alpha=FName('Alpha(NoVT)')
local channel=FName('AlphaChannelSelection')
local none=FName('None')
local function dynamic(m)
 return valid(m) and m:GetClass():GetFName():ToString()=='MaterialInstanceDynamic'
end
local function amount(s)
 local a,c=s.actor,s.src
 local mat=c:GetMaterial(s.readSlot or 0)
 if not s.readSlot or not same(mat,s.reader) then
  s.readSlot=nil;s.reader=nil
  for i=0,c:GetNumMaterials()-1 do
   local m=c:GetMaterial(i)
   if dynamic(m) and path(get(m,'Parent')):find(fxRoot..'MI_FX_PhantomMode_Hun_',1,true)==1 then
    s.readSlot=i;s.reader=m;break
   end
  end
 end
 local t=s.reader and s.reader:K2_GetScalarParameterValue(dissolve)
 if type(t)~='number' or t~=t then
  local i=get(a,'Timeline_0_Show_35A32B144820363EAF1A999B5227218A')
  local o=get(a,'Timeline_Hide_91CFA7A44CE3EE96D47803ABCA5C9D44')
  assert(type(i)=='number' and type(o)=='number' and i==i and o==o,'no dissolve signal')
  t=math.max(i,o)
 end
 return math.max(0,math.min(1,t))
end
local function maskFor(n,i,orig)
 -- Query the MOD material on the still-hidden child. Never overwrite the player's dynamic instance.
 local temp=n:CreateDynamicMaterialInstance(i,orig,none)
 assert(dynamic(temp) and not same(temp,orig),'mask reader')
 local use=temp:K2_GetScalarParameterValue(FName('_EnableAlphaTest'))
 local tex=temp:K2_GetTextureParameterValue(FName('BaseTexture'))
 n:SetMaterial(i,orig)
 return use,tex
end
local function surfaces(s)
 local n=s.node
 local base=StaticFindObject(bodyPath)
 if not valid(base) then return false end
 local hair=StaticFindObject(cutPath)
 local byMask={}
 local list={}
 local count=n:GetNumMaterials()
 assert(count>0 and count<=128,'material count')
 for i=0,count-1 do
  local orig=n:GetMaterial(i)
  local name=path(orig):lower()
  local parent=valid(orig) and path(get(orig,'Parent')):lower() or ''
  if name:find('disable_lodsection',1,true) then
   -- retain the existing blank material
  elseif parent:find('shadowoverlay',1,true) or name:find('hairshadow',1,true) or name:find('eyewhiteshadow',1,true) then
   local blank=cfg.sectionMask and StaticFindObject(cfg.sectionMask)
   if valid(blank) then n:SetMaterial(i,blank)
   else
    local lods=n:GetNumLODs()
    assert(lods>0 and lods<64,'LOD count')
    for lod=0,lods-1 do n:ShowMaterialSection(i,i,false,lod) end
   end
  else
   local tex
   local brow=name:find('brow',1,true) or parent:find('_brow',1,true)
   if valid(orig) and (brow or parent:find('_cloth',1,true) or name:find('cloth',1,true)) then
    local use,map=maskFor(n,i,orig)
    if brow or (use and use>.5) then
     if valid(map) and get(map,'VirtualTextureStreaming')==false and valid(hair) then tex=map
     else note('mask fallback',name) end
    end
   end
   local key=tex and addr(tex) or 'solid'
   local mid=byMask[key]
   if mid then n:SetMaterial(i,mid)
   else
    local template=tex and hair or base
    mid=n:CreateDynamicMaterialInstance(i,template,none)
    assert(dynamic(mid) and same(get(mid,'Parent'),template) and not same(mid,s.reader),'private FX material')
    if tex then
     mid:SetTextureParameterValue(alpha,tex)
     mid:SetVectorParameterValue(channel,{R=0,G=0,B=0,A=1})
     mid:SetScalarParameterValue(FName('CenterOpacity'),.35)
     assert(same(mid:K2_GetTextureParameterValue(alpha),tex) and mid:K2_GetVectorParameterValue(channel).A>.99,'mask binding')
    end
    byMask[key]=mid
    list[#list+1]={mat=mid,slot=i}
   end
   assert(same(n:GetMaterial(i),mid),'FX slot rejected')
  end
 end
 assert(#list>0,'no body surfaces')
 s.fx=list;s.check=1
 return true
end
local function shade(s)
 local t=amount(s)
 if not s.fx then
  if not surfaces(s) then
   s.wait=(s.wait or 0)+1
   assert(s.wait<=12,'missing native FeiDao material')
   return nil
  end
 end
 local entry=s.fx[s.check]
 assert(same(s.node:GetMaterial(entry.slot),entry.mat),'FX slot replaced')
 s.check=s.check%#s.fx+1
 if not s.last or math.abs(s.last-t)>.00001 or (s.last~=t and (t==0 or t==1)) then
  for _,x in ipairs(s.fx) do
   assert(valid(x.mat),'retired MID')
   if not rt:invoke('PBZ_ApplyDissolve',x.mat,t) then x.mat:SetScalarParameterValue(dissolve,t) end
   if not s.last or not s.ramp and t>0 and t<1 then
    assert(math.abs(x.mat:K2_GetScalarParameterValue(dissolve)-t)<.0002,'dissolve readback')
   end
  end
  if not s.ramp and t>0 and t<1 then
   s.ramp=true
  end
  s.last=t
 end
 local a,c=s.actor,s.src
 return t<.99999 and not get(a,'bHidden') and not get(c,'bHiddenInGame') and get(c,'bVisible')==true
end

-- Stage 4: move only the R5 cosmetic child on each live clone hand.
-- The native projectile emitter, collision, rotation, scale and R5 flight transforms stay untouched.
local dagger=cfg.projectile.mesh
local blade='/HuaShira/Characters/Monster/FeiZei/Weapon/FeiZei_Normal_Weapon.FeiZei_Normal_Weapon'
local sides={{field='WeaponL',socket='weapon_l_socket',grip=FName('SC_wp_l')},
             {field='WeaponR',socket='weapon_r_socket',grip=FName('SC_wp_r')}}
-- Clones can hold the initial pose until a synchronized attack. Distinguish
-- an evaluated stationary pose from an uninitialized reference mesh.
local function stationary(s)
 local n=s.node
 local base=n:GetBoneName(0)
 for _,d in ipairs(sides) do
  local socket=FName(d.socket)
  if not n:DoesSocketExist(d.grip) or not s.src:DoesSocketExist(socket) then return false end
  local p,q=n:GetSocketLocation(d.grip),s.src:GetSocketLocation(socket)
  if not ((p.X-q.X)^2+(p.Y-q.Y)^2+(p.Z-q.Z)^2<25*25) then return false end
  local delta=n:GetDeltaTransformFromRefPose(n:GetSocketBoneName(d.grip),base)
  local v=delta.Translation
  if not (v.X*v.X+v.Y*v.Y+v.Z*v.Z>1 or math.abs(delta.Rotation.W)<.998) then return false end
 end
 return true
end
local function vec(v)return {X=v.X,Y=v.Y,Z=v.Z}end
local function close(a,b)
 return math.abs(a.X-b.X)+math.abs(a.Y-b.Y)+math.abs(a.Z-b.Z)<.005
end
local function cosmetic(s,w,p)
 return valid(p) and valid(w) and same(p:GetOwner(),s.actor) and same(p:GetAttachParent(),w)
  and dagger and path(get(p,'StaticMesh'))==dagger and p:GetCollisionEnabled()==0 and not p:IsSimulatingPhysics(none)
end
local function locate(s,w)
 local out={};w:GetChildrenComponents(false,out)
 local result,count=nil,0
 local function visit(v)
  local p=unwrap(v)
  if cosmetic(s,w,p) then count=count+1;result=p end
 end
 local list=out.Children or out
 if type(list)=='table' then for _,v in ipairs(list)do visit(v)end
 else list:ForEach(function(_,v)visit(v)end) end
 if count==1 then return result end
end
local function unfit(s,d)
 local h=s[d.field];s[d.field]=nil
 if h and h.last and valid(s.actor) and cosmetic(s,h.w,h.p)
    and close(h.last,h.p:GetRelativeTransform().Translation) then
  h.p:K2_SetRelativeLocation(h.base,false,{},true)
 end
end
local function fit(s,d,ctx)
 local w=get(s.actor,d.field)
 if not valid(w) or not same(w:GetOwner(),s.actor) or not same(w:GetAttachParent(),s.src)
  or w:GetAttachSocketName():ToString():lower()~=d.socket or path(mesh(w))~=blade
  or get(w,'bRenderInMainPass')~=false or not s.node:DoesSocketExist(d.grip) then return unfit(s,d) end
 local h=s[d.field]
 if h and (not same(h.w,w) or not cosmetic(s,w,h.p)) then unfit(s,d);h=nil end
 if not h then
  local p=locate(s,w)
  if not p then return end
  h={p=p,w=w,base=vec(p:GetRelativeTransform().Translation)};s[d.field]=h
 end
 if h.block then return end
 if h.last and not close(h.last,h.p:GetRelativeTransform().Translation) then h.block=true;h.last=nil;return end
 local tr=w:GetSocketTransform(none,0)
 local scale=tr.Scale3D
 if math.min(math.abs(scale.X),math.abs(scale.Y),math.abs(scale.Z))<.01 then return unfit(s,d) end
 local point=s.node:GetSocketLocation(d.grip)
 local q=tr.Translation
 local dist=(point.X-q.X)^2+(point.Y-q.Y)^2+(point.Z-q.Z)^2
 if not (dist<35*35) then return unfit(s,d) end
 local mathLib=ctx.mathLib or StaticFindObject('/Script/Engine.Default__KismetMathLibrary')
 ctx.mathLib=mathLib -- ctx only exists during this pass
 local v=mathLib:InverseTransformLocation(tr,point)
 local target={X=h.base.X+v.X,Y=h.base.Y+v.Y,Z=h.base.Z+v.Z}
 if not close(h.last or h.base,target) then
  if not rt:invoke('PBZ_FitHeldBlade',s.node,w,h.p,d.grip,h.base) then
   h.p:K2_SetRelativeLocation(target,false,{},true)
  end
  h.last=vec(target)
  assert(close(h.p:GetRelativeTransform().Translation,target),'proxy position readback')
 end
end
local function hands(s,on,ctx)
 for _,d in ipairs(sides) do
  local ok,err=pcall(on and not s[d.socket] and fit or unfit,s,d,ctx)
  if not ok then
   s[d.socket]=true;pcall(unfit,s,d);note('skip '..d.field,err)
  end
 end
end

local function release(s)
 hands(s,false)
 local a,c,n=s.actor,s.src,s.node
 rt.visual.restore(s.owned,a,note)
 local ok,e=pcall(function()
  if valid(a) and valid(n) and same(n:GetOwner(),a) then
   n:SetVisibility(false,false);n:K2_DestroyComponent(a)
  end
 end)
 if not ok then note('release',e) end
end
local function clear()
 if not binding and not next(live) and not next(failed) then return end
 for _,s in pairs(live)do release(s)end
 live={};failed={};binding=nil
end
local function create(s,ctx)
 local a,c=s.actor,s.src
 local sc=StaticFindObject('/Script/Engine.SkeletalMeshComponent')
 assert(valid(sc),'no component class')
 local n=a:AddComponentByClass(sc,true,identity,false);s.node=n
 assert(valid(n) and same(n:GetOwner(),a),'component owner')
 -- UObject-only tick policy isn't writable through the shipped BP API.
 n:SetPropertyValue('VisibilityBasedAnimTickOption',0)
 if not rt:invoke('PBZ_BuildPhantom',n,c,ctx.card,ctx.playerMesh) then
  n:SetVisibility(false,false);n:SetMobility(2)
  n:SetGenerateOverlapEvents(false);n:SetCollisionEnabled(0);n:SetCastShadow(false)
  n:SetDisablePostProcessBlueprint(true)
  assert(n:K2_AttachToComponent(c,FName('None'),0,0,0,false),'attach')
  n:K2_SetRelativeTransform(identity,false,{},true)
  n:SetWorldScale3D(ctx.scale);n:AddTickPrerequisiteComponent(c)
  n:SetSkinnedAssetAndUpdate(ctx.asset,true)
  n:SetAnimInstanceClass(ctx.anim);n:SetComponentTickEnabled(true)
 end
 assert(same(n:GetAttachParent(),c) and same(mesh(n),ctx.asset) and n:GetCollisionEnabled()==0
  and get(n,'bGenerateOverlapEvents')==false,'phantom setup')
 s.witness=motionSocket(n)
 assert(n:GetNumBones()>0 and s.witness,'no supported hand socket')
 s.scale=ctx.scale
end
local function update(s,ctx)
 local c,n=s.src,s.node
 assert(valid(n) and same(n:GetOwner(),s.actor) and same(n:GetAttachParent(),c) and same(mesh(n),ctx.asset),'lost binding')
 local ai=n:GetAnimInstance()
 assert(valid(ai) and same(ai:GetClass(),ctx.anim),'no phantom AnimInstance')
 local sc=ctx.scale
 if sc.X~=s.scale.X or sc.Y~=s.scale.Y or sc.Z~=s.scale.Z then n:SetWorldScale3D(sc);s.scale=sc end
 local show=shade(s)
 if show==nil then return end
 if not s.ready then
  -- Wait for an animated pose, not just a non-null instance or the reference pose.
  local h=n:GetSocketTransform(s.witness,1).Translation
  local v={x=h.X,y=h.Y,z=h.Z}
  local old=s.hand;s.hand=v
  if not old or not show then return end
  if math.abs(old.x-v.x)+math.abs(old.y-v.y)+math.abs(old.z-v.z)<.01 then
   local ok,matched=pcall(stationary,s)
   if not ok or not matched then return end
  end
  assert(get(c,'bRenderInMainPass')==true,'source already suppressed')
  rt.visual.mask(s.owned,c,rt,n)
  note('visible '..path(ctx.card),'validated DA pose + private dissolve')
  s.ready=true;s.shown=true
 end
 if show or s.shown then hands(s,show,ctx) end
 if show~=s.shown then n:SetVisibility(show,false);s.shown=show end
end
local function step()
 local p=rt.frame.pawn
 local cl=StaticFindObject(classPath)
 if not valid(cl) then clear();skip=2;return end
 local parts
 rt.frame:actors(cl,function(a)
  if not same(unwrap(get(a,'BulletOwnerAvatar')),p)then return end
  local c=get(a,'SkeletalMesh')
  if not valid(c) or not same(c:GetOwner(),a) or path(mesh(c))~=sourcePath or not valid(c:GetAnimInstance()) then return end
  if get(c,'VisibilityBasedAnimTickOption')~=0 then note('native','unexpected source tick policy');return end
  local k=addr(a)..':'..addr(c)
  parts=parts or {}
  local old=live[k]
  -- Reuse only this pass's exact actor/component pair. Clear() may retire it on a card change.
  if old and same(old.actor,a) and same(old.src,c) then parts[k]=old
  else parts[k]={actor=a,src=c} end
 end)
 if not parts then
  if confirmed and next(live) then warm=10 end
  clear()
  if confirmed and warm==0 then skip=2 end
  return
 end
 if warm>0 then confirmed=true end
 local ctx=active()
 if not ctx then clear();skip=3;return end
 -- A card can change while the same clone is alive. Invalidate failures too.
 if binding~=ctx.key then clear();binding=ctx.key end
 local count=0
 for k,s in pairs(live)do
  if parts[k]~=s then
   release(s);live[k]=nil
  else count=count+1 end
 end
 for k in pairs(failed)do if not parts[k]then failed[k]=nil end end
 for k,item in pairs(parts)do
  local s=live[k]
  if s or (count<4 and not failed[k] and get(item.src,'bRenderInMainPass')==true) then
   local ok,e=pcall(function()
    if not s then s={actor=item.actor,src=item.src,owned={}};create(s,ctx);live[k]=s;count=count+1 end
    update(s,ctx)
   end)
   if not ok then
    if live[k]then count=count-1 end
    release(s);live[k]=nil;failed[k]=true;note('native fallback',e)
   end
  end
 end
end
local function drop()
 live={};failed={};reported={};binding=nil
 confirmed=false;warm=0;skip=0
end
local function run()
 if rt.wake then rt.wake=false;warm=10
 elseif warm>0 then warm=warm-1 end
 skip=0;step()
 return skip
end
-- A missed notification never permanently disables discovery. At most two idle ticks are skipped.
rt:onBirth(classPath)
return {version='DA5',run=run,release=clear,drop=drop}
