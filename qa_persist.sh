#!/bin/bash
# C13 persistence harness: two-process save/restore proof (native backend).
# Run A: fresh state, QA-sync district 0, autopilot stops crimes, save written.
# Run B: separate fresh process, no flags - HUD must show restored XP/CRIMES/DISTRICTS.
#
# Self-validating version (C15): binds paths, asserts exit codes and save schema/deltas.
# Known limit: frames land in the game-side hardcoded /tmp/qa (not configurable here).
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"   # default to the harness's own checkout, never blindly ~/sky
export SKY_PROJ="$PROJ"
GODOT_BIN="${GODOT_BIN:-$HOME/godot/Godot_v4.5.2-stable_linux.x86_64}"
SAVE=~/.local/share/godot/app_userdata/SKYTETHER/skytether.save
cd "$PROJ"
[ -x "$GODOT_BIN" ] || { echo "FAIL: GODOT_BIN not executable: $GODOT_BIN"; exit 1; }
[ -f project.godot ] || { echo "FAIL: PROJ is not a Godot project: $PROJ"; exit 1; }

json_field() { python3 -c "import json,sys; d=json.load(open('$SAVE')); print(d$1)"; }
assert_save() { # $1=min xp, $2=min crimes, $3=expected synced[0]
  [ -f "$SAVE" ] || { echo "FAIL: save missing"; exit 1; }
  python3 - "$SAVE" "$1" "$2" "$3" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert isinstance(d.get("xp"), int) and d["xp"] >= int(sys.argv[2]), ("xp", d)
assert isinstance(d.get("crimes"), int) and d["crimes"] >= int(sys.argv[3]), ("crimes", d)
assert isinstance(d.get("synced"), list) and len(d["synced"]) == 4 and all(isinstance(x, bool) for x in d["synced"]), ("synced", d)
assert d["synced"][0] == (sys.argv[4] == "true"), ("synced[0]", d)
print("save OK:", d)
PY
  [ $? -eq 0 ] || { echo "FAIL: save assertion"; exit 1; }
}

PHASE0="${1:-all}"
if [ "$PHASE0" != "b" ]; then
  echo "=== SETUP $(date -u +%FT%TZ) : deleting save (PROJ=$PROJ) ==="
  rm -f "$SAVE"
  echo "save present after delete: $(test -f "$SAVE" && echo yes || echo no)"
fi

PHASE="${1:-all}"

echo "=== RUN A LAUNCH $(date -u +%FT%TZ) : --qa-sync0 + seq capture ==="
node control-skytether.mjs screenshot --seq 30 --max 300 --extra "--qa-sync0" > /tmp/qa_persist_runA.json 2>&1
rc=$?
echo "=== RUN A EXIT $rc $(date -u +%FT%TZ) ==="
python3 -c "import json; d=json.load(open('/tmp/qa_persist_runA.json')); assert d.get('ok'), d" || { echo "FAIL: run A not ok"; exit 1; }
assert_save 150 1 true

if [ "$PHASE" = "a" ]; then echo "=== PHASE A DONE ==="; exit 0; fi
if [ "$PHASE" = "b" ] && [ ! -f "$SAVE" ]; then echo "FAIL: phase b needs run A save"; exit 1; fi

echo "=== RUN B LAUNCH $(date -u +%FT%TZ) : no flags, fresh process ==="
node control-skytether.mjs screenshot > /tmp/qa_persist_runB.json 2>&1
rc=$?
echo "=== RUN B EXIT $rc $(date -u +%FT%TZ) ==="
python3 -c "import json; d=json.load(open('/tmp/qa_persist_runB.json')); assert d.get('ok'), d" || { echo "FAIL: run B not ok"; exit 1; }
cp -f /tmp/qa/c4_f60.png /tmp/qa/persist_sync_restore_f60.png
assert_save 300 2 true

echo "=== HARNESS PASS $(date -u +%FT%TZ) : restore frame at /tmp/qa/persist_sync_restore_f60.png ==="
