local B = require("../src/NetStream/Binary")
local T = B.Types
local U,I = B.Compile(T.VarUInt),B.Compile(T.VarInt)
local mixed = B.Compile({T.Optional(T.VarUInt),T.Bool,T.VarInt,T.UInt(3),T.String})
local function encode(s,v) return B.Encode(s,4,{B.Prepare(s,v)},1,1) end
local function check(s,n,expected)
 local b = encode(s,n)
 assert(buffer.tostring(b):sub(9)==expected)
 assert(B.Decode(s,4,b)[1][1]==n)
end
check(U,0,"\0")
check(U,127,"\127")
check(U,128,"\128\1")
check(U,300,"\172\2")
check(I,-1,"\1")
check(I,1,"\2")
check(I,-64,"\127")
check(I,64,"\128\1")
check(I,2147483647,"\254\255\255\255\15")
check(I,-2147483648,"\255\255\255\255\15")
check(U,4294967295,"\255\255\255\255\15")
for _,n in {-1,4294967296,1.5,0/0,math.huge} do assert(not pcall(encode,U,n)) end
for _,n in {-2147483649,2147483648,1.5,math.huge} do assert(not pcall(encode,I,n)) end
for _,s in {U,I} do
 local header = buffer.tostring(encode(s,0)):sub(1,8)
 for _,raw in {"","\128","\128\0","\255\255\0","\128\128\128\128\16","\255\255\255\255\255\0","\0\0"} do
  assert(not pcall(B.Decode,s,4,buffer.fromstring(header..raw)))
 end
end
math.randomseed(6202)
for j=1,10000 do
 local x = math.floor(math.random()*4294967296)
 local y = math.floor(math.random()*4294967296)-2147483648
 local rows = {B.Prepare(mixed,x,true,y,j%8,"abc"),B.Prepare(mixed,nil,false,-1,1,"")}
 local out = B.Decode(mixed,5,B.Encode(mixed,5,rows,1,2))
 assert(out[1][1]==x and out[1][2] and out[1][3]==y and out[1][4]==j%8 and out[1][5]=="abc")
 assert(out[2][1]==nil and not out[2][2] and out[2][3]==-1)
end
print("variable integers passed")
