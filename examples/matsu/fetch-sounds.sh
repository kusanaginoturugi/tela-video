#!/bin/sh
# 録音素材（合計約 240MB）を sound/src に取得する。Internet Archive は遅いことがあり、続きから再開できる。
set -eu
cd "$(dirname "$0")/sound"; mkdir -p src
grep -v '^#' sources.tsv | while IFS='	' read -r name sha url lic; do
  if [ -s "src/$name" ] && echo "$sha  src/$name" | sha256sum -c - >/dev/null 2>&1; then echo "済み: $name"; continue; fi
  echo "取得: $name ($lic)"
  curl -fL --retry 5 -C - -o "src/$name.part" "$url" </dev/null
  echo "$sha  src/$name.part" | sha256sum -c - >/dev/null || { echo "SHA-256 が一致しない: sound/src/$name.part を消してやり直す" >&2; exit 1; }
  mv "src/$name.part" "src/$name"
done
