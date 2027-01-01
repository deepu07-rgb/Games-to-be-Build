# Pavilion End, Godot version

The cricket game from `games/cricket`, rebuilt as a native Godot 4.5 project for Windows and Android. It has the same rules, teams, tournaments and player editor as the browser version, on Godot's own renderer.

## Open and edit

1. Get Godot 4.5.1 (standard, not .NET) from https://godotengine.org.
2. In the project list choose Import and pick `games/cricket-godot/project.godot`.
3. Press F5 to play.

## Controls

| | Mouse and keys | Touch |
| --- | --- | --- |
| Bat | Point to aim. Left click or J plays along the ground, right click or K lofts, L blocks | Drag to aim, tap Block, Ground or Loft |
| Run | R to run, C to send back | On-screen buttons |
| Bowl | Move the marker, 1 to 6 picks the ball, Space starts the run-up and Space again at the crease | Drag the marker, tap Bowl twice |
| Field | Q throws to the bowler's end, W to the keeper's end, F sets the field | On-screen buttons |
| Pause | Esc | Back |

## Where things are

- `scripts/logic/`: laws, scoring, competitions, ball flight, one delivery, computer decisions. No graphics.
- `scripts/game/`: match flow, sound, saving, the app itself.
- `scripts/ui/`: menus, score panel, scorecards, field map, player editor.
- `scripts/world/`, `scripts/anim/`, `shaders/`: ground, cameras, replays, celebrations, players and their movement.
- `tools/make_player.py`, `tools/build_player.gd`: build the players (seven faces, hair, kit, gear and their textures) with Blender's Python module and put them into `assets/player/`. How to run them is written at the top of each file.
- Teams and players: `scripts/logic/data.gd`. Changes made inside the game are saved in Godot's user data folder.

## Make the builds

Project > Export has three presets: Windows, Linux and Android. Output goes to `build/`, which is not kept in git.

Android also needs the Android SDK and a signing key, set in Editor Settings > Export > Android. Use your own key for anything you publish. An update signed with a different key will not install over an older copy.

The Android build leaves out the full-size stadium pictures and uses the half-size ones, and it is for 64-bit ARM phones.

## Tests

Run from this folder.

```bash
godot --headless --path . -s tests/rules.gd
```

```bash
godot --headless --fixed-fps 60 --path . -s tests/journey.gd -- resume test declare follow super field touch editor tour:series tour:wct20 tour:ct
```

`tests/play.gd` has a bot play whole matches: `-- T20 2 both 5` gives the format, overs, controls and seed.
