-- Wire IDs are 1-based and append-only. 0 is unbound. Same manifest as keys.py.
local names={"Divide","L","ThumbMouseButton","ThumbMouseButton2","A","B","C","D","E","F","G","H","I","J","K","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","Zero","One","Two","Three","Four","Five","Six","Seven","Eight","Nine","F1","F2","F3","F4","F5","F6","F7","F8","F9","F10","F11","F12","NumPadZero","NumPadOne","NumPadTwo","NumPadThree","NumPadFour","NumPadFive","NumPadSix","NumPadSeven","NumPadEight","NumPadNine","Add","Subtract","Multiply","Decimal","Left","Right","Up","Down","Home","End","Insert","PageUp","PageDown","Delete","SpaceBar","Comma","Period","Semicolon","Apostrophe","LeftBracket","RightBracket","Backslash","Hyphen","Equals","Enter","Tab","Tilde","CapsLock"}
local labels={"Num /","L","Mouse 4","Mouse 5","A","B","C","D","E","F","G","H","I","J","K","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","0","1","2","3","4","5","6","7","8","9","F1","F2","F3","F4","F5","F6","F7","F8","F9","F10","F11","F12","Num 0","Num 1","Num 2","Num 3","Num 4","Num 5","Num 6","Num 7","Num 8","Num 9","Num +","Num -","Num *","Num .","Left","Right","Up","Down","Home","End","Insert","PageUp","PageDown","Delete","Space",",",".",";","'","[","]","\\","-","=","Enter","Tab","~","CapsLock"}
return function()
 local function make(i) if i and names[i] then return {KeyName=FName(names[i])} end end
 local b={wheel=make(2),name='L',code=2,wait=0,english=false,direct={},armed=false}
 local function read(c)
  return c:GetPropertyValue('KeysWheel'),c:GetPropertyValue('KeysQuick'),c:GetPropertyValue('KeysView'),c:GetPropertyValue('KeysCamera'),c:GetPropertyValue('KeysEnglish')
 end
 function b:sync(c,force)
  local addr=c:GetAddress()
  if not force and addr==self.addr and self.wait>0 then self.wait=self.wait-1;return false end
  self.wait=30
  local ok,w,q,f,p,en=pcall(read,c)
  self.english=ok and en==true
  if not ok or not names[w] or names[w]=='B' then w,q,f,p=2,0,0,0 end
  if addr==self.addr and w==self.code and q==self.q and f==self.f and p==self.p then return false end
  local changed=self.addr~=nil
  self.addr,self.code,self.q,self.f,self.p=addr,w,q,f,p
  self.wheel,self.name=make(w),labels[w]
  self.direct={};self.any=false;self.armed=false
  local taken={[w]=true}
  for i,id in ipairs({q or 0,f or 0,p or 0}) do
   if names[id] and names[id]~='B' and not taken[id] then self.direct[i]=make(id);taken[id]=true;self.any=true end
  end
  return changed
 end
 function b:press(pc,allow)
  if not self.any then return end
  if not allow then self.armed=false;return end
  local found
  for i=1,3 do
   local k=self.direct[i]
   if k and pc:IsInputKeyDown(k) then
    if self.armed and pc:WasInputKeyJustPressed(k) and not found then found=i end
   end
  end
  self.armed=true
  return found
 end
 -- Keep the chosen wheel item (and its on-disk preference) even on a failed shot.
 function b:invoke(a,i,now)
  local first,quick=a.first,a.quick
  a.first,a.quick=i==2,i==1
  local ok,msg=pcall(a.use,a,true,now)
  a.first,a.quick=first,quick
  if not ok then error(msg) end
 end
 function b:hide()
  if self.plate then
   for _,o in ipairs(self.plate) do pcall(function()o:SetVisibility(1)end) end
   self.plateVisible=false
  end
 end
 -- Wheel68: icon-only Badge35. All keys including L use one dynamic glyph.
 -- Keep the replacement on the same canvas below Wheel44's blur (Z8).
 function b:badge(a,w,h,alpha)
  if self.hud~=a.hud then
   self.hud=a.hud;self.plate={};self.slots={};self.failed=nil
   self.glyph=nil;self.plateVisible=false
   local function attach(o,z)
    o:SetVisibility(1)
    local slot=a.hud.Field:AddChildToCanvas(o)
    slot:SetZOrder(z)
    table.insert(self.plate,o);table.insert(self.slots,slot)
   end
   for i,class in ipairs({'Image','Image','TextBlock'}) do
    local o=StaticConstructObject(StaticFindObject('/Script/UMG.'..class),a.hud.WidgetTree)
    attach(o,3+i)
    if i<3 then o:SetColorAndOpacity(i==1 and {R=.97,G=.88,B=.69,A=1} or {R=.012,G=.009,B=.008,A=1})
    else o:SetFont(a.hud.Notice.Font);if not pcall(function()o:SetJustification(1)end) then o.Justification=1 end end
   end
   -- Already mounted by the settings screen. No synchronous package load.
   pcall(function()
    local cl=StaticFindObject('/Game/Mods/PBZCharacterTemplate/Core/UI/Widgets/WBP_ModKeyGlyph.WBP_ModKeyGlyph_C')
    if not a.valid(cl) then return end
    local n=a.lib('UMG','WidgetBlueprintLibrary'):Create(a.pc,cl,a.pc)
    if not a.valid(n) then return end
    -- BadgeFade19: composite the rounded outline, key fill and label at full
    -- opacity. Fade only the finished keycap, not its individual Slate brushes.
    local rc=StaticFindObject('/Script/UMG.RetainerBox')
    if not a.valid(rc) then return end
    local group=StaticConstructObject(rc,a.hud.WidgetTree)
    if not a.valid(group) then return end
    group:SetRetainRendering(true)
    n:SetVisibility(3)
    if not a.valid(group:AddChild(n)) then return end
    attach(group,7);self.glyph=n
   end)
  end
  if not self.plateVisible or self.pw~=w or self.ph~=h or self.last~=self.code then
   local mouse=self.code==3 or self.code==4
   local label=mouse and (self.code==3 and 'M4' or 'M5') or self.name
   local native=self.glyph and pcall(function()self.glyph:RenderBinding(self.code,self.name)end)
   -- Native WBP: 44 high keys, 59.2 mouse; keep aspect ratio and cap long names.
   local scale=mouse and .42 or math.max(.40,.52-.014*math.max(0,#label-2))
   local width=math.ceil(math.max(46,28+16*#label)*scale)
   if mouse then width=20 end
   if not native then width=math.min(78,math.max(25,12+10*#label)) end
   self.shift=math.max(0,width-28)
   local x,y=w-50-self.shift,h*.5+21
   local function rect(i,l,t,s,r,visible)
    local slot=self.slots[i]
    slot:SetPosition({X=l,Y=t});slot:SetSize({X=s,Y=r})
    self.plate[i]:SetVisibility(visible and 3 or 1)
   end
   if native then
    for i=1,3 do self.plate[i]:SetVisibility(1) end
    self.plate[4]:SetRenderScale({X=scale,Y=scale})
    rect(4,x+width*.5-171,y-37,342,74,true)
    self.plate[4]:RequestRender()
   else
    if self.plate[4] then self.plate[4]:SetVisibility(1) end
    rect(1,x,y-11,width,22,true)
    rect(2,x+1,y-10,width-2,20,true)
    local k=math.min(.74,(width-5)/(12*#label))
    self.plate[3]:SetRenderScale({X=k,Y=k})
    rect(3,x+width*.5-70,y-13,140,28,true)
    self.plate[3]:SetText(a.lib('Engine','KismetTextLibrary'):Conv_StringToText(label))
   end
   self.pw,self.ph,self.last=w,h,self.code;self.plateVisible=true
  end
  for _,o in ipairs(self.plate) do o:SetRenderOpacity(alpha) end
  return self.shift
 end
 return b
end

