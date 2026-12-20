-- R16. Standalone-only. Pause belongs to a single studio session in a single world.
return function(a,M)
 local C={mode=1}
 local function log(x) print('[PBZStudio][R16] '..x..'\n') end
 local function read(path)
  local h,_,errno=io.open(path,'rb')
  if not h then return errno==2 and '' or nil end
  local v=h:read(48);h:close();return v
 end
 function C.load()
  if C.loaded then return C.mode end
  C.loaded=true
  pcall(function()
   local root=a.sys:GetProjectSavedDirectory():ToString():gsub('\\','/'):gsub('/+$','')
   if #root==0 then return end
   local path=root..'/PBZ_CameraMode_v1.ini'
   local data=read(path)
   if data~='' and data~='mode=1\n' and data~='mode=2\n' then return end
   C.path=path;C.previous=data
   if data=='mode=2\n' then C.mode=2 end
  end)
  return C.mode
 end
 function C.remember(mode)
  if mode==C.mode then return end
  C.mode=mode
  local ok=pcall(function()
   assert(C.path and read(C.path)==C.previous)
   local value='mode='..mode..'\n'
   local h=assert(io.open(C.path,'wb'))
   local out=h:write(value)
   assert(h:close() and out and read(C.path)==value)
   C.previous=value
  end)
  if not ok then log('mode preference memory only') end
 end
 local function restore(l)
  if not a.valid(l.pc) then return end
  if l.fullChanged then
   pcall(function() if l.pc.bShouldPerformFullTickWhenPaused then l.pc.bShouldPerformFullTickWhenPaused=false end end)
  end
  if l.tickChanged then pcall(function() l.pc:SetTickableWhenPaused(false) end) end
 end
 local function unpause(l)
  if not l.owns or not a.valid(l.world) then return true end
  if not a.gs:IsGamePaused(l.world) then return true end
  if not a.valid(l.pc) or not a.same(a.gs:GetPlayerController(l.world,0),l.pc) then return true end
  -- Do not issue resume against another world during travel.
  a.gs:SetGamePaused(l.world,false)
  return not a.gs:IsGamePaused(l.world)
 end
 function a:recoverPause()
  local l=self.pendingPause
  if not l then return true end
  local ok,done=pcall(unpause,l)
  if ok and done then
   self.pendingPause=nil;log('pause cleared on retry');return true
  end
  l.retries=l.retries+1
  if l.retries>=3 then
   self.pendingPause=nil;log('resume refused; check game pause menu')
  end
  return false
 end
 function C.stop(s)
  local l=s.cruise
  if not l then return end
  s.cruise=nil
  local ok,done=pcall(unpause,l)
  restore(l)
  if not (ok and done) then
   l.retries=0;a.pendingPause=l
   log('resume pending')
  else log('released own pause='..tostring(l.owns)) end
  s.t=l.orbit
  s.queue=nil;s.play=nil;s.drag=nil;s.pop=nil;s.nextFrame=0
 end
 function a:ownsPause(p,pc)
  local s=self.studio;local f=s and ((s.paperPause and s.paperPause.cruise) or s.cruise)
  return f and f.owns and a.same(pc,f.pc) and a.same(p,f.pawn) and a.same(p:GetWorld(),f.world)
 end
 -- One read-only preflight per session of the script. Never create, play or seek a demo here.
 local observed=false
 local function hostCheck(w)
  if observed then return end
  observed=true
  local function probe(fn)
   local ok,v=pcall(fn)
   if ok and v~=nil then return tostring(v) end
   return '?'
  end
  local sub
  local available=probe(function()
   local cls=StaticFindObject('/Script/Engine.ReplaySubsystem')
   if not a.valid(cls) then return false end
   sub=a.lib('Engine','SubsystemBlueprintLibrary'):GetGameInstanceSubsystem(w,cls)
   return a.valid(sub)==true
  end)
  local wp=probe(function()
   local level=w:GetPropertyValue('PersistentLevel')
   local settings=level:GetPropertyValue('WorldSettings')
   local partition=settings:GetPropertyValue('WorldPartition')
   return a.valid(partition)
  end)
  local collections=probe(function()
   local values=w:GetPropertyValue('LevelCollections')
   return #values
  end)
  local function reflected(p)
   return probe(function() return a.valid(StaticFindObject(p))==true end)
  end
  log('ReplayCheck subsystem='..available..' recording='..probe(function()return sub:IsRecording()end)..
   ' playing='..probe(function()return sub:IsPlaying()end)..' collections='..collections..' partition='..wp..
   ' startFn='..reflected('/Script/Engine.ReplaySubsystem:StartRecordingReplay')..
   ' seekFn='..reflected('/Script/Engine.DemoNetDriver:GotoTimeInSeconds'))
 end
 function C.resume(s)
  local l=s.cruise
  if not l or not l.owns then return false end
  local ok,done=pcall(unpause,l)
  if not ok or not done then return false end
  restore(l);l.fullChanged=nil;l.tickChanged=nil;l.owns=false
  log('mode=2 paused=false');return true
 end
 function C.pause(s)
  local l=s.cruise
  local pc,w=l.pc,l.world
  if l.owns or a.pendingPause or a.gs:IsGamePaused(w) or not a.same(a.pawn,l.pawn) or not a.same(a.pc,pc) or not a.same(a.pawn:GetWorld(),w) then return false end
  local ok,why=pcall(function()
   local full=pc.bShouldPerformFullTickWhenPaused
   assert(type(full)=='boolean','missing full tick property')
   if not full then
    l.fullChanged=true;pc.bShouldPerformFullTickWhenPaused=true
    assert(pc.bShouldPerformFullTickWhenPaused,'full tick refused')
   end
   if not pc:GetTickableWhenPaused() then
    l.tickChanged=true;pc:SetTickableWhenPaused(true)
    assert(pc:GetTickableWhenPaused(),'controller tick refused')
   end
   l.owns=a.gs:SetGamePaused(w,true)==true
   assert(l.owns and a.gs:IsGamePaused(w),'game pause refused')
  end)
  if not ok then
   if l.owns then C.resume(s) else restore(l);l.fullChanged=nil;l.tickChanged=nil end
   log('pause unavailable '..tostring(why));return false
  end
  log('manual pause acquired');return true
 end
 function C.start(s,view)
  local pc=s.pc
  local w=a.pawn:GetWorld()
  if not a.valid(w) or not a.sys:IsStandalone(a.pawn) or a.gs:IsGamePaused(w) or a.pendingPause then return false end
  local l={world=w,pawn=a.pawn,pc=pc,orbit=M.copy(s.t),owns=false}
  s.cruise=l
  local ok,why=pcall(function()
   if not s.onlyPause then
   local cam=pc.PlayerCameraManager
   local pos=view and view.loc or cam:GetCameraLocation()
   local rot=view and view.rot or cam:GetCameraRotation()
   l.pos={X=pos.X,Y=pos.Y,Z=pos.Z}
   l.start=M.copy(l.pos)
   local t=s.t
   t.yaw=rot.Yaw;t.pitch=rot.Pitch;t.pan=0;t.dolly=1
   l.home=M.copy(t);l.dist=t.dist;l.lift=t.lift
   end
   if s.onlyPause then assert(C.pause(s)) end
  end)
  if not ok then log('free camera unavailable: '..tostring(why));C.stop(s);return false end
  s.play=nil;s.queue=nil;s.pop=nil;s.drag=nil;s.nextFrame=0
  if s.onlyPause then log('review paused=true');return true end
  log('mode=2 paused=false')
  pcall(hostCheck,w)
  return true
 end
 function C.home(s)
  local l=s.cruise
  s.t=M.copy(l.home);l.pos=M.copy(l.start);l.dist=s.t.dist;l.lift=s.t.lift
 end
 local function heading(t)
  return math.rad(t.yaw)+math.atan(t.pan*.02*18/t.mm)
 end
 local function advance(s,forward,right,up)
  local l=s.cruise
  local p=l.pos
  local y,b=heading(s.t),math.rad(s.t.pitch)
  local x=forward*math.cos(b)
  local dx=x*math.cos(y)-right*math.sin(y)
  local dy=x*math.sin(y)+right*math.cos(y)
  local dz=forward*math.sin(b)+up
  -- Cruise67: move the free camera only; keep optical tracing in C.view.
  p.X=p.X+dx;p.Y=p.Y+dy;p.Z=p.Z+dz
 end
 function C.move(s,h,v,z,dt,slow)
  -- E/Q adds world height, independent of look pitch. Cap the actual resultant.
  local projected=v*math.sin(math.rad(s.t.pitch))
  local length=math.sqrt(math.max(0,h*h+v*v+z*z+2*projected*z))
  local speed=(slow and 48 or 260)*dt/math.max(1,length)
  advance(s,v*speed,h*speed,z*speed)
 end
 function C.focus(s,pt)
  local t,l=s.t,s.cruise
  local o=a.pawn:K2_GetActorLocation()
  local x,y,z=pt.x+o.X-l.pos.X,pt.y+o.Y-l.pos.Y,pt.z+o.Z-l.pos.Z
  t.yaw=math.deg(math.atan(y,x));t.pitch=math.deg(math.atan(z,math.sqrt(x*x+y*y)))
  t.pan=0;t.focus=1;l.point=pt
 end
 function C.view(s,trace)
  local l,t=s.cruise,s.t
  advance(s,l.dist-t.dist,0,t.lift-l.lift)
  l.dist=t.dist;l.lift=t.lift
  local pos=l.pos
  local y,b=heading(t),math.rad(t.pitch)
  local dx,dy,dz=math.cos(b)*math.cos(y),math.cos(b)*math.sin(y),math.sin(b)
  local d
  if t.focus==3 then d=t.manual
  elseif t.focus==2 then d=trace(pos,{X=pos.X+20000*dx,Y=pos.Y+20000*dy,Z=pos.Z+20000*dz},0) or 20000
  else
   local o=a.pawn:K2_GetActorLocation()
   local q=l.point or {x=t.aimX or 0,y=t.aimY or 0,z=l.home.lift}
   d=(o.X+q.x-pos.X)*dx+(o.Y+q.y-pos.Y)*dy+(o.Z+q.z-pos.Z)*dz
   if d<20 then d=t.manual end
  end
  return {loc=M.copy(pos),rot={Pitch=t.pitch,Yaw=math.deg(y),Roll=t.roll},
   fov=2*math.deg(math.atan(18/t.mm)),depth=math.min(20000,math.max(20,d))}
 end
 return C
end
