#!/bin/bash
# C36 persistence failure-path suite: craft a save, boot --loadreport via the CLI,
# assert the declared restored state exactly. Complements qa_persist.sh (happy path).
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"
export SKY_PROJ="$PROJ"
SAVE=~/.local/share/godot/app_userdata/SKYTETHER/skytether.save
RUNDIR="$(mktemp -d /tmp/qa_persist_fail.XXXXXX)" || { echo "FAIL: mktemp"; exit 1; }
cd "$PROJ"
[ -f project.godot ] || { echo "FAIL: not a Godot project: $PROJ"; exit 1; }
echo "rundir: $RUNDIR"
echo "$PROJ" > "$RUNDIR/manifest.proj"
git rev-parse HEAD > "$RUNDIR/manifest.head" 2>/dev/null || true
git status --porcelain > "$RUNDIR/manifest.dirty" 2>/dev/null || true

check() { # $1 = case id, $2 = expected JSON (compact, key order xp/crimes/synced as printed)
  local id="$1" expected="$2"
  node control-skytether.mjs loadreport > "$RUNDIR/${id}.json" 2>&1
  local rc=$?
  [ $rc -eq 0 ] || { echo "FAIL: $id rc=$rc"; exit 1; }
  python3 - "$RUNDIR/${id}.json" "$expected" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d.get("ok") is True, d
exp = json.loads(sys.argv[2])
got = d.get("state")
assert got == exp, ("state mismatch", exp, got)
print("  state OK:", got)
PY
  [ $? -eq 0 ] || { echo "FAIL: $id state expectation $2"; exit 1; }
  echo "$id PASS"
}

DEF='{"xp":0,"crimes":0,"synced":[false,false,false,false]}'

echo "T1 corrupt JSON"; printf '{not json' > "$SAVE"; check t1 "$DEF"
echo "T2 truncated prefix"; printf '{"xp": 150, "cri' > "$SAVE"; check t2 "$DEF"
echo "T3 wrong types"; printf '{"xp":"150","crimes":true,"synced":"yes"}' > "$SAVE"; check t3 "$DEF"
echo "T4 out-of-range clamp"; printf '{"xp":-50,"crimes":99999999,"synced":[true,true,true,true]}' > "$SAVE"; check t4 '{"xp":0,"crimes":999999,"synced":[true,true,true,true]}'
echo "T5 empty file"; : > "$SAVE"; check t5 "$DEF"
echo "T6 missing synced key"; printf '{"xp":150,"crimes":1}' > "$SAVE"; check t6 '{"xp":150,"crimes":1,"synced":[false,false,false,false]}'
echo "T7 binary garbage"; printf '\x00\x01\xff\xfe\x08binary\x00' > "$SAVE"; check t7 "$DEF"
echo "T8 extra keys ignored"; printf '{"xp":150,"crimes":1,"synced":[true,false,false,false],"hacker":1}' > "$SAVE"; check t8 '{"xp":150,"crimes":1,"synced":[true,false,false,false]}'

echo "=== prior happy-path suite must still pass ==="
bash "$SCRIPT_DIR/qa_persist.sh" all || { echo "FAIL: qa_persist.sh all regressed"; exit 1; }
echo "=== FAILURE-PATH SUITE PASS $(date -u +%FT%TZ) rundir=$RUNDIR ==="
