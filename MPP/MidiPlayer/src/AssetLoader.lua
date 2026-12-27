local AssetLoader = {}
local Environment = _G
local AssetDirectory = "MPP/Images"
local LoadedAssets = {}
local WatchedObjects = setmetatable({}, { __mode = "k" })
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

local function GetImageAssetId(Asset)
    if type(Asset) ~= "string" then
        return nil
    end

    return Asset:match("^rbxassetid://(%d+)$")
        or Asset:match("[?&]id=(%d+)")
        or Asset:match("[?&]aid=(%d+)")
        or Asset:match("rbxassetid://(%d+)")
end

local function IsPng(Content)
    return type(Content) == "string"
        and #Content > 24
        and Content:sub(1, 8) == PngSignature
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
            Headers = {
                ["User-Agent"] = "MPP",
                ["Cache-Control"] = "no-cache"
            }
        })

        if Success and type(Response) == "table" then
            local Status = tonumber(Response.StatusCode or Response.Status or 0)
            local Body = Response.Body or Response.body
            if type(Body) == "string" and Body ~= "" and (Status == 0 or Status >= 200 and Status < 300 or Response.Success == true) then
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
    local Url = "https://thumbnails.roblox.com/v1/assets?assetIds="
        .. AssetId
        .. "&returnPolicy=PlaceHolder&size=420x420&format=Png"
    local Content = RequestContent(Url)

    if not Content then
        return nil
    end

    local Success, Data = pcall(function()
        return HttpService:JSONDecode(Content)
    end)

    if not Success or type(Data) ~= "table" or type(Data.data) ~= "table" then
        return nil
    end

    local Entry = Data.data[1]
    if type(Entry) == "table" and type(Entry.imageUrl) == "string" then
        return Entry.imageUrl
    end

    return nil
end

local function DownloadAsset(AssetId, Path)
    if isfile(Path) then
        local ReadSuccess, Existing = pcall(readfile, Path)
        if ReadSuccess and IsPng(Existing) then
            return true
        end
    end

    EnsureAssetDirectory()

    local Content = RequestContent("https://assetdelivery.roblox.com/v1/asset/?id=" .. AssetId)
    if not IsPng(Content) then
        local ThumbnailUrl = GetThumbnailUrl(AssetId)
        if ThumbnailUrl then
            Content = RequestContent(ThumbnailUrl)
        end
    end

    if not IsPng(Content) then
        warn("MPP could not retrieve a valid PNG image for asset " .. AssetId)
        return false
    end

    local Success = pcall(writefile, Path, Content)
    if not Success or not isfile(Path) then
        return false
    end

    local ReadSuccess, SavedContent = pcall(readfile, Path)
    return ReadSuccess and IsPng(SavedContent)
end

function AssetLoader:Get(Asset)
    local AssetId = GetImageAssetId(Asset)
    if not AssetId then
        return Asset
    end

    if LoadedAssets[AssetId] then
        return LoadedAssets[AssetId]
    end

    local AssetFunction = GetAssetFunction()
    if not AssetFunction then
        return Asset
    end

    local Path = AssetDirectory .. "/" .. AssetId .. ".png"
    if not DownloadAsset(AssetId, Path) then
        warn("MPP could not cache image asset " .. AssetId)
        return Asset
    end

    local Success, CustomAsset = pcall(AssetFunction, Path)
    if Success and type(CustomAsset) == "string" and CustomAsset ~= "" then
        LoadedAssets[AssetId] = CustomAsset
        return CustomAsset
    end

    warn("MPP could not load local image asset " .. AssetId)
    return Asset
end

local function ApplyObject(Self, Object)
    if WatchedObjects[Object] then
        return
    end
    WatchedObjects[Object] = true

    local Applying = {}

    local function ApplyProperty(Property)
        if Applying[Property] then
            return
        end

        local Success, Current = pcall(function()
            return Object[Property]
        end)

        if not Success or type(Current) ~= "string" then
            return
        end

        local AssetId = GetImageAssetId(Current)
        if not AssetId then
            return
        end

        local Loaded = Self:Get(Current)
        if Loaded == Current then
            return
        end

        Applying[Property] = true
        pcall(function()
            Object[Property] = Loaded
        end)
        Applying[Property] = nil
    end

    for _, Property in ipairs(ImageProperties) do
        ApplyProperty(Property)
        pcall(function()
            Object:GetPropertyChangedSignal(Property):Connect(function()
                ApplyProperty(Property)
            end)
        end)
    end
end

function AssetLoader:Apply(Target)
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
