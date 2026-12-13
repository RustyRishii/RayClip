import React from 'react';
import {
  AbsoluteFill, Audio, Sequence, interpolate, staticFile, useCurrentFrame, useVideoConfig,
} from 'remotion';
import {
  AppIcon, Backdrop, C, ClipCard, E, FONT, MONO, Mac, Mono, Paperclip, Phone, Photo, Scene, Words,
  antic, arc, impact, spr, tw, useBrandFonts,
} from './lib';

/*
 * Rayclip — 30s motion film (1920×1080 @ 30fps)
 *
 *  0.0s  Problem    "Stop sending things to yourself."
 *  4.6s  Brand      icon + paperclip draw-on + wordmark
 *  8.0s  Sync       Mac → Android automatically, one tap back into the notch
 * 15.6s  What moves Text · Screenshots · Files
 * 20.6s  Secure     6-digit pairing → lock → ciphertext through the relay
 * 26.0s  Finale     lockup + CTA
 */

export const MOTION_DURATION = 900;

const T = {
  problem: {from: 0, dur: 150},
  brand: {from: 138, dur: 114},
  sync: {from: 240, dur: 240},
  moves: {from: 468, dur: 162},
  secure: {from: 618, dur: 174},
  finale: {from: 780, dur: 120},
};

const cl = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

/** A caption that rises in word by word and lifts away at `end`. */
const Caption: React.FC<{text: string; start: number; end: number; top: number; size?: number; eyebrow?: string}> = ({text, start, end, top, size = 76, eyebrow}) => {
  const f = useCurrentFrame();
  if (f < start - 1 || f > end) return null;
  const out = tw(f, end - 10, end, 0, 1, E.in);
  return (
    <div style={{position: 'absolute', left: 0, right: 0, top, textAlign: 'center', opacity: 1 - out, transform: `translateY(${-out * 22}px)`}}>
      {eyebrow && <Mono style={{marginBottom: 22, opacity: tw(f, start, start + 12)}}>{eyebrow}</Mono>}
      <Words text={text} start={start} size={size} />
    </div>
  );
};

/* ================================================================== *
 * 1. Problem
 * ================================================================== */

const ChipIcon: React.FC<{kind: 'chat' | 'mail' | 'cloud'}> = ({kind}) => (
  <svg width={30} height={30} viewBox="0 0 28 28" fill="none" stroke={C.muted} strokeWidth={2.2} strokeLinejoin="round" strokeLinecap="round">
    {kind === 'chat' && <path d="M5 6h18a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H12l-5 4v-4H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z" />}
    {kind === 'mail' && <><rect x="3" y="6" width="22" height="16" rx="2.5" /><path d="M4 8l10 7 10-7" /></>}
    {kind === 'cloud' && <path d="M8.5 21h12a4.8 4.8 0 0 0 .6-9.6A6.8 6.8 0 0 0 8.2 10.3 5.4 5.4 0 0 0 8.5 21z" />}
  </svg>
);

const Problem: React.FC = () => {
  const f = useCurrentFrame();
  const chips = [
    {k: 'chat' as const, t: 'Message to self'},
    {k: 'mail' as const, t: 'Email draft'},
    {k: 'cloud' as const, t: 'Cloud upload'},
  ];
  const headOut = tw(f, 124, 150, 0, 1, E.in);
  return (
    <Scene dur={T.problem.dur} fadeIn={0}>
      <div style={{position: 'absolute', left: 0, right: 0, top: 250, textAlign: 'center', transform: `scale(${1 - headOut * 0.04})`}}>
        <Mono style={{marginBottom: 36, opacity: tw(f, 2, 16)}}>Mac + Android, every day</Mono>
        <Words text="Stop sending" start={6} size={128} />
        <Words text="things to yourself." start={13} size={128} color={C.muted2} />
      </div>

      <div style={{position: 'absolute', left: 0, right: 0, top: 690, display: 'flex', justifyContent: 'center', gap: 26}}>
        {chips.map((c, i) => {
          // Gravity drop (slow-in) → squash on landing → settle.
          const land = 40 + i * 7;
          const drop = tw(f, land - 12, land, -56, 0, E.in);
          const sq = impact(f, land, 0.2, 4, 1.8);
          // Strike-through, drawn left to right.
          const strike = tw(f, 84 + i * 6, 97 + i * 6, 0, 1, E.inOut);
          // Anticipation lift, then fall away with rotation.
          const s0 = 108 + i * 4;
          const lift = tw(f, s0, s0 + 7, 0, -16);
          const fall = tw(f, s0 + 7, s0 + 34, 0, 1, E.in);
          const y = drop + lift * (1 - fall) + fall * 760;
          const rot = fall * ((i - 1) * 26 + 10);
          return (
            <div key={c.t} style={{
              position: 'relative', display: 'flex', alignItems: 'center', gap: 14,
              height: 76, padding: '0 30px', borderRadius: 999,
              background: C.white, border: `1px solid ${C.divider}`,
              boxShadow: '0 10px 30px rgba(0,0,0,0.07)',
              transform: `translateY(${y}px) rotate(${rot}deg) scale(${1 + sq}, ${1 - sq})`,
              transformOrigin: 'center bottom',
              opacity: tw(f, land - 12, land - 7) * (1 - tw(f, s0 + 22, s0 + 34)),
            }}>
              <ChipIcon kind={c.k} />
              <span style={{fontFamily: FONT, fontSize: 28, fontWeight: 500, color: strike > 0.5 ? C.muted2 : C.ink, letterSpacing: '-0.01em'}}>{c.t}</span>
              <div style={{position: 'absolute', left: 22, right: 22, top: '50%', height: 3, borderRadius: 2, background: C.ink, transform: `scaleX(${strike})`, transformOrigin: 'left center'}} />
            </div>
          );
        })}
      </div>
    </Scene>
  );
};

