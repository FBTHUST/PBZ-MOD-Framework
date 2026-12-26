-- Queries live for this dispatch only. Never retain these tables or pass them to a timer.
local H=...
local hostClass='/Game/Mods/PBZCharacterTemplate/ModActor.ModActor_C'
local weaponClass='/Game/Mods/PBZCharacterTemplate/Core/BP/Weapons/BP_Weapon_Replace.BP_Weapon_Replace_C'
local Frame={}
Frame.__index=Frame
-- Class cache is replaced for each map/pawn epoch. No actor/pawn/manager escapes a dispatch.
local classes={}
function Frame.drop()classes={}end
local function valid(x)return x and x:IsValid() end
local function addr(x)return tostring(x:GetAddress())end
local function same(x,y)return valid(x) and valid(y) and addr(x)==addr(y)end
local function prop(x,k)return x:GetPropertyValue(k)end
local function find(path)
 local c=classes[path]
 if valid(c) then return c end
 local result=StaticFindObject(path)
 if valid(result) then classes[path]=result end
 return result
end
local function unwrap(x)
 if not x then return end
 local ok,v=pcall(function()return x:get()end)
 return ok and v or x
end
local function each(arr,fn)
 if type(arr)=='table' then for _,v in ipairs(arr)do fn(unwrap(v))end
 elseif arr then arr:ForEach(function(_,v)fn(unwrap(v))end) end
end
function Frame.capture()
 local view=H.GetGameViewportClient()
 if not valid(view) then return end
 local gs=H.GetGameplayStatics()
 local p=gs:GetPlayerPawn(view,0)
 if not valid(p) then return end
 local w=p:GetWorld()
 if not valid(w) then return end
 return setmetatable({gs=gs,pawn=p,world=w,wid=addr(w),pid=addr(p),groups={},components={}},Frame)
end
-- One GetAllActorsOfClass per class/pass, including when it returned no actors.
-- The summon router needs derived bullet classes; the dagger and phantom require an exact class.
function Frame:actors(cl,fn,derived)
 if not valid(cl) then return end
 local key=addr(cl)
 local row=self.groups[key]
 if not row then
  local out={}
  self.gs:GetAllActorsOfClass(self.pawn,cl,out)
  row={all={}}
  each(out.OutActors or out,function(o)
   if valid(o) and same(o:GetWorld(),self.world) then
    row.all[#row.all+1]=o
   end
  end)
  self.groups[key]=row
 end
 if not derived and not row.exact then
  row.exact={}
  for _,o in ipairs(row.all)do
   if valid(o) and same(o:GetClass(),cl) then row.exact[#row.exact+1]=o end
  end
 end
 for _,a in ipairs(derived and row.all or row.exact) do if valid(a) then fn(a) end end
end
function Frame:weapon()
 if self.weaponRead then return self.manager,self.profiles end
 local body=prop(self.pawn,'Mesh')
 local found,count=nil,0
 if valid(body) then
  self:actors(find(weaponClass),function(m)
   if prop(m,'Enabled')==true and same(prop(m,'SourceMesh'),body) then count=count+1;found=m end
  end)
 end
 if count==1 then
  local cards={}
  each(prop(found,'SelectedProfiles'),function(da)
   if valid(da) then cards[#cards+1]=da end
  end)
  self.manager,self.profiles=found,cards
 end
 self.weaponRead=true
 return self.manager,self.profiles
end
function Frame:host()
 if self.hostRead then return self.localHost end
 local found,count=nil,0
 self:actors(find(hostClass),function(h)
  if prop(h,'CinematicWorker')==true then return end
  local bound=prop(h,'BoundActor')
  if same(bound,self.pawn) then found=h;count=count+1
  elseif not valid(bound) then
   -- Weapon-only users can keep the original character. Never accept a foreign manager.
   local mgr=prop(h,'WeaponReplacementManager')
   if valid(mgr) and same(mgr,self:weapon()) then found=h;count=count+1 end
  end
 end)
 if count==1 then self.localHost=found end
 self.hostRead=true
 return self.localHost
end
function Frame:character()
 local h=self:host()
 if valid(h) and prop(h,'Enabled')==true and same(prop(h,'BoundActor'),self.pawn) then return h end
end
function Frame:component(def,version)
 local key=def.member
 if self.components[key]~=nil then return self.components[key] or nil end
 self.components[key]=false
 local target='/Game/Mods/PBZCharacterTemplate/Core/BP/RuntimeBridge/'..def.blueprint..'.'..def.blueprint..'_C'
 -- Do not query new properties against a pre-R1 package.
 local class=find(target)
 if not valid(class) then return end
 local h=self:host()
 if not valid(h) or prop(h,'PBZRuntimeProtocol')~=version then return end
 local c=prop(h,key)
 if not valid(c) or not same(c:GetClass(),class) or not same(c:GetOwner(),h)
    or prop(c,'RuntimeAPI')~=version then return end
 self.components[key]=c
 return c
end
return Frame
