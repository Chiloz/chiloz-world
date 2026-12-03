/* towercol.js: collision of JOKACHI TOWER for the player controller. Pure maths (no THREE, no DOM), shared by the game and tools/towertest.mjs.

   Everything here is in TOWER-LOCAL metres: origin = plan centre at ground level, +Z = the main entrance, y = height above the tower's ground.
   The controller asks two questions (same contract as hotel.js / mall.js):
       blocked(lx, lz, fy)   may a body (radius 0.3) NOT stand here, with feet at fy?
       floorAt(lx, lz, fy)   the walking surface under here that is reachable from fy (null = none)
   and both return `undefined` outside the tower's own ground (the world's normal terrain and colliders take over there).

   A level (baked by tools/towerbake.py) is
       segs [x0, z0, x1, z1, y0, y1, flag]   wall segments, y relative to the level's own surface; flag 1 = lift door, 2 = stair door, 3 = entrance door
       tris [ax, ay, az, ...9 numbers]        standable faces (slab + stair ramps), y relative to the level's surface
   Levels are streamed: only the levels near the player are present. A missing level is solid (nobody can walk into a floor that is not there yet).

   Access: a level the actor may not be on has NO surfaces (its slab, landings and stair flights do not exist for them), so stairs, doors and any other
   route end at its edge. The lift shaft, the stair doors and the entrance door are driven by `st` (see setState). */
import { elevOf, levelAt, mayBe, ROOF, LEVELS } from './toweraccess.js';

export const RADIUS = 0.3, STEP = 0.55, DROP = 0.8, BODY = 1.7;
export const PLATE_R = 26.7, DOMAIN_R = 27.8;
const CELL = 2;
/* the lift shaft and its car (package metadata: car centre (-1.9, -3.1), shaft x -3.6..-0.2, z -4.8..-1.4, doors in the wall z -1.4..-1.0) */
export const SHAFT = { x0: -3.6, x1: -0.2, z0: -4.8, z1: -1.0 };
export const CAR = { x0: -3.25, x1: -0.55, z0: -4.45, z1: -1.7, cx: -1.9, cz: -3.1 };
export const DOORWAY = { x0: -2.5, x1: -1.3, z0: -1.7, z1: -1.0 };

const key = (i, j) => i * 4096 + j;
function hashSegs(segs) {
  const m = new Map();
  segs.forEach((s, k) => {
    const x0 = Math.min(s[0], s[2]) - RADIUS, x1 = Math.max(s[0], s[2]) + RADIUS, z0 = Math.min(s[1], s[3]) - RADIUS, z1 = Math.max(s[1], s[3]) + RADIUS;
    for (let i = Math.floor(x0 / CELL); i <= Math.floor(x1 / CELL); i++) for (let j = Math.floor(z0 / CELL); j <= Math.floor(z1 / CELL); j++) {
      const q = key(i + 2048, j + 2048); let a = m.get(q); if (!a) m.set(q, a = []); a.push(k);
    }
  });
  return m;
}
function hashTris(tris) {
  const m = new Map();
  for (let k = 0; k < tris.length; k += 9) {
    const t = tris, xs = [t[k], t[k + 3], t[k + 6]], zs = [t[k + 2], t[k + 5], t[k + 8]];
    const x0 = Math.min(...xs), x1 = Math.max(...xs), z0 = Math.min(...zs), z1 = Math.max(...zs);
    for (let i = Math.floor(x0 / CELL); i <= Math.floor(x1 / CELL); i++) for (let j = Math.floor(z0 / CELL); j <= Math.floor(z1 / CELL); j++) {
      const q = key(i + 2048, j + 2048); let a = m.get(q); if (!a) m.set(q, a = []); a.push(k);
    }
  }
  return m;
}
const distSeg = (px, pz, x0, z0, x1, z1) => {
  const dx = x1 - x0, dz = z1 - z0, l2 = dx * dx + dz * dz;
  let t = l2 > 1e-12 ? ((px - x0) * dx + (pz - z0) * dz) / l2 : 0; t = t < 0 ? 0 : t > 1 ? 1 : t;
  return Math.hypot(px - (x0 + dx * t), pz - (z0 + dz * t));
};

