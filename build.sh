#!/bin/bash
# Build and package "Dynamic Island.app" as a Universal binary (arm64 + x86_64).
#   ./build.sh            build into dist/Dynamic Island.app
#   ./build.sh install    build and install to /Applications
#   ./build.sh archive    build, then write a zip, a dmg and checksums into dist/release/
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="Dynamic Island"
DIST="dist"
APP="$DIST/$APP_NAME.app"
ARCHS=(arm64 x86_64)

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"

arch_args=()
for a in "${ARCHS[@]}"; do arch_args+=(--arch "$a"); done

echo "Building release for ${ARCHS[*]}..."
swift build -c release --disable-sandbox "${arch_args[@]}"
BIN=".build/out/Products/Release/DynamicIsland"

# Fail early if a slice is missing instead of shipping a single-architecture app by mistake.
BUILT="$(lipo -archs "$BIN")"
for a in "${ARCHS[@]}"; do
  if [[ " $BUILT " != *" $a "* ]]; then
    echo "ERROR: architecture $a missing in $BIN (found: $BUILT)"
    exit 1
  fi
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DynamicIsland"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

if [ ! -f Resources/AppIcon.icns ] || [ Resources/make_icon.swift -nt Resources/AppIcon.icns ]; then
  echo "Generating app icon..."
  swift Resources/make_icon.swift Resources/AppIcon.icns
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature: no Developer ID is needed to build. See README for the Gatekeeper note.
codesign --force --sign - "$APP"
echo "Built: $(pwd)/$APP (architectures: $BUILT)"

if [ "${1:-}" = "archive" ]; then
  OUT="$DIST/release"
  rm -rf "$OUT"
  mkdir -p "$OUT"
  # DMG with the app and an Applications shortcut, like a regular Mac download.
  STAGE="$(mktemp -d)"
  cp -R "$APP" "$STAGE/$APP_NAME.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO \
    "$OUT/DynamicIsland-$VERSION-universal-macos.dmg" >/dev/null
  rm -rf "$STAGE"
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/DynamicIsland-$VERSION-universal-macos.zip"
  (cd "$OUT" && shasum -a 256 *.zip *.dmg > SHA256SUMS.txt)
  echo "Archives written to $(pwd)/$OUT"
fi

if [ "${1:-}" = "install" ]; then
  pkill -x DynamicIsland 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" "/Applications/$APP_NAME.app"
  echo "Installed to /Applications/$APP_NAME.app"
fi
