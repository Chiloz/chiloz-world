/* ==========================================================================
   homes.js — every town house you can walk into, the claim labels, and the closed Villa gate.

   Town houses (townbuild.js) are solid boxes with a painted door. This module makes the NEAREST one enterable, and only that one, so the cost is
   a single small room no matter how many houses there are:
     activate(h)   build a furnished room inside the shell (≈25 boxes, built once per visit), swap the house's one solid collider for four wall pieces
                   with a 1.2 m doorway, draw an open door + a glimpse of the hall on the outside of the wall, answer floorAt() for the floor / porch / step
     deactivate()  put the solid collider back, throw the room away (so a house you are not near is exactly the Phase 2 box again)
   The room is rotated with the house (townbuild.js lays every house out on quarter turns, so every wall piece is an exact world AABB).

   House ids (the "house" field of a profile): 'main' (the Villa: owners only) | 'home-<i>' (town house i, 0-55) | 'cabin-<i>' (log cabin, 0-11).
   `claims` (houseId -> name) comes from the shared profiles; it only changes labels ("Kofi's home"), nothing else.
   ========================================================================== */
/* global THREE */
import { villaToWorld } from './config.js';

const ACTIVATE_R = 17, RELEASE_R = 21;
export const VILLA_BOX = { x0: 160, x1: 214, z0: 321, z1: 355 };                 // the whole plot in world metres (same as the "presence" rule)
export const VILLA_GATE = { x: 204, z: 321, half: 2.3 };                          // villaToWorld(-14, 19): the opening in the front wall

const WALL_PAINT = [0xf1e6d2, 0xe8efe6, 0xf3dfd0, 0xe3e6f0, 0xf0ead0, 0xefd9d9];
const FLOOR_WOOD = [0xa8794b, 0x8d6540, 0xb98a5a, 0x7b5a3c];
const BEDS = [0xc65b5b, 0x4f7fb5, 0x5aa17f, 0xd2a14a, 0x8a67b0, 0xe08a5a];

export const homeId = i => 'home-' + i;
export const cabinId = i => 'cabin-' + i;

