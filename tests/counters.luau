-- Test-only initialization starts each sender two IDs from exhaustion.
local S,C = loadModule(true), loadModule(false)
local cfg = {WideRPC=WIDE,CompactUInt=true}
S.Configure(cfg).Start()
C.Configure(cfg).Start()
local T = S.Types
local spec = {Id=1,Request=T.U16,Response=T.U16}
local rpc,call = S.RPC("Counters",spec),C.RPC("Counters",spec)
rpc:Bind(function(_,v) return v end,function() return true end)
local done = 0
for i=1,2 do
 assert(call:RequestServer(function(status,v) assert(status=="ok" and v==i); done+=1 end,i))
end
tick()
tick()
local handle,why = call:RequestServer(function() error("unexpected callback") end,3)
assert(done==2 and not handle and why=="exhausted" and C.GetStats().PendingRPC==0)
local state = {Id=10,Schema=T.U16}
local source,mirror = S.State("Wrap",state),C.State("Wrap",state)
for i,expected in {4294967294,4294967295,1,2} do
 assert(source:Set(main,i)==expected)
 tick()
 tick()
 local tuple,revision = mirror:Get()
 assert(revision==expected and tuple[1]==i)
end
local opts = {Id=20,Actions=2,Schema=T.U8}
local view,client = S.SecureUI("End",opts),C.SecureUI("End",opts)
local count = 0
view:Bind(function() count+=1 end,function() return true end)
local revision = view:Set(main,1)
tick()
tick()
assert(client:Submit(revision,1) and client:Submit(revision,2) and not client:Submit(revision,1))
tick()
assert(count==2)
S.Destroy()
C.Destroy()
print("instrumented sender boundaries",if WIDE then "wide" else "standard")
