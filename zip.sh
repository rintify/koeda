#!/bin/zsh
# Git で共有するファイルだけを dist/Koeda-source.zip にまとめる。
# まだコミットしていない変更も入り、.gitignore で除いたものは入らない。
set -euo pipefail
cd "${0:A:h}"

zip_path="dist/Koeda-source.zip"
mkdir -p dist
rm -f "$zip_path"

# 削除してまだコミットしていないファイルは、一覧に残るので飛ばす。
git ls-files -z --cached --others --exclude-standard |
    while IFS= read -r -d '' file; do
        [[ -e "$file" ]] && print -r -- "$file"
    done |
    zip -q "$zip_path" -@

echo "$zip_path ($(du -h "$zip_path" | cut -f1 | tr -d ' '))"
