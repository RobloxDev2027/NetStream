-- Include admission, decoding, dispatch and callback work. No Roblox transport.
local S,C = loadModule(true),loadModule(false)
local cfg = {MaxPacketsPerSecond=1000000, MaxMessagesPerSecond=100000000,DispatchMaxPerSlice=256}
S.Configure(cfg).Start()
C.Configure(cfg).Start()
local route = C.Event("samples",{Id=1,Schema=C.Types.U16})
local codec = C.CreateCodec(C.Types.U16,1)
local single = codec.Encode(123)
local schema = binary.Compile(binary.Types.U16)
local values = {}
for i=1,128 do values[i]=i end
local d = binary.EncodeCheckedValues(schema,1,values,128)
local function measure(name,n,run)
 local times = {}
 for k=1,8 do
  local start = os.clock()
  local total = run(n)
  local elapsed = os.clock()-start
  assert(total==n*(if name=="decode" then 123 else 8256))
  if k>1 then table.insert(times,elapsed*1e9/n) end
 end
 table.sort(times)
 print(C.GetVersion(),name,string.format("%.1f",times[4]))
end
measure("decode",100000,function(n)
 local sum = 0
 for i=1,n do sum+=codec.Decode(single) end
 return sum
end)
local sum = 0
local function drain(n)
 sum=0
 for _=1,n do
  clock += 1/60
  beats[2].emit()
  objects.Reliable.OnClientEvent.emit(d)
  settle()
 end
 assert(C.GetStats().DispatchBacklog==0 and C.GetStats().RateLimitedPackets==0 and C.GetStats().DispatchDrops==0)
 return sum
end
local sub = route:Connect(function(v) sum+=v end)
measure("128 callbacks",600,drain)
sub:Disconnect()
if route.ConnectBatch then
 route:ConnectBatch(function(arr)
  for _,v in arr do sum+=v end
 end)
 measure("batch callback",600,drain)
end
assert(C.GetStats().CallbackErrors==0)
S.Destroy()
C.Destroy()
