import React from 'react';
import {AbsoluteFill} from 'remotion';
import {BlurWhen} from '../mainvid/Open';
import {Annot, BEAT, C, CX, CY, E, EX, FONT, H, W, hit, lerp, physics, tb, useBeat} from './core';
import {LINE_END} from './Camera';

/* ================================================================== *
 * 02 / TYPE (vertical) — kinetic type stacked for portrait: variable
 * weight settle, whip, slab wipe, gravity drop, period → iris, a
 * 9-row marquee wall that collapses back into the line.
 * ================================================================== */

const SIZE = 290;
const ROWS = [
  {t: 'TEXT · LINKS · NOTES · ', outline: false, dir: 1},
  {t: 'MAC ⇄ ANDROID · ', outline: true, dir: -1},
  {t: 'SCREENSHOTS · SCREENSHOTS · ', outline: false, dir: 1},
  {t: 'ONE TAP · ONE TAP · ', outline: true, dir: -1},
  {t: 'FILES · FOLDERS · ×25 · ', outline: false, dir: 1},
  {t: 'QR PAIRING · ', outline: true, dir: -1},
  {t: 'LOCAL WI-FI FIRST · ', outline: false, dir: 1},
  {t: 'NO ACCOUNTS · ', outline: true, dir: -1},
  {t: 'END-TO-END ENCRYPTED · ', outline: false, dir: 1},
];
const MID = (ROWS.length - 1) / 2;
const ROW_H = 200;
const ROW_TOP = (H - ROWS.length * ROW_H) / 2;

const word: React.CSSProperties = {display: 'inline-block', fontSize: SIZE, lineHeight: 0.92, letterSpacing: '-0.05em'};

const TypeInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;

  /* ---- Part 1: "Copy / here." ---- */
  const copyW = lerp(900, 640, tb(b, 0.15, 1.6, 0, 1, E.out));
  const under1 = tb(b, 2.0, 2.5, 0, 1, EX.expoOut);
  const antic1 = tb(b, 2.55, 2.95, 0, 1, E.out);
  const whip1 = tb(b, 2.95, 3.35, 0, 1, EX.expoIn);
  const slab = tb(b, 3.05, 4.0, 0, 1, E.inOut);

  /* ---- Part 2: "Paste / there." ---- */
  const under2 = tb(b, 6.0, 6.45, 0, 1, EX.expoOut);
  const irisPre = tb(b, 6.4, 6.62, 0, 1, E.out);
  const iris = Math.exp(Math.log(130) * EX.expoIn(tb(b, 6.62, 7.85, 0, 1, (t) => t)));

  /* ---- Part 3/4/5: marquee → collapse → line ---- */
  const lineW = b < 14 ? W : b < 14.5 ? lerp(W, 900, tb(b, 14, 14.5, 0, 1, E.out)) : lerp(900, LINE_END.w, tb(b, 14.5, 15.3, 0, 1, EX.whip));
  const lineY = b < 14.5 ? CY : lerp(CY, LINE_END.y, tb(b, 14.5, 15.3, 0, 1, EX.whip));
  const lineH = b < 14.5 ? 10 : lerp(10, LINE_END.h, tb(b, 14.5, 15.3));
  const lineJit = b > 15.3 ? hit(b, 15.3, 6, 0.2, 0.05) : 0;

  return (
    <AbsoluteFill style={{background: C.bg, overflow: 'hidden', fontFamily: FONT}}>
      {/* ================= Part 1 ================= */}
      {b < 4.05 && (
        <AbsoluteFill style={{justifyContent: 'center', alignItems: 'center'}}>
          <div style={{
            position: 'relative', display: 'flex', flexDirection: 'column', alignItems: 'flex-start',
            transform: `translateX(${antic1 * 26 - whip1 * 2000}px) scaleX(${1 - antic1 * 0.04 * (1 - whip1)})`,
            marginTop: -60,
          }}>
            <div style={{overflow: 'hidden', paddingBottom: 30, marginBottom: -30}}>
              {'Copy'.split('').map((ch, i) => {
                const p = physics(f, 2 + i * 3, 11, 190);
                return (
                  <span key={i} style={{
                    ...word, color: C.ink, fontWeight: copyW,
                    transform: `translateY(${(1 - p) * 110}%) skewX(${(1 - Math.min(1, p)) * -14}deg)`,
                  }}>{ch}</span>
                );
              })}
            </div>
            <div style={{paddingLeft: 90}}>
              {'here.'.split('').map((ch, i) => {
                const p = physics(f, BEAT + i * 2.5, 12, 200);
                return (
                  <span key={i} style={{
                    ...word, color: C.muted2,
                    fontWeight: lerp(200, 320, p), opacity: Math.min(1, p * 1.5), transform: `translateX(${(1 - p) * 140}px)`,
                  }}>{ch}</span>
                );
              })}
            </div>
            <div style={{position: 'absolute', left: 0, right: 0, bottom: -40, height: 18, borderRadius: 9, background: C.ink, transform: `scaleX(${under1})`, transformOrigin: 'left center'}} />
            <Annot text="GEIST VARIABLE · WGHT 900 → 640" show={tb(b, 0.6, 1.2) * (1 - antic1)} color={C.muted2} style={{left: 8, top: -56}} />
          </div>
        </AbsoluteFill>
      )}

      {/* Slab wipe */}
      {b >= 3.0 && b < 4.2 && (
        <div style={{position: 'absolute', top: -200, height: H + 400, width: 2700, left: lerp(1500, -700, slab), background: '#000', transform: 'skewX(-16deg)'}} />
      )}

      {/* ================= Part 2 ================= */}
      {b >= 4 && b < 8 && (
        <AbsoluteFill style={{background: '#000', justifyContent: 'center', alignItems: 'center'}}>
          <div style={{position: 'relative', display: 'flex', flexDirection: 'column', alignItems: 'flex-start', marginTop: -60}}>
            <div>
              {'Paste'.split('').map((ch, i) => {
                const land = 4.3 + i * 0.09;
                const y = tb(b, land - 0.32, land, -1300, 0, E.in);
                const s = hit(b, land, 0.26, 0.12, 0.05);
                return (
                  <span key={i} style={{
                    ...word, color: '#fff',
                    fontWeight: lerp(820, 640, tb(b, land, land + 1)), transformOrigin: 'center bottom',
                    transform: `translateY(${y}px) scale(${1 + s}, ${1 - s})`,
                  }}>{ch}</span>
                );
              })}
            </div>
            <div style={{display: 'inline-flex', alignItems: 'baseline', paddingLeft: 60}}>
              {'there'.split('').map((ch, i) => {
                const p = physics(f, 5 * BEAT + i * 2.5, 12, 200);
                return (
                  <span key={i} style={{
                    ...word, color: 'rgba(255,255,255,0.45)',
                    fontWeight: lerp(200, 320, p), opacity: Math.min(1, p * 1.5), transform: `translateX(${(1 - p) * -140}px)`,
                  }}>{ch}</span>
                );
              })}
              {/* The period — it becomes the iris */}
              <span style={{
                display: 'inline-block', width: 50, height: 50, borderRadius: 25, background: '#fff', marginLeft: 6,
                transform: `scale(${physics(f, 5.35 * BEAT, 9, 220) * (1 - irisPre * 0.25) * iris})`, zIndex: 5,
              }} />
            </div>
            <div style={{position: 'absolute', left: 60, right: 70, bottom: -40, height: 18, borderRadius: 9, background: '#fff', transform: `scaleX(${under2})`, transformOrigin: 'right center'}} />
            <Annot text="GRAVITY IN · SQUASH 26% · SETTLE" show={tb(b, 4.9, 5.4) * (1 - irisPre)} color="rgba(255,255,255,0.5)" style={{left: 8, top: -56}} />
          </div>
        </AbsoluteFill>
      )}

      {/* ================= Part 3: marquee wall ================= */}
      {b >= 7.8 && b < 13.6 && ROWS.map((r, i) => {
        const enter = tb(b, 7.85 + i * 0.06, 8.9 + i * 0.06, 0, 1, EX.expoOut);
        const x = r.dir * ((1 - enter) * 1500) + (r.dir > 0 ? -2400 : -300) + r.dir * (b - 8) * 210;
        const beatRow = Math.floor(b) - 8;
        const active = beatRow >= 0 && beatRow < 5 && ((beatRow * 2 + 1) % ROWS.length === i || (beatRow * 2 + 6) % ROWS.length === i);
        const band = active ? Math.exp(-(b % 1) / 0.45) : 0;
        const weight = r.outline ? 700 : 520 + 280 * Math.sin((b - 8) * Math.PI * 0.5 + i);
        const cs = 12 + Math.abs(i - MID) * 0.09;
        const col = tb(b, cs, cs + 0.9, 0, 1, E.inOut);
        const baseY = ROW_TOP + i * ROW_H + ROW_H / 2;
        const y = lerp(baseY, CY, col);
        const sy = lerp(1, 0.04, col);
        return (
          <div key={i} style={{position: 'absolute', left: 0, right: 0, top: y, height: ROW_H, transform: `translateY(-50%) scaleY(${sy})`}}>
            <div style={{position: 'absolute', inset: '10px 0', background: C.ink, transform: `scaleY(${band})`}} />
            <div style={{
              position: 'absolute', top: 0, left: x, whiteSpace: 'nowrap', fontSize: 168, lineHeight: `${ROW_H}px`, letterSpacing: '-0.035em',
              fontWeight: weight,
              color: band > 0.35 ? '#fff' : r.outline ? '#D2D2D2' : C.ink,
            }}>
              {r.t.repeat(6)}
            </div>
          </div>
        );
      })}

      {/* ================= Part 4/5: the line ================= */}
      {b >= 13.1 && (
        <div style={{
          position: 'absolute', left: CX, top: lineY + lineJit, width: lineW, height: lineH, borderRadius: 10, background: C.ink,
          transform: 'translate(-50%, -50%)', opacity: tb(b, 13.1, 13.35),
        }} />
      )}
    </AbsoluteFill>
  );
};

export const Type: React.FC = () => {
  const b = useBeat();
  const fast = (b > 2.9 && b < 3.9) || (b > 7.9 && b < 8.8) || (b > 14.4 && b < 15.4);
  return <BlurWhen on={fast}><TypeInner /></BlurWhen>;
};
