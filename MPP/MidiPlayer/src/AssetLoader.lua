local AssetLoader = {}
local Environment = _G
local AssetDirectory = "MPP/Images"
local LoadedAssets = {}
local LoadedLocalAssets = {}
local WatchedObjects = setmetatable({}, { __mode = "k" })
local WatchedRoots = setmetatable({}, { __mode = "k" })
local QueuedAssets = {}
local AssetCallbacks = {}
local BoundProperties = setmetatable({}, { __mode = "k" })
local NativeBindings = setmetatable({}, { __mode = "k" })
local AssetQueue = {}
local ActiveWorkers = 0
local MaxWorkers = 4
local HttpService = game:GetService("HttpService")
local PngSignature = string.char(137, 80, 78, 71, 13, 10, 26, 10)
local ImageProperties = {
    "Image",
    "HoverImage",
    "PressedImage",
    "Texture",
    "TextureID",
    "TextureId"
}

if type(getgenv) == "function" then
    local Success, Result = pcall(getgenv)
    if Success and type(Result) == "table" then
        Environment = Result
    end
end

local function AddFunction(List, Candidate)
    if type(Candidate) == "function" and not table.find(List, Candidate) then
        List[#List + 1] = Candidate
    end
end

local function GetRequestFunctions()
    local Functions = {}

    for _, Name in ipairs({ "request", "http_request" }) do
        AddFunction(Functions, Environment[Name])
        AddFunction(Functions, _G[Name])
    end

    for _, Name in ipairs({ "syn", "http" }) do
        local Container = Environment[Name]
        if type(Container) == "table" then
            AddFunction(Functions, Container.request)
        end

        Container = _G[Name]
        if type(Container) == "table" then
            AddFunction(Functions, Container.request)
        end
    end

    return Functions
end

local function GetAssetFunctions()
    local Functions = {}

    for _, Name in ipairs({ "getcustomasset", "getsynasset", "getasset" }) do
        AddFunction(Functions, Environment[Name])
        AddFunction(Functions, _G[Name])
    end

    for _, ContainerName in ipairs({ "syn", "http" }) do
        local Container = Environment[ContainerName]
        if type(Container) == "table" then
            AddFunction(Functions, Container.getcustomasset)
            AddFunction(Functions, Container.getsynasset)
            AddFunction(Functions, Container.getasset)
        end

        Container = _G[ContainerName]
        if type(Container) == "table" then
            AddFunction(Functions, Container.getcustomasset)
            AddFunction(Functions, Container.getsynasset)
            AddFunction(Functions, Container.getasset)
        end
    end

    return Functions
end

local function IsRemoteAsset(Asset)
    if type(Asset) ~= "string" then
        return false
    end

    local Lower = Asset:lower()
    return Lower:match("^https?://") ~= nil
        or Lower:match("^rbxasset://") ~= nil
        or Lower:match("^rbxgameasset://") ~= nil
        or Lower:match("^rbxassetid://") ~= nil
        or Lower:match("^rbxthumb://") ~= nil
end

local function IsDirectPng(Asset)
    if type(Asset) ~= "string" then
        return false
    end

    local Lower = Asset:lower()
    return Lower:match("^https?://") ~= nil
        and Lower:match("%.png([%?#].*)?$") ~= nil
end

local function IsLocalPng(Asset)
    if type(Asset) ~= "string" or IsRemoteAsset(Asset) then
        return false
    end

    return Asset:lower():match("%.png$") ~= nil
end

local function GetImageAssetId(Asset)
    if type(Asset) ~= "string" or IsDirectPng(Asset) or IsLocalPng(Asset) then
        return nil
    end

    local Lower = Asset:lower()
    return Lower:match("rbxassetid://(%d+)")
        or Lower:match("[?&]id=(%d+)")
        or Lower:match("[?&]aid=(%d+)")
        or Lower:match("[?&]assetid=(%d+)")
end

local function ReadUInt32(Content, Position)
    local A, B, C, D = Content:byte(Position, Position + 3)
    if not D then
        return nil
    end
    return ((A * 256 + B) * 256 + C) * 256 + D
end

local function IsPng(Content)
    if type(Content) ~= "string" or #Content < 45 or Content:sub(1, 8) ~= PngSignature then
        return false
    end

    local Position = 9
    local HasHeader = false
    local HasData = false

    while Position + 11 <= #Content do
        local Length = ReadUInt32(Content, Position)
        local ChunkType = Content:sub(Position + 4, Position + 7)

        if not Length or Length > #Content - Position - 11 then
            return false
        end

        if ChunkType == "IHDR" then
            if Position ~= 9 or Length ~= 13 then
                return false
            end
            HasHeader = true
        elseif ChunkType == "IDAT" then
            HasData = true
        elseif ChunkType == "IEND" then
            return Length == 0 and HasHeader and HasData
        end

        Position = Position + Length + 12
    end

    return false
end

local function IsFile(Path)
    if type(isfile) ~= "function" then
        return false
    end

    local Success, Result = pcall(isfile, Path)
    return Success and Result == true
end

local function EnsureAssetDirectory()
    if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
        return false
    end

    if not isfolder("MPP") then
        makefolder("MPP")
    end

    if not isfolder(AssetDirectory) then
        makefolder(AssetDirectory)
    end

    return true
end

local function RequestContent(Url)
    local RequestFunctions = GetRequestFunctions()

    for _, RequestFunction in ipairs(RequestFunctions) do
        local Success, Response = pcall(RequestFunction, {
            Url = Url,
            URL = Url,
            Method = "GET",
            Timeout = 8,
            FollowRedirects = true,
            Headers = {
                ["User-Agent"] = "MPP",
                ["Cache-Control"] = "no-cache"
            }
        })

        if Success and type(Response) == "table" then
            local Status = tonumber(Response.StatusCode or Response.Status or 0)
            local Body = Response.Body or Response.body
            local AcceptedStatus = Status >= 200 and Status < 300
                or Status == 0 and Response.Success ~= false
                or Response.Success == true

            if type(Body) == "string" and Body ~= "" and AcceptedStatus then
                return Body
            end
        elseif Success and type(Response) == "string" and Response ~= "" then
            return Response
        end
    end

    local Success, Response = pcall(function()
        return game:HttpGet(Url)
    end)

    if Success and type(Response) == "string" and Response ~= "" then
        return Response
    end

    return nil
end

local function GetThumbnailUrl(AssetId)
    local Sizes = { "420x420", "250x250" }

    for _, Size in ipairs(Sizes) do
        local Url = "https://thumbnails.roblox.com/v1/assets?assetIds="
            .. AssetId
            .. "&size="
            .. Size
            .. "&format=Png&isCircular=false"

        for Attempt = 1, 2 do
            local Content = RequestContent(Url)

            if type(Content) == "string" then
                local Success, Data = pcall(function()
                    return HttpService:JSONDecode(Content)
                end)

                if Success and type(Data) == "table" and type(Data.data) == "table" then
                    for _, Entry in ipairs(Data.data) do
                        if type(Entry) == "table"
                            and tonumber(Entry.targetId) == tonumber(AssetId)
                            and Entry.state == "Completed"
                            and type(Entry.imageUrl) == "string"
                            and Entry.imageUrl ~= "" then
                            return Entry.imageUrl
                        end
                    end
                end
            end

            if Attempt < 2 then
                task.wait(0.35)
            end
        end
    end

    return nil
end

local function DeleteInvalidFile(Path)
    for _, Name in ipairs({ "delfile", "deletefile" }) do
        local DeleteFunction = Environment[Name]
        if type(DeleteFunction) == "function" then
            local Success = pcall(DeleteFunction, Path)
            if Success then
                return
            end
        end

        DeleteFunction = _G[Name]
        if type(DeleteFunction) == "function" then
            local Success = pcall(DeleteFunction, Path)
            if Success then
                return
            end
        end
    end

    if type(writefile) == "function" then
        pcall(writefile, Path, "")
    end
end

local function SavePng(Path, Content)
    if not IsPng(Content) or type(writefile) ~= "function" then
        return false
    end

    local Success = pcall(writefile, Path, Content)
    if not Success or not IsFile(Path) or type(readfile) ~= "function" then
        return false
    end

    local ReadSuccess, SavedContent = pcall(readfile, Path)
    if not ReadSuccess or not IsPng(SavedContent) then
        DeleteInvalidFile(Path)
        return false
    end

    return true
end

local function DownloadAsset(AssetId, Path)
    if IsFile(Path) and type(readfile) == "function" then
        local ReadSuccess, Existing = pcall(readfile, Path)
        if ReadSuccess and IsPng(Existing) then
            return true
        end
        DeleteInvalidFile(Path)
    end

    if not EnsureAssetDirectory() then
        warn("MPP image cache folder could not be created for asset " .. AssetId)
        return false
    end

    local DirectUrls = {
        "https://assetdelivery.roblox.com/v1/asset/?id=" .. AssetId,
        "https://www.roblox.com/asset-thumbnail/image?assetId="
            .. AssetId
            .. "&width=420&height=420&format=png"
    }

    for Attempt = 1, 3 do
        local ThumbnailUrl = GetThumbnailUrl(AssetId)

        if ThumbnailUrl then
            local ThumbnailContent = RequestContent(ThumbnailUrl)
            if SavePng(Path, ThumbnailContent) then
                return true
            end
        end

        for _, Url in ipairs(DirectUrls) do
            local Content = RequestContent(Url)
            if SavePng(Path, Content) then
                return true
            end
        end

        if Attempt < 3 then
            task.wait(0.45 * Attempt)
        end
    end

    warn("MPP could not download a valid PNG image for asset " .. AssetId)
    return false
end

local function LoadLocalPng(Path)
    if LoadedLocalAssets[Path] then
        return LoadedLocalAssets[Path]
    end

    if not IsFile(Path) then
        return nil
    end

    local AssetFunctions = GetAssetFunctions()

    for _, AssetFunction in ipairs(AssetFunctions) do
        local Success, CustomAsset = pcall(AssetFunction, Path)
        if Success and type(CustomAsset) == "string" and CustomAsset ~= "" then
            LoadedLocalAssets[Path] = CustomAsset
            return CustomAsset
        end
    end

    warn("MPP could not convert local PNG file " .. Path .. " into a Roblox asset")
    return nil
end

local function LoadAsset(AssetId)
    local AssetFunctions = GetAssetFunctions()
    if #AssetFunctions == 0 then
        return nil
    end

    local Path = AssetDirectory .. "/" .. AssetId .. ".png"
    if not DownloadAsset(AssetId, Path) then
        return nil
    end

    if type(readfile) ~= "function" then
        return nil
    end

    local ReadSuccess, Content = pcall(readfile, Path)
    if not ReadSuccess or not IsPng(Content) then
        DeleteInvalidFile(Path)
        return nil
    end

    for _, AssetFunction in ipairs(AssetFunctions) do
        local Success, CustomAsset = pcall(AssetFunction, Path)
        if Success and type(CustomAsset) == "string" and CustomAsset ~= "" then
            return CustomAsset
        end
    end

    warn("MPP could not load local PNG image asset " .. AssetId)
    return nil
end

local function StartWorker()
    while ActiveWorkers < MaxWorkers and #AssetQueue > 0 do
        local AssetId = table.remove(AssetQueue, 1)
        ActiveWorkers = ActiveWorkers + 1

        task.spawn(function()
            local Success, Result = pcall(LoadAsset, AssetId)

            if Success and type(Result) == "string" and Result ~= "" then
                LoadedAssets[AssetId] = Result
            elseif not Success then
                warn("MPP image conversion failed for asset " .. AssetId .. ": " .. tostring(Result))
            end

            QueuedAssets[AssetId] = nil

            local Callbacks = AssetCallbacks[AssetId]
            AssetCallbacks[AssetId] = nil

            if Callbacks then
                for _, Callback in ipairs(Callbacks) do
                    task.spawn(function()
                        pcall(Callback, LoadedAssets[AssetId])
                    end)
                end
            end

            ActiveWorkers = math.max(0, ActiveWorkers - 1)
            StartWorker()
        end)
    end
end

local function QueueAsset(AssetId, Callback)
    if LoadedAssets[AssetId] then
        if Callback then
            task.spawn(Callback, LoadedAssets[AssetId])
        end
        return
    end

    if Callback then
        AssetCallbacks[AssetId] = AssetCallbacks[AssetId] or {}
        AssetCallbacks[AssetId][#AssetCallbacks[AssetId] + 1] = Callback
    end

    if QueuedAssets[AssetId] then
        return
    end

    QueuedAssets[AssetId] = true
    AssetQueue[#AssetQueue + 1] = AssetId
    StartWorker()
end

function AssetLoader:BindNative(Target, Property, Asset, FallbackAsset)
    if typeof(Target) ~= "Instance" or type(Property) ~= "string" or type(Asset) ~= "string" then
        return
    end

    NativeBindings[Target] = NativeBindings[Target] or {}
    NativeBindings[Target][Property] = Asset
    BoundProperties[Target] = BoundProperties[Target] or {}
    BoundProperties[Target][Property] = nil

    pcall(function()
        Target[Property] = Asset
    end)

    task.spawn(function()
        local ContentProvider = game:GetService("ContentProvider")

        local function Preload()
            local Success = pcall(function()
                ContentProvider:PreloadAsync({ Target })
            end)

            local Loaded = false
            pcall(function()
                Loaded = Target.IsLoaded
            end)

            return Success and Loaded
        end

        for Attempt = 1, 2 do
            if Preload() then
                return
            end
            task.wait(0.4 * Attempt)
        end

        if type(FallbackAsset) ~= "string" or FallbackAsset == "" or not Target.Parent then
            return
        end

        NativeBindings[Target][Property] = FallbackAsset

        pcall(function()
            Target[Property] = FallbackAsset
        end)

        for Attempt = 1, 3 do
            if Preload() then
                return
            end
            task.wait(0.4 * Attempt)
        end
    end)
end
function AssetLoader:Bind(Target, Property, Asset)
    if typeof(Target) ~= "Instance" or type(Property) ~= "string" then
        return
    end

    local NativeProperties = NativeBindings[Target]
    if NativeProperties and NativeProperties[Property] then
        local NativeAsset = NativeProperties[Property]
        if Asset ~= NativeAsset then
            NativeProperties[Property] = Asset
            pcall(function()
                Target[Property] = Asset
            end)
            NativeProperties[Property] = Asset
        end
        return
    end

    BoundProperties[Target] = BoundProperties[Target] or {}
    local TargetBindings = BoundProperties[Target]

    if type(Asset) ~= "string" then
        TargetBindings[Property] = nil
        pcall(function()
            Target[Property] = Asset
        end)
        return
    end

    if IsDirectPng(Asset) or Asset:lower():match("^rbxasset://") or Asset:lower():match("^rbxgameasset://") then
        TargetBindings[Property] = nil
        pcall(function()
            Target[Property] = Asset
        end)
        return
    end

    if IsLocalPng(Asset) then
        TargetBindings[Property] = Asset
        local CustomAsset = LoadLocalPng(Asset)
        pcall(function()
            Target[Property] = CustomAsset or Asset
        end)
        return
    end

    local AssetId = GetImageAssetId(Asset)
    if not AssetId then
        TargetBindings[Property] = nil
        pcall(function()
            Target[Property] = Asset
        end)
        return
    end

    local CurrentBinding = TargetBindings[Property]
    local Loaded = LoadedAssets[AssetId]

    if Loaded then
        TargetBindings[Property] = AssetId
        pcall(function()
            Target[Property] = Loaded
        end)
        return
    end

    if CurrentBinding == AssetId and QueuedAssets[AssetId] then
        pcall(function()
            Target[Property] = Asset
        end)
        return
    end

    TargetBindings[Property] = AssetId
    pcall(function()
        Target[Property] = Asset
    end)

    QueueAsset(AssetId, function(CustomAsset)
        if not CustomAsset then
            return
        end

        local Bindings = BoundProperties[Target]
        if not Bindings or Bindings[Property] ~= AssetId then
            return
        end

        local Success, Current = pcall(function()
            return Target[Property]
        end)

        if not Success or GetImageAssetId(Current) ~= AssetId then
            return
        end

        pcall(function()
            Target[Property] = CustomAsset
        end)
    end)
end

function AssetLoader:Get(Asset, Callback)
    if type(Asset) ~= "string" then
        if Callback then
            task.spawn(Callback, Asset)
        end
        return Asset
    end

    if IsDirectPng(Asset) or Asset:lower():match("^rbxasset://") or Asset:lower():match("^rbxgameasset://") then
        if Callback then
            task.spawn(Callback, Asset)
        end
        return Asset
    end

    if IsLocalPng(Asset) then
        local CustomAsset = LoadLocalPng(Asset)
        local Result = CustomAsset or Asset
        if Callback then
            task.spawn(Callback, Result)
        end
        return Result
    end

    local AssetId = GetImageAssetId(Asset)
    if not AssetId then
        if Callback then
            task.spawn(Callback, Asset)
        end
        return Asset
    end

    if LoadedAssets[AssetId] then
        if Callback then
            task.spawn(Callback, LoadedAssets[AssetId])
        end
        return LoadedAssets[AssetId]
    end

    if #GetAssetFunctions() > 0 then
        QueueAsset(AssetId, Callback)
    elseif Callback then
        task.spawn(Callback, nil)
    end

    return Asset
end

local function ApplyObject(Self, Object)
    if WatchedObjects[Object] then
        return
    end

    WatchedObjects[Object] = true

    for _, Property in ipairs(ImageProperties) do
        local Success, Current = pcall(function()
            return Object[Property]
        end)

        if Success and type(Current) == "string" then
            Self:Bind(Object, Property, Current)
        end

        pcall(function()
            Object:GetPropertyChangedSignal(Property):Connect(function()
                local ReadSuccess, Latest = pcall(function()
                    return Object[Property]
                end)

                if ReadSuccess then
                    Self:Bind(Object, Property, Latest)
                end
            end)
        end)
    end
end

function AssetLoader:Apply(Target)
    if typeof(Target) ~= "Instance" or WatchedRoots[Target] then
        return
    end

    WatchedRoots[Target] = true
    ApplyObject(self, Target)

    for _, Descendant in ipairs(Target:GetDescendants()) do
        ApplyObject(self, Descendant)
    end

    Target.DescendantAdded:Connect(function(Descendant)
        ApplyObject(self, Descendant)

        for _, Child in ipairs(Descendant:GetDescendants()) do
            ApplyObject(self, Child)
        end
    end)
end

return AssetLoader
