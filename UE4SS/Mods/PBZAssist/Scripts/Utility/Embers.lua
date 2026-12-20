-- Time20: standalone visual samples, never play a skill or advance the source.
-- Tuning: radius in metres. Geometry and the debug overlay use the same value.
return function(a,h)
 local valid,same=a.valid,a.same
 local lib={radius=30*100}
 local history,simultaneous,render=384,48,12
 -- Pooled components change assets; the registry is only a discovery hint.
 -- Don't poll the object array per frame; abandon the sweep if it is expensive.
 local function registry(x,now,visit,relaxed,edge)
  if not edge and (not relaxed or now>=x.sweep+.25) and not x.noSweep and now>=x.sweep and not x.pending then
   local start=h.clock()
   local ok,p=pcall(FindAllOf,'NiagaraComponent')
   local cost=h.clock()-start
   x.sweep=now+math.max(1.6,2000*cost)
   x.worst=math.max(x.worst,cost)
   if not ok or cost>.003 then x.noSweep=true end
   if ok and type(p)=='table' then x.pending=p;x.cursor=0;x.found={} end
   if cost>=.001 then return end
  end
  -- Keep a bounded dormant shortlist: a pooled system can wake up between sweeps.
  if x.dormant then
   for i=1,math.min(#x.dormant,relaxed and 4 or 12) do
    x.turn=x.turn%#x.dormant+1
    visit(x.dormant[x.turn])
   end
  end
  local p=x.pending
  if not p then return end
  for i=1,relaxed and 6 or 24 do
   local m=p[x.cursor];x.cursor=x.cursor+1
   if m then
    local state=visit(m)
    if state=='sleep' and #x.found<48 then
     pcall(function()
      if valid(m) and same(m:GetOwner():GetWorld(),x.world)
       and h.distance(m:K2_GetComponentLocation(),x.origin)<=lib.radius^2 then x.found[#x.found+1]=m end
     end)
    end
   end
   if x.cursor>#p then x.pending=nil;x.dormant=x.found;x.found=nil;x.turn=0;break end
  end
 end
 -- Perf32: ownership and component discovery are separate from transform reads.
 -- The catalog contains hints, never simulation state or retained struct refs.
 local function profile(x,k,t)
  local v=math.max(0,h.clock()-t)
  local r=x.profile[k]
  if not r then r={n=0,total=0,worst=0};x.profile[k]=r end
  r.n=r.n+1;r.total=r.total+v;r.worst=math.max(r.worst,v)
 end
 local function priority(name)
  local leaf=name:match('([^./ ]+)$') or name
  if leaf:find('attackalert') or leaf:find('telegraph') then return 6 end
  if leaf:find('perfectdodge') or leaf:find('pindao') then return 5 end
  if leaf:find('trail') or leaf:find('slash') or leaf:find('chiren') or leaf:find('wave')
   or leaf:find('boss') or leaf:find('skill') or leaf:find('blade') or leaf:find('parry') then return 4 end
  if leaf:find('footstep') or leaf:find('dust') or leaf=='rain' or leaf=='snow' or leaf:find('watersim') or leaf:find('ambient') then return 1 end
  if leaf:find('blood') or leaf:find('impact') or leaf:find('hit') or leaf:find('weapon') or leaf:find('troop') or leaf:find('burst') or leaf:find('debuff') then return 3 end
  return 2
 end
 local function describe(x,asset)
  local k=asset:GetAddress()
  local d=x.defs[k]
  if d and same(d.asset,asset) then return d end
  local name=asset:GetFullName()
  local path=name:lower()
  d={key=k,asset=asset,name=name:match('([^./ ]+)$') or '?',rank=priority(path),
   passive=path:find('troop_face') or path:find('blooddecalspwaner'),kind=path:find('trail') and 'trail' or 'other',
   unsafe=path:find('audio') or path:find('soundcue') or path:find('wwise')}
  if x.defCount>=192 then x.defs={};x.defCount=0 end
  x.defs[k]=d;x.defCount=x.defCount+1
  return d
 end
 -- Perf34. Keep one record per native owner, not per Lua wrapper. Part
 -- inspection already enumerates equipment, mesh children and the owning
 -- Pawn. Its hints do not substitute for the live tests in sample().
 local function bind(x,o)
  if not valid(o) then return end
  local key=o:GetAddress()
  local s=x.catalog[key]
  if not s or not valid(s.owner) then
   s={owner=o,list={},due=0,poll=0,key=key}
   x.catalog[key]=s
  else s.owner=o end
  return s
 end
 local function refresh(x,tr,now,hero)
  local ref=tr.fxHints
  local map=tr.fxMap34
  if not map or map.tag~=x.tag then
   map={tag=x.tag,slots={},children={},expiry=0}
   tr.fxMap34=map
  end
  local owners,children
  if ref and map.ref~=ref then
   map.ref=ref;owners=ref.owners;children=ref.children
   map.expiry=now+(hero and .46 or .76)
   x.shared=x.shared+1
  elseif now>=map.expiry and not x.familyUsed then
   x.familyUsed=true
   local t=h.clock()
   owners={}
   local ok=pcall(h.family,tr,function(o)owners[#owners+1]=o end)
   if not ok then owners=nil end
   map.expiry=now+(hero and .35 or .74)
   profile(x,'family',t)
  end
  if owners and #owners>0 then
   map.slots={}
   for _,o in ipairs(owners) do
    local s=bind(x,o)
    if s then map.slots[#map.slots+1]=s end
   end
  elseif not map.slots[1] then
   map.slots[1]=bind(x,tr.p)
  end
  if children then map.children=children end
  return map
 end
 local function prior(a,b)
  if a.score==b.score then return a.index<b.index end
  return a.score>b.score
 end
 local function plan(b,x,now,edge,visit)
  x.pass=x.pass+1;x.familyUsed=false
  x.jobs={};x.nextJob=1;x.spares=2
  local function add(s,group,secondary)
   if not s or s.pass==x.pass then return end
   s.pass=x.pass;s.touch=now;s.first=s.first or now;s.group=group;s.secondary=secondary
   if not s.last or now>=s.due or (edge and (group<=2 or now-s.last>.12)) then
    s.index=#x.jobs+1
    -- Age always wins eventually. Favour a first look at the weapon and
    -- world pool, then stagger the rest instead of refreshing all at once.
    s.score=(s.last and now-s.due or now-s.first+.155)+(s==x.ws and .52
      or group==1 and .17 or group==2 and (.1+(s.hot and .16 or 0))
      or group==3 and .055 or 0)
    x.jobs[s.index]=s
   end
  end
  local function include(tr,hero,major)
   local map=refresh(x,tr,now,hero)
   for i,s in ipairs(map.slots) do
    add(s,hero and (i==1 and 1 or 2) or major and 3 or 4,i>1)
   end
   if now>=(map.wake or 0) or edge then
    map.wake=now+(hero and .045 or major and .080 or .15)
    for _,v in ipairs(map.children) do
     if not x.book[v.id] then visit(v.m,true,v.id,hero) end
    end
   end
  end
  include(b.hero,true,false)
  if now>=x.refresh then
   local level=h.field(b.world,'PersistentLevel')
   local ws=level and h.field(level,'WorldSettings')
   x.ws=ws and bind(x,ws)
   for k,s in pairs(x.catalog) do if s.touch and now-s.touch>1.5 then x.catalog[k]=nil end end
   x.refresh=now+.4
  end
  add(x.ws,1)
  for i,tr in ipairs(b.foes) do include(tr,false,i==1) end
  table.sort(x.jobs,prior)
 end
 local function discover(b,x,now,edge,primary)
  local start=h.clock()
  local seen={}
  local function remember(m,typed,key,player)
   if not valid(m) then return end
   local id=key or m:GetAddress()
   if seen[id] then return end
   seen[id]=true
   local known=x.book[id]
   if known and valid(known.m) then
    if player then known.player=true end
    return
   end
   if known then x.active[id]=nil end
   if not typed and not m:IsA(x.cls) then return end
   if not m:IsActive() then return 'sleep' end
   if not known and x.size>=128 then x.full=x.full+1;x.overflow=x.overflow+1;return end
   local asset=m:GetAsset()
   if not valid(asset) then return end
   local d=describe(x,asset)
   if not known then x.size=x.size+1 end
   x.order=(x.order or 0)+1
   x.book[id]={id=id,m=m,player=player,rank=d.rank,due=now,order=x.order}
   -- Only within this non-yielding call; the next slice MUST re-read pooled identity.
   x.fresh[id]=d
  end
  local function visit(m,typed,key,player)
   local ok,state=pcall(remember,m,typed==true,key,player)
   if not ok then x.errors=x.errors+1 else return state end
  end
  if primary then plan(b,x,now,edge,visit) else x.spares=x.spares-1 end
  local count=0
  local function poll(s)
   s.poll=now+(s.group<=2 and .040 or s.group==3 and .078 or .145)
   for _,v in ipairs(s.list) do
    local known=x.book[v.id]
    if not known then visit(v.m,true,v.id,s.player)
    elseif s.player then known.player=true end
   end
  end
  local function scan(s)
   s.last=now;s.due=now+.15
   if not valid(s.owner) then s.list={};return end
   count=count+1;x.scans=x.scans+1
   local list={}
   local prev=s.entries or {};local entries={}
   s.player=s.group<=2 and s~=x.ws
   h.components(s.owner,x.cls,function(m)
    local id=m:GetAddress()
    local v=prev[id]
    if v and valid(v.m) then
     list[#list+1]=v;entries[id]=v
    elseif x.book[id] or m:IsA(x.cls) then
     v={m=m,id=id};entries[id]=v;list[#list+1]=v
    end
   end)
   local hot=#list>0
   s.list=list;s.hot=hot;s.entries=entries
   -- Enumeration frequency is independent from pose sampling.
   if s==x.ws then s.due=now+.065
   elseif s.group==1 then s.due=now+(hot and .096 or .13)
   elseif s.group==2 then s.due=now+(hot and .096 or .235)
   elseif s.group==3 then s.due=now+(hot and .139 or (s.secondary and .385 or .175))
   else s.due=now+(hot and .224 or (s.secondary and .54 or .25)) end
   poll(s)
  end
  local limit=edge and 8 or primary and (#x.jobs>10 and 4 or 3) or 2
  local floor=primary and 2 or 1
  local t=h.clock()
  while x.nextJob<=#x.jobs and count<limit do
   if not edge and count>=floor and h.clock()-start>=.001 then break end
   local s=x.jobs[x.nextJob];x.nextJob=x.nextJob+1
   scan(s)
  end
  profile(x,'owners',t)
  x.scanPeak=math.max(x.scanPeak,edge and 0 or count)
  x.work=not edge and x.spares>0 and x.nextJob<=#x.jobs
  if primary then
   t=h.clock()
   for _,s in pairs(x.catalog) do
    if s.pass==x.pass and s.last~=now and #s.list>0 and (edge or now+1e-6>=s.poll) then
     x.cached=x.cached+1;poll(s)
    end
   end
   profile(x,'wake',t)
  end
  profile(x,'discover',start)
  if primary and not edge then
   t=h.clock()
   local busy=t-start>=.001
   registry(x,now,visit,b.relaxed or busy,x.familyUsed and now<x.sweep+.25)
   profile(x,'registry',t)
  end
 end


 -- UE 5.7 double quaternion to rotator, including the pitch singularities.
 local function pose(x,m,row)
  if not x.split and not row.split then
   local ok,t=pcall(h.bulk,m)
   if ok and (row.checked or h.distance(t.x,m:K2_GetComponentLocation())<.01) then
    row.checked=true
    local q=t.q;local a,b,c,d=q.X,q.Y,q.Z,q.W
    local z=c*a-d*b
    if math.abs(z)>.4999995 then
     local sign=z<0 and -1 or 1
     t.r={Pitch=90*sign,Yaw=sign*2*math.deg(math.atan(a,d)),Roll=0}
    else
     t.r={Pitch=math.deg(math.asin(2*z)),Yaw=math.deg(math.atan(2*(d*c+a*b),1-2*(b*b+c*c))),
       Roll=math.deg(math.atan(-2*(d*a+b*c),1-2*(a*a+b*b)))}
    end
    t.q=nil;x.bulk=x.bulk+1
    return t
   end
   if not ok then x.split=true else row.split=true end
  end
  return h.transform(m)
 end
 local function seedOf(m)return m:GetRandomSeedOffset()end
 local function sample(x,row,now)
  local id,m=row.id,row.m
  if not valid(m) or not m:IsActive() or not m:IsVisible() or m.bHiddenInGame==true then return false end
  local owner=m:GetOwner()
  if not valid(owner) then return false end
  local oid=owner:GetAddress()
  if not x.owners[oid] then
   if owner.bHidden==true or not same(owner:GetWorld(),x.world) then return false end
   x.owners[oid]=true
  end
  local current=x.fresh[id]
  local asset=current and current.asset or m:GetAsset()
  if not valid(asset) then return false end
  local old=x.active[id]
  local match=old and old.owner==oid and valid(old.asset) and old.def.key==asset:GetAddress()
  local def=current or match and old.def or describe(x,asset)
  local t=pose(x,m,row)
  local distance=h.distance(t.x,x.origin)
  if not (distance<=lib.radius^2) then return false end
  local ok,k=pcall(seedOf,m)
  local seed=ok and k or 0
  local shift=match and h.distance(old.samples[#old.samples].t.x,t.x) or math.huge
  local gap=((def.rank==1 or def.passive) and shift<=50^2) and .35 or .19
  if not match or old.seed~=seed or now-old.last>gap or shift>1200^2 then
   old={id=id,m=m,asset=asset,owner=oid,def=def,seed=seed,samples={},first=now}
   if #x.clips>=history then
    local oldest=1
    local function age(c)
     -- Do not evict a playing trail and then create it again every pulse.
     return c.last+math.min(c.def.rank-1,2)*1.8+((x.active[c.id]==c and now-c.last<.35) and 10 or 0)
    end
    for i=2,#x.clips do if age(x.clips[i])<age(x.clips[oldest]) then oldest=i end end
    local retired=table.remove(x.clips,oldest);x.evicted=x.evicted+1
    if x.active[retired.id]==retired then x.active[retired.id]=nil end
   end
   x.clips[#x.clips+1]=old
  end
  local list=old.samples
  if #list>=114 then table.remove(list,1) end
  list[#list+1]={time=now,t=t,d=distance}
  old.last=now;old.player=row.player;x.active[id]=old;row.rank=def.rank;row.last=now;row.d=distance
  if def.rank>=3 then x.hot=x.hot+1 end
  x.writes=x.writes+1
  return true
 end
 local function earlier(a,b)
  if a.score==b.score then return a.order<b.order end
  return a.score>b.score
 end
 local function run(b,x,now,edge,primary)
  local start=h.clock()
  local o=b.p:K2_GetActorLocation()
  x.origin={X=o.X,Y=o.Y,Z=o.Z};x.owners={}
  if primary and (edge or now>=(x.prune or 0) or #x.clips>=history) then
   x.prune=now+.14
   local n=0
   for i=1,#x.clips do
    local c=x.clips[i]
    if now-c.last>5.1 then
     if x.active[c.id]==c then x.active[c.id]=nil end
    else n=n+1;x.clips[n]=c end
   end
   for i=#x.clips,n+1,-1 do x.clips[i]=nil end
  end
  x.fresh={}
  if primary or x.work then discover(b,x,now,edge,primary) end
  local t=h.clock()
  local todo={}
  for _,r in pairs(x.book) do
   if edge or now+1e-6>=r.due then
    local delay=now-r.due
    r.score=r.rank+(r.player and r.rank>=2 and 3 or 0)+(not r.last and 1 or 0)
      +math.min(4,math.max(0,delay)*18)-(r.d or 0)/1e8
    todo[#todo+1]=r
   end
  end
  table.sort(todo,earlier)
  profile(x,'filter',t)
  t=h.clock()
  local count=0
  local cap=edge and simultaneous or primary and 14 or 9
  local used=0
  for i,r in ipairs(todo) do
   if count>=cap or (not edge and count>=8 and h.clock()-start>=.0015) then break end
   local ok,keep=pcall(sample,x,r,now)
   count=count+1
   if ok and keep then
    local c=x.active[r.id];local slow=(r.rank==1 or c.def.passive) and x.size>16 and now-c.first>.12
    local dt=slow and .125 or b.relaxed and .08 or .045
    r.due=now+dt;used=used+1
   else
    x.book[r.id]=nil;x.active[r.id]=nil;x.size=x.size-1
    if not ok then x.errors=x.errors+1 end
   end
  end
  x.fresh=nil
  x.debt=#todo-count
  if edge then x.edgeSkipped=x.debt end
  x.deferred=x.deferred+x.debt
  if not edge then x.peak=math.max(x.peak,used) end
  profile(x,'copy',t)
 end
 function lib.record(b,now,edge)
  local x=b.effects
  if not x then
   x={cls=StaticFindObject('/Script/Niagara.NiagaraComponent'),active={},walk=0,clips={},refresh=0,
    sweep=now+.16,worst=0,overflow=0,evicted=0,errors=0,world=b.world,turnActor=0,walkIndex=0,
    catalog={},tag={},scanPeak=0,shared=0,pass=0,scans=0,cached=0,book={},size=0,defs={},defCount=0,hero={},profile={},hot=0,writes=0,bulk=0,deferred=0,full=0,peak=0}
   b.effects=x
  end
  if valid(x.cls) then run(b,x,now,edge,true) end
 end
 function lib.slice(b,now)
  local x=b.effects
  if x and (x.work or (x.debt or 0)>0) then run(b,x,now,false,false) end
 end


 function lib.report(b,ac)
  local x=b.effects
  if not x then return end
  local tags,names,n={},{},0
  for _,c in ipairs(x.clips) do
   n=n+#c.samples
   if not tags[c.def.name] and #names<28 then tags[c.def.name]=true;names[#names+1]=c.def.name end
  end
  h.log(('radius=%.0fm clips=%d samples=%d overflow=%d evicted=%d errors=%d registryMax=%.2fms stopped=%s systems=%s'):format(
   lib.radius/100,#x.clips,n,x.overflow,x.evicted,x.errors,1000*x.worst,tostring(not not x.noSweep),table.concat(names,',')))
  h.log(('Perf34 ownerScans=%d peak=%d cached=%d sharedFamily=%d'):format(x.scans,x.scanPeak,x.cached,x.shared))
  h.log(('Perf32 writes=%d combat=%d bulk=%d peak=%d deferred=%d full=%d edgePending=%d'):format(x.writes,x.hot,x.bulk,x.peak,x.deferred,x.full,x.edgeSkipped or 0))
  for _,k in ipairs({'discover','family','owners','wake','registry','filter','copy'}) do
   local r=x.profile[k]
   if r then h.log(('Perf32 %s n=%d avg=%.3f max=%.3f ms'):format(k,r.n,1000*r.total/r.n,1000*r.worst)) end
  end
  ac.fxPool={}
 end
 local function quiet(node)
  if valid(node) then
   node:SetVisibility(false,false);node:Deactivate();node:SetComponentTickEnabled(false)
  end
 end
 local function destroy(o)if valid(o) then o:K2_DestroyActor() end end
 function lib.clear(ac,full)
  ac.fxPending=nil;ac.fxSettle=nil;ac.fxReady=nil
  for _,o in pairs(ac.fxPool or {}) do pcall(quiet,o) end
  if full then
   pcall(destroy,ac.fxActor);ac.fxActor=nil;ac.fxPool=nil
  end
 end
 local function mix(a,b,p)return a+(b-a)*p end
 local function angle(a,b,p)return a+((b-a+180)%360-180)*p end
 local function blend(x,y,p)
  return {X=mix(x.X,y.X,p),Y=mix(x.Y,y.Y,p),Z=mix(x.Z,y.Z,p)}
 end
 local function at(list,t)
  local lo,hi=2,#list
  while lo<hi do
   local mid=(lo+hi)//2
   if list[mid].time<=t then lo=mid+1 else hi=mid end
  end
  if hi>=2 then
   local a,b=list[hi-1],list[hi]
   if t>=a.time then
    local p=math.min(1,(t-a.time)/math.max(.0001,b.time-a.time))
    local x,y=a.t,b.t
    return {x=blend(x.x,y.x,p),scale=blend(x.scale,y.scale,p),r={
     Pitch=angle(x.r.Pitch,y.r.Pitch,p),Yaw=angle(x.r.Yaw,y.r.Yaw,p),Roll=angle(x.r.Roll,y.r.Roll,p)}}
   end
  end
  return list[1].t
 end
 function lib.seek(b,ac,frame,now,hide)
  local x=b.effects
  if ac.fxFailed or not x or not ac.fxPool or #x.clips==0 then return end
  ac.fxPending=nil;ac.fxSettle=nil
  local jobs,taken={},{}
  for i=#x.clips,1,-1 do
   local c=x.clips[i]
   local first=c.samples[1].time
   if not taken[c.id] and frame.time>=first-.026 and frame.time<=c.last+.026 then
    taken[c.id]=true
    if valid(c.asset) and not c.def.unsafe then
     local t=math.max(first,math.min(c.last,frame.time))
     local n=math.min(16,1+math.floor((t-first)*60+.5))
     jobs[#jobs+1]={clip=c,steps=n,i=0,stop=t,score=((c.def.passive and 1 or c.def.rank)+(c.player and c.def.rank>=3 and 1 or 0))*1e8-c.samples[#c.samples].d}
    else ac.skipped=(ac.skipped or 0)+1 end
   end
  end
  table.sort(jobs,function(l,r)return l.score>r.score end)
  ac.overCap=(ac.overCap or 0)+math.max(0,#jobs-render)
  while #jobs>render do table.remove(jobs);ac.skipped=(ac.skipped or 0)+1 end
  -- Only a fully settled, still active proxy may continue forward. Clip
  -- identity includes the recording segment, not just the Niagara system.
  local used={}
  local ready=ac.fxReady or {}
  ac.fxReady={}
  for _,job in ipairs(jobs) do
   local prev=ready[job.clip]
   if prev then
    local gap=job.stop-prev.stop
    local n=math.floor(gap*60+.5)
    local node=ac.fxPool[prev.kind]
    if gap>0 and n>=1 and n<=9 and n<job.steps and prev.age+n<=64
       and valid(node) and node:IsActive() and same(node:GetAsset(),job.clip.asset) then
     node:SetVisibility(false,false)
     job.kind=prev.kind;job.node=node;job.age=prev.age
     used[job.kind]=true
     ac.reuseCount=(ac.reuseCount or 0)+1
     ac.savedSteps=(ac.savedSteps or 0)+job.steps-n
     job.steps=n
    end
   end
  end
  for k,o in pairs(ac.fxPool) do if not used[k] then pcall(quiet,o) end end
  local free=1
  for _,job in ipairs(jobs) do
   if not job.kind then
    while used[free] do free=free+1 end
    job.kind=free;free=free+1
   end
  end
  for _,c in pairs(x.active) do
   if not c.def.unsafe and c.last==b.mark and valid(c.m) and not ac.hidden[c.id] then
    local ok=pcall(function()
     if same(c.m:GetAsset(),c.asset) and h.visible(c.m) then hide(ac,c.m,c.asset) end
    end)
    if not ok then ac.skipped=(ac.skipped or 0)+1 end
   end
  end
  if #jobs>0 then ac.fxPending={jobs=jobs,due=now+(ac.s.drag=='time' and .03 or 0),cls=x.cls} end
 end
 local function prepare(ac,job,cls)
  if not ac.fxActor then ac.fxActor=h.owner() end
  local node=ac.fxPool[job.kind]
  if not valid(node) then
   node=ac.fxActor:AddComponentByClass(cls,true,h.identity,true)
   assert(valid(node),'no FX proxy')
   ac.fxPool[job.kind]=node
   node:SetVisibility(false,false);node:SetAutoActivate(false);node:SetAutoDestroy(false)
   node:SetCollisionEnabled(0);node:SetGenerateOverlapEvents(false)
   ac.fxActor:FinishAddComponent(node,true,h.identity)
  end
  local clip=job.clip
  assert(valid(clip.asset),'expired FX')
  if not same(node:GetAsset(),clip.asset) then node:SetAsset(clip.asset,true) end
  assert(same(node:GetAsset(),clip.asset),'FX asset rejected')
  node:SetForceSolo(true)
  node:SetRandomSeedOffset(clip.seed)
  h.set(node,at(clip.samples,job.stop-(job.steps-1)/60))
  node:Activate(true)
  ac.resetCount=(ac.resetCount or 0)+1
  node:SetComponentTickEnabled(false)
  job.node=node
 end
 function lib.pump(ac,now)
  local p=ac.fxPending
  if not p or now<p.due then return end
  if not ac.s.cruise or not ac.s.cruise.owns or not a.gs:IsGamePaused(ac.s.cruise.world) then error('pause lost') end
  local start=h.clock()
  for i=1,8 do
   local job=p.jobs[1]
   local ok,err=pcall(function()
    if not job.node then prepare(ac,job,p.cls) end
    job.i=job.i+1
    h.set(job.node,at(job.clip.samples,job.stop-(job.steps-job.i)/60))
    job.node:AdvanceSimulation(1,1/60)
    ac.fxSteps=(ac.fxSteps or 0)+1
    if job.i>=job.steps then
     assert(job.node:IsActive(),'inactive proxy')
     job.node:SetVisibility(true,false)
     ac.fxReady[job.clip]={kind=job.kind,stop=job.stop,age=(job.age or 0)+job.steps}
     ac.fxBuilt=(ac.fxBuilt or 0)+1
    end
   end)
   if not ok then
    ac.rejected=(ac.rejected or 0)+1
    if ac.rejected<=3 then h.log('FX skipped '..job.clip.def.name..' '..tostring(err)) end
    pcall(quiet,ac.fxPool[job.kind])
    local row=ac.hidden[job.clip.id]
    if row and row.effect and valid(row.src) and same(row.src:GetAsset(),row.effect) then
     row.src:SetHiddenInGame(false,false)
     if not row.src.bHiddenInGame then ac.hidden[job.clip.id]=nil end
    end
   end
   if not ok or job.i>=job.steps then
    table.remove(p.jobs,1)
    if not p.jobs[1] then ac.fxPending=nil;ac.fxSettle=now+.04;return end
   end
   if h.clock()-start>=.00125 then break end
  end
 end
 return lib
end
