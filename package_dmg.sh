#!/bin/zsh
set -euo pipefail

PROJECT_DIR="/Users/bytedance/Antigravity/workspace/PinNote"
VERSION="${1:-1.0.0}"
BUILD_DIR="$PROJECT_DIR/build"
APP_BUNDLE="$BUILD_DIR/PinNote.app"
DMG_STAGING="$BUILD_DIR/dmg_staging"
DMG_NAME="PinNote-v${VERSION}-macOS-arm64.dmg"
DMG_OUT="$BUILD_DIR/$DMG_NAME"

if [[ ! -d "$APP_BUNDLE" ]]; then
    zsh "$PROJECT_DIR/build_app.sh"
fi

rm -rf "$DMG_STAGING" "$DMG_OUT"
mkdir -p "$DMG_STAGING"

cp -R "$APP_BUNDLE" "$DMG_STAGING/PinNote.app"
ln -s /Applications "$DMG_STAGING/Applications"

echo "==> Creating compressed DMG: $DMG_OUT"
hdiutil create \
    -volname "PinNote" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_OUT"

shasum -a 256 "$DMG_OUT"
ls -lh "$DMG_OUT"
