#!/usr/bin/env bash
# Universal (Apple Silicon + Intel) release build into build/PromptsPerHour.app, with the pph CLI bundled
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHS=(arm64 x86_64)
for arch in "${ARCHS[@]}"; do
  swift build -c release --triple "$arch-apple-macosx14.0"
done
BIN="build/universal"
mkdir -p "$BIN"
for product in PPHApp pph; do
  lipo -create -output "$BIN/$product" \
    $(for arch in "${ARCHS[@]}"; do echo ".build/$arch-apple-macosx/release/$product"; done)
done
APP="build/PromptsPerHour.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp "$BIN/PPHApp" "$APP/Contents/MacOS/PromptsPerHour"
cp "$BIN/pph" "$APP/Contents/Helpers/pph"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>PromptsPerHour</string>
    <key>CFBundleIdentifier</key><string>kr.co.dspia.pph</string>
    <key>CFBundleExecutable</key><string>PromptsPerHour</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>ko</string><string>ja</string><string>zh-Hans</string><string>zh-Hant</string><string>es</string><string>pt-BR</string><string>de</string><string>fr</string></array>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.3.0</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signing; a bundle-ID designated requirement instead of the per-build cdhash, so Homebrew sees the same signer across upgrades
codesign --force --sign - "$APP/Contents/Helpers/pph"
codesign --force --sign - -r='designated => identifier "kr.co.dspia.pph"' "$APP"
echo "$APP"
