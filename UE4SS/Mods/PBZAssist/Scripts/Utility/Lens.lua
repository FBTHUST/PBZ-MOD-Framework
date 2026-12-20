-- Lens R4. Long-edge 36 mm gate. Distances in cm, durations real-time.
local M={}
local function clamp(x,l,h) return math.min(h,math.max(l,x)) end
local function wrap(x) return (x+180)%360-180 end
local function mix(x,y,k) return x+(y-x)*k end
local function snapshot(t) local a={} for k,v in pairs(t) do a[k]=v end return a end
M.copy=snapshot
local ratios={{16,9},{9,16},{4,5},{1,1},{3,2},{239,100}}
local quality={1920,2560,3840}
local looks={
 -- tint RGB, saturation, contrast, temperature
 {1,1,1,1,1,6500},{1.07,1,.94,.88,.94,7000},{.88,1,1.09,.82,1.13,5800},
 {1.05,1.01,.96,1.24,1.12,6700},{1,1,1,0,1.25,6500},{1.08,.95,1.06,.72,.92,6200},
 {.98,1,.96,.66,1.15,7000}}
M.rows={
 {'焦段','mm',18,135,1},{'机距','dist',80,650,5},{'构图高度','lift',-70,120,2},
 {'水平构图','pan',-40,40,1},{'倾斜','roll',-90,90,1},
 {'画幅','ratio',{'16 : 9','9 : 16','4 : 5','1 : 1','3 : 2','2.39 : 1'}},
 {'画质','quality',{'HD 1920','QHD 2560','UHD 3840'}},
 {'光圈','iris',1,16,.1},
 {'焦点','focus',{'主体追焦','中央测距','手动'}},{'对焦距离','manual',30,3000,10},
 {'色彩','look',{'原色','浮生','寒江','残阳','墨影','绯樱','玄金','血月','剑气','夜行','旧梦','绝境'}},
 {'曝光','ev',-3,3,.1},{'暗角','vignette',0,1,.05},{'柔光','bloom',0,2,.05},
 {'人物','hide',{'保留','隐藏本体'}},{'辅助线','grid',{'无','三分线','黄金分割','中心线'}},
 {'快门','burst',{'单张','三连拍','包围曝光 ±1 EV'}},{'倒计时','timer',{'无','3 秒','5 秒','10 秒'}},
 {'运镜时长','seconds',2,20,1},{'变焦联动','dolly',{'光学变焦','保持主体大小'}},
 {'输出','output',{'游戏原生','独立渲染'}},
 {'视角灵敏度','orbit',10,300,5},{'滚轮灵敏度','wheel',10,500,5},
 {'景深虚化','dof',{'关闭','开启'}},{'滤镜强度','lut',0,100,1},{'键盘灵敏度','keyboard',10,300,5},{'前景虚化','foreground',{'关闭','开启'}}}
local stops={1.2,1.8,2,2.8,4,8,11,16}
local labels={}
for i,n in ipairs(stops) do labels[i]=('f/%.1f'):format(n) end
function M.options(id)
 if id==8 then return labels end
 return M.rows[id][3]
end
function M.optionIndex(id,value)
 if id~=8 then return value end
 local best=1
 for i,n in ipairs(stops) do
  if math.abs(n-value)<math.abs(stops[best]-value) then best=i end
 end
 return best
end
function M.optionValue(id,i)
 if id==8 then return stops[i] end
 return i
end
-- The detent at the centre always means R11's original response.
function M.gainPosition(i,n)
 local r=M.rows[i]
 return .5+.5*(n-100)/(n<=100 and 100-r[3] or r[4]-100)
end
function M.gainValue(i,u)
 local r=M.rows[i];local x=clamp(u,0,1)*2-1
 local v=100+x*(x<=0 and 100-r[3] or r[4]-100)
 return math.floor(v/r[5]+.5)*r[5]
end
local groups={{1,2,3,4,5,22,23,26},{24,27,8,9,10,16,20},{11,25,12,13,14},{17,18,19}}
local studioGroups={groups[1],{6,7,16,8,9,10},{11,12,13,14,15},{21,17,18,19,20}}
function M.page(s)
 local pages=groups
 local rows=pages[s.page]
 return s.page,s.row,rows
