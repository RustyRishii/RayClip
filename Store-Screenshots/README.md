# Rayclip Store Screenshots

Generated store screenshots for Rayclip.

## Folders

- `apple/mac/2880x1800` — Mac App Store screenshots.
- `google/phone/1080x1920` — Google Play phone screenshots.
- `google/feature-graphic/1024x500` — Google Play feature graphic.
- `sources` — source SVG files used to render the PNGs.

## Regenerate

```bash
cd Store-Screenshots
node generate-store-screenshots.js
```

The generator uses ImageMagick's `magick` command and exports 24-bit PNGs without alpha for Play Console compatibility.