/* ================================================================== *
 * 2. Brand
 * ================================================================== */

const Lockup: React.FC<{start: number; icon: number; word: number; wordMax: number}> = ({start, icon, word, wordMax}) => {
  const f = useCurrentFrame();
  const {fps} = useVideoConfig();
  // Exaggerated overshoot on the icon, draw-on for the clip, then the
  // wordmark slides out from behind the icon (overlapping action).
  const pop = spr(f, fps, start, {damping: 9, stiffness: 170, mass: 0.85});
  const draw = tw(f, start + 8, start + 34, 0, 1, E.inOut);
  const reveal = tw(f, start + 26, start + 50, 0, 1, E.inOut);
  const wordIn = tw(f, start + 30, start + 54);
  return (
    <div style={{display: 'flex', alignItems: 'center', justifyContent: 'center'}}>
      <div style={{position: 'relative'}}>
        {/* Secondary action: a soft ring ripples out as the icon lands. */}
        <div style={{
          position: 'absolute', left: '50%', top: '50%', width: icon, height: icon, borderRadius: '50%',
          border: `2px solid ${C.ink}`,
          transform: `translate(-50%, -50%) scale(${1 + tw(f, start + 4, start + 34, 0, 1.1)})`,
          opacity: 0.18 * (1 - tw(f, start + 4, start + 34)),
        }} />
        <div style={{transform: `scale(${pop}) rotate(${(1 - pop) * -14}deg)`}}>
          <AppIcon size={icon} draw={draw} />
        </div>
      </div>
      <div style={{maxWidth: reveal * wordMax, overflow: 'hidden', paddingLeft: reveal * icon * 0.24}}>
        <div style={{
          fontFamily: FONT, fontSize: word, fontWeight: 600, color: C.ink, letterSpacing: '-0.045em',
          whiteSpace: 'nowrap', lineHeight: 1, paddingBottom: word * 0.06,
          transform: `translateX(${(1 - wordIn) * -word * 0.5}px)`, opacity: wordIn,
        }}>
          Rayclip
        </div>
      </div>
    </div>
  );
};

const Brand: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <Scene dur={T.brand.dur}>
      <div style={{position: 'absolute', left: 0, right: 0, top: 380}}>
        <Lockup start={4} icon={196} word={168} wordMax={640} />
        <div style={{textAlign: 'center', marginTop: 52}}>
          <Words text="Clipboard & files for Mac + Android" start={50} size={44} weight={500} color={C.muted} tracking="-0.015em" stagger={3} />
        </div>
        <div style={{display: 'flex', justifyContent: 'center', gap: 14, marginTop: 38, opacity: tw(f, 66, 80), transform: `translateY(${(1 - tw(f, 66, 80)) * 12}px)`}}>
          {['QR or code', 'No accounts', 'End-to-end encrypted'].map((t) => (
            <span key={t} style={{fontFamily: MONO, fontSize: 18, color: C.muted, border: `1px solid ${C.divider}`, borderRadius: 6, padding: '9px 16px', background: C.white, letterSpacing: '0.02em'}}>{t}</span>
          ))}
        </div>
      </div>
    </Scene>
  );
};

/* ================================================================== *
 * 3. Sync — Mac → Android (automatic), Android → Mac (one tap)
 * ================================================================== */

const MAC = {x: 170, y: 300, w: 800};
const PHONE = {x: 1390, y: 240, w: 330, h: 660};
const PHONE_CENTER = {x: PHONE.x + PHONE.w / 2, y: 520};
const NOTCH_POINT = {x: MAC.x + MAC.w / 2, y: 336};
const TEXT_POINT = {x: 452, y: 566};

const Keycap: React.FC<{label: string; press: number; appear: number}> = ({label, press, appear}) => (
  <div style={{
    width: 66, height: 66, borderRadius: 14, background: C.white, border: `1px solid ${C.line}`,
    boxShadow: `0 ${6 - press * 5}px 0 ${C.line}`,
    transform: `translateY(${press * 5}px) scale(${appear * (1 + press * 0.04)}, ${appear * (1 - press * 0.08)})`,
    display: 'grid', placeItems: 'center', fontFamily: FONT, fontSize: 30, fontWeight: 600, color: C.ink,
  }}>{label}</div>
);

