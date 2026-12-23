-- A deterministic transport adapter. run.py inserts the unmodified module body.
local binary = require("../src/NetStream/Binary")
local clock, fail, drop, deferred, wires, people = 0,false,false,{},{},{}
local function signal()
 local handlers={}
 return {
  Connect=function(_,fn)
   handlers[fn]=true
   return {Disconnect=function() handlers[fn]=nil end}
  end,
  emit=function(...) for f in handlers do f(...) end end
 }
end
local players = {PlayerRemoving=signal(),GetPlayers=function() return people end}
local function add()
 local p={Parent=players,IsA=function(_,k) return k=="Player" end}
 table.insert(people,p)
 return p
end
local main=add()
local objects={}
local function new(class)
 local o={OnClientEvent=signal(),OnServerEvent=signal(),IsA=function(_,k) return k==class end,Destroy=function() end}
 function o:WaitForChild(name) return objects[name] end
 function o:FireClient(peer,d)
  if fail then error("simulated send failure") end
  table.insert(wires,{self,peer,d})
  if peer==main and not drop then self.OnClientEvent.emit(d) end
 end
 function o:FireServer(d)
  if fail then error("simulated send failure") end
  table.insert(wires,{self,nil,d})
  if not drop then self.OnServerEvent.emit(main,d) end
 end
 return setmetatable(o,{__newindex=function(t,k,v)
  if k=="Name" then objects[v]=t end
  rawset(t,k,v)
 end})
end
local rs=new("ReplicatedStorage")
function rs:FindFirstChild(name) return objects[name] end
local beats={signal(),signal()}
local function loadModule(server)
 local services={Players=players,ReplicatedStorage=rs,RunService={IsServer=function() return server end,Heartbeat=beats[if server then 1 else 2]}}
 local game={GetService=function(_,name) return services[name] end}
 local task={defer=function(f,...) table.insert(deferred,{f,table.pack(...)}) end,cancel=coroutine.close}
 local Instance={new=new}
 local os={clock=function() return clock end}
 local script={WaitForChild=function() return binary end}
 local require=function(v) return v end
 local warn=error
 local native=typeof
 local function typeof(x) return if type(x)=="table" and x.Parent==players then "Instance" else native(x) end
-- MODULE HERE
end
local function settle()
 while #deferred>0 do
  local jobs=deferred
  deferred={}
  for _,j in jobs do j[1](table.unpack(j[2],1,j[2].n)) end
 end
end
local function tick(dt)
 clock+=dt or 0.02
 beats[1].emit()
 beats[2].emit()
 settle()
end
