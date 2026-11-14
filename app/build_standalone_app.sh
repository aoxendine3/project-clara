#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$DIR/.." && pwd)"
APP_NAME="Project Clara"
APP_BUNDLE="$DIR/dist/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "=================================================="
echo "    BUILDING PROJECT CLARA STANDALONE APP         "
echo "=================================================="

# 1. Clean previous bundle and build on APFS staging area
TMP_STAGE=$(mktemp -d /tmp/clara_build_XXXXXX)
STAGE_BUNDLE="$TMP_STAGE/$APP_NAME.app"
mkdir -p "$STAGE_BUNDLE/Contents/MacOS" "$STAGE_BUNDLE/Contents/Resources"

# 2. Compile Native Swift Cocoa/WebKit Executable
echo "[*] Compiling native Apple Silicon ARM64 executable..."
swiftc "$DIR/src/native_app.swift" \
    -O \
    -target arm64-apple-macos14.0 \
    -framework Cocoa \
    -framework WebKit \
    -o "$STAGE_BUNDLE/Contents/MacOS/$APP_NAME"

chmod +x "$STAGE_BUNDLE/Contents/MacOS/$APP_NAME"

# 3. Generate Info.plist
echo "[*] Generating Info.plist..."
cat << 'PLIST' > "$STAGE_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Project Clara</string>
    <key>CFBundleDisplayName</key>
    <string>Project Clara Studio</string>
    <key>CFBundleIdentifier</key>
    <string>com.projectclara.studio</string>
    <key>CFBundleVersion</key>
    <string>1.0.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>Project Clara</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <!-- The sovereign conductor gateway is local-only (127.0.0.1). This
             permits local networking only; no arbitrary cleartext egress. -->
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Project Clara Governance Bench. Apache-2.0.</string>
</dict>
</plist>
PLIST

# 4. Copy UI Assets into Resources
echo "[*] Bundling Studio UI assets into app bundle..."
cp "$DIR/src/index.html" "$STAGE_BUNDLE/Contents/Resources/index.html"

# 5. Ad-Hoc Sign App Bundle for macOS Gatekeeper
echo "[*] Applying ad-hoc codesign signature on APFS staging..."
codesign --force --deep --sign - "$STAGE_BUNDLE"

# 6. Package ClickAndPlay Distributable
echo "[*] Packaging ClickAndPlay standalone archive..."
cd "$TMP_STAGE"
rm -f "$DIR/dist/Project_Clara_macOS_ClickAndPlay.zip"
zip -r -q "$DIR/dist/Project_Clara_macOS_ClickAndPlay.zip" "$APP_NAME.app"

# 7. Mirror app bundle to dist
rm -rf "$APP_BUNDLE"
cp -R "$STAGE_BUNDLE" "$DIR/dist/"
rm -rf "$TMP_STAGE"

echo "=================================================="
echo "[✓] Standalone application built successfully:"
echo "    App: $APP_BUNDLE"
echo "    Zip: $DIR/dist/Project_Clara_macOS_ClickAndPlay.zip"
echo "=================================================="