/** Card in flight: arc path + stretch along velocity + motion-blur ghosts. */
const Flight: React.FC<{
  start: number; end: number; a: {x: number; y: number}; ctrl: {x: number; y: number}; b: {x: number; y: number};
  render: (x: number, y: number, transform: string, opacity: number, shadow: number) => React.ReactNode;
  shrinkTo?: number; fadeAtEnd?: boolean;
}> = ({start, end, a, ctrl, b, render, shrinkTo = 1, fadeAtEnd = false}) => {
  const f = useCurrentFrame();
  if (f < start || f > end + (fadeAtEnd ? 0 : 1)) return null;
  const nodes: React.ReactNode[] = [];
  [6, 4, 2, 0].forEach((lag, i) => {
    const m = arc(f - lag, start, end, a, ctrl, b);
    if (lag > 0 && (m.speed < 4 || f - lag < start)) return;
    const sc = interpolate(m.progress, [0.62, 1], [1, shrinkTo], cl);
    const op = lag === 0 ? (fadeAtEnd ? 1 - tw(m.progress, 0.86, 1) : 1) : [0.05, 0.09, 0.15][i];
    nodes.push(
      <React.Fragment key={lag}>
        {render(m.x, m.y, `${m.smear} rotate(${m.tilt}deg) scale(${sc})`, op, 1 - m.progress * 0.4)}
      </React.Fragment>,
    );
  });
  return <>{nodes}</>;
};

