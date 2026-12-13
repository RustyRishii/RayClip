#!/bin/bash
# Renders the Google Play store assets from src/store/Slides.tsx.
#   Phone screenshots → ../Store-Screenshots/google-v2/phone/1080x1920/
#   Feature graphic   → ../Store-Screenshots/google-v2/feature-graphic/1024x500/
# PNGs are flattened to 24-bit RGB (no alpha) for Play Console.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="../Store-Screenshots/google-v2"
PHONE="$OUT/phone/1080x1920"
FEAT="$OUT/feature-graphic/1024x500"
mkdir -p "$PHONE" "$FEAT"
BUNDLE="$(mktemp -d)/bundle"
npx remotion bundle src/index.ts --out-dir="$BUNDLE" --log=error >/dev/null

render() { # id out
  local tmp; tmp="$(mktemp -d)/s.png"
  npx remotion still "$BUNDLE" "$1" "$tmp" --log=error
  magick "$tmp" -background white -alpha remove -alpha off -define png:color-type=2 "$2"
  echo "  $2"
}

i=1
for name in 01-copy-on-mac-paste-on-android 02-one-tap-sent-to-mac 03-screenshot-it-see-it-on-mac \
            04-drop-files-skip-the-cables 05-scan-once-stay-paired 06-encrypted-end-to-end \
            07-every-clip-one-search-away 08-one-app-two-devices; do
  render "Store0$i" "$PHONE/$name.png"
  i=$((i + 1))
done
render StoreFeature "$FEAT/rayclip-feature-graphic.png"
