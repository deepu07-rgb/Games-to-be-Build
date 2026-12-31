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

## Controls

| | Mouse and keys | Touch |
| --- | --- | --- |
| Bat | Point to aim. Left click or J plays along the ground, right click or K lofts, L blocks | Drag to aim, tap Block, Ground or Loft |
| Run | R to run, C to send back | On-screen buttons |
| Bowl | Move the marker, 1 to 6 picks the ball, Space starts the run-up and Space again at the crease | Drag the marker, tap Bowl twice |
| Other | F sets the field, Esc pauses | On-screen buttons |

## Files

- `js/rules.js`, `js/tournament.js`: laws, scoring and competitions, with no graphics code.
- `js/physics.js`, `js/play.js`, `js/tactics.js`, `js/sim.js`: ball flight and bounce, one delivery, computer decisions, fast simulation.
- `js/rig.js`, `js/anims.js`, `js/stadium.js`, `js/post.js`, `js/game.js`: players, movement, ground, picture processing, cameras.
- `js/match.js`, `js/app.js`, `js/ui.js`, `js/talk.js`, `js/audio.js`: match flow, menus, scorecards, commentary, sound.
- `tools/`: Blender scripts that build the player model and render the stands. `pack_player.py` turns `player.glb` into `assets/player.json`.

## Tests

```bash
node tests/rules.test.mjs
```

```bash
node tests/tournament.test.mjs
```

`node tests/live.mjs T20` (or `ODI`, `TEST`) plays full ball-by-ball matches without graphics and prints scoring rates.
