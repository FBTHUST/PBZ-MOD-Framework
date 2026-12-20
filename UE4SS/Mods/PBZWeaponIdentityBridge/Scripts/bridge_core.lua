-- Pure identity validation and change coalescing. No Unreal globals or memory offsets.
local M = {}
function M.validate(rows, catalog)
    local result, seen = {}, {}
    for _, row in ipairs(rows) do
        local item = catalog[row.id]
        if not item then return nil, 'Unknown ItemId: ' .. tostring(row.id) end
        if item.category ~= row.category then return nil, 'Weapon category mismatch' end
        if not row.attached or not row.actor or not row.key then
            return nil, 'Weapon is not attached to the active source mesh'
        end
        local matched = false
        for _, part in ipairs(item.parts) do
            local known_socket = part.armed == row.socket or
                (part.unarmed ~= nil and part.unarmed ~= '' and part.unarmed ~= 'None' and part.unarmed == row.socket)
            if part.class == row.class and known_socket then matched = true end
        end
        if matched then
            if seen[row.key] then return nil, 'Duplicate actor identity' end
            seen[row.key] = true
            result[#result + 1] = row
        end
        -- Only declared hand/back sockets match. Unknown sockets, projectiles and noncatalog displays are never guessed.
    end
    table.sort(result, function(a,b) return a.key < b.key end)
    return result
end

function M.new(catalog, send)
    local states = {}
    local bridge = {}
    function bridge:reset(key) states[key] = nil end
    function bridge:forget_except(active)
        for key in pairs(states) do if not active[key] then states[key] = nil end end
    end
    function bridge:observe(key, rows, read_error, generation)
        local s = states[key] or {generation = generation}
        states[key] = s
        local checked, err
        if read_error then err = read_error else checked, err = M.validate(rows, catalog) end
        if not checked then
            if s.sent ~= '' then
                local ok = send(key, {})
                s.sent = ok and '' or nil
            end
            s.pending = nil
            s.generation = generation
            return false, err
        end
        -- A validated hand/back socket change keeps the same actor+item identity.
        -- Manager attachment fingerprints handle the visual rebind; do not clear IDs for 200ms.
        local signature = {}
        for _, row in ipairs(checked) do
            signature[#signature + 1] = table.concat({row.key, row.id, row.class}, '\31')
        end
        signature = table.concat(signature, '\30')
        -- Empty snapshots restore immediately; nonempty updates need two stable observations.
        if #checked == 0 then
            if s.sent ~= '' then
                local ok = send(key, {})
                if not ok then return false, 'Blueprint rejected empty identity snapshot' end
                s.sent = ''
            end
            s.pending = nil
            return true, 'empty'
        end
        if s.pending ~= signature or s.generation ~= generation then
            if s.sent ~= '' then
                local ok = send(key, {})
                if not ok then return false, 'Blueprint could not invalidate old identities' end
                s.sent = ''
            end
            s.pending = signature
            s.generation = generation
            return true, 'settling'
        end
        if s.sent ~= signature then
            if not send(key, checked) then return false, 'Blueprint rejected identity snapshot' end
            s.sent = signature
            return true, 'updated'
        end
        return true, 'unchanged'
    end
    return bridge
end
return M
