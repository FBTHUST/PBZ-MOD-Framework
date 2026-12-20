-- PBZAssist VM only. Pull on demand: no tick, engine object or network work here.
local tmp=os.getenv('TEMP') or os.getenv('TMP')
if not tmp or tmp=='' then return nil end
local dir=tmp..'/PBZVoicePreview_R1/'
local function read(name,cap)
    local h=io.open(dir..name,'rb')
    if not h then return end
    local data=h:read(cap+1)
    h:close()
    if data and #data<=cap then return data end
end
local function snapshot()
    local id,at=(read('ready',128) or ''):match('^(%x+) (%d+)$')
    if not id or #id~=32 or math.abs(os.time()-tonumber(at))>2 then return nil,'offline' end
    local text=read('update.state',16384)
    if not text or text:sub(-1)~='\n' then return nil,'pending' end
    local s={}
    for line in text:gmatch('[^\n]+') do
        local k,v=line:match('^(%a[%w]*)=([^\r%z]*)$')
        if not k or s[k] then return nil,'invalid' end
        s[k]=v
    end
    if s.token~=id then return nil,'pending' end
    if s.status=='config_error' then return nil,'config_error' end
    if not s.status or not s.seq or not s.seq:match('^%d+$') or #s.seq>16 then return nil,'invalid' end
    for _,k in ipairs{'seq','mode','localBuild','remoteBuild','success','attempt'} do s[k]=tonumber(s[k]) end
    for _,k in ipairs{'auto','available','notify'} do s[k]=s[k]=='1' end
    return s
end

local pending
local actions={ON=true,SESSION=true,OFF=true,CHECK=true,IGNORE=true,LATER=true,RESET=true}
local function request(action,build)
    if not actions[action] then return nil,'invalid_action' end
    local s,why=snapshot()
    if not s then return nil,why end
    local now=os.time()
    if pending and pending.id==s.token and pending.seq>s.seq and
        math.abs(now-pending.at)<=15 then return nil,'busy' end
    if action=='IGNORE' or action=='LATER' then
        if not s.available or not build or build~=s.remoteBuild then return nil,'wrong_build' end
    else build=0 end
    local seq=math.max(s.seq+1,now*1000)
    local h=io.open(dir..'update.req','wb')
    if not h then return nil,'io' end
    local ok=h:write(string.format('%s %d %d %s %d\n',s.token,seq,now,action,build))
    if not h:close() or not ok then return nil,'io' end
    pending={id=s.token,seq=seq,at=now}
    return seq,s.token
end
return {read=snapshot,request=request}
