local failures,passed = 0,0
local function test(name,cfg,fn,clientCfg)
 table.clear(objects);table.clear(wires)
 local S,C=loadModule(true),loadModule(false)
 local ok,err=pcall(function()
  S.Configure(cfg).Start();C.Configure(clientCfg or cfg).Start()
  fn(S,C,S.Types)
 end)
 fail,drop=false,false
 S.Destroy();C.Destroy();settle()
 if ok then passed+=1;print("PASS",name) else failures+=1;print("FAIL",name,err) end
end
local function lastPacket() return wires[#wires][3] end
local function equal(a,b)
 if #a~=#b then return false end
 for i,v in a do if b[i]~=v then return false end end
 return true
end
test("Compact UInt fits the real eight-byte transport limit",{CompactUInt=true,MaxPacketBytes=8,MaxPacketsPerSecond=10000},function(S,C,T)
 local opt={Id=21,Schema=T.U32}
 local a,b=S.Event("tiny",opt),C.Event("tiny",opt)
 local inbox=b:Inbox(16)
 assert(a:FireClientNow(main,4294967295))
 assert(buffer.len(lastPacket())==8)
 assert(a:FireClient(main,133))
 assert(a:FireBatchClient(main,{14,15,16}))
 assert(a:FireAll(17)==1)
 tick();settle()
 for _,v in {4294967295,133,14,15,16,17} do assert(inbox:Poll()[1]==v) end
 assert(S.GetStats().QueuedMessages==0 and S.GetStats().QueuedBytes==0 and C.GetStats().DispatchBacklog==0)
 S.SetServerPolicy(a,{Validate=function() return true end})
 local up=a:Inbox(3)
 assert(b:FireBatchServerNow({4294967295,0}));tick();settle()
 assert(up:Poll()[2]==4294967295 and up:Poll()[2]==0)
end)
test("State preserves signed zero across no-op detection and delta",{MaxPacketsPerSecond=10000},function(S,C,T)
 local spec={Id=70,Schema={T.F64,T.F32,T.String}}
 local a,b=S.State("float",spec),C.State("float",spec)
 local text=string.rep("x",80)
 assert(a:Set(main,0,0,text)==1)
 tick();tick()
 assert(a:Set(main,-0.0,0,text)==2,"Signed zero change was discarded")
 tick();tick()
 local out,rev=b:Get()
 assert(rev==2 and 1/out[1]==-math.huge and 1/out[2]==math.huge)
 assert(a:Set(main,-0.0,-0.0,text)==3)
 tick();tick()
 out,rev=b:Get()
 assert(rev==3 and 1/out[2]==-math.huge)
 assert(S.GetStats().StateDeltas==2)
end)
test("Opt-in UInt batch modes reduce encoded bytes and preserve values",{CompactUIntBatches=true,MaxPacketsPerSecond=10000,MaxMessagesPerSecond=100000},function(S,C,T)
 local codec=S.CreateCodec(T.U16,20)
 for _,kind in {"runs","ramp","narrow","constant","random"} do
  local values={};local seed=91
  for i=1,128 do
   seed=(seed*1664525+1013904223)%4294967296
   values[i]=if kind=="runs" then (i-1)//32*10000 elseif kind=="ramp" then 1000+i elseif kind=="narrow" then 50000+seed%8 elseif kind=="constant" then 60000 else seed%65536
  end
  local data=codec.EncodeBatch(values)
  assert(equal(codec.DecodeBatch(data),values))
  assert(buffer.len(data)<=264)
  if kind~="random" then assert(buffer.readu8(data,0)==0xA9 and buffer.len(data)<264) end
  print("SIZE",kind,264,buffer.len(data),buffer.readu8(data,0))
 end
 local spec={Id=25,Schema=T.U16,From="Server"}
 local a,b=S.Event("batch",spec),C.Event("batch",spec)
 local received
 b:ConnectBatch(function(v) received=v end)
 local values=table.freeze(table.create(128,42))
 assert(a:FireBatchClientNow(main,values));tick()
 assert(equal(received,values) and table.isfrozen(received))
 assert(S.GetStats().SentBytes==buffer.len(lastPacket()) and S.GetStats().CompactUIntBatchesSent==1 and C.GetStats().CompactUIntBatchesReceived==1)
 assert(a:FireBatchClient(main,values));fail=true;tick();fail=false;tick()
 assert(equal(received,values) and S.GetStats().QueuedMessages==0 and S.GetStats().QueuedBytes==0)
end)
test("Compact batches enforce logical limits before delivery",{CompactUIntBatches=true,MaxPeerBacklog=32,MaxDispatchBacklog=64,MaxPacketsPerSecond=10000},function(S,C,T)
 local opt={Id=90,Schema=T.U16,From="Client",MaxPerSecond=20,Burst=20}
 local sr,cr=S.Event("upload",opt),C.Event("upload",opt)
 S.SetServerPolicy(sr,{Validate=function(_,v) return v==42 end})
 local got=0
 sr:Connect(function() got+=1 end)
 local codec=C.CreateCodec(T.U16,90)
 local p=codec.EncodeBatch(table.create(100,42))
 objects.Reliable.OnServerEvent.emit(main,p)
 settle()
 assert(got==0 and S.GetStats().DispatchDrops==100)
 local valid=codec.EncodeBatch(table.create(21,42))
 objects.Reliable.OnServerEvent.emit(main,valid)
 settle()
 assert(got==0 and S.GetStats().RateLimitedPackets>0)
 objects.Reliable.OnServerEvent.emit(main,codec.EncodeBatch(table.create(20,42)))
 settle()
 assert(got==20 and S.GetStats().DispatchBacklog==0 and S.GetStats().DispatchEstimatedBytes==0)
end)
test("Disabled feature rejects new tag safely",{CompactUIntBatches=true,MaxPacketsPerSecond=10000},function(S,C,T)
 local opt={Id=45,Schema=T.U16}
 local a,b=S.Event("mismatch",opt),C.Event("mismatch",opt)
 local inbox=b:Inbox(128)
 assert(a:FireBatchClientNow(main,table.create(100,4)))
 tick()
 assert(inbox:Count()==0 and C.GetStats().MalformedPackets==1)
 assert(a:FireClientNow(main,77));tick()
 assert(inbox:Poll()[1]==77)
end,{MaxPacketsPerSecond=10000})
test("Malformed compact frames are rejected atomically",{CompactUIntBatches=true,MaxPacketsPerSecond=10000,MaxMessagesPerSecond=100000},function(S,C,T)
 local opt={Id=61,Schema=T.U16}
 C.Event("bad",opt)
 local ib=C.Event("bad",opt):Inbox(255)
 local codec=C.CreateCodec(T.U16,61)
 local p=codec.EncodeBatch(table.create(64,60000))
 assert(buffer.readu8(p,0)==0xA9)
 local hits=0
 for size=0,buffer.len(p)-1 do
  local truncated=buffer.fromstring(buffer.readstring(p,0,size))
  assert(not codec.TryDecodeBatch(truncated))
  objects.Reliable.OnClientEvent.emit(truncated);hits+=1
 end
 local function corrupt(change)
  local d=buffer.fromstring(buffer.tostring(p));change(d)
  assert(not codec.TryDecodeBatch(d))
  objects.Reliable.OnClientEvent.emit(d);hits+=1
 end
 corrupt(function(d)buffer.writeu8(d,8,255)end)
 corrupt(function(d)buffer.writeu8(d,7,1)end)
 corrupt(function(d)buffer.writeu32(d,3,0)end)
 settle()
 assert(ib:Count()==0 and C.GetStats().DispatchBacklog==0 and C.GetStats().MalformedPackets==hits)
 assert(C.GetStats().DispatchEstimatedBytes==0)
end)
test("Compressed frozen batch splits without duplicates under tight peer limits",{CompactUIntBatches=true,MaxPeerBacklog=32,MaxDispatchBacklog=64,MaxPacketsPerFlush=1,MaxPacketsPerSecond=10000,MaxMessagesPerSecond=100000},function(S,C,T)
 local opt={Id=91,Schema=T.U32}
 local route,mirror=S.Event("split",opt),C.Event("split",opt)
 local got={}
 mirror:Connect(function(v) table.insert(got,v) end)
 local v={}
 for i=1,128 do v[i]=100000+i end
 table.freeze(v)
 assert(route:FireBatchClient(main,v))
 tick()
 assert(#got==32 and S.GetStats().QueuedMessages==96)
 fail=true;tick();fail=false
 assert(#got==32 and S.GetStats().QueuedMessages==96)
 for _=1,3 do tick() end
 assert(equal(got,v) and S.GetStats().QueuedMessages==0 and S.GetStats().QueuedBytes==0 and C.GetStats().DispatchBacklog==0)
end)
test("Compressed client payloads still receive per-value authorization",{CompactUIntBatches=true,MaxPacketsPerSecond=10000,MaxMessagesPerSecond=100000},function(S,C,T)
 local opt={Id=92,Schema=T.U16,From="Client"}
 local a,b=S.Event("policy",opt),C.Event("policy",opt)
 S.SetServerPolicy(a,{Validate=function(_,v)return v%2==1 end})
 local got={}
 a:Connect(function(_,v)table.insert(got,v)end)
 local v={};for i=1,128 do v[i]=i end
 assert(b:FireBatchServerNow(v));tick()
 assert(#got==64 and got[64]==127 and S.GetStats().PolicyRejected==64)
 assert(S.GetStats().DispatchBacklog==0 and S.GetStats().DispatchEstimatedBytes==0)
end)
test("Compression admits more values within a tight wire budget",{CompactUIntBatches=true,MaxPacketBytes=64,MaxBytesPerHeartbeat=64,MaxPeerBytesPerHeartbeat=64,MaxPacketsPerFlush=1,MaxPacketsPerSecond=10000},function(S,C,T)
 local opt={Id=93,Schema=T.U16}
 local a,b=S.Event("tight",opt),C.Event("tight",opt)
 local received
 b:ConnectBatch(function(v)received=v end)
 local v={};for i=1,128 do v[i]=i+1000 end
 assert(a:FireBatchClient(main,v));tick()
 assert(received and equal(received,v),"Packet splitting ignored compressed length")
 assert(S.GetStats().WindowPackets==1 and S.GetStats().WindowBytes==12 and S.GetStats().QueuedMessages==0)
end)
test("High-entropy routes may opt out while other routes compress",{CompactUIntBatches=true,MaxPacketsPerSecond=10000},function(S,C,T)
 local opt={Id=94,Schema=T.U16,CompressBatch=false}
 local a,b=S.Event("raw",opt),C.Event("raw",opt)
 local inbox=b:Inbox(128)
 local v=table.create(64,42)
 assert(a:FireBatchClientNow(main,v));tick()
 assert(buffer.readu8(lastPacket(),0)==0xA5 and buffer.len(lastPacket())==136 and inbox:Count()==64)
 assert(not pcall(S.Event,"raw",{Id=94,Schema=T.U16,CompressBatch=true}))
 local codec=S.CreateCodec(T.U16,94)
 objects.Reliable.OnClientEvent.emit(codec.EncodeBatch(v));tick()
 assert(C.GetStats().MalformedPackets==1 and inbox:Count()==64)
end)
print("RC63",passed,failures)
assert(failures==0)
