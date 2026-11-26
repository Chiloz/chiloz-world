/* ==========================================================================
   debug.js — performance probe + on-screen overlay.

   The probe always runs (it is a handful of additions per frame) so the test harness and the
   console can ask for numbers at any time:   meadow.perf()   ->  { fps, ms, calls, tris, ... }
   The OVERLAY is only shown with ?debug=1 in the address bar (or meadow.debugOverlay(true)).

   What it reports
     fps / ms        rolling over the last second; `worst` = slowest frame in that second
     long            frames slower than 50 ms since the last reset (these are the "hitches" you feel)
     calls / tris    renderer.info for the last rendered frame (draw calls, triangles)
     geo / tex / prg geometries, textures and shader programs alive on the GPU
     heap            JS heap in MB (Chromium only; other browsers show "n/a")
     audio           AudioContexts created + audio nodes alive (created minus finished one-shots)
     tier            current quality tier name + device pixel ratio in use
   Budgets: pass `budgets` ({ calls, tris } per tier name) and the overlay turns a number red when it is over.

   The audio counter works by wrapping the AudioContext factory methods ONCE, at import time, so it must be
   imported before any audio module creates a context (main.js imports it first).
   ========================================================================== */

/* ---------- audio-node accounting (installed at import time) ---------- */
const audio = { contexts: 0, created: 0, ended: 0 };
(function hookAudio() {
  const Base = window.BaseAudioContext || window.AudioContext || window.webkitAudioContext;
  if (!Base || Base.prototype.__chilozHooked) return;
  Base.prototype.__chilozHooked = true;
  const factories = ['createGain', 'createBiquadFilter', 'createBufferSource', 'createOscillator', 'createStereoPanner', 'createPanner',
    'createDynamicsCompressor', 'createConvolver', 'createDelay', 'createWaveShaper', 'createAnalyser', 'createConstantSource',
    'createChannelMerger', 'createChannelSplitter', 'createMediaElementSource'];
  factories.forEach(name => {
    const orig = Base.prototype[name]; if (typeof orig !== 'function') return;
    Base.prototype[name] = function () {
      const node = orig.apply(this, arguments);
      if (!this.__offline) {
        audio.created++;
        /* one-shot sources (buffer sources, oscillators) free themselves when they stop */
        if (node && typeof node.addEventListener === 'function' && (name === 'createBufferSource' || name === 'createOscillator' || name === 'createConstantSource'))
          node.addEventListener('ended', () => { audio.ended++; }, { once: true });
      }
      return node;
    };
  });
  ['AudioContext', 'webkitAudioContext'].forEach(k => {
    const Orig = window[k]; if (!Orig || Orig.__chilozWrapped) return;
    const Wrapped = function (opts) { audio.contexts++; return opts === undefined ? new Orig() : new Orig(opts); };
    Wrapped.prototype = Orig.prototype; Wrapped.__chilozWrapped = true;
    try { window[k] = Wrapped; } catch (_) { /* read-only in some browsers: the count just stays 0 */ }
  });
  if (window.OfflineAudioContext) {
    const O = window.OfflineAudioContext, W = function (a, b, c) { const x = arguments.length === 1 ? new O(a) : new O(a, b, c); x.__offline = true; return x; };
    W.prototype = O.prototype; try { window.OfflineAudioContext = W; } catch (_) {}
  }
})();
export const audioStats = () => ({ contexts: audio.contexts, live: audio.created - audio.ended, created: audio.created });

