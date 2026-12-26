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
    Label.ZIndex = 22
    Label.Parent = Parent
    return Label
end

local function CreateButton(Parent, Text, Position, Size, Callback)
    local Button = Instance.new("TextButton")
    Button.Active = true
    Button.AutoButtonColor = true
    Button.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
    Button.BorderColor3 = Color3.fromRGB(95, 95, 95)
    Button.BorderSizePixel = 1
    Button.Font = Enum.Font.GothamSemibold
    Button.Position = Position
    Button.Selectable = true
    Button.Size = Size
    Button.Text = Text
    Button.TextColor3 = Color3.fromRGB(235, 235, 235)
    Button.TextSize = 10
    Button.ZIndex = 23
    Button.Parent = Parent
    Button.Activated:Connect(Callback)
    return Button
end

local function CreateOptionRow(Parent, Text, LayoutOrder)
    local Row = Instance.new("Frame")
    Row.BackgroundTransparency = 1
    Row.BorderSizePixel = 0
    Row.LayoutOrder = LayoutOrder
    Row.Size = UDim2.new(1, -4, 0, 32)
    Row.ZIndex = 21
    Row.Parent = Parent

    local Label = CreateLabel(Row, Text, UDim2.new(0, 2, 0, 0), UDim2.new(0, 68, 1, 0), 9, Color3.fromRGB(220, 220, 220))
    Label.TextTruncate = Enum.TextTruncate.AtEnd
    return Row
end

local function CreateToggle(Parent, Text, LayoutOrder, GetValue, SetValue)
    local Row = CreateOptionRow(Parent, Text, LayoutOrder)
    local Button = CreateButton(Row, "OFF", UDim2.new(1, -55, 0, 4), UDim2.new(0, 52, 0, 24), function()
        SetValue(not GetValue())
    end)

    local function Update()
        local Enabled = GetValue()
        Button.Text = Enabled and "ON" or "OFF"
        Button.BackgroundColor3 = Enabled and Color3.fromRGB(105, 105, 105) or Color3.fromRGB(70, 70, 70)
    end

    Update()
    return Update
end

local function CreateStepper(Parent, Text, LayoutOrder, GetValue, SetValue, FormatValue, Minimum, Maximum, Step)
    local Row = CreateOptionRow(Parent, Text, LayoutOrder)
    local Minus = CreateButton(Row, "-", UDim2.new(0, 70, 0, 4), UDim2.new(0, 19, 0, 24), function()
        SetValue(math.max(Minimum, GetValue() - Step))
    end)

    local ValueLabel = CreateLabel(Row, FormatValue(GetValue()), UDim2.new(0, 91, 0, 0), UDim2.new(0, 32, 1, 0), 9, Color3.fromRGB(245, 245, 245), Enum.Font.GothamSemibold)
    ValueLabel.TextXAlignment = Enum.TextXAlignment.Center

    local Plus = CreateButton(Row, "+", UDim2.new(0, 125, 0, 4), UDim2.new(0, 19, 0, 24), function()
        SetValue(math.min(Maximum, GetValue() + Step))
    end)

    local function Update()
        ValueLabel.Text = FormatValue(GetValue())
        Minus.TextTransparency = GetValue() <= Minimum and 0.45 or 0
        Plus.TextTransparency = GetValue() >= Maximum and 0.45 or 0
    end

    Update()
    return Update
end

local function CreateSettingsPage(Panel, Name)
    local Page = Instance.new("ScrollingFrame")
    Page.Name = Name
    Page.Active = true
    Page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    Page.BackgroundTransparency = 1
    Page.BorderSizePixel = 0
    Page.CanvasSize = UDim2.new()
    Page.Position = UDim2.new(0, 7, 0, 116)
    Page.ScrollBarImageColor3 = Color3.fromRGB(155, 155, 155)
    Page.ScrollBarImageTransparency = 0.35
    Page.ScrollBarThickness = 2
    Page.ScrollingDirection = Enum.ScrollingDirection.Y
    Page.Size = UDim2.new(1, -14, 1, -123)
    Page.ZIndex = 21
    Page.Parent = Panel

    local Padding = Instance.new("UIPadding")
    Padding.PaddingRight = UDim.new(0, 3)
    Padding.Parent = Page

    local Layout = Instance.new("UIListLayout")
    Layout.Padding = UDim.new(0, 3)
    Layout.SortOrder = Enum.SortOrder.LayoutOrder
    Layout.Parent = Page

    return Page
