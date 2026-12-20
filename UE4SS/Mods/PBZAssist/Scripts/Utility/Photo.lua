-- R11: input is only a local player shutter. The helper binds to the foreground
-- PBZ client in this process. No desktop fallback, console command or polling capture.
local dir=...
local api={}
local mapOK,places=pcall(function()return assert(loadfile(dir..'Map65.lua'))()end)
local function call(name)
 local fn=api[name]
 if not fn then
  local err
  fn,err=package.loadlib(dir..'PBZFilm11.dll','luaopen_film_'..name)
  assert(fn,err or name)
  api[name]=fn
 end
 return fn(true)==true
end
local function atShutter(r,a)
 local ok,index,source=pcall(function()return places.sample(a)end)
 local id=(ok and type(index)=='number' and index>=0 and index<256) and index or 0
 local info=(r.optics or 0)+id*1048576+(r.english and 268435456 or 0)
 if not call('optreset') then return end
 for i=28,0,-1 do
  if not call(((info>>i)&1)==1 and 'opt1' or 'opt0') then call('optreset');return end
 end
 print(('[PBZPhoto] Map65 %s place=%d via=%s\n'):format(r.english and 'en' or 'zh',id,ok and source or 'unavailable'))
end
local function dimensions(path)
 local f=io.open(path,'rb')
 if not f then return end
 local head=f:read(24)
 local len=f:seek('end')
 local tail
 if len and len>40 then f:seek('end',-12);tail=f:read(12) end
 f:close()
 if not head or #head~=24 or not tail or #tail~=12 or head:sub(1,8)~='\137PNG\r\n\26\n'
  or head:sub(13,16)~='IHDR' or tail:sub(5,8)~='IEND' then return end
 local w,h=string.unpack('>I4I4',head,17)
 if w>=320 and h>=180 then return w,h end
end
-- Clean39: one exposure lease, shared by quick, studio and burst.
local lease
local function restore()
 local t=lease
 if not t then return end
 lease=nil
 for _,e in pairs(t.roots) do
  pcall(function()
   if t.a.valid(e.w) and e.w:GetRenderOpacity()==0 then e.w:SetRenderOpacity(e.opacity) end
  end)
 end
 if t.canvas then pcall(function()
  if t.a.valid(t.canvas) and not t.canvas.bShowHUD then t.canvas.bShowHUD=true end
 end) end
end
local function hide(t)
 local a=t.a
 local out={}
 a.lib('UMG','WidgetBlueprintLibrary'):GetAllWidgetsOfClass(a.pc,out,StaticFindObject('/Script/UMG.UserWidget'),true)
 -- UE4SS can return a UObject, a RemoteUnrealParam or an empty slot.
 local function object(v)
  if not v then return end
  local ok,good=pcall(a.valid,v)
  if ok and good then return v end
  local got,w=pcall(function()return v:get()end)
  if got and w then
   ok,good=pcall(a.valid,w)
   if ok and good then return w end
  end
 end
 local count,skipped=0,0
 local function mask(v)
  local w=object(v)
  if not w then skipped=skipped+1;return end
  local id=w:GetAddress()
  local alpha=w:GetRenderOpacity()
  if alpha>0 then
   t.roots[id]={w=w,opacity=alpha}
   w:SetRenderOpacity(0)
   assert(w:GetRenderOpacity()==0,'HUD opacity rejected')
  end
  count=count+1
 end
 local list=out.FoundWidgets or out
 if type(list)=='table' then
  for key,v in pairs(list) do if type(key)=='number' then mask(v) end end
 elseif list then list:ForEach(function(_,v)mask(v)end) end
 if not t.reported then
  t.reported=true
  print(('[PBZPhoto] Clean41 roots=%d skipped=%d\n'):format(count,skipped))
 end
 mask(a.hud)
 pcall(function()
  local h=a.pc:GetHUD()
  if a.valid(h) and h.bShowHUD then t.canvas=h;h.bShowHUD=false end
 end)
