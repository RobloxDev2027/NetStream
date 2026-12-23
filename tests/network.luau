local S,C=loadModule(true),loadModule(false)
local T=S.Types
local cfg={MaxPacketBytes=128,MaxBytesPerHeartbeat=512,MaxPeerBytesPerHeartbeat=256,Profile=true,WideRPC=WIDE,EarlyFlush=true,MaxPacketsPerSecond=5000}
for _,net in {S,C} do net.Configure(cfg).Start() end
local function pair(id,spec,opts)
 local o=opts or {}
 o.Id=id
 o.Schema=spec
 return S.Event("E"..id,o),C.Event("E"..id,o)
end
local a,b=pair(1,T.U16)
local x,y=pair(2,T.U16)
local inbox=b:Inbox(32)
local other=y:Inbox(32)
local z,w=pair(3,T.String)
local strings=w:Inbox(5)
local l,u=pair(4,T.U16,{Unreliable=true,LatestOnly=true})
local latest=u:Inbox(3)
fail=true
assert(a:FireClient(main,9) and x:FireClient(main,8))
tick()
assert(S.GetStats().QueuedMessages==2 and inbox:Count()==0)
fail=false
tick()
assert(inbox:Poll()[1]==9 and other:Poll()[1]==8 and S.GetStats().BundlesSent==1)
for _,route in {a,z} do
 fail=true
 assert(route:FireClient(main,if route==a then 42 else "yes"))
 tick()
 assert(S.GetStats().QueuedMessages==1)
 fail=false
 tick()
 assert(S.GetStats().QueuedMessages==0)
end
assert(inbox:Poll()[1]==42 and strings:Poll()[1]=="yes")
for i=1,500 do assert(l:FireClient(main,i)) end
tick()
assert(latest:Count()==1 and latest:Poll()[1]==500)
local received=0
a:Connect(function(_,v) received+=v end)
assert(b:FireServerNow(5))
settle()
assert(received==0 and S.GetStats().UnprotectedDrops==1)
S.SetServerPolicy(a,{Validate=function(_,v) return v<=10 end})
local doomed
a:Once(function() doomed:Disconnect(); a:Connect(function() received+=100 end) end)
doomed=a:Connect(function() received+=1000 end)
a:Connect(function() error("expected") end)
a:Connect(function() coroutine.yield() end)
b:FireBatchServer({2,20,3})
tick()
assert(received==105 and S.GetStats().YieldRejected==2 and S.GetStats().DispatchEstimatedBytes==0)
local r1,r2=pair(5,T.U8,{MaxPerSecond=1,Burst=1})
S.SetServerPolicy(r1,{Validate=function() return true end})
local rt=r1:Inbox(5)
r2:FireServerNow(7)
local saved=wires[#wires][3]
objects.Reliable.OnServerEvent.emit(main,saved)
objects.Unreliable.OnServerEvent.emit(main,saved)
objects.Reliable.OnServerEvent.emit(main,buffer.create(2))
settle()
assert(rt:Count()==1 and S.GetStats().RateLimitedPackets>0 and S.GetStats().MalformedPackets>=2)
local opt={Id=10,Request=T.U16,Response=T.U16,Timeout=1}
local sr,cr=S.RPC("R",opt),C.RPC("R",opt)
local calls,results=0,{}
local function cb(status,v) table.insert(results,{status,v}) end
sr:Bind(function(_,v) calls+=1; return v+1 end,function(_,v) return v<90 end)
local h=assert(cr:RequestServer(cb,5))
tick()
local req=wires[#wires][3]
tick()
local response=wires[#wires][3]
assert(#results==1 and results[1][2]==6 and not h:IsPending())
objects.Reliable.OnServerEvent.emit(main,req)
objects.Reliable.OnClientEvent.emit(response)
settle()
assert(#results==1 and calls==1 and S.GetStats().ReplayRejected==1)
local cancel=assert(cr:RequestServer(cb,9))
assert(cancel:Cancel() and not cancel:Cancel())
tick()
assert(results[2][1]=="cancelled")
assert(cr:RequestServer(cb,99))
tick()
tick(2)
assert(results[3][1]=="timeout")
local spec={Id=20,Schema={T.String,T.U16,T.Bool}}
local state,mirror=S.State("State",spec),C.State("State",spec)
local str=string.rep("a",65)
state:Set(main,str,1,true)
tick()
tick()
state:Set(main,str,2,false)
tick()
tick()
assert(mirror:Get()[2]==2 and mirror:Get()[3]==false and S.GetStats().StateDeltas==1)
drop=true
state:Set(main,str,3,false)
tick()
drop=false
tick(2)
tick()
assert(mirror:Get()[2]==3 and S.GetStats().StateRetries>0)
local ui={Id=30,Schema=T.U8,Actions=2}
local view,client=S.SecureUI("UI",ui),C.SecureUI("UI",ui)
local actions=0
view:Bind(function() actions+=1 end,function(_,cmd) return cmd==1 end)
view:Set(main,7)
tick()
tick()
assert(client:Submit(1,1) and client:Submit(1,2))
tick()
objects.Reliable.OnServerEvent.emit(main,wires[#wires][3])
settle()
assert(actions==1)
local frozen=table.freeze({1,2,3})
for i=100,300 do
 local f=S.Event("test"..i,{Id=i,Schema=T.U16})
 for j=1,2 do assert(f:FireBatchClient(main,frozen)) end
 tick()
end
assert(S.GetStats().CacheHits>=201 and S.GetStats().CacheEvictions>=137)
for i=1,31 do add() end
local urgent=pair(7,T.String,{Priority="Urgent"})
assert(urgent:FireAll("burst")==32)
settle()
assert(S.GetStats().EarlyFlushes>0 and S.GetStats().BroadcastReuses==31)
tick()
for i=1,100 do assert(a:FireAll(i)==32) end
local function account()
 local count,size=0,0
 for _,peer in people do
  for _,q in S.GetQueueStats(peer) do count+=q.Messages; size+=q.Bytes end
 end
 local st=S.GetStats()
 assert(count==st.QueuedMessages and size==st.QueuedBytes and st.WindowBytes<=512 and st.WindowPackets<=128)
end
for i=1,50 do tick(); account() end
assert(S.GetStats().QueuedMessages==0 and S.GetStats().PressureFrames>0)
math.randomseed(12345)
for i=1,10000 do
 table.clear(wires)
 for j=1,12 do
  local peer=people[math.random(1,32)]
  local route=({a,x,l})[math.random(1,3)]
  assert(route:FireClient(peer,i))
 end
 tick()
 account()
end
tick()
for i=1,25 do assert(a:FireClientNow(main,i)) end
assert(S.GetStats().WindowBytes==250)
assert(a:FireClientNow(main,26))
assert(S.GetStats().QueuedMessages==1 and S.GetStats().PeerBudgetStops>0)
tick()
assert(S.GetStats().QueuedMessages==0)
local peer=table.remove(people)
assert(sr:RequestClient(peer,cb,5))
players.PlayerRemoving.emit(peer)
peer.Parent=nil
settle()
assert(results[4][1]=="disconnected")
assert(cr:RequestServer(cb,1))
C.Destroy()
S.Destroy()
settle()
assert(#results==5 and results[5][1]=="destroyed" and S.GetStats().QueuedBytes==0 and C.GetStats().PendingRPC==0)
print("network simulation passed",clock,S.GetStats().SentMessages)
