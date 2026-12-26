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
end)('PBZWeaponIdentityBridge')
-- End WorldLife19
-- Exact-ID support for Tang / HeiMoShang and their shared-class identities.
-- Does not select profiles, mutate inventory, or force other weapons into exact mode.
local H = require('UEHelpers')
local Core = require('bridge_core')
local Catalog = require('weapon_catalog')
local PREFIX = '[PBZWeaponIdentityBridge] '
local EXPECTED_CLASS = '/Game/Mods/PBZCharacterTemplate/Core/BP/Weapons/BP_Weapon_Replace.BP_Weapon_Replace_C'
local pending, generation = false, 0
local managers, owned, hooks, messages = {}, {}, {}, {}
local function valid(obj) return obj ~= nil and obj:IsValid() end
local function key(obj) return tostring(obj:GetAddress()) end
local function fname(value) return value:ToString() end
local function path(obj) return obj:GetFullName():match('^%S+ (.+)$') end
local function prop(obj, name) return obj:GetPropertyValue(name) end
local function report(k, message)
    if messages[k] ~= message then print(PREFIX .. message .. '\n'); messages[k] = message end
end

-- UE FName display case varies with load order. Compare whole ASCII names,
-- never suffixes. Keep canonical IDs and socket strings at the Core boundary.
local function sameName(a,b) return a:lower()==b:lower() end
local function supported(manager)
    local ok, value = pcall(prop, manager, 'ScopedIdentityBridge')
    return ok and type(value) == 'boolean'
end

local JIN='/PBZCombatAsset/ActorData/Players/Hun/ShaqiWeapon/JinGua/BP_ShaqiWeapon_JinGua.BP_ShaqiWeapon_JinGua_C'
local published={}
local bridge = Core.new(Catalog, function(k, rows)
    local manager = managers[k]
    if not valid(manager) or not supported(manager) then return false end
    if prop(manager, 'RequireExactWeaponIdentity') then return false end
    manager:SetPropertyValue('ScopedIdentityBridge', true)
    owned[k] = true
    local actors, ids = {}, {}
    for i, row in ipairs(rows) do actors[i], ids[i] = row.actor, FName(row.id) end
    local accepted = {}
    manager:SetWeaponIdentitySnapshot(actors, ids, accepted)
    if accepted.Success then
        local snapshot={}
        for i,row in ipairs(rows) do snapshot[i]={id=row.id,key=row.key} end
        published[k]=#rows>0 and snapshot or nil
    end
    return accepted.Success == true
end)


