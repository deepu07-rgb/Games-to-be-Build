#!/bin/bash
# Renders all twelve views of the stands (about four minutes each on four cores), then packs them into ../assets.
# Needs: pip install bpy pillow numpy, and the two Poly Haven skies in $WORK/hdr/
cd "$(dirname "$0")"; export WORK="${WORK:-$PWD/work/}"; mkdir -p "$WORK/out"
for d in bowl oval; do for t in day dusk night; do for m in calm loud; do
  python3 stadium.py $d $t $m "$WORK/out/st_${d}_${t}_$m.exr" 10240 8 && python3 pack.py st_${d}_${t}_$m
done; done; done