end

local function CreateSidePanel(Frame)
    local Existing = Frame.Parent:FindFirstChild("MIDIV14SidePanel")
    if Existing then
        Existing:Destroy()
    end

    local Panel = Instance.new("Frame")
    Panel.Name = "MIDIV14SidePanel"
    Panel.Active = false
    Panel.AnchorPoint = Vector2.new(0, 0)
    Panel.BackgroundColor3 = Frame.BackgroundColor3
    Panel.BackgroundTransparency = Frame.BackgroundTransparency
    Panel.BorderColor3 = Frame.BorderColor3
    Panel.BorderSizePixel = Frame.BorderSizePixel
    Panel.ClipsDescendants = true
    Panel.Size = UDim2.fromOffset(160, Frame.AbsoluteSize.Y)
    Panel.ZIndex = math.max(Frame.ZIndex + 1, 20)
    Panel.Parent = Frame.Parent

    local Heading = CreateLabel(Panel, "OPTIONS", UDim2.new(0, 8, 0, 7), UDim2.new(1, -16, 0, 22), 12, Color3.fromRGB(245, 245, 245), Enum.Font.GothamBold)

    local Divider = Instance.new("Frame")
    Divider.BackgroundColor3 = Color3.fromRGB(115, 115, 115)
    Divider.BackgroundTransparency = 0.45
    Divider.BorderSizePixel = 0
    Divider.Position = UDim2.new(0, 8, 0, 34)
    Divider.Size = UDim2.new(1, -16, 0, 1)
    Divider.ZIndex = 21
    Divider.Parent = Panel

    local ModeHeading = CreateLabel(Panel, "Mode Type:", UDim2.new(0, 8, 0, 43), UDim2.new(1, -16, 0, 20), 10, Color3.fromRGB(230, 230, 230), Enum.Font.GothamSemibold)

    local BlatantButton = CreateButton(Panel, "Blatant", UDim2.new(0, 8, 0, 65), UDim2.new(0, 69, 0, 24), function()
        Controller:SetModeType("Blatant")
    end)

    local LegitButton = CreateButton(Panel, "Legit", UDim2.new(0, 83, 0, 65), UDim2.new(0, 69, 0, 24), function()
        Controller:SetModeType("Legit")
    end)

    local ModeDescription = CreateLabel(Panel, "", UDim2.new(0, 8, 0, 89), UDim2.new(1, -16, 0, 20), 9, Color3.fromRGB(175, 175, 175))

    local BlatantPage = CreateSettingsPage(Panel, "BlatantOptions")
    local LegitPage = CreateSettingsPage(Panel, "LegitOptions")
    LegitPage.Visible = false

    local AutoPlayBlatantUpdate = CreateToggle(BlatantPage, "Auto play", 1, function()
        return Controller.AutoPlayEnabled
    end, function(Value)
        Controller:SetAutoPlayEnabled(Value)
    end)

    local LoopBlatantUpdate = CreateToggle(BlatantPage, "Loop song", 2, function()
        return Controller.LoopEnabled
    end, function(Value)
        Controller:SetLoopEnabled(Value)
    end)

    local RestartUpdate = CreateToggle(BlatantPage, "Restart on play", 3, function()
        return Controller.RestartOnPlay
    end, function(Value)
        Controller:SetRestartOnPlay(Value)
    end)

    local InstantRow = CreateOptionRow(BlatantPage, "Note input", 4)
    local InstantValue = CreateLabel(InstantRow, "INSTANT", UDim2.new(0, 82, 0, 0), UDim2.new(0, 61, 1, 0), 9, Color3.fromRGB(235, 235, 235), Enum.Font.GothamBold)
    InstantValue.TextXAlignment = Enum.TextXAlignment.Center

    local AutoPlayLegitUpdate = CreateToggle(LegitPage, "Auto play", 1, function()
        return Controller.AutoPlayEnabled
    end, function(Value)
        Controller:SetAutoPlayEnabled(Value)
    end)

    local LoopLegitUpdate = CreateToggle(LegitPage, "Loop song", 2, function()
        return Controller.LoopEnabled
    end, function(Value)
        Controller:SetLoopEnabled(Value)
    end)

    local StartDelayUpdate = CreateStepper(LegitPage, "Start delay", 3, function()
        return Controller.LegitStartDelay
    end, function(Value)
        Controller:SetLegitStartDelay(Value)
    end, function(Value)
        return string.format("%.1fs", Value)
    end, 1.5, 5, 0.1)

    local HumanizedUpdate = CreateToggle(LegitPage, "Humanize", 4, function()
        return Controller.LegitHumanizedTiming
    end, function(Value)
        Controller:SetLegitHumanizedTiming(Value)
    end)

    local TimingVariationUpdate = CreateStepper(LegitPage, "Note variance", 5, function()
        return math.round(Controller.LegitTimingVariation * 1000)
    end, function(Value)
        Controller:SetLegitTimingVariation(Value / 1000)
    end, function(Value)
        return tostring(Value) .. "ms"
    end, 0, 100, 5)

    local function UpdateMode()
        local IsBlatant = Controller.ModeType == "Blatant"

        BlatantButton.BackgroundColor3 = IsBlatant and Color3.fromRGB(105, 105, 105) or Color3.fromRGB(70, 70, 70)
        LegitButton.BackgroundColor3 = IsBlatant and Color3.fromRGB(70, 70, 70) or Color3.fromRGB(105, 105, 105)
        BlatantButton.TextColor3 = IsBlatant and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(195, 195, 195)
        LegitButton.TextColor3 = IsBlatant and Color3.fromRGB(195, 195, 195) or Color3.fromRGB(255, 255, 255)

        BlatantPage.Visible = IsBlatant
        LegitPage.Visible = not IsBlatant
        ModeDescription.Text = IsBlatant and "Instant note playback" or "Waits before MIDI playback"

        AutoPlayBlatantUpdate()
        LoopBlatantUpdate()
        RestartUpdate()
        AutoPlayLegitUpdate()
        LoopLegitUpdate()
        StartDelayUpdate()
        HumanizedUpdate()
        TimingVariationUpdate()
    end

    BlatantButton.Activated:Connect(UpdateMode)
    LegitButton.Activated:Connect(UpdateMode)

    local function UpdatePanelPosition()
        local AbsolutePosition = Frame.AbsolutePosition
        local AbsoluteSize = Frame.AbsoluteSize
        Panel.Position = UDim2.fromOffset(AbsolutePosition.X + AbsoluteSize.X + 6, AbsolutePosition.Y)
        Panel.Size = UDim2.fromOffset(160, AbsoluteSize.Y)
        Panel.BackgroundColor3 = Frame.BackgroundColor3
        Panel.BackgroundTransparency = Frame.BackgroundTransparency
        Panel.BorderColor3 = Frame.BorderColor3
        Panel.BorderSizePixel = Frame.BorderSizePixel
    end

    for _, Property in ipairs({ "Position", "Size", "AbsolutePosition", "AbsoluteSize", "BackgroundColor3", "BackgroundTransparency", "BorderColor3", "BorderSizePixel" }) do
        Frame:GetPropertyChangedSignal(Property):Connect(UpdatePanelPosition)
    end

    task.spawn(function()
        while Panel.Parent do
            AutoPlayBlatantUpdate()
            LoopBlatantUpdate()
            RestartUpdate()
            AutoPlayLegitUpdate()
            LoopLegitUpdate()
            StartDelayUpdate()
            HumanizedUpdate()
            TimingVariationUpdate()
            UpdateMode()
            task.wait(0.2)
        end
    end)

    UpdatePanelPosition()
    UpdateMode()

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
