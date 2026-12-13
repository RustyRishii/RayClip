import React from 'react';
import {AbsoluteFill} from 'remotion';
import {QR, QR_N} from '../mainvid/Grid';
import {
  AppHeader, AppIcon, Arc, BottomNav, C, ClipChip, DARK, FONT, H, Head, HistoryRow, MONO, MacTop, NotchReceived,
  NotesWindow, Page, Paperclip, Phone, Photo, Pill, W, useBrandFontsStill,
} from './kit';

/* ================================================================== *
 * Google Play phone screenshots — 1080×1920, 8 slides.
 * Arc: hero → differentiator → features → trust → feature wall.
 * ================================================================== */

const Mono: React.FC<{children: React.ReactNode; dark?: boolean; style?: React.CSSProperties}> = ({children, dark, style}) => (
  <div style={{fontFamily: MONO, fontSize: 24, letterSpacing: '0.16em', fontWeight: 500, color: dark ? 'rgba(255,255,255,0.55)' : C.muted2, ...style}}>{children}</div>
);

const Ripple: React.FC<{x: number; y: number; color: string}> = ({x, y, color}) => (
  <>
    {[1, 1.7, 2.5].map((s, i) => (
      <div key={i} style={{position: 'absolute', left: x, top: y, width: 110, height: 110, borderRadius: '50%', border: `4px solid ${color}`, transform: `translate(-50%, -50%) scale(${s})`, opacity: 0.5 - i * 0.15, zIndex: 18}} />
    ))}
  </>
);

/* ---------------- 01 · Hero ---------------- */
export const S01: React.FC = () => (
  <Page dark>
    <Head dark label="MAC ⇄ ANDROID" lines={[['Copy on Mac.'], ['Paste on ', {em: 'Android.'}]]}
      sub="Your clipboard syncs on its own. No cables, no chats." />
    <Mono dark style={{position: 'absolute', left: 64, top: 560}}>END-TO-END ENCRYPTED · NO ACCOUNT</Mono>

    <MacTop dark x={-170} y={800} w={990} h={640}>
      <NotesWindow x={70} y={96} w={800} selected />
      <div style={{position: 'absolute', right: 40, bottom: 40, display: 'flex', gap: 12}}>
        {['⌘', 'C'].map((k) => <div key={k} style={{width: 84, height: 84, borderRadius: 18, background: '#fff', border: `2px solid ${C.line}`, boxShadow: `0 6px 0 ${C.line}`, display: 'grid', placeItems: 'center', fontSize: 40, fontWeight: 600}}>{k}</div>)}
      </div>
    </MacTop>

    <Phone dark x={560} y={1090} w={500} h={1040} rot={5}>
      <AppHeader />
      <div style={{position: 'absolute', left: 30, right: 30, top: 290}}>
        <div style={{fontSize: 30, fontWeight: 700, letterSpacing: '-0.02em'}}>Clipboard history</div>
        <HistoryRow hot text="rayclip.app/download" meta="FROM MACBOOK · JUST NOW" />
        <HistoryRow text="Meet at 7:30 pm" meta="FROM PIXEL · 2 MIN" />
        <HistoryRow text="Invoice #2291 — ₹18,400" meta="FROM MACBOOK · 1 HR" />
      </div>
    </Phone>

    <Arc a={[380, 1090]} c={[600, 560]} b={[790, 1360]} color="rgba(255,255,255,0.7)" />
    <ClipChip x={600} y={745} rot={-4} text="rayclip.app/download" label="COPIED ON MAC" />
  </Page>
);

