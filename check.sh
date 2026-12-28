#!/bin/sh
# この PC で動きそうかを調べる。何も変更しない。NG が 1 つでもあれば終了コード 1。
set -u
MODELS="${TELA_MODELS:-$HOME/.tela/models}"
ng=0
ok()   { printf 'OK    %s\n' "$1"; }
warn() { printf 'WARN  %s\n' "$1"; }
bad()  { printf 'NG    %s\n' "$1"; ng=1; }

[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] && ok "OS: Linux x86_64" ||
  bad "OS: $(uname -s) $(uname -m)（この手順は Linux x86_64 用。Windows は本家の install.ps1）"

for c in curl tar sha256sum ffmpeg ffprobe awk; do
  command -v "$c" >/dev/null 2>&1 && ok "コマンド: $c" || bad "コマンド: $c がない"
done

if gpu=$(nvidia-smi --query-gpu=name,memory.total,memory.free,driver_version --format=csv,noheader,nounits 2>/dev/null | head -n 1) && [ -n "$gpu" ]; then
  name=$(echo "$gpu" | awk -F', ' '{print $1}'); total=$(echo "$gpu" | awk -F', ' '{print $2}')
  free=$(echo "$gpu" | awk -F', ' '{print $3}'); drv=$(echo "$gpu" | awk -F', ' '{print $4}')
  ok "GPU: $name / VRAM ${total}MiB（空き ${free}MiB）/ ドライバ $drv"
  case "$name" in *RTX\ [345]0*) ;; *) warn "ビルド済みバイナリの対象は RTX 30/40/50 系。それ以外は本家の手順でソースからビルド" ;; esac
  [ "$free" -ge 10500 ] || warn "空き VRAM が 10.5GiB 未満。gen.sh に -b 8gb や -b 6gb を付ける"
  cuda=$(nvidia-smi | sed -nE 's/.*CUDA (UMD )?Version:[[:space:]]*([0-9]+)\.([0-9]+).*/\2 \3/p' | head -n 1)
  maj=${cuda%% *}; min=${cuda##* }
  if [ "${maj:-0}" -ge 13 ]; then ok "CUDA $maj.$min（cu134 版を使う）"
  elif [ "${maj:-0}" -eq 12 ] && [ "$min" -ge 8 ]; then ok "CUDA $maj.$min（cu128 版を使う）"
  else bad "ドライバの CUDA が 12.8 未満。NVIDIA ドライバを更新する"; fi
else
  bad "GPU: nvidia-smi が応答しない（NVIDIA GPU とドライバが必要）"
fi

ram=$(awk '/^MemTotal/{print int($2/1048576)}' /proc/meminfo); avail=$(awk '/^MemAvailable/{print int($2/1048576)}' /proc/meminfo)
if [ "$ram" -ge 30 ]; then ok "RAM: ${ram}GiB（空き ${avail}GiB）"
else warn "RAM: ${ram}GiB。31GiB の PC でしか確かめていない。少ないと NVMe から読むため遅くなる"; fi

d=$MODELS; while [ ! -d "$d" ]; do d=$(dirname "$d"); done
disk=$(df -Pk "$d" | awk 'NR==2{print int($4/1048576)}')
need=$(cd "$(dirname "$0")" && grep -v '^#' models.tsv | while IFS='	' read -r p s _ _; do [ "$(stat -c %s "$MODELS/$p" 2>/dev/null)" = "$s" ] || echo "$s"; done | awk '{s+=$1}END{print int(s/1073741824)+3}')
[ "$disk" -ge "$need" ] && ok "ディスク: 空き ${disk}GiB（あと約 ${need}GiB 使う）" || bad "ディスク: 空き ${disk}GiB では足りない（約 ${need}GiB 必要）"
exit $ng
