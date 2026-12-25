--!strict
-- Run after the RTT LocalScript in the generated Studio place.
assert(game:GetService("RunService"):IsStudio())
local storage = game:GetService("ReplicatedStorage")
local net = require(storage:WaitForChild("NetStream") :: ModuleScript)
local T = net.Types
local ready = net.Event("BatchProbe",{Id=60100,Schema=T.Bool,From="Client",MaxPerSecond=1})
local samples = net.Event("Samples",{Id=60101,Schema=T.U16,From="Server"})
local received,channels = 0,0
samples:ConnectBatch(function(values: {number})
 assert(table.isfrozen(values))
 for _,v in values do
  received+=1
  assert(v==received)
 end
end)
for i=1,8 do
 local route = net.Event("Channel"..i,{Id=60101+i,Schema=T.U16,From="Server"})
 route:Connect(function(v: number)
  assert(v==i and channels+1==v)
  channels+=1
 end)
end
local before = net.GetStats()
assert(ready:FireServer(true))
local deadline = os.clock()+10
repeat task.wait() until (received==128 and channels==8) or os.clock()>deadline
local after = net.GetStats()
assert(received==128 and channels==8 and before.CallbackErrors==after.CallbackErrors, "Incomplete batch probe")
assert(after.CompactBundlesReceived-before.CompactBundlesReceived==1, "Expected one compact bundle")
assert(after.CompactUIntBatchesReceived-before.CompactUIntBatchesReceived==1, "Expected one compact UInt batch")
print("NetStream Studio batch probe passed",received,"samples",channels,"channels",after.ReceivedBytes-before.ReceivedBytes,"received encoded bytes")
