#!/bin/bash
# Build RayClip.app and package it into a distributable .dmg
# (a drag-to-Applications disk image).
#
# Usage:  cd mac-app && ./make-dmg.sh
#
# NOTE: the app is ad-hoc signed, not notarized. Until you join the Apple
# Developer Program and notarize, recipients must approve it once via
# System Settings → Privacy & Security → "Open Anyway", or run:
#   xattr -dr com.apple.quarantine /Applications/RayClip.app

set -e
cd "$(dirname "$0")"

APP="RayClip.app"
DMG="RayClip.dmg"
VOL="RayClip"
STAGING="dmg-staging"

# 1. Build a fresh app bundle.
if [ -x ./build.sh ]; then
    echo "Building app bundle…"
    ./build.sh >/dev/null
fi
[ -d "$APP" ] || { echo "Error: $APP not found (build failed?)"; exit 1; }

# 2. Stage the app + an /Applications shortcut so users can drag to install.
rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

# 3. Create a compressed read-only disk image.
hdiutil create \
    -volname "$VOL" \
    -srcfolder "$STAGING" \
    -fs HFS+ \
    -format UDZO \
    -ov \
    "$DMG" >/dev/null

rm -rf "$STAGING"

echo "Done → mac-app/$DMG ($(du -h "$DMG" | cut -f1))"
echo "Share this .dmg. Recipients drag RayClip into Applications."
