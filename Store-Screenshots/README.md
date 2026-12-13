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

## v2 (Google Play) — `google-v2/`

Redesigned set in the website's brand language (Geist, monochrome, one
highlighted word per headline). 8 phone screenshots at 1080×1920 + a
1024×500 feature graphic, all 24-bit RGB PNG (no alpha).

Source: `Video/src/store/` (Remotion stills). Regenerate:

```bash
cd Video && ./scripts/render-store.sh
```

| # | Headline | Idea |
|---|---|---|
| 01 | Copy on Mac. Paste on Android. | Hero: automatic Mac → Android sync |
| 02 | One tap. Sent to Mac. | Floating button + text-selection menu |
| 03 | Screenshot it. See it on Mac. | Screenshots land in the notch |
| 04 | Drop files. Skip the cables. | Local Wi-Fi transfers, both directions |
| 05 | Scan once. Stay paired. | QR / 6-digit pairing, no account |
| 06 | Encrypted end to end. | What the relay actually sees |
| 07 | Every clip, one search away. | Clipboard history |
| 08 | One app. Two devices. | Feature wall + pricing |
