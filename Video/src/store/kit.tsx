import React from 'react';
import {AbsoluteFill} from 'remotion';
import {AppIcon, C, FONT, MONO, Paperclip, Photo, useBrandFonts} from '../motion/lib';

/* ------------------------------------------------------------------ *
 * Google Play phone screenshots (1080×1920) + feature graphic.
 * Brand: monochrome ink/white, Geist + Geist Mono.
 * ------------------------------------------------------------------ */

export const W = 1080;
export const H = 1920;
export const DARK = '#050505';
export const LIGHT = C.appBg;

type Seg = string | {em: string};

/** Page: designed surface (never flat white) + fonts. */
export const Page: React.FC<{dark?: boolean; children: React.ReactNode}> = ({dark, children}) => {
  useBrandFonts();
  return (
    <AbsoluteFill style={{background: dark ? DARK : LIGHT, fontFamily: FONT, overflow: 'hidden', color: dark ? '#fff' : C.ink}}>
      <AbsoluteFill style={{
        backgroundImage: `radial-gradient(${dark ? 'rgba(255,255,255,0.09)' : 'rgba(0,0,0,0.07)'} 1.6px, transparent 1.8px)`,
        backgroundSize: '44px 44px',
        maskImage: 'linear-gradient(180deg, transparent 0%, black 30%, black 70%, transparent 100%)',
        WebkitMaskImage: 'linear-gradient(180deg, transparent 0%, black 30%, black 70%, transparent 100%)',
      }} />
      {dark && <AbsoluteFill style={{background: 'radial-gradient(ellipse 70% 45% at 50% 62%, rgba(255,255,255,0.07), transparent 70%)'}} />}
      {children}
    </AbsoluteFill>
  );
};

/** Headline block: small mono label, 2 big lines, one emphasized chunk. */
export const Head: React.FC<{label: string; lines: Seg[][]; sub?: string; dark?: boolean; top?: number; size?: number; subW?: number}> = ({label, lines, sub, dark, top = 150, size = 104, subW}) => {
  const fg = dark ? '#fff' : C.ink;
  return (
    <div style={{position: 'absolute', left: 64, right: 64, top}}>
      <div style={{display: 'flex', alignItems: 'center', gap: 16, fontFamily: MONO, fontSize: 26, letterSpacing: '0.18em', fontWeight: 500, color: dark ? 'rgba(255,255,255,0.55)' : C.muted2}}>
        <span style={{width: 44, height: 3, background: 'currentColor'}} />{label}
      </div>
      <div style={{marginTop: 34}}>
        {lines.map((line, i) => (
          <div key={i} style={{fontSize: size, fontWeight: 650, letterSpacing: '-0.048em', lineHeight: 1.08, color: fg, whiteSpace: 'nowrap'}}>
            {line.map((seg, j) => typeof seg === 'string' ? <span key={j}>{seg}</span> : (
              <span key={j} style={{
                display: 'inline-block', background: fg, color: dark ? DARK : '#fff',
                padding: '0 0.16em 0.04em', margin: '0.04em -0.04em 0', borderRadius: '0.14em',
              }}>{seg.em}</span>
            ))}
          </div>
        ))}
      </div>
      {sub && <div style={{maxWidth: subW, marginTop: 34, fontSize: 38, lineHeight: 1.3, fontWeight: 450, letterSpacing: '-0.015em', color: dark ? 'rgba(255,255,255,0.62)' : C.muted}}>{sub}</div>}
    </div>
  );
};

/* ---------------- Mac: the top of the screen, with the notch ---------------- */

export const MacTop: React.FC<{
  x: number; y: number; w: number; h: number; notchW?: number; notchH?: number;
  notch?: React.ReactNode; children?: React.ReactNode; dark?: boolean; style?: React.CSSProperties;
}> = ({x, y, w, h, notchW = 250, notchH = 54, notch, children, dark, style}) => (
  <div style={{position: 'absolute', left: x, top: y, width: w, height: h, ...style}}>
    <div style={{
      position: 'absolute', inset: 0, background: '#161616', borderRadius: '44px 44px 0 0', padding: '18px 18px 0',
      boxShadow: dark ? '0 0 0 2px #262626, 0 60px 120px rgba(0,0,0,0.6)' : '0 50px 110px rgba(0,0,0,0.18)',
    }}>
      <div style={{position: 'relative', width: '100%', height: '100%', background: C.appBg, borderRadius: '28px 28px 0 0', overflow: 'hidden'}}>
        <div style={{position: 'absolute', left: 0, right: 0, top: 0, height: 50, background: 'rgba(255,255,255,0.8)', display: 'flex', alignItems: 'center', padding: '0 34px', gap: 30, fontSize: 22, fontWeight: 600, color: C.ink}}>
          <span>Notes</span><span style={{opacity: 0.45}}>File</span><span style={{opacity: 0.45}}>Edit</span>
          <span style={{marginLeft: 'auto', fontFamily: MONO, opacity: 0.6}}>Fri 9:41</span>
        </div>
        {children}
        <div style={{
          position: 'absolute', left: '50%', top: 0, width: notchW, height: notchH, transform: 'translateX(-50%)', background: '#000',
          borderRadius: `0 0 ${Math.min(46, notchH * 0.4)}px ${Math.min(46, notchH * 0.4)}px`, color: '#fff', overflow: 'hidden',
          boxShadow: notchH > 80 ? '0 30px 60px rgba(0,0,0,0.35)' : 'none', zIndex: 5,
        }}>
          {notch}
        </div>
      </div>
    </div>
  </div>
);

