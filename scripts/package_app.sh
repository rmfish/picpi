#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="${APP_NAME:-PicPi}"
APP_DISPLAY_NAME="${APP_DISPLAY_NAME:-Picπ}"
BUNDLE_ID="${BUNDLE_ID:-com.rmfish.picpi}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
MIN_MACOS="${MIN_MACOS:-13.0}"
SIGN_IDENTITY="-"
SHOULD_SIGN=true
SHOULD_OPEN=false

usage() {
  cat <<USAGE
Usage: scripts/package_app.sh [options]

Options:
  --sign-identity <identity>  Codesign identity. Default is ad-hoc (-)
  --no-sign                   Skip codesign
  --open                      Open app bundle in Finder after packaging
  -h, --help                  Show help

Environment overrides:
  APP_NAME, APP_DISPLAY_NAME, BUNDLE_ID, VERSION, BUILD_NUMBER, MIN_MACOS
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sign-identity)
      SIGN_IDENTITY="${2:-}"
      if [[ -z "$SIGN_IDENTITY" ]]; then
        echo "Missing value for --sign-identity" >&2
        exit 1
      fi
      shift 2
      ;;
    --no-sign)
      SHOULD_SIGN=false
      shift
      ;;
    --open)
      SHOULD_OPEN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

cd "$ROOT_DIR"

echo "[1/5] Building release binary..."
swift build -c release >/dev/null

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"

if [[ ! -x "$BIN_PATH" ]]; then
  BIN_PATH="$(find "$ROOT_DIR/.build" -maxdepth 6 -type f -name "$APP_NAME" -path "*/release/*" | head -n 1 || true)"
fi

if [[ ! -x "$BIN_PATH" ]]; then
  echo "Release binary not found: $BIN_PATH" >&2
  exit 1
fi

DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
ICON_SOURCE="$ROOT_DIR/Resources/AppIcon.icns"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$CONTENTS_DIR/Resources"

if [[ ! -f "$ICON_SOURCE" ]]; then
  echo "[2/5] Generating app icon..."
  "$ROOT_DIR/scripts/generate_icon.sh"
fi

echo "[3/5] Creating .app bundle..."
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$ICON_SOURCE" "$CONTENTS_DIR/Resources/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_DISPLAY_NAME</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleName</key>
  <string>$APP_DISPLAY_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_MACOS</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

if [[ "$SHOULD_SIGN" == true ]]; then
  echo "[4/5] Signing app ($SIGN_IDENTITY)..."
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
else
  echo "[4/5] Skipping signing"
fi

echo "[5/5] Done: $APP_DIR"

if [[ "$SHOULD_OPEN" == true ]]; then
  open "$APP_DIR"
fi
