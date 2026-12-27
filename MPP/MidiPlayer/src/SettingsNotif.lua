-- This will be soonn

local YesNO = Instance.new("ScreenGui")
local Part = Instance.new("Frame")
local Split = Instance.new("Frame")
local Cole = Instance.new("TextLabel")
local Yes = Instance.new("TextButton")
local No = Instance.new("TextButton")

YesNO.Name = "YesNO"
YesNO.Parent = game.Players.LocalPlayer:WaitForChild("PlayerGui")
YesNO.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

Part.Name = "Part"
Part.Parent = YesNO
Part.BackgroundColor3 = Color3.new(0.0941176, 0.0941176, 0.0941176)
Part.BorderColor3 = Color3.new(0, 0, 0)
Part.BorderSizePixel = 0
Part.ClipsDescendants = true
Part.Position = UDim2.new(0.31609565, 0, 0.416030526, 0)
Part.Size = UDim2.new(0, 379, 0, 87)

Split.Name = "Split"
Split.Parent = Part
Split.AnchorPoint = Vector2.new(0.5, 0.5)
Split.BackgroundColor3 = Color3.new(0.133333, 0.133333, 0.133333)
Split.BorderColor3 = Color3.new(0, 0, 0)
Split.BorderSizePixel = 0
Split.Position = UDim2.new(0, 223, 0, 189)
Split.Rotation = -12.928353309631348
Split.Size = UDim2.new(0, 408, 0, 300)
Split.ZIndex = 2

Cole.Name = "Cole"
Cole.Parent = Part
Cole.BackgroundColor3 = Color3.new(1, 1, 1)
Cole.BackgroundTransparency = 1
Cole.BorderColor3 = Color3.new(0, 0, 0)
Cole.BorderSizePixel = 0
Cole.Position = UDim2.new(0.034300793, 0, 0.068965517, 0)
Cole.Size = UDim2.new(0, 312, 0, 27)
Cole.ZIndex = 3
Cole.Font = Enum.Font.GothamMedium
Cole.LineHeight = 1.100000023841858
Cole.Text = "Are you sure you want to delete this midi?"
Cole.TextColor3 = Color3.new(0.941176, 0.941176, 0.941176)
Cole.TextSize = 17
Cole.TextStrokeTransparency = 0.8500000238418579
Cole.TextWrapped = true

Yes.Name = "Yes"
Yes.Parent = Part
Yes.BackgroundColor3 = Color3.new(0.909804, 0.223529, 0.223529)
Yes.BorderColor3 = Color3.new(0, 0, 0)
Yes.BorderSizePixel = 0
Yes.Position = UDim2.new(0.034300793, 0, 0.494252861, 0)
Yes.Size = UDim2.new(0, 158, 0, 29)
Yes.ZIndex = 3
Yes.Font = Enum.Font.GothamBold
Yes.Text = "Yes"
Yes.TextColor3 = Color3.new(1, 1, 1)
Yes.TextSize = 22

No.Name = "No"
No.Parent = Part
No.BackgroundColor3 = Color3.new(0.188235, 0.188235, 0.188235)
No.BorderColor3 = Color3.new(0, 0, 0)
No.BorderSizePixel = 0
No.Position = UDim2.new(0.530342996, 0, 0.494252861, 0)
No.Size = UDim2.new(0, 158, 0, 29)
No.ZIndex = 3
No.Font = Enum.Font.GothamBold
No.Text = "No"
No.TextColor3 = Color3.new(1, 1, 1)
No.TextSize = 22
