#!/bin/bash
# Feeds each qa_fixtures/*.save through a fresh --loadreport process.
# Expectation: CLI rc==0, 0 script errors, restored state = safe defaults (xp 0, crimes 0, all synced false).
# C17 hardening (critic reproduced two false passes): the save dir is created/verified,
# every fixture install must cp successfully AND byte-match the fixture, the CLI rc must
# be 0 (not just printed), and output goes to a per-run directory.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"; export SKY_PROJ="$PROJ"
SAVEDIR=~/.local/share/godot/app_userdata/SKYTETHER
SAVE="$SAVEDIR/skytether.save"
RUNDIR="$(mktemp -d /tmp/qa_loadtest.XXXXXX)" || { echo "FAIL: mktemp"; exit 1; }
echo "rundir: $RUNDIR"
mkdir -p "$SAVEDIR" || { echo "FAIL: cannot create save dir $SAVEDIR"; exit 1; }
[ -d "$SAVEDIR" ] || { echo "FAIL: save dir missing after mkdir: $SAVEDIR"; exit 1; }
cd "$PROJ"
for f in qa_fixtures/*.save; do
  echo "=== FIXTURE $f $(date -u +%FT%TZ) : $(cat "$f") ==="
  rm -f "$SAVE"
  cp "$f" "$SAVE" || { echo "FAIL: fixture install cp failed: $f"; exit 1; }
  cmp -s "$f" "$SAVE" || { echo "FAIL: installed bytes differ from fixture: $f"; exit 1; }
  node control-skytether.mjs loadreport > "$RUNDIR/out.json" 2>&1
  rc=$?
  echo "cli rc=$rc output: $(cat "$RUNDIR/out.json")"
  [ $rc -eq 0 ] || { echo "FAIL: $f cli rc=$rc"; exit 1; }
  RUNDIR="$RUNDIR" python3 -c "
import json, os
d = json.load(open(os.path.join(os.environ['RUNDIR'], 'out.json')))
assert d.get('ok') is True and d['state'] == {'xp':0,'crimes':0,'synced':[False,False,False,False]}, d
print('fixture OK: defaults restored, no coercion')" || { echo "FAIL: $f"; exit 1; }
done
echo "=== LOADTEST PASS $(date -u +%FT%TZ) rundir=$RUNDIR ==="
