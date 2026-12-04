#!/usr/bin/env node
/* uiprefstest.mjs — public/uiprefs.js in plain Node. Run: node tools/uiprefstest.mjs   (exit 1 on any failure) */
import { createUiPrefs, clean, apply, DEFAULTS, SPEC, frameGapMs } from '../public/uiprefs.js';
let bad = 0, n = 0; const ok = (c, m) => { n++; if (!c) { bad++; console.log('  FAIL', m); } else console.log('  ok  ', m); };
const mem = () => { const m = new Map(); return { getItem: k => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: k => m.delete(k) }; };
const fakeRoot = () => { const set = new Set(), vars = {}; return { classList: { toggle: (c, on) => (on ? set.add(c) : set.delete(c)), contains: c => set.has(c) }, style: { setProperty: (k, v) => { vars[k] = v; } }, _set: set, _vars: vars }; };

console.log('defaults');
ok(clean(null).map === 'on' && clean(undefined).hints === true && clean('x').ui === '1', 'null / junk gives the defaults');
ok(Object.keys(SPEC).every(k => k in DEFAULTS), 'every setting has a default');

console.log('validation');
ok(clean({ map: 'huge' }).map === 'on', 'an unknown minimap mode falls back');
ok(clean({ ui: '2.5' }).ui === '1' && clean({ ui: '1.3' }).ui === '1.3', 'interface size only takes the three allowed steps');
ok(clean({ hints: 'false' }).hints === false && clean({ hints: 7 }).hints === true, 'booleans accept true/false strings, not numbers');
ok(clean({ fps: 60 }).fps === 'auto' && clean({ fps: '30' }).fps === '30', 'frame cap is auto or 30');
ok(clean({ __proto__: { map: 'off' }, constructor: 1 }).map === 'on', 'inherited / unknown keys are ignored');

console.log('store');
{ const st = mem(), r = fakeRoot(), p = createUiPrefs({ storage: st, root: r }); let seen = [];
  p.on((all, k) => seen.push(k));
  ok(p.set('map', 'small') && p.get('map') === 'small', 'set stores a valid value');
  ok(!p.set('map', 'nope') && p.get('map') === 'small', 'an invalid value is refused and nothing changes');
  ok(!p.set('nothing', 1), 'an unknown key is refused');
  ok(r._set.has('ui-map-small') && !r._set.has('ui-map-off'), 'the minimap class is applied to <html>');
  p.set('map', 'off'); ok(r._set.has('ui-map-off') && !r._set.has('ui-map-small'), 'switching modes swaps the class');
  p.set('hints', false); p.set('tags', false); p.set('contrast', true); p.set('motion', 'reduce'); p.set('ui', '1.15'); p.set('stickSize', 'l');
  ok(['ui-hints-off', 'ui-tags-off', 'ui-contrast', 'reduce-motion', 'ui-stick-l'].every(c => r._set.has(c)), 'hints / tags / contrast / motion / stick classes');
  ok(r._vars['--ui'] === '1.15' && r._vars['--stick'] === '164px', 'CSS variables: interface size and joystick size');
  ok(seen.includes('map') && seen.includes('contrast'), 'listeners hear about changes (' + seen.length + ')');
  const again = createUiPrefs({ storage: st }); ok(again.get('map') === 'off' && again.get('ui') === '1.15' && again.get('hints') === false, 'a new visit reads what was saved');
  p.reset(); ok(p.get('map') === 'on' && p.get('ui') === '1' && !r._set.has('ui-contrast'), 'reset puts everything (and the page) back'); }
{ const st = mem(); st.setItem('cw.ui.v1', '{broken'); ok(createUiPrefs({ storage: st }).get('map') === 'on', 'a corrupt save is ignored');
  const blocked = createUiPrefs({ storage: { getItem() { throw new Error('x'); }, setItem() { throw new Error('x'); } } }); ok(blocked.set('map', 'off') && blocked.get('map') === 'off', 'blocked storage still works for this visit'); }

console.log('frame cap');
ok(frameGapMs('auto') === 0 && frameGapMs('30') > 28 && frameGapMs('30') < 33.4, 'auto = no cap; 30 = just under 33.3 ms (so a 60 Hz screen lands on 30)');
ok(apply(DEFAULTS, null).join() === 'ui-stick-m', 'default look adds only the stick-size class');

console.log(bad ? `\n${bad} of ${n} FAILED` : `\nall ${n} checks passed`); process.exit(bad ? 1 : 0);
