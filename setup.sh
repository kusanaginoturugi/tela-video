#!/bin/sh
# tela 本体と重みを入れる。何度実行してもよく、途中で切れたダウンロードは続きから再開する。
#   ./setup.sh            本体と重みを入れる
#   ./setup.sh --verify   入っている重みの SHA-256 も全部計算し直す（数分かかる）
#   ./setup.sh --engine   本体だけ
#   ./setup.sh --upscaler フル HD 化に使う RelayVSR の重み（約 5.3GB）も入れる
set -eu
cd "$(dirname "$0")"
VERSION=0.5.25
PREFIX="${TELA_PREFIX:-$HOME/.local/opt/tela-$VERSION}"
BIN="${TELA_BIN_DIR:-$HOME/.local/bin}"
MODELS="${TELA_MODELS:-$HOME/.tela/models}"
MODE="${1:-}"
case "$MODE" in ''|--verify|--engine|--upscaler) ;; *) sed -n '2,6p' "$0"; exit 2 ;; esac

./check.sh || { echo '上の NG を直してからやり直す' >&2; exit 1; }

if [ -x "$PREFIX/bin/tela" ]; then
  echo "本体: 導入済み ($PREFIX)"
else
  maj=$(nvidia-smi | sed -nE 's/.*CUDA (UMD )?Version:[[:space:]]*([0-9]+)\..*/\2/p' | head -n 1)
  if [ "$maj" -ge 13 ]; then v=cu134 h=62d5e86b78e9e5e2c40c1a6c0acdfcefac2e2d70e2834cec06b63f621abf3a59
  else v=cu128 h=5a637c0274550dbd05b4815f882a1ee868700a0629ec0570342f71ca720c411b; fi
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  echo "本体: v$VERSION ($v) を取得"
  curl -fL --retry 3 -o "$tmp/tela.tar.gz" "https://github.com/sfumato-ai/tela/releases/download/v$VERSION/tela-linux-x86_64-$v.tar.gz"
  echo "$h  $tmp/tela.tar.gz" | sha256sum -c - >/dev/null || { echo '本体の SHA-256 が一致しない' >&2; exit 1; }
  # アーカイブは lib/ や LICENSE を直下に展開するので、専用のディレクトリに隔離する
  mkdir -p "$PREFIX"; tar -xzf "$tmp/tela.tar.gz" -C "$PREFIX"
fi
mkdir -p "$BIN"
if [ -e "$BIN/tela" ] && [ ! -L "$BIN/tela" ]; then echo "$BIN/tela は別のファイルなので触らない" >&2
else ln -sfn "$PREFIX/bin/tela" "$BIN/tela"; fi
[ "$MODE" = --engine ] && exit 0

lists=models.tsv; [ "$MODE" = --upscaler ] && lists="models.tsv models-upscaler.tsv"
# shellcheck disable=SC2086
cat $lists | grep -v '^#' | while IFS='	' read -r path size sha url; do
  f="$MODELS/$path"; mkdir -p "$(dirname "$f")"
  if [ "$(stat -c %s "$f" 2>/dev/null)" = "$size" ]; then
    if [ "$MODE" = --verify ]; then echo "$sha  $f" | sha256sum -c -; else echo "重み: 導入済み $path"; fi
    continue
  fi
  echo "重み: 取得 $path ($(awk "BEGIN{printf \"%.1f\", $size/1e9}")GB)"
  [ "$(stat -c %s "$f.part" 2>/dev/null)" = "$size" ] || curl -fL --retry 5 -C - -o "$f.part" "$url"
  echo "$sha  $f.part" | sha256sum -c - >/dev/null || { echo "SHA-256 が一致しない: $f.part を消してやり直す" >&2; exit 1; }
  mv "$f.part" "$f"
done
echo '完了。次は ./gen.sh prompts/cat.txt'
