#!/bin/sh
# テキスト（と任意の 1 枚目の画像）から、音声つき動画を作る。
#   ./gen.sh [-o 出力.mp4] [-n フレーム数] [-s シード] [-i 1枚目.png] [-z 幅x高さ] [-b VRAM上限] プロンプト.txt
# フレーム数は 24fps で 17 の倍数+5（56=2.3秒 73=3秒 141=5.9秒 209=8.7秒 362=15.1秒）
set -eu
out='' n=56 seed=42 first='' size=864x480 budget=10gb
while getopts o:n:s:i:z:b:h o; do case $o in
  o) out=$OPTARG ;; n) n=$OPTARG ;; s) seed=$OPTARG ;; i) first=$OPTARG ;; z) size=$OPTARG ;; b) budget=$OPTARG ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac; done
shift $((OPTIND - 1))
[ $# -eq 1 ] && [ -r "$1" ] || { sed -n '2,4p' "$0"; exit 2; }
[ $(( (n - 5) % 17 )) -eq 0 ] || { echo "フレーム数は 17 の倍数+5 にする: $n" >&2; exit 2; }
base=$(basename "$1" .txt); : "${out:=out/$base-$seed.mp4}"
mkdir -p "$(dirname "$out")"
TELA=$(command -v tela || echo "${TELA_BIN_DIR:-$HOME/.local/bin}/tela")
exec "$TELA" render \
  --checkpoint minimax-h3-fl2va-int4.safetensors \
  --quant dit=w4a8 --quant text=w4a8 --quant vae-video-dec=int8 --vram-budget "$budget" --preview off \
  --lora minimax_h3_fl2v_turbo_8step_v1.0_comfyui_bf16.safetensors:1.0:branch \
  --sampler euler --cfg 1.0 --shift 6/3 \
  --knots 1.0,0.976744,0.947368,0.909091,0.857143,0.782609,0.666667,0.461538,0.0 \
  --size "$size" --frames "$n" --audio generate --seed "$seed" ${first:+--first-frame "$first"} \
  --prompt "@$1" -o "$out"
