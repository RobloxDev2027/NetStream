local A = require("./v62/Binary")
local B = require("../src/NetStream/Binary")
local function cases(M)
 local t = M.Types
 local s = M.Compile(t.U16)
 local d = M.EncodeScalar(s,1,123)
 local a = table.create(128,123)
 local b = M.EncodeValues(s,1,a,1,128)
 local v = M.Compile(t.Vector3)
 local vs = table.create(32,vector.create(1,2,3))
 local vb = M.EncodeValues(v,1,vs,1,32)
 local m = M.Compile({t.U16,t.Bool,t.Int(15),t.F32})
 local r = {M.Prepare(m,100,true,-42,1.5)}
 local md = M.Encode(m,2,r,1,1)
 return {
 {"U16 encode",200000,function() return M.EncodeScalar(s,1,123) end},
 {"U16 decode",200000,function() return M.Decode(s,1,d) end},
 {"128 U16 decode",5000,function() return M.Decode(s,1,b) end},
 {"32 Vector3 decode",10000,function() return M.Decode(v,1,vb) end},
 {"fixed encode",100000,function() return M.Encode(m,2,r,1,1) end},
 {"fixed decode",100000,function() return M.Decode(m,2,md) end},
 }
end
local function run(c)
 local f,n = c[3],c[2]
 local sink
 local start = os.clock()
 for i=1,n do sink = f() end
 assert(sink)
 return (os.clock()-start)*1e9/n
end
local previous,current = cases(A),cases(B)
for i,c in current do
 local old,new = {},{}
 for k=1,10 do
  if k%2==0 then old[k]=run(previous[i]) end
  new[k]=run(c)
  if k%2==1 then old[k]=run(previous[i]) end
 end
 table.remove(old,1)
 table.remove(new,1)
 table.sort(old)
 table.sort(new)
 print(string.format("%s\t%.1f\t%.1f\t%+.1f%%",c[1],old[5],new[5],100*(new[5]/old[5]-1)))
end
