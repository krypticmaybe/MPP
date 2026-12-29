local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Signal = require(MidiPlayer.Util.Signal)
local Date = require(MidiPlayer.Util.Date)
local Thread = require(MidiPlayer.Util.Thread)
local Song = require(MidiPlayer.Song)
local FastTween = require(MidiPlayer.FastTween)
local Preview = require(MidiPlayer.Components.Preview)
local Input = require(MidiPlayer.Input)
local AssetLoader = require(MidiPlayer.AssetLoader)

local Controller = {
    CurrentSong = nil;
    FileLoaded = Signal.new();
}

local Genv = (getgenv and getgenv()) or _G
Genv.LeftHand = true
Genv.RightHand = true
Genv._hideSongPreview = Genv._hideSongPreview or false
Genv._mppOneLine = Genv._mppOneLine == true
Genv._mppDirectPlay = false

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Main
local Controls
local RootFrame
local PreviewActionBar
local OneLineButton
local DirectPlayButton

local function BindSlider(Track, Hitbox, OnChanged, PauseOnMove)
    local Dragging = false
    local MouseDragging = false
    local ActiveTouchId = nil

    local function Update(Position)
        local Width = Track.AbsoluteSize.X
        if Width <= 0 then
            return
        end
        local Progress = math.clamp((Position.X - Track.AbsolutePosition.X) / Width, 0, 1)
        OnChanged(Progress)
    end

    Hitbox.Active = true
    Hitbox.InputBegan:Connect(function(Input)
        local InputType = Input.UserInputType
        if InputType ~= Enum.UserInputType.MouseButton1 and InputType ~= Enum.UserInputType.Touch then
            return
        end

        Dragging = true
        MouseDragging = InputType == Enum.UserInputType.MouseButton1
        ActiveTouchId = InputType == Enum.UserInputType.Touch and Input.TouchId or nil

        if PauseOnMove then
            local CurrentSong = Controller.CurrentSong
            if CurrentSong then
                CurrentSong:Pause()
            end
        end

        Update(Input.Position)
    end)

    UserInputService.InputChanged:Connect(function(Input)
        if Dragging and MouseDragging and Input.UserInputType == Enum.UserInputType.MouseMovement then
            Update(Input.Position)
        end
    end)

    UserInputService.TouchMoved:Connect(function(Input)
        if ActiveTouchId ~= nil and Input.TouchId == ActiveTouchId then
            Update(Input.Position)
        end
    end)

    UserInputService.InputEnded:Connect(function(Input)
        if Dragging and MouseDragging and Input.UserInputType == Enum.UserInputType.MouseButton1 then
            Dragging = false
            MouseDragging = false
        end
    end)

    UserInputService.TouchEnded:Connect(function(Input)
        if ActiveTouchId ~= nil and Input.TouchId == ActiveTouchId then
            Dragging = false
            ActiveTouchId = nil
        end
    end)
end

function Controller:Select(FilePath)
    if self.CurrentSong then
        self.CurrentSong:Destroy()
    end

    Genv.LeftHand = true
    Genv.RightHand = true
    Controls.RightHand.ImageTransparency = 0
    Controls.LeftHand.ImageTransparency = 0

    self.CurrentSong = Song.New(FilePath)
    self.FileLoaded:Fire(self.CurrentSong)
    self:Update()

    if self.CurrentSong.IsAudio then
        Preview:Clear()
    else
        Preview:Draw(self.CurrentSong)
    end
end

function Controller:Update()
    local CurrentSong = self.CurrentSong
    if CurrentSong then
        local TimePosition = CurrentSong.TimePosition or 0
        local TimeLength = CurrentSong.TimeLength or 0
        local Speed = CurrentSong.Speed or 1
        local MissPercent = CurrentSong.MissPercent or 0
        local Progress = TimeLength > 0 and math.clamp(TimePosition / TimeLength, 0, 1) or 0

        Main.Title.Text = CurrentSong.Name
        local CurrentDate = Date.new(TimePosition)
        Controls.Time.Text = ("%s:%02i"):format(tostring(CurrentDate.Minute), CurrentDate.Second % 60)
        Controls.Speed.Text = tostring(math.floor(Speed * 10) / 10) .. "x"
        Controls.SpeedScrubber.Progress.Size = UDim2.fromScale(math.clamp(Speed / 2, 0, 1), 1)
        Controls.Miss.Text = tostring(math.round(MissPercent)) .. "%"
        Controls.MissScrubber.Progress.Size = UDim2.fromScale(math.clamp(MissPercent / 100, 0, 1), 1)
        Controls.Scrubber.Progress.Size = UDim2.fromScale(Progress, 1)
        Controls.Scrubber.Fill.Size = UDim2.fromScale(1 - Progress, 1)
        AssetLoader:BindNative(Controls.Resume, "Image", CurrentSong.IsPlaying and "rbxassetid://5915789609" or "rbxassetid://5915551861")
    else
        Main.Title.Text = "No song selected"
        Controls.Time.Text = "0:00"
        Controls.Speed.Text = "1x"
        Controls.Miss.Text = "0%"
        Controls.Scrubber.Progress.Size = UDim2.fromScale(0, 1)
        Controls.Scrubber.Fill.Size = UDim2.fromScale(1, 1)
        Controls.SpeedScrubber.Progress.Size = UDim2.fromScale(0.5, 1)
        Controls.MissScrubber.Progress.Size = UDim2.fromScale(0, 1)
        AssetLoader:BindNative(Controls.Resume, "Image", "rbxassetid://5915551861")
        Controls.RightHand.ImageTransparency = 0
        Controls.LeftHand.ImageTransparency = 0
    end
