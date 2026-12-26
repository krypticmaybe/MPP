local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
local Thread = require(MidiPlayer.Util.Thread)
local Controller = require(MidiPlayer.Components.Controller)
local FastTween = require(MidiPlayer.FastTween)

local Sidebar = {}
local Elements = {}
local TweenSettings = { 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out }
local MidiDirectory = "MIDIV1.4/midi"
local SidebarFrame
local SongTemplate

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
        warn("MIDIV1.4 could not list files in " .. MidiDirectory .. ". Check executor filesystem support.")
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

    Elements[FilePath] = Element
    local CurrentSong = Controller.CurrentSong
    local Selected = CurrentSong and CurrentSong.Path == FilePath
    Element.Selection.Size = UDim2.fromOffset(3, Selected and 16 or 0)

    Element.InputBegan:Connect(function(Input)
        local InputType = Input.UserInputType
        if InputType ~= Enum.UserInputType.MouseButton1 and InputType ~= Enum.UserInputType.Touch then
            return
        end

        FastTween(Element, TweenSettings, { BackgroundTransparency = 0.5 })
        local Success, ErrorMessage = pcall(function()
            Controller:Select(FilePath)
        end)
        if not Success then
            warn("MIDIV1.4 could not load " .. GetFileName(FilePath) .. ": " .. tostring(ErrorMessage))
            FastTween(Element, TweenSettings, { BackgroundTransparency = 1 })
        end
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
    for FilePath, Element in pairs(Elements) do
        local FileName = GetFileName(FilePath):lower()
        local Matches = Query == "" or FileName:find(Query, 1, true) ~= nil
        Element.Visible = Matches
        Element.Size = UDim2.new(1, 0, 0, Matches and 32 or 0)
    end
end

function Sidebar:Update()
    local Files = GetFiles()
    local Existing = {}
    for _, FilePath in ipairs(Files) do
        Existing[FilePath] = true
    end

    for FilePath, Element in pairs(Elements) do
        if not Existing[FilePath] or not Element.Parent then
            Elements[FilePath] = nil
            Element:Destroy()
        end
    end

    for _, FilePath in ipairs(Files) do
        if not Elements[FilePath] then
            self:CreateElement(FilePath)
        end
    end

    SidebarFrame.Songs.CanvasSize = UDim2.fromOffset(0, #Files * 32)
    self:Filter(SidebarFrame.Search.Text)
end

function Sidebar:Init(Frame)
    SidebarFrame = Frame.Sidebar
    SongTemplate = SidebarFrame.Songs.Song
    SongTemplate.Parent = nil

    SidebarFrame.Search.Parent = SidebarFrame
    SidebarFrame.Search.Position = UDim2.new(0, 7, 0, 7)
    SidebarFrame.Search.Size = UDim2.new(1, -14, 0, 32)
    SidebarFrame.Search.AnchorPoint = Vector2.new(0, 0)
    SidebarFrame.Search.ZIndex = 5
    SidebarFrame.Songs.Position = UDim2.new(0, 7, 0, 46)
    SidebarFrame.Songs.Size = UDim2.new(1, -14, 1, -53)
    SidebarFrame.Songs.AnchorPoint = Vector2.new(0, 0)
    SidebarFrame.Songs.ZIndex = 1

    SidebarFrame.Search:GetPropertyChangedSignal("Text"):Connect(function()
        self:Filter(SidebarFrame.Search.Text)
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