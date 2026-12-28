local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Thread = require(MidiPlayer.Util.Thread)
local Controller = require(MidiPlayer.Components.Controller)
local FastTween = require(MidiPlayer.FastTween)
local AssetLoader = require(MidiPlayer.AssetLoader)

local Sidebar = {}
local Elements = {}
local FavoriteButtons = {}
local PinIcons = {}
local FavoriteImage = "rbxassetid://121106070017957"
local NonFavoriteImage = "rbxassetid://71023809654860"
local PinnedImage = "rbxassetid://116814387809557"
local UnpinnedImage = "rbxassetid://83047670009544"
local RainingTacosPath = "MPP/Midi/Raining Tacos - Parry Gripp.mid"
local PinStatePath = "MPP/raining-tacos-pin.json"
local TweenSettings = { 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out }
local MidiDirectory = "MPP/Midi"
local FavoritesPath = "MPP/favorites.json"
local LegacyFavoritesPath = "MIDIV1.4/favorites.json"
local HttpService = game:GetService("HttpService")
local Favorites = {}
local RainingTacosPinned = true
local SidebarFrame
local SongTemplate
local SearchBox
local SearchActive = false
local SavedCanvasPosition
local ScrollRestoreGeneration = 0

local function GetFavoriteKey(FilePath)
    local NormalizedPath = tostring(FilePath or ""):gsub("\\", "/")
    local FileName = NormalizedPath:match("([^/]+)$") or NormalizedPath
    return MidiDirectory .. "/" .. FileName
end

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
            Favorites[GetFavoriteKey(FilePath)] = true
        end
    end
end

local function SaveFavorites()
    if type(writefile) ~= "function" then
        return false
    end

    if type(isfolder) == "function" then
        local FolderCheck, FolderExists = pcall(isfolder, "MPP")
        if FolderCheck and not FolderExists and type(makefolder) == "function" then
            local FolderCreated = pcall(makefolder, "MPP")
            if not FolderCreated then
                local RetryCheck, RetryExists = pcall(isfolder, "MPP")
                if not RetryCheck or not RetryExists then
                    return false
                end
            end
        end
    end

    local EncodeSuccess, Encoded = pcall(function()
        return HttpService:JSONEncode(Favorites)
    end)
    if not EncodeSuccess then
        return false
    end

    local WriteSuccess, WriteResult = pcall(writefile, FavoritesPath, Encoded)
    if not WriteSuccess or WriteResult == false then
        return false
    end

    if type(readfile) == "function" then
        local VerifySuccess, SavedContent = pcall(readfile, FavoritesPath)
        if not VerifySuccess or SavedContent ~= Encoded then
            return false
        end
    end

    return true
end

local function LoadPinState()
    RainingTacosPinned = true
end

local function SavePinState()
    if type(writefile) ~= "function" then
        return false
    end
    local Success, Encoded = pcall(function()
        return HttpService:JSONEncode({ Pinned = RainingTacosPinned })
    end)
    if not Success then
        return false
    end
    local WriteSuccess = pcall(writefile, PinStatePath, Encoded)
    return WriteSuccess
end

