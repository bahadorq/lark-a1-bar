#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="LarkA1Bar"
BUILD_APP="$PROJECT_DIR/build/${APP_NAME}.app"
INSTALL_APP="/Applications/${APP_NAME}.app"

rm -rf "$BUILD_APP"
mkdir -p "$BUILD_APP/Contents/MacOS" "$BUILD_APP/Contents/Resources"

swiftc -O -swift-version 5 \
  -framework AppKit \
  -framework IOKit \
  -framework CoreFoundation \
  "$PROJECT_DIR/src/LarkA1HID.swift" \
  "$PROJECT_DIR/src/main.swift" \
  -o "$BUILD_APP/Contents/MacOS/$APP_NAME"

cat << 'PLIST' > "$BUILD_APP/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>LarkA1Bar</string>
    <key>CFBundleIdentifier</key>
    <string>com.bahador.larka1bar</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>LarkA1Bar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$BUILD_APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$APP_NAME" 2>/dev/null || true
  rm -rf "$INSTALL_APP"
  cp -R "$BUILD_APP" "$INSTALL_APP"
  echo "Installed to $INSTALL_APP"
fi

echo "Built $BUILD_APP"
