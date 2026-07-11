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
