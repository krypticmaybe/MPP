local App = require(script.Components.App)

local MidiDirectory = "MIDIV1.4/midi"
if not isfolder(MidiDirectory) then
    makefolder(MidiDirectory)
end

App:Init()
