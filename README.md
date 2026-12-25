# Ranger Ridge

A top-down 2D adventure made in Godot. You play a new student ranger at **Sagarmatha Valley Sanctuary** in the Himalayas, rescuing four snow leopards from the poachers of the **Frost Syndicate**.

Based on the novella *Rory's Semester in the Snow* by elpirata.dev.

![Screenshot](docs/screenshot.png)

## Story

The story is told in three acts, with the conflict in Act II and the resolution in Act III, over ten days on the mountain.

- **Act I – The Foothills:** Meet Dr. Maya and the crew (Pemba, Nima and Elder Dorje), then head into the Pine Foothills to disarm a snare and rescue Snowdrop.
- **Act II – Rhododendron Ridge & Kathmandu:** Catch the Frost Syndicate setting snares, track Kanchen through a whiteout with Thermal Goggles, find a poisoned Sora, and race to Kathmandu for the antitoxin.
- **Act III – Glacier Pass:** Shut down the Syndicate's summit camp, rescue Chomolung in a blizzard, send the ledger to Dr. Tenzin, and release all four leopards back into the wild.

## Controls

| Action | Mouse / touch | Keyboard | Controller |
|---|---|---|---|
| Move | Tap or click where to walk | Arrow keys | Left stick or D-pad |
| Talk, pick up, use | Tap or click it | — | — |
| Next line of dialogue | Tap or click | Enter or Space | A |
| Field Logbook | Logbook button (top right) | L | B |
| Pause menu (Save, Settings) / close a pop-up | Logbook button | Esc | B |
| Thermal Goggles (Ridge, Glacier Pass) | GOGGLES button | — | — |

## Features

- Name your ranger and choose Rory's look at the start
- A Field Logbook with the day's assignments, every leopard you've met, your gear, and Rory's journal
- Logbook pages Rory writes in pencil: at bedtime in her room, and out in the field as things happen
- A bait-and-carrier rescue for each leopard: place the bait, hide, wait, close the door
- Thermal Goggles for the whiteout on the Ridge and the blizzard on Glacier Pass
- Cutscenes for the Syndicate's plotting, the goat, and the arrest at the summit camp
- Three save slots, plus autosave whenever you arrive somewhere new
- Works on any screen shape: portrait, 4:3 and 16:9
- Settings for music, sound effects and text speed
- Data-driven words: all dialogue and pop-ups in `data/dialogue.json`, assignments and journal in `data/logbook.json`

## Platforms

- **Windows** (64-bit)
- **macOS**
- **Linux** (64-bit)

## Running the game

1. Download the release for your system.
2. Unzip it.
3. Start the game:
   - **Windows:** run the `.exe`
   - **macOS:** open the `.app` (the first time, right-click it and choose Open)
   - **Linux:** run the `.x86_64` file (or the `.sh` file) in the same folder as the game files

## Running the project in Godot

1. Install [Godot 4.7](https://godotengine.org/download).
2. Clone this repository and open `project.godot` in Godot.
3. Press F5 to play.

## Project structure

```
assets/      Art: sprites, tilesets, portraits, UI
audio/       Music (audio/music) and sound effects (audio/sfx)
data/        dialogue.json (all dialogue, toasts and credits) and logbook.json (assignments, journal, leopards)
scenes/      Game scenes (sanctuary, foothills, ridge, glacier pass, summit camp, Kathmandu, interiors)
scripts/     GDScript files
docs/        Screenshots
```

## Status

**v1.0.0**

## Credits

Created by [elpirata.dev](https://elpirata.dev). Built with [Godot](https://godotengine.org).

Art was created by elpirata.dev using Google Gemini as a tool. Code and dialogue were written with help from Claude (Anthropic). Music and sound effects are from OpenGameArt.org artists, plus an original score composed with Claude (Anthropic). See [CREDITS.md](CREDITS.md) for full attribution and licences.

Godot Engine is used under the MIT licence; see `GODOT_LICENSE.txt` and `GODOT_COPYRIGHT.txt`.

Elpirata.dev
