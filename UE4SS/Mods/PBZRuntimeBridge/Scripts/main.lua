-- PBZ Runtime Bridge R1. One UE4SS mod, one GT scheduler, explicit feature list.
-- No package.path changes and no directory scan: archived/test scripts are never loaded.
local root=assert(debug.getinfo(1,'S').source:match('^@(.+[/\\])[^/\\]+$'),'PBZRuntimeBridge root')
local function loadUnit(path,...)
 assert(type(path)=='string' and path:match('^[%w_/]+%.lua$') and path:sub(1,1)~='/','invalid module filename')
 return assert(loadfile(root..path,'t',_ENV))(...)
end
local function boot()
 local manifest=loadUnit('Manifest.lua')
 local any=false
 for _,def in ipairs(manifest.features) do if def.enabled then any=true end end
 if not any then return false end
 local H=require('UEHelpers')
 -- An overlay install may leave old launchers. Do not double-own a visual while users migrate.
 local mods=root:match('^(.-[/\\])[^/\\]+[/\\][Ss]cripts[/\\]$')
 if mods and io and io.open then
  for _,def in ipairs(manifest.features) do
   if def.legacy and def.legacy:match('^%w+$') then
    local f=io.open(mods..def.legacy..'/enabled.txt','rb')
    if f then
     f:close();def.enabled=false
     print('[PBZRuntimeBridge] conflict '..def.id..': remove old '..def.legacy..' before restart\n')
    end
   end
  end
 end
 return loadUnit('Core/Runtime.lua',H,loadUnit,manifest)
end
local ok,result=xpcall(boot,debug.traceback)
if not ok then print('[PBZRuntimeBridge] startup stopped: '..tostring(result)..'\n') end
