local S=loadModule(true)
S.Start()
for i=2,32 do add() end
drop=true
local route=S.Event("Snapshot",{Id=1,Schema={S.Types.U16,S.Types.String,S.Types.Bool}})
local str=string.rep("hello",25)
local function bench()
 local times={}
 local start=os.clock()
 local heap=gcinfo()
 local st=S.GetStats()
 for frame=1,1000 do
  local before=os.clock()
  assert(route:FireAll(frame,str,true)==32)
  beats[1].emit()
  assert(#wires==32)
  table.clear(wires)
  times[frame]=(os.clock()-before)*1e6
 end
 local elapsed=os.clock()-start
 local change=gcinfo()-heap
 local after=S.GetStats()
 table.sort(times)
 print(string.format("%s\t%.1f\t%.1f\t%.1f\t%.0f\t%.0f\t%.1f\t%.1f",S.GetVersion(),times[500],times[950],times[990],32000/elapsed,(after.SentBatches-st.SentBatches)/elapsed,(after.SentBytes-st.SentBytes)/32000,change))
end
for i=1,6 do bench() end
