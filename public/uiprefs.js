/* ==========================================================================
   uiprefs.js — the interface / accessibility / performance preferences that the redesigned Settings menu adds (settings.js is the UI).
   One small store: validated on every read and write, saved to localStorage, applied to the page as classes + CSS variables on <html>,
   so HUD rules in styles.css can react without any JS in the hot path. The older settings (graphics tier, look mode, volumes ...) keep
   their own stores in quality.js / controls.js / audio.js; nothing here replaces them.

     const prefs = createUiPrefs();        prefs.get('map')   prefs.set('map', 'small')   prefs.on(fn)   prefs.reset()
     apply(prefs.all(), document.documentElement)        (createUiPrefs does it for you when `root` is passed)
   tools/hudtest.mjs checks the DOM side in the real page; tools/uiprefstest.mjs checks the logic in Node.
   ========================================================================== */
const KEY = 'cw.ui.v1';

/* key: [default, allowed values (strings) or a validator] */
export const SPEC = {
  map:      ['on',   ['on', 'small', 'off']],          // minimap
  hints:    [true,   'bool'],                          // the control-hint line at the bottom
  tags:     [true,   'bool'],                          // names floating above residents
  ui:       ['1',    ['1', '1.15', '1.3']],            // interface size (Accessibility)
  contrast: [false,  'bool'],                          // opaque HUD panels, brighter borders (Accessibility)
  motion:   ['auto', ['auto', 'reduce']],              // auto = follow the device setting
  stickSize:['m',    ['s', 'm', 'l']],                 // on-screen joystick size
  fps:      ['auto', ['auto', '30']],                  // frame-rate cap: auto = the screen's own rate
  resume:   [true,   'bool'],                          // start where you left off after a restart
  clockMore:[false,  'bool']                           // the clock card shows sun / date / weather / moon
};
export const DEFAULTS = Object.fromEntries(Object.entries(SPEC).map(([k, [d]]) => [k, d]));

/* the cleaned form of one value, or undefined when it is not allowed for that setting */
function norm(k, v) {
  const rule = SPEC[k] && SPEC[k][1];
  if (!rule || v === undefined || v === null) return undefined;
  if (rule === 'bool') return typeof v === 'boolean' ? v : v === 'true' ? true : v === 'false' ? false : undefined;
  return rule.includes(String(v)) ? String(v) : undefined;
}

export function clean(raw) {
  const out = Object.assign({}, DEFAULTS);
  if (!raw || typeof raw !== 'object') return out;
  for (const k of Object.keys(SPEC)) {
    if (!Object.prototype.hasOwnProperty.call(raw, k)) continue;          // never read inherited properties
    const v = norm(k, raw[k]); if (v !== undefined) out[k] = v;
  }
  return out;
}

/* what the page does with the numbers: a frame cap of 30 means "skip a render if the last one was less than ~31 ms ago" */
export const frameGapMs = fps => (fps === '30' ? 1000 / 30 - 2.5 : 0);

/* classes + variables on <html>; returns the list of classes that are set (handy for tests) */
export function apply(p, root) {
  const cls = [];
  if (p.map === 'off') cls.push('ui-map-off'); else if (p.map === 'small') cls.push('ui-map-small');
  if (!p.hints) cls.push('ui-hints-off');
  if (!p.tags) cls.push('ui-tags-off');
  if (p.contrast) cls.push('ui-contrast');
  if (p.motion === 'reduce') cls.push('reduce-motion');
  if (p.clockMore) cls.push('ui-clock-more');
  cls.push('ui-stick-' + p.stickSize);
  if (root && root.classList) {
    ['ui-map-off', 'ui-map-small', 'ui-hints-off', 'ui-tags-off', 'ui-contrast', 'reduce-motion', 'ui-clock-more', 'ui-stick-s', 'ui-stick-m', 'ui-stick-l'].forEach(c => root.classList.toggle(c, cls.includes(c)));
    root.style.setProperty('--ui', p.ui);
    root.style.setProperty('--stick', p.stickSize === 's' ? '112px' : p.stickSize === 'l' ? '164px' : '136px');
  }
  return cls;
}

export function createUiPrefs({ storage = null, root = null } = {}) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  let P; try { P = clean(JSON.parse((store && store.getItem(KEY)) || 'null')); } catch (_) { P = clean(null); }
  const fns = [];
  const save = () => { try { store && store.setItem(KEY, JSON.stringify(P)); } catch (_) { /* private mode: lasts for this visit */ } };
  const emit = key => fns.slice().forEach(f => { try { f(P, key); } catch (e) { console.warn('[uiprefs]', e); } });
  if (root) apply(P, root);
  return {
    get: k => P[k], all: () => Object.assign({}, P),
    set(k, v) {
      if (!Object.prototype.hasOwnProperty.call(SPEC, k)) return false;
      const nv = norm(k, v);
      if (nv === undefined) return false;                                   // not allowed: refuse, and leave the current value alone
      if (nv === P[k]) return true;
      P = Object.assign({}, P, { [k]: nv }); save(); if (root) apply(P, root); emit(k); return true;
    },
    on: f => { fns.push(f); return () => { const i = fns.indexOf(f); if (i >= 0) fns.splice(i, 1); }; },
    reset() { P = clean(null); save(); if (root) apply(P, root); emit('*'); },
    describe: () => Object.assign({}, P)
  };
}
