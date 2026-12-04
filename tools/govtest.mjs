// The adaptive governor must react to a very slow phone and ignore single hitches.  node tools/govtest.mjs
import fs from 'fs';
const src = fs.readFileSync(new URL('../public/quality.js', import.meta.url), 'utf8');
globalThis.window = { matchMedia: () => ({ matches: true }), devicePixelRatio: 3 };
Object.defineProperty(globalThis, 'navigator', { value: { hardwareConcurrency: 2, userAgent: 'iPhone', maxTouchPoints: 5 }, configurable: true });
globalThis.localStorage = { getItem: () => null, setItem() {} }; globalThis.location = { search: '' }; globalThis.document = { hidden: false };
const Q = await import('data:text/javascript,' + encodeURIComponent(src));
const make = () => { const q = Q.createQuality({ renderer: { getContext: () => ({ getExtension: () => null, getParameter: () => '', RENDERER: 0 }) }, apply() {} }); q.start(); return q; };
const run = (q, dt, seconds) => { for (let t = 0; t < seconds; t += dt) q.frame(dt); return q.level; };
let bad = 0; const ok = (c, m) => { console.log((c ? '  ok   ' : '  FAIL ') + m); if (!c) bad++; };
let q = make(); ok(q.level === 0, 'an old iPhone (2 cores reported = A9/A10) starts at level 0: no shadows, lighter resolution');
ok(run(q, 0.33, 40) === -1, '3 fps steps down to Potato');
ok(q.settings.name === 'Potato' && q.settings.dpr === 0.55, 'Potato settings applied');
q = make(); run(q, 0.016, 5); q.frame(2.5); q.frame(0.6); ok(run(q, 0.016, 3) === 0, 'a single hitch does not step down');
q = make(); ok(run(q, 1 / 30, 60) === 0, 'a steady 30 fps keeps its level');
/* a weak non-iOS phone keeps the earlier start; a stability cap of -1 forces Potato whatever the device says */
Object.defineProperty(globalThis, 'navigator', { value: { hardwareConcurrency: 2, userAgent: 'Android', maxTouchPoints: 5 }, configurable: true });
q = make(); ok(q.level === 1, 'a weak Android phone still starts at level 1');
Object.defineProperty(globalThis, 'navigator', { value: { hardwareConcurrency: 6, userAgent: 'iPhone', maxTouchPoints: 5 }, configurable: true });
{ const capQ = Q.createQuality({ renderer: { getContext: () => ({ getExtension: () => null, getParameter: () => '', RENDERER: 0 }) }, apply() {}, cap: () => -1 }); capQ.start(); ok(capQ.level === -1, 'a stability cap of -1 forces Potato even on a fast phone'); }
console.log(bad ? 'GOVTEST: FAIL' : 'GOVTEST: PASS'); process.exit(bad ? 1 : 0);
