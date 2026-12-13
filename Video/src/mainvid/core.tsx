import React from 'react';
import {AbsoluteFill, interpolate, random, useCurrentFrame} from 'remotion';
import {noise2D} from '@remotion/noise';
import {C, E, FONT, MONO} from '../motion/lib';

export {C, E, FONT, MONO};

/* ------------------------------------------------------------------ *
 * Beat grid. The whole reel is choreographed to a 120 BPM score at
 * 60fps, so one beat = 30 frames. Every cue is authored in beats.
 * ------------------------------------------------------------------ */
export const FPS = 60;
export const BPM = 120;
export const BEAT = (FPS * 60) / BPM; // 30 frames
export const TOTAL_BEATS = 84;
export const DURATION = TOTAL_BEATS * BEAT; // 2520 frames = 42s
export const bf = (beats: number) => Math.round(beats * BEAT);

const cl = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;

/** Local time in beats (fractional). */
export const useBeat = () => useCurrentFrame() / BEAT;

/** Tween in beats. */
export const tb = (b: number, a: number, z: number, from = 0, to = 1, easing = E.out) =>
  interpolate(b, [a, z], [from, to], {...cl, easing});

export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
export const clamp01 = (v: number) => Math.max(0, Math.min(1, v));

/** Extra easing curves used across the reel. */
export const EX = {
  whip: (t: number) => (t < 0.5 ? 16 * t ** 5 : 1 - (-2 * t + 2) ** 5 / 2), // quint in-out
  expoIn: (t: number) => (t === 0 ? 0 : 2 ** (10 * t - 10)),
  expoOut: (t: number) => (t === 1 ? 1 : 1 - 2 ** (-10 * t)),
  backOut: (t: number) => {
    const c1 = 1.9; const c3 = c1 + 1;
    return 1 + c3 * (t - 1) ** 3 + c1 * (t - 1) ** 2;
  },
};

/** Spring in beats-local frames (60fps). */
export const physics = (frame: number, delayFrames: number, damping = 12, stiffness = 170, mass = 0.9) => {
  // Critically-underdamped spring solved analytically so it works with
  // fractional (motion-blur sub-) frames too.
  const t = (frame - delayFrames) / FPS;
  if (t <= 0) return 0;
  const w0 = Math.sqrt(stiffness / mass);
  const zeta = damping / (2 * Math.sqrt(stiffness * mass));
  if (zeta < 1) {
    const wd = w0 * Math.sqrt(1 - zeta * zeta);
    return 1 - Math.exp(-zeta * w0 * t) * (Math.cos(wd * t) + ((zeta * w0) / wd) * Math.sin(wd * t));
  }
  return 1 - Math.exp(-w0 * t) * (1 + w0 * t);
};

/** Damped oscillation after an impact at beat `at`. */
export const hit = (b: number, at: number, amount = 0.2, decayBeats = 0.18, freqBeats = 0.075) => {
  if (b < at) return 0;
  const t = b - at;
  return amount * Math.exp(-t / decayBeats) * Math.cos(t / freqBeats);
};

/** Camera shake (noise-driven, decaying) after a list of hit beats. */
export const shake = (b: number, hits: number[], px = 14) => {
  let x = 0; let y = 0; let r = 0;
  for (const h of hits) {
    if (b < h || b > h + 1.2) continue;
    const k = Math.exp(-(b - h) / 0.22);
    x += noise2D('sx' + h, b * 9, 0) * px * k;
    y += noise2D('sy' + h, 0, b * 9) * px * k;
    r += noise2D('sr' + h, b * 7, b * 3) * 0.6 * k;
  }
  return `translate(${x}px, ${y}px) rotate(${r}deg)`;
};

/* ------------------------------------------------------------------ *
 * Ciphertext scrambling
 * ------------------------------------------------------------------ */
const GLYPHS = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz0123456789+/=';
export const glyph = (seed: string | number, tick: number) =>
  GLYPHS[Math.floor(random(`${seed}:${tick}`) * GLYPHS.length)];

/** Reveal `target` over `from` progressively (left→right with jitter). */
export const scrambleTo = (target: string, p: number, seed: string, frame: number, spread = 0.35) =>
  target.split('').map((ch, i) => {
    if (ch === ' ') return ' ';
    const at = (i / Math.max(1, target.length - 1)) * (1 - spread) + random(seed + i) * spread;
    return p >= at ? ch : glyph(seed + i, Math.floor(frame / 3));
  }).join('');

