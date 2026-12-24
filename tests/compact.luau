local S,C = loadModule(true),loadModule(false)
local T = S.Types
local cfg = {CompactUInt=true, MaxPacketsPerSecond=100000, MaxMessagesPerSecond=100000, MaxPacketBytes=96, MaxBytesPerHeartbeat=192, MaxPeerBytesPerHeartbeat=96, MaxPacketsPerFlush=1, MaxPeerBacklog=16, WideRPC=WIDE}
S.Configure(cfg).Start()
C.Configure(cfg).Start()
for width=1,32 do
 local id = 65535-width
 local name = "UInt"..width
 local spec = {Id=id, Schema=T.UInt(width), Unreliable=width%2==0}
 local a,b = S.Event(name,spec),C.Event(name,spec)
 S.SetServerPolicy(a,{Validate=function() return true end})
 local ai,bi = a:Inbox(32),b:Inbox(32)
 local max = 2^width-1
 for _,v in {0,max,math.floor(max/2)} do
  assert(a:FireClientNow(main,v))
  local d = wires[#wires][3]
  assert(buffer.len(d)==4+math.ceil(width/8) and buffer.readu8(d,0)==0xA7)
  assert(buffer.readu16(d,1)==id and buffer.readu8(d,3)==width)
  assert(b:FireBatchServerNow(table.freeze({v})))
  tick()
  assert(ai:Poll()[2]==v and bi:Poll()[1]==v)
  assert(b:FireServer(v) and a:FireBatchClient(main,{v}))
  tick()
  assert(ai:Poll()[2]==v and bi:Poll()[1]==v)
  local remote = if spec.Unreliable then objects.Unreliable else objects.Reliable
  local initial = C.GetStats().MalformedPackets
  buffer.writeu8(d,3,width+1)
  remote.OnClientEvent.emit(d)
  buffer.writeu8(d,3,width)
  remote.OnClientEvent.emit(buffer.fromstring(buffer.tostring(d):sub(1,-2)))
  if width%8~=0 then
   buffer.writebits(d,32+width,1,1)
   remote.OnClientEvent.emit(d)
  end
  tick()
  assert(bi:Count()==0 and C.GetStats().MalformedPackets-initial==(if width%8==0 then 2 else 3))
 end
 assert(not pcall(a.FireClientNow,a,main,max+1))
 assert(not pcall(b.FireBatchServerNow,b,{-1}))
 local values = table.freeze(table.create(17,max))
 assert(a:FireBatchClientNow(main,values))
 S.ClearCache()
 settle()
 assert(bi:Count()==16 and S.GetStats().QueuedMessages==1)
 for _=1,16 do assert(bi:Poll()[1]==max) end
 tick()
 assert(bi:Poll()[1]==max and C.GetStats().DispatchDrops==0)
 assert(a:FireClient(main,max))
 fail=true
 tick()
 fail=false
 assert(S.GetStats().QueuedMessages==(if spec.Unreliable then 0 else 1))
 tick()
 if spec.Unreliable then assert(bi:Count()==0) else assert(bi:Poll()[1]==max) end
 table.clear(wires)
end
local opt = {Id=100,Request={},Response={}}
local sr,cr = S.RPC("empty",opt),C.RPC("empty",opt)
sr:Bind(function() end,function() return true end)
local result
assert(cr:RequestServer(function(status) result=status end))
tick()
assert(buffer.readu8(wires[#wires][3],0)==0xA5)
tick()
assert(result=="ok")
local a = S.Event("U",{Id=9,Schema=T.U16})
local b = C.Event("U",{Id=9,Schema=T.U16}):Inbox(32)
tick()
for i=1,17 do assert(a:FireClientNow(main,i)) end
assert(S.GetStats().WindowBytes==96 and S.GetStats().QueuedMessages==1)
settle()
tick()
for i=1,17 do assert(b:Poll()[1]==i) end
assert(S.GetStats().QueuedBytes==0)
local peer = add()
assert(a:FireAll(73)==2)
tick()
assert(b:Poll()[1]==73 and S.GetStats().BroadcastReuses>0)
print("compact 1..32 OK",S.GetStats().CompactSent,C.GetStats().CompactReceived)
S.Destroy()
C.Destroy()
