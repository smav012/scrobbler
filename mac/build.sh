#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
OUT="${1:-/Applications}/Scrobbler.app"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Scrobbler.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$WORK/icon.iconset"
cp ../scrobble.mjs ../icons/*.svg "$APP/Contents/Resources/"
chmod 644 "$APP/Contents/Resources/"*
if [ -n "${FRIENDS:-}" ]; then
  install -m 755 "$FRIENDS" "$APP/Contents/Resources/node"
elif [ -f ../../art/img/seena-photo.webp ]; then
  cp ../../art/img/seena-photo.webp "$APP/Contents/Resources/"
fi
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx15.0" main.swift window.swift settings.swift -o "$APP/Contents/MacOS/Scrobbler"
"$APP/Contents/MacOS/Scrobbler" --icons "$WORK/icon.iconset"
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/icon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>design.seena.scrobbler</string>
<key>CFBundleName</key><string>Scrobbler</string>
<key>CFBundleExecutable</key><string>Scrobbler</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>VERSION</string>
<key>BuildDate</key><string>BUILT</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Scrobbler reads what you play in the Music app so it can add it to Last.fm.</string>
</dict></plist>
PLIST
sed -i '' -e "s/>VERSION</>$(cat version.txt)</" -e "s/>BUILT</>$(LC_ALL=en_US.UTF-8 date '+%B %-d, %Y')</" "$APP/Contents/Info.plist"
[ -z "${FRIENDS:-}" ] || codesign --force -s - "$APP/Contents/Resources/node"
codesign --force -s - "$APP"
rm -rf "$OUT"
ditto "$APP" "$OUT"
echo "built $OUT"
