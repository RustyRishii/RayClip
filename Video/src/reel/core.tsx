import React from 'react';
import {Cam, MONO, V3, rotX, rotY} from '../mainvid/core';

/* ------------------------------------------------------------------ *
 * Vertical (9:16) variant of the MainVid reel. Same 120 BPM beat grid,
 * same score, same choreography — every layout is re-staged for a
 * 1080×1920 portrait frame. Shared helpers come from ../mainvid/core.
 * ------------------------------------------------------------------ */
export {
  BEAT, BPM, C, CLIP_TAIL, DURATION, E, EX, FONT, FPS, Grain, Letters, MONO, TOTAL_BEATS,
  bf, camTransform, clamp01, clipGroupTransform, clipToScreen, dash, glyph, hit, leadIn, lerp,
  physics, rotX, rotY, scrambleTo, screenToClip, shake, tb, useBeat,
} from '../mainvid/core';
export type {Cam, ClipMap, V3} from '../mainvid/core';

export const W = 1080;
export const H = 1920;
export const CX = W / 2;
export const CY = H / 2;

/** Perspective stage for the portrait frame (mirrors core.project). */
export const STAGE = {P: 2000, ox: 540, oy: 900, wx: 540, wy: 1080};
export const project = (p: V3, cam: Cam) => {
  let q = {x: p.x + cam.x, y: p.y + cam.y, z: p.z};
  q = rotY(q, cam.ry);
  q = rotX(q, cam.rx);
  q = {x: q.x, y: q.y, z: q.z + cam.z};
  const k = STAGE.P / (STAGE.P - q.z);
  return {x: STAGE.ox + (STAGE.wx + q.x - STAGE.ox) * k, y: STAGE.oy + (STAGE.wy + q.y - STAGE.oy) * k, k};
};
/** Camera-space depth of a world point (> STAGE.P means behind the lens). */
export const depth = (p: V3, cam: Cam) => {
  let q = {x: p.x + cam.x, y: p.y + cam.y, z: p.z};
  q = rotY(q, cam.ry);
  q = rotX(q, cam.rx);
  return q.z + cam.z;
};

/** Mono annotation size for a phone screen (the 16:9 reel used 15px). */
export const ANNOT = 21;

/** Leader-line annotation used across sections. */
export const Annot: React.FC<{text: string; show: number; color?: string; style?: React.CSSProperties}> = ({text, show, color = '#7D7D7D', style}) => (
  <div style={{position: 'absolute', fontFamily: MONO, fontSize: ANNOT, letterSpacing: '0.14em', color, opacity: show, display: 'flex', alignItems: 'center', gap: 12, whiteSpace: 'nowrap', zIndex: 50, ...style}}>
    <span style={{width: 44 * show, height: 2, background: color}} />
    {text}
  </div>
);
