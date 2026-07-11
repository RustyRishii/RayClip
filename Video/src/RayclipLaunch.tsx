import React from 'react';
import {
  AbsoluteFill, Audio, Easing, Img, Sequence, interpolate, spring,
  staticFile, useCurrentFrame, useVideoConfig,
} from 'remotion';
import './style.css';

const clamp = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const smooth = (f:number, a:number, b:number, x=0, y=1) =>
  interpolate(f,[a,b],[x,y],{...clamp,easing:Easing.bezier(.22,1,.36,1)});
const fade = (f:number,d:number) => Math.min(smooth(f,0,14),smooth(f,d-14,d,1,0));
const pop = (f:number,fps:number,delay=0,damping=13,stiffness=110) =>
  spring({frame:f-delay,fps,config:{damping,stiffness,mass:.8}});

const Scene:React.FC<{duration:number;children:React.ReactNode}> = ({duration,children}) => {
  const f=useCurrentFrame();
  return <AbsoluteFill style={{opacity:fade(f,duration)}}>{children}</AbsoluteFill>;
};

const Brand:React.FC<{size?:number}> = ({size=82}) => <div className="brand">
  <Img src={staticFile('rayclip-logo.png')} style={{width:size,height:size,borderRadius:size*.23}}/>
  <span style={{fontSize:size*.72}}>Rayclip</span>
</div>;

const Eyebrow:React.FC<{children:React.ReactNode}> = ({children}) => <div className="eyebrow">{children}</div>;

const AndroidPhone:React.FC<{children:React.ReactNode;style?:React.CSSProperties}> = ({children,style}) =>
  <div className="android" style={style}>
    <div className="android-screen">
      <div className="android-status"><b>9:41</b><span>▴⌁ 82%</span></div>
      <div className="punch"/>
      {children}
      <div className="android-nav"><i/><i/><i/></div>
    </div>
  </div>;

const Bubble:React.FC<{phase:number;press:number}> = ({phase,press}) => {
  const angle=phase*560;
  return <div className="send-bubble" style={{transform:`scale(${1-press*.12})`}}>
    {phase<.86 && <span className="send-arrow" style={{opacity:phase>0?.38:1}}>➤</span>}
    {phase>0 && phase<.86 && <svg viewBox="0 0 64 64"><circle cx="32" cy="32" r="27" fill="none" stroke="white" strokeWidth="4" strokeDasharray="120 50" transform={`rotate(${angle} 32 32)`}/></svg>}
    {phase>=.86 && <span className="bubble-check">✓</span>}
  </div>;
};

type NotchKind='compact'|'link'|'drop'|'sending'|'screenshot';
const Notch:React.FC<{kind:NotchKind;progress?:number;appear?:number}> = ({kind,progress=0,appear=1}) => {
  const expanded=kind!=='compact';
  const w=expanded?500:190;
  const h=kind==='screenshot'?305:expanded?218:58;
  return <div className={`real-notch ${expanded?'expanded':''}`} style={{width:w,height:h,transform:`translateX(-50%) scale(${.94+appear*.06})`,opacity:appear}}>
    {kind==='compact' && <div className="camera-dot"/>}
    {kind==='link' && <div className="notch-content link-content">
      <div className="clipboard-icon">▣</div><b>rayclip.app/download</b><span>Received from Pixel</span>
      <button className="white-button">Open <i>↗</i></button>
    </div>}
    {kind==='drop' && <div className="notch-content drop-content"><div className="tray-icon">⇩</div><b>Drop to send</b><span>Release to send over local Wi‑Fi</span></div>}
    {kind==='sending' && <div className="notch-content drop-content"><div className="file-mini">ZIP</div><b>Sending Brand-kit.zip</b><span>Sending over local Wi‑Fi</span><div className="bar"><i style={{width:`${progress*100}%`}}/></div><small>{Math.round(progress*100)}%</small></div>}
    {kind==='screenshot' && <div className="notch-content shot-content"><div className="shot-thumb"><Landscape/></div><b>Screenshot from Pixel</b><div className="button-row"><button className="white-button">Copy <i>▣</i></button><button className="dark-button">Open <i>↗</i></button></div></div>}
  </div>;
};

