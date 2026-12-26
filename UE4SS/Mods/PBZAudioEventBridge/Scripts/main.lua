
-- PBZ voice execution: UE DataTable overrides and a guarded external player.
-- Startup only: the native loader is deployed beside this file, not in the PAK.
local function startBoundVoicePlayer()
    if type(package.loadlib)~='function' or not debug or not debug.getinfo then return end
    local source=debug.getinfo(1,'S').source
    local dir=source and source:match('^@(.+[/\\\\])[^/\\\\]+$')
    if not dir then return end
    local path=dir..'PBZVoiceBootstrap.dll'
    local fn=package.loadlib(path,'luaopen_pbz_voice_bootstrap')
    if fn then
        local ok=pcall(fn)
        if ok then print('[PBZAudioEventBridge] voice-player-bootstrap-dispatched\n') end
    end
end
local Bridge,reason=(function()
    local file=debug.getinfo(1,'S').source
    local root=assert(file:match('^@(.+[/\\\\])[^/\\\\]+$'),'PBZ voice script directory')
    local loadRegistry=assert(loadfile(root..'Core/VoiceRegistry.lua','t',_ENV))
    local api,why=loadRegistry()(root)
    if not api then return nil,why end
    api.fx=assert(loadfile(root..'IdleFX/index.lua','t',{}))()
    api.idle=assert(loadfile(root..'IdleVoices/index.lua','t',{}))()
    return api
end)()
if not Bridge then
    print('[PBZAudioEventBridge] inactive: '..tostring(reason)..'\n')
    return
end
local function idleNotifyPath()
    local p=Bridge.adapter and Bridge.adapter.idleNotify
    if type(p)=='string' and p:match('^/Game/[%w_/]+%.[%w_]+:Received_Notify$') then return p end
end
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
end)('PBZAudioEventBridge')
-- End WorldLife19
startBoundVoicePlayer()
print('[PBZAudioEventBridge] registered voice profiles ready\n')
local H=require('UEHelpers')
local PLAY_TIMELINE='/Script/LegoAbility.LegoAbility:PlayTimeline'
local LIGHT_ACTIVATE='/PBZCombatAsset/Prototypes/Abilities/Base/BP_LightAttack_Base.BP_LightAttack_Base_C:K2_ActivateAbility'
local ASC_LIBRARY='/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'
local TIMELINE_CLASS='/Script/LegoAbility.LGATimeline'
local hooked, announced, seen={},{},{}
local count=0
-- Trace before filtering; repeated common SFX cannot use the per-reason budget
-- reserved for relevant Hun VO and ownership failures.
local counters, samples={},{}
local function trace(stage, reason, detail)
    local key=stage..':'..reason
    local n=(counters[key] or 0)+1
    counters[key]=n
    local collect
    if reason=='enter' or reason=='non-target-event' then
        collect=(n==1 or n==2 or n==4 or n==8 or n==16 or n==64 or n==256 or n==1024)
    else
        collect=(samples[key] or 0)<4
    end
    if collect then
        samples[key]=(samples[key] or 0)+1
        local version=stage:sub(1,3)=='P6_' and 'TRACE_P6' or
            (stage:sub(1,3)=='P5_' and 'TRACE_P5' or
            (stage:sub(1,3)=='P4_' and 'TRACE_P4' or
            ((stage=='OnActor' or stage=='DirectAkComponent') and 'TRACE_P3' or 'TRACE_P2')))
        print('[PBZAudioEventBridge] '..version..' '..stage..' reason='..reason..' n='..n..
            (detail and ' '..detail or '')..'\n')
    end
end
local function valid(o) return o~=nil and o:IsValid() end
local function same(a,b)
    return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()
end
local function objpath(o)
    if not valid(o) then return nil end
    return o:GetFullName():match('^%S+ (.+)$')
end
local function tagname(tag)
    return tag and tag.TagName:ToString() or nil
end
local function pawn()
    local viewport=H.GetGameViewportClient()
    return valid(viewport) and H.GetGameplayStatics():GetPlayerPawn(viewport,0) or nil
end
local function emit(kind, key, msg)
    if count>=240 or seen[kind..':'..key] then return end
    seen[kind..':'..key]=true; count=count+1
    print('[PBZAudioEventBridge] '..kind..' '..msg..'\n')
end
local R1
local function protect(f,metric)
    return function(...)
        if Life.blocked() then return end
        local before
        if metric then
            if metric=='watch' then R1.n=R1.n+1;R1.scanned=false end
            before=R1.begin()
        end
        local ok,e=pcall(f,...)
        if metric then
            R1.finish(metric,before)
            if metric=='watch' then
                local started=R1.begin()
                local good,why=pcall(R1.dispatch)
                R1.finish('dispatch',started)
                if not good then emit('R1_DISPATCH_ERROR',tostring(why),tostring(why)) end
                R1.report()
            end
        end
        if not ok then emit('ERROR',tostring(e),tostring(e)) end
        -- A return may override a UFunction return value; deliberately never return it.
    end
end
local function audioPath(voice)
    local p=objpath(voice)
    if not p then return nil end
    return p:lower()
end
-- No casts, inferred offsets, or reads of non-object arguments.
local function safeObject(param)
    if not param then return nil,'missing-param' end
    local ok,obj=pcall(function() return param:get() end)
    if not ok then return nil,'get-failed' end
    if obj==nil then return nil,'nil-value' end
    local okValid,isValid=pcall(valid,obj)
    if not okValid then return nil,'not-readable-object' end
    if not isValid then return nil,'invalid-object' end
    return obj,'valid'
end
-- Candidate only. This selects live voice actions from an owned timeline, not a replacement bank.
local VOICE_MANAGER='/Game/Mods/PBZCharacterTemplate/Core/BP/Audio/BP_PBZ_AudioManager.BP_PBZ_AudioManager_C'
local VOICE_ACTION='/SGameCombatSystem/Weapon/Action/GAA_PlaySound_Opt.GAA_PlaySound_Opt_C'
local VOICE_BRANCH='/game/wwise/events/vo/int/hun/battle/'
local C1_END='/PBZCombatAsset/Prototypes/Abilities/Base/BP_CombatArt_Base.BP_CombatArt_Base_C:K2_OnEndAbility'
local MANAGER_RESTORE=VOICE_MANAGER..':RestoreOriginalVoice'
local lease=nil
local voiceWritesDisabled=false
local restoreDebt=nil
local function restoreFailed(where)
    voiceWritesDisabled=true
    emit('P7_RESTORE_FAILURE',where,'voice action restoration failed; further writes disabled')
end

local function findVoiceManager(pl)
    local found=FindAllOf('BP_PBZ_AudioManager_C')
    if not found or #found==0 then return nil,'manager-not-found' end
    if #found>16 then return nil,'manager-limit' end
    local chosen
    for _,obj in ipairs(found) do
        if valid(obj) and objpath(obj:GetClass())==VOICE_MANAGER and
           same(obj:GetWorld(),pl:GetWorld()) and obj:GetPropertyValue('VoiceEnabled')==true and
           same(obj:GetPropertyValue('VoiceSource'),pl) then
            if chosen then return nil,'manager-ambiguous' end
            chosen=obj
        end
    end
    return chosen,chosen and 'manager-ready' or 'manager-not-enabled-or-bound'
end

