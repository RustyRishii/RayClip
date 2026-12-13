import React from 'react';
import {AbsoluteFill, random} from 'remotion';
import {BlurWhen} from '../mainvid/Open';
import {Annot, BEAT, C, CX, CY, E, EX, FONT, H, MONO, W, clamp01, hit, lerp, physics, shake, tb, useBeat} from './core';
import {AppIcon, Paperclip, Photo} from '../motion/lib';
import {NOTCH_REST, ScreenRest} from './Camera';

/* ================================================================== *
 * 04 / GRID (vertical) — the close-up turns out to be one tile of a
 * living 3×4 wall of portrait screens. Pull back onto a tilted plane,
 * diagonal cascade flip, then push into the QR tile.
 * ================================================================== */

/* ---------------- QR (shared with 05 / CIPHER) ---------------- */
export const QR_N = 25;
export const QR_MOD = 34;
export const QR_X = CX - (QR_N * QR_MOD) / 2;
export const QR_Y = CY - (QR_N * QR_MOD) / 2;
const inBox = (r: number, c: number, r0: number, c0: number, n: number) => r >= r0 && r < r0 + n && c >= c0 && c < c0 + n;
export const QR: boolean[][] = Array.from({length: QR_N}, (_, r) => Array.from({length: QR_N}, (_, c) => {
  for (const [r0, c0] of [[0, 0], [0, 18], [18, 0]]) {
    if (inBox(r, c, r0, c0, 7)) return Math.max(Math.abs(r - r0 - 3), Math.abs(c - c0 - 3)) !== 2;
    if (inBox(r, c, r0 - 1, c0 - 1, 9)) return false;
  }
  if (inBox(r, c, 16, 16, 5)) return Math.max(Math.abs(r - 18), Math.abs(c - 18)) !== 1;
  if (inBox(r, c, 10, 10, 5)) return false; // logo
  if (r === 6) return c % 2 === 0;
  if (c === 6) return r % 2 === 0;
  return random(`qr${r}-${c}`) > 0.5;
}));
export const QR_CELLS = QR.flatMap((row, r) => row.map((on, c) => ({on, r, c}))).filter((m) => m.on)
  .map((m) => ({x: QR_X + m.c * QR_MOD + QR_MOD / 2, y: QR_Y + m.r * QR_MOD + QR_MOD / 2}));

export const QRView: React.FC<{scan?: number; logo?: number; caption?: number}> = ({scan = -1, logo = 1, caption = 1}) => (
  <AbsoluteFill style={{background: C.bg}}>
    <svg width={W} height={H} style={{position: 'absolute', inset: 0}}>
      {QR_CELLS.map((p, i) => <rect key={i} x={p.x - QR_MOD / 2} y={p.y - QR_MOD / 2} width={QR_MOD + 0.5} height={QR_MOD + 0.5} fill={C.ink} />)}
    </svg>
    <div style={{position: 'absolute', left: CX, top: CY, transform: `translate(-50%, -50%) scale(${logo})`, padding: 10, background: C.bg, borderRadius: 42}}>
      <AppIcon size={146} />
    </div>
    <div style={{position: 'absolute', left: 0, right: 0, top: QR_Y - 130, textAlign: 'center', fontFamily: FONT, fontSize: 64, fontWeight: 600, letterSpacing: '-0.03em', color: C.ink, opacity: caption}}>
      Scan to pair.
    </div>
    {scan >= 0 && scan <= 1 && (
      <div style={{position: 'absolute', left: QR_X - 40, width: QR_N * QR_MOD + 80, top: QR_Y + scan * QR_N * QR_MOD, height: 5, background: C.ink, boxShadow: '0 0 30px 8px rgba(23,23,23,0.25)'}} />
    )}
  </AbsoluteFill>
);

