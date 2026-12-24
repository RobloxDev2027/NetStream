-- CLI stand-ins for Roblox constructors. Only the datatype suite uses this scope.
local originalType = typeof
local function typeof(v)
 if type(v)=="table" and v.kindName then return v.kindName end
 return originalType(v)
end
local raw = buffer.create(4)
local function f32(v)
 buffer.writef32(raw,0,v)
 return buffer.readf32(raw,0)
end
local Vector2 = {new=function(x,y) return {kindName="Vector2",X=f32(x),Y=f32(y)} end}
local Color3 = {new=function(r,g,b) return {kindName="Color3",R=f32(r),G=f32(g),B=f32(b)} end}
function Color3.fromRGB(r,g,b) return Color3.new(r/255,g/255,b/255) end
local UDim = {new=function(s,o) return {kindName="UDim",Scale=f32(s),Offset=o} end}
local UDim2 = {new=function(s,x,t,y) return {kindName="UDim2",X=UDim.new(s,x),Y=UDim.new(t,y)} end}
local Rect = {new=function(a,b,c,d) return {kindName="Rect",Min=Vector2.new(a,b),Max=Vector2.new(c,d)} end}
local NumberRange = {new=function(lo,hi) return {kindName="NumberRange",Min=f32(lo),Max=f32(hi)} end}
local CFrame = {}
local function components(self) return table.unpack(self,1,12) end
function CFrame.new(x,y,z,...)
 local a = {...}
 if #a==4 then
  local i,j,k,w = table.unpack(a)
  assert(math.abs(i*i+j*j+k*k+w*w-1)<1e-6)
  a = {1-2*j*j-2*k*k,2*(i*j-w*k),2*(i*k+w*j),
       2*(i*j+w*k),1-2*i*i-2*k*k,2*(j*k-w*i),
       2*(i*k-w*j),2*(j*k+w*i),1-2*i*i-2*j*j}
 end
 assert(#a==9)
 local t = {f32(x),f32(y),f32(z),kindName="CFrame",GetComponents=components}
 for i=1,9 do t[3+i]=f32(a[i]) end
 return t
end
local function loadBinary()
-- BINARY HERE
end
local B = loadBinary()
local T = B.Types
local function encode(s,...)
 return B.Encode(s,1,{B.Prepare(s,...)},1,1)
end
local function read(s,msg) return B.Decode(s,1,msg)[1] end
local t = B.Compile({T.Bool,T.Vector2,T.Color3,T.Color3U8,T.UDim,T.UDim2,T.Rect,T.NumberRange,T.Optional(T.Vector2)})
local color = Color3.new(0.4,0.7,0.1)
local msg = encode(t,false,Vector2.new(13,-17),color,color,UDim.new(-0.5,-2147483648),UDim2.new(1,2147483647,0.25,-3),Rect.new(-2,4,10,5),NumberRange.new(-2,3),nil)
local v = read(t,msg)
assert(v[1]==false and v[2].Y==-17 and v[3].G==color.G and math.abs(v[4].G-color.G)<0.002)
assert(v[5].Offset==-2147483648 and v[6].Y.Offset==-3 and v[6].X.Offset==2147483647)
assert(v[7].Max.X==10 and v[8].Min==-2 and v[9]==nil)
for i=0,buffer.len(msg)-1 do assert(not pcall(read,t,buffer.fromstring(buffer.tostring(msg):sub(1,i)))) end
local full,small = B.Compile(T.CFrame),B.Compile(T.PackedCFrame)
local both = B.Compile({T.Bool,T.PackedCFrame,T.Optional(T.CFrame),T.PackedCFrame,T.UInt(2)})
local maxAngle = 0
local function rotation(x,y,z,w)
 local len = math.sqrt(x*x+y*y+z*z+w*w)
 x,y,z,w=x/len,y/len,z/len,w/len
 local cf = CFrame.new(0.5,-3,2^13,x,y,z,w)
 local a,b = encode(full,cf),encode(small,cf)
 assert(buffer.len(a)==56 and buffer.len(b)==26)
 local exact = read(full,a)[1]
 local lossy = read(small,b)[1]
 for i=1,12 do assert(exact[i]==cf[i]) end
 for i=1,3 do assert(lossy[i]==cf[i]) end
 local diff = 0
 for i=4,12 do diff+=(lossy[i]-cf[i])^2 end
 local angle = math.deg(2*math.asin(math.sqrt(diff/8)))
 assert(angle<0.01)
 maxAngle=math.max(maxAngle,angle)
 return cf
end
local cf = rotation(0,0,0,1)
rotation(1,0,0,0)
rotation(0,1,0,0)
rotation(0,0,1,0)
rotation(-1,1,-1,1)
rotation(1,1,0,0)
local mix = read(both,encode(both,true,cf,nil,cf,3))
assert(mix[1] and mix[2][4]==1 and mix[3]==nil and mix[4][4]==1 and mix[5]==3)
local bad = encode(small,cf)
buffer.writebits(bad,162,15,32767)
assert(not pcall(read,small,bad))
bad = encode(full,cf)
buffer.writef32(bad,20,-1)
assert(not pcall(read,full,bad))
bad = encode(small,cf)
buffer.writef32(bad,8,math.huge)
assert(not pcall(read,small,bad))
math.randomseed(620)
for _=1,50000 do rotation(math.random()-.5,math.random()-.5,math.random()-.5,math.random()-.5) end
print("CFrame stand-ins 50006, max error in degrees",maxAngle)
