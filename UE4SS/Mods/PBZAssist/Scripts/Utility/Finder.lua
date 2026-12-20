-- Transparent viewfinder; text uses the shipped PBZ font. No focus or pointer capture.
return function(a,M,dir)
 local ui={nodes={},labels={},icons={},lines={},tabs={},rows={},swatches={},ticks={},keys={}}
 local canvas=a.hud.Field
 local function rgb(r,g,b,o) return {R=r,G=g,B=b,A=o or 1} end
 local dark=rgb(.006,.009,.012,.81)
 local soft=rgb(.008,.012,.015,.64)
 local accent=rgb(1,.83,.035)
 local hair=rgb(1,1,1,.24)
 local milk=rgb(1,1,1,.84)
 local function make(kind,color)
  local n=StaticConstructObject(StaticFindObject('/Script/UMG.'..kind),a.hud.WidgetTree)
  assert(a.valid(n),kind)
  local item={n=n}
  ui.nodes[#ui.nodes+1]=item
  local slot=canvas:AddChildToCanvas(n);slot:SetZOrder(24+#ui.nodes)
  n:SetVisibility(1);item.slot=slot
  if color then n:SetColorAndOpacity(color) end
  return item
 end
 local function show(o,b)
  if o.shown~=b then o.n:SetVisibility(b and 3 or 1);o.shown=b end
 end
 local zoom60=1
 local skins={}
 local function box(o,x,y,w,h)
  if x==nil then show(o,false);return end
  local z=zoom60
  x,y,w,h=x*z,y*z,w*z,h*z
  if o.skin and not o.bound then
   local id=o.skin
   local ok,e=pcall(function()
    local tex=skins[id]
    if not tex then
     tex=a.lib('Engine','KismetRenderingLibrary'):ImportFileAsTexture2D(a.pawn,dir..'UI60'..id..'.png')
     assert(a.valid(tex),'missing texture '..id)
     skins[id]=tex
    end
    o.n:SetBrushFromTexture(tex,false)
   end)
   if not ok then
    o.n:SetColorAndOpacity(o.fallback)
    print('[PBZStudio][UI60] icon fallback '..tostring(e)..'\n')
   end
   o.bound=true
  end
  if o.size60 then
   local r=o.size60*z
   if o.scaled~=r then
    if not pcall(function()o.n:SetRenderScale({X=r,Y=r})end) then r=1 end
    o.scaled=r
   end
   -- UWidget default pivot is centre, scale a full-size text slot about its centre.
   x=x+(w-w/r)*.5;y=y+(h-h/r)*.5;w=w/r;h=h/r
  end
  if o.x~=x or o.y~=y then o.slot:SetPosition({X=x,Y=y});o.x=x;o.y=y end
  if o.w~=w or o.h~=h then o.slot:SetSize({X=w,Y=h});o.w=w;o.h=h end
  show(o,true)
 end
 local function rect(c)return make('Image',c) end
 local function label(justify)
  local o=make('TextBlock')
  o.n:SetFont(a.hud.Notice.Font)
  if justify and not pcall(function()o.n:SetJustification(justify)end) then
   pcall(function()o.n.Justification=justify end)
  end
  o.n:SetShadowOffset({X=1,Y=1});o.n:SetShadowColorAndOpacity(rgb(0,0,0,.92))
  return o
 end
 local text=a.lib('Engine','KismetTextLibrary')
 local function say(o,x,y,w,s,opacity,size)
  if not s or s=='' then show(o,false);return end
  if o.last~=s then o.n:SetText(text:Conv_StringToText(s));o.last=s end
  if o.alpha~=opacity then o.n:SetRenderOpacity((opacity or 1)*(o.fade or 1));o.alpha=opacity end
  o.size60=size or (o.drawer and .81 or 1)
  box(o,x,y,w,32*o.size60)
 end
 function ui:destroy()
  for _,o in ipairs(self.nodes) do pcall(function() o.n:RemoveFromParent() end) end
  self.nodes={};skins={}
 end
 -- Finder60: all layout is in 1080-design units; UMG input is already DPI corrected.
 local function icon(id,fallback)
  local o=rect(rgb(1,1,1))
  o.skin=id;o.fallback=fallback
  return o
 end
 local function build60(self)
  local first=#self.nodes+1
  self.tray=icon('Tray',soft)
  self.selected=rect(rgb(1,1,1,.032));self.bar=rect(rgb(1,.86,.12,.64))
  -- Reuse controls across tabs. Nothing is allocated on open, hover or drag.
  for i=1,7 do
   local o={face=rect(rgb(1,1,1,.10)),tip={rect(milk),rect(milk),rect(milk),rect(milk)},
    rail=rect(rgb(1,1,1,.21)),fill=rect(accent),zero=rect(milk),rim=rect(dark),thumb=rect(milk)}
   o.name=label();o.value=label(2);self.rows[i]=o
  end
  self.switches={}
  for i=1,2 do self.switches[i]={rect(rgb(1,1,1,.18)),rect(rgb(1,.83,.035,.64)),rect(rgb(1,1,1))} end
  self.resets={}
  for i=1,8 do self.resets[i]={rect(rgb(1,1,1,.025)),label(1)} end
  self.split=rect(hair);self.group=label();self.resetBG=rect(rgb(1,1,1,.095));self.resetText=label(1)
  self.ranges={}
  for i=1,3 do
   self.ranges[i]={name=label(),value=label(2),rail=rect(rgb(1,1,1,.19)),
    fill=rect(accent),detent=rect(milk),rim=rect(dark),handle=rect(milk)}
  end
  -- UTextBlock takes FSlateColor, not the flat tint used by UImage.
  local tinted=pcall(function()
   self.group.n:SetColorAndOpacity({SpecifiedColor=rgb(1,.82,.003),ColorUseRule=0})
  end)
  if not tinted then print('[PBZStudio][UI61] heading tint unavailable\n') end
  self.chip=rect(accent)
  for i=1,12 do
   self.swatches[i]={tile=rect(dark),pic=rect(rgb(1,1,1)),name=label()}
  end
  self.number=label();self.filmMark=rect(accent)
  self.drawerFirst=first
  self.drawerLast=#self.nodes
  for i=first,#self.nodes do self.nodes[i].drawer=true end
  self.corners={}
  for i=1,8 do self.corners[i]=rect(milk) end
  self.caption=label();self.titleLine=rect(rgb(1,.85,.09,.85));self.dot=icon('Gem',accent)
  for i=1,4 do self.tabs[i]=icon('Tab'..i,dark) end
  self.up=icon('Up',milk);self.down=icon('Down',milk)
  self.modes={icon('Mode',dark),rect(rgb(.92,.78,.23,.15)),rect(accent),label(1),label(1)}
  self.status=icon('Shade',soft);self.led=icon('Gem',accent)
  self.transport={pBox=icon('KeyS',soft),gBox=icon('KeyS',soft),p=label(1),g=label(1),
   hold=icon('CruisePause',soft),live=icon('CruiseLive',soft)}
  self.pause=label(1);self.radiusLabel=label(1)
  self.gauge=icon('Shade',soft);self.rule=rect(hair);self.level=rect(rgb(1,1,1,.45));self.absolute=rect(accent)
  for i=1,43 do self.ticks[i]=rect(milk) end
  self.pin=rect(accent);self.arrow=icon('Index',accent)
  self.focus=label(1);self.optics=label(1)
  self.minus=label(1);self.plus=label(1)
  self.shutter=icon('Snap',dark)
  self.keyline=rect(hair)
  for i=1,5 do
   self.keys[i]={icon((i==2 or i==1) and 'Key' or 'KeyS',dark),label(1),label()}
  end
  local rt={bg=icon('Time',dark),name=label(),track=rect(hair),fill=rect(milk),pin=rect(milk),
   home=icon('Key',dark),back=label(1),help=label(),ticks={},seconds={},gems={}}
  for i=1,41 do rt.ticks[i]=rect(milk) end
  for i=1,6 do rt.seconds[i]=label(1) end
  for i=1,8 do rt.gems[i]=icon('Gem',accent) end
  self.timebar=rt
  self.toast=rect(dark);self.note=label()
 end
 function ui:init()
  self.back=rect(rgb(.006,.008,.01))
  self.image=make('Image')
  for i=1,4 do self.lines[i]=rect(rgb(1,1,1,.22)) end
  build60(self)
  self.drop={shade=rect(rgb(.001,.002,.003,.48)),body=rect(rgb(.012,.017,.022,.99)),
   highlight=rect(rgb(1,.83,.035,.17)),edge=rect(accent),mark=rect(accent),items={}}
  for i=1,8 do self.drop.items[i]=label();self.drop.items[i].drawer=true end
  -- Slate blurs only pixels below this slot, never the proof or controls.
  local ok,why=pcall(function()
   local layer=make('BackgroundBlur')
   layer.n:SetBlurStrength(18)
   self.paperBlur=layer
  end)
  if not ok then print('[PBZPhoto] BackgroundBlur unavailable '..tostring(why)..'\\n') end
  self.dim=rect(rgb(.004,.009,.019,self.paperBlur and .21 or .42))
  -- Film65. Layer order: blur, dim, shadow, ivory keyline, actual export texture, controls.
  self.penumbra=rect(rgb(.001,.002,.002,.16))
  self.shadow=rect(rgb(.001,.002,.002,.48))
  self.paperMat=rect(rgb(.98,.945,.863));self.proof=rect(rgb(1,1,1))
  self.counter=label();self.decision=label(1);self.mark=rect(accent)
  self.paused={rect(accent),rect(accent)}
  self.actions={}
  for _,k in ipairs({'stamp','back','prev','next'}) do
   local key={base=icon(k=='back' and 'Key' or 'KeyS',soft),key=label(1),caption=label()}
   if k=='stamp' then
    -- Review69: 4x coverage masks. Keep text live and input in design units.
    key.rail=icon('HD69Rail',hair)
    key.knob=icon('HD69Knob',rgb(1,1,1))
   end
   self.actions[k]=key
  end
  local save={face=icon('HD69Save',accent),rim=icon('HD69Enter',rgb(0,0,0,0))}
  self.actions.save=save
  save.key=label(1);save.caption=label(1)
  for _,o in ipairs({save.key,save.caption}) do
   pcall(function()
    o.n:SetColorAndOpacity({SpecifiedColor=rgb(.008,.006,.002),ColorUseRule=0})
    o.n:SetShadowOffset({X=0,Y=0})
   end)
  end

  self.frameGlow=rect(rgb(1,.98,.95,.63))
 end
 function ui:blank()
  zoom60=1
  for _,o in ipairs(self.nodes) do show(o,false) end
  self.hit=nil
 end
 function ui:failure(msg)
  local v=a.layout:GetViewportSize(a.pc);local d=a.layout:GetViewportScale(a.pc)
  local x=v.X/d*.5-180;local y=v.Y/d*.7
  box(self.toast,x,y,360,54);say(self.note,x+12,y+14,342,msg)
 end
 function ui:flash(elapsed)
  local v=a.layout:GetViewportSize(a.pc);local d=a.layout:GetViewportScale(a.pc)
  if elapsed<.28 then
   box(self.frameGlow,0,0,v.X/d,v.Y/d)
   self.frameGlow.n:SetRenderOpacity((1-elapsed/.28)^2)
  else show(self.frameGlow,false) end
 end
 local function texture(target,path)
  local tex=a.lib('Engine','KismetRenderingLibrary'):ImportFileAsTexture2D(a.pawn,path)
  assert(a.valid(tex),'texture not imported')
  target.n:SetBrushFromTexture(tex,false)
 end
 function ui:detach()
  pcall(function()self.proof.n:SetBrushResourceObject(nil)end)
  self.current=nil
  show(self.proof,false)
 end
 function ui:paper(s,now,mx,my)
  local r=s.review
  if not r.initial then self:blank();r.initial=true end
  local vp=a.layout:GetViewportSize(a.pc);local dpi=a.layout:GetViewportScale(a.pc)
  if dpi<=0 or vp.X<=0 or vp.Y<=0 then return end
  local W,H=vp.X/dpi,vp.Y/dpi
  local req=s.proofs[r.index]
  local path=r.stamp and req.card or req.original
  local en=req.english
  if self.current~=path then
   self:detach()
   local ok,err=pcall(texture,self.proof,path)
   r.readable=ok;self.current=path
   if not ok then print('[PBZPhoto] import failed '..tostring(err)..'\n') end
  end
  zoom60=math.min(W/1580,H/1080)
  W,H,mx,my=W/zoom60,H/zoom60,mx/zoom60,my/zoom60
  local t=math.max(0,math.min(1,(now-r.born)/.28))
  local iw,ih=req.w,r.stamp and req.ch or req.h
  local k=math.min(W*.786/iw,(H*.788)/ih)*(1-.025*(1-t)^3)
  local w,h=iw*k,ih*k
  local x,y=(W-w)/2,H*.489-h*.5
  local gap=math.max(44,math.min(96,W*.03))
  if self.paperBlur then box(self.paperBlur,0,0,W,H) end
  box(self.dim,0,0,W,H)
  if r.readable then
   box(self.penumbra,x-6,y-2,w+20,h+26)
   box(self.shadow,x+8,y+14,w,h)
   box(self.paperMat,x-3,y-3,w+6,h+6)
   box(self.proof,x,y,w,h)
  else
   show(self.penumbra,false);show(self.paperMat,false);show(self.shadow,false);show(self.proof,false)
  end
  local down=H-82
  local paused=(s.cruise and s.cruise.owns) or s.paperPause
  local hint=not r.readable and (en and 'Preview failed. Retake photo.' or '底片无法加载，请返回重拍') or r.warning or not paused and (en and 'Live    ·    Unsaved' or '暂停不可用    ·    待保存')
  if hint and hint:find('\n',1,true) then
   local width=math.min(1040,W-2*gap-510)
   say(self.decision,(W-width)/2,down-10,width,hint,.95,.8)
   box(self.decision,(W-width)/2,down-10,width,88)
  else
   say(self.decision,W*.5-186+(hint and 0 or 16),down+11,372,hint or en and 'Paused    ·    Unsaved' or '已暂停    ·    待保存',.94,1.04)
  end
  for i,o in ipairs(self.paused) do
   if hint then show(o,false) else box(o,W*.5-115+(i-1)*10,down+16,4,20) end
  end
  say(self.counter,gap+22,36,392,(en and 'Film    /    Review      %02d  /  %02d' or '影录    /    选片      %02d  /  %02d'):format(r.index,#s.proofs),1,1.14)
  box(self.mark,gap,38,6,29)
  local hover
  local function hot(id,x,y,w)
   if mx>=x and mx<=x+w and my>=y and my<=y+54 then hover=id;return true end
   return false
  end
  local function key(id,x,y,w,code,title,active)
   local o=self.actions[id]
   local inside=hot(id,x,y,w)
   local kw=id=='back' and 55 or 36
   box(o.base,x,y+11,kw,32)
   say(o.key,x,y+14,kw,code,1,.9)
   say(o.caption,x+kw+14,y+11,w-kw-13,title,inside and 1 or .93,1.08)
   if not o.rail then return end
   local xx=x+(en and 191 or 153)
   if o.active~=active or o.inside~=inside then
    local color=active and rgb(1,inside and .86 or .72,.042) or rgb(.22,.235,.24,.93)
    o.rail.n:SetColorAndOpacity(color)
    o.active=active;o.inside=inside
   end
   -- Photo paper switch, independent from the saved print.
   box(o.rail,xx,y+14,54,26)
   box(o.knob,xx+(active and 31 or 3),y+17,20,20)
  end
  local function hideAction(id)
   local o=self.actions[id]
   show(o.base,false);show(o.key,false);show(o.caption,false)
   if o.rail then show(o.rail,false);show(o.knob,false) end
  end
  key('back',W-gap-(en and 165 or 125),25,en and 165 or 125,'Esc',en and (s.quick and 'Discard' or 'Retake') or s.quick and '放弃' or '重拍')
  key('stamp',gap,down,en and 250 or 212,'V',en and 'Photo strip' or '相纸信息',r.stamp)
  if #s.proofs>1 then
   key('prev',gap,H*.46,56,'←','');key('next',W-gap-36,H*.46,56,'→','')
  else hideAction('prev');hideAction('next') end
  local button=self.actions.save
  local left=W-gap-214
  local lit=hot('save',left,down,214)
  local state=(not r.readable) and 0 or lit and 2 or 1
  if state~=button.state then
   button.state=state
   local col=state==0 and rgb(.45,.43,.35) or state==2 and rgb(1,.89,.196) or rgb(1,.742,.045)
   button.face.n:SetColorAndOpacity(col)
  end
  box(button.face,left,down,214,52)
  local rx=left+32
  box(button.rim,rx,down+10,65,32)
  if not button.rim.tinted and skins.HD69Enter then
   button.rim.n:SetColorAndOpacity(rgb(.009,.008,.005))
   button.rim.tinted=true
  end
  say(button.key,rx,down+13,65,'Enter',1,.94)
  say(button.caption,left+108,down+8,85,en and 'Save' or '保存',1,1.23)
  zoom60=1
  self:flash(now-(req.flash or r.born))
  return hover
 end

 -- Pure viewfinder geometry. No persistent debug lines in the world or the photo.
 local function drawRange(ui,s,v,W,H,now)
  local ac=s.cruise and (s.rewind or s.cruise)
  local g=ui.range
  if not (ac and ac.debugRange and v and v.loc and v.rot and v.fov and not s.pop) then
   if g and g.active then for _,o in ipairs(g.all) do show(o,false) end;g.active=false end
   return
  end
  if not g then
   local k=#ui.nodes
   g={all={},dots={},meters={}};ui.range=g
   g.plate=rect(dark);g.tag=label(1);g.track=rect(rgb(.55,.55,.55,.8));g.fill=rect(accent);g.thumb=rect(accent);g.value=label(1)
   for i=1,72 do g.dots[i]=rect(i%3==0 and accent or rgb(.12,.94,1,.95)) end
   for i=1,5 do g.meters[i]=label(1) end
   for i=k+1,#ui.nodes do g.all[#g.all+1]=ui.nodes[i] end
  end
  g.active=true
  local center=ac.frame and ac.frame.center or ac.origin
  local loc,rot=v.loc,v.rot
  local y,p,r=math.rad(rot.Yaw),math.rad(rot.Pitch),math.rad(rot.Roll or 0)
  local cy,sy,cp,sp,cr,sr=math.cos(y),math.sin(y),math.cos(p),math.sin(p),math.cos(r),math.sin(r)
  local f=W*.5/math.tan(math.rad(v.fov*.5))
  local function mark(o,x,y,z,labelText,sz)
   local dx,dy,dz=center.X+x-loc.X,center.Y+y-loc.Y,center.Z+z-loc.Z
   local along=dx*cy+dy*sy
   local depth=along*cp+dz*sp
   if depth<10 then show(o,false);return end
   local right,up=dy*cy-dx*sy,dz*cp-along*sp
   local u=W*.5+f*(right*cr-up*sr)/depth
   local v=H*.5-f*(right*sr+up*cr)/depth
   if u<5 or u>W-5 or v<5 or v>H-5 then show(o,false);return end
   if labelText then say(o,u-43,v-32,86,labelText) else box(o,u-sz/2,v-sz/2,sz,sz) end
  end
  local radius=ac.radius
  for i=1,48 do
   local q=i*math.pi/24
   mark(g.dots[i],radius*math.cos(q),radius*math.sin(q),0,nil,i%3==0 and 8 or 5)
  end
  for i=1,24 do
   local q=i*math.pi/12;local d=radius*math.cos(q)
   mark(g.dots[48+i],-sy*d,cy*d,radius*math.sin(q),nil,5)
  end
  for i=1,5 do
   local d=radius*i/5
   local dir=y+math.rad((i-3)*6)
   mark(g.meters[i],math.cos(dir)*d,math.sin(dir)*d,0,('%.0f m'):format(d/100))
  end
  local dist=math.sqrt((loc.X-center.X)^2+(loc.Y-center.Y)^2+(loc.Z-center.Z)^2)
  box(g.plate,W*.5-213,148,426,84)
  local x=W*.5-180
  local pct=math.max(0,math.min(1,(radius-1000)/4000))
  ui.hit.radius=x
  box(g.track,x,204,360,4);box(g.fill,x,204,math.max(1,360*pct),4)
  box(g.thumb,x+360*pct-6,196,12,20)
  say(g.value,x-25,153,155,('回溯半径 %.0f m'):format(radius/100))
  say(g.tag,W*.5-52,153,252,'点按 Alt · 拖动 10–50 m')
 end
 function ui:paint(s,v,now)
  zoom60=1;self.hit=nil
  local t=s.t
  local vp=a.layout:GetViewportSize(a.pc);local dpi=a.layout:GetViewportScale(a.pc)
  if dpi<=0 or vp.X<1 or vp.Y<1 then return end
  local W,H=vp.X/dpi,vp.Y/dpi
  local x,y,w,h=0,0,W,H
  if s.ind then
   local aw,ah=M.size(t,false);local k=math.min(W/aw,H/ah)
   w,h=aw*k,ah*k;x,y=(W-w)/2,(H-h)/2
   box(self.back,0,0,W,H)
   if v then box(self.image,x,y,w,h) else show(self.image,false) end
  else
   show(self.back,false);show(self.image,false)
  end
  if s.clean then
   for _,o in ipairs(self.nodes) do if o~=self.back and o~=self.image then show(o,false) end end
   return
  end
  local q=t.grid==3 and .381966 or t.grid==4 and .5 or 1/3
  for i=1,2 do
   if t.grid==1 or (t.grid==4 and i==2) then
    show(self.lines[i],false);show(self.lines[i+2],false)
   else
    local r=i==1 and q or 1-q
    box(self.lines[i],x+r*w,y,1,h);box(self.lines[i+2],x,y+r*h,w,1)
   end
  end
  local k=math.min(H/1080,W/1580)
  W,H=W/k,H/k
  zoom60=k
  local m=math.floor(math.min(60,W*.031))
  local l,top,hat,rh,slideH,groupH=410,102,66,50,50,64
  local section,selected,rows=M.page(s)
  local base=top+hat
  local inputs=section==1
  local regular=inputs and 5 or #rows
  local margin,bottomGap=8,8
  local trackX=m+24;local trackW=l-76
  local tileH=81
  local extra=section==3 and tileH*3+10 or 0
  local bh=regular*rh+margin+bottomGap+extra+(inputs and groupH+#self.ranges*slideH or 0)
  local open=not not (s.drawer or s.pop)
  if self.open~=open then
   self.start60=now;self.open=open;self.from60=self.phase60 or 0
  end
  local elapsed=math.min(1,math.max(0,(now-self.start60)/.17))
  local phase=self.from60+((open and 1 or 0)-self.from60)*(1-(1-elapsed)^3)
  self.phase60=phase
  local canUse=open and phase>.98
  self.hit={ui60=true,k=k,x=m,y=top,w=l,hat=hat,section=section,drawer=canUse}
  for i,tab in ipairs(self.tabs) do
   if i==section then box(tab,m,top,l,hat) else show(tab,false) end
  end
  box(self.up,open and m+l-34 or nil,top+25,22,16)
  box(self.down,not open and m+l-34 or nil,top+25,22,16)
  if phase>0 then
   base=base-19*(1-phase)
   if self.opacity60~=phase then
    for i=self.drawerFirst,self.drawerLast do
     local o=self.nodes[i]
     o.fade=phase
     o.n:SetRenderOpacity((o.alpha or 1)*phase)
    end
    self.opacity60=phase
   end
   box(self.tray,m,base-4,l,bh+4)
   local pitch=(l-26)/4
   local tilesY=base+12
   for i,o in ipairs(self.swatches) do
    if section==3 then
     local tx=m+13+((i-1)%4)*pitch;local ty=tilesY+math.floor((i-1)/4)*tileH
     local tw=pitch-7;local th=tileH-8
     if o.loaded==nil then
      local ok,e=pcall(texture,o.pic,dir..'InkView'..i..'.png')
      o.loaded=ok;if not ok then print('[PBZPhoto] chip '..i..' '..tostring(e)..'\n') end
     end
     if t.look==i then box(self.chip,tx-2,ty-2,tw+4,th+4) end
     box(o.tile,tx,ty,tw,th)
     if o.loaded then
      local ph=math.min(th-27,tw*9/16)
      box(o.pic,tx,ty,tw,ph)
      if o.last~=(t.look==i) then o.last=t.look==i;o.pic.alpha=o.last and 1 or .84;o.pic.n:SetRenderOpacity(o.pic.alpha*phase) end
     end
     say(o.name,tx+tw*.5-20,ty+th-28,65,M.rows[11][3][i],t.look==i and 1 or .78)
    else show(o.tile,false);show(o.pic,false);show(o.name,false) end
   end
   if section==3 then
    show(self.filmMark,false);show(self.number,false)
   else show(self.chip,false);show(self.number,false);show(self.filmMark,false) end
   base=base+extra+margin
   local groupY=base+regular*rh
   local slidersY=groupY+groupH
   local resetX,resetY=m+l-118,groupY+24
   self.hit={ui60=true,k=k,drawer=canUse,tilesY=tilesY,tileH=tileH,pitch=pitch,x=m,y=top,w=l,hat=hat,rowY=base,rh=rh,n=regular,section=section,
     sliderY=slidersY,slideH=slideH,tx=trackX,tw=trackW,rx=resetX,ry=resetY}
   local active=inputs and selected>5
   local sy=active and slidersY+(selected-6)*slideH or base+(selected-1)*rh
   local sh=active and slideH or rh
   box(self.selected,m+8,sy,l-16,sh);box(self.bar,m+8,sy+4,2,sh-8)
   local fieldW=210
   local fieldX=m+l-24-fieldW
   local edge=trackX+trackW
   -- Hit boxes share the rendered geometry. Never reset by dragging past a rail.
   self.hit.resets={}
   for i,o in ipairs(self.resets) do
    local id=rows[i]
    if id and type(M.rows[id][3])=='number' then
     local cy=i<=regular and base+(i-.5)*rh or slidersY+(i-5.5)*slideH
     local x=edge+14
     box(o[1],x,cy-17,36,34)
     say(o[2],x,cy-14,36,'↺',i==selected and 1 or .85)
     self.hit.resets[i]={x=x,cy=cy,id=id}
    else show(o[1],false);show(o[2],false) end
   end
   local english=a.bindings and a.bindings.english
   for i,sw in ipairs(self.switches) do
    if section==2 then
     local on=t[M.rows[rows[i]][2]]==2
     local x=m+l-82;local y=base+rh*(i-.5)
     box(sw[1],x,y-13,58,26)
     if on then box(sw[2],x,y-13,58,26) else show(sw[2],false) end
     box(sw[3],x+(on and 33 or 4),y-10,21,20)
    else for _,piece in ipairs(sw) do show(piece,false) end end
   end
   for i,o in ipairs(self.rows) do
    local id=rows[i]
    local visible=i<=regular
    local toggle=id==24 or id==27
    local row=M.rows[id]
    local enum=visible and type(row[3])=='table'
    local hover=i==selected
    local y0=base+(i-1)*rh
    if visible then
     local textY=y0+(enum and (rh-27)*.5 or 2)
     say(o.name,trackX,textY,toggle and 192 or 142,toggle and english and (id==24 and "Depth of field" or "Foreground blur") or id==1 and "焦距" or row[1],hover and 1 or .90)
     local right=toggle and m+l-95 or enum and m+l-61 or id==8 and edge-30 or edge
     local value=toggle and english and (t[row[2]]==2 and "On" or "Off") or M.value(t,id)
     if id==10 then
      local d=t.focus==3 and t.manual or (v and v.depth or t.dist)
      value=('%d cm'):format(math.floor(d+.5))
     end
     say(o.value,right-158,textY,158,value,hover and 1 or .94)
    else show(o.name,false);show(o.value,false) end
    if visible and (id==8 or (enum and not toggle)) then
     local open=s.pop and s.pop.id==id or false
     local style=open and 2 or hover and 1 or 0
     if o.style~=style then
      o.face.n:SetColorAndOpacity(open and rgb(.93,.76,.05,.21) or rgb(1,1,1,hover and .17 or .10))
      for _,v in ipairs(o.tip) do v.n:SetColorAndOpacity(open and accent or milk) end
      o.style=style
     end
     local bx,bw,by,bh=fieldX,fieldW,y0+7,rh-14
     if id==8 then bx=edge-114;bw=114;by=y0+1;bh=29 end
     box(o.face,bx,by,bw,bh)
     for k,v in ipairs(o.tip) do
      local half=9-k*2
      box(v,bx+bw-16-half,by+bh/2+(open and 4-2*k or 2*k-6),2*half,2)
     end
    else
     show(o.face,false);for _,v in ipairs(o.tip) do show(v,false) end
    end
    if visible and not enum then
     local cy=y0+rh-11
     local n=t[row[2]]
     if id==10 and t.focus~=3 then n=v and v.depth or t.dist end
     local pos=math.floor(M.position(id,n)*trackW+.5)
     local sz=hover and 12 or 10
     box(o.rail,trackX,cy-2,trackW,4)
     if pos>0 then box(o.fill,trackX,cy-2,pos,4) else show(o.fill,false) end
     if row[3]<0 and row[4]>0 then
      box(o.zero,trackX+math.floor(M.position(id,0)*trackW+.5)-1,cy-5,2,10)
     else show(o.zero,false) end
     box(o.rim,trackX+pos-12,cy-sz/2-1,24,sz+2)
     box(o.thumb,trackX+pos-11,cy-sz/2,22,sz)
     if o.lit~=hover then
      o.fill.n:SetColorAndOpacity(hover and accent or rgb(.87,.91,.95,.72))
      o.thumb.n:SetColorAndOpacity(rgb(1,.965,.89))
      o.lit=hover
     end
    else
     show(o.rail,false);show(o.fill,false);show(o.zero,false);show(o.rim,false);show(o.thumb,false)
    end
   end
   local drop=self.drop
   if s.pop and rows[selected]==s.pop.id then
    local row=M.rows[s.pop.id];local entries=M.options(s.pop.id)
    local step=36;local listH=#entries*step
    local listY=sy+rh+4
    if listY+listH+8>H then listY=sy-listH-6 end
    listY=math.max(8,math.min(listY,H-listH-8))
    self.hit.list={x=fieldX,y=listY,w=fieldW,h=listH,step=step}
    box(drop.shade,fieldX-3,listY-2,fieldW+6,listH+12)
    box(drop.body,fieldX,listY-4,fieldW,listH+8)
    box(drop.edge,fieldX,listY-4,fieldW,2)
    box(drop.highlight,fieldX,listY+(s.pop.at-1)*step,fieldW,step)
    local current=M.optionIndex(s.pop.id,t[row[2]])
    if math.abs(M.optionValue(s.pop.id,current)-t[row[2]])<.001 then
     box(drop.mark,fieldX+11,listY+(current-.5)*step-3,6,6)
    else show(drop.mark,false) end
    for k,item in ipairs(drop.items) do
     say(item,fieldX+28,listY+(k-1)*step+(step-27)*.5,fieldW-30,entries[k],k==s.pop.at and 1 or .84)
    end
   else
    show(drop.shade,false);show(drop.body,false);show(drop.edge,false)
    show(drop.highlight,false);show(drop.mark,false)
    for _,item in ipairs(drop.items) do show(item,false) end
   end
   if inputs then
    box(self.split,m+18,groupY+10,l-36,1)
    say(self.group,m+23,resetY+2,151,'键鼠控制',1)
    box(self.resetBG,resetX,resetY,96,30)
    say(self.resetText,resetX,resetY+1,96,'R  重置',.92)
   else
    show(self.split,false);show(self.group,false);show(self.resetBG,false);show(self.resetText,false)
   end
   for i,o in ipairs(self.ranges) do
    if inputs then
     local id=rows[5+i];local row=M.rows[id];local n=s.prefs[row[2]]
     local hot=selected==5+i
     local y0=slidersY+(i-1)*slideH;local cy=y0+slideH-11
     local pos=math.floor(trackW*M.gainPosition(id,n)+.5)
     say(o.name,trackX,y0+5,214,row[1],hot and 1 or .91)
     say(o.value,edge-91,y0+5,91,tostring(n)..'%')
     box(o.rail,trackX,cy-2,trackW,4)
     box(o.fill,trackX,cy-2,pos,4)
     box(o.detent,trackX+trackW/2-1,cy-5,2,10)
     local size=hot and 12 or 10
     box(o.rim,trackX+pos-12,cy-size/2-1,24,size+2)
     box(o.handle,trackX+pos-11,cy-size/2,22,size)
     if o.hot~=hot then
      o.fill.n:SetColorAndOpacity(hot and accent or rgb(.87,.91,.95,.72))
      o.handle.n:SetColorAndOpacity(rgb(1,.965,.89));o.hot=hot
     end
    else
     for _,key in ipairs({'name','value','rail','fill','detent','rim','handle'}) do show(o[key],false) end
    end
   end
  else
   if self.opacity60 then
    for i=self.drawerFirst,self.drawerLast do show(self.nodes[i],false) end
    self.opacity60=nil
   end
  end
  local g=self.hit
  local right=W-m;local bottom=H-30
  local cx=W/2
  for i=0,3 do
   local x=i%2==0 and 20 or W-22
   local y=i<2 and 18 or H-20
   box(self.corners[2*i+1],i%2==0 and x or x-24,y,26,2)
   box(self.corners[2*i+2],x,i<2 and y or y-24,2,26)
  end
  say(self.caption,m+5,42,206,'PBZ   /   拍照模式',1,.94)
  box(self.titleLine,m+190,55,69,1.5);box(self.dot,m+254,51,9,9)
  local buttons=self.modes
  local mx,my=math.floor(cx-161),41
  g.modeX=mx;g.modeY=my
  box(buttons[1],mx,my,322,46)
  local xx=mx+(s.cruise and 161 or 0)
  box(buttons[2],xx+3,my+3,155,40);box(buttons[3],xx+12,my+42,137,3)
  say(buttons[4],mx,my+10,161,'1   跟随',s.cruise and .72 or 1,.90)
  say(buttons[5],mx+161,my+10,161,'2   巡航',s.cruise and 1 or .72,.90)
  local area=s.rewind or s.cruise
  box(self.status,right-282,28,301,62)
  if s.cruise then
   local active=area.debugRange
   g.pause=right-245;g.scope=right-105;g.scopeY=38
   -- Cruise72: keep state separate from the shortcut and preserve both click regions.
   local r=self.transport
   local en=a.bindings and a.bindings.english
   local paused=s.cruise.owns
   local x,y=g.pause,g.scopeY+21
   box(r.pBox,x,y-13,26,26);say(r.p,x,y-10,26,'P',1,.72)
   box(r.hold,paused and x+35 or nil,y-12,26,24)
   box(r.live,not paused and x+35 or nil,y-12,26,24)
   local mode=paused and (en and 'Paused' or '已暂停') or (en and 'Live' or '实时')
   say(self.pause,x+66,y-11,62,mode,1,en and .76 or .84)
   box(self.led,x+130,y-4,8,8)
   box(r.gBox,g.scope+5,y-13,26,26);say(r.g,g.scope+5,y-10,26,'G',1,.72)
   say(self.radiusLabel,g.scope+33,y-11,66,('%.0f m'):format((area.radius or 3000)/100),active and 1 or .88,.88)
  else
   for _,o in pairs(self.transport) do show(o,false) end
   box(self.led,right-242,54,9,9)
   say(self.pause,right-236,47,244,('跟随   ·   %d × %d'):format(math.floor(vp.X+.5),math.floor(vp.Y+.5)),1,.86)
   show(self.radiusLabel,false)
  end
  drawRange(self,s,v,W,H,now)
  local function key(i,x,y,w,cap,desc)
   local pair=self.keys[i]
   box(pair[1],x,y,w,34)
   say(pair[2],x,y+6,w,cap,1,.80)
   say(pair[3],x+w+10,y+6,65,desc,1,.86)
  end
  -- A: a click on the rail maps to the whole 18..135mm interval. The engraved
  -- scale slides under the fixed centre index, hairline below shows absolute travel.
  local len=math.min(398,W*.218);local start=cx-len/2
  local ly=bottom-14
  g.start=start;g.len=len;g.bottom=bottom;g.right=right
  local lens=M.position(1,t.mm)
  box(self.gauge,cx-306,bottom-78,612,88)
  box(self.rule,start,ly+5,len,2)
  box(self.level,lens>0 and start or nil,ly+5,len*lens,2)
  box(self.absolute,start+len*lens-3,ly+3,6,6)
  local offset=t.mm/2
  local cut=math.floor(offset)
  for i,o in ipairs(self.ticks) do
   local n=cut+i-22
   local x=cx+(n-offset)*len/40
   if x>=start and x<=start+len then
    local lit=n>=9 and n<=67
    if o.lit~=lit then o.n:SetRenderOpacity(lit and 1 or .25);o.lit=lit end
    local h=n%5==0 and 13 or 6
    box(o,math.floor(x),ly-h,1.4,h)
   else show(o,false) end
  end
  box(self.arrow,cx-9,ly-26,18,12)
  box(self.pin,cx-1.5,ly-15,3,24)
  local has=t.dof==2
  say(self.focus,cx-(has and 171 or 83),ly-59,166,('%.1f mm'):format(t.mm),1,1.05)
  local d=v and v.depth or (t.focus==3 and t.manual or nil)
  say(self.optics,cx+7,ly-57,184,has and ('f/%.1f    ·    %s'):format(t.iris,d and ('%.2f m'):format(d/100) or '—') or nil,.94,.83)
  key(4,start-75,ly-25,42,'C');key(5,start+len+33,ly-25,42,'V')
  say(self.minus,start-33,ly-22,33,'−',1,.9)
  say(self.plus,start+len,ly-22,33,'+',1,.9)
  local sx=right-112;local sy=H-182
  g.snapX=sx;g.snapY=sy
  local press=s.press60 and math.max(0,1-(now-s.press60)/.14) or 0
  local radius=58-5*press
  box(self.shutter,sx-radius,sy-radius,radius*2,radius*2)
  box(self.keyline,sx-91,sy-36,1,72)
  key(3,sx-224,sy-39,46,'F','对焦')
  key(2,sx-238,sy+6,60,'Ctrl','净屏')
  key(1,sx-61,sy+64,64,'空格','拍照')
  -- Exact span (may be shorter than 5 seconds); never reuse the old centre hitbox.
  local rt=self.timebar
  if s.cruise and s.rewind and s.rewind.span>0 then
   local ac=s.rewind
   local full=math.min(624,start-m-102)
   local ty=H-84;local x0=m+178
   local tw=full-294;local live=m+full-92
   local pin=x0+tw*math.max(0,math.min(1,1+ac.offset/ac.span))
   g.time={x=x0,y=ty,w=tw,live=live}
   box(rt.bg,m,ty-47,full,76)
   say(rt.name,m+48,ty-22,88,'时光回溯',1,.9)
   box(rt.track,x0,ty+5,tw,1.5)
   box(rt.fill,x0,ty+5,math.max(1,pin-x0),1.5)
   for i,o in ipairs(rt.ticks) do
    local h=(i-1)%8==0 and 12 or 5
    box(o,x0+(i-1)*tw/40,ty+2-h,1,h)
   end
   local short=tw<270 or ac.span<.5
   for i,o in ipairs(rt.seconds) do
    local n=(6-i)*ac.span/5
    local text=i==6 and '当前' or ('−%s s'):format((('%.1f'):format(n):gsub('%.0$','')))
    say(o,x0-28+(i-1)*tw/5,ty-38,56,(not short or i==1 or i==6) and text or nil,.95,.7)
   end
   box(rt.pin,pin-3,ty-13,6,24)
   for i,o in ipairs(rt.gems) do
    local mark=ac.highlights and ac.highlights[i]
    local f=mark and ac.hero[mark]
    local ratio=f and 1+(f.time-ac.mark)/ac.span
    if ratio and ratio>=0 and ratio<=1 then box(o,x0+tw*ratio-5,ty+8,10,10) else show(o,false) end
   end
   box(rt.home,live,ty-26,81,35)
   say(rt.back,live,ty-19,81,'回现场',ac.frame and 1 or .68,.79)
   local info=ac.frame and ('%.2f s'):format(ac.offset) or '当前'
   say(rt.help,m+10,ty-80,full-10,(s.cursor or ac.frame) and (info..'      T 高光    Z / X 逐帧') or nil,.95,.82)
  elseif self.hadTime then
   for _,o in ipairs({rt.bg,rt.name,rt.track,rt.fill,rt.pin,rt.home,rt.back,rt.help}) do show(o,false) end
   for _,list in ipairs({rt.ticks,rt.seconds,rt.gems}) do for _,o in ipairs(list) do show(o,false) end end
  end
  self.hadTime=g.time~=nil
  local msg=s.queue and s.queue.at>now+.45 and ('定时拍摄    %d'):format(math.ceil(s.queue.at-now)) or now<(s.untilAt or 0) and s.msg or ''
  if msg=='' then show(self.toast,false);show(self.note,false)
  else
   local x0=math.max(m,W*.5-165)
   local ty=bottom-210
   if msg:find('照片已保存\n',1,true) or msg:find('Photo saved\n',1,true) then
    local w=math.min(1080,W-2*m)
    x0=(W-w)/2
    box(self.toast,x0,ty-42,w,88)
    say(self.note,x0+18,ty-32,w-36,msg)
    box(self.note,x0+18,ty-32,w-36,72)
   else
    box(self.toast,x0,ty,330,46);say(self.note,x0+18,ty+10,303,msg)
   end
  end
  zoom60=1
 end
 function ui:pointer(s,x,y,click,held)
  local g=self.hit
  if not held then s.drag=nil end
  if not g or s.clean or g.section~=s.page then s.drag=nil;return end
  x,y=x/g.k,y/g.k
  local u=x-g.x
  if click and u>=0 and u<g.w and y>=g.y and y<g.y+g.hat then
   local tab=math.max(1,math.min(4,math.floor((u-5)/90)+1))
   if u>=365 or s.page==tab then s.drawer=not s.drawer
   else s.page=tab;s.row=1;s.drawer=true end
   s.drag=nil
   if s.pop then return 'dismiss' end
   return
  end
  if s.pop then
   local list=g.list
   if list and x>=list.x and x<list.x+list.w and y>=list.y and y<list.y+list.h then
    local i=math.floor((y-list.y)/list.step)+1
    if x~=s.pop.x or y~=s.pop.y then s.pop.at=i;s.pop.x=x;s.pop.y=y end
    if click then return 'pick',i end
   elseif click then
    return 'dismiss'
   end
   return
  end
  if click and g.pause and y>=g.scopeY and y<g.scopeY+42 then
   if x>=g.pause and x<g.pause+128 then return 'pause' end
   if x>=g.scope and x<=g.right then return 'range' end
  end
  if g.radius and held then
   if click and x>=g.radius-10 and x<=g.radius+370 and math.abs(y-206)<=18 then s.drag='scopeRadius' end
   if s.drag=='scopeRadius' then return 'radius',10+40*math.max(0,math.min(1,(x-g.radius)/360)) end
  elseif s.drag=='scopeRadius' then s.drag=nil end
  local rt=g.time
  if rt and s.rewind and not s.queue then
   local at=x-rt.x
   if click and x>=rt.live and x<=rt.live+81 and y>=rt.y-26 and y<=rt.y+9 then return 'rewind',false end
   if click and at>=-12 and at<=rt.w+12 and y>=rt.y-37 and y<=rt.y+19 then s.drag='time' end
   if s.drag=='time' then return 'rewind',math.min(1,math.max(0,at/rt.w)) end
  elseif s.drag=='time' then s.drag=nil end
  if click and g.modeX and x>=g.modeX and x<g.modeX+322 and y>=g.modeY and y<g.modeY+46 then
   return 'mode',x<g.modeX+161 and 1 or 2
  end
  if click and g.drawer and u>=0 and u<g.w then
   if g.section==3 and y>=g.tilesY and y<g.tilesY+g.tileH*3 and u>=13 and u<g.w-13 then
    local i=1+math.floor((u-13)/g.pitch)+4*math.floor((y-g.tilesY)/g.tileH)
    if i<=12 and (u-13)%g.pitch<g.pitch-7 and (y-g.tilesY)%g.tileH<g.tileH-8 then s.row=1;return 'look',i end
    return
   end
   for i,b in pairs(g.resets) do
    if x>=b.x-2 and x<=b.x+38 and math.abs(y-b.cy)<=19 then
     s.row=i;s.drag=nil;return 'reset',b.id
    end
   end
   if g.section==1 then
    if x>=g.rx and x<=g.rx+96 and y>=g.ry and y<=g.ry+30 then return 'resetInput' end
    if y>=g.sliderY and y<g.sliderY+#self.ranges*g.slideH then
     local i=math.floor((y-g.sliderY)/g.slideH)
     s.row=6+i
     if (y-g.sliderY)%g.slideH>=g.slideH-32 and x>=g.tx-10 and x<=g.tx+g.tw+10 then
      local _,_,ids=M.page(s);s.drag=ids[s.row]
     end
    end
   end
   local j=1+math.floor((y-g.rowY)/g.rh)
   if j>=1 and j<=g.n then
    s.row=j
    local _,_,rows=M.page(s)
    local id=rows[j]
    local dy=(y-g.rowY)%g.rh
    if type(M.rows[id][3])=='table' or (id==8 and dy<29) then return 'expand' end
    if dy>=g.rh-30 and x>=g.tx-10 and x<=g.tx+g.tw+10 then
     s.drag={id=id,row=j,page=s.page}
    end
   end
  end
  if type(s.drag)=='table' then
   if s.page~=s.drag.page or s.row~=s.drag.row then s.drag=nil;return end
   return 'assign',M.fromTrack(s.drag.id,(x-g.tx)/g.tw)
  end
  if s.drag==22 or s.drag==23 or s.drag==26 then
   local _,_,ids=M.page(s)
   if s.page~=1 or ids[s.row]~=s.drag then s.drag=nil;return end
   return M.rows[s.drag][2],M.gainValue(s.drag,(x-g.tx)/g.tw)
  end
  local dx,dy=x-g.snapX,y-g.snapY
  if click then
   if dx*dx+dy*dy<=58^2 or (math.abs(dx)<=64 and dy>=64 and dy<=98) then return 'shutter' end
   if dx>=-238 and dx<=-96 then
    if dy>=-39 and dy<=-5 then return 'focus60' end
    if dy>=6 and dy<=40 then return 'clean' end
   end
   if y>=g.bottom-45 and y<=g.bottom+10 and x>=g.start-75 and x<=g.start+g.len+75 then
    if x<g.start then return 'zoom',-1 elseif x>g.start+g.len then return 'zoom',1 end
    s.drag=true
   end
  end
  if s.drag==true then return 'mm',M.fromTrack(1,(x-g.start)/g.len) end
 end
 return ui
end
