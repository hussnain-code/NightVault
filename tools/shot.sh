#!/bin/sh
# Development helper: run the game in test mode and save a PNG screenshot.
#   tools/shot.sh <out.png> <frame> [level] [state]
cd "$(dirname "$0")/.." || exit 1
out=$1; frame=$2; lvl=$3; st=$4
rm -f autoshot.bmp
NV_SHOT=$frame NV_LEVEL=$lvl NV_STATE=$st timeout 30 ./bin/NightVault.exe >/dev/null 2>&1
python -c "from PIL import Image; Image.open('autoshot.bmp').save('$out')" && echo "saved $out"
