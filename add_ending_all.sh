#!/usr/bin/env bash
set -euo pipefail

IN_DIR="./jrp2018_2"      # ← 変更: 入力フォルダ
OUT_DIR="./output"      # 自動で作成されます（mkdir -p）
ENDING="ending.mp4"
EXT="mp4"
TRIM_T=116              # ← 変更: 末尾46秒をカット

WIDTH=1920; HEIGHT=1080; FPS=30
CRF=18; PRESET="veryfast"; ABIT="192k"

mkdir -p "$OUT_DIR"

has_audio () { ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$1" | grep -q .; }

shopt -s nullglob
for SRC in "$IN_DIR"/*."$EXT"; do
  BASENAME="$(basename "$SRC" ".$EXT")"
  TMP="$(dirname "$SRC")/${BASENAME}__main_tmp.mp4"

  if (( TRIM_T > 0 )); then
    DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$SRC")
    MAIN_LEN=$(awk -v d="$DUR" -v t="$TRIM_T" 'BEGIN{printf "%.3f", d - t}')
    # （任意の安全策）素材が短すぎる場合はスキップ
    if awk -v m="$MAIN_LEN" 'BEGIN{exit (m<=0)?0:1}'; then
      echo "[${BASENAME}] 長さが 46 秒以下のためスキップします。"
      continue
    fi
    ffmpeg -hide_banner -y -i "$SRC" -t "$MAIN_LEN" -c copy "$TMP"
  else
    cp -f "$SRC" "$TMP"
  fi

  if has_audio "$TMP" && has_audio "$ENDING"; then
    echo "[${BASENAME}] both have audio -> concat A/V"
    ffmpeg -hide_banner -y \
      -i "$TMP" -i "$ENDING" \
      -filter_complex "[0:v]scale=${WIDTH}:${HEIGHT}:flags=lanczos,fps=${FPS},format=yuv420p,setpts=PTS-STARTPTS[v0];[1:v]scale=${WIDTH}:${HEIGHT}:flags=lanczos,fps=${FPS},format=yuv420p,setpts=PTS-STARTPTS[v1];[0:a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[a0];[1:a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[a1];[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]" \
      -map "[v]" -map "[a]" -c:v libx264 -crf ${CRF} -preset ${PRESET} -c:a aac -b:a ${ABIT} -movflags +faststart \
      "$OUT_DIR/${BASENAME}_final.$EXT"
  else
    echo "[${BASENAME}] audio missing -> concat video only"
    ffmpeg -hide_banner -y \
      -i "$TMP" -i "$ENDING" \
      -filter_complex "[0:v]scale=${WIDTH}:${HEIGHT}:flags=lanczos,fps=${FPS},format=yuv420p,setpts=PTS-STARTPTS[v0];[1:v]scale=${WIDTH}:${HEIGHT}:flags=lanczos,fps=${FPS},format=yuv420p,setpts=PTS-STARTPTS[v1];[v0][v1]concat=n=2:v=1:a=0[v]" \
      -map "[v]" -c:v libx264 -crf ${CRF} -preset ${PRESET} -movflags +faststart \
      "$OUT_DIR/${BASENAME}_final.$EXT"
  fi

  rm -f "$TMP"
done
echo "All done."

