/* ==========================================================================
   audiosynth.js — makes every ambience loop as plain numbers (no Web Audio needed), OFF the main thread.

   audio.js starts this file as a Web Worker on the first tap; the same functions can also be called directly
   (the fallback when module workers are missing, and what tools/audiocheck.mjs renders offline).

   Every loop is mono, seamless and click-free BY CONSTRUCTION:
     noise beds   the filters are warmed up first, the loop seam is an EQUAL-POWER crossfade (a linear fade of two unrelated
                  noises dips ~3 dB at the seam, which is heard as a soft pulse every few seconds), DC is removed, level is
                  normalised to a fixed RMS with a peak ceiling
     animal loops (birds, doves, crickets, frogs, bubbles) every note is written with a smooth envelope that starts and ends
                  at zero and is wrapped round the end of the loop, so the buffer is periodic: there is no seam to hear
   Nothing here uses a spiky random envelope: the old "crackle" layer is gone. Leaves are band-passed pink noise with a slow swell.

   LOOPS lists what exists: id -> { kind, seconds, rate (Hz), seed }. Rates are low on purpose (memory): the whole set is ~12 MB.
   ========================================================================== */

export const LOOPS = {
  /* raw colours (one-shots are cut from these, and the wind's swept filters run on `pink`) */
  pink:     { kind: 'pink',     seconds: 6,  rate: 32000, seed: 11 },
  white:    { kind: 'white',    seconds: 2,  rate: 32000, seed: 12 },
  brown:    { kind: 'brown',    seconds: 3,  rate: 22050, seed: 13 },
  /* finished beds */
  windLow:  { kind: 'windLow',  seconds: 6,  rate: 22050, seed: 21 },
  air:      { kind: 'air',      seconds: 4,  rate: 22050, seed: 22 },
  room:     { kind: 'room',     seconds: 5,  rate: 22050, seed: 23 },
  leaves:   { kind: 'leaves',   seconds: 6,  rate: 32000, seed: 24 },
  grass:    { kind: 'grass',    seconds: 4,  rate: 32000, seed: 25 },
  fall:     { kind: 'fall',     seconds: 6,  rate: 32000, seed: 31 },
  babble:   { kind: 'babble',   seconds: 7,  rate: 32000, seed: 32 },
  lap:      { kind: 'lap',      seconds: 8,  rate: 22050, seed: 33 },
  bubbles:  { kind: 'bubbles',  seconds: 5,  rate: 32000, seed: 34 },
  crickets: { kind: 'crickets', seconds: 5,  rate: 32000, seed: 41 },
  frogs:    { kind: 'frogs',    seconds: 8,  rate: 32000, seed: 42 },
  birds:    { kind: 'birds',    seconds: 14, rate: 32000, seed: 43 },
  doves:    { kind: 'doves',    seconds: 10, rate: 22050, seed: 44 },
  /* Phase 3: rain */
  rain:     { kind: 'rain',     seconds: 6,  rate: 32000, seed: 51 },
  roof:     { kind: 'roof',     seconds: 5,  rate: 22050, seed: 52 }
};
/* quietest / most basic first: the beds fade in one by one as they arrive */
export const ORDER = ['windLow', 'air', 'pink', 'room', 'grass', 'leaves', 'white', 'brown', 'lap', 'babble', 'fall', 'crickets', 'birds', 'doves', 'frogs', 'bubbles', 'rain', 'roof'];

