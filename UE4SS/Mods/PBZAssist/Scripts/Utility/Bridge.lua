-- PBZ Utility Wheel35. Only the mounted wheel borrows a cursor.
return function(H,dir,Life)
 assert(type(LoopInGameThreadWithDelay)=='function','game-thread timer unavailable')
 local U=assert(loadfile(dir..'Session.lua'))()
 local photo=assert(loadfile(dir..'Photo.lua'))(dir)
 local function valid(v) return v and v:IsValid() end
 local function same(x,y) return valid(x) and valid(y) and x:GetAddress()==y:GetAddress() end
 local function lib(mod,name) return StaticFindObject('/Script/'..mod..'.Default__'..name) end
 local function setVis(w,v) if valid(w) then w:SetVisibility(v and 3 or 1) end end
 -- A torn-down optional UMG child can be a TrivialObject on travel. Never let
 -- that interrupt input/pause restoration, or dispose a valid rewind ring.
 local function show(w,v) if w then pcall(setVis,w,v) end end
 local function note(s) print('[PBZUtility] '..s..'\n') end
 local function field(o,k) return o:GetPropertyValue(k) end
 local function key(n) return {KeyName=FName(n)} end
 local class='/Game/Mods/PBZCharacterTemplate/Core/UI/Utility/WBP_PBZUtility.WBP_PBZUtility_C'
 local controller='/Game/Mods/PBZCharacterTemplate/Core/BP/UI/BP_ModUIController.BP_ModUIController_C'
 local bindings=assert(loadfile(dir..'Bindings.lua'))()()
 local a={valid=valid,same=same,lib=lib,bindings=bindings}
 local function loc(zh,en)
  local out=(bindings.english and en or zh):gsub('%%key%%',function()return bindings.name end)
  return out
 end

 -- FP46. A stable local gameplay camera can deputize for the pawn.
 -- Sample only while the game owns the view. No camera writes in this observer.
 local observed,nextObserve= nil,0
 local function desc(x)
  local ok,v=pcall(function()return x:GetFullName()end)
  return ok and tostring(v):sub(1,220) or '-'
 end
 local function sequence(p)
  local c=StaticFindObject('/Script/ProjectPBZ.PBZLevelSequenceManager')
  if not valid(c) then return nil end
  local mgr=lib('Engine','SubsystemBlueprintLibrary'):GetWorldSubsystem(p,c)
  if valid(mgr) then return mgr:IsInSequence() end
 end
 local function cameraKind(pc,p,v)
  local owner=v:GetOwner()
  local own=same(owner,p) or same(owner,pc) or same(owner,pc.PlayerCameraManager)
  local ok,component=pcall(function()return pc.PlayerCameraManager:GetCurrentActivateCameraComponent()end)
  local attached=ok and valid(component) and same(component:GetOwner(),v)
  local camera=StaticFindObject('/Script/Engine.CameraActor')
  local gameplay=StaticFindObject('/Script/GameplayCameras.GameplayCameraActorBase')
  local pawn=StaticFindObject('/Script/Engine.Pawn')
  if valid(pawn) and v:IsA(pawn) then return nil,owner end
  if same(v,pc) or same(v,pc.PlayerCameraManager) then return 'controller',owner end
  if attached then return 'active-component',owner end
  if valid(gameplay) and v:IsA(gameplay) then return 'gameplay',owner end
  if valid(camera) and v:IsA(camera) then
   if own then return 'local-camera',owner end
   local ai=p.Mesh:GetAnimInstance()
   if valid(ai) and field(ai,'GameplayTag_IsInCombat')==true then return 'battle-camera',owner end
  end
  return nil,owner
 end
 local function inspect(h)
  local v,p,pc=h.v,h.p,h.pc
  if not valid(v) or not same(v:GetWorld(),h.world) then return 'world' end
  h.kind=nil;h.owner=nil;h.seq=nil
  h.seq=sequence(p)
  if h.seq~=false then return h.seq and 'sequence' or 'sequence-unknown' end
  if pc:IsMoveInputIgnored() or pc:IsLookInputIgnored() or pc.bShowMouseCursor or a.gs:IsGamePaused(p) then return 'input' end
  h.kind,h.owner=cameraKind(pc,p,v)
  if not h.kind then return 'unclassified' end
  return 'clear'
 end
 -- FP47: a sequence may leave the unowned camera on the controller inside
 -- the capsule. Require a witnessed sequence, not just a controller view.
 local release47
 local function witnessed(pc,p,time)
  release47={pc=pc,p=p,world=p:GetWorld(),at=time}
 end
 local function orphan(h)
  local pc,p,cm=h.pc,h.p,h.pc.PlayerCameraManager
  if not same(h.v,pc) or not same(pc:K2_GetPawn(),p) or not same(pc:GetViewTarget(),pc)
    or not valid(cm) or valid(cm:GetCurrentActivateCameraComponent()) then return false end
  local pos,root=cm:GetCameraLocation(),p:K2_GetActorLocation()
  local x,y,z=pos.X-root.X,pos.Y-root.Y,pos.Z-root.Z
  local r=math.sqrt(x*x+y*y)
  return r<55 and math.abs(z)<155,r,z
 end
 -- FP49: share the wheel's 8 ms timer. A single non-renewable burst per
 -- handoff. No polling of the scene, no mouse input or control rotation.
 local fast49
 local function finish49(reason)
  local q=fast49
  fast49=nil
  if q and q.sent then
   note(string.format('FP49 %s samples=%d forced=%s xy=%.2f dz=%.2f',reason,q.samples,tostring(q.forced or false),q.r,q.z))
  end
 end
 local function dialogView(pc,p,ctl,ui)
  local q=fast49 or release47
  local time=a.gs:GetRealTimeSeconds(p)
  if time<q.at or time-q.at>90 or not same(q.pc,pc) or not same(q.p,p) or not same(q.world,p:GetWorld()) then
   finish49('owner changed');release47=nil;return
  end
  if fast49 then
   if time>=q.deadline or time<q.start or q.cycles>=63 then
    finish49('timeout');return
   end
   if time<q.nextFast then return end
   q.cycles=q.cycles+1;q.nextFast=time+.00799
  else
   -- First UI edge may arrive immediately after a slow observation.
   if ui and not q.uiSeen then q.uiSeen=true
   elseif time<(q.dialogDue or 0) then return end
   q.dialogDue=time+.05
  end
  local target=pc:GetViewTarget()
  if not same(target,q.sent and p or pc) or not same(pc:GetWorld(),q.world) then
   finish49('external view');return
  end
  local host=field(ctl,'Host')
  if not valid(host) or not same(field(host,'BoundActor'),p) or field(host,'CinematicWorker')==true then
   finish49('host changed');return
  end
  local manager=field(host,'CharacterIdleManager')
  local dialog=valid(manager) and field(manager,'DialogueLoopOnly')==true
  if not dialog and (q.sent or not ui) then finish49('dialog closed');return end
  if a.gs:IsGamePaused(p) or sequence(p)~=false then finish49('sequence or pause');return end
  if not q.deadline then
   if not dialog then
    local near,r,z=orphan({pc=pc,p=p,v=pc})
    if not near or r>2 or math.abs(z)>2 then return end
   end
   q.start=time;q.deadline=time+.5;q.nextFast=time+.00799;q.cycles=1
   fast49=q
  end
  if not dialog then return end
  local frame=a.sys:GetFrameCount()
  if q.sent then
   if frame==q.frame then return end
   q.frame=frame
   local cm=pc.PlayerCameraManager
   if not same(q.cm,cm) or not same(pc:K2_GetPawn(),p) then finish49('camera changed');return end
   local comp=cm:GetCurrentActivateCameraComponent()
   if valid(comp) and not same(comp:GetOwner(),p) then finish49('active camera');return end
   local pos,root=cm:GetCameraLocation(),p:K2_GetActorLocation()
   local dx,dy=pos.X-root.X,pos.Y-root.Y
   q.r=math.sqrt(dx*dx+dy*dy);q.z=pos.Z-root.Z;q.samples=q.samples+1
   if not (q.r<=2 and math.abs(q.z)<=2) then finish49('left origin');return end
   if not q.forced and q.samples>=2 and time-q.sent>=.024 then
    q.forced=true
    local ok=pcall(function()pc:ForceUpdateCameraView()end)
    if not ok then finish49('refresh unavailable');return end
    -- A successful call is not proof of motion; read the next real frame.
   end
   return
  end
  local near,r,z=orphan({pc=pc,p=p,v=pc})
  if not near or r>2 or math.abs(z)>2 then finish49('not at origin');return end
  q.dialogDue=math.huge
  pc:SetViewTargetWithBlend(p,0,0,0,false)
  local got=same(pc:GetViewTarget(),p)
  note(string.format('FP48 dialog controller -> pawn=%s xy=%.2f dz=%.2f',tostring(got),r,z))
  if not got then finish49('refused');return end
  if fast49 then
   q.sent=time;q.samples=0;q.r=r;q.z=z;q.frame=frame;q.cm=pc.PlayerCameraManager
  end
  release47=nil;observed=nil;return true
 end
 local function restoreThird(h,time,reason)
  local q=release47
  if not q then return end
  if time<q.at or time-q.at>90 or not same(q.pc,h.pc) or not same(q.p,h.p) or not same(q.world,h.world) then
   release47=nil;return
  end
  if reason~='clear' or not same(h.v,h.pc) then
   q.since=nil
   if h.ready then release47=nil end
   return
  end
  local ok,near,r,z=pcall(orphan,h)
  if not ok or not near then
   q.since=nil
   if h.ready then release47=nil;note('FP47 post-sequence keep native camera xy='..tostring(r)) end
   return
  end
  if not q.last or time-q.last>.45 then q.since=time end
  q.last=time
  q.since=q.since or time
  if not h.ready or time-q.since<.65 then return end
  release47=nil
  if sequence(h.p)~=false or not same(h.pc:GetViewTarget(),h.pc) then return end
  h.pc:SetViewTargetWithBlend(h.p,0,0,0,false)
  local got=same(h.pc:GetViewTarget(),h.p)
  note(string.format('FP47 post-sequence controller -> pawn=%s xy=%.1f dz=%.1f',tostring(got),r,z))
  if got then observed=nil;return true end
 end
 local function observe(pc,p,time)
  if time<nextObserve and nextObserve-time<=.10 then return end
  nextObserve=time+.09
  local v=pc:GetViewTarget()
  if same(v,p) then observed=nil;release47=nil;return end
  if not valid(v) then observed=nil;return end
  local h=observed
  if not h or not same(h.v,v) or not same(h.pc,pc) or not same(h.p,p) or
    not same(h.world,p:GetWorld()) or time<h.last or time-h.last>.45 then
   h={v=v,p=p,pc=pc,world=p:GetWorld(),due=time};observed=h
  end
  h.last=time
  if time<h.due then return end
  h.due=time+.08
  local ok,reason=pcall(inspect,h)
  if not ok then reason='unavailable:'..tostring(reason):sub(-90) end
  if reason=='clear' then h.since=h.since or time else h.since=nil end
  h.ready=h.since and time-h.since>=.65 or false
  if reason=='sequence' then witnessed(pc,p,time)
  elseif restoreThird(h,time,reason) then return true end
  local state=reason..':'..tostring(h.kind)..':'..tostring(h.ready)
  if h.status~=state and (not h.report or time>=h.report) then
   h.status=state;h.report=time+.5
   local extra,detail=pcall(function()
    local comp=pc.PlayerCameraManager:GetCurrentActivateCameraComponent()
    return ' activeOwner='..desc(valid(comp) and comp:GetOwner())..' inCombat='..tostring(field(p.Mesh:GetAnimInstance(),'GameplayTag_IsInCombat'))
   end)
   note('FP46 host '..state..' seq='..tostring(h.seq)..' target='..desc(v)..' owner='..desc(h.owner)..(extra and detail or ''))
  end
 end
 function a:hostReady(v,p)
  local h=observed
  return h and h.ready and same(h.v,v) and same(h.pc,self.pc) and same(h.p,p) and same(h.world,p:GetWorld())
 end
 local function permit(pc,p,v,studio)
  if not a:hostReady(v,p) or not same(pc:K2_GetPawn(),p) or not same(pc:GetViewTarget(),v) then return false end
  if not same(v:GetWorld(),p:GetWorld()) or sequence(p)~=false or a.gs:IsGamePaused(p) then return false end
  if studio then
   if not studio.externalOK or not same(studio.original,v) or not same(studio.pc,pc) then return false end
  elseif pc:IsMoveInputIgnored() or pc:IsLookInputIgnored() or pc.bShowMouseCursor then return false end
  return cameraKind(pc,p,v)~=nil
 end
 function a:canBorrow(v,why,studio)
  if same(v,self.pawn) then return true end
  local ok,allow=pcall(permit,self.pc,self.pawn,v,studio)
  note('FP46 '..why..' allowed='..tostring(ok and allow)..' target='..desc(v))
  return ok and allow
 end
 function a:restoreView(pc,p,world,original)
  local current=pc:K2_GetPawn()
  if not valid(current) or not same(current:GetWorld(),world) then return end
  if same(current,p) and not same(original,current) then
   local ok,usable=pcall(function()return valid(original) and same(original:GetWorld(),world)end)
   if ok and usable then note('FP46 restore '..desc(original));return original end
  end
  return current
 end
 local session=U.new(a)
 local fpOK,fp=pcall(function()return assert(loadfile(dir..'FirstPerson.lua'))()(a,dir) end)
 if not fpOK then note('FP1 module unavailable '..tostring(fp));fp=nil end
 local studioOK,studioErr=pcall(function() assert(loadfile(dir..'Studio.lua'))()(a,dir,photo) end)
 if not studioOK then note('Studio unavailable '..tostring(studioErr)) end
 function a:alive(p)
  local asc=self.abilities:GetAbilitySystemComponent(p)
  return valid(asc) and asc:GetGameplayTagCount({TagName=FName('CharacterState.Dead')})==0
 end
 -- FP43: persist equipment only. This never activates a camera at startup.
 local toolPath,lastTool
 local function readTool(path)
  local f,_,err=io.open(path,'rb')
  if not f then return err==2 and '' or nil end
  local v=f:read(64);f:close()
  return v
 end
 local function loadTool()
  local root=a.sys:GetProjectSavedDirectory():ToString():gsub('\\','/'):gsub('/+$','')
  if root=='' then return end
  local path=root..'/PBZ_UtilityTool_v1.ini'
  local v=readTool(path)
  if v~='' and v~='tool=camera\n' and v~='tool=first-person\n' and v~='tool=snapshot\n' then return end
  toolPath,lastTool=path,v
  a.first=v=='tool=first-person\n' and fpOK and fp~=nil
  a.quick=v=='tool=snapshot\n'
  if v~='' then note('FP43 equipped from disk: '..v:sub(6,-2)) end
 end
 local function saveTool(tool)
  local v='tool='..tool..'\n'
  if v==lastTool then return end
  local ok=pcall(function()
   assert(toolPath and readTool(toolPath)==lastTool)
   local f=assert(io.open(toolPath,'wb'))
   local wrote=f:write(v)
   assert(f:close() and wrote and readTool(toolPath)==v)
   lastTool=v
  end)
  if not ok then note('FP43 equipment memory only') end
 end
 local function syncIcon(self)
  local name=self.first and 'Eye' or self.quick and 'Quick' or 'Photo'
  if not valid(self.hud) or self.iconName==name then return end
  local ok=pcall(function()
   local tex=lib('Engine','KismetRenderingLibrary'):ImportFileAsTexture2D(self.pawn,dir..'Badge35'..name..'.png')
   assert(valid(tex))
   self.hud.Photo:SetBrushFromTexture(tex,false)
  end)
  if ok then self.iconName=name end
 end
 function a:display()
  if valid(self.hud) then return end
  local cl=StaticFindObject(class)
  if not valid(cl) then cl=LoadAsset(class) end
  assert(valid(cl),'missing WBP_PBZUtility')
  local ui=lib('UMG','WidgetBlueprintLibrary'):Create(self.pc,cl,self.pc)
  assert(valid(ui),'create HUD')
  self.hud=ui;ui:SetVisibility(3);ui:AddToViewport(38)
  self.prev=nil;self.badge=nil;self.badgeLast=nil;self.badgeUntil=nil
  show(ui.Photo,false);show(ui.Scan,false)
  self.iconName=nil;syncIcon(self)
 end
 function a:ownsHeadLook(pc)
  return fp and fp.ownsLook(pc)
 end
 local combatReturn
 function a:clear()
  bindings:hide();bindings.plate=nil;bindings.slots=nil;bindings.hud=nil;bindings.armed=false;bindings.wait=0
  observed=nil
  combatReturn=nil;self.wheelReturn=nil
  self.backFP=nil
  if fp then fp.stop('gate') end
  if self.studio then self:exitStudio() end
  if a.rewind then a.rewind.leave() end
  self.cards=nil
  local ui=self.hud;self.hud=nil;self.prev=nil;self.notice=nil
  if valid(ui) then pcall(function() ui:RemoveFromParent() end) end
 end
 local function label(self,text)
  self.hud.Notice:SetText(lib('Engine','KismetTextLibrary'):Conv_StringToText(text))
  show(self.hud.Notice,true)
 end
 -- Wheel44: one Slate pass behind the dial. HitTestInvisible, never a gameplay post-process.
 local function retire(v)
  if not v then return end
  v.anim=nil;v.alpha=0
  for _,n in ipairs(v) do show(n,false) end
 end
 local function fade(v,on)
  if not v or v.broken then return end
  local goal=on and 1 or 0
  if v.goal==goal then return end
  v.goal=goal;v.start=v.alpha;v.at=session.last
  v.duration=on and .18 or .24
  v.anim=true
 end
 local function paintVeil(v)
  local now=a.gs:GetRealTimeSeconds(a.pawn)
  local t=math.min(1,math.max(0,(now-v.at)/v.duration))
  if now<v.at or a.studio or a.pendingPhoto then retire(v);v.goal=0;return end
  local alpha=v.start+(v.goal-v.start)*t*t*(3-2*t)
  if t>=1 then v.anim=nil end
  if alpha<=0 then
   if v.goal==0 then retire(v) end
   return
  end
  if alpha==v.alpha then return end
  v[1]:SetBlurStrength(7*alpha)
  v[2]:SetRenderOpacity(alpha)
  if v.alpha==0 then show(v[1],true);show(v[2],true) end
  v.alpha=alpha
 end
 -- Runtime wheel skin. The three active wedges occupy exactly one eighth each.
 local function choices(self)
  local size=self.layout:GetViewportSize(self.pc)
  local scale=self.layout:GetViewportScale(self.pc)
  assert(scale>0,'invalid wheel DPI')
  local cx,cy=size.X/scale/2,size.Y/scale/2
  if self.cards and self.cards.x==cx and self.cards.y==cy then return end
  if self.cards then
   for _,n in ipairs(self.cards.veil or {}) do pcall(function()n:RemoveFromParent()end) end
   for _,card in ipairs(self.cards) do for _,n in ipairs(card) do n:RemoveFromParent() end end
  end
  self.cards={x=cx,y=cy}
  local diameter=math.floor(math.min(748,cy*1.68,cx*1.7))
  local canvas=self.hud.Field
  local function node(kind,x,y,w,h,z)
   local n=StaticConstructObject(StaticFindObject('/Script/UMG.'..kind),self.hud.WidgetTree)
   local slot=canvas:AddChildToCanvas(n)
   slot:SetZOrder(z);slot:SetPosition({X=cx+x,Y=cy+y});slot:SetSize({X=w,Y=h})
   show(n,false)
   return n
  end
  local art={}
  self.cards[1]=art
  local libRender=lib('Engine','KismetRenderingLibrary')
  local v={alpha=0,goal=0}
  self.cards.veil=v
  local ok,why=pcall(function()
   local tex=libRender:ImportFileAsTexture2D(self.pawn,dir..'Wheel44Edge.png')
   assert(valid(tex),'missing Wheel44Edge.png')
   v[1]=node('BackgroundBlur',-cx,-cy,cx*2,cy*2,8)
   v[1]:SetBlurStrength(0)
   v[2]=node('Image',-cx,-cy,cx*2,cy*2,9)
   v[2]:SetBrushFromTexture(tex,false);v[2]:SetRenderOpacity(0)
  end)
  if not ok then v.broken=true;retire(v);note('Wheel44 unavailable '..tostring(why)) end
  for i,name in ipairs({'Ring','Quick','Photo','Eye','On'}) do
   local n=node('Image',-diameter*.5,-diameter*.5,diameter,diameter,10+i)
   art[i]=n
   local tex=libRender:ImportFileAsTexture2D(self.pawn,dir..(i>3 and 'DialFP' or 'Dial16')..name..'.png')
   if valid(tex) then n:SetBrushFromTexture(tex,false)
   elseif i<=3 then error('wheel art '..name)
   else self.cards.eyeLost=true end
  end
  local captions={}
  self.cards[2]=captions
  for i,y in ipairs({-53,-14,26}) do
   local n=node('TextBlock',-116,y,232,34,16)
   captions[i]=n
   n:SetFont(self.hud.Notice.Font)
   if not pcall(function() n:SetJustification(1) end) then pcall(function() n.Justification=1 end) end
   n:SetShadowOffset({X=1,Y=1});n:SetShadowColorAndOpacity({R=0,G=0,B=0,A=.9})
   n:SetRenderOpacity(i==1 and 1 or i==2 and .87 or .68)
  end
 end
 function a:hover(d,method)
  local art,captions=self.cards[1],self.cards[2]
  show(self.hud.Notice,false)
  show(art[1],true);show(art[2],d<0);show(art[3],d==1)
  show(art[4],not self.cards.eyeLost and d~=2);show(art[5],not self.cards.eyeLost and d==2)
  local current=self.first and '第一人称' or self.quick and '快照' or '拍照'
  local lines={d==0 and ('已装备 · '..current) or d==2 and '第一人称' or d<0 and '快照' or '拍照',
   d==0 and '上 · 第一人称' or d==2 and 'B 切换眼睛追踪' or d<0 and '直接拍摄' or '进入取景',
   d==0 and '松开取消' or '左键或松开 L 确认'}
  if bindings.english then
   local current=self.first and 'First person' or self.quick and 'Snapshot' or 'Camera'
   lines={d==0 and ('Equipped: '..current) or d==2 and 'First person' or d<0 and 'Snapshot' or 'Camera',
    d==0 and 'Up: First person' or d==2 and 'B: Eye tracking' or d<0 and 'Take snapshot' or 'Photo mode',
    d==0 and 'Release to cancel' or 'Click / release L'}
  end
  for i,n in ipairs(captions) do
   lines[i]=lines[i]:gsub(' L ',function() return ' '..bindings.name..' ' end)
   n:SetText(lib('Engine','KismetTextLibrary'):Conv_StringToText(lines[i]));show(n,true)
  end
  if method then note('hover='..d..' input='..method) end
 end
 -- Rate belongs to this wheel only. Reacquire a reset to the initial
 -- rate, never fight a different slow-motion effect or a pause.
 local function clockPair(a,lock)
  return a.gs:GetRealTimeSeconds(lock.world),a.gs:GetTimeSeconds(lock.world)
 end
 local function holdRate(a,lock)
  if not lock or not lock.own or not valid(lock.world) or a.gs:IsGamePaused(lock.world) then return end
  local v=a.gs:GetGlobalTimeDilation(lock.world)
  if math.abs(v-lock.own)<.00001 then return end
  if math.abs(v-lock.old)>.00001 then
   note('Wheel41 external rate='..v);lock.own=nil;return
  end
  a.gs:SetGlobalTimeDilation(lock.world,lock.own)
  lock.resets=lock.resets+1
 end
 -- Same input-stack barrier as the studio; raw controller state remains readable.
 local tail63
 local function release63(lock)
  local g=lock.guard
  if g then
   pcall(function() if valid(g) and valid(lock.pc) then g:DisableInput(lock.pc) end end)
   pcall(function() if valid(g) then g:K2_DestroyActor() end end)
   lock.guard=nil
  end
 end
 local function drain63()
  if not tail63 then return end
  local lock=tail63
  local ok,held=pcall(function()
   return valid(lock.pc) and valid(lock.world) and same(lock.pc,a.pc)
    and not a:menuOwnsInput(a.ctl) and lock.pc:IsInputKeyDown(key('LeftMouseButton'))
    and a.gs:GetRealTimeSeconds(lock.world)<lock.until63
  end)
  if not ok or not held then release63(lock);tail63=nil end
 end
 function a:open(cam)
  self:display()
  local old=self.gs:GetGlobalTimeDilation(self.pawn)
  if not old or old<=.001 or (self.pc:IsLookInputIgnored() and not self:ownsHeadLook(self.pc)) then return false end
  self.notice=nil
  choices(self);self:hover(0)
  local lock={pc=self.pc,world=self.pawn:GetWorld(),old=old,own=old*.20}
  lock.resets=0
  local ok,tr,tg=pcall(clockPair,self,lock)
  if ok then lock.tr=tr;lock.tg=tg end
  if tail63 then release63(tail63);tail63=nil end
  self.lock=lock
  lock.guard=lock.world:SpawnActor(StaticFindObject('/Script/Engine.Actor'),self.pawn:K2_GetActorLocation(),{Pitch=0,Yaw=0,Roll=0})
  assert(valid(lock.guard),'wheel guard')
  lock.guard.bBlockInput=true;lock.guard.InputPriority=10000
  lock.guard:EnableInput(self.pc)
  assert(lock.guard.bBlockInput and valid(lock.guard:GetComponentByClass(StaticFindObject('/Script/Engine.InputComponent'))),'wheel input component')
  self.pc:SetIgnoreLookInput(true);lock.looking=true
  self.gs:SetGlobalTimeDilation(lock.world,lock.own)
  local actual=self.gs:GetGlobalTimeDilation(lock.world)
  if math.abs(actual-lock.own)>.00001 then
   -- A clamped slow-motion rate is not a failed wheel. Undo only our own change.
   if actual~=old then self.gs:SetGlobalTimeDilation(lock.world,old) end
   lock.own=nil
  end
  -- Do not flush L. Position is in pixels; selection uses viewport units.
  if not self.pc.bShowMouseCursor then
   lock.cursor=true
   lib('UMG','WidgetBlueprintLibrary'):SetInputMode_GameAndUIEx(self.pc,nil,0,false,false)
   self.pc.bShowMouseCursor=true
   local size=self.layout:GetViewportSize(self.pc)
   lock.centered=pcall(function() self.pc:SetMouseLocation(math.floor(size.X/2),math.floor(size.Y/2)) end)
   lock.mx=self.cards.x;lock.my=self.cards.y
   if not lock.centered then
    local pos=self.layout:GetMousePositionOnViewport(self.pc)
    lock.mx=pos.X;lock.my=pos.Y
   end
   note('Wheel35 cursor='..tostring(self.pc.bShowMouseCursor)..' centered='..tostring(lock.centered))
  end
  fade(self.cards.veil,true)
  note('wheel open equipped='..(self.first and 'first-person' or self.quick and 'snapshot' or 'camera')..' slow='..tostring(lock.own))
  return true
 end
 function a:painted()
  -- R3: the mounted HUD is checked on a subsequent frame; a cached FGeometry is not a lifetime signal.
  return valid(self.hud) and self.hud:IsInViewport()
 end
 function a:close(reason)
  local held=self.lock
  if held and held.guard then
   if reason=='click' or reason=='click-empty' then
    held.until63=session.last+2
    tail63=held
   else release63(held) end
  end
  if self.cards then fade(self.cards.veil,false) end
  local lock=self.lock
  if self.cards then for _,card in ipairs(self.cards) do for _,n in ipairs(card) do show(n,false) end end end
  if lock then
   pcall(function()
    local tr,tg=clockPair(self,lock)
    if lock.tr and tr>lock.tr then
     note(('Wheel41 elapsed=%.3f game=%.3f effective=%.3f target=%.3f resets=%d'):format(tr-lock.tr,tg-lock.tg,(tg-lock.tg)/(tr-lock.tr),lock.old*.20,lock.resets))
    end
   end)
   note('wheel close reason='..tostring(reason)..' x='..tostring(session.x))
   if valid(self.hud) then show(self.hud.Notice,false) end
   local ok,why=pcall(function()
    if lock.own and valid(lock.world) and math.abs(self.gs:GetGlobalTimeDilation(lock.world)-lock.own)<.00001 then
     self.gs:SetGlobalTimeDilation(lock.world,lock.old)
    end
   end)
   local freed,err=pcall(function()
    if lock.looking and valid(lock.pc) then lock.pc:SetIgnoreLookInput(false) end
    lock.looking=false
   end)
   local released,msg=pcall(function()
    if lock.cursor and valid(lock.pc) and not self:menuOwnsInput(self.ctl) then
     lock.pc.bShowMouseCursor=false
     lib('UMG','WidgetBlueprintLibrary'):SetInputMode_GameOnly(lock.pc,false)
     lock.pc.bShowMouseCursor=false
     self.wheelReturn={pc=lock.pc,untilAt=session.last+.20}
    end
    lock.cursor=false
   end)
   if ok and freed and released then self.lock=nil else note('release: '..tostring(why or err or msg)) end
  end
  if valid(self.hud) then
   for _,k in ipairs({'Wheel','Left','Right','Help','Current'}) do show(field(self.hud,k),false) end
  end
 end
 function a:equip(quick,first)
  if first and not fp then note('first-person unavailable');return end
  -- FP20: equipping is not entering the studio.
  self.backFP=nil
  self.first=first;self.quick=quick
  saveTool(first and 'first-person' or quick and 'snapshot' or 'camera')
  syncIcon(self)
  if quick and self.rewind then self.rewind.leave() end
  if first then
   -- The wheel changes tools, not the recorded world.
   note('equipped=first-person')
   label(self,loc('已装备第一人称  ·  %key% 切换视角','First person · %key% to toggle'))
   self.notice=session.last+2.5
   return
  end
  note('equipped='..(quick and 'snapshot' or 'camera'))
  label(self,quick and loc('已装备快照  ·  %key% 直接拍照','Snapshot · %key% to capture') or loc('已装备拍照  ·  %key% 进入取景','Camera · %key% for photo mode'))
  self.notice=session.last+2.5
 end
 function a:use(cam,now)
  if self.cards and self.cards.veil then retire(self.cards.veil);self.cards.veil.goal=0 end
  self:display()
  if self.first then
   local ok=fp and fp.toggle(now)
   label(self,not ok and loc('当前无法切换视角','View unavailable') or not fp.leaving() and fp.on() and loc('第一人称','First person') or loc('第三人称','Third person'))
   self.notice=now+1.5
   return
  end

  if not self.quick then
   if studioOK then
    if fp and fp.on() then self.backFP=fp.suspend() end
    if fp and not fp.clean() then return end
    self:enterStudio(now)
    if self.studio then
     self.studio.backFP=self.backFP;self.backFP=nil
     self:updateStudio(now)
    elseif self.backFP then
     local saved=self.backFP;self.backFP=nil
     fp.resume(saved,now)
    end
   end
   return
  end
  if self.shutter and now>=self.shutter and now-self.shutter<.3 then return end
  self.shutter=now

  if not studioOK then return end
  self:enterStudio(now)
  if self.studio then
   self.studio.quick=true
   self.studio.queue={i=1,mode=1,count=1,at=now}
   self:updateStudio(now)
  end
 end
 function a:snap(now,studio)
  if self.pendingPhoto or studio.review then return false end
  local req={start=now,id=studio.queue.i}
  local ok,err=pcall(photo.request,self,req)
  if not ok then note('film request failed '..tostring(err));return false end
  self.pendingPhoto=req
  studio.firing=true
  bindings:hide();studio.ui:blank();show(self.hud.Photo,false);show(self.hud.Notice,false);self.visibleBadge=false
  return true
 end
 function a:pollShot(now)
  local req,s=self.pendingPhoto,self.studio
  if not req or not s then return end
  local good,ok,why=pcall(photo.poll,req,now,self)
  if good and ok==nil then return end
  self.pendingPhoto=nil
  if good and ok then
   s.proofs[#s.proofs+1]=req
   if s.queue then s.queue.at=math.max(s.queue.at,now+.1) end
  else
   note('film error '..tostring(why or ok));s.queue=nil
   s.msg=why or loc('未能获取照片，请查看日志','Capture failed. Check log.');s.untilAt=now+3
  end
  if not s.queue then self:openProofs(now) end
 end
 function a:draw(now,cam,wheel)
  self:display()
  if wheel then return end

  if self.notice then
   show(self.hud.Notice,not wheel and now<self.notice)
   if now>=self.notice then self.notice=nil end
  end

 end
 local function matches(c,pc)
  return valid(c) and c:GetClass():GetFullName():match('^%S+ (.+)$')==controller and same(field(c,'Player'),pc) and valid(field(c,'Host'))
 end
 local cache,recheck=nil,0
 local function resolve(pc)
  if recheck<=0 or not matches(cache,pc) then
   cache=nil;recheck=240
   for _,c in ipairs(FindAllOf('BP_ModUIController_C') or {}) do
    if matches(c,pc) then
     if cache then cache=nil;return end
     cache=c
    end
   end
  end
  recheck=recheck-1
  return cache
 end
 local idle,errors=0,0
 local function block(n,reason)
  if fast49 and reason~="gameplay-gate" and reason~="external-cursor" then finish49("blocked") end
  combatReturn=nil
  if a.studio then note('studio gate '..tostring(reason)) end
  if session.source or session.phase~='blocked' then session:stop(reason) end
  idle=n
 end
 local function rawX(pc)
  return pc:GetInputVectorKeyState(key('MouseX')).X,pc:GetInputVectorKeyState(key('MouseY')).X
 end
 local function pulse(pc,name)
  return pc:WasInputKeyJustPressed(key(name))
 end
 local function pressed(pc,name)
  local ok,value=pcall(pulse,pc,name)
  return ok and value==true
 end
 local function choose(pc,click)
  if click and a.lock and a.lock.cursor then
   local pos=a.layout:GetMousePositionOnViewport(pc)
   local cx,cy=a.cards.x,a.cards.y
   local r=math.max(14,math.min(748,cy*1.68,cx*1.7)*.052)
   session.x=0;session.y=0;session.direction=0
   return 0,(pos.X-cx)*2/r,'click',(cy-pos.Y)*2/r
  end

  local scroll=pc:GetInputAnalogKeyState(key('MouseWheelAxis')) or 0
  if scroll>0 or pressed(pc,'MouseScrollUp') then return 1,0,'scroll' end
  if scroll<0 or pressed(pc,'MouseScrollDown') then return -1,0,'scroll' end
  if pc:IsInputKeyDown(key('Up')) then return 2,0,'arrow' end
  if pc:IsInputKeyDown(key('Right')) then return 1,0,'arrow' end
  if pc:IsInputKeyDown(key('Left')) then return -1,0,'arrow' end
  local lock=a.lock
  if lock and lock.cursor and pc.bShowMouseCursor then
   local pos=a.layout:GetMousePositionOnViewport(pc)
   local dx,dy=pos.X-lock.mx,pos.Y-lock.my
   lock.mx=pos.X;lock.my=pos.Y
   if math.abs(dx)+math.abs(dy)>.1 then
    lock.pointer=true
    local cx,cy=a.cards.x,a.cards.y
    local r=math.max(14,math.min(748,cy*1.68,cx*1.7)*.052)
    session.x=0;session.y=0
    return 0,(pos.X-cx)*2/r,'pointer',(cy-pos.Y)*2/r
   elseif lock.pointer then return 0,0,'pointer',0 end
  end
  local x=pc:GetInputAnalogKeyState(key('MouseX')) or 0
  local y=pc:GetInputAnalogKeyState(key('MouseY')) or 0
  local ok,rx,ry=pcall(rawX,pc)
  if ok and type(rx)=='number' and type(ry)=='number' and (rx~=0 or ry~=0) then
   return 0,rx*.14,'mouse-raw',ry*.14
  end
  return 0,x,'mouse',y
 end
 local function badge(now,down)
  if not valid(a.hud) then return end
  -- The studio owns the right edge, including follow, cruise and review.
  -- Discard the old L pulse so it cannot reappear on clean-screen or exit.
  if a.studio then
   bindings:hide()
   if a.visibleBadge then show(a.hud.Photo,false) end
   a.visibleBadge=false;a.badge=0;a.badgeUntil=nil;a.badgeLast=now
   return
  end
  local dt=math.max(0,now-(a.badgeLast or now));a.badgeLast=now
  if down then
   if not a.badgeUntil or now>a.badgeUntil+.5 then dt=0 end
   a.badgeUntil=now+2.5
  end
  local remaining=(a.badgeUntil or -1)-now
  local alpha=a.badge or 0
  if remaining>=0 then alpha=math.min(1,alpha+2*dt)
  else alpha=math.max(0,alpha-2*math.min(dt,-remaining)) end
  a.badge=alpha

  local visible=alpha>0
  if not visible and bindings.plateVisible then bindings:hide() end
  if not visible and not a.visibleBadge then return end
  a.visibleBadge=visible
  show(a.hud.Photo,visible)
  if not visible then return end
  local o=a.hud.Photo
  local fade=alpha*alpha*(3-2*alpha)
  local dpi=a.layout:GetViewportScale(a.pc)
  if dpi>0 then
   local h=a.layout:GetViewportSize(a.pc).Y/dpi
   -- WBP bottom-right anchors, offsets (-232,-121), size 86 x 71.
   local shift=0
   if bindings.failed~=a.hud then
    local ok,msg=pcall(bindings.badge,bindings,a,a.layout:GetViewportSize(a.pc).X/dpi,h,fade)
    if ok then shift=msg or 0 else bindings:hide();bindings.failed=a.hud;note('key badge: '..tostring(msg)) end
   end
   o:SetRenderTranslation({X=132-shift,Y=85.5-h*.5})
  elseif bindings.plateVisible then bindings:hide() end
  o:SetRenderOpacity(fade)
 end
 function a:menuOwnsInput(ctl)
  return valid(ctl) and (field(ctl,'MenuOpen') or field(ctl,'Closing') or field(ctl,'InputCaptured') or field(ctl,'ModalInput')==true)
 end
 local function tick()
  drain63()
  if fp and not fp.clean() then return end
  if a.rewind and a.rewind.retry then a.rewind.retryCleanup() end
  if a.pendingPause and not a:recoverPause() then return end
  if a.pendingMove then
   if valid(a.pendingMove) then a.pendingMove:SetIgnoreMoveInput(false) end
   a.pendingMove=nil
  end
  if a.pendingLook then
   if valid(a.pendingLook) then a.pendingLook:SetIgnoreLookInput(false) end
   a.pendingLook=nil
  end
  if a.lock and session.phase~='wheel' then a:close();if a.lock then return end end
  if idle>0 then
   idle=idle-1
   if not fast49 then return end
  end
  local view=H.GetGameInstance()
  if not valid(view) then return block(60,'world') end
  if not valid(a.gs) then
   a.gs=H.GetGameplayStatics();a.sys=lib('Engine','KismetSystemLibrary')
   a.layout=lib('UMG','WidgetLayoutLibrary')
   a.abilities=lib('GameplayAbilities','AbilitySystemBlueprintLibrary')
  end
  if not a.toolLoaded then a.toolLoaded=true;pcall(loadTool) end
  local pc=a.gs:GetPlayerController(view,0)
  if not valid(pc) then return block(40,'controller') end
  local ctl=resolve(pc)
  if not ctl or field(ctl,'MasterEnabled')~=true or field(ctl,'PBZUtilityEnabled')~=true then return block(30,'disabled-or-host') end
  local p=pc:K2_GetPawn()
  if not valid(p) or not p:IsPlayerControlled() or not p:IsLocallyControlled() or not p:HasAuthority() or not a.sys:IsStandalone(p)
   or not a:alive(p) or not valid(pc.PlayerCameraManager)
   then return block(6,'owner-or-life') end
  local pausedUI=a.gs:IsGamePaused(p) and not (a.ownsPause and a:ownsPause(p,pc))
  local overlay=a:menuOwnsInput(ctl) or pausedUI
  if overlay then bindings.wait=0;bindings.armed=false
  elseif bindings:sync(ctl,session.phase=='blocked') then
   bindings:hide()
   if session.phase=='wheel' or session.phase=='arming' then session:cancel('binding-change') end
  end
  if fast49 or release47 then
   if pausedUI or a.studio or a.lock or a.pendingPhoto or (fp and fp.on()) then
    finish49('other mode')
   else
    local ok,done=pcall(dialogView,pc,p,ctl,overlay or pc.bShowMouseCursor)
    if ok and done then combatReturn=nil
    elseif not ok then
     finish49('read error')
     if release47 and not release47.dialogWarn then
      release47.dialogWarn=true;note('FP48 dialog unavailable '..tostring(done))
     end
    end
   end
  end
  local keep=(combatReturn or (fp and fp.on())) and not a.studio and not a.lock and not a.pendingPhoto
      and same(a.pawn,p) and same(a.pc,pc) and same(a.ctl,ctl)
  if overlay and not keep then return block(6,'gameplay-gate') end
  local ownCursor=a.lock and a.lock.cursor and same(pc,a.lock.pc) and session.phase=='wheel'
  if a.wheelReturn and (a.studio or a.lock or not same(pc,a.wheelReturn.pc)
      or a.gs:GetRealTimeSeconds(p)>a.wheelReturn.untilAt) then a.wheelReturn=nil end
  if pc.bShowMouseCursor and not ownCursor and not (fpOK and fp.ownsPointer and fp.ownsPointer(pc)) and not (a.studio and a.studio.cursor) then
   local s=a.studio
   if a.wheelReturn then
    pc.bShowMouseCursor=false;a.wheelReturn=nil
   elseif s and s.reclaim and same(pc,s.pc) and a.gs:GetRealTimeSeconds(p)<=s.reclaim and not s.savedCursor then
    pc.bShowMouseCursor=false
    note('Alt release: cleared delayed cursor')
   elseif keep then overlay=true
   else return block(6,'external-cursor') end
  end
  local frame=a.sys:GetFrameCount()
  if frame==a.processed then return end
  local consecutive=(a.processed and frame==a.processed+1)
  a.processed=frame
  local source=tostring(ctl:GetAddress())..':'..tostring(p:GetAddress())..':'..tostring(pc:GetAddress())
  -- Reward dialogs own their mouse, pause and input, not the FP preference.
  local function runFP(now,passive)
   local saved=fp.step(now,passive)
   if saved then
    combatReturn={saved=saved,source=source,at=now,clearance=true}
    return true
   end
  end
  if overlay and keep and session.source==source then
   local t=a.gs:GetRealTimeSeconds(p)
   if session.phase~='blocked' then session:cancel('temporary-ui');note('FP42 UI hold paused='..tostring(pausedUI)) end
   session.last=t
   if combatReturn then combatReturn.ready=nil;combatReturn.stable54=nil;return end
   if fp.displaced() or field(ctl,'MenuOpen')==true then
    combatReturn={saved=fp.suspend('temporary-ui'),source=source,at=t,menu=true}
   elseif not pausedUI then runFP(t,true) end
   return
  end
  -- FP18: host cinematics can take input before or after changing view.
  -- Yield without borrowing any host locks. Never resume during film review.
  local suppressed=pc:IsMoveInputIgnored() or (pc:IsLookInputIgnored() and not a:ownsHeadLook(pc))
  if not a.studio and not a.lock and not a.pendingPhoto and not (fp and fp.on()) then
   local ok,recovered=pcall(observe,pc,p,a.gs:GetRealTimeSeconds(p))
   if not ok then observed=nil;release47=nil
   elseif recovered then combatReturn=nil;return end
  end
  -- Input suppression alone does not transfer ownership of the camera.
  local wheelOwner=suppressed and not a.studio and session.source==source and not a.pendingPhoto and
   ((fp and fp.on() and not fp.displaced()) or (pc.GetViewTarget and same(pc:GetViewTarget(),p)))
  if fp and fp.on() and not a.studio and not a.pendingPhoto and not a.lock
     and session.source==source and fp.displaced() then
   local ok,seq=pcall(sequence,p)
   if ok and seq==true then witnessed(pc,p,a.gs:GetRealTimeSeconds(p)) end
   note('FP46 yield target='..desc(pc:GetViewTarget()))
   observed=nil
   local saved=fp.suspend('host-camera')
   combatReturn={saved=saved,source=source,at=a.gs:GetRealTimeSeconds(p)}
   note('FP18 yielded')
   return
  end
  if combatReturn then
   local q=combatReturn
   local t=a.gs:GetRealTimeSeconds(p)
   -- FP54: clearance belongs to our own head-range guard. Do not treat
   -- that handoff as a cinematic, or a fresh manual toggle on L cancellation.
   if q.saved.head54 and pc:IsInputKeyDown(bindings.wheel) then
    combatReturn=nil;session:cancel('FP54 manual cancel');session.last=t;return
   end
   if q.source~=source or not same(q.saved.world,p:GetWorld()) or t<q.at or t-q.at>45
      or a.studio or a.lock or pc:IsInputKeyDown(bindings.wheel) then
    combatReturn=nil
   elseif q.saved.head54 and not same(pc:GetViewTarget(),p) and not same(pc:GetViewTarget(),q.saved.original) then
    -- Don't borrow a different camera just because it also looks like a battle camera.
    q.ready=nil;q.stable54=nil;return
   elseif not suppressed and not q.saved.head54 and a:hostReady(pc:GetViewTarget(),p) and
     (same(pc:GetViewTarget(),q.saved.original) or observed.kind=='battle-camera' or not same(q.saved.original,p)) then
    -- Never contest a return to the previous proxy; wait for the next manual L.
    combatReturn=nil
   elseif suppressed or not (same(pc:GetViewTarget(),p) or a:hostReady(pc:GetViewTarget(),p)) then
    if suppressed and same(pc:GetViewTarget(),p) and a.rewind and not a.quick then a.rewind.pulse(t,"combat",false) end
    q.ready=nil;q.stable54=nil
    return
   else
    q.ready=q.ready or t
    if session.phase=='blocked' then session.phase='idle';session.last=t end
    if t-q.ready<(q.menu and .4 or q.clearance and .12 or .25) then return end
    if q.saved.head54 and q.next54 and t<q.next54 then return end
    local status=fp.readyForReturn(q.saved)
    if q.saved.head54 then
     q.next54=t+.06
     local ok,seq=pcall(sequence,p)
     if ok and seq==true then q.stable54=nil;return end
     if status=='wait' then q.stable54=nil;return end
     if status=='ready' then
      q.stable54=q.stable54 or t
      if t-q.stable54<.1 then return end
     end
    elseif status=='wait' and t-q.ready<6 then return end
    combatReturn=nil
    if status=='ready' then
     local result=fp.resume(q.saved,t)
     if result=='retry' and (q.saved.head54 or t-q.at<8) then
      q.ready=t;q.clearance=true;combatReturn=q;return
     end
    end
    note((q.saved.head54 and 'FP54 return=' or 'FP42 return=')..tostring(fp.on())..' status='..status)
    return
   end
  end
  -- Control suppression during a combo isn't a world transition. Keep recording
  -- the same local owner, without acting on keys or changing input ownership.
  if not wheelOwner and not a.studio and (pc:IsMoveInputIgnored() or (not a.lock and pc:IsLookInputIgnored() and not a:ownsHeadLook(pc))) then
   if session.source~=source or a.lock or a.quick or (fp and fp.on()) then return block(6,'gameplay-gate') end
   if session.phase=='arming' then session:cancel('combat') end
   if a.rewind then a.rewind.pulse(a.gs:GetRealTimeSeconds(p),'combat',false) end
   return
  end
  if session.source~=source then session:stop('owner') end
  a.pc=pc;a.pawn=p;a.ctl=ctl
  local now=a.gs:GetRealTimeSeconds(p)
  -- A snapshot borrows the active view, including during film review.
  if fp and fp.on() then
   if runFP(now,false) then return end
   if a.quick and not fp.on() then
    if a.studio and a.studio.quick then a:exitStudio() end
    session:cancel('lost-view');session.last=now
    return
   end
  end
  a:pollShot(now)
  local down=pc:IsInputKeyDown(bindings.wheel)
  local cancel,reason=false,nil
  badge(now,down)
  if a.studio then
   if not a:updateStudio(now) then
    local back=a.studio.userExit and not a.studio.quick and a.studio.backFP
    a:exitStudio();session:cancel();session.last=now
    if back and fp then fp.resume(back,now) end
   end
   return
  end
  if not a.quick and a.rewind then a.rewind.pulse(now,session.phase,down) end
  local released=true
  if not down and consecutive and (session.phase=='arming' or session.phase=='wheel') then
   -- A flushed key state must not be treated as an ordinary release.
   released=pc:WasInputKeyJustReleased(bindings.wheel)==true
  end
  local direct=bindings:press(pc,not overlay and not down and session.phase=='idle' and session.source==source and not a.lock and not a.pendingPhoto and now-session.last<.42)
  if direct then
   bindings:invoke(a,direct,now)
   session.last=now;session.lastFrame=frame
   return
  end
  local click=session.phase=='wheel' and bindings.name~='LeftMouseButton' and
   (pc:IsInputKeyDown(key('LeftMouseButton')) or pressed(pc,'LeftMouseButton'))
  if down or session.phase=='arming' or session.phase=='wheel' then
   for _,k in ipairs({'Escape','LeftAlt','RightAlt','LeftControl','RightControl','Tab','LeftMouseButton','RightMouseButton'}) do
    if k~=bindings.name and not (click and k=='LeftMouseButton') and pc:IsInputKeyDown(key(k)) then cancel=true;reason=k;break end
   end
  end
  local pick,x,method,external,y=0,0,nil,false,0
  if session.phase=='wheel' then
   if not valid(a.hud) or not a.hud:IsInViewport() then cancel=true;reason='viewport'
   elseif (down or click) and not cancel then
    holdRate(a,a.lock)
    pick,x,method,y=choose(pc,click)
    if now-session.last>.42 and a.lock and a.lock.own then
     external=math.abs(a.gs:GetGlobalTimeDilation(p)-a.lock.own)>.00001
    end
   end
  end
  session:step({source=source,enabled=true,now=now,frame=frame,down=down,cancel=cancel,released=released,confirmed=consecutive and released,
   camera=true,click=click,dx=x,dy=y,pick=pick,method=method,reason=reason,external=external})
 end
 -- All Utility modes share this boundary, even if L was never pressed.
 local function discardFPWorld()
  local wasActive=fp and fp.on() or false
  if fp then fp.forgetWorld() end
  if a.forgetStudioWorld then a:forgetStudioWorld() end
  cache,recheck,idle=nil,0,0
  observed,nextObserve,release47,fast49,combatReturn,tail63=nil,0,nil,nil,nil,nil
  for _,k in ipairs({'pc','pawn','ctl','hud','cards','prev','notice','iconName',
   'studio','pendingPhoto','backFP','wheelReturn','lock','pendingPause',
   'pendingMove','pendingLook','processed','badge','badgeUntil','badgeLast',
   'visibleBadge','gs','sys','layout','abilities'}) do a[k]=nil end
  bindings.plate,bindings.slots,bindings.hud,bindings.glyph=nil,nil,nil,nil
  bindings.failed,bindings.plateVisible,a.shutter=nil,false,nil
  bindings.armed,bindings.wait,bindings.addr=false,0,nil
  session=U.new(a)
  a.fpTravelArmed=nil
  note('FPTravel19 detached active='..tostring(wasActive))
 end
 Life.onDrop(discardFPWorld)
 local function loop()
  if Life.blocked() then return end
  local ok,why=pcall(tick)
  local v=a.cards and a.cards.veil
  if ok and v and v.anim then
   local good,err=pcall(paintVeil,v)
   if not good then v.broken=true;retire(v);note('Wheel44 disabled '..tostring(err)) end
  end
  if not ok then
   fast49=nil;pcall(session.stop,session);pcall(a.close,a);pcall(a.clear,a)
   cache=nil;idle=100;errors=errors+1
   if errors<=6 then note('suspended: '..tostring(why)) end
  end
 end
 LoopInGameThreadWithDelay(8,loop)
 note('ready · 8-slot wheel · native camera R21 + FP1.1')
end
