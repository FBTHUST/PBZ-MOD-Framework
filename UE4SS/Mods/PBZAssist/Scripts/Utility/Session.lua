-- Engine-independent single-owner interaction. Use real seconds, not world dilation.
local U={hold=.25}
function U.new(api)
 local self={api=api,phase="blocked",last=false,source=nil}
 function self:cancel(reason)
  local active=self.phase=="wheel"
  self.phase="blocked";self.ready=false;self.direction=0;self.lost=nil
  self.api:close(reason or (active and "blocked" or nil))
 end
 function self:stop(reason)
  self:cancel(reason)
  self.api:clear()
  self.source=nil
 end
 function self:aim(v)
  if self.lastFrame==v.frame or self.opened==v.frame or not self.api:painted() then return end
  self.ready=true
  local prev=self.direction
  if v.pick and v.pick~=0 then
   self.direction=v.pick;self.x=v.pick==2 and 0 or -3;self.y=v.pick>0 and 3 or 0
  else

   local x,y=self.x+v.dx,self.y+(v.dy or 0)
   local radius=math.sqrt(x*x+y*y)
   local limit=math.max(1,radius/10)
   self.x=x/limit;self.y=y/limit
   -- MouseY is positive up, as in Studio. Each live direction owns 45 degrees.
   local sector=0
   if x<0 and math.abs(y)<=-x*.41421356237 then sector=-1
   elseif y>0 and math.abs(x)<=y*.41421356237 then sector=2
   elseif x<0 and y>0 then sector=1 end
   if radius<.8 or sector==0 then self.direction=0
   elseif radius>=1.75 then self.direction=sector end
  end
  if prev~=self.direction then self.api:hover(self.direction,v.method) end
 end
 function self:step(v)
  if not v or not v.enabled or v.block then
   if self.source or self.phase~="blocked" then self:stop(v and v.reason or 'gate') end
   return
  end
  local a=self.api
  if self.source~=v.source then
   self:stop('owner');self.source=v.source;self.last=v.now;self.lastFrame=nil
  end
  local gap=v.now-self.last
  if v.cancel or gap<0 or gap>2 or (gap>.42 and (self.phase~="wheel" or not v.down or v.external)) then
   self:cancel(v.reason or (v.cancel and 'cancel' or 'clock'))
  end
  self.last=v.now
  if self.phase=="blocked" then
   if not v.down and not v.cancel then self.phase="idle" end
  elseif self.phase=="idle" then
   if v.down then self.phase="arming";self.start=v.now end
  elseif self.phase=="arming" then
   if not v.down then
    self.phase="idle"
    if v.now-self.start<U.hold and v.released~=false then a:use(v.camera,v.now) end
   elseif v.now-self.start>=U.hold then
    self.x=0;self.y=0;self.direction=0;self.ready=false;self.opened=v.frame
    self.phase="wheel"
    if not a:open(v.camera) then self:cancel('open-failed') end
   end
  elseif self.phase=="wheel" then
   if v.click then
    self:aim(v)
    local pick=self.ready and self.direction or 0
    self:cancel(pick==0 and 'click-empty' or 'click')
    -- Stay blocked until key-up; releasing L must not fire the new tool.
    if pick~=0 then a:equip(pick<0,pick==2) end
   elseif v.down then
    self.lost=nil;self:aim(v)
   elseif v.released==false or (self.lost and not v.confirmed) then
    -- One unconfirmed key-up is not a tap or a commit. A flush cancels safely.
    self.lost=self.lost or v.now
    if v.now-self.lost>=.10 then self:cancel('key-flush') end
   else
    local pick=self.ready and self.direction or 0
    self:cancel(pick==0 and 'center' or 'release')
    if pick~=0 then a:equip(pick<0,pick==2) end
    self.phase="idle"
   end
  end
  self.lastFrame=v.frame
  if a.studio then return end
  a:draw(v.now,v.camera,self.phase=="wheel")
 end
 return self
end
return U
