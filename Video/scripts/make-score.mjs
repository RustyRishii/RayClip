// Synthesizes the MainVid score: 120 BPM, 84 beats (42 s), 44.1 kHz stereo.
// Every hit is placed on the same beat grid the animation is authored on.
// Run: node scripts/make-score.mjs  →  public/mainvid-score.wav
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const SR = 44100;
const BPM = 120;
const SPB = 60 / BPM; // seconds per beat
const BEATS = 84;
const N = Math.ceil((BEATS * SPB + 0.5) * SR);
const L = new Float32Array(N);
const R = new Float32Array(N);

let seed = 7;
const rnd = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296) * 2 - 1;
const at = (beat) => Math.floor(beat * SPB * SR);
const add = (i, l, r = l) => { if (i >= 0 && i < N) { L[i] += l; R[i] += r; } };

// ---------------- instruments ----------------
function kick(beat, gain = 1) {
  const s = at(beat);
  let ph = 0;
  for (let i = 0; i < SR * 0.45; i++) {
    const t = i / SR;
    const f = 48 + 110 * Math.exp(-t * 32);
    ph += (2 * Math.PI * f) / SR;
    const env = Math.exp(-t * 7.5);
    const click = i < 90 ? rnd() * 0.3 * (1 - i / 90) : 0;
    add(s + i, (Math.sin(ph) * env + click) * 0.9 * gain);
  }
}
function hat(beat, gain = 1, open = false) {
  const s = at(beat);
  let hp = 0; let prev = 0;
  const len = open ? 0.22 : 0.05;
  for (let i = 0; i < SR * len; i++) {
    const t = i / SR;
    const n = rnd();
    hp = 0.92 * (hp + n - prev); prev = n;
    const env = Math.exp(-t * (open ? 18 : 70));
    add(s + i, hp * env * 0.16 * gain, hp * env * 0.13 * gain);
  }
}
function clap(beat, gain = 1) {
  const s = at(beat);
  let bp = 0;
  for (let i = 0; i < SR * 0.25; i++) {
    const t = i / SR;
    const burst = [0, 0.011, 0.022].reduce((a, o) => a + (t >= o ? Math.exp(-(t - o) * 90) : 0), 0) + Math.exp(-t * 16) * 0.5;
    bp = bp * 0.55 + rnd() * 0.45;
    add(s + i, bp * burst * 0.34 * gain, bp * burst * 0.3 * gain);
  }
}
function bass(beat, beats, freq, gain = 1) {
  const s = at(beat); const len = beats * SPB * SR;
  let ph = 0; let lp = 0;
  for (let i = 0; i < len; i++) {
    const t = i / SR;
    ph += (2 * Math.PI * freq) / SR;
    const saw = ((ph / (2 * Math.PI)) % 1) * 2 - 1;
    lp += 0.06 * (saw - lp);
    const env = Math.min(1, t * 200) * Math.exp(-t * 2.2) * Math.min(1, (len - i) / 400);
    add(s + i, (lp * 0.55 + Math.sin(ph) * 0.5) * env * 0.42 * gain);
  }
}
function pad(beat, beats, freqs, gain = 1) {
  const s = at(beat); const len = beats * SPB * SR;
  const phs = freqs.map(() => 0);
  for (let i = 0; i < len; i++) {
    const t = i / SR;
    const env = Math.min(1, t / 1.2) * Math.min(1, (len - i) / (SR * 0.8));
    let l = 0; let r = 0;
    freqs.forEach((f, k) => {
      phs[k] += (2 * Math.PI * f * (1 + 0.002 * Math.sin(t * 0.7 + k))) / SR;
      const v = Math.sin(phs[k]) + 0.3 * Math.sin(phs[k] * 2);
      l += v * (k % 2 ? 0.7 : 1); r += v * (k % 2 ? 1 : 0.7);
    });
    add(s + i, (l / freqs.length) * env * 0.09 * gain, (r / freqs.length) * env * 0.09 * gain);
  }
}
function riser(b0, b1, gain = 1) {
  const s = at(b0); const len = at(b1) - s;
  let lp = 0; let ph = 0;
  for (let i = 0; i < len; i++) {
    const p = i / len;
    const cut = 0.01 + p * p * 0.5;
    lp += cut * (rnd() - lp);
    ph += (2 * Math.PI * (200 + 1600 * p * p)) / SR;
    const env = p ** 2.2;
    add(s + i, (lp * 0.5 + Math.sin(ph) * 0.12) * env * 0.5 * gain, (lp * 0.45 + Math.sin(ph * 1.01) * 0.12) * env * 0.5 * gain);
  }
}
function whoosh(b0, beats, gain = 1) {
  const s = at(b0); const len = beats * SPB * SR;
  let lp = 0;
  for (let i = 0; i < len; i++) {
    const p = i / len;
    const env = Math.sin(Math.PI * p) ** 2;
    lp += (0.02 + 0.3 * env) * (rnd() - lp);
    const pan = p * 2 - 1;
    add(s + i, lp * env * 0.6 * gain * (1 - pan * 0.6), lp * env * 0.6 * gain * (1 + pan * 0.6));
  }
}
function impact(beat, gain = 1) {
  const s = at(beat);
  let ph = 0; let lp = 0;
  for (let i = 0; i < SR * 1.6; i++) {
    const t = i / SR;
    ph += (2 * Math.PI * (38 + 60 * Math.exp(-t * 9))) / SR;
    lp += 0.2 * (rnd() - lp);
    const v = Math.sin(ph) * Math.exp(-t * 2.6) * 0.9 + lp * Math.exp(-t * 7) * 0.5;
    add(s + i, v * gain);
  }
}
function tick(beat, gain = 1, freq = 3200) {
  const s = at(beat);
  for (let i = 0; i < SR * 0.02; i++) {
    const t = i / SR;
    add(s + i, (Math.sin(2 * Math.PI * freq * t) * 0.6 + rnd() * 0.4) * Math.exp(-t * 320) * 0.3 * gain);
  }
}
function blip(beat, freq, gain = 1, dur = 0.14) {
  const s = at(beat);
  for (let i = 0; i < SR * dur; i++) {
    const t = i / SR;
    const v = Math.sin(2 * Math.PI * freq * t) + 0.25 * Math.sin(2 * Math.PI * freq * 2 * t);
    add(s + i, v * Math.exp(-t * (6 / dur)) * 0.14 * gain);
  }
}

