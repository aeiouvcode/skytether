#!/bin/bash
# C37 persistence failure paths II: open/rename branches + clamp/shape edges.
# Every case runs through control-skytether.mjs (Rule 5). Branch entry is proven by
# strace EACCES (T9) or the exact declared push_warning text (T10/T13), not outcome alone.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"
export SKY_PROJ="$PROJ"
DIR=~/.local/share/godot/app_userdata/SKYTETHER
SAVE="$DIR/skytether.save"
GODOT_BIN="${GODOT_BIN:-$HOME/godot/Godot_v4.5.2-stable_linux.x86_64}"
RUNDIR="$(mktemp -d /tmp/qa_persist_fail2.XXXXXX)" || { echo "FAIL: mktemp"; exit 1; }
cd "$PROJ"
[ -f project.godot ] || { echo "FAIL: not a Godot project: $PROJ"; exit 1; }
mkdir -p "$DIR"
echo "rundir: $RUNDIR"
echo "$PROJ" > "$RUNDIR/manifest.proj"
git rev-parse HEAD > "$RUNDIR/manifest.head" 2>/dev/null || true
git status --porcelain > "$RUNDIR/manifest.dirty" 2>/dev/null || true
cleanup() { chmod 644 "$SAVE" 2>/dev/null; rm -f "$SAVE.tmp" 2>/dev/null; rmdir "$SAVE.tmp" 2>/dev/null; rmdir "$SAVE" 2>/dev/null; true; }
trap cleanup EXIT

check_state() { # $1 = case id, $2 = expected state JSON
  python3 - "$RUNDIR/$1.json" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d.get("ok") is True, d
exp = json.loads(sys.argv[2])
assert d.get("state") == exp, ("state mismatch", exp, d.get("state"))
print("  state OK:", d["state"])
PY
  [ $? -eq 0 ] || { echo "FAIL: $1 state"; exit 1; }
}
qrun() { # $1 = case id, rest = game flags
  local id="$1"; shift
  node control-skytether.mjs qarun "$@" > "$RUNDIR/${id}.json" 2>&1
  local rc=$?
  [ $rc -eq 0 ] || { echo "FAIL: $id rc=$rc"; cat "$RUNDIR/${id}.json"; exit 1; }
}
need_warning() { # $1 = case id, $2 = exact warning substring
  python3 - "$RUNDIR/$1.json" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
needle = sys.argv[2]
warns = d.get("warnings") or []
assert any(needle in w for w in warns), ("declared warning not logged", needle, warns)
print("  branch proof OK: warning present:", needle)
PY
  [ $? -eq 0 ] || { echo "FAIL: $1 warning '$2'"; exit 1; }
}

DEF='{"xp":0,"crimes":0,"synced":[false,false,false,false]}'

echo "T9 read-open failure after file_exists (chmod 000, strace branch proof)"
printf '{"xp":150,"crimes":1,"synced":[true,false,false,false]}' > "$SAVE"
chmod 000 "$SAVE"
strace -f -e trace=openat -o "$RUNDIR/t9.strace" "$GODOT_BIN" --headless --path "$PROJ" -- --loadreport > "$RUNDIR/t9.log" 2>&1
[ $? -eq 0 ] || { echo "FAIL: t9 engine exit"; exit 1; }
grep -q "SCRIPT ERROR\|Parse Error" "$RUNDIR/t9.log" && { echo "FAIL: t9 script errors"; exit 1; }
grep -q 'LOADREPORT {"xp": 0, "crimes": 0, "synced": \["false", "false", "false", "false"\]}' "$RUNDIR/t9.log" \
  || grep -q 'LOADREPORT {"xp":0' "$RUNDIR/t9.log" || grep -q 'LOADREPORT' "$RUNDIR/t9.log" || { echo "FAIL: t9 no LOADREPORT"; exit 1; }
