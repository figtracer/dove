#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION="${VERSION:-0.1.2}"

swift build -c release --product Dove --arch arm64

APP="$ROOT/dist/Dove.app"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
ZIP="$ROOT/dist/Dove-macOS-arm64.zip"

rm -rf "$APP" "$ZIP"
mkdir -p "$MACOS" "$RESOURCES"

cp "$ROOT/.build/arm64-apple-macosx/release/Dove" "$MACOS/Dove"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Dove</string>
    <key>CFBundleIdentifier</key>
    <string>com.figtracer.dove</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Dove</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

printf 'APPL????' > "$CONTENTS/PkgInfo"

if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "$APP"
fi

(
    cd "$ROOT/dist"
    ditto -c -k --keepParent "Dove.app" "Dove-macOS-arm64.zip"
)

shasum -a 256 "$ZIP" > "$ROOT/dist/SHA256SUMS"
echo "$ZIP"
