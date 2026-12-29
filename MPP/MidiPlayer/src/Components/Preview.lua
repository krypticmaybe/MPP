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
local KeySheetLayer
local NoteTemplate
local CurrentSong
local OneLineScroller
local OneLineContent
local OneLineGroups = {}
local OneLineCurrentIndex = 1
local OneLineLastIndex = 0
local OneLineLastDirectPlay
local RenderGeneration = 0
local CachedGroupData
local GroupDataBuilding = false
local PendingGroupViews = {}
local ViewBuilt = {}
local ViewBuilding = {}

local function IsCurrent(Token, Song)
    return RenderGeneration == Token and CurrentSong == Song and PreviewFrame ~= nil
end

local function ResetViews()
    RenderGeneration += 1
    CachedGroupData = nil
    GroupDataBuilding = false
    PendingGroupViews = {}
    ViewBuilt = {
        Visual = false,
        KeySheet = false,
        OneLine = false
    }
    ViewBuilding = {
        Visual = false,
        KeySheet = false,
        OneLine = false
    }

    if Notes then
        Notes:ClearAllChildren()
        Notes.Visible = false
        Notes.Position = UDim2.new(0, 0, 1, 0)
    end

    if KeySheetLayer then
        KeySheetLayer:ClearAllChildren()
        KeySheetLayer.Visible = false
        KeySheetLayer.Position = UDim2.new(0, 0, 1, 0)
    end

    if OneLineScroller then
        OneLineScroller:Destroy()
        OneLineScroller = nil
        OneLineContent = nil
    end

    RightNotes = {}
    LeftNotes = {}
    OneLineGroups = {}
    OneLineCurrentIndex = 1
    OneLineLastIndex = 0
    OneLineLastDirectPlay = nil
end

