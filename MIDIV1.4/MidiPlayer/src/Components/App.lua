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
    local Scale = math.clamp(math.min(1, AvailableWidth / FrameSize.X, AvailableHeight / FrameSize.Y), 0.45, 1)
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

local function CreateLabel(Parent, Text, Position, Size, TextSize, Color, Font)
    local Label = Instance.new("TextLabel")
    Label.BackgroundTransparency = 1
    Label.Font = Font or Enum.Font.Gotham
    Label.Position = Position
    Label.Size = Size
    Label.Text = Text
    Label.TextColor3 = Color or Color3.fromRGB(225, 225, 225)
    Label.TextSize = TextSize or 11
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.TextYAlignment = Enum.TextYAlignment.Center
    Label.TextTruncate = Enum.TextTruncate.AtEnd
    Label.Parent = Parent
    return Label
end

local function CreateButton(Parent, Text, Position, Size, Callback)
    local Button = Instance.new("TextButton")
    Button.Active = true
    Button.AutoButtonColor = true
    Button.BackgroundColor3 = Color3.fromRGB(43, 43, 43)
    Button.BorderSizePixel = 0
    Button.Font = Enum.Font.GothamSemibold
    Button.Position = Position
    Button.Selectable = true
    Button.Size = Size
    Button.Text = Text
    Button.TextColor3 = Color3.fromRGB(225, 225, 225)
    Button.TextSize = 11
    Button.ZIndex = 12
    Button.Parent = Parent
    CreateCorner(Button, 5)
    Button.Activated:Connect(Callback)
    return Button
end

