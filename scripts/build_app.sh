#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP_NAME="in4"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

echo "▸ Building $APP_NAME ($CONFIG)..."
cd "$ROOT_DIR"
mkdir -p /tmp/in4-clang-cache
CLANG_MODULE_CACHE_PATH=/tmp/in4-clang-cache SWIFT_MODULECACHE_PATH=/tmp/in4-clang-cache \
    swift build --disable-sandbox -c "$CONFIG" -Xswiftc -module-cache-path -Xswiftc /tmp/in4-clang-cache

BIN_PATH="$ROOT_DIR/.build/$CONFIG/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    BIN_PATH="$(CLANG_MODULE_CACHE_PATH=/tmp/in4-clang-cache SWIFT_MODULECACHE_PATH=/tmp/in4-clang-cache swift build --disable-sandbox -c "$CONFIG" --show-bin-path)/$APP_NAME"
fi
if [[ ! -f "$BIN_PATH" ]]; then
    echo "✗ Built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "▸ Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [[ ! -f "$ROOT_DIR/Resources/AppIcon.icns" && -f "$ROOT_DIR/scripts/make_icon.swift" ]]; then
    echo "▸ Generating AppIcon.icns..."
    CLANG_MODULE_CACHE_PATH=/tmp/in4-clang-cache SWIFT_MODULECACHE_PATH=/tmp/in4-clang-cache \
        swift -module-cache-path /tmp/in4-clang-cache "$ROOT_DIR/scripts/make_icon.swift" "$ROOT_DIR/Resources"
fi

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

echo "▸ Signing $APP_BUNDLE (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✓ Done: $APP_BUNDLE"