// ---------------- arrangement (global beats) ----------------
const A = 55, D = 73.42, E_ = 82.41, Fs = 92.5, B = 61.74, G = 98;

// 01 LINE (0–8): drone + heartbeat
pad(0, 8.2, [A, A * 1.5, A * 2, A * 3], 1.2);
kick(1, 0.6); kick(2, 0.7);
riser(2.3, 2.85, 0.6); whoosh(2.75, 0.6, 1.1);
for (let i = 0; i < 9; i++) blip(3.1 + i * 0.25, 880 * (1 + i * 0.12), 0.5, 0.1);
impact(5.45, 0.7);
riser(6.9, 8, 1.2);

// Grooves
const groove = (from, to, notes, opts = {}) => {
  for (let b = from; b < to; b++) {
    kick(b, opts.kick ?? 1);
    hat(b + 0.5, 0.9);
    if (opts.hat16) { hat(b + 0.25, 0.4); hat(b + 0.75, 0.4); }
    if ((b - from) % 2 === 1 && !opts.noClap) clap(b, 0.9);
    const n = notes[Math.floor((b - from) / 2) % notes.length];
    bass(b, 0.45, n, 1); bass(b + 0.5, 0.4, n * (opts.oct ? 2 : 1), 0.7);
  }
};

// 02 TYPE (8–24)
impact(8, 1);
groove(8, 11, [A, A, D, E_]);
whoosh(10.9, 1.1, 1.2); impact(12, 0.6);
for (let i = 0; i < 5; i++) tick(12.3 + i * 0.09, 1.4, 900);
groove(12, 14.4, [A, D]);
riser(14.4, 15.85, 0.9);
impact(16, 1);
groove(16, 21.6, [Fs, D, A, E_], {hat16: true});
riser(20, 23.3, 1); whoosh(22.4, 1, 1);
tick(23.3, 2, 1200);

