#!/bin/bash
# C34 persistence CAMERA harness: rendered-frame proof that a fresh process restores the save.
# Builds on qa_persist.sh (phase-A snapshot + JSON round trip), then captures:
#   CAM-RESTORED - fresh process with the save present, f60 rendered frame
#   CAM-CONTROL  - fresh process with the save moved aside, same vantage, save restored after
# Usage: qa_persist_cam.sh   (self-contained; runs qa_persist.sh all first)
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJ="${SKY_PROJ:-$SCRIPT_DIR}"
export SKY_PROJ="$PROJ"
SAVE=~/.local/share/godot/app_userdata/SKYTETHER/skytether.save
RUNPTR=/tmp/qa_persist_rundir
cd "$PROJ"
[ -f project.godot ] || { echo "FAIL: PROJ is not a Godot project: $PROJ"; exit 1; }

PHASE="${1:-all}"   # all | cam | cam1 | cam2 | guard (split phases fit time-capped shells)
case "$PHASE" in all|cam)
echo "=== PHASE A $(date -u +%FT%TZ) : qa_persist.sh all (JSON round trip + snapshot) ==="
bash "$SCRIPT_DIR/qa_persist.sh" all || { echo "FAIL: qa_persist.sh all"; exit 1; }
;; esac
[ -f "$RUNPTR" ] || { echo "FAIL: no run pointer after phase A"; exit 1; }
RUNDIR="$(cat "$RUNPTR")"
SNAP="$RUNDIR/saveA.json"
[ -f "$SNAP" ] || { echo "FAIL: no phase-A snapshot"; exit 1; }
[ -f "$RUNDIR/manifest.proj" ] && [ "$(cat "$RUNDIR/manifest.proj")" = "$PROJ" ] \
  || { echo "FAIL: snapshot from a different checkout"; exit 1; }
# manifest honesty (critic C34): HEAD alone does not prove the run matched the commit; record the dirty tree
git status --porcelain > "$RUNDIR/manifest.dirty" 2>/dev/null || true
if [ -s "$RUNDIR/manifest.dirty" ]; then
  echo "NOTE: working tree is DIRTY vs $(cat "$RUNDIR/manifest.head" 2>/dev/null) - run state is commit + uncommitted edits:"
  cat "$RUNDIR/manifest.dirty"
else
  echo "working tree clean at $(cat "$RUNDIR/manifest.head" 2>/dev/null) - run == commit"
fi
cmp -s "$SAVE" "$SNAP" || { echo "FAIL: live save differs from phase-A snapshot before camera runs"; exit 1; }
echo "phase-A snapshot verified: $(cat "$SNAP")"

run_cam() { # $1 = label -> $RUNDIR/$1_f60.png
  local label="$1"
  node control-skytether.mjs screenshot --max 70 --extra "--qa-freeze" > "$RUNDIR/${label}.json" 2>&1
  local rc=$?
  [ $rc -eq 0 ] || { echo "FAIL: $label rc=$rc"; cat "$RUNDIR/${label}.json"; exit 1; }
  python3 -c "import json; d=json.load(open('$RUNDIR/${label}.json')); assert d.get('ok') is True, d" \
    || { echo "FAIL: $label ok is not literal true"; exit 1; }
  [ -f /tmp/qa/c4_f60.png ] || { echo "FAIL: $label produced no c4_f60.png"; exit 1; }
  cp /tmp/qa/c4_f60.png "$RUNDIR/${label}_f60.png" || { echo "FAIL: $label frame cp"; exit 1; }
  echo "$label frame: $(sha256sum "$RUNDIR/${label}_f60.png" | cut -d' ' -f1)"
}

case "$PHASE" in all|cam|cam1)
echo "=== CAM-RESTORED $(date -u +%FT%TZ) : fresh process, save present, autopilot frozen ==="
run_cam cam_restored
cmp -s "$SAVE" "$SNAP" || { echo "FAIL: camera run mutated the save"; exit 1; }
echo "save unchanged by camera run (byte-identical to snapshot)"
;; esac

case "$PHASE" in all|cam|cam2)
echo "=== CAM-CONTROL $(date -u +%FT%TZ) : fresh process, save moved aside, autopilot frozen ==="
mv "$SAVE" "$RUNDIR/save.aside" || { echo "FAIL: cannot move save aside"; exit 1; }
# safety net (critic C34): whatever happens next - failure, kill, signal - put the save back
cleanup_save() { [ -f "$RUNDIR/save.aside" ] && mv -f "$RUNDIR/save.aside" "$SAVE" && echo "cleanup: save restored"; }
trap cleanup_save EXIT INT TERM
run_cam cam_control
mv "$RUNDIR/save.aside" "$SAVE" || { echo "FAIL: cannot restore save"; exit 1; }
trap - EXIT INT TERM
cmp -s "$SAVE" "$SNAP" || { echo "FAIL: save not restored to snapshot bytes"; exit 1; }
echo "save restored after control"
;; esac

case "$PHASE" in all|cam|guard)

python3 - "$RUNDIR" <<'PY'
import hashlib, json, sys
import numpy as np
from PIL import Image
rundir = sys.argv[1]
a = np.asarray(Image.open(rundir + "/cam_restored_f60.png").convert("RGB"), dtype=np.int16)
b = np.asarray(Image.open(rundir + "/cam_control_f60.png").convert("RGB"), dtype=np.int16)
assert a.shape == b.shape, ("resolution mismatch", a.shape, b.shape)
ha = hashlib.sha256(open(rundir + "/cam_restored_f60.png","rb").read()).hexdigest()
hb = hashlib.sha256(open(rundir + "/cam_control_f60.png","rb").read()).hexdigest()
assert ha != hb, "identical digests - capture is not live"
snap = json.load(open(rundir + "/saveA.json"))
hud_a, hud_b = a[0:40, 0:960], b[0:40, 0:960]
diff = int((np.abs(hud_a - hud_b).max(axis=2) > 16).sum())
assert 50 <= diff <= 200000, ("HUD-band diff out of declared bounds", diff)
Image.fromarray(a[0:40, 0:420].astype(np.uint8)).resize((840, 80), Image.NEAREST).save(rundir + "/cam_restored_hudcrop.png")
Image.fromarray(b[0:40, 0:420].astype(np.uint8)).resize((840, 80), Image.NEAREST).save(rundir + "/cam_control_hudcrop.png")
print("CAMERA GUARDS PASS: distinct digests, HUD-band diff px =", diff, "(declared bounds [50, 200000])")
print("expected restored values from snapshot:", snap)
PY
[ $? -eq 0 ] || { echo "FAIL: camera guards"; exit 1; }
echo "=== CAMERA HARNESS PASS $(date -u +%FT%TZ) rundir=$RUNDIR ==="
;; esac
