/* ==========================================================================
   quality.js — the three quality tiers as ONE table, plus the adaptive governor.

   Every system that costs frame time reads its numbers from here (main.js hands them out in applyQuality):
     dpr         cap on the device pixel ratio (touch devices are hard-capped at 1.5 whatever the tier says)
     shadow      sun shadow-map size in pixels (0 = no shadow pass at all); shadowBox = half-width of the lit box (m)
     grass       tufts per grass type, the tile period (m) they wrap in, and quads per tuft (2 or 3)
     treeFull    full-detail trees inside this distance (m); treeMid = simplified trees out to here, flat impostors beyond
     terrain     distance (m) inside which the ground uses its finest 1 m grid
     npc         resident bodies drawn at once; npcDist = how far away a resident still gets a body (m)
     lights      real point lights in the pool (everything else is glow sprites + emissive)
     detail      multiplier on the distance at which small props / signs / shop fit-outs are hidden
     remotes     how many other online players get a 3D body at once (the rest are minimap dots)
     chars       character build: 0 = plain bodies, 1 = one fur shell, 2 = full fur shells
     sources     positional audio emitters kept alive at once
     starMag     faintest star drawn (5.0 ~ 1,600 stars, 5.7 ~ 3,900, 6.1 = all 5,044); rain = rain streaks drawn (Phase 3)

   The governor
     - starts from the device class (touch, memory, cores, GPU name),
     - watches a rolling frame time,
     - walks a LADDER of 9 levels (3 tiers x 3 sub-steps). Sub-steps inside a tier trade, in this order:
       pixel ratio + shadow size first, then grass density + draw distances + resident count,
     - steps DOWN quickly (2 s under target), UP slowly (20 s comfortably over), and remembers a level that failed
       (back-off doubles each time, up to 10 minutes) so it never flickers between two levels,
     - never goes above the ceiling: the lower of the device ceiling and what the player picked in Settings.
   Budgets per tier (draw calls / triangles) live in PLAN.md and are checked by tools/harness.mjs.
   ========================================================================== */

export const TIERS = [
  { name: 'Low',    dpr: 1.0, shadow: 1024, shadowBox: 24, grass: 7000,  grassPeriod: 64,  grassQuads: 2, treeFull: 24, treeMid: 75, coverDist: 22, coverPerCell: 2,  terrain: 45, npc: 5, animals: 5, animalDist: 50,  remotes: 4,  npcDist: 55,  lights: 2, detail: 0.6, chars: 0, sources: 8,  starMag: 5.0, rain: 700 },
  { name: 'Medium', dpr: 1.5, shadow: 2048, shadowBox: 30, grass: 16000, grassPeriod: 88,  grassQuads: 3, treeFull: 44, treeMid: 150, coverDist: 34, coverPerCell: 3, terrain: 70, npc: 10, animals: 10, animalDist: 80, remotes: 8,  npcDist: 80,  lights: 4, detail: 1.0, chars: 1, sources: 11, starMag: 5.7, rain: 1600 },
  { name: 'High',   dpr: 2.0, shadow: 2048, shadowBox: 34, grass: 30000, grassPeriod: 116, grassQuads: 3, treeFull: 70, treeMid: 220, coverDist: 48, coverPerCell: 5, terrain: 95, npc: 18, animals: 16, animalDist: 110, remotes: 14, npcDist: 105, lights: 6, detail: 1.5, chars: 2, sources: 12, starMag: 6.1, rain: 3200 }
];
export const TIER_NAMES = TIERS.map(t => t.name);
const STEPS = 3, TOP = TIERS.length * STEPS - 1;              // levels 0 .. 8;  level = tier * 3 + (2 - substep)
export const POTATO = -1;                                     // one more rung under Low, for small / old phones that still can't cope
const POTATO_SET = { dpr: 0.55, shadow: 0, grass: 2000, grassPeriod: 40, grassQuads: 2, treeFull: 12, treeMid: 45, coverDist: 16, coverPerCell: 1,
  terrain: 30, npc: 3, animals: 3, animalDist: 35, npcDist: 35, remotes: 3, detail: 0.4, sources: 6, rain: 250 };

/* the settings for one ladder level (a fresh object each call) */
export function levelSettings(level, touch) {
  level = Math.max(POTATO, Math.min(TOP, level | 0));
  if (level === POTATO) return Object.assign(levelSettings(0, touch), POTATO_SET, { level: POTATO, sub: 3, name: 'Potato' });
  const ti = Math.floor(level / STEPS), sub = STEPS - 1 - (level % STEPS), T = TIERS[ti], s = Object.assign({}, T);
  s.tier = ti; s.level = level; s.sub = sub;
  if (sub >= 1) { s.dpr = T.dpr * (ti === 0 ? 0.85 : 0.8); s.shadow = T.shadow / 2; }
  if (sub >= 2) {
    s.dpr = T.dpr * (ti === 0 ? 0.7 : 0.66); s.grass = Math.round(T.grass * 0.65); s.grassPeriod = Math.round(T.grassPeriod * 0.85);
    s.treeFull = Math.round(T.treeFull * 0.8); s.treeMid = Math.round(T.treeMid * 0.8); s.npc = Math.max(3, Math.round(T.npc * 0.7)); s.detail = T.detail * 0.8;
    s.rain = Math.round(T.rain * 0.6); s.starMag = T.starMag - 0.3;
    if (ti === 0) s.shadow = 0;                                // the very last resort: no shadow pass
  }
  if (touch) s.dpr = Math.min(s.dpr, 1.5);                      // never render 3x native on a phone
  return s;
}

