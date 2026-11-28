/* ==========================================================================
   bodies.js — ONE way to get a walking body for any character id, used by the player (avatar.js) and by every remote player (remote.js).

   Character ids (the "char" field of a profile, see database.rules.json)
     'main_penguin' | 'main_bunny'      the two hand-made main characters (characters.js). Online only their owners may use them.
     'penguin-m-01' .. 'bunny-f-15'     the 60 residents of the Cast (cast.js): 15 per species per sex, the same bodies the NPCs wear
   Inside the game the main characters are also called 'penguin' / 'bunny' (older saved settings use those); wireId() / localId() convert.

   createBody(id, { detail }) -> { group, id, kind, eyeY, height, update(t, dt, mv) }       (same shape as characters.js, scale 1 = ~1.4-1.9 m)
     mv = { speed (m/s), run (0|1), wave (0|1) }
   ========================================================================== */
/* global THREE */
import { createCharacter } from './characters.js';
import { Cast } from './cast.js';

const PI = Math.PI;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
export const CAST_RE = /^(penguin|bunny)-[mf]-(0[1-9]|1[0-5])$/;
export const isCastId = id => CAST_RE.test(String(id));
export const wireId = id => id === 'penguin' ? 'main_penguin' : id === 'bunny' ? 'main_bunny' : id;
export const localId = id => id === 'main_penguin' ? 'penguin' : id === 'main_bunny' ? 'bunny' : id;
export const isValidWire = id => id === 'main_penguin' || id === 'main_bunny' || isCastId(id);

/* the 60 cast specs, in picker order: penguins (m then f), then bunnies (m then f) */
let _roster = null;
export function castRoster() {
  if (!_roster) _roster = [].concat(Cast.makeRoster('penguin'), Cast.makeRoster('bunny'));
  return _roster;
}
export const castSpec = id => castRoster().find(s => s.id === id) || null;
export function describe(id) {                                      // { name, species, line } for labels
  id = localId(id);
  if (id === 'penguin') return { name: 'Penguin', species: 'penguin', line: 'The main penguin' };
  if (id === 'bunny') return { name: 'Bunny', species: 'bunny', line: 'The main bunny' };
  const s = castSpec(id); if (!s) return { name: 'Friend', species: 'penguin', line: '' };
  const o = s.outfit || {}, bits = ['top', 'bottom', 'head', 'extra'].map(k => o[k] && o[k].t).filter(Boolean);
  return { name: s.name, species: s.species, line: (s.species === 'bunny' ? 'Rabbit' : 'Penguin') + (s.sex === 'f' ? ', she' : ', he') + (bits.length ? ' · ' + bits.slice(0, 3).join(', ') : '') };
}

export function createBody(id, { detail = 1 } = {}) {
  id = localId(id);
  if (id === 'penguin' || id === 'bunny') {
    const c = createCharacter(id, { detail });
    return { group: c.group, id, kind: id, parts: c.parts, eyeY: c.eyeY, height: c.height, update: (t, dt, mv) => c.update(t, dt, { speed: mv.speed, run: mv.run }), wave: false, dispose: c.group };
  }
  const spec = castSpec(id); if (!spec) return createBody('penguin', { detail });
  Cast.setDetail(detail);
  const g = Cast.buildCharacter(spec), u = g.userData, bunny = spec.species === 'bunny', holder = new THREE.Group(); holder.add(g);
  u.feetBase = u.feet.map(f => f.position.clone()); u.armsBase = u.arms.map(r => r.position.clone());
  let gait = Math.random() * 6, m = 0;
  const height = (bunny ? 1.9 : 1.4) * spec.h;
  function update(t, dt, mv) {                                      // the same walk the residents use (npc.js pose)
    Cast.animate(g, t);
    const sp = mv.speed, goal = clamp(sp / 2.4, 0, 1.45); m += (goal - m) * Math.min(1, dt * 9);
    gait += dt * sp * (bunny ? 3.0 : 3.5) / Math.max(0.7, spec.h);
    const w = gait;
    for (let i = 0; i < 2; i++) {
      const sw = Math.sin(w + i * PI), fb = u.feetBase[i];
      u.feet[i].position.z = fb.z + sw * (bunny ? 0.17 : 0.11) * m;
      u.feet[i].position.y = fb.y + Math.max(0, Math.cos(w + i * PI)) * 0.09 * m;
      u.arms[i].rotation.x = -sw * (bunny ? 0.75 : 0.4) * m;
    }
    if (bunny) {
      u.body.position.y = Math.abs(Math.sin(w * 0.5)) * 0.11 * m; u.body.rotation.x = 0.07 * m + (sp > 3.6 ? 0.1 : 0);
      if (u.ears) { u.ears[0].rotation.x = -(0.2 * m) - Math.abs(Math.sin(w * 0.5)) * 0.15 * m; u.ears[1].rotation.x = u.ears[0].rotation.x; }
    } else { u.body.rotation.z = Math.sin(w * 0.5) * 0.14 * m; u.body.position.y = Math.abs(Math.sin(w * 0.5)) * 0.035 * m; u.body.rotation.x = 0.06 * m + (sp > 3.6 ? 0.12 : 0); }
    if (mv.wave) { u.arms[1].rotation.z = 2.25 + Math.sin((t + u.ph) * 9) * 0.3; u.arms[1].rotation.x = 0; }
  }
  return { group: holder, id, parts: u, kind: spec.species, eyeY: height * (bunny ? 0.6 : 0.84), height, update, wave: true, dispose: holder };
}

/* free the GPU memory of a body that is being thrown away (geometries are shared by Cast; only materials + textures are per body) */
export function disposeBody(b) {
  if (!b || !b.group) return;
  b.group.traverse(o => { if (o.isMesh && o.material && !o.material.userData.shared) (Array.isArray(o.material) ? o.material : [o.material]).forEach(m => { if (m.map && m.map.dispose) m.map.dispose(); if (m.dispose) m.dispose(); }); });
  if (b.group.parent) b.group.parent.remove(b.group);
}
