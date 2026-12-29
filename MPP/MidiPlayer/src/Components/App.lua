local App = {}

local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MidiPlayer = script:FindFirstAncestor("MidiPlayer")
assert(MidiPlayer, "MidiPlayer folder not found. Keep the MPP folder structure intact.")
local AssetLoader = require(MidiPlayer:WaitForChild("AssetLoader"))
local Maid = require(MidiPlayer:WaitForChild("Util"):WaitForChild("Maid"))
local AppMaid = Maid.new()
local AppGeneration = 0

local FastDraggable = require(MidiPlayer:WaitForChild("FastDraggable"))
local Components = MidiPlayer:WaitForChild("Components")
local Controller = require(Components:WaitForChild("Controller"))
local Sidebar = require(Components:WaitForChild("Sidebar"))
local Preview = require(Components:WaitForChild("Preview"))
local Gui = MidiPlayer:WaitForChild("Assets"):WaitForChild("ScreenGui")

assert(Gui:IsA("ScreenGui"), "Expected a ScreenGui in MidiPlayer/Assets.")
Gui.Name = "Richie0866 Midi's Fork"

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

local function ApplyMobileScale(Frame)
    local Camera = Workspace.CurrentCamera
    if not Camera then
        return
    end
    local FrameSize = Frame.AbsoluteSize
    local ViewportSize = Camera.ViewportSize
    if FrameSize.X <= 0 or FrameSize.Y <= 0 then
        return
    end
    local AvailableWidth = math.max(220, ViewportSize.X - 24)
    local AvailableHeight = math.max(220, ViewportSize.Y - 24)
    local Scale = math.clamp(math.min(1, AvailableWidth / FrameSize.X, AvailableHeight / FrameSize.Y), 0.45, 1)
    local ScaleObject = Frame:FindFirstChildOfClass("UIScale")
    if not ScaleObject then
        ScaleObject = Instance.new("UIScale")
        ScaleObject.Name = "MIDIV14Scale"
        ScaleObject.Parent = Frame
    end
    ScaleObject.Scale = Scale
end

function App:GetGUI()
    return Gui
end

function App:Init()
    local Environment = GetEnvironment()
    local PreviousCleanup = Environment.MPP_Cleanup or Environment.MPP_Shutdown
    if type(PreviousCleanup) == "function" then
        pcall(PreviousCleanup)
    end
    AppMaid:DoCleaning()
    AppGeneration += 1
    local InitGeneration = AppGeneration

    local ExistingParents = { CoreGui, GetGuiParent() }
    local Player = Players.LocalPlayer
    local PlayerGui = Player and Player:FindFirstChildOfClass("PlayerGui")
    if PlayerGui then
        ExistingParents[#ExistingParents + 1] = PlayerGui
    end
    for ParentIndex, Parent in ipairs(ExistingParents) do
        if Parent then
            for PreviousIndex = 1, ParentIndex - 1 do
                if ExistingParents[PreviousIndex] == Parent then
                    Parent = nil
                    break
                end
            end
            if Parent then
                local ExistingGui = Parent:FindFirstChild("Richie0866 Midi's Fork")
                if ExistingGui and ExistingGui ~= Gui then
                    pcall(function()
                        ExistingGui:Destroy()
                    end)
                end
            end
        end
    end

    local Frame = Gui:FindFirstChild("Frame")
    assert(Frame, "The MIDI player Frame is missing.")
    local Handle = Frame:FindFirstChild("Handle")
    assert(Handle, "The MIDI player drag Handle is missing.")

    Gui.ResetOnSpawn = false
    Gui.Enabled = true
    AssetLoader:Apply(Gui)
    Gui.DisplayOrder = 10000
    Frame.Active = true
    Handle.Active = true

    for _, Descendant in ipairs(Handle:GetDescendants()) do
        if Descendant:IsA("GuiObject") then
            Descendant.Active = false
        end
    end

    ProtectGui(Gui)

    local Success = pcall(function()
        Gui.Parent = GetGuiParent()
    end)

    if not Success then
        local Player = Players.LocalPlayer
        local PlayerGui = Player and Player:FindFirstChildOfClass("PlayerGui")
        assert(PlayerGui, "This executor could not access CoreGui or PlayerGui.")
        Gui.Parent = PlayerGui
    end

    local DragCleanup = FastDraggable(Frame, Handle)
    if type(DragCleanup) == "function" then
        AppMaid:GiveTask(DragCleanup)
    end

    task.defer(function()
        if InitGeneration ~= AppGeneration or not Gui.Parent then
            return
        end
        ApplyMobileScale(Frame)
        local Camera = Workspace.CurrentCamera
        if Camera then
            AppMaid:GiveTask(Camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                if InitGeneration == AppGeneration and Gui.Parent then
                    ApplyMobileScale(Frame)
                end
            end))
        end
    end)

    Preview:Init(Frame)
    Controller:Init(Frame)
    Sidebar:Init(Frame)

    local function Shutdown()
        AppGeneration += 1
        pcall(function()
            Controller:Destroy()
        end)
        AppMaid:DoCleaning()
        if Gui and Gui.Parent then
            Gui:Destroy()
        end
        local CurrentEnvironment = GetEnvironment()
        if CurrentEnvironment.MPP_Cleanup == Shutdown then
            CurrentEnvironment.MPP_Cleanup = nil
            CurrentEnvironment.MPP_Shutdown = nil
        end
    end

    Environment.MPP_Cleanup = Shutdown
    Environment.MPP_Shutdown = Shutdown
end

return App