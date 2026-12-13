import React from 'react';
import {AbsoluteFill, random} from 'remotion';
import {getLength} from '@remotion/paths';
import {BlurWhen} from '../mainvid/Open';
import {
  BEAT, CLIP_TAIL, ClipMap, CX, CY, E, EX, H, W, clipGroupTransform, clipToScreen, dash, hit, leadIn, lerp, physics, tb, useBeat,
} from './core';

/* ================================================================== *
 * 01 / LINE (vertical) — a point becomes a line becomes the logo, then
 * the camera dives into the stroke itself.
 * ================================================================== */

const M: ClipMap = {cx: CX, cy: CY + 40, s: 5.6, rot: 38};
const DEST = {x: -140, y: 1580};
const LEAD = leadIn(M, DEST, {x: 300, y: 1860});
const FULL = `${LEAD} ${CLIP_TAIL}`;
const LEAD_FRAC = getLength(LEAD) / getLength(FULL);
const ICON = 100 / 0.78;
const ZOOM_AT = clipToScreen(M, 58, 47);

const Dust: React.FC<{b: number}> = ({b}) => (
  <>
    {new Array(64).fill(0).map((_, i) => {
      const depth = 0.3 + random('d' + i) * 0.7;
      const x = (random('x' + i) * 1300 - 110 + b * 14 * depth) % 1300 - 110;
      const y = random('y' + i) * H - b * 6 * depth;
      const tw = 0.3 + 0.7 * Math.abs(Math.sin(b * 1.3 + i));
      return <div key={i} style={{position: 'absolute', left: x, top: y, width: 2 + depth * 3, height: 2 + depth * 3, borderRadius: 3, background: '#fff', opacity: 0.08 + 0.18 * depth * tw}} />;
    })}
  </>
);

const OpenInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;

  const dotIn = physics(f, 6, 9, 200);
  const pulse = hit(b, 1, 0.45, 0.16, 0.07) + hit(b, 2, 0.5, 0.16, 0.07);
  const antic = tb(b, 2.35, 2.8, 0, 1, E.out);
  const launch = tb(b, 2.8, 3.06, 0, 1, EX.expoIn);
  const start = {x: CX, y: CY};
  const back = {x: CX + 30 * antic, y: CY - 34 * antic};
  const dx = lerp(back.x, DEST.x, launch);
  const dy = lerp(back.y, DEST.y, launch);
  const angle = (Math.atan2(DEST.y - back.y, DEST.x - back.x) * 180) / Math.PI;
  const stretch = 1 + launch * 9 * (1 - launch * 0.4);
  const squashA = antic * (1 - launch) * 0.35;

  const head = tb(b, 3.0, 5.35, 0, 1, E.inOut);
  const tail = tb(b, 3.3, 5.7, 0, LEAD_FRAC, E.inOut);

  const sq = physics(f, 5.45 * BEAT, 10, 180);
  const swing = b > 6 && b < 7.3 ? Math.sin((Math.PI * (b - 6)) / 1.3) : 0;
  const ry = swing * 26;
  const rx = -swing * 9;
  const sheen = tb(b, 6.1, 7.1, -0.4, 1.4, E.inOut);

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
            <div style={{
              position: 'absolute', left: sqCenter.x, top: sqCenter.y, width: sqSize, height: sqSize,
              transform: `translate(-50%, -50%) scale(${sq})`, borderRadius: sqSize * 0.235,
              background: 'linear-gradient(160deg, #262626 0%, #0E0E0E 72%)',
              boxShadow: `0 0 0 1px rgba(255,255,255,${0.1 * sq}), 0 0 160px rgba(255,255,255,${0.05 * sq})`,
              overflow: 'hidden',
            }}>
              <div style={{position: 'absolute', inset: '-20%', background: 'linear-gradient(105deg, transparent 40%, rgba(255,255,255,0.13) 50%, transparent 60%)', transform: `translateX(${sheen * 100}%)`}} />
            </div>
            <svg width={W} height={H} style={{position: 'absolute', inset: 0, overflow: 'visible'}}>
              <g transform={clipGroupTransform(M)}>
                {head > 0 && (
                  <path d={FULL} pathLength={1} fill="none" stroke="#fff" strokeWidth={6.4} strokeLinecap="round" strokeLinejoin="round" style={dash(tail, head)} />
                )}
              </g>
            </svg>
          </AbsoluteFill>
        </AbsoluteFill>
      </AbsoluteFill>

      {b < 3.08 && (
        <div style={{
          position: 'absolute', left: launch > 0 ? dx : back.x, top: launch > 0 ? dy : back.y, width: 30, height: 30, borderRadius: 15, background: '#fff',
          transform: `translate(-50%, -50%) rotate(${launch > 0 ? angle : 0}deg) scale(${dotIn * (launch > 0 ? stretch : 1 + pulse + squashA)}, ${dotIn * (launch > 0 ? 1 / Math.sqrt(stretch) : 1 - pulse * 0.7 - squashA)})`,
          boxShadow: '0 0 40px rgba(255,255,255,0.35)',
        }} />
      )}
      {[1, 2].map((at) => {
        const p = tb(b, at, at + 0.9, 0, 1, E.out);
        if (b < at || p >= 1) return null;
        return <div key={at} style={{position: 'absolute', left: start.x, top: start.y, width: 34, height: 34, borderRadius: '50%', border: '2px solid #fff', transform: `translate(-50%, -50%) scale(${1 + p * 9})`, opacity: 0.5 * (1 - p)}} />;
      })}
    </AbsoluteFill>
  );
};

export const Open: React.FC = () => {
  const b = useBeat();
  const fast = (b > 2.7 && b < 3.4) || b > 7.05;
  return <BlurWhen on={fast} samples={7}><OpenInner /></BlurWhen>;
};
