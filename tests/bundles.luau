for _,compact in {false,true} do
 local S,C = loadModule(true),loadModule(false)
 local cfg = {CompactBundles=compact, CompactUInt=true,MaxPacketBytes=128,MaxBytesPerHeartbeat=128,MaxPeerBytesPerHeartbeat=128}
 S.Configure(cfg).Start()
 C.Configure(cfg).Start()
 local routes,seen = {},{}
 for i=1,8 do
  local opts = {Id=100+i, Schema=S.Types.U16, Inline=i<=2}
  routes[i]=S.Event("item"..i,opts)
  local b = C.Event("item"..i,opts)
  if i%2==0 then b:ConnectBatch(function(values) assert(#values==1); table.insert(seen,values[1]) end)
  else b:Connect(function(v) table.insert(seen,v) end) end
 end
 for i=1,8 do assert(routes[i]:FireClient(main,i+500)) end
 fail=true
 tick()
 fail=false
 assert(#wires==0 and S.GetStats().QueuedMessages==8)
 tick()
 local msg = wires[1][3]
 assert(#wires==1 and buffer.len(msg)==(if compact then 42 else 74))
 assert(C.GetStats().ReceivedBytes==buffer.len(msg) and C.GetStats().ReceivedBatches==1 and C.GetStats().InlineDispatches==2)
 assert(#seen==8 and S.GetStats().CompactBundlesSent==(if compact then 1 else 0))
 for i=1,8 do assert(seen[i]==i+500) end
 for n=0,buffer.len(msg)-1 do
  objects.Reliable.OnClientEvent.emit(buffer.fromstring(buffer.tostring(msg):sub(1,n)))
 end
 buffer.writeu8(msg,buffer.len(msg)-3,17)
 objects.Reliable.OnClientEvent.emit(msg)
 tick()
 assert(#seen==8 and C.GetStats().MalformedPackets==buffer.len(msg)+1)
 assert(C.GetStats().CallbackErrors==0 and C.GetStats().DispatchEstimatedBytes==0)
 S.Destroy()
 C.Destroy()
 table.clear(objects)
 table.clear(wires)
end
print("bundle sizes, retry, inline and truncation passed")