local function selectLiveVoiceActions(timeline,requiredVoice,wide)
    local edits,ids={},{}
    local knownEvents={}
    local voiceBase=wide and StaticFindObject(VOICE_ACTION) or nil
    local otherVoice=false
    if requiredVoice then for _,path in pairs(requiredVoice) do knownEvents[path]=true end end
    local actions=timeline:GetPropertyValue('Actions')
    if not actions or #actions<1 or #actions>256 then return nil,'timeline-actions-empty-or-limit' end
    for i=1,#actions do
        local row=actions[i]
        local action=row and row.Action
        if valid(action) and (objpath(action:GetClass())==VOICE_ACTION or
            (wide and valid(voiceBase) and action:IsA(voiceBase))) then
            local event=action:GetPropertyValue('AkEvent')
            local vp=audioPath(event)
            if wide and vp and vp:find('/vo/',1,true) and vp:sub(1,#VOICE_BRANCH)~=VOICE_BRANCH then otherVoice=true end
            if vp and vp:sub(1,#VOICE_BRANCH)==VOICE_BRANCH and (not requiredVoice or
                (requiredVoice[string.lower((objpath(action) or ''):match('[^.:]+$') or '')]==vp or knownEvents[vp])) then
                -- Reject the entire edit if a target action is shared or belongs to another timeline.
                if not same(action:GetOuter(),timeline) then return nil,'voice-action-not-owned' end
                local id=action:GetAddress()
                if not ids[id] then
                    if #edits>=16 then return nil,'voice-action-limit' end
                    ids[id]=true
                    edits[#edits+1]={action=action,original=event,
                        actionPath=objpath(action),actionId=id,eventPath=objpath(event),eventId=event:GetAddress()}
                end
            end
        end
    end
    return #edits>0 and edits or nil, #edits>0 and 'voice-actions-ready' or (otherVoice and 'other-voice' or 'no-matching-voice-action')
end

local function restoreEdits(edits)
    local ok=true
    for i=#edits,1,-1 do
        local item=edits[i]
        local worked,result=pcall(function()
            if not valid(item.action) then return true end
            -- Do not overwrite a concurrent nonempty edit.
            local current=item.action:GetPropertyValue('AkEvent')
            if valid(current) then
                if not same(current,item.original) then trace('PackReplace','restore-external-value-preserved') end
                return true -- Nonempty values are not ours to overwrite.
            end
            if not valid(item.original) then return true end
            item.action:SetPropertyValue('AkEvent',item.original)
            return same(item.action:GetPropertyValue('AkEvent'),item.original)
        end)
        if not worked or not result then ok=false end
    end
    return ok
end

local function clearEdits(edits)
    local changed={}
    for _,item in ipairs(edits) do
        local ok,result=pcall(function()
            if not same(item.action:GetPropertyValue('AkEvent'),item.original) then return false end
            -- Track the edit before calling the setter so a partial setter failure can be undone.
            changed[#changed+1]=item
            item.action:SetPropertyValue('AkEvent',nil)
            return not valid(item.action:GetPropertyValue('AkEvent'))
        end)
        if not ok or not result then
            if not restoreEdits(changed) then restoreDebt=changed;restoreFailed('clear') end
            return false
        end
    end
    return true
end

local function releaseVoiceLease(where)
    if not lease then return true end
    if restoreEdits(lease.edits) then lease=nil;voiceWritesDisabled=restoreDebt~=nil;return true end
    lease.retry=true
    restoreFailed(where)
    return false
end
local function finishVoiceLease(ctx)
    if not lease then return end
    local ability=safeObject(ctx)
    if not same(ability,lease.ability) then return end
    releaseVoiceLease('end')
end
local function onRestoreVoiceManager(ctx)
    if not lease or not same(safeObject(ctx),lease.manager) then return end
    if releaseVoiceLease('manager') then
        emit('VOICE_NATIVE_RESTORED','manager','returned original action references on restore/switch')
    end
end

local function haveRestoreHook()
    if hooked[MANAGER_RESTORE] then return true end
    if not valid(StaticFindObject(MANAGER_RESTORE)) then return false end
    local ok,pre,post=pcall(RegisterHook,MANAGER_RESTORE,protect(onRestoreVoiceManager))
    if not ok then return false end
    hooked[MANAGER_RESTORE]={pre,post}
    emit('HOOK_READY',MANAGER_RESTORE,MANAGER_RESTORE..' late binding')
    return true
end

local Frequency={Low='Low', Medium='Medium', High='High', Auto='Auto'}
local VoiceSettings={
    Frequency=Frequency.Auto, -- Low / Medium / High / Auto
    Probability={Attack=1.0,Hurt=1.0,HeavyDamage=1.0}, -- multiplier on preset probabilities
    DebugAlwaysAttack=false, -- overrides random probability only, not cooldown or ownership
    Volume=1.0,
}
local Preset={
    Low={Attack={.15,2.4},Hurt={.25,3.0},HeavyDamage={.70,2.8}},
    Medium={Attack={.30,1.6},Hurt={.45,2.2},HeavyDamage={.85,2.0}},
    High={Attack={.55,1.1},Hurt={.65,1.5},HeavyDamage={1.0,1.5}},
}
local okRoutes,packActiveRoutes=pcall(require,'weapon_voice_routes_default')
if not okRoutes or type(packActiveRoutes)~='table' then packActiveRoutes={};emit('VOICE_ROUTES_MISSING','fallback','Default rules missing; UE table only') end
local routeTablePath='/Game/Mods/PBZCharacterTemplate/Core/Data/Voice/DT_PBZ_WeaponVoiceRoutes.DT_PBZ_WeaponVoiceRoutes'
local routeTableClass='/Script/Engine.Default__DataTableFunctionLibrary'
local routeTableColumns={
    'AbilityClassPath_2_DE94692740833451AE6501B1BACDEC70','Event_4_9796119A450C127B21E513813D326A04','Phase_6_7F698FC04107D1FC3358E0B15F06E1D3','OriginalVoicePath_8_7719AA08499394D5B5C520BE923F4C06',
}
local tableRoutes, tableAuthoritative, nextTableRead=nil,false,0
local additionalUltimatePhases={NormalEnd=true,ExecutionTimeline=true,GrabSuccess=true,GrabSuccess_NonMeat=true}
-- VoiceRouteR4: only one synchronous package request per VM. The game may
-- still bring in the table later; never retain the UObject or its library.
local routeLoadTried=false
local function loadRouteRows(epoch)
    local tableAsset=StaticFindObject(routeTablePath)
    if not valid(tableAsset) and not routeLoadTried and type(LoadAsset)=='function' then
        routeLoadTried=true
        trace('PackVoiceTable','initial-load','VoiceRouteR4')
        tableAsset=LoadAsset(routeTablePath)
        if epoch~=Life.epoch then return nil,false,'map-changed' end
        if not valid(tableAsset) then tableAsset=StaticFindObject(routeTablePath) end
    end
    if not valid(tableAsset) then return nil,false,'table-object-missing' end
    local api=StaticFindObject(routeTableClass)
    if not valid(api) then return nil,false,'table-library-missing' end
    if objpath(tableAsset)~=routeTablePath or objpath(tableAsset:GetClass())~='/Script/Engine.DataTable' then
        return nil,false,'table-identity-mismatch '..tostring(objpath(tableAsset))
    end
    local cols={}
    for i,name in ipairs(routeTableColumns) do
        cols[i]=api:GetDataTableColumnAsString(tableAsset,FName(name))
        if cols[i]==nil then return nil,false,'column-nil '..name end
    end
    local n=#cols[1]
    if n==0 or n>1024 or #cols[2]~=n or #cols[3]~=n or #cols[4]~=n then
        return nil,false,('column-lengths %d,%d,%d,%d'):format(n,#cols[2],#cols[3],#cols[4])
    end
    local function value(v)
        if type(v)=='string' then return v end
        if v~=nil then return v:ToString() end
    end
    local out,authoritative={},false
    for i=1,n do
        local class,kind,phase,native=value(cols[1][i]),value(cols[2][i]),value(cols[3][i]),value(cols[4][i])
        if class=='__PBZ_VOICE_TABLE_V2__' and kind=='Policy' and phase=='Authoritative' and native=='' then
            if authoritative then return nil,false,'duplicate-policy' end
            authoritative=true
        else
        class=type(class)=='string' and class:lower() or ''
        native=type(native)=='string' and native:lower() or ''
        if #class>240 or #native>240 or not class:match('^/pbzcombatasset/actordata/players/hun/abilities/[%w_/%-]+%.[%w_]+_c$') or
           not native:match('^/game/wwise/events/vo/int/hun/battle/[%w_/]+%.[%w_]+$') or
           (kind~='Attack' and kind~='Ultimate') or (phase~='Main' and phase~='Exit' and
               not (kind=='Ultimate' and additionalUltimatePhases[phase])) then return nil,false,'invalid-row '..i end
        local entry=out[class] or {kind=kind,Main={},Exit={}}
        if entry.kind~=kind then return nil,false,'conflicting-row '..i end
        entry[phase]=entry[phase] or {}
        entry[phase][native]=native
        out[class]=entry
        end
    end
    trace('PackVoiceTable','loaded',tostring(n-(authoritative and 1 or 0))..' rows')
    return out,authoritative
end
local mirrorChecked,mirrorRoutes=false,nil
local function loadCookedMirror()
    if mirrorChecked then return mirrorRoutes end
    mirrorChecked=true
    local ok,m=pcall(require,'weapon_voice_routes_cooked')
    if ok and type(m)=='table' and m.schema==2 and type(m.row_count)=='number' and m.row_count>0 and m.row_count<=1024 and type(m.routes)=='table' then
        mirrorRoutes=m.routes
        trace('PackVoiceTable','cooked-mirror',tostring(m.row_count)..' rules')
    end
    return mirrorRoutes
end
local function refreshRouteTable()
    if not tableRoutes and os.time()>=nextTableRead then
        if Life.blocked() then return false end
        local epoch=Life.epoch
        nextTableRead=os.time()+8
        local started=R1.begin()
        local ok,r,auth,why=pcall(loadRouteRows,epoch)
        R1.finish('route',started)
        if epoch~=Life.epoch then return false end
        if ok then tableRoutes,tableAuthoritative=r,auth==true end
        if not tableRoutes then
            trace('PackVoiceTable','runtime-read-failed',ok and (why or 'unknown') or tostring(r):sub(1,192))
            if not loadCookedMirror() then trace('PackVoiceTable','built-in-fallback','no cooked mirror') end
        end
    end
end
local function resolveTableRoute(class)
    -- A cold action may precede maintenance; preserve its first read.
    if not tableRoutes and refreshRouteTable()==false then return nil,true end
    if tableAuthoritative then return tableRoutes[class],true end
    local fromTable=tableRoutes and tableRoutes[class]
    local mirror=loadCookedMirror()
    return fromTable or (mirror and mirror[class]),mirror~=nil
end
-- VoicePerfR1. Discovery only; never hold a selection, a profile or a voice permission.
R1={n=0,normal=type(LoopInGameThreadWithDelay)=='function'}
do
    local windows={}
    local start=os.time()
    local cpu=os.clock
    function R1.begin() return cpu and cpu() end
    function R1.finish(k,t)
        if not t then return end
        local ms=math.max(0,(cpu()-t)*1000)
        local v=windows[k]
        if not v then v={n=0,sum=0,max=0};windows[k]=v end
        local b=math.min(401,math.ceil(ms*4))
        v[b]=(v[b] or 0)+1;v.n=v.n+1;v.sum=v.sum+ms;v.max=math.max(v.max,ms)
    end
    function R1.report()
        local stamp=os.time()
        if stamp<start then start=stamp end
        if stamp-start<60 then return end
        local line={'[PBZAudioEventBridge] VoicePerfR2 '..(stamp-start)..'s n/avg/p95/p99/max(ms)'}
        line[#line+1]=('notify=%s uiSeen=%s round=%d'):format(tostring(R1.listening),tostring(R1.hasUI),R1.round)
        line[#line+1]=('epoch=%d swMiss=%d swBound=%d'):format(Life.epoch,R1.swMiss or 0,R1.swBound or 0)
        R1.swMiss,R1.swBound=0,0
        -- switch is a subset of hook; dispatch includes scheduled probes, not watch.
        for _,k in ipairs({'ui','hook','idle','watch','maint','fast','switch','hint','dispatch','route'}) do
            local v=windows[k]
            if v then
                local function pct(p)
                    local seen=0
                    for i=0,400 do
                        seen=seen+(v[i] or 0)
                        if seen>=v.n*p then return ('%.2f'):format(i/4) end
                    end
                    return '>100'
                end
                line[#line+1]=('%s=%d/%.3f/%s/%s/%.3f'):format(k,v.n,v.sum/v.n,pct(.95),pct(.99),v.max)
            end
        end
        windows={};start=stamp
        print(table.concat(line,' ')..'\n')
    end
    local function reset()
        -- Release pending work and allow immediate late-table discovery after travel.
        R1.warmRoute=nil;nextTableRead=0
        R1.list=nil;R1.owner=nil;R1.due=0;R1.hasUI=false
        R1.uiDirty=true;R1.wake=false;R1.idleWake=false
        R1.round=0;R1.cursor=0;R1.schedule={};R1.cold=true;R1.defer=false;R1.nextAt=0
    end
    reset()
    Life.onDrop(reset)
    local function subscribe(path,f)
        if type(NotifyOnNewObject)~='function' then return false end
        local ok,r=pcall(NotifyOnNewObject,path,f)
        return ok and r~=false
    end
    -- Notifications may arrive before initialization. Only signal; discover on the game thread.
    R1.subscribe=subscribe
    function R1.changed()
        R1.uiDirty=true;R1.wake=true
    end
    function R1.listen(uiPath)
        R1.listening=subscribe(uiPath,R1.changed)
        R1.managerNotify=subscribe(VOICE_MANAGER,R1.changed)
        local function idle() R1.idleWake=true end
        R1.exitNotify=subscribe('/Game/Mods/PBZCharacterTemplate/Core/BP/Characters/BP_PBZ_CharacterIdleManager.BP_PBZ_CharacterIdleManager_C',idle)
        local path=idleNotifyPath(); R1.voiceNotify=path and subscribe(path:match('^(.-):'),idle) or false
    end
    function R1.controllers(pl,passive)
        if Life.blocked() or not valid(pl) then return end
        local id=pl:GetAddress()
        local list=R1.list
        if R1.normal and not R1.uiDirty and list and R1.owner==id and R1.n<R1.due
           and (R1.listening or (passive and #list==0)) then
            local ok=true
            for _,c in ipairs(list) do
                local good,live=pcall(valid,c)
                if not good or not live then ok=false;break end
            end
            if ok then return list end
        end
        -- Missing notifications: never rely on a cached positive or an event-time miss.
        R1.uiDirty=false;R1.list=nil
        local before=R1.begin()
        local found=FindAllOf('BP_ModUIController_C') or {}
        R1.finish('ui',before)
        if passive then R1.scanned=true end
        local seen=#found>0
        if seen and not R1.hasUI then R1.wake=true;R1.idleWake=true end
        R1.hasUI=seen;R1.owner=id
        if #found<=16 then
            R1.list=found
            R1.due=R1.n+((not seen and R1.round<5) and 2 or 15)
        end
        return found
    end
end


local CombatVoice={}
do
    local BROADCAST='/MagCombatAbilities/Event/BPL_GameplayEventUtils.BPL_GameplayEventUtils_C:Broadcast Gameplay Event'
    local MODIFY='/Script/SGameAttributes.AttributeUtils:ModifyCharacterAttributeValue'
    local STOP=VOICE_MANAGER..':StopVoice'
    local CombatArtBase=C1_END:match('^(.*):')
    local MODIFY_ATTRIBUTE='/Script/CharacterBasics.BasicAttributeSet'
    local BATTLE_TAG='GameplayEvent.Ability.Action.Activate.CombatArt.ShachiReinforced'
    local HEAVY_TAG='GameplayEvent.Ability.Action.Activate.HeavyAttack.ShaqiReinforced'
    local HEAVY_CLASS='/PBZCombatAsset/Prototypes/Abilities/Base/BP_HeavyAttack_Base.BP_HeavyAttack_Base_C'
    local ATTACK_TAG='GameplayEvent.Ability.Action.Activate.LightAttack'
    local ATTACK_LOCK_END='/PBZCombatAsset/Prototypes/Abilities/Base/BP_LightAttack_Base.BP_LightAttack_Base_C:K2_OnEndAbility'
    local TAG_FIELD='EventTag_7_FCF99CB7458DB3EBBD886E93EC31E12C'
    local ManagerStop=STOP
    local gain=.06
    local clock=0
    local current={}
    local pending={}
    local attackLeases={}
    local function restoreAttack(id)
        local x=attackLeases[id]
        if not x then return end
        if restoreEdits(x.edits) then attackLeases[id]=nil
        else x.retry=true;trace('PackReplace','attack-restore-deferred') end
    end
    local function restoreAllAttack()
        for id in pairs(attackLeases) do restoreAttack(id) end
    end
    local function finite(n)
        return type(n)=='number' and n==n and math.abs(n)<math.huge
    end
    local function clamp(x) return math.max(0,math.min(1,x)) end
    local function state(pl,t)
        local w=pl:GetWorld()
        if not valid(w) then return nil end
        if not same(current.world,w) or not same(current.pawn,pl) or t<clock then
            R1.uiDirty=true
            if valid(current.audio) then pcall(function() current.audio:Stop() end) end
            if current.previewUntil and CombatVoice.previewStop then CombatVoice.previewStop() end
            releaseVoiceLease('world-or-pawn-changed')
            restoreAllAttack()
            current={world=w,pawn=pl,cooldown={},attackActive={},attackReceipts={}}
            pending={}
        end
        clock=t
        return current
    end
    local function now(pl)
        local t=H.GetGameplayStatics():GetTimeSeconds(pl)
        return finite(t) and t or nil
    end
    local function gameplayState(pl)
        if not valid(pl) then return end
        local t=now(pl)
        if not t then return end
        return state(pl,t),t
    end
    local CONTROLLER='/Game/Mods/PBZCharacterTemplate/Core/BP/UI/BP_ModUIController.BP_ModUIController_C'
    local APPLY=CONTROLLER..':ApplyVoiceById'
    local RESTORE_SELECTION=CONTROLLER..':RestoreOriginalVoiceSelection'
    local bell='/Game/PBZContent/Blueprint/Item/BP_MelodiousBell.BP_MelodiousBell_C:'
    local BELL_ENTER=bell..'OnInteract'
    local BELL_CLASS='/Game/PBZContent/UI/InGame/Bell/W_BellMenu.W_BellMenu_C'
    local BELL_RING='/Script/ProjectPBZ.MelodiousBell:PlayRingSound'
    local BELL_IMPULSE=bell..'AddImpulse'
    local BELL_APPROACH=bell..'InteractAfterMove'
    local BELL_METAL='/Game/PBZContent/Blueprint/Item/BP_MelodiousBell_MetalFrame.BP_MelodiousBell_MetalFrame_C:AddImpulse'
    local BELL_NOTIFY='/Game/PBZContent/Blueprint/AnimNotify/AnimNotify_PushBellUI.AnimNotify_PushBellUI_C:Received_Notify'
    local BELL_MONTAGE='/HuaShira/Characters/Hero/Hero_Hun/Animation/Interface/Hun_BellInterface_Montage.Hun_BellInterface_Montage'
    local BELL_SEQUENCE='/HuaShira/Characters/Hero/Hero_Hun/Animation/Interface/Hun_BellInterface.Hun_BellInterface'
    local SWITCH_CLASS='/PBZCombatAsset/Prototypes/Abilities/Base/BP_SwitchAttack_Base.BP_SwitchAttack_Base_C'
    local SWITCH_ACTIVATE=':K2_ActivateAbility'
    local switchOverrides={
        '/PBZCombatAsset/ActorData/Players/Hun/Abilities/HeiMoShang/GA_Hun_HeiMoShang_SWT.GA_Hun_HeiMoShang_SWT_C',
        '/PBZCombatAsset/ActorData/Players/Hun/Abilities/BaiShanFengLeiJian/Default/GA_Hun_FengLeiJian_SWT_Power.GA_Hun_FengLeiJian_SWT_Power_C',
        '/PBZCombatAsset/ActorData/Players/Hun/Abilities/LongBlade/Air/GA_Hun_Long_Air_SWT.GA_Hun_Long_Air_SWT_C',
        '/PBZCombatAsset/ActorData/Players/Hun/Abilities/LongBlade/Default/GA_Hun_Long_SWT_Dash.GA_Hun_Long_SWT_Dash_C',
    }
    local function isSwitch(ab)
        local cls=StaticFindObject(SWITCH_CLASS)
        return valid(cls) and ab:IsA(cls)==true
    end
    local INTERACTOR='/Script/ProjectPBZ.Default__PBZInteractComponent'
    -- Explicit no-stock-VO cases, confirmed on the shipped ability. Absence from the replacement table is NOT sufficient.
    local additiveAttack={}
    for _,suffix in ipairs({'aa','aaaa'}) do
        local name='ga_hun_heimoshang_'..suffix
        additiveAttack['/pbzcombatasset/actordata/players/hun/abilities/heimoshang/'..name..'.'..name..'_c']=true
    end
    local function nativeClass(tail)
        local path,leaf=tail:match('^(.*)/([^/]+)$')
        return ('/pbzcombatasset/actordata/players/hun/abilities/'..path..'/'..leaf..'.'..leaf..'_c'):lower()
    end
    additiveAttack[nativeClass('BaiShanFengLeiJian/Default/GA_Hun_FengLeiJian_AA')]=true
    local additiveUltimate={
        [nativeClass('LongBlade/ChiRen/GA_Hun_ChiRen_C')]=true,
        [nativeClass('BaiShanFengLeiJian/Default/GA_Hun_FengLeiJian_C')]=true,
    }
    -- Confirmed cooked VO on exact shadow-weapon ability phases. Not a key binding.
    CombatVoice.shadowVoice={
        [nativeClass('GameplayBlocker/GA_GrapplingHook_Old')]={
            HookMotionStart={mode="play",events={["gaa_playsound_opt_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_attack_short.sfx_combat_vo_hun_attack_short",["gaa_playsound_opt_c_8"]=VOICE_BRANCH.."sfx_combat_vo_hun_xiqi_01.sfx_combat_vo_hun_xiqi_01"}},
            HookMotionStart_Air={mode="mute",events={["gaa_playsound_opt_c_8"]=VOICE_BRANCH.."sfx_combat_vo_hun_attack_short.sfx_combat_vo_hun_attack_short"}},
            HookMotion_Hanging={mode="mute",events={["gaa_playsound_opt_c_8"]=VOICE_BRANCH.."sfx_combat_vo_hun_xiqi_01.sfx_combat_vo_hun_xiqi_01"}},
        },
        [nativeClass('ShachiAbility/JinGua/GA_JinGua_Air')]={
            Main={mode="play",events={["gaa_playsound_c_21"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_02_long.sfx_combat_vo_hun_biqi_02_long",["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_longblade.sfx_combat_vo_hun_shouzhao_longblade"}},
            NoVelocity={mode="play",events={["gaa_playsound_c_21"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_02_long.sfx_combat_vo_hun_biqi_02_long",["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_longblade.sfx_combat_vo_hun_shouzhao_longblade"}},
        },
        [nativeClass('ShachiAbility/JinGua/GA_JinGua_ExtraAttack')]={
            Main={mode="play",events={["gaa_playsound_opt_c_13"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_02_long.sfx_combat_vo_hun_biqi_02_long",["gaa_playsound_opt_c_14"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_longblade.sfx_combat_vo_hun_shouzhao_longblade"}},
        },
        [nativeClass('ShachiAbility/JinGua/GA_JinGua_Normal')]={
            Release3={mode="play",events={["gaa_playsound_c_1"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_02_long.sfx_combat_vo_hun_biqi_02_long",["gaa_playsound_c_4"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_longblade.sfx_combat_vo_hun_shouzhao_longblade"}},
        },
        [nativeClass('ShachiAbility/JinGua/GA_JinGua_RoAttack')]={
            Main={mode="play",events={["gaa_playsound_c_1"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02",["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02"}},
            Loop={mode="play",events={["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_doubleblade.sfx_combat_vo_hun_shouzhao_doubleblade"}},
            FastEnd={mode="play",events={["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02"}},
        },
        [nativeClass('ShachiAbility/ZhuoBiDun/GA_ZhuoBiDun')]={
            Broken={mode="mute",events={["gaa_playsound_opt_c_0"]=VOICE_BRANCH.."sfx_combat_vo_hun_hurt_heavy.sfx_combat_vo_hun_hurt_heavy"}},
        },
        [nativeClass('ShachiAbility/ZhuoBiDun/GA_ZhuoBiDun_Slide')]={
            Main={mode="play",events={["gaa_playsound_opt_c_7"]=VOICE_BRANCH.."sfx_combat_vo_hun_zhongzhuan_01.sfx_combat_vo_hun_zhongzhuan_01",["gaa_playsound_opt_c_8"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_longblade.sfx_combat_vo_hun_shouzhao_longblade"}},
        },
        [nativeClass('ShachiAbility/TanLang/GA_TanLang_ExtraAttack')]={
            Main={mode="play",events={["gaa_playsound_opt_c_8"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_02_long.sfx_combat_vo_hun_biqi_02_long",["gaa_playsound_opt_c_9"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_tangblade.sfx_combat_vo_hun_shouzhao_tangblade"}},
        },
        [nativeClass('ShachiAbility/TanLang/GA_TanLang_Normal')]={
            Main={mode="play",events={["gaa_playsound_c_1"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02",["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02"}},
            Loop={mode="play",events={["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_doubleblade.sfx_combat_vo_hun_shouzhao_doubleblade"}},
            FastEnd={mode="play",events={["gaa_playsound_c_3"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_doubleblade.sfx_combat_vo_hun_shouzhao_doubleblade"}},
        },
        [nativeClass('ShachiAbility/TigerCannon/GA_TigerCannon')]={
            Main={mode="prepare",events={["gaa_playsound_opt_c_0"]=VOICE_BRANCH.."sfx_combat_vo_hun_charge_short.sfx_combat_vo_hun_charge_short"}},
            Launch={mode="launch",events={}},
            LaunchPerfect={mode="launch",events={}},
        },
        [nativeClass('ShachiAbility/TigerCannon/GA_TigerCannon_QuickCharge')]={
            Main={mode="mute",events={["gaa_playsound_opt_c_0"]=VOICE_BRANCH.."sfx_combat_vo_hun_charge_heavy_short.sfx_combat_vo_hun_charge_heavy_short"}},
        },
        [nativeClass('ShachiAbility/TigerCannon/GA_TigerCannon_Ultimate')]={
            Main={mode="play",events={["gaa_playsound_opt_c_9"]=VOICE_BRANCH.."sfx_combat_vo_hun_charge_release_heavy.sfx_combat_vo_hun_charge_release_heavy",["gaa_playsound_tcult_2e8359b6"]=VOICE_BRANCH.."sfx_combat_vo_hun_charge_heavy_long.sfx_combat_vo_hun_charge_heavy_long"}},
        },
        [nativeClass('ShachiAbility/ShachiHook/GA_Hun_ShachiHook_C')]={
            Main={mode="play",events={["gaa_playsound_c_12"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_01_duancu.sfx_combat_vo_hun_biqi_01_duancu"}},
        },
        [nativeClass('ShachiAbility/ShachiHook/GA_Hun_ShachiHook_CC')]={
            Main={mode="play",events={["gaa_playsound_c_19"]=VOICE_BRANCH.."sfx_combat_vo_hun_shouzhao_longblade.sfx_combat_vo_hun_shouzhao_longblade",["gaa_playsound_c_20"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_01_duancu.sfx_combat_vo_hun_biqi_01_duancu"}},
        },
        [nativeClass('ShachiAbility/ShachiHook/GA_Hun_ShachiHook_CCC')]={
            Main={mode="play",events={["gaa_playsound_c_44"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02"}},
        },
        [nativeClass('ShachiAbility/ShachiHook/GA_Hun_ShachiHook_HookMove')]={
            Main={mode="mute",events={["gaa_playsound_c_12"]=VOICE_BRANCH.."sfx_combat_vo_hun_biqi_01_duancu.sfx_combat_vo_hun_biqi_01_duancu"}},
        },
        [nativeClass('ShachiAbility/ShachiHook/GA_Hun_ShachiHook_CCCC')]={
            Main={mode="play",events={["gaa_playsound_c_44"]=VOICE_BRANCH.."sfx_combat_vo_hun_chuzhao_02.sfx_combat_vo_hun_chuzhao_02"}},
        },
    }
    local bellWidgets,bellSeeded,bellSeq={},false,0
    local atkBase=LIGHT_ACTIVATE:match('^(.*):')
    local function routeFor(ability)
        if not valid(ability) then return end
        local class=string.lower(objpath(ability:GetClass()) or '')
        local route,authoritative=resolveTableRoute(class)
        if route or authoritative then return route end
        return packActiveRoutes[class]
    end
    local function isController(c,pl)
        if not valid(c) or not valid(pl) or objpath(c:GetClass())~=CONTROLLER then return false end
        local pc=c:GetPropertyValue('Player')
        return valid(pc) and same(pc:K2_GetPawn(),pl) and valid(c:GetPropertyValue('Host'))
    end
    R1.listen(CONTROLLER)
    local activeVoice=Bridge.selectVoice(isController,valid,R1.controllers)
    -- This candidate never auto-selects Pack: the actual UI selection opts in.
    function CombatVoice.dropVoicePending(s)
        pending={}
        for _,key in ipairs({'medicine','itemInteraction','earlyLoot','bellPending','bellStrike','shaCombo','shaDebit','castAbility','hurtQueue','hurtUntil',
            'nearbyPending','nearbyRoster','nearbyActors','nearbyAnnounced','hostileContact','bossBannerActive','previewEvent',
            'previewUntil','ultimate','packActiveAttack','packActiveHurt','lowHealth','deathObservation','motionSeen','motionPrune'}) do s[key]=nil end
        s.attackReceipts={};s.cooldown={};s.globalUntil=nil;s.lastRest=nil
    end
    function CombatVoice.noteManual(ctx)
        R1.changed()
        CombatVoice.disarmNativeHurt()
        local c=safeObject(ctx)
        if not isController(c,pawn()) then return end
        local manager=current.manager or (lease and lease.manager)
        if valid(manager) then CombatVoice.stop({get=function() return manager end})
        elseif current.previewUntil then CombatVoice.previewStop();current.previewUntil=nil end
        restoreAllAttack()
        CombatVoice.dropVoicePending(current)
        current.bridgeOwner=nil
    end
    -- VoiceLevel26: read only the event's existing controller. No additional polling or stored world references.
    local function characterGain(controller)
        if not controller then return 100 end
        local ok,level,muted=pcall(function()
            return controller:GetPropertyValue('CharacterVoiceVolume'),controller:GetPropertyValue('CharacterVoiceMuted')
        end)
        if not ok then return 100 end
        if muted==true then return 0 end
        if type(level)~='number' or level~=level or level<0 or level>100 then return 100 end
        return math.floor(level+.5)
    end
    local function characterKey(key,controller)
        if key=='STOP' then return key end
        local gain=characterGain(controller)
        if gain==100 then return key end
        return 'v:'..gain..':'..key
    end
    local previewFile,readSmall,previewRequest=Bridge.player()
    -- One player, one owner. Failed writes cannot take ownership.
    CombatVoice.publish=previewRequest
    previewRequest=function(key,ctl)
        if type(key)~='string' or key=='' then return nil,'no clip' end
        local token,seq=CombatVoice.publish(characterKey(key,ctl))
        if token then CombatVoice.idleLease=nil end
        return token,seq
    end
    function CombatVoice.previewStop() previewRequest('STOP') end
    function CombatVoice.cue(profile,event)
        if not valid(profile) then return false end
        local id=profile:GetPropertyValue('VoiceId'):ToString()
        return Bridge.isAdapter(id) and Bridge.asset('C',event,id)
    end
    local cueChoices=(Bridge.adapter.legacySlots or {}) -- retained only for pre-R2 Pack Wave slots
    function CombatVoice.mappedClip(path,id)
        return Bridge.draw(id,path)
    end
    function CombatVoice.disarmNativeHurt()
        local n=CombatVoice.nativeHurt
        if n and n.disarm then pcall(n.disarm) end
    end
    do
        local source=debug and debug.getinfo and debug.getinfo(1,'S').source
        local dir=source and source:match('^@(.+[/\\])[^/\\]+$')
        if dir and type(package.loadlib)=='function' then
            local dll=dir..'PBZHurtScope.dll'
            local init=package.loadlib(dll,'luaopen_pbz_hurt_init')
            local arm=package.loadlib(dll,'luaopen_pbz_hurt_arm')
            local disarm=package.loadlib(dll,'luaopen_pbz_hurt_disarm')
            if init and arm and disarm then
                local ok=pcall(init)
                if ok then CombatVoice.nativeHurt={arm=arm,disarm=disarm} end
            end
        end
    end
    function CombatVoice.armNativeHurt(pl,profile,strength)
        CombatVoice.disarmNativeHurt()
        local n=CombatVoice.nativeHurt
        if not n or not valid(pl) or not valid(profile) or strength=='unavailable' or
            strength:find('.Dead',1,true) then return end
        local function mapped(event)
            local pool=profile:GetPropertyValue(event..'Pool')
            if not pool or #pool<1 or #pool>32 then return false end
            local cue=CombatVoice.cue(profile,event)
            for i=1,#pool do
                if objpath(pool[i])==cue then return true end
            end
            return false
        end
        if not mapped('Hurt') or not mapped('HeavyDamage') then return end
        local base='/Game/Wwise/Events/VO/Int/Hun/Battle/'
        local names={'SFX_Combat_VO_Hun_Hurt','SFX_Combat_VO_Hun_Hurt_Heavy_Mix'}
        local events={}
        for i,name in ipairs(names) do
            local full=base..name..'.'..name
            local event=StaticFindObject(full)
            if not valid(event) or objpath(event)~=full or
                objpath(event:GetClass())~='/Script/AkAudio.AkAudioEvent' then return end
            events[i]=event:GetAddress()
        end
        local cookie=readSmall(previewFile('hurt_scope_ready'),8)
        if not cookie or #cookie~=8 then return end
        local id=string.unpack('<I8',cookie)
        local path=previewFile(('hurt_scope_%016x.bin'):format(id))
        local f=io.open(path,'wb')
        if not f then return end
        local bytes=string.pack('<I8I8I8I8',id,pl:GetAddress(),events[1],events[2])
        local ok=f:write(bytes)
        local closed=f:close()
        if ok and closed then pcall(n.arm) end
        os.remove(path)
    end

    local function previewStart(s,pl,t,event,sound,reason,fixedSlot)
        local path=objpath(sound) or ''
        local route=event=='ShaqiCombo' and 'Attack' or event
        if not route then return false end
        if s.previewUntil and t<s.previewUntil then
            if event=='ShaqiCombo' and s.previewEvent=='DualHookGrab' then return false,'grab-has-priority' end
            local overridesShaqi = s.previewEvent=='IdleVoice' or (reason=='DualHookGrab' and s.previewEvent=='ShaqiCombo') or
                (reason=='LieZhanF' and s.previewEvent=='LieZhanE')
            if (event=='Attack' or event=='Dodge' or event=='PerfectDodge' or event=='Hurt' or event=='HeavyDamage' or event=='Healed' or event=='CombatEntered' or event=='ChestOpened' or event=='EnemyNearby') and not overridesShaqi then
                return false,'player-busy'
            end
        end
        local selectedId,voiceCtl=activeVoice(pl)
        if not Bridge.isAdapter(selectedId) then return false,'inactive-voice' end
        local playedKey,selection=Bridge.resolve(selectedId,route,path,fixedSlot)
        if not playedKey then return false,'asset-unmapped' end
        if not CombatVoice.rollR13DirectVoice(s,pl,event,reason) then
            return false,'probability'
        end
        local token,seq=previewRequest(playedKey,voiceCtl)
        if not token then return false,seq end
        local duration=event=='Attack' and .75 or (event=='Healed' and 2.22 or (event=='Death' and 2.313 or (event=='CombatEntered' and 2.206 or (event=='CombatVictory' and 2.134 or (event=='ChestOpened' and 2.082 or 1.08)))))
        if event=='EnemyNearby' then duration=fixedSlot=='02' and 3.04 or 1.184 end
        s.previewUntil=t+(selection and selection.seconds or duration)
        s.previewEvent=reason or event
        trace('CombatVoice','preview-queued',event..' '..playedKey..' '..selectedId)
        if ExecuteWithDelay and ExecuteInGameThread then
            local ticket=Life.epoch
            ExecuteWithDelay(90,function()
                if ticket~=Life.epoch then return end
                ExecuteInGameThread(protect(function()
                    if ticket~=Life.epoch then return end
                    if current~=s or not same(pawn(),pl) then return end
                    local ack=readSmall(previewFile('ack'),96)
                    local prefix=('%s %d '):format(token,seq)
                    if ack==prefix..'accepted' then trace('CombatVoice','preview-device-accepted',event)
                    elseif ack==prefix..'device-refused' then trace('CombatVoice','preview-device-refused',event)
                    else trace('CombatVoice','preview-no-device-ack',event) end
                end))
            end)
        end
        return true
    end
    local function exactAttribute(actor)
        local lib=StaticFindObject(ASC_LIBRARY)
        if not valid(lib) then return end
        local asc=lib:GetAbilitySystemComponent(actor)
        if not valid(asc) then return end
        local fields=asc:GetPropertyValue('SpawnedAttributes')
        if not fields or #fields>48 then return end
        for i=1,#fields do
            local v=fields[i]
            if valid(v) and objpath(v:GetClass())==MODIFY_ATTRIBUTE then return v end
        end
    end
    local function readField(attr,name)
        local v=attr:GetPropertyValue(name)
        local n=v and v.CurrentValue
        return finite(n) and n or nil
    end
    local function attributeName(arg)
        local a=arg and arg:get()
        if not a then return end
        local v=a.AttributeName
        if type(v)=='string' then return v end
        if v then return v:ToString() end
    end
    local function chargeOwner(pl,actor)
        if same(pl,actor) then return true end
        local lib=StaticFindObject(ASC_LIBRARY)
        if not valid(lib) then return false end
        local asc=lib:GetAbilitySystemComponent(pl)
        return valid(asc) and (same(asc:GetOwner(),actor) or same(asc:GetPropertyValue('OwnerActor'),actor))
    end
    local function readPressure(pl)
        local lib=StaticFindObject('/Script/Engine.Default__SubsystemBlueprintLibrary')
        local cls=StaticFindObject('/Script/TensionMeter.TensionWorldSubsystem')
        if not valid(lib) or not valid(cls) then return end
        local sys=lib:GetWorldSubsystem(pl,cls)
        if not valid(sys) then return end
        local sessions=sys:GetPropertyValue('SessionsByBoss')
        if not sessions or #sessions<1 or #sessions>16 then return end
        local peak,ids=nil,{}
        sessions:ForEach(function(_,v)
            local s=v:get()
            local boss=s and s.Boss
            -- TWeakObjectPtr representation varies across builds. Require a live boss.
            local ok,live=pcall(function()
                if valid(boss) then return boss end
                return boss:Get()
            end)
            if not ok then ok,live=pcall(function() return boss:Get() end) end
            if not ok or not valid(live) or not same(live:GetWorld(),pl:GetWorld()) then return end
            local profile=s.Profile
            local raw=s.BossState and s.BossState.CurrentTension
            if not valid(profile) or not finite(raw) then return end
            local function minTier(k)
                local v=profile:GetPropertyValue(k)
                return v and v.X
            end
            local calm,press,panic=minTier('TierCalmRange'),minTier('TierPressuredRange'),minTier('TierPanicRange')
            if not finite(calm) or not finite(press) or not finite(panic) or not (calm<press and press<panic) then return end
            local x=raw<press and .55*clamp((raw-calm)/(press-calm)) or .55+.45*clamp((raw-press)/(panic-press))
            peak=peak and math.max(peak,x) or x
            ids[#ids+1]=tostring(live:GetAddress())
        end)
        table.sort(ids)
        return peak, table.concat(ids,':')
    end
    local function choosePreset(s,pl,t)
        local mode=VoiceSettings.Frequency
        if mode~=Frequency.Auto then return Preset[mode] and mode or Frequency.Medium end
        if not s.pressureAt or t-s.pressureAt>=.20 then
            local ok,x,sig=pcall(readPressure,pl)
            if not ok or not finite(x) then x=nil end
            if x and s.pressure and s.pressureSession==sig and t-s.pressureAt<=3 and s.pressure-x>=gain then
                s.reliefUntil=t+2
            elseif not x or s.pressureSession~=sig then s.reliefUntil=nil end
            s.pressure=x;s.pressureAt=t;s.pressureSession=sig
        end
        if not s.pressure then return Frequency.Medium end
        if s.pressure>=.55 then return Frequency.Low end
        if s.pressure<.27 or (s.reliefUntil and t<=s.reliefUntil) then return Frequency.High end
        return Frequency.Medium
    end
    function CombatVoice.readR13VoicePercent(pl,controller)
        if not controller then
            local _,active=activeVoice(pl)
            controller=active
        end
        if not controller or not isController(controller,pl) then return nil end
        if controller:GetPropertyValue('MasterEnabled')~=true or
            controller:GetPropertyValue('VoiceReplacementEnabled')~=true then return nil end
        local ok,n=pcall(function() return controller:GetPropertyValue('R13VoiceTriggerPercent') end)
        if ok and (n==100 or n==60 or n==30) then return n end
        return nil
    end
    function CombatVoice.noteR13VoicePercent(s,percent)
        local label=percent or 'legacy'
        if s.voicePercentSeen==label then return end
        s.voicePercentSeen=label
        print(('[PBZAudioEventBridge] R13_VOICE_PERCENT live=%s\n'):format(label))
    end
    function CombatVoice.rollR13DirectVoice(s,pl,event,reason)
        -- The regular Attack and Dodge paths already pass permit(); never roll those twice.
        if event~='ShaqiCombo' and event~='Hurt' and reason~='LieZhanE' and reason~='LieZhanF' then return true end
        local percent=CombatVoice.readR13VoicePercent(pl)
        CombatVoice.noteR13VoicePercent(s,percent)
        if not percent or percent==100 then return true end
        return math.random()<percent/100
    end
    local function permit(s,pl,t,event,packActive,controller)
        if event=='Ultimate' or event=='ShaqiCombo' then return true end
        local mode=choosePreset(s,pl,t)
        local row=Preset[mode][event]
        if event=='Dodge' or event=='PerfectDodge' or event=='Execution' then
            local base=Preset[mode].Attack
            row={1,base[2]}
        end
        if not row then return false end
        local override=VoiceSettings.Probability[event]
        local p=clamp(row[1]*(finite(override) and override or 1))
        if event=='Dodge' then
            -- Reference the configured normal voice probability, not the attack cooldown tier.
            local normal=VoiceSettings.Probability.Attack
            p=.40*clamp(finite(normal) and normal or 1)
        end
        local percent
        if event=='Attack' or event=='Dodge' then
            percent=CombatVoice.readR13VoicePercent(pl,controller)
            CombatVoice.noteR13VoicePercent(s,percent)
        end
        if percent then p=(event=='Dodge' and 0.40 or 1)*percent/100 end
        if event=='Attack' and VoiceSettings.DebugAlwaysAttack and not percent then p=1 end
        trace('CombatVoice', 'frequency-'..mode, event)
        if s.cooldown[event] and t<s.cooldown[event] or t<(s.globalUntil or 0) then return false,nil,'cooldown' end
        -- For Pack, use the pressure tier interval, not repeated coin tosses on otherwise eligible attacks.
        if not percent and packActive and event=='Attack' and p>0 then return true,row[2] end
        if p<=0 or (p<1 and math.random()>=p) then return false,nil,'probability' end
        return true,row[2]
    end
    local poolNames={Attack='AttackPool',Ultimate='UltimatePool',Hurt='HurtPool',HeavyDamage='HeavyDamagePool'}
    local function dispatch(s,pl,t,event,ability)
        if not hooked[ManagerStop] or not haveRestoreHook() then trace('CombatVoice','cleanup-hook-missing',event);return end
        local voiceId,controller,profile=activeVoice(pl)
        if not voiceId then trace('PackReplace','ui-voice-not-active',event);return end
        local m,status=findVoiceManager(pl)
        if not m then trace('CombatVoice',status,event);return end
        if Bridge.isAdapter(voiceId) then
            local route=routeFor(ability)
            if not route or route.kind~=event then trace('PackReplace','not-adapted',event..' '..tostring(valid(ability) and objpath(ability:GetClass()) or 'none'));return end
            local endHook=event=='Ultimate' and C1_END or ATTACK_LOCK_END
            local base=StaticFindObject(event=='Ultimate' and CombatArtBase or atkBase)
            if not (hooked[APPLY] and hooked[RESTORE_SELECTION] and hooked[endHook] and valid(base) and ability:IsA(base)) then trace('PackReplace','lifecycle-guard',event);return end
            local pool=m:GetPropertyValue(poolNames[event])
            if not pool or #pool<1 or #pool>32 then return end
            local sounds={}
            for i=1,#pool do if valid(pool[i]) then sounds[#sounds+1]=pool[i] end end
            if #sounds>0 and voiceId~=Bridge.adapter.id then
                local expected=Bridge.asset('C',event,voiceId)
                for _,sound in ipairs(sounds) do if objpath(sound)~=expected then return end end
            end
            if #sounds==0 then trace('PackReplace','pool-no-assigned-sound',event);return end
            local field=event=='Attack' and 'packActiveAttack' or 'ultimate'
            if s[field] and same(s[field].ability,ability) then return end
            s.manager=m
            s[field]={ability=ability,manager=m,controller=controller,profile=profile,
                        packActive=true,kind=event,route=route,submitted=false,
                        sound=sounds[math.random(1,#sounds)],visited={}}
            return true
        end
        if valid(s.audio) and event~='Ultimate' and s.audio:IsPlaying()==true then
            trace('CombatVoice','channel-busy',event);return
        end
        local allowed,wait=permit(s,pl,t,event,false,controller)
        if not allowed then trace('CombatVoice','probability-or-cooldown',event);return end
        local pool=m:GetPropertyValue(poolNames[event])
        if not pool or #pool<1 or #pool>32 then trace('CombatVoice','empty-pool',event);return end
        local sound=pool[math.random(1,#pool)]
        if not valid(sound) then trace('CombatVoice','invalid-sound',event);return end
        if valid(s.audio) then s.audio:Stop();s.audio=nil end
        -- Spawn a managed one-shot in the local player's game world. Do not use
        -- the manager's editor-created persistent component for this test path.
        local h=H.GetGameplayStatics():SpawnSound2D(pl,sound,VoiceSettings.Volume*characterGain(controller)/100,1,0,nil,false,true)
        if not valid(h) then
            trace('CombatVoice','spawn-no-audio-handle',event)
            if not previewStart(s,pl,t,event,sound) then return end
            -- An independent preview is never permission to suppress native Wwise.
            s.manager=m
            if wait then s.cooldown[event]=t+wait;s.globalUntil=t+.65 end
            return true
        end
        if s.previewUntil then CombatVoice.previewStop();s.previewUntil=nil end
        s.audio=h;s.manager=m
        if wait then
            s.cooldown[event]=t+wait
            s.globalUntil=t+.65
        end
        trace('CombatVoice',h:IsPlaying()==true and 'spawn-playing' or 'spawn-pending',event..' '..tostring(objpath(sound)))
        if event=='Ultimate' then s.ultimate={ability=ability,time=t,handle=h,manager=m,seenMain=false} end
        -- No retry playback. The same component can acquire playback on the
        -- following tick; this sample is evidence, not permission to mute late.
        if ExecuteWithDelay and ExecuteInGameThread then
            local ticket=Life.epoch
            ExecuteWithDelay(30,function()
                if ticket~=Life.epoch then return end
                ExecuteInGameThread(protect(function()
                    if ticket~=Life.epoch then return end
                    if current~=s or not same(s.audio,h) or not same(pawn(),pl) then return end
                    trace('CombatVoice',h:IsPlaying()==true and 'next-tick-playing' or 'next-tick-not-playing',event)
                end))
            end)
        end
        return true
    end
    local recordPackHealth
    function CombatVoice.preModify(_,target,param)
        local name=attributeName(param)
        if name~='Health' and name~='Shachi' then return end
        local pl=pawn()
        local s,t=gameplayState(pl)
        local owner=safeObject(target)
        if not s or not chargeOwner(pl,owner) then return end
        local a=exactAttribute(pl)
        local n=valid(a) and readField(a,name)
        if not n then return end
        if #pending>=8 then pending={};return end
        pending[#pending+1]={state=s,owner=owner,a=a,before=n,name=name,time=t}
    end
    function CombatVoice.postModify(_,target,param)
        local name=attributeName(param)
        if name~='Health' and name~='Shachi' then return end
        local p=pending[#pending]
        if not p or p.name~=name or not same(p.owner,safeObject(target)) then return end
        pending[#pending]=nil
        local pl=pawn()
        local s,t=gameplayState(pl)
        if s~=p.state or t-p.time>.25 or not valid(p.a) then return end
        local n=readField(p.a,name)
        if not n then return end
        if name=='Health' then
            local vid,_,profile=activeVoice(pl)
            if Bridge.isAdapter(vid) then
                recordPackHealth(s,pl,t,p.a,p.before,n,readField(p.a,'Health_Max'),profile,'hook')
                return
            end
        end
        if p.before-n<=.001 then return end
        if name=='Shachi' then
            s.shaDebit={time=t,amount=p.before-n}
        elseif n>0 then
            local max=readField(p.a,'Health_Max')
            if max and max>0 then
                dispatch(s,pl,t,(p.before-n)/max>.30 and 'HeavyDamage' or 'Hurt')
            end
        end
    end
    function CombatVoice.readVoicePool(profile,event)
        local ok,pool=pcall(function() return profile:GetPropertyValue(event..'Pool') end)
        if ok then return pool end
    end
    local function choosePackSound(profile,event)
        local pool=CombatVoice.readVoicePool(profile,event)
        if not pool or #pool<1 or #pool>32 then return end
        local choices={}
        for i=1,#pool do if valid(pool[i]) then choices[#choices+1]=pool[i] end end
        if #choices>0 then return choices[math.random(1,#choices)] end
    end
    function CombatVoice.queueHit(s,t,profile,heavy,reason)
        if not s or not valid(profile) or (s.hurtUntil and t<s.hurtUntil) then return end
        local q=s.hurtQueue
        if not q or not same(q.profile,profile) or t-q.at>.35 then
            q={profile=profile,at=t};s.hurtQueue=q
        end
        -- Native strength outranks HP in either callback order; heavy wins ties.
        local native=reason:sub(1,9)=='Hitreact.'
        if not q.event or (native and not q.native) or (native==q.native and heavy) then
            q.native=native
            q.event=heavy and 'HeavyDamage' or 'Hurt'
            q.reason=reason
        end
    end
    CombatVoice.hitMap={
        ['Normal.Light']=false,['Normal.Middle']=false,['Normal.Heavy']=true,
        ['Normal.Knockback.Light']=false,['Normal.Knockback.Middle']=false,
        ['Normal.Knockback.Heavy']=true,['Launchback.Middle']=true,
        ['Launchback.Heavy']=true,Knockdown=true,Counter=false
    }
    function CombatVoice.hitStrength(str)
        if type(str)~='string' then return end
        local suffix=str:match('^Hitreact%.Strength%.Income%.(.+)$')
        return CombatVoice.hitMap[suffix]
    end
    function CombatVoice.flushHit(s,pl,t,profile)
        local q=s.hurtQueue
        if not q or t-q.at<.075 then return end
        s.hurtQueue=nil
        if t-q.at>.35 or not valid(profile) or not same(profile,q.profile) or
            (s.hurtUntil and t<s.hurtUntil) or (s.previewUntil and t<s.previewUntil) or
            (valid(s.audio) and s.audio:IsPlaying()==true) then return end
        local sound=choosePackSound(profile,q.event)
        local played,why=previewStart(s,pl,t,q.event,sound)
        if played then
            s.hurtUntil=t+1
            local manager=findVoiceManager(pl)
            if valid(manager) then s.manager=manager end
        end
        trace('PackHurt',played and 'hit-queued' or 'hit-skipped',q.event..' '..q.reason..' '..tostring(why))
    end
    recordPackHealth=function(s,pl,t,attr,before,hp,max,profile,source)
        if finite(hp) and hp<=0 then s.packActiveHurt=nil;s.hurtQueue=nil;return end
        if not finite(hp) or not finite(max) or max<=0 or hp>max or
            (before~=nil and (not finite(before) or before>max or before<=0)) then
            s.packActiveHurt=nil
            if s.hurtQueue and not s.hurtQueue.native then s.hurtQueue=nil end
            return
        end
        local d=s.packActiveHurt
        if not d or not same(d.attr,attr) or d.max~=max then
            d={attr=attr,max=max,hp=before or hp};s.packActiveHurt=d
        end
        local previous=d.hp;d.hp=hp
        if hp>=previous-.001 then return end
        local loss=(before or previous)-hp
        if loss>.001 then CombatVoice.queueHit(s,t,profile,loss/max>.15,'hp-'..source) end
    end
    local function playPackEvent(s,pl,t,event,profile,reason,selectedSound)
        local sound=selectedSound or choosePackSound(profile,event)
        if not sound then trace('PackAdd','pool-empty',event);return false end
        local allowed,wait,why=permit(s,pl,t,event,true)
        if not allowed then trace('PackAdd','voice-throttle',event..' '..(why or 'policy'));return false end
        local played,reason=previewStart(s,pl,t,event,sound,reason)
        if played then
            if wait then s.cooldown[event]=t+wait;s.globalUntil=t+.65 end
            local m=findVoiceManager(pl);if valid(m) then s.manager=m end
        else trace('PackAdd','voice-not-queued',event..' '..(reason or 'unknown')) end
        return played
    end
    local prepareLight,prepareShaqi
    local function playCommittedLight(s,pl,t,ab,att,kind)
        if att.attempted then return end
        att.attempted=true
        local id,_,profile=activeVoice(pl)
        if Bridge.isAdapter(id) and valid(profile) and playPackEvent(s,pl,t,'Attack',profile) then
            trace('PackAdd',kind,objpath(ab:GetClass()))
        end
    end

    -- Stance windows drive LieZhan E/F. Keep delivery guards and budgets.
    CombatVoice.stanceProbe=protect(function(via,ab,pl,class,tag,t)
        if (CombatVoice.stanceProbeCount or 0)>=24 then return end
        local path='/PBZCombatAsset/ActorData/Players/Hun/Abilities/LongBlade/'
        local colon=path..'GlobalAbilities/GA_GlobalActionAbility_LieZhan_C.GA_GlobalActionAbility_LieZhan_C_C'
        local stance=path..'GA_Hun_Long_Stance.GA_Hun_Long_Stance_C'
        local old=CombatVoice.stanceProbeWindow
        if via=='task' and class==stance and tag=='StanceEnter' then
            if not old or not same(old.pawn,pl) or t>old.untilTime then
                CombatVoice.stanceProbeWindow={pawn=pl,world=pl:GetWorld(),start=t,untilTime=t+3.2,seen={},notes={},rows=0}
            end
            return
        end
        if via~='broadcast' or class~=colon or tag~='GameplayEvent.Ability.LaunchProjectile' then return end
        if old and same(old.pawn,pl) and same(old.world,pl:GetWorld()) and old.cast and
            same(old.ability,ab) and t-old.cast>=0 and t-old.cast<.30 then return 'duplicate' end
        if not old or not same(old.pawn,pl) or not same(old.world,pl:GetWorld()) or t>old.untilTime then
            old={pawn=pl,world=pl:GetWorld(),start=t,seen={},notes={},rows=0}
            CombatVoice.stanceProbeWindow=old
        end
        CombatVoice.stanceProbeCount=(CombatVoice.stanceProbeCount or 0)+1
        old.id=CombatVoice.stanceProbeCount
        old.cast=t;old.ability=ab;old.untilTime=t+2.5
        CombatVoice.liePlay(old,pl,'E')
        print(('[PBZAudioEventBridge] LIEZHAN_SAMPLE cast=%d E-projectile-commit\n'):format(old.id))
    end)
    local sampleActive=protect(function()
        if current.hurtQueue then
            local pl=pawn()
            local s,t=gameplayState(pl)
            -- While game time is frozen, the 75 ms merge deadline cannot advance.
            -- Never suppress the regular health/death watcher or the stance branch.
            if s and s.hurtQueue and s.hurtQueue.fastAt~=t then
                s.hurtQueue.fastAt=t
                local vid,_,profile=activeVoice(pl)
                local attr=exactAttribute(pl)
                local hp=valid(attr) and readField(attr,'Health')
                if not Bridge.isAdapter(vid) or (hp and hp<=0) then s.hurtQueue=nil
                else CombatVoice.flushHit(s,pl,t,profile) end
            end
        end
        local x=CombatVoice.stanceProbeWindow
        if not x then return end
        local pl=pawn()
        if not same(pl,x.pawn) or not same(pl:GetWorld(),x.world) then CombatVoice.stanceProbeWindow=nil;return end
        local t=now(pl)
        if not t or t<x.start or t>x.untilTime then CombatVoice.stanceProbeWindow=nil;return end
        if x.rows>=24 then return end
        local mesh=pl:GetPropertyValue('Mesh')
        if not valid(mesh) then return end
        local ai=mesh:GetAnimInstance()
        if not valid(ai) then return end
        local mt=ai:GetCurrentActiveMontage()
        local path=objpath(mt) or '-'
        local pos=path~='-' and ai:Montage_GetPosition(mt) or -1
        CombatVoice.lieFromMontage(x,pl,path,pos)
        local ok,name=pcall(function()
            local section=ai:Montage_GetCurrentSection(mt)
            return section and section:ToString()
        end)
        local sec=ok and name or '-'
        local restart=x.lastPos and pos>=0 and pos<x.lastPos-.25
        if path~=x.lastMontage or sec~=x.lastSection or restart then
            print(('[PBZAudioEventBridge] LIEZHAN_MONTAGE cast=%s dt=%.3f pos=%.3f section=%s asset=%s\n')
                :format(x.id or 'pre',t-(x.cast or x.start),pos,sec,path))
            x.rows=x.rows+1
        end
        x.lastMontage,x.lastSection,x.lastPos=path,sec,pos
        if path=='-' or x.notes[path] then return end
        x.notes[path]=true
        local readable,rows=pcall(function() return mt:GetPropertyValue('Notifies') end)
        local countOK,count=pcall(function() return #rows end)
        if not readable or not countOK or count>192 then return end
        for i=1,count do
            local good,line=pcall(function()
                local row=rows[i]
                local note=row and row.Notify
                local name=valid(note) and objpath(note:GetClass())
                if not name then return end
                local n=name:lower()
                if not n:find('ak',1,true) and not n:find('sound',1,true) and not n:find('voice',1,true) then return end
                local event
                for _,field in ipairs({'AkEvent','Event','Sound'}) do
                    local ok,ref=pcall(function() return note:GetPropertyValue(field) end)
                    if ok then
                        local exists,p=pcall(objpath,ref)
                        if exists and p then event=p;break end
                    end
                end
                return name..' event='..(event or 'unreadable')
            end)
            if good and line and x.rows<24 then
                x.rows=x.rows+1
                print(('[PBZAudioEventBridge] LIEZHAN_NOTIFY cast=%s idx=%d %s asset=%s\n')
                    :format(x.id or 'pre',i,line,path))
            end
        end
    end)

    function CombatVoice.sampleStanceMontage()
        if not current.hurtQueue and not CombatVoice.stanceProbeWindow then return end
        local before=R1.begin()
        sampleActive()
        R1.finish('fast',before)
    end
    CombatVoice.chiRenDiag=protect(function(via,ab,tl,tag)
        if (CombatVoice.chiRenN or 0)>=120 or not valid(ab) then return end
        local class=objpath(ab:GetClass()) or ''
        local prefix='/PBZCombatAsset/ActorData/Players/Hun/Abilities/LongBlade/'
        if class:sub(1,#(prefix..'ChiRen/'))~=prefix..'ChiRen/' and
           class:sub(1,#(prefix..'GlobalAbilities/GA_GlobalActionAbility_LieZhan'))~=prefix..'GlobalAbilities/GA_GlobalActionAbility_LieZhan' and
           class~=prefix..'GA_Hun_Long_Stance.GA_Hun_Long_Stance_C' then return end
        local pl=pawn()
        if not valid(pl) or not same(ab:GetAvatarActorFromActorInfo(),pl) then return end
        local t=now(pl)
        if not t then return end
        local phase=valid(tl) and ((objpath(tl) or ''):match('[:%.]([^:%.]+)$') or '?') or '-'
        if via=='broadcast' and tag=='GameplayEvent.Ability.LaunchProjectile' then
            local x=CombatVoice.stanceProbeWindow
            if x and same(x.pawn,pl) and x.cast and same(x.ability,ab) and t>=x.cast and t-x.cast<.30 then return end
        end
        CombatVoice.stanceProbe(via,ab,pl,class,via=='task' and phase or tag,t)
        local w=CombatVoice.stanceProbeWindow
        if w and not w.cast and t<=w.untilTime and class==CombatVoice.lieVoiceSpec.E.class and
           (via=='direct' or via=='task') and phase=='Main' then
            CombatVoice.lieArm(w,pl,'E',ab,tl)
        end
        CombatVoice.chiRenN=(CombatVoice.chiRenN or 0)+1
    end)
    CombatVoice.stanceGameplayEvent=protect(function(target,tagRef)
        local x=CombatVoice.stanceProbeWindow
        if not x or not tagRef or not same(safeObject(target),x.pawn) or not same(pawn(),x.pawn) then return end
        if not same(x.pawn:GetWorld(),x.world) then return end
        local t=now(x.pawn)
        if not t or t<x.start or t>x.untilTime or x.rows>=24 then return end
        local tag=tagname(tagRef:get())
        if not tag or x.seen[tag] then return end
        if tag=='GameplayEvent.Ability.LieZhan.Explode' then CombatVoice.liePlay(x,x.pawn,'F') end
        x.seen[tag]=true;x.rows=x.rows+1
        print(('[PBZAudioEventBridge] LIEZHAN_GAMEPLAY cast=%s dt=%.3f tag=%s\n')
            :format(x.id or 'pre',t-(x.cast or x.start),tag))
    end)
    function CombatVoice.isShaqiCommitTag(tag)
        return tag==HEAVY_TAG or tag=='GameplayEvent.Ability.Action.Activate.HeavyAttack.Unreinforced'
    end
    local function readAbilityActive(ab)
        if not valid(ab) then return nil end
        local ok,x=pcall(function() return ab:GetPropertyValue('bIsActive') end)
        if ok and type(x)=='boolean' then return x end
    end
    function CombatVoice.castOnce(s,ab)
        if same(s.castAbility,ab) then return false end
        s.castAbility=ab
        return true
    end
    function CombatVoice.broadcast(_,abilityRef,dataRef)
        local data=dataRef and dataRef:get()
        local tag=data and tagname(data[TAG_FIELD])
        CombatVoice.chiRenDiag('broadcast',safeObject(abilityRef),nil,tag)
        local isHeavy=CombatVoice.isShaqiCommitTag(tag)
        if tag~=BATTLE_TAG and tag~=ATTACK_TAG and not isHeavy then return end
        local ab=safeObject(abilityRef)
        if not ab then return end
        local pl=pawn()
        local s,t=gameplayState(pl)
        if not s or not same(ab:GetAvatarActorFromActorInfo(),pl) then return end
        -- Dedicated shadow actions are committed by their gameplay timeline, not the
        -- paid-Ultimate route or the generic LightAttack broadcast (which may arrive first).
        local abClass=objpath(ab:GetClass()) or ''
        if not isHeavy and CombatVoice.shadowVoice[abClass:lower()] and Bridge.isAdapter(activeVoice(pl)) then return end
        if isHeavy then
            local heavy=StaticFindObject(HEAVY_CLASS)
            local debit=s.shaDebit
            s.shaDebit=nil
            if not valid(heavy) or ab:IsA(heavy)~=true then return end
            -- The LieZhan CB broadcast can also appear after E-only. Its explicit
            -- B montage and Explode handler remains its sole voice authority.
            if CombatVoice.lieVoiceSpec and abClass==CombatVoice.lieVoiceSpec.F.class then return end
            local ok,paid=pcall(function() return ab:GetPropertyValue('Actual Shachi Consumed') end)
            local measured=ok and finite(paid)
            local debitBacked=tag==HEAVY_TAG and ((measured and paid>.001) or
                (not measured and debit and t>=debit.time and t-debit.time<=.25)) or false
            local vid,c,profile=activeVoice(pl)
            if not Bridge.isAdapter(vid) or not valid(profile) then return end
            local sound=choosePackSound(profile,'Attack')
            local expected=Bridge.asset('C','Attack',vid)
            if objpath(sound)~=expected then trace('ShaqiCombo','pool-missing-or-unmapped');return end
            local last=s.shaCombo
            if last and same(last.ability,ab) and t-last.time<.20 then return end
            s.shaCombo={ability=ab,time=t,profile=profile,controller=c,sound=sound,played=false,
                debitBacked=debitBacked}
            trace('ShaqiCombo',debitBacked and 'paid-reinforced' or 'committed-without-debit',abClass..' '..tag)
            prepareShaqi(s,pl,t,ab)
            return
        end
        if tag==BATTLE_TAG then
            if readAbilityActive(ab)==false or not CombatVoice.castOnce(s,ab) then return end
            local vid,_,profile=activeVoice(pl)
            local class=(objpath(ab:GetClass()) or ''):lower()
            if Bridge.isAdapter(vid) and additiveUltimate[class] and not routeFor(ab) then
                if playPackEvent(s,pl,t,'Ultimate',profile) then trace('PackAdd','activated-ultimate-queued',class) end
            else dispatch(s,pl,t,'Ultimate',ab) end
        else
            local k=ab:GetAddress()
            if s.attackActive[k] and t-s.attackActive[k]<.45 then return end
            -- Expire the map in bounded space even if skipped attacks don't emit.
            if not s.attackPruned or t-s.attackPruned>=2 then
                for a,x in pairs(s.attackActive) do if t-x>=.45 then s.attackActive[a]=nil end end
                for a,x in pairs(s.attackReceipts) do if t-x.at>3 and not attackLeases[a] then s.attackReceipts[a]=nil end end
                s.attackPruned=t
            end
            s.attackActive[k]=t
            local vid,_,profile=activeVoice(pl)
            if not Bridge.isAdapter(vid) then dispatch(s,pl,t,'Attack',ab);return end
            local route=routeFor(ab)
            if route and route.kind=='Ultimate' then return end
            local att=s.attackReceipts[k]
            if not att or not same(att.ability,ab) or t-att.at>3 then
                att={ability=ab,at=t,wasActive=false,attempted=false};s.attackReceipts[k]=att
            end
            trace('PackReplace','attack-receipt',objpath(ab:GetClass()))
            -- Stage suppression if the live timeline is reachable, but do not gate Pack on a stock VO or a table row.
            prepareLight(s,pl,t,ab,route,true)
            playCommittedLight(s,pl,t,ab,att,'attack-committed-queued')
        end
    end
    function CombatVoice.maintainLease()
        if restoreDebt and restoreEdits(restoreDebt) then
            restoreDebt=nil;voiceWritesDisabled=lease~=nil and lease.retry==true
            trace('PackReplace','restore-retry-recovered')
        end
        for id,x in pairs(attackLeases) do
            local active=readAbilityActive(x.ability)
            if active==true then x.wasActive=true end
            if x.retry or not valid(x.ability) or (x.wasActive and active==false) then
                restoreAttack(id)
                if current.attackReceipts then current.attackReceipts[id]=nil end
            end
        end
        if not lease or not lease.packActive then return end
        local x=lease
        if not valid(x.ability) then
            releaseVoiceLease('lease-owner-destroyed');return
        end
        local active=readAbilityActive(x.ability)
        if active==true then x.wasActive=true end
        if (x.wasActive and active==false) or x.retry then
            x.retry=not releaseVoiceLease('lease-owner-finished')
            if not x.retry then
                local field=x.kind=='Attack' and 'packActiveAttack' or 'ultimate'
                if current[field] and same(current[field].ability,x.ability) then current[field]=nil end
                if same(current.castAbility,x.ability) then current.castAbility=nil end
                trace('PackReplace','lease-owner-finished',x.kind)
            end
        end
    end
    local function handleLight(s,pl,t,ab,tl,phase,route,prepareOnly)
        local vid,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(vid) or (route and route.kind~='Attack') or additiveUltimate[(objpath(ab:GetClass()) or ''):lower()] then return false end
        if not phase or phase:lower():find('fail',1,true) then return false end
        local key=ab:GetAddress()
        local att=s.attackReceipts[key]
        local fromReceipt=att and same(att.ability,ab) and t-att.at<=3
        local base=StaticFindObject(atkBase)
        local isLight=valid(base) and ab:IsA(base)==true
        local sw=isSwitch(ab)
        if not fromReceipt and not (phase=='Main' and (isLight or sw or (route and route.kind=='Attack'))) then return false end
        if not fromReceipt then
            att={ability=ab,at=t,wasActive=false,attempted=false}; s.attackReceipts[key]=att
        end
        local active=readAbilityActive(ab)
        local canRestore=active==true or (hooked[ATTACK_LOCK_END] and isLight) or
            (sw and hooked[SWITCH_CLASS..':K2_OnEndAbility']~=nil)
        local edits,why=selectLiveVoiceActions(tl,nil,true)
        if edits then
            if voiceWritesDisabled or not canRestore then
                trace('PackReplace','attack-guard',objpath(ab:GetClass()));return true
            end
            local count=0;for _ in pairs(attackLeases) do count=count+1 end
            local x=attackLeases[key]
            if not x and count>=16 then return true end
            if x and #x.edits+#edits>64 then return true end
            if not clearEdits(edits) then return true end
            if not x then x={ability=ab,edits={},wasActive=active==true};attackLeases[key]=x end
            for _,e in ipairs(edits) do x.edits[#x.edits+1]=e end
            trace('PackReplace','attack-owned-vo-muted',objpath(ab:GetClass()))
        elseif why~='no-matching-voice-action' or route or not fromReceipt or phase=='Exit' then
            trace('PackReplace','attack-voice-scan',why)
            return true
        end
        att.ready=true
        if prepareOnly then return true end
        if not att.attempted then
            att.attempted=true
            if playPackEvent(s,pl,t,'Attack',profile) then
                trace(edits and 'PackReplace' or 'PackAdd','attack-queued',objpath(ab:GetClass()))
            end
        end
        return true
    end
    prepareLight=function(s,pl,t,ab,route,committed)
        local ap=objpath(ab)
        if not ap then return end
        local tl=StaticFindObject(ap..'.Main')
        local ok,owned=pcall(function()
            return valid(tl) and objpath(tl:GetClass())==TIMELINE_CLASS and same(tl:GetOuter(),ab)
        end)
        if not ok or not owned then
            -- AbilityTimelines is serialized on the generated class; never edit that shared template.
            if committed then trace('PackReplace','attack-instance-main-not-found',objpath(ab:GetClass())) end
            return
        end
        local key=ab:GetAddress()
        local att=s.attackReceipts[key]
        if not att then att={ability=ab,at=t,attempted=false};s.attackReceipts[key]=att end
        if not att.ready then handleLight(s,pl,t,ab,tl,'Main',route,true) end

    end
    local function shaPhase(tl)
        return (objpath(tl) or ''):match('[:%.]([^:%.]+)$')
    end
    local function shaOwned(tl,ab)
        return valid(tl) and objpath(tl:GetClass())==TIMELINE_CLASS and same(tl:GetOuter(),ab)
    end
    local function handleShaqi(s,pl,t,ab,tl,phase,source)
        local combo=s.shaCombo
        if not combo or not same(combo.ability,ab) or not shaOwned(tl,ab) then return end
        if t-combo.time>1.5 then s.shaCombo=nil;return end
        local fan=phase=='Summon_TieSan' and objpath(ab:GetClass())=='/PBZCombatAsset/ActorData/Players/Hun/Abilities/ZiMingJian/New/GA_Hun_ZiMingJian_New_DB.GA_Hun_ZiMingJian_New_DB_C'
        if not fan and phase~='Main' and phase~='Exit' then return end
        if not combo.debitBacked and ((phase=='Main' and readAbilityActive(ab)~=true) or
           (phase=='Exit' and not combo.mainConfirmed)) then
            trace('ShaqiCombo','unpaid-wait-active-main',source);return
        end
        local tid=tl:GetAddress()
        if combo.handled and combo.handled[tid] then return true end
        local vid,controller,profile=activeVoice(pl)
        if not Bridge.isAdapter(vid) or not same(profile,combo.profile) or not same(controller,combo.controller) then
            s.shaCombo=nil;return
        end
        local id=ab:GetAddress()
        local existing=attackLeases[id]
        local edits,why=selectLiveVoiceActions(tl,nil,true)
        if fan then
            local key='sfx_combat_vo_hun_execute_attack_heavy'
            if not edits or #edits~=1 or (objpath(edits[1].action) or ''):match('[^.:]+$')~='GAA_PlaySound_Opt_C_0'
                or audioPath(edits[1].original)~=VOICE_BRANCH..key..'.'..key then return end
        end
        if edits then
            local active=readAbilityActive(ab)
            local count=0;for _ in pairs(attackLeases) do count=count+1 end
            if voiceWritesDisabled or (active~=true and not hooked[HEAVY_CLASS..':K2_OnEndAbility']) or
               (not existing and count>=16) or (existing and #existing.edits+#edits>64) or not clearEdits(edits) then
                trace('ShaqiCombo','mute-guard',phase..' '..source);return
            end
            if not existing then existing={ability=ab,edits={},wasActive=active==true};attackLeases[id]=existing end
            for _,e in ipairs(edits) do existing.edits[#existing.edits+1]=e end
            trace('ShaqiCombo','native-muted',phase..' '..source)
        elseif why~='no-matching-voice-action' then
            trace('ShaqiCombo','voice-scan-kept',why);return
        end
        combo.handled=combo.handled or {}
        combo.handled[tid]=true
        if phase=='Main' then combo.mainConfirmed=true end
        if not combo.played and phase=='Main' then
            combo.played=true
            local manager=findVoiceManager(pl)
            if valid(manager) then s.manager=manager end
            local played,reason=previewStart(s,pl,t,'ShaqiCombo',combo.sound)
            trace('ShaqiCombo',played and 'queued' or 'silence-only',reason or source)
        end
        return true
    end
    prepareShaqi=function(s,pl,t,ab)
        -- The cooked heavy branch broadcasts before Do Play Heavy Attack Timeline.
        -- Resolve the invoking ability's own Main here, not only at the native timeline hook.
        local path=objpath(ab)
        if not path then return end
        -- ZiE25: preflight only the private fan VO; Main remains the sole playback path.
        if objpath(ab:GetClass())=='/PBZCombatAsset/ActorData/Players/Hun/Abilities/ZiMingJian/New/GA_Hun_ZiMingJian_New_DB.GA_Hun_ZiMingJian_New_DB_C' then
            local function fan(tl)
                if shaOwned(tl,ab) and shaPhase(tl)=='Summon_TieSan' then
                    handleShaqi(s,pl,t,ab,tl,'Summon_TieSan','instance-fan')
                end
            end
            for _,suffix in ipairs({'.Summon_TieSan',':Summon_TieSan'}) do
                pcall(function() fan(StaticFindObject(path..suffix)) end)
            end
            pcall(function()
                local list=ab:GetPropertyValue('AbilityTimelines')
                if list and #list<=64 then for i=1,#list do fan(list[i]) end end
            end)
        end
        local candidates={}
        local function offer(tl)
            if shaOwned(tl,ab) and shaPhase(tl)=='Main' then candidates[tl:GetAddress()]=tl end
        end
        for _,suffix in ipairs({'.Main',':Main'}) do pcall(function() offer(StaticFindObject(path..suffix)) end) end
        pcall(function() offer(ab:GetPropertyValue('Main')) end)
        pcall(function()
            local list=ab:GetPropertyValue('AbilityTimelines')
            if list and #list<=16 then for i=1,#list do offer(list[i]) end end
        end)
        local _,tl=next(candidates)
        if not tl then trace('ShaqiCombo','instance-main-not-resolved',path);return end
        if next(candidates,tl:GetAddress()) then trace('ShaqiCombo','instance-main-ambiguous',path);return end
        handleShaqi(s,pl,t,ab,tl,'Main',s.shaCombo.debitBacked and 'paid-instance-main' or 'unpaid-instance-main')
    end
    CombatVoice.shaqiTask=protect(function(ability,timeline)
        local ab,tl=safeObject(ability),safeObject(timeline)
        if not valid(ab) or not valid(tl) then return end
        local pl=pawn()
        if not valid(pl) or not same(ab:GetAvatarActorFromActorInfo(),pl) then return end
        local s,t=gameplayState(pl)
        if not s or not s.shaCombo or not same(s.shaCombo.ability,ab) then return end
        handleShaqi(s,pl,t,ab,tl,shaPhase(tl),'task-timeline')
    end)

    -- FModel: exact Main action, event pair and ownership; never clear a template.
    CombatVoice.lieVoiceSpec={
        E={leaf='GA_GlobalActionAbility_LieZhan_C_C',
           class='/PBZCombatAsset/ActorData/Players/Hun/Abilities/LongBlade/GlobalAbilities/GA_GlobalActionAbility_LieZhan_C.GA_GlobalActionAbility_LieZhan_C_C',
           event=VOICE_BRANCH..'sfx_combat_vo_hun_zhongzhuan_01.sfx_combat_vo_hun_zhongzhuan_01'},
        F={leaf='GA_GlobalActionAbility_LieZhan_CB_C',
           class='/PBZCombatAsset/ActorData/Players/Hun/Abilities/LongBlade/GlobalAbilities/GA_GlobalActionAbility_LieZhan_CB.GA_GlobalActionAbility_LieZhan_CB_C',
           event=VOICE_BRANCH..'sfx_combat_vo_hun_shouzhao_tangblade.sfx_combat_vo_hun_shouzhao_tangblade'},
    }
    function CombatVoice.lieArm(x,pl,stage,ab,tl)
        local q=CombatVoice.lieVoiceSpec[stage]
        if not x or not same(x.pawn,pl) or not same(pl:GetWorld(),x.world) then return end
        x.lieVoice=x.lieVoice or {}
        local r=x.lieVoice[stage]
        if r and same(r.ability,ab) then return r end
        if r or not valid(ab) or objpath(ab:GetClass())~=q.class or
            not same(ab:GetAvatarActorFromActorInfo(),pl) or readAbilityActive(ab)~=true then return end
        local vid,controller,profile=activeVoice(pl)
        if not Bridge.isAdapter(vid) or not valid(profile) or voiceWritesDisabled then return end
        local sound=choosePackSound(profile,'Attack')
        if objpath(sound)~=Bridge.asset('C','Attack',vid) then return end
        local found={}
        local function add(o)
            if shaOwned(o,ab) and shaPhase(o)=='Main' then found[o:GetAddress()]=o end
        end
        add(tl)
        local path=objpath(ab)
        if path then
            for _,suffix in ipairs({'.Main',':Main'}) do pcall(function() add(StaticFindObject(path..suffix)) end) end
        end
        pcall(function() add(ab:GetPropertyValue('Main')) end)
        pcall(function()
            local list=ab:GetPropertyValue('AbilityTimelines')
            if list and #list<=16 then for i=1,#list do add(list[i]) end end
        end)
        local id,main=next(found)
        if not main or next(found,id) then return end
        local dst=ab:GetAddress()
        if attackLeases[dst] then return end
        local n=0;for _ in pairs(attackLeases) do n=n+1 end
        if n>=16 then return end
        local edits=selectLiveVoiceActions(main,{gaa_playsound_c_2=q.event},true)
        if not edits or #edits~=1 then return end
        local action=edits[1].action
        if (objpath(action) or ''):match('[^.:]+$')~='GAA_PlaySound_C_2' or
           audioPath(edits[1].original)~=q.event then return end
        if not clearEdits(edits) then return end
        attackLeases[dst]={ability=ab,edits=edits,wasActive=true}
        r={ability=ab,sound=sound,controller=controller,profile=profile}
        x.lieVoice[stage]=r
        trace('LieZhan',stage..'-native-muted',q.event)
        return r
    end
    function CombatVoice.lieFromMontage(x,pl,path,pos)
        if not x or not path or not finite(pos) then return end
        local base='/HuaShira/Animation/Hero/Hun/SH_Sources/LongBlade/'
        local a='Hun_LongBlade_SwiftExecution_A_Montage'
        local b='Hun_LongBlade_SwiftExecution_B_Montage'
        local stage=(path==base..a..'.'..a and pos>=0 and pos<.47 and not x.cast and 'E') or
            (path==base..b..'.'..b and pos>=0 and pos<1.08 and x.cast and 'F')
        if not stage or (x.lieVoice and x.lieVoice[stage]) then return end
        local list=FindAllOf(CombatVoice.lieVoiceSpec[stage].leaf)
        if not list or #list>24 then return end
        local candidate
        for _,ab in ipairs(list) do
            if valid(ab) and same(ab:GetAvatarActorFromActorInfo(),pl) and readAbilityActive(ab)==true then
                if candidate then return end
                candidate=ab
            end
        end
        if candidate then CombatVoice.lieArm(x,pl,stage,candidate) end
    end
    function CombatVoice.liePlay(x,pl,stage)
        local r=x and x.lieVoice and x.lieVoice[stage]
        if not r or r.attempted or not x.cast or not same(x.pawn,pl) or not same(x.world,pl:GetWorld()) then return end
        local s,t=gameplayState(pl)
        if not s or t<x.cast or t-x.cast>2.5 then return end
        local vid,c,profile=activeVoice(pl)
        if not Bridge.isAdapter(vid) or not same(profile,r.profile) or not same(c,r.controller) then return end
        r.attempted=true
        local reason=(stage=='E' and 'LieZhanE' or 'LieZhanF')
        local ok,why=previewStart(s,pl,t,'Attack',r.sound,reason)
        trace('LieZhan',stage..(ok and '-queued' or '-silence-only'),why)
    end

    local motionPaths={
        Dodge='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C',
        PerfectDodge='/PBZDeflectSystem/Abilities/BP_PlayerPerfectDodge_Base.BP_PlayerPerfectDodge_Base_C',
        Execution='/PBZCombatAsset/Prototypes/Abilities/Base/Execution/PBZ_CombatExecutionAbilityBase.PBZ_CombatExecutionAbilityBase_C',
    }
    local dodgeNames={
        Roll_F=true,Roll_B=true,Roll_L=true,Roll_R=true,
        Forward=true,Backward=true,Leftward=true,Rightward=true,NonRot=true,
    }
    local perfectNames={RS_1=true,RS_2=true,RS_3=true,LS_1=true,JumpKick=true,HighJumpAttack=true,Grenades=true}
    local specialDefenseRoutes = {
        ['/PBZCombatAsset/ActorData/Players/Hun/Abilities/Common/GA_Hun_PerfectDodge_TroopKick_Red.GA_Hun_PerfectDodge_TroopKick_Red_C'] = { Main = 'RedDodge' },
        ['/PBZCombatAsset/ActorData/Players/Hun/Abilities/ShachiAbility/TieKuangQuanTao/GA_TieKuangQuanTao_GuardPoint.GA_TieKuangQuanTao_GuardPoint_C'] = { Couter = 'IronFistCounter' },
        ['/PBZCombatAsset/ActorData/Players/Hun/Abilities/DualHook/Default/GA_Hun_DualHook_GEx.GA_Hun_DualHook_GEx_C'] = { GrabSuccess = 'DualHookGrab' },
    }
    local function handleMotionVoice(s,pl,t,ab,tl,phase)
        local mode
        local classRoutes = specialDefenseRoutes[objpath(ab:GetClass())]
        local specialDefense = classRoutes and classRoutes[phase]
        if phase == 'ExecutionTimeline' then mode = 'Execution'
        elseif specialDefense or perfectNames[phase] then mode = 'PerfectDodge'
        elseif dodgeNames[phase] then mode = 'Dodge'
        else return false end
        if not specialDefense then
            local class = StaticFindObject(motionPaths[mode])
            if not valid(class) or ab:IsA(class) ~= true then return false end
        end
        local vid,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(vid) or not valid(profile) then return true end
        local sound=choosePackSound(profile,mode)
        local leaf=CombatVoice.cue(profile,mode)
        if objpath(sound)~=leaf then trace('PackMotion','pool-missing',mode);return true end
        local id=ab:GetAddress()
        s.motionSeen=s.motionSeen or {}
        if not s.motionPrune or t-s.motionPrune>=4 then
            for k,v in pairs(s.motionSeen) do if t-v>4 then s.motionSeen[k]=nil end end
            s.motionPrune=t
        end
        if s.motionSeen[id] and t-s.motionSeen[id]<.45 then return true end
        s.motionSeen[id]=t
        if mode == 'Execution' or mode == 'Dodge' or specialDefense then
            trace('PackMotion','gameplay-event',specialDefense or mode)
            playPackEvent(s,pl,t,mode,profile,specialDefense)
            return true
        end
        local edits,why=selectLiveVoiceActions(tl,nil,true)
        if edits then
            local leaseEntry=attackLeases[id]
            local active=readAbilityActive(ab)
            local count=0;for _ in pairs(attackLeases) do count=count+1 end
            if voiceWritesDisabled or active~=true or (not leaseEntry and count>=16) or
                (leaseEntry and #leaseEntry.edits+#edits>64) or not clearEdits(edits) then
                trace('PackMotion','native-kept-restore-guard',mode);return true
            end
            if not leaseEntry then leaseEntry={ability=ab,edits={},wasActive=true};attackLeases[id]=leaseEntry end
            for _,e in ipairs(edits) do leaseEntry.edits[#leaseEntry.edits+1]=e end
            trace('PackMotion','native-muted',mode)
        elseif why~='no-matching-voice-action' then
            trace('PackMotion','native-kept',mode..' '..tostring(why));return true
        end
        playPackEvent(s,pl,t,mode,profile)
        return true
    end
    local medicineRoot='/Game/PBZContent/Blueprint/Item/Ability/Medicine/'
    local medicineClasses={
        medicineRoot..'GA_Medicine_Base.GA_Medicine_Base_C',
        medicineRoot..'GA_Medicine_Additive_Base.GA_Medicine_Additive_Base_C',
    }
    local medicinePhases={
        Use_Common=true,Use_Continuous=true,Use_SnakeDual=true,Use_DoubleBlade=true,
        Use_LongBlade=true,Use_TangBlade=true,Use_Unarmed=true,
    }
    local function observeMedicineTimeline(s,t,ab,phase,abilityPath)
        if not medicinePhases[phase] or abilityPath:sub(1,#medicineRoot)~=medicineRoot then return end
        for _,path in ipairs(medicineClasses) do
            local class=StaticFindObject(path)
            if valid(class) and ab:IsA(class) then
                s.medicine={ability=ab,phase=phase,at=t}
                return
            end
        end
    end
    local function observeMedicineUse(_,target,tagRef)
        if not tagRef or tagname(tagRef:get())~='GameplayEvent.UseItem' then return end
        local pl=pawn()
        if not same(safeObject(target),pl) then return end
        local s,t=gameplayState(pl)
        local use=s and s.medicine
        if not use or use.expires or t-use.at>5 or not valid(use.ability) then return end
        local attr=exactAttribute(pl)
        local hp,max
        if valid(attr) then hp,max=readField(attr,'Health'),readField(attr,'Health_Max') end
        if not hp or not max or max<=0 or hp<=0 or hp>max then return end
        use.attr,use.hp,use.max,use.expires=attr,hp,max,t+3
        trace('PackMedicine','use-item',use.phase..' '..tostring(objpath(use.ability:GetClass())))
    end
    local function playMedicineVoice(s,pl,t)
        local voiceId,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) or not valid(profile) then return end
        local expected=Bridge.asset('C','Healed',voiceId)
        local normal=choosePackSound(profile,'Medicine')
        if CombatVoice.readVoicePool(profile,'Medicine')==nil then
            normal=choosePackSound(profile,'MedicineR')
            local alternate=choosePackSound(profile,'MedicineT')
            if objpath(alternate)~=expected then normal=nil end
        end
        if objpath(normal)~=expected then
            trace('PackMedicine','shared-pool-unavailable')
            return
        end
        local played,why=previewStart(s,pl,t,'Healed',normal)
        if not played then trace('PackMedicine','voice-not-queued',tostring(why));return end
        local manager=findVoiceManager(pl)
        if valid(manager) then s.manager=manager end
    end
    local function observeMedicineHealth(s,pl,t,attr,hp,max)
        local use=s.medicine
        if not use then return end
        if not use.expires then
            if t-use.at>5 then s.medicine=nil end
            return
        end
        if t>use.expires or not same(attr,use.attr) or max~=use.max or not hp or hp<=0 then
            s.medicine=nil
            return
        end
        if hp>use.hp+.001 then
            trace('PackMedicine','hp-increased-after-use',string.format('%s %.2f -> %.2f / %.2f',use.phase,use.hp,hp,max))
            s.medicine=nil
            playMedicineVoice(s,pl,t)
        end
    end
    function CombatVoice.observeShadowAttack(s,pl,t,ab,tl,rule,profile)
        if not rule or not valid(profile) or readAbilityActive(ab)~=true then return end
        local sound=choosePackSound(profile,'Attack')
        local cue=CombatVoice.cue(profile,'Attack')
        if objpath(sound)~=cue then
            trace('PackShadow','pool-missing-or-unmapped');return
        end
        local id=ab:GetAddress()
        local att=s.attackReceipts[id]
        if not att or not same(att.ability,ab) then att={ability=ab,at=t};s.attackReceipts[id]=att end
        if rule.mode=='launch' then
            -- A charge is not a shot. Require this cast's original charge voice
            -- to have been covered, then use the successful launch as the trigger.
            if not att.shadowPrepared then return end
        else
            local edits,why=selectLiveVoiceActions(tl,rule.events,true)
            if not edits then
                if why~='no-matching-voice-action' then trace('PackShadow','native-kept',why) end
                return
            end
            local x=attackLeases[id]
            local count=0;for _ in pairs(attackLeases) do count=count+1 end
            if voiceWritesDisabled or (not x and count>=16) or
                (x and (not same(x.ability,ab) or #x.edits+#edits>64)) or not clearEdits(edits) then
                trace('PackShadow','native-kept','restore-guard');return
            end
            if not x then x={ability=ab,edits={},wasActive=true};attackLeases[id]=x end
            for _,e in ipairs(edits) do x.edits[#x.edits+1]=e end
            trace('PackShadow','native-muted',objpath(ab:GetClass())..' '..rule.mode)
            if rule.mode=='prepare' then att.shadowPrepared=true;return end
            if rule.mode=='mute' then return end
        end
        if not att.shadowAttempted then
            att.shadowAttempted=true
            playPackEvent(s,pl,t,'Attack',profile,nil,sound)
        end
    end
    CombatVoice.gapAbilityClass='/PBZCombatAsset/ActorData/Players/Hun/Abilities/GameplayBlocker/GA_GrapplingHook_Old.GA_GrapplingHook_Old_C'
    CombatVoice.gapTaskTimeline=protect(function(_,abilityRef,_,timelineRef)
        -- Cooked factory args: owning ability, task name, timeline. Observe input only.
        local ab=safeObject(abilityRef)
        if not valid(ab) or objpath(ab:GetClass())~=CombatVoice.gapAbilityClass then return end
        local pl=pawn()
        if not valid(pl) or not same(ab:GetAvatarActorFromActorInfo(),pl) then return end
        local voiceId,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) then return end
        local tl=safeObject(timelineRef)
        if not valid(tl) or objpath(tl:GetClass())~=TIMELINE_CLASS then
            trace('GapRoute','task-timeline-unreadable');return
        end
        local phase=(objpath(tl) or ''):match('[:%.]([^:%.]+)$')
        local route=CombatVoice.shadowVoice[CombatVoice.gapAbilityClass:lower()]
        local rule=route and route[phase]
        if not rule or (rule.mode~='mute' and rule.mode~='play') then return end
        if not same(tl:GetOuter(),ab) then
            trace('GapRoute','task-shared-timeline-kept',phase);return
        end
        trace('GapRoute','task-owned-timeline',phase)
        local s,t=gameplayState(pl)
        if not s then return end
        CombatVoice.maintainLease()
        CombatVoice.observeShadowAttack(s,pl,t,ab,tl,rule,profile)
    end)
    function CombatVoice.timeline(ctx,at)
        local ab,tl=safeObject(ctx),safeObject(at)
        if not valid(ab) or not valid(tl) then return end
        CombatVoice.chiRenDiag('direct',ab,tl)
        local phase=(objpath(tl) or ''):match('[:%.]([^:%.]+)$')
        if not phase then return end
        if objpath(tl:GetClass())~=TIMELINE_CLASS then return end
        local pl=pawn()
        if not valid(pl) or not same(ab:GetAvatarActorFromActorInfo(),pl) then return end
        local s,t=gameplayState(pl)
        if not s then return end
        local abilityClass = objpath(ab:GetClass()) or ''
        local classLower = abilityClass:lower()
        if not same(tl:GetOuter(),ab) then
            if s.shaCombo and same(s.shaCombo.ability,ab) then trace('ShaqiCombo','shared-timeline-kept',phase) end
            if s.attackReceipts[ab:GetAddress()] then trace('PackReplace','attack-shared-timeline',objpath(ab:GetClass())) end
            return
        end
        observeMedicineTimeline(s,t,ab,phase,abilityClass)
        CombatVoice.maintainLease()
        -- PJ17: PoJun charged thrust only; never mute this shared Wwise event globally.
        if phase=='Normal_Out_Strong' and abilityClass=='/PBZCombatAsset/ActorData/Players/Hun/Abilities/PoJun/GA_Hun_PoJun_DB.GA_Hun_PoJun_DB_C' then
            local id=ab:GetAddress()
            local vid,_,profile=activeVoice(pl)
            if not Bridge.isAdapter(vid) or not valid(profile) or voiceWritesDisabled or readAbilityActive(ab)~=true then
                trace('PoJunVoice','native-kept','inactive-or-guard');return
            end
            local key='sfx_combat_vo_hun_shouzhao_longblade'
            local path=VOICE_BRANCH..key..'.'..key
            local edits,why=selectLiveVoiceActions(tl,{gaa_playsound_c_2=path},true)
            if not edits or #edits~=1 or (objpath(edits[1].action) or ''):match('[^.:]+$')~='GAA_PlaySound_C_2'
                or audioPath(edits[1].original)~=path then
                trace('PoJunVoice','native-kept',why);return
            end
            local x=attackLeases[id]
            local n=0;for _ in pairs(attackLeases) do n=n+1 end
            if (not x and n>=16) or (x and (x.retry or not same(x.ability,ab) or #x.edits>=64))
                or not clearEdits(edits) then trace('PoJunVoice','native-kept','restore-guard');return end
            if not x then x={ability=ab,edits={}};attackLeases[id]=x end
            x.wasActive=true
            x.edits[#x.edits+1]=edits[1]
            trace('PoJunVoice','native-muted',phase..' '..key)
            if not x.poJunRequested then
                x.poJunRequested=true
                local played=playPackEvent(s,pl,t,'Attack',profile)
                trace('PoJunVoice',played and 'attack-queued' or 'attack-skipped',phase)
            end
            return
        end
        if s.shaCombo and same(s.shaCombo.ability,ab) then
            handleShaqi(s,pl,t,ab,tl,phase,'timeline-hook')
            return
        end
        if handleMotionVoice(s,pl,t,ab,tl,phase) then return end
        local shadow=CombatVoice.shadowVoice[classLower]
        if shadow then
            local voiceId,_,profile=activeVoice(pl)
            if Bridge.isAdapter(voiceId) then CombatVoice.observeShadowAttack(s,pl,t,ab,tl,shadow[phase],profile);return end
        end
        local route=routeFor(ab)
        if handleLight(s,pl,t,ab,tl,phase,route) then return end
        if phase~='Main' and phase~='Exit' and not additionalUltimatePhases[phase] then return end
        if route and route.kind=='Attack' and phase=='Main' and Bridge.isAdapter(activeVoice(pl)) then
            trace('PackReplace','attack-local-main',objpath(ab:GetClass()))
        end
        if additionalUltimatePhases[phase] and (not route or route.kind~='Ultimate' or not route[phase] or not Bridge.isAdapter(activeVoice(pl))) then return end
        if route and Bridge.isAdapter(activeVoice(pl)) then
            local field=route.kind=='Attack' and 'packActiveAttack' or 'ultimate'
            local pending=s[field]
            if not pending or not same(pending.ability,ab) then
                -- A runtime Main owned by the local attack is positive execution evidence.
                -- For C, accept an owned active ultimate Main without a charge change.
                if phase=='Main' and route.kind=='Attack' then
                    dispatch(s,pl,t,'Attack',ab)
                elseif phase=='Main' and route.kind=='Ultimate' and readAbilityActive(ab)==true and CombatVoice.castOnce(s,ab) then
                    trace('PackReplace','active-main',objpath(ab:GetClass()))
                    dispatch(s,pl,t,'Ultimate',ab)
                end
            end
        end
        local attack=s.packActiveAttack
        local u=attack and same(attack.ability,ab) and attack or s.ultimate
        if not u or not same(u.ability,ab) then
            if phase=='Main' and route then trace('PackReplace','no-pending-route',route.kind..' '..tostring(objpath(ab:GetClass()))) end
            return
        end
        if u.packActive then
            local voiceId,c,p=activeVoice(current.pawn)
            local m=findVoiceManager(current.pawn)
            if not Bridge.isAdapter(voiceId) or not same(c,u.controller) or not same(p,u.profile) or not same(m,u.manager) then
                releaseVoiceLease('policy-changed')
                if current.previewUntil then CombatVoice.previewStop();current.previewUntil=nil end
                current.ultimate=nil;current.packActiveAttack=nil
                return
            end
            if voiceWritesDisabled or u.blocked or u.visited[phase] then return end
            if lease and not same(lease.ability,ab) then
                trace('PackReplace','other-ability-lease',u.kind..' '..phase);return
            end
            local allowed=u.route[phase]
            if not allowed or not next(allowed) then return end
            u.visited[phase]=true
            local edits,why=selectLiveVoiceActions(tl,allowed)
            if not edits then u.blocked=true;trace('PackReplace',why,u.kind..' '..phase);return end
            if not clearEdits(edits) then u.blocked=true;trace('PackReplace','clear-rejected',phase);return end
            if not lease then lease={ability=ab,manager=u.manager,edits=edits,packActive=true,kind=u.kind,wasActive=readAbilityActive(ab)==true,exitMuted=false}
            else for _,item in ipairs(edits) do lease.edits[#lease.edits+1]=item end end
            trace('PackReplace','native-muted',u.kind..' '..phase)
            if not u.submitted then
                u.submitted=true
                local playback,wait,skip=permit(s,pl,t,u.kind,true,u.controller)
                if not playback then trace('PackReplace','attack-not-scheduled',skip or 'policy');return end
                local ok,submitted,why=pcall(previewStart,current,current.pawn,clock,u.kind,u.sound)
                if ok and submitted then
                    if wait then current.cooldown[u.kind]=clock+wait;current.globalUntil=clock+.65 end
                else trace('PackReplace','silence-only',ok and (why or 'player-busy') or 'request-error') end
            end
            return
        end
        if phase=='Main' and u.seenMain then return end
        if phase=='Exit' and (not lease or lease.exitMuted or not same(lease.ability,ab)) then return end
        if phase=='Main' then
            u.seenMain=true
            local baseClass=StaticFindObject(CombatArtBase)
            if not valid(baseClass) or ab:IsA(baseClass)~=true then
                trace('CombatVoice','native-kept-no-owner-end-hook','Ultimate');return
            end
            if voiceWritesDisabled or lease or not hooked[C1_END] or not valid(u.handle) or u.handle:IsPlaying()~=true then
                trace('CombatVoice','native-kept-no-play-confirmation','Ultimate');return
            end
        end
        local edits,why=selectLiveVoiceActions(tl)
        if not edits then trace('CombatVoice',why,phase);return end
        if not clearEdits(edits) then trace('CombatVoice','clear-rejected',phase);return end
        if phase=='Main' then lease={ability=ab,manager=u.manager,edits=edits,exitMuted=false}
        else for _,item in ipairs(edits) do lease.edits[#lease.edits+1]=item end;lease.exitMuted=true end
        trace('CombatVoice','native-suppressed',phase)
    end
    function CombatVoice.stop(ctx)
        CombatVoice.disarmNativeHurt()
        local sender=safeObject(ctx)
        if lease and same(sender,lease.manager) then releaseVoiceLease('manager-stop') end
        if same(sender,current.manager) then restoreAllAttack() end
        if not same(sender,current.manager) then return end
        if valid(current.audio) then current.audio:Stop() end
        if current.previewUntil then CombatVoice.previewStop();current.previewUntil=nil end
        current.audio=nil;current.ultimate=nil;current.packActiveAttack=nil;current.bellPending=nil;current.manager=nil
        current.castAbility=nil;current.hurtQueue=nil;current.shaDebit=nil;current.shaCombo=nil;current.bellStrike=nil;current.attackReceipts={}
    end
    function CombatVoice.endAttack(ctx)
        local ab=safeObject(ctx)
        finishVoiceLease(ctx)
        if valid(ab) then
            local id=ab:GetAddress()
            restoreAttack(id);if current.attackReceipts then current.attackReceipts[id]=nil end
        end
        if current.shaCombo and same(ab,current.shaCombo.ability) then current.shaCombo=nil end
        if current.packActiveAttack and same(ab,current.packActiveAttack.ability) then current.packActiveAttack=nil end
        if valid(ab) and current.attackActive then current.attackActive[ab:GetAddress()]=nil end
    end
    function CombatVoice.endUltimate(ctx)
        local ab=safeObject(ctx)
        if current.ultimate and same(ab,current.ultimate.ability) then current.ultimate=nil end
        if same(ab,current.castAbility) then current.castAbility=nil end
    end
    function CombatVoice.onLight(ctx)
        local ab=safeObject(ctx)
        local pl=pawn()
        if not valid(ab) or not valid(pl) or not same(ab:GetAvatarActorFromActorInfo(),pl) or not Bridge.isAdapter(activeVoice(pl)) then return end
        local s,t=gameplayState(pl)
        if s then prepareLight(s,pl,t,ab,routeFor(ab),false) end
    end
    function CombatVoice.onSwitch(ctx)
        local ab=safeObject(ctx)
        local pl=pawn()
        if not valid(ab) or not isSwitch(ab) or not valid(pl) or not same(ab:GetAvatarActorFromActorInfo(),pl) or not Bridge.isAdapter(activeVoice(pl)) then return end
        local s,t=gameplayState(pl)
        if not s then return end
        local key=ab:GetAddress()
        local x=s.attackReceipts[key]
        if not x or not same(x.ability,ab) or t-x.at>3 then
            x={ability=ab,at=t,attempted=false};s.attackReceipts[key]=x
        end
        prepareLight(s,pl,t,ab,nil,false)
        playCommittedLight(s,pl,t,ab,x,'switch-attack-queued')
    end
    -- BellGap8: compare the previous menu exit with the strike, not the delayed UI.
    function CombatVoice.bellStamp(pl)
        local ok,v=pcall(function() return H.GetGameplayStatics():GetRealTimeSeconds(pl) end)
        if ok and finite(v) then return v end
        return now(pl)
    end
    function CombatVoice.bellQuiet(s,pl,ring)
        local dt=s.restExitAt and ring.at and (ring.at-s.restExitAt)
        if dt and dt>=0 then
            trace('PackAdd','bell-return-gap',string.format('%.3fs %s',dt,dt<8 and 'skip' or 'allow'))
            return dt<8
        end
        return false
    end
    function CombatVoice.bellEnter(ctx,actor)
        local bellActor,who=safeObject(ctx),safeObject(actor)
        local pl=pawn()
        if not same(who,pl) or not valid(bellActor) or not same(bellActor:GetWorld(),pl:GetWorld()) then return end
        local s,t=gameplayState(pl)
        if s and Bridge.isAdapter(activeVoice(pl)) then
            bellSeq=bellSeq+1;s.bellPending={actor=bellActor,time=t,seq=bellSeq}
        end
    end
    local function bellInteractionIsLocal(pl,actor)
        local lib=StaticFindObject(INTERACTOR)
        if not valid(lib) then return false end
        local ok,owner=pcall(function()
            local ic=lib:GetInteractComponent(pl)
            return valid(ic) and ic:GetInteractingActor() or nil
        end)
        return ok and same(owner,actor)
    end
    function CombatVoice.bellApproach(ctx)
        local actor=safeObject(ctx)
        local pl=pawn()
        if not valid(actor) or not valid(pl) or not same(actor:GetWorld(),pl:GetWorld()) then return end
        local s,t=gameplayState(pl)
        if s and Bridge.isAdapter(activeVoice(pl)) and bellInteractionIsLocal(pl,actor) then
            bellSeq=bellSeq+1;s.bellPending={actor=actor,time=t,seq=bellSeq}
            trace('PackAdd','bell-approach-local')
        end
    end
    function CombatVoice.bellRing(ctx,source)
        local actor=safeObject(ctx)
        local pl=pawn()
        if not valid(actor) or not valid(pl) or not same(actor:GetWorld(),pl:GetWorld()) then return end
        local state,t=gameplayState(pl)
        if not state or not Bridge.isAdapter(activeVoice(pl)) then return end
        local pending=state.bellPending
        local fromPending=pending and same(pending.actor,actor) and t-pending.time<=10
        if not fromPending and not bellInteractionIsLocal(pl,actor) then
            trace('PackAdd','ring-owner-unconfirmed',source or 'ring');return
        end
        if state.lastRing and same(state.lastRing.actor,actor) then
            local elapsed=t-state.lastRing.time
            if elapsed<.35 or (elapsed<3 and state.lastRing.source~=source and not fromPending) then return end
        end
        bellSeq=bellSeq+1
        state.lastRing={actor=actor,time=t,source=source}
        state.bellPending=nil
        state.bellStrike={at=CombatVoice.bellStamp(pl),actor=actor,expires=os.time()+8,minUiSeq=fromPending and pending.seq or bellSeq}
        trace('PackAdd','ring-confirmed',source or 'native')
    end
    function CombatVoice.playRest(s,pl,t)
        local voiceId,voiceCtl,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) or not valid(profile) then return false end
        local pool=profile:GetPropertyValue('BellRestPool')
        if not pool or #pool==0 then trace('PackAdd','bell-pool-empty');return false end
        local sound=objpath(pool[1])
        if sound~=Bridge.asset('C','Rest',voiceId) and
           sound~=Bridge.asset('W','Rest_01',voiceId) then
            trace('PackAdd','bell-asset-unmapped');return false
        end
        local clip=CombatVoice.mappedClip(sound,voiceId)
        if not clip and voiceId~=Bridge.adapter.id then return false end
        local token,why=previewRequest(clip and clip.key or Bridge.adapter.restKey,voiceCtl)
        if token then
            local m=findVoiceManager(pl)
            if valid(m) then s.manager=m end
            s.lastRest=t;s.previewUntil=t+(clip and clip.seconds or 3.47);s.previewEvent='BellRest'
            trace('PackAdd','bell-rest-queued',voiceId..' '..(clip and clip.key or Bridge.adapter.restKey))
            return true
        end
        trace('PackAdd','bell-rest-not-queued',why or 'unknown')
        return false
    end
    local function rememberBell(w)
        if not valid(w) then return end
        local key=w:GetAddress()
        if not bellWidgets[key] then bellWidgets[key]={widget=w} end
    end
    local hasBellNotify=false
    if type(NotifyOnNewObject)=='function' then
        hasBellNotify=pcall(NotifyOnNewObject,BELL_CLASS,protect(rememberBell))
    end
    local function ownsBell(w,pl,statics)
        local owner=w:GetOwningPlayerPawn()
        if valid(owner) then return same(owner,pl) end
        -- Shipped BellMenu instances can be owned by GameInstance, not PlayerPawn.
        local gi=statics:GetGameInstance(pl)
        if not valid(gi) or statics:GetNumLocalPlayerControllers(pl)~=1 then return false end
        local readWorld,wWorld=pcall(function() return w:GetWorld() end)
        if readWorld and valid(wWorld) and not same(wWorld,pl:GetWorld()) then return false end
        return same(w:GetOuter(),gi)
    end
    local function registerBellAnimationStrike(s,phase)
        if s.bellMontageMarked then return end
        s.bellMontageMarked=true
        if s.bellStrike and os.time()<=s.bellStrike.expires then return end
        bellSeq=bellSeq+1
        s.bellStrike={at=CombatVoice.bellStamp(s.pawn),expires=os.time()+8,minUiSeq=s.bellMontageStart or bellSeq}
        trace('PackAdd','ring-animation-confirmed',phase)
    end
    function CombatVoice.bellUiNotify(_,meshParam,animParam)
        local mesh,anim=safeObject(meshParam),safeObject(animParam)
        local pl=pawn()
        if not valid(pl) or not valid(mesh) or not same(mesh:GetOwner(),pl) then return end
        local path=objpath(anim)
        if path~=BELL_MONTAGE and path~=BELL_SEQUENCE then return end
        local s=gameplayState(pl)
        if s and Bridge.isAdapter(activeVoice(pl)) then registerBellAnimationStrike(s,'PushBellUI') end
    end
    local function observeLocalBellMontage(s,pl,packActive)
        if not packActive then s.bellMontageStart=nil;s.bellMontageMarked=nil;return end
        local ok,pos=pcall(function()
            local mesh=pl:GetPropertyValue('Mesh')
            local ai=valid(mesh) and mesh:GetAnimInstance() or nil
            if not valid(ai) then return end
            local mt=ai:GetCurrentActiveMontage()
            if objpath(mt)==BELL_MONTAGE then return ai:Montage_GetPosition(mt) end
        end)
        if not ok or type(pos)~='number' then s.bellMontageStart=nil;s.bellMontageMarked=nil;return end
        if not s.bellMontageStart or (s.bellMontagePos and pos<s.bellMontagePos-.4) then
            bellSeq=bellSeq+1;s.bellMontageStart=bellSeq;s.bellMontageMarked=nil
        end
        s.bellMontagePos=pos
        -- The exact mounted montage has PlayBellSound at 0.97612315s and PushBellUI at 2.6584578s.
        if pos>=.97612315 and pos<=3.5 then registerBellAnimationStrike(s,'montage-strike-crossed') end
    end
    local lowHealthEnter, lowHealthReset = .30, .35
    local function observeLowHealth(s,pl,t,packActive,attr,hp,max)
        if not packActive or not valid(attr) then s.lowHealth=nil;return end
        if not hp or not max or max<=0 or hp<=0 or hp>max then s.lowHealth=nil;return end
        local ratio=hp/max
        local h=s.lowHealth
        if not h or not same(h.attr,attr) or max~=h.max then
            s.lowHealth={attr=attr,max=max,armed=ratio>lowHealthEnter}
            return
        end
        if ratio>=lowHealthReset then h.armed=true end
        if h.armed and ratio<=lowHealthEnter then
            h.armed=false
            h.pendingUntil=t+2
            trace('PackHealth','low-health-crossed',string.format('%.1f%%',ratio*100))
        end
        if ratio>lowHealthEnter then h.pendingUntil=nil end
        if not h.pendingUntil then return end
        if t>h.pendingUntil then h.pendingUntil=nil;trace('PackHealth','low-health-expired');return end
        if (s.previewUntil and t<s.previewUntil) or (valid(s.audio) and s.audio:IsPlaying()==true) then return end
        local voiceId,voiceCtl,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) or not valid(profile) then return end
        local pool=CombatVoice.readVoicePool(profile,'LowHealth')
        local mapped
        if pool~=nil then
            local sound=choosePackSound(profile,'LowHealth')
            local name=CombatVoice.cue(profile,'LowHealth')
            if objpath(sound)~=name then
                h.pendingUntil=nil
                return
            end
            mapped=CombatVoice.mappedClip(objpath(sound),voiceId)
        end
        if not mapped and voiceId~=Bridge.adapter.id then return end
        local token=previewRequest(mapped and mapped.key or Bridge.adapter.lowHealthKey,voiceCtl)
        if token then
            h.pendingUntil=nil
            s.previewUntil=t+(mapped and mapped.seconds or 3.14)
            s.previewEvent='LowHealth'
            trace('PackHealth','low-health-queued',voiceId..' '..(mapped and mapped.key or Bridge.adapter.lowHealthKey))
        end
    end
    local function observeDeath(s,pl,t,packActive,profile)
        if not packActive then s.deathObservation=nil;return end
        local lib=StaticFindObject(ASC_LIBRARY)
        if not valid(lib) then s.deathObservation=nil;return end
        local asc=lib:GetAbilitySystemComponent(pl)
        if not valid(asc) then s.deathObservation=nil;return end
        local ok,count=pcall(function()
            return asc:GetGameplayTagCount({TagName=FName('CharacterState.Dead')})
        end)
        if not ok or not finite(count) or count<0 then
            s.deathObservation=nil
            trace('PackDeath','tag-read-unavailable')
            return
        end
        local dead=count>0
        local previous=s.deathObservation
        s.deathObservation={asc=asc,dead=dead}
        if not dead then return end
        s.medicine=nil
        s.packActiveHurt=nil
        s.lowHealth=nil
        if not previous or not same(previous.asc,asc) or previous.dead then return true end
        trace('PackDeath','local-dead','CharacterState.Dead')
        if not valid(profile) then return true end
        local sound=choosePackSound(profile,'Death')
        if not valid(sound) then trace('PackDeath','pool-empty');return true end
        local played,why=previewStart(s,pl,t,'Death',sound)
        if not played then trace('PackDeath','voice-not-queued',tostring(why));return true end
        local manager=findVoiceManager(pl)
        if valid(manager) then s.manager=manager end
        return true
    end

    local hatredClass='/SGameAI/Tools/Hatred/BP_SGameHatredManagerComponent.BP_SGameHatredManagerComponent_C'
    local bossWidgetClasses={
        ['/Game/PBZContent/UI/InGame/Dead/W_BossDead.W_BossDead_C']='W_BossDead_C',
        ['/Game/PBZContent/UI/InGame/Dead/W_BossDead_Red.W_BossDead_Red_C']='W_BossDead_Red_C',
    }
    local function playLifecycleVoice(s,pl,t,profile,event)
        if not valid(profile) then return end
        local sound=choosePackSound(profile,event)
        if not valid(sound) then trace('PackLifecycle','pool-empty',event);return end
        local played,why=previewStart(s,pl,t,event,sound)
        if not played then trace('PackLifecycle','voice-not-queued',event..' '..tostring(why));return end
        local manager=findVoiceManager(pl)
        if valid(manager) then s.manager=manager end
    end
    local function observeCombatEntry(s,pl,t,profile)
        local c=StaticFindObject(hatredClass)
        if not valid(c) then s.hostileContact=nil;return end
        local component=pl:GetComponentByClass(c)
        if not valid(component) or not same(component:GetOwner(),pl) then s.hostileContact=nil;return end
        local list=component:GetPropertyValue('BeHatredList')
        if not list or #list>128 then s.hostileContact=nil;return end
        local hasEnemy=false
        for i=1,#list do
            local actor=list[i]
            if valid(actor) and not same(actor,pl) and same(actor:GetWorld(),s.world) then
                hasEnemy=true;break
            end
        end
        local previous=s.hostileContact
        s.hostileContact={component=component,active=hasEnemy}
        if previous and same(previous.component,component) and not previous.active and hasEnemy then
            trace('PackLifecycle','hostile-contact','BeHatredList')
            playLifecycleVoice(s,pl,t,profile,'CombatEntered')
        end
    end
    local function observeBossVictory(s,pl,t,profile)
        if s.nextBossWidgetSample and t<s.nextBossWidgetSample then return end
        s.nextBossWidgetSample=t+.45
        local statics=H.GetGameplayStatics()
        local active=false
        for path,short in pairs(bossWidgetClasses) do
            local widgets=FindAllOf(short) or {}
            if #widgets<=12 then
                for _,w in ipairs(widgets) do
                    if valid(w) and objpath(w:GetClass())==path and w:IsActivated()==true and ownsBell(w,pl,statics) then
                        active=true;break
                    end
                end
            end
            if active then break end
        end
        local wasActive=s.bossBannerActive
        s.bossBannerActive=active
        if wasActive==false and active then
            trace('PackLifecycle','boss-victory-banner','Zhan')
            playLifecycleVoice(s,pl,t,profile,'CombatVictory')
        end
    end


    local chestClass='/Game/PBZContent/Blueprint/Item/Device/BP_Chest.BP_Chest_C'
    local itemFlowClass='/Game/PBZContent/Blueprint/FlowGraph/FlowActor/BP_FlowInteractActor.BP_FlowInteractActor_C'
    local itemNodes={
        ['/Game/PBZContent/Blueprint/FlowGraph/FlowGraphNode/FromActor_LootItem.FromActor_LootItem_C']=true,
        ['/Game/PBZContent/Blueprint/FlowGraph/FlowGraphNode/FromActor_GetItems.FromActor_GetItems_C']=true,
        ['/Game/PBZContent/Blueprint/FlowGraph/FlowGraphNode/FromMemoryFlower_GetItem.FromMemoryFlower_GetItem_C']=true,
    }
    local function completeItemInteraction(s,pl,t,profile,actor,route)
        s.itemInteraction=nil
        local key=actor:GetAddress()
        s.completedItems=s.completedItems or {}
        local prior=s.completedItems[key]
        if prior and same(prior,actor) then return end
        s.completedItems[key]=actor
        trace('PackLifecycle','item-acquired',route)
        if route:sub(1,6)=='chest-' and ExecuteWithDelay and ExecuteInGameThread then
            local world=s.world
            local ticket=Life.epoch
            ExecuteWithDelay(3000,function()
                if ticket~=Life.epoch then return end
                ExecuteInGameThread(protect(function()
                    if ticket~=Life.epoch then return end
                    local player=pawn()
                    if not valid(player) or not same(player,pl) or not same(player:GetWorld(),world) then return end
                    local state,now=gameplayState(player)
                    if state~=s then return end
                    local voiceId,_,selectedProfile=activeVoice(player)
                    if not Bridge.isAdapter(voiceId) or not same(selectedProfile,profile) then return end
                    playLifecycleVoice(state,player,now,selectedProfile,'ChestOpened')
                end))
            end)
            return
        end
        playLifecycleVoice(s,pl,t,profile,'ChestOpened')
    end
    local function rememberItemInteraction(ctx,actorRef,chest)
        local actor,pl=safeObject(ctx),pawn()
        if not valid(actor) then return end
        local localActor=same(safeObject(actorRef),pl)
        if not localActor then return end
        local s,t=gameplayState(pl)
        if not s then return end
        local voiceId,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) then return end
        -- The interaction callback passes the exact local initiator.
        -- The receipt is scoped to that player and current game state.
        trace('PackItem','local-interact',chest and 'chest' or 'pickup')
        local wasClosed=chest and actor:GetPropertyValue('CurSwitchState')==false
        s.itemInteraction={actor=actor,chest=chest,expires=t+20,wasClosed=wasClosed}
        local early=s.earlyLoot
        if not chest and early and t<=early.expires and same(early.actor,actor) then
            s.earlyLoot=nil
            completeItemInteraction(s,pl,t,profile,actor,'pickup-reward-before-interact-return')
        end
    end
    local function observeOpenChest(s,pl,t,profile)
        local item=s.itemInteraction
        if not item then return end
        if t>item.expires or not valid(item.actor) then
            s.itemInteraction=nil
            s.earlyLoot=nil
        elseif item.chest and item.wasClosed and item.actor:GetPropertyValue('CurSwitchState')==true then
            completeItemInteraction(s,pl,t,profile,item.actor,'chest-switch-committed')
        end
    end
    local function observeChestCompletion(ctx)
        local chest,pl=safeObject(ctx),pawn()
        if not valid(chest) or objpath(chest:GetClass())~=chestClass then return end
        local s,t=gameplayState(pl)
        if not s or not same(chest:GetWorld(),s.world) then return end
        local voiceId,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) then return end
        trace('PackItem','chest-completion',tostring(chest:GetPropertyValue('CurSwitchState')))
        if chest:GetPropertyValue('CurSwitchState')~=true then return end
        local item=s.itemInteraction
        local localInteraction=item and item.chest and t<=item.expires and same(item.actor,chest)
        if localInteraction or same(chest:GetPropertyValue('InteractPlayer'),pl) then
            completeItemInteraction(s,pl,t,profile,chest,'chest-timeline-completed')
        end
    end
    local function observeChestSwitchSaved(ctx)
        local chest,pl=safeObject(ctx),pawn()
        if not valid(chest) or objpath(chest:GetClass())~=chestClass then return end
        local s,t=gameplayState(pl)
        local item=s and s.itemInteraction
        if not item or not item.chest or t>item.expires or not same(item.actor,chest) then return end
        local voiceId,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) then return end
        local opened=chest:GetPropertyValue('CurSwitchState')==true
        if opened then completeItemInteraction(s,pl,t,profile,chest,'chest-switch-saved') end
    end
    local function observeRecordedPickup(_,nodeRef,contextRef)
        local node,context=safeObject(nodeRef),safeObject(contextRef)
        if not same(node,context) then return end
        local class=objpath(node:GetClass())
        if not itemNodes[class] or class:find('FromActor_LootItem',1,true) then return end
        local actor=node:GetOwnerActor()
        local pl=pawn()
        if not valid(actor) or not valid(pl) then return end
        local s,t=gameplayState(pl)
        if not s then return end
        local item=s.itemInteraction
        local owns=item and not item.chest and t<=item.expires and same(item.actor,actor)
        if not owns then return end
        local voiceId,_,profile=activeVoice(pl)
        if Bridge.isAdapter(voiceId) then completeItemInteraction(s,pl,t,profile,actor,'pickup-reward-recorded') end
    end
    local function observeLootOutput(ctx,pinRef)
        local node=safeObject(ctx)
        if not valid(node) or not itemNodes[objpath(node:GetClass())] then return end
        local pin=pinRef and pinRef:get()
        local pinName=pin and pin.PinName and pin.PinName:ToString() or nil
        if pinName~='获得物品的瞬间' then return end
        local pl=pawn()
        local s,t=gameplayState(pl)
        if not s then return end
        local actor=node:GetOwnerActor()
        if not valid(actor) or not same(actor:GetWorld(),s.world) then return end
        local voiceId,_,profile=activeVoice(pl)
        if not Bridge.isAdapter(voiceId) then return end
        trace('PackItem','pickup-completion',objpath(node:GetClass()))
        local item=s.itemInteraction
        if item and not item.chest and t<=item.expires and same(actor,item.actor) then
            completeItemInteraction(s,pl,t,profile,actor,'pickup-reward-committed')
        else
            s.earlyLoot={actor=actor,expires=t+.75}
        end
    end
    local nearbyNpcClass='/Game/RenewalContent/Prototypes/Character/BP_RenewalNPC.BP_RenewalNPC_C'
    local nearbyEnter,nearbyExit,eliteScoutRange=2500,3000,5000
    local nearbySlots={Standard='01',Elite='02'}
    local function nearbyRank(actor,ascLibrary)
        local faction=actor:GetFactionComponent()
        if not valid(faction) or tagname(faction:GetCurrnetFaction())~='Faction.Enemy' then return end
        local asc=ascLibrary:GetAbilitySystemComponent(actor)
        if not valid(asc) then return end
        local function count(tag)
            return asc:GetGameplayTagCount({TagName=FName(tag)})
        end
        if count('CharacterState.Dead')~=0 or count('CharacterType.AI.Boss')~=0 then return end
        local std=count('CharacterType.Difficulty.Standard')
        local elite=count('CharacterType.Difficulty.Elite')
        if not finite(std) or not finite(elite) then return end
        if elite>0 and std==0 then return 'Elite' end
        if std>0 and elite==0 then return 'Standard' end
    end
    local function nearbyActor(value)
        local ok,isActor=pcall(valid,value)
        if ok and isActor then return value end
        return safeObject(value)
    end
    local function nearbyCandidates(s,pl,t,class)
        if s.nearbyRoster and t<s.nearbyRosterUntil then return s.nearbyRoster end
        local roster={}
        local function append(value)
            local actor=nearbyActor(value)
            if actor then roster[#roster+1]=actor end
        end
        local ok,size=pcall(function()
            local out={}
            H.GetGameplayStatics():GetAllActorsOfClass(pl,class,out)
            local actors=out.OutActors or out
            local count=#actors
            if type(actors)=='userdata' then
                actors:ForEach(function(_,value) append(value) end)
            else
                for i=1,count do append(actors[i]) end
            end
            return count
        end)
        if not ok or (size>0 and #roster==0) then
            trace('PackNearby','roster-fallback',ok and 'unreadable-actor-elements' or tostring(size))
            roster={}
            for _,value in ipairs(FindAllOf('BP_RenewalNPC_C') or {}) do append(value) end
        end
        s.nearbyRoster=roster
        s.nearbyRosterUntil=t+.9
        return roster
    end
    local function observeEnemiesNearby(s,pl,t,profile)
        if s.nextNearbyCheck and t<s.nextNearbyCheck then return end
        s.nextNearbyCheck=t+.25
        if not valid(profile) then return end
        local split=CombatVoice.readVoicePool(profile,'EnemyNearbyStandard')~=nil or
            CombatVoice.readVoicePool(profile,'EnemyNearbyElite')~=nil
        local sound=not split and choosePackSound(profile,'EnemyNearby') or nil
        local cue=CombatVoice.cue(profile,'EnemyNearby')
        if not split and objpath(sound)~=cue then return end
        local class=StaticFindObject(nearbyNpcClass)
        local ascLibrary=StaticFindObject(ASC_LIBRARY)
        if not valid(class) or not valid(ascLibrary) then return end
        local origin=pl:K2_GetActorLocation()
        if not origin or not finite(origin.X) or not finite(origin.Y) or not finite(origin.Z) then return end
        local actors=nearbyCandidates(s,pl,t,class)
        local present={}
        local hasElite=false
        local prior=s.nearbyActors or {}
        local window=s.nearbyPending
        local collectElite=not s.nearbyAnnounced and (not window or t<=window.finish)
        for _,actor in ipairs(actors) do
            if valid(actor) and not same(actor,pl) and same(actor:GetWorld(),s.world) then
                local id=actor:GetAddress()
                local p=actor:K2_GetActorLocation()
                if p and finite(p.X) and finite(p.Y) and finite(p.Z) then
                    local x,y,z=p.X-origin.X,p.Y-origin.Y,p.Z-origin.Z
                    local radius=prior[id] and same(prior[id],actor) and nearbyExit or nearbyEnter
                    local distanceSquared=x*x+y*y+z*z
                    local isNear=distanceSquared<=radius*radius
                    local canScoutElite=collectElite and distanceSquared<=eliteScoutRange*eliteScoutRange
                    if isNear or canScoutElite then
                        local ok,rank=pcall(nearbyRank,actor,ascLibrary)
                        if ok and rank then
                            if isNear then present[id]=actor end
                            if canScoutElite and rank=='Elite' then hasElite=true end
                        elseif not ok then
                            trace('PackNearby','rank-read-unavailable',tostring(rank))
                        end
                    end
                end
            end
        end
        s.nearbyActors=present
        if window and hasElite then window.elite=true end
        if not next(present) then
            if not window or t>=window.finish then
                s.nearbyPending=nil
                s.nearbyAnnounced=nil
            end
            return
        end
        if s.nearbyAnnounced then return end
        if not window then
            s.nearbyPending={finish=t+3,elite=hasElite}
            trace('PackNearby','scout-start',hasElite and 'Elite' or 'Standard')
            return
        end
        if t<window.finish then return end
        if not window.selected then
            window.selected=window.elite and 'Elite' or 'Standard'
            trace('PackNearby','scout-selected',window.selected)
        end
        if t>window.finish+3 then
            s.nearbyPending=nil
            s.nearbyAnnounced=true
            trace('PackNearby','scout-expired','voice-channel')
            return
        end
        if valid(s.audio) and s.audio:IsPlaying()==true then return end
        if split then
            local key=window.selected=='Elite' and 'EnemyNearbyElite' or 'EnemyNearbyStandard'
            sound=choosePackSound(profile,key)
            local name=CombatVoice.cue(profile,key)
            if objpath(sound)~=name then return end
        end
        local played,why=previewStart(s,pl,t,'EnemyNearby',sound,nil,nearbySlots[window.selected])
        if played then
            s.nearbyPending=nil
            s.nearbyAnnounced=true
            local manager=findVoiceManager(pl)
            if valid(manager) then s.manager=manager end
        elseif why~='player-busy' then
            trace('PackNearby','voice-not-queued',tostring(why))
        end
    end
    -- IdleVoice: exact notify only; no polling animation time or combat suppression.
    function CombatVoice.idleOwner(mesh,anim)
        local o={mesh=mesh,anim=anim}
        pcall(function()
            o.ai=mesh:GetAnimInstance()
            if not valid(o.ai) then return end
            o.mt=o.ai:GetCurrentActiveMontage()
            for _,mgr in ipairs(FindAllOf('BP_PBZ_CharacterIdleManager_C') or {}) do
                if valid(mgr) and same(mgr:GetPropertyValue('TargetAnim'),o.ai)
                   and same(mgr:GetPropertyValue('PlayingSequence'),anim) then
                    o.mgr=mgr
                    o.mt=mgr:GetPropertyValue('OwnedMontage')
                    break
                end
            end
        end)
        return o
    end
    function CombatVoice.fxSend(slot,key)
        local msg=readSmall(previewFile('ready'),96)
        if not msg then return false end
        local token,stamp=msg:match('^(%x+) (%d+)$')
        if not token or #token~=32 or math.abs(os.time()-tonumber(stamp))>1 then return false end
        local f=io.open(previewFile('fx'..slot),'wb')
        if not f then return false end
        CombatVoice.fxSeq=(CombatVoice.fxSeq or 0)+1
        local ok=f:write(('%s %d %d %s'):format(token,CombatVoice.fxSeq,os.time(),key))
        return f:close() and ok
    end
    function CombatVoice.fxStop()
        local o=CombatVoice.fxOwner
        if not o then return end
        for i in pairs(o.slots) do
            if CombatVoice.fxSend(i,'STOP') then o.slots[i]=nil end
        end
        if not next(o.slots) then CombatVoice.fxOwner=nil else o.stopping=true end
    end
    function CombatVoice.fxCheck()
        local o=CombatVoice.fxOwner
        if not o then return end
        if o.stopping or not valid(o.mgr) or not valid(o.mesh) or not valid(o.ai)
          or not same(o.mesh:GetAnimInstance(),o.ai) or not same(o.mgr:GetPropertyValue('PlayingSequence'),o.anim)
          or not same(o.mgr:GetPropertyValue('OwnedMontage'),o.mt) or not valid(o.mt)
          or not o.ai:Montage_IsPlaying(o.mt) then CombatVoice.fxStop() end
    end
    function CombatVoice.fxPlay(name,mesh,anim)
        local events=Bridge.fx[objpath(anim)]
        local row=events and events[name]
        if not row then return end
        local pl=pawn()
        local host
        for _,c in ipairs(FindAllOf('BP_ModUIController_C') or {}) do
            if isController(c,pl) and c:GetPropertyValue('MasterEnabled')==true then
                if host then return end
                host=c:GetPropertyValue('Host')
            end
        end
        if not valid(host) or not same(mesh:GetOwner(),host) or not same(mesh,host:GetPropertyValue('ReplacementMesh')) then return end
        local n=CombatVoice.idleOwner(mesh,anim)
        if not valid(n.mgr) or not valid(n.mt) or not n.ai:Montage_IsPlaying(n.mt) then return end
        local o=CombatVoice.fxOwner
        if o and (o.stopping or not same(o.mt,n.mt) or not same(o.mgr,n.mgr) or not same(o.anim,anim)) then
            CombatVoice.fxStop()
            if CombatVoice.fxOwner then return end
            o=nil
        end
        if not o then o=n;o.slots={};CombatVoice.fxOwner=o end
        local state,at=gameplayState(pl);if not state or (o.slots[row.slot] and at-o.slots[row.slot]<.25) then return end
        local key=row.keys[math.random(#row.keys)]
        if CombatVoice.fxSend(row.slot,key) then o.slots[row.slot]=at;trace('IdleFX','queued',name..' '..key) end
    end

    function CombatVoice.endIdle(o,reason)
        if not o or CombatVoice.idleLease~=o then return end
        local s=o.state
        if s.previewEvent~='IdleVoice' or s.previewUntil~=o.ends then
            CombatVoice.idleLease=nil;return
        end
        if reason~='elapsed' then
            local token=previewRequest('STOP')
            if not token then o.pending=reason;return end
        end
        CombatVoice.idleLease=nil
        s.previewEvent=nil;s.previewUntil=nil;s.idleVoiceAt=nil;s.idleVoiceKey=nil
        trace('IdleVoice','ended',reason..' #'..o.seq)
    end
    function CombatVoice.checkIdle()
        local o=CombatVoice.idleLease
        if not o then return end
        local s,t=gameplayState(pawn())
        if CombatVoice.idleLease~=o then return end
        if s~=o.state then return CombatVoice.endIdle(o,'owner-change') end
        if t>=o.ends then return CombatVoice.endIdle(o,'elapsed') end
        if o.pending then return CombatVoice.endIdle(o,o.pending) end
        if not valid(o.mesh) or not valid(o.ai) or not same(o.mesh:GetAnimInstance(),o.ai) then
            return CombatVoice.endIdle(o,'mesh-change')
        end
        if o.mgr then
            if not valid(o.mgr) or not same(o.mgr:GetPropertyValue('PlayingSequence'),o.anim)
              or not same(o.mgr:GetPropertyValue('OwnedMontage'),o.mt) then
                return CombatVoice.endIdle(o,'clip-change')
            end
        elseif not same(o.ai:GetCurrentActiveMontage(),o.mt) then
            return CombatVoice.endIdle(o,'montage-change')
        end
        if valid(o.mt) and not o.ai:Montage_IsPlaying(o.mt) then return CombatVoice.endIdle(o,'interrupted') end
    end
    function CombatVoice.bindIdleExit(only)
        local base='/Game/Mods/PBZCharacterTemplate/Core/BP/Characters/BP_PBZ_CharacterIdleManager.BP_PBZ_CharacterIdleManager_C:'
        for _,kind in ipairs(only and {only} or {'ReleaseIdle','PlayIdleClip'}) do
            local fn=base..kind
            local f=StaticFindObject(fn)
            if valid(f) then
                if not hooked[fn] or hooked[fn].addr~=f:GetAddress() then
                    local ok,a,b=pcall(RegisterHook,fn,protect(function(ctx)
                        if CombatVoice.fxOwner and same(safeObject(ctx),CombatVoice.fxOwner.mgr) then
                            if kind=='ReleaseIdle' then CombatVoice.fxStop() else CombatVoice.fxCheck() end
                        end
                        local o=CombatVoice.idleLease
                        if not o or not same(safeObject(ctx),o.mgr) then return end
                        if kind=='ReleaseIdle' then CombatVoice.endIdle(o,kind)
                        else CombatVoice.checkIdle() end
                    end))
                    if ok and (a or b) then hooked[fn]={a,b,addr=f:GetAddress()};emit('HOOK_READY',fn,fn) end
                end
            end
        end
    end
    function CombatVoice.idleVoice(ctx,meshParam,animParam)
        local mesh,anim=safeObject(meshParam),safeObject(animParam)
        if not valid(mesh) or not valid(anim) then return end
        local ok,name=pcall(function() return ctx:get():GetPropertyValue('IdleVoiceKey') end)
        if not ok or not name then ok,name=pcall(function() return ctx:GetPropertyValue('IdleVoiceKey') end) end
        if not ok or not name then return end
        if type(name)=='userdata' then name=name:ToString() end
        if type(name)=='string' and name:match('^FX%d+$') then return CombatVoice.fxPlay(name,mesh,anim) end
        local clip=Bridge.idle[name]
        if not clip then return trace('IdleVoice','unknown',tostring(name)) end
        local pl=pawn()
        local s,t=gameplayState(pl)
        if not s then return end
        local id,c=activeVoice(pl)
        if id~=clip.profile then return trace('IdleVoice','inactive',tostring(id)) end
        local host=c:GetPropertyValue('Host')
        if not same(mesh:GetOwner(),host) or not same(mesh,host:GetPropertyValue('ReplacementMesh')) then
            return trace('IdleVoice','wrong-mesh',objpath(mesh) or '?')
        end
        if s.idleVoiceKey==name and s.idleVoiceAt and t>=s.idleVoiceAt and t-s.idleVoiceAt<2 then return end
        if s.previewEvent~='IdleVoice' and s.previewUntil and t<s.previewUntil then return trace('IdleVoice','busy',name) end
        local owner=CombatVoice.idleOwner(mesh,anim)
        local key=clip.key
        local token,seq=previewRequest(key,c)
        if not token then return trace('IdleVoice','not-sent',tostring(seq)) end
        s.idleVoiceAt=t;s.idleVoiceKey=name
        s.previewUntil=t+clip.seconds
        s.previewEvent='IdleVoice'
        owner.state=s;owner.seq=seq;owner.token=token;owner.ends=s.previewUntil
        CombatVoice.idleLease=owner
        trace('IdleVoice','queued',key..' #'..seq)
        if ExecuteWithDelay then
            ExecuteWithDelay(100,function()
                local ack=readSmall(previewFile('ack'),96)
                trace('IdleVoice',ack==token..' '..seq..' accepted' and 'accepted' or 'ack-unconfirmed',key)
            end)
        end
    end
    function CombatVoice.bindIdleVoice()
        local fn=idleNotifyPath(); if not fn then return end
        local f=StaticFindObject(fn)
        if not valid(f) or (hooked[fn] and hooked[fn].addr==f:GetAddress()) then return end
        local ok,pre,post=pcall(RegisterHook,fn,protect(CombatVoice.idleVoice))
        if not ok or (not pre and not post) then return trace('IdleVoice','hook-failed',tostring(pre)) end
        hooked[fn]={pre,post,addr=f:GetAddress()}
        emit('HOOK_READY',fn,fn)
    end

    -- Only undo our own still-empty slots before travel. Re-find both endpoints;
    -- never pass an old wrapper to the engine, even for an IsValid check.
    function CombatVoice.travelRestore(item)
        if not item.actionPath or not item.eventPath then return false end
        local a=StaticFindObject(item.actionPath)
        if not valid(a) or a:GetAddress()~=item.actionId or objpath(a)~=item.actionPath then return false end
        if valid(a:GetPropertyValue('AkEvent')) then return true end
        local v=StaticFindObject(item.eventPath)
        if not valid(v) or v:GetAddress()~=item.eventId or objpath(v)~=item.eventPath then return false end
        a:SetPropertyValue('AkEvent',v)
        return same(a:GetPropertyValue('AkEvent'),v)
    end
    Life.onDrop(function(phase)
        local main,attacks,debt=lease,attackLeases,restoreDebt
        local stopping=current.previewUntil or CombatVoice.idleLease
        lease,attackLeases,restoreDebt,voiceWritesDisabled=nil,{},nil,false
        current,pending,clock={},{},0
        bellWidgets,bellSeeded,bellSeq={},false,0
        CombatVoice.chiRenLast,CombatVoice.stanceProbeWindow,CombatVoice.idleLease=nil,nil,nil
        pcall(CombatVoice.disarmNativeHurt)
        if stopping then pcall(CombatVoice.previewStop) end
        pcall(CombatVoice.fxStop)
        CombatVoice.fxOwner=nil
        if phase~='pre' then return end
        local missed=0
        local function undo(list)
            for _,item in ipairs(list or {}) do
                local ok,restored=pcall(CombatVoice.travelRestore,item)
                if not ok or not restored then missed=missed+1 end
            end
        end
        if main then undo(main.edits) end
        if debt then undo(debt) end
        for _,x in pairs(attacks) do undo(x.edits) end
        if missed>0 then print('[WorldLife19] voice slots not confirmed: '..missed..'\n') end
    end)

    CombatVoice.safeFxCheck=protect(CombatVoice.fxCheck)
    CombatVoice.safeCheckIdle=protect(CombatVoice.checkIdle)
    CombatVoice.safeBindIdleExit=protect(CombatVoice.bindIdleExit)
    CombatVoice.safeBindIdleVoice=protect(CombatVoice.bindIdleVoice)
    function CombatVoice.watchBell()
        if CombatVoice.fxOwner then CombatVoice.safeFxCheck() end
        if CombatVoice.idleLease then CombatVoice.safeCheckIdle() end
        CombatVoice.disarmNativeHurt()
        local pl=pawn()
        local s,t=gameplayState(pl)
        if not s then return end
        if not bellSeeded or (not hasBellNotify and (not s.nextBellSeed or os.time()>=s.nextBellSeed)) then
            local list=FindAllOf('W_BellMenu_C') or {}
            if #list<=32 then for _,w in ipairs(list) do rememberBell(w) end end
            bellSeeded=true;s.nextBellSeed=os.time()+2
        end
        local voiceId,_,profile=activeVoice(pl,true)
        local nextOwner=voiceId or false
        if s.bridgeOwner~=nil and s.bridgeOwner~=nextOwner then
            if s.previewUntil then CombatVoice.previewStop() end
            releaseVoiceLease('voice-changed')
            restoreAllAttack()
            CombatVoice.dropVoicePending(s)
        end
        s.bridgeOwner=nextOwner
        local packActive=Bridge.isAdapter(voiceId)
        if observeDeath(s,pl,t,packActive,profile) then
            s.hurtQueue=nil
            s.hostileContact=nil
            s.bossBannerActive=nil
            s.itemInteraction=nil
            s.earlyLoot=nil
            s.nearbyActors=nil
            s.nearbyPending=nil
            s.nearbyAnnounced=nil
            s.nearbyRoster=nil
            return
        end
        -- Only signal from an active adapter; maintenance runs on the game thread.
        R1.warmRoute=packActive and not tableRoutes and not routeLoadTried and nextTableRead==0 and Life.epoch or nil
        if packActive then
            local ok,err=pcall(observeCombatEntry,s,pl,t,profile)
            if not ok then s.hostileContact=nil;trace('PackLifecycle','hatred-read-unavailable',tostring(err)) end
            local ok,err=pcall(observeBossVictory,s,pl,t,profile)
            if not ok then s.bossBannerActive=nil;trace('PackLifecycle','boss-widget-read-unavailable',tostring(err)) end
            observeOpenChest(s,pl,t,profile)
            local ok,err=pcall(observeEnemiesNearby,s,pl,t,profile)
            if not ok then trace('PackNearby','nearby-read-unavailable',tostring(err)) end
        else
            s.hostileContact=nil
            s.bossBannerActive=nil
            s.itemInteraction=nil
            s.earlyLoot=nil
            s.nearbyActors=nil
            s.nearbyPending=nil
            s.nearbyAnnounced=nil
            s.nearbyRoster=nil
        end
        local attr,hp,max
        local medicine=s.medicine
        if packActive or medicine then
            attr=exactAttribute(pl)
            if valid(attr) then hp,max=readField(attr,'Health'),readField(attr,'Health_Max') end
            if s.medicine then observeMedicineHealth(s,pl,t,attr,hp,max) end
            if packActive and valid(attr) then
                recordPackHealth(s,pl,t,attr,nil,hp,max,profile,'sample')
            else
                s.packActiveHurt=nil
            end
        else
            s.packActiveHurt=nil
        end
        -- Reuse only this heartbeat's attribute sample; medicine may dispatch a callback.
        if packActive and medicine then
            attr=exactAttribute(pl)
            if valid(attr) then hp,max=readField(attr,'Health'),readField(attr,'Health_Max') end
        end
        observeLowHealth(s,pl,t,packActive,attr,hp,max)
        if packActive then CombatVoice.flushHit(s,pl,t,profile) else s.hurtQueue=nil end
        observeLocalBellMontage(s,pl,packActive)
        if not next(bellWidgets) and not s.restMenuOpen then return end
        local localBellOpen=false
        local stamp=os.time()
        local statics=H.GetGameplayStatics()
        for key,rec in pairs(bellWidgets) do
            local w=rec.widget
            if not valid(w) then bellWidgets[key]=nil
            elseif objpath(w:GetClass())==BELL_CLASS then
                local active=w:IsActivated()==true
                if active and ownsBell(w,pl,statics) then localBellOpen=true end
                if not active then rec.wasActive=false;rec.edge=nil
                elseif not rec.wasActive then
                    bellSeq=bellSeq+1;rec.wasActive=true
                    rec.edge=packActive and ownsBell(w,pl,statics) and bellSeq or nil
                    rec.edgeExpiry=stamp+8
                end
                local ring=s.bellStrike
                if packActive and active and ring and rec.edge and rec.edge>ring.minUiSeq and
                    stamp<=rec.edgeExpiry and stamp<=ring.expires and ownsBell(w,pl,statics) then
                    if CombatVoice.bellQuiet(s,pl,ring) or CombatVoice.playRest(s,pl,t) then
                        rec.edge=nil;s.bellStrike=nil;s.bellMontageMarked=true
                        trace('PackAdd','ring-ui-paired','receipt consumed')
                    end
                end

            end
        end
        if s.restMenuOpen and not localBellOpen then
            s.restExitAt=CombatVoice.bellStamp(pl)
        end
        s.restMenuOpen=localBellOpen
    end
    function CombatVoice.criticalReady() return hooked[BROADCAST] and hooked[MODIFY] and hooked[STOP] and hooked[MANAGER_RESTORE] and hooked[PLAY_TIMELINE] end
    local function observeHunHurtSelector(context, ascRef, strengthRef)
        CombatVoice.disarmNativeHurt()
        local pl=pawn()
        if not valid(pl) then return end
        local id,_,hurtProfile=activeVoice(pl)
        if not Bridge.isAdapter(id) then return end
        local config=safeObject(context)
        local path=objpath(config)
        if path~='/PBZCombatAsset/ActorData/Players/Hun/Hit_Hun_Combined.Hit_Hun_Combined' then return end
        local lib=StaticFindObject(ASC_LIBRARY)
        if not valid(lib) or not same(safeObject(ascRef),lib:GetAbilitySystemComponent(pl)) then return end
        local ok,strength=pcall(function() return tagname(strengthRef and strengthRef:get()) end)
        if not ok or type(strength)~='string' or not strength:match('^Hitreact%.Strength%.[%w%.]+$') then
            strength='unavailable'
        end
        CombatVoice.armNativeHurt(pl,hurtProfile,strength)
        local t=now(pl)
        local heavy=CombatVoice.hitStrength(strength)
        if heavy~=nil and t then CombatVoice.queueHit(state(pl,t),t,hurtProfile,heavy,strength) end
    end
    CombatVoice.hooks={
        {APPLY,CombatVoice.noteManual},
        {RESTORE_SELECTION,CombatVoice.noteManual},
        {MODIFY,CombatVoice.preModify,CombatVoice.postModify},
        {'/Script/PBZCombatAsset.PBZ_HitAnimSetBase:GetHurtSound',observeHunHurtSelector},
        {'/Script/LegoAbility.LGATask_PlayTimeline:PlayTimeline',function(ctx,ability,name,timeline)
            CombatVoice.chiRenDiag('task',safeObject(ability),safeObject(timeline))
            CombatVoice.shaqiTask(ability,timeline)
            CombatVoice.gapTaskTimeline(ctx,ability,name,timeline)
        end,nil,true},
        {BROADCAST,CombatVoice.broadcast},
        {'/Script/GameplayAbilities.AbilitySystemBlueprintLibrary:SendGameplayEventToActor',function(ctx,target,tagRef) CombatVoice.stanceGameplayEvent(target,tagRef);observeMedicineUse(ctx,target,tagRef) end},
        {STOP,CombatVoice.stop},
        {ATTACK_LOCK_END,CombatVoice.endAttack},
        {chestClass..':OnInteract',function(c,actor) rememberItemInteraction(c,actor,true) end,nil,true},
        {chestClass..':Action Finished by Timeline',observeChestCompletion,nil,true},
        {chestClass..':ChangeSwitchState',observeChestSwitchSaved,nil,true},
        {itemFlowClass..':OnInteract',function(c,actor) rememberItemInteraction(c,actor,false) end},
        {itemFlowClass..':InteractEvent',function(c,actor) rememberItemInteraction(c,actor,false) end},
        {'/Script/Flow.FlowNode:TriggerOutputPin',observeLootOutput},
        {'/Game/PBZContent/Blueprint/FlowGraph/FunctionLib/BP_FlowUtils.BP_FlowUtils_C:AddNodeToExecuteNode',observeRecordedPickup},
        {BELL_ENTER,CombatVoice.bellEnter},
        {BELL_RING,function(c) CombatVoice.bellRing(c,'native') end},
        {BELL_IMPULSE,function(c) CombatVoice.bellRing(c,'impulse') end},
        {BELL_APPROACH,CombatVoice.bellApproach},
        {BELL_METAL,function(c) CombatVoice.bellRing(c,'metal-impulse') end},
        {BELL_NOTIFY,CombatVoice.bellUiNotify},
        {SWITCH_CLASS..SWITCH_ACTIVATE,CombatVoice.onSwitch},
        {SWITCH_CLASS..':K2_OnEndAbility',CombatVoice.endAttack},
        {HEAVY_CLASS..':K2_OnEndAbility',CombatVoice.endAttack},
    }
    for _,path in ipairs(switchOverrides) do
        CombatVoice.hooks[#CombatVoice.hooks+1]={path..SWITCH_ACTIVATE,CombatVoice.onSwitch,switchClass=path}
    end
end

local hooks={
    {C1_END, function(c) finishVoiceLease(c);CombatVoice.endUltimate(c) end},
    {MANAGER_RESTORE, function(c) onRestoreVoiceManager(c);CombatVoice.stop(c) end},
    {PLAY_TIMELINE,CombatVoice.timeline},
    {LIGHT_ACTIVATE,CombatVoice.onLight},
}
for _,h in ipairs(CombatVoice.hooks) do hooks[#hooks+1]=h end
local function registerBridgeHook(h)
    if hooked[h[1]] then return true end
    local fn=StaticFindObject(h[1])
    if not valid(fn) then return false end
    local after=h[3]
    local ok,pre,post=pcall(RegisterHook,h[1],protect(h[2]),after and protect(after) or nil)
    if ok then
        hooked[h[1]]={pre,post}
        emit('HOOK_READY',h[1],h[1])
        return true
    end
    if not announced[h[1]] then announced[h[1]]=true;emit('HOOK_UNAVAILABLE',h[1],h[1]) end
    return false
end
-- Retry jobs contain only static paths and scalar scheduling state. Successful main hooks
-- retain their original lifetime; idle Blueprint bindings still verify the UFunction address.
local jobs={}
for _,h in ipairs(hooks) do jobs[#jobs+1]={h=h,manager=h[1]:find('/Game/Mods/PBZCharacterTemplate/',1,true)==1} end
local idleBase='/Game/Mods/PBZCharacterTemplate/Core/BP/Characters/BP_PBZ_CharacterIdleManager.BP_PBZ_CharacterIdleManager_C:'
for _,kind in ipairs({'ReleaseIdle','PlayIdleClip'}) do
    jobs[#jobs+1]={path=idleBase..kind,kind=kind}
end
if idleNotifyPath() then jobs[#jobs+1]={path=idleNotifyPath()} end
-- VoicePerfR2: keep optional switch overrides independent of round/criticalReady.
-- These jobs retain only static data and numbers. Never carry an ability or its
-- class wrapper across worlds. First registration is still tried unconditionally.
R1.switches={}
for _,j in ipairs(jobs) do
    if j.h and j.h.switchClass then
        local job=j
        R1.switches[#R1.switches+1]=job
        job.short=job.h.switchClass:match('%.([^%.]+)$')
        job.listening=R1.subscribe(job.h.switchClass,function()
            -- This notification may precede initialization or run off the GT.
            if not job.done then job.signal=Life.epoch end
        end)
        job.hintAt=5*#R1.switches
    end
end
local function eligible(j)
    if j.short then return not j.tried and not hooked[j.h[1]] end
    return not j.h or (not hooked[j.h[1]] and (j.manager or j.h[4] or R1.round<=60 or not CombatVoice.criticalReady()))
end
local function probe(j,explicit)
    -- A missing UI/manager/idle dependency should not force a long-path miss
    -- every few beats. Keep the original cold and notification probes; never
    -- suppress lease work, or the address check of a previously bound hook.
    if not explicit and j.owner and not hooked[j.path or j.h[1]] then
        local t=R1.begin()
        local ok,seen=pcall(R1.hasInstance,j.owner,j.leaf)
        R1.finish('hint',t)
        if ok and not seen then
            local item=R1.schedule[j] or {}
            R1.schedule[j]=item
            item.at=R1.n+(R1.hasUI and 15 or 50)
            R1.nextAt=0
            return
        end
    end
    local before=R1.begin()
    if j.short then j.tried=true;j.signal=nil end
    if j.h then registerBridgeHook(j.h)
    elseif j.kind then CombatVoice.safeBindIdleExit(j.kind)
    else CombatVoice.safeBindIdleVoice() end
    R1.finish(j.h and 'hook' or 'idle',before)
    if j.short then
        R1.finish('switch',before)
        if hooked[j.h[1]] then
            j.done=true;R1.swBound=(R1.swBound or 0)+1
        else
            R1.swMiss=(R1.swMiss or 0)+1
            -- A load callback can be early. Rate-limit repeated notifications
            -- for a partial class without disabling subsequent late binding.
            if j.missed then
                j.delay=math.min(100,(j.delay or 2.5)*2)
                j.retryAt=R1.n+j.delay
            end
            j.missed=true
        end
        return
    end
    local item=R1.schedule[j] or {}
    R1.schedule[j]=item
    local live=hooked[j.path or j.h[1]]
    if not live and not j.owner and (j.manager or j.path) then
        local owner=(j.path or j.h[1]):match('^(.*):')
        local listens
        if j.manager then
            if owner==VOICE_MANAGER then listens=R1.managerNotify else listens=R1.listening end
        elseif j.kind then listens=R1.exitNotify
        else listens=R1.voiceNotify end
        if listens then j.owner=owner;j.leaf=owner:match('%.([^%.]+)$') end
    end
    local wait
    if live then
        local blind=(j.kind and not R1.exitNotify) or (j.path and not j.kind and not R1.voiceNotify)
        wait=(j.path and (CombatVoice.fxOwner or CombatVoice.idleLease or (blind and R1.hasUI))) and 3 or 50
    elseif R1.hasUI then
        wait=j.h and 5 or 3
    else
        item.delay=math.min(50,(item.delay or 2.5)*2)
        wait=item.delay
    end
    item.at=R1.n+wait
    R1.nextAt=0
end
-- Cheap instance hints for pre-existing objects and missed subscriptions.
-- A short name is only a filter; verify the full owner class before the
-- expensive function lookup. The registration path stays exactly as before.
function R1.hasInstance(owner,leaf)
    for _,o in ipairs(FindAllOf(leaf) or {}) do
        if valid(o) and objpath(o:GetClass())==owner then return true end
    end
    return false
end
function R1.switchStep()
    local due
    for _,j in ipairs(R1.switches) do
        if not j.done and R1.n>=(j.retryAt or 0) then
            if j.signal==Life.epoch then probe(j);return end
            if j.tried and R1.n>=j.hintAt and (not due or j.hintAt<due.hintAt) then due=j end
        end
    end
    if not due then return end
    -- At most one fallback class per heartbeat; no burst on UI wake/travel.
    due.hintAt=R1.n+(due.listening and 50 or 5)
    local t=R1.begin()
    local ok,present=pcall(R1.hasInstance,due.h.switchClass,due.short)
    R1.finish('hint',t)
    if ok and present then
        probe(due)
    elseif not ok then
        emit('R2_HINT_ERROR',due.short,due.short)
        -- On hosts lacking both mechanisms retain a bounded compatibility retry.
        if not due.listening then due.hintAt=R1.n+100;probe(due) end
    end
end
local function batch(main,idle)
    for _,j in ipairs(jobs) do
        if ((j.h and main) or (not j.h and idle)) and eligible(j) then probe(j,true) end
    end
end
function R1.dispatch()
    -- A real load/creation event takes priority over the steady-state discovery budget.
    R1.switchStep()
    local wake,iw=R1.wake,R1.idleWake
    R1.wake=false;R1.idleWake=false
    if R1.cold or wake or iw then
        local cold=R1.cold
        R1.cold=false
        batch(wake or (cold and R1.round>0),cold or iw)
        return
    end
    if R1.round==0 or R1.n<R1.nextAt then return end
    local nextAt=R1.n+50
    for i=1,#jobs do
        local idx=(R1.cursor+i-1)%#jobs+1
        local j=jobs[idx]
        local plan=R1.schedule[j]
        if plan and plan.at>R1.n then nextAt=math.min(nextAt,plan.at)
        elseif eligible(j) then
            -- Defer one tick on UI discovery, but do not starve when notifications are absent.
            if R1.scanned and not R1.defer then R1.defer=true;return end
            R1.defer=false
            R1.cursor=idx;probe(j);return
        end
    end
    R1.defer=false;R1.nextAt=nextAt
end
local leaseHeartbeat=protect(CombatVoice.maintainLease)
local function maintain()
    R1.round=R1.round+1
    if not R1.normal or R1.round==1 then
        local ok,why=pcall(batch,true,not R1.normal)
        if not ok then emit('R1_BIND_ERROR',tostring(why),tostring(why)) end
    end
    leaseHeartbeat()
    if not R1.normal then
        R1.n=R1.n+5
        R1.switchStep()
        protect(CombatVoice.watchBell)()
    end
    if R1.round==10 or R1.round==60 then
        for _,h in ipairs(hooks) do
            if not hooked[h[1]] then emit('R1_HOOK_PENDING',h[1]..R1.round,h[1]..' round='..R1.round) end
        end
    end
    if R1.warmRoute==Life.epoch then
        R1.warmRoute=nil
        refreshRouteTable()
    end
end
local safeMaintain=protect(maintain,'maint')
local pending=false

LoopAsync(1500,function()
    if Life.untilAt and os.time()<Life.untilAt then return false end
    local ticket=Life.epoch
    if pending==ticket then return false end
    pending=ticket
    local ok=pcall(ExecuteInGameThread,function()
     if ticket~=Life.epoch then return end
        if Life.blocked() then pending=false;return end
        pending=false
        safeMaintain()
    end)
    if not ok then pending=false end
    -- Keep one lightweight game-thread heartbeat for recovery; registrations remain idempotent.
    return false
end)
if type(LoopInGameThreadWithDelay)=='function' then
    LoopInGameThreadWithDelay(300,protect(CombatVoice.watchBell,'watch'))
    LoopInGameThreadWithDelay(65,CombatVoice.sampleStanceMontage)
end
print('[PBZAudioEventBridge] PBZ_VOICE_POOLS_R9 native hurt, directional dodge, medicine, death, combat and item acquisition with committed action checks and enemy scouting 25m/50m ready; late chest hooks and shadow attack voice enabled; gap task timeline mute ready; ProbeClean21B + VoicePerfR2 + VoiceRouteR4.\n')
