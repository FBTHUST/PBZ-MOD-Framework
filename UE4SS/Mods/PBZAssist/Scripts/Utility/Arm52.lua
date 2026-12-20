-- FP52. Only the camera-owned pose can be written. Leave every game grip and
-- weapon exactly where the animation / SocketAdapter put it.
return function(valid,same,name,clamp,log)
 local A={}
 local function v(x,y,z) return {X=x,Y=y,Z=z} end
 local function cp(a) return v(a.X,a.Y,a.Z) end
 local function sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
 local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
 local function cross(a,b) return v(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
 local function len(a) return math.sqrt(dot(a,a)) end
 local function add(a,b,t) return v(a.X+b.X*t,a.Y+b.Y*t,a.Z+b.Z*t) end
 local function bone(m,choices)
  for _,key in ipairs(choices) do
   local k=FName(key)
   if m:GetBoneIndex(k)>0 then return k end
  end
 end
 local function child(m,b,p)
  local goal=m:GetBoneIndex(p)
  for i=1,6 do
   b=m:GetParentBone(b)
   if not b or m:GetBoneIndex(b)<=0 then return false end
   if m:GetBoneIndex(b)==goal then return true end
  end
  return false
 end
 local function chain(m,side)
  local k=side==1 and 'R' or 'L'
  local l=k:lower()
  local function pick(hun,ef)
   return bone(m,{hun..'_'..l,'Bip001_'..k..'_'..ef,'Bip001-'..k..'-'..ef,'Bip001 '..k..' '..ef})
  end
  local u,e,h=pick('upperarm','UpperArm'),pick('lowerarm','Forearm'),pick('hand','Hand')
  if not (u and e and h and child(m,h,e) and child(m,e,u)) then return end
  return {u=u,e=e,h=h,side=side,angle=0}
 end
 local function read(m,key)
  local t=m:GetSocketTransform(key,0)
  local q=t.Rotation
  return {Translation=cp(t.Translation),Scale3D=cp(t.Scale3D),Rotation={X=q.X,Y=q.Y,Z=q.Z,W=q.W}}
 end
 local function rotate(q,a,theta)
  local w,k=math.cos(theta*.5),math.sin(theta*.5)
  local x,y,z=a.X*k,a.Y*k,a.Z*k
  return {X=w*q.X+x*q.W+y*q.Z-z*q.Y,Y=w*q.Y-x*q.Z+y*q.W+z*q.X,
          Z=w*q.Z+x*q.Y-y*q.X+z*q.W,W=w*q.W-x*q.X-y*q.Y-z*q.Z}
 end
 local function unit(t)
  local q,c=t.Rotation,t.Scale3D
  return math.abs(dot(q,q)+q.W*q.W-1)<.0001 and math.min(c.X,c.Y,c.Z)>.01
     and math.max(c.X,c.Y,c.Z)-math.min(c.X,c.Y,c.Z)<.01
 end
 -- The transformed lower arm rides the upper arm; rotation about S->H
 -- preserves both segment lengths. Re-pin the entire wrist frame (not just XYZ)
 -- so hand sockets, fingers, both grips of a long weapon and original FX stay paired.
 local function solve(s,p,b,x,f,right,up,dt,power)
  local S,H=read(s.m,b.u),read(s.m,b.h)
  local w,h=S.Translation,H.Translation
  local e=cp(s.m:GetSocketLocation(b.e))
  local a=sub(h,w)
  local d=len(a)
  local wh=sub(h,x)
  local z=dot(wh,f)
  if not (unit(S) and unit(H) and d>10 and d<116 and z>1 and z<135) then b.angle=0;b.prev=nil;return end
  a=v(a.X/d,a.Y/d,a.Z/d)
  local arm=sub(e,w)
  local r=add(arm,a,-dot(arm,a))
  local radius=len(r)
  local eh=len(sub(h,e))
  if not (radius>1.6 and radius<54 and len(arm)>7 and len(arm)<68 and eh>6 and eh<68) then b.angle=0;return end
  local offset=sub(e,x)
  local depth=dot(offset,f)
  if depth< -22 or depth>105 then b.angle=0;return end
  -- Aim the elbow at the lower outer quadrant. The wrist and weapon never chase the screen.
  local dz=clamp(depth+6,17,42)
  local goal=add(add(add(x,f,dz),right,b.side*dz*.48),up,-dz*.49)
  local toward=sub(goal,e)
  local tangent=cross(a,r)
  local angle=math.atan(dot(toward,tangent),math.max(radius*radius*.55,radius*radius+dot(toward,r)))
  local travel=math.min(.47,2*math.asin(math.min(1,4.5/radius)))
  local move=b.prev and len(sub(wh,b.prev))/dt or 0
  b.prev=wh
  local strength=clamp(power+math.min(.24,move*.00065),0,1)
  local wanted=clamp(angle,-travel,travel)*strength*clamp((radius-1.6)/3,0,1)*clamp((z-1)/10,0,1)
  b.angle=b.angle+clamp((wanted-b.angle)*(1-math.exp(-dt*22)),-dt*6,dt*6)
  b.angle=clamp(b.angle,-travel,travel)
  if math.abs(b.angle)<.003 then return end
  local shift=add(add(e,tangent,math.sin(b.angle)),r,math.cos(b.angle)-1)
  local diff=sub(shift,x)
  if not (len(diff)>14 and len(diff)>len(offset)-7 and len(sub(shift,e))<9.01) then return end
  if dot(sub(shift,e),toward)<0 then return end
  S.Rotation=rotate(S.Rotation,a,b.angle)
  s.o:SetBoneTransformByName(b.u,S,0)
  s.o:SetBoneTransformByName(b.h,H,0)
  if not b.verified then
   -- PoseableMesh's getter reads fresh local transforms, not last frame's socket cache.
   local check=s.o:GetBoneTransformByName(b.h,0)
   local qr,oq=check.Rotation,H.Rotation
   local err=len(sub(check.Translation,h))
   assert(err<.15 and math.abs(dot(qr,oq)+qr.W*oq.W)>.9999,'wrist check failed')
   local elbow=s.o:GetBoneTransformByName(b.e,0)
   assert(len(sub(elbow.Translation,shift))<.45,'unexpected arm hierarchy '..name(b.u)..' '..len(sub(elbow.Translation,shift))..' '..shift.X..' '..elbow.Translation.X)
   b.verified=true
   log(('FP52 pinned %s shift=%.2f gripError=%.4f'):format(name(b.h),len(sub(shift,e)),err))
  end
 end
 local function mounts(s)
  local l,r=false,false
  for _,o in pairs(s.render51) do
   for i=1,10 do
    if not valid(o) or same(o,s.m) or same(o,s.p.Mesh) then break end
    local k=name(o:GetAttachSocketName()):lower():gsub('_socket$','')
    if k:match('^weapon_l') or k:match('^sc_wp_l') or k=='hand_l' or k:match('l[_%- ]hand$') then l=true;break end
    if k:match('^weapon_r') or k:match('^sc_wp_r') or k=='hand_r' or k:match('r[_%- ]hand$') then r=true;break end
    o=o:GetAttachParent()
   end
  end
  return l,r
 end
 -- FP52.1: the native player's current action owns arm edits, not combat,
 -- lock-on, weapon visibility, motion speed or the hit-feedback timer.
 local function action(s)
  local ai=s.p.Mesh:GetAnimInstance()
  if not valid(ai) then return end
  local mt=ai:GetCurrentActiveMontage()
  if not valid(mt) or not ai:Montage_IsPlaying(mt) then return end
  if not same(mt,s.armClip521) then
   local n=mt:GetFullName():lower():match('%.([^%.: /]+)$')
   local kind
   if n and n:match('^hun_') then
    for word in n:gmatch('[^_]+') do
     if word:find('sheath',1,true) or word=='holster' or word=='putaway' or word=='hide'
       or word=='exit' or word=='end' or word=='release' or word=='cancel' or word=='stop'
       or word=='idle' or word=='walk' or word=='run' or word=='sprint' or word=='locomotion' then
      kind=nil;break
     elseif word:match('attack%d*$') then kind='attack'
     elseif word=='deflect' or word=='holddeflect' or word=='guard' or word=='block'
       or word=='parry' or word=='defence' or word=='defense' then kind='guard'
     elseif not kind and (word=='dash' or word=='light' or word=='heavy' or word=='snap') then kind='check' end
    end
   end
   s.armClip521=mt;s.armKind521=kind
  end
  local kind=s.armKind521
  if kind~='check' then return kind end
  local w=s.strike51
  if w and valid(w.ab) and valid(w.tl) and same(w.ab:GetAvatarActorFromActorInfo(),s.p)
    and same(w.tl:GetOuter(),w.ab) and w.ab:IsPlayingTimeline(w.tl) then return 'attack' end
 end
 local function reset(p)
  if not p or not p.t then return end
  p.t=nil
  if p.left then p.left.angle=0;p.left.prev=nil end
  if p.right then p.right.angle=0;p.right.prev=nil end
 end

 function A.step(s,x,rot,now)
  local p=s.arm52
  if not s.applied51 or not s.render51 or not next(s.render51) or s.trip or s.passive or s.tracking or s.suppress or s.transient or s.bell
    then reset(p);return end
  local ok,kind=pcall(action,s)
  if not ok or not kind then
   if not ok and not s.warn521 then s.warn521=true;log('FP52.1 action unavailable '..tostring(kind)) end
   reset(p);return
  end
  if not p then
   p={left=chain(s.m,-1),right=chain(s.m,1)}
   s.arm52=p
   log('FP52 chains left='..tostring(not not p.left)..' right='..tostring(not not p.right))
  end
  if not (p.left or p.right) then return end
  assert(not same(s.o,s.m) and not same(s.o,s.p.Mesh),'not a camera body')
  local dt=now-(p.t or now-.016)
  if not p.t or dt>.12 then
   if p.left then p.left.angle=0;p.left.prev=nil end
   if p.right then p.right.angle=0;p.right.prev=nil end
  end
  p.t=now;dt=clamp(dt,.001,.05)
  local l,r=mounts(s)
  if not l and not r then reset(p);return end
  local y,t=math.rad(rot.Yaw),math.rad(rot.Pitch)
  local c,d,e,g=math.cos(y),math.sin(y),math.cos(t),math.sin(t)
  local f,right,up=v(c*e,d*e,g),v(-d,c,0),v(-c*g,-d*g,e)
  local q=kind=='attack' and s.strike51
  local lift=q and clamp((.75-(now-q.t))/.42,0,1) or 0
  local power=.53+.39*lift
  if p.left then
   if l or (r and q and q.family=='heavy') then solve(s,p,p.left,x,f,right,up,dt,power)
   else p.left.angle=0;p.left.prev=nil end
  end
  if p.right then
   if r then solve(s,p,p.right,x,f,right,up,dt,power)
   else p.right.angle=0;p.right.prev=nil end
  end
 end
 return A
end
