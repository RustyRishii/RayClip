#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/launch-video/work"
OUT="$ROOT/launch-video/output"
FPS=30
W=1920
H=1080

mkdir -p "$WORK" "$OUT"

cat > "$WORK/intro.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080">
  <defs>
    <radialGradient id="bg" cx="50%" cy="42%" r="75%">
      <stop offset="0" stop-color="#242424"/><stop offset="1" stop-color="#050505"/>
    </radialGradient>
    <filter id="glow"><feGaussianBlur stdDeviation="34"/></filter>
  </defs>
  <rect width="1920" height="1080" fill="url(#bg)"/>
  <circle cx="960" cy="420" r="190" fill="#ffffff" opacity=".07" filter="url(#glow)"/>
  <rect x="840" y="258" width="240" height="240" rx="58" fill="#0a0a0a" stroke="#333" stroke-width="3"/>
  <rect x="941" y="296" width="82" height="154" rx="41" fill="#fff"/>
  <rect x="960" y="315" width="44" height="116" rx="22" fill="#050505"/>
  <rect x="900" y="330" width="87" height="139" rx="43" fill="#fff"/>
  <rect x="919" y="349" width="49" height="101" rx="24" fill="#050505"/>
  <rect x="941" y="296" width="44" height="34" rx="10" fill="#050505"/>
  <rect x="944" y="444" width="41" height="29" rx="10" fill="#050505"/>
  <text x="960" y="630" text-anchor="middle" fill="#fff" font-family="Inter,Helvetica,Arial,sans-serif" font-size="106" font-weight="850">Rayclip</text>
  <text x="960" y="716" text-anchor="middle" fill="#a8a8a8" font-family="Inter,Helvetica,Arial,sans-serif" font-size="42" font-weight="600">Your flow. On every screen.</text>
</svg>
SVG

cat > "$WORK/outro.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080">
  <rect width="1920" height="1080" fill="#050505"/>
  <circle cx="960" cy="438" r="205" fill="none" stroke="#242424" stroke-width="2"/>
  <circle cx="960" cy="438" r="145" fill="none" stroke="#171717" stroke-width="2"/>
  <text x="960" y="418" text-anchor="middle" fill="#fff" font-family="Inter,Helvetica,Arial,sans-serif" font-size="94" font-weight="850">Move without thinking.</text>
  <text x="960" y="510" text-anchor="middle" fill="#aaa" font-family="Inter,Helvetica,Arial,sans-serif" font-size="40" font-weight="600">Clipboard · Files · Screenshots · Battery</text>
  <rect x="699" y="626" width="522" height="92" rx="46" fill="#fff"/>
  <text x="960" y="687" text-anchor="middle" fill="#050505" font-family="Inter,Helvetica,Arial,sans-serif" font-size="36" font-weight="800">Rayclip for Android + macOS</text>
</svg>
SVG

magick "$WORK/intro.svg" "$WORK/intro.png"
magick "$WORK/outro.svg" "$WORK/outro.png"

make_clip() {
  local src="$1" out="$2" dur="$3" zoom="$4"
  ffmpeg -y -hide_banner -loglevel error -loop 1 -i "$src" -t "$dur" \
    -vf "scale=2100:-1,crop=${W}:${H},zoompan=z='${zoom}':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:s=${W}x${H}:fps=${FPS},format=yuv420p" \
    -r "$FPS" -an "$out"
}

make_clip "$WORK/intro.png" "$WORK/00.mp4" 3.2 "min(zoom+0.0007,1.04)"
make_clip "$ROOT/Store-Screenshots/apple/mac/2880x1800/01-paste-across-phone-and-mac.png" "$WORK/01.mp4" 3.5 "min(zoom+0.0005,1.06)"
make_clip "$ROOT/Store-Screenshots/apple/mac/2880x1800/02-drop-files-on-the-notch.png" "$WORK/02.mp4" 3.5 "min(zoom+0.0008,1.08)"
make_clip "$ROOT/Store-Screenshots/apple/mac/2880x1800/03-screenshots-show-up-instantly.png" "$WORK/03.mp4" 3.5 "min(zoom+0.0005,1.06)"
make_clip "$ROOT/Store-Screenshots/apple/mac/2880x1800/04-pair-once-with-qr.png" "$WORK/04.mp4" 3.5 "min(zoom+0.0007,1.07)"
make_clip "$ROOT/Store-Screenshots/apple/mac/2880x1800/05-know-when-your-phone-is-full.png" "$WORK/05.mp4" 3.5 "min(zoom+0.0008,1.08)"
make_clip "$WORK/outro.png" "$WORK/06.mp4" 3.4 "min(zoom+0.0005,1.04)"

ffmpeg -y -hide_banner -loglevel error \
  -i "$WORK/00.mp4" -i "$WORK/01.mp4" -i "$WORK/02.mp4" -i "$WORK/03.mp4" \
  -i "$WORK/04.mp4" -i "$WORK/05.mp4" -i "$WORK/06.mp4" \
  -filter_complex \
  "[0:v][1:v]xfade=transition=fade:duration=0.45:offset=2.75[v1];
   [v1][2:v]xfade=transition=fade:duration=0.45:offset=5.80[v2];
   [v2][3:v]xfade=transition=fade:duration=0.45:offset=8.85[v3];
   [v3][4:v]xfade=transition=fade:duration=0.45:offset=11.90[v4];
   [v4][5:v]xfade=transition=fade:duration=0.45:offset=14.95[v5];
   [v5][6:v]xfade=transition=fade:duration=0.45:offset=18.00,format=yuv420p[v]" \
  -map "[v]" -an -c:v libx264 -preset medium -crf 18 -movflags +faststart "$WORK/video-only.mp4"

# A restrained, original ambient pulse built from synthesized tones.
ffmpeg -y -hide_banner -loglevel error \
  -f lavfi -i "sine=frequency=110:sample_rate=48000:duration=21.4" \
  -f lavfi -i "sine=frequency=164.81:sample_rate=48000:duration=21.4" \
  -f lavfi -i "sine=frequency=220:sample_rate=48000:duration=21.4" \
  -filter_complex \
  "[0:a]volume=.035,tremolo=f=2:d=.35[a0];
   [1:a]volume=.018,tremolo=f=.5:d=.25[a1];
   [2:a]volume=.012,tremolo=f=1:d=.2[a2];
   [a0][a1][a2]amix=inputs=3,afade=t=in:st=0:d=1.2,afade=t=out:st=19.3:d=2.1[a]" \
  -map "[a]" -c:a aac -b:a 192k "$WORK/music.m4a"

ffmpeg -y -hide_banner -loglevel error -i "$WORK/video-only.mp4" -i "$WORK/music.m4a" \
  -c:v copy -c:a aac -b:a 192k -shortest -movflags +faststart \
  "$OUT/rayclip-launch-video-1080p.mp4"

echo "$OUT/rayclip-launch-video-1080p.mp4"
