#!/bin/bash
# Builds "New Document.app" (with its Finder Sync extension) using only the
# Command Line Tools: swiftc + codesign. No Xcode project needed.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_ID="${APP_ID:-local.FinderNewDocument}"
EXT_ID="$APP_ID.Extension"
VERSION="${VERSION:-$(cat VERSION)}"   # bumped by scripts/make-release
BUILD_NUM="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
MIN_OS="13.0"
ARCHS="${ARCHS:-arm64 x86_64}"
SIGN_ID="${SIGN_ID:--}"   # "-" = ad-hoc; set to a Developer ID to sign properly

APP="build/New Document.app"
EXT="$APP/Contents/PlugIns/NewDocumentExtension.appex"
OBJ="build/obj"

rm -rf "$APP" "$OBJ"
mkdir -p "$APP/Contents/MacOS" "$EXT/Contents/MacOS" "$EXT/Contents/Resources" "$OBJ"

plist() { sed -e "s/__APP_ID__/$APP_ID/; s/__EXT_ID__/$EXT_ID/; s/__VERSION__/$VERSION/; s/__BUILD__/$BUILD_NUM/; s/__MIN_OS__/$MIN_OS/" "$1" > "$2"; }

# compile <module> <output> <extra flags...> -- <sources...>
compile() {
    local module="$1" out="$2"; shift 2
    local flags=() slices=()
    while [[ "$1" != "--" ]]; do flags+=("$1"); shift; done; shift
    for arch in $ARCHS; do
        swiftc -O -swift-version 5 -target "$arch-apple-macos$MIN_OS" -module-name "$module" \
            "${flags[@]}" "$@" -o "$OBJ/$module-$arch"
        slices+=("$OBJ/$module-$arch")
    done
    lipo -create "${slices[@]}" -output "$out"
}

echo "• Compiling extension"
compile NewDocumentExtension "$EXT/Contents/MacOS/NewDocumentExtension" \
    -parse-as-library -application-extension -framework FinderSync \
    -Xlinker -e -Xlinker _NSExtensionMain -- \
    FinderExtension/FinderSync.swift Shared/*.swift
plist FinderExtension/Info.plist "$EXT/Contents/Info.plist"
cp -R Templates "$EXT/Contents/Resources/Templates"

echo "• Compiling host app"
compile NewDocument "$APP/Contents/MacOS/NewDocument" -framework FinderSync -- \
    HostApp/main.swift Shared/*.swift
plist HostApp/Info.plist "$APP/Contents/Info.plist"

echo "• Signing ($SIGN_ID)"
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
    --entitlements FinderExtension/FinderExtension.entitlements "$EXT"
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
    --entitlements HostApp/HostApp.entitlements "$APP"
codesign --verify --strict --deep "$APP"

echo "✓ Built $APP"
