return function(registry,id,route,path,fixedSlot)
    local pack=registry.get(id)
    if not pack or type(path)~='string' then return nil end
    local event=route
    if route=='EnemyNearby' then
        event=fixedSlot=='01' and 'EnemyNearbyStandard' or fixedSlot=='02' and 'EnemyNearbyElite' or route
    end
    if pack.routes[event]==path then
        local clip=registry.draw(id,path)
        if clip then return clip.key,clip end
        return nil
    end
    if id~=registry.adapter.id then return nil end
    local cueBase,size=pack.cueRoot,(pack.legacySlots or {})[route]
    if not size then return nil end
    local family,n
    local cueName=pack.cuePrefix..route
    local tier=route=='EnemyNearby' and (fixedSlot=='01' and 'EnemyNearbyStandard' or fixedSlot=='02' and 'EnemyNearbyElite')
    local splitCue=tier and (pack.cuePrefix..tier)
    if path==cueBase..cueName..'.'..cueName or
        (splitCue and path==cueBase..splitCue..'.'..splitCue) then
        family=route
        -- Independent draw. A two-clip pool need not alternate, and fresh casts may repeat.
        n=fixedSlot or ('%02d'):format(math.random(1,size))
    else
        -- Legacy Wave slots are still accepted during a previous-PAK comparison.
        local name=path:match(pack.wavePattern)
        if name then family,n=name:match('^(%a+)_(%d%d)$') end
        if family~=route or not n or tonumber(n)<1 or tonumber(n)>size then return nil end
    end
    local selection=registry.draw(id,path)
    local playedKey=selection and selection.key or family..n
    if not selection and id~=registry.adapter.id then return nil end
    return playedKey,selection
end
