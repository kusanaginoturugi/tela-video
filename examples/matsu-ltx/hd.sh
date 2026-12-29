#!/bin/sh
# build.sh が作ったカットを 1 本ずつ RelayVSR で 4 倍（3840x2160）にし、半分に縮めて 1920x1080 でつなぐ。
#   ./hd.sh    matsu-ltx.mp4 と matsu-ltx-pd.mp4 から matsu-ltx-1080p.mp4 と matsu-ltx-pd-1080p.mp4（先に ../../setup.sh --upscaler と ./build.sh）
# カットごとに処理するのは、つなぎ目の前後のコマが混ざらないようにするため。中身が変わっていないカットは飛ばす。
# shellcheck disable=SC2086
set -eu
cd "$(dirname "$0")"
W=work/build; H=$W/hd; mkdir -p "$H"
TAG="-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709"
TELA=$(command -v tela || echo "$HOME/.local/bin/tela")
count() { ffprobe -v error -count_packets -select_streams v -show_entries stream=nb_read_packets -of csv=p=0 "$1" | tr -d ','; }
: >"$H/list"
for c in "$W"/cut/[0-9]*.mov; do
  n=$(basename "$c" .mov); o=$H/$n.mov; echo "file '$n.mov'" >>"$H/list"
  sum=$(sha256sum <"$c")
  if [ ! -s "$o" ] || [ "$(cat "$H/$n.sum" 2>/dev/null)" != "$sum" ]; then
    echo "拡大: $n ($(count "$c") コマ)"
    # 960x540 の 4 倍は 209 コマを一度に通すと 12GB に収まらない。120 コマずつに割り、8 コマ重ねて溶かしながらつなぐ
    total=$(count "$c"); at=0; i=0; prev=; in=; fc=
    while :; do
      ffmpeg -nostdin -v error -y -i "$c" -vf "trim=start_frame=$at:end_frame=$((at + 120)),setpts=PTS-STARTPTS" -an -r 24 -c:v libx264 -crf 6 -pix_fmt yuv420p $TAG "$H/in.mp4"
      rm -f "$H"/x4*.mp4   # tela は同名のファイルを上書きせず、別名で書き出す
      "$TELA" render -i "$H/in.mp4" --upscaler relayvsr-x4 --vram-budget 10gb -o "$H/x4.mp4" >"$H/$n.log" 2>&1 </dev/null || { tail -n 5 "$H/$n.log" >&2; exit 1; }
      ffmpeg -nostdin -v error -y -i "$H/x4.mp4" -vf 'scale=1920:1080:flags=lanczos' -an -r 24 -c:v libx264 -crf 8 -preset veryfast -pix_fmt yuv420p $TAG "$H/part$i.mov"
      in="$in -i $H/part$i.mov"
      if [ $i = 0 ]; then prev='[0:v]'
      else fc="${fc}${prev}[${i}:v]xfade=transition=fade:duration=0.33333:offset=$(awk "BEGIN{print $at/24}")[m${i}];"; prev="[m${i}]"; fi
      [ $((at + 120)) -ge "$total" ] && break
      at=$((at + 112)); i=$((i + 1))
    done
    ffmpeg -nostdin -v error -y $in -filter_complex "$fc${prev}fps=24,format=yuv420p[v]" -map '[v]' -c:v libx264 -crf 14 -preset fast $TAG "$H/tmp.mov"
    [ "$(count "$H/tmp.mov")" = "$(count "$c")" ] || { echo "コマ数が変わった: $n" >&2; exit 1; }
    mv "$H/tmp.mov" "$o"; echo "$sum" >"$H/$n.sum"
  fi
done
rm -f "$H/in.mp4" "$H"/x4*.mp4 "$H"/part*.mov "$H/tmp.mov"
ffmpeg -nostdin -v error -y -f concat -safe 0 -i "$H/list" -c copy "$H/v.mov"
for v in matsu-ltx matsu-ltx-pd; do
  ffmpeg -nostdin -v error -y -i "$H/v.mov" -i "$v.mp4" -map 0:v -map 1:a -map_metadata 1 -c:v libx264 -crf 17 -preset slow -pix_fmt yuv420p $TAG -c:a copy -movflags +faststart "$v-1080p.mp4"
done
ls -l matsu-ltx-1080p.mp4 matsu-ltx-pd-1080p.mp4
