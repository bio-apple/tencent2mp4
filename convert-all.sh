#!/bin/bash
# Convert every Tencent Video offline cache under videoNew/ to MP4.
# Usage: ./convert-all.sh [output dir]
# Long jobs: run in background -> nohup ./convert-all.sh > convert-all.log 2>&1 &
set -uo pipefail

BASE="$HOME/Library/Containers/com.tencent.tenvideo/Data/Library/Application Support/Download/videoNew"
OUT_DIR="${1:-$(cd "$(dirname "$0")" && pwd)}"
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT_DIR"

[ -d "$BASE" ] || { echo "cache dir not found: $BASE"; exit 1; }

TOTAL=0; DONE=0; FAIL=0
for d in "$BASE"/*.hls; do
  [ -d "$d" ] || continue
  ID=$(basename "$d" .hls)
  TOTAL=$((TOTAL+1))
  echo "=============================================================="
  echo "[$TOTAL] $ID"
  echo "--------------------------------------------------------------"
  if "$HERE/convert-tenvideo.sh" "$d" "$OUT_DIR"; then
    DONE=$((DONE+1))
  else
    FAIL=$((FAIL+1)); echo "FAILED: $ID"
  fi
  echo
done

echo "=============================================================="
echo "total=$TOTAL  ok=$DONE  failed=$FAIL"
echo "output dir: $OUT_DIR"
