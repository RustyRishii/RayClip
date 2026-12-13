import React from 'react';
import {AbsoluteFill, random} from 'remotion';
import {BlurWhen} from './Open';
import {
  BEAT, C, Cam, E, EX, FONT, MONO, STAGE, V3, camTransform, glyph, hit, lerp, physics, project, rotX, rotY, tb, useBeat,
} from './core';
import {Paperclip, Photo} from '../motion/lib';

/* ================================================================== *
 * 03 / CAMERA — a real CSS-3D laptop (hinged lid, deck, keyboard) and a
 * phone, shot with a moving virtual camera. 2D overlays track 3D points
 * through a matching projection, so letters can fly between screens.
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

const W = EX.whip;
const CAM = {
  x: [[0, 330], [2.6, 330], [4.6, 40], [10, 40], [11.5, -600], [12.45, -600], [13.5, 330, W]] as KF, // lands dead on the lid
  y: [[0, 110], [4.6, 170], [10, 170], [11.5, 150], [12.45, 150], [13.5, 280, W]] as KF,
  z: [[0, 320], [0.3, 320], [4.6, -380], [10, -380], [11.5, 430], [12.45, 430], [13.5, 1620, W]] as KF,
  rx: [[0, -62], [0.3, -62], [3.6, -14], [10, -14], [11.5, -6], [12.45, -6], [13.5, -10, W]] as KF,
  ry: [[0, 0], [2.6, 0], [4.6, 17], [6.3, 6], [10, 6], [11.5, -15], [12.45, -15], [13.5, 0, W]] as KF,
};
const camAt = (c: number): Cam => ({x: key(c, CAM.x), y: key(c, CAM.y), z: key(c, CAM.z), rx: key(c, CAM.rx), ry: key(c, CAM.ry)});

const LAP = {x: -330, y: 0, z: 0};
const LID_W = 860; const LID_H = 540;
const lidAngle = (f: number) => -90 + 100 * physics(f, 0.55 * BEAT, 7, 70, 1.3);
const lidToWorld = (u: number, v: number, phi: number): V3 => {
  const q = rotX({x: u - LID_W / 2, y: v - LID_H, z: 0}, phi);
  return {x: q.x + LAP.x, y: q.y + LAP.y, z: q.z - 290 + LAP.z};
};

const PH_W = 330; const PH_H = 680;
const phonePose = (c: number) => {
  const t = tb(c, 2.0, 4.0, 0, 1, EX.expoOut);
  return {
    x: lerp(1500, 600, t), y: lerp(-520, 0, t), z: lerp(-2900, 40, t),
    ry: lerp(-400, -20, t), rx: lerp(34, 0, t), bump: hit(c, 4.0, 0.06, 0.14, 0.06) + hit(c, 9.4, 0.035, 0.14, 0.06),
  };
};
const phoneToWorld = (u: number, v: number, c: number): V3 => {
  const p = phonePose(c);
  let q: V3 = {x: u - PH_W / 2, y: v - PH_H, z: 0};
  q = rotX(q, p.rx);
  q = rotY(q, p.ry);
  return {x: q.x + p.x, y: q.y + p.y, z: q.z + p.z};
};

const TEXT = 'rayclip.app/download';
const LID_TEXT = {u: 12 + 64 + 38, v: 12 + 96 + 128, adv: 17.9, size: 32};
const PH_TEXT = {u: 12 + 30, v: 12 + 318, adv: 12.4, size: 22};
const FLY = {start: 6.35, stagger: 0.07, dur: 1.55};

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
    <div style={{position: 'absolute', inset: 0, background: C.ink, borderRadius: 22, padding: 12, backfaceVisibility: 'hidden'}}>
      <div style={{position: 'relative', width: '100%', height: '100%', borderRadius: 12, background: C.appBg, overflow: 'hidden'}}>
        <div style={{position: 'absolute', left: 0, right: 0, top: 0, height: 26, background: 'rgba(255,255,255,0.7)', display: 'flex', alignItems: 'center', padding: '0 16px', gap: 16, fontFamily: FONT, fontSize: 12, fontWeight: 600, color: C.ink}}>
          <span>Notes</span><span style={{opacity: 0.5}}>File</span><span style={{opacity: 0.5}}>Edit</span><span style={{marginLeft: 'auto', fontFamily: MONO, opacity: 0.6}}>9:41</span>
        </div>
        <div style={{position: 'absolute', left: 64, top: 96, width: 600, height: 320, background: C.white, borderRadius: 14, border: `1px solid ${C.divider}`, boxShadow: '0 16px 40px rgba(0,0,0,0.07)'}}>
          <div style={{display: 'flex', gap: 8, padding: '16px 18px'}}>{[0, 1, 2].map((i) => <i key={i} style={{width: 12, height: 12, borderRadius: 6, background: '#D9D9D9'}} />)}</div>
          <div style={{position: 'absolute', left: 38, top: 60, width: 240, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
          <div style={{position: 'absolute', left: 38, top: 108, height: 44, display: 'flex', alignItems: 'center'}}>
            <div style={{position: 'absolute', left: -6, top: 2, bottom: 2, width: `${sel * (TEXT.length * LID_TEXT.adv + 12)}px`, background: 'rgba(23,23,23,0.13)', borderRadius: 6}} />
            <span style={{position: 'relative', fontFamily: MONO, fontSize: LID_TEXT.size, fontWeight: 600, color: C.ink, letterSpacing: '-0.02em', whiteSpace: 'pre'}}>{TEXT.slice(0, typed)}</span>
            {caret && <span style={{position: 'relative', width: 3, height: 36, background: C.ink, marginLeft: 2}} />}
          </div>
          <div style={{position: 'absolute', left: 38, top: 184, width: 420, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
          <div style={{position: 'absolute', left: 38, top: 212, width: 330, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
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
      {/* thickness + back */}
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

