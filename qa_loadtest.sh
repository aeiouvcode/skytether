#!/bin/bash
# Feeds each qa_fixtures/*.save through a fresh --loadreport process.
# Expectation: 0 script errors, restored state = safe defaults (xp 0, crimes 0, all synced false).
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"; export SKY_PROJ="$PROJ"
SAVE=~/.local/share/godot/app_userdata/SKYTETHER/skytether.save
cd "$PROJ"
for f in qa_fixtures/*.save; do
  echo "=== FIXTURE $f $(date -u +%FT%TZ) : $(cat "$f") ==="
  cp "$f" "$SAVE"
  node control-skytether.mjs loadreport > /tmp/qa_loadtest.json 2>&1
  rc=$?
  echo "cli rc=$rc output: $(cat /tmp/qa_loadtest.json)"
  python3 -c "
import json
d = json.load(open('/tmp/qa_loadtest.json'))
assert d.get('ok') is True and d['state'] == {'xp':0,'crimes':0,'synced':[False,False,False,False]}, d
print('fixture OK: defaults restored, no coercion')" || { echo "FAIL: $f"; exit 1; }
done
echo "=== LOADTEST PASS $(date -u +%FT%TZ) ==="
