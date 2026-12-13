#!/bin/bash
# Headless demo: run rgbd_mmt (the paper's multi-motion tracker) on the bundled
# KITTI sample and check that it tracks the camera and the moving objects.
# Output images and logs go to $MMT_OUT_DIR (default: a new temporary directory).
set -u
MMT_ROOT=${MMT_ROOT:-/mmt}
SEQ=${1:-$MMT_ROOT/kitti_sample}
SETTINGS=${2:-$SEQ/kitti03.yaml}
OUT=${MMT_OUT_DIR:-$(mktemp -d)}
mkdir -p "$OUT"
export MMT_OUT_DIR="$OUT"

echo "[demo] sequence: $SEQ  settings: $SETTINGS  output: $OUT"
cd "$OUT" || exit 1

# The bundled kitti_sample has 5 frames of images/depth/flow/masks, but
# times.txt lists 11 timestamps and object_pose.txt has rows for frames 0-11.
# rgbd_mmt sizes its per-frame tables from times.txt and indexes them with the
# object_pose frame ids, so frame id 11 writes out of bounds (segfault), and
# frames 5-10 would have no image. Run on a consistent view of the sequence:
# the first N frames, N = number of RGB images.
N=$(find "$SEQ/image" -name '*.png' | wc -l)
VIEW="$OUT/sequence"
mkdir -p "$VIEW"
for d in image depth flow semantic; do ln -sfn "$SEQ/$d" "$VIEW/$d"; done
head -n "$N" "$SEQ/times.txt" > "$VIEW/times.txt"
head -n "$N" "$SEQ/pose_gt.txt" > "$VIEW/pose_gt.txt"
awk -v n="$N" '$1 < n' "$SEQ/object_pose.txt" > "$VIEW/object_pose.txt"
echo "[demo] using the first $N frames ($(grep -c . "$SEQ/times.txt") timestamps listed upstream)"
SEQ_ORIG="$SEQ"
SEQ="$VIEW"
LD_PRELOAD=/usr/local/lib/libhighgui_shim.so \
    "$MMT_ROOT/Examples/RGB-D/rgbd_mmt" "$MMT_ROOT/Vocabulary/ORBvoc.txt" "$SETTINGS" "$SEQ" \
    > "$OUT/rgbd_mmt.log" 2>&1
rc=$?
grep -E "Processing Frame|relative pose error|object speed|tracking time" "$OUT/rgbd_mmt.log"

nframes=$(grep -c "Processing Frame" "$OUT/rgbd_mmt.log")
ncam=$(grep -c "relative pose error of estimated camera pose, t: .*%" "$OUT/rgbd_mmt.log")
nobj=$(grep -c "estimated and ground truth object speed" "$OUT/rgbd_mmt.log")
expected=$N
echo "[demo] sequence $SEQ_ORIG: exit code $rc, frames processed $nframes/$expected, camera RPE lines $ncam, object speed lines $nobj"
echo "[demo] images written: $(find "$OUT" -name '*.png' | wc -l) in $OUT"
if [ "$rc" -eq 0 ] && [ "$nframes" -eq "$expected" ] && [ "$ncam" -gt 0 ] && [ "$nobj" -gt 0 ]; then
    echo "[demo] RESULT: PASS"
    exit 0
fi
echo "[demo] RESULT: FAIL (see $OUT/rgbd_mmt.log)"
exit 1
