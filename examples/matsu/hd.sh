#!/bin/sh
# build.sh が作ったカットを 1 本ずつ RelayVSR で 4 倍にし、1920x1080 に縮めてつなぐ。
#   ./hd.sh    matsu.mp4 と matsu-pd.mp4 から matsu-1080p.mp4 と matsu-pd-1080p.mp4（先に ../../setup.sh --upscaler と ./build.sh）
# カットごとに処理するのは、つなぎ目の前後のコマが混ざらないようにするため。中身が変わっていないカットは飛ばす。
set -eu
cd "$(dirname "$0")"
W=work/build; H=$W/hd; mkdir -p "$H"
TELA=$(command -v tela || echo "$HOME/.local/bin/tela")
count() { ffprobe -v error -count_packets -select_streams v -show_entries stream=nb_read_packets -of csv=p=0 "$1" | tr -d ','; }
: >"$H/list"
for c in "$W"/cut/[0-9]*.mov; do
  n=$(basename "$c" .mov); o=$H/$n.mov; echo "file '$n.mov'" >>"$H/list"
  sum=$(sha256sum <"$c")
  if [ ! -s "$o" ] || [ "$(cat "$H/$n.sum" 2>/dev/null)" != "$sum" ]; then
    echo "拡大: $n ($(count "$c") コマ)"
    ffmpeg -nostdin -v error -y -i "$c" -c copy "$H/in.mp4"
    rm -f "$H"/x4*.mp4   # tela は同名のファイルを上書きせず、別名で書き出す
    "$TELA" render -i "$H/in.mp4" --upscaler relayvsr-x4 --vram-budget 10gb -o "$H/x4.mp4" >"$H/$n.log" 2>&1 </dev/null || { tail -n 5 "$H/$n.log" >&2; exit 1; }
    # 864x480 はフル HD よりわずかに横長なので、高さを合わせて左右を 12 画素ずつ切る
    ffmpeg -nostdin -v error -y -i "$H/x4.mp4" -vf 'scale=1944:1080:flags=lanczos,crop=1920:1080' -an -r 24 -c:v libx264 -crf 14 -preset fast -pix_fmt yuv420p "$H/tmp.mov"
    [ "$(count "$H/tmp.mov")" = "$(count "$c")" ] || { echo "コマ数が変わった: $n" >&2; exit 1; }
    mv "$H/tmp.mov" "$o"; echo "$sum" >"$H/$n.sum"
  fi
done
rm -f "$H/in.mp4" "$H"/x4*.mp4 "$H/tmp.mov"
ffmpeg -nostdin -v error -y -f concat -safe 0 -i "$H/list" -c copy "$H/v.mov"
for v in matsu matsu-pd; do
  ffmpeg -nostdin -v error -y -i "$H/v.mov" -i "$v.mp4" -map 0:v -map 1:a -map_metadata -1 -c:v libx264 -crf 17 -preset slow -pix_fmt yuv420p -c:a copy -movflags +faststart "$v-1080p.mp4"
done
ls -l matsu-1080p.mp4 matsu-pd-1080p.mp4
