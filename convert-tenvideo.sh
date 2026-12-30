#!/bin/bash
# Tencent Video offline cache (HLS) -> MP4
#   - TS segments      : MPEG-TS (magic 4740001x)
#   - fMP4/CMAF segments: ftyp+moov init + sidx/moof/mdat fragments (magic 0000001c ftyp)
#   - VVC/H.264/HEVC sources, missing offline.m3u8
# Usage: ./convert-tenvideo.sh "<path/to/xxx.hls dir>" [output dir]
set -uo pipefail

SRC="${1:?usage: $0 <xxx.hls dir> [output dir]}"
OUT_DIR="${2:-$(cd "$(dirname "$0")" && pwd)}"
SRC="${SRC%/}"
NAME="$(basename "$SRC" .hls)"
OUT="$OUT_DIR/$NAME.mp4"

[ -d "$SRC" ] || { echo "directory not found: $SRC"; exit 1; }
command -v ffmpeg >/dev/null || { echo "ffmpeg not found: brew install ffmpeg"; exit 1; }
mkdir -p "$OUT_DIR"

# --- helper: numeric order of all .ts segments (paths contain spaces) ----------
list_segments() {
  find "$SRC" -name '*.ts' -print0 | xargs -0 ls 2>/dev/null \
    | awk -F/ '{print $NF"\t"$0}' | sort -n -k1 | cut -f2-
}

FIRST=$(list_segments | head -1)
[ -n "$FIRST" ] || { echo "no .ts segments found"; exit 1; }

# --- 1) detect container format ----------------------------------------------
MAGIC=$(xxd -p -l 8 "$FIRST")
case "$MAGIC" in
  4740001*) FORMAT="ts" ;;
  *)         FORMAT="fmp4" ;;
esac
SEG_COUNT=$(list_segments | wc -l | tr -d ' ')
echo "container : $FORMAT"
echo "segments  : $SEG_COUNT"

TMP=""
cleanup() { [ -n "$TMP" ] && rm -f "$TMP"; }
trap cleanup EXIT

# --- 2) build the input -------------------------------------------------------
if [ "$FORMAT" = "fmp4" ]; then
  # CMAF/fMP4: segment 0 = ftyp+moov (init), the rest = sidx+moof+mdat fragments.
  # ffmpeg cannot demux the .ts-named fragments directly -> concatenate in order.
  echo "action    : concatenating fMP4 fragments (init + fragments)"
  TMP="$OUT_DIR/.$NAME.fmp4.tmp"
  rm -f "$TMP"
  while IFS= read -r f; do cat "$f" >> "$TMP"; done < <(list_segments)
  INPUT="$TMP"
  INPUT_ARGS=(-i "$INPUT")
else
  PLAYLIST="$SRC/offline.m3u8"
  [ -f "$PLAYLIST" ] || PLAYLIST="$SRC/offline.gen.m3u8"
  if [ ! -f "$PLAYLIST" ]; then
    echo "action    : offline.m3u8 missing -> generating from .ts segments"
    "$(dirname "$0")/build-offline-m3u8.sh" "$SRC"
    PLAYLIST="$SRC/offline.gen.m3u8"
  fi
  [ -f "$PLAYLIST" ] || { echo "no usable playlist"; exit 1; }
  INPUT="$PLAYLIST"
  INPUT_ARGS=(-protocol_whitelist file,tcp,http,https -i "$INPUT")
fi

# --- 3) probe codec -----------------------------------------------------------
VCODEC=$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 "$INPUT" 2>/dev/null | head -1)
echo "codec     : ${VCODEC:-unknown}"

# --- 4) transcode -------------------------------------------------------------
if [ "$VCODEC" = "h264" ] || [ "$VCODEC" = "hevc" ]; then
  echo "action    : stream copy (lossless, fast)"
  ffmpeg -hide_banner -v error -stats "${INPUT_ARGS[@]}" \
    -map 0:v:0 -map 0:a:0? -c copy -movflags +faststart -y "$OUT"
else
  echo "action    : transcode to H.264 (long job: run in background)"
  ffmpeg -hide_banner -v error -stats "${INPUT_ARGS[@]}" \
    -map 0:v:0 -map 0:a:0? \
    -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p \
    -c:a aac -b:a 128k \
    -movflags +faststart -max_muxing_queue_size 4096 -y "$OUT"
fi

echo "done      : $OUT"
ffprobe -v error -show_entries format=duration,size,bit_rate:stream=codec_name,width,height -of default=noprint_wrappers=1 "$OUT"
