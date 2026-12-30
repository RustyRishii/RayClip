#!/bin/bash
# Build, install and open Rayclip Debug, then stream its logs (like `flutter run`).
#
#   ./run.sh              use the connected phone
#   ./run.sh -d <device>  pick one by ID, model or ip:port (part of the name is enough)
#   ./run.sh devices      list connected devices
set -euo pipefail
cd "$(dirname "$0")"

PACKAGE="com.rayclip.app.debug"
ACTIVITY="com.rayclip.app.MainActivity"
APK="app/build/outputs/apk/debug/app-debug.apk"

ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
[ -x "$ADB" ] || ADB="$(command -v adb)" || { echo "adb not found."; exit 1; }

# AndroMeld runs its own adb on the default port, which can't connect over Wi-Fi.
if [ -z "${ANDROID_ADB_SERVER_PORT:-}" ] && pgrep -f "AndroMeld.app/Contents/MacOS/adb" >/dev/null; then
    export ANDROID_ADB_SERVER_PORT=5038
fi

usage() { sed -n '2,6s/^# \{0,1\}//p' "$0"; }

WANTED=""
case "${1:-}" in
    "") ;;
    devices) "$ADB" start-server 2>/dev/null; sleep 3; "$ADB" devices -l; exit 0 ;;
    -d) WANTED="${2:-}"; [ -n "$WANTED" ] || { usage; exit 1; } ;;
    *) usage; exit 1 ;;
esac

find_device() {
    "$ADB" devices -l | awk -v wanted="$WANTED" \
        'NR > 1 && $2 == "device" && (wanted == "" || index(tolower($0), tolower(wanted))) { print $1; exit }'
}

"$ADB" start-server 2>/dev/null
case "$WANTED" in *:*) "$ADB" connect "$WANTED" >/dev/null || true ;; esac

echo "Looking for a device..."
DEVICE=""
for _ in 1 2 3 4 5 6 7 8; do
    DEVICE="$(find_device)"
    [ -n "$DEVICE" ] && break
    # Paired phones announce their current port, so it never has to be typed in.
    "$ADB" mdns services 2>/dev/null | awk '/_adb-tls-connect/ { print $NF }' | while read -r address; do
        "$ADB" connect "$address" >/dev/null 2>&1 </dev/null || true
    done
    sleep 1
done
if [ -z "$DEVICE" ]; then
    echo "No device found${WANTED:+ matching \"$WANTED\"}."
    echo "Check that Wireless debugging is on and the phone is on the same Wi-Fi."
    exit 1
fi

phone() { "$ADB" -s "$DEVICE" "$@"; }

echo "Building..."
./gradlew -q assembleDebug
echo "Installing on $(phone shell getprop ro.product.model | tr -d '\r')..."
phone install -r "$APK"

SINCE="$(phone shell "date '+%m-%d %H:%M:%S.000'" | tr -d '\r')"
phone shell am force-stop "$PACKAGE"
phone shell am start -n "$PACKAGE/$ACTIVITY" >/dev/null
# Filter by app rather than process, so logs continue if the app restarts.
APP_UID="$(phone shell pm list packages -U "$PACKAGE" | tr -d '\r' | sed -n "s/^package:$PACKAGE uid:\([0-9]*\).*/\1/p")"

echo "Running. Press Ctrl+C to stop the logs (the app stays open)."
exec "$ADB" -s "$DEVICE" logcat -v color -v time -T "$SINCE" --uid="$APP_UID"