const Annot: React.FC<{text: string; show: number; x: number; y: number}> = ({text, show, x, y}) => (
  <div style={{position: 'absolute', left: x, top: y, fontFamily: MONO, fontSize: 15, letterSpacing: '0.16em', color: C.muted2, opacity: show, display: 'flex', gap: 10, alignItems: 'center', whiteSpace: 'nowrap'}}>
    <span style={{width: 36 * show, height: 1.5, background: C.muted2}} />{text}
  </div>
);

const Stage3D: React.FC = () => {
  const c = useBeat();
  const f = c * BEAT;
  const cam = camAt(c);
  const phi = lidAngle(f);
  const ph = phonePose(c);
  const cmd = Math.exp(-Math.max(0, c - 6.0) / 0.12) * (c >= 6.0 ? 1 : 0);
  const ckey = Math.exp(-Math.max(0, c - 6.08) / 0.12) * (c >= 6.08 ? 1 : 0);

  // 2D overlays tracking 3D points
  const letters = TEXT.split('').map((ch, i) => {
    const s = FLY.start + i * FLY.stagger;
    const t = (c - s) / FLY.dur;
    if (t <= 0 || t >= 1) return null;
    const et = E.inOut(t);
    const a = lidToWorld(LID_TEXT.u + i * LID_TEXT.adv + 9, LID_TEXT.v, phi);
    const bb = phoneToWorld(PH_TEXT.u + i * PH_TEXT.adv + 6, PH_TEXT.v, c);
    const j = (random('j' + i) - 0.5);
    const ctrl = {x: (a.x + bb.x) / 2 + j * 160, y: Math.min(a.y, bb.y) - 430 - random('h' + i) * 140, z: (a.z + bb.z) / 2 + 380};
    const p: V3 = {
      x: (1 - et) ** 2 * a.x + 2 * (1 - et) * et * ctrl.x + et * et * bb.x,
      y: (1 - et) ** 2 * a.y + 2 * (1 - et) * et * ctrl.y + et * et * bb.y,
      z: (1 - et) ** 2 * a.z + 2 * (1 - et) * et * ctrl.z + et * et * bb.z,
    };
    const pr = project(p, cam);
    const size = lerp(LID_TEXT.size, PH_TEXT.size, et) * pr.k * (1 + Math.sin(Math.PI * t) * 0.35);
    const shown = t < 0.16 || t > 0.86 ? ch : glyph('fl' + i, Math.floor(f / 2));
    const spin = Math.sin(Math.PI * t) * j * 110;
    return (
      <div key={i} style={{
        position: 'absolute', left: pr.x, top: pr.y, transform: `translate(-50%, -50%) rotate(${spin}deg)`,
        fontFamily: MONO, fontWeight: 600, fontSize: size, color: t > 0.16 && t < 0.86 ? '#fff' : C.ink,
        background: t > 0.16 && t < 0.86 ? C.ink : 'transparent', borderRadius: 6, padding: '0 4px', lineHeight: 1.2, zIndex: 20,
      }}>{shown}</div>
    );
  });

  // Tap + card during the whip
  const bubbleW = phoneToWorld(290, 470, c);
  const bubbleP = project(bubbleW, cam);
  const fingerIn = tb(c, 11.35, 11.9, 0, 1, E.out);
  const fingerOut = tb(c, 12.1, 12.5, 0, 1, E.in);
  const ripple = tb(c, 12.0, 12.8);
  const cardT = tb(c, 12.35, 13.5, 0, 1, (t) => t);
  const notchW = lidToWorld(LID_W / 2, 30, phi);
  const cardW: V3 = {
    x: lerp(bubbleW.x, notchW.x, cardT), y: lerp(bubbleW.y, notchW.y, cardT) - Math.sin(Math.PI * cardT) * 380, z: lerp(bubbleW.z, notchW.z, cardT) + Math.sin(Math.PI * cardT) * 200,
  };
  const cardP = project(cardW, cam);

  const shadowPhone = tb(c, 3.2, 4.0);

  return (
    <AbsoluteFill style={{background: C.bg, overflow: 'hidden'}}>
      <AbsoluteFill style={{
        background: `radial-gradient(ellipse 60% 50% at 50% 62%, #FFFFFF 0%, ${C.appBg} 100%)`,
      }} />
      <AbsoluteFill style={{perspective: STAGE.P, perspectiveOrigin: `${STAGE.ox}px ${STAGE.oy}px`}}>
        <div style={{position: 'absolute', left: STAGE.wx, top: STAGE.wy, width: 0, height: 0, transformStyle: 'preserve-3d', transform: camTransform(cam)}}>
          {/* floor shadows */}
          {c < 12.7 && <div style={{position: 'absolute', left: 0, top: 0, width: 1500, height: 1000, transformOrigin: '50% 0%', transform: `translate3d(${LAP.x - 750}px, 24px, -500px) rotateX(90deg)`, background: 'radial-gradient(ellipse 45% 38% at 50% 52%, rgba(0,0,0,0.22), transparent 70%)'}} />}
          {c < 12.7 && <div style={{position: 'absolute', left: 0, top: 0, width: 520, height: 300, transformOrigin: '50% 0%', transform: `translate3d(${ph.x - 260}px, 2px, ${ph.z - 150}px) rotateX(90deg)`, background: 'radial-gradient(ellipse 50% 40% at 50% 50%, rgba(0,0,0,0.3), transparent 70%)', opacity: shadowPhone}} />}

          {/* laptop */}
          <div style={{position: 'absolute', left: 0, top: 0, transformStyle: 'preserve-3d', transform: `translate3d(${LAP.x}px, ${LAP.y}px, ${LAP.z}px)`}}>
            <div style={{position: 'absolute', left: 0, top: 0, width: 900, height: 580, transformOrigin: '50% 0%', transform: 'translate3d(-450px, 0px, -290px) rotateX(90deg)', background: 'linear-gradient(180deg, #232323, #1A1A1A)', borderRadius: 26}}>
              <Keyboard flash={[cmd, ckey]} />
              <div style={{position: 'absolute', left: 320, top: 370, width: 260, height: 170, borderRadius: 16, background: '#262626', boxShadow: 'inset 0 0 0 1px #303030'}} />
            </div>
            <div style={{position: 'absolute', left: 0, top: 0, width: 900, height: 22, transform: 'translate3d(-450px, 0px, 290px)', background: 'linear-gradient(180deg, #2B2B2B, #0E0E0E)', borderRadius: '0 0 16px 16px'}} />
            <div style={{position: 'absolute', left: 0, top: 0, width: LID_W, height: LID_H, transformOrigin: '50% 100%', transformStyle: 'preserve-3d', transform: `translate3d(-${LID_W / 2}px, -${LID_H}px, -290px) rotateX(${phi}deg)`}}>
              <LidScreen c={c} f={f} />
              <div style={{position: 'absolute', inset: 0, borderRadius: 22, background: 'linear-gradient(160deg, #2E2E2E, #141414 70%)', transform: 'rotateY(180deg)', backfaceVisibility: 'hidden', display: 'grid', placeItems: 'center'}}>
                <div style={{opacity: 0.5}}><Paperclip size={120} width={7} /></div>
              </div>
            </div>
          </div>

          {/* phone */}
          <div style={{position: 'absolute', left: 0, top: 0, transformStyle: 'preserve-3d', transform: `translate3d(${ph.x}px, ${ph.y}px, ${ph.z}px) rotateY(${ph.ry}deg) rotateX(${ph.rx}deg) scale(${1 + ph.bump}, ${1 - ph.bump})`}}>
            <PhoneBody c={c} f={f} />
          </div>
        </div>
      </AbsoluteFill>

      {/* ⌘C badge */}
      {c > 5.9 && c < 7.2 && (
        <div style={{position: 'absolute', left: 230, top: 250, display: 'flex', gap: 10, opacity: 1 - tb(c, 6.9, 7.2), transform: `scale(${physics(f, 5.92 * BEAT, 10, 240)})`}}>
          {['⌘', 'C'].map((k, i) => {
            const pr = i === 0 ? cmd : ckey;
            return <div key={k} style={{width: 74, height: 74, borderRadius: 16, background: C.white, border: `1px solid ${C.line}`, boxShadow: `0 ${7 - pr * 6}px 0 ${C.line}`, transform: `translateY(${pr * 6}px)`, display: 'grid', placeItems: 'center', fontFamily: FONT, fontSize: 34, fontWeight: 600, color: C.ink}}>{k}</div>;
          })}
        </div>
      )}
      {letters}

      {/* Finger + ripple */}
      {c > 11.3 && c < 12.5 && (
        <div style={{
          position: 'absolute', left: lerp(bubbleP.x + 260, bubbleP.x, fingerIn) + fingerOut * 300, top: lerp(bubbleP.y + 360, bubbleP.y, fingerIn) + fingerOut * 420,
          width: 92, height: 92, borderRadius: '50%', background: 'rgba(23,23,23,0.14)', border: '2px solid rgba(23,23,23,0.35)',
          transform: `translate(-50%, -50%) scale(${1 - tb(c, 11.9, 12.0) * 0.2 * (1 - tb(c, 12.03, 12.2))})`, zIndex: 40,
        }} />
      )}
      {ripple > 0 && ripple < 1 && [0, 0.12].map((d) => {
        const r = tb(c, 12.0 + d, 12.8 + d);
        return <div key={d} style={{position: 'absolute', left: bubbleP.x, top: bubbleP.y, width: 110, height: 110, borderRadius: '50%', border: `3px solid ${C.ink}`, transform: `translate(-50%, -50%) scale(${1 + r * 2.4})`, opacity: 0.45 * (1 - r)}} />;
      })}
      {cardT > 0 && cardT < 1 && (
        <div style={{
          position: 'absolute', left: cardP.x, top: cardP.y, transform: `translate(-50%, -50%) scale(${cardP.k * 0.9})`,
          background: C.white, border: `1px solid ${C.divider}`, borderRadius: 16, padding: '18px 24px', display: 'flex', alignItems: 'center', gap: 16,
          boxShadow: '0 30px 60px rgba(0,0,0,0.2)', zIndex: 30,
        }}>
          <div style={{width: 46, height: 46, borderRadius: 11, background: C.ink, display: 'grid', placeItems: 'center'}}><Paperclip size={36} width={8} /></div>
          <div style={{fontFamily: FONT, fontSize: 24, fontWeight: 600, color: C.ink, whiteSpace: 'nowrap'}}>Meet at 7:30 pm</div>
        </div>
      )}

      <Annot text="HINGED LID · SPRING ζ≈0.35" show={tb(c, 1.2, 1.8) * (1 - tb(c, 3.6, 4.0))} x={120} y={150} />
      <Annot text="20 GLYPHS · 70MS STAGGER · CIPHER IN FLIGHT" show={tb(c, 6.6, 7.1) * (1 - tb(c, 9.4, 9.8))} x={120} y={150} />
      <Annot text="WHIP PAN · QUINT IN-OUT · 7-SAMPLE MOTION BLUR" show={tb(c, 12.2, 12.5) * (1 - tb(c, 13.3, 13.5))} x={120} y={150} />
    </AbsoluteFill>
  );
};

