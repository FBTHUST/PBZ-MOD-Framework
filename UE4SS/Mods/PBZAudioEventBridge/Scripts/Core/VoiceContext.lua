return function(isController,valid,discover)
    local function activeVoice(pl,passive)
        local list
        if discover then list=discover(pl,passive)
        else list=FindAllOf('BP_ModUIController_C') end
        if not list or #list>16 then return end
        local selected
        for _,c in ipairs(list) do
            if isController(c,pl) then
                if selected then return end
                selected=c
            end
        end
        if not selected or selected:GetPropertyValue('MasterEnabled')~=true or
            selected:GetPropertyValue('VoiceReplacementEnabled')~=true then return end
        local profile=selected:GetPropertyValue('SavedVoiceProfile')
        if not valid(profile) then return end
        return profile:GetPropertyValue('VoiceId'):ToString(),selected,profile
    end
    return activeVoice
end
