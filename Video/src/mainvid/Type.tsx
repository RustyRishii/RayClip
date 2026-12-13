import React from 'react';
import {AbsoluteFill} from 'remotion';
import {BlurWhen} from './Open';
import {BEAT, C, E, EX, FONT, MONO, hit, lerp, physics, tb, useBeat} from './core';

/* ================================================================== *
 * 02 / TYPE — kinetic type on the beat: variable-weight settle, whip,
 * slab wipe, gravity drop, a period that becomes an iris, a marquee
 * wall, and the wall collapsing back into the line.
 * ================================================================== */

const Annot: React.FC<{text: string; show: number; color: string; style?: React.CSSProperties}> = ({text, show, color, style}) => (
  <div style={{position: 'absolute', fontFamily: MONO, fontSize: 15, letterSpacing: '0.16em', color, opacity: show, display: 'flex', alignItems: 'center', gap: 10, whiteSpace: 'nowrap', ...style}}>
    <span style={{width: 40 * show, height: 1.5, background: color}} />
    {text}
  </div>
);

const ROWS = [
  {t: 'TEXT · LINKS · NOTES · ', outline: false, dir: 1},
  {t: 'SCREENSHOTS · SCREENSHOTS · ', outline: true, dir: -1},
  {t: 'FILES · FOLDERS · ×25 · ', outline: false, dir: 1},
  {t: 'LOCAL WI-FI FIRST · ', outline: true, dir: -1},
  {t: 'END-TO-END ENCRYPTED · ', outline: false, dir: 1},
];
const ROW_H = 176;
const ROW_TOP = (1080 - ROWS.length * ROW_H) / 2;

const TypeInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;

  /* ---- Part 1: "Copy here." (0–4) ---- */
  const copyW = lerp(900, 640, tb(b, 0.15, 1.6, 0, 1, E.out));
  const under1 = tb(b, 2.0, 2.5, 0, 1, EX.expoOut);
  const antic1 = tb(b, 2.55, 2.95, 0, 1, E.out);
  const whip1 = tb(b, 2.95, 3.35, 0, 1, EX.expoIn);
  const slab = tb(b, 3.05, 4.0, 0, 1, E.inOut);

  /* ---- Part 2: "Paste there." (4–8) ---- */
  const under2 = tb(b, 6.0, 6.45, 0, 1, EX.expoOut);
  const irisPre = tb(b, 6.4, 6.62, 0, 1, E.out);
  const iris = Math.exp(Math.log(110) * EX.expoIn(tb(b, 6.62, 7.85, 0, 1, (t) => t)));

  /* ---- Part 3/4/5: marquee → collapse → line ---- */
  const lineW = b < 14 ? 1920 : b < 14.5 ? lerp(1920, 1500, tb(b, 14, 14.5, 0, 1, E.out)) : lerp(1500, 860, tb(b, 14.5, 15.3, 0, 1, EX.whip));
  const lineY = b < 14.5 ? 540 : lerp(540, 690, tb(b, 14.5, 15.3, 0, 1, EX.whip));
  const lineH = b < 14.5 ? 10 : lerp(10, 16, tb(b, 14.5, 15.3));
  const lineJit = b > 15.3 ? hit(b, 15.3, 6, 0.2, 0.05) : 0;

  return (
    <AbsoluteFill style={{background: C.bg, overflow: 'hidden', fontFamily: FONT}}>
      {/* ================= Part 1 ================= */}
      {b < 4.05 && (
        <AbsoluteFill style={{justifyContent: 'center', alignItems: 'center'}}>
          <div style={{
            position: 'relative', display: 'inline-flex', alignItems: 'baseline', gap: 48,
            transform: `translateX(${antic1 * 26 - whip1 * 2800}px) scaleX(${1 - antic1 * 0.04 * (1 - whip1)})`,
            marginTop: -40,
          }}>
            <div style={{overflow: 'hidden', paddingBottom: 30, marginBottom: -30}}>
              {'Copy'.split('').map((ch, i) => {
                const p = physics(f, 2 + i * 3, 11, 190);
                return (
                  <span key={i} style={{
                    display: 'inline-block', fontSize: 300, lineHeight: 1, letterSpacing: '-0.05em', color: C.ink,
                    fontWeight: copyW, transform: `translateY(${(1 - p) * 110}%) skewX(${(1 - Math.min(1, p)) * -14}deg)`,
                  }}>{ch}</span>
                );
              })}
            </div>
            <div>
              {'here.'.split('').map((ch, i) => {
                const p = physics(f, BEAT + i * 2.5, 12, 200);
                return (
                  <span key={i} style={{
                    display: 'inline-block', fontSize: 300, lineHeight: 1, letterSpacing: '-0.05em', color: C.muted2,
                    fontWeight: lerp(200, 320, p), opacity: Math.min(1, p * 1.5), transform: `translateX(${(1 - p) * 140}px)`,
                  }}>{ch}</span>
                );
              })}
            </div>
            <div style={{position: 'absolute', left: 0, right: 0, bottom: -34, height: 16, borderRadius: 8, background: C.ink, transform: `scaleX(${under1})`, transformOrigin: 'left center'}} />
            <Annot text="GEIST VARIABLE · WGHT 900 → 640" show={tb(b, 0.6, 1.2) * (1 - antic1)} color={C.muted2} style={{left: 8, top: -44}} />
          </div>
        </AbsoluteFill>
      )}

      {/* Slab wipe */}
      {b >= 3.0 && b < 4.2 && (
        <div style={{position: 'absolute', top: -200, height: 1480, width: 3400, left: lerp(1980, -700, slab), background: '#000', transform: 'skewX(-16deg)'}} />
      )}

      {/* ================= Part 2 ================= */}
      {b >= 4 && b < 8 && (
        <AbsoluteFill style={{background: '#000', justifyContent: 'center', alignItems: 'center'}}>
          <div style={{position: 'relative', display: 'inline-flex', alignItems: 'baseline', gap: 48, marginTop: -40}}>
            <div>
              {'Paste'.split('').map((ch, i) => {
                const land = 4.3 + i * 0.09;
                const y = tb(b, land - 0.32, land, -760, 0, E.in);
                const s = hit(b, land, 0.26, 0.12, 0.05);
                return (
                  <span key={i} style={{
                    display: 'inline-block', fontSize: 300, lineHeight: 1, letterSpacing: '-0.05em', color: '#fff',
                    fontWeight: lerp(820, 640, tb(b, land, land + 1)), transformOrigin: 'center bottom',
                    transform: `translateY(${y}px) scale(${1 + s}, ${1 - s})`,
                  }}>{ch}</span>
                );
              })}
            </div>
            <div style={{display: 'inline-flex', alignItems: 'baseline'}}>
              {'there'.split('').map((ch, i) => {
                const p = physics(f, 5 * BEAT + i * 2.5, 12, 200);
                return (
                  <span key={i} style={{
                    display: 'inline-block', fontSize: 300, lineHeight: 1, letterSpacing: '-0.05em', color: 'rgba(255,255,255,0.45)',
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
            <div style={{position: 'absolute', left: 0, right: 90, bottom: -34, height: 16, borderRadius: 8, background: '#fff', transform: `scaleX(${under2})`, transformOrigin: 'right center'}} />
            <Annot text="GRAVITY IN · SQUASH 26% · SETTLE" show={tb(b, 4.9, 5.4) * (1 - irisPre)} color="rgba(255,255,255,0.5)" style={{left: 8, top: -44}} />
          </div>
        </AbsoluteFill>
      )}

      {/* ================= Part 3: marquee wall ================= */}
      {b >= 7.8 && b < 13.6 && ROWS.map((r, i) => {
        const enter = tb(b, 7.85 + i * 0.08, 8.9 + i * 0.08, 0, 1, EX.expoOut);
        const x = r.dir * ((1 - enter) * 1900) + (r.dir > 0 ? -2600 : -400) + r.dir * (b - 8) * 230;
        const beatRow = Math.floor(b) - 8;
        const active = beatRow >= 0 && beatRow < 4 && (beatRow * 2 + 1) % ROWS.length === i;
        const band = active ? Math.exp(-(b % 1) / 0.45) : 0;
        const weight = r.outline ? 700 : 520 + 280 * Math.sin((b - 8) * Math.PI * 0.5 + i);
        // Collapse into the line
        const cs = 12 + Math.abs(i - 2) * 0.12;
        const col = tb(b, cs, cs + 0.9, 0, 1, E.inOut);
        const baseY = ROW_TOP + i * ROW_H + ROW_H / 2;
        const y = lerp(baseY, 540, col);
        const sy = lerp(1, 0.04, col);
        return (
          <div key={i} style={{position: 'absolute', left: 0, right: 0, top: y, height: ROW_H, transform: `translateY(-50%) scaleY(${sy})`}}>
            <div style={{position: 'absolute', inset: '8px 0', background: C.ink, transform: `scaleY(${band})`}} />
            <div style={{
              position: 'absolute', top: 0, left: x, whiteSpace: 'nowrap', fontSize: 150, lineHeight: `${ROW_H}px`, letterSpacing: '-0.035em',
              fontWeight: weight,
              color: band > 0.35 ? '#fff' : r.outline ? '#D2D2D2' : C.ink,
            }}>
              {r.t.repeat(5)}
            </div>
          </div>
        );
      })}

      {/* ================= Part 4/5: the line ================= */}
      {b >= 13.1 && (
        <div style={{
          position: 'absolute', left: 960, top: lineY + lineJit, width: lineW, height: lineH, borderRadius: 10, background: C.ink,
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