export function createHomes({ scene, homes = [], cabinList = [], colliders, detail = null, floorMargin = 0 }) {
  const group = new THREE.Group(); group.name = 'homeInterior'; group.visible = false; scene.add(group);
  const list = homes.map((hm, i) => ({ id: homeId(hm.num === undefined ? i : hm.num), kind: 'home', n: i, x: hm.x, z: hm.z, rot: hm.rot, h: hm.house, spawn: hm.spawn, label: 'Town house ' + ((hm.num === undefined ? i : hm.num) + 1) }))
    .concat(cabinList.map((c, i) => ({ id: cabinId(i), kind: 'cabin', n: i, x: c.x, z: c.z, rot: c.rot, h: null, spawn: c.spawn, label: 'Log cabin ' + (i + 1) })));
  const byId = new Map(list.map(e => [e.id, e]));
  let claims = new Map(), act = null, nightAmt = 0, scan = 0;
  const walls = [];                                                              // wall colliders currently in `colliders`
  const mats = {};
  const std = (c, o = {}) => new THREE.MeshStandardMaterial(Object.assign({ color: c, roughness: 0.85, metalness: 0, emissive: new THREE.Color(c).multiplyScalar(0.5) }, o));

  /* ---------- geometry helpers: everything is in the house's LOCAL frame (x right, z toward the front/door, y up from the floor) ---------- */
  function lamp(parent, x, y, z) { const m = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.2, 0.08, 12), mats.bulb); m.position.set(x, y, z); parent.add(m); }
  function box(parent, m, x, y, z, w, h, d) { const b = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); b.position.set(x, y + h / 2, z); parent.add(b); return b; }

  function buildRoom(e) {
    const h = e.h, hw = h.hw, hd = h.hd, seed = h.seed | 0, door = seed % 2 ? 0.9 : -0.9;
    const wall = WALL_PAINT[seed % WALL_PAINT.length], floorC = FLOOR_WOOD[(seed >> 1) % FLOOR_WOOD.length], bed = BEDS[(seed >> 2) % BEDS.length];
    mats.wall = std(wall, { emissive: new THREE.Color(wall).multiplyScalar(0.46) }); mats.floor = std(floorC, { roughness: 0.6 }); mats.ceil = std(0xf6f1e8, { emissive: new THREE.Color(0xf6f1e8).multiplyScalar(0.4) });
    mats.wood = std(0x6b4a2f); mats.bed = std(bed); mats.sheet = std(0xf3efe6); mats.fab = std(0x5e6f86); mats.rug = std((bed & 0xfefefe) >> 1 | 0x303030, { roughness: 1 }); mats.dark = std(0x2a2a2e);
    mats.bulb = new THREE.MeshBasicMaterial({ color: 0xffe7b0 }); mats.glass = new THREE.MeshBasicMaterial({ color: 0xbfe0ff });
    mats.hall = new THREE.MeshBasicMaterial({ color: 0xffd9a0, transparent: true, opacity: 0.92, side: THREE.FrontSide });
    mats.door = std(0x7a4a2a, { roughness: 0.7 });
    const R = new THREE.Group(); R.name = 'room';
    const T = 0.1, wh = 2.6, ix = hw - 0.06, iz = hd - 0.06;                      // inner wall surfaces sit 6 cm inside the shell's own faces
    /* floor + ceiling */
    box(R, mats.floor, 0, 0, 0, ix * 2, 0.04, iz * 2);
    box(R, mats.ceil, 0, wh, 0, ix * 2, 0.04, iz * 2);
    /* walls: back, left, right, and the front in two pieces + a lintel over the doorway */
    box(R, mats.wall, 0, 0.04, -iz + T / 2, ix * 2, wh - 0.04, T);
    box(R, mats.wall, -ix + T / 2, 0.04, 0, T, wh - 0.04, iz * 2);
    box(R, mats.wall, ix - T / 2, 0.04, 0, T, wh - 0.04, iz * 2);
    const gl = door - 0.6, gr = door + 0.6;
    box(R, mats.wall, (-ix + gl) / 2, 0.04, iz - T / 2, gl + ix, wh - 0.04, T);
    box(R, mats.wall, (gr + ix) / 2, 0.04, iz - T / 2, ix - gr, wh - 0.04, T);
    box(R, mats.wall, door, 2.15, iz - T / 2, 1.2, wh - 2.15, T);
    /* a skirting board all round (reads as "a room", costs 4 boxes) */
    const sk = std(0xffffff); box(R, sk, 0, 0.04, -iz + T + 0.02, ix * 2, 0.1, 0.03); box(R, sk, -ix + T + 0.02, 0.04, 0, 0.03, 0.1, iz * 2); box(R, sk, ix - T - 0.02, 0.04, 0, 0.03, 0.1, iz * 2);
    /* windows on the side and back walls, matching the shell's (glass glows by day, goes dark at night: see setNight) */
    const pane = (x, z, ry) => { const g = new THREE.Group(); g.position.set(x, 0, z); g.rotation.y = ry; box(g, mats.wood, 0, 0.95, 0, 1.3, 1.25, 0.05); const gp = new THREE.Mesh(new THREE.PlaneGeometry(1.15, 1.1), mats.glass); gp.position.set(0, 1.575, 0.03); g.add(gp); R.add(g); };
    pane(0, -iz + T + 0.02, 0); pane(-ix + T + 0.02, 0, Math.PI / 2); pane(ix - T - 0.02, 0, -Math.PI / 2);
    /* bedroom corner (back, away from the door) */
    const bx = door > 0 ? -ix + 1.35 : ix - 1.35, bz = -iz + 1.25;
    box(R, mats.wood, bx, 0.04, bz, 1.5, 0.3, 2.1); box(R, mats.bed, bx, 0.34, bz + 0.1, 1.46, 0.2, 1.8); box(R, mats.sheet, bx, 0.54, bz - 0.8, 0.9, 0.12, 0.4);
    box(R, mats.wood, bx + (door > 0 ? 1.15 : -1.15), 0.04, bz - 0.8, 0.5, 0.5, 0.45);
    /* wardrobe on the back wall next to it */
    box(R, mats.wood, door > 0 ? ix - 0.9 : -ix + 0.9, 0.04, -iz + T + 0.3, 1.2, 2.05, 0.55);
    /* living corner: rug, sofa against the side wall away from the door, low table */
    const sx = door > 0 ? ix - T - 0.5 : -ix + T + 0.5, sdir = door > 0 ? -1 : 1;
    box(R, mats.rug, sx + sdir * 1.3, 0.04, 0.5, 2.1, 0.01, 2.2);
    box(R, mats.fab, sx, 0.04, 0.5, 0.9, 0.42, 2.0); box(R, mats.fab, sx - sdir * 0.4, 0.46, 0.5, 0.14, 0.45, 2.0);
    box(R, mats.wood, sx + sdir * 1.35, 0.04, 0.5, 0.7, 0.38, 1.0);
    /* a small table + two chairs by the front wall (the door side stays clear) */
    const tx = door > 0 ? -ix + 1.5 : ix - 1.5;
    box(R, mats.wood, tx, 0.04, iz - 1.3, 1.1, 0.72, 0.8); box(R, mats.dark, tx - 0.8, 0.04, iz - 1.3, 0.4, 0.45, 0.4); box(R, mats.dark, tx + 0.8, 0.04, iz - 1.3, 0.4, 0.45, 0.4);
    /* ceiling lamps: two glowing discs, one real (pooled) light in the middle */
    lamp(R, 0, wh - 0.04, -0.3); lamp(R, 0, wh - 0.04, iz - 1.4);
    const L = new THREE.PointLight(0xffd9a0, 0, 7.5, 1.6); L.position.set(0, wh - 0.35, 0); R.add(L); R.userData.light = L;
    /* the doorway seen from OUTSIDE: a warm glimpse of the hall + the door leaf swung open against the wall */
    const O = new THREE.Group(); O.name = 'doorOutside';
    const hall = new THREE.Mesh(new THREE.PlaneGeometry(1.1, 2.1), mats.hall); hall.position.set(door, 1.05, hd + 0.045); O.add(hall);
    const leaf = new THREE.Mesh(new THREE.BoxGeometry(0.05, 2.06, 0.9), mats.door); leaf.position.set(door + (door > 0 ? 0.62 : -0.62), 1.03, hd + 0.48); O.add(leaf);
    R.add(O);
    R.userData = Object.assign(R.userData, { door, hw, hd, wh });
    return R;
  }

  /* ---------- local <-> world (quarter turns only: townbuild.js lays houses out on 90 degree multiples) ---------- */
  const frame = h => ({ x: h.x, z: h.z, c: Math.round(Math.cos(h.rot)), s: Math.round(Math.sin(h.rot)) });
  const toWorld = (F, lx, lz) => ({ x: F.x + lx * F.c + lz * F.s, z: F.z - lx * F.s + lz * F.c });
  const toLocal = (F, x, z) => { const dx = x - F.x, dz = z - F.z; return { x: dx * F.c - dz * F.s, z: dx * F.s + dz * F.c }; };
  const rect = (F, x0, x1, z0, z1) => { const a = toWorld(F, x0, z0), b = toWorld(F, x1, z1); return { x0: Math.min(a.x, b.x), x1: Math.max(a.x, b.x), z0: Math.min(a.z, b.z), z1: Math.max(a.z, b.z), home: true }; };

  function activate(e) {
    if (act || !e.h || !e.h.collider) return;
    const h = e.h, F = frame(h), hw = h.hw, hd = h.hd, door = (h.seed | 0) % 2 ? 0.9 : -0.9, Fy = h.Fy, P = 0.15;
    const room = buildRoom(e); group.add(room); group.position.set(h.x, Fy, h.z); group.rotation.y = h.rot; group.visible = true;
    if (detail && detail.adopt) detail.adopt(group);
    /* the solid footprint becomes walls with a doorway; a few pieces of furniture stay solid so you walk around them */
    act = { e, F, h, hw, hd, door, Fy, saved: { x0: h.collider.x0, x1: h.collider.x1, z0: h.collider.z0, z1: h.collider.z1 }, room };
    h.collider.x0 = h.collider.z0 = 1e9; h.collider.x1 = h.collider.z1 = 1e9 + 1;         // moved far away: the old box blocks nothing
    const add = r => { walls.push(r); colliders.push(r); };
    add(rect(F, -hw - P, hw + P, -hd - P, -hd + P));                                   // back
    add(rect(F, -hw - P, -hw + P, -hd - P, hd + P)); add(rect(F, hw - P, hw + P, -hd - P, hd + P));    // sides
    add(rect(F, -hw - P, door - 0.6, hd - P, hd + P)); add(rect(F, door + 0.6, hw + P, hd - P, hd + P));  // front, either side of the doorway
    const ix = hw - 0.06, iz = hd - 0.06, bx = door > 0 ? -ix + 1.35 : ix - 1.35, bz = -iz + 1.25, sx = door > 0 ? ix - 0.56 : -ix + 0.56, tx = door > 0 ? -ix + 1.5 : ix - 1.5;
    add(rect(F, bx - 0.78, bx + 0.78, bz - 1.08, bz + 1.08));                          // bed
    add(rect(F, (door > 0 ? ix - 1.5 : -ix + 0.3), (door > 0 ? ix - 0.3 : -ix + 1.5), -iz, -iz + 0.9));   // wardrobe
    add(rect(F, sx - 0.5, sx + 0.5, -0.55, 1.55));                                      // sofa
    add(rect(F, tx - 0.6, tx + 0.6, iz - 1.75, iz - 0.85));                              // table
    setNight(nightAmt);
  }
  function deactivate() {
    if (!act) return;
    const c = act.h.collider; Object.assign(c, act.saved);
    for (const w of walls.splice(0)) { const i = colliders.indexOf(w); if (i >= 0) colliders.splice(i, 1); }
    group.visible = false;
    while (group.children.length) { const r = group.children.pop(); r.traverse(o => { if (o.isMesh) { o.geometry.dispose(); } }); }
    Object.values(mats).forEach(m => m && m.dispose && m.dispose());
    act = null;
  }

  /* ---------- queries ---------- */
  function floorAt(x, z) {
    if (!act) return null;
    const l = toLocal(act.F, x, z), hw = act.hw, hd = act.hd, d = act.door;
    if (Math.abs(l.x) < hw - 0.08 && Math.abs(l.z) < hd - 0.08) return act.Fy + 0.04;                      // the room's floor
    if (Math.abs(l.x - d) < 0.6 && l.z >= hd - 0.2 && l.z <= hd + 0.2) return act.Fy + 0.04;               // the threshold
    if (Math.abs(l.x) < hw - 0.3 && l.z > hd + 0.2 && l.z <= hd + 1.6) return act.Fy - 0.04;                // the porch deck
    if (Math.abs(l.x) < 0.9 && l.z > hd + 1.6 && l.z <= hd + 2.15) return act.Fy - 0.14;                    // the step
    return null;
  }
  function whereIs(x, z) {                                                       // the house you are INSIDE, or null
    if (!act) return null;
    const l = toLocal(act.F, x, z); if (Math.abs(l.x) < act.hw && Math.abs(l.z) < act.hd) return act.e;
    return null;
  }
  const name = e => { const c = claims.get(e.id); return c ? c + "'s home" : e.label; };

  function setNight(n) {
    nightAmt = n; if (!act) return;
    const dim = 1 - 0.55 * n;
    for (const k of ['wall', 'floor', 'ceil', 'wood', 'bed', 'sheet', 'fab', 'rug', 'dark', 'door']) { const m = mats[k]; if (m && m.userData.base === undefined) m.userData.base = m.emissive.clone(); if (m && m.userData.base) m.emissive.copy(m.userData.base).multiplyScalar(dim); }
    mats.glass.color.setHex(n > 0.5 ? 0x14203a : 0xbfe0ff); mats.hall.color.setHex(n > 0.5 ? 0xffc27a : 0xcfe3ff);
    if (act.room.userData.light) act.room.userData.light.intensity = 0.9 * n;
  }

  /* ---------- per frame: find the nearest house (4 times a second), keep it activated while you are close ---------- */
  function update(dt, player) {
    if ((scan -= dt) > 0) return; scan = 0.25;
    if (act) { const d = Math.hypot(player.x - act.h.x, player.z - act.h.z); if (d > RELEASE_R) deactivate(); else return; }
    let best = null, bd = ACTIVATE_R;
    for (const e of list) { if (!e.h) continue; const d = Math.hypot(player.x - e.x, player.z - e.z); if (d < bd) { bd = d; best = e; } }
    if (best) activate(best);
  }

  /* ---------- the Villa gate: closed to everyone but the owners when you are online ---------- */
  const gate = { x0: VILLA_GATE.x - VILLA_GATE.half - 0.1, x1: VILLA_GATE.x + VILLA_GATE.half + 0.1, z0: VILLA_GATE.z - 0.45, z1: VILLA_GATE.z + 0.45, villaGate: true };
  let locked = false;
  function setVillaLocked(on) {
    on = !!on; if (on === locked) return; locked = on;
    const i = colliders.indexOf(gate);
    if (on && i < 0) colliders.push(gate); else if (!on && i >= 0) colliders.splice(i, 1);
  }
  const insideVilla = (x, z) => x > VILLA_BOX.x0 && x < VILLA_BOX.x1 && z > VILLA_BOX.z0 && z < VILLA_BOX.z1;
  /* a locked Villa pushes anyone found inside (after a teleport, or the owner signing out) back out of the gate */
  const evict = () => ({ x: VILLA_GATE.x, z: VILLA_BOX.z0 - 3.5, yaw: Math.PI });

  /* where to put someone at their home */
  function spawnFor(id, inside) {
    const e = byId.get(id); if (!e) return null;
    if (inside && e.h) { const F = frame(e.h), d = (e.h.seed | 0) % 2 ? 0.9 : -0.9, p = toWorld(F, d, e.h.hd - 1.3); return { x: p.x, z: p.z, yaw: e.rot, pitch: -0.03 }; }
    if (e.h) { const F = frame(e.h), d = (e.h.seed | 0) % 2 ? 0.9 : -0.9, p = toWorld(F, d, e.h.hd + 3.2); return { x: p.x, z: p.z, yaw: e.rot, pitch: -0.03 }; }   // in front of the door, facing it
    const s = e.spawn; return { x: s.x, z: s.z, yaw: s.yaw, pitch: -0.03 };
  }
  return { list, byId, update, floorAt, whereIs, name, setNight, spawnFor, setVillaLocked, insideVilla, evict, get villaLocked() { return locked; }, get active() { return act && act.e; },
    setClaims(m) { claims = m || new Map(); }, claimName: id => claims.get(id) || null, deactivate };
}