/* ---------------- Notch morph montage (2D close-up) ---------------- */

type NS = {at: number; w: number; h: number};
const NSTATES: NS[] = [
  {at: 13.5, w: 420, h: 84},
  {at: 14.0, w: 1040, h: 236},
  {at: 15.0, w: 960, h: 440},
  {at: 16.0, w: 1120, h: 256},
  {at: 18.0, w: 800, h: 180},
  {at: 18.85, w: 860, h: 200},
  {at: 19.1, w: 420, h: 84},
];
const morph = (c: number, f: number, prop: 'w' | 'h') => {
  let v = NSTATES[0][prop];
  for (let i = 1; i < NSTATES.length; i++) {
    if (c < NSTATES[i].at) break;
    v += (NSTATES[i][prop] - NSTATES[i - 1][prop]) * physics(f, NSTATES[i].at * BEAT, 13, 150, 0.9);
  }
  return v;
};

export const MENUBAR_H = 73;
const K = 2.8; // lid px → close-up px

/** The Mac screen close-up at rest (framed exactly like the lid at the end
 *  of the camera push-in; also reused as a grid tile). */
export const ScreenRest: React.FC<{notchW?: number; notchH?: number; children?: React.ReactNode; sx?: number; sy?: number}> = ({notchW = 420, notchH = 84, children, sx = 1, sy = 1}) => (
  <AbsoluteFill style={{background: C.appBg, overflow: 'hidden', fontFamily: FONT}}>
    <div style={{position: 'absolute', left: 0, right: 0, top: 0, height: MENUBAR_H, background: 'rgba(255,255,255,0.7)', display: 'flex', alignItems: 'center', padding: '0 40px', gap: 44, fontSize: 32, fontWeight: 600, color: C.ink}}>
      <span style={{opacity: 0.5}}>File</span><span style={{opacity: 0.5}}>Edit</span>
      <span style={{marginLeft: 'auto', fontFamily: MONO, opacity: 0.6}}>9:41</span>
    </div>
    <div style={{position: 'absolute', left: -31, top: 255, width: 600 * K, height: 320 * K, background: C.white, borderRadius: 14 * K, border: `3px solid ${C.divider}`, boxShadow: '0 44px 110px rgba(0,0,0,0.07)'}}>
      <div style={{display: 'flex', gap: 8 * K, padding: `${16 * K}px ${18 * K}px`}}>{[0, 1, 2].map((i) => <i key={i} style={{width: 12 * K, height: 12 * K, borderRadius: 6 * K, background: '#D9D9D9'}} />)}</div>
      <div style={{position: 'absolute', left: 38 * K, top: 60 * K, width: 240 * K, height: 12 * K, borderRadius: 6 * K, background: '#E6E6E6'}} />
      <div style={{position: 'absolute', left: 38 * K, top: 108 * K, height: 44 * K, display: 'flex', alignItems: 'center'}}>
        <div style={{position: 'absolute', left: -6 * K, top: 2 * K, bottom: 2 * K, width: (20 * 17.9 + 12) * K, background: 'rgba(23,23,23,0.13)', borderRadius: 6 * K}} />
        <span style={{position: 'relative', fontFamily: MONO, fontSize: 32 * K, fontWeight: 600, color: C.ink, letterSpacing: '-0.02em', whiteSpace: 'pre'}}>rayclip.app/download</span>
      </div>
      <div style={{position: 'absolute', left: 38 * K, top: 184 * K, width: 420 * K, height: 12 * K, borderRadius: 6 * K, background: '#E6E6E6'}} />
      <div style={{position: 'absolute', left: 38 * K, top: 212 * K, width: 330 * K, height: 12 * K, borderRadius: 6 * K, background: '#E6E6E6'}} />
    </div>
    <div style={{
      position: 'absolute', left: '50%', top: 0, width: notchW, height: notchH, background: '#000',
      borderRadius: `0 0 ${Math.min(64, notchH * 0.46)}px ${Math.min(64, notchH * 0.46)}px`,
      transform: `translateX(-50%) scale(${sx}, ${sy})`, transformOrigin: 'top center', overflow: 'hidden',
      boxShadow: notchH > 100 ? '0 40px 90px rgba(0,0,0,0.3)' : 'none', color: C.white, zIndex: 5,
    }}>
      {children}
    </div>
  </AbsoluteFill>
);