// 03 CAMERA (24–44)
impact(24, 1.1);
pad(24, 20, [D, D * 1.5, D * 2, Fs * 2], 0.8);
groove(26, 34, [D, B, G / 2 * 2, A], {oct: true});
whoosh(26, 2, 1);
for (let i = 0; i < 20; i++) tick(28.25 + i * 0.066, 0.8, 2400 + (i % 3) * 300);
tick(30.0, 2, 1800); tick(30.08, 2, 1500);
for (let i = 0; i < 20; i++) blip(30.35 + i * 0.07, 1200 + i * 60, 0.35, 0.08);
kick(33.4, 0.7);
riser(34.2, 35.9, 0.7); tick(35.95, 1.6, 2000);
whoosh(36.3, 1.3, 1.4);
impact(37.5, 0.9);
groove(37.5, 43, [A, Fs, D, E_], {hat16: true});
[38, 39, 40, 42, 42.85, 43.1].forEach((b, i) => blip(b, [660, 740, 880, 990, 1100, 660][i], 1.1, 0.22));

// 04 GRID (44–56)
impact(44, 0.9);
riser(44.1, 46.3, 0.5);
groove(46, 52.6, [D, A, B, E_]);
for (let i = 0; i < 7; i++) { tick(48 + i * 0.1, 1.6, 1400); tick(50.2 + i * 0.1, 1.2, 1100); }
riser(52.6, 55.2, 1.3); whoosh(53.2, 2, 1.2);

// 05 CIPHER (56–68)
impact(56, 1.2);
pad(56, 12, [B / 2 * 2, Fs, B * 2, D * 2], 1);
whoosh(56.9, 1.3, 1.4);
for (let i = 0; i < 12; i++) blip(58.4 + i * 0.1, 500 + i * 70, 0.5, 0.09);
blip(61, 880, 1.2, 0.3);
for (let b = 57; b < 61; b++) { kick(b, 0.7); hat(b + 0.5, 0.6); }
whoosh(61.5, 0.8, 1);
for (let b = 62; b < 65; b++) { kick(b, 0.8); hat(b + 0.25, 0.5); hat(b + 0.5, 0.8); hat(b + 0.75, 0.5); }
riser(63.4, 64.95, 0.9);
impact(65, 1.3); clap(65, 1.2);
for (let i = 0; i < 24; i++) tick(65.75 + i * 0.07, 0.8, 2600);
groove(66, 67.5, [B]);
riser(67.3, 68, 0.6);

// 06 RESOLVE (68–84)
for (let i = 0; i < 20; i++) blip(68.3 + (i * 7 % 20) / 20 * 1.6 + 0.5, 1320 + i * 40, 0.3, 0.12);
riser(68.8, 71.7, 0.8);
impact(71.7, 1); impact(72, 0.8);
pad(72, 12, [A, E_, A * 2, Fs * 2 / 2 * 2, E_ * 2], 1.4);
[73.0, 73.075, 73.15, 73.225, 73.3, 73.375, 73.45].forEach((b, i) => blip(b, [440, 554, 659, 740, 880, 988, 1109][i], 0.8, 0.3));
groove(74, 81.4, [A, Fs, D, E_]);
riser(80.6, 81.95, 0.9);
impact(82, 0.7);
blip(83, 880, 1.4, 0.6); blip(83, 1760, 0.5, 0.6);

// ---------------- master + write ----------------
let peak = 0;
for (let i = 0; i < N; i++) {
  L[i] = Math.tanh(L[i] * 1.1);
  R[i] = Math.tanh(R[i] * 1.1);
  peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i]));
}
const norm = 0.92 / peak;
const out = Buffer.alloc(44 + N * 4);
out.write('RIFF', 0); out.writeUInt32LE(36 + N * 4, 4); out.write('WAVE', 8);
out.write('fmt ', 12); out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(2, 22);
out.writeUInt32LE(SR, 24); out.writeUInt32LE(SR * 4, 28); out.writeUInt16LE(4, 32); out.writeUInt16LE(16, 34);
out.write('data', 36); out.writeUInt32LE(N * 4, 40);
for (let i = 0; i < N; i++) {
  const fade = Math.min(1, (N - i) / (SR * 0.5));
  out.writeInt16LE(Math.round(Math.max(-1, Math.min(1, L[i] * norm * fade)) * 32767), 44 + i * 4);
  out.writeInt16LE(Math.round(Math.max(-1, Math.min(1, R[i] * norm * fade)) * 32767), 46 + i * 4);
}
const dir = path.dirname(fileURLToPath(import.meta.url));
const file = path.resolve(dir, '../public/mainvid-score.wav');
fs.writeFileSync(file, out);
console.log(`wrote ${file} (${(N / SR).toFixed(1)}s)`);
