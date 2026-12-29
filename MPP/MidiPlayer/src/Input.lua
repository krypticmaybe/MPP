local Input = {}

local Environment = _G
if type(getfenv) == "function" then
    local Success, Result = pcall(getfenv, 0)
    if Success and type(Result) == "table" then
        Environment = Result
    end
end

local Keypress = Environment.keypress
local Keyrelease = Environment.keyrelease
local VirtualInputManager
local Genv = (getgenv and getgenv()) or _G

pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

local NoteMap = "1!2@34$5%6^78*9(0qQwWeErtTyYuiIoOpPasSdDfgGhHjJklLzZxcCvVbBnm"
local UpperMap = "!@ $%^ *( QWE TY IOP SD GHJ LZ CVB"
local LowerMap = "1234567890qwertyuiopasdfghjklzxcvbnm"

local Thread = require(script.Parent.Util.Thread)
local Maid = require(script.Parent.Util.Maid)
local InputMaid = Maid.new()
local WarnedInput = false

local Words = {
    Zero = "0",
    One = "1",
    Two = "2",
    Three = "3",
    Four = "4",
    Five = "5",
    Six = "6",
    Seven = "7",
    Eight = "8",
    Nine = "9",
}

local VirtualKeys = {
    LeftShift = 0x10,
    Zero = 0x30,
    One = 0x31,
    Two = 0x32,
    Three = 0x33,
    Four = 0x34,
    Five = 0x35,
    Six = 0x36,
    Seven = 0x37,
    Eight = 0x38,
    Nine = 0x39,
    A = 0x41,
    B = 0x42,
    C = 0x43,
    D = 0x44,
    E = 0x45,
    F = 0x46,
    G = 0x47,
    H = 0x48,
    I = 0x49,
    J = 0x4A,
    K = 0x4B,
    L = 0x4C,
    M = 0x4D,
    N = 0x4E,
    O = 0x4F,
    P = 0x50,
    Q = 0x51,
    R = 0x52,
    S = 0x53,
    T = 0x54,
    U = 0x55,
    V = 0x56,
    W = 0x57,
    X = 0x58,
    Y = 0x59,
    Z = 0x5A,
}

local function CharacterToWord(Character)
    for Word, Value in pairs(Words) do
        if Value == Character then
            return Word
        end
    end
    return Character:upper()
end

local function GetKey(Pitch)
    local Index = Pitch + 1 - 36
    if Index > #NoteMap or Index < 1 then
        return nil
    end
    local Key = NoteMap:sub(Index, Index)
    return Key, UpperMap:find(Key, 1, true)
end

local function SendKey(IsDown, KeyName)
    local KeyCode = Enum.KeyCode[KeyName]
    if not KeyCode then
        return false
    end

    local ExecutorFunction = IsDown and Keypress or Keyrelease
    local VirtualKey = VirtualKeys[KeyName]

    if type(ExecutorFunction) == "function" then
        if VirtualKey then
            local Success = pcall(ExecutorFunction, VirtualKey)
            if Success then
                return true
            end
        end
        local Success = pcall(ExecutorFunction, KeyCode)
        if Success then
            return true
        end
    end

    if VirtualInputManager then
        local Success = pcall(function()
            VirtualInputManager:SendKeyEvent(IsDown, KeyCode, false, game)
        end)
        if Success then
            return true
        end
    end

    if not WarnedInput then
        WarnedInput = true
        warn("MPP: This executor does not expose a working keyboard input API. MIDI selection and touch controls remain available.")
    end
    return false
end

function Input.IsUpper(Pitch)
    local Key, UpperIndex = GetKey(Pitch)
    if not Key then
        return false
    end
    return UpperIndex ~= nil
end

function Input.GetKeyLabel(Pitch)
    local Key = GetKey(Pitch)
    return Key
end

function Input.GetPitchFromInput(KeyCode, IsShiftDown)
    if not KeyCode then
        return nil
    end

    local KeyName = typeof(KeyCode) == "EnumItem" and KeyCode.Name or tostring(KeyCode)

    for Pitch = 36, 35 + #NoteMap do
        local Key, UpperIndex = GetKey(Pitch)
        if Key then
            local BaseKey = UpperIndex and LowerMap:sub(UpperIndex, UpperIndex) or Key
            local ExpectedName = CharacterToWord(BaseKey)
            if ExpectedName == KeyName and (UpperIndex ~= nil) == (IsShiftDown == true) then
                return Pitch
            end
        end
    end

    return nil
end

function Input.Press(Pitch)
    local Key, UpperIndex = GetKey(Pitch)
    if not Key then
        return
    end
    if UpperIndex then
        local KeyToPress = LowerMap:sub(UpperIndex, UpperIndex)
        SendKey(true, "LeftShift")
        SendKey(true, CharacterToWord(KeyToPress))
        SendKey(false, "LeftShift")
    else
        SendKey(true, CharacterToWord(Key))
    end
end

function Input.Release(Pitch)
    local Key, UpperIndex = GetKey(Pitch)
    if not Key then
        return
    end
    if UpperIndex then
        local KeyToRelease = LowerMap:sub(UpperIndex, UpperIndex)
        SendKey(false, CharacterToWord(KeyToRelease))
    else
        SendKey(false, CharacterToWord(Key))
    end
end

function Input.Hold(Pitch, Duration)
    local LeftPitches = Genv.leftNotePitches or {}
    local RightPitches = Genv.rightNotePitches or {}

    if LeftPitches[Pitch] and not Genv.LeftHand then
        return
    end
    if RightPitches[Pitch] and not Genv.RightHand then
        return
    end
    if InputMaid[Pitch] then
        InputMaid[Pitch] = nil
    end
    Input.Release(Pitch)
    Input.Press(Pitch)
    InputMaid[Pitch] = Thread.Delay(Duration, Input.Release, Pitch)
end

return Input