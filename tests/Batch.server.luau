--!strict
-- Place next to the RTT server test. Run only in a disposable Studio place.
assert(game:GetService("RunService"):IsStudio())
local storage = game:GetService("ReplicatedStorage")
local net = require(storage:WaitForChild("NetStream") :: ModuleScript)
local T = net.Types
local ready = net.Event("BatchProbe",{Id=60100,Schema=T.Bool,From="Client",MaxPerSecond=1})
local samples = net.Event("Samples",{Id=60101,Schema=T.U16,From="Server"})
local values = table.create(128)
for i=1,128 do values[i]=i end
table.freeze(values)
local channels = {}
for i=1,8 do channels[i]=net.Event("Channel"..i,{Id=60101+i,Schema=T.U16,From="Server"}) end
net.SetServerPolicy(ready,{Validate=function(_: Player,ok: boolean) return ok end})
ready:Connect(function(peer: Player)
 assert(samples:FireBatchClient(peer,values))
 for i=1,8 do assert(channels[i]:FireClient(peer,i)) end
end)
