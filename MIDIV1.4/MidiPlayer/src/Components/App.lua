local App = {}

local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
assert(MidiPlayer, "MidiPlayer folder not found. Keep the MIDIV1.4 folder structure intact.")

local FastDraggable = require(MidiPlayer:WaitForChild("FastDraggable"))
local Components = MidiPlayer:WaitForChild("Components")
local Controller = require(Components:WaitForChild("Controller"))
local Sidebar = require(Components:WaitForChild("Sidebar"))
local Preview = require(Components:WaitForChild("Preview"))
local Gui = MidiPlayer:WaitForChild("Assets"):WaitForChild("ScreenGui")

assert(Gui:IsA("ScreenGui"), "Expected a ScreenGui in MidiPlayer/Assets.")

local function GetEnvironment()
    if type(getgenv) == "function" then
        local Success, Environment = pcall(getgenv)
        if Success and type(Environment) == "table" then
            return Environment
        end
    end
    return _G
end

local function GetGuiParent()
    local Environment = GetEnvironment()
    local HiddenGui = Environment.gethui or Environment.get_hidden_gui or Environment.gethiddenui
    if type(HiddenGui) == "function" then
        local Success, Parent = pcall(HiddenGui)
        if Success and Parent then
            return Parent
        end
    end
    return CoreGui
end

local function ProtectGui(Target)
    local Environment = GetEnvironment()
    local Synapse = Environment.syn
    if type(Synapse) == "table" and type(Synapse.protect_gui) == "function" then
        pcall(Synapse.protect_gui, Target)
    end
    for _, Name in ipairs({ "protectgui", "protect_gui" }) do
        local Protect = Environment[Name]
        if type(Protect) == "function" then
            pcall(Protect, Target)
        end
    end
end

local function ApplyMobileScale(Frame)
    local Camera = Workspace.CurrentCamera
    if not Camera then
        return
    end
    local FrameSize = Frame.AbsoluteSize
    local ViewportSize = Camera.ViewportSize
    if FrameSize.X <= 0 or FrameSize.Y <= 0 then
        return
    end
    local AvailableWidth = math.max(220, ViewportSize.X - 24)
    local AvailableHeight = math.max(220, ViewportSize.Y - 24)
    local Scale = math.clamp(math.min(1, AvailableWidth / FrameSize.X, AvailableHeight / FrameSize.Y), 0.32, 1)
    local ScaleObject = Frame:FindFirstChildOfClass("UIScale")
    if not ScaleObject then
        ScaleObject = Instance.new("UIScale")
        ScaleObject.Name = "MIDIV14Scale"
        ScaleObject.Parent = Frame
    end
    ScaleObject.Scale = Scale
end

local function CreateCorner(Target, Radius)
    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, Radius)
    Corner.Parent = Target
end

local function CreateOptionButton(Parent, Text, Position, Size, Callback)
    local Button = Instance.new("TextButton")
    Button.Active = true
    Button.AutoButtonColor = true
    Button.Selectable = true
    Button.ZIndex = 8
    Button.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
    Button.BorderSizePixel = 0
    Button.Font = Enum.Font.GothamSemibold
    Button.Position = Position
    Button.Size = Size
    Button.Text = Text
    Button.TextColor3 = Color3.fromRGB(235, 235, 235)
    Button.TextSize = 11
    Button.Parent = Parent
    CreateCorner(Button, 5)
    Button.Activated:Connect(Callback)
    return Button
end

