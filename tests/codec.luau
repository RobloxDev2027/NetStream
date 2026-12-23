local B = require("../src/NetStream/Binary")
local A = require("./v5/Binary")
local T = B.Types
math.randomseed(561)
local checks = 0
local function check(ok)
 assert(ok, "check "..(checks+1))
 checks += 1
end
local function bad(s,d)
 check(not pcall(B.Decode,s,17,d))
end
for w=1,32 do
 local f = T.UInt(w)
 local s,old = B.Compile(f),A.Compile(f)
 local hi = 2^w-1
 for i=1,4096 do
  local v = if i==1 then 0 elseif i==2 then hi else math.floor(math.random()*(hi+1))
  local d = B.EncodeScalar(s,17,v)
  check(buffer.tostring(d)==buffer.tostring(A.EncodeScalar(old,17,v)))
  check(B.Decode(s,17,d)[1][1]==v)
  local pos = math.random(0,55)
  buffer.writebits(d,pos,1,1-buffer.readbits(d,pos,1))
  bad(s,d)
  bad(s,buffer.create(math.random(0,7)))
 end
 for n=1,255 do
  local values = table.create(n)
  for i=1,n do values[i]=math.floor(math.random()*(hi+1)) end
  local d = B.EncodeCheckedValues(s,17,values,n)
  check(buffer.tostring(d)==buffer.tostring(A.EncodeValues(old,17,values,1,n)))
  local rows = B.Decode(s,17,d,n%2==0)
  for i,v in values do check(rows[i][1]==v and rows[i].n==1) end
  if n*w%8~=0 then
   buffer.writebits(d,64+n*w,1,1)
   bad(s,d)
  end
 end
 for _,v in {-1,hi+1,1.5,math.huge,0/0} do check(not pcall(B.EncodeScalar,s,17,v)) end
end
for _,spec in {{T.I32,T.Range(-3,3),T.Bool,T.Int(4),T.F64},{T.Optional(T.Bool),T.String,T.Buffer,T.Vector3,T.Optional(T.F32)},{T.Vector3},{T.F32},{}} do
 local s,old = B.Compile(spec),A.Compile(spec)
 for i=1,1000 do
  local args
  if s.count==0 then args=table.pack()
  elseif spec[1]==T.I32 then args=table.pack(-2147483648+i,i%7-3,i%2==0,-8,i/2)
  elseif s.count==5 then args=table.pack(if i%2==0 then false else nil,"abc\0"..i,buffer.fromstring("payload"),vector.create(i,0,-i),if i%3==0 then nil else 0.5)
  elseif spec[1]==T.Vector3 then args=table.pack(vector.create(i,i+1,-i))
  else args=table.pack(i) end
  local row = B.Prepare(s,table.unpack(args,1,args.n))
  local d = B.Encode(s,17,{row},1,1)
  check(buffer.tostring(d)==buffer.tostring(A.Encode(old,17,{row},1,1)))
  local out = B.Decode(s,17,d)[1]
  check(out.n==args.n)
  for j=1,args.n do
   if typeof(args[j])=="buffer" then check(buffer.tostring(out[j])=="payload") else check(out[j]==args[j]) end
  end
  bad(s,buffer.fromstring(buffer.tostring(d):sub(1,-2)))
  if spec[1]==T.Vector3 or spec[1]==T.F32 then buffer.writef32(d,8,math.huge); bad(s,d) end
 end
end
print("codec checks",checks)
