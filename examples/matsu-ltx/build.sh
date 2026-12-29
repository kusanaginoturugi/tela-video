#!/bin/sh
# 撮影済みのカットと録音から matsu-ltx.mp4 と matsu-ltx-pd.mp4 を組む（1 分ほど。GPU は使わない）。
# 灯籠の合成 (dusk.py)、音 (mix.py)、録音素材は ../matsu のものを使う。録音は先に ../matsu/fetch-sounds.sh で取っておく。
set -eu
cd "$(dirname "$0")"
W=work/build; S=../matsu/sound; mkdir -p "$W"
wait_take=$(awk -F'\t' '$1=="wait"{print "takes/" $1 "-" $2 ".avi"}' shots.tsv)
ffmpeg -nostdin -v error -y -i "$wait_take" -vf crop=960:540 -an -c:v libx264 -crf 8 -pix_fmt yuv420p "$W/wait.mp4"
# shellcheck disable=SC2046
python3 ../matsu/dusk.py "$W/wait.mp4" "$W/wait-comp.mp4" "$W/lights.json" $(cat dusk.args)
python3 edit.py takes "$W"
# LTX-2.x のライセンスは、AI による生成だという表示を外さないよう求めている。完成版にも書いておく
mix() {
  python3 "$S/mix.py" "$S/src" "$W/mix$2.wav" "$1" "$W/timeline.json" "$W/lights.json" &&
  ffmpeg -nostdin -v error -y -i "$W/cut/v.mp4" -i "$W/mix$2.wav" -map 0:v -map 1:a -map_metadata -1 \
    -metadata title='松' -metadata comment='AI-generated video (LTX-2.5 by Lightricks). Sound: edited field recordings.' \
    -c:v copy -c:a aac -b:a 224k -movflags +faststart "matsu-ltx$2.mp4"
}
mix geta-kyoto.mp3 '' & p1=$!
mix geta-tainan.flac -pd & p2=$!
wait $p1; wait $p2
ls -l matsu-ltx.mp4 matsu-ltx-pd.mp4