/* ---------------- 02 · One tap ---------------- */
const Chat: React.FC = () => (
  <>
    <div style={{position: 'absolute', left: 0, right: 0, top: 0, height: 170, background: '#F4F4F5', borderBottom: `1.5px solid ${C.divider}`}}>
      <div style={{position: 'absolute', left: 36, top: 84, display: 'flex', alignItems: 'center', gap: 18}}>
        <div style={{width: 60, height: 60, borderRadius: 30, background: '#D4D4D4'}} />
        <div><div style={{fontSize: 30, fontWeight: 700}}>Priya</div><div style={{fontSize: 20, color: C.muted2}}>online</div></div>
      </div>
    </div>
    <div style={{position: 'absolute', left: 36, top: 220, maxWidth: 380, padding: '20px 26px', borderRadius: '28px 28px 28px 8px', background: '#EFEFF0', fontSize: 28}}>Dinner this week?</div>
    <div style={{position: 'absolute', right: 36, top: 330, padding: '20px 26px', borderRadius: '28px 28px 8px 28px', background: C.ink, color: '#fff', fontSize: 28}}>Yes! Where?</div>
    {/* selected message + text-selection toolbar */}
    <div style={{position: 'absolute', left: 36, top: 560, padding: '20px 26px', borderRadius: '28px 28px 28px 8px', background: '#EFEFF0', fontSize: 28}}>
      <span style={{background: 'rgba(23,23,23,0.18)', borderRadius: 4, padding: '2px 0'}}>Meet at 7:30 pm</span> · Blue Tokai
    </div>
    <div style={{position: 'absolute', left: 36, top: 450, display: 'flex', background: '#fff', borderRadius: 18, boxShadow: '0 12px 30px rgba(0,0,0,0.18)', overflow: 'hidden', fontSize: 24, fontWeight: 600}}>
      {['Copy', 'Share', 'Rayclip'].map((t, i) => <div key={t} style={{padding: '18px 24px', borderLeft: i ? `1.5px solid ${C.divider}` : 'none', background: i === 2 ? C.ink : '#fff', color: i === 2 ? '#fff' : C.ink}}>{t}</div>)}
    </div>
    {[760, 880].map((t, i) => <div key={t} style={{position: 'absolute', [i ? 'right' : 'left']: 36, top: t, width: i ? 300 : 360, height: 80, borderRadius: 28, background: i ? '#E5E5E5' : '#F2F2F2'}} />)}
    {/* floating send bubble */}
    <div style={{position: 'absolute', left: 452, top: 980, width: 96, height: 96, borderRadius: 48, background: C.ink, display: 'grid', placeItems: 'center', boxShadow: '0 18px 36px rgba(0,0,0,0.3)', zIndex: 5}}>
      <svg width={44} height={44} viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round"><path d="M12 19V5M5 12l7-7 7 7" /></svg>
    </div>
  </>
);

export const S02: React.FC = () => (
  <Page>
    <MacTop x={40} y={-40} w={1000} h={470} notchW={840} notchH={200} notch={<NotchReceived title="Meet at 7:30 pm" />}>
      <NotesWindow x={60} y={250} w={860} />
    </MacTop>
    <Head label="ANDROID → MAC" top={520} lines={[['One tap.'], ['Sent to ', {em: 'Mac.'}]]}
      sub="Tap the floating button in any app, or pick Rayclip from the text menu." subW={760} />
    <Phone x={180} y={1010} w={600} h={1250} rot={-3}>
      <Chat />
    </Phone>
    <Ripple x={743} y={1529} color={C.ink} />
    <Arc a={[743, 1529]} c={[1100, 980]} b={[905, 190]} color={C.ink} />
  </Page>
);

/* ---------------- 03 · Screenshots ---------------- */
export const S03: React.FC = () => (
  <Page dark>
    <Head dark label="SCREENSHOTS" lines={[['Screenshot it.'], ['See it ', {em: 'on Mac.'}]]}
      sub="New screenshots pop up in your Mac's notch. Copy or open in one click." />
    <MacTop dark x={40} y={690} w={1000} h={640} notchW={780} notchH={340}
      notch={
        <div style={{position: 'absolute', inset: 0, padding: '46px 44px 0', display: 'flex', gap: 30}}>
          <div style={{width: 330, height: 220, borderRadius: 20, overflow: 'hidden', flex: 'none'}}><Photo /></div>
          <div style={{paddingTop: 10}}>
            <div style={{fontFamily: MONO, fontSize: 18, letterSpacing: '0.16em', color: 'rgba(255,255,255,0.55)'}}>SCREENSHOT</div>
            <div style={{fontSize: 38, fontWeight: 600, marginTop: 8, whiteSpace: 'nowrap'}}>From Pixel</div>
            <div style={{display: 'flex', gap: 12, marginTop: 34}}>
              <span style={{background: '#fff', color: C.ink, borderRadius: 999, padding: '14px 32px', fontSize: 26, fontWeight: 600}}>Copy</span>
              <span style={{background: '#2A2A2A', color: '#fff', borderRadius: 999, padding: '14px 32px', fontSize: 26, fontWeight: 600}}>Open</span>
            </div>
          </div>
        </div>
      }>
      <NotesWindow x={60} y={380} w={860} />
    </MacTop>
    <Phone dark x={-40} y={1200} w={470} h={980} rot={-8}>
      <AbsoluteFill><Photo /></AbsoluteFill>
      <AbsoluteFill style={{background: 'linear-gradient(180deg, rgba(255,255,255,0.55), transparent 45%)'}} />
      <div style={{position: 'absolute', left: '50%', bottom: 90, width: 110, height: 110, borderRadius: 55, border: '8px solid #fff', transform: 'translateX(-50%)', boxShadow: 'inset 0 0 0 6px rgba(0,0,0,0.25)'}} />
    </Phone>
    <Arc a={[330, 1320]} c={[560, 1180]} b={[560, 1010]} color="rgba(255,255,255,0.7)" />
    <div style={{position: 'absolute', right: 64, top: 1480, textAlign: 'right'}}>
      <Mono dark>SEND AUTOMATICALLY</Mono>
      <Mono dark style={{marginTop: 12}}>OR ASK EACH TIME</Mono>
    </div>
  </Page>
);

