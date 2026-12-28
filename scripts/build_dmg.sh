#!/bin/bash
# Build a drag-to-Applications DMG from the already-built dist/Armoury Crate.app.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/Armoury Crate.app"
[ -d "$APP" ] || { echo "missing $APP — run ./scripts/build_app.sh first" >&2; exit 1; }
[ -x "$APP/Contents/Resources/armouryfan" ] || { echo "missing bundled armouryfan in $APP" >&2; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
DMG="$ROOT/dist/ArmouryCrate-macOS-${VERSION}-universal.dmg"
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/armourycrate-dmg.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Armoury Crate.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Armoury Crate ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
( cd "$ROOT/dist" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256" )
echo "DMG: $DMG"
