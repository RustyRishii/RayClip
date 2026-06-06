#!/bin/bash

# Exit on error
set -e

echo "Building RayClip native macOS app..."

# Compile the Swift files into an executable
swiftc -o RayClip \
    Sources/RayClipMacApp.swift \
    Sources/AppDelegate.swift \
    Sources/MenuBarPanelView.swift \
    Sources/SettingsView.swift \
    Sources/SyncManager.swift \
    Sources/RayClipConfig.swift \
    Sources/Keychain.swift \
    Sources/PairStore.swift \
    Sources/RayClipCrypto.swift \
    Sources/RayClipAPI.swift \
    Sources/LocalFileTransferManager.swift \
    Sources/PrivacyView.swift \
    Sources/NotchShape.swift \
    Sources/NotchController.swift \
    Sources/NotchView.swift \
    Sources/DownloadsManager.swift

# Create the standard macOS App Bundle structure
APP_DIR="RayClip.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

# Move the executable into the bundle
mv RayClip "$MACOS_DIR/"

# Create the Info.plist
# LSUIElement = true tells macOS this is a background/menu-bar app and shouldn't show in the Dock
cat > "$APP_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>RayClip</string>
    <key>CFBundleIdentifier</key>
    <string>com.rayclip.mac</string>
    <key>CFBundleName</key>
    <string>RayClip</string>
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
    <string>RayClip uses your local network to transfer files directly between your paired Mac and Android device.</string>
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
codesign --force --sign - --identifier com.rayclip.mac "$APP_DIR"

# Register the freshly built bundle with LaunchServices so Spotlight/Raycast
# can find it.
/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f "$APP_DIR"

echo "Done! The app has been built at mac-app/RayClip.app"
echo "You can double click it in Finder to start it."
