#!/bin/bash
# Check a Remote Config layout for mistakes before publishing it.
#
#   ./check-ui.sh             check the JSON you just copied (clipboard)
#   ./check-ui.sh my.json     check a file
set -euo pipefail
cd_from="$PWD"
cd "$(dirname "$0")"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
JSON="$WORK/ui.json"

if [ -n "${1:-}" ]; then
    case "$1" in /*) cp "$1" "$JSON" ;; *) cp "$cd_from/$1" "$JSON" ;; esac
    echo "Checking $1..."
else
    pbpaste > "$JSON"
    echo "Checking the JSON on your clipboard..."
fi

# Firebase only accepts strict JSON; this also gives the line number of a missing comma.
if ! SYNTAX="$(python3 -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$JSON" 2>&1)"; then
    echo "✗ Not valid JSON: $(echo "$SYNTAX" | tail -1 | sed 's/^[A-Za-z.]*: //')"
    exit 1
fi

if ! RAYCLIP_CHECK_UI="$JSON" ./gradlew -q testDebugUnitTest --rerun \
    --tests '*UiConfigParserTest.checkFile' > "$WORK/log" 2>&1 || [ ! -f "$JSON.report" ]; then
    cat "$WORK/log"
    echo "✗ The checker couldn't run."
    exit 1
fi

if [ -s "$JSON.report" ]; then
    echo "✗ Found $(grep -c '' "$JSON.report") problem(s):"
    sed 's/^/  • /' "$JSON.report"
    echo
    exit 1
fi
echo "✓ No problems found. Safe to publish."
