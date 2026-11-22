#!/bin/bash
# C13 persistence harness: two-process save/restore proof (native backend).
# Run A: fresh state, QA-sync district 0, autopilot stops crimes, save written.
# Run B: separate fresh process, no flags - HUD must show restored XP/CRIMES/DISTRICTS.
# Prints launch/exit boundaries and save snapshots for independent review.
set -u
SAVE=~/.local/share/godot/app_userdata/SKYTETHER/skytether.save
cd "$(dirname "$0")"

echo "=== SETUP $(date -u +%FT%TZ) : deleting save ==="
rm -f "$SAVE"
echo "save present after delete: $(test -f "$SAVE" && echo yes || echo no)"

echo "=== RUN A LAUNCH $(date -u +%FT%TZ) : --qa-sync0 + seq capture ==="
node control-skytether.mjs screenshot --seq 30 --max 300 --extra "--qa-sync0" > /tmp/qa_persist_runA.json 2>&1
echo "=== RUN A EXIT $? $(date -u +%FT%TZ) ==="
echo "--- save after run A ---"
cat "$SAVE" 2>/dev/null || echo "MISSING"
echo ""

echo "=== RUN B LAUNCH $(date -u +%FT%TZ) : no flags, fresh process ==="
node control-skytether.mjs screenshot > /tmp/qa_persist_runB.json 2>&1
echo "=== RUN B EXIT $? $(date -u +%FT%TZ) ==="
cp -f /tmp/qa/c4_f60.png /tmp/qa/persist_sync_restore_f60.png
echo "--- save after run B ---"
cat "$SAVE" 2>/dev/null || echo "MISSING"
echo ""
echo "=== HARNESS DONE $(date -u +%FT%TZ) : restore frame at /tmp/qa/persist_sync_restore_f60.png ==="
