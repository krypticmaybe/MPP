local AssetLoader = {}
local Environment = _G
local AssetDirectory = "MPP/Images"
local LoadedAssets = {}
local WatchedObjects = setmetatable({}, { __mode = "k" })
local WatchedRoots = setmetatable({}, { __mode = "k" })
local QueuedAssets = {}
local AssetCallbacks = {}
local BoundProperties = setmetatable({}, { __mode = "k" })
local AssetQueue = {}
local WorkerRunning = false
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

local function GetRequest()
    for _, Name in ipairs({ "request", "http_request" }) do
        local Candidate = Environment[Name] or _G[Name]
        if type(Candidate) == "function" then
            return Candidate
        end
    end

    for _, Name in ipairs({ "syn", "http" }) do
        local Container = Environment[Name] or _G[Name]
        if type(Container) == "table" and type(Container.request) == "function" then
            return Container.request
        end
    end

    return nil
end

local function GetAssetFunction()
    for _, Name in ipairs({ "getcustomasset", "getsynasset", "getasset" }) do
        local Candidate = Environment[Name] or _G[Name]
        if type(Candidate) == "function" then
            return Candidate
        end
    end

    return nil
end

local function IsAlreadyPng(Asset)
    return type(Asset) == "string" and Asset:lower():match("%.png[%?#]?$") ~= nil
end

local function GetImageAssetId(Asset)
    if type(Asset) ~= "string" or IsAlreadyPng(Asset) then
        return nil
    end

    return Asset:match("^rbxassetid://(%d+)$")
        or Asset:match("[?&]id=(%d+)")
        or Asset:match("[?&]aid=(%d+)")
        or Asset:match("[?&]assetId=(%d+)")
        or Asset:match("rbxassetid://(%d+)")
        or Asset:match("rbxthumb://type=[^&]+&id=(%d+)")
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

local function EnsureAssetDirectory()
    if not isfolder("MPP") then
        makefolder("MPP")
    end
    if not isfolder(AssetDirectory) then
        makefolder(AssetDirectory)
    end
end

local function RequestContent(Url)
    local RequestFunction = GetRequest()

    if RequestFunction then
        local Success, Response = pcall(RequestFunction, {
            Url = Url,
            Method = "GET",
            Timeout = 12,
            FollowRedirects = true,
            Headers = {
                ["User-Agent"] = "MPP",
                ["Cache-Control"] = "no-cache"
            }
        })

        if Success and type(Response) == "table" then
            local Status = tonumber(Response.StatusCode or Response.Status or 0)
            local Body = Response.Body or Response.body

            if type(Body) == "string"
                and Body ~= ""
                and (Status == 0 or Status >= 200 and Status < 300 or Response.Success == true) then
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
    local Sizes = { "420x420", "250x250", "150x150" }

    for _, Size in ipairs(Sizes) do
        local Url = "https://thumbnails.roblox.com/v1/assets?assetIds="
            .. AssetId
            .. "&size="
            .. Size
            .. "&format=Png&isCircular=false"

        for Attempt = 1, 3 do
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

            if Attempt < 3 then
                task.wait(0.4)
            end
        end
    end

    return nil
end

local function DeleteInvalidFile(Path)
    local DeleteFunction = Environment.delfile
        or Environment.deletefile
        or _G.delfile
        or _G.deletefile

    if type(DeleteFunction) == "function" then
        pcall(DeleteFunction, Path)
    else
        pcall(writefile, Path, "")
    end
end

local function SavePng(Path, Content)
    if not IsPng(Content) then
        return false
    end

    local Success = pcall(writefile, Path, Content)
    if not Success or not isfile(Path) then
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
    if isfile(Path) then
        local ReadSuccess, Existing = pcall(readfile, Path)
        if ReadSuccess and IsPng(Existing) then
            return true
        end
        DeleteInvalidFile(Path)
    end

    EnsureAssetDirectory()

    for Attempt = 1, 3 do
        local ThumbnailUrl = GetThumbnailUrl(AssetId)
        if ThumbnailUrl then
            local Content = RequestContent(ThumbnailUrl)
            if SavePng(Path, Content) then
                return true
            end
        end

        local DirectContent = RequestContent("https://assetdelivery.roblox.com/v1/asset/?id=" .. AssetId)
        if SavePng(Path, DirectContent) then
            return true
        end

        local LegacyContent = RequestContent(
            "https://www.roblox.com/asset-thumbnail/image?assetId="
                .. AssetId
                .. "&width=420&height=420&format=png"
        )
        if SavePng(Path, LegacyContent) then
            return true
        end

        if Attempt < 3 then
            task.wait(0.6)
        end
    end

    warn("MPP could not download a valid PNG image for asset " .. AssetId)
    return false
end

local function LoadAsset(AssetId)
    local AssetFunction = GetAssetFunction()
    if not AssetFunction then
        return nil
    end

    local Path = AssetDirectory .. "/" .. AssetId .. ".png"
    if not DownloadAsset(AssetId, Path) then
        return nil
    end

    local ReadSuccess, Content = pcall(readfile, Path)
    if not ReadSuccess or not IsPng(Content) then
        DeleteInvalidFile(Path)
        return nil
    end

    local Success, CustomAsset = pcall(AssetFunction, Path)
    if Success and type(CustomAsset) == "string" and CustomAsset ~= "" then
        return CustomAsset
    end

    warn("MPP could not load local PNG image asset " .. AssetId)
    return nil
end

local function StartWorker()
    if WorkerRunning then
        return
    end

    WorkerRunning = true

    task.spawn(function()
        while #AssetQueue > 0 do
            local AssetId = table.remove(AssetQueue, 1)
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

            task.wait()
        end

        WorkerRunning = false

        if #AssetQueue > 0 then
            StartWorker()
        end
    end)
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

function AssetLoader:Bind(Target, Property, Asset)
    if typeof(Target) ~= "Instance" or type(Property) ~= "string" then
        return
    end

    if type(Asset) ~= "string" or IsAlreadyPng(Asset) then
        BoundProperties[Target] = BoundProperties[Target] or {}
        BoundProperties[Target][Property] = nil
        pcall(function()
            Target[Property] = Asset
        end)
        return
    end

    local AssetId = GetImageAssetId(Asset)
    if not AssetId then
        BoundProperties[Target] = BoundProperties[Target] or {}
        BoundProperties[Target][Property] = nil
        pcall(function()
            Target[Property] = Asset
        end)
        return
    end

    BoundProperties[Target] = BoundProperties[Target] or {}
    local TargetBindings = BoundProperties[Target]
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
    if type(Asset) ~= "string" or IsAlreadyPng(Asset) then
        if Callback then
            task.spawn(Callback, Asset)
        end
        return Asset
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

    if GetAssetFunction() then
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
    if WatchedRoots[Target] then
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