/* ---------------- 04 · Files ---------------- */
const FileCard: React.FC<{x: number; y: number; rot: number; ext: string; name: string; size: string}> = ({x, y, rot, ext, name, size}) => (
  <div style={{position: 'absolute', left: x, top: y, width: 320, padding: 30, borderRadius: 30, background: '#fff', transform: `rotate(${rot}deg)`, boxShadow: '0 40px 80px rgba(0,0,0,0.18), 0 0 0 1.5px rgba(0,0,0,0.05)', zIndex: 10}}>
    <div style={{width: 92, height: 92, borderRadius: 22, background: C.ink, color: '#fff', display: 'grid', placeItems: 'center', fontFamily: MONO, fontWeight: 700, fontSize: 26}}>{ext}</div>
    <div style={{fontSize: 34, fontWeight: 600, marginTop: 26, letterSpacing: '-0.015em', whiteSpace: 'nowrap'}}>{name}</div>
    <div style={{fontFamily: MONO, fontSize: 22, marginTop: 6, color: C.muted2}}>{size}</div>
  </div>
);

export const S04: React.FC = () => (
  <Page>
    <Head label="FILES & FOLDERS" lines={[['Drop files.'], ['Skip the ', {em: 'cables.'}]]}
      sub="Drag onto the notch. Up to 25 files go over local Wi-Fi." />
    <MacTop x={40} y={690} w={1000} h={700} notchW={840} notchH={230}
      notch={
        <div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', gap: 28, padding: '40px 46px 0'}}>
          <div style={{width: 96, height: 96, borderRadius: 22, background: '#fff', color: C.ink, display: 'grid', placeItems: 'center', fontFamily: MONO, fontWeight: 700, fontSize: 26, flex: 'none'}}>3×</div>
          <div style={{flex: 1}}>
            <div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'baseline'}}>
              <span style={{fontSize: 36, fontWeight: 600}}>Sending to Pixel</span>
              <span style={{fontFamily: MONO, fontSize: 26, color: 'rgba(255,255,255,0.7)'}}>64%</span>
            </div>
            <div style={{height: 14, borderRadius: 7, background: '#2A2A2A', marginTop: 20, overflow: 'hidden'}}><div style={{width: '64%', height: '100%', background: '#fff', borderRadius: 7}} /></div>
            <div style={{fontFamily: MONO, fontSize: 18, letterSpacing: '0.14em', color: 'rgba(255,255,255,0.55)', marginTop: 16}}>LOCAL WI-FI · RESUMES IF IT DROPS</div>
          </div>
        </div>
      }>
      <div style={{position: 'absolute', left: 60, top: 300, width: 860, height: 400, background: '#fff', borderRadius: 22, border: `1.5px solid ${C.divider}`}}>
        <div style={{height: 60, background: '#F1F1F1', borderRadius: '22px 22px 0 0', display: 'flex', alignItems: 'center', padding: '0 24px', gap: 10, fontSize: 22, fontWeight: 600}}>
          {[0, 1, 2].map((i) => <i key={i} style={{width: 16, height: 16, borderRadius: 8, background: '#D0D0D0'}} />)}<span style={{marginLeft: 20}}>Downloads</span>
        </div>
        <div style={{display: 'flex', gap: 46, padding: '40px 50px'}}>
          {['Report.key', 'Photos', 'Notes.txt', 'Mockup.fig'].map((n, i) => (
            <div key={n} style={{textAlign: 'center', fontSize: 20, color: C.muted, opacity: 0.8}}>
              <div style={{width: 120, height: 96, borderRadius: 16, background: i === 1 ? '#D6D6D6' : '#E9E9E9', margin: '0 auto 12px'}} />{n}
            </div>
          ))}
        </div>
      </div>
    </MacTop>
    <FileCard x={70} y={1370} rot={-9} ext="PDF" name="Invoice.pdf" size="1.2 MB" />
    <FileCard x={380} y={1320} rot={1} ext="ZIP" name="Brand-kit.zip" size="18.4 MB" />
    <FileCard x={690} y={1380} rot={9} ext="MOV" name="Demo.mov" size="240 MB" />
    <div style={{position: 'absolute', left: 0, right: 0, top: 1760, display: 'flex', justifyContent: 'center', gap: 16}}>
      <Pill solid>Mac → Android</Pill><Pill>Android → Mac</Pill>
    </div>
  </Page>
);

