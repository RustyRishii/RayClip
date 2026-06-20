#!/bin/bash

# Exit on error
set -e

echo "Building Rayclip native macOS app..."

APP_BUNDLE_ID="com.rayclip.mac"
MACOS_DEPLOYMENT_TARGET="${MACOS_DEPLOYMENT_TARGET:-12.0}"
RAYCLIP_ARCHS="${RAYCLIP_ARCHS:-arm64 x86_64}"
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export MACOSX_DEPLOYMENT_TARGET="$MACOS_DEPLOYMENT_TARGET"

SOURCES=(
    Sources/RayClipMacApp.swift \
    Sources/RayClipTheme.swift \
    Sources/AppDelegate.swift \
    Sources/MenuBarPanelView.swift \
    Sources/SettingsView.swift \
    Sources/SyncManager.swift \
    Sources/RayClipConfig.swift \
    Sources/PairStore.swift \
    Sources/MacBatteryMonitor.swift \
    Sources/RayClipCrypto.swift \
    Sources/RayClipAPI.swift \
    Sources/LocalFileTransferManager.swift \
    Sources/PrivacyView.swift \
    Sources/NotchShape.swift \
    Sources/NotchController.swift \
    Sources/NotchView.swift \
    Sources/DownloadsManager.swift
)

FRAMEWORKS=(
    -framework IOKit
)

# Compile the Swift files into a universal executable by default so tester
# builds work on both Apple Silicon and Intel Macs.
THIN_BINARIES=()
for ARCH in $RAYCLIP_ARCHS; do
    OUT="Rayclip-$ARCH"
    swiftc \
        -target "$ARCH-apple-macosx$MACOS_DEPLOYMENT_TARGET" \
        -sdk "$SDKROOT" \
        -o "$OUT" \
        "${SOURCES[@]}" \
        "${FRAMEWORKS[@]}"
    THIN_BINARIES+=("$OUT")
done

if [ "${#THIN_BINARIES[@]}" -eq 1 ]; then
    mv "${THIN_BINARIES[0]}" Rayclip
else
    lipo -create -output Rayclip "${THIN_BINARIES[@]}"
    rm -f "${THIN_BINARIES[@]}"
fi

# Create the standard macOS App Bundle structure
APP_DIR="Rayclip.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"

rm -rf "$APP_DIR" "RayClip.app"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Move the executable into the bundle
mv Rayclip "$MACOS_DIR/"

# Generate the app icon and DMG artwork used by the packaging script.
ASSET_SCRIPT="Scripts/GeneratePackagingAssets.swift"
ICONSET_DIR="Packaging/Rayclip.iconset"
DMG_BACKGROUND="Packaging/dmg-background.tiff"
if [ -f "$ASSET_SCRIPT" ]; then
    swift "$ASSET_SCRIPT" --iconset "$ICONSET_DIR" --background "$DMG_BACKGROUND" >/dev/null
    if command -v iconutil >/dev/null 2>&1; then
        iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/Rayclip.icns"
    else
        echo "Warning: iconutil not found; Rayclip.app will use the default app icon."
    fi
fi

# Bundle custom notification sound (used by notch receive feedback).
SOUND_FILE="../dragon-studio-notification-click-sound-455421.mp3"
if [ -f "$SOUND_FILE" ]; then
    cp "$SOUND_FILE" "$RESOURCES_DIR/"
fi

# Create the Info.plist
# LSUIElement = true tells macOS this is a background/menu-bar app and shouldn't show in the Dock
cat > "$APP_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>Rayclip</string>
    <key>CFBundleIdentifier</key>
    <string>$APP_BUNDLE_ID</string>
    <key>CFBundleName</key>
    <string>Rayclip</string>
    <key>CFBundleIconFile</key>
    <string>Rayclip</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MACOS_DEPLOYMENT_TARGET</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Rayclip uses your local network to transfer files directly between your paired Mac and Android device.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_rayclip._tcp</string>
    </array>
</dict>
</plist>
EOF

# Code-sign the bundle with an identifier that matches the bundle id.
# Without this, swiftc's ad-hoc "linker-signed" signature uses the bare
# executable name as its identifier, which leaves LaunchServices/Spotlight
# unable to register the app cleanly (it won't show up in search).
codesign --force --sign - --identifier "$APP_BUNDLE_ID" \
    --entitlements Entitlements/Rayclip.entitlements "$APP_DIR"

# Register the freshly built bundle with LaunchServices so Spotlight/Raycast
# can find it.
/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f "$APP_DIR"

echo "Done! The app has been built at mac-app/Rayclip.app"
echo "You can double click it in Finder to start it."
