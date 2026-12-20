-- R4: native view until explicit optical edits. Only independent output uses a second renderer.
return function(a,dir,photo)
 local M=assert(loadfile(dir..'Lens.lua'))()
 local ink={}
 function M.ink(pp,t)
  pp.bOverride_ColorGradingLUT=false;pp.bOverride_ColorGradingIntensity=false
  local i=t.look
  if i==1 or t.lut==0 then return false end
  local tex=ink[i]
  if tex==false then return false end
  if not a.valid(tex) then
   ink[i]=false
   local function load(prefix)
    local obj=a.lib('Engine','KismetRenderingLibrary'):ImportFileAsTexture2D(a.pawn,dir..prefix..i..'.png')
    assert(a.valid(obj),'texture missing')
    return obj
   end
   tex=load('Ink')
   if tex.SRGB==true then tex=load('InkS') end
   ink[i]=tex
   print('[Ink] lookup '..i..' SRGB='..tostring(tex.SRGB)..'\\n')
  end
  pp.ColorGradingLUT=tex;pp.ColorGradingIntensity=t.lut*.01
  pp.bOverride_ColorGradingLUT=true;pp.bOverride_ColorGradingIntensity=true
  return true
 end
 local UI=assert(loadfile(dir..'Finder.lua'))()
 local C=assert(loadfile(dir..'Cruise.lua'))()(a,M)
 local loaded,R=pcall(function()return assert(loadfile(dir..'Rewind.lua'))()(a,C,dir) end)
 if loaded then a.rewind=R else print('[PBZStudio] Time21 disabled '..tostring(R)..'\n');R=nil end
 -- Keyboard notifications only set a flag. UI, camera and UObject access stay
 -- on the regular game-thread path. No key capture or gameplay bindings.
 local hotSession,hotPending
 function a:forgetStudioWorld()
  hotSession,hotPending,ink=nil,nil,{}
  if R then R.forgetWorld() end
 end
 local bound=pcall(function()
  assert(Key and Key.G and RegisterKeyBind)
  RegisterKeyBind(Key.G,function()if hotSession then hotPending=hotSession end end)
 end)
 local render
 local function say(s,m,now) s.msg=m;s.untilAt=now+1.6 end
 -- R12 input preferences belong to the player, not to lens A/B, poses, or gameplay.
 local prefs={orbit=100,wheel=100,keyboard=100}
 local function readPrefs(path)
  local f,_,code=io.open(path,'rb')
  if not f then return code==2 and '' or nil end
  local body=f:read(128);f:close();return body
 end
 local function initPrefs()
  local root=a.sys:GetProjectSavedDirectory():ToString():gsub('\\','/'):gsub('/+$','')
  if root=='' then return end
  local path=root..'/PBZ_CameraInput_v1.ini'
  local body=readPrefs(path)
  if body~='' then
   if not body then return end
   local x,y,z=body:match('^PBZ_CAMERA_INPUT_v1\norbit=(%d+)\nwheel=(%d+)\nkeyboard=(%d+)\n$')
   if not x then x,y=body:match('^PBZ_CAMERA_INPUT_v1\norbit=(%d+)\nwheel=(%d+)\n$') end
   z=tonumber(z or '100')
   if not z or z<10 or z>300 or z%5~=0 then return end
   x,y=tonumber(x),tonumber(y)
   if not x or not y or x<10 or x>300 or y<10 or y>500 or x%5~=0 or y%5~=0 then return end
   prefs.orbit=x;prefs.wheel=y;prefs.keyboard=z
  end
  prefs.path=path;prefs.previous=body
 end
 local function savePrefs()
  local path=prefs.path
  if not path or readPrefs(path)~=prefs.previous then return false end
  local data=('PBZ_CAMERA_INPUT_v1\norbit=%d\nwheel=%d\nkeyboard=%d\n'):format(prefs.orbit,prefs.wheel,prefs.keyboard)
  if data==prefs.previous then return true end
  local f=io.open(path,'wb')
  if not f then return false end
  local written=f:write(data);local closed=f:close()
  if not written or not closed or readPrefs(path)~=data then return false end
  prefs.previous=data;return true
 end
 local function flush(s)
  if not prefs.due then return end
  prefs.due=nil
  local ok,result=pcall(savePrefs)
  if not ok or not result then
   say(s,'灵敏度仅在本次游戏生效',s.last)
   print('[PBZStudio] camera input settings not written\n')
  end
 end
 local function tune(index,value,now)
  local p=M.rows[index];local n=math.max(p[3],math.min(p[4],value))
  if prefs[p[2]]~=n then prefs[p[2]]=n;prefs.due=now+.45 end
 end
 local function key(pc,k) return pc:IsInputKeyDown({KeyName=FName(k)}) end
 local function pressed(s,k,repeated,now)
  if not key(s.pc,k) then s.held[k]=nil;return false end
  local last=s.held[k]
  if last and (not repeated or last>now) then return false end
  s.held[k]=now+(last and .068 or .35)
  return true
 end
 local function release(s)
  if hotSession==s then hotSession=nil;hotPending=nil end
  if s.rt then
   if s.c then pcall(function() s.c.TextureTarget=nil end) end
   pcall(function() s.ui.image.n:SetBrushResourceObject(nil) end)
   local rt=s.rt;s.rt=nil
   pcall(function() if a.valid(rt) then render:ReleaseRenderTarget2D(rt) end end)
  end
 end
 local function follow(s)
  return M.seed(s.pc.PlayerCameraManager,a.pawn:K2_GetActorLocation())
 end
 -- Only this camera class owns the after-tonemap material. No world volume.
 local focusClass='/Game/Mods/PBZCharacterTemplate/Core/UI/Utility/PhotoDepth/BP_UW_FocusCamera.BP_UW_FocusCamera_C'
 local optics='/Game/Mods/UI_Material/PhotoDepth/MPC_UW_Focus.MPC_UW_Focus'
 local function getAsset(n)
  local o=StaticFindObject(n)
  if not a.valid(o) then o=LoadAsset(n) end
  assert(a.valid(o),n)
  return o
 end
 local function send(layer,d,f,mm,on)
  local key=FName('PhotoOptics')
  layer.lib:SetVectorParameterValue(a.pawn,layer.col,key,{R=d,G=f,B=mm,A=on})
  if layer.on~=on then
   local x=layer.lib:GetVectorParameterValue(a.pawn,layer.col,key)
   assert(math.abs(x.A-on)<.01 and math.abs(x.R-d)<.2 and math.abs(x.G-f)<.01 and math.abs(x.B-mm)<.1,'optics readback')
   print(('[PBZStudio][DOF15] layer=%d cm=%.1f f=%.1f mm=%.1f\n'):format(on,x.R,x.G,x.B))
  end
  layer.on=on;layer.d=d;layer.f=f;layer.mm=mm
 end
 local function disableLayer(s)
  if s.layer then
   if s.layer.on~=0 and a.valid(a.pawn) then pcall(send,s.layer,0,2,45,0) end
   s.layer=nil
  end
 end
 local function initLayer(s)
  local cls=getAsset(focusClass)
  local l={col=getAsset(optics),lib=a.lib('Engine','KismetMaterialLibrary')}
  assert(a.valid(l.lib))
  send(l,0,2,45,0)
  s.layer=l
  return cls
 end
 local function applyLayer(s,v)
  local l=s.layer
  if not l then return end
  local on=s.t.dof==2 and (s.t.foreground==1 and 2 or 1) or 0
  if l.on~=on or (on~=0 and (math.abs(v.depth-l.d)>.02 or l.mm~=s.t.mm or l.f~=s.t.iris)) then
   local ok,err=pcall(send,l,v.depth,s.t.iris,s.t.mm,on)
   if not ok then
    print('[PBZStudio][DOF15] update failed: '..tostring(err)..'\n')
    l.on=nil;disableLayer(s);return
   end
  end
  v.focusLayer=on~=0
 end

 local function relinquish(s)
  disableLayer(s)
  release(s)
  local pc=s.pc
  if s.actor and a.valid(s.actor) then
   local ok,err=pcall(function()
    if not s.ind and a.valid(pc) and a.same(pc:GetViewTarget(),s.actor) then
     local restore=a:restoreView(pc,s.owner,s.world,s.original)
     if a.valid(restore) then pc:SetViewTargetWithBlend(restore,0,0,0,false) end
     if a.same(pc:GetViewTarget(),s.actor) then error('still active') end
    end
    s.actor:K2_DestroyActor()
   end)
   if not ok then print('[PBZStudio] restore failed '..tostring(err)..'\n') end
  end
  s.depthActive=nil;s.depthMsg=nil;s.depthDue=nil
  s.actor=nil;s.c=nil;s.ind=false;s.w=nil;s.h=nil;s.hide=nil
  s.gradeError=nil;s.play=nil;s.queue=nil;s.nextFrame=0
 end
 local function cursor(s,on)
  if (s.cursor==true)==on then return end
  local pc=s.pc
  if not a.valid(pc) then return end
  local lib=a.lib('UMG','WidgetBlueprintLibrary')
  if on then
   s.reclaim=nil;s.savedCursor=false
   s.cursor=true;s.clicked=key(pc,'LeftMouseButton')
   lib:SetInputMode_GameAndUIEx(pc,nil,0,false,false)
   pc.bShowMouseCursor=true
  else
   s.drag=nil
   if not a:menuOwnsInput(a.ctl) then
    s.reclaim=s.last+.24
    pc.bShowMouseCursor=false
    local ok,err=pcall(function() lib:SetInputMode_GameOnly(pc,false) end)
    pc.bShowMouseCursor=false
    print('[PBZStudio] Alt release mode='..tostring(ok)..' cursor='..tostring(pc.bShowMouseCursor)..' '..tostring(err or '')..'\n')
   end
   s.cursor=false
  end
 end
 local function endPaper(s)
  if s.paperPause then C.stop(s.paperPause);s.paperPause=nil end
 end
 function a:exitStudio()
  local s=self.studio
  if not s then return end
  if R then R.leave(s) end
  endPaper(s);C.stop(s)
  flush(s)
  self.pendingPhoto=nil;pcall(photo.drop)
  pcall(cursor,s,false)
  self.studio=nil;self.keyframes={A=s.A,B=s.B}
  local ok,err=pcall(relinquish,s)
  if not ok then print('[PBZStudio] cleanup '..tostring(err)..'\\n') end
  if a.valid(s.guard) then
   pcall(function() if a.valid(s.pc) then s.guard:DisableInput(s.pc) end end)
   pcall(function() s.guard:K2_DestroyActor() end)
  end
  if a.valid(s.pc) then
   if s.moving and not pcall(function() s.pc:SetIgnoreMoveInput(false) end) then self.pendingMove=s.pc end
   if s.looking and not pcall(function() s.pc:SetIgnoreLookInput(false) end) then self.pendingLook=s.pc end
  end
  if s.ui then pcall(s.ui.destroy,s.ui) end
  self.prev=nil
 end
 function a:enterStudio(now)
  self:display()
  local pc=self.pc
  if pc:IsLookInputIgnored() and not (self.quick and self:ownsHeadLook(pc)) then return end
  local s={pc=pc,page=1,row=1,last=now,lastInput=now,nextFrame=0,held={},ind=false}
  if not prefs.loaded then prefs.loaded=true;pcall(initPrefs) end
  s.prefs=prefs
  self.studio=s
  s.original=pc:GetViewTarget()
  s.owner=self.pawn;s.world=self.pawn:GetWorld()
  -- Check before acquiring our own move/look input locks. Quick shots never borrow a camera.
  if not self.quick and not a.same(s.original,self.pawn) then
   s.externalOK=a:canBorrow(s.original,'studio-entry')
  end
  -- Push our own empty blocking component. Never re-enable an actor we did not disable.
  local origin=self.pawn:K2_GetActorLocation()
  s.guard=self.pawn:GetWorld():SpawnActor(StaticFindObject('/Script/Engine.Actor'),origin,{Pitch=0,Yaw=0,Roll=0})
  assert(a.valid(s.guard),'studio input guard')
  s.guard.bBlockInput=true;s.guard.InputPriority=10000
  s.guard:EnableInput(pc)
  assert(s.guard.bBlockInput and a.valid(s.guard:GetComponentByClass(StaticFindObject('/Script/Engine.InputComponent'))),'studio input component')
  pc:SetIgnoreMoveInput(true);s.moving=true
  pc:SetIgnoreLookInput(true);s.looking=true
  s.t=follow(s);s.home=M.copy(s.t)
  if self.keyframes then s.A=self.keyframes.A;s.B=self.keyframes.B end
  s.proofs={};s.ui=UI(self,M,dir);s.ui:init()
  self.hud.Notice:SetVisibility(1);self.hud.Photo:SetVisibility(1);pcall(function()self.hud.Scan:SetVisibility(1)end);self.notice=nil
  print('[PBZStudio] native R21 entered · no render target\n')
 end
 local function acquire(s,ind,now)
  if s.actor and s.ind==ind then return true end
  local pc=s.pc
  if s.actor then relinquish(s) end
  if not a.same(pc:GetViewTarget(),s.original) or not a:canBorrow(s.original,'studio-acquire',s) then
   say(s,'当前视角仅支持原生抓拍',now);return false
  end
  local cam=pc.PlayerCameraManager
  local ok,err=pcall(function()
   s.ind=ind
   local class=StaticFindObject('/Script/Engine.CameraActor')
   assert(a.valid(class),'missing camera class')
   local found,special=pcall(initLayer,s)
   if found then
    local created,actor=pcall(function()return a.pawn:GetWorld():SpawnActor(special,cam:GetCameraLocation(),cam:GetCameraRotation())end)
    if created and a.valid(actor) then s.actor=actor else disableLayer(s) end
   end
   if not s.layer then
    print('[PBZStudio][DOF15] fallback native '..tostring(special)..'\n')
    s.actor=a.pawn:GetWorld():SpawnActor(class,cam:GetCameraLocation(),cam:GetCameraRotation())
   end
   assert(a.valid(s.actor),'spawn camera')
   do
    s.c=s.actor.CameraComponent
    s.c:SetConstraintAspectRatio(false)
    s.c:SetFieldOfView(cam:GetFOVAngle())
    s.c.PostProcessBlendWeight=0
    assert(a.same(pc:GetViewTarget(),s.original),'host changed during studio entry')
    pc:SetViewTargetWithBlend(s.actor,0,0,0,false)
    assert(a.same(pc:GetViewTarget(),s.actor),'target refused')
   end
  end)
  if not ok then
   print('[PBZStudio] optical adjustment failed '..tostring(err)..'\n')
   relinquish(s);s.t=follow(s);say(s,'镜头不可用 · 已退回原生',now)
   return false
  end
  s.t.output=ind and 2 or 1
  return true
 end
 local transparent={R=0,G=0,B=0,A=0}
 local function trace(start,finish,radius)
  local out={};local hit
  if radius>0 then
   hit=a.sys:SphereTraceSingle(a.pawn,start,finish,radius,0,false,{a.pawn},0,out,true,transparent,transparent,0)
  else
   hit=a.sys:LineTraceSingle(a.pawn,start,finish,0,false,{},0,out,false,transparent,transparent,0)
  end
  if hit then return (out.OutHit or out).Distance or 0 end
 end
 -- Use the live thoracic midline, never hair, a single side or the head.
 local function chestPoint()
  local p=a.pawn;local origin=p:K2_GetActorLocation()
  local best,rank,name=nil,0,nil
  local function probe(m)
   if not a.valid(m) then return end
   local visible=m:IsVisible() and m.bHiddenInGame~=true
   local function point(k)
    if not m:DoesSocketExist(FName(k)) then return end
    local pt=m:GetSocketLocation(FName(k))
    local x,y,z=pt.X-origin.X,pt.Y-origin.Y,pt.Z-origin.Z
    local d=x*x+y*y+z*z
    if d>1 and d<90000 then return {x=x,y=y,z=z} end
   end
   local function offer(k,q,score)
    score=score+(visible and 100 or 0)
    if q and score>rank then best,rank,name=q,score,k end
   end
   local function span(lo,hi,k)
    if not lo or not hi then return end
    local x,y,z=hi.x-lo.x,hi.y-lo.y,hi.z-lo.z
    local d=x*x+y*y+z*z
    if d>4 and d<10000 then return {x=lo.x+k*x,y=lo.y+k*y,z=lo.z+k*z} end
   end
   offer('SC_ChestCenter',point('SC_ChestCenter'),30)
   local ef=point('Bip001_Spine2')
   if ef then
    local mid=span(ef,point('Bip001_Neck'),1/3)
    offer(mid and 'Bip001_Spine2+1/3Neck' or 'Bip001_Spine2',mid or ef,26)
   end
   offer('Chest',point('Chest'),24)
   offer('spine_05',point('spine_05'),22)
   offer('UpperChest',point('UpperChest'),20)
   offer('spine_03',point('spine_03'),16)
   if not best or (visible and rank<100) then
    offer('pelvis-neck',span(point('pelvis'),point('neck_01'),.72),10)
   end
  end
  local function each(list)
   if type(list)=='table' then for _,m in pairs(list) do pcall(probe,m) end
   elseif list then list:ForEach(function(_,v)pcall(probe,v:get())end) end
  end
  pcall(function() each(p:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.SkeletalMeshComponent'))) end)
  pcall(function() probe(p.Mesh) end)
  pcall(function() local out={};p.Mesh:GetChildrenComponents(true,out);each(out.Children or out) end)
  return best,name
 end
 -- Review owns mouse/keyboard. Always release on disable, ownership loss or menu transitions.
 function a:openProofs(now)
  local s=self.studio
  s.firing=nil;s.queue=nil;s.play=nil;s.lastInput=now
  if #s.proofs==0 then
   s.ui:blank()
   if s.quick then s.quickDone=now+1.8 end
   return
  end
  if not (s.cruise and s.cruise.owns) and not s.paperPause then
   local hold={pc=s.pc,t={},onlyPause=true}
   if C.start(hold) then s.paperPause=hold end
  end
  s.review={index=1,born=now,stamp=self.filmStamp~=false,held={}}
  for _,k in ipairs({'Enter','Escape','BackSpace','V','Left','Right','SpaceBar','LeftMouseButton'}) do
   s.review.held[k]=key(s.pc,k)
  end
  cursor(s,true)
 end
 local function review(s,now)
  local r=s.review
  local en=s.proofs[r.index].english
  local function hit(k)
   local before=r.held[k];r.held[k]=key(s.pc,k)
   return r.held[k] and not before
  end
  local mouse=a.layout:GetMousePositionOnViewport(s.pc)
  local click=hit('LeftMouseButton')
  local save,back,toggle=hit('Enter'),hit('BackSpace'),hit('V')
  local prev,nextPhoto,esc=hit('Left'),hit('Right'),hit('Escape')
  local command=s.ui:paper(s,now,mouse.X,mouse.Y)
  if not click then command=nil end
  if now-r.born<.2 then return true end
  if prev or nextPhoto or command=='next' or command=='prev' then
   local d=(prev or command=='prev') and -1 or 1
   r.index=1+(r.index-1+d)%#s.proofs;r.warning=nil;s.lastInput=now
  elseif toggle or command=='stamp' then
   r.stamp=not r.stamp;a.filmStamp=r.stamp;r.warning=nil;s.lastInput=now
  elseif esc or back or save or command=='save' or command=='back' then
   s.lastInput=now
   local keep=(save or command=='save') and not (esc or back or command=='back')
   if keep and not r.readable then r.warning=en and 'Preview unavailable' or '预览不可用，无法保存';return true end
   local req=s.proofs[r.index]
   -- Film11 returns only a boolean. Check the next unused name before the commit.
   local function bytes(path)
    local fp=io.open(path,'rb')
    if not fp then return end
    local size=fp:seek('end');fp:close();return size
   end
   local function candidate()
    local size=bytes(r.stamp and req.card or req.original)
    if not size or size<=40 then return end
    local base=req.root..'/PBZ_Native_'..os.date('%Y%m%d_%H%M%S')
    for i=0,99 do
     local path=base..('_%02d.png'):format(i)
     if not bytes(path) then return path,size end
    end
   end
   local probed,path,size
   if keep then probed,path,size=pcall(candidate) end
   local ok,result=pcall(photo.decide,req,keep,r.stamp)
   if not ok or not result then
    r.warning=en and 'Failed. Try again.' or '操作失败，请重试';return true
   end
   table.remove(s.proofs,r.index)
   s.ui:detach()
   local msg=en and 'Discarded' or '已放弃本张'
   if keep then
    local dest=req.root..'/'
    if probed and path then
     local checked,n=pcall(bytes,path)
     if checked and n==size then dest=path end
    end
    print('[PBZPhoto] saved path='..dest..'\n')
    msg=(en and 'Photo saved\n' or '照片已保存\n')..dest:gsub('/','\\')
   end
   if #s.proofs>0 then
    r.index=math.min(r.index,#s.proofs);r.warning=msg;r.born=now
    return true
   end
   endPaper(s);s.review=nil;s.ignoreExit=true;s.nextFrame=0
   s.ui:blank();cursor(s,key(s.pc,'LeftAlt') and not s.quick)
   if key(s.pc,'SpaceBar') then s.held.SpaceBar=now+1 end
   if s.quick then
    if keep then
     pcall(function()
      local slot=a.hud.Notice.Slot
      slot:SetSize({X=1080,Y=82});slot:SetPosition({X=-540,Y=160})
     end)
    end
    a.hud.Notice:SetText(a.lib('Engine','KismetTextLibrary'):Conv_StringToText(msg))
    a.hud.Notice:SetVisibility(3);a.notice=now+(keep and 7 or 1.8)
    return false
   end
   say(s,msg,now)
   if keep then s.untilAt=now+7 end
  end
  return true
 end
 local function inspectDepth(s,v,now)
  local on=s.t.dof==2
  if not on and not s.depthActive then return end
  local changed=s.depthActive~=on
  if not changed and now<(s.depthDue or 0) then return end
  s.depthActive=on
  s.depthDue=now+(changed and .38 or 1.5)
  local function read(fn)
   local ok,x=pcall(fn)
   if ok and x~=nil then return tostring(x) end
   return '?'
  end
  local function summary(c)
   local p=c.PostProcessSettings
   return ('w=%s cm=%s f=%s sensor=%s flags=%s/%s/%s/%s'):format(
    tostring(c.PostProcessBlendWeight),tostring(p.DepthOfFieldFocalDistance),
    tostring(p.DepthOfFieldFstop),tostring(p.DepthOfFieldSensorWidth),
    tostring(p.bOverride_DepthOfFieldFocalDistance),tostring(p.bOverride_DepthOfFieldFstop),
    tostring(p.bOverride_DepthOfFieldMinFstop),tostring(p.bOverride_DepthOfFieldSensorWidth))
  end
  local function iv(n)return read(function()return a.sys:GetConsoleVariableIntValue(n)end)end
  local quality=iv('r.DepthOfFieldQuality')
  local bg=read(function()return a.sys:GetConsoleVariableFloatValue('r.DOF.Kernel.MaxBackgroundRadius')end)
  local msg=('on=%s want=%.1fmm/%.1fcm/f%.1f quality=%s bg=%s show=%s pp=%s component=[%s] cachedPOV=[%s]'):format(
   tostring(on),s.t.mm,v.depth,s.t.iris,quality,bg,iv('ShowFlag.DepthOfField'),iv('ShowFlag.PostProcessing'),
   read(function()return summary(s.c)end),read(function()return summary(s.pc.PlayerCameraManager.CameraCachePrivate.POV)end))
  if changed or msg~=s.depthMsg or s.depthFirst then
   print('[PBZStudio][DOF14] '..msg..'\n')
   s.depthMsg=msg
  end
  s.depthFirst=changed
 end
 local function switchMode(s,nextMode,now)
  if nextMode==2 and not s.cruise then
   local prior=s.actor and s.liveView
   local natural=not s.actor
   if not acquire(s,false,now) then return end
   if not C.start(s,prior) then
    if natural then relinquish(s) end
    say(s,'无法暂停 · 保持原取景',now)
    return
   end
   s.cruise.natural=natural
   C.remember(2)
   if C.pause(s) then
    if R then R.enter(s,now) end
    say(s,s.rewind and '已暂停 · 可回溯' or '已暂停 · P 继续',now)
   else say(s,'暂停不可用 · 实时巡航',now) end
  elseif nextMode==1 then
   if s.cruise then
    local natural=s.cruise.natural
    if R then R.leave(s) end
    C.stop(s)
    if natural then relinquish(s);s.t=follow(s) end
    say(s,'已返回跟随取景',now)
   end
   C.remember(1)
  end
 end
 local function draw(s,now)
  local q=s.queue
  local v,err
  if s.actor then
   if s.cruise then v=C.view(s,trace)
   else v,err=M.solve(s.t,a.pawn:K2_GetActorLocation(),trace) end
   if v and s.past then v.historical=true end
   s.liveView=v
   if not v then
    say(s,err,now);s.queue=nil;if s.firing then a:openProofs(now) else s.ui:paint(s,nil,now) end;return
   end
   assert(s.actor:K2_SetActorLocationAndRotation(v.loc,v.rot,false,{},true)~=false,'camera transform')
   s.c:SetFieldOfView(v.fov)
   local bias=q and q.mode==3 and ({-1,0,1})[q.i] or 0
   applyLayer(s,v)
   local ok,why=pcall(M.grade,s.c,s.t,v,bias)
   if not ok then
    if not s.gradeError then print('[PBZStudio] grade failed '..tostring(why)..'\n') end
    s.gradeError=true;s.c.PostProcessBlendWeight=0
    if q and q.mode==3 then s.queue=nil;q=nil end
    say(s,'后期不可用 · 仅基础镜头',now)
   elseif not s.layer and not s.depthError then
    local good,err=pcall(inspectDepth,s,v,now)
    if not good then s.depthError=true;print('[PBZStudio][DOF14] unavailable '..tostring(err)..'\n') end
   end

  end
  if q and now>=q.at and not a.pendingPhoto and not (s.rewind and (s.rewind.fxPending or now<(s.rewind.fxSettle or 0))) then
   s.pop=nil;s.drag=nil
   local ok=a:snap(now,s)
   if not ok then say(s,'无法新建底片，请查看日志',now) end
   q.i=q.i+1;q.at=now+.44
   if not ok or q.i>q.count then s.queue=nil end
   if not ok then a:openProofs(now) end
  end
  if s.firing and not a.pendingPhoto and not s.queue then a:openProofs(now) end
  if s.firing or s.quickDone then s.ui:blank() elseif not s.review then s.ui:paint(s,v,now) end
 end
 function a:updateStudio(now)
  local s=self.studio
  if not s then return false end
  local pc=s.pc
  if not a.valid(a.hud) or not a.hud:IsInViewport() or now<s.last or now-s.last>4 or (not s.review and now-s.lastInput>120) then return false end
  if s.actor and (not a.valid(s.actor) or not pc:IsLookInputIgnored()) then return false end
  if not a.valid(s.guard) or not pc:IsMoveInputIgnored() or not pc:IsLookInputIgnored() then return false end
  if not a.same(pc:GetViewTarget(),not s.ind and s.actor or s.original) then return false end
  local dt=math.min(.075,now-s.last);s.last=now
  if key(pc,'Tab') or key(pc,'RightAlt') then s.userExit=true;return false end
  if s.cruise and s.cruise.owns and not a.gs:IsGamePaused(s.cruise.world) then return false end
  if prefs.due and now>=prefs.due and not s.drag then flush(s) end
  if s.review then
   if s.paperPause and not a.gs:IsGamePaused(s.paperPause.cruise.world) then endPaper(s) end
   return review(s,now)
  end
  if not key(pc,'BackSpace') and not key(pc,'Escape') then s.ignoreExit=nil
  elseif not s.ignoreExit then
   if not s.pop then s.resumeAt=now;s.userExit=true;return false end
   s.pop=nil;s.ignoreExit=true;s.nextFrame=0
  end
  if s.quickDone then s.ui:failure(s.msg);return now<s.quickDone end
  if s.firing then
   local req=a.pendingPhoto
   if req then
    if req.flash then s.ui:flash(now-req.flash) end
   elseif s.queue then
    if not key(pc,'SpaceBar') then s.held.SpaceBar=nil
    elseif not s.held.SpaceBar then a:openProofs(now);return true end
    draw(s,now)
   end
   return true
  end
  if s.quick then draw(s,now);return true end
  local dirty=false
  local function push(k,r)
   if not pressed(s,k,r,now) then return false end
   s.lastInput=now;dirty=true;return true
  end
  if not s.modeInit then
   s.modeInit=true
   if C.load()==2 then switchMode(s,2,now);dirty=true end
  end
  if push('LeftControl') then s.clean=not s.clean;s.drag=nil;s.pop=nil end
  local alt=key(pc,'LeftAlt')
  local suppress=alt or s.cursor
  cursor(s,alt)
  local command,value
  if alt then
   local held=key(pc,'LeftMouseButton')
   local pos=a.layout:GetMousePositionOnViewport(pc)
   command,value=s.ui:pointer(s,pos.X,pos.Y,held and not s.clicked,held)
   if held then dirty=true;s.lastInput=now end
   s.clicked=held
   if command=='exit' then s.userExit=true;return false end
   if command=='clean' then s.clean=true end
  end
  -- A list owns its clicks. Closing it cannot also drag a rail, shoot or zoom.
  local confirm=push('Enter')
  if confirm and not s.clean and not s.drawer and not s.pop then
   s.drawer=true;confirm=false
  end
  local _,_,current=M.page(s)
  local id=current[s.row]
  local options=M.options(id)
  local modal=s.pop
  if modal then
   if command=='dismiss' or (modal.byMouse and not alt) or modal.id~=id then
    s.pop=nil;command=nil;dirty=true
   elseif command=='pick' or confirm then
    value=M.optionValue(id,command=='pick' and value or modal.at)
    command='assign';s.pop=nil;dirty=true
   else
    local step=(push('Down',true) and 1 or 0)-(push('Up',true) and 1 or 0)
    if step~=0 then modal.at=1+(modal.at-1+step)%#options end
   end
  elseif not s.clean and not s.drag and (confirm or command=='expand') and type(options)=='table' then
   if id==24 or id==27 then command='assign';value=3-s.t[M.rows[id][2]]
   else s.pop={id=id,at=M.optionIndex(id,s.t[M.rows[id][2]]),byMouse=command=='expand'} end
   dirty=true
  end
  if s.pop then
   if key(pc,'SpaceBar') then s.held.SpaceBar=now+1 end
   if dirty or s.nextFrame<=now then draw(s,now);s.nextFrame=now+1/30 end
   return true
  end
  if modal then suppress=true end
  if not modal and not s.drag then
   local one=push('One') or push('NumPadOne')
   local two=push('Two') or push('NumPadTwo')
   local nextMode=one and 1 or two and 2 or command=='mode' and value
   if nextMode then
    switchMode(s,nextMode,now);suppress=true;command=nil;dirty=true
   end
  end
  local eligible=s.cruise and R and not s.queue and not s.review and not s.firing
  local pauseKey=push('P')
  if s.cruise and not s.queue and not s.review and not s.firing and not s.paperPause then
   local toggle=not s.pop and not s.drag and (command=='pause' or pauseKey)
   if R and not s.cruise.owns then R.pulse(now,'cruise',toggle) end
   if toggle then
    dirty=true;command=nil;s.lastInput=now
    if s.cruise.owns then
     s.resumeAt=now
     if R then R.leave(s) end
     s.resumeAt=nil
     if not C.resume(s) then return false end
     say(s,'实时巡航',now)
    elseif C.pause(s) then
     if R then R.enter(s,now) end
     say(s,s.rewind and '已暂停 · 可回溯' or '已暂停',now)
    else say(s,'无法暂停',now) end
   end
  end
  hotSession=eligible and s or nil
  local notified=hotPending==s;hotPending=nil
  if eligible and command=='radius' then
   local area=s.rewind or s.cruise
   area.radius=R.setRadius(value);s.lastInput=now;command=nil
  end
  local clicked=command=='range'
  if clicked then command=nil end
  local g=push('G')
  if eligible and (clicked or g or (notified and now>=(s.ignoreG or 0))) then
   local area=s.rewind or s.cruise
   if not s.rewind then
    local loc=a.pawn:K2_GetActorLocation()
    area.origin={X=loc.X,Y=loc.Y,Z=loc.Z};area.radius=R.radius
   end
   -- Suppress only the second delivery of the same event, never a second
   -- deliberate controller press.
   if not (g and s.lastGEvent and now-s.lastGEvent<.12) then
    area.debugRange=not area.debugRange
    s.lastGEvent=(notified and not g) and now or nil
    s.ignoreG=now+.23;s.lastInput=now;s.clean=false;s.pop=nil;s.drag=nil
    s.nextFrame=0;dirty=true
    local source=clicked and 'pointer' or g and 'input' or 'keybind'
    print('[PBZStudio][Time21] G='..tostring(area.debugRange)..' via='..source..' bound='..tostring(bound)..'\n')
    say(s,area.debugRange and ('回溯半径 · %.0f 米'):format(area.radius/100) or '范围已关闭',now)
   end
  elseif g and not s.cruise then
   s.clean=false;say(s,'请按 2 进入巡航后查看范围',now)
  end
  if s.rewind and R then
   local ratio
   if command=='rewind' then ratio=value;command=nil;dirty=true
   elseif not s.drag and not s.queue and not modal then
    if push('T') then ratio=R.pick(s,'T')
    elseif push('Z',true) then ratio=R.pick(s,'Z')
    elseif push('X',true) then ratio=R.pick(s,'X') end
   end
   R.step(s,now,ratio)
  end
  local shift=key(pc,'LeftShift') or key(pc,'RightShift')
  local dx=pc:GetInputAnalogKeyState({KeyName=FName('MouseX')}) or 0
  local dy=pc:GetInputAnalogKeyState({KeyName=FName('MouseY')}) or 0
  local wheel=pc:GetInputAnalogKeyState({KeyName=FName('MouseWheelAxis')}) or 0
  if suppress then dx=0;dy=0;wheel=0 end
  if not s.actor then
   local t=follow(s)
   for _,k in ipairs({'dist','side','pitch','yaw','lift','roll','mm'}) do s.t[k]=t[k] end
  end
  if push('Home') then
   if s.cruise then C.home(s);say(s,'已重置巡航机位',now)
   elseif shift then
    if acquire(s,s.ind,now) then
     s.preset=(s.preset or 0)%4+1
     local desc
     s.t,desc=M.scene(s.preset,a.pawn:K2_GetActorRotation().Yaw)
     s.t.output=s.ind and 2 or 1
     say(s,desc,now)
    end
   else
    relinquish(s);s.t=follow(s);s.preset=0;say(s,'已恢复游戏原生视角',now)
   end
   s.page=1;s.row=1;s.clean=false;s.drag=nil;s.queue=nil;s.play=nil
   dx=0;dy=0;wheel=0
  end
  local function page(step)
   s.drawer=true;s.drag=nil;s.page=1+(s.page+step-1)%4
   local _,_,rows=M.page(s)
   s.row=step==1 and 1 or #rows
  end
  if push('LeftBracket') then page(-1);s.row=1 end
  if push('RightBracket') then page(1) end
  local _,_,rows=M.page(s)
  if push('Up',true) then s.drawer=true;if s.row==1 then page(-1) else s.row=s.row-1 end
  elseif push('Down',true) then s.drawer=true;if s.row==#rows then page(1) else s.row=s.row+1 end end
  local _,_,items=M.page(s)
  local index=items[s.row]
  local sign=(push('Right',true) and 1 or 0)-(push('Left',true) and 1 or 0)
  if sign~=0 and not s.clean then s.drawer=true end
  local separate=false
  if not suppress and not s.drag then
   local lens=(push('V',true) and 1 or 0)-(push('C',true) and 1 or 0)
   if lens~=0 then index=1;sign=lens;separate=true end
  end
  if wheel~=0 then
   separate=true
   index=2
   sign=(wheel>0 and 1 or -1)*prefs.wheel/100*(-1)
   dirty=true;s.lastInput=now
  end
  if (push('R') and s.page==1 and not s.clean and not s.drag) or command=='resetInput' then
   tune(22,100,now);tune(23,100,now);tune(26,100,now);sign=0;say(s,'键鼠灵敏度已重置',now)
  elseif command=='reset' then
   sign=0
   if value==22 or value==23 or value==26 then tune(value,100,now)
   else
    -- Never run linked zoom on reset. Only change the indicated control.
    s.play=nil;s.queue=nil
    local k=M.rows[value][2]
    if value==10 then s.t.focus=1 end
    if value<=3 then s.t[k]=s.home[k] else s.t[k]=M.default(0)[k] end
   end
   say(s,M.rows[value][1]..'已重置',now)
  elseif command=='orbit' or command=='wheel' or command=='keyboard' then
   tune(command=='orbit' and 22 or command=='wheel' and 23 or 26,value,now);sign=0
  elseif command=='zoom' then index=1;sign=value
  elseif command=='assign' or command=='mm' or command=='look' then
   sign=0
   -- The table row is captured with the pointer action, never a later selection.
   local target=command=='mm' and 1 or command=='look' and 11 or id
   if (target>=16 and target<=20) or acquire(s,false,now) then
    s.play=nil;s.queue=nil
    M.setValue(s.t,target,value)
   end
  end
  if sign~=0 and (index==22 or index==23 or index==26) then
   local p=M.rows[index]
   tune(index,prefs[p[2]]+p[5]*sign,now)
  elseif sign~=0 then
   s.play=nil;s.queue=nil
   if (index>=16 and index<=20) or acquire(s,s.ind,now) then
    if separate then
     local row=M.rows[index]
     s.t[row[2]]=math.max(row[3],math.min(row[4],s.t[row[2]]+sign*row[5]))
    else M.adjust(s.t,index,sign) end
   end
  end
  local function axis(k)return key(pc,k) and 1 or 0 end
  local h,v=axis('D')-axis('A'),axis('W')-axis('S')
  local z=s.cruise and (axis('E')-axis('Q')) or 0
  if alt or modal then h=0;v=0;z=0 end
  local mouse=math.abs(dx)+math.abs(dy)>.01
  if (h~=0 or v~=0 or mouse) and not s.actor then acquire(s,false,now) end
  if s.cruise and (h~=0 or v~=0 or z~=0) then
   s.lastInput=now;dirty=true
   C.move(s,h,v,z,dt*prefs.keyboard/100,shift,trace)
  elseif s.actor and (h~=0 or v~=0) then
   s.play=nil;dirty=true;s.lastInput=now
   local t=s.t;local speed=dt*prefs.keyboard/100*(shift and 42 or 145)/math.sqrt(h*h+v*v)
   local r=math.rad(t.roll);local p=math.rad(t.pitch)
   local right=(h*math.cos(r)-v*math.sin(r))*speed
   local up=(v*math.cos(r)+h*math.sin(r))*speed
   t.side=math.max(-300,math.min(300,t.side+right))
   t.lift=math.max(-240,math.min(350,t.lift+up/math.max(.4,math.cos(p))))
   t.dist=math.max(80,math.min(650,t.dist+up*math.tan(p)))
  end
  if mouse then
   s.lastInput=now
   if s.actor and not s.play then
    s.t.yaw=(s.t.yaw+dx*.3*prefs.orbit/100+180)%360-180
    local tilt=s.cruise and 89 or 65
    s.t.pitch=math.max(-tilt,math.min(tilt,s.t.pitch+dy*.25*prefs.orbit/100))
   end
  end
  local function slot(k)
   if s.cruise then say(s,'机位运镜请切换至跟随模式',now);return end
   if shift then
    if not s[k] then say(s,'此机位为空',now)
    elseif acquire(s,s.ind,now) then
     s.t=M.copy(s[k]);s.t.output=s.ind and 2 or 1
     s.play=nil;s.queue=nil;say(s,'调用机位 '..k,now)
    end
   else s[k]=M.copy(s.t);say(s,'已记录机位 '..k,now) end
  end
  if push('PageUp') then slot('A') end
  if push('PageDown') then slot('B') end
  if push('Insert') then
   if s.cruise then say(s,'机位运镜请切换至跟随模式',now)
   elseif s.play then s.play=nil
   elseif s.A and s.B then
    if acquire(s,s.ind,now) then s.play=now end
   else say(s,'请先记录 A 和 B 两个机位',now) end
  end
  if s.play then
   local k=(now-s.play)/s.t.seconds
   M.path(s.t,s.A,s.B,k)
   if k>=1 then s.play=nil end
  end
  if push('F') or command=='focus60' then
   local point,name
   if s.past and R then point,name=R.focus() else point,name=chestPoint() end
   if point and acquire(s,false,now) then
    s.play=nil;s.queue=nil
    local t=s.t
    if s.cruise then C.focus(s,point)
    else t.side=0;t.lift=point.z;t.pan=0;t.focus=1;t.aimX=point.x;t.aimY=point.y end
    say(s,'对焦',now)
   elseif not point then say(s,'未找到对焦点 · 保持原构图',now) end
   print('[PBZStudio] chest='..tostring(name)..'\n')
  end
  if push('SpaceBar') or command=='shutter' then
   s.press60=now
   if s.queue then s.queue=nil;say(s,'已取消后续拍摄',now)
   elseif not a.pendingPhoto and (s.t.burst~=3 or acquire(s,s.ind,now)) then
    s.queue={i=1,mode=s.t.burst,count=s.t.burst==1 and 1 or 3,at=now+(s.past and .12 or 0)+({s.t.burst==3 and .18 or 0,3,5,10})[s.t.timer]}
   end
  end
  if dirty or s.nextFrame<=now then
   draw(s,now)
   s.nextFrame=now+(s.ind and 1/18 or s.actor and 0 or 1/30)
  end
  return true
 end
end