/* ---------------- 05 · Pairing ---------------- */
const MOD = 22;
export const S05: React.FC = () => (
  <Page dark>
    <Head dark label="PAIRING" lines={[['Scan once.'], ['Stay ', {em: 'paired.'}]]}
      sub="No account, no sign-up. Just scan a QR code." />
    <div style={{position: 'absolute', left: (W - 660) / 2, top: 700, width: 660, height: 660, borderRadius: 48, background: '#fff', boxShadow: '0 60px 120px rgba(0,0,0,0.6)'}}>
      <svg width={QR_N * MOD} height={QR_N * MOD} style={{position: 'absolute', left: (660 - QR_N * MOD) / 2, top: (660 - QR_N * MOD) / 2}}>
        {QR.flatMap((row, r) => row.map((on, c) => on ? <rect key={`${r}-${c}`} x={c * MOD} y={r * MOD} width={MOD + 0.4} height={MOD + 0.4} fill={C.ink} /> : null))}
      </svg>
      <div style={{position: 'absolute', left: '50%', top: '50%', transform: 'translate(-50%, -50%)', padding: 8, background: '#fff', borderRadius: 30}}><AppIcon size={96} /></div>
      {/* scan corners */}
      {[[0, 0], [1, 0], [0, 1], [1, 1]].map(([x, y]) => (
        <div key={`${x}${y}`} style={{position: 'absolute', [x ? 'right' : 'left']: -34, [y ? 'bottom' : 'top']: -34, width: 70, height: 70,
          [`border${y ? 'Bottom' : 'Top'}`]: '6px solid #fff', [`border${x ? 'Right' : 'Left'}`]: '6px solid #fff', borderRadius: 6}} />
      ))}
    </div>
    <div style={{position: 'absolute', left: 0, right: 0, top: 1480, display: 'flex', justifyContent: 'center', gap: 14}}>
      {'482917'.split('').map((d, i) => (
        <div key={i} style={{width: 118, height: 150, borderRadius: 20, border: '2.5px solid rgba(255,255,255,0.35)', display: 'grid', placeItems: 'center', fontFamily: MONO, fontSize: 76, fontWeight: 600, color: '#fff', marginLeft: i === 3 ? 26 : 0}}>{d}</div>
      ))}
    </div>
    <Mono dark style={{position: 'absolute', left: 0, right: 0, top: 1690, textAlign: 'center'}}>CODE WORKS ONCE · EXPIRES IN 2 MIN</Mono>
  </Page>
);

