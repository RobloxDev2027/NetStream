local A,B = require("./v62/Binary"),require("../src/NetStream/Binary")
local old,new = A.Compile(A.Types.U16),B.Compile(B.Types.U16)
local function timer(fn,n)
 local start=os.clock();local result
 for _=1,n do result=fn() end
 assert(result);return (os.clock()-start)*1e9/n
end
local function median(t) table.sort(t);return (t[10]+t[11])/2 end
local function compare(name,a,b)
 timer(a,200);timer(b,200);local x,y={},{}
 for i=1,20 do
  if i%2==0 then x[i]=timer(a,2500);y[i]=timer(b,2500)
  else y[i]=timer(b,2500);x[i]=timer(a,2500) end
 end
 print(name,median(x),median(y))
end
for _,kind in {"runs","ramp","narrow","constant","random"} do
 local v,seed={},91
 for i=1,128 do
  seed=(seed*1664525+1013904223)%4294967296
  v[i]=if kind=="runs" then (i-1)//32*10000 elseif kind=="ramp" then 1000+i elseif kind=="narrow" then 50000+seed%8 elseif kind=="constant" then 60000 else seed%65536
 end
 local a,b=A.EncodeCheckedValues(old,1,v,128),B.EncodeCheckedValues(new,1,v,128,true)
 print("bytes",kind,buffer.len(a),buffer.len(b))
 compare(kind.."-encode",function()return A.EncodeCheckedValues(old,1,v,128)end,function()return B.EncodeCheckedValues(new,1,v,128,true)end)
 compare(kind.."-decode",function()return A.DecodeValues(old,1,a)end,function()return B.DecodeValues(new,1,b,true)end)
end
