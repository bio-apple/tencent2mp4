#!/bin/bash
# Build an offline.m3u8-compatible playlist from local .ts segments
# Usage: ./build-offline-m3u8.sh "<path/to/xxx.hls dir>"
set -uo pipefail
SRC="${1:?usage: $0 <xxx.hls dir>}"
SRC="${SRC%/}"
M="$SRC/offline.gen.m3u8"

[ -d "$SRC" ] || { echo "directory not found: $SRC"; exit 1; }

if [ -f "$SRC/offline.m3u8" ]; then
  echo "offline.m3u8 already exists - nothing to do"
  exit 0
fi

COUNT=$(find "$SRC" -name '*.ts' | wc -l | tr -d ' ')
[ "$COUNT" -gt 0 ] || { echo "no .ts segments found"; exit 1; }

TMP_LIST=$(mktemp)
trap 'rm -f "$TMP_LIST"' EXIT
find "$SRC" -name '*.ts' -print0 | xargs -0 ls \
  | awk -F/ '{print $NF"\t"$0}' | sort -n -k1 | cut -f2- > "$TMP_LIST"

{
  printf '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXT-X-INDEPENDENT-SEGMENTS\n#EXT-X-TARGETDURATION:17\n#EXT-X-MEDIA-SEQUENCE:0\n'
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f" 2>/dev/null | head -1)
    [ -n "$dur" ] || dur=10
    printf '#EXTINF:%s,\n%s\n' "$dur" "$f"
  done < "$TMP_LIST"
  printf '#EXT-X-ENDLIST\n'
} > "$M"

GEN=$(grep -c '^#EXTINF' "$M" || true)
BAD=0
while IFS= read -r p; do
  [ -f "$p" ] || BAD=$((BAD+1))
done < <(grep -v '^#' "$M")
DUR=$(grep '^#EXTINF' "$M" | sed 's/^#EXTINF://; s/,$//' | awk '{s+=$1} END{printf "%02d:%02d:%05.2f", int(s/3600), int((s%3600)/60), s%60}')

echo "segments=$COUNT indexed=$GEN bad_paths=$BAD total_duration=$DUR"
echo "playlist written: $M"