/* ---------------- Tiles (each a full 1080×1920 frame) ---------------- */
const Full: React.FC<{bg?: string; children?: React.ReactNode}> = ({bg = C.bg, children}) => (
  <AbsoluteFill style={{background: bg, justifyContent: 'center', alignItems: 'center', fontFamily: FONT}}>{children}</AbsoluteFill>
);
const beatPulse = (b: number, decay = 0.12) => Math.exp(-(b - Math.floor(b)) / decay);
const CIPH = 'Qm9sL3J2eE1rZlcy7xZ2';

const TILES: ((b: number) => React.ReactNode)[] = [
  (b) => <Full bg="#000"><Paperclip size={760} draw={E.inOut(clamp01((b % 2) / 1.5))} width={6.4} /></Full>,
  (b) => (
    <Full>
      <div style={{display: 'flex', flexDirection: 'column', alignItems: 'center', lineHeight: 0.9}}>
        {['Co', 'py'].map((s, i) => <span key={s} style={{fontSize: 500, letterSpacing: '-0.05em', color: C.ink, fontWeight: 350 + 550 * (0.5 + 0.5 * Math.sin(b * Math.PI + i * 0.6))}}>{s}</span>)}
      </div>
    </Full>
  ),
  (b) => {
    const p = [beatPulse(b), beatPulse(b - 0.25)];
    return (
      <Full bg={C.appBg}>
        <div style={{display: 'flex', flexDirection: 'column', gap: 70}}>
          {['⌘', 'C'].map((k, i) => (
            <div key={k} style={{width: 460, height: 460, borderRadius: 84, background: C.white, border: `4px solid ${C.line}`, boxShadow: `0 ${40 - p[i] * 36}px 0 ${C.line}`, transform: `translateY(${p[i] * 36}px)`, display: 'grid', placeItems: 'center', fontSize: 230, fontWeight: 600, color: C.ink}}>{k}</div>
          ))}
        </div>
      </Full>
    );
  },
  (b) => {
    const v = (b * 0.09) % 1;
    return (
      <Full bg="#000">
        <div style={{width: 820, height: 820, borderRadius: 410, background: `conic-gradient(#fff ${v * 360}deg, #222 0)`, display: 'grid', placeItems: 'center'}}>
          <div style={{width: 670, height: 670, borderRadius: 335, background: '#000', display: 'grid', placeItems: 'center', color: '#fff', fontFamily: MONO, fontSize: 220, fontWeight: 600}}>{Math.round(v * 100)}</div>
        </div>
      </Full>
    );
  },
  (b) => (
    <Full bg="#000">
      <div style={{fontFamily: MONO, fontSize: 210, lineHeight: 1.15, color: '#fff', fontWeight: 600, display: 'flex', flexDirection: 'column'}}>
        {[0, 1, 2, 3].map((r) => (
          <div key={r}>
            {CIPH.slice(r * 5, r * 5 + 5).split('').map((ch, j) => {
              const i = r * 5 + j;
              return <span key={i} style={{opacity: random(`c${i}-${Math.floor(b * 6)}`) > 0.2 ? 1 : 0.25}}>{random(`c${i}-${Math.floor(b * 4)}`) > 0.7 ? 'x0Z/+'[i % 5] : ch}</span>;
            })}
          </div>
        ))}
      </div>
    </Full>
  ),
  () => <ScreenRest />,
  (b) => {
    const p = physics((b % 2) * BEAT, 0, 12, 170) * (1 - tb(b % 2, 1.4, 1.9, 0, 1, E.inOut));
    return (
      <ScreenRest notchW={NOTCH_REST.w + (1000 - NOTCH_REST.w) * p} notchH={NOTCH_REST.h + (300 - NOTCH_REST.h) * p}>
        <div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', gap: 36, padding: '30px 64px 0', opacity: clamp01(p * 2 - 0.8)}}>
          <div style={{width: 140, height: 140, borderRadius: 34, background: '#262626', display: 'grid', placeItems: 'center', flex: 'none'}}><Paperclip size={108} width={8} /></div>
          <div style={{fontSize: 64, fontWeight: 600, whiteSpace: 'nowrap'}}>Meet at 7:30 pm</div>
        </div>
      </ScreenRest>
    );
  },
  (b) => {
    const p = beatPulse(b, 0.1);
    const r = (b % 1);
    return (
      <Full bg={C.appBg}>
        <div style={{position: 'absolute', width: 380, height: 380, borderRadius: '50%', border: `10px solid ${C.ink}`, transform: `scale(${1 + r * 1.8})`, opacity: 0.4 * (1 - r)}} />
        <div style={{width: 380, height: 380, borderRadius: 190, background: C.ink, display: 'grid', placeItems: 'center', transform: `scale(${1 - p * 0.12}, ${1 - p * 0.2})`}}>
          <svg width={170} height={170} viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round"><path d="M12 19V5M5 12l7-7 7 7" /></svg>
        </div>
      </Full>
    );
  },
  (b) => {
    const p = E.inOut(clamp01((b % 4) / 3.4));
    return (
      <Full bg="#000">
        <div style={{width: 860, color: '#fff'}}>
          <div style={{fontSize: 120, fontWeight: 600, letterSpacing: '-0.03em'}}>Brand-kit.zip</div>
          <div style={{fontFamily: MONO, fontSize: 260, fontWeight: 600, marginTop: 30, letterSpacing: '-0.04em'}}>{Math.round(p * 100)}%</div>
          <div style={{height: 70, borderRadius: 35, background: '#222', marginTop: 50, overflow: 'hidden'}}><div style={{width: `${p * 100}%`, height: '100%', background: '#fff', borderRadius: 35}} /></div>
        </div>
      </Full>
    );
  },
  (b) => {
    const t = b % 2;
    const sh = tb(t, 0.2, 0.34, 0, 1, E.in) * (1 - tb(t, 1.5, 1.8));
    const sq = hit(t, 0.34, 0.1, 0.12, 0.05);
    return (
      <Full>
        <div style={{position: 'relative', width: 560, height: 700}}>
          <svg width={560} height={400} viewBox="0 0 180 120" style={{position: 'absolute', left: 0, top: -40, transform: `translateY(${(1 - sh) * -120}px)`}}>
            <path d="M42 120 V66 a48 48 0 0 1 96 0 V120" fill="none" stroke={C.ink} strokeWidth={20} strokeLinecap="round" />
          </svg>
          <div style={{position: 'absolute', left: 0, bottom: 0, width: 560, height: 440, borderRadius: 84, background: C.ink, transform: `scale(${1 + sq}, ${1 - sq})`, transformOrigin: 'center bottom'}} />
        </div>
      </Full>
    );
  },
  () => <QRView />,
  (b) => {
    const fl = Math.exp(-(b % 2) / 0.12);
    return (
      <AbsoluteFill>
        <Photo />
        <AbsoluteFill style={{background: '#fff', opacity: fl * 0.9}} />
      </AbsoluteFill>
    );
  },
];
const BACKS = ['CLIP', 'COPY', '⌘C', '82%', 'E2EE', 'MAC', 'NOTCH', 'TAP', '25×', 'AES', 'PAIR', 'SHOT'];

