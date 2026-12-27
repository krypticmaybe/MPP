local AssetLoader = {}
local Environment = _G
local AssetDirectory = "MPP/Images"
local LoadedAssets = {}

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

local function EnsureAssetDirectory()
    if not isfolder("MPP") then
        makefolder("MPP")
    end
    if not isfolder(AssetDirectory) then
        makefolder(AssetDirectory)
    end
end

local function DownloadAsset(AssetId, Path)
    if isfile(Path) then
        return true
    end

    EnsureAssetDirectory()
    local Url = "https://assetdelivery.roblox.com/v1/asset/?id=" .. AssetId
    local Content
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
                Content = Body
            end
        elseif Success and type(Response) == "string" and Response ~= "" then
            Content = Response
        end
    end

    if not Content then
        local Success, Response = pcall(function()
            return game:HttpGet(Url)
        end)
        if Success and type(Response) == "string" and Response ~= "" then
            Content = Response
        end
    end

    if type(Content) ~= "string" or Content == "" then
        return false
    end

    local Success = pcall(writefile, Path, Content)
    return Success and isfile(Path)
end

function AssetLoader:Get(Asset)
    if type(Asset) ~= "string" then
        return Asset
    end

    local AssetId = Asset:match("^rbxassetid://(%d+)$")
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
        warn("MPP could not download image asset " .. AssetId)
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

function AssetLoader:Apply(Target)
    local Instances = { Target }
    for _, Descendant in ipairs(Target:GetDescendants()) do
        Instances[#Instances + 1] = Descendant
    end

    for _, Object in ipairs(Instances) do
        for _, Property in ipairs({ "Image", "HoverImage", "PressedImage" }) do
            local Success, Current = pcall(function()
                return Object[Property]
            end)

            if Success and type(Current) == "string" and Current:match("^rbxassetid://%d+$") then
                local Loaded = self:Get(Current)
                if Loaded ~= Current then
                    pcall(function()
                        Object[Property] = Loaded
                    end)
                end
            end
        end
    end
end

return AssetLoader