const Montage: React.FC = () => {
  const c = useBeat();
  const f = c * BEAT;
  const w = morph(c, f, 'w');
  const h = morph(c, f, 'h');
  const sq = NSTATES.slice(1).reduce((a, s) => a + hit(c, s.at, 0.035, 0.14, 0.06), 0);
  const settle = 1;
  const vis = (a: number, z: number) => tb(c, a + 0.08, a + 0.28) * (1 - tb(c, z - 0.12, z));
  const prog = tb(c, 16.1, 17.8, 0, 1, E.inOut);
  const ring = tb(c, 18.1, 18.8, 0, 0.82, E.out);
  const row: React.CSSProperties = {position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', gap: 40, padding: '40px 70px 0'};
  const monoL: React.CSSProperties = {fontFamily: MONO, fontSize: 22, letterSpacing: '0.16em', color: 'rgba(255,255,255,0.55)'};
  const shotIn = physics(f, 15.05 * BEAT, 11, 170);
  return (
    <AbsoluteFill style={{transform: `scale(${settle})`}}>
      <ScreenRest notchW={w} notchH={h} sx={1 + sq} sy={1 - sq}>
        {/* TEXT */}
        <div style={{...row, opacity: vis(14.0, 15.0)}}>
          <div style={{width: 124, height: 124, borderRadius: 30, background: '#262626', display: 'grid', placeItems: 'center', flex: 'none'}}><Paperclip size={96} width={8} /></div>
          <div>
            <div style={monoL}>RECEIVED FROM PIXEL</div>
            <div style={{fontSize: 56, fontWeight: 600, marginTop: 6, whiteSpace: 'nowrap', letterSpacing: '-0.02em'}}>Meet at 7:30 pm</div>
          </div>
        </div>
        {/* SCREENSHOT */}
        <div style={{...row, alignItems: 'flex-start', paddingTop: 70, opacity: vis(15.0, 16.0)}}>
          <div style={{width: 440, height: 300, borderRadius: 24, overflow: 'hidden', flex: 'none', transform: `translateY(${(1 - shotIn) * -120}px) rotate(${(1 - shotIn) * -6}deg)`}}><Photo /></div>
          <div style={{paddingTop: 20}}>
            <div style={monoL}>SCREENSHOT</div>
            <div style={{fontSize: 48, fontWeight: 600, marginTop: 8, whiteSpace: 'nowrap'}}>From Pixel</div>
            <div style={{display: 'flex', gap: 16, marginTop: 30}}>
              {['Copy', 'Open'].map((t, i) => (
                <span key={t} style={{background: i === 0 ? C.white : '#2A2A2A', color: i === 0 ? C.ink : C.white, borderRadius: 999, padding: '14px 36px', fontSize: 28, fontWeight: 600, transform: `scale(${physics(f, (15.3 + i * 0.1) * BEAT, 10, 230)})`, display: 'inline-block'}}>{t}</span>
              ))}
            </div>
          </div>
        </div>
        {/* FILE */}
        <div style={{...row, opacity: vis(16.0, 18.0)}}>
          <div style={{width: 124, height: 124, borderRadius: 30, background: C.white, color: C.ink, display: 'grid', placeItems: 'center', fontFamily: MONO, fontWeight: 700, fontSize: 34, flex: 'none'}}>ZIP</div>
          <div style={{flex: 1}}>
            <div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'baseline'}}>
              <span style={{fontSize: 50, fontWeight: 600}}>Brand-kit.zip</span>
              <span style={{fontFamily: MONO, fontSize: 30, color: 'rgba(255,255,255,0.7)'}}>{String(Math.round(prog * 100)).padStart(3, ' ')}%</span>
            </div>
            <div style={{height: 16, borderRadius: 8, background: '#2A2A2A', marginTop: 24, overflow: 'hidden'}}>
              <div style={{height: '100%', width: `${prog * 100}%`, background: C.white, borderRadius: 8}} />
            </div>
            <div style={{...monoL, marginTop: 18, fontSize: 18}}>18.4 MB · LOCAL WI-FI · RESUMABLE</div>
          </div>
        </div>
        {/* BATTERY */}
        <div style={{...row, gap: 30, padding: '30px 60px 0', opacity: vis(18.0, 19.1)}}>
          <div style={{width: 110, height: 110, borderRadius: 55, background: `conic-gradient(#fff ${ring * 360}deg, #2A2A2A 0)`, display: 'grid', placeItems: 'center', flex: 'none'}}>
            <div style={{width: 86, height: 86, borderRadius: 43, background: '#000', display: 'grid', placeItems: 'center', fontFamily: MONO, fontSize: 26, fontWeight: 600}}>{Math.round(ring * 100)}</div>
          </div>
          <div>
            <div style={{fontSize: 46, fontWeight: 600}}>Pixel</div>
            <div style={{...monoL, marginTop: 4}}>BATTERY · CHARGING</div>
          </div>
        </div>
      </ScreenRest>
    </AbsoluteFill>
  );
};

export const CameraSection: React.FC = () => {
  const c = useBeat();
  if (c >= 13.5) {
    return (
      <BlurWhen on={c < 13.9}>
        <MontageShift />
      </BlurWhen>
    );
  }
  const fast = (c > 2.0 && c < 3.6) || (c > 10.0 && c < 11.5) || c > 12.35;
  return <BlurWhen on={fast} samples={c > 12.35 ? 8 : 5}><Stage3D /></BlurWhen>;
};

/** Montage runs in its own local time (starts at beat 13.5). */
const MontageShift: React.FC = () => <Montage />;
