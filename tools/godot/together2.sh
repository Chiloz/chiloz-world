#!/bin/bash
# Two real apps (headless) and the local database: host sails The Penguin, guest joins, takes the wheel over. Needs about 2.5 GB free.
cd "$(dirname "$0")/../.." || exit 1
T=$(mktemp -d); node tools/godot/mockfirebase.mjs 9198 > "$T/mock.log" & M=$!
for r in host guest; do
  XDG_DATA_HOME="$T/$r" timeout 600 godot --headless --path godot -- --netbase=http://127.0.0.1:9198 --togethertest=$r --noupdate > "$T/$r.log" 2>&1 & P="$P $!"
done
wait $P; kill $M
grep -ahE "PASS|FAIL|DONE|watchdog|SCRIPT ERROR" "$T/host.log" "$T/guest.log"; echo "logs: $T"
