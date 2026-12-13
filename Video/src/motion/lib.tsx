import React, {useEffect, useState} from 'react';
import {
  AbsoluteFill, Easing, continueRender, delayRender, interpolate, spring,
  staticFile, useCurrentFrame,
} from 'remotion';

/* ------------------------------------------------------------------ *
 * Brand tokens — mirrored from website/src/app/globals.css and the
 * Mac app's RayClipTheme.swift. Rayclip is strictly monochrome: ink on
 * white, with the black notch/app icon as the only solid dark mass.
 * ------------------------------------------------------------------ */
export const C = {
  bg: '#FFFFFF',          // --background
  ink: '#171717',         // --foreground / --accent
  muted: '#4D4D4D',       // --muted
  muted2: '#7D7D7D',      // --muted-2
  divider: 'rgba(0,0,0,0.08)', // --divider
  line: 'rgba(0,0,0,0.21)',    // --gray-alpha-500
  panel2: '#FAFAFA',      // --panel-2
  appBg: '#F6F6F7',       // Mac rayClipAppBackground
  notch: '#000000',       // Mac notchSurface
  white: '#FFFFFF',
};

export const FONT = "'Geist', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif";
export const MONO = "'Geist Mono', ui-monospace, 'SF Mono', Menlo, monospace";

/* Fonts: Geist (the website's typeface). Loaded once per page; every mount
 * of the film holds rendering until it's ready (with a safety timeout so a
 * slow font can never stall a render). */
let fontsPromise: Promise<void> | null = null;
const loadBrandFonts = () => {
  if (fontsPromise) return fontsPromise;
  const faces = [
    new FontFace('Geist', `url(${staticFile('fonts/geist-latin.woff2')}) format('woff2')`, {weight: '100 900'}),
    new FontFace('Geist Mono', `url(${staticFile('fonts/geist-mono-latin.woff2')}) format('woff2')`, {weight: '100 900'}),
  ];
  fontsPromise = Promise.all(faces.map((f) => f.load())).then((loaded) => {
    const set = document.fonts as unknown as {add: (f: FontFace) => void};
    loaded.forEach((f) => set.add(f));
  });
  return fontsPromise;
};

export const useBrandFonts = () => {
  const [handle] = useState(() => delayRender('Loading Geist', {timeoutInMilliseconds: 60000}));
  useEffect(() => {
    let done = false;
    const finish = () => { if (!done) { done = true; continueRender(handle); } };
    loadBrandFonts().then(finish, finish);
    const t = setTimeout(finish, 8000);
    return () => { clearTimeout(t); finish(); };
  }, [handle]);
};

/* ------------------------------------------------------------------ *
 * Timing + easing
 * ------------------------------------------------------------------ */
const cl = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;

export const E = {
  /** Website UI easing — tiny overshoot (cubic-bezier(.175,.885,.32,1.1)). */
  brand: Easing.bezier(0.175, 0.885, 0.32, 1.1),
  /** Slow-out: fast start, long settle. For entrances and text. */
  out: Easing.bezier(0.16, 1, 0.3, 1),
  /** Slow-in / slow-out: travel between two held poses. */
  inOut: Easing.bezier(0.65, 0, 0.35, 1),
  /** Slow-in: gravity, exits. */
  in: Easing.bezier(0.55, 0, 1, 0.45),
};

/** Tween a value between frames a→b. */
export const tw = (f: number, a: number, b: number, from = 0, to = 1, easing = E.out) =>
  interpolate(f, [a, b], [from, to], {...cl, easing});

/** Physical spring (overshoot = exaggeration, settle = follow-through). */
export const spr = (f: number, fps: number, delay = 0,
  cfg: {damping?: number; stiffness?: number; mass?: number} = {}) =>
  spring({frame: f - delay, fps, config: {damping: 12, stiffness: 160, mass: 0.9, ...cfg}});

/** Anticipation: dips the opposite way before committing to the move. */
export const antic = (f: number, start: number, end: number, dip = 0.14) => {
  const mid = start + (end - start) * 0.3;
  if (f <= mid) return interpolate(f, [start, mid], [0, -dip], {...cl, easing: E.out});
  return interpolate(f, [mid, end], [-dip, 1], {...cl, easing: E.inOut});
};