const Sync: React.FC = () => {
  const f = useCurrentFrame();
  const {fps} = useVideoConfig();

  // Staging: devices enter from their own sides.
  const macIn = spr(f, fps, 0, {damping: 16, stiffness: 120});
  const phoneIn = spr(f, fps, 5, {damping: 15, stiffness: 120});

  // Beat 1 — select + ⌘C on the Mac.
  const select = tw(f, 26, 40, 0, 1, E.inOut);
  const keysIn = spr(f, fps, 28, {damping: 13, stiffness: 200});
  const cmdPress = tw(f, 42, 45) * (1 - tw(f, 52, 56));
  const cPress = tw(f, 46, 49) * (1 - tw(f, 52, 56));
  const keysOut = tw(f, 66, 76, 0, 1, E.in);

  // Card 1 — pops out of the text, anticipates, arcs to the phone.
  const c1Pop = spr(f, fps, 52, {damping: 12, stiffness: 220});
  const c1Antic = f < 68 ? Math.max(0, -antic(f, 56, 68, 0.2)) : 0;
  const c1Land = 100;
  const c1Sq = impact(f, c1Land, 0.2, 4, 1.8);
  const c1Settle = tw(f, c1Land, c1Land + 12);
  const c1Out = tw(f, 134, 144, 0, 1, E.in);

  // Phone follow-through when the card lands.
  const phoneBump = impact(f, c1Land, 10, 6, 2.6) + impact(f, 196, -4, 6, 2.6);
  const phoneRot = impact(f, c1Land, 1.4, 7, 3);
  const toast = spr(f, fps, c1Land + 6, {damping: 13, stiffness: 190}) * (1 - tw(f, 128, 136, 0, 1, E.in));

  // Beat 2 — one tap on the floating bubble.
  const bubbleIn = spr(f, fps, 136, {damping: 10, stiffness: 200});
  const press = tw(f, 150, 154) * (1 - tw(f, 155, 161, 0, 1, E.brand));
  const finger = arc(f, 136, 150, {x: 1830, y: 960}, {x: 1830, y: 700}, {x: 1672, y: 650});
  const fingerAway = arc(f, 158, 172, {x: 1672, y: 650}, {x: 1760, y: 720}, {x: 1860, y: 980});
  const ripple = tw(f, 154, 180);

  // Card 2 — phone → Mac notch.
  const c2Pop = spr(f, fps, 156, {damping: 12, stiffness: 220});
  const c2Antic = f < 166 ? Math.max(0, -antic(f, 158, 166, 0.2)) : 0;

  // Notch absorbs the card and expands (overshoot, then settle).
  const nP = spr(f, fps, 196, {damping: 11, stiffness: 150});
  const nSq = impact(f, 196, 0.06, 4, 1.8);
  const notch = {w: 150 + nP * 290, h: 34 + nP * 90, sx: 1 + nSq, sy: 1 - nSq};
  const macBump = impact(f, 198, 5, 6, 2.6);

  return (
    <Scene dur={T.sync.dur}>
      <Caption text="Copy on your Mac." start={10} end={110} top={96} eyebrow="Mac → Android · automatic" />
      <Caption text="It's already on your phone." start={110} end={156} top={96} eyebrow="Mac → Android · automatic" />
      <Caption text="One tap sends it back." start={158} end={240} top={96} eyebrow="Android → Mac · one tap" />

      <Mac
        x={MAC.x} y={MAC.y} w={MAC.w} notch={notch}
        style={{transform: `translateX(${(1 - macIn) * -260}px) translateY(${macBump}px)`, opacity: Math.min(1, macIn * 1.6)}}
        notchContent={
          <div style={{position: 'absolute', inset: 0, padding: '30px 34px 0', display: 'flex', alignItems: 'center', gap: 18, opacity: tw(f, 204, 212)}}>
            <div style={{width: 58, height: 58, borderRadius: 14, background: '#262626', display: 'grid', placeItems: 'center', flex: 'none', transform: `scale(${spr(f, fps, 202, {damping: 10, stiffness: 220})})`}}>
              <Paperclip size={44} width={8} />
            </div>
            <div style={{transform: `translateY(${(1 - tw(f, 206, 216)) * 10}px)`}}>
              <div style={{fontFamily: MONO, fontSize: 13, letterSpacing: '0.14em', color: 'rgba(255,255,255,0.55)'}}>RECEIVED FROM PIXEL</div>
              <div style={{fontSize: 24, fontWeight: 600, marginTop: 4, whiteSpace: 'nowrap', letterSpacing: '-0.01em'}}>Meet at 7:30 pm</div>
            </div>
          </div>
        }
      >
        {/* A document window on the Mac */}
        <div style={{position: 'absolute', left: 58, top: 92, width: 540, height: 300, background: C.white, borderRadius: 14, border: `1px solid ${C.divider}`, boxShadow: '0 14px 34px rgba(0,0,0,0.06)'}}>
          <div style={{display: 'flex', gap: 8, padding: '16px 18px'}}>{[0, 1, 2].map((i) => <i key={i} style={{width: 12, height: 12, borderRadius: 6, background: '#D9D9D9'}} />)}</div>
          <div style={{padding: '8px 40px'}}>
            <div style={{width: 220, height: 12, borderRadius: 6, background: '#E6E6E6'}} />
            <div style={{position: 'relative', display: 'inline-block', marginTop: 30, padding: '4px 6px', marginLeft: -6}}>
              <div style={{position: 'absolute', inset: 0, background: 'rgba(23,23,23,0.12)', borderRadius: 6, transform: `scaleX(${select})`, transformOrigin: 'left'}} />
              <span style={{position: 'relative', fontFamily: FONT, fontSize: 32, fontWeight: 600, color: C.ink, letterSpacing: '-0.02em'}}>rayclip.app/download</span>
            </div>
            <div style={{width: 380, height: 12, borderRadius: 6, background: '#E6E6E6', marginTop: 30}} />
            <div style={{width: 300, height: 12, borderRadius: 6, background: '#E6E6E6', marginTop: 16}} />
          </div>
        </div>
        <div style={{position: 'absolute', right: 56, bottom: 60, display: 'flex', gap: 12, opacity: 1 - keysOut, transform: `translateY(${keysOut * 16}px)`}}>
          <Keycap label="⌘" press={cmdPress} appear={keysIn} />
          <Keycap label="C" press={cPress} appear={keysIn} />
        </div>
      </Mac>

      <Phone
        x={PHONE.x} y={PHONE.y} w={PHONE.w} h={PHONE.h}
        style={{transform: `translateX(${(1 - phoneIn) * 300}px) translateY(${phoneBump}px) rotate(${phoneRot}deg)`, opacity: Math.min(1, phoneIn * 1.6), transformOrigin: 'center bottom'}}
      >
        <div style={{position: 'absolute', left: 28, right: 28, top: 70}}>
          <div style={{fontFamily: FONT, fontSize: 34, fontWeight: 600, color: C.ink, letterSpacing: '-0.03em'}}>Notes</div>
          {[210, 250, 170, 230, 140].map((w, i) => (
            <div key={i} style={{width: w, height: 11, borderRadius: 6, background: '#E3E3E3', marginTop: i === 0 ? 26 : 18}} />
          ))}
        </div>
        {/* Toast after the clip lands */}
        <div style={{
          position: 'absolute', left: '50%', bottom: 58, transform: `translateX(-50%) translateY(${(1 - toast) * 30}px) scale(${0.8 + toast * 0.2})`,
          opacity: Math.min(1, toast * 1.4), background: C.ink, color: C.white, borderRadius: 999,
          padding: '14px 22px', fontFamily: FONT, fontSize: 17, fontWeight: 600, whiteSpace: 'nowrap',
        }}>Copied from MacBook</div>
        {/* Floating send bubble */}
        <div style={{
          position: 'absolute', right: 12, top: 380, width: 72, height: 72, borderRadius: 36, background: C.ink,
          boxShadow: '0 14px 30px rgba(0,0,0,0.25)', display: 'grid', placeItems: 'center',
          transform: `scale(${bubbleIn * (1 - press * 0.16)}, ${bubbleIn * (1 - press * 0.22)})`,
        }}>
          <svg width={30} height={30} viewBox="0 0 24 24" fill="none" stroke={C.white} strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round">
            <path d="M12 19V5M5 12l7-7 7 7" />
          </svg>
        </div>
      </Phone>

      {/* Ripple from the tap */}
      {ripple > 0 && ripple < 1 && (
        <div style={{position: 'absolute', left: 1672, top: 656, width: 80, height: 80, borderRadius: '50%', border: `3px solid ${C.ink}`, transform: `translate(-50%, -50%) scale(${1 + ripple * 1.6})`, opacity: 0.4 * (1 - ripple)}} />
      )}

      {/* Finger */}
      {f >= 136 && f <= 172 && (() => {
        const p = f < 158 ? finger : fingerAway;
        return <div style={{position: 'absolute', left: p.x, top: p.y, width: 70, height: 70, borderRadius: '50%', background: 'rgba(23,23,23,0.14)', border: '2px solid rgba(23,23,23,0.3)', transform: `translate(-50%, -50%) scale(${1 - press * 0.2})`, zIndex: 60}} />;
      })()}

      {/* Card 1: pop + anticipation, before flight */}
      {f >= 52 && f < 68 && (
        <ClipCard x={TEXT_POINT.x} y={TEXT_POINT.y + c1Antic * 60} label="TEXT" text="rayclip.app/download"
          transform={`scale(${0.7 + c1Pop * 0.3}) scale(${1 + c1Antic * 0.4}, ${1 - c1Antic * 0.5})`}
          opacity={Math.min(1, c1Pop * 2)} shadow={c1Pop} />
      )}
      <Flight start={68} end={c1Land} a={TEXT_POINT} ctrl={{x: 1010, y: 90}} b={PHONE_CENTER}
        render={(x, y, t, o, s) => <ClipCard x={x} y={y} label="TEXT" text="rayclip.app/download" transform={t} opacity={o} shadow={s} />} />
      {f > c1Land && (
        <ClipCard x={PHONE_CENTER.x} y={PHONE_CENTER.y + phoneBump} label="FROM MACBOOK" text="rayclip.app/download" width={336}
          transform={`scale(${lerp(1, 0.8, c1Settle)}) scale(${1 + c1Sq}, ${1 - c1Sq})`} opacity={1 - c1Out} shadow={0.6} />
      )}

      {/* Card 2: phone → notch */}
      {f >= 156 && f < 166 && (
        <ClipCard x={PHONE_CENTER.x} y={PHONE_CENTER.y + c2Antic * 60} label="TEXT" text="Meet at 7:30 pm" width={280}
          transform={`scale(${0.7 + c2Pop * 0.3}) scale(${1 + c2Antic * 0.4}, ${1 - c2Antic * 0.5})`}
          opacity={Math.min(1, c2Pop * 2)} shadow={c2Pop} />
      )}
      <Flight start={166} end={198} a={PHONE_CENTER} ctrl={{x: 1080, y: 70}} b={NOTCH_POINT} shrinkTo={0.25} fadeAtEnd
        render={(x, y, t, o, s) => <ClipCard x={x} y={y} label="TEXT" text="Meet at 7:30 pm" width={280} transform={t} opacity={o} shadow={s} />} />
    </Scene>
  );
};

