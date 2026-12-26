-- Only restore render flags that this module actually owned. Never propagate to child components.
local flags={
 {'CastShadow',function(c,v)c:SetCastShadow(v)end},
 {'bRenderCustomDepth',function(c,v)c:SetRenderCustomDepth(v)end},
 {'bRenderInDepthPass',function(c,v)c:SetRenderInDepthPass(v)end},
 {'bRenderInMainPass',function(c,v)c:SetRenderInMainPass(v)end}}
local function prop(o,k)return o:GetPropertyValue(k)end
local function valid(x)return x and x:IsValid() end
local Lease={}
function Lease.mask(list,c,rt,visual)
 local start=#list+1
 for _,f in ipairs(flags) do
  if prop(c,f[1])==true then list[#list+1]={c=c,name=f[1],set=f[2]} end
 end
 local done=visual and rt:invoke('PBZ_CommitVisual',c,visual)
 if not done then
  if visual then visual:SetVisibility(true,false) end
  for i=start,#list do list[i].set(c,false) end
 end
 if visual then assert(visual:IsVisible() and not prop(visual,'bHiddenInGame'),'child invisible')end
 for i=start,#list do assert(prop(c,list[i].name)==false,'render flag '..list[i].name)end
end
function Lease.restore(list,owner,log)
 for i=#list,1,-1 do
  local f=list[i]
  local ok,e=pcall(function()
   if not valid(owner) or not valid(f.c) then return end
   local a=f.c:GetOwner()
   if valid(a) and a:GetAddress()==owner:GetAddress() and prop(f.c,f.name)==false then f.set(f.c,true)end
  end)
  if not ok then log('restore',e)end
 end
end
return Lease