end

function Controller:Init(Frame)
    RootFrame = Frame
    Main = Frame.Main
    Controls = Main.Controller

    AssetLoader:BindNative(Controls.Resume, "Image", "rbxassetid://5915551861")
    AssetLoader:BindNative(Controls.LeftHand, "Image", "rbxassetid://8068793800")

    local SongIcon = Controls:FindFirstChild("DIcon", true)
    if SongIcon then
        AssetLoader:BindNative(
            SongIcon,
            "Image",
            "rbxassetid://5915498345",
            "rbxthumb://type=Asset&id=5915498345&w=420&h=420"
        )
        SongIcon.ImageTransparency = 0
    end

    self:_StartHandButtons()
    task.defer(function()
        RunService.Heartbeat:Wait()
        self:_PositionHandButtons()
    end)
    self:_StartScrubber()
    self:_StartSpeedScrubber()
    self:_StartMissScrubber()
    self:_StartPlaybackButton()
    self:_StartHidePreviewButton()
    self:_StartPreviewModeControls()

    Thread.DelayRepeat(1 / 60, function()
        local CurrentSong = self.CurrentSong
        if CurrentSong and not CurrentSong.IsAudio then
            Preview:Update(CurrentSong.TimePosition * CurrentSong.Timebase)
        end
    end)

    RunService.Heartbeat:Connect(function()
        self:Update()
    end)
end

