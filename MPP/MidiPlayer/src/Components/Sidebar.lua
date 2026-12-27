local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Thread = require(MidiPlayer.Util.Thread)
local Controller = require(MidiPlayer.Components.Controller)
local FastTween = require(MidiPlayer.FastTween)

local Sidebar = {}
local Elements = {}
local FavoriteButtons = {}
local TweenSettings = { 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out }
local MidiDirectory = "MPP/Midi"
local FavoritesPath = "MPP/favorites.json"
local LegacyFavoritesPath = "MIDIV1.4/favorites.json"
local HttpService = game:GetService("HttpService")
local Favorites = {}
local SidebarFrame
local SongTemplate
local SearchBox

local function LoadFavorites()
    Favorites = {}
    if type(isfile) ~= "function" or type(readfile) ~= "function" then
        return
    end
    local SourcePath = FavoritesPath
    if not isfile(FavoritesPath) and isfile(LegacyFavoritesPath) then
        SourcePath = LegacyFavoritesPath
    end
    local Success, Raw = pcall(readfile, SourcePath)
    if not Success or type(Raw) ~= "string" then
        return
    end
    local DecodeSuccess, Data = pcall(function()
        return HttpService:JSONDecode(Raw)
    end)
    if not DecodeSuccess or type(Data) ~= "table" then
        return
    end
    for FilePath, IsFavorite in pairs(Data) do
        if type(FilePath) == "string" and IsFavorite == true then
            local NormalizedPath = FilePath:gsub("\\", "/"):gsub("^MIDIV1%.4/midi/", "MPP/Midi/")
            Favorites[NormalizedPath] = true
        end
    end
end

local function SaveFavorites()
    if type(writefile) ~= "function" then
        return false
    end
    local Success, Encoded = pcall(function()
        return HttpService:JSONEncode(Favorites)
    end)
    if not Success then
        return false
    end
    local WriteSuccess = pcall(writefile, FavoritesPath, Encoded)
    return WriteSuccess
end

local function GetFileName(FilePath)
    return FilePath:match("([^/\\]+)$") or FilePath
end

local function IsSupportedFile(FilePath)
    local FileName = GetFileName(FilePath):lower()
    return FileName:match("%.mid$") ~= nil
        or FileName:match("%.midi$") ~= nil
        or FileName:match("%.mp3$") ~= nil
end

local function GetDisplayName(FilePath)
    local FileName = GetFileName(FilePath)
    FileName = FileName:gsub("%.[Mm][Ii][Dd][Ii]%.[Mm][Pp]3$", "")
    FileName = FileName:gsub("%.[Mm][Pp]3$", "")
    FileName = FileName:gsub("%.[Mm][Ii][Dd][Ii]$", "")
    FileName = FileName:gsub("%.[Mm][Ii][Dd]$", "")
    return FileName
end

