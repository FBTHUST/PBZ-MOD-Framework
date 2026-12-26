-- Local standalone only. Read the Health descriptor, never apply the source GE.
return function(H,Life)
    local controller='/Game/Mods/PBZCharacterTemplate/Core/BP/UI/BP_ModUIController.BP_ModUIController_C'
    local ge='/PBZCombatAsset/ActorData/Players/Hun/Weapon/HeiMoShang/GE_HeiMoShang_RebornLoseHealth'
    local name=ge:match('([^/]+)$')..'_C'
    local cdo=ge..'.Default__'..name
    local function ok(o) return o and o:IsValid() end
    local function same(a,b) return ok(a) and ok(b) and a:GetAddress()==b:GetAddress() end
    local function path(o) return ok(o) and o:GetFullName():match('^%S+ (.+)$') end
    local function get(o,k) return o:GetPropertyValue(k) end
    local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
    local function value(a,k) local x=get(a,k);return x and x.CurrentValue end
    local function log(s) print('[PBZAssist] '..s..'\n') end
    local pending
    local status,owner,world,ui,scan,loaded,blocked,receipts=nil,nil,nil,nil,0,false,false,0
    Life.onDrop(function()
        pending,status,owner,world,ui,scan,loaded,blocked,receipts=nil,nil,nil,nil,nil,0,false,false,0
    end)
    local function note(k) if status~=k then log(k);status=k end end
    local function matches(c,p)
        if path(ok(c) and c:GetClass())~=controller then return false end
        local pc=get(c,'Player')
        return ok(pc) and same(pc:K2_GetPawn(),p) and ok(get(c,'Host'))
    end
    local function lookup(p,candidates)
        local selected
        for _,c in ipairs(candidates or FindAllOf('BP_ModUIController_C') or {}) do
            if matches(c,p) then
                if selected then return nil end
                selected=c
            end
        end
        return selected
    end
    local function attr(p)
        local lib=StaticFindObject('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
        local asc=ok(lib) and lib:GetAbilitySystemComponent(p)
        local list=ok(asc) and get(asc,'SpawnedAttributes')
        if not list or #list>48 then return end
        for i=1,#list do
            local a=list[i]
            if ok(a) and path(a:GetClass())=='/Script/CharacterBasics.BasicAttributeSet' then return a end
        end
    end
    local function field(sys)
        local d=StaticFindObject(cdo)
        if not ok(d) and not loaded then
            loaded=true
            local class=ge..'.'..name
            local ref=sys:Conv_SoftClassPathToSoftClassRef(sys:MakeSoftClassPath(class))
            if path(sys:LoadClassAsset_Blocking(ref))~=class then return end
            d=StaticFindObject(cdo)
        end
        if path(d)~=cdo then return end
        local mods=get(d,'Modifiers')
        if not mods or #mods>16 then return end
        for j=1,#mods do
            local a=mods[j].Attribute
            local k=a and a.AttributeName
            if k and (type(k)=='string' and k or k:ToString())=='Health' then return a end
        end
    end
    return function(candidates)
        local view=H.GetGameViewportClient()
        local p=ok(view) and H.GetGameplayStatics():GetPlayerPawn(view,0)
        if not ok(p) or not p:IsLocallyControlled() or not p:IsPlayerControlled() then
            ui=nil;scan=0;return 5
        end
        local w=p:GetWorld()
        if not ok(w) then return 5 end
        if p:GetAddress()~=owner or w:GetAddress()~=world then
            owner,world,ui,scan,loaded,blocked,receipts=p:GetAddress(),w:GetAddress(),nil,0,false,false,0
            status=nil;pending=nil
        end
        if scan<=0 or not matches(ui,p) then ui=lookup(p,candidates);scan=19 else scan=scan-1 end
        if not ui then note('waiting for unique UI');return 9 end
        local requested=get(ui,'R13HealthFloorPercent')
        if get(ui,'MasterEnabled')~=true or not finite(requested) or requested<1 or requested%1~=0 then
            note('off');pending=nil;blocked=false;scan=math.min(scan,3);return 5
        end
        local pct=math.max(20,math.min(100,requested)) -- 0 above stays disabled
        if blocked and not pending then return 9 end
        local sys=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
        if not ok(sys) or not sys:IsStandalone(p) or not p:HasAuthority() then note('not standalone');return 9 end
        local a=attr(p)
        if not ok(a) then note('no local attributes');return 5 end
        local hp,max=value(a,'Health'),value(a,'Health_Max')
        if not finite(hp) or not finite(max) or hp<=0 or max<=0 or hp>max then
            pending=nil;return
        end
        if pending then
            local r=pending
            pending=nil
            if a:GetAddress()~=r.attr or max~=r.max or pct~=r.pct then
                note('context changed; toggle to reset');return 5
            end
            if math.abs(hp-r.goal)<=.05 then
                blocked=false
                note(('delayed readback %.2f -> %.2f'):format(r.before,hp))
            elseif math.abs(hp-r.before)<.001 and r.wait>0 then
                r.wait=r.wait-1;pending=r;return
            else
                note(('unconfirmed %.2f -> %.2f target %.2f; toggle to reset'):format(r.before,hp,r.goal))
            end
            return
        end
        local floor=max*pct/100
        if hp>=floor-.001 then note('armed '..pct..'%');return end
        if not same(lookup(p),ui) then scan=0;return 5 end
        local util=StaticFindObject('/Script/SGameAttributes.Default__AttributeUtils')
        local att=field(sys)
        if not ok(util) or not att then note('Health descriptor unavailable');return 19 end
        local live=util:GetCharacterAttributeValue(p,att)
        if not finite(live) or math.abs(live-hp)>.01 then note('Health read mismatch');return 9 end
        if not matches(ui,p) or get(ui,'MasterEnabled')~=true or get(ui,'R13HealthFloorPercent')~=requested or
           value(a,'Health_Max')~=max or value(a,'Health')~=hp then return end
        -- Sample both values for diagnosis. Do not override GAS modifiers.
        local base=get(a,'Health').BaseValue
        blocked=true
        util:ModifyCharacterAttributeValue(p,att,0,floor-hp)
        local after=value(a,'Health')
        if receipts<4 or not finite(after) or math.abs(after-floor)>.05 then
            log(('request pct=%d hp=%.2f target=%.2f current=%s base=%s->%s'):format(
                pct,hp,floor,tostring(after),tostring(base),tostring(get(a,'Health').BaseValue)))
        end
        if not finite(after) or after<=0 or after>max then note('invalid readback; toggle to reset');return 9 end
        if math.abs(after-floor)>.05 then
            -- Never add twice for one unresolved request.
            pending={before=hp,goal=floor,attr=a:GetAddress(),pct=pct,max=max,wait=2}
            return
        end
        blocked=false;receipts=receipts+1
        if receipts<=6 or receipts%50==0 then log(('verified #%d %.2f -> %.2f max %.2f pct %d'):format(receipts,hp,after,max,pct)) end
    end, function()
        -- Only reuse identity checks; music never performs a health write.
        local view=H.GetGameViewportClient()
        local p=ok(view) and H.GetGameplayStatics():GetPlayerPawn(view,0)
        if not ok(p) or not p:IsLocallyControlled() or not p:IsPlayerControlled()
           or p:GetAddress()~=owner then return end
        local w=p:GetWorld()
        if not ok(w) or w:GetAddress()~=world or not matches(ui,p) then return end
        return ui,p,get(ui,'Player'),function()
            local a=attr(p)
            if ok(a) then return value(a,'Health'),value(a,'Health_Max') end
        end
    end
end
