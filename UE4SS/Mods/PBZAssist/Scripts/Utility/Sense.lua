-- Local one-shot sensor. Never invoke item interactions, damage, AI or custom depth.
return function(a,U)
 local valid,same=a.valid,a.same
 local function release(t)
  if not t.material then return end
  if valid(t.mesh) and same(t.mesh:GetOverlayMaterial(),t.material) then t.mesh:SetOverlayMaterial(nil) end
  t.material=nil
 end
 local function wipe(t)
  pcall(release,t)
  if valid(t.icon) then pcall(function() t.icon:RemoveFromParent() end) end
 end
 function a:resetScan()
  for _,t in ipairs(self.targets or {}) do wipe(t) end
  self.targets={};self.began=nil
  if valid(self.hud) then self.hud.Wave:SetVisibility(1) end
 end
 local function classify(o,npclass)
  local cls=o:GetClass():GetFullName()
  if (valid(npclass) and o:IsA(npclass)) or cls:find('BP_RenewalNPC',1,true) or cls:find('/Character/',1,true) then
   local faction=o:GetFactionComponent()
   if valid(faction) and faction:GetCurrnetFaction().TagName:ToString()=='Faction.Enemy' and a:alive(o) then return 'Enemy' end
   return
  end
  return U.kind(cls:match('%.([^%.]+)$') or cls)
 end
 function a:scan(now)
  self:resetScan()
  local p=self.pawn;local origin=p:K2_GetActorLocation()
  local world=p:GetWorld()
  local seen,counts={},{}
  local npclass=StaticFindObject('/Game/RenewalContent/Prototypes/Character/BP_RenewalNPC.BP_RenewalNPC_C')
  local function inspect(o)
   if not valid(o) or same(o,p) or o.bHidden==true then return end
   local id=o:GetAddress()
   if seen[id] then return end
   seen[id]=true
   if not same(world,o:GetWorld()) or U.distance(origin,o:K2_GetActorLocation())>U.radius then return end
   local kind=classify(o,npclass)
   if not kind then return end
   local t={actor=o,npc=npclass,kind=kind,visible=false,nextTest=0}
   self.targets[#self.targets+1]=t
   counts[kind]=(counts[kind] or 0)+1
  end
  local function consider(o)
   pcall(function()
    local ok,v=pcall(valid,o)
    if not ok or not v then o=o:get() end
    inspect(o)
   end)
  end
  local function array(arr)
   if type(arr)=='table' then for _,o in ipairs(arr) do consider(o) end
   elseif arr then arr:ForEach(function(_,item) consider(item) end) end
  end
  local overlap=pcall(function()
   local out={}
   self.sys:SphereOverlapActors(p,origin,U.radius,{0,1,2,3,4,5},StaticFindObject('/Script/Engine.Actor'),{p},out)
   array(out.OutActors or out)
  end)
  -- Actors without collision can be missed by an overlap. Only run these lookups on a tap.
  for _,name in ipairs({'BP_RenewalNPC_C','BP_Chest_C','BP_FlowInteractActor_C','BP_MemoryFlower_C','BP_DropItem_C','BP_Breakable_C','BP_Pickup_C'}) do
   pcall(function() array(FindAllOf(name)) end)
  end
  pcall(function()
   for _,c in ipairs(FindAllOf('PBZInteractComponent') or {}) do pcall(function() consider(c:GetOwner()) end) end
  end)
  self.began=now
  local summary={}
  for k,v in pairs(counts) do summary[#summary+1]=k..'='..v end
  print('[PBZUtility] scan 100m overlap='..tostring(overlap)..' total='..#self.targets..' '..table.concat(summary,' ')..'\n')
 end
 local function mark(t)
  local hud=a.hud
  local img=StaticConstructObject(StaticFindObject('/Script/UMG.Image'),hud.WidgetTree)
  t.icon=img
  img:SetBrush(hud:GetPropertyValue(t.kind).Brush)
  img:SetVisibility(3)
  local slot=hud.Field:AddChildToCanvas(img)
  slot:SetSize({X=30,Y=30})
  t.slot=slot
 end
 local function update(t,now,age,origin,eye)
  local o=t.actor
  if not valid(o) or o.bHidden==true or not same(o:GetWorld(),a.pawn:GetWorld()) then return false end
  local loc=o:K2_GetActorLocation()
  local d=U.distance(origin,loc)
  if d>U.radius then return false end
  if not U.visibleAt(d,age) and not t.icon then return true end
  if not t.icon then mark(t) end
  if now>=t.nextTest then
   if t.kind=='Enemy' and classify(o,t.npc)~='Enemy' then return false end
   t.nextTest=now+.12
   t.visible=a.pc:LineOfSightTo(o,eye,false)==true
   t.icon:SetRenderOpacity(t.visible and 1 or .35)
   if t.visible then
    if not valid(t.mesh) then
     t.mesh=o:GetComponentByClass(StaticFindObject('/Script/Engine.MeshComponent'))
    end
    if valid(t.mesh) and not valid(t.mesh:GetOverlayMaterial()) then
     local mat=a.ctl:GetPropertyValue(t.kind=='Enemy' and 'PBZUtilityRed' or 'PBZUtilityGold')
     if valid(mat) then t.material=mat;t.mesh:SetOverlayMaterial(mat) end
    end
   else release(t) end
  end
  local pos={X=loc.X,Y=loc.Y,Z=loc.Z+(t.kind=='Enemy' and 124 or 55)}
  local out={}
  local show=a.layout:ProjectWorldLocationToWidgetPosition(a.pc,pos,out,false)
  local screen=out.ScreenPosition or out
  if show and screen.X then
   t.slot:SetPosition({X=screen.X-15,Y=screen.Y-15});t.icon:SetVisibility(3)
  else t.icon:SetVisibility(1) end
  return true
 end
 function a:paintScan(now)
  if not self.began then return end
  local age=now-self.began
  if age<0 or age>=U.duration then return self:resetScan() end
  local wave=self.hud.Wave
  if age<U.wave then
   local q=age/U.wave
   wave:SetRenderScale({X=.4+5*q,Y=.4+5*q});wave:SetRenderOpacity((1-q)^.7);wave:SetVisibility(3)
  else wave:SetVisibility(1) end
  if self.nextDraw and self.nextDraw>now then return end
  self.nextDraw=now+.033
  local origin=self.pawn:K2_GetActorLocation()
  local eye=self.pc.PlayerCameraManager:GetCameraLocation()
  for i=#self.targets,1,-1 do
   local t=self.targets[i]
   local ok,keep=pcall(update,t,now,age,origin,eye)
   if not ok and not self.reported then print('[PBZUtility] marker: '..tostring(keep)..'\n');self.reported=true end
   if not ok or not keep then wipe(t);table.remove(self.targets,i) end
  end
 end
end
