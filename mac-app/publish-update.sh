#!/bin/bash
# Build Rayclip for Mac, copy the DMG to the website, and regenerate Sparkle's appcast.
#
# Typical usage:
#   RAYCLIP_VERSION=1.0.1 RAYCLIP_BUILD_NUMBER=2 ./publish-update.sh
#
# Notarized Developer ID release:
#   RAYCLIP_CODESIGN_IDENTITY="Developer ID Application: Rishikesh Bidkar (48886KZ4CL)" \
#   RAYCLIP_NOTARY_PROFILE=rayclip-notary \
#   RAYCLIP_VERSION=1.0.1 \
#   RAYCLIP_BUILD_NUMBER=2 \
#   ./publish-update.sh
#
# Optional release notes:
#   RAYCLIP_RELEASE_NOTES="Fixed sync reliability." ./publish-update.sh

set -euo pipefail
cd "$(dirname "$0")"

SPARKLE_DIR="Vendor/Sparkle"
SPARKLE_ACCOUNT="${SPARKLE_ACCOUNT:-com.rayclip.mac}"
SPARKLE_FRAMEWORK_PATH="${SPARKLE_FRAMEWORK_PATH:-$SPARKLE_DIR/Sparkle.framework}"
WEBSITE_PUBLIC_DIR="${WEBSITE_PUBLIC_DIR:-../website/public}"
DOWNLOADS_DIR="$WEBSITE_PUBLIC_DIR/downloads"
APPCAST_PATH="$WEBSITE_PUBLIC_DIR/appcast.xml"
DOWNLOAD_URL_PREFIX="${RAYCLIP_DOWNLOAD_URL_PREFIX:-https://rayclip.app/downloads/}"
APP_LINK="${RAYCLIP_APP_LINK:-https://rayclip.app}"
RAYCLIP_CODESIGN_IDENTITY="${RAYCLIP_CODESIGN_IDENTITY:-${DEVELOPER_ID_APPLICATION:-}}"
RAYCLIP_NOTARY_PROFILE="${RAYCLIP_NOTARY_PROFILE:-rayclip-notary}"
RAYCLIP_SKIP_NOTARIZATION="${RAYCLIP_SKIP_NOTARIZATION:-0}"

if [ ! -d "$SPARKLE_FRAMEWORK_PATH" ]; then
    echo "Error: Sparkle.framework not found at $SPARKLE_FRAMEWORK_PATH"
    exit 1
fi

if [ ! -x "$SPARKLE_DIR/bin/generate_keys" ] || [ ! -x "$SPARKLE_DIR/bin/generate_appcast" ]; then
    echo "Error: Sparkle tools are missing from $SPARKLE_DIR/bin"
    exit 1
fi

PUBLIC_KEY="$("$SPARKLE_DIR/bin/generate_keys" --account "$SPARKLE_ACCOUNT" -p)"
export SPARKLE_FRAMEWORK_PATH
export RAYCLIP_SPARKLE_PUBLIC_ED_KEY="${RAYCLIP_SPARKLE_PUBLIC_ED_KEY:-$PUBLIC_KEY}"

echo "Building Rayclip DMG..."
./make-dmg.sh

if [ "$RAYCLIP_SKIP_NOTARIZATION" != "1" ]; then
    if [ -z "$RAYCLIP_CODESIGN_IDENTITY" ]; then
        echo "Error: RAYCLIP_CODESIGN_IDENTITY is required for notarized release publishing."
        echo "Example: RAYCLIP_CODESIGN_IDENTITY=\"Developer ID Application: Rishikesh Bidkar (48886KZ4CL)\" ./publish-update.sh"
        exit 1
    fi

    echo "Submitting DMG for notarization..."
    xcrun notarytool submit Rayclip.dmg \
        --keychain-profile "$RAYCLIP_NOTARY_PROFILE" \
        --wait

    echo "Stapling notarization ticket..."
    xcrun stapler staple Rayclip.dmg
    xcrun stapler validate Rayclip.dmg
else
    echo "Skipping notarization because RAYCLIP_SKIP_NOTARIZATION=1."
fi

mkdir -p "$DOWNLOADS_DIR"
ditto Rayclip.dmg "$DOWNLOADS_DIR/Rayclip.dmg"

if [ -n "${RAYCLIP_RELEASE_NOTES:-}" ]; then
    printf "%s\n" "$RAYCLIP_RELEASE_NOTES" > "$DOWNLOADS_DIR/Rayclip.md"
fi

echo "Generating Sparkle appcast..."
"$SPARKLE_DIR/bin/generate_appcast" \
    --account "$SPARKLE_ACCOUNT" \
    --download-url-prefix "$DOWNLOAD_URL_PREFIX" \
    --link "$APP_LINK" \
    -o "$APPCAST_PATH" \
    "$DOWNLOADS_DIR"

echo "Done."
echo "DMG: ../website/public/downloads/Rayclip.dmg"
echo "Appcast: ../website/public/appcast.xml"
echo "Deploy the website so users can receive this update."