const Mac:React.FC<{notch:NotchKind;progress?:number;appear?:number;children?:React.ReactNode;style?:React.CSSProperties}> = ({notch,progress,appear=1,children,style}) =>
  <div className="mac" style={style}>
    <div className="mac-lid"><div className="mac-screen"><div className="menu"><i/><i/><i/></div>{children}<Notch kind={notch} progress={progress} appear={appear}/></div></div>
    <div className="mac-base"/>
  </div>;

const Cursor:React.FC<{x:number;y:number;down?:number}> = ({x,y,down=0}) =>
  <div className="cursor" style={{left:x,top:y,transform:`scale(${1-down*.14})`}}><svg viewBox="0 0 44 54"><path d="M4 3L38 31 23 34 16 50z" fill="#fff" stroke="#000" strokeWidth="3"/></svg></div>;

const Landscape:React.FC = () => <div className="landscape"><i className="sun"/><i className="hill one"/><i className="hill two"/></div>;

const Intro:React.FC = () => {
  const f=useCurrentFrame(),{fps}=useVideoConfig(); const p=pop(f,fps,2,12,95); const t=smooth(f,24,52);
  return <Scene duration={90}><div className="halo"/><div className="center intro">
    <div style={{transform:`scale(${.72+p*.28})`,opacity:p}}><Brand/></div>
    <h1 style={{opacity:t,transform:`translateY(${(1-t)*26}px)`}}>Mac meets Android.<br/><span>Without the friction.</span></h1>
    <div className="rule" style={{transform:`scaleX(${smooth(f,45,76)})`}}/>
  </div></Scene>;
};

const LinkScene:React.FC = () => {
  const f=useCurrentFrame(),{fps}=useVideoConfig(); const enter=pop(f,fps,4,15,75);
  const copied=smooth(f,34,48); const press=smooth(f,66,71)*smooth(f,76,82,1,0); const phase=smooth(f,72,118);
  const receive=pop(f,fps,116,11,125); const notchKind:NotchKind=f<114?'compact':'link';
  const cursorX=470+smooth(f,60,72)*33, cursorY=690+smooth(f,60,72)*-38;
  return <Scene duration={225}>
    <div className="scene-heading"><Eyebrow>FROM ANDROID TO MAC</Eyebrow><h2>One tap.<br/>Right in the notch.</h2></div>
    <AndroidPhone style={{left:145,top:285,transform:`translateX(${(1-enter)*-150}px) rotate(-3deg)`}}>
      <div className="browser-ui"><div className="browser-top"><span>rayclip.app</span><i>⋮</i></div><div className="web-copy"><small>THE FASTEST WAY TO MOVE</small><b>rayclip.app/download</b><p>Your devices, finally in flow.</p></div>
      <div className="copy-toast" style={{opacity:copied,transform:`translateY(${(1-copied)*18}px)`}}>Link copied</div></div>
      <div className="bubble-wrap"><Bubble phase={phase} press={press}/></div>
    </AndroidPhone>
    <Mac notch={notchKind} appear={notchKind==='link'?receive:1} style={{right:85,top:355,transform:`translateX(${(1-enter)*170}px)`}}/>
    <Cursor x={cursorX} y={cursorY} down={press}/>
    <div className="motion-line link-line" style={{opacity:Math.sin(smooth(f,86,124)*Math.PI),transform:`scaleX(${smooth(f,86,124)})`}}/>
  </Scene>;
};

const FileScene:React.FC = () => {
  const f=useCurrentFrame(),{fps}=useVideoConfig(); const enter=pop(f,fps,2,15,80); const drag=smooth(f,44,104); const hover=pop(f,fps,96,10,145);
  const released=smooth(f,111,121); const progress=smooth(f,124,185); const kind:NotchKind=f<94?'compact':f<121?'drop':'sending';
  const x=interpolate(drag,[0,1],[420,948]); const y=interpolate(drag,[0,1],[708,292])-Math.sin(drag*Math.PI)*105;
  return <Scene duration={225}>
    <div className="scene-heading right"><Eyebrow>FILES, DELIVERED</Eyebrow><h2>Drop it.<br/>Watch it go.</h2></div>
    <Mac notch={kind} progress={progress} appear={kind==='compact'?1:hover} style={{left:290,top:250,transform:`translateY(${(1-enter)*90}px)`}}>
      <div className="finder-window"><div className="finder-title"><i/><i/><i/><b>Downloads</b></div><div className="finder-side"/><div className="files-grid">{['PDF','MOV','ZIP','PNG','DOC','AI'].map((t,i)=><div className={`finder-file f${i}`} key={t}><i/>{t}</div>)}</div></div>
    </Mac>
    {released<.85 && <div className="drag-file" style={{left:x,top:y,transform:`rotate(${interpolate(drag,[0,1],[-7,2])}deg) scale(${1-hover*.14})`,opacity:1-released}}><i>ZIP</i><b>Brand-kit.zip</b><span>18.4 MB</span></div>}
    <Cursor x={x+142} y={y+110} down={released}/>
  </Scene>;
};