end
-- Film11 uses CREATE_NEW for three fixed pairs. Preserve interrupted proofs
-- under unique recovery names, never treat them as this shutter's output.
local active={}
local function park(path)
 local f,why,code=io.open(path,'rb')
 if not f then
  if code and code~=2 then error(why) end
  return
 end
 f:close()
 assert(path:match('/PBZ_Film11_Plain[123]%.png$') or path:match('/PBZ_Film11_Print[123]%.png$'),'invalid Film11 slot')
 assert(dimensions(path),'unrecognized draft, preserved: '..path)
 local stem=path:sub(1,-5)..'_Recovered_'..os.date('%Y%m%d_%H%M%S')
 for i=0,99 do
  local dst=stem..('_%02d.png'):format(i)
  local used,err,c=io.open(dst,'rb')
  if used then used:close()
  elseif c==2 then
   -- Windows rename fails if a destination already exists.
   assert(os.rename(path,dst))
   print('[PBZPhoto] recovered draft '..dst..'\n')
   return
  else error(err or 'cannot verify recovery path') end
 end
 error('no free recovery slot')
end
local function request(a,r)
 -- Resolve the optional provider before parking old photos or hiding any UI.
 if not api.optreset then
  assert(type(package.loadlib)=='function','photo backend unavailable')
  api.optreset=assert(package.loadlib(dir..'PBZFilm11.dll','luaopen_film_optreset'),'photo backend unavailable')
 end
 local root=a.sys:GetProjectSavedDirectory():ToString():gsub('\\','/'):gsub('/+$','')
 local suffix=tostring(r.id)..'.png'
 r.root=root
 r.original=root..'/PBZ_Film11_Plain'..suffix
 r.card=root..'/PBZ_Film11_Print'..suffix
 assert(not active[r.id],'proof still active')
 assert(root~='','invalid Film11 root')
 park(r.original);park(r.card)
 r.english=a.bindings and a.bindings.english==true
 local studio=a.studio
 local t=studio and studio.t
 if studio and not studio.quick and t then
  local mm=math.min(4095,math.max(0,math.floor((t.mm or 0)*10+.5)))
  local iris=t.dof==2 and math.min(255,math.floor((t.iris or 0)*10+.5)) or 0
  r.optics=mm*256+iris
 end
 r.frame=a.processed
 restore()
 lease={a=a,roots={}}
 local ok,e=pcall(hide,lease)
 if not ok then restore();error(e) end
end
local function expose(r,now,a)
 if now<r.start or now-r.start>5 then return false,r.english and 'Capture timed out' or '取图超时，未保存' end
 if not r.flash and lease then hide(lease) end
 if not r.sent then
  if a.processed-r.frame<2 then return end
  pcall(atShutter,r,a)
  if not call('begin'..r.id) then return false,r.english and 'Return to the game to capture' or '请在游戏窗口内拍照' end
  r.sent=true;active[r.id]=r
  print('[PBZPhoto] local window request '..r.id..'\n')
 end
 if call('failed') then
  active[r.id]=nil
  if call('device') then return false,r.english and 'Capture unavailable' or '窗口捕获服务不可用' end
  if call('frame') then return false,r.english and 'No frame. Try borderless mode.' or '未取得画面，请尝试无边框窗口' end
  if call('pixels') then return false,r.english and 'Window resized or frame empty' or '窗口尺寸变化或画面为空' end
  return false,r.english and 'Write failed. Check free space.' or '底片写入失败，请检查空间'
 end
 if not r.flash and call('exposed') then r.flash=now;restore() end
 if not call('ready') then return end
 local w,h=dimensions(r.original)
 local cw,ch=dimensions(r.card)
 if not w or cw~=w or ch<=h then return false,r.english and 'Incomplete preview. Not saved.' or '预览不完整，未保存' end
 r.w=w;r.h=h;r.ch=ch
 print(('[PBZPhoto] proof %d: %d x %d, shutter=%s awaiting choice\n'):format(r.id,w,h,tostring(call('sound'))))
 return true
end
local function poll(r,now,a)
 local ok,result,msg=pcall(expose,r,now,a)
 if not ok or result~=nil then restore() end
 if not ok then error(result) end
 return result,msg
end
local function decide(r,save,stamp)
 local key=(not save and 'reject' or stamp and 'print' or 'save')..r.id
 local ok=call(key)
 if ok then active[r.id]=nil end
 print('[PBZPhoto] '..key..' confirmed='..tostring(ok)..' '..r.root..'/PBZ_Native_*.png\n')
 return ok
end
return {request=request,poll=poll,decide=decide,drop=function() restore();if next(api) and call('drop') then active={} end end}