/* ---------- device class ---------- */
export function detectDevice(renderer) {
  const nav = navigator, touch = (window.matchMedia && window.matchMedia('(pointer: coarse)').matches) || (nav.maxTouchPoints || 0) > 1 && /Android|iPhone|iPad|Mobile/i.test(nav.userAgent || '');
  const mem = nav.deviceMemory || 0, cores = nav.hardwareConcurrency || 0;
  let gpu = '';
  try { const gl = renderer.getContext(), ext = gl.getExtension('WEBGL_debug_renderer_info'); gpu = String(ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER) || ''); } catch (_) {}
  const software = /swiftshader|llvmpipe|software|basic render/i.test(gpu);
  const weakGpu = /Mali-(4|T|G3|G5[0-2]|G31)|Adreno \(TM\) [3-5]\d\d|PowerVR|Intel.*(HD Graphics [2-5]\d{3}|GMA|UHD Graphics 6[0-1]\d)/i.test(gpu);
  const strongGpu = /RTX|GTX|Radeon RX|Apple M\d|Apple GPU|Arc\b/i.test(gpu);
  const ua = nav.userAgent || '', ios = /iPhone|iPad|iPod/i.test(ua) || (nav.platform === 'MacIntel' && (nav.maxTouchPoints || 0) > 1);
  /* Safari reports 2 cores for the A9 / A10 phones (6s, SE, 7, 7 Plus) and 6 from the A11 (8, X) on: that is the cleanest way to spot the old ones.
     They have 2 GB (3 GB on the Plus) shared between the page, Safari and the system, and WebKit ends pages that grow past about half of it. */
  const legacyIOS = ios && touch && cores > 0 && cores <= 2;
  let start, ceiling, why;
  if (software) { start = 0; ceiling = 2; why = 'software renderer'; }
  else if (legacyIOS) { start = 0; ceiling = 2; why = 'older iPhone (memory-safe)'; }                   // no shadow pass, 0.7x resolution, thinner grass: the governor may climb to Low
  else if (touch) {
    const weak = weakGpu || (mem && mem <= 3) || (cores && cores <= 4);
    start = weak ? 1 : 2; ceiling = weak ? 2 : 5; why = weak ? 'phone (modest)' : 'phone';           // phones start on Low; good ones may climb to Medium
  } else {
    const weak = weakGpu || (mem && mem <= 4) || (cores && cores <= 2);
    start = weak ? 2 : strongGpu ? 6 : 5; ceiling = weak ? 5 : TOP; why = weak ? 'modest laptop' : strongGpu ? 'strong GPU' : 'laptop';
  }
  return { touch, mem, cores, gpu, software, ios, legacyIOS, start, ceiling, why };
}

/* Multisampling (antialias) allocates 4x colour + depth buffers for the whole canvas. Cheap on a desktop GPU, the single biggest allocation on a small phone.
   Decided before the renderer exists: phones with few cores, any phone whose last visit was killed, and software renderers go without. */
export function wantAntialias({ lowMemory = false } = {}) {
  const nav = navigator, touch = (window.matchMedia && window.matchMedia('(pointer: coarse)').matches) || (nav.maxTouchPoints || 0) > 1 && /Android|iPhone|iPad|Mobile/i.test(nav.userAgent || '');
  const cores = nav.hardwareConcurrency || 0, mem = nav.deviceMemory || 0;
  if (lowMemory) return false;
  if (touch && ((cores && cores <= 4) || (mem && mem <= 3))) return false;
  return true;
}

