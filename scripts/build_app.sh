#!/bin/bash
# Build ArmouryCrate.app from the SwiftPM executable.
#
#   ./scripts/build_app.sh             # build for this Mac's architecture
#   UNIVERSAL=1 ./scripts/build_app.sh # build a universal (arm64 + x86_64) app
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

RESOURCES="$ROOT/Resources"
BUILD_TMP="$ROOT/build"
ICON="$RESOURCES/AppIcon.icns"

mkdir -p "$RESOURCES" "$BUILD_TMP/icon"

if [ ! -f "$ICON" ]; then
    echo "==> Generating application icon"
    swift scripts/make_icon.swift "$BUILD_TMP/icon/appicon_1024.png"
    ICONSET="$BUILD_TMP/icon/AppIcon.iconset"
    rm -rf "$ICONSET"
    mkdir -p "$ICONSET"
    SRC="$BUILD_TMP/icon/appicon_1024.png"
    sips -z 16 16     "$SRC" --out "$ICONSET/icon_16x16.png"      >/dev/null
    sips -z 32 32     "$SRC" --out "$ICONSET/icon_16x16@2x.png"   >/dev/null
    sips -z 32 32     "$SRC" --out "$ICONSET/icon_32x32.png"      >/dev/null
    sips -z 64 64     "$SRC" --out "$ICONSET/icon_32x32@2x.png"   >/dev/null
    sips -z 128 128   "$SRC" --out "$ICONSET/icon_128x128.png"    >/dev/null
    sips -z 256 256   "$SRC" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
    sips -z 256 256   "$SRC" --out "$ICONSET/icon_256x256.png"    >/dev/null
    sips -z 512 512   "$SRC" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
    sips -z 512 512   "$SRC" --out "$ICONSET/icon_512x512.png"    >/dev/null
    cp "$SRC" "$ICONSET/icon_512x512@2x.png"
    iconutil -c icns "$ICONSET" -o "$ICON"
fi

echo "==> Building release executable"
if [ "${UNIVERSAL:-0}" = "1" ]; then
    swift build -c release --arch arm64 --arch x86_64
    BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/ArmouryCrate"
else
    swift build -c release
    BIN="$(swift build -c release --show-bin-path)/ArmouryCrate"
fi

if [ ! -f "$BIN" ]; then
    echo "Executable not found at $BIN" >&2
    exit 1
fi

APP="$ROOT/dist/Armoury Crate.app"
echo "==> Assembling $(basename "$APP")"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ArmouryCrate"
chmod +x "$APP/Contents/MacOS/ArmouryCrate"
cp "$RESOURCES/Info.plist" "$APP/Contents/Info.plist"
cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"
if [ -f "$RESOURCES/ROGLaptopOfficial.png" ]; then
    cp "$RESOURCES/ROGLaptopOfficial.png" "$APP/Contents/Resources/ROGLaptopOfficial.png"
fi
for icon in "$RESOURCES"/ROGIcon*.png; do
    [ -f "$icon" ] && cp "$icon" "$APP/Contents/Resources/"
done
for bin in "$RESOURCES"/ROGAnime_*.bin; do
    [ -f "$bin" ] && cp "$bin" "$APP/Contents/Resources/"
done
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Bundling ACPI fan helper"
"$ROOT/scripts/build_fan_helper.sh" >/dev/null
cp "$ROOT/build/armouryfan" "$APP/Contents/Resources/armouryfan"
chmod 755 "$APP/Contents/Resources/armouryfan"
[ -x "$APP/Contents/Resources/armouryfan" ] || { echo "missing bundled fan helper" >&2; exit 1; }

codesign --force --deep --sign - --requirements '=designated => identifier "com.armourycrate.mac"' "$APP" >/dev/null 2>&1 || true
xattr -cr "$APP" 2>/dev/null || true

echo "==> Done: $APP"
lipo -info "$APP/Contents/MacOS/ArmouryCrate" 2>/dev/null || true

VERSION_STR=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo 0.0.0)
ARCHS=$(lipo -archs "$APP/Contents/MacOS/ArmouryCrate" 2>/dev/null || true)
case "$ARCHS" in
    *arm64*x86_64*|*x86_64*arm64*) SUFFIX=universal ;;
    *) SUFFIX=$(uname -m) ;;
esac
ZIP="$ROOT/dist/ArmouryCrate-macOS-${VERSION_STR}-${SUFFIX}.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
echo "==> Release: $ZIP"
