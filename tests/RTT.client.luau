--!strict
-- Install under StarterPlayerScripts. Use the same module as the server.
assert(game:GetService("RunService"):IsStudio())
local storage = game:GetService("ReplicatedStorage")
local net = require(storage:WaitForChild("NetStream") :: ModuleScript)
local seq = 0
local function measure(label: string, send: (number) -> boolean, connect: (any) -> any)
	local samples: {number} = {}
	local waiting, elapsed, started = 0, 0, 0
	local connection = connect(function(id: number)
		if id == waiting then elapsed = (os.clock()-started)*1000; waiting = 0 end
	end)
	local lost, rejected = 0, 0
	local before = net.GetStats()
	for i = 1, 105 do
		seq += 1
		waiting = seq
		started = os.clock()
		local ok = send(seq)
		while ok and waiting ~= 0 and os.clock()-started < 2 do task.wait() end
		if i > 5 then
			if not ok then rejected += 1
			elseif waiting ~= 0 then lost += 1
			else table.insert(samples, elapsed) end
		end
		waiting = 0
	end
	connection:Disconnect()
	table.sort(samples)
	local after = net.GetStats()
	local function p(f: number): number?
		return samples[math.ceil(#samples*f)]
	end
	print(label, "received", #samples, "timeouts", lost, "rejected", rejected, "ms p50/p95/p99", p(.5), p(.95), p(.99),
		"NetStream bytes sent/received including warmup", after.SentBytes-before.SentBytes, after.ReceivedBytes-before.ReceivedBytes)
end
for i, mode in {"Reliable", "Unreliable"} do
	local raw: any = storage:WaitForChild("Baseline"..mode, 15)
	assert(raw, "Missing Studio server harness")
	local codec = net.CreateCodec(net.Types.U16, 59999+i)
	local route = net.Event("Echo"..mode, {Id = 59999+i, Schema = net.Types.U16, Inline = true, Unreliable = i == 2})
	measure("Native "..mode, function(id)
		raw:FireServer(codec.Encode(id))
		return true
	end, function(cb) return raw.OnClientEvent:Connect(function(data) cb(codec.Decode(data)) end) end)
	measure("NetStream "..mode, function(id) return route:FireServerNow(id) end, function(cb) return route:Connect(cb) end)
end
