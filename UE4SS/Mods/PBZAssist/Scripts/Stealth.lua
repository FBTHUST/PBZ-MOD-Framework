-- Standalone local player only. Leave damage, team, scripted combat and mesh visibility alone.
return function(H,Life)
 local class='/Game/Mods/PBZCharacterTemplate/Core/BP/UI/BP_ModUIController.BP_ModUIController_C'
 local prefix='/Game/RenewalContent/Prototypes/Character/BP_RenewalPlayer.BP_RenewalPlayer_C:'
 local names={'GetAwarenessAccumulateSpeed','GetAwarenessAccumulateSpeedBias','GetNoiseStrengthMultiplier'}
 local installed,hits={},{}
 local pawn,ui,status,retry,scan=nil,nil,nil,0,0
 Life.onDrop(function() pawn,ui,status,retry,scan,hits=nil,nil,nil,0,0,{} end)
 local function valid(x) return x and x:IsValid() end
 local function same(a,b) return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end
 local function note(s)
  if s~=status then print('[PBZAssist] stealth '..s..'\n');status=s end
 end
 local function matches(c,p)
  if not valid(c) or c:GetClass():GetFullName():match('^%S+ (.+)$')~=class then return false end
  local pc=c:GetPropertyValue('Player')
  return valid(pc) and same(pc:K2_GetPawn(),p) and valid(c:GetPropertyValue('Host'))
 end
 local function enabled(c)
  return c:GetPropertyValue('MasterEnabled')==true and c:GetPropertyValue('StealthEnabled')==true
 end
 local function allow(ctx)
  local p=ctx:get()
  return valid(p) and p:GetAddress()==pawn and matches(ui,p) and enabled(ui)
 end
 local function callback(name)
  return function(ctx)
   if not pawn or Life.blocked() then return end
   local ok,localOnly=pcall(allow,ctx)
   if ok and localOnly then
    if not hits[name] then print('[PBZAssist] stealth hit '..name..' -> 0\n');hits[name]=true end
    return 0.0
   end
  end
 end
 local function refresh()
  local view=H.GetGameViewportClient()
  local p=valid(view) and H.GetGameplayStatics():GetPlayerPawn(view,0)
  local sys=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
  if not valid(p) or not p:IsLocallyControlled() or not p:IsPlayerControlled() or not p:HasAuthority()
   or not valid(sys) or not sys:IsStandalone(p) then ui=nil;note('inactive');return end
  local candidates
  if scan<=0 or not matches(ui,p) then
   scan=8;ui=nil
   candidates=FindAllOf('BP_ModUIController_C') or {}
   for _,c in ipairs(candidates) do
    if matches(c,p) then
     if ui then ui=nil;note('ambiguous UI');return nil,candidates end
     ui=c
    end
   end
  end
  scan=scan-1
  if not ui or not enabled(ui) then if next(hits) then hits={} end;retry=0;note('off');return nil,candidates end
  if retry<=0 then
   retry=8
   for _,name in ipairs(names) do
    if not installed[name] and valid(StaticFindObject(prefix..name)) then
     local ok,a,b=pcall(RegisterHook,prefix..name,callback(name))
     if ok and type(a)=='number' and type(b)=='number' and (a>=0 or b>=0) then installed[name]={a,b} end
    end
   end
  end
  retry=retry-1
  local count=0
  for _ in pairs(installed) do count=count+1 end
  note('requested hooks='..count..'/3')
  if count>0 then return p:GetAddress() end
 end
 return function()
  local ok,v,candidates=pcall(refresh)
  if ok then pawn=v;return candidates else pawn=nil;ui=nil;note('unavailable: '..tostring(v)) end
 end
end