local function CreateSidePanel(Frame)
    local Existing = Gui:FindFirstChild("MIDIV14SidePanel")
    if Existing then
        Existing:Destroy()
    end

    local Panel = Instance.new("Frame")
    Panel.Name = "MIDIV14SidePanel"
    Panel.Active = true
    Panel.BackgroundColor3 = Color3.fromRGB(27, 27, 27)
    Panel.BorderSizePixel = 0
    Panel.ClipsDescendants = true
    Panel.Size = UDim2.new(0, 160, 0, 260)
    Panel.ZIndex = 10
    Panel.Parent = Gui
    CreateCorner(Panel, 7)

    local Stroke = Instance.new("UIStroke")
    Stroke.Color = Color3.fromRGB(72, 72, 72)
    Stroke.Transparency = 0.2
    Stroke.Thickness = 1
    Stroke.Parent = Panel

    local Header = Instance.new("Frame")
    Header.Name = "Header"
    Header.Active = true
    Header.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
    Header.BorderSizePixel = 0
    Header.Size = UDim2.new(1, 0, 0, 34)
    Header.ZIndex = 11
    Header.Parent = Panel

    local SetTab

    local MidiTab = CreateButton(Header, "midi", UDim2.new(0, 5, 0, 5), UDim2.new(0, 70, 0, 24), function()
        SetTab("MIDI")
    end)

    local Divider = Instance.new("Frame")
    Divider.BackgroundColor3 = Color3.fromRGB(95, 95, 95)
    Divider.BorderSizePixel = 0
    Divider.Position = UDim2.new(0, 79, 0, 8)
    Divider.Size = UDim2.new(0, 1, 0, 18)
    Divider.ZIndex = 12
    Divider.Parent = Header

    local OptionsTab = CreateButton(Header, "Options", UDim2.new(0, 85, 0, 5), UDim2.new(0, 70, 0, 24), function()
        SetTab("Options")
    end)

    local MidiPage = Instance.new("Frame")
    MidiPage.Name = "MIDI"
    MidiPage.BackgroundTransparency = 1
    MidiPage.Position = UDim2.new(0, 8, 0, 42)
    MidiPage.Size = UDim2.new(1, -16, 1, -50)
    MidiPage.ZIndex = 11
    MidiPage.Parent = Panel

    local OptionsPage = Instance.new("Frame")
    OptionsPage.Name = "Options"
    OptionsPage.BackgroundTransparency = 1
    OptionsPage.Position = MidiPage.Position
    OptionsPage.Size = MidiPage.Size
    OptionsPage.Visible = false
    OptionsPage.ZIndex = 11
    OptionsPage.Parent = Panel

    local SongHeading = CreateLabel(MidiPage, "CURRENT SONG", UDim2.new(0, 3, 0, 5), UDim2.new(1, -6, 0, 18), 9, Color3.fromRGB(145, 145, 145), Enum.Font.GothamSemibold)
    local SongName = CreateLabel(MidiPage, "No song selected", UDim2.new(0, 3, 0, 26), UDim2.new(1, -6, 0, 34), 12, Color3.fromRGB(240, 240, 240), Enum.Font.GothamBold)
    SongName.TextWrapped = true
    SongName.TextYAlignment = Enum.TextYAlignment.Top

    local PlaybackStatus = CreateLabel(MidiPage, "Stopped", UDim2.new(0, 3, 0, 65), UDim2.new(1, -6, 0, 18), 10, Color3.fromRGB(165, 165, 165))

    local PlayButton = CreateButton(MidiPage, "Play", UDim2.new(0, 2, 0, 94), UDim2.new(0.5, -5, 0, 30), function()
        local CurrentSong = Controller.CurrentSong
        if not CurrentSong then
            return
        end
        if CurrentSong.IsPlaying then
            CurrentSong:Pause()
        else
            CurrentSong:Play()
        end
    end)

    CreateButton(MidiPage, "Stop", UDim2.new(0.5, 3, 0, 94), UDim2.new(0.5, -5, 0, 30), function()
        local CurrentSong = Controller.CurrentSong
        if CurrentSong then
            CurrentSong:Stop()
        end
    end)

    local ModeHeading = CreateLabel(OptionsPage, "Mode Type:", UDim2.new(0, 3, 0, 8), UDim2.new(1, -6, 0, 23), 12, Color3.fromRGB(240, 240, 240), Enum.Font.GothamSemibold)
    local ModeDescription = CreateLabel(OptionsPage, "Choose a playback mode.", UDim2.new(0, 3, 0, 32), UDim2.new(1, -6, 0, 28), 9, Color3.fromRGB(150, 150, 150))
    ModeDescription.TextWrapped = true
    ModeDescription.TextYAlignment = Enum.TextYAlignment.Top

    local BlatantButton
    local LegitButton

    local function UpdateMode()
        local Mode = Controller.ModeType
        BlatantButton.BackgroundColor3 = Mode == "Blatant" and Color3.fromRGB(83, 83, 83) or Color3.fromRGB(43, 43, 43)
        LegitButton.BackgroundColor3 = Mode == "Legit" and Color3.fromRGB(83, 83, 83) or Color3.fromRGB(43, 43, 43)
        BlatantButton.TextColor3 = Mode == "Blatant" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(190, 190, 190)
        LegitButton.TextColor3 = Mode == "Legit" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(190, 190, 190)
    end

    BlatantButton = CreateButton(OptionsPage, "Blatant", UDim2.new(0, 2, 0, 72), UDim2.new(0.5, -5, 0, 31), function()
        Controller:SetModeType("Blatant")
        UpdateMode()
    end)

    LegitButton = CreateButton(OptionsPage, "Legit", UDim2.new(0.5, 3, 0, 72), UDim2.new(0.5, -5, 0, 31), function()
        Controller:SetModeType("Legit")
        UpdateMode()
    end)

    local SelectedMode = CreateLabel(OptionsPage, "Selected: " .. Controller.ModeType, UDim2.new(0, 3, 0, 112), UDim2.new(1, -6, 0, 20), 10, Color3.fromRGB(175, 175, 175))

    SetTab = function(Tab)
        local IsMidi = Tab == "MIDI"
        MidiPage.Visible = IsMidi
        OptionsPage.Visible = not IsMidi
        MidiTab.BackgroundColor3 = IsMidi and Color3.fromRGB(72, 72, 72) or Color3.fromRGB(43, 43, 43)
        OptionsTab.BackgroundColor3 = IsMidi and Color3.fromRGB(43, 43, 43) or Color3.fromRGB(72, 72, 72)
    end

    local function Update()
        local CurrentSong = Controller.CurrentSong
        if CurrentSong then
            SongName.Text = CurrentSong.Name
            PlaybackStatus.Text = CurrentSong.IsPlaying and "Playing" or "Paused"
            PlayButton.Text = CurrentSong.IsPlaying and "Pause" or "Play"
        else
            SongName.Text = "No song selected"
            PlaybackStatus.Text = "Stopped"
            PlayButton.Text = "Play"
        end

        SelectedMode.Text = "Selected: " .. Controller.ModeType
        UpdateMode()
    end

    Controller.FileLoaded:Connect(Update)

    SetTab("MIDI")
    Update()
    FastDraggable(Panel, Header)

    local function PositionPanel()
        local Camera = Workspace.CurrentCamera
        local ViewportSize = Camera and Camera.ViewportSize or Vector2.new(1280, 720)
        local FramePosition = Frame.AbsolutePosition
        local FrameSize = Frame.AbsoluteSize
        local X = FramePosition.X + FrameSize.X + 8

        if X + 160 > ViewportSize.X then
            X = FramePosition.X - 168
        end

        X = math.clamp(X, 8, math.max(8, ViewportSize.X - 168))
        local Y = math.clamp(FramePosition.Y, 8, math.max(8, ViewportSize.Y - 268))
        Panel.Position = UDim2.fromOffset(X, Y)
    end

    task.defer(function()
        task.wait()
        PositionPanel()
        local Camera = Workspace.CurrentCamera
        if Camera then
            Camera:GetPropertyChangedSignal("ViewportSize"):Connect(PositionPanel)
        end
    end)

    return Panel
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
    Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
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

    task.defer(function()
        ApplyMobileScale(Frame)
        local Camera = Workspace.CurrentCamera
        if Camera then
            Camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                ApplyMobileScale(Frame)
            end)
        end
    end)

    Preview:Init(Frame)
    Controller:Init(Frame)
    Sidebar:Init(Frame)
    CreateSidePanel(Frame)
end

return App
