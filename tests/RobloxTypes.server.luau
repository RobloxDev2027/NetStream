--!strict
-- Run in an empty Studio place with the candidate ModuleScript in ReplicatedStorage.
assert(game:GetService("RunService"):IsStudio())
local net = require(game:GetService("ReplicatedStorage"):WaitForChild("NetStream") :: ModuleScript)
local T = net.Types
local mix = net.CreateCodec({T.Bool,T.Vector2,T.Color3,T.Color3U8,T.UDim,T.UDim2,T.Rect,T.NumberRange,T.CFrame,T.PackedCFrame})
local color = Color3.fromRGB(200,41,19)
local uv = Vector2.new(1,-20)
local dim = UDim.new(0.25,-13)
local ui = UDim2.new(1,16,0.5,-7)
local rect = Rect.new(-1,-3,5,2)
local range = NumberRange.new(-5,25)
local rng = Random.new(620)
local worst = 0
for i=1,10000 do
 local frame = CFrame.new(i,-i,4)*CFrame.Angles(rng:NextNumber(-3,3),rng:NextNumber(-3,3),rng:NextNumber(-3,3))
 local ok,t = mix.TryDecode(mix.Encode(false,uv,color,color,dim,ui,rect,range,frame,frame))
 assert(ok and t[1]==false and t[2]==uv and t[3]==color and t[4]==color)
 assert(t[5]==dim and t[6]==ui and t[7]==rect and t[8]==range)
 assert(t[9].Position==frame.Position and t[10].Position==frame.Position)
 local original = {frame:GetComponents()}
 for j=9,10 do
  local values = {t[j]:GetComponents()}
  local diff = 0
  for k=4,12 do diff+=(original[k]-values[k])^2 end
  local angle = math.deg(2*math.asin(math.sqrt(diff/8)))
  assert(angle<(if j==9 then 0.001 else 0.01))
  worst=math.max(worst,angle)
 end
 if i%500==0 then task.wait() end
end
print("NetStream Studio datatypes passed, max rotation error in degrees",worst)
