local B = require("../src/NetStream/Binary")
local A = require("./v6/Binary")
local T = B.Types
math.randomseed(6101)
local cases = 1000000
for width=2,24 do
 for frac=0,24 do
  local q = T.QuantizedVector3(width,frac)
  local schema = B.Compile({T.Bool,T.Optional(q),T.UInt(3)})
  local step,span = 2^-frac,2^(width-frac-1)
  local v = vector.create(-span,span-step,step*0.5)
  local frame = B.Encode(schema,1,{B.Prepare(schema,false,v,2),B.Prepare(schema,true,nil,1)},1,2)
  local rows = B.Decode(schema,1,frame)
  assert(rows[1][2]==vector.create(-span,span-step,step) and rows[2][2]==nil and rows[2][3]==1)
  assert(not pcall(B.Prepare,schema,true,vector.create(span,0,0),0))
  assert(not pcall(B.Prepare,schema,true,vector.create(0/0,0,0),0))
  assert(not pcall(B.Decode,schema,1,buffer.fromstring(buffer.tostring(frame):sub(1,-2))))
 end
end
assert(not pcall(T.QuantizedVector3,25,1))
assert(not pcall(T.QuantizedVector3,8,-1))
local q = T.QuantizedVector3(16,5)
local one = B.Compile(q)
assert(B.Compile(q)==one)
B.ClearCache()
assert(B.Compile(q)~=one)
assert(B.Compile(q).hash~=B.Compile(T.QuantizedVector3(16,6)).hash)
local grid = B.Compile({T.UInt(4),q,T.Bool})
for i=1,cases do
 local v = vector.create(math.random()*2000-1000,math.random()*2000-1000,math.random()*2000-1000)
 local msg = B.Encode(grid,9,{B.Prepare(grid,i%16,v,i%2==1)},1,1)
 local row = B.Decode(grid,9,msg)[1]
 local err = vector.abs(row[2]-v)
 assert(row[1]==i%16 and row[3]==(i%2==1) and math.max(err.X,err.Y,err.Z)<=1/64)
end
print("quantized vector round trips",cases)
local samples = {}
for width=1,32 do samples[width] = B.Compile(T.UInt(width)) end
for i=1,cases do
 local width = math.random(1,32)
 local schema = samples[width]
 local packet = B.EncodeScalar(schema,23,math.floor(math.random()*2^width))
 local mode = i%6
 if mode==0 then buffer.writeu8(packet,0,0)
 elseif mode==1 then buffer.writeu16(packet,1,math.random(24,65535))
 elseif mode==2 then buffer.writeu8(packet,7,0)
 elseif mode==3 then packet=buffer.fromstring(buffer.tostring(packet):sub(1,-2))
 elseif mode==4 then packet=buffer.fromstring(buffer.tostring(packet).."\0")
 else buffer.writeu32(packet,3,bit32.bxor(schema.hash,2^math.random(0,31))) end
 assert(not pcall(B.Decode,schema,23,packet))
end
print("invalid packet rejections",cases)
for k=1,10000 do
 local width,iw = math.random(1,32),math.random(1,32)
 local lo = math.random(-5000,5000)
 local hi = lo+math.random(0,10000)
 local spec = {T.UInt(width),T.Int(iw),T.Range(lo,hi),T.Bool,if k%2==0 then T.Optional(T.Bool) else T.F32}
 local s,ref = B.Compile(spec),A.Compile(spec)
 for n=1,100 do
  local a = if n==1 then 0 elseif n==2 then 2^width-1 else math.floor(math.random()*2^width)
  local b = if n==1 then -2^(iw-1) elseif n==2 then 2^(iw-1)-1 else math.floor(math.random()*2^iw)-2^(iw-1)
  local c = math.random(lo,hi)
  local e = if k%2==1 then n/8 elseif n%3==0 then nil else n%2==0
  local payload = B.Encode(s,7,{B.Prepare(s,a,b,c,n%2==0,e)},1,1)
  local expected = A.Encode(ref,7,{A.Prepare(ref,a,b,c,n%2==0,e)},1,1)
  assert(buffer.tostring(payload)==buffer.tostring(expected))
  local r = B.Decode(s,7,payload)[1]
  assert(r[1]==a and r[2]==b and r[3]==c and r[4]==(n%2==0) and r[5]==e)
 end
end
print("randomized boundary tuples",cases)
