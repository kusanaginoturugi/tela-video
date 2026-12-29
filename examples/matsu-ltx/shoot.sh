#!/bin/bash
# LTX-2.5 で撮る。採用カットは shots.tsv。1 本ずつ直列で撮り、撮影済みは飛ばす。
#   ./shoot.sh              shots.tsv の全カットを takes/ に撮る
#   ./shoot.sh side:21 ...  カット:シードを指定して試し撮り
# SD=sd-cli の場所、MODELS=重みの場所 で上書きできる。
set -euo pipefail
cd "$(dirname "$0")"
SD=${SD:-./work/sdcpp/build/bin/sd-cli}
M=${MODELS:-$HOME/.local/share/sd-models/ltx-2.5}
[ $# -gt 0 ] || mapfile -t jobs < <(awk -F'\t' '!/^#/{print $1":"$2}' shots.tsv)
[ $# -eq 0 ] || jobs=("$@")
fail=0
for j in "${jobs[@]}"; do
  c=${j%:*} s=${j#*:}; out=takes/$c-$s
  [ -s "$out.avi" ] && continue
  read -r n first < <(awk -F'\t' -v c="$c" '$1==c{print $3, $4; exit}' shots.tsv)
  img=()
  if [ "$first" != - ]; then   # 1 枚目は別カット:シードの最後のコマ
    ffmpeg -nostdin -v error -y -sseof -0.2 -i "takes/${first/:/-}.avi" -update 1 "$out.first.png"
    img=(-i "$out.first.png")
  fi
  for ((i = 0; ; i++)); do
    free=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits | head -1)
    [ "$free" -ge 10000 ] && break
    [ $i -lt 60 ] || { echo "VRAM が空かない (${free}MiB)" >&2; exit 1; }
    sleep 10
  done
  t=$(date +%s)
  # te=disk: 文章用の部品 (15GB) をメインメモリに常駐させない。31GB の PC で必要だった
  "$SD" -M vid_gen --diffusion-model "$M/ltx-2.5-22b-distilled-Q4_K_M.gguf" \
    --llm "$M/gemma4-12b-with-proj-ltx-2.5-Q8_0.gguf" \
    --vae "$M/ltx-2.5-video-vae-conv-bf16.safetensors" --audio-vae "$M/ltx-2.5-audio-vae-bf16.safetensors" \
    --params-backend te=disk,diffusion=cpu,vae=cpu --max-ram 16 --max-vram 10 --attn-type "off,diffusion=flash" \
    --cfg-scale 1 --sampling-method euler --steps 8 \
    --sigmas 1.0,0.99375,0.9875,0.98125,0.975,0.909375,0.725,0.421875,0.0 \
    -W 960 -H 544 --fps 24 --video-frames "$n" -s "$s" --vae-tiling --temporal-tiling \
    "${img[@]}" -p "$(cat "prompts/$c.txt")" -o "$out.tmp.avi" >"$out.log" 2>&1 </dev/null ||
    { echo "NG $c:$s"; tail -n 3 "$out.log"; fail=1; continue; }
  # 終了コード 0 でも真っ白のことがあったので、明るさを確かめる
  y=$(ffmpeg -nostdin -v error -i "$out.tmp.avi" -vf "select='not(mod(n,16))',signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-" -an -f null - | sed -n 's/.*YAVG=//p' | sort -g)
  echo "$y" | awk 'NR==1{a=$1}{b=$1}END{exit !(NR && a>3 && b<250)}' || { echo "NG $c:$s 絵が出ていない"; fail=1; continue; }
  mv "$out.tmp.avi" "$out.avi"; echo "OK $c:$s ${n}f $(($(date +%s) - t))秒"
done
exit $fail