/* ---------- the probe + overlay ---------- */
export function createDebug({ renderer, getTier = () => '?', getAudio = null, budgets = null, show = /[?&]debug=1\b/.test(location.search) }) {
  const info = renderer.info;
  const s = { fps: 0, ms: 0, worst: 0, long: 0, calls: 0, tris: 0, geo: 0, tex: 0, prg: 0, heap: null, frames: 0, maxCalls: 0, maxTris: 0, maxMs: 0 };
  let accT = 0, accN = 0, worst = 0, el = null, paintT = 0;

  function mount() {
    if (el) return;
    el = document.createElement('pre'); el.id = 'debugOverlay';
    el.style.cssText = 'position:fixed;left:calc(8px + env(safe-area-inset-left));bottom:calc(8px + env(safe-area-inset-bottom));z-index:9999;margin:0;padding:8px 10px;' +
      'font:11px/1.45 "DM Mono",ui-monospace,Menlo,monospace;color:#d8ffe0;background:rgba(6,14,10,.78);border:1px solid rgba(120,255,170,.25);border-radius:8px;' +
      'pointer-events:none;white-space:pre;letter-spacing:.02em;max-width:92vw';
    document.body.appendChild(el);
  }
  function unmount() { if (el) { el.remove(); el = null; } }
  if (show) mount();

  const k = n => n >= 1e6 ? (n / 1e6).toFixed(2) + 'M' : n >= 1e3 ? (n / 1e3).toFixed(1) + 'k' : String(n);
  const flag = (v, lim) => (lim && v > lim ? ' !OVER ' + k(lim) : '');

  function paint() {
    const t = getTier(), B = budgets && budgets[t.name], a = audioStats();
    el.textContent =
      `CHILOZ WORLD debug\n` +
      `fps   ${s.fps.toFixed(0).padStart(3)}   ${s.ms.toFixed(1)} ms  (worst ${s.worst.toFixed(0)} ms)\n` +
      `long  ${s.long} frames > 50 ms\n` +
      `calls ${k(s.calls)}${flag(s.calls, B && B.calls)}\n` +
      `tris  ${k(s.tris)}${flag(s.tris, B && B.tris)}\n` +
      `gpu   geo ${s.geo}  tex ${s.tex}  prg ${s.prg}\n` +
      `heap  ${s.heap === null ? 'n/a' : s.heap.toFixed(0) + ' MB'}\n` +
      `audio ${a.contexts} ctx  ${a.live} nodes` + (getAudio ? (m => `  (mgr ${m.nodes}/${m.budget}, ${m.emitters} pts, loops ${m.loops})`)(getAudio()) : '') + `\n` +
      `tier  ${t.name}  dpr ${t.dpr}` + (t.level !== undefined ? `  level ${t.level}/8${t.auto ? ' auto' : ' fixed'}` : '');
    el.style.borderColor = (B && (s.calls > B.calls || s.tris > B.tris)) ? 'rgba(255,120,120,.7)' : 'rgba(120,255,170,.25)';
  }

  /* call once per frame, right AFTER renderer.render (renderer.info then describes that frame) */
  let lastNow = 0;
  function frame() {
    /* own clock: main.js clamps its dt to 0.1 s, which would hide every hitch longer than 100 ms */
    const now = performance.now(), ms = lastNow ? now - lastNow : 16.7, dt = ms / 1000; lastNow = now;
    s.frames++; accT += dt; accN++; if (ms > worst) worst = ms; if (ms > 50) s.long++; if (ms > s.maxMs) s.maxMs = ms;
    s.calls = info.render.calls; s.tris = info.render.triangles;
    if (s.calls > s.maxCalls) s.maxCalls = s.calls; if (s.tris > s.maxTris) s.maxTris = s.tris;
    if (accT >= 1) {
      s.fps = accN / accT; s.ms = accT / accN * 1000; s.worst = worst; accT = 0; accN = 0; worst = 0;
      s.geo = info.memory.geometries; s.tex = info.memory.textures; s.prg = info.programs ? info.programs.length : 0;
      s.heap = performance.memory ? performance.memory.usedJSHeapSize / 1048576 : null;
    }
    if (el && (paintT += dt) >= 0.25) { paintT = 0; paint(); }
  }

  return {
    frame,
    /* a plain snapshot for the harness / console */
    snapshot() {
      const t = getTier(), a = audioStats();
      return { fps: +s.fps.toFixed(1), ms: +s.ms.toFixed(2), worst: +s.worst.toFixed(1), long: s.long, calls: s.calls, tris: s.tris, maxCalls: s.maxCalls, maxTris: s.maxTris, maxMs: +s.maxMs.toFixed(1),
        geo: info.memory.geometries, tex: info.memory.textures, prg: info.programs ? info.programs.length : 0,
        heapMB: performance.memory ? +(performance.memory.usedJSHeapSize / 1048576).toFixed(1) : null,
        audioCtx: a.contexts, audioNodes: a.live, tier: t.name, dpr: t.dpr, frames: s.frames };
    },
    reset() { s.long = 0; s.maxCalls = 0; s.maxTris = 0; s.maxMs = 0; s.frames = 0; },
    setOverlay(on) { on === false ? unmount() : mount(); },
    get shown() { return !!el; }
  };
}