/** Damped oscillation after an impact — squash on landing, then settle. */
export const impact = (f: number, at: number, amount = 0.2, decay = 5, freq = 2.3) => {
  if (f < at) return 0;
  const t = f - at;
  return amount * Math.exp(-t / decay) * Math.cos(t / freq);
};

/** Volume-preserving squash/stretch (s > 0 stretches along Y). */
export const squash = (s: number) => `scale(${1 / (1 + s)}, ${1 + s})`;

export type P = {x: number; y: number};
const bez = (t: number, a: P, b: P, c: P): P => ({
  x: (1 - t) ** 2 * a.x + 2 * (1 - t) * t * b.x + t * t * c.x,
  y: (1 - t) ** 2 * a.y + 2 * (1 - t) * t * b.y + t * t * c.y,
});

/**
 * Travel along a curved arc (never a straight line) with slow-in/slow-out,
 * stretching along the velocity vector while moving fast.
 */
export const arc = (f: number, start: number, end: number, a: P, ctrl: P, b: P, easing = E.inOut) => {
  const at = (fr: number) => bez(easing(interpolate(fr, [start, end], [0, 1], cl)), a, ctrl, b);
  const p = at(f);
  const prev = at(f - 1);
  const dx = p.x - prev.x;
  const dy = p.y - prev.y;
  const speed = Math.hypot(dx, dy);
  const stretch = Math.min(speed / 80, 0.2);
  const angle = (Math.atan2(dy, dx) * 180) / Math.PI;
  const progress = interpolate(f, [start, end], [0, 1], cl);
  // Stretch along the direction of travel without rotating the content.
  const smear = speed > 0.5
    ? `rotate(${angle}deg) scale(${1 + stretch}, ${1 / (1 + stretch)}) rotate(${-angle}deg)`
    : '';
  const tilt = Math.max(-8, Math.min(8, dx * 0.22));
  return {...p, smear, tilt, progress, speed, at};
};

/* ------------------------------------------------------------------ *
 * Primitives
 * ------------------------------------------------------------------ */

export const Backdrop: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{background: C.bg}}>
      <AbsoluteFill
        style={{
          backgroundImage: 'radial-gradient(rgba(0,0,0,0.075) 1.2px, transparent 1.4px)',
          backgroundSize: '38px 38px',
          backgroundPosition: `${-f * 0.12}px ${-f * 0.06}px`,
          maskImage: 'radial-gradient(ellipse 70% 65% at 50% 50%, black 20%, transparent 85%)',
          WebkitMaskImage: 'radial-gradient(ellipse 70% 65% at 50% 50%, black 20%, transparent 85%)',
        }}
      />
    </AbsoluteFill>
  );
};

/** Scene wrapper: overlapping crossfade + a small lift on exit. */
export const Scene: React.FC<{dur: number; children: React.ReactNode; fadeIn?: number}> = ({dur, children, fadeIn = 12}) => {
  const f = useCurrentFrame();
  const inP = fadeIn === 0 ? 1 : tw(f, 0, fadeIn);
  const outP = tw(f, dur - 14, dur, 0, 1, E.in);
  return (
    <AbsoluteFill style={{opacity: Math.min(inP, 1 - outP), transform: `translateY(${-outP * 28}px)`}}>
      {children}
    </AbsoluteFill>
  );
};

/** Words rise out of a mask one by one (overlapping action). */
export const Words: React.FC<{
  text: string; start: number; size: number; stagger?: number; dur?: number;
  weight?: number; color?: string; tracking?: string; font?: string; style?: React.CSSProperties;
}> = ({text, start, size, stagger = 4, dur = 20, weight = 600, color = C.ink, tracking = '-0.035em', font = FONT, style}) => {
  const f = useCurrentFrame();
  return (
    <div style={{fontFamily: font, fontSize: size, fontWeight: weight, color, letterSpacing: tracking, lineHeight: 1.04, ...style}}>
      {text.split(' ').map((w, i) => {
        const p = tw(f, start + i * stagger, start + i * stagger + dur);
        return (
          <span key={i} style={{display: 'inline-block', overflow: 'hidden', verticalAlign: 'top', paddingBottom: size * 0.14, marginBottom: -size * 0.14, marginRight: '0.24em'}}>
            <span style={{display: 'inline-block', transform: `translateY(${(1 - p) * 105}%) rotate(${(1 - p) * 4}deg)`, transformOrigin: 'left bottom'}}>
              {w}
            </span>
          </span>
        );
      })}
    </div>
  );
};