/* ================================================================== *
 * 4. What moves
 * ================================================================== */

const FlyerFrame: React.FC<{x: number; y: number; transform: string; opacity: number; children: React.ReactNode}> = ({x, y, transform, opacity, children}) => (
  <div style={{position: 'absolute', left: x, top: y, transform: `translate(-50%, -50%) ${transform}`, opacity, zIndex: 50}}>{children}</div>
);

const ShotCard = () => (
  <div style={{width: 270, height: 176, background: C.white, borderRadius: 18, padding: 9, boxShadow: '0 26px 50px rgba(0,0,0,0.16)', border: `1px solid ${C.divider}`}}>
    <div style={{width: '100%', height: '100%', borderRadius: 11, overflow: 'hidden'}}><Photo /></div>
  </div>
);

const FileCard = () => (
  <div style={{width: 250, height: 176, background: C.white, borderRadius: 18, padding: 22, boxShadow: '0 26px 50px rgba(0,0,0,0.16)', border: `1px solid ${C.divider}`, fontFamily: FONT}}>
    <div style={{width: 60, height: 60, borderRadius: 13, background: C.ink, color: C.white, display: 'grid', placeItems: 'center', fontFamily: MONO, fontWeight: 700, fontSize: 17}}>ZIP</div>
    <div style={{fontSize: 22, fontWeight: 600, color: C.ink, marginTop: 18, letterSpacing: '-0.01em'}}>Brand-kit.zip</div>
    <div style={{fontFamily: MONO, fontSize: 14, color: C.muted2, marginTop: 4}}>18.4 MB</div>
  </div>
);