end
function M.seed(cam,p)
 local loc=cam:GetCameraLocation()
 local rot=cam:GetCameraRotation()
 local t=M.default(rot.Yaw)
 t.pitch=rot.Pitch;t.roll=rot.Roll or 0
 local x,y=loc.X-p.X,loc.Y-p.Y
 local c,s=math.cos(math.rad(t.yaw)),math.sin(math.rad(t.yaw))
 local b=math.rad(t.pitch)
 t.dist=clamp(-(x*c+y*s)/math.max(.1,math.cos(b)),80,650)
 t.side=-x*s+y*c
 t.lift=loc.Z-p.Z+t.dist*math.sin(b)
 t.mm=18/math.tan(math.rad(clamp(cam:GetFOVAngle(),5,150))*.5)
 return t
end
function M.default(yaw)
 return {side=0,output=1,yaw=yaw,pitch=-4,mm=45,dist=350,lift=20,pan=0,roll=0,ratio=1,quality=1,iris=2,dof=1,foreground=2,focus=1,manual=350,
 look=1,lut=75,ev=0,vignette=.2,bloom=.45,hide=1,grid=1,burst=1,timer=1,seconds=5,dolly=1}
end
function M.scene(n,yaw)
 local t=M.default(yaw+180)
 if n==1 then
  t.mm=70;t.dist=205;t.lift=53;t.ratio=3;t.iris=1.8;t.dof=2;t.look=2;t.vignette=.32
  return t,'肖像 · 暖玉'
 elseif n==2 then
  t.mm=35;t.dist=420;t.yaw=t.yaw+32;t.pitch=10;t.pan=-16;t.ratio=6;t.look=3;t.iris=2.8;t.dof=2;t.grid=3
  return t,'银幕 · 青夜'
 elseif n==3 then
  t.mm=40;t.dist=320;t.lift=12;t.roll=-7;t.ratio=2;t.look=4;t.iris=2.8;t.dof=2;t.burst=2
  return t,'海报 · 赤金'
 else
  t.mm=22;t.dist=550;t.lift=44;t.ratio=1;t.hide=2;t.look=7;t.grid=3;t.focus=2
  return t,'山水 · 苍墨'
 end
end
-- Absolute mouse controls and incremental keys share the same optics.
local pointerStep={mm=.1,dist=1,lift=1,manual=1}
function M.position(id,value)
 local r=M.rows[id]
 local u=clamp((value-r[3])/(r[4]-r[3]),0,1)
 -- Expand portrait distances without taking away infinity-side travel.
 if id==10 then return math.sqrt(u) end
 return u
end
function M.fromTrack(id,u)
 local r=M.rows[id]
 local step=pointerStep[r[2]] or r[5]
 u=clamp(u,0,1)
 if id==10 then u=u*u end
 local x=mix(r[3],r[4],u)
 local n=math.floor(x/step+.5)*step
 if math.abs(n)<.000001 then n=0 end
 return clamp(n,r[3],r[4])
end
function M.setValue(t,index,value)
 local row=M.rows[index];local k=row[2];local v=t[k]
 if type(row[3])=='table' then
  if row[3][value] then t[k]=value end
  return
 end
 t[k]=clamp(value,row[3],row[4])
 if k=='manual' then t.focus=3 end
 if k=='manual' or k=='iris' then t.dof=2 end
 if t.dolly==2 then
  if k=='mm' then t.dist=clamp(t.dist*t.mm/v,80,650)
  elseif k=='dist' then t.mm=clamp(t.mm*t.dist/v,18,135) end
 end