export const NotesWindow: React.FC<{x: number; y: number; w: number; selected?: boolean; text?: string}> = ({x, y, w, selected, text = 'rayclip.app/download'}) => (
  <div style={{position: 'absolute', left: x, top: y, width: w, height: 420, background: '#fff', borderRadius: 22, border: `1.5px solid ${C.divider}`, boxShadow: '0 20px 50px rgba(0,0,0,0.07)'}}>
    <div style={{display: 'flex', gap: 10, padding: '22px 24px'}}>{[0, 1, 2].map((i) => <i key={i} style={{width: 16, height: 16, borderRadius: 8, background: '#D9D9D9'}} />)}</div>
    <div style={{padding: '4px 48px'}}>
      <div style={{width: 280, height: 16, borderRadius: 8, background: '#E8E8E8'}} />
      <div style={{position: 'relative', display: 'inline-block', marginTop: 40, padding: '6px 10px', marginLeft: -10}}>
        {selected && <div style={{position: 'absolute', inset: 0, background: 'rgba(23,23,23,0.13)', borderRadius: 8}} />}
        <span style={{position: 'relative', fontFamily: MONO, fontSize: 42, fontWeight: 600, letterSpacing: '-0.02em', color: C.ink}}>{text}</span>
      </div>
      <div style={{width: 520, height: 16, borderRadius: 8, background: '#E8E8E8', marginTop: 40}} />
      <div style={{width: 420, height: 16, borderRadius: 8, background: '#E8E8E8', marginTop: 22}} />
    </div>
  </div>
);

/** Notch content: an item received from the phone. */
export const NotchReceived: React.FC<{title: string; label?: string; scale?: number}> = ({title, label = 'RECEIVED FROM PIXEL', scale = 1}) => (
  <div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', gap: 26 * scale, padding: `${34 * scale}px ${44 * scale}px 0`}}>
    <div style={{width: 92 * scale, height: 92 * scale, borderRadius: 22 * scale, background: '#262626', display: 'grid', placeItems: 'center', flex: 'none'}}><Paperclip size={72 * scale} width={8} /></div>
    <div style={{minWidth: 0}}>
      <div style={{fontFamily: MONO, fontSize: 19 * scale, letterSpacing: '0.16em', color: 'rgba(255,255,255,0.55)'}}>{label}</div>
      <div style={{fontSize: 40 * scale, fontWeight: 600, marginTop: 6 * scale, whiteSpace: 'nowrap', letterSpacing: '-0.02em'}}>{title}</div>
    </div>
  </div>
);

/* ---------------- Android phone with the Rayclip app ---------------- */

export const Phone: React.FC<{x: number; y: number; w?: number; h?: number; rot?: number; dark?: boolean; children?: React.ReactNode; style?: React.CSSProperties}> = ({x, y, w = 600, h = 1250, rot = 0, dark, children, style}) => (
  <div style={{
    position: 'absolute', left: x, top: y, width: w, height: h, background: '#161616', borderRadius: 78, padding: 16,
    transform: `rotate(${rot}deg)`, boxShadow: dark ? '0 0 0 2px #2A2A2A, 0 70px 140px rgba(0,0,0,0.7)' : '0 60px 120px rgba(0,0,0,0.22)', ...style,
  }}>
    <div style={{position: 'relative', width: '100%', height: '100%', borderRadius: 62, background: '#fff', overflow: 'hidden', color: C.ink}}>
      <div style={{position: 'absolute', left: 40, right: 40, top: 26, display: 'flex', justifyContent: 'space-between', fontSize: 24, fontWeight: 600, zIndex: 3}}>
        <span>9:41</span><span style={{fontFamily: MONO, fontSize: 20, color: C.muted}}>82%</span>
      </div>
      <div style={{position: 'absolute', left: '50%', top: 26, width: 26, height: 26, borderRadius: 13, background: C.ink, transform: 'translateX(-50%)', zIndex: 3}} />
      {children}
    </div>
  </div>
);

export const AppHeader: React.FC<{title?: string; status?: string}> = ({title = 'Rayclip', status = 'Paired with MacBook Air'}) => (
  <div style={{position: 'absolute', left: 36, right: 36, top: 92}}>
    <div style={{display: 'flex', alignItems: 'center', gap: 16}}>
      <AppIcon size={60} />
      <div style={{fontSize: 44, fontWeight: 700, letterSpacing: '-0.035em'}}>{title}</div>
    </div>
    <div style={{display: 'inline-flex', alignItems: 'center', gap: 12, marginTop: 22, padding: '10px 20px', borderRadius: 999, background: '#EFEFF0', fontSize: 22, fontWeight: 600}}>
      <span style={{width: 12, height: 12, borderRadius: 6, background: C.ink}} />{status}
    </div>
  </div>
);

