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

function Preview:Draw(Song)
    if Song.IsAudio then
        self:Clear()
        return
    end

    Notes:ClearAllChildren()
    Notes.Parent = nil
    RightNotes = {}
    LeftNotes = {}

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

    if not Genv._hideSongPreview then
        Notes.Parent = PreviewFrame
    end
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
    if Genv._hideSongPreview then
        Notes.Parent = nil
        return
    end
    if Position then
        Notes.Position = UDim2.new(0, 0, 1, Position / 2)
    end
    if Notes.Parent == nil then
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