function Controller:_StartPreviewModeControls()
    local Bar = Instance.new("Frame")
    Bar.Name = "MPPPreviewModeControls"
    Bar.AnchorPoint = Vector2.new(1, 1)
    Bar.Size = UDim2.fromOffset(194, 29)
    Bar.BackgroundTransparency = 1
    Bar.BorderSizePixel = 0
    Bar.ZIndex = 100
    Bar.Parent = RootFrame.Parent
    PreviewActionBar = Bar

    local function PositionPreviewButtons()
        if not RootFrame.Parent or not Bar.Parent then
            return
        end
        local FramePosition = RootFrame.AbsolutePosition
        local FrameSize = RootFrame.AbsoluteSize
        Bar.Position = UDim2.fromOffset(
            FramePosition.X + FrameSize.X - 10,
            FramePosition.Y - 5
        )
    end

    RootFrame:GetPropertyChangedSignal("AbsolutePosition"):Connect(PositionPreviewButtons)
    RootFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(PositionPreviewButtons)
    task.defer(PositionPreviewButtons)

    local function CreateButton(Name, Text, Position, Width)
        local Button = Instance.new("TextButton")
        Button.Name = Name
        Button.Position = Position
        Button.Size = UDim2.fromOffset(Width, 27)
        Button.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
        Button.BorderColor3 = Color3.fromRGB(82, 82, 82)
        Button.BorderSizePixel = 1
        Button.AutoButtonColor = false
        Button.Font = Enum.Font.GothamMedium
        Button.Text = Text
        Button.TextColor3 = Color3.fromRGB(245, 245, 245)
        Button.TextSize = 13
        Button.ZIndex = 101
        Button.Parent = Bar
        return Button
    end

    OneLineButton = CreateButton("OneLine", "One Line", UDim2.fromOffset(0, 1), 88)
    DirectPlayButton = CreateButton("DirectPlay", "Direct Play", UDim2.fromOffset(94, 1), 100)

    local function RefreshButtons()
        local PreviewOff = Genv._hideSongPreview == true
        local OneLineEnabled = Genv._mppOneLine == true
        OneLineButton.Visible = PreviewOff
        DirectPlayButton.Visible = PreviewOff and OneLineEnabled
        Bar.Visible = PreviewOff
        OneLineButton.BackgroundColor3 = OneLineEnabled and Color3.fromRGB(112, 112, 112) or Color3.fromRGB(42, 42, 42)
        OneLineButton.BorderColor3 = OneLineEnabled and Color3.fromRGB(225, 225, 225) or Color3.fromRGB(82, 82, 82)
        DirectPlayButton.BackgroundColor3 = Genv._mppDirectPlay and Color3.fromRGB(112, 112, 112) or Color3.fromRGB(42, 42, 42)
        DirectPlayButton.BorderColor3 = Genv._mppDirectPlay and Color3.fromRGB(225, 225, 225) or Color3.fromRGB(82, 82, 82)
    end

    OneLineButton.Activated:Connect(function()
        local Enabled = not Genv._mppOneLine
        if not Enabled then
            Genv._mppDirectPlay = false
        end
        Preview:SetOneLine(Enabled, self.CurrentSong)
        RefreshButtons()
    end)

    DirectPlayButton.Activated:Connect(function()
        local Enabled = not Genv._mppDirectPlay
        local CurrentSong = self.CurrentSong
        if Enabled and CurrentSong and not CurrentSong.IsAudio then
            if CurrentSong.IsPlaying then
                CurrentSong:Pause()
            end
            CurrentSong:JumpTo(0)
        end
        Preview:SetDirectPlay(Enabled, CurrentSong)
        RefreshButtons()
        self:Update()
    end)

    UserInputService.InputBegan:Connect(function(InputObject)
        if not Genv._hideSongPreview or not Genv._mppOneLine or not Genv._mppDirectPlay then
            return
        end
        local CurrentSong = self.CurrentSong
        if not CurrentSong or CurrentSong.IsAudio or UserInputService:GetFocusedTextBox() then
            return
        end
        if InputObject.UserInputType ~= Enum.UserInputType.Keyboard then
            return
        end
        local IsShiftDown = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
        local Pitch = Input.GetPitchFromInput(InputObject.KeyCode, IsShiftDown)
        if Pitch then
            Preview:PressDirectPlay(Pitch)
        end
    end)

    RefreshButtons()
end

function Controller:_StartHidePreviewButton()
    local TogglePreview = Main.TogglePreview
    if TogglePreview:IsA("TextButton") then
        TogglePreview.TextSize = math.max(TogglePreview.TextSize, 20)
    end
    for _, Descendant in ipairs(Main:GetDescendants()) do
        if Descendant:IsA("TextLabel") or Descendant:IsA("TextButton") then
            if string.find(string.lower(Descendant.Text or ""), "preview", 1, true) then
                Descendant.TextSize = math.max(Descendant.TextSize, 20)
            end
        end
    end

    TogglePreview.Activated:Connect(function()
        Genv._hideSongPreview = not Genv._hideSongPreview
        if Genv._hideSongPreview then
            FastTween(TogglePreview.Fill, { 0.1 }, { Size = UDim2.new() })
        else
            Genv._mppOneLine = false
            Genv._mppDirectPlay = false
            FastTween(TogglePreview.Fill, { 0.1 }, { Size = UDim2.new(1, -12, 1, -12) })
        end
        local CurrentSong = self.CurrentSong
        if CurrentSong and not CurrentSong.IsAudio then
            Preview:Draw(CurrentSong)
        end
        if PreviewActionBar then
            PreviewActionBar.Visible = Genv._hideSongPreview
            OneLineButton.Visible = Genv._hideSongPreview
            DirectPlayButton.Visible = Genv._hideSongPreview and Genv._mppOneLine
            OneLineButton.BackgroundColor3 = Genv._mppOneLine and Color3.fromRGB(112, 112, 112) or Color3.fromRGB(42, 42, 42)
            OneLineButton.BorderColor3 = Genv._mppOneLine and Color3.fromRGB(225, 225, 225) or Color3.fromRGB(82, 82, 82)
            DirectPlayButton.BackgroundColor3 = Genv._mppDirectPlay and Color3.fromRGB(112, 112, 112) or Color3.fromRGB(42, 42, 42)
            DirectPlayButton.BorderColor3 = Genv._mppDirectPlay and Color3.fromRGB(225, 225, 225) or Color3.fromRGB(82, 82, 82)
        end
    end)
end

