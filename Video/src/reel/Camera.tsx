import React from 'react';
import {AbsoluteFill, random} from 'remotion';
import {BlurWhen} from '../mainvid/Open';
import {
  Annot, BEAT, C, Cam, E, EX, FONT, MONO, STAGE, V3, camTransform, depth, glyph, hit, lerp, physics, project, rotX, rotY, tb, useBeat,
} from './core';
import {Paperclip, Photo} from '../motion/lib';

/* ================================================================== *
 * 03 / CAMERA (vertical) — the CSS-3D laptop sits at the top of the
 * frame with the phone standing in front of it. Same virtual camera
 * choreography as the 16:9 reel, re-solved for portrait, so the final
 * whip lands pixel-exact on the portrait close-up of the notch.
 * ================================================================== */

type KF = [number, number, ((t: number) => number)?][];
const key = (c: number, kf: KF) => {
  if (c <= kf[0][0]) return kf[0][1];
  for (let i = 0; i < kf.length - 1; i++) {
    const [t0, v0] = kf[i];
    const [t1, v1, ease] = kf[i + 1];
    if (c <= t1) return lerp(v0, v1, (ease ?? E.inOut)((c - t0) / (t1 - t0)));
  }
  return kf[kf.length - 1][1];
};

const WH = EX.whip;
/* Poses: closed top-down → wide two-shot → phone → whip onto the lid.
 * The last key is solved so lid inner-screen (ix, iy) lands on
 * (540 + (ix − 418)·K, (iy + OFF)·K) — the ScreenRest close-up. */
const CAM = {
  x: [[0, 0], [2.6, 0], [4.6, 70], [10, 70], [11.5, 115], [12.45, 115], [13.5, 0, WH]] as KF,
  y: [[0, -40], [4.6, 0], [10, 0], [11.5, 95], [12.45, 95], [13.5, 249.5, WH]] as KF,
  z: [[0, 250], [0.3, 250], [4.6, -560], [10, -560], [11.5, 120], [12.45, 120], [13.5, 1973, WH]] as KF,
  rx: [[0, -62], [0.3, -62], [3.6, -28], [10, -28], [11.5, -6], [12.45, -6], [13.5, -10, WH]] as KF,
  ry: [[0, 0], [2.6, 0], [4.6, 12], [6.3, 6], [10, 6], [11.5, -20], [12.45, -20], [13.5, 0, WH]] as KF,
};
const camAt = (c: number): Cam => ({x: key(c, CAM.x), y: key(c, CAM.y), z: key(c, CAM.z), rx: key(c, CAM.rx), ry: key(c, CAM.ry)});

const LAP = {x: 0, y: 0, z: -180};
const LID_W = 860; const LID_H = 540;
const lidAngle = (f: number) => -90 + 100 * physics(f, 0.55 * BEAT, 7, 70, 1.3);
const lidToWorld = (u: number, v: number, phi: number): V3 => {
  const q = rotX({x: u - LID_W / 2, y: v - LID_H, z: 0}, phi);
  return {x: q.x + LAP.x, y: q.y + LAP.y, z: q.z - 290 + LAP.z};
};

const PH_W = 330; const PH_H = 680;
const PH_REST = {x: 130, y: 0, z: 700, ry: -12};
const phonePose = (c: number) => {
  const t = tb(c, 2.0, 4.0, 0, 1, EX.expoOut);
  return {
    x: lerp(1300, PH_REST.x, t), y: lerp(-900, PH_REST.y, t), z: lerp(-2900, PH_REST.z, t),
    ry: lerp(-372, PH_REST.ry, t), rx: lerp(34, 0, t), bump: hit(c, 4.0, 0.06, 0.14, 0.06) + hit(c, 9.4, 0.035, 0.14, 0.06),
  };
};
const phoneToWorld = (u: number, v: number, c: number): V3 => {
  const p = phonePose(c);
  let q: V3 = {x: u - PH_W / 2, y: v - PH_H, z: 0};
  q = rotX(q, p.rx);
  q = rotY(q, p.ry);
  return {x: q.x + p.x, y: q.y + p.y, z: q.z + p.z};
};