/* ------------------------------------------------------------------ *
 * Minimal CSS-3D projection, so 2D overlays (flying letters, cards) can
 * track points on objects inside the 3D stage exactly.
 * Mirrors: perspective P, origin (ox, oy); world at (wx, wy);
 * world transform = translateZ(z) rotateX(rx) rotateY(ry) translate3d(x, y, 0)
 * ------------------------------------------------------------------ */
export type V3 = {x: number; y: number; z: number};
export type Cam = {x: number; y: number; z: number; rx: number; ry: number};
const rad = (d: number) => (d * Math.PI) / 180;
export const rotX = (p: V3, deg: number): V3 => {
  const c = Math.cos(rad(deg)); const s = Math.sin(rad(deg));
  return {x: p.x, y: p.y * c - p.z * s, z: p.y * s + p.z * c};
};
export const rotY = (p: V3, deg: number): V3 => {
  const c = Math.cos(rad(deg)); const s = Math.sin(rad(deg));
  return {x: p.x * c + p.z * s, y: p.y, z: -p.x * s + p.z * c};
};
export const STAGE = {P: 2000, ox: 960, oy: 486, wx: 960, wy: 610};
export const project = (p: V3, cam: Cam) => {
  let q = {x: p.x + cam.x, y: p.y + cam.y, z: p.z};
  q = rotY(q, cam.ry);
  q = rotX(q, cam.rx);
  q = {x: q.x, y: q.y, z: q.z + cam.z};
  const k = STAGE.P / (STAGE.P - q.z);
  return {x: STAGE.ox + (STAGE.wx + q.x - STAGE.ox) * k, y: STAGE.oy + (STAGE.wy + q.y - STAGE.oy) * k, k};
};
export const camTransform = (cam: Cam) =>
  `translateZ(${cam.z}px) rotateX(${cam.rx}deg) rotateY(${cam.ry}deg) translate3d(${cam.x}px, ${cam.y}px, 0px)`;

/* ------------------------------------------------------------------ *
 * The Rayclip paperclip in screen space (for draw-on / comet effects).
 * ------------------------------------------------------------------ */
export const CLIP_TAIL = 'V70 A7 7 0 0 0 58 70 V26 A12 12 0 0 0 34 26 V74 A16 16 0 0 0 66 74 V40';
export type ClipMap = {cx: number; cy: number; s: number; rot: number};
/** local (100-unit clip space) → screen */
export const clipToScreen = (m: ClipMap, x: number, y: number) => {
  const dx = x - 50; const dy = y - 55;
  const c = Math.cos(rad(m.rot)); const s = Math.sin(rad(m.rot));
  return {x: m.cx + m.s * (dx * c - dy * s), y: m.cy + m.s * (dx * s + dy * c)};
};
/** screen → local */
export const screenToClip = (m: ClipMap, x: number, y: number) => {
  const dx = (x - m.cx) / m.s; const dy = (y - m.cy) / m.s;
  const c = Math.cos(rad(-m.rot)); const s = Math.sin(rad(-m.rot));
  return {x: 50 + dx * c - dy * s, y: 55 + dx * s + dy * c};
};
/** A lead-in curve from a screen point that flows into the clip's first stroke. */
export const leadIn = (m: ClipMap, start: {x: number; y: number}, ctrl: {x: number; y: number}) => {
  const a = screenToClip(m, start.x, start.y);
  const b = screenToClip(m, ctrl.x, ctrl.y);
  return `M ${a.x.toFixed(2)} ${a.y.toFixed(2)} C ${b.x.toFixed(2)} ${b.y.toFixed(2)} 44 -12 44 36`;
};

/** SVG group transform that renders clip-space paths at `m`. */
export const clipGroupTransform = (m: ClipMap) =>
  `translate(${m.cx} ${m.cy}) rotate(${m.rot}) scale(${m.s}) translate(-50 -55)`;

/** Comet / draw-on dash for a path with pathLength=1. */
export const dash = (tail: number, head: number) => ({
  strokeDasharray: `${Math.max(0.00001, head - tail)} 3`,
  strokeDashoffset: -tail,
});

