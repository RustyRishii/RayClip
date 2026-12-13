import React from 'react';
import {Composition, Still} from 'remotion';
import {Feature, STORE_SLIDES} from './store/Slides';
import {RayclipLaunch} from './RayclipLaunch';
import {MOTION_DURATION, RayclipMotion} from './motion/RayclipMotion';
import {MAINVID_DURATION, MAINVID_FPS, MainVid} from './mainvid/MainVid';

export const Root: React.FC = () => (
  <>
    <Composition
      id="RayclipLaunch"
      component={RayclipLaunch}
      durationInFrames={900}
      fps={30}
      width={1920}
      height={1080}
    />
    <Composition
      id="MainVid"
      component={MainVid}
      durationInFrames={MAINVID_DURATION}
      fps={MAINVID_FPS}
      width={1920}
      height={1080}
    />
    <Composition
      id="RayclipMotion"
      component={RayclipMotion}
      durationInFrames={MOTION_DURATION}
      fps={30}
      width={1920}
      height={1080}
    />
    {STORE_SLIDES.map(([id, C]) => <Still key={id} id={id} component={C} width={1080} height={1920} />)}
    <Still id="StoreFeature" component={Feature} width={1024} height={500} />
  </>
);