export function createTowerCollision() {
  const lv = new Array(LEVELS).fill(null);                // level -> { segs, tris, sh, th, elev }
  let ext = null;                                          // outdoor part of the lower hull
  /* live state, set by the tower runtime every frame */
  const st = { actor: null, liftOpen: () => false, stairOpen: () => false, entOpen: false, car: { y: 0, present: false } };

  const mk = (data, elev, n) => ({ segs: data.segs || [], tris: (data.tris || []).flat(), sh: hashSegs(data.segs || []), th: null, elev, n });
  const mkT = l => { l.th = hashTris(l.tris); return l; };
  const api = {
    st,
    setLevel(n, data) { lv[n] = mkT(mk(data, elevOf(n), n)); },
    dropLevel(n) { lv[n] = null; },
    setExterior(data) { ext = mkT(mk({ segs: data.segs }, 0, 0)); },
    has: n => !!lv[n],
    loaded: () => lv.map((l, i) => (l ? i : -1)).filter(i => i >= 0),
    setState(p) { Object.assign(st, p); }
  };

  const inDomain = (x, z, fy) => {
    const r2 = x * x + z * z;
    if (r2 <= DOMAIN_R * DOMAIN_R) return true;
    return fy < 8 && Math.abs(x) < 9 && z > 0 && z < 35;      // the entrance canopy and its columns
  };
  const inShaft = (x, z) => x > SHAFT.x0 - RADIUS && x < SHAFT.x1 + RADIUS && z > SHAFT.z0 - RADIUS && z < SHAFT.z1;
  const nearLevels = fy => { const L = levelAt(fy), a = []; for (let n = Math.max(0, L - 1); n <= Math.min(ROOF, L + 1); n++) a.push(n); return a; };

  /* standable surfaces of one level at (x, z): heights in tower metres */
  function surfaces(l, x, z, out) {
    const bucket = l.th.get(key(Math.floor(x / CELL) + 2048, Math.floor(z / CELL) + 2048)); if (!bucket) return;
    const t = l.tris;
    for (const k of bucket) {
      const ax = t[k], az = t[k + 2], bx = t[k + 3], bz = t[k + 5], cx = t[k + 6], cz = t[k + 8];
      const d = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz); if (Math.abs(d) < 1e-9) continue;
      const l1 = ((bz - cz) * (x - cx) + (cx - bx) * (z - cz)) / d, l2 = ((cz - az) * (x - cx) + (ax - cx) * (z - cz)) / d, l3 = 1 - l1 - l2;
      if (l1 < -1e-6 || l2 < -1e-6 || l3 < -1e-6) continue;
      out.push(l.elev + l1 * t[k + 1] + l2 * t[k + 4] + l3 * t[k + 7]);
    }
  }
  /* the best surface for a body whose feet are at fy: the highest one not more than a step above the feet and not more than DROP below them */
  function surfaceAt(x, z, fy) {
    const out = [];
    for (const n of nearLevels(fy)) { const l = lv[n]; if (l && mayBe(st.actor, n)) surfaces(l, x, z, out); }
    let best = null;
    for (const h of out) if (h <= fy + STEP && h >= fy - DROP && (best === null || h > best)) best = h;
    return best;
  }
  function wallHit(l, x, z, fy) {
    const b = l.sh.get(key(Math.floor(x / CELL) + 2048, Math.floor(z / CELL) + 2048)); if (!b) return false;
    const fl = fy - l.elev;
    for (const k of b) {
      const s = l.segs[k];
      if (s[5] <= fl + 0.4 || s[4] >= fl + BODY) continue;           // wholly below a step, or wholly above the head
      const f = s[6];
      if (f === 1 && st.liftOpen(l.n)) continue;
      if (f === 2 && st.stairOpen(l.n)) continue;
      if (f === 3 && st.entOpen) continue;
      if (distSeg(x, z, s[0], s[1], s[2], s[3]) < RADIUS) return true;
    }
    return false;
  }

  /* the lift shaft footprint is decided by the car, not by the level data */
  function shaftFloor(x, z, fy) {
    const c = st.car; if (!c.present) return null;
    const inCar = x >= CAR.x0 && x <= CAR.x1 && z >= CAR.z0 && z <= CAR.z1;
    const inDoor = x >= DOORWAY.x0 && x <= DOORWAY.x1 && z >= DOORWAY.z0 && z <= DOORWAY.z1;
    if (!inCar && !inDoor) return null;
    if (Math.abs(fy - c.y) > 1.0) return null;
    if (inDoor && !inCar && !st.liftOpen(levelAt(c.y + 0.1))) return null;
    return c.y;
  }

  api.blocked = (x, z, fy) => {
    if (!inDomain(x, z, fy)) return undefined;
    if (inShaft(x, z)) return shaftFloor(x, z, fy) === null;
    const r2 = x * x + z * z;
    const L = levelAt(fy);
    if (r2 <= PLATE_R * PLATE_R) {
      const need = fy < 1 ? 0 : L;
      if (!lv[need]) return true;                                       // that floor is not streamed in yet: solid
      if (surfaceAt(x, z, fy) === null) return true;                    // a hole (stair void, restricted level, lift pit) or no floor at this height
    }
    for (const n of nearLevels(fy)) { const l = lv[n]; if (!l) continue; if (wallHit(l, x, z, fy)) return true; }
    if (fy < 7 && ext) { if (wallHit(ext, x, z, fy)) return true; }
    return false;
  };
  api.floorAt = (x, z, fy) => {
    if (!inDomain(x, z, fy)) return undefined;
    if (inShaft(x, z)) { const f = shaftFloor(x, z, fy); return f === null ? 0 : f; }
    const s = surfaceAt(x, z, fy);
    if (s !== null) return s;
    return fy < 1 ? 0 : (x * x + z * z <= PLATE_R * PLATE_R ? 0 : undefined);        // never fall through the world: the ground slab
  };
  /* test helpers */
  api.surfaceAt = surfaceAt;
  return api;
}