/* ------------------------------------------------------------------ *
 * Showreel chrome
 * ------------------------------------------------------------------ */

export const SECTIONS = [
  {at: 0, id: '01', label: 'LINE'},
  {at: 8, id: '02', label: 'TYPE'},
  {at: 24, id: '03', label: 'CAMERA'},
  {at: 44, id: '04', label: 'GRID'},
  {at: 56, id: '05', label: 'CIPHER'},
  {at: 68, id: '06', label: 'RESOLVE'},
];

/** HUD rendered with difference blending so it inverts over black/white. */
export const HUD: React.FC = () => {
  const f = useCurrentFrame();
  const b = f / BEAT;
  const sec = [...SECTIONS].reverse().find((s) => b >= s.at) ?? SECTIONS[0];
  const secStart = sec.at;
  const flip = tb(b, secStart, secStart + 0.35, 0, 1, EX.expoOut);
  const secs = Math.floor(f / FPS);
  const ff = f % FPS;
  const tc = `00:${String(secs).padStart(2, '0')}:${String(ff).padStart(2, '0')}`;
  const pulse = 1 - (b % 1);
  const inAt = tb(b, 0.4, 1.4);
  const out = tb(b, TOTAL_BEATS - 1.4, TOTAL_BEATS - 0.6);
  const style: React.CSSProperties = {
    position: 'absolute', fontFamily: MONO, fontSize: 15, letterSpacing: '0.16em', color: '#fff', fontWeight: 500,
  };
  const Mark: React.FC<{x: 'left' | 'right'; y: 'top' | 'bottom'}> = ({x, y}) => (
    <div style={{
      position: 'absolute', [x]: 36, [y]: 36, width: 22, height: 22,
      [`border${y === 'top' ? 'Top' : 'Bottom'}`]: '2px solid #fff',
      [`border${x === 'left' ? 'Left' : 'Right'}`]: '2px solid #fff',
    }} />
  );
  return (
    <AbsoluteFill style={{mixBlendMode: 'difference', opacity: inAt * (1 - out), pointerEvents: 'none', zIndex: 1000}}>
      <Mark x="left" y="top" /><Mark x="right" y="top" /><Mark x="left" y="bottom" /><Mark x="right" y="bottom" />
      <div style={{...style, left: 72, top: 38}}>RAYCLIP — MOTION REEL</div>
      <div style={{...style, right: 72, top: 38}}>{tc}</div>
      <div style={{...style, left: 72, bottom: 38, overflow: 'hidden', height: 20}}>
        <div style={{transform: `translateY(${(1 - flip) * 100}%)`}}>{sec.id} / {sec.label}</div>
      </div>
      <div style={{...style, right: 72, bottom: 38, display: 'flex', alignItems: 'center', gap: 12}}>
        <span>{BPM} BPM</span>
        <span style={{width: 10, height: 10, borderRadius: 5, background: '#fff', opacity: 0.25 + pulse * 0.75, transform: `scale(${0.7 + pulse * 0.5})`}} />
      </div>
    </AbsoluteFill>
  );
};

/** Animated film grain + soft vignette. */
export const Grain: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{pointerEvents: 'none', zIndex: 900}}>
      <svg width="100%" height="100%" style={{position: 'absolute', inset: 0, opacity: 0.055, mixBlendMode: 'multiply'}}>
        <filter id="g"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves={2} seed={f % 12} stitchTiles="stitch" /></filter>
        <rect width="100%" height="100%" filter="url(#g)" />
      </svg>
      <AbsoluteFill style={{background: 'radial-gradient(ellipse 80% 70% at 50% 50%, transparent 55%, rgba(0,0,0,0.10) 100%)'}} />
    </AbsoluteFill>
  );
};

/** Per-letter split with a render callback. */
export const Letters: React.FC<{text: string; render: (ch: string, i: number) => React.CSSProperties; style?: React.CSSProperties}> = ({text, render, style}) => (
  <span style={{display: 'inline-block', whiteSpace: 'pre', ...style}}>
    {text.split('').map((ch, i) => (
      <span key={i} style={{display: 'inline-block', ...render(ch, i)}}>{ch}</span>
    ))}
  </span>
);

export {FONT as SANS};
