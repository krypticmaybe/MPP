local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Thread = require(MidiPlayer.Util.Thread)
local Controller = require(MidiPlayer.Components.Controller)
local FastTween = require(MidiPlayer.FastTween)

local Sidebar = {}
local Elements = {}
local FavoriteButtons = {}
local FavoriteAnimationTokens = {}
local FavoriteSpriteSheet = "rbxassetid://122318937057915"
local NonFavoriteImage = "rbxassetid://71023809654860"
local TweenSettings = { 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out }
local MidiDirectory = "MPP/Midi"
local FavoritesPath = "MPP/favorites.json"
local LegacyFavoritesPath = "MIDIV1.4/favorites.json"
local HttpService = game:GetService("HttpService")
local ContentProvider = game:GetService("ContentProvider")
local Favorites = {}
local SidebarFrame
local SongTemplate
local SearchBox
local SearchActive = false
local SavedCanvasPosition
local ScrollRestoreGeneration = 0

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

local function SetFavoriteAppearance(FilePath, FavoriteButton)
    local FavoriteViewport = FavoriteButton:FindFirstChild("FavoriteViewport")
    local FavoriteSprite = FavoriteViewport and FavoriteViewport:FindFirstChild("FavoriteSprite")
    if not FavoriteViewport or not FavoriteSprite then
        return
    end

    if Favorites[FilePath] then
        FavoriteButton.ImageTransparency = 1
        FavoriteSprite.Image = FavoriteSpriteSheet
        FavoriteSprite.ImageTransparency = 0
        FavoriteViewport.Visible = true

        if FavoriteAnimationTokens[FilePath] then
            return
        end

        local AnimationToken = {}
        FavoriteAnimationTokens[FilePath] = AnimationToken

        task.spawn(function()
            local Loaded = pcall(function()
                ContentProvider:PreloadAsync({ FavoriteSprite }, function(AssetId, FetchStatus)
                    if FetchStatus ~= Enum.AssetFetchStatus.Success then
                        warn("MPP could not load favourite spritesheet " .. FavoriteSpriteSheet .. ": " .. tostring(FetchStatus))
                    end
                end)
            end)

            if not Loaded then
                warn("MPP could not preload favourite spritesheet " .. FavoriteSpriteSheet)
            end

            local SpriteIndex = 0

            while FavoriteAnimationTokens[FilePath] == AnimationToken
                and FavoriteButton.Parent
                and FavoriteViewport.Parent
                and Favorites[FilePath] do
                local Column = SpriteIndex % 4
                local Row = math.floor(SpriteIndex / 4)

                FavoriteSprite.Position = UDim2.new(-Column, 0, -Row, 0)
                SpriteIndex = (SpriteIndex + 1) % 16

                task.wait(1 / 12)
            end
        end)
    else
        FavoriteAnimationTokens[FilePath] = nil
        FavoriteViewport.Visible = false
        FavoriteButton.Image = NonFavoriteImage
        FavoriteButton.ImageTransparency = 0
    end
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

    local FavoriteButton = Instance.new("ImageButton")
    FavoriteButton.Name = "Favorite"
    FavoriteButton.AnchorPoint = Vector2.new(1, 0.5)
    FavoriteButton.Position = UDim2.new(1, -2, 0.5, 0)
    FavoriteButton.Size = UDim2.fromOffset(24, 24)
    FavoriteButton.BackgroundTransparency = 1
    FavoriteButton.BorderSizePixel = 0
    FavoriteButton.AutoButtonColor = false
    FavoriteButton.Image = NonFavoriteImage
    FavoriteButton.ImageColor3 = Color3.new(1, 1, 1)
    FavoriteButton.ScaleType = Enum.ScaleType.Fit
    FavoriteButton.ClipsDescendants = true
    FavoriteButton.ZIndex = math.max(Element.ZIndex, Title and Title.ZIndex or Element.ZIndex) + 2
    FavoriteButton.Active = true
    FavoriteButton.Selectable = false
    FavoriteButton.Parent = Element

    local FavoriteViewport = Instance.new("Frame")
    FavoriteViewport.Name = "FavoriteViewport"
    FavoriteViewport.BackgroundTransparency = 1
    FavoriteViewport.BorderSizePixel = 0
    FavoriteViewport.ClipsDescendants = true
    FavoriteViewport.Size = UDim2.fromScale(1, 1)
    FavoriteViewport.Position = UDim2.fromScale(0, 0)
    FavoriteViewport.Visible = false
    FavoriteViewport.Active = false
    FavoriteViewport.ZIndex = FavoriteButton.ZIndex + 1
    FavoriteViewport.Parent = FavoriteButton

    local FavoriteSprite = Instance.new("ImageLabel")
    FavoriteSprite.Name = "FavoriteSprite"
    FavoriteSprite.BackgroundTransparency = 1
    FavoriteSprite.BorderSizePixel = 0
    FavoriteSprite.Image = FavoriteSpriteSheet
    FavoriteSprite.ImageColor3 = Color3.new(1, 1, 1)
    FavoriteSprite.ScaleType = Enum.ScaleType.Stretch
    FavoriteSprite.Size = UDim2.fromScale(4, 4)
    FavoriteSprite.Position = UDim2.fromScale(0, 0)
    FavoriteSprite.Visible = true
    FavoriteSprite.Active = false
    FavoriteSprite.ZIndex = FavoriteViewport.ZIndex + 1
    FavoriteSprite.Parent = FavoriteViewport

    FavoriteButtons[FilePath] = FavoriteButton
    SetFavoriteAppearance(FilePath, FavoriteButton)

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
        SetFavoriteAppearance(FilePath, FavoriteButton)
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
function Sidebar:Filter(Query, ResetScroll)
    Query = tostring(Query or ""):lower()
    local Songs = SidebarFrame.Songs
    local IsSearching = Query ~= ""
    local WasSearching = SearchActive
    local RestorePosition
    local RestoreGeneration

    if IsSearching and not SearchActive then
        SavedCanvasPosition = Songs.CanvasPosition
        SearchActive = true
        ScrollRestoreGeneration = ScrollRestoreGeneration + 1
    elseif not IsSearching and SearchActive then
        SearchActive = false
        RestorePosition = SavedCanvasPosition
        SavedCanvasPosition = nil
        ScrollRestoreGeneration = ScrollRestoreGeneration + 1
        RestoreGeneration = ScrollRestoreGeneration
    elseif IsSearching and ResetScroll then
        ScrollRestoreGeneration = ScrollRestoreGeneration + 1
    end

    local VisibleCount = 0

    for FilePath, Element in pairs(Elements) do
        local FileName = GetFileName(FilePath):lower()
        local DisplayName = tostring(Element.Title.Text or GetDisplayName(FilePath)):lower()
        local Matches = not IsSearching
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

    Songs.CanvasSize = UDim2.fromOffset(0, VisibleCount * 32)

    if IsSearching and (not WasSearching or ResetScroll) then
        Songs.CanvasPosition = Vector2.new(Songs.CanvasPosition.X, 0)
    elseif RestorePosition then
        task.defer(function()
            if SearchActive or ScrollRestoreGeneration ~= RestoreGeneration then
                return
            end

            local MaximumY = math.max(0, Songs.AbsoluteCanvasSize.Y - Songs.AbsoluteWindowSize.Y)
            Songs.CanvasPosition = Vector2.new(
                RestorePosition.X,
                math.clamp(RestorePosition.Y, 0, MaximumY)
            )
        end)
    end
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
            FavoriteAnimationTokens[FilePath] = nil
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
                SetFavoriteAppearance(FilePath, FavoriteButton)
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
    SearchBox.ZIndex = 5

    for _, Descendant in ipairs(SearchBox:GetDescendants()) do
        if Descendant:IsA("GuiObject") then
            Descendant.ZIndex = 6
        end
    end

    SidebarFrame.Visible = true

    SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
        self:Filter(SearchBox.Text, true)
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
