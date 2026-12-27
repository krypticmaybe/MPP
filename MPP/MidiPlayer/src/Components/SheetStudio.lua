local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local AssetLoader = require(MidiPlayer.AssetLoader)
local Song = require(MidiPlayer.Song)
local Sidebar = require(MidiPlayer.Components.Sidebar)

local SheetStudio = {}
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")

local MidiDirectory = "MPP/Midi"
local SheetDirectory = "MPP/SheetHistory"
local BackTexture = "rbxassetid://111290129018455"
local TypingSoundId = "rbxassetid://115037290162561"
local SpriteFrameSize = 128
local White = Color3.fromRGB(245, 245, 245)
local MainColor = Color3.fromRGB(38, 38, 38)
local PanelColor = Color3.fromRGB(38, 38, 38)
local ControlColor = Color3.fromRGB(48, 48, 48)
local BorderColor = Color3.fromRGB(82, 82, 82)
local MutedColor = Color3.fromRGB(166, 166, 166)

local Animations = {
    Idle = {
        TextureId = "rbxassetid://109881989073385",
        Columns = 16,
        Rows = 1,
        FrameCount = 16,
        FPS = 10,
        Loop = true
    },
    Typing = {
        TextureId = "rbxassetid://94936584883331",
        Columns = 13,
        Rows = 13,
        FrameCount = 159,
        LastRowFrameCount = 3,
        FPS = 12,
        Loop = true
    },
    HeadPat = {
        TextureId = "rbxassetid://15177906857",
        Columns = 5,
        Rows = 10,
        FrameCount = 49,
        LastRowFrameCount = 4,
        FPS = 13,
        Loop = false
    }
}

local PitchMap = {
    [0] = {"C", 0, "C"},
    [1] = {"C", 1, "C"},
    [2] = {"D", 0, "D"},
    [3] = {"E", -1, "E"},
    [4] = {"E", 0, "E"},
    [5] = {"F", 0, "F"},
    [6] = {"F", 1, "F"},
    [7] = {"G", 0, "G"},
    [8] = {"A", -1, "A"},
    [9] = {"A", 0, "A"},
    [10] = {"B", -1, "B"},
    [11] = {"B", 0, "B"}
}

local LetterSteps = {
    C = 0,
    D = 1,
    E = 2,
    F = 3,
    G = 4,
    A = 5,
    B = 6
}

local function Make(ClassName, Properties, Parent)
    local Object = Instance.new(ClassName)
    for Property, Value in pairs(Properties or {}) do
        Object[Property] = Value
    end
    Object.Parent = Parent
    return Object
end

local function MakeLabel(Parent, Text, Position, Size, TextSize, Alignment)
    return Make("TextLabel", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Position = Position,
        Size = Size,
        Font = Enum.Font.Gotham,
        Text = Text,
        TextColor3 = White,
        TextSize = TextSize or 13,
        TextXAlignment = Alignment or Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center
    }, Parent)
end

local function MakeButton(Parent, Name, Text, Position, Size)
    return Make("TextButton", {
        Name = Name,
        Position = Position,
        Size = Size,
        AutoButtonColor = true,
        BackgroundColor3 = ControlColor,
        BorderColor3 = BorderColor,
        BorderSizePixel = 1,
        Font = Enum.Font.GothamMedium,
        Text = Text,
        TextColor3 = White,
        TextSize = 12
    }, Parent)
end

local function MakeScrollFrame(Parent, Name, Position, Size)
    local Scroll = Make("ScrollingFrame", {
        Name = Name,
        Position = Position,
        Size = Size,
        BackgroundColor3 = PanelColor,
        BackgroundTransparency = 0,
        BorderColor3 = BorderColor,
        BorderSizePixel = 1,
        ScrollBarImageColor3 = Color3.fromRGB(170, 170, 170),
        ScrollBarThickness = 5,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.None,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        Active = true
    }, Parent)
    return Scroll
end

local function FileName(Path)
    return tostring(Path):match("([^/\\]+)$") or tostring(Path)
end

local function DisplayName(Path)
    local Name = FileName(Path)
    Name = Name:gsub("%.[Mm][Ii][Dd][Ii]$", "")
    Name = Name:gsub("%.[Mm][Ii][Dd]$", "")
    return Name
end

local function IsMidiFile(Path)
    local Lower = FileName(Path):lower()
    return Lower:match("%.mid$") ~= nil or Lower:match("%.midi$") ~= nil
end

local function EnsureSheetFolder()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        if not isfolder(SheetDirectory) then
            makefolder(SheetDirectory)
        end
    end
end

