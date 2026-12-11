#!/usr/bin/env bash
# End-to-end test of the G7 updater on real exported builds, with a local feed (no internet, nothing published):
# full build 0.9.0 -> a patch 0.9.1 (adds a file + changes a script) -> the 0.9.0 app downloads it, restarts into it,
# survives, then a "crashing" patch is switched off after two bad starts; finally a newer full build is offered.
#   tools/godot/updatetest.sh            (takes a few minutes; leaves the project as it was)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
T="$(mktemp -d)"
cp -a "$ROOT/godot" "$T/godot"                     # work on a copy so the real project is never touched
mkdir -p "$T/tools/godot" && cp "$ROOT/tools/godot/release.sh" "$T/tools/godot/"
cd "$T"; git init -q .
GD="$T/godot"
BASE="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$GD/project.godot")"
PATCHV="$(echo "$BASE" | awk -F. '{print $1"."$2"."$3+1}')"
FULLV="$(echo "$BASE" | awk -F. '{print $1"."$2+1".0"}')"
OUT="$T/build/app"
USERDIR="$HOME/.local/share/godot/app_userdata/Chiloz World"
rm -rf "$USERDIR/patches"
PORT=8765

echo "### full build $BASE"
bash "$T/tools/godot/release.sh" "$BASE" --notes "test" >/dev/null 2>&1 || bash "$T/tools/godot/release.sh" "$BASE" --notes test | tail -20
APP="$OUT/$BASE/linux/ChilozWorld.x86_64"
echo "### patch $PATCHV"
echo '{"v": "'"$PATCHV"'"}' > "$GD/data/patchtest.json"
sed -i 's/^var _off := false/var _off := false\nvar patch_probe := "'"$PATCHV"'"/' "$GD/scripts/update/updater.gd"
bash "$T/tools/godot/release.sh" "$PATCHV" --patch --notes "test patch" > "$T/patch.log" 2>&1 || { tail -20 "$T/patch.log"; exit 1; }
ls -la "$OUT/$PATCHV"
# serve the patch with a feed that points at this machine
python3 - "$OUT/$PATCHV/version.json" "$PORT" "$PATCHV" <<'PY'
import json, sys
p, port, v = sys.argv[1:]
j = json.load(open(p))
for f in j["patch"]["files"].values():
    f["url"] = f"http://127.0.0.1:{port}/" + f["url"].rsplit("/", 1)[1]
json.dump(j, open(p, "w"))
PY
(cd "$OUT/$PATCHV" && exec python3 -m http.server $PORT >/dev/null 2>&1) &
SRV=$!
trap 'kill $SRV 2>/dev/null; rm -rf "$T"' EXIT
sleep 1
run() { timeout 120 "$APP" --headless -- --updatefeed=http://127.0.0.1:$PORT/version.json --g7test=$1 2>&1 | grep "g7test" ; }
FAIL=0
run download || FAIL=1
run patched || FAIL=1
run crash; run crash
run dropped || FAIL=1
# a newer full build in the feed
python3 - "$OUT/$PATCHV/version.json" "$FULLV" <<'PY'
import json, sys
p, v = sys.argv[1:]
j = json.load(open(p)); j["version"] = v; j.pop("patch", None); json.dump(j, open(p, "w"))
PY
run full || FAIL=1
rm -rf "$USERDIR/patches"
[ $FAIL = 0 ] && echo "### G7 updater: all stages passed" || { echo "### G7 updater: FAILED"; exit 1; }