end
function M.adjust(t,index,sign)
 local r=M.rows[index];local v=t[r[2]]
 if type(r[3])=='table' then M.setValue(t,index,1+(v-1+sign)%#r[3])
 else M.setValue(t,index,v+sign*r[5]) end
end
function M.value(t,index)
 local row=M.rows[index];local k=row[2];local v=t[k]
 if type(row[3])=='table' then return row[3][v] end
 if k=='lut' then return ('%d%%'):format(v) end
 if k=='iris' then return ('f/%.1f'):format(v) end
 if k=='seconds' then return ('%d 秒'):format(v) end
 if k=='manual' or k=='dist' or k=='lift' then return ('%.2f m'):format(v/100) end
 if k=='mm' then return ('%.1f mm'):format(v) end
 if k=='ev' then return ('%+.1f EV'):format(v) end
 if k=='pan' then return ('%+.0f %%'):format(v) end
 if k=='roll' then return ('%+.0f°'):format(v) end
 return ('%.2f'):format(v)
end
function M.size(t,preview)
 local ratio=ratios[t.ratio];local w,h=ratio[1],ratio[2]
 local length=preview and 1280 or quality[t.quality]
 local scale=length/math.max(w,h)
 return math.floor(w*scale/2+.5)*2,math.floor(h*scale/2+.5)*2
end
function M.path(t,a,b,u)
 local k=clamp(u,0,1);k=k*k*(3-2*k)
 for _,f in ipairs({'side','pitch','dist','mm','pan','lift','roll','manual','ev','bloom','vignette'}) do t[f]=mix(a[f],b[f],k) end
 t.yaw=wrap(a.yaw+wrap(b.yaw-a.yaw)*k)
end
function M.solve(t,p,trace)
 local a={X=p.X+(t.aimX or 0),Y=p.Y+(t.aimY or 0),Z=p.Z+t.lift}
 local y=math.rad(t.yaw);local b=math.rad(t.pitch)
 local function ray(q,r) return {X=math.cos(q)*math.cos(r),Y=math.sin(q)*math.cos(r),Z=math.sin(r)} end
 local function add(x,u,d) return {X=x.X+d*u.X,Y=x.Y+d*u.Y,Z=x.Z+d*u.Z} end
 local dir=ray(y,b)
 local dest=add(a,dir,-t.dist)
 dest.X=dest.X-math.sin(y)*t.side;dest.Y=dest.Y+math.cos(y)*t.side
 local hit=trace(p,dest,9)
 local cut=hit and math.max(0,hit-4) or nil
 local len=math.sqrt((dest.X-p.X)^2+(dest.Y-p.Y)^2+(dest.Z-p.Z)^2)
 local fraction=cut and clamp(cut/math.max(1,len),0,1) or 1
 if fraction*len<35 then return nil,'机位被挡 · 请转动镜头' end
 local pos={X=mix(p.X,dest.X,fraction),Y=mix(p.Y,dest.Y,fraction),Z=mix(p.Z,dest.Z,fraction)}
 local w,h=M.size(t,false);local half=math.atan(18*(t.output==2 and math.min(1,w/h) or 1)/t.mm)
 local heading=y+math.atan(t.pan*.02*math.tan(half))
 local forward=ray(heading,b)
 local depth=(a.X-pos.X)*forward.X+(a.Y-pos.Y)*forward.Y+(a.Z-pos.Z)*forward.Z
 if t.focus==2 then depth=trace(pos,add(pos,forward,20000),0) or 20000
 elseif t.focus==3 then depth=t.manual end
 return {loc=pos,rot={Pitch=t.pitch,Yaw=math.deg(heading),Roll=t.roll},fov=math.deg(half)*2,
 depth=clamp(depth,20,20000),clipped=fraction<.999,w=w,h=h}
end
function M.grade(c,t,view,offset)
 local pp=c.PostProcessSettings
 local function set(k,v) pp['bOverride_'..k]=true;pp[k]=v end
 local function vector(k,x,y,z,w)
  pp['bOverride_'..k]=true
  local v=pp[k];v.X=x;v.Y=y;v.Z=z;v.W=w
 end
 local lut=false
 if M.ink then
  local ok,result=pcall(M.ink,pp,t)
  lut=ok and result==true
  if not ok and not M.warned then M.warned=true;print('[Ink] LUT unavailable '..tostring(result)..'\\n') end
 end
 local l=looks[1]
 local bias=t.ev+(offset or 0)
 local legacy=t.output==2
 local color=false
 local dof=t.dof==2 and not view.focusLayer
 local function opt(k,enabled,v)
  if enabled then set(k,v) else pp['bOverride_'..k]=false end
 end
 opt('VignetteIntensity',legacy or t.vignette~=.2,t.vignette)
 opt('BloomIntensity',legacy or t.bloom~=.45,t.bloom)
 opt('MotionBlurAmount',legacy or view.historical==true,0)
 opt('WhiteTemp',color,l[6])
 opt('DepthOfFieldFocalDistance',dof,view.depth)
 opt('DepthOfFieldFstop',dof,t.iris)
 opt('DepthOfFieldMinFstop',dof,1)
 opt('DepthOfFieldSensorWidth',dof,36)
 pp.bOverride_SceneColorTint=legacy or bias~=0
 if legacy or bias~=0 then
  local tint=pp.SceneColorTint;local gain=2^bias
  tint.R=gain;tint.G=gain;tint.B=gain;tint.A=1
 end
 if color then
  vector('ColorGain',l[1],l[2],l[3],1)
  vector('ColorSaturation',1,1,1,l[4]);vector('ColorContrast',1,1,1,l[5])
 else
  pp.bOverride_ColorGain=false;pp.bOverride_ColorSaturation=false;pp.bOverride_ColorContrast=false
 end
 c.PostProcessBlendWeight=(lut or view.historical or view.focusLayer or color or dof or bias~=0 or t.vignette~=.2 or t.bloom~=.45) and 1 or 0
end
return M
