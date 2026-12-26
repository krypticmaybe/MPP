# MIDIV1.4 / Zynorpion Midi Player

A Roblox MIDI piano player with new features/fixes and supports.
## NOTICE: WE ARE NOT RESPONSIBLE FOR ANY TERMINATION OF ANY GAME.

## Features

- Mouse and touch dragging from the window header.
- Touch and mouse selection for MIDI and audio files.
- Touch-enabled playback, hand toggles, and timeline/speed sliders.
- MIDI note playback for `.mid` and `.midi`.
- Local audio playback for `.mp3` and `.midi.mp3`.
- Executor fallbacks for GUI parenting, keyboard input, and local asset loading.
- Automatic interface scaling for smaller screens.

## Install

1. Download the entire `MIDIV1.4` folder to your thing workspace/files directory.
2. Place files in `MIDIV1.4/midi/`.
3. Run `MIDIV1.4/Main.lua`.

The loader converts the bundled `ScreenGui.rbxm.base64` asset to `ScreenGui.rbxm` before initializing the player.

## File formats

| Extension | Behavior |
| --- | --- |
| `.mid` | Piano note playback |
| `.midi` | Piano note playback |
| `.mp3` | Audio playback |
| `.midi.mp3` | Audio playback |

MP3 is audio, not MIDI note data. MP3 files play as audio and are not converted into piano notes. Local audio requires executor support for `getcustomasset`, `getsynasset`, or `getasset`.

## Executor requirements

The loader uses local files. The executor needs filesystem functions such as `isfile`, `isfolder`, `listfiles`, `readfile`, `writefile`, `makefolder`, `loadstring`, and `setfenv`.

For PC piano-key output, the executor needs `keypress`/`keyrelease` or accessible `VirtualInputManager` key events. Mobile touch fixes cover dragging, file selection, and the player controls; piano-key injection on a mobile device still depends on whether its executor exposes a compatible keyboard-input API.

## Credits and license

Based on the project by [R15Architect404](https://github.com/R15Architect404/Midi-Player-Roblox-Script-fixed), which references [saucekid/MidiPlayer](https://github.com/saucekid/MidiPlayer).

The included GNU GPL-3.0-only license applies to original MPP contributions. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for the inherited-source licensing note.
