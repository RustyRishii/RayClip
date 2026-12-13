# Rayclip launch film — Remotion

An original 30-second, 1920×1080 Remotion launch film. Every visual is generated in React/CSS/SVG; it does not use existing Rayclip artwork or screenshots.

## Commands

```bash
npm install
npm run studio
npm run render
```

The finished video is written to `out/rayclip-launch.mp4`.

The render command first installs/verifies Remotion's compatible Chrome Headless
Shell. Rendering uses one browser tab to avoid intermittent localhost failures
seen with desktop Chrome and higher concurrency.

## Motion system

- Anticipation before drag, copy, capture, and battery-report actions
- Spring overshoot for devices, pills, cards, and status feedback
- Curved transfer arcs instead of linear point-to-point motion
- Follow-through through rotation, scale, and delayed secondary elements
- Clear visual hierarchy and pauses between feature beats
- Overlapping scene fades maintain continuity without abrupt cuts

---

# Rayclip motion film — `RayclipMotion`

A 30-second, 1920×1080 @ 30fps motion-graphics film in the website's brand
language (light, monochrome, Geist). Source: `src/motion/`.

```bash
npm run studio                 # pick "RayclipMotion"
npm run render:motion          # → out/rayclip-motion.mp4
npm run render:motion:preview  # half-res quick check
```

## Storyboard

| Time | Beat | Message |
|---|---|---|
| 0.0s | Problem | "Stop sending things to yourself." Workaround chips get struck out and fall away. |
| 4.6s | Brand | App icon pops, paperclip draws on, wordmark slides out. |
| 8.0s | Sync | ⌘C on the Mac → clip arcs to the phone automatically. One tap on the bubble → clip arcs back into the notch. |
| 15.6s | What moves | Text · Screenshots · Files fly into the notch one by one. |
| 20.6s | Secure | 6-digit code → lock → packet turns into ciphertext while it crosses the relay. |
| 26.0s | Finale | Lockup, "Mac and Android, finally connected.", CTAs. |

## Brand

Tokens are mirrored from `website/src/app/globals.css` and the Mac app's
`RayClipTheme.swift` (see `C` in `src/motion/lib.tsx`): white `#FFFFFF`
canvas, ink `#171717`, muted `#4D4D4D` / `#7D7D7D`, 8% dividers, Mac app
background `#F6F6F7`, and pure black for the notch and app icon. There are no
accent colors. Type is Geist and Geist Mono (bundled in `public/fonts`), the
same typefaces the website uses.

## The 12 principles, where they show up

| Principle | Where |
|---|---|
| Squash & stretch | Cards, chips, digits and the lock squash on landing (volume-preserving); flying cards stretch along their velocity. |
| Anticipation | Cards dip before launching; chips lift before falling; code boxes spread before collapsing into the lock. |
| Staging | One idea per beat; devices enter from their own sides; captions sit above the action. |
| Straight ahead / pose to pose | Keyed poses with springs for the in-betweens; the selection highlight and paperclip draw on straight ahead. |
| Follow-through & overlapping action | The phone bobs after a clip lands; words and pills stagger rather than moving as one block. |
| Slow in / slow out | Everything is eased; nothing moves linearly (`E` in `lib.tsx`). |
| Arcs | Every transfer follows a curved path (`arc()`); nothing travels in a straight line. |
| Secondary action | Ripple rings, motion-blur ghost trails, toasts, and the notch pulsing on each arrival. |
| Timing | Short hits for taps (4–6 frames) and longer holds on each headline, so it reads. |
| Exaggeration | The icon's spring overshoots; the notch overshoots as it expands. |
| Solid drawing | Simple, consistent device silhouettes with a single shadow/light direction. |
| Appeal | Restrained monochrome with one clear focal point per frame. |

---

# MainVid — motion reel (`MainVid`)

A 42-second, 1920×1080 @ **60fps** showreel, choreographed to a synthesized
120 BPM score (1 beat = 30 frames; every cue is authored in beats).
Source: `src/mainvid/`.

```bash
npm run render:mainvid   # regenerates the score, then → out/mainvid.mp4
npm run score            # just the score → public/mainvid-score.wav
```

**Concept: one line connects everything.** A dot becomes a line, the line
draws the paperclip, and the camera dives into the stroke. The line comes
back as underlines and a type wall that collapses into a single bar, then
converges again as rays into the logo. The reel ends on the dot it started with.

| Beats | Section | Techniques |
|---|---|---|
| 0–8 | 01 LINE | Squash/stretch dot on the beat, comet path draw-on, 3D icon swing + sheen, zoom-through match cut |
| 8–24 | 02 TYPE | Variable-font weight animation, per-letter springs, skewed slab wipe, gravity drop, period→iris, marquee wall with beat-synced inverse bands, collapse to line |
| 24–44 | 03 CAMERA | Real CSS-3D laptop (hinged lid, deck, keyboard) + phone; keyframed virtual camera; per-letter 3D flight via matching projection; whip pan into a pixel-matched close-up; spring-driven notch morphs |
| 44–56 | 04 GRID | Match cut into a 12-tile living wall on a tilted plane, diagonal cascade flip, anticipation + quint push-in to QR |
| 56–68 | 05 CIPHER | QR → 300 particles → dot-matrix pairing code, venetian blinds, cipher rain, in-place encryption, lock snap with camera shake, odometer stats |
| 68–84 | 06 RESOLVE | Converging rays, logo draw-on, iris to white, variable-weight wordmark wave, underline returns, collapse back to the dot |

Motion blur (`@remotion/motion-blur`) is enabled only for fast moves, so
holds stay crisp. Camera shake uses `@remotion/noise`.
