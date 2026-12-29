#!/bin/sh
# LTX-2.5 で撮るための sd-cli（stable-diffusion.cpp）と重みを入れる。約 42GB のダウンロードと、別に約 15GB の空きが要る。
# 何度実行してもよく、切れたダウンロードは続きから再開する。
# 要るもの: git cmake CUDA(nvcc)。重みの置き場は MODELS で変えられる。
set -eu
cd "$(dirname "$0")"
COMMIT=400a53052b71177602590abfb33f8a39829d7d0a
M=${MODELS:-$HOME/.local/share/sd-models/ltx-2.5}
SRC=work/sdcpp
NVCC=$(command -v nvcc || echo /opt/cuda/bin/nvcc)
if [ -x "$SRC/build/bin/sd-cli" ]; then echo '本体: 導入済み'
else
  [ -x "$NVCC" ] || { echo 'nvcc がない（Arch: cuda）' >&2; exit 1; }
  # 2026-12-12 以前の版は LTX-2.5 がプロンプトを無視したり、209 コマで真っ白になったりした
  [ -d "$SRC/.git" ] || git clone --recursive https://github.com/leejet/stable-diffusion.cpp "$SRC"
  git -C "$SRC" checkout -q "$COMMIT"; git -C "$SRC" submodule update --init --recursive
  cmake -S "$SRC" -B "$SRC/build" -DCMAKE_BUILD_TYPE=Release -DSD_CUDA=ON -DCMAKE_CUDA_COMPILER="$NVCC" \
    -DCMAKE_CUDA_ARCHITECTURES=native -DSD_SERVER_BUILD_FRONTEND=OFF
  cmake --build "$SRC/build" --target sd-cli -j "${JOBS:-8}"
fi
mkdir -p "$M"
TE=$M/gemma4-12b-with-proj-ltx-2.5-Q8_0.gguf
grep -v '^#' models.tsv | while IFS='	' read -r name size sha url; do
  f=$M/$name
  case $name in gemma4*) [ -s "$TE" ] && { echo "重み: 変換済み $name"; continue; } ;; esac
  [ "$(stat -c %s "$f" 2>/dev/null)" = "$size" ] && { echo "重み: 導入済み $name"; continue; }
  echo "重み: 取得 $name"
  [ "$(stat -c %s "$f.part" 2>/dev/null)" = "$size" ] || curl -fL --retry 5 -C - -o "$f.part" "$url"
  echo "$sha  $f.part" | sha256sum -c - >/dev/null || { echo "SHA-256 が一致しない: $f.part を消してやり直す" >&2; exit 1; }
  mv "$f.part" "$f"
done
if [ ! -s "$TE" ]; then
  echo '文章用の部品を Q8 に変換'
  "$SRC/build/bin/sd-cli" -M convert -m "$M/gemma4-12b-with-proj-ltx-2.5-bf16.safetensors" --type q8_0 -o "$M/tmp-q8.gguf"
  mv "$M/tmp-q8.gguf" "$TE"
  echo "$M/gemma4-12b-with-proj-ltx-2.5-bf16.safetensors (26GB) はもう使わない。消してよい"
fi
echo '完了。次は ./shoot.sh'
