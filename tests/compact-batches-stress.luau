local B,A=require("../src/NetStream/Binary"),require("./v62/Binary")
local cases,checks,seed=0,0,64091
local modes={}
local function random() seed=(1664525*seed+1013904223)%4294967296;return seed end
local function check(value) assert(value,"case "..cases.." check "..checks);checks+=1 end
local function equal(x,y)
 if #x~=#y then return false end
 for i,v in x do if y[i]~=v then return false end end
 return true
end
for width=1,32 do
 local f=B.Compile(B.Types.UInt(width))
 local old=A.Compile(A.Types.UInt(width))
 local range=2^width
 for j=1,3125 do
  cases+=1
  local n=1+random()%255
  local pattern=j%6
  local base=random()%range
  local step=if base+n<range then 1 elseif base-n>=0 then -1 else 0
  local values={}
  for i=1,n do
   values[i]=if pattern==0 then random()%range elseif pattern==1 then base elseif pattern==2 then (i-1)//16%2*(range-1)
       elseif pattern==3 then base+(i-1)*step elseif pattern==4 then math.min(range-1,base+random()%8) else if i%2==0 then 0 else range-1
  end
  local standard=B.EncodeCheckedValues(f,width,values,n)
  local original=A.EncodeCheckedValues(old,width,values,n)
  local compact=B.EncodeCheckedValues(f,width,values,n,true)
  check(buffer.tostring(standard)==buffer.tostring(original))
  check(buffer.len(compact)<=buffer.len(standard))
  check(equal(B.DecodeValues(f,width,compact,true),values))
  check(equal(B.DecodeValues(f,width,standard,true),values))
  if buffer.readu8(compact,0)==0xA9 then
   local mode=buffer.readu8(compact,8)
   modes[mode]=(modes[mode] or 0)+1
   check(not pcall(B.DecodeValues,f,width,compact))
   check(not pcall(B.DecodeValues,f,width,buffer.fromstring(buffer.readstring(compact,0,buffer.len(compact)-1)),true))
  else
   check(buffer.tostring(compact)==buffer.tostring(standard))
   check(not pcall(B.DecodeValues,f,width,buffer.fromstring(buffer.readstring(standard,0,buffer.len(standard)-1)),true))
  end
 end
end
print("COMPACT_BATCH_STRESS",cases,checks,"initial-seed",64091)
for mode=1,3 do print("MODE",mode,modes[mode]);assert((modes[mode] or 0)>0) end
