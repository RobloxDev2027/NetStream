local S,C = loadModule(true),loadModule(false)
local cfg = {CompactUInt=true,MaxMessagesPerSecond=100000,MaxPacketsPerSecond=20000,WideRPC=true,Profile=true}
S.Configure(cfg).Start()
C.Configure(cfg).Start()
local T = S.Types
local routes = {}
local record = {}
for i=1,100 do
 if i>1 then add() end
 record[people[i]] = i
end
for i=1,4 do
 routes[i] = S.Event("Queue"..i,{Id=i,Schema=T.U32,Priority=({"High","Background","Normal","Urgent"})[i]})
end
drop = true
math.randomseed(619)
local received = 0
local function audit()
 for _,wire in wires do
  local msg = wire[3]
  assert(buffer.len(msg)==8 and buffer.readu8(msg,0)==0xA7)
  local v = buffer.readu32(msg,4)
  assert(v%100+1==record[wire[2]] and buffer.readu16(msg,1)==v%4+1)
  received+=1
 end
 table.clear(wires)
end
for frame=0,9999 do
 for index=1,100 do
  local v = frame*100+index-1
  assert(routes[v%4+1]:FireClient(people[index],v))
 end
 assert(S.GetStats().QueuedMessages==100)
 fail = frame%47==13
 tick()
 if fail then
  assert(S.GetStats().QueuedMessages==100 and #wires==0)
  fail=false
  tick()
 end
 audit()
 assert(S.GetStats().QueuedBytes==0 and S.GetStats().ActivePeers==0)
end
assert(received==1000000)
print("simulated server queue deliveries",received)
drop = false
local spec = {Id=30,Request=T.U32,Response=T.U32,Timeout=0.5}
local rpc,caller = S.RPC("test",spec),C.RPC("test",spec)
rpc:Bind(function(_,v) return v+1 end,function() return true end)
local opts = {Id=40,Schema={T.U32,T.Bool,T.String}}
local source,mirror = S.State("State",opts),C.State("State",opts)
local results, cancelled, errors = 0,0,0
local function done(status,v)
 if status=="ok" then results+=1; assert(v==results+cancelled+1)
 elseif status=="cancelled" then cancelled+=1
 else errors+=1 end
end
local suffix = string.rep("X",24)
for block=1,25000 do
 for i=1,20 do
  local handle = assert(caller:RequestServer(done,(block-1)*20+i))
  if i==1 then assert(handle:Cancel() and not handle:Cancel()) end
  local v = (block-1)*20+i
  assert(source:Set(main,v,i%3==0,suffix)==v)
 end
 tick()
 tick()
 tick()
 local row,revision = mirror:Get()
 assert(revision==block*20 and row[1]==revision and row[2]==false and row[3]==suffix)
 assert(C.GetStats().PendingRPC==0 and S.GetStats().StateAcks==block)
 table.clear(wires)
end
assert(results==475000 and cancelled==25000 and errors==0)
print("RPC requests and state writes",results+cancelled,500000)
local mix = {Id=50,Schema={T.U32,T.Optional(T.Bool)}}
local src,dst = S.Event("Mixed",mix),C.Event("Mixed",mix)
local last = 0
for frame=1,10000 do
 local connection = dst:Connect(function(id,v)
  assert(id==last+1 and v==(if id%3==0 then nil else id%2==0))
  last=id
 end)
 for i=1,100 do
  local id = (frame-1)*100+i
  assert(src:FireClient(main,id,if id%3==0 then nil else id%2==0))
 end
 tick()
 connection:Disconnect()
 assert(last==frame*100 and S.GetStats().QueuedMessages==0 and C.GetStats().DispatchEstimatedBytes==0)
 table.clear(wires)
end
assert(last==1000000 and C.GetStats().DispatchDrops==0 and C.GetStats().CallbackErrors==0)
print("mixed listener lifecycle deliveries",last)
S.Destroy()
C.Destroy()
