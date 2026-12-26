local Song = {}
Song.__index = Song
Song.Speed = 1
Song.MissPercent = 0

local MIDI = require(script.Parent.MIDI)
local Input = require(script.Parent.Input)
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local Genv = (getgenv and getgenv()) or _G

Genv.rightNotePitches = {}
Genv.leftNotePitches = {}

local AudioSong = {}

AudioSong.__index = function(Self, Key)
    local Audio = rawget(Self, "Audio")
    if Key == "TimePosition" then
        return Audio.TimePosition
    elseif Key == "TimeLength" then
        return Audio.TimeLength
    elseif Key == "IsPlaying" then
        return Audio.IsPlaying
    elseif Key == "Speed" then
        return Audio.PlaybackSpeed
    end
    return AudioSong[Key]
end

AudioSong.__newindex = function(Self, Key, Value)
    local Audio = rawget(Self, "Audio")
    if Key == "TimePosition" then
        pcall(function()
            Audio.TimePosition = Value
        end)
    elseif Key == "Speed" then
        pcall(function()
            Audio.PlaybackSpeed = math.clamp(tonumber(Value) or 1, 0.05, 2)
        end)
    else
        rawset(Self, Key, Value)
    end
end

local function GetAssetId(FilePath)
    local Environment = _G
    if type(getgenv) == "function" then
        local Success, Result = pcall(getgenv)
        if Success and type(Result) == "table" then
            Environment = Result
        end
    end

    for _, Name in ipairs({ "getcustomasset", "getsynasset", "getasset" }) do
        local AssetFunction = Environment[Name] or _G[Name]
        if type(AssetFunction) == "function" then
            local Success, AssetId = pcall(AssetFunction, FilePath)
            if Success and type(AssetId) == "string" and AssetId ~= "" then
                return AssetId
            end
        end
    end

    error("This executor cannot load local MP3 assets. It must support getcustomasset, getsynasset, or getasset.")
end

