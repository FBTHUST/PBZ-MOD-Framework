-- Time21. Standalone only. No replay driver, damage, animation or combat event playback.
return function(a,C,dir)
 local valid,same=a.valid,a.same
 local R={};local buf,active
 local period,capacity,window=1/20,102,5
 local cpu=os and os.clock or function()return 0 end
 local function log(x)print('[PBZStudio][Time21] '..x..'\n')end
 local function get(o,k)return o:GetPropertyValue(k)end
 local function field(o,k)
  local ok,x=pcall(get,o,k)
  if ok then return x end
 end
 -- Perf31: bounded 0.25 ms upper bins; mean/max are raw clock deltas.
 local function meter(b,name,t)
  local ms=math.max(0,(cpu()-t)*1000)
  local r=b[name]
  if not r then r={n=0,sum=0,top=0};b[name]=r end
  local k=math.min(201,math.ceil(ms*4))
  r[k]=(r[k] or 0)+1;r.n=r.n+1;r.top=math.max(r.top,ms);r.sum=r.sum+ms
 end
 local function report(b)
  if b.record and b.fxSample then
   local cost=b.fxSample.sum+(b.fxSlice and b.fxSlice.sum or 0)
   log(('Perf32 fxTotal=%.3f ms perRecord=%.3f ms primary=%d slices=%d edgeSeparate=1'):format(
    cost,cost/b.record.n,b.fxSample.n,b.fxSlice and b.fxSlice.n or 0))
  end
  for _,name in ipairs({'record','edge','heroPose','npcPose','rosterScan','partsScan','fxSample','fxSlice','fxEdge','seekTime','fxPump'}) do
   local r=b[name]
   if r then
    local function pct(q)
     local n=0
     for k=0,200 do
      n=n+(r[k] or 0)
      if n>=math.ceil(r.n*q) then return ('%.2f'):format(k/4) end
     end
     return '>50'
    end
    log(('Perf32 %s n=%d avg=%.3f p95=%s p99=%s max=%.3f ms'):format(name,r.n,r.sum/r.n,pct(.95),pct(.99),r.top))
   end
  end
 end
 local function vec(v)return {X=v.X,Y=v.Y,Z=v.Z}end
 local function transform(m)
  local x=vec(m:K2_GetComponentLocation())
  local q=m:K2_GetComponentRotation()
  return {x=x,r={Pitch=q.Pitch,Yaw=q.Yaw,Roll=q.Roll},scale=vec(m:K2_GetComponentScale())}
 end
 local function distance(x,y)return (x.X-y.X)^2+(x.Y-y.Y)^2+(x.Z-y.Z)^2 end
 -- One reflected transform read instead of three. Copy plain numbers immediately:
 -- UE4SS property wrappers must not live past this call.
 local function bulk(m)
  local v=m:K2_GetComponentToWorld()
  local q=v.Rotation
  local t={x=vec(v.Translation),scale=vec(v.Scale3D),q={X=q.X,Y=q.Y,Z=q.Z,W=q.W}}
  local d=q.W*q.W+q.X*q.X+q.Y*q.Y+q.Z*q.Z
  assert(d>.96 and d<1.04)
  return t
 end
 local function poseTransform(m)
  if not buf.split then
   local ok,t=pcall(bulk,m)
   if ok then buf.bulk=(buf.bulk or 0)+1;return t end
   buf.split=true
  end
  return transform(m)
 end
 local function set(o,t)
  if t.q then return o:K2_SetWorldTransform({Translation=t.x,Rotation=t.q,Scale3D=t.scale},false,{},true) end
  o:K2_SetWorldLocationAndRotation(t.x,t.r,false,{},true)
  o:SetWorldScale3D(t.scale)
 end
 local function visible(m)
  return valid(m) and m:IsVisible() and m.bHiddenInGame~=true and m:GetOwner().bHidden~=true
 end
 -- Reflected out arrays can be zero-based Lua tables, raw UObjects or UE4SS refs.
 local function unwrap(v)
  if not v then return end
  local ok,o=pcall(valid,v)
  if ok and o then return v end
  ok,o=pcall(function()return v:get()end)
  if ok and valid(o) then return o end
 end
 local function item(v,fn)
  local o=unwrap(v)
  if o then fn(o) end
 end
 local function array(list,fn,limit)
  local n=0
  local function one(v)
   n=n+1
   if n>(limit or 64) then return true end
   local ok,why=pcall(item,v,fn)
   if not ok and buf then
    buf.err=buf.err+1
    if not R.warnArray then log('item rejected: '..tostring(why));R.warnArray=true end
   end
  end
  if type(list)=='table' then
   for k,v in pairs(list) do if type(k)=='number' and one(v) then break end end
  elseif list then
   list:ForEach(function(_,v) return one(v) end)
  end
 end
 local function kids(m,fn)
  if not valid(m) then return end
  local out={}
  local ok=pcall(function() m:GetChildrenComponents(true,out);array(out.Children or out,fn) end)
  if not ok or (type(out)=='table' and not next(out)) then pcall(function() array(field(m,'AttachChildren'),fn) end) end
 end
 local function components(o,c,fn)
  if valid(o) and valid(c) then pcall(function()array(o:K2_GetComponentsByClass(c),fn)end) end
 end
 local function family(tr,fn)
  local seen={};local n=0
  local function visit(o)
   if not valid(o) or seen[o:GetAddress()] or n>=12 then return end
   if not same(o:GetWorld(),buf.world) or (not same(o,tr.p) and o:IsA(buf.pawnClass)) then return end
   seen[o:GetAddress()]=true;n=n+1;fn(o)
  end
  visit(tr.p);visit(tr.m:GetOwner())
  local out={}
  pcall(function() tr.p:GetAttachedActors(out,true,true);array(out.OutActors or out,visit,24) end)
  -- Some native PBZ attachments are child actors outside the mod mesh's children.
  if not valid(buf.wc) then return end
  pcall(function()
   local c=tr.p:GetComponentByClass(buf.wc)
   if not valid(c) then return end
   local map=field(c,'RuntimeWeaponData')
   if not map then return end
   map:ForEach(function(_,ref)
    local rows=ref:get().Weapons
    for i=1,math.min(6,#rows) do
     array(rows[i].WeaponActors,function(o)
      local root=o:K2_GetRootComponent()
      if valid(root) and (same(root:GetAttachParent(),tr.p.Mesh) or same(root:GetAttachParent(),tr.m)) then visit(o) end
     end,4)
    end
   end)
  end)
 end
 local function cls(name)
  local v=StaticFindObject('/Script/Engine.'..name)
  assert(valid(v),'missing '..name);return v
 end
 local function body(p,localHero)
  local src=p.Mesh
  if localHero then
   local host=field(a.ctl,'Host')
   if valid(host) and same(field(host,'BoundActor'),p) and field(host,'CinematicWorker')~=true then
    local dst=field(host,'ReplacementMesh')
    if visible(dst) and same(dst:GetOwner(),host) then return dst end
   end
   -- Some controller builds expose the owning host through a different object.
   local best
   if valid(src) then
    kids(src,function(m)
     if m:IsA(buf.skel) and visible(m) then
      local h=m:GetOwner()
      if same(field(h,'BoundActor'),p) and same(field(h,'ReplacementMesh'),m) and field(h,'CinematicWorker')~=true then best=m end
     end
    end)
   end
   if best then return best end
  end
  if visible(src) and valid(src:GetSkinnedAsset()) then return src end
  if not localHero then
   local best,n=nil,0
   local function candidate(o)
    if not o:IsA(buf.skel) or not visible(o) or not same(o:GetOwner(),p) or not valid(o:GetSkinnedAsset()) then return end
    local count=o:GetNumBones()
    if count>n and count>=12 and count<=1024 then n=count;best=o end
   end
   components(p,buf.skel,candidate);kids(src,candidate)
   return best
  end
 end
 local function faction(p)
  local f=p:GetFactionComponent()
  return valid(f) and f:GetCurrnetFaction().TagName:ToString() or ''
 end
 local maxActors=8 -- excludes the local player; includes archived tracks
 local function enemy(p)
  if not valid(p) or same(p,a.pawn) or p.bHidden or not same(p:GetWorld(),buf.world) then return false,'hidden' end
  local ok,tag=pcall(faction,p)
  if not ok then tag='' end
  local lower=tag:lower()
  if lower:find('player') then return false,tag end
  local hostile=lower=='faction.enemy' or lower:find('faction.enemy.',1,true)==1
  -- Visual-only fallback for summoned pawns without the boss faction or ASC.
  -- Never consider another player, a player-faction pawn or a dead pawn.
  if not hostile then
   local known,human=pcall(function()return p:IsPlayerControlled()end)
   if not known or human~=false then return false,tag..':not-ai' end
  end
  local alive,dead=pcall(function()
   local asc=a.abilities:GetAbilitySystemComponent(p)
   return valid(asc) and asc:GetGameplayTagCount({TagName=FName('CharacterState.Dead')})>0
  end)
  if alive and dead then return false,tag..':dead' end
  return true,tag~='' and tag or 'AI:unclassified'
 end
 local npcClass='/Game/RenewalContent/Prototypes/Character/BP_RenewalNPC.BP_RenewalNPC_C'
 local function boss(p)
  local asc=a.abilities:GetAbilitySystemComponent(p)
  return valid(asc) and asc:GetGameplayTagCount({TagName=FName('CharacterType.AI.Boss')})>0
 end
 local function roster()
  local b=buf;local p=b.p;local origin=p:K2_GetActorLocation()
  local seen,rows={},{}
  local diag={outside=0,missing=0,extra=0,pawn=0,labels={},sphere=0,class=0,near=0,hostile=0,mesh=0}
  b.diag=diag
  local function visit(o)
   if seen[o:GetAddress()] or same(o,p) then return end
   seen[o:GetAddress()]=true
   local d=distance(o:K2_GetActorLocation(),origin)
   if d>R.radius^2 then
    diag.outside=diag.outside+1
    if not diag.far or d<diag.far then
     diag.far=d;diag.farName='?'
     pcall(function()diag.farName=o:GetClass():GetFullName():match('([^./ ]+)$') end)
    end
    return
   end
   diag.near=diag.near+1
   local eligible,tag=enemy(o)
   if #diag.labels<12 then
    local ok,n=pcall(function()return o:GetClass():GetFullName():match('([^./ ]+)$')end)
    diag.labels[#diag.labels+1]=(ok and n or '?')..':'..tag..(eligible and '+' or '-')..math.floor(math.sqrt(d)/100)..'m'
   end
   if not eligible then
    -- A hidden meta controller is not itself a renderable monster. Inspect
    -- one such owner per scan; only independently eligible Pawns may enter.
    if tag=='hidden' and not diag.children and same(o:GetWorld(),b.world) then
     diag.children=0
     pcall(function()
      local out={};o:GetAttachedActors(out,true,false)
      array(out.OutActors or out,function(child)
       if valid(child) and child:IsA(b.pawnClass) then
        diag.children=diag.children+1;visit(child)
       end
      end,8)
     end)
    end
    return
   end
   diag.hostile=diag.hostile+1
   for _,tr in ipairs(b.foes) do if same(o,tr.p) then d=d*.72;break end end
   local ok,major=pcall(boss,o)
   rows[#rows+1]={p=o,d=d-(ok and major and (R.radius+1)^2 or 0)}
  end
  local ok1=pcall(function()
   local out={}
   a.sys:SphereOverlapActors(p,origin,R.radius,{2},b.pawnClass,{p},out)
   array(out.OutActors or out,function(o)diag.sphere=diag.sphere+1;visit(o)end,48)
  end)
  local ok2=pcall(function()
   if not valid(b.npc) then b.npc=StaticFindObject(npcClass) end
   local wanted=valid(b.npc) and b.npc or b.pawnClass
   diag.fallback=not valid(b.npc)
   local out={};a.gs:GetAllActorsOfClass(p,wanted,out)
   array(out.OutActors or out,function(o)diag.class=diag.class+1;visit(o)end,96)
  end)
  -- Pawn overlap can be empty even in melee, and not all spawned actors
  -- derive from the same Renewal blueprint. The class iterator is world-local.
  if not diag.fallback then
   pcall(function()
    local out={};a.gs:GetAllActorsOfClass(p,b.pawnClass,out)
    array(out.OutActors or out,function(o)diag.pawn=diag.pawn+1;visit(o)end,128)
   end)
  end
  if not ok1 then diag.sphere=-1 end
  if not ok2 then diag.class=-1 end
  table.sort(rows,function(l,r)return l.d<r.d end)
  return rows
 end
 local function liveAsset(m,static)
  if static then return field(m,'StaticMesh') end
  return m:GetSkinnedAsset()
 end
 -- Distinguish real LeaderPose followers from separately animated garments.
 local function leader(m)
  local ref=field(m,'LeaderPoseComponent')
  local o=unwrap(ref)
  if not o and ref then local ok,v=pcall(function()return ref:Get()end);if ok then o=v end end
  return o
 end
 local function partStyle(src)
  local style={}
  for i=0,math.min(32,src:GetNumMaterials())-1 do
   local mat=src:GetMaterial(i)
   if valid(mat) then style[i]=mat end
  end
  return style
 end
 -- Time23: only the render double follows the historical socket.
 -- Cache plain offsets during component discovery, not per bone or per vertex.
 local function mountFor(m,track,mesh)
  local node=m
  for depth=1,6 do
   local parent=node:GetAttachParent()
   if not valid(parent) then return end
   if same(parent,track.m) then
    local key=node:GetAttachSocketName()
    local name=type(key)=='string' and key or key:ToString()
    if name=='' or name=='None' or not parent:DoesSocketExist(key) then return end
    local path=mesh:GetFullName():lower()
    if path:find('wpn') or path:find('weapon') or path:find('sword') then return end
    if depth==1 then
     local v=field(m,'RelativeRotation')
     return {name=name,x=vec(field(m,'RelativeLocation')),r={Pitch=v.Pitch,Yaw=v.Yaw,Roll=v.Roll},scale=vec(field(m,'RelativeScale3D'))}
    end
    -- A child actor may insert a pivot between mesh and socket.
    local mathlib=StaticFindObject('/Script/Engine.Default__KismetMathLibrary')
    local t=mathlib:MakeRelativeTransform(m:K2_GetComponentToWorld(),parent:GetSocketTransform(key,0))
    local q=t.Rotation
    return {name=name,x=vec(t.Translation),scale=vec(t.Scale3D),q={X=q.X,Y=q.Y,Z=q.Z,W=q.W}}
   end
   node=parent
  end
 end
 -- Only local replacement weapon renderers own the idle material channel.
 local function idleWeapon(mesh,style)
  local function weaponPath(o)
   local p=o:GetFullName():lower()
   return type(a.isIdleWeaponPath)=='function' and a.isIdleWeaponPath(p)==true
  end
  if weaponPath(mesh) then return true end
  for _,mat in pairs(style or {}) do
   if valid(mat) then
    if weaponPath(mat) then return true end
    local ok,parent=pcall(function()return mat:GetBaseMaterial()end)
    if ok and valid(parent) and weaponPath(parent) then return true end
   end
  end
  return false
 end
 local function extras(track)
  -- Perf34: share the graph traversal with FX, never re-use simulation state.
  local hints={owners={},children={}}
  local niagara=buf.effects and buf.effects.cls
  if not valid(niagara) then niagara=nil end
  local native=track==buf.hero and same(track.m,track.p.Mesh)
  local seen,items,prior={},{},{}
  for _,q in ipairs(track.parts) do prior[q.id]=q end
  track.omitted=nil
  local function take(m)
   if #items>=18 or not valid(m) or same(m,track.m) or seen[m:GetAddress()] then return end
   local static=m:IsA(buf.static)
   if not static and not m:IsA(buf.skel) then
    if niagara and m:IsA(niagara) then
     hints.children[#hints.children+1]={m=m,id=m:GetAddress()}
    end
    return
   end
   if not visible(m) or not same(m:GetOwner():GetWorld(),buf.world) then return end
   local key=m:GetAddress()
   if seen[key] or same(m,track.p.Mesh) or same(m,buf.hero.m) then return end
   local mesh=liveAsset(m,static)
   if not valid(mesh) then return end
   local layer=not static and same(mesh,track.asset)
   local owner=m:GetOwner()
   if owner:IsA(buf.pawnClass) and not same(owner,track.p) then return end
   local hun=false
   if native then
    local path=mesh:GetFullName():lower()
    local gear=path:find('weapon') or path:find('wpn') or path:find('knife') or path:find('scabbard') or path:find('sword')
    hun=not gear and (path:find('/hero_hun/') or path:find('/skinparts/') or
      (same(owner,track.p) and not static and (path:find('hun_') or same(leader(m),track.m))))
   end
   local mount
   if track~=buf.hero or hun then
    local ok,x=pcall(mountFor,m,track,mesh)
    if ok then mount=x end
   end
   local fabric=false
   if not static and (track~=buf.hero or hun) then
    local root=leader(m)
    if layer and not root then
     local ok,animated=pcall(function()return valid(m:GetAnimInstance())end)
     if ok and animated then layer=false end
    end
    if root and same(root,track.m) then layer=true
    elseif not layer then
     local n=m:GetNumBones()
     local name=mesh:GetFullName():lower()
     local garment=name:find('veil') or name:find('bridal') or name:find('scarf') or name:find('cloth') or name:find('skirt') or name:find('cape') or name:find('robe') or name:find('coat') or name:find('dress') or name:find('fabric')
     -- Child actor garment names are often opaque. Bound the capture to
     -- skinned renderers reached through this NPC's own attachment graph.
     fabric=n>0 and n<=1024 and (garment or (n>=2 and not (name:find('weapon') or name:find('wpn'))))
    end
   end
   if hun and not static and not layer and not mount then
    -- Modular skinned parts without their own animation follow the historical body.
    local ok,anim=pcall(function()return valid(m:GetAnimInstance())end)
    if ok and not anim and not valid(leader(m)) then layer=true;fabric=false
    else fabric=true end
   end
   if not hun and not layer and not fabric and not mount then
    if owner:IsA(buf.pawnClass) and not same(owner,track.p) then return end
    local token=(m:GetFullName()..' '..mesh:GetFullName()):lower()
    if not (token:find('weapon') or token:find('wpn') or token:find('knife') or token:find('scabbard')
      or token:find('prop') or token:find('accessory') or token:find('sheath') or token:find('sword')
      or token:find('chiren') or token:find('longblade') or token:find('/weapons/') or token:find('wp_') or token:find('wpn_') or token:find('equip') or token:find('pojun') or token:find('pipa') or token:find('shachi') or token:find('shaqi') or (track~=buf.hero and static and (same(owner,track.p) or token:find('veil') or token:find('cloth')))) then return end
   end
   seen[key]=true
   local ring
   local animated=false
   if track==buf.hero and not hun and not static and not layer then
    local name=mesh:GetFullName():lower()
    local ok,anim=pcall(function()return valid(m:GetAnimInstance())end)
    animated=(ok and anim) or name:find('pojun') or name:find('pipa') or name:find('shachi')
   end
   if (fabric and not mount) or animated then
    -- Cheap shared-skeleton followers need no independent pose history.
    if track~=buf.hero and not track.clothBudget then
     local sk=field(mesh,'Skeleton')
     if valid(sk) and same(sk,field(track.asset,'Skeleton')) and not valid(field(m,'AnimScriptInstance')) then layer=true end
    end
    if not layer then
    local limit=native and 4 or (track==buf.hero or track.clothBudget) and 2 or 1
    track.rings=track.rings or {}
    for _,r in ipairs(track.rings) do if r.id==key and same(r.mesh,mesh) then ring=r end end
    if not ring then
     local slot=#track.rings+1
     local cache={}
     local stamp=track.slots[track.head]
     if slot>limit and stamp then
      for i,r in ipairs(track.rings) do
       if r.last and stamp.time-r.last>5.25 then slot=i;cache=r.nodes;break end
      end
     end
     if slot<=limit then
      ring={id=key,mesh=mesh,nodes=cache,head=0,due=0,prop=animated}
      track.rings[slot]=ring
     elseif hun then
      local sk=field(mesh,'Skeleton')
      if valid(sk) and same(sk,field(track.asset,'Skeleton')) then layer=true end
     elseif not animated then
      -- Extra independent garments keep their recorded transform without
      -- allocating an unbounded number of pose buffers.
      track.omitted=true
     end
    end
   end
    end
   local oldPart=prior[key]
   local style
   if oldPart and same(oldPart.mesh,mesh) then style=oldPart.style end
   if not style and (not layer or hun) then
    local ok,values=pcall(partStyle,m)
    if ok then style=values end
   end
   local weapon=false
   if track==buf.hero and not layer and not hun then
    local ok,v=pcall(idleWeapon,mesh,style)
    weapon=ok and v
   end
   items[#items+1]={m=m,mesh=mesh,static=static,layer=layer,id=key,ring=ring,style=style,mount=mount,idleWeapon=weapon}
  end
  -- Chaos cloth is skinned, but neither skeletal nor static. Capture a transform,
  -- never a simulation cache. Reserve its own slots so gear cannot starve it.
  local clothCount=0
  local collectCloth=native or track~=buf.hero
  if collectCloth and buf.ca==nil then buf.ca=StaticFindObject('/Script/ChaosClothAssetEngine.ChaosClothComponent') or false end
  local function cloth(m)
   if clothCount>=8 or not m:IsA(buf.ca) or not visible(m) or m.bRenderInMainPass==false then return end
   local key=m:GetAddress()
   if seen[key] then return end
   local own=m:GetOwner()
   if not same(own:GetWorld(),buf.world) or (not same(own,track.p) and own:IsA(buf.pawnClass)) then return end
   local mesh=m:GetSkinnedAsset()
   if not valid(mesh) then return end
   local ok,mount=pcall(mountFor,m,track,mesh)
   local old=prior[key]
   local style=old and same(old.mesh,mesh) and old.style
   if not style then local got,value=pcall(partStyle,m);if got then style=value end end
   items[#items+1]={id=key,m=m,mesh=mesh,layer=true,chaos=true,style=style,mount=ok and mount or nil}
   seen[key]=true;clothCount=clothCount+1
  end
  if collectCloth and valid(buf.ca) then
   kids(track.m,function(m)
    if m:IsA(buf.ca) then cloth(m) else take(m) end
   end)
  else kids(track.m,take) end
  if not same(track.m,track.p.Mesh) then kids(track.p.Mesh,take) end
  family(track,function(o)
   hints.owners[#hints.owners+1]=o
   components(o,buf.skel,take);components(o,buf.static,take)
   if collectCloth and valid(buf.ca) then components(o,buf.ca,cloth) end
  end)
  if native then
   local summary={}
   for _,v in ipairs(items) do
    local mesh=v.mesh:GetFullName():match('([^./ ]+)$') or '?'
    summary[#summary+1]=mesh..':'..(v.chaos and 'CA/' or '')..(v.mount and v.mount.name or v.layer and 'leader' or v.ring and 'pose' or 'rigid')
   end
   local text=table.concat(summary,',')
   if text~=track.lastParts then log('Hun25 '..text);track.lastParts=text end
  end
  track.fxHints=hints
  track.parts=items
 end
 local function materials(dst,src)
  -- A single pause can visit hundreds of different pose slots of this same mesh.
  local key=src:GetAddress()
  local n=active.materialCounts[key]
  if not n then n=src:GetNumMaterials();active.materialCounts[key]=n end
  for i=0,math.min(n,64)-1 do
   local mat=src:GetMaterial(i)
   if valid(mat) and not same(dst:GetMaterial(i),mat) then dst:SetMaterial(i,mat) end
  end
  pcall(function()
   local mat=src:GetOverlayMaterial()
   if valid(mat) then dst:SetOverlayMaterial(mat)
   elseif valid(dst:GetOverlayMaterial()) then dst:SetOverlayMaterial(nil) end
  end)
 end
 local identity={Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}}
 local function add(owner,mesh,static)
  local o=owner:AddComponentByClass(static and buf.static or buf.pose,true,identity,false)
  assert(valid(o),'AddComponentByClass')
  o:SetVisibility(false,false);o:SetComponentTickEnabled(false)
  o:SetCollisionEnabled(0);o:SetGenerateOverlapEvents(false)
  o:SetTickableWhenPaused(true)
  if static then
   o:SetMobility(2);o:SetStaticMesh(mesh)
  else o:SetSkinnedAssetAndUpdate(mesh,true) end
  assert(same(liveAsset(o,static),mesh) and not o:IsVisible() and o:GetCollisionEnabled()==0,'buffer init refused')
  return o
 end
 local function owner()
  local x=buf.world:SpawnActor(buf.actor,a.pawn:K2_GetActorLocation(),{Pitch=0,Yaw=0,Roll=0})
  assert(valid(x),'buffer actor');return x
 end
 local function destroy(o)if valid(o) then o:K2_DestroyActor() end end
 local function retire(track)
  if track then pcall(destroy,track.fabricOwner);pcall(destroy,track.holder) end
 end
 local function make(p,m,mesh,cap)
  local n=m:GetNumBones()
  assert(n>0 and n<=1024,'unsupported skeleton')
  return {p=p,m=m,asset=mesh,cap=cap or capacity,parts={},holder=owner(),slots={},count=0,head=0}
 end
 local function usable(tr)
  return tr and valid(tr.holder) and valid(tr.p) and visible(tr.m) and same(tr.m:GetSkinnedAsset(),tr.asset)
 end
 local function samplePart(tr,part,now,v)
  local r=part.ring
  if not r or r.failed then return end
  -- Independent cloth shares the exact body frame index, even on L edges.
  if not r.prop or now>=r.due then
   local k=r.prop and (r.head%42+1) or tr.head%tr.cap+1
   local q=r.nodes[k]
   if not tr.fabricOwner then tr.fabricOwner=owner() end
   if not q then q={node=add(tr.fabricOwner,r.mesh,false)};r.nodes[k]=q end
   if not same(q.node:GetSkinnedAsset(),r.mesh) then
    q.node:SetSkinnedAssetAndUpdate(r.mesh,true)
    assert(same(q.node:GetSkinnedAsset(),r.mesh),'part changed')
   end
   q.node:CopyPoseFromSkeletalComponent(part.m)
   r.last=now
   q.time=now;r.head=k;r.due=now-r.due>=.125 and now+.125 or r.due+.125
  end
  local q=r.nodes[r.head]
  if q and now-q.time<.16 then v.piece=q;v.stamp=q.time end
 end
 local function idleSample(m)
  local data=m:GetPropertyValue('CustomPrimitiveDataInternal').Data
  if #data<32 then return end
  local code=data[32] -- UE4SS TArray is one-based
  if type(code)~='number' then code=code:get() end
  if code==0 then return end
  if code==.25 then return true end
  if math.abs(code)<1 then return end
  local age=math.max(0,a.gs:GetTimeSeconds(a.pawn)+1-math.abs(code))
  if code>0 and age>=.16 then return true end
  if code<0 and age>=.95 then return end
  return false,age,code<0 and -1 or 1
 end
 local function idleApply(proxy,v)
  if not v.desc.idleWeapon then return end
  local code=0
  if v.phase then code=v.phase*(a.gs:GetTimeSeconds(a.pawn)+1-v.age) end
  proxy:SetCustomPrimitiveDataFloat(31,code)
 end
 local function take(tr,now)
  local pos=poseTransform(tr.m)
  local last=tr.slots[tr.head]
  if last and (now<=last.time or now-last.time>window or distance(last.t.x,pos.x)>3000^2) then tr.count=0 end
  local k=tr.head%tr.cap+1
  local f=tr.slots[k]
  if not f then
   f={node=add(tr.holder,tr.asset,false)}
   tr.slots[k]=f
  end
  assert(valid(f.node),'lost buffer')
  f.node:CopyPoseFromSkeletalComponent(tr.m)
  f.time=now;f.t=pos
  -- Ring slots are never written during a seek; retain their table capacity.
  local prev=f.parts or {}
  for id in pairs(prev) do prev[id]=nil end
  f.parts=prev
  if tr==buf.hero then f.center=vec(tr.p:K2_GetActorLocation()) end
  for _,part in ipairs(tr.parts) do
   if valid(part.m) and part.m.bHiddenInGame~=true and part.m:IsVisible() and same(liveAsset(part.m,part.static),part.mesh) then
    -- Frame owns its own asset/transform identity. A later swap or destroyed
    -- actor must not remove a previously recorded frame from the viewfinder.
    local v={mesh=part.mesh,t=poseTransform(part.m),desc=part}
    if part.idleWeapon then
     local ok,hidden,age,phase=pcall(idleSample,part.m)
     if ok then
      v.idleHidden=hidden;v.age=age;v.phase=phase
      if hidden and not buf.idleSeen then log('Time24 CPD31 hidden recorded');buf.idleSeen=true end
     elseif not buf.idleWarn then log('Time24 CPD31 unavailable '..tostring(hidden));buf.idleWarn=true end
    end
    f.parts[part.id]=v
    if part.ring and not part.ring.failed then
     local ok,err=pcall(samplePart,tr,part,now,v)
     if not ok then part.ring.failed=true;log('cloth unavailable '..tostring(err)) end
    end
   elseif tr==buf.hero then
    buf.detail=math.min(buf.detail,now)
   end
  end
  tr.head=k;tr.count=math.min(tr.count+1,tr.cap)
 end
 local fx
 local okModule,mod=pcall(function()
  return assert(loadfile(dir..'Embers.lua'))()(a,{log=log,array=array,field=field,kids=kids,family=family,components=components,
   transform=transform,bulk=bulk,distance=distance,visible=visible,owner=owner,set=set,identity=identity,clock=cpu})
 end)
 if okModule then fx=mod else log('FX module unavailable: '..tostring(mod)) end
 R.radius=3000
 function R.setRadius(m)
  R.radius=math.max(10,math.min(50,math.floor(m+.5)))*100
  if fx then fx.radius=R.radius end
  if buf then buf.scan=0 end
  return R.radius
 end
 -- Retain up to two vanished minor actors without touching any living actor.
 local function gone(tr)
  return not valid(tr.p) or not valid(tr.m) or tr.p.bHidden or tr.m.bHiddenInGame or not tr.m:IsVisible()
 end
 local function prune(b,now)
  local list=b.departed or {}
  for i=#list,1,-1 do
   local tr=list[i]
   local ok,absent=pcall(gone,tr)
   if not ok or not absent or now-tr.slots[tr.head].time>window or not valid(tr.holder) then
    retire(tr);table.remove(list,i)
   end
  end
 end
 local function releaseFoe(b,tr)
  local ok,absent=pcall(gone,tr)
  if ok and absent and tr.count>=2 and valid(tr.holder) and not tr.clothBudget and tr.cap<=42 then
   local list=b.departed or {};b.departed=list
   if #list>=2 then retire(table.remove(list,1)) end
   list[#list+1]=tr
  else retire(tr) end
 end
 local function drop(b)
  for _,tr in ipairs(b.departed or {}) do retire(tr) end
  b.departed=nil
  for _,tr in ipairs(b.foes) do retire(tr) end
  b.foes={}
 end
 local function reset()
  local b=buf;buf=nil
  if b then drop(b);retire(b.hero) end
 end
 local function renew(b,now)
  prune(b,now)
  local rows=roster()
  local kept,used={},{}
  local left={[82]=1,[42]=2,[28]=maxActors-3}
  -- Assign existing tracks first, avoiding a reset for a simple change in order.
  local candidates={}
  for i=1,math.min(24,#rows) do
   local p=rows[i].p
   local ok,m=pcall(body,p,false)
   if ok and m then
    b.diag.mesh=b.diag.mesh+1
    local tr
    for _,t in ipairs(b.foes) do
     if same(t.p,p) and same(t.m,m) and usable(t) then tr=t;used[t]=true;break end
    end
    -- If a boss arrives after a small enemy, retain past body frames while
    -- reassigning the clothing budget to the priority track.
    candidates[#candidates+1]={p=p,m=m,tr=tr,major=rows[i].d<0}
    if tr then left[tr.cap]=left[tr.cap]-1 end
    if #candidates>=maxActors then b.diag.extra=#rows-i;break end
   else
    b.diag.missing=b.diag.missing+1
    pcall(function()b.diag.miss=p:GetClass():GetFullName():match('([^./ ]+)$') end)
   end
  end
  for _,t in ipairs(b.foes) do if not used[t] then releaseFoe(b,t) end end
  -- Keep pose slots fixed. A late boss can own the cloth budget even
  -- when the high-rate body slot has already been assigned.
  local priority=candidates[1]
  for _,c in ipairs(candidates) do
   local tr=c.tr
   if not tr then
    local cap=left[82]>0 and 82 or left[42]>0 and 42 or 28
    local ok,t=pcall(make,c.p,c.m,c.m:GetSkinnedAsset(),cap)
    if ok then tr=t;left[cap]=left[cap]-1 end
   end
   if tr then
    kept[#kept+1]=tr
    if not tr.style then
     local styleOK,style=pcall(partStyle,tr.m)
     if styleOK then tr.style=style end
    end
    tr.due=tr.due or now;tr.detail=tr.detail or now+.06*#kept
   end
  end
  local chosen=kept[1]
  for _,tr in ipairs(kept) do
   if tr.clothBudget and not (priority and priority.major) then chosen=tr end
  end
  for _,tr in ipairs(kept) do
   if tr~=chosen and tr.clothBudget then
    tr.clothBudget=nil;tr.rings=nil;tr.parts={};tr.detail=now
    pcall(destroy,tr.fabricOwner);tr.fabricOwner=nil
   elseif tr==chosen and not tr.clothBudget then tr.clothBudget=true;tr.detail=now end
  end
  while b.departed and #kept+#b.departed>maxActors do retire(table.remove(b.departed,1)) end
  b.foes=kept
  b.rosterHistory=b.rosterHistory or {}
  local d=b.diag
  local line=('near=%d accepted=%d meshes=%d kept=%d noMesh=%d:%s overflow=%d outside=%d nearestOut=%s@%dm %s'):format(
    d.near,d.hostile,d.mesh,#kept,d.missing,d.miss or '-',d.extra,d.outside,d.farName or '-',math.floor(math.sqrt(d.far or 0)/100),table.concat(d.labels,','))
  local trace=b.rosterHistory
  if #trace>=7 then table.remove(trace,1) end
  trace[#trace+1]={time=now,line=line..' attachedPawns='..tostring(d.children or 0)}
 end
 local function fail(now,why)
  local delay=(buf and buf.pauseDebt) or 0;reset();R.untilAt=now+delay+10
  R.message='回溯暂不可用 · 保留巡航'
  if not R.warned then log('bypass: '..tostring(why));R.warned=true end
 end
 -- Different phases for body/foe/discovery. Never perform catch-up bursts.
 local function due(prev,now,dt)
  if not prev or now-prev>=dt then return now+dt end
  return prev+dt
 end
 local function inspectParts(b,tr)
  local start=cpu()
  local ok,why=pcall(extras,tr)
  meter(b,'partsScan',start)
  if not ok and not b.partsWarning then b.partsWarning=true;log('Perf31 parts scan '..tostring(why)) end
 end
 local function scene(b,now,edge,heroDue,begin)
  -- One actor per ordinary pulse, earliest overdue first. No batch catch-up.
  -- On L use the latest actor samples, refreshing only stale entries.
  local crowded=#b.foes>=6
  local slot,score,dt
  for i,tr in ipairs(b.foes) do
   local step=tr.cap==82 and (b.relaxed and .10 or crowded and .08 or 1/16)
      or tr.cap==28 and ((crowded or b.relaxed) and .25 or .20)
      or ((crowded or b.relaxed) and .17 or .125)
   local late=now-(tr.due or now)
   local age=tr.count>0 and now-tr.slots[tr.head].time or 10
   if (not edge and late>=0 or edge and age>.20) and (not score or late>score) then
    slot=i;score=late;dt=step
   end
  end
  local fxLate=now-(b.fxDue or now)
  if not edge and now>=b.scan and b.discovered~=now and (not heroDue or now>b.scan+.09)
     and (cpu()-begin<.001 or now>b.scan+.18) then
   b.scan=now+.9
   local start=cpu()
   local ok,why=pcall(renew,b,now)
   meter(b,'rosterScan',start)
   if not ok and not b.warnScan then log('roster skip '..tostring(why));b.warnScan=true end
   b.discovered=now
   return
  end
  if slot and (edge or score>=.035 or cpu()-begin<.001) then
   local tr=b.foes[slot]
   local start=cpu()
   local ok,why=pcall(function()
    if not usable(tr) or (edge and not enemy(tr.p)) then return false end
    take(tr,now);tr.due=due(tr.due,now,dt)
    return true
   end)
   meter(b,'npcPose',start)
   if not ok or not why then
    if not ok and not b.warn then log('track retired: '..tostring(why));b.warn=true end
    releaseFoe(b,tr);table.remove(b.foes,slot)
   end
  end
  if edge or b.discovered==now then return end
  -- Each track gets its first inspection before routine refreshes.
  -- Use absolute deadlines, so a low update rate cannot starve the last NPC.
  local tr
  for _,f in ipairs(b.foes) do
   if now>=f.detail and (not tr or (not f.inspected and tr.inspected)
       or (f.inspected==tr.inspected and f.detail<tr.detail)) then tr=f end
  end
  if now>=b.detail and (not tr or (tr.inspected and b.detail<=tr.detail)) then tr=b.hero end
  if not tr then return end
  local age=now-(tr==b.hero and b.detail or tr.detail)
  if (fxLate>.04 or cpu()-begin>=.001 or heroDue) and age<.10 then return end
  if tr==b.hero then b.detail=now+(b.relaxed and .40 or .23)
  else tr.detail=now+(b.relaxed and 1.8 or 1.12);tr.inspected=true end
  inspectParts(b,tr);b.discovered=now
 end
 local function recordingView(p)
  local view=a.pc:GetViewTarget()
  local s=a.studio
  if s and s.cruise and not s.cruise.owns and not s.paperPause and not s.review and valid(s.actor) and same(view,s.actor)
   and same(s.pc,a.pc) and same(s.cruise.pawn,p) and same(s.cruise.world,p:GetWorld()) then return true end
  if same(view,p) or (not s and a.hostReady and a:hostReady(view,p)) then return true end
  local fp=a.fpRecording
  return fp and valid(fp.actor) and same(view,fp.actor) and same(fp.pc,a.pc)
   and same(fp.p,p) and same(fp.world,p:GetWorld())
 end
 local function collect(now,edge)
  if buf then now=now-(buf.pauseDebt or 0) end
  if R.untilAt and now<R.untilAt and R.untilAt-now<=10 then return end
  local p=a.pawn
  if R.retry then reset();return end
  if not buf then
   if not recordingView(p) then return end
   buf={p=p,world=p:GetWorld(),skel=cls('SkeletalMeshComponent'),pose=cls('PoseableMeshComponent'),
    static=cls('StaticMeshComponent'),actor=cls('Actor'),pawnClass=cls('Pawn'),inspect=0,scan=0,slow=0,
    tick=0,serial=0,foes={},err=0,probes=0,worst=0,bad=0,wc=StaticFindObject('/Script/SGameCombatSystem.CharacterWeaponsComponent')}
  end
  local b=buf
  if not same(b.p,p) or not same(b.world,p:GetWorld()) then reset();return end
  local begin=cpu()
  local heroDue=edge or now>=(b.due or 0)
  if heroDue then
   -- Don't capture another camera or discard earlier hits during a brief view cut.
   if not recordingView(p) then b.mark=nil;return end
   if not usable(b.hero) or now>=b.inspect or edge then
    local m=body(p,true)
    if not m then b.mark=nil;return end
    local mesh=m:GetSkinnedAsset();assert(valid(mesh),'no active asset')
    if not b.hero or not same(b.hero.m,m) or not same(b.hero.asset,mesh) or not valid(b.hero.holder) then
     retire(b.hero);b.hero=nil;b.effects=nil;b.hero=make(p,m,mesh);b.detail=now+.04
     R.message=nil;log('tracking '..mesh:GetFullName())
    end
    b.inspect=now+.53
   end
   if edge or now>=b.detail+.08 then inspectParts(b,b.hero);b.detail=now+(b.relaxed and .4 or .23);b.discovered=now end
   local start=cpu();take(b.hero,now);meter(b,'heroPose',start)
   if edge then b.mark=now end
   b.due=due(edge and nil or b.due,now,b.relaxed and 1/12 or period)
  end
  if not b.hero or b.hero.count==0 then return end
  scene(b,now,edge,heroDue,begin)
  if fx and not b.noFX and (edge or (now>=(b.fxDue or 0) and b.discovered~=now and (cpu()-begin<.001 or now-(b.fxDue or now)>.035))) then
   local start=cpu();local ok,why=pcall(fx.record,b,now,edge);meter(b,edge and 'fxEdge' or 'fxSample',start)
   if not ok then b.noFX=true;log('FX off: '..tostring(why)) end
   b.fxDue=now+(b.relaxed and .08 or .045)
  elseif fx and not b.noFX and b.effects and (b.effects.work or (b.effects.debt or 0)>0)
      and b.discovered~=now and cpu()-begin<.001 then
   local start=cpu();local ok,why=pcall(fx.slice,b,now);meter(b,'fxSlice',start)
   if not ok then b.noFX=true;log('FX off: '..tostring(why)) end
  end
  local cost=cpu()-begin
  meter(b,edge and 'edge' or 'record',begin)
  b.probes=b.probes+1;b.worst=math.max(b.worst,cost)
  if cost>=.003 then b.bad=b.bad+1 end
  -- Pay for discovery separately. Only sustained overload throttles collection;
  -- preserve the boss and timestamps, never erase the FX track on a spike.
  b.slow=math.max(0,b.slow+(cost>=.003 and 1 or -.25))
  if b.slow>=4 and not b.relaxed then b.relaxed=true;log('budget: adaptive, keep battle') end
  if b.relaxed and b.slow<.5 then b.relaxed=false end
  if b.slow>=24 then fail(now,'sustained overload') end
 end
 -- Before the first L, only peek at the persisted mode. Cruise.load owns session
 -- preferences and must still read its own baseline when Studio actually opens.
 local function armed()
  if C.loaded then return C.mode==2 end
  if R.saved==nil then
   R.saved=false
   local path=a.sys:GetProjectSavedDirectory():ToString():gsub('\\','/'):gsub('/+$','')
   if #path>0 then
    local h=io.open(path..'/PBZ_CameraMode_v1.ini','rb')
    if h then R.saved=h:read(48)=='mode=2\n';h:close() end
   end
  end
  return R.saved
 end
 function R.pulse(now,phase,down)
  if a.quick then if buf then reset() end;return end
  if phase=='arming' or (phase=='blocked' and not buf) then return end
  if phase=='wheel' or phase=='blocked' then down=false end
  local ok,why=pcall(function()
   if not armed() then if buf then reset() end;return end
   if not down and buf then buf.mark=nil end
   collect(now,down)
  end)
  if not ok then fail(now-(buf and buf.pauseDebt or 0),why) end
 end
 local function recent(tr)
  local frames={}
  for i=0,tr.count-1 do
   local f=tr.slots[(tr.head-1-i)%tr.cap+1]
   if f.time<buf.mark-window-.16 then break end
   frames[#frames+1]=f
  end
  return frames
 end
 local function nearestFrame(list,time)
  local best,dt
  for _,frame in ipairs(list) do
   local d=math.abs(frame.time-time)
   if not dt or d<dt then best,dt=frame,d end
  end
  return best,dt
 end
 local function undo(row)
  if valid(row.src) and row.src.bHiddenInGame then
   if row.effect and not same(row.src:GetAsset(),row.effect) then return end
   row.src:SetHiddenInGame(false,false)
   assert(not row.src.bHiddenInGame,'unhide refused')
  end
 end
 local function hide(s,m,effect)
  if s.hidden[m:GetAddress()] then return end
  assert(visible(m),'source changed')
  s.hidden[m:GetAddress()]={src=m,effect=effect}
  m:SetHiddenInGame(true,false)
  assert(m.bHiddenInGame,'hide refused')
 end
 local function quiet(o)
  if valid(o) then o:SetVisibility(false,false);o:SetComponentTickEnabled(false) end
 end
 local function clearFrame(ac)
  for _,o in ipairs(ac.shown) do quiet(o) end
  ac.shown={}
 end
 local function restore(ac)
  for _,o in ipairs(ac.shown) do pcall(quiet,o) end
  ac.shown={}
  for k,row in pairs(ac.hidden) do
   local ok=pcall(undo,row)
   if not ok then ok=pcall(undo,row) end
   if not ok then log('restore failed '..tostring(k));R.retry=R.retry or {};R.retry[k]=row end
  end
  ac.hidden={}
 end
 -- No restore/retire calls against a world which is being unloaded.
 function R.forgetWorld()
  buf,active,R.retry,R.untilAt=nil,nil,nil,nil
 end
 function R.retryCleanup()
  if not R.retry then return end
  for k,row in pairs(R.retry) do
   row.attempt=(row.attempt or 0)+1
   if pcall(undo,row) or row.attempt>=6 then R.retry[k]=nil end
  end
  if not next(R.retry) then R.retry=nil end
 end
 function R.leave(s)
  local ac=active;active=nil;R.untilAt=nil
  if ac then
   if fx then pcall(fx.clear,ac,true) end
   restore(ac);pcall(destroy,ac.extraOwner)
   report(ac)
   log(('Perf34 renderOverCap=%d'):format(ac.overCap or 0))
   log(('Perf31 fx reused=%d resets=%d savedSteps=%d'):format(ac.reuseCount or 0,ac.resetCount or 0,ac.savedSteps or 0))
   local state=ac.s
   state.rewind=nil;state.past=nil
   if state.cruise then state.cruise.point=ac.point end
   log('restored; seeks='..ac.changes..' peakEnemies='..(ac.peak or 0)..' fxBuilt='..(ac.fxBuilt or 0)..' fxSteps='..(ac.fxSteps or 0)..' historicalParts='..(ac.rebuilt or 0)..' fxSkipped='..(ac.skipped or 0)..' fxFailed='..(ac.rejected or 0))
   -- A normal return to the same pawn freezes recording time for the photo
   -- session only. Preserve the ring across immediate retakes, never on disable.
   if s==state and state.resumeAt and state.cruise and state.cruise.owns and buf and not R.retry then
    buf.pauseDebt=(buf.pauseDebt or 0)+math.max(0,state.resumeAt-ac.born)
    buf.mark=nil
    return
   end
  end
  reset()
 end
 local function begin(s,now)
  local b=buf
  if not b or not b.mark or now-(b.pauseDebt or 0)-b.mark>=.25 or not s.cruise or not s.cruise.owns or not same(s.cruise.world,b.world)
   or not same(b.p,a.pawn) or not usable(b.hero) or b.hero.count<2 then reset();return end
  local list=recent(b.hero)
  local span=math.min(window,b.mark-list[#list].time)
  if span<.04 then reset();return end
  local ac={s=s,born=now,materialCounts={},rebuilt=0,stamp={},hero=list,span=span,offset=0,mark=b.mark,hidden={},shown={},extras={},changes=0}
  ac.foes={}
  local count=0
  for _,tr in ipairs(b.foes) do
   local ok,live=pcall(enemy,tr.p)
   if ok and live and usable(tr) and tr.count>0 and b.mark-tr.slots[tr.head].time<.25 then
    ac.foes[#ac.foes+1]={tr=tr,list=recent(tr)};count=count+tr.count
   end
  end
  prune(b,b.mark)
  for _,tr in ipairs(b.departed or {}) do
   local past=recent(tr)
   if #past>0 and #ac.foes<maxActors then
    ac.foes[#ac.foes+1]={tr=tr,list=past,archived=true};count=count+#past
   end
  end
  active=ac;s.rewind=ac
  local d=b.diag or {}
  log(('ready %.3fs player=%d enemy=%d parts=%d tracks=%d sphere=%d npc=%d near=%d faction=%d mesh=%d errors=%d'):format(
   span,#list,count,#b.hero.parts,#ac.foes,d.sphere or 0,d.class or 0,d.near or 0,d.hostile or 0,d.mesh or 0,b.err))
  log('roster departed='..#(b.departed or {})..' pawn='..(d.pawn or 0)..' '..table.concat(d.labels or {},','))
  log(('probe class=%s samples=%d slow=%d max=%.2fms relaxed=%s'):format(
   d.fallback and 'Pawn' or 'RenewalNPC',b.probes,b.bad,b.worst*1000,tostring(not not b.relaxed)))
  report(b)
  for _,r in ipairs(b.rosterHistory or {}) do
   if b.mark-r.time<5.2 then log(('Perf31 roster -%.2fs %s'):format(b.mark-r.time,r.line)) end
  end
  ac.radius=R.radius
  ac.origin=b.hero.slots[b.hero.head].center
  local recorded,info={},{}
  for _,f in ipairs(list) do
   for id,v in pairs(f.parts) do
    if valid(v.mesh) and not recorded[v.mesh:GetAddress()] and #info<20 then
     recorded[v.mesh:GetAddress()]=true
     local ok,name=pcall(function()return v.mesh:GetFullName():match('([^./ ]+)$')end)
     info[#info+1]=ok and name or '?'
    end
   end
  end
  log('recordedParts='..table.concat(info,',')..' skeletalTracks='..#(b.hero.rings or {}))
  for _,e in ipairs(ac.foes) do
   local tr=e.tr
   local summary={}
   pcall(function()
    summary[#summary+1]='main:'..tr.asset:GetFullName()
    local ok,interactor=pcall(function()return tr.m:GetClothingSimulationInteractor(FName('None'))end)
    summary[#summary+1]='clothSim:'..(ok and (valid(interactor) and 'yes' or 'no') or 'unknown')..' blend:'..tostring(field(tr.m,'ClothBlendWeight'))
    local cloth=field(tr.asset,'ClothingAssets')
    if cloth then summary[#summary+1]='clothingAssets:'..#cloth end
   end)
   pcall(function()
    local chaos=StaticFindObject('/Script/ChaosClothAssetEngine.ChaosClothComponent')
    if valid(chaos) then
     components(tr.p,chaos,function(m)
      if m:IsA(chaos) then summary[#summary+1]='chaos:'..m:GetFullName() end
     end)
    end
   end)
   for _,part in ipairs(tr.parts) do
    pcall(function()
     if not part.static then
      local ci=part.m:GetClothingSimulationInteractor(FName('None'))
      if valid(ci) then summary[#summary+1]='simulated:'..part.m:GetFullName() end
     end
    end)
    if part.mount then summary[#summary+1]='socket:'..part.mount.name end
    if part.ring or part.layer then
     local ok,n=pcall(function()return part.mesh:GetFullName()end)
     summary[#summary+1]=(part.layer and 'leader' or 'pose:'..#part.ring.nodes)..'='..(ok and n or '?')
    else pcall(function()summary[#summary+1]='rigid:'..part.mesh:GetFullName()end) end
   end
   log(('NPC30 foe cap=%d pieces=%d overflow=%s %s'):format(tr.cap,#tr.parts,tostring(not not tr.omitted),table.concat(summary,',')))
  end
  if fx then pcall(fx.report,b,ac) end
  -- Prefer a frame containing both fire and a trail. Treat distinct attacks as
  -- separate stops; never invent an effect if the source was absent.
  local highlights={};ac.highlights=highlights
  local x=b.effects
  if x then
   -- Frame list is newest first. Count inclusive intervals once for all
   -- highlight candidates, instead of scanning every pair of effects.
   local starts,ends,concurrent={},{},{}
   for i,c in ipairs(x.clips) do starts[i]=c.samples[1].time;ends[i]=c.last end
   table.sort(starts);table.sort(ends)
   local a0,b0=#starts,#ends
   for i,f in ipairs(list) do
    while a0>0 and starts[a0]>f.time do a0=a0-1 end
    while b0>0 and ends[b0]>=f.time do b0=b0-1 end
    concurrent[i]=a0-b0
   end
   for _,clip in ipairs(x.clips) do
    if not clip.def.unsafe then
     local first=clip.samples[1].time
     local mid=first+(clip.last-first)*.67
     if mid>=b.mark-span and mid<=b.mark then
      local left,right=1,#list
      while left<right do
       local k=(left+right)//2
       if list[k].time>mid then left=k+1 else right=k end
      end
      local idx=left
      if left>1 and math.abs(list[left-1].time-mid)<=math.abs(list[left].time-mid) then idx=left-1 end
      local ft=list[idx].time
      local score=clip.def.rank*2+concurrent[idx]
      if first<=ft and clip.last>=ft then score=score-1 end
      highlights[#highlights+1]={i=idx,score=score}
     end
    end
   end
  end
  -- No captured system? Offer motion peaks, not synthetic particles.
  if #highlights==0 then
   for i=2,#list-1 do
    local f=list[i]
    local speed=math.sqrt(distance(f.t.x,list[i+1].t.x))/math.max(.01,f.time-list[i+1].time)
    for k,v in pairs(f.parts) do
     local prev=list[i+1].parts[k]
     if prev then speed=math.max(speed,math.sqrt(distance(v.t.x,prev.t.x))/math.max(.01,f.time-list[i+1].time)) end
    end
    if speed>50 then highlights[#highlights+1]={i=i,score=speed} end
   end
  end
  table.sort(highlights,function(a,b)return a.score>b.score end)
  local keep={}
  for _,c in ipairs(highlights) do
   local t=list[c.i].time;local free=t>=b.mark-span
   for _,k in ipairs(keep) do if math.abs(t-list[k].time)<.26 then free=false end end
   if free then keep[#keep+1]=c.i end
   if #keep>=8 then break end
  end
  table.sort(keep);ac.highlights=keep
  log(('cuts=%d bulk=%d'):format(#keep,b.bulk or 0))
 end
 function R.enter(s,now)
  local ok,why=pcall(begin,s,now)
  if not ok then R.leave(s);log('ordinary cruise '..tostring(why)) end
 end
 local function place(ac,o,t)
  ac.shown[#ac.shown+1]=o
  set(o,t);o:SetComponentTickEnabled(true);o:SetVisibility(true,false)
  assert(o:IsVisible(),'proxy unavailable')
 end
 local function socketPlace(ac,proxy,parent,t)
  local key=FName(t.name)
  assert(parent:DoesSocketExist(key),'missing historical socket')
  assert(proxy:K2_AttachToComponent(parent,key,0,0,0,false),'attach rejected')
  if t.q then
   proxy:K2_SetRelativeTransform({Translation=t.x,Rotation=t.q,Scale3D=t.scale},false,{},true)
  else
   proxy:K2_SetRelativeLocationAndRotation(t.x,t.r,false,{},true)
   proxy:SetRelativeScale3D(t.scale)
  end
  assert(same(proxy:GetAttachParent(),parent),'wrong parent')
  ac.shown[#ac.shown+1]=proxy
  proxy:SetComponentTickEnabled(true);proxy:SetVisibility(true,false)
  assert(proxy:IsVisible(),'invisible attachment')
 end
 -- Paused preview only: a single skinned follower per cloth, never touch the
 -- live solver/attachment. UE 5.7 blends to skinning with simulation disabled.
 local function clothDouble(ac,key,asset)
  ac.caFailed=ac.caFailed or {}
  if ac.caFailed[key] then error('disabled cloth proxy') end
  ac.caFailed[key]=true
  local p=ac.extraOwner:AddComponentByClass(buf.ca,true,identity,false)
  assert(valid(p),'missing cloth component')
  p:SetVisibility(false,false);p:SetComponentTickEnabled(false)
  p:SetCollisionEnabled(0);p:SetGenerateOverlapEvents(false)
  p:SetEnableSimulation(false)
  local ok=pcall(function()p:SetAsset(asset)end)
  if not ok then p:SetSkinnedAssetAndUpdate(asset,true) end
  -- SetAsset calls UpdateVisibility on registered Chaos components.
  p:SetVisibility(false,false)
  assert(not p:IsSimulationEnabled() and same(p:GetSkinnedAsset(),asset) and p:GetCollisionEnabled()==0,'cloth bind refused')
  return p
 end
 local function present(ac,tr,frame,archived)
  local o=frame.node
  if archived then
   place(ac,o,frame.t)
  else
  assert(valid(o) and valid(tr.m) and same(tr.asset,tr.m:GetSkinnedAsset()),'asset drift')
  if frame.styled~=ac.stamp then materials(o,tr.m);frame.styled=ac.stamp end
  place(ac,o,frame.t)
  hide(ac,tr.m)
  -- Visibility belongs to the current scene. Rendering belongs to the
  -- requested sample, not the actor list at the L edge.
  for _,part in ipairs(tr.parts) do
   local src=part.m
   if valid(src) and same(liveAsset(src,part.static),part.mesh) and visible(src) then hide(ac,src) end
  end
  end
  for id,v in pairs(frame.parts) do
   local part=v.desc
   local src=part.m
   local function display()
    if v.idleHidden then return true end
    if not valid(v.mesh) then return false end
    local q=v.piece
    local live=not archived and valid(src) and same(liveAsset(src,part.static),v.mesh)
    local function style(proxy)
     if live then materials(proxy,src)
     else
      for index,mat in pairs(part.style or {}) do if valid(mat) then proxy:SetMaterial(index,mat) end end
     end
    end
    if q and v.stamp==q.time and valid(q.node) then
     if q.styled~=ac.stamp then style(q.node);q.styled=ac.stamp end
     pcall(idleApply,q.node,v);place(ac,q.node,v.t);return true
    end
    if part.ring and not part.ring.prop then return false end
    local key=tostring(id)..':'..tostring(v.mesh:GetAddress())
     if part.mount then key=key..':slot:'..part.mount.name end
     local proxy=ac.extras[key]
    if not proxy then
     if not ac.extraOwner then ac.extraOwner=owner() end
     proxy=part.chaos and clothDouble(ac,key,v.mesh) or add(ac.extraOwner,v.mesh,part.static)
     if not part.static and not part.layer and live then proxy:CopyPoseFromSkeletalComponent(src) end
     style(proxy);ac.extras[key]=proxy
     if not live or not ac.hidden[id] then ac.rebuilt=ac.rebuilt+1 end
    end
    if part.idleWeapon then pcall(idleApply,proxy,v) end
    if part.layer then proxy:SetLeaderPoseComponent(o,true,false) end
     if part.chaos and ac.caFailed[key] then
      log('Hun28 bound '..v.mesh:GetFullName()..' parent='..(part.mount and part.mount.name or 'pose'))
      ac.caFailed[key]=nil
     end
     if part.mount then
      local ok,err=pcall(socketPlace,ac,proxy,o,part.mount)
      if ok then return true end
      if not ac.socketWarning then log('Time23 socket fallback '..tostring(err));ac.socketWarning=true end
      -- Never apply a world pose to a still-parented proxy.
      if valid(proxy:GetAttachParent()) then proxy:K2_DetachFromComponent(1,1,1) end
     end
     place(ac,proxy,v.t);return true
   end
   local ok,result=pcall(display)
   if not ok or not result then
    local row=ac.hidden[id]
    if row and valid(src) and same(row.src,src) and same(liveAsset(src,part.static),v.mesh) then undo(row);ac.hidden[id]=nil end
    if part.chaos and not ac.caWarn then ac.caWarn=true;log('Hun28 cloth fallback '..tostring(result)) end
    if not ac.missing then ac.missing=true;log('part fallback '..tostring(result)) end
   end
  end
 end
 local function focus()
  if not active or not active.frame then return end
  local m=active.frame.node
  local origin=a.pawn:K2_GetActorLocation()
  for _,name in ipairs({'SC_ChestCenter','Bip001_Spine2','spine_05','Chest','UpperChest','spine_03','pelvis'}) do
   local k=FName(name)
   if m:DoesSocketExist(k) then
    local pos=m:GetSocketLocation(k)
    return {x=pos.X-origin.X,y=pos.Y-origin.Y,z=pos.Z-origin.Z},'time:'..name
   end
  end
  local p=active.frame.t.x
  return {x=p.X-origin.X,y=p.Y-origin.Y,z=p.Z-origin.Z+95},'time:root'
 end
 function R.focus()
  local ok,pt,k=pcall(focus);if ok then return pt,k end
 end
 local function seek(s,ratio,now)
  local ac=active
  if not ac or s~=ac.s or not s.cruise or s.queue or s.firing or s.review then return end
  if ratio==false then
   if fx then fx.clear(ac,false) end
   restore(ac)
   ac.frame=nil;ac.offset=0;ac.want=nil;ac.update=nil
   s.past=nil;s.cruise.point=ac.point;s.nextFrame=0
   return
  end
  local frame=nearestFrame(ac.hero,ac.mark-ac.span*(1-ratio))
  if ac.mark-frame.time>window then
   for i=#ac.hero,1,-1 do
    if ac.mark-ac.hero[i].time<=window then frame=ac.hero[i];break end
   end
  end
  if frame==ac.frame then ac.want=nil;return end
  ac.want=nil
  if not ac.frame then ac.point=s.cruise.point end
  clearFrame(ac)
  present(ac,buf.hero,frame)
  local shown=0
  for _,entry in ipairs(ac.foes) do
   local tr=entry.tr
   local f,delta=nearestFrame(entry.list,frame.time)
   -- Bracketed samples only: avoid flashing back to the live position during
   -- a wheel/input gap. Never extrapolate before spawn or after departure.
   local between=frame.time>=entry.list[#entry.list].time and frame.time<=entry.list[1].time
   local tolerance=(tr.cap==28 or between) and .26 or .15
   if entry.archived then
    if frame.time<=entry.list[1].time+.025 and frame.time>=entry.list[#entry.list].time-.025
     and delta<tolerance and valid(f.node) and valid(tr.asset) then
     if f.styled~=ac.stamp then
      for index,mat in pairs(tr.style or {}) do if valid(mat) then f.node:SetMaterial(index,mat) end end
      f.styled=ac.stamp
     end
     present(ac,tr,f,true);shown=shown+1
    end
   elseif delta<tolerance and valid(tr.m) and valid(f.node) and same(tr.asset,tr.m:GetSkinnedAsset()) then
    present(ac,tr,f);shown=shown+1
   else
    -- No invented location before the first sample.
    for key,row in pairs(ac.hidden) do
     if same(row.src,tr.m) then undo(row);ac.hidden[key]=nil end
    end
    for _,v in ipairs(tr.parts) do
     local row=ac.hidden[v.id];if row then undo(row);ac.hidden[v.id]=nil end
    end
   end
  end
  ac.peak=math.max(ac.peak or 0,shown)
  if fx then fx.seek(buf,ac,frame,now,hide) end
  ac.frame=frame;ac.offset=math.max(-ac.span,frame.time-ac.mark)
  ac.changes=ac.changes+1;ac.update=2
  s.past=true;s.nextFrame=0;s.lastInput=now;s.cruise.point=nil
  if ac.changes==1 then log(('seek %.3f visible=%d'):format(ac.offset,#ac.shown)) end
 end
 function R.pick(s,k)
  local ac=s.rewind
  if not ac or s.queue or s.review or s.firing then return end
  local index=1
  if k=='T' then
   if #ac.highlights==0 then return end
   ac.cut=(ac.cut or 0)%#ac.highlights+1
   index=ac.highlights[ac.cut]
  else
   for i,f in ipairs(ac.hero) do if f==ac.frame then index=i;break end end
   index=math.max(1,math.min(#ac.hero,index+(k=='Z' and 1 or -1)))
  end
  return math.max(0,1+(ac.hero[index].time-ac.mark)/ac.span)
 end
 local function update(s,now,ratio)
  local ac=active
  if not ac or ac.s~=s then return end
  if ac.frame and (not valid(ac.frame.node) or not valid(buf.hero.m) or not buf.hero.m.bHiddenInGame) then error('historical view lost') end
  if ratio~=nil or ac.want then
   local start=cpu()
   if ratio~=nil then seek(s,ratio,now) else seek(s,ac.want,now) end
   meter(ac,'seekTime',start)
  end
  if fx and ac.fxPending then
   local start=cpu();local ok,why=pcall(fx.pump,ac,now);meter(ac,'fxPump',start)
   if not ok then
    fx.clear(ac,true);ac.fxFailed=true;log('FX fallback: '..tostring(why))
    for key,row in pairs(ac.hidden) do
     if row.effect then undo(row);ac.hidden[key]=nil end
    end
   end
  end
  if ac.update then
   ac.update=ac.update-1
   if ac.update<=0 then
    ac.update=nil;s.cruise.point=R.focus()
   end
  end
 end
 function R.step(s,now,ratio)
  local ok,why=pcall(update,s,now,ratio)
  if not ok then
   R.leave(s);log('reverted to live: '..tostring(why))
   s.msg='回溯不可用 · 已恢复现场';s.untilAt=now+2
  end
 end
 return R
end
