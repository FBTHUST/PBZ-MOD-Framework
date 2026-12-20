-- Invoked by PBZAssist's existing in-game menu loop only. Never retain a UE object.
local function valid(o) return o and o:IsValid() end
local function field(o,k) return o:GetPropertyValue(k) end
local function bridge(root)
 local api={}
 local function call(op)
  local fn=api[op]
  if not fn then
   fn=package.loadlib(root..'PBZNoticeCopy.dll','luaopen_notice_'..op)
   if not fn then return false end
   api[op]=fn
  end
  return fn(true)==true
 end
 return function(value)
  if type(value)~='string' or #value<1 or #value>128 or value:find('%c') then return false end
  if not call('start') then return false end
  for i=1,#value do
   local code=string.format('%02x',value:byte(i))
   if not call(code:sub(1,1)) or not call(code:sub(2,2)) then return false end
  end
  return call('send')
 end
end
local function pump(root)
 local transfer=bridge(root)
 local function service(w)
  if field(w,'CopyPending')==true then
   local value=field(w,'CopyValue')
   local ok,copied=pcall(transfer,type(value)=='string' and value or value:ToString())
   w:CopyFinish(ok and copied==true)
  else
   local n=field(w,'CopyFeedback')
   if type(n)=='number' and n>0 then
    if n<=1 then w:CopyReset() else w:SetPropertyValue('CopyFeedback',n-1) end
   end
  end
 end
 return function(menu)
  local layer=field(menu,'R14NoticeLayer')
  if not valid(layer) or not layer:IsVisible() then return end
  local center=field(menu,'NoticeCenter')
  if not valid(center) then return end
  local flow=field(center,'ArticleFlow')
  if not valid(flow) or not flow:IsVisible() then return end
  for i=0,flow:GetChildrenCount()-1 do
   local w=flow:GetChildAt(i)
   if valid(w) then
    local box=field(w,'CopyWrap')
    if valid(box) and box:IsVisible() then service(w) end
   end
  end
 end
end
return pump

