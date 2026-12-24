-- State recovery with a missing baseline, retry pressure and independent peers.
local S,C = loadModule(true),loadModule(false)
local T = S.Types
local cfg = {CompactUInt=true, MaxPacketsPerSecond=5000, MaxQueuedMessages=80}
S.Configure(cfg).Start()
C.Configure(cfg).Start()
local spec = {Id=51,Schema={T.QuantizedVector3(16,5),T.Bool,T.String}}
local src,mirror = S.State("Grid",spec),C.State("Grid",spec)
local description = string.rep("a",50)
for i=1,4 do
 src:Set(main,vector.create(i+0.005,0,-i),i%2==0,description)
 tick()
 tick()
 local r,v = mirror:Get()
 assert(v==i and r[1].X==i and r[2]==(i%2==0))
end
assert(S.GetStats().StateDeltas==3)
drop=true
src:Set(main,vector.create(7,0,0),false,description)
tick()
drop=false
src:Set(main,vector.create(8,0,0),false,description)
assert(mirror:Resync())
tick()
tick()
tick()
assert(mirror:Get()[1].X==8 and S.GetStats().StateAcks==5)
local policy = {Validate=function() return true end}
local opt = {Id=57,Schema=T.U16}
local route = S.Event("Queue",opt)
local recv = C.Event("Queue",opt):Inbox(80)
S.SetServerPolicy(route,policy)
local inbox = route:Inbox(10)
local other = add()
local codec = C.CreateCodec(T.U16,57)
for i=1,6 do
 objects.Reliable.OnServerEvent.emit(if i%2==0 then other else main,codec.Encode(i))
end
players.PlayerRemoving.emit(other)
other.Parent=nil
assert(S.GetStats().DispatchBacklog==3)
settle()
for i=1,5,2 do assert(inbox:Poll()[2]==i) end
assert(S.GetStats().DispatchEstimatedBytes==0)
fail=true
local values = table.freeze({7,10,20})
assert(route:FireBatchClient(main,values))
for _=1,1000 do
 tick()
 S.Flush()
 S.FlushTarget(main)
 assert(S.GetStats().QueuedMessages==3 and S.GetStats().WindowPackets==1)
end
S.ClearCache()
fail=false
tick()
for _,v in values do assert(recv:Poll()[1]==v) end
assert(recv:Count()==0)
local uiConfig = {Id=60,Schema=T.U32,Actions=3}
local view,client = S.SecureUI("panel",uiConfig),C.SecureUI("panel",uiConfig)
local applied = 0
view:Bind(function(player)
 applied+=1
 view:Set(player,applied)
end,function(_,action) return action==2 end)
view:Set(main,0)
tick()
tick()
assert(client:Submit(1,2) and client:Submit(1,2))
tick()
tick()
tick()
assert(applied==1 and not client:Submit(1,2))
assert(client:Get()[1]==1)
S.Destroy()
C.Destroy()
print("state, retry, disconnect and UI recovery passed")
