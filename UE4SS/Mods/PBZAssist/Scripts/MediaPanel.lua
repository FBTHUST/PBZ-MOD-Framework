-- PBZAssist: independent from combat routing, actual preview cues come from the focused DA.
local function str(v)
 if type(v)=='string' then return v end
 if v==nil then return '' end
 return v:ToString()
end
local function prop(o,k)return o:GetPropertyValue(k)end
local function valid(o)return o and o:IsValid()end
local function same(a,b)return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end
local function percent(n,d)
 if type(n)~='number' or n~=n or n<0 or n>100 then return d end
 return math.floor(n+.5)
end
-- VoiceLevel26: read only the event's existing controller. No additional polling or stored world references.
local function characterGain(controller)
    if not controller then return 100 end
    local ok,level,muted=pcall(function()
        return controller:GetPropertyValue('CharacterVoiceVolume'),controller:GetPropertyValue('CharacterVoiceMuted')
    end)
    if not ok then return 100 end
    if muted==true then return 0 end
    if type(level)~='number' or level~=level or level<0 or level>100 then return 100 end
    return math.floor(level+.5)
end
local function characterKey(key,controller)
    if key=='STOP' then return key end
    local gain=characterGain(controller)
    if gain==100 then return key end
    return 'v:'..gain..':'..key
end
local function active(was,hp,max,t)
 if not hp or not max or max<=0 or hp<=0 or hp>max or hp~=hp or max~=max then return false end
 return hp*100<=max*t+0.0001 or (was and hp<max and hp*100<max*(t+3))
end
local function draw(reg,profile,pool)
 if not valid(profile) or not pool:match('^[A-Za-z]+$') then return end
 local id=str(prop(profile,'VoiceId'))
 local pack=reg and reg.get(id)
 if not pack then return end
 local list=prop(profile,pool..'Pool')
 if not list or #list>512 then return end
 local eligible={}
 for i=1,#list do
  local cue=list[i]
  if valid(cue) then
   local path=cue:GetFullName():match('^%S+ (.+)$')
   if path and pack.clips[path] and #pack.clips[path]>0 then eligible[#eligible+1]=path end
  end
 end
 if #eligible>0 then return reg.draw(id,eligible[math.random(#eligible)]) end
