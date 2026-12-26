-- Select one writer per operation. No call against an unknown/older package.
-- A rejected call may have partially changed a child: its owner must unwind it, never write twice.
local ctx,def,protocol=...
local disabled,verified,mode={},{},nil
local function execute(obj,fn,...)obj[fn](obj,...)end
function ctx:clearProtocol()
 disabled,verified,mode={},{},nil
end
function ctx:component()
 local f=self.frame
 if not f or not def.member then return end
 local ok,v=pcall(f.component,f,def,protocol)
 if not ok then self:once('resolve',v);return end
 return v
end
function ctx:invoke(name,...)
 if not def.member then return false end
 local c=not disabled[name] and self:component()
 if not c then
  if not disabled[name] and mode~='lua' then
   mode='lua';self:log('route=Lua compatibility; no ready R'..protocol..' local component')
  end
  return false
 end
 local first=not verified[name]
 local before=first and c:GetPropertyValue('ApplySerial')
 local ok,e=pcall(execute,c,name,...)
 if ok and first then
  local after=c:GetPropertyValue('ApplySerial')
  if type(before)~='number' or after~=before+1 then ok=false;e='missing UE commit' end
 end
 if not ok then
  disabled[name]=true
  self:once('rejected '..name,tostring(e)..'; unwind; future calls use compatibility path')
  error('UE rejected '..name..': '..tostring(e))
 end
 if first or mode~='ue' then
  self:log('route=UE '..name..' committed');verified[name]=true;mode='ue'
 end
 return true
end