/* ---------------- 06 · Security ---------------- */
const FlowCard: React.FC<{y: number; label: string; text: string; dark?: boolean}> = ({y, label, text, dark}) => (
  <div style={{position: 'absolute', left: 90, right: 90, top: y, padding: '34px 40px', borderRadius: 30, background: dark ? C.ink : '#fff', color: dark ? '#fff' : C.ink, border: dark ? 'none' : `1.5px solid ${C.divider}`, boxShadow: dark ? '0 40px 80px rgba(0,0,0,0.3)' : '0 20px 50px rgba(0,0,0,0.07)'}}>
    <div style={{fontFamily: MONO, fontSize: 22, letterSpacing: '0.16em', color: dark ? 'rgba(255,255,255,0.55)' : C.muted2}}>{label}</div>
    <div style={{fontFamily: MONO, fontSize: 46, fontWeight: 600, marginTop: 14, letterSpacing: '-0.01em'}}>{text}</div>
  </div>
);
const Connector: React.FC<{y: number; h: number; lock?: boolean}> = ({y, h, lock}) => (
  <div style={{position: 'absolute', left: W / 2, top: y, height: h, width: 0, borderLeft: `4px dashed ${C.line}`}}>
    {lock && (
      <div style={{position: 'absolute', left: -2, top: h / 2, transform: 'translate(-50%, -50%)', width: 96, height: 96, borderRadius: 48, background: '#fff', border: `2px solid ${C.divider}`, display: 'grid', placeItems: 'center'}}>
        <svg width={46} height={52} viewBox="0 0 180 200"><path d="M42 96 V66 a48 48 0 0 1 96 0 V96" fill="none" stroke={C.ink} strokeWidth={22} strokeLinecap="round" /><rect x={10} y={86} width={160} height={114} rx={28} fill={C.ink} /></svg>
      </div>
    )}
  </div>
);
export const S06: React.FC = () => (
  <Page>
    <Head label="SECURITY" lines={[['Encrypted'], ['end to ', {em: 'end.'}]]}
      sub="Locked on your device. The relay only sees gibberish." />
    <FlowCard y={740} label="ON YOUR MAC" text="rayclip.app/download" />
    <Connector y={930} h={200} lock />
    <FlowCard y={1130} dark label="WHAT THE RELAY SEES" text="Qm9sL3J2eE1rZlcy7xZ2" />
    <Connector y={1320} h={200} lock />
    <FlowCard y={1520} label="ON YOUR PHONE" text="rayclip.app/download" />
    <Mono style={{position: 'absolute', left: 0, right: 0, top: 1780, textAlign: 'center'}}>AES-256-GCM · A KEY ONLY YOUR DEVICES HOLD</Mono>
  </Page>
);

/* ---------------- 07 · History ---------------- */
export const S07: React.FC = () => (
  <Page dark>
    <Head dark label="CLIPBOARD HISTORY" size={100} lines={[['Every clip,'], ['one ', {em: 'search'}, ' away.']]}
      sub="The last 10 days of clips, saved on your phone." />
    <Phone dark x={170} y={700} w={740} h={1500} rot={-2}>
      <AppHeader />
      <div style={{position: 'absolute', left: 36, right: 36, top: 290}}>
        <div style={{display: 'flex', alignItems: 'center', gap: 16, padding: '22px 26px', borderRadius: 999, background: '#F1F1F2', fontSize: 30}}>
          <svg width={30} height={30} viewBox="0 0 24 24" fill="none" stroke={C.ink} strokeWidth={2.6} strokeLinecap="round"><circle cx="11" cy="11" r="7" /><path d="M20 20l-4-4" /></svg>
          <span style={{fontWeight: 600}}>tokai</span><span style={{width: 3, height: 34, background: C.ink}} />
        </div>
        <HistoryRow hot text="Meet at 7:30 pm · Blue Tokai" meta="FROM PIXEL · TODAY 6:12 PM" />
        <HistoryRow text="Blue Tokai, Indiranagar" meta="FROM MACBOOK · YESTERDAY" />
        <HistoryRow text="bluetokai.com/menu" meta="FROM MACBOOK · 3 DAYS" />
        <HistoryRow text="Tokai order #4471" meta="FROM PIXEL · 6 DAYS" />
      </div>
      <BottomNav />
    </Phone>
    <div style={{position: 'absolute', right: 40, top: 1090, transform: 'rotate(5deg)', background: '#fff', color: C.ink, borderRadius: 999, padding: '22px 34px', fontSize: 30, fontWeight: 600, boxShadow: '0 30px 60px rgba(0,0,0,0.5)', zIndex: 20}}>
      Copied ✓
    </div>
  </Page>
);

