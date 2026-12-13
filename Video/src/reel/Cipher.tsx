import React from 'react';
import {AbsoluteFill, random} from 'remotion';
import {noise2D} from '@remotion/noise';
import {BlurWhen} from '../mainvid/Open';
import {BEAT, C, CX, CY, E, EX, FONT, MONO, clamp01, glyph, hit, lerp, shake, tb, useBeat} from './core';
import {QRView, QR_CELLS, QR_MOD, QR_Y} from './Grid';

/* ================================================================== *
 * 05 / CIPHER (vertical) — QR → particles → a two-row dot-matrix
 * pairing code; venetian blinds; cipher rain; in-place encryption;
 * lock snap with camera shake; 2×2 odometer stats.
 * ================================================================== */

const FONT5x7: Record<string, string[]> = {
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
};
const CODE = ['482', '917'];
const PITCH = 40;
const DOT = 30;
const DOTS = (() => {
  const out: {x: number; y: number}[] = [];
  const dw = 5 * PITCH; const gap = 56; const rowGap = 110;
  const rowW = 3 * dw + 2 * gap;
  const dh = 7 * PITCH;
  const top = CY - (2 * dh + rowGap) / 2;
  CODE.forEach((digits, ri) => {
    let x0 = CX - rowW / 2;
    const y0 = top + ri * (dh + rowGap);
    digits.split('').forEach((d) => {
      FONT5x7[d].forEach((row, r) => row.split('').forEach((on, c) => {
        if (on === '1') out.push({x: x0 + c * PITCH + PITCH / 2, y: y0 + r * PITCH + PITCH / 2});
      }));
      x0 += dw + gap;
    });
  });
  return out;
})();
const ORDER = QR_CELLS.map((_, i) => i).sort((a, b) => random('o' + a) - random('o' + b));
const TARGET = new Map<number, number>();
ORDER.slice(0, DOTS.length).forEach((pi, di) => TARGET.set(pi, di));

const PLAIN = 'rayclip.app/download';
const CIPH = 'Qm9sL3J2eE1rZlcy7xZ2';
const COLS = 19;
const ROWS = 52;

const Rain: React.FC<{b: number; f: number; freeze: number}> = ({b, f, freeze}) => {
  const tt = lerp(b, 9.05, freeze);
  return (
    <>
      {new Array(COLS).fill(0).map((_, c) => {
        const speed = 7 + random('sp' + c) * 9; // rows per beat
        const len = 10 + Math.floor(random('ln' + c) * 14);
        const head = ((tt - 6.2) * speed + random('of' + c) * 40) % (ROWS + 10);
        return (
          <div key={c} style={{position: 'absolute', left: 22 + c * 56, top: 0, fontFamily: MONO, fontSize: 30, lineHeight: '38px', fontWeight: 500}}>
            {new Array(ROWS).fill(0).map((__, r) => {
              const d = head - r;
              if (d < 0 || d > len) return <div key={r} style={{height: 38}} />;
              const k = 1 - d / len;
              return <div key={r} style={{height: 38, color: '#fff', opacity: (d < 1 ? 1 : k * 0.55) * (1 - freeze * 0.75)}}>{glyph(`r${c}-${r}`, Math.floor((f * (1 - freeze)) / 4))}</div>;
            })}
          </div>
        );
      })}
    </>
  );
};

const Roll: React.FC<{value: string; start: number; f: number; size: number}> = ({value, start, f, size}) => (
  <div style={{display: 'flex', fontSize: size, lineHeight: 1, height: size, overflow: 'hidden', fontWeight: 700, letterSpacing: '-0.04em'}}>
    {value.split('').map((d, i) => {
      const b = f / BEAT;
      const s0 = start + i * 0.1;
      const land = s0 + 1.0;
      const idx = (20 + Number(d)) * EX.expoOut(clamp01((b - s0) / 1.0)) - hit(b, land, 0.22, 0.12, 0.05);
      return (
        <div key={i} style={{transform: `translateY(${-idx * size}px)`}}>
          {new Array(31).fill(0).map((_, k) => <div key={k} style={{height: size, textAlign: 'center', width: size * 0.58}}>{k % 10}</div>)}
        </div>
      );
    })}
  </div>
);

const STATS = [
  {v: '256', l: 'BIT AES-GCM'},
  {v: '0', l: 'ACCOUNTS'},
  {v: '120', l: 'SEC PAIRING'},
  {v: '25', l: 'FILES PER DROP'},
];

const LOCK_Y = 700;
const BOX_Y = 980;

const CipherInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;
  const scan = tb(b, 0.05, 0.85, 0, 1, E.inOut);
  const boom = tb(b, 0.9, 2.6, 0, 1, EX.expoOut);
  const blinds = (i: number) => tb(b, 5.6 + i * 0.03, 6.1 + i * 0.03, 0, 1, EX.expoOut);
  const dark = b > 6.3;

  const enc = tb(b, 7.2, 8.3, 0, 1, (t) => t);
  const lineIn = tb(b, 6.7, 7.1);
  const lockDrop = tb(b, 8.6, 9.0, -700, 0, E.in);
  const lockSq = hit(b, 9.0, 0.16, 0.12, 0.05);
  const shackle = tb(b, 9.02, 9.14, 0, 1, E.in);
  const freeze = tb(b, 9.0, 9.4);
  const secOut = tb(b, 9.5, 9.95, 0, 1, EX.expoIn);
  const statsOut = tb(b, 11.5, 11.95, 0, 1, EX.expoIn);

  return (
    <AbsoluteFill style={{background: dark ? '#000' : C.bg, overflow: 'hidden', fontFamily: FONT}}>
      {!dark && (
        <>
          {b < 0.9 && <QRView scan={scan} />}
          {b >= 0.9 && (
            <div style={{position: 'absolute', left: 0, right: 0, top: QR_Y - 130, textAlign: 'center', fontFamily: FONT, fontSize: 64, fontWeight: 600, letterSpacing: '-0.03em', color: C.ink, opacity: 1 - tb(b, 0.9, 1.3), transform: `translateY(${-tb(b, 0.9, 1.3) * 40}px)`}}>
              Scan to pair.
            </div>
          )}
          {b >= 0.9 && (
            <AbsoluteFill>
              {QR_CELLS.map((p, i) => {
                const ang = Math.atan2(p.y - CY, p.x - CX) + noise2D('a', i * 0.3, 0) * 0.9;
                const dist = 300 + random('d' + i) * 800;
                const sx = p.x + Math.cos(ang) * dist * boom;
                const sy = p.y + Math.sin(ang) * dist * boom * 1.3 + noise2D('y', i, b) * 20 * boom;
                const ti = TARGET.get(i);
                let x = sx; let y = sy; let size = lerp(QR_MOD, 16, boom); let op = 1; let rot = boom * (random('r' + i) - 0.5) * 540;
                if (ti !== undefined) {
                  const st = 2.4 + random('s' + i) * 0.7;
                  const g = tb(b, st, st + 1.2, 0, 1, E.inOut);
                  const t = DOTS[ti];
                  x = lerp(sx, t.x, g); y = lerp(sy, t.y, g) - Math.sin(Math.PI * g) * 110;
                  size = lerp(size, DOT, g); rot = lerp(rot, 0, g);
                  size *= 1 + hit(b, 5, 0.35, 0.12, 0.06);
                } else {
                  const fall = tb(b, 2.4, 4.2, 0, 1, E.in);
                  y += fall * 1500; op = 1 - tb(b, 2.6, 4.0);
                }
                const round = ti !== undefined ? tb(b, 2.6, 3.6) : boom;
                return <div key={i} style={{position: 'absolute', left: x, top: y, width: size, height: size, transform: `translate(-50%, -50%) rotate(${rot}deg)`, background: C.ink, borderRadius: `${round * 50}%`, opacity: op}} />;
              })}
            </AbsoluteFill>
          )}
          <div style={{position: 'absolute', left: 0, right: 0, top: 470, textAlign: 'center', fontFamily: MONO, fontSize: 24, lineHeight: 1.7, letterSpacing: '0.16em', color: C.muted2, opacity: tb(b, 4.0, 4.5)}}>
            PAIR ONCE · 6 DIGITS<br />120 SECONDS · ONE-TIME
          </div>
          <div style={{position: 'absolute', left: 0, right: 0, top: 1420, textAlign: 'center', fontFamily: MONO, fontSize: 21, letterSpacing: '0.14em', color: C.muted2, opacity: tb(b, 1.0, 1.4) * (1 - tb(b, 3.6, 4.0))}}>
            {QR_CELLS.length} PARTICLES · {DOTS.length} FIND A HOME
          </div>
        </>
      )}
      {/* venetian blinds */}
      {b > 5.55 && b < 6.4 && new Array(16).fill(0).map((_, i) => (
        <div key={i} style={{position: 'absolute', left: 0, right: 0, top: i * 120, height: 120, background: '#000', transform: `scaleY(${blinds(i)})`, transformOrigin: 'top'}} />
      ))}

      {dark && (
        <AbsoluteFill style={{transform: shake(b, [9.0], 16)}}>
          {b < 10 && <AbsoluteFill style={{opacity: 1 - secOut}}><Rain b={b} f={f} freeze={freeze} /></AbsoluteFill>}
          {b < 10 && (
            <AbsoluteFill style={{opacity: 1 - secOut, transform: `translateY(${-secOut * 140}px)`}}>
              <div style={{position: 'absolute', left: 0, right: 0, top: BOX_Y, display: 'flex', justifyContent: 'center'}}>
                <div style={{background: '#000', padding: '24px 40px', border: '2px solid rgba(255,255,255,0.9)', borderRadius: 18, fontFamily: MONO, fontSize: 62, fontWeight: 600, color: '#fff', opacity: lineIn, transform: `scale(${0.9 + lineIn * 0.1})`}}>
                  {PLAIN.split('').map((ch, i) => {
                    const at = i / PLAIN.length * 0.7 + random('e' + i) * 0.3;
                    const done = enc > at + 0.12;
                    const flick = enc > at && !done;
                    return <span key={i}>{done ? CIPH[i] : flick ? glyph('fk' + i, Math.floor(f / 2)) : ch}</span>;
                  })}
                </div>
              </div>
              <div style={{position: 'absolute', left: 0, right: 0, top: BOX_Y + 160, textAlign: 'center', fontFamily: MONO, fontSize: 24, letterSpacing: '0.16em', color: 'rgba(255,255,255,0.6)', opacity: tb(b, 7.3, 7.7)}}>
                {enc < 0.6 ? 'ON YOUR MAC' : 'WHAT THE RELAY SEES'}
              </div>
              {b > 8.6 && (
                <div style={{position: 'absolute', left: CX, top: LOCK_Y + lockDrop, width: 240, height: 290, transform: 'translate(-50%, -50%)'}}>
                  <svg width={240} height={160} viewBox="0 0 180 120" style={{position: 'absolute', left: 0, top: -18, transform: `translateY(${(1 - shackle) * -54}px)`}}>
                    <path d="M42 120 V66 a48 48 0 0 1 96 0 V120" fill="none" stroke="#fff" strokeWidth={20} strokeLinecap="round" />
                  </svg>
                  <div style={{position: 'absolute', left: 0, bottom: 0, width: 240, height: 186, borderRadius: 36, background: '#fff', transform: `scale(${1 + lockSq}, ${1 - lockSq})`, transformOrigin: 'center bottom', display: 'grid', placeItems: 'center'}}>
                    <div style={{width: 32, height: 64, position: 'relative'}}>
                      <div style={{position: 'absolute', left: 0, top: 0, width: 32, height: 32, borderRadius: 16, background: '#000'}} />
                      <div style={{position: 'absolute', left: 11, top: 22, width: 10, height: 40, borderRadius: 5, background: '#000'}} />
                    </div>
                  </div>
                </div>
              )}
              {b > 9.0 && b < 10 && (
                <div style={{position: 'absolute', left: CX, top: LOCK_Y + 30, width: 260, height: 260, borderRadius: '50%', border: '3px solid #fff', transform: `translate(-50%, -50%) scale(${1 + tb(b, 9, 9.9) * 5})`, opacity: 0.6 * (1 - tb(b, 9, 9.9))}} />
              )}
            </AbsoluteFill>
          )}
          {b > 9.6 && (
            <AbsoluteFill style={{justifyContent: 'center', alignItems: 'center', opacity: 1 - statsOut, transform: `translateY(${-statsOut * 100}px)`}}>
              <div style={{display: 'grid', gridTemplateColumns: '400px 400px', columnGap: 60, rowGap: 110, color: '#fff'}}>
                {STATS.map((s, i) => {
                  const st = 9.6 + i * 0.15;
                  const inP = tb(b, st, st + 0.5, 0, 1, EX.expoOut);
                  return (
                    <div key={s.l} style={{opacity: inP, transform: `translateY(${(1 - inP) * 60}px)`}}>
                      <Roll value={s.v} start={st} f={f} size={200} />
                      <div style={{height: 4, background: '#fff', marginTop: 28, transform: `scaleX(${tb(b, st + 0.4, st + 1.0, 0, 1, EX.expoOut)})`, transformOrigin: 'left'}} />
                      <div style={{fontFamily: MONO, fontSize: 24, letterSpacing: '0.14em', color: 'rgba(255,255,255,0.6)', marginTop: 20, whiteSpace: 'nowrap'}}>{s.l}</div>
                    </div>
                  );
                })}
              </div>
            </AbsoluteFill>
          )}
        </AbsoluteFill>
      )}
    </AbsoluteFill>
  );
};

export const CipherSection: React.FC = () => {
  const b = useBeat();
  const fast = (b > 0.9 && b < 1.6) || (b > 5.55 && b < 6.2) || (b > 8.6 && b < 9.05) || (b > 9.5 && b < 9.95);
  return <BlurWhen on={fast} samples={6}><CipherInner /></BlurWhen>;
};
