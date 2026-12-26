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
    ModeType = "Blatant";
    AutoPlayEnabled = false;
    LoopEnabled = false;
    RestartOnPlay = true;
    LegitStartDelay = 1.5;
    LegitHumanizedTiming = false;
    LegitTimingVariation = 0.04;
    IsStarting = false;
    PlayToken = 0;
}

local Genv = (getgenv and getgenv()) or _G
Genv.LeftHand = true
Genv.RightHand = true
Genv._hideSongPreview = Genv._hideSongPreview or false
Genv._MidiModeType = Genv._MidiModeType == "Legit" and "Legit" or "Blatant"
Controller.ModeType = Genv._MidiModeType
Genv._MidiAutoPlay = Genv._MidiAutoPlay == true
Genv._MidiLoopEnabled = Genv._MidiLoopEnabled == true
Genv._MidiRestartOnPlay = Genv._MidiRestartOnPlay ~= false
Genv._MidiLegitStartDelay = math.clamp(tonumber(Genv._MidiLegitStartDelay) or 1.5, 1.5, 5)
Genv._MidiLegitHumanizedTiming = Genv._MidiLegitHumanizedTiming == true
Genv._MidiLegitTimingVariation = math.clamp(tonumber(Genv._MidiLegitTimingVariation) or 0.04, 0, 0.1)
Controller.AutoPlayEnabled = Genv._MidiAutoPlay
Controller.LoopEnabled = Genv._MidiLoopEnabled
Controller.RestartOnPlay = Genv._MidiRestartOnPlay
Controller.LegitStartDelay = Genv._MidiLegitStartDelay
Controller.LegitHumanizedTiming = Genv._MidiLegitHumanizedTiming
Controller.LegitTimingVariation = Genv._MidiLegitTimingVariation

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
    self.PlayToken += 1
    self.IsStarting = false

    if self.CurrentSong then
        self.CurrentSong:Destroy()
    end

    Genv.LeftHand = true
    Genv.RightHand = true
    Controls.RightHand.ImageTransparency = 0
    Controls.LeftHand.ImageTransparency = 0

    self.CurrentSong = Song.New(FilePath)

    if self.CurrentSong.IsAudio then
        self.CurrentSong.Audio.Looped = self.LoopEnabled
        Preview:Clear()
    else
        Preview:Draw(self.CurrentSong)
    end

    self.FileLoaded:Fire(self.CurrentSong)
    self:Update()

    if self.AutoPlayEnabled then
        self:PlayCurrentSong()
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

function Controller:_StartHidePreviewButton()
    local TogglePreview = Main.TogglePreview
    TogglePreview.Activated:Connect(function()
        Genv._hideSongPreview = not Genv._hideSongPreview
        if Genv._hideSongPreview then
            FastTween(TogglePreview.Fill, { 0.1 }, { Size = UDim2.new() })
        else
            FastTween(TogglePreview.Fill, { 0.1 }, { Size = UDim2.new(1, -12, 1, -12) })
        end
    end)
end

function Controller:_StartPlaybackButton()
    Controls.Resume.Activated:Connect(function()
        self:TogglePlayback()
    end)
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

function Controller:SetModeType(Value)
    self.ModeType = Value == "Legit" and "Legit" or "Blatant"
    Genv._MidiModeType = self.ModeType

    if self.IsStarting then
        self.PlayToken += 1
        self.IsStarting = false
    end

    self:Update()
    return self.ModeType
end

function Controller:SetAutoPlayEnabled(Value)
    self.AutoPlayEnabled = Value == true
    Genv._MidiAutoPlay = self.AutoPlayEnabled
    return self.AutoPlayEnabled
end

function Controller:SetLoopEnabled(Value)
    self.LoopEnabled = Value == true
    Genv._MidiLoopEnabled = self.LoopEnabled

    if self.CurrentSong and self.CurrentSong.IsAudio then
        self.CurrentSong.Audio.Looped = self.LoopEnabled
    end

    return self.LoopEnabled
end

function Controller:SetRestartOnPlay(Value)
    self.RestartOnPlay = Value == true
    Genv._MidiRestartOnPlay = self.RestartOnPlay
    return self.RestartOnPlay
end

function Controller:SetLegitStartDelay(Value)
    self.LegitStartDelay = math.clamp(tonumber(Value) or 1.5, 1.5, 5)
    Genv._MidiLegitStartDelay = self.LegitStartDelay
    return self.LegitStartDelay
end

function Controller:SetLegitHumanizedTiming(Value)
    self.LegitHumanizedTiming = Value == true
    Genv._MidiLegitHumanizedTiming = self.LegitHumanizedTiming
    return self.LegitHumanizedTiming
end

function Controller:SetLegitTimingVariation(Value)
    self.LegitTimingVariation = math.clamp(tonumber(Value) or 0, 0, 0.1)
    Genv._MidiLegitTimingVariation = self.LegitTimingVariation
    return self.LegitTimingVariation
end

function Controller:PlayBlatant()
    local CurrentSong = self.CurrentSong
    if not CurrentSong then
        return false
    end

    self.PlayToken += 1
    self.IsStarting = false

    if self.RestartOnPlay and CurrentSong.TimeLength > 0 and CurrentSong.TimePosition >= CurrentSong.TimeLength then
        CurrentSong:JumpTo(0)
    end

    CurrentSong:Play()
    self:Update()
    return true
end

function Controller:PlayLegit()
    local CurrentSong = self.CurrentSong
    if not CurrentSong then
        return false
    end

    if CurrentSong.IsAudio then
        return self:PlayBlatant()
    end

    if CurrentSong.IsPlaying or self.IsStarting then
        return true
    end

    self.PlayToken += 1
    local Token = self.PlayToken
    self.IsStarting = true
    self:Update()

    task.delay(self.LegitStartDelay, function()
        if self.PlayToken ~= Token or self.CurrentSong ~= CurrentSong or not self.IsStarting then
            return
        end

        self.IsStarting = false

        if self.RestartOnPlay and CurrentSong.TimeLength > 0 and CurrentSong.TimePosition >= CurrentSong.TimeLength then
            CurrentSong:JumpTo(0)
        end

        CurrentSong:Play()
        self:Update()
    end)

    return true
end

function Controller:PlayCurrentSong()
    if self.ModeType == "Legit" then
        return self:PlayLegit()
    end

    return self:PlayBlatant()
end

function Controller:TogglePlayback()
    local CurrentSong = self.CurrentSong
    if not CurrentSong then
        return false
    end

    if self.IsStarting then
        self.PlayToken += 1
        self.IsStarting = false
        self:Update()
        return false
    end

    if CurrentSong.IsPlaying then
        CurrentSong:Pause()
        self:Update()
        return false
    end

    return self:PlayCurrentSong()
end

function Controller:Stop()
    self.PlayToken += 1
    self.IsStarting = false

    if self.CurrentSong then
        self.CurrentSong:Stop()
    end

    self:Update()
end

return Controller