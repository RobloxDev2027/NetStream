-- An entire reliable bundle must pass rate, backlog and byte admission together.
local failures = 0
for _,case in {
 {"backlog",{MaxPeerBacklog=1}},
 {"bytes",{MaxDispatchBytes=250}},
 {"rate",{MaxMessagesPerSecond=1}},
} do
 local S,C = loadModule(true),loadModule(false)
 S.Start()
 C.Configure(case[2]).Start()
 local calls = 0
 for i=1,2 do
  local opts = {Id=i,Schema=S.Types.U16}
  C.Event("value"..i,opts):Connect(function() calls+=1 end)
  assert(S.Event("value"..i,opts):FireClient(main,i))
 end
 tick()
 assert(S.GetStats().BundlesSent==1)
 local st = C.GetStats()
 print("bundle "..case[1],calls,st.ReceivedMessages,st.DispatchDrops,st.RateLimitedPackets)
 if calls~=0 or st.ReceivedMessages~=0 or st.ReceivedBatches~=0 then failures+=1 end
 S.Destroy()
 C.Destroy()
 table.clear(objects)
 table.clear(wires)
end
assert(failures==0, "partial bundle acceptance in "..failures.." modes")
