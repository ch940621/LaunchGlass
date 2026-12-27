#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="LaunchGlass"
BUNDLE_ID="com.launchglass.app"
VERSION="1.0.0"
BUILD_NUMBER="1"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
INSTALL=false
LAUNCH=false

for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=true ;;
    --open|--launch) LAUNCH=true ;;
  esac
done

echo "==> Building $APP_NAME (Release, SwiftPM)..."
cd "$ROOT_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
EXEC_PATH="$BIN_DIR/$APP_NAME"
RES_BUNDLE="$BIN_DIR/${APP_NAME}_QLaunchpad.bundle"

if [[ ! -f "$EXEC_PATH" ]]; then
  echo "Error: executable not found at $EXEC_PATH" >&2
  exit 1
fi

echo "==> Generating Liquid Glass app icon (.icns)..."
mkdir -p "$BUILD_DIR/icon.iconset"
ICON_PNG="$BUILD_DIR/LaunchGlass-1024.png"
swift "$ROOT_DIR/scripts/make-icon.swift" "$ICON_PNG"

for sz in 16 32 128 256 512; do
  sips -z "$sz" "$sz" "$ICON_PNG" --out "$BUILD_DIR/icon.iconset/icon_${sz}x${sz}.png" >/dev/null
  sz2=$((sz * 2))
  sips -z "$sz2" "$sz2" "$ICON_PNG" --out "$BUILD_DIR/icon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$BUILD_DIR/icon.iconset" -o "$BUILD_DIR/$APP_NAME.icns"

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$EXEC_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

if [[ -d "$RES_BUNDLE" ]]; then
  cp -R "$RES_BUNDLE" "$APP_BUNDLE/Contents/Resources/"
  # Also place the freshly generated PNG as QLaunchpadAppIcon.png for About view
  cp "$ICON_PNG" "$APP_BUNDLE/Contents/Resources/$(basename "$RES_BUNDLE")/QLaunchpadAppIcon.png" || true
fi

cp "$BUILD_DIR/$APP_NAME.icns" "$APP_BUNDLE/Contents/Resources/$APP_NAME.icns"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh-Hans</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Done: $APP_BUNDLE"

if [[ "$INSTALL" == true ]]; then
  echo "==> Installing to /Applications/$APP_NAME.app..."
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"
fi

if [[ "$LAUNCH" == true ]]; then
  if [[ "$INSTALL" == true ]]; then
    open "/Applications/$APP_NAME.app"
  else
    open "$APP_BUNDLE"
  fi
fi
