#!/usr/bin/env node
/* stabilitytest.mjs — public/stability.js in plain Node (fake storage, fake clock). Run: node tools/stabilitytest.mjs   (exit 1 on any failure) */
import { createStability, saveSession, loadSession, clearSession, STABLE_AFTER_S } from '../public/stability.js';

let bad = 0, n = 0; const ok = (c, m) => { n++; if (!c) { bad++; console.log('  FAIL', m); } else console.log('  ok  ', m); };
const mem = () => { const m = new Map(); return { getItem: k => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: k => m.delete(k), _m: m }; };
let t = 1_000_000_000_000; const now = () => t;
const visit = (store, o = {}) => createStability(Object.assign({ storage: store, now }, o));

console.log('first visit');
{ const st = mem(), s = visit(st), d = s.begin();
  ok(!d.crashedNow && d.cap === null && !s.lowMemory, 'a clean first start has no cap and is not low-memory'); }

console.log('normal ending is not a crash');
{ const st = mem(); let s = visit(st); s.begin(); s.beat(5, 4); s.hidden(); t += 60e3;
  s = visit(st); const d = s.begin(); ok(!d.crashedNow && d.cap === null, 'hidden then restarted: no crash'); }

console.log('killed in the foreground');
{ const st = mem(); let s = visit(st); s.begin(); s.beat(5, 4); t += 30e3;            // never hidden, never unloaded: the page was killed
  s = visit(st); const d = s.begin();
  ok(d.crashedNow && d.crashes === 1, 'a still-alive flag at start counts as a crash');
  ok(d.cap === 4 && s.lowMemory, 'cap is one level under where it died (5 -> 4) and low-memory mode is on');
  s.beat(4, 5); s.hidden(); t += 1e3;
  s = visit(st); s.begin(); s.beat(0, 1); t += 5e3;
  s = visit(st); const d2 = s.begin(); ok(d2.crashes === 2 && d2.cap === -1, 'a second kill at level 0 drops the cap to potato (-1)'); }

console.log('the cap heals after stable play');
{ const st = mem(); let s = visit(st); s.begin(); s.beat(3, 4); t += 1e3;
  s = visit(st); s.begin(); const c0 = s.cap;
  for (let i = 0; i < STABLE_AFTER_S / 4 + 1; i++) s.beat(2, 4);
  ok(c0 === 2 && s.cap === 3, 'stable minutes lift the cap one step (' + c0 + ' -> ' + s.cap + ')');
  for (let k = 0; k < 20; k++) for (let i = 0; i < STABLE_AFTER_S / 4 + 1; i++) s.beat(4, 4);
  ok(s.cap === null && !s.lowMemory, 'enough stable play removes the cap and the crash count'); }

console.log('deliberate reload never counts');
{ const st = mem(); let s = visit(st); s.begin(); s.beat(5, 4); s.intentionalReload();
  s = visit(st); const d = s.begin(); ok(!d.crashedNow && d.cap === null, 'the Reload button (intentionalReload) is not a crash'); }

console.log('background eviction on a touch phone');
{ const st = mem(); let s = visit(st, { touch: true }); s.begin(); s.beat(3, 4); s.hidden(); t += 120e3;
  s = visit(st, { touch: true, navType: 'reload' }); const d = s.begin();
  ok(d.evictedNow && d.evictions === 1 && d.cap === 2, 'hidden, then a reload on a phone: counted as an eviction');
  const st2 = mem(); let a = visit(st2, { touch: false }); a.begin(); a.beat(3, 4); a.hidden(); t += 5e3;
  a = visit(st2, { touch: false, navType: 'reload' }); ok(!a.begin().evictedNow, 'a desktop reload (developer pressing F5) is never counted');
  const st3 = mem(); let b = visit(st3, { touch: true }); b.begin(); b.beat(3, 4); b.hidden(); t += 5e3;
  b = visit(st3, { touch: true, navType: 'navigate' }); ok(!b.begin().evictedNow, 'a phone launching the app normally (navigate) is not an eviction'); }

console.log('graphics context lost while playing');
{ const st = mem(); let s = visit(st); s.begin(); s.beat(4, 4);
  const d = s.noteLoss(4); ok(d.cap === 3 && d.evictions === 1 && s.lowMemory, 'a lost WebGL context lowers the cap one level under the running level and counts');
  s.noteLoss(3); ok(s.cap === 2, 'a second loss goes lower again');
  s = visit(st); const d2 = s.begin(); ok(d2.cap !== null, 'the cap is remembered for the next visit'); }

console.log('old and broken data');
{ const st = mem(); st.setItem('cw.stab.v1', '{not json'); ok(!visit(st).begin().crashedNow, 'garbage in storage is ignored');
  const old = mem(); let s = visit(old); s.begin(); s.beat(5, 4); t += 13 * 3600e3;
  ok(!visit(old).begin().crashedNow, 'a heartbeat older than 12 h is not blamed on this visit');
  const bad2 = mem(); bad2.setItem('cw.stab.v1', JSON.stringify({ v: 1, alive: true, beat: t - 1000, level: 'banana', cap: 9999, crashes: -4 }));
  const d = visit(bad2).begin(); ok(d.cap !== null && d.cap <= 8 && d.crashes >= 0, 'out-of-range stored values are clamped');
  const none = createStability({ storage: { getItem() { throw new Error('blocked'); }, setItem() { throw new Error('blocked'); } }, now }); ok(!none.begin().crashedNow, 'blocked storage (private mode) never throws'); }

console.log('session snapshot');
{ const st = mem();
  saveSession({ x: 12.5, z: -40, yaw: 1.2, pitch: 0.1, hour: 17.25, char: 'penguin', cam: 'follow', run: true, uid: 'abc' }, st, now);
  const s = loadSession(6 * 3600e3, st, now);
  ok(s && s.x === 12.5 && s.z === -40 && s.char === 'penguin' && s.cam === 'follow' && s.hour === 17.25 && s.run === true, 'a saved spot loads back unchanged');
  t += 7 * 3600e3; ok(loadSession(6 * 3600e3, st, now) === null, 'a snapshot older than the limit is dropped');
  t -= 7 * 3600e3;
  saveSession({ x: 9999, z: 0 }, st, now); ok(loadSession(6 * 3600e3, st, now) === null, 'a spot outside the map is rejected');
  saveSession({ x: 'a', z: 1 }, st, now); ok(loadSession(6 * 3600e3, st, now) === null, 'a non-numeric spot is rejected');
  saveSession({ x: 1, z: 2, cam: 'drone', pitch: 99, char: 'x'.repeat(500) }, st, now);
  const c = loadSession(6 * 3600e3, st, now); ok(c && c.cam === null && c.pitch <= 1.4 && c.char.length <= 40, 'camera, pitch and name are sanitised');
  clearSession(st); ok(loadSession(6 * 3600e3, st, now) === null, 'clearSession forgets it'); }

console.log(bad ? `\n${bad} of ${n} FAILED` : `\nall ${n} checks passed`); process.exit(bad ? 1 : 0);
