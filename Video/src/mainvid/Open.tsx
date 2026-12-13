import React from 'react';
import {AbsoluteFill, random} from 'remotion';
import {CameraMotionBlur} from '@remotion/motion-blur';
import {getLength} from '@remotion/paths';
import {
  BEAT, C, CLIP_TAIL, ClipMap, E, EX, clipGroupTransform, clipToScreen, dash, hit, leadIn, lerp, physics, tb, useBeat,
} from './core';

/** Only pay for motion blur while something is actually moving fast. */
export const BlurWhen: React.FC<{on: boolean; samples?: number; children: React.ReactNode}> = ({on, samples = 6, children}) =>
  on ? <CameraMotionBlur shutterAngle={200} samples={samples}>{children}</CameraMotionBlur> : <AbsoluteFill>{children}</AbsoluteFill>;

/* ================================================================== *
 * 01 / LINE — a single point becomes a line becomes the logo, then the
 * camera dives into the stroke itself (match cut to white).
 * ================================================================== */

const M: ClipMap = {cx: 960, cy: 548, s: 5.2, rot: 38};
const LEAD = leadIn(M, {x: -140, y: 900}, {x: 620, y: 1040});
const FULL = `${LEAD} ${CLIP_TAIL}`;
const LEAD_FRAC = getLength(LEAD) / getLength(FULL);
const ICON = 100 / 0.78; // icon square size in clip units
const ZOOM_AT = clipToScreen(M, 58, 47);

const Dust: React.FC<{b: number}> = ({b}) => (
  <>
    {new Array(46).fill(0).map((_, i) => {
      const depth = 0.3 + random('d' + i) * 0.7;
      const x = (random('x' + i) * 2200 - 140 + b * 14 * depth) % 2100;
      const y = random('y' + i) * 1080 - b * 6 * depth;
      const tw = 0.3 + 0.7 * Math.abs(Math.sin(b * 1.3 + i));
      return <div key={i} style={{position: 'absolute', left: x, top: y, width: 2 + depth * 3, height: 2 + depth * 3, borderRadius: 3, background: '#fff', opacity: 0.08 + 0.18 * depth * tw}} />;
    })}
  </>
);

const OpenInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;

  // --- Dot: appear, pulse on the beat, anticipate, launch ---
  const dotIn = physics(f, 6, 9, 200);
  const pulse = hit(b, 1, 0.45, 0.16, 0.07) + hit(b, 2, 0.5, 0.16, 0.07);
  const antic = tb(b, 2.35, 2.8, 0, 1, E.out);
  const launch = tb(b, 2.8, 3.06, 0, 1, EX.expoIn);
  const start = {x: 960, y: 540};
  const back = {x: 960 + 34 * antic, y: 540 - 22 * antic};
  const dest = {x: -140, y: 900};
  const dx = lerp(back.x, dest.x, launch);
  const dy = lerp(back.y, dest.y, launch);
  const angle = (Math.atan2(dest.y - back.y, dest.x - back.x) * 180) / Math.PI;
  const stretch = 1 + launch * 9 * (1 - launch * 0.4);
  const squashA = antic * (1 - launch) * 0.35;

  // --- Comet draws the paperclip ---
  const head = tb(b, 3.0, 5.35, 0, 1, E.inOut);
  const tail = tb(b, 3.3, 5.7, 0, LEAD_FRAC, E.inOut);

  // --- Icon square + 3D swing + sheen ---
  const sq = physics(f, 5.45 * BEAT, 10, 180);
  const swing = b > 6 && b < 7.3 ? Math.sin((Math.PI * (b - 6)) / 1.3) : 0;
  const ry = swing * 26;
  const rx = -swing * 9;
  const sheen = tb(b, 6.1, 7.1, -0.4, 1.4, E.inOut);

  // --- Zoom-through the stroke ---
  const zt = tb(b, 7.15, 8, 0, 1, (t) => t);
  const zoom = Math.exp(Math.log(95) * EX.expoIn(zt));
  const sqCenter = clipToScreen(M, 50, 50);
  const sqSize = ICON * M.s;

  return (
    <AbsoluteFill style={{background: '#000', overflow: 'hidden'}}>
      <Dust b={b} />
      <AbsoluteFill style={{transform: `scale(${zoom})`, transformOrigin: `${ZOOM_AT.x}px ${ZOOM_AT.y}px`}}>
        <AbsoluteFill style={{perspective: 1600, perspectiveOrigin: '50% 50%'}}>
          <AbsoluteFill style={{transform: `rotateX(${rx}deg) rotateY(${ry}deg)`, transformOrigin: `${sqCenter.x}px ${sqCenter.y}px`, transformStyle: 'preserve-3d'}}>
            {/* Icon square rises behind the finished clip */}
            <div style={{
              position: 'absolute', left: sqCenter.x, top: sqCenter.y, width: sqSize, height: sqSize,
              transform: `translate(-50%, -50%) scale(${sq})`, borderRadius: sqSize * 0.235,
              background: 'linear-gradient(160deg, #262626 0%, #0E0E0E 72%)',
              boxShadow: `0 0 0 1px rgba(255,255,255,${0.1 * sq}), 0 0 160px rgba(255,255,255,${0.05 * sq})`,
              overflow: 'hidden',
            }}>
              <div style={{position: 'absolute', inset: '-20%', background: 'linear-gradient(105deg, transparent 40%, rgba(255,255,255,0.13) 50%, transparent 60%)', transform: `translateX(${sheen * 100}%)`}} />
            </div>
            <svg width={1920} height={1080} style={{position: 'absolute', inset: 0, overflow: 'visible'}}>
              <g transform={clipGroupTransform(M)}>
                {head > 0 && (
                  <path d={FULL} pathLength={1} fill="none" stroke="#fff" strokeWidth={6.4} strokeLinecap="round" strokeLinejoin="round" style={dash(tail, head)} />
                )}
              </g>
            </svg>
          </AbsoluteFill>
        </AbsoluteFill>
      </AbsoluteFill>

      {/* The dot */}
      {b < 3.08 && (
        <div style={{
          position: 'absolute', left: launch > 0 ? dx : back.x, top: launch > 0 ? dy : back.y, width: 26, height: 26, borderRadius: 13, background: '#fff',
          transform: `translate(-50%, -50%) rotate(${launch > 0 ? angle : 0}deg) scale(${dotIn * (launch > 0 ? stretch : 1 + pulse + squashA)}, ${dotIn * (launch > 0 ? 1 / Math.sqrt(stretch) : 1 - pulse * 0.7 - squashA)})`,
          boxShadow: '0 0 40px rgba(255,255,255,0.35)',
        }} />
      )}
      {/* Pulse rings */}
      {[1, 2].map((at) => {
        const p = tb(b, at, at + 0.9, 0, 1, E.out);
        if (b < at || p >= 1) return null;
        return <div key={at} style={{position: 'absolute', left: start.x, top: start.y, width: 30, height: 30, borderRadius: '50%', border: '2px solid #fff', transform: `translate(-50%, -50%) scale(${1 + p * 9})`, opacity: 0.5 * (1 - p)}} />;
      })}
    </AbsoluteFill>
  );
};

export const Open: React.FC = () => {
  const b = useBeat();
  const fast = (b > 2.7 && b < 3.4) || b > 7.05;
  return <BlurWhen on={fast} samples={7}><OpenInner /></BlurWhen>;
};

export {C};
