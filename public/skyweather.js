/* ==========================================================================
   skyweather.js — the sky's mood: clear · fair · cloudy · overcast · rain · thunderstorm.

   (weather.js still drives the WIND; this module drives what you see overhead and under it. The two talk: a storm asks for a windy spell.)

   A slow random walk over six moods, steered by astro.js `climate(day)` for Lusaka:
     rainy season (Nov-Apr)   cloud builds through the day and storms are likeliest in the afternoon (13-19 h): the real pattern
     cool dry (May-Aug)       clear, cold, almost never a cloud
     hot dry (Sep-Oct)        clear and hazy with dust; the odd late build-up in October
   Moods only move one step along the ladder at a time (clear can't jump to a storm), clouds build over ~30 s, rain fades in over ~10 s.

   Output every frame (see `out`): cover (cloud amount), gloom (how dark and grey), rain, wet (ground wetness: rises in rain, dries in ~3 min),
   haze (dust), flash (lightning), green (seasonal greenness). environment.js turns these into colours, fog, light and uniforms.
   Lightning: during a storm a strike every 6-22 s: a quick double flash, then thunder after dist/343 s (callback `onThunder`).

   Console: meadow.sky.weather('clear' | 'fair' | 'cloudy' | 'overcast' | 'rain' | 'storm' | 'auto')
   ========================================================================== */
import { mulberry32, clamp } from './config.js';

export const MOODS = ['clear', 'fair', 'cloudy', 'overcast', 'rain', 'storm'];
const TARGET = {
  clear:    { cover: 0.02, gloom: 0.00, rain: 0.0, label: 'Clear' },
  fair:     { cover: 0.30, gloom: 0.02, rain: 0.0, label: 'Fair, some cloud' },
  cloudy:   { cover: 0.62, gloom: 0.18, rain: 0.0, label: 'Cloudy' },
  overcast: { cover: 0.95, gloom: 0.46, rain: 0.0, label: 'Overcast' },
  rain:     { cover: 1.00, gloom: 0.66, rain: 0.55, label: 'Rain' },
  storm:    { cover: 1.00, gloom: 0.92, rain: 1.0, label: 'Thunderstorm' }
};
const DWELL = { clear: [120, 300], fair: [100, 240], cloudy: [90, 200], overcast: [70, 150], rain: [110, 230], storm: [90, 170] };

/* the mood weights and the one-step transition, shared with sharedsky.js so every player's random walk uses the same rules */
export function moodWeights(c, hour) {
  const pm = Math.exp(-Math.pow((hour - 16) / 3.2, 2)), rs = c.rainChance;             // afternoon storm bump
  return { clear: (1 - c.cloudiness) * 1.8 + 0.05, fair: 1.0, cloudy: c.cloudiness * 1.3 + 0.05, overcast: c.cloudiness * 0.55 * (0.4 + rs) + 0.01, rain: rs * (0.25 + 0.9 * pm) + 0.005, storm: rs * rs * 1.3 * pm + 0.002 };
}
/* r = a random number in [0, 1): the mood that follows `mood` */
export function chooseNext(mood, c, hour, r) {
  const W = moodWeights(c, hour), i = MOODS.indexOf(mood);
  const cand = [[i, 0.35]];                                          // staying is allowed (short)
  if (i > 0) cand.push([i - 1, W[MOODS[i - 1]]]);
  if (i < MOODS.length - 1) cand.push([i + 1, W[MOODS[i + 1]]]);
  if (c.rainChance > 0.4 && hour > 12 && hour < 19 && i >= 2 && i < 4) cand.push([i + 2, W[MOODS[i + 2]] * 0.6]);   // a build-up can leap to rain
  let tot = 0; cand.forEach(x => { x[1] *= W[MOODS[x[0]]] + 0.05; tot += x[1]; });
  let t = r * tot; for (const [k, p] of cand) { t -= p; if (t <= 0) return MOODS[k]; }
  return mood;
}