const Moves: React.FC = () => {
  const f = useCurrentFrame();
  const {fps} = useVideoConfig();
  const starts = [16, 54, 92];
  const travel = 28;
  const arrive = starts.map((s) => s + travel);
  const from = {x: 1990, y: 1150};
  const ctrl = {x: 1910, y: 190};
  const to = {x: 960, y: 96};

  // Notch grows in, then expands on the first arrival, pulsing on each one.
  const nIn = spr(f, fps, 2, {damping: 14, stiffness: 160});
  const nExp = spr(f, fps, arrive[0], {damping: 11, stiffness: 150});
  const pulse = arrive.reduce((acc, a) => acc + impact(f, a, 0.07, 4, 1.8), 0);
  const w = 250 + nExp * 420;
  const h = (40 + nExp * 116) * nIn;
  const active = arrive.filter((a) => f >= a).length - 1;
  const contentOpacity = (i: number) => (active === i ? tw(f, arrive[i] + 2, arrive[i] + 10) : 0);
  const progress = tw(f, arrive[2] + 4, arrive[2] + 30, 0, 1, E.inOut);

  const words = ['Text.', 'Screenshots.', 'Files.'];

  return (
    <Scene dur={T.moves.dur}>
      {/* Notch */}
      <div style={{
        position: 'absolute', left: '50%', top: 0, width: w, height: h, background: C.notch,
        borderRadius: `0 0 ${Math.min(38, h * 0.4)}px ${Math.min(38, h * 0.4)}px`,
        transform: `translateX(-50%) scale(${1 + pulse}, ${1 - pulse})`, transformOrigin: 'top center',
        boxShadow: '0 26px 60px rgba(0,0,0,0.22)', overflow: 'hidden', color: C.white, fontFamily: FONT, zIndex: 40,
      }}>
        <div style={{position: 'absolute', inset: 0, padding: '34px 40px 0', display: 'flex', alignItems: 'center', gap: 22, opacity: contentOpacity(0)}}>
          <div style={{width: 72, height: 72, borderRadius: 16, background: '#262626', display: 'grid', placeItems: 'center'}}><Paperclip size={54} width={8} /></div>
          <div>
            <div style={{fontFamily: MONO, fontSize: 14, letterSpacing: '0.14em', color: 'rgba(255,255,255,0.55)'}}>TEXT RECEIVED</div>
            <div style={{fontSize: 28, fontWeight: 600, marginTop: 4}}>rayclip.app/download</div>
          </div>
        </div>
        <div style={{position: 'absolute', inset: 0, padding: '34px 40px 0', display: 'flex', alignItems: 'center', gap: 22, opacity: contentOpacity(1)}}>
          <div style={{width: 118, height: 76, borderRadius: 11, overflow: 'hidden', flex: 'none'}}><Photo /></div>
          <div>
            <div style={{fontSize: 24, fontWeight: 600}}>Screenshot from Pixel</div>
            <div style={{display: 'flex', gap: 10, marginTop: 12}}>
              <span style={{background: C.white, color: C.ink, borderRadius: 999, padding: '7px 20px', fontSize: 16, fontWeight: 600}}>Copy</span>
              <span style={{background: '#2A2A2A', color: C.white, borderRadius: 999, padding: '7px 20px', fontSize: 16, fontWeight: 600}}>Open</span>
            </div>
          </div>
        </div>
        <div style={{position: 'absolute', inset: 0, padding: '34px 40px 0', display: 'flex', alignItems: 'center', gap: 22, opacity: contentOpacity(2)}}>
          <div style={{width: 72, height: 72, borderRadius: 16, background: C.white, color: C.ink, display: 'grid', placeItems: 'center', fontFamily: MONO, fontWeight: 700, fontSize: 19, flex: 'none'}}>ZIP</div>
          <div style={{flex: 1}}>
            <div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'baseline'}}>
              <span style={{fontSize: 24, fontWeight: 600}}>Brand-kit.zip</span>
              <span style={{fontFamily: MONO, fontSize: 15, color: 'rgba(255,255,255,0.6)'}}>{Math.round(progress * 100)}%</span>
            </div>
            <div style={{height: 8, borderRadius: 4, background: '#2A2A2A', marginTop: 14, overflow: 'hidden'}}>
              <div style={{height: '100%', width: `${progress * 100}%`, background: C.white, borderRadius: 4}} />
            </div>
          </div>
        </div>
      </div>

      {/* Flyers */}
      {starts.map((s, i) => (
        <Flight key={i} start={s} end={s + travel} a={from} ctrl={ctrl} b={to} shrinkTo={0.22} fadeAtEnd
          render={(x, y, t, o, sh) => i === 0
            ? <ClipCard x={x} y={y} label="TEXT" text="rayclip.app/download" width={340} transform={t} opacity={o} shadow={sh} />
            : <FlyerFrame x={x} y={y} transform={t} opacity={o}>{i === 1 ? <ShotCard /> : <FileCard />}</FlyerFrame>} />
      ))}

      {/* Words light up as each item lands */}
      <div style={{position: 'absolute', left: 0, right: 0, top: 440, textAlign: 'center'}}>
        <Mono style={{opacity: tw(f, 6, 18), marginBottom: 30}}>What moves</Mono>
        <div style={{display: 'flex', justifyContent: 'center', gap: 44}}>
          {words.map((wd, i) => {
            const s = spr(f, fps, arrive[i], {damping: 10, stiffness: 190});
            const base = tw(f, 4 + i * 4, 18 + i * 4);
            return (
              <span key={wd} style={{
                fontFamily: FONT, fontSize: 128, fontWeight: 600, letterSpacing: '-0.045em', color: C.ink, lineHeight: 1,
                opacity: base * (0.12 + 0.88 * Math.min(1, s)),
                transform: `translateY(${(1 - Math.min(1, s)) * 16 + (1 - base) * 30}px) scale(${0.96 + s * 0.04})`,
                display: 'inline-block',
              }}>{wd}</span>
            );
          })}
        </div>
        <div style={{marginTop: 50}}>
          <Words text="Between your Mac and Android. No cables, no chats, no cloud drive." start={128} size={34} weight={500} color={C.muted} tracking="-0.01em" stagger={2} />
        </div>
      </div>
    </Scene>
  );
};