function Controller:_StartPlaybackButton()
    Controls.Resume.Activated:Connect(function()
        local CurrentSong = self.CurrentSong
        if not CurrentSong then
            return
        end
        if Genv._mppDirectPlay then
            if CurrentSong.IsPlaying then
                CurrentSong:Pause()
            end
            Preview:StartDirectPlay(CurrentSong)
        elseif CurrentSong.IsPlaying then
            CurrentSong:Pause()
        else
            CurrentSong:Play()
        end
        self:Update()
    end)
end

function Controller:_PositionHandButtons()
    local RightHand = Controls:FindFirstChild("RightHand", true)
    local LeftHand = Controls:FindFirstChild("LeftHand", true)
    local MissIcon = Controls:FindFirstChild("DIcon", true)
    local MissLabel = Controls:FindFirstChild("Miss", true)
    local MissScrubber = Controls:FindFirstChild("MissScrubber", true)

    if not RightHand or not LeftHand then
        return
    end

    local MissTarget = MissIcon or MissLabel or MissScrubber
    if not MissTarget or not MissTarget:IsA("GuiObject") then
        return
    end

    local HandParent = RightHand.Parent
    if HandParent ~= LeftHand.Parent or not HandParent:IsA("GuiObject") then
        return
    end

    local ParentSize = HandParent.AbsoluteSize
    if ParentSize.X <= 0 or ParentSize.Y <= 0 then
        return
    end

    local TargetPosition = MissTarget.AbsolutePosition
    local TargetSize = MissTarget.AbsoluteSize
    local ParentPosition = HandParent.AbsolutePosition
    local HandSize = 18
    local HandGap = 3
    local GroupWidth = HandSize * 2 + HandGap
    local EdgeGap = -114
    local GroupX = TargetPosition.X + TargetSize.X + EdgeGap
    local GroupY = TargetPosition.Y + (TargetSize.Y - HandSize) / 2

    RightHand.AnchorPoint = Vector2.zero
    LeftHand.AnchorPoint = Vector2.zero
    RightHand.Size = UDim2.fromOffset(HandSize, HandSize)
    LeftHand.Size = UDim2.fromOffset(HandSize, HandSize)
    LeftHand.Position = UDim2.fromOffset(
        GroupX - ParentPosition.X,
        GroupY - ParentPosition.Y
    )
    RightHand.Position = UDim2.fromOffset(
        GroupX + HandSize + HandGap - ParentPosition.X,
        GroupY - ParentPosition.Y
    )

    for _, HandButton in ipairs({ LeftHand, RightHand }) do
        HandButton.BackgroundTransparency = 1
        HandButton.BorderSizePixel = 0
        HandButton.AutoButtonColor = false
        HandButton.ZIndex = math.max(MissTarget.ZIndex, MissLabel and MissLabel.ZIndex or 1) + 1
    end

    Controls.BackgroundTransparency = 1
end

function Controller:_StartHandButtons()
    local RightHand = Controls.RightHand
    local LeftHand = Controls.LeftHand

    LeftHand.Activated:Connect(function()
        if Genv.LeftHand then
            Preview:HideHand("left")
            FastTween(LeftHand, { 0.1 }, { ImageTransparency = 0.5 })
        else
            Preview:ShowHand("left")
            FastTween(LeftHand, { 0.1 }, { ImageTransparency = 0 })
        end
        Genv.LeftHand = not Genv.LeftHand
    end)

    RightHand.Activated:Connect(function()
        if Genv.RightHand then
            Preview:HideHand("right")
            FastTween(RightHand, { 0.1 }, { ImageTransparency = 0.5 })
        else
            Preview:ShowHand("right")
            FastTween(RightHand, { 0.1 }, { ImageTransparency = 0 })
        end
        Genv.RightHand = not Genv.RightHand
    end)
end

function Controller:_StartScrubber()
    BindSlider(Controls.Scrubber, Controls.Scrubber.Hitbox, function(Progress)
        local CurrentSong = self.CurrentSong
        if CurrentSong then
            CurrentSong:JumpTo(Progress * CurrentSong.TimeLength)
        end
        self:Update()
    end, true)
end

function Controller:_StartSpeedScrubber()
    BindSlider(Controls.SpeedScrubber, Controls.SpeedScrubber.Hitbox, function(Progress)
        local CurrentSong = self.CurrentSong
        if CurrentSong then
            CurrentSong.Speed = Progress * 2
        end
        self:Update()
    end)
end

function Controller:_StartMissScrubber()
    BindSlider(Controls.MissScrubber, Controls.MissScrubber.Hitbox, function(Progress)
        local CurrentSong = self.CurrentSong
        if CurrentSong and not CurrentSong.IsAudio then
            CurrentSong.MissPercent = math.round(Progress * 100)
        end
        self:Update()
    end)
end

return Controller