export function createSkyWeather({ getClimate, getHour, onThunder = () => {}, onWindMood = () => {}, seed = 4242, startMood = 'fair' }) {
  const rng = mulberry32(seed), rr = (a, b) => a + (b - a) * rng();
  const w = { mood: startMood, timer: 60, manual: false, shared: false, cover: TARGET[startMood].cover, gloom: TARGET[startMood].gloom, rain: 0, wet: 0, flash: 0, strikeT: 8, strike: null, queue: [] };
  const out = { cover: w.cover, gloom: w.gloom, rain: 0, wet: 0, haze: 0, flash: 0, green: 0.15 };

  function pickNext() { return chooseNext(w.mood, getClimate(), getHour(), rng()); }
  function setMood(m) {
    const was = w.mood; w.mood = m; const d = DWELL[m]; w.timer = rr(d[0], d[1]);
    if (m === 'storm' || m === 'rain') onWindMood(m === 'storm' ? 'windy' : 'mild'); else if (was === 'storm' || was === 'rain') onWindMood('auto');
  }
  function scheduleStrike() { w.strikeT = rr(6, 22) / (0.6 + 0.6 * w.rain); }
  function strike() {
    const dist = Math.pow(rng(), 1.7) * 3800 + 250;                          // 250 m .. 4 km, mostly far
    w.strike = { age: 0, dist, brightness: clamp(1.15 - dist / 4200, 0.35, 1) };
    w.queue.push({ at: dist / 343, dist, power: clamp(1.25 - dist / 3600, 0.3, 1.3) });
  }

  function update(dt) {
    const c = getClimate(), T = TARGET[w.mood];
    if (!w.manual && !w.shared) { w.timer -= dt; if (w.timer <= 0) setMood(pickNext()); }
    const kc = 1 - Math.exp(-dt / (T.rain > w.rain ? 14 : 22));              // clouds take their time; rain starts in ~10 s and stops in ~15
    w.cover += (T.cover - w.cover) * kc; w.gloom += (T.gloom - w.gloom) * (1 - Math.exp(-dt / 16));
    w.rain += (T.rain - w.rain) * (1 - Math.exp(-dt / (T.rain > w.rain ? 9 : 14)));
    /* the ground soaks up rain in about 40 s of steady rain, and dries over a few minutes */
    w.wet = clamp(w.wet + (w.rain > 0.12 ? dt * w.rain / 40 : -dt / 200), 0, 1);

    /* lightning only while it is stormy */
    if (w.mood === 'storm' && w.rain > 0.5) { w.strikeT -= dt; if (w.strikeT <= 0) { strike(); scheduleStrike(); } }
    let flash = 0;
    if (w.strike) {                                                        // double flash: sharp, a dip, a second softer peak, then a fade
      const s = w.strike; s.age += dt; const a = s.age;
      flash = (a < 0.05 ? a / 0.05 : a < 0.10 ? 1 - 0.55 * (a - 0.05) / 0.05 : a < 0.16 ? 0.45 + 0.4 * (a - 0.10) / 0.06 : a < 0.55 ? 0.85 * Math.exp(-(a - 0.16) * 7) : 0) * s.brightness;
      if (a > 0.6) w.strike = null;
    }
    for (let i = w.queue.length - 1; i >= 0; i--) { const q = w.queue[i]; q.at -= dt; if (q.at <= 0) { onThunder(q.dist, q.power); w.queue.splice(i, 1); } }

    out.cover = w.cover; out.gloom = w.gloom; out.rain = w.rain; out.wet = w.wet; out.flash = flash; out.green = c.green;
    out.haze = c.haze * (1 - 0.8 * w.rain) * (1 - 0.6 * w.cover);
    return out;
  }
  const label = () => { const m = w.manual ? w.mood : w.mood, T = TARGET[m]; if (w.rain > 0.8) return 'Thunderstorm'; if (w.rain > 0.3) return 'Rain'; if (w.rain > 0.08) return 'Light rain'; if (w.cover > 0.82) return 'Overcast'; if (w.cover > 0.5) return 'Cloudy'; if (w.cover > 0.18) return 'Some cloud'; return 'Clear'; };
  return {
    update, label, out,
    get mood() { return w.manual ? 'manual:' + w.mood : w.mood; },
    /* multiplayer: while `on`, the mood comes from outside (sharedsky.js, computed from the shared clock) and the random walk is switched off */
    setShared(on) { w.shared = !!on; },
    follow(name) { if (!w.shared || !TARGET[name] || w.manual || name === w.mood) return; setMood(name); w.timer = 1e9; if (name === 'storm') w.strikeT = Math.min(w.strikeT, 6); },
    set(name, instant) { if (name === 'auto') { w.manual = false; return; } if (!TARGET[name]) return; w.manual = true; setMood(name); w.timer = 1e9; if (name === 'storm') w.strikeT = 2;
      if (instant) { const T = TARGET[name]; w.cover = T.cover; w.gloom = T.gloom; w.rain = T.rain; w.wet = T.rain > 0.1 ? 0.9 : 0; } },   // instant: skip the build-up (tests, screenshots)
    /* tests / console: fire a strike now */
    strikeNow(dist) { strike(); if (dist) { w.strike.dist = dist; w.queue[w.queue.length - 1].dist = dist; w.queue[w.queue.length - 1].at = dist / 343; } },
    state: w
  };
}
