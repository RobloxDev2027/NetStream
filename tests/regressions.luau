-- Each case starts with an independent simulation.
local failures = 0
local function test(title, config, fn)
 local S,C = loadModule(true),loadModule(false)
 table.clear(objects)
 table.clear(wires)
 S.Configure(config).Start()
 C.Configure(config).Start()
 local ok,err = pcall(fn,S,C,S.Types)
 fail,drop = false,false
 S.Destroy()
 C.Destroy()
 settle()
 if not ok then failures += 1 end
 if ok then print("PASS",title) else print("FAIL",title,err) end
end
test("singleton receive counters",{},function(S,C,T)
 local config = {Id=1,Schema=T.U16}
 C.Event("A",config)
 assert(S.Event("A",config):FireClientNow(main,77))
 assert(C.GetStats().ReceivedBatches==1,"missing scalar packet")
end)
for _,batch in {false,true} do
 test(if batch then "direct batch retry" else "direct scalar retry",{},function(S,C,T)
  local spec = {Id=1,Schema=T.U8,From="Client",MaxPerSecond=1,Burst=1}
  local sr,cr = S.Event("A",spec),C.Event("A",spec)
  S.SetServerPolicy(sr,{Validate=function() return true end})
  local function send()
   if batch then return cr:FireBatchServerNow({1}) end
   return cr:FireServerNow(1)
  end
  fail = true
  assert(not send())
  fail = false
  assert(send())
  assert(#wires==1,"unsent attempt consumed pacing credit")
 end)
end
test("invalid second route in bundle",{},function(S,C,T)
 local first = {Id=1,Schema=T.U8,Inline=true}
 local inbox = C.Event("first",first):Inbox(4)
 C.Event("second",{Id=2,Schema=T.U16})
 S.Event("first",first):FireClient(main,3)
 S.Event("second",{Id=2,Schema=T.U8}):FireClient(main,4)
 tick()
 assert(C.GetStats().MalformedPackets==1 and inbox:Count()==0,"partial bundle dispatched")
end)
test("discarded player work",{},function(S,C,T)
 local spec = {Id=1,Schema=T.U16}
 local r = S.Event("A",spec)
 S.SetServerPolicy(r,{Validate=function() return true end})
 r:Connect(function() end)
 local peer = add()
 objects.Reliable.OnServerEvent.emit(peer,C.CreateCodec(T.U16,1).Encode(99))
 players.PlayerRemoving.emit(peer)
 table.remove(people)
 peer.Parent = nil
 assert(S.GetStats().DispatchBacklog==0 and S.GetStats().DispatchEstimatedBytes==0,"stale jobs retained")
end)
test("unusable RPC response",{MaxPacketBytes=16},function(S,C,T)
 assert(not pcall(S.RPC,"R",{Id=1,Request=T.U8,Response=T.F64}),"accepted a response that can never fit")
 S.Event("R",{Id=1,Schema=T.Bool})
end)
test("unusable UI action",{MaxQueuedBytes=16},function(S,C,T)
 assert(not pcall(S.SecureUI,"U",{Id=1,Schema=T.U8,Actions=1}),"accepted permanently blocked action")
 S.Event("U",{Id=1,Schema=T.Bool})
end)
test("release disconnected callbacks",{},function(S,C,T)
 local r = C.Event("A",{Id=1,Schema=T.U8})
 local node = r:Connect(function() end)
 r:Connect(function() end)
 node:Disconnect()
 assert(node.callback==nil and node.next==nil and node.route==nil,"disconnected handle retains listeners")
 node:Disconnect()
end)
test("dispatch list mutation",{},function(S,C,T)
 local spec = {Id=1,Schema=T.U8}
 local r = C.Event("A",spec)
 local nextNode
 local calls = 0
 r:Once(function() nextNode:Disconnect() end)
 nextNode = r:Connect(function() error("should never run") end)
 r:Connect(function() calls+=1 end)
 S.Event("A",spec):FireClientNow(main,1)
 settle()
 assert(calls==1 and C.GetStats().CallbackErrors==0)
end)
assert(failures==0,tostring(failures).." regression failures")
