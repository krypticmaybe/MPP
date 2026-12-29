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
local Muted = Color3.fromRGB(145, 145, 145)
local RightNotes = {}
local LeftNotes = {}
local PreviewFrame
local Notes
local NoteTemplate
local CurrentSong
local OneLineScroller
local OneLineContent
local OneLineGroups = {}
local OneLineCurrentIndex = 1
local OneLineLastIndex = 0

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
            Line.Size = UDim2.new(1, 0, 0, 24)
            Line.Font = Enum.Font.Code
            Line.Text = table.concat(Keys, "  +  ")
            Line.TextColor3 = Color3.fromRGB(245, 245, 245)
            Line.TextSize = 20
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

local function ClearOneLine()
    if OneLineScroller then
        OneLineScroller:Destroy()
        OneLineScroller = nil
        OneLineContent = nil
    end
    OneLineGroups = {}
    OneLineCurrentIndex = 1
    OneLineLastIndex = 0
end

local function SetOneLineColors()
    if OneLineLastIndex == OneLineCurrentIndex then
        return
    end

    OneLineLastIndex = OneLineCurrentIndex
    local DirectPlay = Genv._mppDirectPlay == true

    for GroupIndex, Group in ipairs(OneLineGroups) do
        local IsWhite = DirectPlay and GroupIndex == OneLineCurrentIndex or not DirectPlay and GroupIndex <= OneLineCurrentIndex
        local Color = IsWhite and White or Muted

        for _, Label in ipairs(Group.Labels) do
            if Label.Parent then
                Label.TextColor3 = Color
            end
        end
    end

    if OneLineScroller and OneLineScroller.Parent and OneLineGroups[OneLineCurrentIndex] then
        local Group = OneLineGroups[OneLineCurrentIndex]
        local ViewWidth = OneLineScroller.AbsoluteSize.X
        local Center = Group.Offset + Group.Width / 2
        local Maximum = math.max(0, OneLineContent.Size.X.Offset - ViewWidth)
        OneLineScroller.CanvasPosition = Vector2.new(math.clamp(Center - ViewWidth / 2, 0, Maximum), 0)
    end
end

