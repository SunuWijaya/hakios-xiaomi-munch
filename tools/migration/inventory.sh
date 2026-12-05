#!/usr/bin/env bash
# Inventaris delta munch vs alioth (slice S0).
# Pakai (dari root repo branch redmi-k40s):
#   bash tools/migration/inventory.sh ../hk-munch . docs/migration/data
set -euo pipefail
M=$(realpath "$1"); A=$(realpath "$2"); O=$3; BASE=63fc2b4
mkdir -p "$O"

git -C "$M" log --format='%h %an %ad %s' --date=short "$BASE"..HEAD > "$O/munch-commits.txt"
git -C "$M" diff --name-status "$BASE" HEAD > "$O/munch-files.txt"
git -C "$M" diff --numstat "$BASE" HEAD | sort -rn > "$O/munch-numstat.txt"

git -C "$A" ls-files devices > "$O/alioth-files.txt"
git -C "$M" diff --name-only "$BASE" HEAD | while read -r f; do
  b=$(basename "$f")
  hit=$(grep -F "/$b" "$O/alioth-files.txt" | head -3 | tr '\n' ';' || true)
  printf '%s | %s\n' "$f" "${hit:-NONE}"
done > "$O/munch-vs-alioth-names.txt"

git -C "$A" grep -n -E 'hakios_board_is_alioth|hakios_board_kona_name|hakios_board_panel_height|"alioth"' -- devices/redmi-k40 > "$O/alioth-gates.txt" || true
git -C "$M" grep -n -E 'hakios_soc_is|-sm8250-' -- . ':!docs' > "$O/munch-gates.txt" || true

echo "Selesai. Keluaran di $O:"
wc -l "$O"/*.txt
