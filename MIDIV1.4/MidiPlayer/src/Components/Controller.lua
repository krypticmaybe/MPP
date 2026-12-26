local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Signal = require(MidiPlayer.Util.Signal)
local Date = require(MidiPlayer.Util.Date)
local Thread = require(MidiPlayer.Util.Thread)
local Song = require(MidiPlayer.Song)
local FastTween = require(MidiPlayer.FastTween)
local Preview = require(MidiPlayer.Components.Preview)

local Controller = {
    CurrentSong = nil;
    FileLoaded = Signal.new();
    SpeedValue = 1;
    MissValue = 0;
    VolumeValue = 1;
    LoopEnabled = false;
    AutoPlayEnabled = false;
}

local Genv = (getgenv and getgenv()) or _G
Genv.LeftHand = true
Genv.RightHand = true
Genv._hideSongPreview = Genv._hideSongPreview or false
Genv._MidiLoopEnabled = Genv._MidiLoopEnabled or false
Genv._MidiVolume = Genv._MidiVolume or 1
Controller.LoopEnabled = Genv._MidiLoopEnabled == true
Controller.VolumeValue = math.clamp(tonumber(Genv._MidiVolume) or 1, 0, 1)

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Main
local Controls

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
    self.CurrentSong.Speed = self.SpeedValue
    self.CurrentSong.MissPercent = self.MissValue

    if self.CurrentSong.IsAudio then
        self.CurrentSong.Audio.Volume = self.VolumeValue
        self.CurrentSong.Audio.Looped = self.LoopEnabled
        Preview:Clear()
    else
        Preview:Draw(self.CurrentSong)
    end

    self.FileLoaded:Fire(self.CurrentSong)
    self:Update()

    if self.AutoPlayEnabled then
        self.CurrentSong:Play()
    end
end

function Controller:Update()
    local CurrentSong = self.CurrentSong
    if CurrentSong then
        local TimePosition = CurrentSong.TimePosition or 0
        local TimeLength = CurrentSong.TimeLength or 0
        local Speed = CurrentSong.Speed or self.SpeedValue
        local MissPercent = CurrentSong.MissPercent or self.MissValue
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
        Controls.Resume.Image = CurrentSong.IsPlaying and "rbxassetid://5915789609" or "rbxassetid://5915551861"
    else
        Main.Title.Text = "No song selected"
        Controls.Time.Text = "0:00"
        Controls.Speed.Text = "1x"
        Controls.Miss.Text = "0%"
        Controls.Scrubber.Progress.Size = UDim2.fromScale(0, 1)
        Controls.Scrubber.Fill.Size = UDim2.fromScale(1, 1)
        Controls.SpeedScrubber.Progress.Size = UDim2.fromScale(0.5, 1)
        Controls.MissScrubber.Progress.Size = UDim2.fromScale(0, 1)
        Controls.Resume.Image = "rbxassetid://5915551861"
        Controls.RightHand.ImageTransparency = 0
        Controls.LeftHand.ImageTransparency = 0
    end
end

function Controller:Init(Frame)
    Main = Frame.Main
    Controls = Main.Controller

    self:_StartHandButtons()
    self:_StartScrubber()
    self:_StartSpeedScrubber()
    self:_StartMissScrubber()
    self:_StartPlaybackButton()
    self:_StartHidePreviewButton()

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

function Controller:SetSpeed(Value)
    self.SpeedValue = math.clamp(math.floor((tonumber(Value) or 1) * 10 + 0.5) / 10, 0.1, 2)
    if self.CurrentSong then
        self.CurrentSong.Speed = self.SpeedValue
    end
    self:Update()
    return self.SpeedValue
end

function Controller:SetMissPercent(Value)
    self.MissValue = math.clamp(math.round(tonumber(Value) or 0), 0, 100)
    if self.CurrentSong and not self.CurrentSong.IsAudio then
        self.CurrentSong.MissPercent = self.MissValue
    end
    self:Update()
    return self.MissValue
end

function Controller:SetVolume(Value)
    self.VolumeValue = math.clamp(tonumber(Value) or 1, 0, 1)
    Genv._MidiVolume = self.VolumeValue
    if self.CurrentSong and self.CurrentSong.IsAudio then
        self.CurrentSong.Audio.Volume = self.VolumeValue
    end
    return self.VolumeValue
end

function Controller:SetLoopEnabled(Value)
    self.LoopEnabled = Value == true
    Genv._MidiLoopEnabled = self.LoopEnabled
    if self.CurrentSong and self.CurrentSong.IsAudio then
        self.CurrentSong.Audio.Looped = self.LoopEnabled
    end
    return self.LoopEnabled
end

function Controller:SetAutoPlayEnabled(Value)
    self.AutoPlayEnabled = Value == true
    return self.AutoPlayEnabled
end

function Controller:SetHandEnabled(Hand, Value)
    local Enabled = Value == true
    local Button

    if Hand == "Left" then
        Genv.LeftHand = Enabled
        Button = Controls.LeftHand
    else
        Genv.RightHand = Enabled
        Button = Controls.RightHand
    end

    if Enabled then
        Preview:ShowHand(Hand:lower())
        FastTween(Button, { 0.1 }, { ImageTransparency = 0 })
    else
        Preview:HideHand(Hand:lower())
        FastTween(Button, { 0.1 }, { ImageTransparency = 0.5 })
    end

    return Enabled
end

function Controller:SetPreviewEnabled(Value)
    local Enabled = Value == true
    Genv._hideSongPreview = not Enabled
    local TogglePreview = Main.TogglePreview

    if Enabled then
        FastTween(TogglePreview.Fill, { 0.1 }, { Size = UDim2.new(1, -12, 1, -12) })
        local CurrentSong = self.CurrentSong
        if CurrentSong and not CurrentSong.IsAudio then
            Preview:Update(CurrentSong.TimePosition * CurrentSong.Timebase)
        end
    else
        FastTween(TogglePreview.Fill, { 0.1 }, { Size = UDim2.new() })
        Preview:Update()
    end

    return Enabled
end

function Controller:TogglePlayback()
    local CurrentSong = self.CurrentSong
    if not CurrentSong then
        return false
    end

    if CurrentSong.IsPlaying then
        CurrentSong:Pause()
    else
        CurrentSong:Play()
    end

    self:Update()
    return CurrentSong.IsPlaying
end

function Controller:Stop()
    local CurrentSong = self.CurrentSong
    if CurrentSong then
        CurrentSong:Stop()
    end
    self:Update()
end

function Controller:_StartHidePreviewButton()
    local TogglePreview = Main.TogglePreview
    TogglePreview.Activated:Connect(function()
        self:SetPreviewEnabled(Genv._hideSongPreview)
    end)
end

function Controller:_StartPlaybackButton()
    Controls.Resume.Activated:Connect(function()
        self:TogglePlayback()
    end)
end

function Controller:_StartHandButtons()
    Controls.LeftHand.Activated:Connect(function()
        self:SetHandEnabled("Left", not Genv.LeftHand)
    end)

    Controls.RightHand.Activated:Connect(function()
        self:SetHandEnabled("Right", not Genv.RightHand)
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
        self:SetSpeed(Progress * 2)
    end)
end

function Controller:_StartMissScrubber()
    BindSlider(Controls.MissScrubber, Controls.MissScrubber.Hitbox, function(Progress)
        self:SetMissPercent(math.round(Progress * 100))
    end)
end

return Controller