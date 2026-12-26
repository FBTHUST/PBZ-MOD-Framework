-- Register once per VM. Only functions (never game objects) live in this table.
local state=...
local hooks={}
local function subscribe(ctx,path,callback)
 local listeners=hooks[path]
 if not listeners then
  listeners={}
  local ok,h=pcall(RegisterHook,path,function()end,function(...)
   if state.blocked or not state.live then return end
   for _,slot in ipairs(listeners) do
    local owner=slot.ctx
    if owner.liveEpoch==state.epoch and not owner.tripped then
     local good,err=pcall(slot.fn,...)
     if not good then owner:once('hook '..path,err) end
    end
   end
  end)
  if not ok or h==false then return false,h end
  hooks[path]=listeners
 end
 for _,slot in ipairs(listeners) do
  if slot.ctx==ctx then return false,'duplicate subscription' end
 end
 listeners[#listeners+1]={ctx=ctx,fn=callback}
 return true
end
local function wakeOnBirth(ctx,path)
 if type(NotifyOnNewObject)~='function' then return false end
 -- The callback may run outside the next GT dispatch. It must never keep/dereference a UObject.
 local ok,val=pcall(NotifyOnNewObject,path,function()
  if not state.blocked and not ctx.tripped then ctx.wake=true end
 end)
 return ok and val~=false
end
return {subscribe=subscribe,wakeOnBirth=wakeOnBirth}