/* ---- Lid screen layout (inner-screen px; the bezel is 12px) ---- */
const BEZ = 12;
const IN_W = LID_W - BEZ * 2; // 836
const WIN = {x: 262, y: 100, w: 312, h: 280};
const ROW = {x: 28, y: 120, h: 44};
const TEXT = 'rayclip.app/download';
const ADV = 12.32; // Geist Mono @22px, −0.02em
const LID_TEXT = {u: BEZ + WIN.x + ROW.x, v: BEZ + WIN.y + ROW.y + ROW.h / 2, adv: ADV, size: 22};
const PH_TEXT = {u: 12 + 30, v: 12 + 318, adv: 12.4, size: 22};
const FLY = {start: 6.35, stagger: 0.07, dur: 1.55};

/** The closed lid's front edge in the first frame — section 02 ends its line here. */
const START_CAM = camAt(0);
const edgeL = project(lidToWorld(0, 0, -90), START_CAM);
const edgeR = project(lidToWorld(LID_W, 0, -90), START_CAM);
export const LINE_END = {y: (edgeL.y + edgeR.y) / 2, w: edgeR.x - edgeL.x, h: 16};

/* ---------------------------------------------------------------- */

const Keyboard: React.FC<{flash: number[]}> = ({flash}) => {
  const rows = [14, 14, 13, 12, 10];
  return (
    <div style={{position: 'absolute', left: 88, top: 48, width: 724, display: 'flex', flexDirection: 'column', gap: 9}}>
      {rows.map((n, r) => (
        <div key={r} style={{display: 'flex', gap: 9, justifyContent: 'center'}}>
          {new Array(n).fill(0).map((_, i) => {
            const id = r * 20 + i;
            const fl = id === 83 ? flash[0] : id === 64 ? flash[1] : 0;
            return <div key={i} style={{width: r === 4 && i === 5 ? 230 : 44, height: 40, borderRadius: 7, background: fl > 0.01 ? `rgba(255,255,255,${0.2 + fl * 0.8})` : '#0E0E0E', boxShadow: fl > 0.01 ? `0 0 ${24 * fl}px rgba(255,255,255,${fl})` : 'inset 0 -2px 0 #000'}} />;
          })}
        </div>
      ))}
    </div>
  );
};