local function GetMidiFiles()
    local Result = {}
    local Seen = {}
    local function AddPath(Path)
        if type(Path) ~= "string" or not IsMidiFile(Path) then
            return
        end
        local Key = Path:gsub("\\", "/"):lower()
        if not Seen[Key] then
            Seen[Key] = true
            Result[#Result + 1] = Path
        end
    end

    local Success, Files = pcall(function()
        return Sidebar:GetMidiFiles()
    end)
    if Success and type(Files) == "table" then
        for _, Path in ipairs(Files) do
            AddPath(Path)
        end
    end

    local Environment = _G
    if type(getgenv) == "function" then
        local EnvironmentSuccess, Found = pcall(getgenv)
        if EnvironmentSuccess and type(Found) == "table" then
            Environment = Found
        end
    end
    local ListFilesFunction = Environment.listfiles or listfiles
    local IsFolderFunction = Environment.isfolder or isfolder
    if type(ListFilesFunction) == "function" then
        local Directories = {
            MidiDirectory,
            MidiDirectory:gsub("/", "\\"),
            "midi"
        }
        local VisitedFolders = {}
        local function ScanFolder(FolderPath, Depth)
            if Depth > 3 then
                return
            end
            local FolderKey = tostring(FolderPath):gsub("\\", "/"):lower()
            if VisitedFolders[FolderKey] then
                return
            end
            VisitedFolders[FolderKey] = true
            local ListSuccess, Entries = pcall(ListFilesFunction, FolderPath)
            if not ListSuccess or type(Entries) ~= "table" then
                return
            end
            for _, EntryPath in ipairs(Entries) do
                if type(EntryPath) == "string" then
                    if IsMidiFile(EntryPath) then
                        AddPath(EntryPath)
                    elseif type(IsFolderFunction) == "function" then
                        local FolderSuccess, IsFolder = pcall(IsFolderFunction, EntryPath)
                        if FolderSuccess and IsFolder then
                            ScanFolder(EntryPath, Depth + 1)
                        end
                    end
                end
            end
        end
        for _, Directory in ipairs(Directories) do
            ScanFolder(Directory, 0)
        end
    end

    table.sort(Result, function(Left, Right)
        return FileName(Left):lower() < FileName(Right):lower()
    end)
    return Result
end

local function GetHistoryFiles()
    EnsureSheetFolder()
    if type(listfiles) ~= "function" then
        return {}
    end
    local Success, Files = pcall(listfiles, SheetDirectory)
    if not Success or type(Files) ~= "table" then
        return {}
    end
    local Result = {}
    for _, Path in ipairs(Files) do
        if type(Path) == "string" and Path:lower():match("%.json$") then
            local ReadSuccess, Raw = pcall(readfile, Path)
            if ReadSuccess and type(Raw) == "string" then
                local DecodeSuccess, Record = pcall(function()
                    return HttpService:JSONDecode(Raw)
                end)
                if DecodeSuccess and type(Record) == "table" and type(Record.Notes) == "table" then
                    Record.JsonPath = Path
                    Record.XmlPath = Path:gsub("%.json$", ".musicxml")
                    Result[#Result + 1] = Record
                end
            end
        end
    end
    table.sort(Result, function(Left, Right)
        return (tonumber(Left.Created) or 0) > (tonumber(Right.Created) or 0)
    end)
    return Result
end

local function XmlEscape(Value)
    local Text = tostring(Value or "")
    Text = Text:gsub("&", "&amp;")
    Text = Text:gsub("<", "&lt;")
    Text = Text:gsub(">", "&gt;")
    Text = Text:gsub('"', "&quot;")
    Text = Text:gsub("'", "&apos;")
    return Text
end

local function MakeSafeName(Value)
    local Name = tostring(Value or "MIDI Sheet")
    Name = Name:gsub("%.[Mm][Ii][Dd][Ii]$", "")
    Name = Name:gsub("%.[Mm][Ii][Dd]$", "")
    Name = Name:gsub("[^%w_%-]", "_")
    Name = Name:gsub("_+", "_")
    Name = Name:gsub("^_+", ""):gsub("_+$", "")
    Name = Name:sub(1, 48)
    if Name == "" then
        Name = "MIDI_Sheet"
    end
    return Name
end

local function GetDurationType(Duration, TicksPerBeat)
    local QuarterCount = math.max(0.0625, Duration / math.max(1, TicksPerBeat))
    local Choices = {
        {4, "whole"},
        {2, "half"},
        {1, "quarter"},
        {0.5, "eighth"},
        {0.25, "16th"},
        {0.125, "32nd"},
        {0.0625, "64th"}
    }
    local Best = Choices[1][2]
    local Difference = math.huge
    for _, Choice in ipairs(Choices) do
        local CurrentDifference = math.abs(QuarterCount - Choice[1])
        if CurrentDifference < Difference then
            Difference = CurrentDifference
            Best = Choice[2]
        end
    end
    return Best
end

local function GetPitchInfo(Pitch)
    local SafePitch = math.clamp(math.floor(tonumber(Pitch) or 60), 0, 127)
    local PitchClass = SafePitch % 12
    local Octave = math.floor(SafePitch / 12) - 1
    local Info = PitchMap[PitchClass]
    return Info[1], Info[2], Octave, Info[3]
end

local function CreateMusicXml(Name, TicksPerBeat, BeatsPerBar, BeatType, Notes, TrackCount, MeasureCount)
    local Output = {}
    local TicksPerMeasure = math.max(1, math.floor(TicksPerBeat * BeatsPerBar * 4 / BeatType + 0.5))
    local ByTrackMeasure = {}

    for TrackIndex = 1, TrackCount do
        ByTrackMeasure[TrackIndex] = {}
    end

    for _, Note in ipairs(Notes) do
        local OriginalStart = math.max(0, tonumber(Note.Time) or 0)
        local OriginalEnd = OriginalStart + math.max(1, tonumber(Note.Duration) or 1)
        local FragmentStart = OriginalStart
        while FragmentStart < OriginalEnd do
            local MeasureIndex = math.floor(FragmentStart / TicksPerMeasure)
            local MeasureEnd = (MeasureIndex + 1) * TicksPerMeasure
            local FragmentEnd = math.min(OriginalEnd, MeasureEnd)
            local TrackIndex = math.clamp(tonumber(Note.Track) or 1, 1, TrackCount)
            local TrackTable = ByTrackMeasure[TrackIndex]
            TrackTable[MeasureIndex] = TrackTable[MeasureIndex] or {}
            TrackTable[MeasureIndex][#TrackTable[MeasureIndex] + 1] = {
                Position = FragmentStart - MeasureIndex * TicksPerMeasure,
                Duration = math.max(1, FragmentEnd - FragmentStart),
                Pitch = Note.Pitch,
                Velocity = Note.Velocity,
                TieStart = FragmentEnd < OriginalEnd,
                TieStop = FragmentStart > OriginalStart
            }
            FragmentStart = FragmentEnd
        end
    end

    Output[#Output + 1] = '<?xml version="1.0" encoding="UTF-8"?>'
    Output[#Output + 1] = '<score-partwise version="4.0">'
    Output[#Output + 1] = "<work><work-title>" .. XmlEscape(Name) .. "</work-title></work>"
    Output[#Output + 1] = "<identification><encoding><software>MIDI Player Sheet Converter</software></encoding></identification>"
    Output[#Output + 1] = "<part-list>"

    for TrackIndex = 1, TrackCount do
        Output[#Output + 1] = '<score-part id="P' .. TrackIndex .. '"><part-name>' .. XmlEscape("MIDI Track " .. TrackIndex) .. "</part-name></score-part>"
    end

    Output[#Output + 1] = "</part-list>"

    for TrackIndex = 1, TrackCount do
        Output[#Output + 1] = '<part id="P' .. TrackIndex .. '">'
        local TrackMeasures = ByTrackMeasure[TrackIndex]

        for MeasureIndex = 0, MeasureCount - 1 do
            Output[#Output + 1] = '<measure number="' .. (MeasureIndex + 1) .. '">'

            if MeasureIndex == 0 then
                Output[#Output + 1] = "<attributes>"
                Output[#Output + 1] = "<divisions>" .. math.max(1, TicksPerBeat) .. "</divisions>"
                Output[#Output + 1] = "<time><beats>" .. BeatsPerBar .. "</beats><beat-type>" .. BeatType .. "</beat-type></time>"
                Output[#Output + 1] = "<clef><sign>G</sign><line>2</line></clef>"
                Output[#Output + 1] = "</attributes>"
            end

            local MeasureNotes = TrackMeasures[MeasureIndex] or {}
            table.sort(MeasureNotes, function(Left, Right)
                if Left.Position == Right.Position then
                    return Left.Pitch < Right.Pitch
                end
                return Left.Position < Right.Position
            end)

            local Cursor = 0
            local Index = 1
            while Index <= #MeasureNotes do
                local GroupStart = MeasureNotes[Index].Position
                local Group = {}
                while Index <= #MeasureNotes and MeasureNotes[Index].Position == GroupStart do
                    Group[#Group + 1] = MeasureNotes[Index]
                    Index = Index + 1
                end

                if GroupStart > Cursor then
                    Output[#Output + 1] = "<forward><duration>" .. (GroupStart - Cursor) .. "</duration></forward>"
                elseif GroupStart < Cursor then
                    Output[#Output + 1] = "<backup><duration>" .. (Cursor - GroupStart) .. "</duration></backup>"
                end

                local GroupDuration = 1
                for GroupIndex, Note in ipairs(Group) do
                    local Step, Alter, Octave = GetPitchInfo(Note.Pitch)
                    local Duration = math.max(1, tonumber(Note.Duration) or 1)
                    GroupDuration = math.max(GroupDuration, Duration)
                    Output[#Output + 1] = "<note>"
                    if GroupIndex > 1 then
                        Output[#Output + 1] = "<chord/>"
                    end
                    Output[#Output + 1] = "<pitch><step>" .. Step .. "</step>"
                    if Alter ~= 0 then
                        Output[#Output + 1] = "<alter>" .. Alter .. "</alter>"
                    end
                    Output[#Output + 1] = "<octave>" .. Octave .. "</octave></pitch>"
                    Output[#Output + 1] = "<duration>" .. Duration .. "</duration>"
                    Output[#Output + 1] = "<voice>1</voice>"
                    Output[#Output + 1] = "<type>" .. GetDurationType(Duration, TicksPerBeat) .. "</type>"
                    if Note.TieStop then
                        Output[#Output + 1] = '<tie type="stop"/>'
                    end
                    if Note.TieStart then
                        Output[#Output + 1] = '<tie type="start"/>'
                    end
                    if Note.TieStop or Note.TieStart then
                        Output[#Output + 1] = "<notations>"
                        if Note.TieStop then
                            Output[#Output + 1] = '<tied type="stop"/>'
                        end
                        if Note.TieStart then
                            Output[#Output + 1] = '<tied type="start"/>'
                        end
                        Output[#Output + 1] = "</notations>"
                    end
                    Output[#Output + 1] = "</note>"
                end
                Cursor = GroupStart + GroupDuration
            end

            Output[#Output + 1] = "</measure>"
            if MeasureIndex % 8 == 0 then
                task.wait()
            end
        end

        Output[#Output + 1] = "</part>"
    end

    Output[#Output + 1] = "</score-partwise>"
    return table.concat(Output, "\n")
end

local function ConvertMidi(FilePath)
    local MidiSong = Song.New(FilePath)
    if MidiSong.IsAudio then
        MidiSong:Destroy()
        error("Audio files cannot be converted. Choose a .mid or .midi file.")
    end

    local Score = MidiSong._score
    local TicksPerBeat = math.max(1, tonumber(Score[1]) or 480)
    local BeatsPerBar = 4
    local BeatType = 4
    local Notes = {}
    local TrackCount = math.max(1, #Score - 1)
    local MaximumEnd = 0

    local EventCounter = 0
    for TrackIndex = 2, #Score do
        local Track = Score[TrackIndex]
        for _, Event in ipairs(Track) do
            EventCounter = EventCounter + 1
            if EventCounter % 750 == 0 then
                task.wait()
            end
            if Event[1] == "time_signature" then
                local Numerator = tonumber(Event[3])
                local DenominatorPower = tonumber(Event[4])
                if Numerator and Numerator > 0 and DenominatorPower and DenominatorPower >= 0 and DenominatorPower <= 5 then
                    BeatsPerBar = Numerator
                    BeatType = 2 ^ DenominatorPower
                end
            elseif Event[1] == "note" then
                local StartTime = math.max(0, tonumber(Event[2]) or 0)
                local Duration = math.max(1, tonumber(Event[3]) or 1)
                local Pitch = math.clamp(math.floor(tonumber(Event[5]) or 60), 0, 127)
                local Velocity = math.clamp(math.floor(tonumber(Event[6]) or 96), 0, 127)
                Notes[#Notes + 1] = {
                    Time = StartTime,
                    Duration = Duration,
                    Pitch = Pitch,
                    Velocity = Velocity,
                    Track = TrackIndex - 1
                }
                MaximumEnd = math.max(MaximumEnd, StartTime + Duration)
            end
        end
    end

    table.sort(Notes, function(Left, Right)
        if Left.Time == Right.Time then
            if Left.Pitch == Right.Pitch then
                return Left.Track < Right.Track
            end
            return Left.Pitch < Right.Pitch
        end
        return Left.Time < Right.Time
    end)

    MidiSong:Destroy()

    if #Notes == 0 then
        error("No note events were found in this MIDI file.")
    end

    local TicksPerMeasure = math.max(1, math.floor(TicksPerBeat * BeatsPerBar * 4 / BeatType + 0.5))
    local MeasureCount = math.max(1, math.ceil(MaximumEnd / TicksPerMeasure))
    local Name = DisplayName(FilePath)
    local Created = os.time()
    EnsureSheetFolder()
    local BaseName = MakeSafeName(Name) .. "_" .. tostring(Created)
    local BasePath = SheetDirectory .. "/" .. BaseName
    local Suffix = 1

    while isfile(BasePath .. ".json") or isfile(BasePath .. ".musicxml") do
        BasePath = SheetDirectory .. "/" .. MakeSafeName(Name) .. "_" .. tostring(Created) .. "_" .. tostring(Suffix)
        Suffix = Suffix + 1
    end

    local Record = {
        Name = Name,
        Source = FileName(FilePath),
        Created = Created,
        Ticks = TicksPerBeat,
        BeatsPerBar = BeatsPerBar,
        BeatType = BeatType,
        MeasureTicks = TicksPerMeasure,
        MeasureCount = MeasureCount,
        TrackCount = TrackCount,
        Notes = Notes
    }

    local MusicXml = CreateMusicXml(Name, TicksPerBeat, BeatsPerBar, BeatType, Notes, TrackCount, MeasureCount)
    local JsonSuccess, JsonData = pcall(function()
        return HttpService:JSONEncode(Record)
    end)
    if not JsonSuccess then
        error("Could not encode the sheet data: " .. tostring(JsonData))
    end

    EnsureSheetFolder()
    writefile(BasePath .. ".musicxml", MusicXml)
    writefile(BasePath .. ".json", JsonData)
    Record.JsonPath = BasePath .. ".json"
    Record.XmlPath = BasePath .. ".musicxml"
    return Record
end

function SheetStudio:Init(Frame, Gui)
    local ThemeFrame = Frame:FindFirstChild("Main")
    if not ThemeFrame or not ThemeFrame:IsA("GuiObject") or ThemeFrame.BackgroundTransparency >= 1 then
        ThemeFrame = Frame
    end
    MainColor = ThemeFrame.BackgroundColor3
    PanelColor = ThemeFrame.BackgroundColor3
    BorderColor = ThemeFrame.BorderColor3
    ControlColor = MainColor
    local Handle = Frame:FindFirstChild("Handle")
    if Handle and Handle:IsA("GuiObject") and Handle.BackgroundTransparency < 1 then
        ControlColor = Handle.BackgroundColor3
    end
    for _, Descendant in ipairs(Frame:GetDescendants()) do
        if (Descendant:IsA("TextLabel") or Descendant:IsA("TextButton")) and Descendant.Text ~= "" then
            White = Descendant.TextColor3
            break
        end
    end
    self.Frame = Frame
    self.Gui = Gui
    self.Overlay = nil
    self.Busy = false
    self.SelectedMidi = nil
    self.LatestRecord = nil
    self.AnimationToken = 0
    self.DialogueToken = 0
    self.CurrentView = nil
    self.TypingSound = Instance.new("Sound")
    self.TypingSound.Name = "MIDIV14SheetTyping"
    self.TypingSound.SoundId = TypingSoundId
    self.TypingSound.Volume = 0.12
    self.TypingSound.Looped = false
    self.TypingSound.Parent = SoundService

    task.spawn(function()
        pcall(function()
            ContentProvider:PreloadAsync({self.TypingSound})
        end)
    end)

    self:_CreateTopBar()
    self:_CreateOverlay()
end

function SheetStudio:_CreateTopBar()
    local Frame = self.Frame
    local TopBar = Make("Frame", {
        Name = "MIDIV14SheetActions",
        BackgroundColor3 = MainColor,
        BorderColor3 = BorderColor,
        BorderSizePixel = 1,
        ClipsDescendants = true,
        ZIndex = 150,
        Visible = true
    }, self.Gui)

    local TurnButton = MakeButton(TopBar, "TurnMidiIntoSheet", "Turn Midi into Sheet", UDim2.fromScale(0, 0), UDim2.fromScale(0.5, 1))
    local HistoryButton = MakeButton(TopBar, "SheetHistory", "Sheet History", UDim2.fromScale(0.5, 0), UDim2.fromScale(0.5, 1))
    TurnButton.BackgroundColor3 = ControlColor
    HistoryButton.BackgroundColor3 = ControlColor
    TurnButton.TextSize = 10
    HistoryButton.TextSize = 10
    TurnButton.ZIndex = 151
    HistoryButton.ZIndex = 151

    TurnButton.Activated:Connect(function()
        self:Open("Midi")
    end)

    HistoryButton.Activated:Connect(function()
        self:Open("History")
    end)

    local function UpdatePosition()
        if not Frame.Parent or not TopBar.Parent then
            return
        end
        local AbsolutePosition = Frame.AbsolutePosition
        local AbsoluteSize = Frame.AbsoluteSize
        TopBar.Position = UDim2.fromOffset(AbsolutePosition.X, math.max(2, AbsolutePosition.Y - 20))
        TopBar.Size = UDim2.fromOffset(AbsoluteSize.X, 20)
        TopBar.Visible = Frame.Visible
    end

    Frame:GetPropertyChangedSignal("AbsolutePosition"):Connect(UpdatePosition)
    Frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdatePosition)
    Frame:GetPropertyChangedSignal("Visible"):Connect(UpdatePosition)
    task.defer(UpdatePosition)
    self.TopBar = TopBar
end

function SheetStudio:_CreateOverlay()
    local Viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
    local Overlay = Make("Frame", {
        Name = "MIDIV14SheetStudio",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 200
    }, self.Gui)

    local Shade = Make("TextButton", {
        Name = "Shade",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.32,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 200
    }, Overlay)

    local PanelWidth = math.min(650, math.max(280, Viewport.X - 26))
    local PanelHeight = math.min(560, math.max(320, Viewport.Y - 38))
    local Panel = Make("Frame", {
        Name = "Panel",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(PanelWidth, PanelHeight),
        BackgroundColor3 = PanelColor,
        BorderColor3 = BorderColor,
        BorderSizePixel = 1,
        ClipsDescendants = true,
        ZIndex = 201
    }, Overlay)

    local Header = Make("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, 38),
        BackgroundColor3 = ControlColor,
        BorderSizePixel = 0,
        ZIndex = 202
    }, Panel)

    local BackButton = Make("ImageButton", {
        Name = "Back",
        Position = UDim2.fromOffset(8, 6),
        Size = UDim2.fromOffset(25, 25),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Image = BackTexture,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 203
    }, Header)

    AssetLoader:Bind(BackButton, "Image", BackTexture)

    local Title = MakeLabel(Header, "Turn MIDI into Sheet", UDim2.fromOffset(43, 0), UDim2.new(1, -86, 1, 0), 13)
    Title.Font = Enum.Font.GothamMedium
    Title.ZIndex = 203

    local CloseButton = MakeButton(Header, "Close", "×", UDim2.new(1, -34, 0, 3), UDim2.fromOffset(30, 30))
    CloseButton.BackgroundTransparency = 1
    CloseButton.BorderSizePixel = 0
    CloseButton.TextSize = 20
    CloseButton.ZIndex = 203

    local Body = Make("Frame", {
        Name = "Body",
        Position = UDim2.fromOffset(0, 38),
        Size = UDim2.new(1, 0, 1, -38),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 202
    }, Panel)

    BackButton.Activated:Connect(function()
        self:GoBack()
    end)

    CloseButton.Activated:Connect(function()
        self:Close()
    end)

    Shade.Activated:Connect(function()
        self:Close()
    end)

    self.Overlay = Overlay
    self.Panel = Panel
    self.Body = Body
    self.Title = Title
    self.BackButton = BackButton
    self.CloseButton = CloseButton
    self.CharacterViewport = nil
    self.CharacterSheet = nil
    self.Speech = nil
    self.DialogueButtons = nil
    self.CurrentRecord = nil
end

function SheetStudio:_SetPanelSize()
    local Viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
    local PanelWidth = math.min(650, math.max(280, Viewport.X - 26))
    local PanelHeight = math.min(560, math.max(320, Viewport.Y - 38))
    self.Panel.Size = UDim2.fromOffset(PanelWidth, PanelHeight)
end

function SheetStudio:Open(Page)
    if self.Busy then
        return
    end
    self:_SetPanelSize()
    self.Overlay.Visible = true
    self.CurrentView = Page
    self.CurrentRecord = nil
    self.BackButton.Visible = true
    if Page == "History" then
        self:_BuildHistoryList()
    else
        self:_BuildMidiList()
    end
end

function SheetStudio:Close()
    self.DialogueToken = self.DialogueToken + 1
    self.AnimationToken = self.AnimationToken + 1
    pcall(function()
        self.TypingSound:Stop()
        self.TypingSound.TimePosition = 0
    end)
    self.Overlay.Visible = false
    self.CurrentView = nil
end

function SheetStudio:GoBack()
    if self.Busy then
        return
    end
    if self.CurrentView == "SheetDetail" then
        self:_BuildHistoryList()
    elseif self.CurrentView == "Confirm" or self.CurrentView == "Done" or self.CurrentView == "Error" then
        self:_BuildMidiList()
    else
        self:Close()
    end
end

function SheetStudio:_ClearBody()
    self.DialogueToken = self.DialogueToken + 1
    self.AnimationToken = self.AnimationToken + 1
    pcall(function()
        self.TypingSound:Stop()
        self.TypingSound.TimePosition = 0
    end)
    for _, Child in ipairs(self.Body:GetChildren()) do
        Child:Destroy()
    end
    self.CharacterViewport = nil
    self.CharacterSheet = nil
    self.Speech = nil
    self.DialogueButtons = nil
end

function SheetStudio:_BuildMidiList()
    self:_ClearBody()
    self.CurrentView = "Midi"
    self.Title.Text = "Turn MIDI into Sheet"
    self.BackButton.Visible = true

    local Heading = MakeLabel(self.Body, "Choose a MIDI file to convert", UDim2.fromOffset(14, 7), UDim2.new(1, -28, 0, 23), 13)
    Heading.Font = Enum.Font.GothamMedium

    local Search = Make("TextBox", {
        Name = "MidiSearch",
        Position = UDim2.fromOffset(14, 36),
        Size = UDim2.new(1, -28, 0, 32),
        BackgroundColor3 = PanelColor,
        BorderColor3 = BorderColor,
        BorderSizePixel = 1,
        ClearTextOnFocus = false,
        Font = Enum.Font.Gotham,
        PlaceholderText = "Search MIDI files...",
        PlaceholderColor3 = MutedColor,
        Text = "",
        TextColor3 = White,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left
    }, self.Body)
    Make("UIPadding", {
        PaddingLeft = UDim.new(0, 9),
        PaddingRight = UDim.new(0, 8)
    }, Search)

    local Scroll = MakeScrollFrame(self.Body, "MidiFiles", UDim2.fromOffset(14, 77), UDim2.new(1, -28, 1, -92))
    local Layout = Make("UIListLayout", {
        Padding = UDim.new(0, 3),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, Scroll)
    Make("UIPadding", {
        PaddingTop = UDim.new(0, 4),
        PaddingBottom = UDim.new(0, 4),
        PaddingLeft = UDim.new(0, 4),
        PaddingRight = UDim.new(0, 4)
    }, Scroll)

    local Files = GetMidiFiles()
    local Rows = {}

    local function Refresh()
        local Query = Search.Text:lower()
        local VisibleCount = 0
        for _, RowData in ipairs(Rows) do
            local Matches = Query == "" or RowData.Name:lower():find(Query, 1, true) ~= nil
            RowData.Button.Visible = Matches
            if Matches then
                VisibleCount = VisibleCount + 1
            end
        end
        Scroll.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y + 12)
        if #Files == 0 then
            Heading.Text = "No MIDI files found in MPP/Midi"
        elseif VisibleCount == 0 then
            Heading.Text = "No matching MIDI files"
        else
            Heading.Text = "Choose a MIDI file to convert"
        end
    end

    for Index, FilePath in ipairs(Files) do
        local Name = DisplayName(FilePath)
        local Button = Make("TextButton", {
            Name = "Midi_" .. Index,
            Size = UDim2.new(1, -8, 0, 35),
            BackgroundColor3 = ControlColor,
            BorderColor3 = BorderColor,
            BorderSizePixel = 1,
            AutoButtonColor = true,
            Font = Enum.Font.Gotham,
            Text = "   " .. Name,
            TextColor3 = White,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = Index
        }, Scroll)

        Button.Activated:Connect(function()
            if self.Busy then
                return
            end
            self.SelectedMidi = FilePath
            self:_BuildDialogue("Confirm", "Do you wish to turn this midi into a sheet?", "Idle")
        end)

        Rows[#Rows + 1] = {
            Name = Name,
            Button = Button
        }
    end

    Search:GetPropertyChangedSignal("Text"):Connect(Refresh)
    Layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Scroll.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y + 12)
    end)
    Refresh()
end

function SheetStudio:_BuildHistoryList()
    self:_ClearBody()
    self.CurrentView = "History"
    self.Title.Text = "Sheet History"
    self.BackButton.Visible = true

    local Heading = MakeLabel(self.Body, "Completed sheets", UDim2.fromOffset(14, 7), UDim2.new(1, -28, 0, 24), 13)
    Heading.Font = Enum.Font.GothamMedium

    local Scroll = MakeScrollFrame(self.Body, "HistoryFiles", UDim2.fromOffset(14, 38), UDim2.new(1, -28, 1, -52))
    local Layout = Make("UIListLayout", {
        Padding = UDim.new(0, 3),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, Scroll)
    Make("UIPadding", {
        PaddingTop = UDim.new(0, 4),
        PaddingBottom = UDim.new(0, 4),
        PaddingLeft = UDim.new(0, 4),
        PaddingRight = UDim.new(0, 4)
    }, Scroll)

    local Records = GetHistoryFiles()
    if #Records == 0 then
        Heading.Text = "No completed sheets yet"
    end

    for Index, Record in ipairs(Records) do
        local DateText = ""
        if tonumber(Record.Created) then
            DateText = os.date("%Y-%m-%d %H:%M", Record.Created)
        end
        local Button = Make("TextButton", {
            Name = "Sheet_" .. Index,
            Size = UDim2.new(1, -8, 0, 42),
            BackgroundColor3 = Color3.fromRGB(43, 43, 43),
            BorderColor3 = Color3.fromRGB(65, 65, 65),
            BorderSizePixel = 1,
            AutoButtonColor = true,
            Font = Enum.Font.Gotham,
            Text = "   " .. tostring(Record.Name or "Untitled Sheet") .. (DateText ~= "" and "    |    " .. DateText or ""),
            TextColor3 = White,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = Index
        }, Scroll)

        Button.Activated:Connect(function()
            self:_BuildSheetDetail(Record)
        end)
    end

    Layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Scroll.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y + 12)
    end)
    Scroll.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y + 12)
end

function SheetStudio:_BuildDialogue(State, Message, Animation)
    self:_ClearBody()
    self.CurrentView = State
    self.Title.Text = State == "Progress" and "Creating Sheet" or State == "Done" and "Sheet Completed" or State == "Error" and "Conversion Error" or "MIDI to Sheet"
    self.BackButton.Visible = State ~= "Progress"

    local Viewport = Make("Frame", {
        Name = "BoyKizzarViewport",
        Position = UDim2.fromOffset(14, 37),
        Size = UDim2.fromOffset(138, 138),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true
    }, self.Body)

    local Sprite = Make("ImageLabel", {
        Name = "BoyKizzarSpritesheet",
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(SpriteFrameSize, SpriteFrameSize),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Image = "",
        ScaleType = Enum.ScaleType.Stretch
    }, Viewport)

    self.CharacterViewport = Viewport
    self.CharacterSheet = Sprite

    local Speech = Make("TextLabel", {
        Name = "BoyKizzarDialogue",
        Position = UDim2.new(0, 166, 0, 42),
        Size = UDim2.new(1, -180, 0, 112),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamMedium,
        Text = "",
        TextColor3 = White,
        TextSize = 14,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center
    }, self.Body)
    self.Speech = Speech

    local ButtonRow = Make("Frame", {
        Name = "DialogueActions",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -18),
        Size = UDim2.new(1, -28, 0, 36),
        BackgroundTransparency = 1,
        BorderSizePixel = 0
    }, self.Body)
    self.DialogueButtons = ButtonRow

    self:_SetAnimation(Animation or "Idle")
    self:_Speak(Message or "", Animation == "Typing")

    if State == "Confirm" then
        local Yes = MakeButton(ButtonRow, "Yes", "Yes", UDim2.new(0.5, -94, 0, 0), UDim2.fromOffset(86, 34))
        local No = MakeButton(ButtonRow, "No", "No", UDim2.new(0.5, 8, 0, 0), UDim2.fromOffset(86, 34))
        Yes.Activated:Connect(function()
            self:_StartConversion()
        end)
        No.Activated:Connect(function()
            self:_BuildMidiList()
        end)
    elseif State == "Done" then
        local Yes = MakeButton(ButtonRow, "Yes", "Yes", UDim2.new(0.5, -94, 0, 0), UDim2.fromOffset(86, 34))
        local No = MakeButton(ButtonRow, "No", "No", UDim2.new(0.5, 8, 0, 0), UDim2.fromOffset(86, 34))
        Yes.Activated:Connect(function()
            self:_BuildHistoryList()
            if self.LatestRecord then
                self:_BuildSheetDetail(self.LatestRecord)
            end
        end)
        No.Activated:Connect(function()
            self:_BuildMidiList()
        end)
    elseif State == "Error" then
        local Back = MakeButton(ButtonRow, "BackToMidi", "Back to MIDI list", UDim2.new(0.5, -70, 0, 0), UDim2.fromOffset(140, 34))
        Back.Activated:Connect(function()
            self:_BuildMidiList()
        end)
    end
end

function SheetStudio:_SetAnimation(State)
    local Animation = Animations[State] or Animations.Idle
    self.AnimationToken = self.AnimationToken + 1
    local Token = self.AnimationToken
    local Sprite = self.CharacterSheet
    if not Sprite or not Sprite.Parent then
        return
    end

    AssetLoader:Bind(Sprite, "Image", Animation.TextureId)
    Sprite.Size = UDim2.fromOffset(SpriteFrameSize * Animation.Columns, SpriteFrameSize * Animation.Rows)
    Sprite.Position = UDim2.fromOffset(0, 0)

    task.spawn(function()
        local FrameIndex = 0
        while Token == self.AnimationToken and self.Overlay.Visible and Sprite.Parent do
            local Column = FrameIndex % Animation.Columns
            local Row = math.floor(FrameIndex / Animation.Columns)
            local FramesInRow = Row == Animation.Rows - 1 and (Animation.LastRowFrameCount or Animation.Columns) or Animation.Columns
            if Row >= Animation.Rows or Column >= FramesInRow then
                break
            end
            Sprite.Position = UDim2.fromOffset(-Column * SpriteFrameSize, -Row * SpriteFrameSize)
            task.wait(1 / math.max(1, Animation.FPS))
            if FrameIndex + 1 >= Animation.FrameCount then
                if Animation.Loop then
                    FrameIndex = 0
                else
                    break
                end
            else
                FrameIndex = FrameIndex + 1
            end
        end
        if Token == self.AnimationToken and State ~= "Idle" and self.CharacterSheet and self.CharacterSheet.Parent and self.CurrentView ~= "Progress" then
            self:_SetAnimation("Idle")
        end
    end)
end

function SheetStudio:_Speak(Message, UseTypingSound)
    self.DialogueToken = self.DialogueToken + 1
    local Token = self.DialogueToken
    local Speech = self.Speech
    if not Speech then
        return
    end

    task.spawn(function()
        Speech.Text = ""
        local Text = tostring(Message or "")
        local LastSound = 0
        local CharacterIndex = 1
        while CharacterIndex <= #Text do
            if Token ~= self.DialogueToken or not Speech.Parent then
                return
            end
            local NextByte = utf8.offset(Text, CharacterIndex + 1) or (#Text + 1)
            Speech.Text = string.sub(Text, 1, NextByte - 1)
            if UseTypingSound and os.clock() - LastSound >= 0.075 then
                LastSound = os.clock()
                pcall(function()
                    self.TypingSound.TimePosition = 0
                    self.TypingSound:Play()
                end)
            end
            CharacterIndex = CharacterIndex + 1
            task.wait(0.018)
        end
        pcall(function()
            self.TypingSound:Stop()
            self.TypingSound.TimePosition = 0
        end)
    end)
end

function SheetStudio:_StartConversion()
    if self.Busy or not self.SelectedMidi then
        return
    end
    self.Busy = true
    local FilePath = self.SelectedMidi
    self:_BuildDialogue("Progress", "Hold on.. our agents are transforming it into a sheet..", "Typing")

    task.spawn(function()
        local Success, Result = pcall(ConvertMidi, FilePath)
        self.Busy = false
        if not self.Overlay.Visible then
            if Success then
                self.LatestRecord = Result
            end
            return
        end
        if not Success then
            self:_BuildDialogue("Error", "Something went wrong while creating this sheet: " .. tostring(Result), "Idle")
            return
        end
        self.LatestRecord = Result
        self:_BuildDialogue("Done", "Do you want to go to the completed sheet now?", "HeadPat")
    end)
end

function SheetStudio:_BuildSheetDetail(Record)
    self:_ClearBody()
    self.CurrentView = "SheetDetail"
    self.CurrentRecord = Record
    self.Title.Text = "Sheet History"
    self.BackButton.Visible = true

    local Name = MakeLabel(self.Body, tostring(Record.Name or "Untitled Sheet"), UDim2.fromOffset(14, 7), UDim2.new(1, -200, 0, 25), 13)
    Name.Font = Enum.Font.GothamMedium

    local CopyButton = MakeButton(self.Body, "CopySheet", "Copy", UDim2.new(1, -140, 0, 5), UDim2.fromOffset(58, 28))
    local DeleteButton = MakeButton(self.Body, "DeleteSheet", "Delete", UDim2.new(1, -76, 0, 5), UDim2.fromOffset(62, 28))
    DeleteButton.BackgroundColor3 = Color3.fromRGB(68, 42, 42)

    local Scroll = MakeScrollFrame(self.Body, "FullSheetView", UDim2.fromOffset(14, 42), UDim2.new(1, -28, 1, -56))
    local Layout = Make("UIListLayout", {
        Padding = UDim.new(0, 7),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, Scroll)
    Make("UIPadding", {
        PaddingTop = UDim.new(0, 7),
        PaddingBottom = UDim.new(0, 7),
        PaddingLeft = UDim.new(0, 7),
        PaddingRight = UDim.new(0, 7)
    }, Scroll)

    CopyButton.Activated:Connect(function()
        local XmlPath = Record.XmlPath or (Record.JsonPath and Record.JsonPath:gsub("%.json$", ".musicxml"))
        if not XmlPath or type(readfile) ~= "function" then
            self:_ShowNotice("The MusicXML file could not be opened.")
            return
        end
        local ReadSuccess, Xml = pcall(readfile, XmlPath)
        if not ReadSuccess or type(Xml) ~= "string" then
            self:_ShowNotice("The MusicXML file could not be opened.")
            return
        end
        local Environment = _G
        if type(getgenv) == "function" then
            local Success, Result = pcall(getgenv)
            if Success and type(Result) == "table" then
                Environment = Result
            end
        end
        local Clipboard = Environment.setclipboard or Environment.toclipboard or Environment.set_clipboard or _G.setclipboard or _G.toclipboard
        if type(Clipboard) == "function" then
            local ClipboardSuccess = pcall(Clipboard, Xml)
            if ClipboardSuccess then
                self:_ShowNotice("MusicXML copied to clipboard.")
                return
            end
        end
        self:_ShowNotice("Clipboard is unavailable. The MusicXML file is saved in SheetHistory.")
    end)

    DeleteButton.Activated:Connect(function()
        local DeleteFunction = deletefile or delfile
        if type(DeleteFunction) ~= "function" then
            self:_ShowNotice("This executor does not support deleting files.")
            return
        end
        local JsonPath = Record.JsonPath
        local XmlPath = Record.XmlPath or (JsonPath and JsonPath:gsub("%.json$", ".musicxml"))
        if JsonPath then
            pcall(DeleteFunction, JsonPath)
        end
        if XmlPath then
            pcall(DeleteFunction, XmlPath)
        end
        self.CurrentRecord = nil
        self:_BuildHistoryList()
    end)

    self:_RenderSheet(Scroll, Layout, Record)
end

function SheetStudio:_RenderSheet(Scroll, Layout, Record)
    local Notes = type(Record.Notes) == "table" and Record.Notes or {}
    local TicksPerBeat = math.max(1, tonumber(Record.Ticks) or 480)
    local MeasureTicks = math.max(1, tonumber(Record.MeasureTicks) or TicksPerBeat * 4)
    local MeasureCount = math.max(1, tonumber(Record.MeasureCount) or math.ceil(#Notes / 32))
    local PanelWidth = self.Panel.AbsoluteSize.X
    local MeasureWidth = math.max(250, PanelWidth - 62)
    local Measures = {}

    for _, Note in ipairs(Notes) do
        local StartTime = math.max(0, tonumber(Note.Time) or 0)
        local MeasureIndex = math.floor(StartTime / MeasureTicks) + 1
        Measures[MeasureIndex] = Measures[MeasureIndex] or {}
        Measures[MeasureIndex][#Measures[MeasureIndex] + 1] = Note
    end

    for MeasureIndex = 1, MeasureCount do
        local MeasureFrame = Make("Frame", {
            Name = "Measure_" .. MeasureIndex,
            Size = UDim2.new(1, -8, 0, 132),
            BackgroundColor3 = PanelColor,
            BorderColor3 = BorderColor,
            BorderSizePixel = 1,
            LayoutOrder = MeasureIndex
        }, Scroll)

        MakeLabel(MeasureFrame, "Measure " .. MeasureIndex, UDim2.fromOffset(9, 4), UDim2.fromOffset(100, 16), 9).TextColor3 = MutedColor

        local StaffTop = 45
        local StaffGap = 12
        for LineIndex = 0, 4 do
            Make("Frame", {
                Position = UDim2.new(0, 14, 0, StaffTop + LineIndex * StaffGap),
                Size = UDim2.new(1, -28, 0, 1),
                BackgroundColor3 = Color3.fromRGB(190, 190, 190),
                BorderSizePixel = 0
            }, MeasureFrame)
        end

        Make("Frame", {
            Position = UDim2.new(0, 14, 0, StaffTop),
            Size = UDim2.fromOffset(1, 49),
            BackgroundColor3 = Color3.fromRGB(190, 190, 190),
            BorderSizePixel = 0
        }, MeasureFrame)

        Make("Frame", {
            Position = UDim2.new(1, -15, 0, StaffTop),
            Size = UDim2.fromOffset(1, 49),
            BackgroundColor3 = Color3.fromRGB(190, 190, 190),
            BorderSizePixel = 0
        }, MeasureFrame)

        local MeasureNotes = Measures[MeasureIndex] or {}
        table.sort(MeasureNotes, function(Left, Right)
            return (tonumber(Left.Time) or 0) < (tonumber(Right.Time) or 0)
        end)

        for NoteIndex, Note in ipairs(MeasureNotes) do
            local NoteTime = math.max(0, tonumber(Note.Time) or 0)
            local RelativeTime = (NoteTime % MeasureTicks) / MeasureTicks
            local X = 18 + RelativeTime * math.max(1, MeasureWidth - 50)
            local Pitch = math.clamp(math.floor(tonumber(Note.Pitch) or 60), 0, 127)
            local PitchClass = Pitch % 12
            local PitchInfo = PitchMap[PitchClass]
            local Letter = PitchInfo[1]
            local Octave = math.floor(Pitch / 12) - 1
            local Diatonic = Octave * 7 + LetterSteps[Letter]
            local E4 = 4 * 7 + LetterSteps.E
            local Y = StaffTop + 48 - (Diatonic - E4) * 6
            local Duration = math.max(1, tonumber(Note.Duration) or 1)
            local Hollow = Duration >= TicksPerBeat * 1.8

            if Y > StaffTop + 49 then
                local LedgerY = StaffTop + 60
                while LedgerY <= Y + 4 do
                    Make("Frame", {
                        Position = UDim2.fromOffset(X - 5, LedgerY),
                        Size = UDim2.fromOffset(19, 1),
                        BackgroundColor3 = Color3.fromRGB(190, 190, 190),
                        BorderSizePixel = 0
                    }, MeasureFrame)
                    LedgerY = LedgerY + 12
                end
            elseif Y < StaffTop - 1 then
                local LedgerY = StaffTop - 12
                while LedgerY >= Y - 4 do
                    Make("Frame", {
                        Position = UDim2.fromOffset(X - 5, LedgerY),
                        Size = UDim2.fromOffset(19, 1),
                        BackgroundColor3 = Color3.fromRGB(190, 190, 190),
                        BorderSizePixel = 0
                    }, MeasureFrame)
                    LedgerY = LedgerY - 12
                end
            end

            if PitchInfo[2] ~= 0 then
                local Accidental = MakeLabel(MeasureFrame, PitchInfo[2] > 0 and "♯" or "♭", UDim2.fromOffset(X - 11, Y - 12), UDim2.fromOffset(12, 15), 10)
                Accidental.TextXAlignment = Enum.TextXAlignment.Center
            end

            Make("Frame", {
                Position = UDim2.fromOffset(X, Y),
                Size = UDim2.fromOffset(11, 8),
                Rotation = -20,
                BackgroundColor3 = White,
                BackgroundTransparency = Hollow and 1 or 0,
                BorderColor3 = White,
                BorderSizePixel = Hollow and 1 or 0
            }, MeasureFrame)

            local StemUp = Y >= StaffTop + 24
            if Duration < TicksPerBeat * 3.4 then
                Make("Frame", {
                    Position = UDim2.fromOffset(StemUp and X + 8 or X + 1, StemUp and Y - 28 or Y + 4),
                    Size = UDim2.fromOffset(1, 29),
                    BackgroundColor3 = White,
                    BorderSizePixel = 0
                }, MeasureFrame)
            end

            if Duration <= TicksPerBeat * 0.55 then
                MakeLabel(MeasureFrame, Duration <= TicksPerBeat * 0.3 and "♫" or "♪", UDim2.fromOffset(X + 5, StemUp and Y - 39 or Y + 23), UDim2.fromOffset(18, 18), 13, Enum.TextXAlignment.Center)
            end
        end

        if MeasureIndex % 6 == 0 then
            task.wait()
        end
    end

    Scroll.CanvasSize = UDim2.fromOffset(0, MeasureCount * 139 + 14)
    Layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Scroll.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y + 14)
    end)
end

function SheetStudio:_ShowNotice(Message)
    if not self.Body or not self.Body.Parent then
        return
    end
    local Notice = MakeLabel(self.Body, Message, UDim2.new(0, 14, 1, -34), UDim2.new(1, -28, 0, 22), 11)
    Notice.TextColor3 = MutedColor
    task.delay(2.5, function()
        if Notice.Parent then
            Notice:Destroy()
        end
    end)
end

return SheetStudio
