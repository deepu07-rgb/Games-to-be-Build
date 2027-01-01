# Changing the players

The game keeps every player in one packed file, `assets/body.json`. This folder turns it into files a 3D program can open, and puts your changes back.

| File | What it is for |
| --- | --- |
| `players.blend` | Edit this in Blender 5 or newer. Every part is a separate object, already attached to the skeleton |
| `players.glb` | The same parts for Maya, 3ds Max, Cinema 4D, an older Blender or an online viewer |
| `import_model.py` | Puts your edited file into the game |
| `export_model.py` | Makes `players.blend` and `players.glb` again from the game |

Blender is free from https://www.blender.org.

## See the players close up

In a terminal, go to the `cricket` folder (the one with `index.html`) and run:

```bash
python3 -m http.server 8000
```

On Windows, type `python` in place of `python3`. Then open http://localhost:8000/preview.html. Choose one of the six master players (fielder, batter with and without gear, fast bowler, spin bowler, umpire), then a pose, and use "Look at" for the face or a hand. Skin, hair, beard and height can be changed on top of any of them. http://localhost:8000 is the game itself.

## Six masters, every player

All players share one body, so a hand or a leg has to be put right only once. The masters are that body in different builds:

| Master | Shape in the file |
| --- | --- |
| Fielder, spin bowler | The plain mesh |
| Batter, with or without gear | `build_strong` |
| Fast bowler | `build_fast` |
| Umpire | `build_umpire`, with `face_8` and `face_9` |

A squad of 15 is made from them by changing height, skin, hair and beard. That happens in `dealLooks` in `js/data.js`, and each player can be changed in the game under Teams and players.

## Change a shape

1. Open `players.blend`.
2. Pick a part in the list at the top right, such as `hands`. Click the eye beside a hidden part to show it.
3. Edit or sculpt it, then save.
4. Close Blender, go to this folder in a terminal and run the command below.
5. Reload the preview page.

```bash
blender -b players.blend -P import_model.py
```

If the terminal does not know `blender`, use its full path, such as `"C:\Program Files\Blender Foundation\Blender 5.0\blender.exe"`.

## Put in a different model

1. In `players.blend`, choose File, Import and bring in your model.
2. Separate it into the parts you want to replace: hands, head, shirt and so on.
3. Move, turn and scale each one until it lies over the old part. Hands hang slightly away from the body with the fingers loosely open, as in the file.
4. Delete the old part and give yours exactly the same name, for example `hands`.
5. Give it a material named for its surface: `skin`, `shirt`, `trousers`, `shoes`, `pads`, `gloves`. The full list is at the top of `common.py`. The game colours each surface for the team.
6. Save and run the same command.

You do not need to rig it. Bone weights, the three builds and the nine face shapes are copied from the old part where yours has none.

The script checks everything first. If a line starts with `STOP`, the game has not been changed: fix what it says and run it again. The original is kept as `body.backup.json`. To undo everything, copy that file over `assets/body.json`.

To use a file from another program, run `pip install bpy numpy` once and then `python import_model.py yourfile.glb`. It must hold all the parts under their own names.

## The parts

- Body: `head`, `neck`, `arms`, `hands`, `eyes`, `lashes`, `brow0` to `brow2`, the cuts `hair0`, `hair1`, `hair2`, `hair3` and `hair5`, long hair at the back `tail0` and `tail1`, full beards `beard0` and `beard1`
- Clothes: `shirt`, `collar`, `trousers`, `shoes`, `cap`, `hat`
- Cricket gear: `helmet`, `padsBat`, `padsKeep`, `glovesBat`, `glovesKeep`
- Names starting with `lo_` are simple copies for players far from the camera. Change them only if the outline changes a lot.

Keep each part close to its old number of points, or phones will slow down.

## Skin and cloth pictures

They are in `assets`. Edit them in any picture editor and keep the same name and size.

- `skin_sa`, `skin_sb`, `skin_af`, `skin_ag`, `skin_eu`: the five skins, face and body together. `skin_mask`: where beard and scalp hair grow.
- `cloth`: folds in the shirt and trousers. `knit`: the weave. `bits`: hair, eyelashes and shoes.

A new model with its own texture layout needs its picture saved over these, or its UV map matched to them. The bat is drawn in code, in `batGeometry` in `js/rig.js`.

## Fingers and movement

- Every finger and thumb has three bones of its own, 15 in each hand: `index1_l` to `index3_l`, `thumb1_l` and so on.
- `HAND` near the top of `js/rig.js` holds the hand shapes, finger by finger: open, loose, holding a ball, fist, bat grip and pointing. Change a number there if a hand looks good in Blender but bent in the game.
- After changing arms or batting movements, run `node tools/bake_grip.mjs` from the `cricket` folder. It works out how the bat turns so that the wrists stay straight.
- `js/anims.js` and `js/moves.js` hold the movements. In them, `lc` and `rc` are how closed the left and right hands are: 0 open, 1 a fist.
- The game keeps its own skeleton. Fit the mesh to the bones and leave the bones where they are.

## Godot version

`import_model.py` also writes `player_export.json`. With both `cricket` and `cricket-godot` side by side, run this from `cricket-godot`:

```bash
godot --headless --path . -s tools/build_player.gd -- ../cricket/tools/model/player_export.json
```

## Before you put it on a website

Check that the licence of any model you download allows use in a game. Avoid real players' faces, real team kits and brand logos.
