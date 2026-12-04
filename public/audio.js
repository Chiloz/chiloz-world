/* ==========================================================================
   audio.js — the AudioManager: ONE AudioContext for the whole game.

     beds (looping ambience) ─┐
     emitters (PannerNode)  ──┼─► room low-pass ─► duck ─► bus: ambience ─┐
     indoor beds / emitters ──────────────────────► duck ─┘               │
     one-shots (steps, splashes) ───────────────────────► bus: sfx ───────┼─► master ─► limiter ─► speakers
     UI clicks ─────────────────────────────────────────► bus: ui ────────┤
     NPC blips / voice (Phase 5) ───────────────────────► bus: voice ─────┘   (voice ducks the ambience by a few dB)

   What this module guarantees
     - exactly one AudioContext, created on the first tap / click / key (browsers require a gesture), never on load
     - NO work on the main thread at that first tap: the context and ~10 nodes are created, everything else (all the noise
       and animal loops) is computed in a Web Worker (audiosynth.js) and beds fade in as their loops arrive
     - every parameter change is a smoothed setTargetAtTime (time constant >= 0.06 s) and is only sent when the target
       really changed: the game calls in at ~15 Hz, not per frame, so automation queues stay short (no zipper noise)
     - a fixed budget of live nodes (NODE_BUDGET): positional emitters are created only while audible and freed again;
       the nearest / loudest few win when there are more than the tier allows
     - positional sources use PannerNode (equal-power; HRTF on the High tier). Distance fall-off is computed here, per
       source, with a hard maximum distance (so a waterfall is not heard across the whole map)
     - a limiter on the master (not a "glue" compressor: it does nothing until peaks get within 2.5 dB of full scale)
     - the page going to the background fades out and suspends the context; coming back resumes and fades in
     - volumes (master + ambience / effects / voices) and mute are saved in localStorage

   Optional recordings: assets/audio/manifest.json may map a loop id to a sound file ({ "beds": { "birds": { "src": "birds.m4a",
   "gain": 0.8 } } }). A listed file replaces the synthesised loop of that id after it has decoded. See ASSETS.md.

   The world-specific part (which bed is how loud where, wind, water, footsteps) lives in ambience.js.
   For offline tests pass { context: OfflineAudioContext, sync: true } and drive time with setNow().
   ========================================================================== */
import { LOOPS, ORDER, generate } from './audiosynth.js';

const KEY = 'chilozworld.audio.v1';
export const NODE_BUDGET = 70;
const TRIM = { ambience: 1.6, sfx: 1, ui: 1, voice: 1 };   // bus make-up gain at slider = 100% (the beds are mixed low so they sum cleanly)
const FIXED_NODES = 9;                    // master, limiter, 4 buses, duck, room, (spare)
const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };

export function createAudio({ context = null, sync = false, manifest = 'assets/audio/manifest.json' } = {}) {
  let ctx = context, G = null, started = false, nowFixed = null, worker = null;
  let saved = {}; try { saved = JSON.parse(localStorage.getItem(KEY)) || {}; } catch (_) {}
  const vol = Object.assign({ master: 0.8, ambience: 1, sfx: 1, ui: 1, voice: 1, muted: false }, saved);
  const buffers = {}, bufGain = {}, pending = {}, beds = {}, emitters = {};
  const changeFns = [];
  let nodes = 0, maxEmitters = 8, hrtf = false, hiddenTimer = 0, muteTimer = 0;
  const L = { x: 0, y: 0, z: 0, fx: 0, fz: -1 };          // listener: position + facing on the ground plane

  const now = () => nowFixed !== null ? nowFixed : ctx.currentTime;
  const save = () => { try { localStorage.setItem(KEY, JSON.stringify(vol)); } catch (_) {} };
  const curve = v => v * v;                                   // slider position -> gain (closer to how loudness is heard)
  /* send a parameter toward a value; skipped when the target has not really changed */
  function aim(param, v, tau = 0.12) {
    if (param._aim !== undefined && Math.abs(param._aim - v) <= 1e-4 + Math.abs(v) * 2e-3) return;
    param._aim = v; param.setTargetAtTime(v, now(), Math.max(0.01, tau));
  }
  const mkGain = v => { nodes++; const g = ctx.createGain(); g.gain.value = v; return g; };
  const mkFilter = (type, f, q) => { nodes++; const b = ctx.createBiquadFilter(); b.type = type; b.frequency.value = f; b.Q.value = q; return b; };
  function mkSource(id, rate = 1) {
    nodes++; const s = ctx.createBufferSource(); s.buffer = buffers[id]; s.loop = true; s.playbackRate.value = rate;
    s.start(now(), sync ? 0 : Math.random() * s.buffer.duration); return s;
  }
  function kill(node, after = 0) { try { node.stop(now() + after); } catch (_) {} if (sync) return; setTimeout(() => { try { node.disconnect(); } catch (_) {} }, after * 1000 + 60); }

  /* ---------------- graph ---------------- */
  function build() {
    if (G) return true;
    if (!ctx) { const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return false; try { ctx = new AC({ latencyHint: 'interactive' }); } catch (_) { ctx = new AC(); } }
    const limiter = ctx.createDynamicsCompressor(); nodes++;
    limiter.threshold.value = -2.5; limiter.knee.value = 0; limiter.ratio.value = 20; limiter.attack.value = 0.002; limiter.release.value = 0.18;
    const master = mkGain(0); master.connect(limiter); limiter.connect(ctx.destination);
    const bus = {}; ['ambience', 'sfx', 'ui', 'voice'].forEach(k => { bus[k] = mkGain(curve(vol[k]) * TRIM[k]); bus[k].connect(master); });
    const duck = mkGain(1); duck.connect(bus.ambience);
    const room = mkFilter('lowpass', 20000, 0.5); room.connect(duck);
    G = { limiter, master, bus, duck, room };
    Object.keys(beds).forEach(startBed);
    if (ctx.addEventListener) ctx.addEventListener('statechange', () => { emit(); });
    return true;
  }

  /* ---------------- loops: worker first, sliced main-thread fallback, optional files ---------------- */
  function accept(id, rate, data) {
    if (!ctx || buffers[id] && buffers[id].__file) return;
    const b = ctx.createBuffer(1, data.length, rate);
    if (b.copyToChannel) b.copyToChannel(data, 0); else b.getChannelData(0).set(data);
    setBuffer(id, b);
  }
  function setBuffer(id, b) {
    const had = !!buffers[id]; buffers[id] = b;
    Object.keys(beds).forEach(k => { if (beds[k].def.buf === id) had ? restartBed(k) : startBed(k); });
    Object.values(emitters).forEach(e => { if (e.def.buf === id && e.live) dropEmitter(e); });
    (pending[id] || []).forEach(f => f(b)); delete pending[id];
  }
  function fallbackLoops() {
    const todo = ORDER.filter(id => !buffers[id]); let i = 0;
    const step = () => { if (i >= todo.length) return; const id = todo[i++], Lp = LOOPS[id]; if (!buffers[id]) accept(id, Lp.rate, generate(Lp.kind, Lp.rate, Lp.seconds, Lp.seed)); setTimeout(step, 30); };   // one loop per task, so no single long block
    setTimeout(step, 0);
  }
  function startLoops() {
    if (started) return; started = true;
    if (sync) { ORDER.forEach(id => { const Lp = LOOPS[id]; accept(id, Lp.rate, generate(Lp.kind, Lp.rate, Lp.seconds, Lp.seed)); }); return; }
    try {
      worker = new Worker(new URL('./audiosynth.js', import.meta.url), { type: 'module' });
      worker.onmessage = e => { if (e.data.done) { worker.terminate(); worker = null; return; } accept(e.data.id, e.data.rate, e.data.data); };
      worker.onerror = e => { if (e && e.preventDefault) e.preventDefault(); try { worker.terminate(); } catch (_) {} worker = null; fallbackLoops(); };
      worker.postMessage({ ids: ORDER });
    } catch (_) { fallbackLoops(); }
    loadFiles();
  }
  /* drop-in recordings: listed files replace the synthesised loop with the same id */
  function loadFiles() {
    if (!manifest || typeof fetch !== 'function') return;
    fetch(manifest).then(r => r.ok ? r.json() : null).then(m => {
      if (!m || !m.beds) return;
      const base = manifest.replace(/[^/]*$/, '');
      Object.keys(m.beds).forEach(id => {
        const e = m.beds[id]; if (!e || !e.src) return;
        fetch(base + e.src).then(r => r.ok ? r.arrayBuffer() : Promise.reject(new Error('missing ' + e.src)))
          .then(ab => new Promise((res, rej) => { const p = ctx.decodeAudioData(ab, res, rej); if (p && p.then) p.then(res, rej); }))
          .then(b => { b.__file = true; bufGain[id] = e.gain === undefined ? 1 : e.gain; setBuffer(id, b); })
          .catch(err => console.warn('[audio] could not use ' + e.src + ' for "' + id + '": ' + (err && err.message || err)));
      });
    }).catch(() => {});
  }

  /* ---------------- beds ---------------- */
  /* def: { buf, filter: [type, hz, q]?, pan: bool?, indoor: bool?, rate? }  ->  src -> [filter] -> gain -> [stereo pan] -> room | duck */
  function bed(id, def) { beds[id] = { def, live: null, gain: 0, freq: def.filter ? def.filter[1] : 0, pan: 0 }; if (G) startBed(id); }
  function startBed(id) {
    const B = beds[id]; if (!B || B.live || !G || !buffers[B.def.buf]) return;
    const src = mkSource(B.def.buf, B.def.rate || 1), g = mkGain(0); let prev = src, filter = null, pan = null;
    if (B.def.filter) { filter = mkFilter(B.def.filter[0], B.freq, B.def.filter[2]); prev.connect(filter); prev = filter; }
    prev.connect(g); prev = g;
    if (B.def.pan && ctx.createStereoPanner) { pan = ctx.createStereoPanner(); nodes++; prev.connect(pan); prev = pan; }
    prev.connect(B.def.indoor ? G.duck : G.room);
    B.live = { src, g, filter, pan, count: 2 + (filter ? 1 : 0) + (pan ? 1 : 0) };
    aim(g.gain, B.gain * (bufGain[B.def.buf] || 1), 0.9);                          // fade in as it arrives
  }
  function restartBed(id) {
    const B = beds[id]; if (!B || !B.live) return startBed(id);
    const old = B.live; old.g.gain.setTargetAtTime(0, now(), 0.15); kill(old.src, 0.8); nodes -= old.count; B.live = null; startBed(id);
  }
  function bedGain(id, v, tau = 0.15) { const B = beds[id]; if (!B) return; B.gain = v; if (B.live) aim(B.live.g.gain, v * (bufGain[B.def.buf] || 1), tau); }
  function bedFreq(id, f, tau = 0.2) { const B = beds[id]; if (!B) return; B.freq = f; if (B.live && B.live.filter) aim(B.live.filter.frequency, f, tau); }
  function bedPan(id, p, tau = 0.4) { const B = beds[id]; if (!B) return; B.pan = p; if (B.live && B.live.pan) aim(B.live.pan.pan, p, tau); }

  /* ---------------- positional emitters ---------------- */
  /* def: { buf, gain, ref (m, full level inside), max (m, silent beyond), size (m, how wide it sounds up close), indoor?, rate? } */
  function emitter(id, def, x = 0, y = 0, z = 0) { emitters[id] = { id, def, x, y, z, level: 1, live: null, aud: 0, off: 0 }; return emitters[id]; }
  function place(id, x, y, z) { const e = emitters[id]; if (e) { e.x = x; e.y = y; e.z = z; } }
  function setLevel(id, v) { const e = emitters[id]; if (e) e.level = v; }
  function dropEmitter(e) { if (!e.live) return; const l = e.live; l.g.gain.setTargetAtTime(0, now(), 0.05); kill(l.src, 0.3); if (!sync) setTimeout(() => { try { l.g.disconnect(); l.pan.disconnect(); } catch (_) {} }, 400); nodes -= 3; e.live = null; }
  function relative(e) {
    const dx = e.x - L.x, dy = e.y - L.y, dz = e.z - L.z, d = Math.hypot(dx, dy, dz);
    const lat = dx * -L.fz + dz * L.fx, fwd = dx * L.fx + dz * L.fz;                 // right-hand side, straight ahead
    const k = d / (d + (e.def.size || 2)), inv = d > 1e-3 ? k / d : 0;               // close up, a wide source spreads to both ears
    return { d, x: lat * inv, y: dy * inv, z: -fwd * inv - (1 - k) };
  }
  function updateEmitters(dt) {
    if (!G) return;
    const list = Object.values(emitters);
    for (const e of list) { const r = e.rel = relative(e), D = e.def; e.aud = e.level <= 0 || !buffers[D.buf] ? 0 : e.level * D.gain * (bufGain[D.buf] || 1) * Math.pow(1 - smooth(D.ref, D.max, r.d), 1.7); }
    const room = Math.max(0, Math.min(maxEmitters, Math.floor((NODE_BUDGET - FIXED_NODES - bedNodes()) / 3)));
    const win = list.filter(e => e.aud > 0.0015).sort((a, b) => b.aud - a.aud).slice(0, room);
    for (const e of list) {
      const on = win.indexOf(e) >= 0;
      if (on && !e.live) {
        const src = mkSource(e.def.buf, e.def.rate || 1), g = mkGain(0), pan = ctx.createPanner(); nodes++;
        pan.panningModel = hrtf ? 'HRTF' : 'equalpower'; pan.distanceModel = 'linear'; pan.rolloffFactor = 0; pan.refDistance = 1; pan.maxDistance = 10000;
        if (pan.positionX) { pan.positionX.value = e.rel.x; pan.positionY.value = e.rel.y; pan.positionZ.value = e.rel.z; } else pan.setPosition(e.rel.x, e.rel.y, e.rel.z);
        src.connect(g); g.connect(pan); pan.connect(e.def.indoor ? G.duck : G.room);
        e.live = { src, g, pan }; e.off = 0;
      }
      if (!e.live) continue;
      if (on) {
        e.off = 0; aim(e.live.g.gain, e.aud, 0.18);
        const p = e.live.pan; if (p.positionX) { aim(p.positionX, e.rel.x, 0.07); aim(p.positionY, e.rel.y, 0.07); aim(p.positionZ, e.rel.z, 0.07); } else p.setPosition(e.rel.x, e.rel.y, e.rel.z);
      } else { aim(e.live.g.gain, 0, 0.12); e.off += dt; if (e.off > 0.9) dropEmitter(e); }
    }
  }
  const bedNodes = () => Object.values(beds).reduce((n, b) => n + (b.live ? b.live.count : 0), 0);

  /* ---------------- switches ---------------- */
  const audible = () => !vol.muted && !document.hidden;
  function applyMaster(tau = 0.4) { if (G) aim(G.master.gain, audible() ? curve(vol.master) : 0, tau); }
  function emit() { const s = state(); changeFns.forEach(f => f(s)); }
  function unlock() {
    if (!build()) return false;
    if (vol.muted) { if (ctx.state === 'running' && ctx.suspend) ctx.suspend(); }
    else if (ctx.state !== 'running' && ctx.resume) ctx.resume().then(emit, () => {});
    startLoops(); applyMaster(0.7); emit();
    return true;
  }
  function setMuted(m) {
    vol.muted = !!m; save(); clearTimeout(muteTimer);
    if (!vol.muted) { if (!G) unlock(); else if (ctx.resume) ctx.resume(); applyMaster(0.35); }
    else if (G) { applyMaster(0.06); muteTimer = setTimeout(() => { if (vol.muted && ctx.state === 'running' && ctx.suspend) ctx.suspend(); }, 500); }   // silent = no CPU either
    emit();
  }
  function setVolume(k, v) {
    v = Math.min(1, Math.max(0, +v || 0)); vol[k] = v; save();
    if (G) { if (k === 'master') applyMaster(0.08); else if (G.bus[k]) aim(G.bus[k].gain, curve(v) * TRIM[k], 0.08); }
    emit();
  }
  /* a voice is speaking: dip the ambience (dB, negative) for `hold` seconds, then let it back up */
  let duckTimer = 0;
  function duck(db = -4, hold = 1.5) { if (!G) return; aim(G.duck.gain, Math.pow(10, db / 20), 0.1); clearTimeout(duckTimer); duckTimer = setTimeout(() => aim(G.duck.gain, 1, 0.5), hold * 1000); }
  /* outdoor sound heard through walls: 0 = outside, 1 = fully indoors */
  function setIndoor(k) { if (G) aim(G.room.frequency, 20000 * Math.pow(520 / 20000, Math.min(1, Math.max(0, k))), 0.25); }

  if (typeof document !== 'undefined' && !context) {
    /* browsers need a gesture: the first click / tap / key starts the sound (unless the player muted it last time) */
    const first = () => { if (unlock()) { ['pointerdown', 'keydown', 'touchend'].forEach(ev => window.removeEventListener(ev, first)); } };
    ['pointerdown', 'keydown', 'touchend'].forEach(ev => window.addEventListener(ev, first, { passive: true }));
    /* an interrupted context (phone call, iOS tab switch) comes back on the next gesture */
    window.addEventListener('pointerdown', () => { if (G && audible() && ctx.state !== 'running' && ctx.resume) ctx.resume(); }, { passive: true });
    document.addEventListener('visibilitychange', () => syncAway());
  }
  /* away = the page is hidden OR the game asked for silence (the rotate screen on a phone held upright). Both ways use the same fade + suspend. */
  let extAway = false;
  const isAway = () => (typeof document !== 'undefined' && document.hidden) || extAway;
  function syncAway() {
    if (!G) return; clearTimeout(hiddenTimer);
    if (isAway()) { applyMaster(0.05); hiddenTimer = setTimeout(() => { if (isAway() && ctx.state === 'running' && ctx.suspend) ctx.suspend(); }, 300); }
    else if (!vol.muted) { if (ctx.resume) ctx.resume(); G.master.gain._aim = undefined; applyMaster(0.4); }
  }
  const state = () => ({ ready: !!G, running: !!G && ctx.state === 'running', muted: vol.muted, volumes: Object.assign({}, vol), nodes, budget: NODE_BUDGET, emitters: Object.values(emitters).filter(e => e.live).length, loops: Object.keys(buffers).length + '/' + ORDER.length });

  return {
    unlock, bed, bedGain, bedFreq, bedPan, emitter, place, setLevel, updateEmitters, setIndoor, duck,
    setMuted, toggleMute: () => setMuted(!vol.muted), setVolume,
    setPaused(on) { extAway = !!on; syncAway(); },                // main.js: silence while the game is paused for orientation / context loss
    listener(x, y, z, fx, fz) { const l = Math.hypot(fx, fz) || 1; L.x = x; L.y = y; L.z = z; L.fx = fx / l; L.fz = fz / l; },
    setQuality(q) { maxEmitters = q.sources || 8; const h = q.tier >= 2; if (h !== hrtf) { hrtf = h; Object.values(emitters).forEach(e => { if (e.live) e.live.pan.panningModel = hrtf ? 'HRTF' : 'equalpower'; }); } },
    /* a one-shot: fn(ctx, destination, buffers, startTime) builds its own short-lived nodes */
    shot(fn, busName = 'sfx') { if (!G || (!sync && ctx.state !== 'running') || vol.muted) return false; fn(ctx, G.bus[busName], buffers, now() + 0.006); return true; },
    whenBuffer(id, fn) { if (buffers[id]) fn(buffers[id]); else (pending[id] = pending[id] || []).push(fn); },
    onChange(fn) { changeFns.push(fn); fn(state()); },
    state, stats: state,
    get context() { return ctx; }, get muted() { return vol.muted; }, get enabled() { return !!G && !vol.muted; }, get buffers() { return buffers; },
    setNow(t) { nowFixed = t; }                                  // offline rendering only
  };
}
