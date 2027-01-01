# Music and crowd

- `mlib.py`: small score-to-audio library (writes MIDI, plays it with FluidSynth, mixes, adds echo, sets loudness).
- `mtheme.py`: title theme. `mbeds.py`: menu piece, close-finish bed, third-umpire bed. `mcues.py`: short cues for fours, sixes, wickets, overs, landmarks and results.
- `mkcrowd.py`, `mk3.py`: cut the crowd recordings into reactions, loops and single claps.

Needs Python with numpy and scipy, ffmpeg, FluidSynth and the FluidR3 GM sound bank. Put the recordings named in `CREDITS.md` in `fs/` as `<Freesound number>.mp3`, make empty `snd/` and `mus/` folders, and run the scripts from that folder. The game uses mono 56 kbit/s copies of the crowd files.
