import React from 'react';
import {AbsoluteFill} from 'remotion';
import {BlurWhen} from './Open';
import {
  BEAT, C, CLIP_TAIL, ClipMap, E, EX, FONT, MONO, clipGroupTransform, clipToScreen, dash, hit, lerp, physics, tb, useBeat,
} from './core';

/* ================================================================== *
 * 06 / RESOLVE — rays converge into one point and coil into the logo,
 * an iris opens to white, a variable-weight wordmark wave, the ink line
 * returns as an underline, and everything collapses back to the dot we
 * started with.
 * ================================================================== */

const CLIP = `M 44 36 ${CLIP_TAIL}`;
const ICON = 100 / 0.78;
const RAYS = 20;

const ResolveInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;

  // Lockup move: big centered clip → icon on the left of the wordmark.
  const lk = tb(b, 4.5, 5.6, 0, 1, E.inOut);
  const M: ClipMap = {cx: lerp(960, 520, lk), cy: lerp(540, 430, lk), s: lerp(4.4, 1.85, lk), rot: 38};
  const start = clipToScreen(M, 44, 36);
  const draw = tb(b, 2.3, 3.8, 0, 1, E.inOut);
  const sq = physics(f, 3.7 * BEAT, 10, 190);
  const iris = tb(b, 4.0, 4.9, 0, 1, EX.expoIn);
  const center = clipToScreen(M, 50, 50);
  const iconSize = ICON * M.s;

  // Collapse ending
  const col = tb(b, 13.4, 14.0, 0, 1, EX.expoIn);
  const bar = tb(b, 13.95, 14.5, 0, 1, E.inOut);
  const dotIn = b > 14.45;
  const dotPulse = hit(b, 15, 0.5, 0.14, 0.06);
  const dotOut = tb(b, 15.35, 15.6, 0, 1, EX.expoIn);

  return (
    <AbsoluteFill style={{background: '#000', overflow: 'hidden', fontFamily: FONT}}>
      {/* rays */}
      <svg width={1920} height={1080} style={{position: 'absolute', inset: 0}}>
        {new Array(RAYS).fill(0).map((_, i) => {
          const a = (i / RAYS) * Math.PI * 2 + 0.3;
          const from = {x: start.x + Math.cos(a) * 1500, y: start.y + Math.sin(a) * 1500};
          const t0 = 0.3 + ((i * 7) % RAYS) / RAYS * 1.6;
          const head = tb(b, t0, t0 + 0.55, 0, 1, EX.expoIn);
          const tail = tb(b, t0 + 0.25, t0 + 0.62, 0, 1, EX.expoIn);
          if (head <= 0 || tail >= 1) return null;
          return <path key={i} d={`M ${from.x} ${from.y} L ${start.x} ${start.y}`} pathLength={1} stroke="#fff" strokeWidth={3} strokeLinecap="round" fill="none" opacity={0.75} style={dash(tail, head)} />;
        })}
      </svg>
      {/* convergence glow */}
      {b > 0.8 && b < 2.6 && (
        <div style={{position: 'absolute', left: start.x, top: start.y, width: 40, height: 40, borderRadius: 20, background: '#fff', transform: `translate(-50%, -50%) scale(${0.3 + tb(b, 0.8, 2.3) * 0.9 + Math.exp(-(b % 0.25) / 0.06) * 0.25})`, boxShadow: '0 0 60px 20px rgba(255,255,255,0.35)'}} />
      )}

      {/* iris to white */}
      <AbsoluteFill style={{background: C.bg, clipPath: `circle(${iris * 2300}px at ${center.x}px ${center.y}px)`}} />
      {b > 4.0 && b < 5.2 && (
        <div style={{position: 'absolute', left: center.x, top: center.y, width: 300, height: 300, borderRadius: '50%', border: `3px solid ${C.ink}`, transform: `translate(-50%, -50%) scale(${1 + tb(b, 4.0, 5.2) * 5})`, opacity: 0.35 * (1 - tb(b, 4.0, 5.2))}} />
      )}

      <AbsoluteFill style={{transform: `scaleY(${lerp(1, 0.003, col)})`, opacity: 1 - tb(b, 13.9, 14.05)}}>
        {/* icon */}
        <div style={{
          position: 'absolute', left: center.x, top: center.y, width: iconSize, height: iconSize, borderRadius: iconSize * 0.235,
          transform: `translate(-50%, -50%) scale(${sq})`, background: 'linear-gradient(160deg, #2B2B2B 0%, #111 72%)',
          boxShadow: `0 ${iconSize * 0.1}px ${iconSize * 0.3}px rgba(0,0,0,${0.25 * iris})`,
        }} />
        <svg width={1920} height={1080} style={{position: 'absolute', inset: 0, overflow: 'visible'}}>
          <g transform={clipGroupTransform(M)}>
            {draw > 0 && <path d={CLIP} pathLength={1} fill="none" stroke="#fff" strokeWidth={6.6} strokeLinecap="round" strokeLinejoin="round" style={dash(0, draw)} />}
          </g>
        </svg>

        {/* wordmark — variable-weight wave */}
        <div style={{position: 'absolute', left: 520 + (ICON * 1.85) / 2 + 52, top: 430, transform: 'translateY(-54%)', display: 'flex', overflow: 'hidden', paddingBottom: 30}}>
          {'Rayclip'.split('').map((ch, i) => {
            const s = 5.0 + i * 0.075;
            const p = physics(f, s * BEAT, 12, 170);
            const t = tb(b, s, s + 1.4, 0, 1, (x) => x);
            const w = t < 0.22 ? lerp(120, 900, E.out(t / 0.22)) : lerp(900, 620, E.inOut((t - 0.22) / 0.78));
            return <span key={i} style={{display: 'inline-block', fontSize: 232, lineHeight: 1, letterSpacing: '-0.05em', color: C.ink, fontWeight: w, transform: `translateY(${(1 - p) * 110}%)`}}>{ch}</span>;
          })}
        </div>

        {/* tagline + returning ink line */}
        <div style={{position: 'absolute', left: 0, right: 0, top: 640, display: 'flex', justifyContent: 'center'}}>
          <div style={{position: 'relative', display: 'flex', gap: 18, fontSize: 64, fontWeight: 600, letterSpacing: '-0.03em'}}>
            {'Mac and Android, finally connected.'.split(' ').map((w, i) => {
              const p = physics(f, (6.6 + i * 0.1) * BEAT, 13, 180);
              return (
                <span key={i} style={{display: 'inline-block', overflow: 'hidden', paddingBottom: 10}}>
                  <span style={{display: 'inline-block', color: i >= 3 ? C.muted2 : C.ink, transform: `translateY(${(1 - p) * 110}%)`}}>{w}</span>
                </span>
              );
            })}
            <div style={{position: 'absolute', left: 0, right: 0, bottom: -18, height: 8, borderRadius: 4, background: C.ink, transform: `scaleX(${tb(b, 7.6, 8.3, 0, 1, EX.expoOut)}) scaleY(${1 + [9, 10, 11, 12, 13].reduce((a, h) => a + hit(b, h, 0.6, 0.14, 0.06), 0)})`, transformOrigin: 'left center'}} />
          </div>
        </div>

        {/* CTA */}
        <div style={{position: 'absolute', left: 0, right: 0, top: 800, display: 'flex', justifyContent: 'center', gap: 20}}>
          <div style={{transform: `scale(${physics(f, 8.6 * BEAT, 10, 220)})`, background: C.ink, color: '#fff', borderRadius: 999, padding: '22px 40px', fontSize: 28, fontWeight: 600}}>Get it on Google Play</div>
          <div style={{transform: `scale(${physics(f, 8.75 * BEAT, 10, 220)})`, background: '#fff', color: C.ink, border: `1.5px solid ${C.line}`, borderRadius: 999, padding: '22px 40px', fontSize: 28, fontWeight: 600}}>Mac app is free</div>
        </div>
        <div style={{position: 'absolute', left: 0, right: 0, top: 930, textAlign: 'center', fontFamily: MONO, fontSize: 19, letterSpacing: '0.16em', color: C.muted2, opacity: tb(b, 9.3, 9.8)}}>
          RAYCLIP.APP · $5 ONE-TIME · NO ACCOUNTS
        </div>
      </AbsoluteFill>

      {/* line → dot, the bookend to 01 */}
      {b > 13.9 && !dotIn && (
        <div style={{position: 'absolute', left: 960, top: 540, width: lerp(1300, 26, bar), height: lerp(4, 26, bar), borderRadius: 13, background: C.ink, transform: 'translate(-50%, -50%)'}} />
      )}
      {dotIn && (
        <div style={{position: 'absolute', left: 960, top: 540, width: 26, height: 26, borderRadius: 13, background: C.ink, transform: `translate(-50%, -50%) scale(${(1 + dotPulse) * (1 - dotOut) + tb(b, 15.3, 15.35) * 0.3 * (1 - dotOut)}, ${(1 - dotPulse * 0.6) * (1 - dotOut)})`}} />
      )}
      {b > 15 && b < 16 && (
        <div style={{position: 'absolute', left: 960, top: 540, width: 30, height: 30, borderRadius: '50%', border: `2px solid ${C.ink}`, transform: `translate(-50%, -50%) scale(${1 + tb(b, 15, 15.9) * 9})`, opacity: 0.5 * (1 - tb(b, 15, 15.9))}} />
      )}
      <div style={{position: 'absolute', left: 0, right: 0, top: 600, textAlign: 'center', fontFamily: MONO, fontSize: 20, letterSpacing: '0.2em', color: C.muted, opacity: tb(b, 15.4, 15.8)}}>RAYCLIP.APP</div>
    </AbsoluteFill>
  );
};

export const ResolveSection: React.FC = () => {
  const b = useBeat();
  const fast = (b > 0.3 && b < 2.4) || (b > 4.5 && b < 5.6) || (b > 13.4 && b < 14.5);
  return <BlurWhen on={fast} samples={6}><ResolveInner /></BlurWhen>;
};

export {MONO};
