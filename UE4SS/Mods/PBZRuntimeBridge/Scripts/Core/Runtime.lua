-- R1. Module callbacks and all object access run on the game thread, not in an async loop.
local H,loadUnit,manifest=...
local Frame=loadUnit('Services/WorldFrame.lua',H)
local Visual=loadUnit('Services/VisualLease.lua')
local state={epoch=1,blocked=true,live=false,serial=0}
local hooks=loadUnit('Core/Hooks.lua',state)
local rows,seen={},{}
local bridgeCount=0
local function log(msg)print('[PBZRuntimeBridge] '..msg..'\n')end
local function reset(module,how)
 local ctx=module.ctx
 ctx.frame=nil;ctx.liveEpoch=nil;ctx.wake=false
 local fn=module.api[how]
 if fn then
  local ok,e=pcall(fn)
  if not ok then ctx:log('reset '..how..' failed '..tostring(e))end
 end
 if how=='drop' then
  ctx.tripped=false;ctx.notes={};ctx:clearProtocol()
  module.errors=0;module.delay=0
 end
end
local function transition(release)
 state.live=false;state.epoch=state.epoch+1
 -- Unfit clone hands before retiring projectiles. Never restore post-load objects.
 if release then for i=#rows,1,-1 do reset(rows[i],'release') end end
 for _,m in ipairs(rows)do reset(m,'drop')end
 Frame.drop()
 state.wid=nil;state.pid=nil;state.serial=0
 state.lastReady=nil;state.nextHandshake=nil;state.tries=0
end
local function pre()
 if state.blocked then return end
 state.blocked=true
 transition(true)
end
local function post()
 if not state.blocked then transition(false) end
 state.blocked=false
 log('world ready epoch='..state.epoch)
end
local function install(def)
 assert(type(def.id)=='string' and def.id:match('^[%w_]+$') and not seen[def.id],'duplicate/invalid ID')
 assert((def.member==nil and def.blueprint==nil) or (type(def.member)=='string' and type(def.blueprint)=='string'),
  'expected both member and blueprint, or neither for a Lua-only module')
 assert(type(def.every)=='number' and def.every>=1 and def.every%1==0,'bad period')
 seen[def.id]=true
 local ctx={id=def.id,load=loadUnit,visual=Visual,notes={},onBirth=hooks.wakeOnBirth,hook=hooks.subscribe}
 function ctx:log(msg)log('['..self.id..'] '..tostring(msg)) end
 function ctx:once(key,msg)
  if self.notes[key] then return end
  self.notes[key]=true;self:log(key..' '..tostring(msg))
 end
 loadUnit('Services/Blueprint.lua',ctx,def,manifest.protocol)
 local module=loadUnit(def.entry,ctx)
 for _,k in ipairs({'run','release','drop'})do assert(type(module[k])=='function','missing '..k)end
 rows[#rows+1]={ctx=ctx,api=module,def=def,every=def.every,delay=0,errors=0}
 if def.member then bridgeCount=bridgeCount+1 end
 ctx:log('enabled '..tostring(module.version)..' '..(manifest.intervalMs*def.every)..'ms')
end
local function protected(m)
 local ctx=m.ctx
 if ctx.tripped then
  if m.api.drain then m.api.drain() end
  return
 end
 if not ctx.wake and m.delay>0 then
  if m.api.drain then m.api.drain()end
  return
 end
 ctx.liveEpoch=state.epoch
 m.delay=m.api.run() or 0
 m.errors=0
end
local function dispatch(m,frame)
 local ctx=m.ctx
 ctx.frame=frame
 local ok,err=xpcall(protected,debug.traceback,m)
 ctx.frame=nil
 if not ok then
  if m.errors>=4 then return end
  m.errors=m.errors+1
  ctx:once('fault '..m.errors,err)
  reset(m,'release')
  m.delay=math.ceil(500/(manifest.intervalMs*m.every))
  if m.errors>=4 then ctx.tripped=true;ctx:once('disabled','until next world') end
 end
end
-- Announce availability separately from an actual UE commit. Bounded retries only at world entry.
local function handshake(f)
 if bridgeCount==0 or state.lastReady or (state.tries or 0)>=5 then return end
 local now=os.time()
 if state.nextHandshake and now<state.nextHandshake then return end
 state.nextHandshake=now+2;state.tries=(state.tries or 0)+1
 local found=0
 for _,m in ipairs(rows)do
  if m.def.member then
   local ok,v=pcall(f.component,f,m.def,manifest.protocol)
   if ok and v then found=found+1 end
  end
 end
 if found==bridgeCount then
  state.lastReady=true
  log('UE components='..found..'/'..bridgeCount..' epoch='..state.epoch..' (ready, not yet applied)')
 elseif state.tries==5 then
  log('UE components='..found..'/'..bridgeCount..' waiting for local ModActor / Root package; compatibility available')
 end
end
local function pulse()
 local seq=state.serial;state.serial=seq+1
 local due=false
 for _,m in ipairs(rows)do
  m.due=false
  if seq%m.every==0 then
   local draining=m.api.needsDrain and m.api.needsDrain()
   if draining or (not m.ctx.tripped and (m.ctx.wake or m.delay==0))then
    m.due=true;due=true
   elseif m.delay>0 then m.delay=m.delay-1 end
  end
 end
 if not due then return end
 local f=Frame.capture()
 if not f then state.live=false;return end
 local changed=state.wid and (state.wid~=f.wid or state.pid~=f.pid)
 if changed then transition(state.wid==f.wid);state.serial=1 end
 state.wid=f.wid;state.pid=f.pid;state.live=true
 local token=state.epoch
 handshake(f)
 for _,m in ipairs(rows) do
  if state.blocked or state.epoch~=token then break end
  if changed or m.due then dispatch(m,f) end
 end
end
local busy,contextFault=false,false
local function tick()
 if state.blocked or busy then return false end
 busy=true
 local ok,e=xpcall(pulse,debug.traceback)
 if not ok then
  state.live=false
  if not contextFault then log('context unavailable '..tostring(e)) end
 end
 contextFault=not ok;busy=false
 return false
end
assert(type(LoopInGameThreadWithDelay)=='function' and type(RegisterLoadMapPreHook)=='function'
 and type(RegisterLoadMapPostHook)=='function','requires UE4SS GT timer and map hooks')
for _,def in ipairs(manifest.features) do
 if def.enabled then
  local ok,err=pcall(install,def)
  if not ok then log('module unavailable '..tostring(def.id)..' '..tostring(err))end
 end
end
assert(#rows>0,'no active features')
assert(RegisterLoadMapPostHook(post)~=false and RegisterLoadMapPreHook(pre)~=false,'map hooks unavailable')
state.blocked=false
assert(LoopInGameThreadWithDelay(manifest.intervalMs,tick)~=false,'GT timer unavailable')
log('R'..manifest.protocol..' ready modules='..#rows..' GT='..manifest.intervalMs..'ms no hotkeys')
return true