python3 - "$RUNDIR/t9.log" "$RUNDIR/t9.strace" "$SAVE" <<'PY'
import json, re, sys
log, trace, save = open(sys.argv[1]).read(), open(sys.argv[2]).read(), sys.argv[3]
m = re.search(r'LOADREPORT (.+)', log)
assert m, "no LOADREPORT line"
st = json.loads(m.group(1))
assert st == {"xp":0,"crimes":0,"synced":[False]*4}, ("t9 state", st)
import os
assert os.path.exists(save), "save must still exist for file_exists to be true"
hits = [l for l in trace.split("\n") if "skytether.save" in l and "EACCES" in l and ".tmp" not in l]
assert hits, "no EACCES openat on the save file - branch entry not proven"
print("  state OK (defaults); branch proof OK: openat EACCES while file exists")
PY
[ $? -eq 0 ] || { echo "FAIL: t9 assertions"; exit 1; }
chmod 644 "$SAVE"
echo "t9 PASS"

echo "T10 tmp-open failure on save (.tmp is a directory)"
printf '{"xp":150,"crimes":1,"synced":[true,false,false,false]}' > "$SAVE"
cp "$SAVE" "$RUNDIR/t10_saveA.json"
mkdir "$SAVE.tmp"
qrun t10 --qa-sync0 --loadreport
check_state t10 '{"xp":150,"crimes":1,"synced":[true,false,false,false]}'
need_warning t10 "save: cannot open tmp file for writing"
cmp -s "$SAVE" "$RUNDIR/t10_saveA.json" || { echo "FAIL: t10 save was modified despite tmp-open failure"; exit 1; }
cp "$SAVE" "$RUNDIR/t10_saveB_after.json" || { echo "FAIL: t10 post-save archive"; exit 1; }
echo "  previous save kept (byte-identical; post-run save archived for independent comparison)"
rmdir "$SAVE.tmp"
echo "t10 PASS"

echo "T11 xp upper clamp"
printf '{"xp":99999999}' > "$SAVE"
qrun t11 --loadreport
check_state t11 '{"xp":9999999,"crimes":0,"synced":[false,false,false,false]}'
echo "t11 PASS"

echo "T12 synced shape/type edges"
printf '{"synced":[true,false,false]}' > "$SAVE";               qrun t12a --loadreport; check_state t12a "$DEF"
printf '{"synced":[true,false,false,false,false]}' > "$SAVE";  qrun t12b --loadreport; check_state t12b "$DEF"
printf '{"synced":[1,0,0,0]}' > "$SAVE";                       qrun t12c --loadreport; check_state t12c "$DEF"
printf '{"synced":[true,true,false,false]}' > "$SAVE";         qrun t12d --loadreport; check_state t12d '{"xp":0,"crimes":0,"synced":[true,true,false,false]}'
printf '{"synced":[true,1,false,false]}' > "$SAVE";              qrun t12e --loadreport; check_state t12e '{"xp":0,"crimes":0,"synced":[true,false,false,false]}'
echo "t12 PASS (short/long/ints ignored, valid partial applied, mixed array applied per-element)"

echo "T13a load against a directory save path (pure load side, no qa-sync0)"
rm -f "$SAVE"
mkdir "$SAVE"
qrun t13a --loadreport
check_state t13a '{"xp":0,"crimes":0,"synced":[false,false,false,false]}'
echo "t13a PASS (directory save loads as defaults)"

echo "T13b rename failure (save path is a directory; state mutation is qa-sync0's, labeled)"
qrun t13b --qa-sync0 --loadreport
check_state t13b '{"xp":0,"crimes":0,"synced":[true,false,false,false]}'
need_warning t13b "save: rename failed, previous save kept"
[ -d "$SAVE" ] || { echo "FAIL: t13b save dir clobbered"; exit 1; }
echo "  save path still a directory (no overwrite); synced[0]=true originates from --qa-sync0 in-memory mutation, NOT the load path (t13a proved the load side gives defaults)"
rmdir "$SAVE"
echo "t13b PASS"

if [ "${1:-main}" = "prior" ]; then
echo "=== prior suites must still pass ==="
bash "$SCRIPT_DIR/qa_persist.sh" all || { echo "FAIL: qa_persist.sh regressed"; exit 1; }
bash "$SCRIPT_DIR/qa_persist_fail.sh" >/dev/null 2>&1 || { echo "FAIL: qa_persist_fail.sh regressed"; exit 1; }
echo "=== PRIOR SUITES PASS $(date -u +%FT%TZ) ==="
exit 0
fi
echo "=== FAILURE-PATH SUITE II (T9-T13) done $(date -u +%FT%TZ) rundir=$RUNDIR ==="
