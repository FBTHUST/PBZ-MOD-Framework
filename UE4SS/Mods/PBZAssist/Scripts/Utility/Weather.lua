-- Read the local host weather only. Never overwrite another extension's component.
return function(H,panel,Life)
 local identity={Translation={X=0,Y=0,Z=0},Rotation={X=0,Y=0,Z=0,W=1},Scale3D={X=1,Y=1,Z=1}}
 local proxy
 if Life then Life.onDrop(function() proxy=nil end) end
 local function ok(x)return x and x:IsValid() end
 local function same(a,b)return ok(a) and ok(b) and a:GetAddress()==b:GetAddress() end
 local function clear()
  if ok(proxy) then proxy.Initialized=false end
 end
 local function tick()
  local ctl,p=panel()
  if not ok(ctl) or not ok(p) or ctl:GetPropertyValue('MasterEnabled')~=true
   or not p:IsLocallyControlled() or not p:IsPlayerControlled() or not p:HasAuthority() then return clear() end
  local sys=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
  if not ok(sys) or not sys:IsStandalone(p) then return clear() end
  local srcClass=StaticFindObject('/AkashaEffects/UltraDynamicSkyExtends/CharacterWeatherComponent.CharacterWeatherComponent_C')
  local outClass=StaticFindObject('/Game/Mods/PBZCharacterTemplate/Core/BP/Render/BP_PBZWeatherSource.BP_PBZWeatherSource_C')
  if not ok(srcClass) or not ok(outClass) then return clear() end
  local src=p:GetComponentByClass(srcClass)
  if not ok(src) or not same(src:GetOwner(),p) or src.Initialized~=true then return clear() end
  local row={src.Raining,src.Wet,src.Snow}
  for i=1,3 do local x=row[i];if type(x)~='number' or x~=x or math.abs(x)==math.huge then return clear() end end
  if ok(proxy) and not same(proxy:GetOwner(),p) then clear();proxy=nil end
  if not ok(proxy) then
   if ok(p:GetComponentByClass(outClass)) then return end
   proxy=p:AddComponentByClass(outClass,true,identity,false)
  end
  if not ok(proxy) or not same(proxy:GetOwner(),p) then return clear() end
  proxy.Initialized=false
  proxy.Raining,proxy.Wet,proxy.Snow=row[1],row[2],row[3]
  proxy.Initialized=true
 end
 return function() if not pcall(tick) then pcall(clear) end end
end
