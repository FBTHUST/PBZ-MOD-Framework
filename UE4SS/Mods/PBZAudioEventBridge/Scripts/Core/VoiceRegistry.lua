-- Explicit opt-in. No scanning mod folders or executing user data as runtime logic.
return function(root)
    local function data(name)
        local f,err=loadfile(root..name,'t',{})
        assert(f,err)
        local v=f()
        assert(type(v)=='table',name)
        return v
    end
    local function module(name)
        local f,err=loadfile(root..name,'t',_ENV)
        assert(f,err)
        return f()
    end
    local spec=data('VoicePacks/index.lua')
    assert(spec.version==2 and type(spec.enabled)=='table')
    if next(spec.enabled)==nil then return nil,'no voice packs enabled' end
    local packs,owners={},{}
    for _,id in ipairs(spec.enabled) do
        assert(type(id)=='string' and id:match('^[%w_]+$') and not packs[id],'invalid or duplicate VoiceId')
        local dir='VoicePacks/'..id..'/'
        local p=data(dir..'profile.lua')
        assert(p.id==id and p.cueRoot:match('^/Game/[%w_/]+/$') and
            p.cuePrefix:match('^[%w_]+$') and p.wavePrefix:match('^[%w_]+$'))
        assert(not p.legacyManifest or id==spec.adapter,'shared legacy manifest')
        p.clips=data(p.legacyManifest and 'voice_clip_manifest.lua' or dir..'manifest.lua')
        assert(next(p.clips),'empty pack: '..id)
        p.routes=data(dir..'routes.lua')
        local validPaths={}
        for ev,path in pairs(p.routes) do
            local name=path:match('/([^/%.]+)%.')
            assert(ev:match('^%w+$') and name and name:sub(1,#p.cuePrefix)==p.cuePrefix and
                path==p.cueRoot..name..'.'..name and not validPaths[path] and p.clips[path],'bad route: '..ev)
            validPaths[path]=true
        end
        p.wavePattern='^'..p.cueRoot..p.wavePrefix..'(%w+_%d+)%.'
        for path,pool in pairs(p.clips) do
            assert(validPaths[path] and not owners[path],'bad cue: '..path)
            owners[path]=id
            assert(type(pool)=='table' and #pool>0)
            for _,x in ipairs(pool) do
                assert(x.key:match('^[%w_]+$') and x.key~='STOP' and x.seconds>0 and x.seconds<3600,'invalid clip')
            end
        end
        packs[id]=p
    end
    local adapter=assert(packs[spec.adapter],'missing native adapter')
    local api={version=2,adapter=adapter,selectVoice=module('Core/VoiceContext.lua'),player=module('Playback/ExternalPlayer.lua')}
    function api.get(id) return packs[id] end
    function api.isAdapter(id) return packs[id]~=nil end
    function api.asset(kind,event,id)
        if id then
            local p=packs[id]
            if p and kind=='C' and p.routes[event] then return p.routes[event] end
            if id~=adapter.id then return false end
        end
        local n=(kind=='C' and adapter.cuePrefix or adapter.wavePrefix)..event
        return adapter.cueRoot..n..'.'..n
    end
    function api.draw(id,path)
        local p=packs[id]
        local pool=p and p.clips[path]
        if pool then return pool[math.random(1,#pool)] end
    end
    local resolve=module('Core/Resolve.lua')
    function api.resolve(...) return resolve(api,...) end
    return api
end