local function DrawVisualNotes(Song, Token)
    local Count = 0

    for Index, Track in next, Song._score, 1 do
        local ColorIndex = (Index % #Colors) + 1
        local Color = Colors[ColorIndex]

        for _, Event in ipairs(Track) do
            if Event[1] == "note" then
                local Pitch = Event[5]
                local Note = NoteTemplate:Clone()
                Note.BackgroundColor3 = Input.IsUpper(Pitch) and Color:Lerp(White, 0.25) or Color
                Note.BackgroundTransparency = ColorIndex == 3 and not Genv.RightHand and 0.5 or ColorIndex ~= 3 and not Genv.LeftHand and 0.5 or 0
                table.insert(ColorIndex == 3 and RightNotes or LeftNotes, Note)
                Note.Position = UDim2.new((Pitch - 36) / 61, 0, 0, -Event[2] / 2)
                Note.Size = UDim2.new(0.016, 0, 0, math.max(Event[3] / 2, 1))
                Note.Parent = Notes
                Count += 1

                if Count % 90 == 0 then
                    task.wait()
                    if not IsCurrent(Token, Song) then
                        return false
                    end
                end
            end
        end
    end

    return IsCurrent(Token, Song)
end

local function CollectGroupData(Song, Token)
    local Events = {}
    local Count = 0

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

            Count += 1
            if Count % 500 == 0 then
                task.wait()
                if not IsCurrent(Token, Song) then
                    return nil
                end
            end
        end
    end

    local Ticks = {}
    for Tick in pairs(Events) do
        Ticks[#Ticks + 1] = Tick
    end
    table.sort(Ticks)

    local Groups = {}
    for Index, Tick in ipairs(Ticks) do
        local Pitches = {}
        for Pitch in pairs(Events[Tick]) do
            Pitches[#Pitches + 1] = Pitch
        end
        table.sort(Pitches)

        local Labels = {}
        local ValidPitches = {}
        for _, Pitch in ipairs(Pitches) do
            local Label = Input.GetKeyLabel(Pitch)
            if Label then
                Labels[#Labels + 1] = Label
                ValidPitches[#ValidPitches + 1] = Pitch
            end
        end

        if #Labels > 0 then
            Groups[#Groups + 1] = {
                Tick = Tick,
                Pitches = ValidPitches,
                Labels = Labels,
                Text = table.concat(Labels, " + ")
            }
        end

        if Index % 250 == 0 then
            task.wait()
            if not IsCurrent(Token, Song) then
                return nil
            end
        end
    end

    return Groups
end

local function DrawKeySheet(Groups, Song, Token)
    for Index, Group in ipairs(Groups) do
        if not IsCurrent(Token, Song) then
            return false
        end

        local Line = Instance.new("TextLabel")
        Line.Name = "SheetLine"
        Line.BackgroundTransparency = 1
        Line.BorderSizePixel = 0
        Line.AnchorPoint = Vector2.new(0.5, 0.5)
        Line.Position = UDim2.new(0.5, 0, 0, -Group.Tick / 2)
        Line.Size = UDim2.new(1, 0, 0, 24)
        Line.Font = Enum.Font.Code
        Line.Text = Group.Text
        Line.TextColor3 = Color3.fromRGB(245, 245, 245)
        Line.TextSize = 20
        Line.TextStrokeTransparency = 0.8
        Line.TextXAlignment = Enum.TextXAlignment.Center
        Line.TextYAlignment = Enum.TextYAlignment.Center
        Line.TextWrapped = false
        Line.TextTruncate = Enum.TextTruncate.AtEnd
        Line.ZIndex = KeySheetLayer.ZIndex + 1
        Line.Parent = KeySheetLayer

        if Index % 80 == 0 then
            task.wait()
        end
    end

    return IsCurrent(Token, Song)
end

local function DrawOneLine(Groups, Song, Token)
    if OneLineScroller then
        OneLineScroller:Destroy()
        OneLineScroller = nil
        OneLineContent = nil
    end

    OneLineGroups = Groups
    OneLineCurrentIndex = 1
    OneLineLastIndex = 0
    OneLineLastDirectPlay = nil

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
    Scroller.Visible = false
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

    local Offset = 0
    for Index, Group in ipairs(Groups) do
        if not IsCurrent(Token, Song) then
            return false
        end

        local GroupWidth = math.max(36, #Group.Text * 15 + 12)
        local Label = Instance.new("TextLabel")
        Label.Name = "NoteGroup_" .. Index
        Label.Position = UDim2.fromOffset(Offset, 0)
        Label.Size = UDim2.fromOffset(GroupWidth, 46)
        Label.BackgroundTransparency = 1
        Label.BorderSizePixel = 0
        Label.Font = Enum.Font.Code
        Label.Text = Group.Text
        local IsWhite = Genv._mppDirectPlay and Index == OneLineCurrentIndex or not Genv._mppDirectPlay and Index <= OneLineCurrentIndex
        Label.TextColor3 = IsWhite and White or Muted
        Label.TextSize = 24
        Label.TextXAlignment = Enum.TextXAlignment.Center
        Label.TextYAlignment = Enum.TextYAlignment.Center
        Label.TextWrapped = false
        Label.ZIndex = Scroller.ZIndex + 1
        Label.Parent = Content

        Group.Label = Label
        Group.Offset = Offset
        Group.Width = GroupWidth
        Offset += GroupWidth + 12

        if Index % 70 == 0 then
            task.wait()
        end
    end

    if not IsCurrent(Token, Song) then
        return false
    end

    local ContentWidth = math.max(Scroller.AbsoluteSize.X, Offset - 12)
    Content.Size = UDim2.fromOffset(ContentWidth, 46)
    Scroller.CanvasSize = UDim2.fromOffset(ContentWidth, 46)
    OneLineLastIndex = OneLineCurrentIndex
    OneLineLastDirectPlay = Genv._mppDirectPlay == true
    return true
end

local function SetGroupColor(Index, Color)
    local Group = OneLineGroups[Index]
    if Group and Group.Label and Group.Label.Parent then
        Group.Label.TextColor3 = Color
    end
end

local function SetOneLineColors()
    if #OneLineGroups == 0 then
        return
    end

    local DirectPlay = Genv._mppDirectPlay == true
    local ModeChanged = OneLineLastDirectPlay ~= DirectPlay
    local PreviousIndex = OneLineLastIndex
    local CurrentIndex = OneLineCurrentIndex

    if ModeChanged or PreviousIndex == 0 then
        for Index = 1, #OneLineGroups do
            local IsWhite = DirectPlay and Index == CurrentIndex or not DirectPlay and Index <= CurrentIndex
            SetGroupColor(Index, IsWhite and White or Muted)
        end
    elseif PreviousIndex ~= CurrentIndex then
        if DirectPlay then
            SetGroupColor(PreviousIndex, Muted)
            SetGroupColor(CurrentIndex, White)
        elseif CurrentIndex > PreviousIndex then
            for Index = PreviousIndex + 1, CurrentIndex do
                SetGroupColor(Index, White)
            end
        else
            for Index = CurrentIndex + 1, PreviousIndex do
                SetGroupColor(Index, Muted)
            end
            SetGroupColor(CurrentIndex, White)
        end
    end

    OneLineLastIndex = CurrentIndex
    OneLineLastDirectPlay = DirectPlay

    local Group = OneLineGroups[CurrentIndex]
    if OneLineScroller and OneLineScroller.Parent and OneLineContent and Group then
        local ViewWidth = OneLineScroller.AbsoluteSize.X
        if ViewWidth <= 0 then
            ViewWidth = math.max(0, PreviewFrame.AbsoluteSize.X - 20)
        end
        local Center = Group.Offset + Group.Width / 2
        local Maximum = math.max(0, OneLineContent.Size.X.Offset - ViewWidth)
        OneLineScroller.CanvasPosition = Vector2.new(math.clamp(Center - ViewWidth / 2, 0, Maximum), 0)
    end
end

local function BuildGroupMode(Mode, Groups, Song, Token)
    if Mode == "KeySheet" then
        return DrawKeySheet(Groups, Song, Token)
    end
    return DrawOneLine(Groups, Song, Token)
end

local RequestBuild

local function GetActiveMode()
    if not Genv._hideSongPreview then
        return "Visual"
    end
    return Genv._mppOneLine and "OneLine" or "KeySheet"
end

local function RefreshMode()
    if not CurrentSong or CurrentSong.IsAudio or not PreviewFrame then
        return
    end

    local Mode = GetActiveMode()
    Notes.Visible = false
    KeySheetLayer.Visible = false
    if OneLineScroller then
        OneLineScroller.Visible = false
    end

    if ViewBuilt[Mode] then
        if Mode == "Visual" then
            Notes.Visible = true
        elseif Mode == "KeySheet" then
            KeySheetLayer.Visible = true
        elseif OneLineScroller then
            OneLineScroller.Visible = true
        end
    else
        RequestBuild(Mode)
    end
end

RequestBuild = function(Mode)
    if not CurrentSong or ViewBuilt[Mode] or ViewBuilding[Mode] then
        return
    end

    local Song = CurrentSong
    local Token = RenderGeneration
    ViewBuilding[Mode] = true

    if Mode == "Visual" then
        task.spawn(function()
            local Success = DrawVisualNotes(Song, Token)
            if not IsCurrent(Token, Song) then
                return
            end
            ViewBuilding.Visual = false
            ViewBuilt.Visual = Success
            RefreshMode()
        end)
        return
    end

    PendingGroupViews[Mode] = true
    if CachedGroupData then
        task.spawn(function()
            local Success = BuildGroupMode(Mode, CachedGroupData, Song, Token)
            if not IsCurrent(Token, Song) then
                return
            end
            ViewBuilding[Mode] = false
            ViewBuilt[Mode] = Success
            RefreshMode()
        end)
        return
    end

    if GroupDataBuilding then
        return
    end

    GroupDataBuilding = true
    task.spawn(function()
        local Groups = CollectGroupData(Song, Token)
        if not IsCurrent(Token, Song) then
            return
        end

        CachedGroupData = Groups or {}
        GroupDataBuilding = false

        while next(PendingGroupViews) and IsCurrent(Token, Song) do
            local Requests = PendingGroupViews
            PendingGroupViews = {}

            for RequestedMode in pairs(Requests) do
                local Success = BuildGroupMode(RequestedMode, CachedGroupData, Song, Token)
                if not IsCurrent(Token, Song) then
                    return
                end
                ViewBuilding[RequestedMode] = false
                ViewBuilt[RequestedMode] = Success
            end
        end

        RefreshMode()
    end)
end

function Preview:Draw(Song)
    if not Song or Song.IsAudio then
        self:Clear()
        return
    end

    if CurrentSong ~= Song then
        CurrentSong = Song
        ResetViews()
    end

    RefreshMode()
end

function Preview:SetOneLine(Enabled, Song)
    Genv._mppOneLine = Enabled == true
    if not Genv._mppOneLine then
        Genv._mppDirectPlay = false
    end
    if Song and Song ~= CurrentSong then
        CurrentSong = Song
        ResetViews()
    end
    RefreshMode()
end

function Preview:SetDirectPlay(Enabled)
    Genv._mppDirectPlay = Enabled == true and Genv._mppOneLine == true
    OneLineCurrentIndex = 1
    for _, Group in ipairs(OneLineGroups) do
        Group.Pressed = {}
    end
    SetOneLineColors()
end

function Preview:StartDirectPlay()
    if not Genv._mppDirectPlay or not Genv._mppOneLine then
        return
    end
    OneLineCurrentIndex = 1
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
    ResetViews()
    if Notes then
        Notes.Visible = false
    end
    if KeySheetLayer then
        KeySheetLayer.Visible = false
    end
end

function Preview:Update(Position)
    if not Notes or not CurrentSong then
        return
    end

    if GetActiveMode() == "OneLine" then
        if not Genv._mppDirectPlay and #OneLineGroups > 0 then
            local CurrentIndex = OneLineCurrentIndex
            local CurrentGroup = OneLineGroups[CurrentIndex]

            if not CurrentGroup or Position < CurrentGroup.Tick then
                local Low = 1
                local High = #OneLineGroups
                local Result = 1

                while Low <= High do
                    local Middle = math.floor((Low + High) / 2)
                    if OneLineGroups[Middle].Tick <= Position then
                        Result = Middle
                        Low = Middle + 1
                    else
                        High = Middle - 1
                    end
                end

                CurrentIndex = Result
            else
                while CurrentIndex < #OneLineGroups and Position >= OneLineGroups[CurrentIndex + 1].Tick do
                    CurrentIndex += 1
                end
            end

            if CurrentIndex ~= OneLineCurrentIndex then
                OneLineCurrentIndex = CurrentIndex
                SetOneLineColors()
            end
        end
        return
    end

    if Position then
        local NotePosition = UDim2.new(0, 0, 1, Position / 2)
        Notes.Position = NotePosition
        KeySheetLayer.Position = NotePosition
    end
end

function Preview:Init(Frame)
    PreviewFrame = Frame.Preview
    PreviewFrame.BackgroundTransparency = 1
    PreviewFrame.BorderSizePixel = 0
    Notes = PreviewFrame.Notes
    NoteTemplate = Notes:FindFirstChild("Note")
    assert(NoteTemplate, "The MIDI note preview template is missing.")
    NoteTemplate.Parent = nil

    Notes.Visible = false
    KeySheetLayer = Notes:Clone()
    KeySheetLayer.Name = "KeySheetNotes"
    KeySheetLayer:ClearAllChildren()
    KeySheetLayer.Visible = false
    KeySheetLayer.Parent = PreviewFrame
end

return Preview