end
local function ipc(temp)
 local token,seq='',0
 local function read(file)
  local h=io.open(temp..file,'rb');if not h then return end
  local s=h:read(4609);h:close();if s and #s<=4608 then return s end
 end
 local function ready()
  local t,s=(read('ready') or ''):match('^(%x+) (%d+)$')
  if not t or #t~=32 or math.abs(os.time()-tonumber(s))>2 then return end
  if t~=token then token=t;seq=0 end
  return t
 end
 local function send(i,msg)
  if not ready() or msg:find('[\r\n%z]') then return end
  local h=io.open(temp..'panel'..i,'wb');if not h then return end
  seq=seq+1
  local receipt=token..' '..seq
  local ok=h:write(receipt..' '..os.time()..' '..msg..'\n')
  if h:close() and ok then return receipt end
 end
 local function ack(i,key)
  if not key then return end
  local s=read('panel'..i..'.ack') or ''
  if s:sub(1,#key+1)==key..' ' and s:sub(-1)=='\n' then return s:sub(#key+2,-2) end
 end
 return send,ack,read,ready
end
local function install(H,root,source,Life)
 local audio=root..'../../PBZAudioEventBridge/Scripts/'
 local success,reg=pcall(function()return assert(loadfile(audio..'Core/VoiceRegistry.lua','t',_ENV))()(audio) end)
 if not success then print('[PanelAudio] voice index not ready\n');reg=nil end
 local send,ack,read,ready=ipc(assert(os.getenv('TEMP') or os.getenv('TMP'))..'/PBZVoicePreview_R1/')
 local lastUI,lastMenu,lastPawn,serial,request,preview,pool,picker,song,playing,front
 local lastMusic,lastBeat,musicKey,prevState='',0,nil,''
 local pickStart,previewStart,prevMusicState=0,0,''
 local localSeq=os.time()*1000
 local toggle,seek,seekNum,seekId,seenClock,manual,paused,fadeUntil=0,0,0,0,nil,false,false,0
 local suppressTitle,seekWait,playingBefore=0,0,false
 local function clearTransport()
  manual=false;paused=false;seekId=0;seekWait=0;seenClock=nil;fadeUntil=0
 end
 local function music(on,vol,path,control,watch)
  local line=(control or (on and '1' or '0'))..'|'..vol..'|'..path
  if line~=lastMusic or ((on or watch or fadeUntil>os.time()) and os.time()~=lastBeat) then
   lastBeat=os.time()
   musicKey=send(1,line)
   if musicKey then lastMusic=line end
  end
 end
 local function fmt(n)
  n=math.floor(n/1000)
  return string.format('%02d:%02d',math.floor(n/60),n%60)
 end
 local function clock(menu)
  if prop(menu,'DeckDragging') then return end
  if seekWait>0 then seekWait=seekWait-1;return end
  local line=read('panel.clock')
  if not line or line==seenClock then return end
  local t,stamp,mode,pos,len,id=line:match('^(%x+) (%d+) (%a+) (%d+) (%d+) (%d+)%s*$')
  if not t or t~=ready() or math.abs(os.time()-tonumber(stamp))>2 then return end
  pos,len=tonumber(pos),tonumber(len)
  local p=len>0 and math.min(1000,math.floor(pos*1000/len+.5)) or 0
  menu:DeckTime(p,fmt(pos),fmt(len),mode=='play' or mode=='fade')
  seenClock=line
 end
 local function stopPreview()
  if preview then send(0,'STOP') end
  preview,pool,prevState=nil,nil,''
 end
 local function reset()
  lastMenu,lastUI,lastPawn,request,picker,serial,front=nil,nil,nil,nil,nil,nil,nil
  clearTransport();playing=false
  stopPreview();music(false,0,'')
 end
 Life.onDrop(reset)
 local function cursor(pc)
  local t=ready();local state=read('panel.focus')
  local visible=prop(pc,'bShowMouseCursor')
  local returned=t and state==t..' 1' and front~=state
  if t and state and #state==34 then front=state end
  if not visible or returned then
   pc:SetPropertyValue('bShowMouseCursor',true)
   if not picker and (not t or state==t..' 1') then
    local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
    if valid(lib) then lib:SetInputMode_GameAndUIEx(pc,nil,0,false,false) end
   end
  end
 end
 local lastSongTitle,lastSongBeat
 -- Copy02: optional, uses the existing 120 ms menu loop; isolated from audio errors.
 local hasCopy,pump=pcall(function() return assert(loadfile(root..'NoticeCopy.lua'))()(root) end)
 local copyWarned=false
 local hasUpdates,pumpUpdates=pcall(function() return assert(loadfile(root..'UpdatePanel.lua'))()(Life) end)
 local updateWarned=false
 local function panel(ui,menu,pc)
  if hasUpdates and _G.PBZUpdate then
   local ok,why=pcall(pumpUpdates,menu,_G.PBZUpdate)
   if not ok and not updateWarned then print('[PBZUpdate] '..tostring(why)..'\n');updateWarned=true end
  end
  if hasCopy then
   local ok,why=pcall(pump,menu)
   if not ok and not copyWarned then print('[NoticeCopy] '..tostring(why)..'\n');copyWarned=true end
  end
  local lang=prop(menu,'MenuEnglishR072')
  local function tr(en,zh)return lang and en or zh end
  local function status(s)menu:SongStatus(s) end
  local function feedback(k,s)menu:AuditionFeedback(k,s) end
  if not same(lastMenu,menu) then
   stopPreview();lastMenu=menu;serial=nil;request=prop(menu,'SongPickerRequest') or 0;front=nil;picker=nil
   toggle=prop(menu,'DeckToggle') or 0;seek=prop(menu,'DeckSeek') or 0;seenClock=nil
  end
  pcall(cursor,pc)
  local page=prop(menu,'CurrentPage')
  local number=prop(menu,'PreviewSerial')
  if page~=2 then stopPreview();serial=number
  elseif serial~=number then
   serial=number;stopPreview()
   local k=str(prop(menu,'PreviewPoolName'))
   if k~='' then
    local clip=draw(reg,prop(menu,'AuditionProfile'),k)
    if not clip then feedback('',tr('No mapped audio','该池暂无外播映射'))
    else
     pool=k;preview=send(0,characterKey(clip.key,ui));previewStart=os.time()
     if not preview then feedback('',tr('Player unavailable','播放器未就绪')) end
    end
   end
  end
  if preview then
   local result=ack(0,preview)
   if result and result~=prevState then
    prevState=result
    if result=='playing' then feedback(pool,tr('Playing','播放中'))
    else
     preview=nil;feedback('',result=='end' and '' or tr('Playback failed','试听失败'))
    end
   elseif os.time()-previewStart>60 or (prevState=='' and os.time()-previewStart>3) then
    stopPreview();feedback('',tr('Player timed out','播放器未回应'))
   end
  end
  local pick=prop(menu,'SongPickerRequest')
  if pick~=request then
   request=pick
   if pick==0 then picker=nil;suppressTitle=0;lastSongTitle=nil
   elseif page==4 then
    if not picker then picker=send(2,'PICK');pickStart=os.time() end
    if not picker then
     status(tr('Player unavailable','播放器未就绪'));suppressTitle=os.time()+4
    else status(tr('Selecting audio…','正在选择音频…')) end
   end
  end
  if picker then
   local result=ack(2,picker)
   if result=='opening' then result=nil end
   if result or os.time()-pickStart>300 then
    picker=nil;prevMusicState='';lastSongTitle=nil
    if result and result:sub(1,5)=='path ' then menu:SongPicked(result:sub(6));suppressTitle=0
    elseif result=='cancel' then menu:MusicSync()
    else
     suppressTitle=os.time()+5
     if result=='busy' then status(tr('Audio picker already open','选曲窗口已打开，请检查任务栏'))
     elseif result=='focus' then status(tr('Return to the game and retry','请切回游戏后重试'))
     else status(tr('Unable to select audio','未能选择音频，请重试')) end
    end
   end
  end
  if suppressTitle>os.time() then return end
  if page==4 and not picker and str(prop(ui,'LowHealthMusicCustomPath'))=='' and prevMusicState~='missing' and prevMusicState~='error' and (not lastSongTitle or lastSongBeat~=os.time()) then
   local name='DefaultTrack'
   for _,ext in ipairs({'.wav','.m4a','.mp3'}) do
    local f=io.open(audio..'Player/Music/DefaultTrack'..ext,'rb')
    if f then f:close();name=name..ext;break end
   end
   local title=tr('Default  /  ','默认  /  ')..name
   if not lastSongTitle or lastSongTitle~=title or lastSongBeat~=os.time() then
    status(title);lastSongTitle=title;lastSongBeat=os.time()
   end
  elseif page~=4 then lastSongTitle=nil end
  if page==4 and not picker then
   local state=ack(1,musicKey)
   if state and state~=prevMusicState then
    prevMusicState=state
    if state=='missing' or state=='error' then status(tr('Missing or invalid default audio','默认音乐 不存在或无法解码'))
    elseif state=='fallback' then status(tr('Using default: DefaultTrack','自选文件失效，已使用默认 DefaultTrack'))
    else menu:MusicSync() end
   end
  end
 end
 local function tick()
  local ui,p,pc,sample=source()
  if not ui then if lastUI then reset() end;return end
  if not same(lastPawn,p) or not same(lastUI,ui) then reset();lastUI=ui;lastPawn=p end
  local menu=prop(ui,'Menu')
  if prop(ui,'MenuOpen') and valid(menu) then panel(ui,menu,pc)
  elseif lastMenu then stopPreview();lastMenu=nil;picker=nil;front=nil end
  local deck
  if lastMenu and prop(menu,'CurrentPage')==4 then deck=prop(menu,'DeckToggle') end
  local watching=deck~=nil
  local master=prop(ui,'MasterEnabled')
  local enabled=master and prop(ui,'LowHealthMusicEnabled')
  if not watching then manual=false;seenClock=nil;if not playing then paused=false end end
  local hp,max
  if enabled or watching then hp,max=sample() end
  local previous=playing
  local threshold=enabled and math.max(1,percent(prop(ui,'LowHealthMusicThreshold'),50))
  playing=enabled and active(playing,hp,max,threshold) or false
  local safe=master and hp and max and hp>0 and max>0 and hp<=max
  if safe then
   local host=prop(ui,'Host')
   local mgr=valid(host) and host.CinematicManager
   local workers=valid(mgr) and mgr.Workers
   safe=pc.bCinematicMode~=true and not (workers and #workers>0)
  end
  if previous and not playing then
   if enabled and safe and not paused then fadeUntil=os.time()+4 end
   paused=false;manual=false;seekId=0
  end
  if playing or not safe or not enabled then fadeUntil=0 end
  if not safe then clearTransport();playing=false end
  if watching then
   local action=deck
   if action~=toggle then
    toggle=action
    if safe then
     if not playing and not manual then manual=true;paused=false;fadeUntil=0
     else paused=not paused end
    end
   end
   local k=prop(menu,'DeckSeek')
   if seek~=k then
    seek=k
    if safe then
     seekNum=math.min(1000,math.max(0,prop(menu,'DeckPosition') or 0))
     localSeq=localSeq+1;seekId=localSeq;seekWait=3
     if not playing and not manual then manual=true;paused=true end
    end
   end
   clock(menu)
  end
  local vol=prop(ui,'LowHealthMusicMuted') and 0 or percent(prop(ui,'LowHealthMusicVolume'),80)
  local path=str(prop(ui,'LowHealthMusicCustomPath'))
  local on=playing or manual
  if not on then seekId=0 end
  local state=on and (paused and 'P' or '1') or (fadeUntil>os.time() and 'F' or '0')
  local resume=prop(ui,'LowHealthMusicResume')
  local ctl=state..','..(resume and '1' or '0')..','..(watching and '1' or '0')..','..seekId..','..seekNum
  if resume==nil then ctl=state end
  music(on,vol,path,ctl,watching)
 end
 local errors=0
 local function safe()
  if Life.blocked() then return end
  local ok,err=pcall(tick)
  if not ok then
   if errors<3 then print('[PanelAudio] '..tostring(err)..'\n') end
   errors=errors+1
  end
 end
 LoopInGameThreadWithDelay(120,safe)
 return safe
end
return {install=install,active=active,draw=draw,ipc=ipc}