/* ================================================================== *
 * 5. Secure — pair with a code, encrypted end to end
 * ================================================================== */

const CIPHER = 'Qm9sL3J2eE1rZlcy7xZ2';
const PLAIN = 'rayclip.app/download';

const Secure: React.FC = () => {
  const f = useCurrentFrame();
  const {fps} = useVideoConfig();
  const digits = '482917'.split('');
  const boxX = (i: number) => 960 - 404 + i * 132 + (i >= 3 ? 32 : 0) + 58;

  // Boxes spread (anticipation) then collapse into the lock.
  const spread = tw(f, 62, 68) * (1 - tw(f, 68, 82, 0, 1, E.in));
  const collapse = tw(f, 68, 82, 0, 1, E.in);

  const lockIn = spr(f, fps, 78, {damping: 9, stiffness: 190});
  const shackle = tw(f, 92, 98, 0, 1, E.in);
  const lockSq = impact(f, 98, 0.12, 4, 1.8);
  const lockUp = tw(f, 104, 122, 0, 1, E.inOut);
  const lockY = lerp(520, 418, lockUp);
  const lockScale = lockIn * lerp(1, 0.52, lockUp);

  const nodes = [
    {x: 480, label: 'Mac', d: 108},
    {x: 960, label: 'Relay', d: 112},
    {x: 1440, label: 'Android', d: 116},
  ];
  const lineDraw = tw(f, 110, 128, 0, 1, E.inOut);
  const pT = E.inOut(interpolate(f, [116, 150], [0, 1], cl));
  const packetX = lerp(480, 1440, pT);
  const packetY = 640 - Math.sin(pT * Math.PI) * 26;
  const scrambled = PLAIN.split('').map((ch, i) => {
    const n = PLAIN.length;
    const inAt = 0.14 + (i / n) * 0.12;
    const outAt = 0.74 + (i / n) * 0.12;
    return pT > inAt && pT < outAt ? CIPHER[i] : ch;
  }).join('');
  const encrypted = pT > 0.2 && pT < 0.8;

  return (
    <Scene dur={T.secure.dur}>
      <Caption text="Pair once with a code." start={4} end={86} top={150} eyebrow="Pairing" />
      <Caption text="Encrypted end to end." start={86} end={174} top={150} eyebrow="Security" />

      {/* Six digit boxes */}
      {collapse < 1 && digits.map((d, i) => {
        const b = spr(f, fps, 8 + i * 3, {damping: 14, stiffness: 170});
        const dropAt = 22 + i * 5;
        const dy = tw(f, dropAt - 8, dropAt, -70, 0, E.in);
        const sq = impact(f, dropAt, 0.18, 4, 1.8);
        const x0 = boxX(i);
        const x = lerp(x0 + (x0 - 960) * 0.08 * spread, 960, collapse);
        const filling = f >= dropAt - 8 && f < dropAt + 6;
        return (
          <div key={i} style={{
            position: 'absolute', left: x, top: 520, width: 116, height: 148,
            transform: `translate(-50%, -50%) translateY(${(1 - b) * 50}px) scale(${1 - collapse * 0.8})`,
            opacity: Math.min(1, b * 2) * (1 - tw(f, 76, 82)),
            borderRadius: 12, background: C.white, border: `2px solid ${filling ? C.ink : C.divider}`,
            boxShadow: '0 12px 30px rgba(0,0,0,0.06)', display: 'grid', placeItems: 'center', overflow: 'hidden',
          }}>
            <span style={{
              fontFamily: MONO, fontSize: 76, fontWeight: 600, color: C.ink,
              opacity: f >= dropAt - 8 ? 1 : 0,
              transform: `translateY(${dy}px) scale(${1 + sq}, ${1 - sq})`, transformOrigin: 'center bottom', display: 'inline-block',
            }}>{d}</span>
          </div>
        );
      })}

      {/* Lock */}
      {f >= 78 && (
        <div style={{position: 'absolute', left: 960, top: lockY, transform: `translate(-50%, -50%) scale(${lockScale})`, width: 180, height: 220}}>
          <svg width={180} height={120} viewBox="0 0 180 120" style={{position: 'absolute', left: 0, top: -12, transform: `translateY(${(1 - shackle) * -34}px)`}}>
            <path d="M42 120 V66 a48 48 0 0 1 96 0 V120" fill="none" stroke={C.ink} strokeWidth={20} strokeLinecap="round" />
          </svg>
          <div style={{
            position: 'absolute', left: 0, bottom: 0, width: 180, height: 140, borderRadius: 28,
            background: 'linear-gradient(160deg, #2B2B2B, #121212 70%)',
            transform: `scale(${1 + lockSq}, ${1 - lockSq})`, transformOrigin: 'center bottom',
            display: 'grid', placeItems: 'center',
          }}>
            <div style={{position: 'relative', width: 26, height: 52}}>
              <div style={{position: 'absolute', left: 0, top: 0, width: 26, height: 26, borderRadius: 13, background: C.white}} />
              <div style={{position: 'absolute', left: 8, top: 18, width: 10, height: 30, borderRadius: 5, background: C.white}} />
            </div>
          </div>
        </div>
      )}

      {/* Mac → Relay → Android pipeline */}
      {f >= 106 && (
        <>
          <div style={{position: 'absolute', left: 480, top: 640, width: 960, height: 0, borderTop: `3px dashed ${C.line}`, transform: `scaleX(${lineDraw})`, transformOrigin: 'left'}} />
          {nodes.map((n) => {
            const s = spr(f, fps, n.d, {damping: 12, stiffness: 200});
            return (
              <div key={n.label} style={{position: 'absolute', left: n.x, top: 640, transform: `translate(-50%, -50%) scale(${s})`, textAlign: 'center'}}>
                <div style={{background: C.white, border: `1px solid ${C.line}`, borderRadius: 999, padding: '14px 28px', fontFamily: FONT, fontSize: 26, fontWeight: 600, color: C.ink, whiteSpace: 'nowrap'}}>{n.label}</div>
              </div>
            );
          })}
          <div style={{position: 'absolute', left: 960, top: 700, transform: 'translateX(-50%)', opacity: tw(f, 126, 138), whiteSpace: 'nowrap'}}>
            <Mono size={16}>sees ciphertext only</Mono>
          </div>
          {pT > 0 && pT < 1 && (
            <div style={{
              position: 'absolute', left: packetX, top: packetY - 58, transform: 'translate(-50%, -50%)',
              background: encrypted ? C.ink : C.white, color: encrypted ? C.white : C.ink,
              border: `1px solid ${encrypted ? C.ink : C.line}`, borderRadius: 10, padding: '10px 18px',
              fontFamily: MONO, fontSize: 21, fontWeight: 500, whiteSpace: 'nowrap', zIndex: 20,
              boxShadow: '0 12px 28px rgba(0,0,0,0.14)',
            }}>{scrambled}</div>
          )}
        </>
      )}

      <div style={{position: 'absolute', left: 0, right: 0, top: 820, textAlign: 'center', opacity: tw(f, 128, 142), transform: `translateY(${(1 - tw(f, 128, 142)) * 10}px)`}}>
        <Mono size={18} color={C.muted}>AES-256-GCM · per-pair key · no accounts</Mono>
      </div>
    </Scene>
  );
};