/* ---------------- 08 · Feature wall ---------------- */
const FEATURES = [
  'Clipboard sync', 'One-tap send', 'Screenshot sync', 'Files & folders',
  'Phone battery in the notch', 'Clipboard history', 'QR or 6-digit pairing', 'No account, ever',
];
export const S08: React.FC = () => (
  <Page>
    <Head label="EVERYTHING ELSE" lines={[['One app.'], ['Two ', {em: 'devices.'}]]} />
    <div style={{position: 'absolute', left: 64, right: 64, top: 560}}>
      {FEATURES.map((t, i) => (
        <div key={t} style={{display: 'flex', alignItems: 'baseline', gap: 30, padding: '30px 0', borderTop: `2px solid ${C.divider}`}}>
          <span style={{fontFamily: MONO, fontSize: 26, color: C.muted2, width: 48}}>{String(i + 1).padStart(2, '0')}</span>
          <span style={{fontSize: 58, fontWeight: 600, letterSpacing: '-0.035em'}}>{t}</span>
        </div>
      ))}
    </div>
    <div style={{position: 'absolute', left: 0, right: 0, top: 1745, display: 'flex', justifyContent: 'center', gap: 16}}>
      <Pill solid>$5 once on Android</Pill><Pill>Mac app is free</Pill>
    </div>
  </Page>
);

/* ---------------- Feature graphic 1024×500 ---------------- */
export const Feature: React.FC = () => {
  useBrandFontsStill();
  return (
    <AbsoluteFill style={{background: DARK, fontFamily: FONT, color: '#fff', overflow: 'hidden'}}>
      <AbsoluteFill style={{backgroundImage: 'radial-gradient(rgba(255,255,255,0.08) 1.3px, transparent 1.5px)', backgroundSize: '30px 30px'}} />
      <AbsoluteFill style={{background: 'radial-gradient(ellipse 50% 70% at 78% 40%, rgba(255,255,255,0.08), transparent 70%)'}} />
      <div style={{position: 'absolute', left: 64, top: 118}}>
        <div style={{display: 'flex', alignItems: 'center', gap: 22}}>
          <AppIcon size={104} />
          <span style={{fontSize: 92, fontWeight: 650, letterSpacing: '-0.05em'}}>Rayclip</span>
        </div>
        <div style={{fontSize: 38, fontWeight: 600, letterSpacing: '-0.03em', marginTop: 36, lineHeight: 1.15}}>
          Copy on Mac.<br />Paste on <span style={{background: '#fff', color: DARK, padding: '0 10px 2px', borderRadius: 8}}>Android.</span>
        </div>
        <div style={{fontFamily: MONO, fontSize: 15, letterSpacing: '0.16em', color: 'rgba(255,255,255,0.55)', marginTop: 26}}>CLIPBOARD · SCREENSHOTS · FILES</div>
      </div>
      <div style={{position: 'absolute', left: 560, top: -20, width: 440, height: 170, background: '#000', borderRadius: '0 0 44px 44px', boxShadow: '0 0 0 1.5px #262626, 0 30px 70px rgba(0,0,0,0.7)'}}>
        <NotchReceived title="Meet at 7:30 pm" scale={0.72} />
      </div>
      <div style={{position: 'absolute', left: 540, top: 262, transform: 'rotate(-4deg)', background: '#fff', color: C.ink, borderRadius: 22, padding: '20px 26px', display: 'flex', alignItems: 'center', gap: 18, boxShadow: '0 30px 60px rgba(0,0,0,0.5)'}}>
        <div style={{width: 58, height: 58, borderRadius: 15, background: C.ink, display: 'grid', placeItems: 'center'}}><Paperclip size={46} width={8} /></div>
        <div>
          <div style={{fontFamily: MONO, fontSize: 13, letterSpacing: '0.16em', color: C.muted2}}>FROM MACBOOK</div>
          <div style={{fontSize: 28, fontWeight: 600, marginTop: 2}}>rayclip.app/download</div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

export const STORE_SLIDES: [string, React.FC, string][] = [
  ['Store01', S01, '01-copy-on-mac-paste-on-android'],
  ['Store02', S02, '02-one-tap-sent-to-mac'],
  ['Store03', S03, '03-screenshot-it-see-it-on-mac'],
  ['Store04', S04, '04-drop-files-skip-the-cables'],
  ['Store05', S05, '05-scan-once-stay-paired'],
  ['Store06', S06, '06-encrypted-end-to-end'],
  ['Store07', S07, '07-every-clip-one-search-away'],
  ['Store08', S08, '08-one-app-two-devices'],
];
export {H, W};