export const Mono: React.FC<{children: React.ReactNode; size?: number; color?: string; style?: React.CSSProperties}> = ({children, size = 18, color = C.muted2, style}) => (
  <div style={{fontFamily: MONO, fontSize: size, color, letterSpacing: '0.14em', textTransform: 'uppercase', fontWeight: 500, ...style}}>{children}</div>
);

/* The Rayclip paperclip, as a strokeable path so it can be drawn on. */
export const CLIP_PATH = 'M44 36 V70 A7 7 0 0 0 58 70 V26 A12 12 0 0 0 34 26 V74 A16 16 0 0 0 66 74 V40';

export const Paperclip: React.FC<{size: number; draw?: number; color?: string; width?: number}> = ({size, draw = 1, color = C.white, width = 6.4}) => (
  <svg width={size} height={size} viewBox="0 0 100 100" style={{overflow: 'visible'}}>
    <path
      d={CLIP_PATH}
      pathLength={1}
      fill="none"
      stroke={color}
      strokeWidth={width}
      strokeLinecap="round"
      strokeLinejoin="round"
      strokeDasharray="1 1"
      strokeDashoffset={1 - draw}
      transform="rotate(38 50 55)"
    />
  </svg>
);

/** App icon: the black rounded square from the logo. */
export const AppIcon: React.FC<{size: number; draw?: number; style?: React.CSSProperties}> = ({size, draw = 1, style}) => (
  <div
    style={{
      width: size, height: size, borderRadius: size * 0.235,
      background: 'linear-gradient(160deg, #2B2B2B 0%, #121212 70%)',
      boxShadow: `0 ${size * 0.12}px ${size * 0.3}px rgba(0,0,0,0.18), inset 0 1px 0 rgba(255,255,255,0.08)`,
      display: 'grid', placeItems: 'center', ...style,
    }}
  >
    <Paperclip size={size * 0.78} draw={draw} width={7.2} />
  </div>
);

/* ------------------------------------------------------------------ *
 * Devices — simple, solid, readable silhouettes (solid drawing).
 * ------------------------------------------------------------------ */

export const Notch: React.FC<{w: number; h: number; sx?: number; sy?: number; children?: React.ReactNode; radius?: number}> = ({w, h, sx = 1, sy = 1, children, radius}) => (
  <div
    style={{
      position: 'absolute', left: '50%', top: 0, width: w, height: h,
      transform: `translateX(-50%) scale(${sx}, ${sy})`, transformOrigin: 'top center',
      background: C.notch, borderRadius: `0 0 ${radius ?? Math.min(34, h * 0.42)}px ${radius ?? Math.min(34, h * 0.42)}px`,
      boxShadow: h > 50 ? '0 22px 50px rgba(0,0,0,0.28)' : 'none',
      overflow: 'hidden', zIndex: 30, color: C.white, fontFamily: FONT,
    }}
  >
    {children}
  </div>
);

export const Mac: React.FC<{
  x: number; y: number; w: number; notch: {w: number; h: number; sx?: number; sy?: number};
  notchContent?: React.ReactNode; children?: React.ReactNode; style?: React.CSSProperties;
}> = ({x, y, w, notch, notchContent, children, style}) => {
  const lidH = w * 0.62;
  return (
    <div style={{position: 'absolute', left: x, top: y, width: w, height: lidH + 26, ...style}}>
      <div style={{position: 'absolute', inset: `0 0 26px 0`, background: C.ink, borderRadius: 26, padding: 13, boxShadow: '0 40px 80px rgba(0,0,0,0.14)'}}>
        <div style={{position: 'relative', width: '100%', height: '100%', borderRadius: 14, background: C.appBg, overflow: 'hidden'}}>
          {children}
          <Notch {...notch}>{notchContent}</Notch>
        </div>
      </div>
      <div style={{position: 'absolute', left: -w * 0.06, right: -w * 0.06, bottom: 0, height: 26, background: C.ink, borderRadius: '4px 4px 22px 22px'}}>
        <div style={{position: 'absolute', left: '50%', top: 0, width: w * 0.16, height: 9, transform: 'translateX(-50%)', background: '#3A3A3A', borderRadius: '0 0 9px 9px'}} />
      </div>
    </div>
  );
};

