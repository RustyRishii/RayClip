import React from 'react';
import {AbsoluteFill, Audio, Sequence, interpolate, staticFile, useCurrentFrame} from 'remotion';
import {useBrandFonts} from '../motion/lib';
import {DURATION, Grain, HUD, bf} from './core';
import {Open} from './Open';
import {Type} from './Type';
import {CameraSection} from './Camera';
import {GridSection} from './Grid';
import {CipherSection} from './Cipher';
import {ResolveSection} from './Resolve';

export {DURATION as MAINVID_DURATION};
export const MAINVID_FPS = 60;

/** Section boundaries in beats (120 BPM, 30 frames per beat @ 60fps). */
const CUTS: [number, number, React.FC][] = [
  [0, 8, Open],
  [8, 24, Type],
  [24, 44, CameraSection],
  [44, 56, GridSection],
  [56, 68, CipherSection],
  [68, 84, ResolveSection],
];

export const MainVid: React.FC = () => {
  useBrandFonts();
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{background: '#000', overflow: 'hidden'}}>
      <Audio src={staticFile('mainvid-score.wav')} volume={interpolate(f, [0, 6, DURATION - 20, DURATION], [0, 1, 1, 0], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'})} />
      {CUTS.map(([a, z, Comp]) => (
        <Sequence key={a} from={bf(a)} durationInFrames={bf(z - a)}>
          <Comp />
        </Sequence>
      ))}
      <Grain />
      <HUD />
    </AbsoluteFill>
  );
};