local function GetFiles()
    if type(listfiles) ~= "function" then
        return {}
    end
    local Success, Files = pcall(listfiles, MidiDirectory)
    if not Success or type(Files) ~= "table" then
        warn("MPP could not list files in " .. MidiDirectory .. ". Check executor filesystem support.")
        return {}
    end
    local SupportedFiles = {}
    for _, FilePath in ipairs(Files) do
        if type(FilePath) == "string" and IsSupportedFile(FilePath) then
            SupportedFiles[#SupportedFiles + 1] = FilePath
        end
    end
    table.sort(SupportedFiles, function(Left, Right)
        return GetFileName(Left):lower() < GetFileName(Right):lower()
    end)
    return SupportedFiles
end

function Sidebar:CreateElement(FilePath)
    if not IsSupportedFile(FilePath) then
        return
    end

    local Element = SongTemplate:Clone()
    Element.Name = FilePath
    Element.Active = true
    Element.Selectable = true
    Element.Title.Text = GetDisplayName(FilePath)

    for _, Descendant in ipairs(Element:GetDescendants()) do
        if Descendant:IsA("GuiObject") then
            Descendant.Active = false
        end
    end

    local Title = Element:FindFirstChild("Title", true)
    if Title and Title:IsA("TextLabel") then
        Title.Size = UDim2.new(Title.Size.X.Scale, Title.Size.X.Offset - 30, Title.Size.Y.Scale, Title.Size.Y.Offset)
        Title.TextTruncate = Enum.TextTruncate.AtEnd
    end

    local FavoriteButton = Instance.new("TextButton")
    FavoriteButton.Name = "Favorite"
    FavoriteButton.AnchorPoint = Vector2.new(1, 0)
    FavoriteButton.Position = UDim2.new(1, -2, 0, 0)
    FavoriteButton.Size = UDim2.new(0, 28, 1, 0)
    FavoriteButton.BackgroundTransparency = 1
    FavoriteButton.BorderSizePixel = 0
    FavoriteButton.AutoButtonColor = false
    FavoriteButton.Font = Enum.Font.Gotham
    FavoriteButton.Text = Favorites[FilePath] and "❤︎⁠" or "♡"
    FavoriteButton.TextColor3 = Color3.new(1, 1, 1)
    FavoriteButton.TextSize = 22
    FavoriteButton.TextStrokeTransparency = 1
    FavoriteButton.ZIndex = math.max(Element.ZIndex, Title and Title.ZIndex or Element.ZIndex) + 2
    FavoriteButton.Active = true
    FavoriteButton.Selectable = false
    FavoriteButton.Parent = Element
    FavoriteButtons[FilePath] = FavoriteButton

    Elements[FilePath] = Element
    local CurrentSong = Controller.CurrentSong
    local Selected = CurrentSong and CurrentSong.Path == FilePath
    Element.Selection.Size = UDim2.fromOffset(3, Selected and 16 or 0)

    Element.InputBegan:Connect(function(Input)
        local InputType = Input.UserInputType
        if InputType ~= Enum.UserInputType.MouseButton1 and InputType ~= Enum.UserInputType.Touch then
            return
        end

        local PressPosition = Input.Position
        local HeartPosition = FavoriteButton.AbsolutePosition
        local HeartSize = FavoriteButton.AbsoluteSize
        local OnFavorite = PressPosition.X >= HeartPosition.X
            and PressPosition.X <= HeartPosition.X + HeartSize.X
            and PressPosition.Y >= HeartPosition.Y
            and PressPosition.Y <= HeartPosition.Y + HeartSize.Y
        if OnFavorite then
            return
        end

        FastTween(Element, TweenSettings, { BackgroundTransparency = 0.5 })
        local Success, ErrorMessage = pcall(function()
            Controller:Select(FilePath)
        end)
        if not Success then
            warn("MPP could not load " .. GetFileName(FilePath) .. ": " .. tostring(ErrorMessage))
            FastTween(Element, TweenSettings, { BackgroundTransparency = 1 })
        end
    end)

    FavoriteButton.Activated:Connect(function()
        if Favorites[FilePath] then
            Favorites[FilePath] = nil
        else
            Favorites[FilePath] = true
        end
        FavoriteButton.Text = Favorites[FilePath] and "♥" or "♡"
        SaveFavorites()
        self:Update()
    end)

    Element.InputEnded:Connect(function(Input)
        local InputType = Input.UserInputType
        if InputType == Enum.UserInputType.MouseButton1 or InputType == Enum.UserInputType.Touch then
            FastTween(Element, TweenSettings, { BackgroundTransparency = 0.75 })
        end
    end)

    Element.MouseEnter:Connect(function()
        FastTween(Element, TweenSettings, { BackgroundTransparency = 0.75 })
    end)

    Element.MouseLeave:Connect(function()
        FastTween(Element, TweenSettings, { BackgroundTransparency = 1 })
    end)

    Element.Parent = SidebarFrame.Songs
end
function Sidebar:Filter(Query)
    Query = tostring(Query or ""):lower()
    local VisibleCount = 0

    for FilePath, Element in pairs(Elements) do
        local FileName = GetFileName(FilePath):lower()
        local DisplayName = GetDisplayName(FilePath):lower()
        local Matches = Query == ""
            or FileName:find(Query, 1, true) ~= nil
            or DisplayName:find(Query, 1, true) ~= nil

        Element.Visible = Matches
        Element.Size = UDim2.new(1, 0, 0, Matches and 32 or 0)

        local FavoriteButton = FavoriteButtons[FilePath]
        if FavoriteButton then
            FavoriteButton.Visible = Matches
            FavoriteButton.Active = Matches
        end

        if Matches then
            VisibleCount = VisibleCount + 1
        end
    end

    SidebarFrame.Songs.CanvasSize = UDim2.fromOffset(0, VisibleCount * 32)
end

function Sidebar:Update()
    local Files = GetFiles()
    table.sort(Files, function(Left, Right)
        local LeftFavorite = Favorites[Left] == true
        local RightFavorite = Favorites[Right] == true
        if LeftFavorite ~= RightFavorite then
            return LeftFavorite
        end
        return GetFileName(Left):lower() < GetFileName(Right):lower()
    end)

    local Existing = {}
    for _, FilePath in ipairs(Files) do
        Existing[FilePath] = true
    end

    for FilePath, Element in pairs(Elements) do
        if not Existing[FilePath] or not Element.Parent then
            Elements[FilePath] = nil
            FavoriteButtons[FilePath] = nil
            Element:Destroy()
        end
    end

    for Index, FilePath in ipairs(Files) do
        if not Elements[FilePath] then
            self:CreateElement(FilePath)
        end
        local Element = Elements[FilePath]
        if Element then
            Element.LayoutOrder = Index
            local FavoriteButton = FavoriteButtons[FilePath]
            if FavoriteButton then
                FavoriteButton.Text = Favorites[FilePath] and "♥" or "♡"
            end
        end
    end

    self:Filter(SearchBox.Text)
end
function Sidebar:GetMidiFiles()
    local MidiFiles = {}
    for _, FilePath in ipairs(GetFiles()) do
        local LowerName = GetFileName(FilePath):lower()
        if LowerName:match("%.mid$") or LowerName:match("%.midi$") then
            MidiFiles[#MidiFiles + 1] = FilePath
        end
    end
    return MidiFiles
end

function Sidebar:Init(Frame)
    LoadFavorites()
    SidebarFrame = Frame.Sidebar
    SongTemplate = SidebarFrame.Songs.Song
    SongTemplate.Parent = nil
    SearchBox = SidebarFrame.Search

    local SearchAbsolutePosition = SearchBox.AbsolutePosition
    local SearchAbsoluteSize = SearchBox.AbsoluteSize
    local FrameAbsolutePosition = Frame.AbsolutePosition
    SearchBox.Parent = Frame
    SearchBox.AnchorPoint = Vector2.zero
    SearchBox.Position = UDim2.fromOffset(
        SearchAbsolutePosition.X - FrameAbsolutePosition.X,
        SearchAbsolutePosition.Y - FrameAbsolutePosition.Y
    )
    SearchBox.Size = UDim2.fromOffset(SearchAbsoluteSize.X, SearchAbsoluteSize.Y)
    SearchBox.ZIndex = 10

    for _, Descendant in ipairs(SearchBox:GetDescendants()) do
        if Descendant:IsA("GuiObject") then
            Descendant.ZIndex = 10
        end
    end

    SidebarFrame.Visible = SearchBox.Text == ""

    SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
        SidebarFrame.Visible = SearchBox.Text == ""
        self:Filter(SearchBox.Text)
    end)

    Controller.FileLoaded:Connect(function(Song)
        for FilePath, Element in pairs(Elements) do
            local Selected = FilePath == Song.Path
            FastTween(Element.Selection, TweenSettings, {
                Size = UDim2.fromOffset(3, Selected and 16 or 0)
            })
        end
    end)

    Thread.DelayRepeat(1, self.Update, self)
    self:Update()
end

return Sidebar