/* ---------------- Plane (3 columns × 4 rows) ---------------- */
const COLS = 3;
const TS = 0.2;
const TW = W * TS; const TH = H * TS; const G = 20;
const tc = (i: number) => ({x: ((i % COLS) - 1) * (TW + G), y: (Math.floor(i / COLS) - 1.5) * (TH + G)});
const S_FULL = 1 / TS;
const S_REST = 1.12;
const START = 5; // the ScreenRest tile we arrive on
const QR_TILE = 10;

const GridInner: React.FC = () => {
  const b = useBeat();
  const f = b * BEAT;
  const p1 = tb(b, 0.2, 2.4, 0, 1, E.inOut);
  const antic = tb(b, 8.6, 9.2, 0, 1, E.out);
  const p2 = tb(b, 9.2, 11.3, 0, 1, EX.whip);
  const drift = tb(b, 2.4, 9.2, 0, 1, (t) => t);

  let logS = lerp(Math.log(S_FULL), Math.log(S_REST), p1) + Math.log(1 - 0.03 * drift - 0.07 * antic * (1 - p2));
  logS = lerp(logS, Math.log(S_FULL), p2);
  const S = Math.exp(logS);
  const t0 = tc(START); const t1 = tc(QR_TILE);
  const tilt = p1 * (1 - p2);
  const rx = 22 * tilt;
  const rz = (-8 + drift * 3) * tilt;
  const tx = lerp(lerp(t0.x, Math.sin(drift * Math.PI) * 40, p1), t1.x, p2);
  const ty = lerp(lerp(t0.y, -drift * 40, p1), t1.y, p2);

  return (
    <AbsoluteFill style={{background: C.appBg, overflow: 'hidden'}}>
      <AbsoluteFill style={{perspective: 2600, transform: shake(b, [4.2, 6.4], 7)}}>
        <div style={{
          position: 'absolute', left: CX, top: CY, width: 0, height: 0, transformStyle: 'preserve-3d',
          transform: `rotateX(${rx}deg) rotateZ(${rz}deg) scale(${S}) translate(${-tx}px, ${-ty}px)`,
        }}>
          {TILES.map((render, i) => {
            const p = tc(i);
            const r = Math.floor(i / COLS); const c = i % COLS;
            const d = (r + c) * 0.1;
            const flip = physics(f, (4 + d) * BEAT, 12, 130) - physics(f, (6.2 + d) * BEAT, 12, 130);
            const lift = Math.sin(Math.PI * clamp01(flip)) * 60;
            return (
              <div key={i} style={{
                position: 'absolute', left: p.x - TW / 2, top: p.y - TH / 2, width: TW, height: TH, transformStyle: 'preserve-3d',
                transform: `translateZ(${lift}px) rotateY(${flip * 180}deg)`,
              }}>
                <div style={{position: 'absolute', inset: 0, overflow: 'hidden', borderRadius: 8 * (1 - p2 * (i === QR_TILE ? 1 : 0)), backfaceVisibility: 'hidden', boxShadow: '0 10px 30px rgba(0,0,0,0.12)'}}>
                  <div style={{position: 'absolute', left: 0, top: 0, width: W, height: H, transform: `scale(${TS})`, transformOrigin: '0 0'}}>
                    {render(b)}
                  </div>
                </div>
                <div style={{position: 'absolute', inset: 0, borderRadius: 8, background: i % 2 ? '#000' : C.ink, transform: 'rotateY(180deg)', backfaceVisibility: 'hidden', display: 'grid', placeItems: 'center', fontFamily: FONT, fontWeight: 800, fontSize: 64, letterSpacing: '-0.04em', color: '#fff'}}>
                  {BACKS[i]}
                </div>
              </div>
            );
          })}
        </div>
      </AbsoluteFill>
      <Annot text="12 LIVE TILES · ONE CAMERA" show={tb(b, 2.2, 2.7) * (1 - tb(b, 3.8, 4.1))} style={{left: 90, top: 250}} />
      <Annot text="CASCADE FLIP · 100MS STAGGER" show={tb(b, 4.1, 4.5) * (1 - tb(b, 7.4, 7.8))} style={{left: 90, top: 250}} />
      <Annot text="ANTICIPATE · PUSH IN · QUINT" show={tb(b, 8.7, 9.1) * (1 - tb(b, 10.4, 10.8))} style={{left: 90, top: 250}} />
    </AbsoluteFill>
  );
};

export const GridSection: React.FC = () => {
  const b = useBeat();
  const fast = (b > 0.3 && b < 1.8) || (b > 9.5 && b < 11.2);
  return <BlurWhen on={fast} samples={6}><GridInner /></BlurWhen>;
};