local function DrawOneLine(Song)
    ClearOneLine()
    Notes.Parent = nil
    Notes:ClearAllChildren()

    local Events = {}
    for _, Track in next, Song._score, 1 do
        for _, Event in ipairs(Track) do
            if Event[1] == "note" then
                local Tick = math.max(0, tonumber(Event[2]) or 0)
                local Pitch = tonumber(Event[5])
                if Pitch then
                    local Group = Events[Tick]
                    if not Group then
                        Group = {}
                        Events[Tick] = Group
                    end
                    Group[Pitch] = true
                end
            end
        end
    end

    local Ticks = {}
    for Tick in pairs(Events) do
        Ticks[#Ticks + 1] = Tick
    end
    table.sort(Ticks)

    local GroupData = {}
    for _, Tick in ipairs(Ticks) do
        local AvailablePitches = {}
        for Pitch in pairs(Events[Tick]) do
            AvailablePitches[#AvailablePitches + 1] = Pitch
        end
        table.sort(AvailablePitches)

        local Pitches = {}
        local Labels = {}
        for _, Pitch in ipairs(AvailablePitches) do
            local KeyLabel = Input.GetKeyLabel(Pitch)
            if KeyLabel then
                Pitches[#Pitches + 1] = Pitch
                Labels[#Labels + 1] = KeyLabel
            end
        end

        if #Labels > 0 then
            GroupData[#GroupData + 1] = {
                Tick = Tick,
                Pitches = Pitches,
                Labels = Labels
            }
        end
    end

    OneLineGroups = GroupData
    if #OneLineGroups == 0 then
        return
    end

    local Scroller = Instance.new("ScrollingFrame")
    Scroller.Name = "MPPOneLine"
    Scroller.Position = UDim2.new(0, 10, 0.5, -23)
    Scroller.Size = UDim2.new(1, -20, 0, 46)
    Scroller.BackgroundTransparency = 1
    Scroller.BorderSizePixel = 0
    Scroller.ScrollBarThickness = 0
    Scroller.ScrollingDirection = Enum.ScrollingDirection.X
    Scroller.CanvasSize = UDim2.fromOffset(0, 46)
    Scroller.ClipsDescendants = true
    Scroller.ZIndex = PreviewFrame.ZIndex + 5
    Scroller.Parent = PreviewFrame
    OneLineScroller = Scroller

    local Content = Instance.new("Frame")
    Content.Name = "Content"
    Content.Position = UDim2.fromOffset(0, 0)
    Content.Size = UDim2.fromOffset(0, 46)
    Content.BackgroundTransparency = 1
    Content.BorderSizePixel = 0
    Content.Parent = Scroller
    OneLineContent = Content

    local Layout = Instance.new("UIListLayout")
    Layout.FillDirection = Enum.FillDirection.Horizontal
    Layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
    Layout.VerticalAlignment = Enum.VerticalAlignment.Center
    Layout.SortOrder = Enum.SortOrder.LayoutOrder
    Layout.Padding = UDim.new(0, 12)
    Layout.Parent = Content

    local Offset = 0
    for GroupIndex, Group in ipairs(OneLineGroups) do
        local GroupWidth = 0
        local LabelWidths = {}

        for _, KeyLabel in ipairs(Group.Labels) do
            local LabelWidth = math.max(20, #KeyLabel * 17)
            LabelWidths[#LabelWidths + 1] = LabelWidth
            GroupWidth = GroupWidth + LabelWidth
        end

        GroupWidth = GroupWidth + math.max(0, #Group.Labels - 1) * 4

        local GroupFrame = Instance.new("Frame")
        GroupFrame.Name = "NoteGroup_" .. GroupIndex
        GroupFrame.Size = UDim2.new(0, GroupWidth, 1, 0)
        GroupFrame.BackgroundTransparency = 1
        GroupFrame.BorderSizePixel = 0
        GroupFrame.LayoutOrder = GroupIndex
        GroupFrame.Parent = Content

        local GroupLayout = Instance.new("UIListLayout")
        GroupLayout.FillDirection = Enum.FillDirection.Horizontal
        GroupLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        GroupLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        GroupLayout.SortOrder = Enum.SortOrder.LayoutOrder
        GroupLayout.Padding = UDim.new(0, 4)
        GroupLayout.Parent = GroupFrame

        Group.LabelsUI = {}
        for LabelIndex, KeyLabel in ipairs(Group.Labels) do
            local Label = Instance.new("TextLabel")
            Label.Name = "Key_" .. LabelIndex
            Label.Size = UDim2.fromOffset(LabelWidths[LabelIndex], 42)
            Label.BackgroundTransparency = 1
            Label.BorderSizePixel = 0
            Label.Font = Enum.Font.Code
            Label.Text = KeyLabel
            Label.TextColor3 = Muted
            Label.TextSize = 24
            Label.TextXAlignment = Enum.TextXAlignment.Center
            Label.TextYAlignment = Enum.TextYAlignment.Center
            Label.TextWrapped = false
            Label.LayoutOrder = LabelIndex
            Label.ZIndex = Scroller.ZIndex + 1
            Label.Parent = GroupFrame
            Group.LabelsUI[#Group.LabelsUI + 1] = Label
        end

        Group.Labels = Group.LabelsUI
        Group.Width = GroupWidth
        Group.Offset = Offset
        Offset = Offset + GroupWidth + 12
    end

    local ContentWidth = math.max(Scroller.AbsoluteSize.X, Offset)
    Content.Size = UDim2.fromOffset(ContentWidth, 46)
    Scroller.CanvasSize = UDim2.fromOffset(ContentWidth, 46)
    OneLineCurrentIndex = 1
    OneLineLastIndex = 0
    SetOneLineColors()
end

function Preview:Draw(Song)
    CurrentSong = Song
    if Song.IsAudio then
        self:Clear()
        return
    end

    ClearOneLine()
    Notes:ClearAllChildren()
    Notes.Parent = nil
    RightNotes = {}
    LeftNotes = {}

    if Genv._hideSongPreview then
        if Genv._mppOneLine then
            DrawOneLine(Song)
        else
            DrawKeySheet(Song)
            Notes.Parent = PreviewFrame
        end
    else
        DrawVisualNotes(Song)
        Notes.Parent = PreviewFrame
    end
end

function Preview:SetOneLine(Enabled, Song)
    Genv._mppOneLine = Enabled == true
    if not Genv._mppOneLine then
        Genv._mppDirectPlay = false
    end
    if Song then
        self:Draw(Song)
    elseif CurrentSong then
        self:Draw(CurrentSong)
    end
end

function Preview:SetDirectPlay(Enabled, Song)
    Genv._mppDirectPlay = Enabled == true and Genv._mppOneLine == true
    OneLineCurrentIndex = 1
    OneLineLastIndex = 0
    for _, Group in ipairs(OneLineGroups) do
        Group.Pressed = {}
    end
    SetOneLineColors()
    if Song and Genv._mppOneLine then
        self:Draw(Song)
    end
end

function Preview:StartDirectPlay(Song)
    if not Genv._mppDirectPlay or not Genv._mppOneLine then
        return
    end
    OneLineCurrentIndex = 1
    OneLineLastIndex = 0
    for _, Group in ipairs(OneLineGroups) do
        Group.Pressed = {}
    end
    SetOneLineColors()
end

function Preview:PressDirectPlay(Pitch)
    if not Genv._mppDirectPlay or not Genv._mppOneLine then
        return false
    end

    local Group = OneLineGroups[OneLineCurrentIndex]
    if not Group then
        return false
    end

    local Matches = false
    for _, RequiredPitch in ipairs(Group.Pitches) do
        if RequiredPitch == Pitch then
            Matches = true
            break
        end
    end
    if not Matches then
        return false
    end

    Group.Pressed = Group.Pressed or {}
    Group.Pressed[Pitch] = true

    for _, RequiredPitch in ipairs(Group.Pitches) do
        if not Group.Pressed[RequiredPitch] then
            return true
        end
    end

    OneLineCurrentIndex = math.min(#OneLineGroups + 1, OneLineCurrentIndex + 1)
    OneLineLastIndex = 0
    SetOneLineColors()
    return true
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
    ClearOneLine()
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

    if Genv._hideSongPreview and Genv._mppOneLine then
        if not Genv._mppDirectPlay and CurrentSong and #OneLineGroups > 0 then
            local CurrentIndex = 1
            for GroupIndex, Group in ipairs(OneLineGroups) do
                if Position >= Group.Tick then
                    CurrentIndex = GroupIndex
                else
                    break
                end
            end
            if CurrentIndex ~= OneLineCurrentIndex then
                OneLineCurrentIndex = CurrentIndex
                OneLineLastIndex = 0
                SetOneLineColors()
            end
        end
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