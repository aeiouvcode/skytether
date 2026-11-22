#!/bin/bash
# C16 persistence harness: deterministic two-process save/restore proof (native backend).
# Phase a: fresh state, --qa-sync0 + autopilot crime stop; snapshot the save.
# Phase b: separate fresh process, --loadreport (prints restored state, quits before
#          gameplay); the restored state must EQUAL the phase-a snapshot exactly.
# Usage: qa_persist.sh [a|b|all]   (phases split for time-capped shells; b needs a's snapshot)
# C17 hardening (critic-reproduced false passes / stale-evidence risks):
#  - snapshot + CLI outputs live in a per-run mktemp dir, bound across phases by a pointer
#    file; phase b refuses a missing/gone run dir and a snapshot from a different checkout
#  - the snapshot cp is checked
#  - phase A rejects a vacuous all-default snapshot and requires the --qa-sync0 marker
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"   # default to the harness's own checkout, never blindly ~/sky
export SKY_PROJ="$PROJ"
GODOT_BIN="${GODOT_BIN:-$HOME/godot/Godot_v4.5.2-stable_linux.x86_64}"
SAVE=~/.local/share/godot/app_userdata/SKYTETHER/skytether.save
RUNPTR=/tmp/qa_persist_rundir
PHASE="${1:-all}"
cd "$PROJ"
[ -x "$GODOT_BIN" ] || { echo "FAIL: GODOT_BIN not executable: $GODOT_BIN"; exit 1; }
[ -f project.godot ] || { echo "FAIL: PROJ is not a Godot project: $PROJ"; exit 1; }

if [ "$PHASE" != "b" ]; then
  RUNDIR="$(mktemp -d /tmp/qa_persist.XXXXXX)" || { echo "FAIL: mktemp"; exit 1; }
  echo "$RUNDIR" > "$RUNPTR" || { echo "FAIL: cannot write run pointer"; exit 1; }
else
  [ -f "$RUNPTR" ] || { echo "FAIL: no run pointer $RUNPTR - run phase a first"; exit 1; }
  RUNDIR="$(cat "$RUNPTR")"
  [ -d "$RUNDIR" ] || { echo "FAIL: run dir gone: $RUNDIR"; exit 1; }
fi
SNAP="$RUNDIR/saveA.json"
echo "rundir: $RUNDIR"

assert_save_schema() { # $1 = path
  python3 - "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert type(d.get("xp")) is int and d["xp"] >= 0, ("xp", d)          # type() is int: rejects True
assert type(d.get("crimes")) is int and d["crimes"] >= 0, ("crimes", d)
assert type(d.get("synced")) is list and len(d["synced"]) == 4 and all(type(x) is bool for x in d["synced"]), ("synced", d)
PY
  [ $? -eq 0 ] || { echo "FAIL: save schema $1"; exit 1; }
}

run_cli() { # $1 = label, rest = args; asserts rc==0 and ok==true literally, prints result
  local label="$1"; shift
  node control-skytether.mjs "$@" > "$RUNDIR/${label}.json" 2>&1
  local rc=$?
  [ $rc -eq 0 ] || { echo "FAIL: $label rc=$rc"; exit 1; }
  python3 -c "import json; d=json.load(open('$RUNDIR/${label}.json')); assert d.get('ok') is True, d" \
    || { echo "FAIL: $label ok is not literal true"; exit 1; }
}

if [ "$PHASE" = "b" ]; then
  [ -f "$SNAP" ] || { echo "FAIL: phase b needs phase a snapshot ($SNAP)"; exit 1; }
  [ -f "$RUNDIR/manifest.proj" ] && [ "$(cat "$RUNDIR/manifest.proj")" = "$PROJ" ] \
    || { echo "FAIL: snapshot was taken from a different checkout"; exit 1; }
fi

if [ "$PHASE" != "b" ]; then
  echo "=== SETUP $(date -u +%FT%TZ) : deleting save (PROJ=$PROJ) ==="
  rm -f "$SAVE"
  echo "=== RUN A LAUNCH $(date -u +%FT%TZ) : --qa-sync0 + seq capture ==="
  run_cli runA screenshot --seq 30 --max 300 --extra "--qa-sync0"
  echo "=== RUN A OK $(date -u +%FT%TZ) ==="
  assert_save_schema "$SAVE"
  cp "$SAVE" "$SNAP" || { echo "FAIL: snapshot cp failed"; exit 1; }
  cmp -s "$SAVE" "$SNAP" || { echo "FAIL: snapshot bytes differ from save"; exit 1; }
  echo "$PROJ" > "$RUNDIR/manifest.proj"
  git rev-parse HEAD > "$RUNDIR/manifest.head" 2>/dev/null || true
  echo "snapshot: $(cat "$SNAP")"
  python3 - "$SNAP" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
default = {"xp": 0, "crimes": 0, "synced": [False, False, False, False]}
assert {k: d[k] for k in default} != default, ("vacuous phase-A state", d)
assert d["synced"][0] is True, ("--qa-sync0 marker missing", d)
print("phase-A non-vacuous: synced[0] marker set, state differs from defaults")
PY
  [ $? -eq 0 ] || { echo "FAIL: phase A produced vacuous/default state - proof would be empty"; exit 1; }
fi

if [ "$PHASE" != "a" ]; then
  echo "=== LOADREPORT LAUNCH $(date -u +%FT%TZ) : fresh process, quits before gameplay ==="
  run_cli report loadreport
  assert_save_schema "$SAVE"
  python3 - "$SNAP" "$RUNDIR/report.json" <<'PY'
import json, sys
snap = json.load(open(sys.argv[1]))
rep = json.load(open(sys.argv[2]))["state"]
assert rep == {"xp": snap["xp"], "crimes": snap["crimes"], "synced": snap["synced"]}, (snap, rep)
print("restore OK: reported state == phase-a snapshot:", rep)
PY
  [ $? -eq 0 ] || { echo "FAIL: restored state differs from phase-a snapshot"; exit 1; }
  echo "=== HARNESS PASS $(date -u +%FT%TZ) rundir=$RUNDIR ==="
fi