Catalog.JinGua={category='Shachi',parts={{class=JIN,armed='weapon_r'}}}
local function equal(a,b) return valid(a) and valid(b) and key(a)==key(b) end
local function collectJin(backpack,component,source)
    local out={}
    local slots=prop(backpack,'ShaqiWeapons')
    local seen=false
    prop(component,'RuntimeWeaponData'):ForEach(function(k,v)
        if not sameName(fname(k:get().TagName),'Weapon.Slot.Shachi') then return end
        if seen then error('duplicate Shachi slot') end
        seen=true
        local items=v:get().Weapons
        if #slots~=#items then
            report('slot','Shachi index mismatch '..#slots..'/'..#items)
            return
        end
        for i=1,#items do
            local id=fname(slots[i])
            if sameName(id,'JinGua') then
                local actors=items[i].WeaponActors
                for j=1,#actors do
                    local w=actors[j]
                    if valid(w) and path(w:GetClass())==JIN then
                        local r=w:K2_GetRootComponent()
                        if valid(r) and equal(r:GetAttachParent(),source) and sameName(fname(r:GetAttachSocketName()),'weapon_r') then
                            out[#out+1]={actor=w,key=key(w),id='JinGua',class=JIN,category='Shachi',socket='weapon_r',attached=true}
                        end
                    end
                end
            end
        end
    end)
    return out
end
local function read_rows(manager, pawn, component_class)
    local source = prop(manager, 'SourceMesh')
    if not valid(source) or not equal(source:GetOwner(),pawn) then return {}, nil end
    local component = pawn:GetComponentByClass(component_class)
    if not valid(component) then return nil, 'Native weapon component unavailable' end
    local backpack
    for _, obj in ipairs(FindAllOf('PBZBackPackSubsystem') or {}) do
        if valid(obj) and equal(obj:GetWorld(),pawn:GetWorld()) then
            if backpack then return nil, 'Multiple source-world backpack subsystems' end
            backpack = obj
        end
    end
    if not backpack then return nil, 'Source-world backpack unavailable' end
    local ok,jin=pcall(collectJin,backpack,component,source)
    if not ok then report('jin', 'Shachi read failed: '..tostring(jin));jin={} end
    -- Shachi and Main synchronize independently. Never retain a stale Main row.
    local function readMain()
        local equipment = prop(backpack, 'MainWeapons')
        local current = prop(backpack, 'CurrentWeaponIndex')
        if #equipment == 0 then return {}, nil end
        if current < 0 or current >= #equipment then return nil, 'Current weapon index out of range' end
        local id = fname(equipment[current + 1])
        if fname(prop(backpack, 'CurrentMainWeaponID')) ~= id then
            return nil, 'Native current ID and slot index are not synchronized'
        end
        -- Leave wood, dual blades, ChiRen and all other identities on their existing path.
        if not Catalog[id] or Catalog[id].category~='Main' then return {}, nil end
        local rows, found_slot = {}, false
        prop(component, 'RuntimeWeaponData'):ForEach(function(tag_ref, slot_ref)
            local slot = fname(tag_ref:get().TagName)
            if slot ~= 'Weapon.Slot.Main' then return end
            if found_slot then error('Duplicate native main-weapon slot') end
            found_slot = true
            local runtime = slot_ref:get().Weapons
            if #runtime ~= #equipment then error('Runtime/equipment slot lengths differ') end
            local entry = runtime[current + 1]
            for i = 1, #entry.WeaponActors do
                local weapon = entry.WeaponActors[i]
                if valid(weapon) then
                    local root = weapon:K2_GetRootComponent()
                    if valid(root) and equal(root:GetAttachParent(),source) then
                        if fname(prop(weapon, 'Slot').TagName) ~= slot then error('Actor slot mismatch') end
                        rows[#rows + 1] = {
                            actor = weapon, key = key(weapon), id = id, category = 'Main',
                            class = path(weapon:GetClass()), socket = fname(root:GetAttachSocketName()), attached = true
                        }
                    end
                end
            end
        end)
        if not found_slot then return nil, 'Native main-weapon runtime slot unavailable' end
        return rows
    end
    local success,main,why=pcall(readMain)
    if not success or not main then
        local reason=tostring(success and why or main)
        if #jin==0 then return nil,reason end
        report('partial','Retaining validated JinGua only: '..reason)
    else
        for _,row in ipairs(main) do jin[#jin+1]=row end
    end
    return jin
end

-- Only compare scalar IDs and counts; never dereference cached actors across maps.
local function lostSnapshot(manager,k)
    if not prop(manager,'ScopedIdentityBridge') then return true end
    local expected=published[k]
    if not expected then return false end
    local ids=prop(manager,'OverrideIds')
    local actors=prop(manager,'OverrideActors')
    if #ids~=#expected or #actors~=#expected then return true end
    for i,v in ipairs(expected) do
        if not sameName(fname(ids[i]),v.id) or not valid(actors[i]) or key(actors[i])~=v.key then return true end
    end
    return false
end

local hookPaths={'/Script/SGameCombatSystem.CharacterWeaponsComponent:SetCurrentWeapon',
                 '/Script/SGameCombatSystem.CharacterWeaponsComponent:SetSlotWeapon'}
local function register_hooks()
    if hooks[hookPaths[1]] and hooks[hookPaths[2]] then return end
    for _, f in ipairs(hookPaths) do
        if not hooks[f] and valid(StaticFindObject(f)) then
            local name = f:match(':(.+)$')
            local ok, pre, post = pcall(RegisterHook, f, function() end, function() generation = generation + 1 end)
            hooks[f] = ok and {pre, post} or {}
            report(f, ok and ('Registered native change hook: ' .. name) or ('Using read-only resync: ' .. name))
        end
    end
end

Life.onDrop(function()
    managers,owned,messages,published={},{},{},{}
    generation=generation+1
    bridge:forget_except({})
end)
local function poll()
    register_hooks()
    local viewport = H.GetGameViewportClient()
    local pawn = valid(viewport) and H.GetGameplayStatics():GetPlayerPawn(viewport, 0) or nil
    local component_class = StaticFindObject('/Script/SGameCombatSystem.CharacterWeaponsComponent')
    local active = {}
    if valid(pawn) and valid(component_class) then
        for _, manager in ipairs(FindAllOf('BP_Weapon_Replace_C') or {}) do
            if valid(manager) and path(manager:GetClass()) == EXPECTED_CLASS and equal(manager:GetWorld(),pawn:GetWorld()) and prop(manager, 'Enabled') then
                local k = key(manager)
                managers[k], active[k] = manager, true
                if not supported(manager) then
                    report(k, 'Updated management logic required: ScopedIdentityBridge is missing; no identity writes performed')
                elseif prop(manager, 'RequireExactWeaponIdentity') then
                    -- A separately installed full identity bridge owns this manager.
                    owned[k],published[k] = nil,nil; bridge:reset(k)
                    report(k, 'Existing strict identity bridge retained')
                else
                    if owned[k] and lostSnapshot(manager,k) then
                        report('lost','Scoped identity snapshot lost; revalidating')
                        owned[k],published[k]=nil,nil
                        bridge:reset(k)
                    elseif prop(manager,'IdentityBridgeExpired') and published[k] then
                        published[k]=nil
                        bridge:reset(k)
                    end
                    local ok, rows, reason = pcall(read_rows, manager, pawn, component_class)
                    if not ok then reason, rows = tostring(rows), nil end
                    if reason and not owned[k] then report('read',tostring(reason)) end
                    if owned[k] or (rows and #rows > 0) then
                        if owned[k] and rows and #rows > 0 and not reason then manager:TouchWeaponIdentityBridge() end
                        -- Global change hooks also fire on unrelated equips. Jin-only rows are
                        -- independently validated every poll. Still require two matching samples;
                        -- bridge_core invalidates on missing, changed or invalid rows.
                        local jinOnly=rows and #rows>0 and not reason
                        for _,v in ipairs(rows or {}) do if v.id~='JinGua' then jinOnly=false;break end end
                        local accepted, status = bridge:observe(k, rows or {}, reason, jinOnly and 'Jin' or generation)
                        if not accepted then report(k, 'Identity unavailable; original retained: ' .. tostring(status))
                        elseif status == 'updated' then
                            report(k, 'Applied exact native ItemId: ' .. rows[1].id .. ' (' .. #rows .. ' actors)')
                        end
                        if reason or not rows or #rows == 0 then
                            -- Empty/invalid reads have already invalidated our previous snapshot.
                            if owned[k] and #prop(manager, 'OverrideActors') == 0 then
                                manager:SetPropertyValue('ScopedIdentityBridge', false)
                                owned[k] = nil
                            end
                        end
                    end
                end
            end
        end
    end
    bridge:forget_except(active)
    for k in pairs(owned) do if not active[k] then owned[k],published[k] = nil,nil end end
end

LoopAsync(200, function()
    if Life.untilAt and os.time()<Life.untilAt then return false end
    local ticket=Life.epoch
    if pending==ticket then return false end
    pending=ticket
    local ok, err = pcall(ExecuteInGameThread, function()
     if ticket~=Life.epoch then return end
        if Life.blocked() then pending=false;return end
        local worked, why = xpcall(poll, debug.traceback)
        managers = {}
        pending = false
        if not worked then report('poll', 'Read-only resync paused this poll: ' .. tostring(why)) end
    end)
    if not ok then pending = false; report('dispatch', tostring(err)) end
    return false
end)
print(PREFIX .. 'JinCase21 Scoped JinGua / Tang / HeiMoShang identity support loaded.\n')
