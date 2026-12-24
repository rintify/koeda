#!/bin/zsh
# アプリをビルドして、できた場所を Finder で開く。
set -euo pipefail
cd "${0:A:h}"

./scripts/build-app.sh "$@"
open -R dist/Koeda.app
