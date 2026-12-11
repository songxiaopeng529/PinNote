#!/bin/zsh
set -euo pipefail

PROJECT_DIR="/Users/bytedance/Antigravity/workspace/PinNote"
BUILD_DIR="$PROJECT_DIR/build"
APP_BUNDLE="$BUILD_DIR/PinNote.app"
INSTALL_PATH="/Applications/PinNote.app"

rm -rf "$BUILD_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

echo "==> Generating AppIcon.icns..."
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
swift "$PROJECT_DIR/scripts/make_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> Compiling PinNote (Apple Silicon arm64 Release)..."
swiftc \
    -O \
    -target arm64-apple-macosx14.0 \
    -parse-as-library \
    "$PROJECT_DIR/Sources/Models.swift" \
    "$PROJECT_DIR/Sources/HotkeyManager.swift" \
    "$PROJECT_DIR/Sources/AutomationService.swift" \
    "$PROJECT_DIR/Sources/HUDToastWindow.swift" \
    "$PROJECT_DIR/Sources/SettingsDrawerView.swift" \
    "$PROJECT_DIR/Sources/TagEditorModalView.swift" \
    "$PROJECT_DIR/Sources/MainPanelView.swift" \
    "$PROJECT_DIR/Sources/AppMain.swift" \
    -framework AppKit \
    -framework SwiftUI \
    -framework Carbon \
    -framework ApplicationServices \
    -framework ServiceManagement \
    -o "$APP_BUNDLE/Contents/MacOS/PinNote"

cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "==> Code-signing PinNote.app..."
codesign --force --deep --sign - --identifier "com.pinnote.app" "$APP_BUNDLE"

echo "==> Installing to $INSTALL_PATH..."
killall PinNote 2>/dev/null || true
rm -rf "$INSTALL_PATH"
cp -R "$APP_BUNDLE" "$INSTALL_PATH"

echo "==> Build & Install succeeded: $INSTALL_PATH"
