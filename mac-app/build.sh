#!/bin/bash

# Exit on error
set -e

echo "Building Rayclip native macOS app..."

APP_BUNDLE_ID="com.rayclip.mac"
MACOS_DEPLOYMENT_TARGET="${MACOS_DEPLOYMENT_TARGET:-12.0}"
RAYCLIP_ARCHS="${RAYCLIP_ARCHS:-arm64 x86_64}"
RAYCLIP_VERSION="${RAYCLIP_VERSION:-1.0}"
RAYCLIP_BUILD_NUMBER="${RAYCLIP_BUILD_NUMBER:-1}"
RAYCLIP_CODESIGN_IDENTITY="${RAYCLIP_CODESIGN_IDENTITY:-${DEVELOPER_ID_APPLICATION:-}}"
RAYCLIP_ENTITLEMENTS="${RAYCLIP_ENTITLEMENTS:-Entitlements/Rayclip.entitlements}"
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export MACOSX_DEPLOYMENT_TARGET="$MACOS_DEPLOYMENT_TARGET"

if [ -n "$RAYCLIP_CODESIGN_IDENTITY" ]; then
    CODESIGN_ARGS=(--force --sign "$RAYCLIP_CODESIGN_IDENTITY" --timestamp --options runtime)
    echo "Developer ID signing enabled: $RAYCLIP_CODESIGN_IDENTITY"
else
    CODESIGN_ARGS=(--force --sign -)
    echo "Developer ID signing not configured; using ad-hoc signing for local builds."
fi

SOURCES=(
    Sources/RayClipMacApp.swift \
    Sources/RayClipTheme.swift \
    Sources/AppDelegate.swift \
    Sources/UpdaterManager.swift \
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

SWIFT_FLAGS=()
SPARKLE_FRAMEWORK_PATH="${SPARKLE_FRAMEWORK_PATH:-Vendor/Sparkle/Sparkle.framework}"
RAYCLIP_SPARKLE_FEED_URL="${RAYCLIP_SPARKLE_FEED_URL:-https://rayclip.app/appcast.xml}"
RAYCLIP_SPARKLE_PUBLIC_ED_KEY="${RAYCLIP_SPARKLE_PUBLIC_ED_KEY:-D4cq+MbXmaSwR1MKhDf0yFrW6ccfb4cF6vAglu/acyQ=}"
SPARKLE_ENABLED=0
SPARKLE_PLIST_KEYS=""

if [ -d "$SPARKLE_FRAMEWORK_PATH" ]; then
    SPARKLE_ENABLED=1
    SPARKLE_FRAMEWORK_DIR="$(cd "$(dirname "$SPARKLE_FRAMEWORK_PATH")" && pwd)"
    SWIFT_FLAGS+=(-D RAYCLIP_ENABLE_SPARKLE)
    FRAMEWORKS+=(
        -F "$SPARKLE_FRAMEWORK_DIR"
        -framework Sparkle
        -Xlinker -rpath
        -Xlinker @executable_path/../Frameworks
    )
    SPARKLE_PLIST_KEYS="    <key>SUFeedURL</key>
    <string>$RAYCLIP_SPARKLE_FEED_URL</string>
    <key>SUPublicEDKey</key>
    <string>$RAYCLIP_SPARKLE_PUBLIC_ED_KEY</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>"
    echo "Sparkle.framework found at $SPARKLE_FRAMEWORK_PATH; auto-update support enabled."
    if [ -z "$RAYCLIP_SPARKLE_PUBLIC_ED_KEY" ]; then
        echo "Warning: RAYCLIP_SPARKLE_PUBLIC_ED_KEY is empty; Sparkle updates will require a public EdDSA key."
    fi
else
    echo "Sparkle.framework not found at $SPARKLE_FRAMEWORK_PATH; building without Sparkle auto-update support."
fi

# Compile the Swift files into a universal executable by default so tester
# builds work on both Apple Silicon and Intel Macs.
THIN_BINARIES=()
for ARCH in $RAYCLIP_ARCHS; do
    OUT="Rayclip-$ARCH"
    swiftc \
        -target "$ARCH-apple-macosx$MACOS_DEPLOYMENT_TARGET" \
        -sdk "$SDKROOT" \
        -o "$OUT" \
        "${SWIFT_FLAGS[@]}" \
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
FRAMEWORKS_DIR="$APP_DIR/Contents/Frameworks"

rm -rf "$APP_DIR" "RayClip.app"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Move the executable into the bundle
mv Rayclip "$MACOS_DIR/"

# Generate the app icon and DMG artwork used by the packaging script.
ASSET_SCRIPT="Scripts/GeneratePackagingAssets.swift"
ICONSET_DIR="Packaging/RayClip.iconset"
DMG_BACKGROUND="Packaging/dmg-background.tiff"
if [ -f "$ASSET_SCRIPT" ]; then
    swift "$ASSET_SCRIPT" \
        --iconset "$ICONSET_DIR" \
        --background "$DMG_BACKGROUND" \
        --icns "$RESOURCES_DIR/Rayclip.icns" >/dev/null
fi

# Bundle custom notification sound (used by notch receive feedback).
SOUND_FILE="../dragon-studio-notification-click-sound-455421.mp3"
if [ -f "$SOUND_FILE" ]; then
    cp "$SOUND_FILE" "$RESOURCES_DIR/"
fi

if [ "$SPARKLE_ENABLED" -eq 1 ]; then
    mkdir -p "$FRAMEWORKS_DIR"
    rm -rf "$FRAMEWORKS_DIR/Sparkle.framework"
    ditto "$SPARKLE_FRAMEWORK_PATH" "$FRAMEWORKS_DIR/Sparkle.framework"
    codesign "${CODESIGN_ARGS[@]}" --deep "$FRAMEWORKS_DIR/Sparkle.framework"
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
    <string>$RAYCLIP_VERSION</string>
    <key>CFBundleVersion</key>
    <string>$RAYCLIP_BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MACOS_DEPLOYMENT_TARGET</string>
$SPARKLE_PLIST_KEYS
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
APP_CODESIGN_ARGS=("${CODESIGN_ARGS[@]}" --identifier "$APP_BUNDLE_ID")
if [ -f "$RAYCLIP_ENTITLEMENTS" ]; then
    APP_CODESIGN_ARGS+=(--entitlements "$RAYCLIP_ENTITLEMENTS")
fi
codesign "${APP_CODESIGN_ARGS[@]}" "$APP_DIR"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

# Register the freshly built bundle with LaunchServices so Spotlight/Raycast
# can find it. This can fail in restricted build environments and is not
# required for packaging, signing, or notarization.
if /System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f "$APP_DIR"; then
    echo "Registered $APP_DIR with LaunchServices."
else
    echo "Warning: LaunchServices registration failed; the built app is still valid."
fi

echo "Done! The app has been built at mac-app/Rayclip.app"
echo "You can double click it in Finder to start it."
