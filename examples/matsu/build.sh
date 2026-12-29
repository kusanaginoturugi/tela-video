#!/bin/sh
# 撮影済みのカットと録音から完成版を組む（1 分ほど。GPU は使わない）。
#   ./build.sh            takes/ から matsu.mp4 と matsu-pd.mp4
#   ./build.sh 100        takes-100/（別キャスト版）から matsu-100.mp4 と matsu-100-pd.mp4
set -eu
cd "$(dirname "$0")"
add=${1:-0}; dir=takes; tag=; [ "$add" = 0 ] || { dir=takes-$add; tag=-$add; }
W=work/build$tag; mkdir -p "$W"
python3 -c 'import numpy, scipy' || { echo 'numpy と scipy が要る（Arch: python-numpy python-scipy、Debian: python3-numpy python3-scipy）' >&2; exit 1; }
if [ "$add" = 0 ]; then python3 dusk.py "$dir/wait.mp4" "$W/wait-comp.mp4" "$W/lights.json"
else   # 構図が変わると灯籠や猫の位置も変わるので、合成はせず生成されたままの映像を引き延ばして使う
  ffmpeg -v error -y -i "$dir/wait.mp4" -vf 'setpts=PTS*1.62,fps=24' -frames:v 336 -an -crf 12 "$W/wait-comp.mp4"
  echo '[]' >"$W/lights.json"
fi
python3 run.py "$dir/side.mp4" "$W/run-comp.mp4"
python3 edit.py "$dir" "$W"
# 京都の足音は CC BY-SA 3.0、-pd は全部 Public Domain Mark。2 本を同時に作る
mix() {
  python3 sound/mix.py sound/src "$W/mix$2.wav" "$1" "$W/timeline.json" "$W/lights.json" &&
  ffmpeg -nostdin -v error -y -i "$W/cut/v.mp4" -i "$W/mix$2.wav" -map 0:v -map 1:a -map_metadata -1 -c:v copy -c:a aac -b:a 224k -movflags +faststart "matsu$tag$2.mp4"
}
mix geta-kyoto.mp3 '' & p1=$!
mix geta-tainan.flac -pd & p2=$!
wait $p1; wait $p2
ls -l matsu$tag.mp4 matsu$tag-pd.mp4
