-- One sequence per bridge instance; preserve the deployed player protocol.
return function()
    local previewToken,previewSeq=nil,0
    local function previewFile(basename)
        local temp=os.getenv('TEMP') or os.getenv('TMP')
        if not temp or #temp==0 then return end
        return temp..'/PBZVoicePreview_R1/'..basename
    end
    local function readSmall(p,n)
        if not p then return end
        local f=io.open(p,'rb')
        if not f then return end
        local b=f:read(n+1);f:close()
        if b and #b<=n then return b end
    end
    local function previewRequest(key)
        local data=readSmall(previewFile('ready'),96)
        if not data then return nil,'player-not-ready' end
        local token,stamp=data:match('^(%x+) (%d+)$')
        local now=os.time()
        if not token or #token~=32 or math.abs(now-tonumber(stamp))>1 then return nil,'player-stale' end
        if token~=previewToken then previewToken=token;previewSeq=0 end
        local f=io.open(previewFile('request'),'wb')
        if not f then return nil,'request-open-failed' end
        previewSeq=previewSeq+1
        local seq=previewSeq
        local ok=f:write(('%s %d %d %s'):format(token,seq,now,key))
        if f:close() and ok then return token,seq end
        return nil,'request-write-failed'
    end
    return previewFile,readSmall,previewRequest
end