local function CreateOptionsPanel(Frame)
    local Existing = Frame:FindFirstChild("MIDIV14Options")
    if Existing then
        Existing:Destroy()
    end

    local Panel = Instance.new("Frame")
    Panel.Name = "MIDIV14Options"
    Panel.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    Panel.BackgroundTransparency = 0.08
    Panel.BorderSizePixel = 0
    Panel.ClipsDescendants = true
    Panel.Position = UDim2.new(0.73, 0, 0, 40)
    Panel.Size = UDim2.new(0.26, -8, 1, -48)
    Panel.ZIndex = 5
    Panel.Parent = Frame
    CreateCorner(Panel, 7)

    local Stroke = Instance.new("UIStroke")
    Stroke.Color = Color3.fromRGB(76, 76, 76)
    Stroke.Transparency = 0.35
    Stroke.Thickness = 1
    Stroke.Parent = Panel

    local Heading = Instance.new("TextLabel")
    Heading.BackgroundTransparency = 1
    Heading.Font = Enum.Font.GothamBold
    Heading.Position = UDim2.new(0, 10, 0, 8)
    Heading.Size = UDim2.new(1, -20, 0, 20)
    Heading.Text = "PLAYER OPTIONS"
    Heading.TextColor3 = Color3.fromRGB(240, 240, 240)
    Heading.TextSize = 13
    Heading.TextXAlignment = Enum.TextXAlignment.Left
    Heading.ZIndex = 6
    Heading.Parent = Panel

    local SongTitle = Instance.new("TextLabel")
    SongTitle.BackgroundTransparency = 1
    SongTitle.Font = Enum.Font.Gotham
    SongTitle.Position = UDim2.new(0, 10, 0, 29)
    SongTitle.Size = UDim2.new(1, -20, 0, 18)
    SongTitle.Text = "No song selected"
    SongTitle.TextColor3 = Color3.fromRGB(155, 155, 155)
    SongTitle.TextSize = 10
    SongTitle.TextTruncate = Enum.TextTruncate.AtEnd
    SongTitle.TextXAlignment = Enum.TextXAlignment.Left
    SongTitle.ZIndex = 6
    SongTitle.Parent = Panel

    local Content = Instance.new("ScrollingFrame")
    Content.Active = true
    Content.BackgroundTransparency = 1
    Content.BorderSizePixel = 0
    Content.CanvasSize = UDim2.new()
    Content.Position = UDim2.new(0, 8, 0, 53)
    Content.Size = UDim2.new(1, -16, 1, -61)
    Content.ScrollBarImageColor3 = Color3.fromRGB(125, 125, 125)
    Content.ScrollBarThickness = 3
    Content.AutomaticCanvasSize = Enum.AutomaticSize.Y
    Content.ZIndex = 6
    Content.Parent = Panel

    local Padding = Instance.new("UIPadding")
    Padding.PaddingBottom = UDim.new(0, 6)
    Padding.PaddingLeft = UDim.new(0, 1)
    Padding.PaddingRight = UDim.new(0, 1)
    Padding.Parent = Content

    local List = Instance.new("UIListLayout")
    List.Padding = UDim.new(0, 5)
    List.SortOrder = Enum.SortOrder.LayoutOrder
    List.Parent = Content

    local RowNumber = 0

    local function CreateRow(LabelText)
        RowNumber += 1

        local Row = Instance.new("Frame")
        Row.BackgroundColor3 = Color3.fromRGB(34, 34, 34)
        Row.BackgroundTransparency = 0.2
        Row.BorderSizePixel = 0
        Row.LayoutOrder = RowNumber
        Row.Size = UDim2.new(1, 0, 0, 34)
        Row.ZIndex = 6
        Row.Parent = Content
        CreateCorner(Row, 5)

        local Label = Instance.new("TextLabel")
        Label.BackgroundTransparency = 1
        Label.Font = Enum.Font.Gotham
        Label.Position = UDim2.new(0, 7, 0, 0)
        Label.Size = UDim2.new(0.47, -7, 1, 0)
        Label.Text = LabelText
        Label.TextColor3 = Color3.fromRGB(215, 215, 215)
        Label.TextSize = 10
        Label.TextTruncate = Enum.TextTruncate.AtEnd
        Label.TextXAlignment = Enum.TextXAlignment.Left
        Label.ZIndex = 7
        Label.Parent = Row

        local ControlsFrame = Instance.new("Frame")
        ControlsFrame.BackgroundTransparency = 1
        ControlsFrame.Position = UDim2.new(0.48, 0, 0, 0)
        ControlsFrame.Size = UDim2.new(0.52, -5, 1, 0)
        ControlsFrame.ZIndex = 7
        ControlsFrame.Parent = Row

        return ControlsFrame
    end

    local PlayRow = CreateRow("Playback")
    local PlayButton = CreateOptionButton(PlayRow, "Play", UDim2.new(0, 0, 0, 4), UDim2.new(0.49, -2, 0, 26), function()
        Controller:TogglePlayback()
    end)
    local StopButton = CreateOptionButton(PlayRow, "Stop", UDim2.new(0.51, 2, 0, 4), UDim2.new(0.49, -2, 0, 26), function()
        Controller:Stop()
    end)

    local function CreateStepper(LabelText, GetValue, AdjustValue, FormatValue)
        local ControlsFrame = CreateRow(LabelText)
        local MinusButton = CreateOptionButton(ControlsFrame, "-", UDim2.new(0, 0, 0, 4), UDim2.new(0.25, -2, 0, 26), function()
            AdjustValue(-1)
        end)

        local ValueLabel = Instance.new("TextLabel")
        ValueLabel.BackgroundTransparency = 1
        ValueLabel.Font = Enum.Font.GothamSemibold
        ValueLabel.Position = UDim2.new(0.27, 0, 0, 0)
        ValueLabel.Size = UDim2.new(0.46, 0, 1, 0)
        ValueLabel.TextColor3 = Color3.fromRGB(245, 245, 245)
        ValueLabel.TextSize = 10
        ValueLabel.ZIndex = 8
        ValueLabel.Parent = ControlsFrame

        local PlusButton = CreateOptionButton(ControlsFrame, "+", UDim2.new(0.75, 2, 0, 4), UDim2.new(0.25, -2, 0, 26), function()
            AdjustValue(1)
        end)

        return function()
            ValueLabel.Text = FormatValue(GetValue())
        end
    end

    local SpeedUpdate = CreateStepper("Playback speed", function()
        return Controller.SpeedValue
    end, function(Direction)
        Controller:SetSpeed(Controller.SpeedValue + Direction * 0.1)
    end, function(Value)
        return string.format("%.1fx", Value)
    end)

    local MissUpdate = CreateStepper("Miss chance", function()
        return Controller.MissValue
    end, function(Direction)
        Controller:SetMissPercent(Controller.MissValue + Direction * 5)
    end, function(Value)
        return tostring(Value) .. "%"
    end)

    local VolumeUpdate = CreateStepper("Volume · MP3", function()
        return Controller.VolumeValue
    end, function(Direction)
        Controller:SetVolume(Controller.VolumeValue + Direction * 0.1)
    end, function(Value)
        return tostring(math.round(Value * 100)) .. "%"
    end)

    local function CreateToggle(LabelText, GetValue, SetValue)
        local ControlsFrame = CreateRow(LabelText)
        local ToggleButton = CreateOptionButton(ControlsFrame, "OFF", UDim2.new(0.18, 0, 0, 4), UDim2.new(0.82, 0, 0, 26), function()
            SetValue(not GetValue())
        end)
        return function()
            local Enabled = GetValue()
            ToggleButton.Text = Enabled and "ON" or "OFF"
            ToggleButton.BackgroundColor3 = Enabled and Color3.fromRGB(65, 65, 65) or Color3.fromRGB(48, 48, 48)
        end
    end

    local LoopUpdate = CreateToggle("Loop song", function()
        return Controller.LoopEnabled
    end, function(Value)
        Controller:SetLoopEnabled(Value)
    end)

    local AutoPlayUpdate = CreateToggle("Auto play", function()
        return Controller.AutoPlayEnabled
    end, function(Value)
        Controller:SetAutoPlayEnabled(Value)
    end)

    local LeftHandUpdate = CreateToggle("Left hand", function()
        return GetEnvironment().LeftHand ~= false
    end, function(Value)
        Controller:SetHandEnabled("Left", Value)
    end)

    local RightHandUpdate = CreateToggle("Right hand", function()
        return GetEnvironment().RightHand ~= false
    end, function(Value)
        Controller:SetHandEnabled("Right", Value)
    end)

    local PreviewUpdate = CreateToggle("Song preview", function()
        return GetEnvironment()._hideSongPreview ~= true
    end, function(Value)
        Controller:SetPreviewEnabled(Value)
    end)

    local RefreshRow = CreateRow("Song library")
    CreateOptionButton(RefreshRow, "Refresh", UDim2.new(0.18, 0, 0, 4), UDim2.new(0.82, 0, 0, 26), function()
        Sidebar:Update()
    end)

    local ResetRow = CreateRow("Settings")
    CreateOptionButton(ResetRow, "Reset", UDim2.new(0.18, 0, 0, 4), UDim2.new(0.82, 0, 0, 26), function()
        Controller:SetSpeed(1)
        Controller:SetMissPercent(0)
        Controller:SetVolume(1)
        Controller:SetLoopEnabled(false)
        Controller:SetAutoPlayEnabled(false)
        Controller:SetHandEnabled("Left", true)
        Controller:SetHandEnabled("Right", true)
        Controller:SetPreviewEnabled(true)
    end)

    local function Update()
        local CurrentSong = Controller.CurrentSong
        SongTitle.Text = CurrentSong and CurrentSong.Name or "No song selected"
        PlayButton.Text = CurrentSong and CurrentSong.IsPlaying and "Pause" or "Play"
        SpeedUpdate()
        MissUpdate()
        VolumeUpdate()
        LoopUpdate()
        AutoPlayUpdate()
        LeftHandUpdate()
        RightHandUpdate()
        PreviewUpdate()
    end

    Controller.FileLoaded:Connect(Update)

    task.spawn(function()
        while Panel.Parent do
            Update()
            task.wait(0.2)
        end
    end)

    return Panel