local function GetTimeLength(Score)
    local Length = 0
    for Index, Track in ipairs(Score) do
        if Index > 1 and Track[#Track] then
            Length = math.max(Length, Track[#Track][2] or 0)
        end
    end
    return Length
end

local function Chance(Percent)
    return math.random(1, 100) <= Percent
end

local function CreateAudioSong(FilePath)
    local FileName = FilePath:match("([^/^\\]+)$") or FilePath
    local Name = FileName:gsub("%.[Mm][Ii][Dd][Ii]%.[Mm][Pp]3$", ""):gsub("%.[Mm][Pp]3$", "")
    local AssetId = GetAssetId(FilePath)
    local Audio = Instance.new("Sound")

    Audio.Name = "MIDIV14Audio"
    Audio.SoundId = AssetId
    Audio.Volume = 1
    Audio.Looped = Genv._MidiLoopEnabled == true
    Audio.PlaybackSpeed = 1
    Audio.Parent = SoundService

    task.spawn(function()
        pcall(function()
            ContentProvider:PreloadAsync({ Audio })
        end)
    end)

    return setmetatable({
        Name = Name,
        Path = FilePath,
        Audio = Audio,
        IsAudio = true,
        Timebase = 1,
        MissPercent = 0,
    }, AudioSong)
end

function AudioSong:Play()
    self.Audio:Play()
end

function AudioSong:Pause()
    self.Audio:Pause()
end

function AudioSong:Stop()
    self.Audio:Stop()
    self.TimePosition = 0
end

function AudioSong:JumpTo(TimePosition)
    self.TimePosition = TimePosition
end

function AudioSong:Destroy()
    self:Stop()
    self.Audio:Destroy()
end

function Song.New(FilePath)
    local LowerPath = FilePath:lower()
    if LowerPath:match("%.mp3$") then
        return CreateAudioSong(FilePath)
    end
    if not LowerPath:match("%.mid$") and not LowerPath:match("%.midi$") then
        error("Unsupported file type. Use .mid, .midi, .mp3, or .midi.mp3.")
    end

    local RawMidi = readfile(FilePath)
    local Score = MIDI.midi2score(RawMidi)
    local FileName = FilePath:match("([^/^\\]+)$") or FilePath
    local Name = FileName:gsub("%.[Mm][Ii][Dd][Ii]$", ""):gsub("%.[Mm][Ii][Dd]$", "")

    local Self = setmetatable({
        Name = Name,
        Path = FilePath,
        TimePosition = 0,
        TimeLength = 0,
        Timebase = Score[1],
        IsPlaying = false,
        IsAudio = false,
        Speed = 1,
        MissPercent = 0,
        _score = Score,
        _usPerBeat = 0,
        _lastTimePosition = 0,
        _length = GetTimeLength(Score),
        _updateConnection = nil,
    }, Song)

    Self.TimeLength = Self._length / Self.Timebase
    return Self
end

function Song:Update(TimePosition, LastTimePosition)
    Genv.rightNotePitches = {}
    Genv.leftNotePitches = {}

    for Index, Track in next, self._score, 1 do
        local Hand = Index % 4
        for _, Event in ipairs(Track) do
            if Event[1] == "note" then
                local Pitch = Event[5]
                if Hand == 2 then
                    Genv.rightNotePitches[Pitch] = true
                elseif Hand == 3 then
                    Genv.leftNotePitches[Pitch] = true
                end
            end

            local EventTime = Event[2] / self.Timebase
            if TimePosition >= EventTime and LastTimePosition <= EventTime then
                self:_Parse(Event)
            end
        end
    end
end

function Song:Step(DeltaTime)
    self._lastTimePosition = self.TimePosition
    if self._usPerBeat ~= 0 then
        self.TimePosition += (DeltaTime / (self._usPerBeat / 1000000)) * self.Speed
    else
        self.TimePosition += DeltaTime * self.Speed
    end
end

function Song:JumpTo(TimePosition)
    self.TimePosition = TimePosition
    self._lastTimePosition = TimePosition
end

function Song:Play()
    if self.IsPlaying then
        return
    end

    self._playGeneration = (self._playGeneration or 0) + 1
    self._updateConnection = RunService.RenderStepped:Connect(function(DeltaTime)
        self:Update(self.TimePosition, self._lastTimePosition)
        self:Step(DeltaTime)
        if self.TimePosition >= self.TimeLength then
            if Genv._MidiLoopEnabled then
                self:JumpTo(0)
            else
                self:Pause()
            end
        end
    end)
    self:Update(0, 0)
    self.IsPlaying = true
end

function Song:Stop()
    self._playGeneration = (self._playGeneration or 0) + 1

    if self._updateConnection then
        self._updateConnection:Disconnect()
        self._updateConnection = nil
    end
    self.IsPlaying = false
    self._lastTimePosition = 0
    self.TimePosition = 0
end

function Song:Pause()
    self._playGeneration = (self._playGeneration or 0) + 1

    if self._updateConnection then
        self._updateConnection:Disconnect()
        self._updateConnection = nil
    end
    self.IsPlaying = false
end

local function DispatchNote(Self, Pitch, Duration)
    local Delay = 0

    if Genv._MidiModeType == "Legit" and Genv._MidiLegitHumanizedTiming == true then
        local MaxDelay = math.clamp(tonumber(Genv._MidiLegitTimingVariation) or 0, 0, 0.1)
        if MaxDelay > 0 then
            Delay = math.random() * MaxDelay
        end
    end

    if Delay > 0 then
        local Generation = Self._playGeneration
        task.delay(Delay, function()
            if Self.IsPlaying and Self._playGeneration == Generation then
                Input.Hold(Pitch, Duration)
            end
        end)
    else
        Input.Hold(Pitch, Duration)
    end
end

function Song:_Parse(Event)
    local EventName = Event[1]
    if EventName == "set_tempo" then
        self._usPerBeat = Event[3]
    elseif EventName == "song_position" then
        self.TimePosition = Event[3] / self.Timebase
    elseif EventName == "note" then
        if self.MissPercent > 0 then
            task.spawn(function()
                local MissOne = Chance(self.MissPercent)
                local MissTwo = Chance(self.MissPercent)
                local MissThree = Chance(self.MissPercent)
                if MissOne then
                    task.wait(math.random(1, 5) / 10)
                end
                if not MissThree then
                    local Pitch = not MissTwo and Event[5] or Event[5] - 1
                    DispatchNote(self, Pitch, Event[3] / self.Timebase)
                end
            end)
        else
            DispatchNote(self, Event[5], Event[3] / self.Timebase)
        end
    end
end

function Song.FromTitle(MidiTitle)
    return Song.New("MIDIV1.4/midi/" .. MidiTitle .. ".mid")
end

function Song:Destroy()
    self:Stop()
end

return Song