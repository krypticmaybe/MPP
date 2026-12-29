local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Input = require(MidiPlayer.Input)

local Preview = {}
local Genv = (getgenv and getgenv()) or _G

local Colors = {
    Color3.fromRGB(254, 122, 122),
    Color3.fromRGB(254, 234, 122),
    Color3.fromRGB(122, 224, 122),
    Color3.fromRGB(37, 171, 254),
}

local White = Color3.new(1, 1, 1)
local RightNotes = {}
local LeftNotes = {}
local PreviewFrame
local Notes
local NoteTemplate
local CurrentSong

local function DrawVisualNotes(Song)
    for Index, Track in next, Song._score, 1 do
        local ColorIndex = (Index % #Colors) + 1
        local Color = Colors[ColorIndex]
        for _, Event in ipairs(Track) do
            if Event[1] == "note" then
                local Pitch = Event[5]
                local Note = NoteTemplate:Clone()
                Note.BackgroundColor3 = Input.IsUpper(Pitch) and Color:Lerp(White, 0.25) or Color
                table.insert(ColorIndex == 3 and RightNotes or LeftNotes, Note)
                Note.Position = UDim2.new((Pitch - 36) / 61, 0, 0, -Event[2] / 2)
                Note.Size = UDim2.new(0.016, 0, 0, math.max(Event[3] / 2, 1))
                Note.Parent = Notes
            end
        end
    end
end

local function DrawKeySheet(Song)
    local SheetEvents = {}

    for _, Track in next, Song._score, 1 do
        for _, Event in ipairs(Track) do
            if Event[1] == "note" then
                local Tick = Event[2]
                local Pitch = Event[5]
                local Group = SheetEvents[Tick]
                if not Group then
                    Group = {}
                    SheetEvents[Tick] = Group
                end
                Group[Pitch] = true
            end
        end
    end

    local Ticks = {}
    for Tick in pairs(SheetEvents) do
        Ticks[#Ticks + 1] = Tick
    end
    table.sort(Ticks)

    for _, Tick in ipairs(Ticks) do
        local Pitches = {}
        for Pitch in pairs(SheetEvents[Tick]) do
            Pitches[#Pitches + 1] = Pitch
        end
        table.sort(Pitches)

        local Keys = {}
        for _, Pitch in ipairs(Pitches) do
            local KeyLabel = Input.GetKeyLabel(Pitch)
            if KeyLabel then
                Keys[#Keys + 1] = KeyLabel
            end
        end

        if #Keys > 0 then
            local Line = Instance.new("TextLabel")
            Line.Name = "SheetLine"
            Line.BackgroundTransparency = 1
            Line.BorderSizePixel = 0
            Line.AnchorPoint = Vector2.new(0.5, 0.5)
            Line.Position = UDim2.new(0.5, 0, 0, -Tick / 2)
            Line.Size = UDim2.new(1, 0, 0, 14)
            Line.Font = Enum.Font.Code
            Line.Text = table.concat(Keys, "  +  ")
            Line.TextColor3 = Color3.fromRGB(245, 245, 245)
            Line.TextSize = 10
            Line.TextStrokeTransparency = 0.8
            Line.TextXAlignment = Enum.TextXAlignment.Center
            Line.TextYAlignment = Enum.TextYAlignment.Center
            Line.TextWrapped = false
            Line.TextTruncate = Enum.TextTruncate.AtEnd
            Line.ZIndex = Notes.ZIndex + 1
            Line.Parent = Notes
        end
    end
end

function Preview:Draw(Song)
    CurrentSong = Song
    if Song.IsAudio then
        self:Clear()
        return
    end

    Notes:ClearAllChildren()
    Notes.Parent = nil
    RightNotes = {}
    LeftNotes = {}

    if Genv._hideSongPreview then
        DrawKeySheet(Song)
    else
        DrawVisualNotes(Song)
    end

    Notes.Parent = PreviewFrame
end

function Preview:HideHand(Hand)
    local HandNotes = Hand:lower() == "left" and LeftNotes or RightNotes
    for _, Note in ipairs(HandNotes) do
        Note.BackgroundTransparency = 0.5
    end
end

function Preview:ShowHand(Hand)
    local HandNotes = Hand:lower() == "left" and LeftNotes or RightNotes
    for _, Note in ipairs(HandNotes) do
        Note.BackgroundTransparency = 0
    end
end

function Preview:Clear()
    CurrentSong = nil
    if Notes then
        Notes:ClearAllChildren()
        Notes.Parent = nil
    end
    Genv.rightNotePitches = {}
    Genv.leftNotePitches = {}
    RightNotes = {}
    LeftNotes = {}
end

function Preview:Update(Position)
    if not Notes then
        return
    end
    if Position then
        Notes.Position = UDim2.new(0, 0, 1, Position / 2)
    end
    if Notes.Parent == nil and CurrentSong and not CurrentSong.IsAudio then
        Notes.Parent = PreviewFrame
    end
end

function Preview:Init(Frame)
    PreviewFrame = Frame.Preview
    PreviewFrame.BackgroundTransparency = 1
    PreviewFrame.BorderSizePixel = 0
    Notes = PreviewFrame.Notes
    NoteTemplate = Notes.Note
    NoteTemplate.Parent = nil
end

return Preview
