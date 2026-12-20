local Exact = require('source_map')
local M = {}
local legs = {
    Attack='AttackCommitted', Hurt='DamageApplied', Death='DeathCommitted',
    ShaqiDepleted='ShaqiExhausted', Dodge='DodgeResolved', PerfectDodge='DodgeResolved',
    PerfectGuard='DeflectResolved', WeaponSwitch='WeaponEquipped', Ultimate='UltimateCommitted',
    ShadowArmament='ShadowArmamentCommitted', ChestDiscovered='ChestFirstSeen',
    ChestOpened='ChestRewardCommitted', EnemyNearby='HostilesEnteredRange', Execution='ExecutionCommitted',
    ShaqiCombo='ShaqiComboCommitted', CombatEntered='EncounterEntered', CombatVictory='EncounterEnded',
    MedicineR='MedicineConsumed', MedicineT='MedicineConsumed', BellRest='BellRestCompleted',
    HeavyDamage='DamageApplied',
}
local function finite(n) return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge end
local function key(v) return type(v)=='string' and #v>0 and #v<=256 end
function M.exact_action(action, voice)
    if type(action)~='string' or type(voice)~='string' then return nil end
    local x=Exact[action:lower()]
    if x and x.voice==voice:lower() then return x.key end
end
-- Evidence is supplied by a trusted game adapter, not synthesized from keys/audio labels.
-- 'closed': the producer has proven there is no original voice to suppress at this event.
-- 'atomic': a verified native replacement route; a Lua RegisterHook return is not such a route.
function M.new()
    local seen, session, count = {}, nil, 0
    local encounter=nil
    local chest={}
    local chest_count=0
    local function reset(v)
        seen,session,count,encounter,chest,chest_count={},v,0,nil,{},0
    end
    reset(nil)
    return function(e, dispatch)
        if type(e)~='table' or not key(e.session) or e.session~=e.localSession or not key(e.subject) or e.subject~=e.localPawn
          or e.world==nil or e.world~=e.localWorld or e.gameplay~=true or e.committed~=true or not key(e.id) then
            return false, 'unconfirmed-context'
        end
        if e.session~=session then reset(e.session) end
        local signal=e.signal
        if signal=='EncounterKill' then
            if encounter and encounter.id==e.encounter and e.creditedToLocal==true then encounter.killed=true end
            return false,'state-only'
        end
        if signal=='EncounterEnded' then
            if not encounter or encounter.id~=e.encounter then return false,'wrong-encounter' end
            local cleared=encounter.killed and e.reason=='Cleared';encounter=nil
            if not cleared then return false,'not-victory' end
        end
        local event=e.event
        if signal=='DamageApplied' then
            if not finite(e.lost) or not finite(e.max) or e.max<=0 or e.lost<=0 or e.lethal~=false then return false,'not-nonlethal-health-loss' end
            event=e.lost/e.max>0.30 and 'HeavyDamage' or 'Hurt'
        elseif signal=='DodgeResolved' then
            if e.result~='Normal' and e.result~='Perfect' then return false,'not-dodge-result' end
            event=e.result=='Perfect' and 'PerfectDodge' or 'Dodge'
        elseif signal=='DeflectResolved' and e.result~='Perfect' then return false,'not-perfect-guard'
        elseif signal=='WeaponEquipped' then
            if not key(e.previousWeapon) or not key(e.weapon) or e.previousWeapon==e.weapon then return false,'not-a-weapon-change' end
        elseif signal=='ShaqiExhausted' then
            if not finite(e.before) or not finite(e.after) or e.before<=0 or e.after~=0 or e.inCombat~=true then return false,'not-depleted' end
        elseif signal=='UltimateCommitted' or signal=='ShaqiComboCommitted' then
            if not finite(e.resourceSpent) or e.resourceSpent<=0 then return false,'no-confirmed-spend' end
        elseif signal=='MedicineConsumed' then
            if e.consumed~=true or (e.slot~='Recovery' and e.slot~='Other') then return false,'medication-not-consumed' end
            event=e.slot=='Recovery' and 'MedicineR' or 'MedicineT'
        elseif signal=='EncounterEntered' and not key(e.encounter) then return false,'missing-encounter-id'
        elseif signal=='ChestFirstSeen' or signal=='ChestRewardCommitted' then
            if not key(e.objectId) then return false,'missing-object-id' end
            local k=signal..':'..e.objectId
            if chest[k] or chest_count>=4096 then return false,'duplicate-or-limit' end
            chest[k]=true;chest_count=chest_count+1
        end
        if not event or legs[event]~=signal then return false,'mismatched-event' end
        if signal=='EncounterEntered' then
            if encounter and encounter.id==e.encounter then return false,'repeat-encounter' end
            encounter={id=e.encounter,killed=false}
        end
        -- One resolution per action/hit, not per chosen voice. Do not fall through to an additive post.
        local dedupe=signal..':'..e.id
        if seen[dedupe] then return false,'duplicate' end
        if count>=4096 then return false,'session-cap' end
        seen[dedupe]=true;count=count+1
        if e.original~='closed' and e.original~='atomic' then
            return false,'keep-original'
        end
        if e.original=='atomic' and e.atomicVerified~=true then return false,'native-replacement-unverified' end
        if type(dispatch)~='function' then return false,'no-backend' end
        local ok, did=pcall(dispatch,event,e)
        if not ok or did~=true then return false,'no-accepted-replacement' end
        return true,event
    end
end
M.contract=legs
return M