const ScreenshotScene:React.FC = () => {
  const f=useCurrentFrame(),{fps}=useVideoConfig(); const enter=pop(f,fps,2,15,80); const flash=interpolate(f,[48,51,58],[0,1,0],clamp);
  const fly=smooth(f,64,116); const receive=pop(f,fps,112,10,130); const kind:NotchKind=f<110?'compact':'screenshot';
  const x=interpolate(fly,[0,1],[475,1190]); const y=600-Math.sin(fly*Math.PI)*230;
  return <Scene duration={225}>
    <div className="scene-heading"><Eyebrow>SCREENSHOTS, INSTANTLY</Eyebrow><h2>Capture there.<br/>Use it here.</h2></div>
    <AndroidPhone style={{left:150,top:290,transform:`translateX(${(1-enter)*-150}px) rotate(-2deg)`}}>
      <div className="camera-ui"><Landscape/><div className="focus-box"/><div className="shutter"/></div><div className="flash" style={{opacity:flash}}/>
    </AndroidPhone>
    <Mac notch={kind} appear={kind==='screenshot'?receive:1} style={{right:75,top:350,transform:`translateX(${(1-enter)*160}px)`}}/>
    {fly>0&&fly<1&&<div className="flying-shot" style={{left:x,top:y,transform:`rotate(${interpolate(fly,[0,1],[-8,4])}deg) scale(${1-Math.sin(fly*Math.PI)*.22})`}}><Landscape/></div>}
  </Scene>;
};

const BatteryScene:React.FC = () => {
  const f=useCurrentFrame(),{fps}=useVideoConfig(); const enter=pop(f,fps,0,15,80); const drop=pop(f,fps,42,10,145); const ring=smooth(f,54,100,0,100);
  return <Scene duration={135}>
    <div className="scene-heading right battery-heading"><Eyebrow>ALWAYS IN SIGHT</Eyebrow><h2>Your phone,<br/>at a glance.</h2></div>
    <Mac notch="compact" style={{left:185,top:265,transform:`scale(${.88+enter*.12}) translateY(${(1-enter)*80}px)`}}/>
    <div className="battery-pill" style={{opacity:drop,transform:`translateX(-50%) translateY(${(1-drop)*-34}px) scale(${.88+drop*.12})`}}>
      <div className="android-glyph"><i/><b/></div><div className="battery-copy"><b>Pixel fully charged</b><span>Ready to go</span></div>
      <div className="battery-ring" style={{background:`conic-gradient(#111 ${ring*3.6}deg,#aaa 0)`}}><i><b>{Math.round(ring)}</b><span>%</span></i></div>
    </div>
  </Scene>;
};

const Finale:React.FC = () => {
  const f=useCurrentFrame(),{fps}=useVideoConfig(); const p=pop(f,fps,0,12,95); const c=pop(f,fps,22,12,130);
  return <Scene duration={75}><div className="halo final"/><div className="center finale" style={{opacity:p,transform:`scale(${.82+p*.18})`}}><Brand size={72}/><h2>Everything moves.<br/><span>Nothing gets in the way.</span></h2><div className="end-pill" style={{transform:`scale(${c})`}}>Rayclip for Android + macOS <b>→</b></div></div></Scene>;
};

export const RayclipLaunch:React.FC = () => <AbsoluteFill className="film">
  <Audio src={staticFile('soundtrack.wav')} volume={.62}/><div className="grain"/><div className="edge-line one"/><div className="edge-line two"/>
  <Sequence from={0} durationInFrames={90}><Intro/></Sequence>
  <Sequence from={75} durationInFrames={225}><LinkScene/></Sequence>
  <Sequence from={285} durationInFrames={225}><FileScene/></Sequence>
  <Sequence from={495} durationInFrames={225}><ScreenshotScene/></Sequence>
  <Sequence from={705} durationInFrames={135}><BatteryScene/></Sequence>
  <Sequence from={825} durationInFrames={75}><Finale/></Sequence>
</AbsoluteFill>;
