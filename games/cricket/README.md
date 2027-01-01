# Pavilion End

A cricket game that runs in the browser. No install and no build step.

```bash
cd games/cricket && python3 -m http.server 8000
```

Then open http://localhost:8000.

## What is in it

- T20, one-day and Test matches between ten national sides, each with an invented squad.
- Real rules: powerplays and fielding limits, bowler quotas, free hits, new ball, follow-on, declarations, sessions, reviews, Super Over.
- T20 World Cup, ODI World Cup, Champions Trophy, Test Championship and series of one to five matches, with tables, leaders, man of the match and man of the series.
- An editor for every player: name, number, role, 0-99 ratings, skills, look and wicket celebration. Saved in the browser.

- 28 attacking strokes in seven families (drive, cut, pull, flick, sweep, reverse, scoop) and three batting styles. A shot meter names each stroke and scores it out of 100 for timing and for how well it suited the ball.
- Ten bowling styles, left and right arm, over or round the wicket, eight deliveries for pace and five or more for spin, and six run-up actions.
- Twelve field settings for pace and twelve for spin, a captain who can choose for you, plus a field editor that saves your own.
- Four levels. `tests/levels.mjs` measures them.
- 22 wicket celebrations, 10 for centuries, 4 for fifties and 6 for a win. None comes back until all the others have been shown.

## Controls

Every key can be changed in Settings, Choose keys. These are the starting ones.

| | Mouse and keys | Touch |
| --- | --- | --- |
| Bat | Point or use the arrow keys to aim. Left click or J plays along the ground, right click or K lofts, L blocks | Left thumb aims on the field map, right thumb taps Ground, Loft or Block |
| Named shots | U drive, I cut, O pull, Y flick, H sweep, N reverse, M scoop. Hold Shift to loft. T changes style, E steps out | Tap the shot first, then Ground or Loft |
| Run | R to run, C to send back | On-screen buttons |
| Bowl | Move the marker, 1 to 8 picks the ball, Space starts the run-up and Space again at the crease | Drag the marker or tap a length, then tap Bowl twice |
| Field | G for the next setting, F to move fielders, B for over or round the wicket | Field and Style tabs |
| Camera | V switches between television, behind the batter, and high | Settings, Batting camera |
| Other | Tab for the scorecard, Esc pauses | Menu |

On a phone the game asks to be turned sideways, and goes full screen when a match starts if the browser allows it. iPhones only allow that after Share, Add to Home Screen. Settings has sliders for button size and for how see-through the buttons and cards are, on phones and PCs, and can swap the buttons to the left.

## Putting it on a website

Upload `index.html`, `manifest.json`, `css`, `js`, `lib` and `assets` to any static host, keeping the folders as they are. It works from a sub-folder. Turn on gzip or Brotli for `.json` and `.js` if the host offers it. Inside an iframe, add `allow="fullscreen; screen-orientation; autoplay"`.

## Files

- `js/rules.js`, `js/tournament.js`: laws, scoring and competitions, with no graphics code.
- `js/physics.js`, `js/play.js`, `js/tactics.js`, `js/sim.js`: ball flight and bounce, one delivery, computer decisions, fast simulation.
- `js/rig.js`, `js/anims.js`, `js/stadium.js`, `js/post.js`, `js/game.js`: players, movement, ground, picture processing, cameras.
- `js/moves.js`: the newer strokes and all celebration lists. `js/keys.js`: key choices. `js/device.js`: full screen and turning the phone.
- `js/match.js`, `js/app.js`, `js/ui.js`, `js/talk.js`, `js/audio.js`: match flow, menus, scorecards, commentary, sound.
- `assets/snd`: crowd reactions, loops and music. `js/audio.js` decides ball by ball what the stands do. `tools/music` has the scores and mixing scripts.
- `preview.html`: shows one player close up in any outfit and pose. `tools/model`: the players as Blender and GLB files, and the script that puts changed models back in. Its README has the steps.
- `tools/`: Blender scripts for the stands and the packer for the players. The players are built by `../cricket-godot/tools/make_player.py`; `pack_body.py` turns its `player_export.json` into `assets/body.json`. `make_player.py`, `pack_player.py` and `player.glb` are the older body, still used when the stands are rendered.

## Tests

```bash
node tests/rules.test.mjs
```

```bash
node tests/tournament.test.mjs
```

`node tests/live.mjs T20` (or `ODI`, `TEST`) plays full ball-by-ball matches without graphics and prints scoring rates.

`node tests/levels.mjs 20 45` bats and bowls T20 innings on each level with human-sized timing errors (45 ms) and prints the scores.
