/* ==========================================================================
   parkplay.js — Phase 2 park upgrade, added around what parkstruct.js / parknature.js already built:
     * a children's playground (swings, slide, climbing frame, sandpit, benches) on the south-east lawn
     * a picnic meadow (3 roofed picnic shelters with tables + a drinking-water stand) on the west lawn
     * flower beds along the stone ring path (14 beds, 5 colours)
     * an ice-cream / drinks kiosk beside the entrance spur
     * 9 more lamps (they join the shared street-lamp system: glow + light pool + at most 2/4/6 real lights)
   Everything is written into ONE merged, vertex-coloured mesh (1 draw call) + the lamps' own few calls.
   createParkPlay({ scene, terrainH }) -> { group, colliders, setNight, spots }
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';
import { lakePoint, LC, SPUR, parkKeepClear } from './parkfield.js';
import { createStreetLights } from './streetlights.js';
import { mulberry32, TAU } from './config.js';

const hex = h => { const n = parseInt(h.slice(1), 16); return [(n >> 16 & 255) / 255, (n >> 8 & 255) / 255, (n & 255) / 255]; };

export function createParkPlay({ scene, terrainH }) {
  const group = new THREE.Group(); group.name = 'parkPlay'; scene.add(group);
  const colliders = [], pos = [], nor = [], col = [], rng = mulberry32(5521);
  const mat = patchTreeMaterial(new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.85, side: THREE.DoubleSide }), {});
  /* oriented box on the ground at (x, z), yaw about Y, local offsets (lx, lz), base height y0 above the ground */
  function box(x, z, yaw, lx, lz, y0, w, h, d, c) {
    const co = Math.cos(yaw), si = Math.sin(yaw), gy = terrainH(x, z);
    const W = (a, y, b) => [x + a * co + b * si, gy + y0 + y, z - a * si + b * co];
    const x0 = lx - w / 2, x1 = lx + w / 2, z0 = lz - d / 2, z1 = lz + d / 2;
    const F = (p, n) => { const ax = p[1][0] - p[0][0], ay = p[1][1] - p[0][1], az = p[1][2] - p[0][2], bx = p[2][0] - p[0][0], by = p[2][1] - p[0][1], bz = p[2][2] - p[0][2]; let nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx; const l = Math.hypot(nx, ny, nz) || 1; for (const i of [0, 1, 2, 0, 2, 3]) { pos.push(...p[i]); nor.push(nx / l, ny / l, nz / l); col.push(...n); } };
    F([W(x0, 0, z1), W(x1, 0, z1), W(x1, h, z1), W(x0, h, z1)], c); F([W(x1, 0, z0), W(x0, 0, z0), W(x0, h, z0), W(x1, h, z0)], c);
    F([W(x1, 0, z1), W(x1, 0, z0), W(x1, h, z0), W(x1, h, z1)], c); F([W(x0, 0, z0), W(x0, 0, z1), W(x0, h, z1), W(x0, h, z0)], c);
    F([W(x0, h, z1), W(x1, h, z1), W(x1, h, z0), W(x0, h, z0)], c);
  }
  /* a sloped plane (roof / slide), 4 local points */
  function slab(x, z, yaw, pts, c) {
    const co = Math.cos(yaw), si = Math.sin(yaw), gy = terrainH(x, z), W = p => [x + p[0] * co + p[2] * si, gy + p[1], z - p[0] * si + p[2] * co];
    const p = pts.map(W), ax = p[1][0] - p[0][0], ay = p[1][1] - p[0][1], az = p[1][2] - p[0][2], bx = p[2][0] - p[0][0], by = p[2][1] - p[0][1], bz = p[2][2] - p[0][2];
    let nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx; const l = Math.hypot(nx, ny, nz) || 1;
    for (const i of [0, 1, 2, 0, 2, 3]) { pos.push(...p[i]); nor.push(nx / l, ny / l, nz / l); col.push(...c); }
  }
  const TIMBER = hex('#8a6a46'), STEEL = hex('#2c6a9a'), RED = hex('#d8392f'), YEL = hex('#e8b83a'), GRN = hex('#3f8a4a'), SAND = hex('#dcc48a'), DARK = hex('#2a2d33');
  const aabb = (x, z, hx, hz) => colliders.push({ x0: x - hx, x1: x + hx, z0: z - hz, z1: z + hz });
  const spots = [];

  /* ---- playground ---- */
  const pg = lakePoint(0.78, 1.72), toLake = Math.atan2(LC.z - pg.z, LC.x - pg.x);
  const yawPg = -toLake - Math.PI / 2 + Math.PI;                        // the equipment faces the lake path
  { const x = pg.x, z = pg.z;
    box(x, z, yawPg, 0, 0, 0.0, 15, 0.06, 12, hex('#9a5a4a'));          // soft rubber play surface
    for (const sx of [-5.5, -2.5]) { box(x, z, yawPg, sx - 1.5, -3, 0, 0.12, 2.6, 0.12, STEEL); box(x, z, yawPg, sx + 1.5, -3, 0, 0.12, 2.6, 0.12, STEEL); box(x, z, yawPg, sx, -3, 2.6, 3.3, 0.12, 0.12, STEEL); for (const k of [-0.5, 0.5]) { box(x, z, yawPg, sx + k, -3, 0.5, 0.03, 2.1, 0.03, DARK); box(x, z, yawPg, sx + k, -3, 0.45, 0.5, 0.06, 0.28, RED); } }   // two swing sets
    box(x, z, yawPg, 3.5, -2, 0, 3.2, 2.4, 3.2, YEL); slab(x, z, yawPg, [[2.2, 2.2, -0.4], [4.8, 2.2, -0.4], [4.8, 0.2, 3.6], [2.2, 0.2, 3.6]], RED);   // climbing house + slide
    box(x, z, yawPg, 3.5, -2, 2.4, 3.6, 0.5, 3.6, GRN);
    box(x, z, yawPg, -4, 3, 0, 4, 0.3, 4, TIMBER); box(x, z, yawPg, -4, 3, 0.3, 3.6, 0.06, 3.6, SAND);                              // sandpit
    for (const sx of [-6, 6]) box(x, z, yawPg, sx, 5.2, 0, 1.8, 0.8, 0.5, TIMBER);                                                 // benches
    aabb(x + 0, z, 7.2, 6); spots.push({ x, z: z + 1, tag: 'playground' }); }

  /* ---- picnic meadow ---- */
  [[2.78, 1.78], [3.0, 1.9], [3.22, 1.78]].forEach(([th, q], i) => {
    const p = lakePoint(th, q), yaw = rng() * 0.6, x = p.x, z = p.z;
    for (const [a, b] of [[-2, -1.3], [2, -1.3], [-2, 1.3], [2, 1.3]]) box(x, z, yaw, a, b, 0, 0.16, 2.5, 0.16, TIMBER);
    slab(x, z, yaw, [[-2.6, 2.5, 1.9], [2.6, 2.5, 1.9], [2.6, 3.1, -1.9], [-2.6, 3.1, -1.9]], i % 2 ? hex('#c46a3a') : hex('#4f8a5a'));
    box(x, z, yaw, 0, 0, 0.75, 2.4, 0.08, 1.0, TIMBER); for (const s of [-0.9, 0.9]) { box(x, z, yaw, 0, s * 1.0, 0.42, 2.4, 0.06, 0.4, TIMBER); }
    box(x, z, yaw, 0, 0, 0, 0.2, 0.75, 0.2, DARK); aabb(x, z, 2.2, 1.6); spots.push({ x, z: z + 2.4, tag: 'picnic' });
  });
  { const p = lakePoint(3.0, 1.55); box(p.x, p.z, 0, 0, 0, 0, 0.5, 1.0, 0.5, hex('#6a7d8f')); box(p.x, p.z, 0, 0, 0, 1.0, 0.6, 0.12, 0.6, DARK); aabb(p.x, p.z, 0.4, 0.4); }

  /* ---- flower beds along the ring path ---- */
  const FL = ['#e85a8a', '#f2c23a', '#a45ae8', '#f0f0f0', '#ff7a3a'].map(hex);
  for (let i = 0; i < 14; i++) {
    const th = i / 14 * TAU + 0.18, p = lakePoint(th, 1.56);
    if (parkKeepClear(p.x, p.z, -9) && false) continue;
    const ang = Math.atan2(p.z - LC.z, p.x - LC.x), yaw = -ang + Math.PI / 2;
    if (Math.hypot(p.x - pg.x, p.z - pg.z) < 12 || Math.hypot(p.x - lakePoint(3.0, 1.9).x, p.z - lakePoint(3.0, 1.9).z) < 12) continue;
    box(p.x, p.z, yaw, 0, 0, 0, 5.2, 0.28, 1.5, hex('#6a5a44'));
    box(p.x, p.z, yaw, 0, 0, 0.28, 4.8, 0.14, 1.1, hex('#3d7a38'));
    for (let k = 0; k < 9; k++) box(p.x, p.z, yaw, -2.0 + k * 0.5 + (rng() - 0.5) * 0.2, (rng() - 0.5) * 0.6, 0.38, 0.22, 0.22, 0.22, FL[(i + k) % FL.length]);
  }

  /* ---- kiosk beside the entrance ---- */
  const ke = lakePoint(-2.2, 1.78), kyaw = -(Math.atan2(LC.z - ke.z, LC.x - ke.x)) - Math.PI / 2 + Math.PI;
  { const x = ke.x, z = ke.z; box(x, z, kyaw, 0, 0, 0, 3.6, 2.4, 2.6, hex('#f2e8cc')); box(x, z, kyaw, 0, 0.4, 0, 3.8, 0.1, 2.8, hex('#d8392f')); slab(x, z, kyaw, [[-2.2, 2.35, 2.2], [2.2, 2.35, 2.2], [2.2, 2.75, -1.6], [-2.2, 2.75, -1.6]], hex('#d8392f')); box(x, z, kyaw, 0, 1.45, 0.9, 2.6, 0.9, 0.1, hex('#1b2530')); box(x, z, kyaw, 0, 1.55, 0.95, 2.8, 0.06, 0.4, TIMBER); aabb(x, z, 2.2, 1.7); spots.push({ x, z, tag: 'kiosk' }); }

  /* bake */
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  const m = new THREE.Mesh(g, mat); m.castShadow = true; m.receiveShadow = true; m.name = 'parkPlayMesh'; group.add(m);

  /* ---- extra lamps (shared lamp system) ---- */
  const lampSpots = [[pg.x - 8, pg.z - 7], [pg.x + 8, pg.z + 7], ...[2.9, 3.14].map(th => { const p = lakePoint(th, 1.7); return [p.x, p.z]; }), [ke.x + 4, ke.z + 3], ...[-0.3, 0.2, 1.9, -1.2, -2.8].map(th => { const p = lakePoint(th, 1.52); return [p.x, p.z]; })];
  const lampList = lampSpots.map(([x, z]) => ({ x, z, h: 5, k: 'plaza' }));
  const lamps = createStreetLights({ scene, lamps: lampList, terrainH, dirTo: l => Math.atan2(LC.z - l.z, LC.x - l.x) });
  void SPUR;
  return { group, colliders, setNight: n => lamps.setNight(n), spots, lamps };
}