export const BottomNav: React.FC<{active?: 0 | 1 | 2}> = ({active = 0}) => (
  <div style={{position: 'absolute', left: 0, right: 0, bottom: 0, height: 120, background: '#fff', borderTop: `1.5px solid ${C.divider}`, display: 'flex', justifyContent: 'space-around', alignItems: 'center', paddingBottom: 20}}>
    {['Home', 'Files', 'Settings'].map((t, i) => (
      <div key={t} style={{display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8, fontSize: 20, fontWeight: 600, color: i === active ? C.ink : C.muted2}}>
        <div style={{width: 64, height: 34, borderRadius: 17, background: i === active ? '#EAEAEA' : 'transparent', display: 'grid', placeItems: 'center'}}>
          <div style={{width: 24, height: 24, borderRadius: i === 0 ? 6 : i === 1 ? 4 : 12, border: `3px solid ${i === active ? C.ink : C.muted2}`}} />
        </div>
        {t}
      </div>
    ))}
  </div>
);

export const HistoryRow: React.FC<{text: string; meta: string; hot?: boolean}> = ({text, meta, hot}) => (
  <div style={{padding: '22px 24px', borderRadius: 22, background: hot ? C.ink : '#fff', color: hot ? '#fff' : C.ink, border: hot ? 'none' : `1.5px solid ${C.divider}`, marginTop: 14, boxShadow: hot ? '0 18px 40px rgba(0,0,0,0.25)' : 'none'}}>
    <div style={{fontSize: 27, fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', letterSpacing: '-0.01em'}}>{text}</div>
    <div style={{fontFamily: MONO, fontSize: 18, marginTop: 8, letterSpacing: '0.06em', color: hot ? 'rgba(255,255,255,0.6)' : C.muted2}}>{meta}</div>
  </div>
);

/** A clip in flight between devices. */
export const ClipChip: React.FC<{x: number; y: number; text: string; label?: string; rot?: number; dark?: boolean; w?: number}> = ({x, y, text, label = 'TEXT', rot = 0, w}) => (
  <div style={{
    position: 'absolute', left: x, top: y, width: w, transform: `translate(-50%, -50%) rotate(${rot}deg)`, background: '#fff', color: C.ink,
    borderRadius: 26, padding: '24px 30px', display: 'flex', alignItems: 'center', gap: 20,
    boxShadow: '0 40px 80px rgba(0,0,0,0.35), 0 0 0 1.5px rgba(0,0,0,0.06)', zIndex: 20,
  }}>
    <div style={{width: 70, height: 70, borderRadius: 18, background: C.ink, display: 'grid', placeItems: 'center', flex: 'none'}}><Paperclip size={54} width={8} /></div>
    <div>
      <div style={{fontFamily: MONO, fontSize: 18, letterSpacing: '0.16em', color: C.muted2}}>{label}</div>
      <div style={{fontSize: 34, fontWeight: 600, whiteSpace: 'nowrap', letterSpacing: '-0.015em', marginTop: 4}}>{text}</div>
    </div>
  </div>
);

/** Dashed transfer arc (quadratic). */
export const Arc: React.FC<{a: [number, number]; c: [number, number]; b: [number, number]; color: string; dot?: boolean}> = ({a, c, b, color, dot = true}) => (
  <svg width={W} height={H} style={{position: 'absolute', inset: 0, overflow: 'visible', zIndex: 15}}>
    <path d={`M ${a[0]} ${a[1]} Q ${c[0]} ${c[1]} ${b[0]} ${b[1]}`} fill="none" stroke={color} strokeWidth={5} strokeDasharray="4 18" strokeLinecap="round" />
    {dot && <circle cx={a[0]} cy={a[1]} r={11} fill={color} />}
    {dot && <circle cx={b[0]} cy={b[1]} r={16} fill="none" stroke={color} strokeWidth={5} />}
  </svg>
);

export const Pill: React.FC<{children: React.ReactNode; dark?: boolean; solid?: boolean}> = ({children, dark, solid}) => (
  <span style={{
    display: 'inline-flex', alignItems: 'center', gap: 12, padding: '16px 28px', borderRadius: 999, fontSize: 28, fontWeight: 600, whiteSpace: 'nowrap',
    background: solid ? (dark ? '#fff' : C.ink) : 'transparent', color: solid ? (dark ? C.ink : '#fff') : (dark ? '#fff' : C.ink),
    border: solid ? 'none' : `2px solid ${dark ? 'rgba(255,255,255,0.28)' : C.line}`,
  }}>{children}</span>
);

export {AppIcon, C, FONT, MONO, Paperclip, Photo};
export {useBrandFonts as useBrandFontsStill} from '../motion/lib';
