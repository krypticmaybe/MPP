local App = require(script.Components.App)

local Root = "MPP"
local MidiDirectory = Root .. "/Midi"
local ReadmePath = Root .. "/.readme-confirmed"
local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")

if not isfolder(MidiDirectory) then
    makefolder(MidiDirectory)
end

local function GetEnvironment()
    if type(getgenv) == "function" then
        local Success, Environment = pcall(getgenv)
        if Success and type(Environment) == "table" then
            return Environment
        end
    end
    return _G
end

local function GetGuiParent()
    local Environment = GetEnvironment()
    local HiddenGui = Environment.gethui or Environment.get_hidden_gui or Environment.gethiddenui
    if type(HiddenGui) == "function" then
        local Success, Parent = pcall(HiddenGui)
        if Success and Parent then
            return Parent
        end
    end
    return CoreGui
end

local function ProtectGui(Target)
    local Environment = GetEnvironment()
    local Synapse = Environment.syn
    if type(Synapse) == "table" and type(Synapse.protect_gui) == "function" then
        pcall(Synapse.protect_gui, Target)
    end
    for _, Name in ipairs({ "protectgui", "protect_gui" }) do
        local Protect = Environment[Name]
        if type(Protect) == "function" then
            pcall(Protect, Target)
        end
    end
end

local function CreateObject(ClassName, Properties, Parent)
    local Object = Instance.new(ClassName)
    for Property, Value in pairs(Properties) do
        Object[Property] = Value
    end
    Object.Parent = Parent
    return Object
end

local function CreateReadme()
    local ReadmeGui = Instance.new("ScreenGui")
    ReadmeGui.Name = "Richie0866MidiForkReadme"
    ReadmeGui.ResetOnSpawn = false
    ReadmeGui.IgnoreGuiInset = true
    ReadmeGui.DisplayOrder = 10001
    ReadmeGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local ReadmeFrame = CreateObject("Frame", {
        Name = "ReadmeFrame",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0, 350, 0, 230),
        BackgroundColor3 = Color3.fromRGB(21, 21, 21),
        BorderSizePixel = 0
    }, ReadmeGui)

    CreateObject("UICorner", {
        CornerRadius = UDim.new(0, 5)
    }, ReadmeFrame)

    local Title = CreateObject("TextLabel", {
        Name = "Title",
        Position = UDim2.fromOffset(18, 14),
        Size = UDim2.new(1, -36, 0, 27),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = "Read this first!!",
        TextColor3 = Color3.fromRGB(245, 245, 245),
        TextSize = 17,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center
    }, ReadmeFrame)

    local Description = CreateObject("TextLabel", {
        Name = "Description",
        Position = UDim2.fromOffset(18, 49),
        Size = UDim2.new(1, -36, 0, 129),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        Text = "If you wish to modify this project, make sure to read the LICENSE at the github repo. If your clueless what is the folder or where do you put the midi file find it at your executors Workspaces with a folder named MPP. Inside it, paste the mid file at another folder called Midi.",
        TextColor3 = Color3.fromRGB(220, 220, 220),
        TextSize = 12,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top
    }, ReadmeFrame)

    local Button = CreateObject("TextButton", {
        Name = "Next",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -18, 1, -14),
        Size = UDim2.fromOffset(92, 28),
        BackgroundColor3 = Color3.fromRGB(48, 48, 48),
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Font = Enum.Font.GothamSemibold,
        Text = "Next",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 12
    }, ReadmeFrame)

    CreateObject("UICorner", {
        CornerRadius = UDim.new(0, 4)
    }, Button)

    ProtectGui(ReadmeGui)
    local ParentSuccess = pcall(function()
        ReadmeGui.Parent = GetGuiParent()
    end)

    if not ParentSuccess then
        local Player = Players.LocalPlayer
        local PlayerGui = Player and Player:FindFirstChildOfClass("PlayerGui")
        assert(PlayerGui, "This executor could not access CoreGui or PlayerGui.")
        ReadmeGui.Parent = PlayerGui
    end

    local Page = 1
    Button.Activated:Connect(function()
        if Page == 1 then
            Page = 2
            Title.Text = "Last READ ME"
            Description.Text = "Project made by Harmonica and others. Mobile support is soon.. Anyways if you got an error that this script doesn't exist or the github doesn't exist contact diffrent_. on discord. Bye!"
            Button.Text = "Confirm"
            Button.Name = "Confirm"
            return
        end

        local SaveSuccess, SaveError = pcall(writefile, ReadmePath, "confirmed")
        if not SaveSuccess then
            warn("Could not save read-me confirmation: " .. tostring(SaveError))
        end
        ReadmeGui:Destroy()
        App:Init()
    end)
end

if isfile(ReadmePath) then
    App:Init()
else
    CreateReadme()
end
