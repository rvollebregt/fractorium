#!/bin/bash
set -euo pipefail

APPLE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$APPLE_DIR/build"
APP="$BUILD_DIR/Build/Products/Release/Fractorium.app"
DMG="$BUILD_DIR/Fractorium-macOS.dmg"
STAGING="$BUILD_DIR/dmg-staging"

cd "$APPLE_DIR"
xcodegen generate
xcodebuild -project Fractorium.xcodeproj -scheme Fractorium -configuration Release -derivedDataPath "$BUILD_DIR" build
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "Fractorium" -srcfolder "$STAGING" -format UDZO -quiet "$DMG"
rm -rf "$STAGING"
echo "Created $DMG"