const LidScreen: React.FC<{c: number; f: number}> = ({c, f}) => {
  const typed = Math.floor(tb(c, 4.25, 5.6, 0, TEXT.length, (t) => t));
  const sel = tb(c, 5.72, 6.0, 0, 1, E.inOut);
  const caret = c > 4.1 && c < 5.8 && Math.floor(f / 16) % 2 === 0;
  return (
    <div style={{position: 'absolute', inset: 0, background: C.ink, borderRadius: 22, padding: BEZ, backfaceVisibility: 'hidden'}}>
      <div style={{position: 'relative', width: '100%', height: '100%', borderRadius: 12, background: C.appBg, overflow: 'hidden'}}>
        <div style={{position: 'absolute', left: 0, right: 0, top: 0, height: 26, background: 'rgba(255,255,255,0.7)', display: 'flex', alignItems: 'center', padding: '0 16px', gap: 16, fontFamily: FONT, fontSize: 12, fontWeight: 600, color: C.ink}}>
          <span>Notes</span><span style={{opacity: 0.5}}>File</span><span style={{opacity: 0.5}}>Edit</span><span style={{marginLeft: 'auto', fontFamily: MONO, opacity: 0.6}}>9:41</span>
        </div>
        <div style={{position: 'absolute', left: WIN.x, top: WIN.y, width: WIN.w, height: WIN.h, background: C.white, borderRadius: 14, border: `1px solid ${C.divider}`, boxShadow: '0 16px 40px rgba(0,0,0,0.07)'}}>
          <div style={{display: 'flex', gap: 8, padding: '16px 18px'}}>{[0, 1, 2].map((i) => <i key={i} style={{width: 12, height: 12, borderRadius: 6, background: '#D9D9D9'}} />)}</div>
          <div style={{position: 'absolute', left: ROW.x, top: 64, width: 170, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
          <div style={{position: 'absolute', left: ROW.x, top: ROW.y, height: ROW.h, display: 'flex', alignItems: 'center'}}>
            <div style={{position: 'absolute', left: -5, top: 6, bottom: 6, width: `${sel * (TEXT.length * ADV + 10)}px`, background: 'rgba(23,23,23,0.13)', borderRadius: 5}} />
            <span style={{position: 'relative', fontFamily: MONO, fontSize: LID_TEXT.size, fontWeight: 600, color: C.ink, letterSpacing: '-0.02em', whiteSpace: 'pre'}}>{TEXT.slice(0, typed)}</span>
            {caret && <span style={{position: 'relative', width: 2, height: 26, background: C.ink, marginLeft: 2}} />}
          </div>
          <div style={{position: 'absolute', left: ROW.x, top: 192, width: 250, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
          <div style={{position: 'absolute', left: ROW.x, top: 220, width: 190, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
        </div>
        {/* notch */}
        <div style={{position: 'absolute', left: '50%', top: 0, width: 150, height: 30, transform: 'translateX(-50%)', background: '#000', borderRadius: '0 0 14px 14px'}} />
      </div>
    </div>
  );
};

const PhoneBody: React.FC<{c: number; f: number}> = ({c, f}) => {
  const landed = TEXT.split('').filter((_, i) => c >= FLY.start + i * FLY.stagger + FLY.dur).length;
  const toast = physics(f, 9.4 * BEAT, 13, 190) * (1 - tb(c, 11.6, 11.9));
  const bubble = physics(f, 10.6 * BEAT, 10, 200);
  const press = tb(c, 11.9, 12.0) * (1 - tb(c, 12.03, 12.25, 0, 1, E.brand));
  return (
    <div style={{position: 'absolute', left: 0, top: 0, width: PH_W, height: PH_H, transform: `translate(-${PH_W / 2}px, -${PH_H}px)`, transformStyle: 'preserve-3d'}}>
      <div style={{position: 'absolute', inset: 0, borderRadius: 54, background: '#0B0B0B', transform: 'translateZ(-16px)'}} />
      <div style={{position: 'absolute', inset: 0, borderRadius: 54, background: 'linear-gradient(160deg, #2A2A2A, #111 70%)', transform: 'translateZ(-17px) rotateY(180deg)', backfaceVisibility: 'hidden'}}>
        <div style={{position: 'absolute', left: 30, top: 30, width: 120, height: 120, borderRadius: 34, background: '#1A1A1A', boxShadow: 'inset 0 0 0 2px #2F2F2F'}} />
        <div style={{position: 'absolute', left: '50%', top: '54%', transform: 'translate(-50%, -50%)', opacity: 0.55}}><Paperclip size={90} width={7} /></div>
      </div>
      <div style={{position: 'absolute', inset: 0, borderRadius: 54, background: C.ink, padding: 12, backfaceVisibility: 'hidden'}}>
        <div style={{position: 'relative', width: '100%', height: '100%', borderRadius: 43, background: C.panel2, overflow: 'hidden', fontFamily: FONT}}>
          <div style={{position: 'absolute', left: 28, right: 28, top: 16, display: 'flex', justifyContent: 'space-between', fontSize: 14, fontWeight: 600, color: C.ink}}>
            <span>9:41</span><span style={{fontFamily: MONO, fontSize: 12, color: C.muted}}>82%</span>
          </div>
          <div style={{position: 'absolute', left: '50%', top: 16, width: 16, height: 16, borderRadius: 8, background: C.ink, transform: 'translateX(-50%)'}} />
          <div style={{position: 'absolute', left: 30, top: 74, fontSize: 36, fontWeight: 600, letterSpacing: '-0.03em', color: C.ink}}>Notes</div>
          {[220, 250, 170, 230].map((w, i) => <div key={i} style={{position: 'absolute', left: 30, top: 150 + i * 30, width: w, height: 11, borderRadius: 6, background: '#E3E3E3'}} />)}
          <div style={{position: 'absolute', left: 18, top: 300, width: 270, height: 60, borderRadius: 14, background: C.white, border: `1px solid ${landed > 0 ? C.line : 'transparent'}`, opacity: landed > 0 ? 1 : 0}} />
          <div style={{position: 'absolute', left: PH_TEXT.u - 12, top: PH_TEXT.v - 12 - 14, fontFamily: MONO, fontSize: PH_TEXT.size, fontWeight: 600, color: C.ink, whiteSpace: 'pre', letterSpacing: '-0.02em'}}>
            {TEXT.slice(0, landed)}
          </div>
          <div style={{
            position: 'absolute', left: '50%', bottom: 60, transform: `translateX(-50%) translateY(${(1 - toast) * 40}px) scale(${0.8 + toast * 0.2})`,
            opacity: Math.min(1, toast * 1.4), background: C.ink, color: C.white, borderRadius: 999, padding: '14px 22px', fontSize: 17, fontWeight: 600, whiteSpace: 'nowrap',
          }}>Copied from MacBook</div>
          <div style={{
            position: 'absolute', left: 290 - 12 - 38, top: 470 - 12 - 38, width: 76, height: 76, borderRadius: 38, background: C.ink,
            boxShadow: '0 14px 30px rgba(0,0,0,0.25)', display: 'grid', placeItems: 'center',
            transform: `scale(${bubble * (1 - press * 0.16)}, ${bubble * (1 - press * 0.24)})`,
          }}>
            <svg width={32} height={32} viewBox="0 0 24 24" fill="none" stroke={C.white} strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round"><path d="M12 19V5M5 12l7-7 7 7" /></svg>
          </div>
        </div>
      </div>
    </div>
  );
};

const NEAR = STAGE.P - 260; // cull anything about to pass the lens

const Stage3D: React.FC = () => {
  const c = useBeat();
  const f = c * BEAT;
  const cam = camAt(c);
  const phi = lidAngle(f);
  const ph = phonePose(c);
  const cmd = Math.exp(-Math.max(0, c - 6.0) / 0.12) * (c >= 6.0 ? 1 : 0);
  const ckey = Math.exp(-Math.max(0, c - 6.08) / 0.12) * (c >= 6.08 ? 1 : 0);

  const showPhone = depth({x: ph.x, y: -PH_H / 2, z: ph.z + 120}, cam) < NEAR;
  const showDeck = depth({x: LAP.x, y: 0, z: LAP.z + 300}, cam) < NEAR;

  const letters = TEXT.split('').map((ch, i) => {
    const s = FLY.start + i * FLY.stagger;
    const t = (c - s) / FLY.dur;
    if (t <= 0 || t >= 1) return null;
    const et = E.inOut(t);
    const a = lidToWorld(LID_TEXT.u + i * LID_TEXT.adv + LID_TEXT.adv / 2, LID_TEXT.v, phi);
    const bb = phoneToWorld(PH_TEXT.u + i * PH_TEXT.adv + 6, PH_TEXT.v, c);
    const j = (random('j' + i) - 0.5);
    const ctrl = {x: (a.x + bb.x) / 2 + j * 260, y: Math.min(a.y, bb.y) - 380 - random('h' + i) * 160, z: (a.z + bb.z) / 2 + 260};
    const p: V3 = {
      x: (1 - et) ** 2 * a.x + 2 * (1 - et) * et * ctrl.x + et * et * bb.x,
      y: (1 - et) ** 2 * a.y + 2 * (1 - et) * et * ctrl.y + et * et * bb.y,
      z: (1 - et) ** 2 * a.z + 2 * (1 - et) * et * ctrl.z + et * et * bb.z,
    };
    const pr = project(p, cam);
    const size = lerp(LID_TEXT.size, PH_TEXT.size, et) * pr.k * (1 + Math.sin(Math.PI * t) * 0.6);
    const mid = t > 0.16 && t < 0.86;
    const shown = mid ? glyph('fl' + i, Math.floor(f / 2)) : ch;
    const spin = Math.sin(Math.PI * t) * j * 110;
    return (
      <div key={i} style={{
        position: 'absolute', left: pr.x, top: pr.y, transform: `translate(-50%, -50%) rotate(${spin}deg)`,
        fontFamily: MONO, fontWeight: 600, fontSize: size, color: mid ? '#fff' : C.ink,
        background: mid ? C.ink : 'transparent', borderRadius: 6, padding: '0 4px', lineHeight: 1.2, zIndex: 20,
      }}>{shown}</div>
    );
  });

  const bubbleW = phoneToWorld(290, 470, c);
  const bubbleP = project(bubbleW, cam);
  const fingerIn = tb(c, 11.35, 11.9, 0, 1, E.out);
  const fingerOut = tb(c, 12.1, 12.5, 0, 1, E.in);
  const ripple = tb(c, 12.0, 12.8);
  const cardT = tb(c, 12.35, 13.5, 0, 1, (t) => t);
  const notchW = lidToWorld(LID_W / 2, BEZ + 15, phi);
  const cardW: V3 = {
    x: lerp(bubbleW.x, notchW.x, cardT), y: lerp(bubbleW.y, notchW.y, cardT) - Math.sin(Math.PI * cardT) * 380, z: lerp(bubbleW.z, notchW.z, cardT) + Math.sin(Math.PI * cardT) * 120,
  };
  const cardP = project(cardW, cam);
  const cardShown = cardT > 0 && cardT < 1 && depth(cardW, cam) < NEAR;

  const shadowPhone = tb(c, 3.2, 4.0);

  return (
    <AbsoluteFill style={{background: C.bg, overflow: 'hidden'}}>
      <AbsoluteFill style={{background: `radial-gradient(ellipse 70% 45% at 50% 52%, #FFFFFF 0%, ${C.appBg} 100%)`}} />
      <AbsoluteFill style={{perspective: STAGE.P, perspectiveOrigin: `${STAGE.ox}px ${STAGE.oy}px`}}>
        <div style={{position: 'absolute', left: STAGE.wx, top: STAGE.wy, width: 0, height: 0, transformStyle: 'preserve-3d', transform: camTransform(cam)}}>
          {/* floor shadows */}
          {c < 12.7 && <div style={{position: 'absolute', left: 0, top: 0, width: 1500, height: 1000, transformOrigin: '50% 0%', transform: `translate3d(${LAP.x - 750}px, 24px, ${LAP.z - 500}px) rotateX(90deg)`, background: 'radial-gradient(ellipse 45% 38% at 50% 52%, rgba(0,0,0,0.22), transparent 70%)'}} />}
          {c < 12.7 && showPhone && <div style={{position: 'absolute', left: 0, top: 0, width: 520, height: 300, transformOrigin: '50% 0%', transform: `translate3d(${ph.x - 260}px, 2px, ${ph.z - 150}px) rotateX(90deg)`, background: 'radial-gradient(ellipse 50% 40% at 50% 50%, rgba(0,0,0,0.3), transparent 70%)', opacity: shadowPhone}} />}

          {/* laptop */}
          <div style={{position: 'absolute', left: 0, top: 0, transformStyle: 'preserve-3d', transform: `translate3d(${LAP.x}px, ${LAP.y}px, ${LAP.z}px)`}}>
            {showDeck && (
              <>
                <div style={{position: 'absolute', left: 0, top: 0, width: 900, height: 580, transformOrigin: '50% 0%', transform: 'translate3d(-450px, 0px, -290px) rotateX(90deg)', background: 'linear-gradient(180deg, #232323, #1A1A1A)', borderRadius: 26}}>
                  <Keyboard flash={[cmd, ckey]} />
                  <div style={{position: 'absolute', left: 320, top: 370, width: 260, height: 170, borderRadius: 16, background: '#262626', boxShadow: 'inset 0 0 0 1px #303030'}} />
                </div>
                <div style={{position: 'absolute', left: 0, top: 0, width: 900, height: 22, transform: 'translate3d(-450px, 0px, 290px)', background: 'linear-gradient(180deg, #2B2B2B, #0E0E0E)', borderRadius: '0 0 16px 16px'}} />
              </>
            )}
            <div style={{position: 'absolute', left: 0, top: 0, width: LID_W, height: LID_H, transformOrigin: '50% 100%', transformStyle: 'preserve-3d', transform: `translate3d(-${LID_W / 2}px, -${LID_H}px, -290px) rotateX(${phi}deg)`}}>
              <LidScreen c={c} f={f} />
              <div style={{position: 'absolute', inset: 0, borderRadius: 22, background: 'linear-gradient(160deg, #2E2E2E, #141414 70%)', transform: 'rotateY(180deg)', backfaceVisibility: 'hidden', display: 'grid', placeItems: 'center'}}>
                <div style={{opacity: 0.5}}><Paperclip size={120} width={7} /></div>
              </div>
            </div>
          </div>

          {/* phone */}
          {showPhone && (
            <div style={{position: 'absolute', left: 0, top: 0, transformStyle: 'preserve-3d', transform: `translate3d(${ph.x}px, ${ph.y}px, ${ph.z}px) rotateY(${ph.ry}deg) rotateX(${ph.rx}deg) scale(${1 + ph.bump}, ${1 - ph.bump})`}}>
              <PhoneBody c={c} f={f} />
            </div>
          )}
        </div>
      </AbsoluteFill>

      {/* ⌘C badge */}
      {c > 5.9 && c < 7.2 && (
        <div style={{position: 'absolute', left: 120, top: 330, display: 'flex', gap: 12, opacity: 1 - tb(c, 6.9, 7.2), transform: `scale(${physics(f, 5.92 * BEAT, 10, 240)})`}}>
          {['⌘', 'C'].map((k, i) => {
            const pr = i === 0 ? cmd : ckey;
            return <div key={k} style={{width: 92, height: 92, borderRadius: 20, background: C.white, border: `1px solid ${C.line}`, boxShadow: `0 ${8 - pr * 7}px 0 ${C.line}`, transform: `translateY(${pr * 7}px)`, display: 'grid', placeItems: 'center', fontFamily: FONT, fontSize: 42, fontWeight: 600, color: C.ink}}>{k}</div>;
          })}
        </div>
      )}
      {letters}

      {/* Finger + ripple */}
      {c > 11.3 && c < 12.5 && (
        <div style={{
          position: 'absolute', left: lerp(bubbleP.x + 200, bubbleP.x, fingerIn) + fingerOut * 240, top: lerp(bubbleP.y + 420, bubbleP.y, fingerIn) + fingerOut * 480,
          width: 120, height: 120, borderRadius: '50%', background: 'rgba(23,23,23,0.14)', border: '2px solid rgba(23,23,23,0.35)',
          transform: `translate(-50%, -50%) scale(${1 - tb(c, 11.9, 12.0) * 0.2 * (1 - tb(c, 12.03, 12.2))})`, zIndex: 40,
        }} />
      )}
      {ripple > 0 && ripple < 1 && [0, 0.12].map((d) => {
        const r = tb(c, 12.0 + d, 12.8 + d);
        return <div key={d} style={{position: 'absolute', left: bubbleP.x, top: bubbleP.y, width: 140, height: 140, borderRadius: '50%', border: `3px solid ${C.ink}`, transform: `translate(-50%, -50%) scale(${1 + r * 2.4})`, opacity: 0.45 * (1 - r)}} />;
      })}
      {cardShown && (
        <div style={{
          position: 'absolute', left: cardP.x, top: cardP.y, transform: `translate(-50%, -50%) scale(${cardP.k * 0.9})`,
          background: C.white, border: `1px solid ${C.divider}`, borderRadius: 16, padding: '18px 24px', display: 'flex', alignItems: 'center', gap: 16,
          boxShadow: '0 30px 60px rgba(0,0,0,0.2)', zIndex: 30,
        }}>
          <div style={{width: 46, height: 46, borderRadius: 11, background: C.ink, display: 'grid', placeItems: 'center'}}><Paperclip size={36} width={8} /></div>
          <div style={{fontFamily: FONT, fontSize: 24, fontWeight: 600, color: C.ink, whiteSpace: 'nowrap'}}>Meet at 7:30 pm</div>
        </div>
      )}

      <Annot text="HINGED LID · SPRING ζ≈0.35" show={tb(c, 1.2, 1.8) * (1 - tb(c, 3.6, 4.0))} style={{left: 90, top: 270}} />
      <Annot text="20 GLYPHS · 70MS STAGGER" show={tb(c, 6.6, 7.1) * (1 - tb(c, 9.4, 9.8))} style={{left: 90, top: 270}} />
      <Annot text="WHIP · QUINT IN-OUT · 8-SAMPLE BLUR" show={tb(c, 12.2, 12.5) * (1 - tb(c, 13.3, 13.5))} style={{left: 90, top: 270}} />
    </AbsoluteFill>
  );
};

/* ---------------- Portrait close-up + notch montage ---------------- */

export const K = 3.75; // lid inner px → close-up px
export const OFF = 56; // inner px of bezel/backdrop shown above the screen
const X = (ix: number) => 540 + (ix - IN_W / 2) * K;
const Y = (iy: number) => (iy + OFF) * K;
export const NOTCH_TOP = Y(0);
export const NOTCH_REST = {w: 150 * K, h: 30 * K};

/** The lid close-up at rest — framed exactly like the end of the whip.
 *  Reused as tiles in 04 / GRID. */
export const ScreenRest: React.FC<{notchW?: number; notchH?: number; children?: React.ReactNode; sx?: number; sy?: number}> = ({
  notchW = NOTCH_REST.w, notchH = NOTCH_REST.h, children, sx = 1, sy = 1,
}) => (
  <AbsoluteFill style={{background: `radial-gradient(ellipse 120% 60% at 50% 100%, #FFFFFF 0%, ${C.appBg} 100%)`, overflow: 'hidden', fontFamily: FONT}}>
    {/* bezel */}
    <div style={{position: 'absolute', left: -40, right: -40, top: Y(-BEZ), bottom: -40, background: C.ink}} />
    <div style={{position: 'absolute', left: 0, right: 0, top: NOTCH_TOP, bottom: 0, background: C.appBg, overflow: 'hidden'}}>
      <div style={{position: 'absolute', left: 0, right: 0, top: 0, height: 26 * K, background: 'rgba(255,255,255,0.7)'}} />
      <div style={{position: 'absolute', left: X(WIN.x), top: WIN.y * K, width: WIN.w * K, height: WIN.h * K, background: C.white, borderRadius: 14 * K, border: `3px solid ${C.divider}`, boxShadow: '0 44px 110px rgba(0,0,0,0.07)'}}>
        <div style={{display: 'flex', gap: 8 * K, padding: `${16 * K}px ${18 * K}px`}}>{[0, 1, 2].map((i) => <i key={i} style={{width: 12 * K, height: 12 * K, borderRadius: 6 * K, background: '#D9D9D9'}} />)}</div>
        <div style={{position: 'absolute', left: ROW.x * K, top: 64 * K, width: 170 * K, height: 12 * K, borderRadius: 6 * K, background: '#E6E6E6'}} />
        <div style={{position: 'absolute', left: ROW.x * K, top: ROW.y * K, height: ROW.h * K, display: 'flex', alignItems: 'center'}}>
          <div style={{position: 'absolute', left: -5 * K, top: 6 * K, bottom: 6 * K, width: (TEXT.length * ADV + 10) * K, background: 'rgba(23,23,23,0.13)', borderRadius: 5 * K}} />
          <span style={{position: 'relative', fontFamily: MONO, fontSize: 22 * K, fontWeight: 600, color: C.ink, letterSpacing: '-0.02em', whiteSpace: 'pre'}}>{TEXT}</span>
        </div>
        <div style={{position: 'absolute', left: ROW.x * K, top: 192 * K, width: 250 * K, height: 12 * K, borderRadius: 6 * K, background: '#E6E6E6'}} />
        <div style={{position: 'absolute', left: ROW.x * K, top: 220 * K, width: 190 * K, height: 12 * K, borderRadius: 6 * K, background: '#E6E6E6'}} />
      </div>
    </div>
    <div style={{
      position: 'absolute', left: '50%', top: NOTCH_TOP, width: notchW, height: notchH, background: '#000',
      borderRadius: `0 0 ${Math.min(64, notchH * 0.46)}px ${Math.min(64, notchH * 0.46)}px`,
      transform: `translateX(-50%) scale(${sx}, ${sy})`, transformOrigin: 'top center', overflow: 'hidden',
      boxShadow: notchH > 140 ? '0 40px 90px rgba(0,0,0,0.3)' : 'none', color: C.white, zIndex: 5,
    }}>
      {children}
    </div>
  </AbsoluteFill>
);

type NS = {at: number; w: number; h: number};
const NSTATES: NS[] = [
  {at: 13.5, w: NOTCH_REST.w, h: NOTCH_REST.h},
  {at: 14.0, w: 1000, h: 300},
  {at: 15.0, w: 960, h: 840},
  {at: 16.0, w: 1010, h: 350},
  {at: 18.0, w: 760, h: 240},
  {at: 18.85, w: 820, h: 262},
  {at: 19.1, w: NOTCH_REST.w, h: NOTCH_REST.h},
];
const morph = (c: number, f: number, prop: 'w' | 'h') => {
  let v = NSTATES[0][prop];
  for (let i = 1; i < NSTATES.length; i++) {
    if (c < NSTATES[i].at) break;
    v += (NSTATES[i][prop] - NSTATES[i - 1][prop]) * physics(f, NSTATES[i].at * BEAT, 13, 150, 0.9);
  }
  return v;
};

const Montage: React.FC = () => {
  const c = useBeat();
  const f = c * BEAT;
  const w = morph(c, f, 'w');
  const h = morph(c, f, 'h');
  const sq = NSTATES.slice(1).reduce((a, s) => a + hit(c, s.at, 0.035, 0.14, 0.06), 0);
  const vis = (a: number, z: number) => tb(c, a + 0.08, a + 0.28) * (1 - tb(c, z - 0.12, z));
  const prog = tb(c, 16.1, 17.8, 0, 1, E.inOut);
  const ring = tb(c, 18.1, 18.8, 0, 0.82, E.out);
  const row: React.CSSProperties = {position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', gap: 36, padding: '30px 64px 0'};
  const monoL: React.CSSProperties = {fontFamily: MONO, fontSize: 24, letterSpacing: '0.14em', color: 'rgba(255,255,255,0.55)'};
  const shotIn = physics(f, 15.05 * BEAT, 11, 170);
  return (
    <ScreenRest notchW={w} notchH={h} sx={1 + sq} sy={1 - sq}>
      {/* TEXT */}
      <div style={{...row, opacity: vis(14.0, 15.0)}}>
        <div style={{width: 140, height: 140, borderRadius: 34, background: '#262626', display: 'grid', placeItems: 'center', flex: 'none'}}><Paperclip size={108} width={8} /></div>
        <div>
          <div style={monoL}>RECEIVED FROM PIXEL</div>
          <div style={{fontSize: 64, fontWeight: 600, marginTop: 6, whiteSpace: 'nowrap', letterSpacing: '-0.02em'}}>Meet at 7:30 pm</div>
        </div>
      </div>
      {/* SCREENSHOT */}
      <div style={{position: 'absolute', inset: 0, padding: '64px 60px 0', display: 'flex', flexDirection: 'column', gap: 34, opacity: vis(15.0, 16.0)}}>
        <div style={{width: 840, height: 500, borderRadius: 30, overflow: 'hidden', flex: 'none', transform: `translateY(${(1 - shotIn) * -140}px) rotate(${(1 - shotIn) * -5}deg)`}}><Photo /></div>
        <div style={{display: 'flex', alignItems: 'center', justifyContent: 'space-between'}}>
          <div>
            <div style={monoL}>SCREENSHOT</div>
            <div style={{fontSize: 56, fontWeight: 600, marginTop: 6, whiteSpace: 'nowrap'}}>From Pixel</div>
          </div>
          <div style={{display: 'flex', gap: 16}}>
            {['Copy', 'Open'].map((t, i) => (
              <span key={t} style={{background: i === 0 ? C.white : '#2A2A2A', color: i === 0 ? C.ink : C.white, borderRadius: 999, padding: '18px 38px', fontSize: 32, fontWeight: 600, transform: `scale(${physics(f, (15.3 + i * 0.1) * BEAT, 10, 230)})`, display: 'inline-block'}}>{t}</span>
            ))}
          </div>
        </div>
      </div>
      {/* FILE */}
      <div style={{...row, opacity: vis(16.0, 18.0)}}>
        <div style={{width: 140, height: 140, borderRadius: 34, background: C.white, color: C.ink, display: 'grid', placeItems: 'center', fontFamily: MONO, fontWeight: 700, fontSize: 38, flex: 'none'}}>ZIP</div>
        <div style={{flex: 1}}>
          <div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'baseline'}}>
            <span style={{fontSize: 52, fontWeight: 600}}>Brand-kit.zip</span>
            <span style={{fontFamily: MONO, fontSize: 34, color: 'rgba(255,255,255,0.7)'}}>{String(Math.round(prog * 100)).padStart(3, ' ')}%</span>
          </div>
          <div style={{height: 18, borderRadius: 9, background: '#2A2A2A', marginTop: 24, overflow: 'hidden'}}>
            <div style={{height: '100%', width: `${prog * 100}%`, background: C.white, borderRadius: 9}} />
          </div>
          <div style={{...monoL, marginTop: 18, fontSize: 19}}>18.4 MB · LOCAL WI-FI · RESUMABLE</div>
        </div>
      </div>
      {/* BATTERY */}
      <div style={{...row, gap: 30, padding: '24px 56px 0', opacity: vis(18.0, 19.1)}}>
        <div style={{width: 128, height: 128, borderRadius: 64, background: `conic-gradient(#fff ${ring * 360}deg, #2A2A2A 0)`, display: 'grid', placeItems: 'center', flex: 'none'}}>
          <div style={{width: 100, height: 100, borderRadius: 50, background: '#000', display: 'grid', placeItems: 'center', fontFamily: MONO, fontSize: 30, fontWeight: 600}}>{Math.round(ring * 100)}</div>
        </div>
        <div>
          <div style={{fontSize: 54, fontWeight: 600}}>Pixel</div>
          <div style={{...monoL, marginTop: 4}}>BATTERY · CHARGING</div>
        </div>
      </div>
    </ScreenRest>
  );
};

export const CameraSection: React.FC = () => {
  const c = useBeat();
  if (c >= 13.5) {
    return (
      <BlurWhen on={c < 13.9}>
        <Montage />
      </BlurWhen>
    );
  }
  const fast = (c > 2.0 && c < 3.6) || (c > 10.0 && c < 11.5) || c > 12.35;
  return <BlurWhen on={fast} samples={c > 12.35 ? 8 : 5}><Stage3D /></BlurWhen>;
};
