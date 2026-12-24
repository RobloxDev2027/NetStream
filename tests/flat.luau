local S,C = loadModule(true),loadModule(false)
local cfg = {CompactUInt=true, CompactBundles=true, MaxMessagesPerSecond=100000, MaxPacketsPerSecond=10000,
 MaxDispatchBacklog=300, MaxPeerBacklog=300, DispatchMaxPerSlice=3, DispatchSlicesPerHeartbeat=1, Profile=true}
S.Configure(cfg).Start()
C.Configure(cfg).Start()
local T = S.Types
for w=1,34 do
 local spec = if w==33 then T.Bool elseif w==34 then T.Vector3 else T.UInt(w)
 local codec = S.CreateCodec(spec,w)
 for _,n in {1,2,7,24,128,255} do
  local values = {}
  for i=1,n do
   values[i] = if w==33 then i%2==0 elseif w==34 then vector.create(i,2,-i) else (i*47)%(2^w)
  end
  local data = codec.EncodeBatch(values)
  local ok,out = codec.TryDecodeBatch(data)
  assert(ok and #out==n)
  for i,v in values do assert(out[i]==v) end
  if n==1 then assert(codec.Decode(data)==values[1]) else assert(not pcall(codec.Decode,data)) end
  local short = buffer.fromstring(buffer.tostring(data):sub(1,-2))
  assert(not codec.TryDecodeBatch(short))
  assert(not codec.TryDecodeBatch(buffer.fromstring(buffer.tostring(data).."\0")))
  if w<=32 then
   local single = codec.Encode(values[1])
   buffer.writeu8(single,7,2)
   assert(not pcall(codec.Decode,single))
   buffer.writeu8(single,7,1)
   if w%8~=0 then
    buffer.writebits(single,64+w,1,1)
    assert(not pcall(codec.Decode,single) and not codec.TryDecodeBatch(single))
   end
  end
 end
end
local spec = {Id=200,Schema=T.U16}
local a,b = S.Event("array",spec),C.Event("array",spec)
local observed = {}
b:Connect(function(v) table.insert(observed,v) end)
local bulk = {}
for i=1,128 do bulk[i]=i end
assert(a:FireBatchClientNow(main,bulk))
assert(C.GetStats().DispatchBacklog==128 and C.GetStats().DispatchJobs==1)
settle()
assert(#observed==3 and C.GetStats().DispatchBacklog==125 and C.GetStats().DispatchEstimatedBytes>0)
assert(a:FireBatchClientNow(main,table.create(200,1)))
assert(C.GetStats().DispatchDrops==200)
for _=1,42 do tick() end
assert(C.GetStats().DispatchBacklog==0 and C.GetStats().DispatchEstimatedBytes==0)
for i=1,128 do assert(observed[i]==i) end
assert(not pcall(b.ConnectBatch,b,function() end))
assert(not pcall(a.ConnectBatch,a,function() end))
b:DisconnectAll()
local received
local sub = b:ConnectBatch(function(values) received=values end)
assert(not pcall(b.Connect,b,function() end))
assert(a:FireBatchClientNow(main,bulk))
tick()
assert(table.isfrozen(received) and #received==128 and received[128]==128)
assert(a:FireClientNow(main,77))
tick()
assert(#received==1 and received[1]==77)
assert(a:FireBatchClientNow(main,bulk))
sub:Disconnect()
b:Connect(function() error("stale batch listener") end)
tick()
assert(C.GetStats().CallbackErrors==0)
local bool = {Id=201,Schema=T.Bool}
local vals
C.Event("bool",bool):ConnectBatch(function(v) vals=v end)
local bs = S.Event("bool",bool)
bs:FireClient(main,false)
tick()
assert(#vals==1 and vals[1]==false)
bs:FireBatchClient(main,{true,false,true})
tick()
assert(#vals==3 and vals[2]==false)
local vc = C.CreateCodec(T.Vector3,202)
local vectors = {Id=202,Schema=T.Vector3}
local vi = C.Event("Vector",vectors):Inbox(10)
local vb = vc.EncodeBatch({vector.create(1,0,1),vector.create(2,1,1)})
buffer.writef32(vb,20,math.huge)
local pre = C.GetStats().MalformedPackets
objects.Reliable.OnClientEvent.emit(vb)
tick()
assert(C.GetStats().MalformedPackets==pre+1 and vi:Count()==0)
-- Policy and dispatch still run independently for every client-supplied sample.
local got = {}
S.SetServerPolicy(a,{Validate=function(_,v) return v%2==1 end})
a:Connect(function(peer,v) if peer==main then table.insert(got,v) end end)
b:FireBatchServerNow({1,2,3,4,5,6,7,8,9})
tick()
tick()
tick()
assert(#got==5 and got[3]==5 and S.GetStats().PolicyRejected==4)
local peer = add()
objects.Reliable.OnServerEvent.emit(peer,C.CreateCodec(T.U16,200).EncodeBatch(bulk))
tick()
assert(S.GetStats().DispatchBacklog==125)
players.PlayerRemoving.emit(peer)
peer.Parent=nil
assert(S.GetStats().DisconnectedDrops==125 and S.GetStats().DispatchEstimatedBytes==0 and S.GetStats().DispatchBacklog==0)
assert(S.GetStats().CallbackErrors==0)
local state = {Id=250,Schema={T.String,T.VarUInt,T.VarInt}}
local record,mirror = S.State("dynamic",state),C.State("dynamic",state)
for i,val in {0,128,16384,2097152,4294967295} do
 record:Set(main,string.rep("x",60),val,-math.floor(val/2))
 tick()
 tick()
 assert(mirror:Get()[2]==val and mirror:Get()[3]==-math.floor(val/2))
end
assert(S.GetStats().StateDeltas==4)
S.Destroy()
C.Destroy()
print("bulk codecs, logical backlog, per-item policies and state sizes passed")
