/* cavesounds.js — every cave noise, synthesised on the shared audio engine (no files). Respects the player's mute. */
export function createCaveSounds(audio) {
  let noiseBuf = null;
  const noise = ctx => {
    if (noiseBuf) return noiseBuf;
    noiseBuf = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
    const d = noiseBuf.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    return noiseBuf;
  };
  const env = (ctx, out, t, dur, vol, attack) => { const g = ctx.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + attack); g.gain.exponentialRampToValueAtTime(0.0001, t + dur); g.connect(out); return g; };
  const tone = (ctx, out, t, { type = 'sine', from, to = from, dur, vol, attack = 0.02 }) => {
    const o = ctx.createOscillator(), g = env(ctx, out, t, dur, vol, attack);
    o.type = type; o.frequency.setValueAtTime(from, t); o.frequency.exponentialRampToValueAtTime(to, t + dur);
    o.connect(g); o.start(t); o.stop(t + dur + 0.05); o.onended = () => { o.disconnect(); g.disconnect(); };
  };
  const hiss = (ctx, out, t, { freq, q = 4, to = freq, dur, vol, attack = 0.02 }) => {
    const s = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = env(ctx, out, t, dur, vol, attack);
    s.buffer = noise(ctx); s.loop = true; f.type = 'bandpass'; f.Q.value = q; f.frequency.setValueAtTime(freq, t); f.frequency.exponentialRampToValueAtTime(to, t + dur);
    s.connect(f); f.connect(g); s.start(t); s.stop(t + dur + 0.05); s.onended = () => { s.disconnect(); f.disconnect(); g.disconnect(); };
  };
  const play = build => () => { if (audio) audio.shot((ctx, out, b, t) => build(ctx, out, t), 'sfx'); };
  return {
    step: play((c, o, t) => hiss(c, o, t, { freq: 420 + Math.random() * 260, q: 1.4, dur: 0.14, vol: 0.14, attack: 0.008 })),
    drip: play((c, o, t) => { tone(c, o, t, { from: 1100 + Math.random() * 500, to: 600, dur: 0.12, vol: 0.12, attack: 0.005 }); tone(c, o, t + 0.28, { from: 900, to: 520, dur: 0.1, vol: 0.04, attack: 0.005 }); }),
    chime: play((c, o, t) => [523, 784, 988, 1319].forEach((f, i) => tone(c, o, t + i * 0.23, { from: f, dur: 1.8, vol: 0.05 }))),
    whisper: play((c, o, t) => { for (let i = 0; i < 6; i++) hiss(c, o, t + i * 0.19 + Math.random() * 0.05, { freq: 1500 + Math.random() * 1700, q: 7, dur: 0.17, vol: 0.09, attack: 0.05 }); }),
    stone: play((c, o, t) => hiss(c, o, t, { freq: 150, to: 70, q: 2, dur: 1.6, vol: 0.4, attack: 0.3 })),
    drum: play((c, o, t) => [0, 0.55, 1.1].forEach((d, i) => tone(c, o, t + d, { from: 90, to: 38, dur: 0.5, vol: 0.3 - i * 0.06, attack: 0.01 }))),
    growl: play((c, o, t) => { tone(c, o, t, { type: 'sawtooth', from: 74, to: 41, dur: 2.2, vol: 0.11, attack: 0.5 }); tone(c, o, t, { type: 'sawtooth', from: 79, to: 44, dur: 2.2, vol: 0.09, attack: 0.5 }); hiss(c, o, t, { freq: 220, to: 120, q: 3, dur: 2.2, vol: 0.18, attack: 0.6 }); }),
    chains: play((c, o, t) => { for (let i = 0; i < 9; i++) tone(c, o, t + i * 0.07 + Math.random() * 0.04, { type: 'square', from: 1700 + Math.random() * 1600, to: 900, dur: 0.09, vol: 0.018, attack: 0.004 }); }),
    heart: play((c, o, t) => [0, 0.28, 1.5, 1.78].forEach((d, i) => tone(c, o, t + d, { from: 68, to: 34, dur: 0.3, vol: i % 2 ? 0.28 : 0.42, attack: 0.01 }))),
    bats: play((c, o, t) => { for (let i = 0; i < 18; i++) hiss(c, o, t + Math.random() * 1.2, { freq: 3500 + Math.random() * 2500, q: 12, dur: 0.07, vol: 0.12, attack: 0.008 }); }),
    gasp: play((c, o, t) => { tone(c, o, t, { type: 'triangle', from: 880, to: 140, dur: 0.9, vol: 0.1, attack: 0.02 }); hiss(c, o, t, { freq: 2400, to: 400, q: 2, dur: 0.9, vol: 0.2 }); }),
    enter: play((c, o, t) => { tone(c, o, t, { from: 110, to: 40, dur: 1.4, vol: 0.22 }); hiss(c, o, t, { freq: 600, to: 90, q: 1, dur: 1.4, vol: 0.2, attack: 0.2 }); })
  };
}