local function SetPinAppearance(PinIcon)
    if not PinIcon then
        return
    end
    local PinAsset = RainingTacosPinned and PinnedImage or UnpinnedImage
    local PinAssetId = RainingTacosPinned and "116814387809557" or "83047670009544"
    local PinThumbnail = "rbxthumb://type=Asset&id=" .. PinAssetId .. "&w=420&h=420"
    AssetLoader:BindNative(PinIcon, "Image", PinAsset, PinThumbnail)
    PinIcon.ImageRectSize = Vector2.zero
    PinIcon.ImageRectOffset = Vector2.zero
    PinIcon.ImageTransparency = 0
    PinIcon.BackgroundTransparency = 1
    PinIcon.BorderSizePixel = 0
    PinIcon.ImageColor3 = Color3.new(1, 1, 1)
    PinIcon.ScaleType = Enum.ScaleType.Fit
    PinIcon.ZIndex = math.max(PinIcon.Parent.ZIndex, PinIcon.Parent:FindFirstChild("Title", true) and PinIcon.Parent:FindFirstChild("Title", true).ZIndex or 1) + 2
    PinIcon.Active = true
    if PinIcon:IsA("GuiButton") then
        PinIcon.AutoButtonColor = false
    end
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
    AssetLoader:Bind(FavoriteButton, "Image", Favorites[GetFavoriteKey(FilePath)] and FavoriteImage or NonFavoriteImage)
    FavoriteButton.ImageRectSize = Vector2.zero
    FavoriteButton.ImageRectOffset = Vector2.zero
    FavoriteButton.ImageTransparency = 0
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

    local SongIcon = Element:FindFirstChild("Icon", true)
    if SongIcon and SongIcon:IsA("ImageLabel") then
        AssetLoader:BindNative(
            SongIcon,
            "Image",
            "rbxassetid://5915498345",
            "rbxthumb://type=Asset&id=5915498345&w=420&h=420"
        )
        SongIcon.ImageTransparency = 0
        SongIcon.ImageRectSize = Vector2.zero
        SongIcon.ImageRectOffset = Vector2.zero
        SongIcon.ImageColor3 = Color3.new(1, 1, 1)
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
    FavoriteButton.ImageRectSize = Vector2.zero
    FavoriteButton.ImageRectOffset = Vector2.zero
    FavoriteButton.ScaleType = Enum.ScaleType.Fit
    FavoriteButton.ZIndex = math.max(Element.ZIndex, Title and Title.ZIndex or Element.ZIndex) + 2
    FavoriteButton.Active = true
    FavoriteButton.Selectable = false
    FavoriteButton.Parent = Element

    FavoriteButtons[FilePath] = FavoriteButton
    SetFavoriteAppearance(FilePath, FavoriteButton)

    if FilePath == RainingTacosPath then
        local PinIcon
        for _, Descendant in ipairs(Element:GetDescendants()) do
            if Descendant:IsA("ImageLabel") and Descendant.Name ~= "Selection" then
                PinIcon = Descendant
                break
            end
        end
        if not PinIcon then
            PinIcon = Instance.new("ImageButton")
            PinIcon.Name = "RainingTacosPin"
            PinIcon.AnchorPoint = Vector2.new(0, 0.5)
            PinIcon.Position = UDim2.new(0, 6, 0.5, 0)
            PinIcon.Size = UDim2.fromOffset(16, 16)
            PinIcon.BackgroundTransparency = 1
            PinIcon.BorderSizePixel = 0
            PinIcon.AutoButtonColor = false
            PinIcon.ScaleType = Enum.ScaleType.Fit
            PinIcon.ZIndex = math.max(Element.ZIndex, Title and Title.ZIndex or 1) + 2
            PinIcon.Parent = Element
            if Title and Title:IsA("TextLabel") then
                local TitlePosition = Title.Position
                local TitleSize = Title.Size
                Title.Position = UDim2.new(TitlePosition.X.Scale, TitlePosition.X.Offset + 20, TitlePosition.Y.Scale, TitlePosition.Y.Offset)
                Title.Size = UDim2.new(TitleSize.X.Scale, TitleSize.X.Offset - 20, TitleSize.Y.Scale, TitleSize.Y.Offset)
            end
        end
        PinIcon.Active = true
        PinIcon.Selectable = false
        PinIcons[FilePath] = PinIcon
        SetPinAppearance(PinIcon)

        local function TogglePin()
            RainingTacosPinned = not RainingTacosPinned
            SavePinState()
            SetPinAppearance(PinIcon)
            self:Update()
        end

        if PinIcon:IsA("GuiButton") then
            PinIcon.Activated:Connect(TogglePin)
        else
            PinIcon.InputBegan:Connect(function(Input)
                local InputType = Input.UserInputType
                if InputType == Enum.UserInputType.MouseButton1 or InputType == Enum.UserInputType.Touch then
                    TogglePin()
                end
            end)
        end
    end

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

        local PinIcon = PinIcons[FilePath]
        local PinPosition = PinIcon and PinIcon.AbsolutePosition
        local PinSize = PinIcon and PinIcon.AbsoluteSize
        local OnPin = PinPosition ~= nil
            and PressPosition.X >= PinPosition.X
            and PressPosition.X <= PinPosition.X + PinSize.X
            and PressPosition.Y >= PinPosition.Y
            and PressPosition.Y <= PinPosition.Y + PinSize.Y
        if OnPin then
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
        if Favorites[GetFavoriteKey(FilePath)] then
            Favorites[GetFavoriteKey(FilePath)] = nil
        else
            Favorites[GetFavoriteKey(FilePath)] = true
        end
        SetFavoriteAppearance(FilePath, FavoriteButton)
        if not SaveFavorites() then
            warn("MPP could not save favorite songs to " .. FavoritesPath .. ". Check executor file write permissions.")
        end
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
        local LeftPreset = Left == RainingTacosPath
        local RightPreset = Right == RainingTacosPath
        if LeftPreset ~= RightPreset then
            return RainingTacosPinned and LeftPreset or not RainingTacosPinned and RightPreset
        end
        local LeftFavorite = Favorites[GetFavoriteKey(Left)] == true
        local RightFavorite = Favorites[GetFavoriteKey(Right)] == true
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
            PinIcons[FilePath] = nil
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
            if FilePath == RainingTacosPath then
                SetPinAppearance(PinIcons[FilePath])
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
    LoadPinState()
    SavePinState()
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
    if Elements[RainingTacosPath] then
        local Success, ErrorMessage = pcall(function()
            Controller:Select(RainingTacosPath)
        end)
        if not Success then
            warn("MPP could not select the preset MIDI Raining Tacos - Parry Gripp: " .. tostring(ErrorMessage))
        end
    end
end

return Sidebar