end

local function ApplySplitLayout(Frame)
    local SidebarFrame = Frame:WaitForChild("Sidebar")
    local PreviewFrame = Frame:WaitForChild("Preview")
    local Main = Frame:WaitForChild("Main")

    SidebarFrame.AnchorPoint = Vector2.new(0, 0)
    SidebarFrame.Position = UDim2.new(0.01, 0, 0, 40)
    SidebarFrame.Size = UDim2.new(0.28, -8, 1, -48)

    PreviewFrame.AnchorPoint = Vector2.new(0, 0)
    PreviewFrame.Position = UDim2.new(0.30, 0, 0, 40)
    PreviewFrame.Size = UDim2.new(0.41, -8, 1, -48)

    Main.Visible = false
end

function App:GetGUI()
    return Gui
end

function App:Init()
    local Frame = Gui:FindFirstChild("Frame")
    assert(Frame, "The MIDI player Frame is missing.")
    local Handle = Frame:FindFirstChild("Handle")
    assert(Handle, "The MIDI player drag Handle is missing.")

    Gui.ResetOnSpawn = false
    Gui.Enabled = true
    Gui.DisplayOrder = 10000
    Frame.Active = true
    Handle.Active = true

    for _, Descendant in ipairs(Handle:GetDescendants()) do
        if Descendant:IsA("GuiObject") then
            Descendant.Active = false
        end
    end

    ProtectGui(Gui)

    local Success = pcall(function()
        Gui.Parent = GetGuiParent()
    end)

    if not Success then
        local Player = Players.LocalPlayer
        local PlayerGui = Player and Player:FindFirstChildOfClass("PlayerGui")
        assert(PlayerGui, "This executor could not access CoreGui or PlayerGui.")
        Gui.Parent = PlayerGui
    end

    FastDraggable(Frame, Handle)
    Preview:Init(Frame)
    Controller:Init(Frame)
    Sidebar:Init(Frame)
    ApplySplitLayout(Frame)
    CreateOptionsPanel(Frame)

    task.defer(function()
        ApplyMobileScale(Frame)
        local Camera = Workspace.CurrentCamera
        if Camera then
            Camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                ApplyMobileScale(Frame)
            end)
        end
    end)
end

return App
