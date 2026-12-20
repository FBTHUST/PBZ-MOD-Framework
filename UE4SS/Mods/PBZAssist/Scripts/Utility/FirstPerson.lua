-- FP1. A view-target and a private, collisionless body. Never write to a live
-- bone, input mapping, global clip plane, or camera manager.
return function(a,dir)
 local valid,same=a.valid,a.same
 local F={}
 local near,back,height=2,7,0
 local active,retry=nil,nil
 local function log(t)print('[PBZUtility][FP1] '..tostring(t)..'\n') end
 local function prop(o,n)return o:GetPropertyValue(n) end
 local function opt(o,n)local ok,v=pcall(prop,o,n);if ok then return v end end
 local function clamp(v,l,h)return math.min(h,math.max(l,v)) end
 local function vec(x,y,z)return {X=x,Y=y,Z=z} end
 local function mix(x,y,p)return x+(y-x)*p end
 local function len(x,y,z)return math.sqrt(x*x+y*y+z*z) end
 local function dist(u,v)return len(u.X-v.X,u.Y-v.Y,u.Z-v.Z) end
 local function lerp(u,v,p)return vec(mix(u.X,v.X,p),mix(u.Y,v.Y,p),mix(u.Z,v.Z,p)) end
 local function class(n)
  local c=StaticFindObject('/Script/Engine.'..n);assert(valid(c),'missing '..n);return c
 end
 local function visible(m)
  return valid(m) and m:IsVisible() and not m.bHiddenInGame and valid(m:GetOwner()) and not m:GetOwner().bHidden
 end
 local function live()
  local pawn=a.pawn
  local host=opt(a.ctl,'Host')
  if valid(host) and same(opt(host,'BoundActor'),pawn) and opt(host,'CinematicWorker')~=true then
   local v=opt(host,'ReplacementMesh')
   if visible(v) and same(v:GetOwner(),host) and valid(v:GetSkinnedAsset()) then return v,true end
  end
  local m=pawn.Mesh
  if valid(m) and same(m:GetOwner(),pawn) and valid(m:GetSkinnedAsset()) then return m,false end
 end
 local function name(x)return x and (type(x)=='string' and x or x:ToString()) or '' end
 local function bone(m,n)
  local k=FName(n)
  if m:GetBoneIndex(k)>0 then return k end
 end
 local function socket(m,n)
  local k=FName(n)
  if m:DoesSocketExist(k) then return k end
 end
 local function rig(m,mod)
  local anchor=mod and socket(m,'SC_HeadCenter')
  local head=anchor and m:GetSocketBoneName(anchor)
  if not head or m:GetBoneIndex(head)<=0 then
   local options=mod and {'Bip001_Head','Bip001-Head','Bip001 Head','head','Head_M','J_Bip_C_Head'} or {'head'}
   head=nil
   for _,n in ipairs(options) do head=bone(m,n);if head then break end end
  end
  assert(head and name(head):lower():find('head',1,true),'no verified head bone')
  local mask=head
  local parent=m:GetParentBone(head)
  if parent and name(parent):lower():find('neck',1,true) then mask=parent end
  local l,r=bone(m,'FACIAL_L_Eye'),bone(m,'FACIAL_R_Eye')
  if not (l and r) then l,r=bone(m,'eye_l'),bone(m,'eye_r') end
  -- FP40: cache the source rig, never sample the zero-scale proxy.
  local neck=mask~=head and socket(m,name(mask)) or nil
  local chest=bone(m,mod and 'Bip001_Spine2' or 'spine_05')
  if not chest then chest=bone(m,'spine_03') or bone(m,'Bip001-Spine2') end
  return {head=head,mask=mask,neck=neck,chest=chest,anchor=anchor or head,front=anchor and socket(m,'SC_HeadForward'),up=mod and socket(m,'SC_HeadUp'),left=l,right=r}
 end
 local function eyes(s)
  local r,m=s.rig,s.m
  local c=m:GetSocketLocation(r.anchor)
  local height=4.6
  if r.left and r.right then
   local l,b=m:GetSocketLocation(r.left),m:GetSocketLocation(r.right)
   local sep=dist(l,b)
   if sep>1 and sep<15 and dist(c,l)<24 then height=clamp((l.Z+b.Z)*.5-c.Z,0,9) end
  elseif r.up then
   local up=m:GetSocketLocation(r.up)
   height=clamp(dist(c,up),2,7)
  end
  return vec(c.X,c.Y,c.Z+height)
 end
 local identity={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
 local transparent={R=0,G=0,B=0,A=0}
 local function cast(s,start,target,radius)
  local d=dist(start,target)
  if d<.01 then return 1 end
  local out={}
  if not a.sys:SphereTraceSingle(s.p,start,target,radius,0,false,s.ignore,0,out,true,transparent,transparent,0) then return 1 end
  local hit=out.OutHit or out
  if hit.bStartPenetrating then return 0 end
  return clamp(((hit.Distance or 0)-1.75)/d,0,1)
 end
 -- World-space markers avoid assuming a shared head-bone axis.
 local function facing(s)
  local m,r=s.m,s.rig
  local c=m:GetSocketLocation(r.anchor)
  local front,bias
  if r.front then
   front=m:GetSocketLocation(r.front);bias=0
  elseif r.left and r.right then
   local l,b=m:GetSocketLocation(r.left),m:GetSocketLocation(r.right)
   front=lerp(l,b,.5)
   -- Hun eye midpoint lies above the skull pivot, not on its forward axis.
   bias=36
  else return end
  local x,y,z=front.X-c.X,front.Y-c.Y,front.Z-c.Z
  local xy=math.sqrt(x*x+y*y)
  if xy<.15 or len(x,y,z)>30 then return end
  return math.deg(math.atan(y,x)),clamp(math.deg(math.atan(z,xy))-bias,-78,76)
 end
 local function releaseLook(s)
  if s.follow and valid(s.pc) then s.pc:SetIgnoreLookInput(false) end
  s.follow=false
 end
 function F.ownsLook(pc)
  return active and active.follow and same(pc,active.pc) or false
 end
 -- FP1.5. Restrict the eye relative to the *current* pawn forward axis.
 -- Do not limit world yaw or use the animated neck / an offset mesh root.
 local function wrap(d)return (d+180)%360-180 end
 -- 1:1 in the middle. Last 32 degrees of demand travel 20 degrees;
 -- slope 1 at the knee, 1/4 at the stop, no soft-zone drift at rest.
 local function shoulder(d,limit)
  local start=limit-20
  local x=math.abs(d)-start
  if x<=0 then return d end
  x=math.min(32,x)
  return (d<0 and -1 or 1)*(start+x-12*(x/32)^2)
 end
 local mouseKey={KeyName=FName('MouseX')}
 local padKey={KeyName=FName('Gamepad_RightX')}
 local function wheelBinding()return a.bindings and a.bindings.wheel or {KeyName=FName('L')} end
 local function rawAxis(pc)return pc:GetInputVectorKeyState(mouseKey).X end
 local function trimInput(s,rot,body,amount,stop)
  -- Consume outward overflow only while the player is actually looking.
  -- Never feed the softened output back into the next frame's input.
  if s.passive or s.frames==0 or math.abs(amount)<=stop+.01 or a.lock or a.studio or a.pendingPhoto then return end
  local pc=s.pc
  if pc:IsInputKeyDown(wheelBinding()) or pc:IsLookInputIgnored() or pc:IsMoveInputIgnored() then return end
  local mx=pc:GetInputAnalogKeyState(mouseKey) or 0
  if mx==0 then
   local ok,raw=pcall(rawAxis,pc)
   if ok and type(raw)=="number" then mx=raw end
  end
  local pad=pc:GetInputAnalogKeyState(padKey) or 0
  if mx*amount<=0 and (math.abs(pad)<.12 or pad*amount<=0) then return end
  pc:SetControlRotation({Yaw=wrap(body+(amount<0 and -stop or stop)),Pitch=rot.Pitch,Roll=rot.Roll})
 end
 -- FP19: combat belongs to the original Hun AnimInstance, not the skin.
 local function battle(s)
  local anim=s.p.Mesh:GetAnimInstance()
  if valid(anim) then return opt(anim,'GameplayTag_IsInCombat') end
 end
 local function updateBattle(s,now)
  if now<(s.nextState or 0) then return end
  local ok,v=pcall(battle,s)
  local known=ok and type(v)=='boolean'
  s.nextState=now+(known and .05 or .5)
  if known then s.stateAt=now elseif now-(s.stateAt or -10)<.6 then return end
  local fighting=known and v or false
  if s.fighting~=fighting then
   log('FP19 combat='..(known and tostring(v) or 'unknown'))
   s.recenter=s.fighting and not fighting and .32 or nil
   s.side=nil;s.fighting=fighting
  end
 end
 -- Calibrate each forward axis separately, including mirrored eye rigs.
 local function apply(q,v,inverse)
  local x,y,z,w=q.X,q.Y,q.Z,q.W
  assert(math.abs(x*x+y*y+z*z+w*w-1)<.01)
  if inverse then w=-w end
  local a,b,c=2*(y*v.Z-z*v.Y),2*(z*v.X-x*v.Z),2*(x*v.Y-y*v.X)
  return vec(v.X+w*a+y*c-z*b,v.Y+w*b+z*a-x*c,v.Z+w*c+x*b-y*a)
 end
 local function eyeAim(s,yaw,pitch)
  local l=s.m:GetSocketTransform(s.rig.left,0).Rotation
  local r=s.m:GetSocketTransform(s.rig.right,0).Rotation
  if not s.axisL then
   local h,v=math.rad(yaw),math.rad(pitch)
   local d=vec(math.cos(h)*math.cos(v),math.sin(h)*math.cos(v),math.sin(v))
   s.axisL,s.axisR=apply(l,d,true),apply(r,d,true)
   log('FP19 gaze=dual calibrated')
  end
  local x,y=apply(l,s.axisL),apply(r,s.axisR)
  if dist(x,y)>.4 then return yaw,pitch end
  local v=lerp(x,y,.5)
  local h=wrap(math.deg(math.atan(v.Y,v.X))-yaw)
  local p=math.deg(math.atan(v.Z,len(v.X,v.Y,0)))-pitch
  if math.abs(h)>40 or math.abs(p)>32 then return yaw,pitch end
  return yaw+clamp(h,-22,22),pitch+clamp(p,-14,14)
 end
 local function bounded(s,dt,body,speed,yaw,pitch,rot)
  s.pace=mix(s.pace or speed,speed,1-math.exp(-dt*7))
  if s.fighting then
   local t=(s.follow or s.bell or s.tracking) and 1-math.exp(-dt*(s.tracking and 16 or 10)) or 1
   pitch=clamp(wrap(pitch),-89,89)
   s.yaw=((s.yaw or yaw)+wrap(yaw-(s.yaw or yaw))*t)%360
   s.pitch=mix(s.pitch or pitch,pitch,t)
   s.localYaw=wrap(s.yaw-body)
   return s.yaw,s.pitch
  end
  local tilt=wrap(pitch)
  local pitchLimit=tilt<0 and 72 or 65
  if math.abs(tilt)<=pitchLimit-20 or s.follow or s.bell or s.tracking then s.seamPitch=nil end
  pitch=s.seamPitch and clamp(tilt,-72,65) or shoulder(tilt,pitchLimit)
  local limit=78-12*s.pace-12*clamp((math.abs(pitch)-48)/24,0,1)
  local aim=wrap(yaw-body)
  -- At +/-180 the shortest arc has two possible signs. Hold the shoulder
  -- used to enter the rear sector until the target comes back to the side.
  if math.abs(aim)>130 and s.side then aim=s.side*math.abs(aim) end
  if math.abs(aim)>70 then s.side=aim<0 and -1 or 1 else s.side=nil end
  if rot then trimInput(s,rot,body,aim,limit+12) end
  if math.abs(aim)<=limit-20 or s.follow or s.bell or s.tracking then s.seamYaw=nil end
  local offset=s.seamYaw and clamp(aim,-limit,limit) or shoulder(aim,limit)
  if s.yaw then
   local old=wrap(s.yaw-body)
   -- A sudden reversal of the player takes the camera with the body,
   -- not along an orbit through the back.
   if math.abs(old)>135 then old=s.localYaw or 0 end
   old=clamp(old,-limit,limit)
   if s.follow or s.bell or s.tracking then
    local t=1-math.exp(-dt*(s.tracking and 16 or 10))
    offset=mix(old,offset,t);pitch=mix(s.pitch,pitch,t)
   elseif dt>0 then
    offset=old+clamp(offset-old,-900*dt,900*dt)
   end
  end
  if s.recenter and s.yaw then
   local t=math.min(1,dt/s.recenter)
   s.recenter=s.recenter-dt
   if t<1 then
    s.yaw=(s.yaw+wrap(body+offset-s.yaw)*t)%360
    s.localYaw=wrap(s.yaw-body);s.pitch=mix(s.pitch,pitch,t)
    return s.yaw,s.pitch
   end
   s.recenter=nil
  end
  s.localYaw=clamp(offset,-limit,limit)
  s.yaw=(body+s.localYaw)%360
  s.pitch=pitch
  return s.yaw,pitch
 end

 -- Bell is a visual override, not a change to the player's B flag or input locks.
 local bellClip='/HuaShira/Characters/Hero/Hero_Hun/Animation/Interface/Hun_BellInterface_Montage.Hun_BellInterface_Montage'
 local function ringing(s)
  local ai=s.p.Mesh:GetAnimInstance()
  if not valid(ai) then return false end
  local mt=ai:GetCurrentActiveMontage()
  return valid(mt) and mt:GetFullName():match('^%S+ (.+)$')==bellClip
 end
 local function menuVisible(s,w)
  if not valid(w) or not w:IsInViewport() or not w:IsVisible() then return false end
  local owner=w:GetOwningPlayerPawn()
  if valid(owner) then return same(owner,s.p) end
  local gi=a.gs:GetGameInstance(s.p)
  if not valid(gi) or a.gs:GetNumLocalPlayerControllers(s.p)~=1 or not same(w:GetOuter(),gi) then return false end
  local ok,world=pcall(function()return w:GetWorld()end)
  return not ok or not valid(world) or same(world,s.world)
 end
 local function bellMenu(s)
  if s.bellWidget then
   local ok,visible=pcall(menuVisible,s,s.bellWidget)
   if ok and visible then return true end
   s.bellWidget=nil
  end
  if not s.passive or (s.nextMenu and s.at<s.nextMenu) then return false end
  s.nextMenu=s.at+.35
  for _,w in ipairs(FindAllOf('W_BellMenu_C') or {}) do
   local ok,shown=pcall(menuVisible,s,w)
   if ok and shown then s.bellWidget=w;return true end
  end
 end
 local function bellState(s)
  if a.studio or a.lock or a.pendingPhoto then return end
  if s.nextBell and s.at<s.nextBell and s.wasPassive==s.passive then return end
  s.nextBell=s.at+.08;s.wasPassive=s.passive
  local ok,anim=pcall(ringing,s)
  local good,ui=pcall(bellMenu,s)
  if (ok and anim) or (good and ui) then
   s.lastBell=s.at
   if not s.bell then
    s.bell=true;s.handoff=nil
    log('FP43 bell enter previous='..(s.follow and 'tracking' or 'free'))
   end
  elseif s.bell and s.at-s.lastBell>.22 then
   s.bell=nil
   if not s.follow then s.handoff=true end
   log('FP43 bell exit restore='..(s.follow and 'tracking' or 'free'))
  end
 end
 -- FP45. Observe the local player's confirmed phases, not raw input.
 local execBase='/PBZCombatAsset/Prototypes/Abilities/Base/Execution/PBZ_CombatExecutionAbilityBase.PBZ_CombatExecutionAbilityBase_C'
 local dodgeBase='/PBZDeflectSystem/Abilities/BP_PlayerPerfectDodge_Base.BP_PlayerPerfectDodge_Base_C'
 local specials={
  Couter='/PBZCombatAsset/ActorData/Players/Hun/Abilities/ShachiAbility/TieKuangQuanTao/GA_TieKuangQuanTao_GuardPoint.GA_TieKuangQuanTao_GuardPoint_C',
  GrabSuccess='/PBZCombatAsset/ActorData/Players/Hun/Abilities/DualHook/Default/GA_Hun_DualHook_GEx.GA_Hun_DualHook_GEx_C',
  Main='/PBZCombatAsset/ActorData/Players/Hun/Abilities/Common/GA_Hun_PerfectDodge_TroopKick_Red.GA_Hun_PerfectDodge_TroopKick_Red_C'}
 local perfect={RS_1=true,RS_2=true,RS_3=true,LS_1=true,JumpKick=true,HighJumpAttack=true,Grenades=true}
 local function method(v,k)
  local ok,fn=pcall(function()return v[k]end)
  if ok and type(fn)=='function' then return fn end
 end
 local function unwrap(v)
  for i=1,3 do
   if v==nil then return end
   if method(v,'IsValid') then if valid(v) then return v end;return end
   local get=method(v,'get') or method(v,'Get')
   if type(get)~='function' then return end
   v=get(v)
  end
 end
 local function localAbility(s,ab)
  return valid(ab) and same(ab:GetAvatarActorFromActorInfo(),s.p)
 end
 local function mark(s,kind,span,ab,tl)
  local t=a.gs:GetRealTimeSeconds(s.p)
  if s.motion and s.motion.tl and not tl and t-s.motion.at<.12 then return end
  s.motion={kind=kind,at=t,untilAt=t+span,ab=ab,tl=tl}
  if kind=='execution' then s.execUntil=t+6 else s.dodgeUntil=t+1.25 end
 end
 -- Preserve the FP50 camera if the optional lens extension is missing.
 local fx
 if dir then
  local ok,v=pcall(function()
   return assert(loadfile(dir..'Combat51.lua'))()(a,valid,same,visible,socket,name,clamp,log)
  end)
  if ok then fx=v else log('FP51 unavailable '..tostring(v)) end
 end
 local arm52
 if fx and dir then
  local ok,v=pcall(function()return assert(loadfile(dir..'Arm52.lua'))()(valid,same,name,clamp,log) end)
  if ok then arm52=v else log('FP52 arm module unavailable '..tostring(v)) end
 end
 local function strike52(s,ab,tl)
  local ok,msg=pcall(fx.attack,s,ab,tl)
  if not ok and not s.warnStrike52 then s.warnStrike52=true;log('FP52 attack unavailable '..tostring(msg)) end
 end
 local function onTask52(s,ctx,ability,_,timeline)
  local ab=unwrap(ability)
  if not localAbility(s,ab) then return end
  local tl=unwrap(timeline)
  if not valid(tl) or tl:GetFullName():match('[:%.]([^:%.]+)$')~='Main' then return end
  strike52(s,ab,tl)
 end
 local function onTimeline(s,ctx,ref)
  local ab=ctx:get()
  if not localAbility(s,ab) then return end
  local tl=ref:get()
  if not valid(tl) then return end
  local phase=tl:GetFullName():match('[:%.]([^:%.]+)$')
  if fx and phase=='Main' then strike52(s,ab,tl) end
  if phase~='ExecutionTimeline' and not perfect[phase] and not specials[phase] then return end
  if not same(tl:GetOuter(),ab) then return end
  if specials[phase] then
   if ab:GetClass():GetFullName():match('^%S+ (.+)$')~=specials[phase] then return end
  else
   local base=StaticFindObject(phase=='ExecutionTimeline' and execBase or dodgeBase)
   if not valid(base) or not ab:IsA(base) then return end
  end
  local exec=phase=='ExecutionTimeline'
  mark(s,exec and 'execution' or phase=='Main' and 'red-dodge' or specials[phase] and 'black-'..phase or 'perfect-dodge',exec and 6 or 2.5,ab,tl)
 end
 local function onEvade(s,ctx,source,_,result)
  if result:get()~=true or not localAbility(s,ctx:get()) then return end
  local enemy=unwrap(source:get())
  if enemy and not same(enemy,s.p) then mark(s,'perfect-dodge',.60) end
 end
 local function onImpact(s,_,ability,handle,result)
  local d=result:get()
  if not d or not d.DeflectResult or name(d.DeflectResult.TagName)~='Deflect.Result.Perfect' then return end
  if not localAbility(s,unwrap(ability:get())) or not same(unwrap(d.DefenderAvatar),s.p) then return end
  local enemy=unwrap(d.SourceAvatar)
  if not enemy or same(enemy,s.p) then return end
  local id=tostring(handle:get())..':'..enemy:GetAddress()
  if id==s.lastHit and s.at-s.lastHitAt<.18 then return end
  s.lastHit=id;s.lastHitAt=s.at
  mark(s,'perfect-guard',.50)
  if fx then pcall(fx.guard,s) end
 end
 local callbacks={
  {'/Script/LegoAbility.LegoAbility:PlayTimeline',onTimeline},
  {'/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:OnEvadeDamage',onEvade},
  {'/PBZDeflectSystem/BPL_DeflectUtils.BPL_DeflectUtils_C:Play Impact',onImpact}}
 if fx then callbacks[4]={'/Script/ProjectPBZ.PBZCharacter:OnDamage',fx.hit} end
 if fx then callbacks[5]={'/Script/LegoAbility.LGATask_PlayTimeline:PlayTimeline',onTask52} end
 local function bind(s)
  if s.at<(s.bindAt or -1) then return end
  s.bindAt=s.at+3
  for _,row in ipairs(callbacks) do
   if not row.live and valid(StaticFindObject(row[1])) then
    local ok,id=pcall(RegisterHook,row[1],function(...)
     local x=active
     if a.fpTravelling or not x or x.passive or a.studio or a.pendingPhoto or a.lock then return end
     local good,err=pcall(row[2],x,...)
     if not good and not row.warn then row.warn=true;log('FP45 event error '..row[1]..' '..tostring(err)) end
    end)
    row.live=ok and type(id)=='number'
    if row.live or not row.tried then log('FP45 hook '..row[1]..' '..tostring(row.live)) end
    row.tried=true
   end
  end
 end
 local function timelineLive(s,q)
  if not valid(q.tl) or not localAbility(s,q.ab) then return false end
  if opt(q.ab,'bIsActive')==false then return false end
  return q.ab:IsPlayingTimeline(q.tl)==true
 end
 local function motionState(s)
  local q=s.motion
  if not q then return end
  local age=s.at-q.at
  if age<0 or s.at>=q.untilAt then s.motion=nil;return end
  if q.tl and age>.1 and s.at>=(q.check or 0) then
   q.check=s.at+.05
   local ok,live=pcall(timelineLive,s,q)
   if (ok and not live) or (not ok and age>(q.kind=='execution' and 2.6 or .65)) then s.motion=nil end
  end
 end
 -- FP47. Only game-reported targets, never scan or change the game's lock.
 local function targeting(s)
  local tc=s.targeting
  if valid(tc) and same(tc:GetOwner(),s.p) then return tc end
  if s.at<(s.findTC or 0) then return end
  s.findTC=s.at+.30
  local cl=StaticFindObject('/Script/SGameCombatSystem.TargetingComponent')
  if valid(cl) then
   tc=s.p:GetComponentByClass(cl)
   if valid(tc) and same(tc:GetOwner(),s.p) then s.targeting=tc;return tc end
  end
 end
 local function lockActor(s,ignore)
  local v=unwrap(s.p:GetLockingTarget(ignore))
  if v and not same(v,s.p) and same(v:GetWorld(),s.world) then return v end
 end
 local function socketPoint(s,tc,enemy,useOut)
  local t
  if useOut then
   local out={};tc:GetLockTarget(out);t=out.Target or out
  else t=tc:GetPropertyValue('LockTarget') end
  local c=unwrap(t.Component)
  if not c then return end
  local owner=c:GetOwner()
  if not valid(owner) or same(owner,s.p) or same(owner,s.pc) or not same(owner:GetWorld(),s.world)
     or (enemy and not same(owner,enemy)) then return end
  return c:GetSocketLocation(t.SocketName),owner
 end
 local function postPoint(s)
  local ai=s.p.Mesh:GetPostProcessInstance()
  local out={}
  if valid(ai) and ai:GetLockTargetLocation(out)==true then return out.OutLocation or out end
 end
 local function point(v)
  return v and type(v.X)=='number' and type(v.Y)=='number' and type(v.Z)=='number' and
   math.abs(v.X)<1e9 and math.abs(v.Y)<1e9 and math.abs(v.Z)<1e9
 end
 local function read(fn,...)
  local ok,v,w=pcall(fn,...)
  if ok then return v,w end
 end
 local function hasTarget(tc)return tc:HasLockTarget() end
 local function widgetPoint(tc)
  local w=unwrap(tc.LockWidget)
  if w and w:IsVisible() then return w:K2_GetComponentLocation(),w:GetAddress() end
 end
 local function gameAim(s)
  local hard=read(lockActor,s,true)
  local tc=read(targeting,s)
  local locked=tc and read(hasTarget,tc)
  local enemy=hard
  if locked then
   local v,owner=read(socketPoint,s,tc,hard,false)
   if not point(v) then v,owner=read(socketPoint,s,tc,hard,true) end
   if point(v) then return vec(v.X,v.Y,v.Z),owner:GetAddress(),'socket' end
  end
  if not enemy and (locked or s.fighting) then enemy=read(lockActor,s,false) end
  if not enemy and not locked then return end
  local v=read(postPoint,s)
  local id=enemy and enemy:GetAddress() or tc:GetAddress()
  if point(v) and (v.X~=0 or v.Y~=0 or v.Z~=0) then return vec(v.X,v.Y,v.Z),id,'post' end
  if locked and not hard then
   local w=read(widgetPoint,tc)
   if point(w) and (w.X~=0 or w.Y~=0 or w.Z~=0) then return vec(w.X,w.Y,w.Z),id,'widget' end
  end
  if enemy then
   v=enemy:K2_GetActorLocation()
   if point(v) then return vec(v.X,v.Y,v.Z),id,hard and 'actor' or 'soft' end
  end
 end
 local function combatCamera(s)
  if not s.bound then
   local ok=pcall(bind,s)
   s.bound=ok and callbacks[1].live and callbacks[2].live and callbacks[3].live and (not fx or callbacks[4].live and callbacks[5].live)
  end
  motionState(s)
  local key=s.motion and s.motion.kind
  if key~=s.tracking then
   if not key and not s.follow and not s.bell then s.handoff=true end
   if key then s.handoff=nil end
   s.tracking=key;log('FP45 action='..(key or 'end')..' B='..tostring(not not s.follow))
  end
  local aim,id,src
  if not s.passive and not a.studio and not a.pendingPhoto and not a.lock then
   local ok,v,e,h=pcall(gameAim,s)
   if ok then aim,id,src=v,e,h
   elseif not s.warnAim then s.warnAim=true;log('FP47 lock unavailable '..tostring(v)) end
   if s.fighting and s.at>=(s.nextAimLog or 0) then
    s.nextAimLog=s.at+2
    log('FP47 lock='..(src or 'none')..' z='..tostring(aim and aim.Z or '-')..' action='..(key or '-'))
   end
  end
  if id~=s.aimId or src~=s.aimSrc then
   if id then
    if s.at>=(s.centerLog or 0) or src~=s.aimSrc then s.centerLog=s.at+.4;log('FP45 center '..src) end
   elseif not key and not s.bell and not s.follow and not s.passive and not a.lock and not a.studio and not a.pendingPhoto then
    s.handoff=true
   end
  end
  s.aim=aim;s.aimId=id;s.aimSrc=src
  if aim then s.handoff=nil end
 end
 -- Aim from the final collision-adjusted optical center, not the pawn origin.
 local function lens(s,pos,body,yaw,pitch)
  if s.aim then
   local x,y,z=s.aim.X-pos.X,s.aim.Y-pos.Y,s.aim.Z-pos.Z
   local xy=math.sqrt(x*x+y*y)
   if xy>.1 or math.abs(z)>.1 then
    if xy>.1 then yaw=math.deg(math.atan(y,x)) end
    pitch=clamp(math.deg(math.atan(z,xy)),-89.9,89.9)
    s.yaw=yaw;s.pitch=pitch;s.localYaw=wrap(yaw-body)
   end
  end
  return pos,{Pitch=pitch,Yaw=yaw,Roll=s.lean}
 end
 -- Transfer the last rendered heading once, never rotate the pawn or replay old input.
 local function freeAim(s)
  local pc=s.pc
  local rot=pc:GetControlRotation()
  if not s.handoff or not s.yaw then return rot end
  s.seamYaw=true;s.seamPitch=true
  local fresh={Yaw=wrap(s.yaw),Pitch=wrap(s.pitch),Roll=rot.Roll}
  if s.passive or a.lock or a.studio or a.pendingPhoto or pc:IsLookInputIgnored() or pc:IsMoveInputIgnored() then
   return fresh
  end
  local ok=pcall(function()pc:SetControlRotation(fresh)end)
  if not ok then log('FP43 control rotation unavailable') end
  s.handoff=nil;s.side=nil
  return fresh
 end
 local function direction(s,dt,body,speed)
  bellState(s)
  combatCamera(s)
  local down=s.pc:IsInputKeyDown({KeyName=FName('B')})
  local manual=not s.bell and not s.tracking and not s.resumeFollow and down and s.bHeld==false
  local edge=s.resumeFollow or manual
  s.resumeFollow=nil
  s.bHeld=down
  local yaw,pitch,rot
  if edge and not s.passive and not a.studio and not a.lock and not s.pc:IsInputKeyDown(wheelBinding()) then
   if s.follow then
    releaseLook(s);s.handoff=true;if manual then s.toastEnd=s.at+2 end;log('B=free')
   else
    yaw,pitch=facing(s)
    if yaw and not s.pc:IsLookInputIgnored() then
     s.pc:SetIgnoreLookInput(true);s.follow=true;s.handoff=nil;if manual then s.toastEnd=s.at+2 end;log('B=head forward='..(s.rig.front and name(s.rig.front) or 'eye-midpoint'))
    else log('B unavailable: no reliable face direction or input locked') end
   end
  end
  if s.aim then
   s.localYaw=wrap((s.yaw or body)-body)
   return s.yaw or body,s.pitch or 0
  end
  if s.follow or s.bell or s.tracking then
   if not yaw then yaw,pitch=facing(s) end
   if yaw and s.rig.left and s.rig.right and not s.noEyes then
    local ok,h,v=pcall(eyeAim,s,yaw,pitch)
    if ok then yaw,pitch=h,v else s.noEyes=true;log('FP19 gaze=face fallback') end
   end
   if yaw then s.faceOffset,s.facePitch=wrap(yaw-body),pitch end
   yaw,pitch=yaw or body+(s.faceOffset or 0),pitch or s.facePitch or 0
  else
   rot=freeAim(s)
   yaw,pitch=rot.Yaw,rot.Pitch
  end
  return bounded(s,dt,body,speed,yaw,pitch,rot)
 end
 -- Filter in character axes, not world axes. Bound error in cm even at low FPS.
 local function damp(prev,value,rate,dt,lag,ahead,moving)
  local error=((prev or value)-value)*math.exp(-rate*dt)
  return value+moving*clamp(error,-lag,ahead)
 end
 -- Distance along the unswept lens path needed to clear a local safety sphere.
 local function clearance(m,k,radius,eye,center,ux,uy)
  if not k then return 0 end
  local q=m:GetSocketLocation(k)
  if dist(q,eye)>55 then return 0 end
  local x,y,z=q.X-center.X,q.Y-center.Y,q.Z-center.Z
  local lateral=y*ux-x*uy
  local r2=radius*radius-lateral*lateral-z*z
  if r2<=0 then return 0 end
  return x*ux+y*uy+math.sqrt(r2)
 end
 local function headClearance(s,eye,center,ux,uy,moving)
  local front=(eye.X-center.X)*ux+(eye.Y-center.Y)*uy
  local neck=clearance(s.m,s.rig.neck,6.5,eye,center,ux,uy)
  local chest=clearance(s.m,s.rig.chest,10,eye,center,ux,uy)
  return math.max(0,front+2*moving,neck,chest)
 end
 -- FP54: a synchronized finisher can animate the player away from the pawn
 -- capsule. Only a verified local execution (not the E key) may follow that arc.
 local HEAD54={}
 local function safe54(d,z) return d<235 and z> -115 end
 local function settled54(saved)
  local eye=eyes(saved)
  local p=saved.p:K2_GetActorLocation()
  return point(eye) and point(p) and safe54(dist(eye,p),eye.Z-p.Z)
 end
 local function view(s,now)
  local dt=clamp(now-s.at,0,.08);s.at=now
  local p=s.p:K2_GetActorLocation()
  updateBattle(s,now)
  local eye=eyes(s)
  local x,y,z=eye.X-p.X,eye.Y-p.Y,eye.Z-p.Z
  local gap54=len(x,y,z)
  local motion=s.motion
  local exec=motion and motion.kind=='execution' and now<motion.untilAt and
     not s.trip and not s.transient and not s.passive
  if not safe54(gap54,z) then
   local live=exec and gap54<650 and point(eye) and s.eye53 and
     dist(eye,s.eye53)<80+1000*dt and read(timelineLive,s,motion)
   if not live then
    log(('FP54 hold gap=%.1f z=%.1f exec=%s'):format(gap54,z,tostring(not not exec)))
    error(HEAD54,0)
   end
   if not motion.ext54 then
    motion.ext54=true
    log(('FP54 execution follow gap=%.1f z=%.1f'):format(gap54,z))
   end
  end
  s.eye53=eye
  local v=s.p:GetVelocity()
  local speed=clamp(len(v.X,v.Y,0)/650,0,1)
  local bodyYaw=s.p:K2_GetActorRotation().Yaw
  local yaw,pitch=direction(s,dt,bodyYaw,speed)
  local angle=math.rad(yaw)
  local dx,dy=math.cos(angle),math.sin(angle)
  -- FP40: follow the complete head trajectory. No radial 14 cm limit.
  local base=math.rad(bodyYaw)
  local bx,by=math.cos(base),math.sin(base)
  local moving=clamp((speed*650-60)/200,0,1)
  moving=moving*moving*(3-2*moving)
  -- Do not pin the camera to the pawn's front or 130 cm vertical limit
  -- while following a displaced head. Outside this motion keep FP40 intact.
  if not exec then z=clamp(z,-25,130) end
  s.along=damp(s.along,x*bx+y*by,40,dt,.65,1.5,moving)
  s.across=damp(s.across,y*bx-x*by,19,dt,1.8,1.8,moving)
  s.z=damp(s.z,z,15,dt,2,2.5,moving)
  local hx,hy,hz=s.along*bx-s.across*by,s.along*by+s.across*bx,s.z
  s.lean=mix(s.lean or 0,clamp((v.X*dy-v.Y*dx)/530,-1,1)*.85,1-math.exp(-dt*6))
  s.breath=(s.breath or 0)+dt*1.65
  if fx then fx.sample(s,now) end
  local lead=13+5*clamp(-pitch/65,0,1)-back
  local probe=base+math.rad(clamp(s.localYaw,-78,78)*.4*clamp((180-math.abs(s.localYaw))/95,0,1))
  -- Keep the pivot in front of the body.
  
  local behind=exec and 0 or math.min(0,hx*bx+hy*by)
  local center=vec(p.X+hx-behind*bx,p.Y+hy-behind*by,p.Z+hz+height+math.sin(s.breath)*.23*(1-speed))
  local ux,uy=math.cos(probe),math.sin(probe)
  local required=headClearance(s,eye,center,ux,uy,moving)
  -- Preserve the local neck and chest clearance without tracing the scene.
  local extra=clamp(required-lead,0,8)
  s.nudge=math.max(extra,(s.nudge or 0)*math.exp(-dt*18))
  if s.nudge<.01 and extra==0 then s.nudge=0 end
  lead=lead+s.nudge
  -- Spend only available clearance. FP47 aim still runs afterwards.
  local kick=math.min(s.kick51 or 0,math.max(0,lead-required-.25))
  lead=lead-kick
  -- FP53: in steady first person only the pawn handles world collision.
  -- An incoming blade cannot hold an obsolete world position or drop our view.
  local pos=vec(center.X+lead*ux,center.Y+lead*uy,center.Z)
  local actual=(pos.X-center.X)*ux+(pos.Y-center.Y)*uy
  local unsafe=actual+.01<required and required>0
  if unsafe then s.guardUntil=now+.06 end
  local close=unsafe or (s.guardUntil or -1)>now
  if speed>.4 then
   s.runFrames=(s.runFrames or 0)+1
   local gap=(pos.X-eye.X)*ux+(pos.Y-eye.Y)*uy
   s.minGap=math.min(s.minGap or gap,gap)
   if unsafe then s.guardFrames=(s.guardFrames or 0)+1 end
  end
  if close then s.pushed=s.pushed+1 end
  -- Keep the body away from the near plane during tight squeezes and rolls.
  -- Narrow exception for a passing swing. Never override neck or hidden-body gates.
  local swing=s.strike51 and now-s.strike51.t<.72 and actual>=required+1 and not s.tracking
  s.suppress=math.abs(s.localYaw)>(swing and 105 or 85) or close or z<7 or dist(pos,eye)>42
  if not s.suppress and (s.side51 or 0)~=0 then
   local delta=s.side51
   local off=vec(pos.X-delta*uy,pos.Y+delta*ux,pos.Z)
   pos=off
  end
  s.fov=mix(s.fov or 91,91+speed*3,1-math.exp(-dt*5))
  return lens(s,pos,bodyYaw,yaw,pitch)
 end
 local function restoreOne(r)
  local m=r.o
  if not valid(m) then return end
  if r.tick and m.VisibilityBasedAnimTickOption==0 then m.VisibilityBasedAnimTickOption=r.tick end
  if r.depth and not m.bRenderInDepthPass then m:SetRenderInDepthPass(true) end
  if r.custom and not m.bRenderCustomDepth then m:SetRenderCustomDepth(true) end
  if r.main and not m.bRenderInMainPass then m:SetRenderInMainPass(true) end
  assert(not r.main or m.bRenderInMainPass,'restoring main pass')
 end
 local function cover(s,m,source)
  if s.rows[m:GetAddress()] then return end
  local r={o=m,main=m.bRenderInMainPass==true,depth=m.bRenderInDepthPass==true,custom=m.bRenderCustomDepth==true}
  s.rows[m:GetAddress()]=r
  if source then
   s.showBody=r.main and visible(m)
   local old=m.VisibilityBasedAnimTickOption
   if type(old)=='number' and old~=0 then r.tick=old;m.VisibilityBasedAnimTickOption=0 end
  end
  if r.depth then m:SetRenderInDepthPass(false) end
  if r.custom then m:SetRenderCustomDepth(false) end
  if r.main then m:SetRenderInMainPass(false) end
  assert(m.bRenderInMainPass==false and m.bRenderInDepthPass==false,'render gate refused')
 end
 local function each(t,fn)
  local n=0
  local function step(v)
   n=n+1;if n>80 then return true end
   local ok,good=pcall(valid,v)
   if not ok or not good then local success,x=pcall(function()return v:get()end);if not success then return end;v=x end
   if valid(v) then fn(v) end
  end
  if type(t)=='table' then for i,v in pairs(t) do if type(i)=='number' and step(v) then break end end
  elseif t then t:ForEach(function(_,v)return step(v) end) end
 end
 -- FP1.7: discover only below local body roots. Resolve socket again
 -- every pulse: a reparented blade must draw before the next inventory scan.
 local mounts={pt_knife=true,pt_knifescabbard=true,pt_longblade=true,
  pt_tangblade=true,pt_doubleblade_l=true,pt_doubleblade_r=true,
  pt_chakram_l=true,pt_chakram_r=true,woodensword=true}
 -- FPWeapon19: classify once during the existing local gear pass. Follow nested
 -- weapon meshes and replacement proxies, never a cached socket from last draw.
 local function armWeapon(s,o)
  local owner=o:GetOwner()
  if not valid(owner) or same(owner,s.p) then return false end
  local tag=(owner:GetFullName()..' '..o:GetFullName()):lower()
  return tag:find('weapon',1,true) or tag:find('gauntlet',1,true) or tag:find('fist',1,true)
 end
 local function mount(s,part)
  local o,back,grip,arm=part,false,false,false
  for i=1,10 do
   if not valid(o) then return end
   if same(o,s.m) or same(o,s.p.Mesh) then
    if back then return 'back' end
    if grip or (arm and armWeapon(s,part)) then return 'hand' end
    return
   end
   local slot=name(o:GetAttachSocketName()):lower():gsub('_socket$','')
   if mounts[slot:match('^(.+)_back$')] then back=true
   elseif slot:find('back',1,true) or slot:find('scabbard',1,true) then return
   elseif slot:match('^weapon_[lr]') or slot:match('^sc_wp_[lr]') or slot:match('^hand_[lr]$')
    or slot:match('^bip001[_%- ][lr][_%- ]hand$') then grip=true
   elseif slot:match('^lowerarm_[lr]$') or slot:match('^bip001[_%- ][lr][_%- ]forearm$') then arm=true end
   o=o:GetAttachParent()
  end
 end
 -- Optional gear must never gate camera cleanup or wheel input.
 local deferred={}
 local function releaseGear(id,r)
  if pcall(restoreOne,r) then return end
  r.wait=1;r.attempt=0
  deferred[id]=r
  log('FP20 gear restore deferred id='..tostring(id))
 end
 local function serviceGear()
  for id,r in pairs(deferred) do
   r.wait=r.wait-1
   if r.wait<=0 then
    r.attempt=r.attempt+1
    local ok,current=pcall(function()
     return valid(r.o) and r.o:GetAddress()==id and same(r.owner,r.o:GetOwner())
    end)
    if not ok or not current then deferred[id]=nil
    elseif pcall(restoreOne,r) then
     deferred[id]=nil;log('FP20 gear recovered attempts='..r.attempt)
    elseif r.attempt>=420 then
     deferred[id]=nil;log('FP20 gear restore expired id='..tostring(id))
    else r.wait=math.min(48,r.attempt*3) end
   end
  end
 end
 local function backWeapons(s,now)
  if not s.gear or now>=s.gearNext then
   local found={}
   local function probe(o)
    if not same(o,s.m) and not same(o,s.p.Mesh) and (o:IsA(s.skel) or o:IsA(s.static)) then
     found[o:GetAddress()]=o
    end
   end
   local function scan(m)
    local out={};m:GetChildrenComponents(true,out);each(out.Children or out,probe)
   end
   scan(s.p.Mesh);if s.mod then scan(s.m) end
   s.gear=found;s.gearNext=now+.15;s.handGear={};s.rejected19=nil
  end
  for id,r in pairs(s.rows) do
   if r.gear and not s.gear[id] then releaseGear(id,r);s.rows[id]=nil end
  end
  for id,o in pairs(s.gear) do
   local r=s.rows[id]
   local ok,slot=pcall(mount,s,o)
   if not ok then slot=nil end
   if r and r.gear and slot~='back' then releaseGear(id,r);s.rows[id]=nil;r=nil end
   s.handGear[id]=slot=='hand' and not r and o or nil
   if not r and slot=='back' and visible(o) then
    local old=deferred[id]
    deferred[id]=nil
    local ok=pcall(cover,s,o,false)
    local r=s.rows[id]
    if r then
     r.gear=true;r.owner=o:GetOwner()
     if old and valid(old.o) and same(old.owner,r.owner) then
      r.main=r.main or old.main;r.depth=r.depth or old.depth;r.custom=r.custom or old.custom
     end
     if not ok then log('FP20 optional gear mask refused') end
    end
   end
  end
 end
 local function headSlot(slot)
  return slot=='head' or slot=='bip001_head' or slot:find('sc_head',1,true)
    or slot:match('^head_') or slot:match('^hair_') or slot:match('^facial_')
 end
 local function headPart(n)
  for _,k in ipairs({'head','hair','brow','beard','mustache','moustache','face','mask','hood','hat','helmet','lash','eye','teeth','groom','ponytail','bangs','braid','fringe','toufa'}) do
   if n:find(k,1,true) then return true end
  end
 end
 local function layers(s)
  local seen={}
  local function probe(o,child)
   local id=o:GetAddress()
   if seen[id] or s.rows[id] or same(o,s.m) then return end
   seen[id]=true
   local sk=o:IsA(s.skel)
   local groom=not s.mod and valid(s.groom) and o:IsA(s.groom)
   if not sk and not groom and not o:IsA(s.static) then return end
   if not visible(o) then return end
   local own=o:GetOwner()
   local owned=same(own,s.p) or same(own,s.host)
   if not owned and (s.mod or not child) then return end
   local asset=sk and o:GetSkinnedAsset() or opt(o,'StaticMesh')
   if not valid(asset) and not groom then return end
   local n=valid(asset) and asset:GetFullName():lower() or 'groom'
   local slot=name(o:GetAttachSocketName()):lower()
   if not s.mod then
    local leaf=n:match('([^./ ]+)$') or n
    -- FP29: separate native neck wrap; never move the camera or mask clothing by substring.
    if sk and same(own,s.p) and leaf=='hun_scarf' then
     cover(s,o,false);log('FP29 mask Hun_Scarf');return
    end
    local tag=leaf
    pcall(function()tag=tag..' '..o:GetName():lower()end)
    if tag:find('weapon') or tag:find('wpn') or tag:find('sword') or tag:find('knife') then return end
    local head=headSlot(slot)
    if child and not head then
     local node=o
     for i=1,6 do
      local ok,p=pcall(function()return node:GetAttachParent()end)
      if not ok or not valid(p) or same(p,s.m) then break end
      if headSlot(name(p:GetAttachSocketName()):lower()) then head=true;break end
      node=p
     end
    end
    if head or headPart(tag) then
     cover(s,o,false);log('Hun25 mask '..leaf..' slot='..slot);return
    end
   end
   local f=n:find('hun_head',1,true) or n:find('hun_brow',1,true) or n:find('hun_hair',1,true)
    or slot=='head' or slot=='bip001_head' or slot:find('sc_head',1,true)
   if f or (sk and same(asset,s.asset)) then cover(s,o,false) end
  end
  local function scan(own)
   if valid(own) then each(own:K2_GetComponentsByClass(s.skel),probe);each(own:K2_GetComponentsByClass(s.static),probe) end
  end
  if not s.mod and s.groom==nil then s.groom=StaticFindObject('/Script/HairStrandsCore.GroomComponent') or false end
  -- Hun28: CA_Hun_Hair is cloth under meshhead, not the skeletal Hair_Band.
  if not s.mod then
   if s.ca==nil then s.ca=StaticFindObject('/Script/ChaosClothAssetEngine.ChaosClothComponent') or false end
   if valid(s.ca) then
    local function maskCloth(o)
     if s.rows[o:GetAddress()] or not o:IsA(s.ca) or not same(o:GetOwner(),s.p) or not visible(o) then return end
     local tag=''
     pcall(function()tag=o:GetFullName():lower():match('([^./ ]+)$') or '' end)
     local ok,asset=pcall(function()return o:GetSkinnedAsset()end)
     if ok and valid(asset) then tag=tag..' '..(asset:GetFullName():lower():match('([^./ ]+)$') or '') end
     if headPart(tag) or headSlot(name(o:GetAttachSocketName()):lower()) then
      cover(s,o,false);log('Hun28 cloth mask '..tag)
     end
    end
    each(s.p:K2_GetComponentsByClass(s.ca),function(o)
     local ok,err=pcall(maskCloth,o)
     if not ok and not s.caWarn then s.caWarn=true;log('Hun28 mask failed '..tostring(err)) end
    end)
   end
  end
  scan(s.p);if s.mod then scan(s.host)
  elseif valid(s.groom) then each(s.p:K2_GetComponentsByClass(s.groom),probe) end
  local out={};s.m:GetChildrenComponents(true,out);each(out.Children or out,function(o)probe(o,true)end)
 end
 local function materials(s)
  local m,o=s.m,s.o
  for i=0,math.min(64,m:GetNumMaterials())-1 do
   local mat=m:GetMaterial(i)
   if valid(mat) and not same(o:GetMaterial(i),mat) then o:SetMaterial(i,mat) end
  end
 end
 local function body(s)
  local m=s.m
  local o=s.actor:AddComponentByClass(class('PoseableMeshComponent'),true,identity,false)
  assert(valid(o),'no first person body')
  s.o=o
  o:SetVisibility(false,false);o:SetCollisionEnabled(0);o:SetGenerateOverlapEvents(false)
  o:SetCastShadow(false);o:SetSkinnedAssetAndUpdate(s.asset,true)
  assert(same(o:GetSkinnedAsset(),s.asset) and o:GetCollisionEnabled()==0,'body setup failed')
  o:SetFirstPersonPrimitiveType(1)
  materials(s)
  o:CopyPoseFromSkeletalComponent(m)
  o:HideBoneByName(s.rig.mask,0)
  s.bodyVisible=false
 end
 -- FPIdleProps: one render space with the masked body, never claim combat slots.
 local idleProject={}
 do
  local fields={'IceIdleProp','IdleAccessory1','IdleAccessory2','IdleAccessory3'}
  local pending={}
  local function restore(o)
   if valid(o) and o.FirstPersonPrimitiveType==1 then
    o:SetFirstPersonPrimitiveType(0)
    assert(o.FirstPersonPrimitiveType~=1)
   end
  end
  local function drop(s,key)
   local o=s[key]
   if not o then return end
   s[key]=nil
   if not pcall(restore,o) then pending[o]=3 end
  end
  function idleProject.forgetWorld() pending={} end
  function idleProject.clean()
   for o,n in pairs(pending) do
    if pcall(restore,o) or n<=1 then pending[o]=nil else pending[o]=n-1 end
   end
  end
  function idleProject.release(s)
   for _,k in ipairs(fields) do drop(s,k) end
  end
  local function update(s,show)
   if not show or not s.mod or not valid(s.host) or not same(opt(s.host,'ReplacementMesh'),s.m)
    or not same(opt(s.host,'BoundActor'),s.p) or opt(s.host,'CinematicWorker')==true then
    idleProject.release(s);return
   end
   local mgr=opt(s.host,'CharacterIdleManager')
   if not valid(mgr) or not valid(opt(mgr,'OwnedMontage')) or not valid(opt(mgr,'PlayingSequence')) then
    idleProject.release(s);return
   end
   for _,k in ipairs(fields) do
    local o=opt(mgr,k)
    if valid(o) and o:IsA(s.skel) and same(o:GetOwner(),s.host)
     and same(o:GetAttachParent(),s.m) and not same(o,s.m) and not same(o,s.o)
     and not (s.render51 and s.render51[o:GetAddress()]) then
     if s[k] and not same(s[k],o) then drop(s,k) end
     if o.FirstPersonPrimitiveType==0 then
      s[k]=o
      o:SetFirstPersonPrimitiveType(1)
      assert(o.FirstPersonPrimitiveType==1,'idle render type unavailable')
      log('FPIdleProps paired '..k)
     elseif o.FirstPersonPrimitiveType~=1 then s[k]=nil end
    else drop(s,k) end
   end
  end
  function idleProject.step(s,show)
   if not s.mod and not s.idleBound then return end
   s.idleBound=s.mod
   local ok,err=pcall(update,s,show)
   if not ok then
    idleProject.release(s)
    if not s.idleWarn then log('FPIdleProps fallback '..tostring(err));s.idleWarn=true end
   end
  end
 end
 local function animate(s,x,r,now)
  local o,m=s.o,s.m
  o:K2_SetWorldLocationAndRotation(m:K2_GetComponentLocation(),m:K2_GetComponentRotation(),false,{},true)
  local scale=m:K2_GetComponentScale()
  if not s.scale or dist(s.scale,scale)>.0001 then
   s.scale=vec(scale.X,scale.Y,scale.Z);o:SetWorldScale3D(s.scale)
  end
  o:CopyPoseFromSkeletalComponent(m)
  local ready=o:IsBoneHiddenByName(s.rig.head)
  if not ready and s.frames>6 then error('head mask unavailable') end
  local show=not s.wide and ready and s.showBody and not s.suppress and not s.transient
  -- Always after CopyPose: correction is relative to this frame, never cumulative.
  if show and arm52 and not s.noArm52 then
   local ok,err=pcall(arm52.step,s,x,r,now)
   if not ok then
    s.noArm52=true
    o:CopyPoseFromSkeletalComponent(m)
    log('FP52 copy restored '..tostring(err))
   end
  elseif s.arm52 then s.arm52.t=nil end
  idleProject.step(s,show)
  if s.bodyVisible~=show then o:SetVisibility(show,false);s.bodyVisible=show end
 end
 local function clip(c,v)
  c.bOverride_CustomNearClippingPlane=true
  c:SetCustomNearClippingPlane(v)
  assert(c.bOverride_CustomNearClippingPlane and math.abs(c.CustomNearClippingPlane-v)<.01)
 end
 function F.ownsPointer(pc)
  return active and active.pointer and same(active.pc,pc)
 end
 local function pointer(s,on)
  if not on then
   if not s.pointer then return end
   s.pointer=nil;s.drag=nil
   if not valid(s.pc) or a:menuOwnsInput(a.ctl) then return end
   s.pc.bShowMouseCursor=false
   a.lib('UMG','WidgetBlueprintLibrary'):SetInputMode_GameOnly(s.pc,false)
   s.pc.bShowMouseCursor=false
   return
  end
  if not s.pointer and not s.pc.bShowMouseCursor then
   s.pointer=true
   a.lib('UMG','WidgetBlueprintLibrary'):SetInputMode_GameAndUIEx(s.pc,nil,0,false,false)
   s.pc.bShowMouseCursor=true
  end
 end
 local function dismiss(s)
  if not s.panel then return end
  for _,n in ipairs(s.panel) do pcall(function()n:RemoveFromParent()end) end
  s.panel=nil;s.drawn=nil;s.caption=nil;s.rail64=nil;s.knob64=nil;s.slide64=nil;s.tick64=nil
 end
 local function clearPanel(s)
  pcall(pointer,s,false);dismiss(s)
 end
 local function panel(s,now)
  if a.studio or a.lock or a.pendingPhoto or s.pc:IsInputKeyDown(wheelBinding()) or not valid(a.hud) then
   s.toastEnd=nil;clearPanel(s);return
  end
  pointer(s,s.pc:IsInputKeyDown({KeyName=FName('LeftAlt')}))
  if not s.toastEnd or now>=s.toastEnd then dismiss(s);return end
  if not s.panel then
   s.panel={}
   local function add(kind,x,y,w,h,col)
    local n=StaticConstructObject(StaticFindObject('/Script/UMG.'..kind),a.hud.WidgetTree)
    table.insert(s.panel,n)
    local slot=a.hud.Field:AddChildToCanvas(n)
    slot:SetZOrder(30+#s.panel);slot:SetPosition({X=x,Y=y});slot:SetSize({X=w,Y=h})
    n:SetVisibility(3)
    if col then n:SetColorAndOpacity(col) else n:SetFont(a.hud.Notice.Font) end
    return n,slot
   end
   add('Image',32,48,308,50,{R=.013,G=.019,B=.027,A=.78})
   add('Image',32,52,2,42,{R=1,G=.79,B=.06,A=1})
   local text=a.lib('Engine','KismetTextLibrary')
   local title=add('TextBlock',50,59,150,32)
   title:SetText(text:Conv_StringToText(a.bindings.english and 'B   Eye tracking' or 'B    眼睛追踪'))
   s.caption=add('TextBlock',206,59,52,32)
   s.rail64=add('Image',264,60,58,26,{R=1,G=1,B=1,A=.18})
   local _,slot=add('Image',268,63,21,20,{R=1,G=1,B=1,A=1})
   s.knob64=slot
   s.slide64=s.follow and 0 or 1;s.tick64=now
  end
  local on=not not s.follow
  if s.drawn~=on then
   s.caption:SetText(a.lib('Engine','KismetTextLibrary'):Conv_StringToText(a.bindings.english and (on and 'On' or 'Off') or on and '开启' or '关闭'))
   s.rail64:SetColorAndOpacity(on and {R=1,G=.83,B=.035,A=.64} or {R=1,G=1,B=1,A=.18})
   s.drawn=on
  end
  local goal=on and 1 or 0
  if s.slide64~=goal then
   local step=math.max(0,now-s.tick64)/.14
   local p=on and math.min(1,s.slide64+step) or math.max(0,s.slide64-step)
   s.slide64=p
   s.knob64:SetPosition({X=268+29*p*p*(3-2*p),Y=63})
  end
  s.tick64=now
 end
 -- FP50: original and neck-masked proxy must never share a rendered frame.
 local function reveal(s)
  idleProject.release(s)
  if fx then pcall(fx.release,s) end
  local done=true
  if valid(s.o) then pcall(function()s.o:SetVisibility(false,false)end) end
  for k,r in pairs(s.rows) do
   if r.gear then releaseGear(k,r);s.rows[k]=nil
   elseif pcall(restoreOne,r) then s.rows[k]=nil else done=false end
  end
  s.bodyVisible=false;s.showBody=nil;s.gear=nil;s.handGear=nil;s.rejected19=nil
  return done
 end
 local function mask(s)
  assert(s.o:IsBoneHiddenByName(s.rig.head),'head mask unavailable')
  cover(s,s.m,true);layers(s);s.check=s.at+.4;s.wide=false
 end
 -- Keep the outgoing actor alive until the engine is done with its locked POV.
 local retired={}
 local function collect50(t)
  if not valid(t.actor) then return true end
  if valid(t.pc) and same(t.pc:GetViewTarget(),t.actor) then return false end
  if valid(t.p) and same(t.p:GetWorld(),t.world) then
   local n=a.gs:GetTimeSeconds(t.p)
   if n>=t.start and n<t.untilAt then return false end
  end
  t.actor:K2_DestroyActor()
  return true
 end
 local function cleanup(s)
  clearPanel(s)
  local done=pcall(releaseLook,s)
  if not reveal(s) then done=false end
  local ok=pcall(function()
   if valid(s.actor) then
    if valid(s.pc) and same(s.pc:GetViewTarget(),s.actor) then
     local dst=a:restoreView(s.pc,s.p,s.world,s.original)
     if valid(dst) and same(dst:GetWorld(),s.world) then
      local tail=s.tail or 0
      s.tail=nil
      if tail>0 and same(dst,s.original) and same(s.pc:K2_GetPawn(),s.p) then
       local clock=a.gs:GetTimeSeconds(s.p)
       s.pc:SetViewTargetWithBlend(dst,tail,1,0,true)
       if not same(s.pc:GetViewTarget(),s.actor) then
        retired[#retired+1]={actor=s.actor,pc=s.pc,p=s.p,world=s.world,start=clock,untilAt=clock+tail+.08}
        return
       end
      end
      s.pc:SetViewTargetWithBlend(dst,0,0,0,false)
      assert(not same(s.pc:GetViewTarget(),s.actor),'view restore refused')
     end
    end
    s.actor:K2_DestroyActor()
   end
  end)
  return done and ok
 end
 -- FPTravel19: world teardown owns the old actors. Never run cleanup,
 -- reveal, camera handoff or even IsValid on outgoing world references here.
 function F.forgetWorld()
  active,retry,a.fpRecording=nil,nil,nil
  retired,deferred={},{}
  idleProject.forgetWorld()
  if fx then fx.forgetWorld() end
 end
 function F.clean()
  idleProject.clean()
  if fx then fx.service() end
  for i=#retired,1,-1 do
   local ok,done=pcall(collect50,retired[i])
   if ok and done then table.remove(retired,i) end
  end
  if next(deferred) then serviceGear() end
  if retry then
   if not cleanup(retry) then return false end
   retry=nil;log('restore retry ok')
  end
  return true
 end
 function F.on()return active~=nil end
 function F.stop(why)
  local s=active
  if not s then return end
  active=nil;a.fpRecording=nil
  if not cleanup(s) then retry=s;log('recover next pulse') end
  if s.runFrames then log(('FP40 moving=%d minGap=%.2fcm guard=%d neck=%s chest=%s'):format(s.runFrames,s.minGap,s.guardFrames or 0,name(s.rig.neck),name(s.rig.chest))) end
  log(('off=%s frames=%d tight=%d'):format(tostring(why),s.frames,s.pushed))
 end
 -- CameraActor is a separate view target; movement consumes the controller.
 -- Use the displayed heading, not raw head yaw. Never inject movement.
 local forwardKey={KeyName=FName('W')}

 local function steer(s,yaw)
  local pc=s.pc
  if s.tracking or s.aim or s.bell or not s.follow or a.lock or a.studio or a.pendingPhoto or
     not pc:IsInputKeyDown(forwardKey) or pc:IsInputKeyDown(wheelBinding()) or pc:IsMoveInputIgnored() then
   s.steering=false
   return
  end
  local rot=pc:GetControlRotation()
  local before=rot.Yaw
  local delta=(yaw-before+180)%360-180
  if math.abs(delta)>.35 then
   pc:SetControlRotation({Pitch=rot.Pitch,Yaw=(yaw+180)%360-180,Roll=rot.Roll})
  end
  if not s.steering then
   s.steering=true
   log(('B+W yaw before=%.1f camera=%.1f readback=%.1f'):format(before,yaw,pc:GetControlRotation().Yaw))
  end
 end
 -- FP42: visibility is not mesh identity. A guard dodge can temporarily
 -- hide the replacement; never switch the first-person source to Hun mid-dodge.
 local rmb={KeyName=FName('RightMouseButton')}
 local ls,rs={KeyName=FName('LeftShift')},{KeyName=FName('RightShift')}
 local function current(s,now)
  assert(same(s.pc,a.pc) and same(s.p,a.pawn) and same(s.world,s.p:GetWorld()),'owner changed')
  local pc=s.pc
  if pc:IsInputKeyDown(rmb) then s.guardKey=now end
  local shift=pc:IsInputKeyDown(ls) or pc:IsInputKeyDown(rs)
  if shift and not s.shiftHeld and s.guardKey and now-s.guardKey<.35 then s.dodgeUntil=now+1.25 end
  s.shiftHeld=shift
  local e=pc:IsInputKeyDown({KeyName=FName('E')})
  if not s.passive and e and not s.eHeld then s.execUntil=now+6 end
  s.eHeld=e
  local executing=s.execUntil and now<=s.execUntil
  local window=executing or (s.dodgeUntil and now<=s.dodgeUntil)
  local m=s.m
  assert(valid(m) and same(s.asset,m:GetSkinnedAsset()),'mesh or asset changed')
  local missing=false
  if s.mod then
   local h=opt(a.ctl,'Host')
   assert(same(h,s.host) and same(m:GetOwner(),h) and same(opt(h,'BoundActor'),s.p)
    and opt(h,'CinematicWorker')~=true,'replacement owner changed')
   local bound=opt(h,'ReplacementMesh')
   local ok,present=pcall(valid,bound)
   missing=not ok or not present
   assert((missing and window) or (not missing and same(bound,m)),'replacement switched')
  else
   local v,mod=live()
   assert(not mod and same(v,m),'native avatar changed')
  end
  local hidden=missing or not visible(m)
  if hidden then
   if not s.hiddenAt then
    s.hiddenAt=now
    log('FP42 transient hide action='..tostring(not not window)..' gap='..tostring(missing))
   end
   assert(now-s.hiddenAt<(executing and 6 or 1.6),'long hidden avatar')
  elseif s.hiddenAt then
   log(('FP42 visible again %.3fs'):format(now-s.hiddenAt))
   s.hiddenAt=nil;s.check=now
  end
  if (window or hidden or s.transient) and m.bRenderInMainPass and s.showBody then
   m:SetRenderInMainPass(false)
  end
  s.transient=hidden
  return m
 end
 -- Only manual L uses the shoulder path. Save numbers, not borrowed UE structs.
 local function bookmark(s)
  local cm=s.pc.PlayerCameraManager
  local p=s.p:K2_GetActorLocation()
  local loc=cm:GetCameraLocation()
  local rot=cm:GetCameraRotation()
  local ctrl=s.pc:GetControlRotation()
  local f=cm:GetFOVAngle()
  local d=dist(loc,p)
  if not (point(loc) and d>20 and d<1400 and f>10 and f<166 and
          type(a.gs:GetTimeSeconds(s.p))=='number') then return end
  local y=math.rad(rot.Yaw)
  local side=(loc.Y-p.Y)*math.cos(y)-(loc.X-p.X)*math.sin(y)
  return {x=loc.X-p.X,y=loc.Y-p.Y,z=loc.Z-p.Z,yaw=rot.Yaw,pitch=wrap(rot.Pitch),
   roll=wrap(rot.Roll or 0),base=ctrl.Yaw,tilt=ctrl.Pitch,side=side< -2 and -1 or 1,fov=f}
 end
 local function travel(s,now,go)
  if s.trip then
   s.trip.go=go;s.trip.time=now
  else
   s.trip={go=go,u=go==1 and 0 or 1,time=now}
  end
  s.leaving=go<0
  log('FP50 '..(s.leaving and 'out' or 'in')..' u='..s.trip.u)
 end
 -- FP50 and FP53 use the same source landmarks, never the masked copy.
 local function headGap(s,pos)
  local d=dist(pos,s.eye53)
  if d<=32 then return d end
  d=math.min(d,dist(pos,s.m:GetSocketLocation(s.rig.head)))
  if s.rig.neck then d=math.min(d,dist(pos,s.m:GetSocketLocation(s.rig.neck))) end
  return d
 end
 local function output53(s)
  return s.pc.PlayerCameraManager:GetCameraLocation()
 end
 local function appearance53(s,x)
  local prev=s.cmd53
  s.cmd53=x
  if s.transient or not prev then s.farSince55=nil;return end
  local loc=read(output53,s)
  -- The manager can still describe last frame: don't classify a fast dash
  -- as a pull-back if it is just the camera we commanded one frame ago.
  local actual=point(loc) and (loc.X~=0 or loc.Y~=0 or loc.Z~=0) and dist(loc,prev)>1 and dist(loc,x)<3000
  local pos=actual and loc or x
  local gap=headGap(s,pos)
  if s.wide then
   if gap>32 then return end
   mask(s)
   s.cam:SetFirstPersonScale(.68)
  elseif gap>=50 then
   -- FP55: sustained pull-back only. A missing sample is not evidence of distance.
   if gap<=100 then
    local now=s.at
    if not s.farSince55 or now<s.farLast55 or now-s.farLast55>.100001 then
     s.farSince55=now
    end
    s.farLast55=now
    if now-s.farSince55<.180 then return end
   end
   s.farSince55=nil
   assert(reveal(s),'FP55 appearance restore failed')
   s.wide=true
   s.cam:SetFirstPersonScale(1)
  else s.farSince55=nil;return end
  if (s.logs53 or 0)<12 then
   s.logs53=(s.logs53 or 0)+1
   log(('FP55 %s gap=%.1f delta=%.1f source=%s'):format(s.wide and 'full' or 'masked',gap,dist(x,pos),actual and 'manager' or 'command'))
  end
 end
 local function curve(s,now,x,r)
  local q,b=s.trip,s.book
  local delta=clamp(now-q.time,0,.1)
  q.time=now
  q.u=clamp(q.u+delta*(q.go>0 and 1/.32 or -1/.38),0,1)
  local u=q.u
  local k=u*u*u*(10+u*(-15+6*u))
  local p=s.p:K2_GetActorLocation()
  local ctrl=s.pc:GetControlRotation()
  local spin=wrap(ctrl.Yaw-b.base)
  local c,d=math.cos(math.rad(spin)),math.sin(math.rad(spin))
  local far=vec(p.X+c*b.x-d*b.y,p.Y+d*b.x+c*b.y,p.Z+b.z)
  local yaw=b.yaw+spin
  local pitch=clamp(b.pitch+wrap(ctrl.Pitch-b.tilt),-89.9,89.9)
  local pos=lerp(far,x,k)
  -- Shoulder's lateral arc peaks towards the eye, not halfway through the room.
  local bend=14.93*k^5*(1-k)*clamp(dist(x,far)/215,0,1)
  local cx,cy=math.cos(math.rad(yaw)),math.sin(math.rad(yaw))
  pos.X=pos.X+(cx*32-cy*34*b.side)*bend
  pos.Y=pos.Y+(cy*32+cx*34*b.side)*bend
  pos.Z=pos.Z+12*bend
  local hit=cast(s,x,pos,13)
  pos=lerp(x,pos,hit)
  if q.last and dist(q.last,pos)>.01 and dist(q.last,pos)<105 then
   local sweep=cast(s,q.last,pos,13)
   if sweep<1 then
    local clipped=lerp(q.last,pos,sweep)
    if cast(s,x,clipped,13)>=.999 then pos=clipped end
   end
  end
  q.last=pos
  local gap=headGap(s,pos)
  local wasWide=s.wide
  -- Scale the local first-person pass. Match the full-size body at the crossover.
  local weight=clamp((gap-10)/22,0,1)
  s.cam:SetFirstPersonScale(mix(.68,1,weight*weight*(3-2*weight)))
  if s.wide and (gap<=32 or u>=.9999) then
   mask(s)
   log(('FP50 masked %.1fcm'):format(gap))
  elseif not s.wide and gap>=43 and q.go<0 then
   assert(reveal(s),'appearance restore failed');s.wide=true
   log(('FP50 restored %.1fcm'):format(gap))
  end
  local fov=mix(b.fov,s.fov,k)
  local rot={Yaw=yaw+wrap(r.Yaw-yaw)*k,Pitch=pitch+wrap(r.Pitch-pitch)*k,Roll=mix(b.roll,r.Roll or 0,k)}
  if s.aim then
   local dx,dy,dz=s.aim.X-pos.X,s.aim.Y-pos.Y,s.aim.Z-pos.Z
   local xy=math.sqrt(dx*dx+dy*dy)
   local w=math.min(1,k*3)
   if xy>.1 then rot.Yaw=rot.Yaw+wrap(math.deg(math.atan(dy,dx))-rot.Yaw)*w end
   rot.Pitch=mix(rot.Pitch,clamp(math.deg(math.atan(dz,xy)),-89.9,89.9),w)
  end
  if q.go>0 and u>=.99999 then
   s.trip=nil;s.cam:SetFirstPersonScale(.68);return x,r,s.fov
  end
  if q.go<0 and (u<=.00001 or (u<=.27 and s.wide and wasWide and hit>.999)) then
   -- The real native camera supplies its own live arm length and FOV for the tail.
   s.tail=s.wide and wasWide and hit>.999 and u*.38 or 0
   s.finish50=true
  end
  return pos,rot,fov
 end
 local function refresh(s,now)
  assert(valid(s.actor) and same(s.pc:GetViewTarget(),s.actor),'view changed')
  local m=current(s,now)
  local x,r=view(s,now)
  local fov=s.fov+(s.suppress and 0 or s.zoom51 or 0)
  if s.trip then
   x,r,fov=curve(s,now,x,r)
   s.cmd53=x;s.farSince55=nil
  else
   appearance53(s,x)
  end
  if s.passive then dismiss(s);s.toastEnd=nil
  elseif not s.uiFail then
   local ok,e=pcall(panel,s,now)
   if not ok then clearPanel(s);s.uiFail=true;log('FP41 panel '..tostring(e)) end
  end
  assert(s.actor:K2_SetActorLocationAndRotation(x,r,false,{},true)~=false,'camera move failed')
  s.cam:SetFieldOfView(fov)
  if not s.wide and now>=s.check then
   s.check=now+.4
   assert(not m.bRenderInMainPass,'external visibility change')
   layers(s);materials(s)
  end
  if not s.wide then backWeapons(s,now) end
  -- Use this frame's actual masked-body decision, including entrance and exit.
  animate(s,x,r,now)
  if fx then
   local ok,why=pcall(fx.render,s,x,r,fov,now)
   if not ok then
    s.fault51=true;pcall(fx.release,s)
    if not s.warn51 then log('FP51 visual fallback '..tostring(why));s.warn51=true end
   end
  end
  s.frames=s.frames+1
  if not s.passive and not s.trip then steer(s,r.Yaw) end
 end
 function F.step(now,passive)
  if not active then return end
  if retry then F.stop('restore');return end
  active.passive=passive
  local ok,why=pcall(refresh,active,now)
  if ok and active.finish50 then F.stop('L');return end
  if not ok then active.tail=nil end
  if not ok and why==HEAD54 and not active.leaving and not a.studio and not a.lock and not a.pendingPhoto then
   local rig=active.rig
   local saved=F.suspend('FP54 anchor pending')
   saved.head54=true;saved.rig=rig
   return saved
  end
  if not ok then F.stop(why==HEAD54 and 'FP54 leaving' or why) end
 end
 local function start(now,resumeFollow,manual)
  assert(not retry and not a.studio and not a.lock and not a.pendingPhoto,'camera busy')
  local pc,p=a.pc,a.pawn
  local original=pc:GetViewTarget()
  assert(a:canBorrow(original,'first-person'),'external camera')
  if a.rewind then a.rewind.leave() end
  local m,mod=live()
  assert(m,'no local body')
  local h=opt(a.ctl,'Host')
  local s={original=original,resumeFollow=resumeFollow,pc=pc,p=p,world=p:GetWorld(),m=m,mod=mod,rig=rig(m,mod),asset=m:GetSkinnedAsset(),
   frames=0,pushed=0,rows={},at=now,ignore={p},host=h,skel=class('SkeletalMeshComponent'),static=class('StaticMeshComponent')}
  active=s;a.fpRecording=s;a.fpTravelArmed=true
  if mod then s.ignore[2]=h end
  s.book=read(bookmark,s)
  if manual and not s.book then log('FP50 native POV unavailable, direct') end
  local x,r=view(s,now)
  local ok,e=pcall(function()
   local cl=StaticFindObject('/Script/CinematicCamera.CineCameraActor')
   assert(valid(cl))
   s.actor=s.world:SpawnActor(cl,x,r)
   local c=s.actor.CameraComponent
   clip(c,near)
   c.FocusSettings.FocusMethod=0
   c.LensSettings.MinFocalLength=1
   s.cine=true
  end)
  if not ok then
   if valid(s.actor) then s.actor:K2_DestroyActor() end
   s.actor=s.world:SpawnActor(class('CameraActor'),x,r)
  end
  log('FP36 near='..(ok and tostring(near) or 'fallback '..tostring(e))..' back='..back)
  assert(valid(s.actor),'spawn failed')
  s.cam=s.actor.CameraComponent
  s.cam:SetConstraintAspectRatio(false);s.cam:SetFieldOfView(s.fov);s.cam.PostProcessBlendWeight=0
  s.cam:SetEnableFirstPersonScale(true);s.cam:SetFirstPersonScale(.68)
  body(s)
  if manual and s.book then
   s.wide=true;travel(s,now,1)
  else
   cover(s,m,true);layers(s)
  end
  s.check=now+.4
  assert(same(pc:GetViewTarget(),original),'host changed during entry')
  pc:SetViewTargetWithBlend(s.actor,0,0,0,false)
  refresh(s,now)
  log(('on=%s asset=%s head=%s anchor=%s mask=%s cone=FP15'):format(mod and 'MOD' or 'Hun',s.asset:GetFullName(),name(s.rig.head),name(s.rig.anchor),name(s.rig.mask)))
 end
 -- Only retain identity and mode. Never reuse the old actor or mask.
 function F.displaced()
  return active and not same(active.pc:GetViewTarget(),active.actor)
 end
 function F.suspend(reason)
  local s=active
  if not s then return end
  local saved={cancel=s.leaving,original=s.original,pc=s.pc,p=s.p,world=s.world,m=s.m,asset=s.asset,mod=s.mod,follow=s.follow}
  F.stop(reason or 'studio')
  return saved
 end
 function F.readyForReturn(saved)
  if saved and saved.cancel then return 'cancel' end
  if not same(saved.pc,a.pc) or not same(saved.p,a.pawn) or not same(saved.world,a.pawn:GetWorld()) then return 'cancel' end
  if not valid(saved.m) or not same(saved.asset,saved.m:GetSkinnedAsset()) then return 'cancel' end
  if saved.mod then
   local h=opt(a.ctl,'Host')
   if not valid(h) or not same(h,saved.m:GetOwner()) then return 'cancel' end
   local linked=opt(h,'ReplacementMesh')
   local ok,v=pcall(valid,linked)
   if ok and v and not same(linked,saved.m) then return 'cancel' end
   if not ok or not v or not visible(saved.m) or not same(opt(h,'BoundActor'),saved.p) or opt(h,'CinematicWorker')==true then return 'wait' end
  end
  if saved.head54 then
   if not visible(saved.m) or not read(settled54,saved) then return 'wait' end
  end
  return 'ready'
 end
 function F.resume(saved,now)
  if not saved or saved.cancel or active or retry or a.pendingPause or a.pendingLook or a.pendingMove then return end
  if not same(saved.pc,a.pc) or not same(saved.p,a.pawn) or not same(saved.world,a.pawn:GetWorld()) then return end
  if not a:canBorrow(a.pc:GetViewTarget(),'resume') or a.pc:IsMoveInputIgnored() or a.pc:IsLookInputIgnored() or a.gs:IsGamePaused(a.pawn) then return end
  local m,mod=live()
  if not same(m,saved.m) or mod~=saved.mod or not same(saved.asset,m:GetSkinnedAsset()) then return end
  local ok,err=pcall(start,now,saved.follow)
  if not ok and err==HEAD54 then
   saved.rig=active.rig;saved.head54=true
   F.stop('FP54 resume deferred');return 'retry'
  elseif not ok then F.stop('resume-failed');log('resume refused '..tostring(err))
  else log('FP16 restored='..(active.follow and 'B' or 'free')) end
 end
 function F.leaving()return active and active.leaving end
 function F.toggle(now)
  if active then
   if active.book and same(active.pc:GetViewTarget(),active.actor) then
    travel(active,now,active.leaving and 1 or -1)
   else F.stop('L') end
   return true
  end
  local ok,why=pcall(start,now,nil,true)
  if not ok and why==HEAD54 then why='FP54 head out of range at entry' end
  if not ok then log('refused: '..tostring(why));F.stop('failed') end
  return ok
 end
 return F
end
