#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
NODE="${1:?Give the path to the official node program from nodejs.org}"
if otool -L "$NODE" | grep -q "/opt/homebrew\|/usr/local\|@rpath\|@loader_path"; then echo "That copy of node only works on this Mac. Use the official one from nodejs.org."; exit 1; fi
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/Scrobbler" ../dist
FRIENDS="$(cd "$(dirname "$NODE")" && pwd)/$(basename "$NODE")" ./build.sh "$WORK/Scrobbler"
RES="$WORK/Scrobbler/Scrobbler.app/Contents/Resources"
if [ -e "$RES/seena-photo.webp" ] || ls "$RES" | grep -qi "typestar\|\.env\|\.json"; then echo "Private files found, stopping."; exit 1; fi
if grep -rEq "@[a-z]+pc|[a-f0-9]{32}" "$RES/scrobble.mjs" --exclude=node && grep -Eo "[a-f0-9]{32}" "$RES/scrobble.mjs" | grep -qv 2a96cbd8b46e442fc41c2b86b821562f; then echo "A key was found, stopping."; exit 1; fi
LICENSE="$(dirname "$NODE")/../LICENSE"
[ -f "$LICENSE" ] || { echo "Node's LICENSE file is missing. Keep the folder from nodejs.org together."; exit 1; }
cp "$LICENSE" "$WORK/Scrobbler/Node license.txt"
cp "Read me first.txt" "$WORK/Scrobbler/"
ln -s /Applications "$WORK/Scrobbler/Applications"
rm -f ../dist/Scrobbler.dmg
for try in 1 2 3; do
  hdiutil create -quiet -ov -volname Scrobbler -srcfolder "$WORK/Scrobbler" -format UDZO ../dist/Scrobbler.dmg && break
  [ "$try" -lt 3 ] || { echo "Could not make the .dmg. Try again."; exit 1; }
  sleep 3
done
ls -lh ../dist/Scrobbler.dmg | awk '{print "packaged", $5, $9}'
