#!/bin/zsh
# dist/Koeda.app を作る。CLI は Koeda.app/Contents/Helpers/koeda に入る。
set -euo pipefail
cd "${0:A:h}/.."

configuration="${1:-release}"
swift build -c "$configuration" --product KoedaApp
swift build -c "$configuration" --product KoedaCLI
products="$(swift build -c "$configuration" --show-bin-path)"

app="dist/Koeda.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp Support/Info.plist "$app/Contents/Info.plist"
cp Support/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp "$products/KoedaApp" "$app/Contents/MacOS/Koeda"
cp "$products/KoedaCLI" "$app/Contents/Helpers/koeda"
strip -x "$app/Contents/MacOS/Koeda" "$app/Contents/Helpers/koeda"

# 配布用の証明書がなくても自分の mac で動くよう、アドホック署名をする。
codesign --force --sign - "$app/Contents/Helpers/koeda"
codesign --force --sign - "$app"
echo "$app ($(du -sh "$app" | cut -f1 | tr -d ' '))"
