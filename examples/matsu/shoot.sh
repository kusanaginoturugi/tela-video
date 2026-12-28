#!/bin/sh
# shots.tsv の順に全カットを生成する。できているカットは飛ばすので、途中で止めても続きからやれる。
#   ./shoot.sh            台本どおりのシードで撮る（全部で 20 分前後 / RTX 4070）
#   ./shoot.sh 100        シードを全部 +100 して「別キャスト版」を takes-100/ に撮る
set -eu
cd "$(dirname "$0")"
add=${1:-0}; dir=takes; [ "$add" = 0 ] || dir=takes-$add
mkdir -p "$dir" work
grep -v '^#' shots.tsv | while IFS='	' read -r name seed frames first desc; do
  out=$dir/$name.mp4
  [ -s "$out" ] && { echo "済み: $name"; continue; }
  set -- -n "$frames" -s $((seed + add)) -o "$out.tmp.mp4"
  if [ "$first" != - ]; then
    png=work/first-$name-$add.png; at=${first#*@}
    case $at in -*) ffmpeg -nostdin -v error -y -sseof "$at" -i "$dir/${first%@*}.mp4" -update 1 "$png" ;;
      *) ffmpeg -nostdin -v error -y -ss "$at" -i "$dir/${first%@*}.mp4" -frames:v 1 "$png" ;; esac
    set -- "$@" -i "$png"
  fi
  echo "撮影: $name  $desc"
  ../../gen.sh "$@" "prompts/$name.txt" >"work/$name-$add.log" 2>&1 </dev/null || { tail -n 5 "work/$name-$add.log" >&2; exit 1; }
  mv "$out.tmp.mp4" "$out"
done
