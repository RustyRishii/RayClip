#!/bin/bash
# Build Rayclip.app and package it into a polished drag-to-Applications DMG.
#
# Usage:
#   cd mac-app
#   ./make-dmg.sh
#
# Set RAYCLIP_CODESIGN_IDENTITY to sign release DMGs with Developer ID.
# Notarization is handled by publish-update.sh.

set -euo pipefail
cd "$(dirname "$0")"

APP="Rayclip.app"
APP_NAME="Rayclip"
DMG="Rayclip.dmg"
TMP_DMG="Rayclip-tmp.dmg"
LEGACY_DMG="RayClip.dmg"
VOL="Rayclip"
BACKGROUND="Packaging/dmg-background.tiff"
RAYCLIP_CODESIGN_IDENTITY="${RAYCLIP_CODESIGN_IDENTITY:-${DEVELOPER_ID_APPLICATION:-}}"
DEVICE=""
VOLUME_PATH=""

detach_existing_rayclip_volumes() {
    local volume
    while IFS= read -r volume; do
        [ -d "$volume" ] || continue
        case "$(basename "$volume")" in
            "$VOL"|"$VOL "[0-9]*|"RayClip"|"RayClip "[0-9]*)
                echo "Detaching existing $volume..."
                hdiutil detach "$volume" -quiet >/dev/null 2>&1 || \
                    hdiutil detach "$volume" -force -quiet >/dev/null 2>&1 || true
                ;;
        esac
    done < <(find /Volumes -maxdepth 1 -type d \( -name "$VOL*" -o -name "RayClip*" \) 2>/dev/null | sort -r)
}

cleanup() {
    if [ -n "${DEVICE:-}" ]; then
        hdiutil detach "$DEVICE" -quiet >/dev/null 2>&1 || \
            hdiutil detach "$DEVICE" -force -quiet >/dev/null 2>&1 || true
    fi
    rm -f "$TMP_DMG"
}
trap cleanup EXIT

if [ -x ./build.sh ]; then
    echo "Building app bundle..."
    ./build.sh >/dev/null
fi

[ -d "$APP" ] || { echo "Error: $APP not found."; exit 1; }
[ -f "$BACKGROUND" ] || { echo "Error: $BACKGROUND not found."; exit 1; }

detach_existing_rayclip_volumes
rm -f "$DMG" "$TMP_DMG" "$LEGACY_DMG"

APP_SIZE_KB=$(du -sk "$APP" | awk '{print $1}')
DMG_SIZE_MB=$((APP_SIZE_KB / 1024 + 96))
if [ "$DMG_SIZE_MB" -lt 128 ]; then
    DMG_SIZE_MB=128
fi

echo "Creating writable DMG..."
hdiutil create \
    -volname "$VOL" \
    -fs HFS+ \
    -size "${DMG_SIZE_MB}m" \
    -ov \
    "$TMP_DMG" >/dev/null

MOUNT_OUTPUT=$(hdiutil attach "$TMP_DMG" -readwrite -noverify -noautoopen)
DEVICE=$(printf "%s\n" "$MOUNT_OUTPUT" | awk '/Apple_HFS/ {print $1; exit}')
VOLUME_PATH=$(printf "%s\n" "$MOUNT_OUTPUT" | awk '/\/Volumes\// {for (i = 3; i <= NF; i++) {printf "%s%s", $i, (i < NF ? OFS : ORS)}; exit}')

if [ -z "$DEVICE" ] || [ -z "$VOLUME_PATH" ]; then
    echo "Error: could not mount temporary DMG."
    exit 1
fi

echo "Copying installer contents..."
mkdir -p "$VOLUME_PATH/.background"
cp -R "$APP" "$VOLUME_PATH/"
ln -s /Applications "$VOLUME_PATH/Applications"
cp "$BACKGROUND" "$VOLUME_PATH/.background/background.tiff"

echo "Applying Finder layout..."
if osascript >/dev/null <<EOF
tell application "Finder"
    tell disk "$VOL"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        try
            set pathbar visible of container window to false
        end try
        try
            set selection to {}
        end try
        set the bounds of container window to {120, 120, 1020, 680}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 128
        set text size of viewOptions to 14
        set background picture of viewOptions to (POSIX file "$VOLUME_PATH/.background/background.tiff" as alias)
        set position of item "$APP" of container window to {260, 315}
        set position of item "Applications" of container window to {640, 315}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
EOF
then
    echo "Finder layout applied."
else
    echo "Warning: Finder layout could not be applied. The DMG contents are still valid."
fi

echo "Waiting for Finder layout metadata..."
for _ in {1..40}; do
    if [ -f "$VOLUME_PATH/.DS_Store" ]; then
        break
    fi
    sleep 0.25
done

if [ ! -f "$VOLUME_PATH/.DS_Store" ]; then
    echo "Error: Finder did not write .DS_Store layout metadata."
    echo "Close any open Rayclip DMG windows and run ./make-dmg.sh again."
    exit 1
fi

sync
hdiutil detach "$DEVICE" -quiet
DEVICE=""

echo "Compressing DMG..."
hdiutil convert "$TMP_DMG" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -ov \
    -o "$DMG" >/dev/null

rm -f "$TMP_DMG"

if [ -n "$RAYCLIP_CODESIGN_IDENTITY" ]; then
    echo "Signing DMG..."
    codesign --force --sign "$RAYCLIP_CODESIGN_IDENTITY" --timestamp "$DMG"
    codesign --verify --verbose=2 "$DMG"
fi

echo "Done -> mac-app/$DMG ($(du -h "$DMG" | awk '{print $1}'))"
echo "Testers should drag $APP_NAME into Applications."
