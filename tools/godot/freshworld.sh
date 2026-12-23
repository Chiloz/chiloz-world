#!/bin/bash
# Makes Godot import the baked world chunks again. Run it after changing godot/tools/world_import.gd, godot/data/plan.json or
# godot/data/ground.bin. Godot only looks at the .glb and its .import file, so without this it keeps the old world, and so does
# the release machine, which caches imported files (that is how the old swings stayed on the stadium pitch in app 0.10.9).
# It writes a stamp of those three files into each chunk's nodes/root_name (world_town_v1a2b3c4d): new stamp = new import.
#   tools/godot/freshworld.sh [--check]     --check: only say whether the stamps are up to date (exit 1 when not)
set -e
cd "$(dirname "$0")/../../godot"
STAMP="$(cat tools/world_import.gd scripts/world/cutter.gd data/plan.json data/ground.bin scripts/world/worldplan.gd data/roads.json | sha256sum | cut -c1-8)"
OLD=0
for f in world/world_*.glb.import; do
  n="$(basename "$f" .glb.import)"
  grep -q "^nodes/root_name=\"${n}_v${STAMP}\"" "$f" && continue
  OLD=$((OLD+1))
  [ "$1" = "--check" ] || sed -i "s/^nodes\/root_name=.*/nodes\/root_name=\"${n}_v${STAMP}\"/" "$f"
done
if [ "$1" = "--check" ]; then
  [ "$OLD" = 0 ] && echo "world chunks are up to date ($STAMP)" || { echo "$OLD world chunks are stamped for an older plan: run tools/godot/freshworld.sh"; exit 1; }
else
  echo "$OLD world chunks stamped $STAMP; now run: godot --headless --path godot --import"
fi
