-- Fork the adapter's remote endpoints per simulated player. Every client loads a
-- separate module and has its own queues, counters, callbacks and state.
local S = loadModule(true)
local cfg = {CompactUInt=true,CompactBundles=true,MaxPacketsPerHeartbeat=512,MaxPacketsPerSecond=1000,MaxMessagesPerSecond=5000}
S.Configure(cfg).Start()
local T = S.Types
local tickData = {Id=1,Schema=T.U32,From="Server"}
local update = {Id=2,Schema=T.U32,From="Server",LatestOnly=true}
local view = {Id=3,Schema={T.VarUInt,T.Bool,T.String}}
local request = {Id=6,Request=T.U16,Response=T.U16}
local first = {Id=9,Schema=T.UInt(9),From="Server"}
local second = {Id=10,Schema=T.U16,From="Server"}
local source = S.Event("Samples",tickData)
local recent = S.Unreliable("Aim",update)
local state = S.State("View",view)
local rpc = S.RPC("Who",request)
local r1,r2 = S.Event("Index",first),S.Event("Count",second)
local server = {Reliable=objects.Reliable,Unreliable=objects.Unreliable}
local endpoints,client,ids = {},{},{}
for name,remote in server do
 function remote:FireClient(p,data)
  assert(endpoints[p])
  endpoints[p][name].OnClientEvent.emit(data)
 end
end
rpc:Bind(function(player,n) return ids[player]+n end,function(player,n) return ids[player]~=nil and n<=1000 end)
local total,latest,replies,bundled = 0,0,0,0
local text = string.rep("z",30)
local function join(i,p)
 ids[p]=i
 endpoints[p]={}
 for name,remote in server do
  local target = {OnClientEvent=signal(), IsA=remote.IsA}
  function target:FireServer(data) remote.OnServerEvent.emit(p,data) end
  endpoints[p][name]=target
  objects[name]=target
 end
 local C = loadModule(false)
 C.Configure(cfg).Start()
 local inbox = C.Event("Samples",tickData)
 local data = {net=C,seen=0,aim=0,mirror=C.State("View",view),rpc=C.RPC("Who",request),n=0}
 client[i]=data
 local function onValue(v)
  data.seen+=1
  assert(v==data.seen)
  total+=1
 end
 if i%2==0 then inbox:ConnectBatch(function(a) for _,v in a do onValue(v) end end)
 else inbox:Connect(onValue) end
 C.Unreliable("Aim",update):Connect(function(v)
  assert(v>data.aim and v%128==i)
  data.aim=v
  latest+=1
 end)
 C.Event("Index",first):Connect(function(v) assert(v==i); bundled+=1 end)
 C.Event("Count",second):Connect(function(v) data.n=v; bundled+=1 end)
end
for i=1,100 do join(i,if i==1 then main else add()) end
local function checkPressure()
 local st=S.GetStats()
 assert(st.QueuedBytes==0 and st.QueuedMessages==0 and st.DispatchBacklog==0 and st.DispatchEstimatedBytes==0)
 assert(st.SendFailures==0 and st.RateLimitedPackets==0 and st.CallbackErrors==0 and st.Rejected==0)
end
local heap={}
for frame=1,1000 do
 for j=1,10 do assert(source:FireAll((frame-1)*10+j)==100) end
 for i,p in people do
  local c=client[i]
  if frame%50==0 then
   state:Set(p,frame*100+i,i%2==0,text)
   assert(c.rpc:RequestServer(function(status,n)
    assert(status=="ok" and n==i+frame)
    replies+=1
   end,frame))
  end
  assert(r1:FireClient(p,i) and r2:FireClient(p,frame))
  for j=1,10 do assert(recent:FireClient(p,(frame*10+j)*128+i)) end
 end
 tick()
 if frame%50==0 then tick(); tick() end
 checkPressure()
 for i,c in client do
  assert(c.seen==frame*10 and c.aim==(frame*10+10)*128+i and c.n==frame)
  if frame%50==0 then
   local fields,rev=c.mirror:Get()
   assert(rev==frame/50 and fields[1]==frame*100+i and fields[2]==(i%2==0) and fields[3]==text)
  end
 end
 if frame%250==0 then collectgarbage("collect"); table.insert(heap,math.floor(gcinfo())) end
end
assert(total==1000000 and latest==100000 and replies==2000 and bundled==200000)
local stats = S.GetStats()
assert(stats.LatestReplaced==900000 and stats.StateAcks==2000 and stats.CompactBundlesSent==100000)
for i,c in client do
 local st=c.net.GetStats()
 assert(st.DispatchBacklog==0 and st.DispatchDrops==0 and st.RateLimitedPackets==0 and st.MalformedPackets==0)
 assert(st.CallbackErrors==0 and st.DispatchEstimatedBytes==0 and st.PendingRPC==0 and st.CompactBundlesReceived==1000)
 assert(st.BatchCallbacks==(if i%2==0 then 1000 else 0))
 local p = people[i]
 c.net.Destroy()
 players.PlayerRemoving.emit(p)
 p.Parent=nil
 endpoints[p]=nil
end
S.Destroy()
print("100 isolated clients: samples, latest submissions, delivered latest, replies, bundled values",total,latest+stats.LatestReplaced,latest,replies,bundled)
print("VM heap KiB after collection every 250 frames",table.concat(heap,","))