export const Phone: React.FC<{x: number; y: number; w: number; h: number; children?: React.ReactNode; style?: React.CSSProperties}> = ({x, y, w, h, children, style}) => (
  <div style={{position: 'absolute', left: x, top: y, width: w, height: h, background: C.ink, borderRadius: 52, padding: 12, boxShadow: '0 40px 80px rgba(0,0,0,0.14)', ...style}}>
    <div style={{position: 'relative', width: '100%', height: '100%', borderRadius: 41, background: C.panel2, overflow: 'hidden'}}>
      <div style={{position: 'absolute', left: 26, right: 26, top: 16, display: 'flex', justifyContent: 'space-between', fontFamily: FONT, fontSize: 14, fontWeight: 600, color: C.ink}}>
        <span>9:41</span><span style={{fontFamily: MONO, fontSize: 12, color: C.muted}}>82%</span>
      </div>
      <div style={{position: 'absolute', left: '50%', top: 16, width: 16, height: 16, borderRadius: 8, background: C.ink, transform: 'translateX(-50%)'}} />
      {children}
      <div style={{position: 'absolute', left: '50%', bottom: 12, width: 110, height: 5, borderRadius: 3, background: C.ink, opacity: 0.8, transform: 'translateX(-50%)'}} />
    </div>
  </div>
);

/** A clipboard item card. Rendered centred on its (x, y). */
export const ClipCard: React.FC<{
  x: number; y: number; label: string; text: string; transform?: string; opacity?: number; shadow?: number; width?: number;
}> = ({x, y, label, text, transform = '', opacity = 1, shadow = 1, width = 360}) => (
  <div
    style={{
      position: 'absolute', left: x, top: y, width, transform: `translate(-50%, -50%) ${transform}`,
      background: C.white, border: `1px solid ${C.divider}`, borderRadius: 14, padding: '18px 22px',
      boxShadow: `0 ${6 + shadow * 22}px ${14 + shadow * 40}px rgba(0,0,0,${0.06 + shadow * 0.1})`,
      opacity, zIndex: 50, display: 'flex', alignItems: 'center', gap: 16,
    }}
  >
    <div style={{width: 44, height: 44, borderRadius: 10, background: C.ink, display: 'grid', placeItems: 'center', flex: 'none'}}>
      <Paperclip size={34} width={8} />
    </div>
    <div style={{minWidth: 0}}>
      <div style={{fontFamily: MONO, fontSize: 12, letterSpacing: '0.14em', color: C.muted2, fontWeight: 500}}>{label}</div>
      <div style={{fontFamily: FONT, fontSize: 22, fontWeight: 600, color: C.ink, letterSpacing: '-0.01em', whiteSpace: 'nowrap', marginTop: 3}}>{text}</div>
    </div>
  </div>
);

/** Minimal greyscale "photo" used for screenshots. */
export const Photo: React.FC<{style?: React.CSSProperties}> = ({style}) => (
  <svg viewBox="0 0 240 150" preserveAspectRatio="xMidYMid slice" style={{display: 'block', width: '100%', height: '100%', ...style}}>
    <rect width="240" height="150" fill="#EDEDED" />
    <circle cx="186" cy="42" r="17" fill="#FFFFFF" />
    <path d="M0 150 L0 104 L62 52 L108 94 L150 62 L240 124 L240 150Z" fill="#9A9A9A" />
    <path d="M0 150 L0 126 L70 90 L128 128 L180 104 L240 140 L240 150Z" fill="#4D4D4D" />
  </svg>
);