/* ================================================================== *
 * 6. Finale
 * ================================================================== */

const Finale: React.FC = () => {
  const f = useCurrentFrame();
  const {fps} = useVideoConfig();
  const b1 = spr(f, fps, 40, {damping: 11, stiffness: 190});
  const b2 = spr(f, fps, 46, {damping: 11, stiffness: 190});
  return (
    <Scene dur={T.finale.dur + 20}>
      <div style={{position: 'absolute', left: 0, right: 0, top: 290}}>
        <Lockup start={2} icon={150} word={128} wordMax={500} />
        <div style={{textAlign: 'center', marginTop: 56}}>
          <Words text="Mac and Android, finally connected." start={26} size={62} weight={600} stagger={3} />
        </div>
        <div style={{display: 'flex', justifyContent: 'center', gap: 16, marginTop: 50}}>
          <div style={{transform: `scale(${b1})`, background: C.ink, color: C.white, borderRadius: 999, padding: '20px 36px', fontFamily: FONT, fontSize: 25, fontWeight: 600}}>Get it on Google Play</div>
          <div style={{transform: `scale(${b2})`, background: C.white, color: C.ink, border: `1px solid ${C.line}`, borderRadius: 999, padding: '20px 36px', fontFamily: FONT, fontSize: 25, fontWeight: 600}}>Mac app is free</div>
        </div>
        <div style={{textAlign: 'center', marginTop: 40, opacity: tw(f, 58, 72)}}>
          <Mono size={18}>rayclip.app · $5 one-time · no accounts</Mono>
        </div>
      </div>
    </Scene>
  );
};

/* ================================================================== */

export const RayclipMotion: React.FC = () => {
  useBrandFonts();
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{background: C.bg, fontFamily: FONT, overflow: 'hidden'}}>
      <Audio src={staticFile('soundtrack.wav')} volume={interpolate(f, [0, 12, MOTION_DURATION - 24, MOTION_DURATION], [0, 0.6, 0.6, 0], cl)} />
      <Backdrop />
      <Sequence from={T.problem.from} durationInFrames={T.problem.dur}><Problem /></Sequence>
      <Sequence from={T.brand.from} durationInFrames={T.brand.dur}><Brand /></Sequence>
      <Sequence from={T.sync.from} durationInFrames={T.sync.dur}><Sync /></Sequence>
      <Sequence from={T.moves.from} durationInFrames={T.moves.dur}><Moves /></Sequence>
      <Sequence from={T.secure.from} durationInFrames={T.secure.dur}><Secure /></Sequence>
      <Sequence from={T.finale.from} durationInFrames={T.finale.dur}><Finale /></Sequence>
    </AbsoluteFill>
  );
};
