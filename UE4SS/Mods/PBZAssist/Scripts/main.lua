-- WorldLife19: generated local copy, no dependency on another mod's VM or load order.
local Life=(function(tag)
 local L={epoch=0}
 local drops={}
 local function detach(phase)
  L.epoch=L.epoch+1
  L.untilAt=os.time()+60
  for i,fn in ipairs(drops) do
   local ok,err=pcall(fn,phase)
   if not ok then print('[WorldLife19] '..tag..' reset '..i..' FAILED '..tostring(err)..'\n') end
  end
 end
 function L.onDrop(fn) drops[#drops+1]=fn end
 function L.blocked()
  if not L.untilAt then return false end
  if os.time()<L.untilAt then return true end
  L.untilAt=nil
  print('[WorldLife19] '..tag..' post timeout; reacquire\n')
  return false
 end
 local function install(register,fn)
  if type(register)~='function' then return false end
  local ok,result=pcall(register,fn)
  return ok and result~=false
 end
 local post=install(RegisterLoadMapPostHook,function()
  if not L.untilAt then detach('post') end
  L.untilAt=nil
  if tag=='PBZAssist' then print('[WorldLife19] post epoch='..L.epoch..'\n') end
 end)
 local pre=post and install(RegisterLoadMapPreHook,function()
  detach('pre')
 end)
 if not pre or tag=='PBZAssist' then
  print('[WorldLife19] '..tag..' pre='..tostring(pre)..' post='..tostring(post)..'\n')
 end
 return L
end)('PBZAssist')
-- End WorldLife19
local H=require('UEHelpers')
local root=assert(debug.getinfo(1,'S').source:match('^@(.+[/\\])[^/\\]+$'))
local update,panelSource=assert(loadfile(root..'HealthFloor.lua'))()(H,Life)
local stealth=assert(loadfile(root..'Stealth.lua'))()(H,Life)
local pollWeather=assert(loadfile(root..'Utility/Weather.lua'))()(H,panelSource,Life)
local step=0
local delay,errCount=0,0
Life.onDrop(function() step,delay=0,0 end)
local function tick()
    if Life.blocked() then return end
    -- Share only a fresh discovery list inside this tick. Never cache across frames.
    local candidates
    if step==0 then candidates=stealth();pollWeather() end
    step=(step+1)%5
    if delay>0 then delay=delay-1;return end
    local ok,result=pcall(update,candidates)
    if not ok then
        errCount=errCount+1
        if errCount<=4 then print('[PBZAssist] error '..tostring(result)..'\n') end
        delay=39
    else delay=result or 0 end
end
if type(LoopInGameThreadWithDelay)=='function' then
    LoopInGameThreadWithDelay(50,tick)
    print('[PBZAssist] R3 ready / 50ms\n')
else
    print('[PBZAssist] game-thread timer unavailable; disabled\n')
end


-- Independent utility session: missing UI / older logic packages stay inactive.
local utilityOK,utilityError=pcall(function()
    assert(loadfile(root..'Utility/Bridge.lua'))()(H,root..'Utility/',Life)
end)
if not utilityOK then print('[PBZUtility] unavailable: '..tostring(utilityError)..'\n') end


-- This loop is separate: the UI must remain usable when health floor is off.
if type(LoopInGameThreadWithDelay)=='function' then
 local started,why=pcall(function()
    assert(loadfile(root..'MediaPanel.lua'))().install(H,root,panelSource,Life)
 end)
 if not started then print('[PanelAudio] init: '..tostring(why)..'\n') end
end

-- Optional whole-package update API. No UE or UI dependencies.
do
    local ok,api=pcall(function() return assert(loadfile(root..'UpdateBridge.lua'))() end)
    if ok and type(api)=='table' then _G.PBZUpdate=api end
end
