import React from 'react';
import {Composition} from 'remotion';
import {RayclipLaunch} from './RayclipLaunch';

export const Root: React.FC = () => (
  <Composition
    id="RayclipLaunch"
    component={RayclipLaunch}
    durationInFrames={900}
    fps={30}
    width={1920}
    height={1080}
  />
);
