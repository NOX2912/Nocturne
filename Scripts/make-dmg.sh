#!/bin/bash
# Builds build/Nocturne-<version>.dmg with the app and an Applications shortcut.
# Usage: ./Scripts/make-dmg.sh [version]   (default: 1.0)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-1.0}"
./Scripts/build-app.sh
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" build/Nocturne.app/Contents/Info.plist
codesign --force --sign - build/Nocturne.app

STAGE=build/dmg
DMG="build/Nocturne-$VERSION.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/Nocturne.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Nocturne -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Done: $DMG"
