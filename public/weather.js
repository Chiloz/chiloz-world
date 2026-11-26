/* ==========================================================================
   weather.js — a small wind/weather director.

   It wanders between three moods and drives the one shared `wind` object (direction + strength)
   that grass, trees, falling leaves, the house canopy and the wind sound all read:

        calm        barely a breath, leaves just let go and float straight down
        mild        a steady breeze, trees sway, leaves drift
        windy       strong, gusty: big sway, leaves stream along and skitter on the ground

   Changes ease in over several seconds; on top of the mood there is slow wobble in strength and
   direction, plus occasional gust pulses (more of them, and stronger, the windier it is).
   Console:  meadow.weather('calm' | 'mild' | 'windy' | 'auto')   meadow.wind(deg, strength)
   ========================================================================== */
import { clamp, mulberry32 } from './config.js';

const MOODS = {
  calm:  { base: 0.13, vary: 0.07, dwell: [28, 55], label: 'Calm' },
  mild:  { base: 0.85, vary: 0.22, dwell: [30, 65], label: 'Mild breeze' },
  windy: { base: 1.70, vary: 0.35, dwell: [24, 50], label: 'Windy' }
};
const NEXT = {
  calm:  [['calm', 0.15], ['mild', 0.70], ['windy', 0.15]],
  mild:  [['calm', 0.35], ['mild', 0.20], ['windy', 0.45]],
  windy: [['mild', 0.70], ['calm', 0.10], ['windy', 0.20]]
};
const POINTS = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

const hash = n => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const noise1 = x => { const i = Math.floor(x), f = x - i, u = f * f * (3 - 2 * f); return hash(i) * (1 - u) + hash(i + 1) * u; };

export function createWeather({ wind, startMood = 'mild', startDeg = 0 }) {
  const rng = mulberry32(8675309);
  const w = {
    mood: startMood, level: MOODS[startMood].base, deg: startDeg, targetDeg: startDeg,
    timer: 25, manual: false, gusts: [], gustT: 6, strength: MOODS[startMood].base, labelT: 0
  };
  const rr = (a, b) => a + (b - a) * rng();

  function pickNext() {
    let r = rng(); for (const [m, p] of NEXT[w.mood]) { r -= p; if (r <= 0) return m; }
    return 'mild';
  }
  function setMood(m) {
    w.mood = m; const d = MOODS[m].dwell; w.timer = rr(d[0], d[1]);
    if (m !== 'calm') w.targetDeg += rr(-65, 65);               // the wind veers when it picks up
    else w.targetDeg += rr(-20, 20);
  }

  function compass() {                                           // where the wind blows FROM, as a compass point
    const a = w.deg * Math.PI / 180, toBearing = Math.atan2(Math.cos(a), -Math.sin(a)) * 180 / Math.PI, from = (toBearing + 180 + 360) % 360;
    return POINTS[Math.round(from / 45) % 8];
  }
  /* a plain-language label for what is happening right now (follows the smoothed level, not the target) */
  function label() { const s = w.strength; return s < 0.4 ? 'Calm' : s < 1.2 ? 'Mild breeze' : s < 2.0 ? 'Windy' : 'Gale'; }

  /* tiny HUD readout, appended to the clock card */
  let el = null;
  function mountHud() {
    const meta = document.querySelector('.clock .meta'); if (!meta) return;
    el = document.createElement('span'); el.id = 'windInfo'; meta.appendChild(el);
  }

  function update(dt, t) {
    if (!w.manual) {
      w.timer -= dt; if (w.timer <= 0) setMood(pickNext());
      const m = MOODS[w.mood];
      w.level += (m.base - w.level) * (1 - Math.exp(-dt / 5));              // ease between moods over ~15 s
      w.deg += (w.targetDeg - w.deg) * (1 - Math.exp(-dt / 9));
      /* gust pulses */
      w.gustT -= dt;
      if (w.gustT <= 0) { w.gusts.push({ age: 0, dur: rr(2.5, 5), amp: rr(0.25, 0.7) * (0.3 + w.level * 0.7) }); w.gustT = rr(4, 12) / (0.35 + w.level); }
      let bump = 0;
      for (let i = w.gusts.length - 1; i >= 0; i--) {
        const g = w.gusts[i]; g.age += dt;
        if (g.age >= g.dur) { w.gusts.splice(i, 1); continue; }
        const x = Math.sin(Math.PI * g.age / g.dur); bump += g.amp * x * x;
      }
      const wobble = (noise1(t * 0.11) * 0.6 + noise1(t * 0.37 + 40) * 0.4 - 0.5) * 2;
      w.strength = Math.max(0.02, w.level + m.vary * wobble + bump);
      const dirWobble = (noise1(t * 0.07 + 90) - 0.5) * 24;
      wind.set(w.deg + dirWobble, w.strength);
    } else {
      w.strength = wind.strength;
    }
    w.labelT -= dt;
    if (el && w.labelT <= 0) {
      w.labelT = 0.5;
      el.textContent = 'Wind ' + compass() + ' · ' + label() + ' · ' + Math.round(w.strength * 11) + ' km/h';
    }
  }

  return {
    update, mountHud, label,
    get mood() { return w.manual ? 'manual' : w.mood; },
    /* meadow.weather('calm'|'mild'|'windy') forces a mood now; 'auto' resumes the random walk */
    set(name) {
      if (name === 'auto') { w.manual = false; return; }
      if (!MOODS[name]) return;
      w.manual = false; w.level = MOODS[name].base * 0.6 + w.level * 0.4; setMood(name); w.timer = 1e9;
    },
    /* meadow.wind(deg, strength): pin the wind by hand (weather pauses) */
    manual(deg, strength) { w.manual = true; wind.set(deg, strength); w.deg = w.targetDeg = deg; w.level = strength; }
  };
}