const TAU = Math.PI * 2;
function mulberry32(a) { return function () { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }

/* ---------- building blocks ---------- */
/* RBJ biquad, coefficients can be re-aimed while running (used for the wobbling stream voices) */
function biquad(type, sr, f, q) {
  const s = { b0: 1, b1: 0, b2: 0, a1: 0, a2: 0, x1: 0, x2: 0, y1: 0, y2: 0 };
  s.set = (f2, q2 = q) => {
    const w = TAU * Math.min(f2, sr * 0.45) / sr, cw = Math.cos(w), al = Math.sin(w) / (2 * q2); let b0, b1, b2; const a0 = 1 + al;
    if (type === 'lowpass') { b1 = 1 - cw; b0 = b2 = b1 / 2; }
    else if (type === 'highpass') { b1 = -(1 + cw); b0 = b2 = (1 + cw) / 2; }
    else { b0 = al; b1 = 0; b2 = -al; }                                           // bandpass (constant 0 dB peak)
    s.b0 = b0 / a0; s.b1 = b1 / a0; s.b2 = b2 / a0; s.a1 = -2 * cw / a0; s.a2 = (1 - al) / a0;
  };
  s.run = x => { const y = s.b0 * x + s.b1 * s.x1 + s.b2 * s.x2 - s.a1 * s.y1 - s.a2 * s.y2; s.x2 = s.x1; s.x1 = x; s.y2 = s.y1; s.y1 = y; return y; };
  s.set(f, q); return s;
}
function colour(kind, rng) {
  let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0, last = 0;
  if (kind === 'white') return () => rng() * 2 - 1;
  if (kind === 'pink') return () => { const w = rng() * 2 - 1; b0 = 0.99886 * b0 + w * 0.0555179; b1 = 0.99332 * b1 + w * 0.0750759; b2 = 0.969 * b2 + w * 0.153852; b3 = 0.8665 * b3 + w * 0.3104856; b4 = 0.55 * b4 + w * 0.5329522; b5 = -0.7616 * b5 - w * 0.016898; const o = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.11; b6 = w * 0.115926; return o; };
  return () => { const w = rng() * 2 - 1; last = (last + 0.02 * w) / 1.02; return last * 3.5; };   // brown
}
/* run `gen` (a per-sample function) into a seamless loop: warm-up, equal-power seam, DC removal, RMS normalise */
function loopOf(sr, seconds, gen, { rms = 0.2, xfade = 0.5, peak = 0.92 } = {}) {
  const n = Math.floor(sr * seconds), xf = Math.floor(sr * xfade), warm = Math.floor(sr * 0.6), raw = new Float32Array(n + xf), out = new Float32Array(n);
  for (let i = 0; i < warm; i++) gen(i - warm);
  for (let i = 0; i < n + xf; i++) raw[i] = gen(i);
  let mean = 0; for (let i = 0; i < n + xf; i++) mean += raw[i]; mean /= (n + xf);
  for (let i = 0; i < n; i++) {
    if (i < xf) { const th = (i / xf) * Math.PI / 2; out[i] = (raw[i] - mean) * Math.sin(th) + (raw[n + i] - mean) * Math.cos(th); }
    else out[i] = raw[i] - mean;
  }
  return level(out, rms, peak);
}
function level(out, rms, peak = 0.92) {
  let e = 0, pk = 0; for (let i = 0; i < out.length; i++) { e += out[i] * out[i]; const a = Math.abs(out[i]); if (a > pk) pk = a; }
  e = Math.sqrt(e / out.length) || 1e-9; let k = rms / e; if (pk * k > peak) k = peak / pk;
  for (let i = 0; i < out.length; i++) out[i] *= k;
  return out;
}
/* add one enveloped, frequency-swept tone into a periodic buffer (indices wrap, so the loop has no seam) */
function note(out, sr, t0, dur, amp, freqAt, { attack = 0.25, h2 = 0, h3 = 0, trem = 0, tremHz = 0, shape = 'hann' } = {}) {
  const n = out.length, len = Math.max(8, Math.floor(dur * sr)), i0 = Math.floor(t0 * sr); let ph = 0;
  for (let i = 0; i < len; i++) {
    const u = i / len, f = freqAt(u); ph += TAU * f / sr;
    let env;
    if (shape === 'hann') env = 0.5 - 0.5 * Math.cos(TAU * u);
    else { const a = Math.min(1, u / attack); env = (0.5 - 0.5 * Math.cos(Math.PI * a)) * Math.pow(1 - u, 2.2); }     // 'pluck': smooth rise, long fall, ends at 0
    if (trem) env *= 1 - trem * (0.5 - 0.5 * Math.cos(TAU * tremHz * i / sr));
    let s = Math.sin(ph); if (h2) s += h2 * Math.sin(2 * ph); if (h3) s += h3 * Math.sin(3 * ph);
    out[((i0 + i) % n + n) % n] += s * env * amp;
  }
}

/* ---------- the loops ---------- */
export function generate(kind, sr, seconds, seed = 1) {
  const rng = mulberry32(seed), rr = (a, b) => a + (b - a) * rng(), n = Math.floor(sr * seconds);
  switch (kind) {
    case 'white': return loopOf(sr, seconds, colour('white', rng), { rms: 0.25, xfade: 0.2 });
    case 'pink': return loopOf(sr, seconds, colour('pink', rng), { rms: 0.2 });
    case 'brown': { const c = colour('brown', rng), hp = biquad('highpass', sr, 25, 0.7); return loopOf(sr, seconds, () => hp.run(c()), { rms: 0.22 }); }
    case 'windLow': { const c = colour('brown', rng), lp = biquad('lowpass', sr, 140, 0.5), hp = biquad('highpass', sr, 28, 0.7); return loopOf(sr, seconds, () => hp.run(lp.run(c())), { rms: 0.22, xfade: 0.8 }); }
    case 'air': { const c = colour('pink', rng), lp = biquad('lowpass', sr, 900, 0.5), hp = biquad('highpass', sr, 60, 0.7); return loopOf(sr, seconds, () => hp.run(lp.run(c())), { rms: 0.2 }); }
    case 'room': {                                                    // indoor "room tone": a low hush with a breath of air, nothing tonal
      const b = colour('brown', rng), p = colour('pink', rng), lp = biquad('lowpass', sr, 210, 0.5), hp = biquad('highpass', sr, 35, 0.7), lp2 = biquad('lowpass', sr, 1800, 0.5);
      return loopOf(sr, seconds, () => hp.run(lp.run(b())) + 0.1 * lp2.run(p()), { rms: 0.2, xfade: 0.8 });
    }
    case 'leaves': {                                                  // leaves: airy band of pink noise with a slow, smooth swell (periodic over the loop)
      const c = colour('pink', rng), bp = biquad('bandpass', sr, 3800, 0.55), hp = biquad('highpass', sr, 1700, 0.7), lp = biquad('lowpass', sr, 9000, 0.6);
      const p1 = rr(0, TAU), p2 = rr(0, TAU);
      return loopOf(sr, seconds, i => { const t = i / sr; return lp.run(hp.run(bp.run(c()))) * (0.72 + 0.18 * Math.sin(TAU * t * 2 / seconds + p1) + 0.10 * Math.sin(TAU * t * 5 / seconds + p2)); }, { rms: 0.16 });
    }
    case 'grass': { const c = colour('white', rng), bp = biquad('bandpass', sr, 6200, 0.8), lp = biquad('lowpass', sr, 10500, 0.6); const p1 = rr(0, TAU); return loopOf(sr, seconds, i => lp.run(bp.run(c())) * (0.8 + 0.2 * Math.sin(TAU * (i / sr) * 3 / seconds + p1)), { rms: 0.14 }); }
    case 'fall': {                                                    // waterfall: roar + spray hiss + low rumble, already mixed
      const p = colour('pink', rng), w = colour('white', rng), b = colour('brown', rng);
      const r1 = biquad('bandpass', sr, 900, 0.45), r2 = biquad('lowpass', sr, 4200, 0.5), h1 = biquad('highpass', sr, 3200, 0.6), h2 = biquad('lowpass', sr, 9000, 0.5), l1 = biquad('lowpass', sr, 260, 0.5), dc = biquad('highpass', sr, 30, 0.7);
      return loopOf(sr, seconds, () => r2.run(r1.run(p())) * 1.0 + h2.run(h1.run(w())) * 0.10 + dc.run(l1.run(b())) * 0.55, { rms: 0.2 });
    }
    case 'babble': {                                                  // stream: three resonant voices whose pitch wobbles (whole numbers of wobbles per loop)
      const p = colour('pink', rng), w = colour('white', rng), A = biquad('bandpass', sr, 620, 1.6), B = biquad('bandpass', sr, 1500, 2.4), C = biquad('bandpass', sr, 2600, 3.2), lp = biquad('lowpass', sr, 7000, 0.6);
      const ka = Math.round(0.7 * seconds), kb = Math.round(1.3 * seconds), kc = Math.round(2.1 * seconds), pa = rr(0, TAU), pb = rr(0, TAU), pc = rr(0, TAU);
      return loopOf(sr, seconds, i => {
        if ((i & 31) === 0) { const t = i / sr / seconds * TAU; A.set(620 + 260 * Math.sin(ka * t + pa)); B.set(1500 + 520 * Math.sin(kb * t + pb)); C.set(2600 + 900 * Math.sin(kc * t + pc)); }
        const x = p(); return lp.run(A.run(x) * 1.0 + B.run(x) * 0.7 + C.run(w()) * 0.28);
      }, { rms: 0.17 });
    }
    case 'lap': {                                                     // lake shore: slow swells of low water noise (6 swells per loop, uneven sizes)
      const b = colour('brown', rng), lp = biquad('lowpass', sr, 480, 0.6), hp = biquad('highpass', sr, 40, 0.7), p1 = rr(0, TAU);
      return loopOf(sr, seconds, i => { const t = i / sr / seconds * TAU, sw = 0.5 + 0.5 * Math.sin(6 * t), sw2 = 0.5 + 0.5 * Math.sin(1 * t + p1); return hp.run(lp.run(b())) * (0.35 + 0.65 * sw * sw) * (0.7 + 0.3 * sw2); }, { rms: 0.17, xfade: 0.8 });
    }
    case 'bubbles': {                                                 // aquarium / pool pump: small rising blips, a few per second
      const out = new Float32Array(n);
      for (let t = 0; t < seconds; t += rr(0.07, 0.3)) { const f = rr(500, 1900), d = rr(0.03, 0.07); note(out, sr, t, d, rr(0.25, 1), u => f * (1 + 0.9 * u)); }
      return level(out, 0.09, 0.8);
    }
    case 'crickets': {                                                // field crickets: trains of 3-4 short pulses around 4-5 kHz, several individuals at different distances
      const out = new Float32Array(n);
      for (let v = 0; v < 6; v++) {
        const f = rr(4100, 5200), reps = Math.max(4, Math.round(seconds / rr(0.42, 0.8))), period = seconds / reps, pulses = v % 2 ? 3 : 4, amp = Math.pow(rr(0.35, 1), 1.6), off = rr(0, period);
        for (let k = 0; k < reps; k++) { const t0 = off + k * period + rr(-0.012, 0.012), a = amp * rr(0.85, 1.1); for (let p = 0; p < pulses; p++) note(out, sr, t0 + p * 0.031, 0.019, a * (p === 0 ? 0.7 : 1), () => f); }
      }
      return level(out, 0.07, 0.7);
    }
    case 'frogs': {                                                   // reed frogs ("tink ... tink") + a couple of lower pulsed croakers
      const out = new Float32Array(n);
      for (let v = 0; v < 5; v++) {
        const f = rr(2500, 3400), amp = Math.pow(rr(0.3, 1), 1.5); let t = rr(0, 1.2);
        while (t < seconds) { const burst = 1 + Math.floor(rr(0, 4)); for (let k = 0; k < burst && t < seconds; k++) { note(out, sr, t, rr(0.045, 0.07), amp * rr(0.8, 1.1), u => f * (1 + 0.03 * u), { shape: 'pluck', attack: 0.12, h2: 0.12 }); t += rr(0.38, 0.62); } t += rr(0.5, 2.2); }
      }
      for (let v = 0; v < 2; v++) {
        const f = rr(420, 640), amp = rr(0.5, 0.9), pr = rr(26, 38); let t = rr(0.5, 2.5);
        while (t < seconds - 0.1) { note(out, sr, t, rr(0.28, 0.42), amp, u => f * (1 - 0.05 * u), { h2: 0.35, h3: 0.15, trem: 0.85, tremHz: pr }); t += rr(1.8, 4.2); }
      }
      return level(out, 0.08, 0.75);
    }
    case 'birds': {                                                   // three daytime songsters with different registers; sparse phrases, long gaps
      const out = new Float32Array(n);
      const singers = [
        { lo: 2300, hi: 3600, notes: [3, 6], len: [0.07, 0.16], gap: [0.05, 0.12], amp: 0.9, every: [2.6, 5.5], vib: 0.02 },   // bulbul-like liquid phrases
        { lo: 3800, hi: 5600, notes: [4, 9], len: [0.035, 0.07], gap: [0.03, 0.06], amp: 0.5, every: [3.5, 7], vib: 0.05 },    // thin, fast twitter (sunbird / white-eye)
        { lo: 1300, hi: 2000, notes: [2, 3], len: [0.18, 0.32], gap: [0.08, 0.16], amp: 0.7, every: [5, 9], vib: 0.0 }         // slow fluting whistles (oriole)
      ];
      singers.forEach(s => {
        let t = rr(0.2, s.every[0]);
        while (t < seconds - 0.5) {
          const k = Math.round(rr(s.notes[0], s.notes[1])), a = s.amp * rr(0.45, 1); let tt = t, f = rr(s.lo, s.hi);
          for (let j = 0; j < k; j++) {
            const d = rr(s.len[0], s.len[1]), f0 = f, f1 = Math.min(s.hi * 1.15, Math.max(s.lo * 0.85, f * rr(0.78, 1.3))), vr = rr(18, 32), vd = s.vib * rr(0.3, 1);
            note(out, sr, tt, d, a * rr(0.75, 1.05), u => (f0 + (f1 - f0) * u * u) * (1 + vd * Math.sin(TAU * vr * u * d)), { h2: 0.06 });
            tt += d + rr(s.gap[0], s.gap[1]); f = f1 * rr(0.9, 1.1);
          }
          t = tt + rr(s.every[0], s.every[1]);
        }
      });
      return level(out, 0.06, 0.7);
    }
    case 'rain': {                                                    // rain on grass and leaves: a steady hush (band-passed noise) with a fine scatter of drop ticks
      const p = colour('pink', rng), w = colour('white', rng), b1 = biquad('bandpass', sr, 3100, 0.45), h1 = biquad('highpass', sr, 1100, 0.7), b2 = biquad('bandpass', sr, 7600, 0.7), l2 = biquad('lowpass', sr, 12000, 0.6);
      const ph1 = rr(0, TAU), ph2 = rr(0, TAU);
      const out = loopOf(sr, seconds, i => { const t = i / sr / seconds * TAU; return (h1.run(b1.run(p())) * 1.0 + l2.run(b2.run(w())) * 0.32) * (0.9 + 0.07 * Math.sin(2 * t + ph1) + 0.05 * Math.sin(5 * t + ph2)); }, { rms: 0.15, xfade: 0.6 });
      for (let k = 0, drops = Math.floor(seconds * 130); k < drops; k++) {        // single drops landing close by: 2-6 ms ticks, wrapped round the loop end so the buffer stays periodic
        const at = Math.floor(rng() * n), len = Math.floor(sr * rr(0.002, 0.006)), amp = Math.pow(rng(), 2.2) * 0.5, f = rr(0.25, 0.7);
        for (let j = 0; j < len; j++) { const u = j / len; out[(at + j) % n] += (rng() * 2 - 1) * amp * Math.exp(-5 * u) * (1 - u) * f; }
      }
      return level(out, 0.17, 0.85);
    }
    case 'roof': {                                                    // rain heard from inside: a roof-drum of pink noise and soft low thumps
      const p = colour('pink', rng), b1 = biquad('bandpass', sr, 760, 0.5), l1 = biquad('lowpass', sr, 2400, 0.6), h1 = biquad('highpass', sr, 90, 0.7);
      const out = loopOf(sr, seconds, () => h1.run(l1.run(b1.run(p()))), { rms: 0.15, xfade: 0.6 });
      for (let k = 0, drops = Math.floor(seconds * 28); k < drops; k++) note(out, sr, rng() * seconds, rr(0.025, 0.06), Math.pow(rng(), 1.8) * 0.5, () => rr(95, 190), { shape: 'pluck', attack: 0.08 });
      return level(out, 0.16, 0.85);
    }
    case 'doves': {                                                   // Cape turtle dove: "kuk-COORRR-uk", a bout of calls, then quiet
      const out = new Float32Array(n);
      const bout = (t, f, amp, reps) => { for (let k = 0; k < reps; k++) { const a = amp * (0.75 + 0.25 * Math.sin(Math.PI * (k + 0.5) / reps));
        note(out, sr, t, 0.13, a * 0.6, u => f * (0.97 + 0.04 * u), { h2: 0.1 });
        note(out, sr, t + 0.2, 0.42, a, u => f * (1.07 - 0.05 * u), { h2: 0.12, trem: 0.45, tremHz: 21 });
        note(out, sr, t + 0.68, 0.14, a * 0.55, u => f * (0.96 - 0.03 * u), { h2: 0.1 });
        t += 1.02; } };
      bout(0.4, 545, 1, 4); bout(5.6, 610, 0.5, 3);
      return level(out, 0.07, 0.7);
    }
  }
  throw new Error('audiosynth: unknown loop ' + kind);
}

/* ---------- worker entry: { rate overrides?, ids } -> one message per finished loop (transferred, zero-copy) ---------- */
if (typeof WorkerGlobalScope !== 'undefined' && typeof self !== 'undefined' && self instanceof WorkerGlobalScope) {
  self.onmessage = e => {
    const ids = e.data.ids || ORDER;
    for (const id of ids) { const L = LOOPS[id]; if (!L) continue; const data = generate(L.kind, L.rate, L.seconds, L.seed); self.postMessage({ id, rate: L.rate, data }, [data.buffer]); }
    self.postMessage({ done: true });
  };
}