/* ---------- the governor ---------- */
const KEY = 'chilozworld.quality.v1';
export function createQuality({ renderer, apply, onChange = () => {}, cap = () => null }) {
  const dev = detectDevice(renderer);
  let saved = {}; try { saved = JSON.parse(localStorage.getItem(KEY)) || {}; } catch (_) {}
  const url = new URLSearchParams(location.search);
  let pick = saved.pick === 0 || saved.pick === 1 || saved.pick === 2 ? saved.pick : -1;      // -1 = Auto, else the tier the player chose
  if (url.has('q')) pick = Math.max(-1, Math.min(2, parseInt(url.get('q'), 10)));
  let adaptive = saved.adaptive !== false && url.get('gov') !== '0';
  const SCALES = { lighter: 0.75, auto: 1, sharper: 1.25 };
  let scale = SCALES[saved.scale] ? saved.scale : 'auto', shadows = saved.shadows === 'off' ? 'off' : 'auto';       // player options (Settings > Display)
  const userCeiling = () => pick < 0 ? dev.ceiling : pick * STEPS + STEPS - 1;
  const ceilingOf = () => { const c = cap(); return c === null || c === undefined ? userCeiling() : Math.max(POTATO, Math.min(userCeiling(), c)); };   // stability.js: a phone that keeps getting killed stays under its cap
  let level = pick < 0 ? Math.min(dev.start, ceilingOf()) : Math.min(ceilingOf(), TOP);
  let cur = null;
  const fails = {};                                             // level -> { until (s), wait (s) }
  let clock = 0, hold = 3, stuck = 0, winT = 0, winN = 0, worst = 0, slow = 0, mid = 0, good = 0, lastFps = 0;
  const save = () => { try { localStorage.setItem(KEY, JSON.stringify({ pick, adaptive, scale, shadows })); } catch (_) {} };

  function set(l, why) {
    l = Math.max(POTATO, Math.min(TOP, l)); const prev = cur;
    level = l; cur = levelSettings(l, dev.touch);
    if (scale !== 'auto') { cur.dpr = cur.dpr * SCALES[scale]; if (dev.touch) cur.dpr = Math.min(cur.dpr, 1.5); cur.dpr = Math.max(0.5, Math.min(2.5, cur.dpr)); }
    if (shadows === 'off') cur.shadow = 0;
    apply(cur, prev); hold = 1.5; winT = winN = worst = 0; slow = mid = good = 0;
    onChange(cur, why || '');
  }

  /* call once per frame with the real (unclamped) frame time in seconds */
  function frame(dt) {
    clock += dt;
    if (!adaptive || document.hidden) return;
    /* one or two very long frames are a pause / tab switch / loading hitch; many in a row are a phone that really is that slow */
    if (dt > 1.5) { hold = Math.max(hold, 1); stuck = 0; return; }
    if (dt > 0.25) { if (++stuck < 4) return; } else stuck = 0;
    if (hold > 0) { hold -= dt; return; }
    winT += dt; winN++; if (dt > worst) worst = dt;
    if (winT < 2) return;
    const fps = winN / winT, w = worst; winT = winN = worst = 0; lastFps = fps;
    const inLow = level < STEPS;
    slow = fps < 27 ? slow + 1 : 0;                              // can't even hold 30: always step down
    mid = (!inLow && fps < 50) ? mid + 1 : 0;                    // Medium / High are only kept if they run near 60
    good = (fps >= 56 && w < 0.034) ? good + 1 : 0;
    if ((slow >= 1 || mid >= 2) && level > POTATO) {
      const f = fails[level] || { wait: 30 }; f.wait = Math.min(600, f.wait * 2); f.until = clock + f.wait; fails[level] = f;
      set(level - 1, 'slow');
    } else if (good >= 10 && level < ceilingOf()) {              // 20 s of comfortable headroom
      const f = fails[level + 1];
      if (!f || clock > f.until) set(level + 1, 'headroom'); else good = 5;
    }
  }

  return {
    device: dev, TIERS,
    start() { set(level, 'start'); },
    frame,
    get settings() { return cur; }, get level() { return level; }, get tier() { return cur ? cur.tier : 0; },
    get pick() { return pick; }, get adaptive() { return adaptive; }, get fps() { return lastFps; },
    /* the player's choice: -1 = Auto, 0..2 = that tier is the ceiling (and where we start) */
    choose(p, { remember = true } = {}) {
      pick = Math.max(-1, Math.min(2, p | 0)); Object.keys(fails).forEach(k => delete fails[k]);
      set(pick < 0 ? Math.min(dev.start, dev.ceiling) : ceilingOf(), 'picked'); if (remember) save();
    },
    setAdaptive(on, { remember = true } = {}) { adaptive = on !== false; if (remember) save(); },
    get scale() { return scale; }, get shadows() { return shadows; },
    setScale(k, { remember = true } = {}) { if (!SCALES[k] || k === scale) return; scale = k; if (remember) save(); if (cur) set(level, 'scale'); },
    setShadows(k, { remember = true } = {}) { k = k === 'off' ? 'off' : 'auto'; if (k === shadows) return; shadows = k; if (remember) save(); if (cur) set(level, 'shadows'); },
    /* stability.js lowered the cap while the game is running (never happens today, but the governor must obey it if it does) */
    enforceCap() { if (cur && level > ceilingOf()) set(ceilingOf(), 'cap'); },
    setLevel(l) { set(l, 'manual'); },                            // console / harness
    describe() { return { level, tier: cur && cur.name, sub: cur && cur.sub, dpr: cur && +cur.dpr.toFixed(2), pick, adaptive, scale, shadows, ceiling: ceilingOf(), cap: cap(), fps: +lastFps.toFixed(1), device: dev }; }
  };
}
