-- PBZUpdate view adapter. Called by MediaPanel only while the manager is open.
-- No UObject, callback capturing a menu, network I/O or new global timer.
local actions={'OFF','SESSION','ON','CHECK','IGNORE','LATER'}
local modes={
 [0]={'仅手动检查 · 通过 GitHub Pages 联网','Manual only · Checks via GitHub Pages'},
 [1]={'每次启动游戏检查一次 · GitHub Pages','Once per game launch · GitHub Pages'},
 [2]={'每 24 小时检查一次 · GitHub Pages','Every 24 hours · GitHub Pages'}
}
local function notes(s,key)
 local lines={(s[key..'Title'] or '')..'   ·   '..(s.date or '')}
 for i=1,8 do
  local item=s[key..i]
  if item then lines[#lines+1]='  ◆  '..item end
 end
 return table.concat(lines,'\n')
end
local function presentation(s,now,manual,ack,err)
 if not s or not modes[s.mode] then return 0,false,'','' end
 if s.storage~='ok' then return 2,false,'无法保存检查设置，请检查写入权限','Cannot save update preferences' end
 if err then return 2,false,'未收到有效回执，请重试','No valid response. Please retry.' end
 if ack and s.reply=='wrong_build' then return 2,false,'版本信息已变更，请重新检查','Release changed. Check again.' end
 if s.status=='cached' or s.error=='network' or s.error=='invalid' then
  if s.error=='invalid' then return 2,false,'版本信息无效，请稍后重试','Invalid release data. Try again later.' end
  return 2,false,'连接失败，请稍后重试','Connection failed. Try again later.'
 end
 if s.status=='available' and s.available and (s.notify or manual) and s.remoteBuild and s.remoteVersion then
  return 3,s.notify,'发现新版本 v'..s.remoteVersion,'Update available: v'..s.remoteVersion
 end
 if ack and s.reply=='cooldown' then
  return 1,false,'刚刚检查过，请稍后再试','Checked recently. Please wait.'
 end
 if ack==5 then return 1,false,'已跳过此版本','This version was skipped' end
 if ack==6 then return 1,false,'已推迟 24 小时','Reminder snoozed for 24 hours' end
 if s.success and s.success>0 and now>=s.success and now-s.success<86400 then
  if s.status=='current' then return 1,false,'已是最新版本','Up to date' end
  if s.status=='withdrawn' then return 1,false,'暂无可用更新','No update published' end
  if s.status=='ahead' then return 1,false,'本地版本高于发布版本','Installed version is newer' end
 end
 local text=modes[s.mode]
 return 1,false,text[1],text[2]
end

return function(Life)
 local outstanding,last,poll,flash,preview,legacy
 local function clear()
  outstanding,last,poll,flash,preview,legacy=nil,nil,nil,nil,nil,nil
 end
 Life.onDrop(clear)
 return function(menu,api)
  local now=os.time()
  if legacy and math.abs(now-legacy)<10 then return end
  local ok,state=pcall(function() return menu:GetPropertyValue('PkgState') end)
  if not ok or type(state)~='number' then legacy=now;return end
  if menu:GetPropertyValue('PkgOpen') then return end
  local intent=menu:GetPropertyValue('PkgIntent')
  if not actions[intent] then intent=0 end
  if intent==0 and now==poll then return end
  poll=now
  if state==0 or (intent==0 and outstanding) then clear();poll=now end
  local s=api.read()
  if s and not modes[s.mode] then s=nil end
  if outstanding then
   if (not s or s.token==outstanding.id and s.seq<outstanding.seq) and math.abs(now-outstanding.at)<=15 then return end
   local match=s and s.token==outstanding.id and s.seq==outstanding.seq
   flash={op=match and outstanding.op or nil,err=not match,at=now}
   if match and outstanding.op==4 and (s.reply=='ok' or s.reply=='cooldown') and s.status=='available' then
    preview={id=s.token,seq=s.seq,build=s.remoteBuild}
   else preview=nil end
   outstanding=nil
  elseif intent~=0 then
   local seq,id
   if s then seq,id=api.request(actions[intent],menu:GetPropertyValue('PkgBuild')) end
   if seq then outstanding={seq=seq,id=id,op=intent,at=now};return end
   flash={err=true,at=now}
  end
  if flash and math.abs(now-flash.at)>=5 then flash=nil end
  local manual=preview and s and preview.id==s.token and preview.seq==s.seq and preview.build==s.remoteBuild
  local code,badge,zh,en=presentation(s,now,manual,flash and flash.op,flash and flash.err)
  local mode=s and s.mode or 0
  local version=s and s.localVersion and 'v'..s.localVersion or ''
  local build=code==3 and s.remoteBuild or 0
  local remote=code==3 and 'v'..s.remoteVersion or ''
  local cn=code==3 and notes(s,'zh') or ''
  local us=code==3 and notes(s,'en') or ''
  local key=table.concat({mode,code,badge and 1 or 0,zh,en,version,build,remote,cn,us},'\0')
  if intent~=0 or state~=code or last~=key then
   menu:PkgSync(mode,code,badge,version,remote,build,zh,en,cn,us)
   last=key
  end
 end
end

