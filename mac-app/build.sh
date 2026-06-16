#!/bin/bash

# Exit on error
set -e

echo "Building Rayclip native macOS app..."

APP_BUNDLE_ID="com.rayclip.mac"
WIDGET_BUNDLE_ID="com.rayclip.mac.BatteryWidget"

# Compile the Swift files into an executable
swiftc -o Rayclip \
    Sources/RayClipMacApp.swift \
    Sources/RayClipTheme.swift \
    Sources/AppDelegate.swift \
    Sources/MenuBarPanelView.swift \
    Sources/SettingsView.swift \
    Sources/SyncManager.swift \
    Sources/RayClipConfig.swift \
    Sources/PairStore.swift \
    Sources/BatterySnapshotStore.swift \
    Sources/MacBatteryMonitor.swift \
    Sources/BatteryWidgetReloader.swift \
    Sources/RayClipCrypto.swift \
    Sources/RayClipAPI.swift \
    Sources/LocalFileTransferManager.swift \
    Sources/PrivacyView.swift \
    Sources/NotchShape.swift \
    Sources/NotchController.swift \
    Sources/NotchView.swift \
    Sources/DownloadsManager.swift \
    -framework IOKit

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
    <string>13.0</string>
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

echo "Building Rayclip battery widget extension..."
PLUGINS_DIR="$APP_DIR/Contents/PlugIns"
WIDGET_DIR="$PLUGINS_DIR/RayclipBatteryWidget.appex"
WIDGET_MACOS_DIR="$WIDGET_DIR/Contents/MacOS"
mkdir -p "$WIDGET_MACOS_DIR"

swiftc -parse-as-library -application-extension -o "$WIDGET_MACOS_DIR/RayclipBatteryWidget" \
    Sources/BatterySnapshotStore.swift \
    Widget/RayclipBatteryWidget.swift \
    -framework WidgetKit \
    -framework SwiftUI

cat > "$WIDGET_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Rayclip Battery</string>
    <key>CFBundleExecutable</key>
    <string>RayclipBatteryWidget</string>
    <key>CFBundleIdentifier</key>
    <string>$WIDGET_BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>RayclipBatteryWidget</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
EOF

codesign --force --sign - --identifier "$WIDGET_BUNDLE_ID" \
    --entitlements Entitlements/RayclipBatteryWidget.entitlements "$WIDGET_DIR"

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
