--!strict
-- Install only in a disposable Studio place under ServerScriptService.
assert(game:GetService("RunService"):IsStudio())
local storage = game:GetService("ReplicatedStorage")
local net = require(storage:WaitForChild("NetStream") :: ModuleScript)
local function valid(_: Player, id: number): boolean
	return id > 0 and id <= 1000
end
for i, mode in {"Reliable", "Unreliable"} do
	local lossy = i == 2
	local codec = net.CreateCodec(net.Types.U16, 59999+i)
	local route = net.Event("Echo"..mode, {Id = 59999+i, Schema = net.Types.U16, Inline = true, Unreliable = lossy})
	net.SetServerPolicy(route, {Validate = valid})
	route:Connect(function(peer: Player, id: number) route:FireClientNow(peer, id) end)
	local raw: any = if lossy then Instance.new("UnreliableRemoteEvent") else Instance.new("RemoteEvent")
	raw.Name = "Baseline"..mode
	raw.OnServerEvent:Connect(function(peer: Player, data: any)
		local ok, id = pcall(codec.Decode, data)
		if ok and valid(peer, id) then raw:FireClient(peer, codec.Encode(id)) end
	end)
	raw.Parent = storage
end
