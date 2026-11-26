/* ==========================================================================
   parkstruct.js — everything built in the park: stone paths, entrance pergola + sign, benches,
   arched wooden bridge over the stream, two lake docks (one with a rowboat), hexagonal gazebo,
   lamp posts, and the picnic / bonfire area.
   Returns walk-collision boxes and floor queries (decks, bridge, steps) for controls.js.
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';
import { LC, WL, PARK_Y, RING_Q, SPUR, SPOTS, lakePoint, lakeQ, streamNearest } from './parkfield.js';
import { woodTexture, stoneTexture, rockTexture, signTexture } from './parktex.js';
import { clamp, TAU, mulberry32 } from './config.js';
import { mergeStaticMeshes } from './merge.js';

export function createParkStructures({ scene, terrainH }) {
  const group = new THREE.Group(); group.name = 'park'; scene.add(group);
  const colliders = [], floors = [];                    // floors: [{test(x,z)->y|null}]
  const rng = mulberry32(777);

  /* ---------- materials (patched so they get the same distance haze as everything else) ---------- */
  const std = o => patchTreeMaterial(new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.86, metalness: 0 }, o)), {});
  const woodMap = woodTexture(3), woodDark = woodTexture(11, [74, 50, 32]);
  const M = {
    wood: std({ map: woodMap }),
    woodD: std({ map: woodDark }),
    iron: std({ color: 0x1e2124, roughness: 0.55, metalness: 0.5 }),
    stone: std({ map: stoneTexture(4), roughness: 0.95 }),
    rock: std({ map: rockTexture(), roughness: 0.95 }),
    roof: std({ color: 0x3a3f46, roughness: 0.7 }),
    ember: std({ color: 0x1a1410, roughness: 1 }),
    log: std({ map: woodDark, color: 0xb59a80 }),
    lamp: new THREE.MeshStandardMaterial({ color: 0x2a2418, emissive: 0xffc070, emissiveIntensity: 0, roughness: 0.4 })
  };
  const path = (() => { const t = stoneTexture(8); t.repeat.set(1, 1); return std({ map: t, roughness: 0.92 }); })();

  /* ---------- small helpers ---------- */
  const add = (m, x, y, z, parent = group) => { m.position.set(x, y, z); m.castShadow = false; parent.add(m); return m; };
  const box = (w, h, d, mat, x, y, z, parent) => add(new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat), x, y, z, parent);
  const cyl = (rt, rb, h, seg, mat, x, y, z, parent) => add(new THREE.Mesh(new THREE.CylinderGeometry(rt, rb, h, seg), mat), x, y, z, parent);
  const AABB = (x, z, hx, hz) => colliders.push({ x0: x - hx, x1: x + hx, z0: z - hz, z1: z + hz });
  /* a rotated rectangle blocks its axis-aligned bounds; long thin things are chopped into small squares instead */
  function wall(x1, z1, x2, z2, r = 0.12) {
    const n = Math.max(1, Math.ceil(Math.hypot(x2 - x1, z2 - z1) / (r * 2)));
    for (let i = 0; i <= n; i++) AABB(x1 + (x2 - x1) * i / n, z1 + (z2 - z1) * i / n, r, r);
  }
  /* local frame for a thing at (x,z) rotated by yaw (rotation.y) */
  const toLocal = (x, z, cx, cz, yaw) => { const dx = x - cx, dz = z - cz, c = Math.cos(yaw), s = Math.sin(yaw); return { lx: dx * c - dz * s, lz: dx * s + dz * c }; };
  const outward = (p) => { const dx = p.x - LC.x, dz = p.z - LC.z, l = Math.hypot(dx, dz); return { x: dx / l, z: dz / l }; };

  /* ---------- stone paths ---------- */
  function ribbon(pts, halfW, lift = 0.03, tile = 2.6) {
    const pos = [], uv = [], idx = []; let s = 0;
    for (let i = 0; i < pts.length; i++) {
      const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      let tx = b.x - a.x, tz = b.z - a.z; const tl = Math.hypot(tx, tz) || 1; tx /= tl; tz /= tl;
      if (i > 0) s += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z);
      for (const k of [-1, 1]) { const x = pts[i].x - tz * halfW * k, z = pts[i].z + tx * halfW * k; pos.push(x, terrainH(x, z) + lift, z); uv.push(k < 0 ? 0 : 1, s / tile); }
      if (i > 0) { const o = (i - 1) * 2; idx.push(o, o + 1, o + 2, o + 1, o + 3, o + 2); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, path); m.receiveShadow = false; group.add(m); return m;
  }
  /* the ring path: broken where it meets the stream (that's where the bridge goes) */
  const runs = []; let cur = []; let gapSum = { x: 0, z: 0, n: 0 }, gapT = 0;
  for (let i = 0; i <= 480; i++) {
    const th = -Math.PI + i / 480 * TAU, p = lakePoint(th, RING_Q), d = streamNearest(p.x, p.z).d;
    if (d < 5.6) { if (cur.length) { runs.push(cur); cur = []; } gapSum.x += p.x; gapSum.z += p.z; gapSum.n++; gapT += th; } else cur.push(p);
  }
  if (cur.length) runs.push(cur);
  runs.forEach(r => r.length > 1 && ribbon(r, 1.35));
  const thB = gapT / Math.max(1, gapSum.n), bC = lakePoint(thB, RING_Q);
  { const a = lakePoint(thB - 0.04, RING_Q), b = lakePoint(thB + 0.04, RING_Q); var tanB = { x: b.x - a.x, z: b.z - a.z }; const l = Math.hypot(tanB.x, tanB.z); tanB.x /= l; tanB.z /= l; }
  { const pts = []; const n = 36; for (let i = 0; i <= n; i++) pts.push({ x: SPUR.a.x + (SPUR.b.x - SPUR.a.x) * i / n, z: SPUR.a.z + (SPUR.b.z - SPUR.a.z) * i / n }); ribbon(pts, 1.25); }
  { /* entrance plaza */
    const g = new THREE.CircleGeometry(3.6, 32); g.rotateX(-Math.PI / 2);
    const m = new THREE.Mesh(g, path); m.scale.set(1, 1, 1); m.position.set(SPUR.b.x, terrainH(SPUR.b.x, SPUR.b.z) + 0.035, SPUR.b.z); group.add(m);
    const uv = g.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * 2.8, uv.getY(i) * 2.8);
  }

  /* ---------- entrance pergola + sign ---------- */
  {
    const dir = { x: SPUR.b.x - SPUR.a.x, z: SPUR.b.z - SPUR.a.z }, dl = Math.hypot(dir.x, dir.z); dir.x /= dl; dir.z /= dl;
    const g = new THREE.Group(), yaw = Math.atan2(-dir.z, dir.x);          // local +x runs along the spur
    g.position.set(SPUR.b.x - dir.x * 0.5, terrainH(SPUR.b.x, SPUR.b.z), SPUR.b.z - dir.z * 0.5); g.rotation.y = yaw; group.add(g);
    for (const sx of [-1.4, 1.4]) for (const sz of [-2.0, 2.0]) {
      box(0.6, 1.3, 0.6, M.stone, sx, 0.65, sz, g); box(0.22, 2.2, 0.22, M.woodD, sx, 2.4, sz, g);
      const w = new THREE.Vector3(); const p = new THREE.Vector3(sx, 0, sz).applyAxisAngle(new THREE.Vector3(0, 1, 0), yaw); AABB(g.position.x + p.x, g.position.z + p.z, 0.34, 0.34);
    }
    for (const sx of [-1.4, 1.4]) box(0.2, 0.28, 4.8, M.woodD, sx, 3.58, 0, g);                          // side beams
    for (let i = 0; i < 9; i++) box(0.12, 0.2, 5.3, M.wood, -1.7 + i * 0.425, 3.8, 0, g);               // cross slats on top
    for (const sx of [-1.4, 1.4]) for (const sz of [-1.6, 1.6]) { const br = box(0.1, 0.1, 0.9, M.woodD, sx, 3.25, sz, g); br.rotation.x = sz > 0 ? 0.8 : -0.8; }   // braces
    /* sign board on two posts beside the gate */
    const signMat = new THREE.MeshStandardMaterial({ map: signTexture('LAKE PARK'), roughness: 0.8 });
    const sg = new THREE.Group(); sg.position.set(0, 0, 3.6); g.add(sg);
    box(0.14, 1.5, 0.14, M.woodD, -0.8, 0.75, 0, sg); box(0.14, 1.5, 0.14, M.woodD, 0.8, 0.75, 0, sg);
    const board = new THREE.Mesh(new THREE.BoxGeometry(1.9, 0.62, 0.1), [M.wood, M.wood, M.wood, M.wood, signMat, signMat]); add(board, 0, 1.15, 0, sg);
    { const p = new THREE.Vector3(0, 0, 3.6).applyAxisAngle(new THREE.Vector3(0, 1, 0), yaw); wall(g.position.x + p.x - dir.z * 0.8, g.position.z + p.z + dir.x * 0.8, g.position.x + p.x + dir.z * 0.8, g.position.z + p.z - dir.x * 0.8, 0.15); }
  }

  /* ---------- benches along the ring path, facing the water ---------- */
  function bench(x, z, faceX, faceZ, parent = group, y = null) {
    const yaw = Math.atan2(-faceZ, faceX) - Math.PI / 2 + Math.PI;           // local +z faces the water
    const g = new THREE.Group(); g.position.set(x, y === null ? terrainH(x, z) : y, z); g.rotation.y = Math.atan2(faceX, faceZ); parent.add(g);
    box(1.7, 0.06, 0.5, M.wood, 0, 0.47, 0, g);
    const back = box(1.7, 0.36, 0.05, M.wood, 0, 0.78, -0.22, g); back.rotation.x = -0.12;
    for (const sx of [-0.75, 0.75]) { box(0.07, 0.47, 0.5, M.iron, sx, 0.235, 0, g); box(0.07, 0.07, 0.5, M.iron, sx, 0.62, 0, g); box(0.06, 0.4, 0.06, M.iron, sx, 0.66, -0.22, g); }
    AABB(x, z, Math.abs(faceZ) > 0.7 ? 0.95 : 0.35, Math.abs(faceZ) > 0.7 ? 0.35 : 0.95);
    return g;
  }
  [-2.9, 3.05, 2.7, 1.9, 0.75, 0.15, -1.5, -1.1].forEach(th => {
    const p = lakePoint(th, RING_Q), o = outward(p), x = p.x + o.x * 2.0, z = p.z + o.z * 2.0;
    bench(x, z, -o.x, -o.z);
  });

  /* ---------- the arched bridge over the stream ---------- */
  const bridge = { x: bC.x, z: bC.z, yaw: Math.atan2(-tanB.z, tanB.x), half: 6.2, hw: 1.3, y0: 0, rise: 0.9 };
  {
    const g = new THREE.Group(); const L = bridge.half;
    const e1 = terrainH(bC.x - tanB.x * L, bC.z - tanB.z * L), e2 = terrainH(bC.x + tanB.x * L, bC.z + tanB.z * L);
    bridge.y0 = Math.max(e1, e2) + 0.12;
    g.position.set(bC.x, 0, bC.z); g.rotation.y = bridge.yaw; group.add(g);
    const yA = s => bridge.y0 + bridge.rise * (1 - (s / L) * (s / L));
    const slope = s => Math.atan(-2 * bridge.rise * s / (L * L));
    const n = Math.round(2 * L / 0.2);
    for (let i = 0; i < n; i++) {                                  // deck planks, following the arch
      const s = -L + (i + 0.5) * (2 * L / n), p = box(2 * L / n - 0.02, 0.07, 2.6, M.wood, s, yA(s), 0, g); p.rotation.z = slope(s);
    }
    for (const z of [-1.0, 0, 1.0]) for (let i = 0; i < 24; i++) {          // stringers under the deck
      const s = -L + (i + 0.5) * (2 * L / 24), b = box(2 * L / 24 + 0.05, 0.22, 0.14, M.woodD, s, yA(s) - 0.15, z, g); b.rotation.z = slope(s);
    }
    for (const z of [-1.3, 1.3]) {
      for (let i = 0; i <= 10; i++) { const s = -L + i * (2 * L / 10); box(0.12, 1.0, 0.12, M.woodD, s, yA(s) + 0.5, z, g); }
      for (let i = 0; i < 20; i++) {                                // handrail + mid rail follow the arch
        const s = -L + (i + 0.5) * (2 * L / 20), hr = box(2 * L / 20 + 0.06, 0.09, 0.16, M.wood, s, yA(s) + 1.0, z, g); hr.rotation.z = slope(s);
        const mr = box(2 * L / 20 + 0.06, 0.06, 0.06, M.woodD, s, yA(s) + 0.5, z, g); mr.rotation.z = slope(s);
      }
    }
    const c = Math.cos(bridge.yaw), sN = Math.sin(bridge.yaw);
    for (const zz of [-1.3, 1.3]) { const ax = bC.x + (-L) * tanB.x - tanB.z * zz * -1, az = bC.z + (-L) * tanB.z + tanB.x * zz * -1; wall(bC.x - tanB.x * (L - 0.6) + tanB.z * zz, bC.z - tanB.z * (L - 0.6) - tanB.x * zz, bC.x + tanB.x * (L - 0.6) + tanB.z * zz, bC.z + tanB.z * (L - 0.6) - tanB.x * zz, 0.12); }
    floors.push((x, z) => {
      const l = toLocal(x, z, bC.x, bC.z, bridge.yaw);
      return Math.abs(l.lz) < bridge.hw && Math.abs(l.lx) < L ? yA(l.lx) + 0.05 : null;
    });
  }

  /* ---------- docks ---------- */
  const DECK_Y = WL + 0.62;
  const boats = [];
  function dock(th, len, opts = {}) {
    const s = lakePoint(th, 1.18), o = outward(s), inx = -o.x, inz = -o.z;           // walk direction: toward the lake centre
    const g = new THREE.Group(); const yaw = Math.atan2(-inz, inx); g.position.set(s.x, 0, s.z); g.rotation.y = yaw; group.add(g);
    const w = opts.w || 2.1, n = Math.round(len / 0.24);
    for (let i = 0; i < n; i++) box(0.22, 0.07, w, M.wood, 0.12 + i * 0.24, DECK_Y, 0, g);
    for (const z of [-w / 2 + 0.15, w / 2 - 0.15]) box(len, 0.16, 0.14, M.woodD, len / 2, DECK_Y - 0.12, z, g);
    for (let x = 0.5; x <= len; x += 2.2) for (const z of [-w / 2 + 0.1, w / 2 - 0.1]) {          // piles down to the lake bed
      const wx = s.x + inx * x - inz * z * -1 * 0, p = new THREE.Vector3(x, 0, z).applyAxisAngle(new THREE.Vector3(0, 1, 0), yaw);
      const bed = terrainH(s.x + p.x, s.z + p.z), h = DECK_Y + 0.35 - bed;
      cyl(0.1, 0.1, h, 8, M.woodD, x, bed + h / 2 - 0.05, z, g);
      if (x % 1 < 1.1) box(0.08, 0.7, 0.08, M.woodD, x, DECK_Y + 0.4, z, g);                        // rail posts
    }
    for (const z of [-w / 2 + 0.1, w / 2 - 0.1]) box(len, 0.07, 0.07, M.wood, len / 2, DECK_Y + 0.75, z, g);   // hand rails
    floors.push((x, z) => { const l = toLocal(x, z, s.x, s.z, yaw); return l.lx > -0.2 && l.lx < len + 0.1 && Math.abs(l.lz) < w / 2 ? DECK_Y + 0.04 : null; });
    return { g, s, yaw, len, w, inx, inz, y: DECK_Y };
  }
  const d3 = dock(-1.95, 10.5);                                    // 3 · bridge & dock (north-west shore)
  const d6 = dock(2.35, 8.5);                                      // 6 · lake dock / viewing deck (south-west shore) with a T platform
  {
    const g = d6.g, len = d6.len, pw = 7.0, pd = 2.8;
    for (let i = 0; i < 12; i++) box(0.22, 0.07, pw, M.wood, len + i * 0.24, DECK_Y, 0, g);
    for (const z of [-pw / 2 + 0.3, pw / 2 - 0.3]) for (const x of [len + 0.4, len + pd - 0.3]) {
      const p = new THREE.Vector3(x, 0, z).applyAxisAngle(new THREE.Vector3(0, 1, 0), d6.yaw), bed = terrainH(d6.s.x + p.x, d6.s.z + p.z), h = DECK_Y + 0.4 - bed;
      cyl(0.11, 0.11, h, 8, M.woodD, x, bed + h / 2 - 0.05, z, g);
    }
    box(pd, 0.07, 0.07, M.wood, len + pd / 2, DECK_Y + 0.75, -pw / 2 + 0.1, g); box(pd, 0.07, 0.07, M.wood, len + pd / 2, DECK_Y + 0.75, pw / 2 - 0.1, g); box(0.07, 0.07, pw, M.wood, len + pd - 0.05, DECK_Y + 0.75, 0, g);
    floors.push((x, z) => { const l = toLocal(x, z, d6.s.x, d6.s.z, d6.yaw); return l.lx >= len && l.lx < len + pd + 0.1 && Math.abs(l.lz) < pw / 2 ? DECK_Y + 0.04 : null; });
    /* benches on the platform, and a rowboat tied up on one side */
    const bn = (lx, lz, face) => { const p = new THREE.Vector3(lx, 0, lz).applyAxisAngle(new THREE.Vector3(0, 1, 0), d6.yaw); bench(d6.s.x + p.x, d6.s.z + p.z, Math.cos(face + d6.yaw) * 0 + d6.inx * 1, d6.inz * 1, group, DECK_Y + 0.04); };
    bn(len + 0.7, -2.3, 0); bn(len + 0.7, 2.3, 0);
    boats.push(makeBoat(d6.s.x + new THREE.Vector3(len - 1.2, 0, 3.0).applyAxisAngle(new THREE.Vector3(0, 1, 0), d6.yaw).x, d6.s.z + new THREE.Vector3(len - 1.2, 0, 3.0).applyAxisAngle(new THREE.Vector3(0, 1, 0), d6.yaw).z, -d6.yaw + 0.0));
    const p = new THREE.Vector3(len + 3.2, 0, 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), d6.yaw);
  }
  /* second boat drifting by the north dock */
  {
    const p = new THREE.Vector3(7.5, 0, 2.3).applyAxisAngle(new THREE.Vector3(0, 1, 0), d3.yaw);
    boats.push(makeBoat(d3.s.x + p.x, d3.s.z + p.z, -d3.yaw + 0.25, 0xa14a2c));
  }
  function makeBoat(x, z, yaw, hull = 0x6e8aa0) {
    const g = new THREE.Group(); g.position.set(x, WL, z); g.rotation.y = yaw; g.userData.dynamic = true; group.add(g);
    const stations = 11, L = 3.4, prof = [];
    const pos = [], idx = [];
    for (let i = 0; i < stations; i++) {
      const t = i / (stations - 1) * 2 - 1, w = 0.62 * Math.pow(1 - Math.pow(Math.abs(t), 2.4), 0.55), lift = 0.28 * Math.pow(Math.abs(t), 2.2);
      const rows = [[-w, 0.38 + lift], [-w * 0.92, 0.12 + lift], [-w * 0.55, -0.05 + lift * 0.5], [0, -0.1 + lift * 0.3], [w * 0.55, -0.05 + lift * 0.5], [w * 0.92, 0.12 + lift], [w, 0.38 + lift]];
      rows.forEach(r => pos.push(t * L / 2, r[1], r[0]));
    }
    for (let i = 0; i < stations - 1; i++) for (let k = 0; k < 6; k++) { const a = i * 7 + k, b = a + 7; idx.push(a, b, a + 1, a + 1, b, b + 1); }
    const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setIndex(idx); geo.computeVertexNormals();
    const hm = std({ color: hull, roughness: 0.55, side: THREE.DoubleSide });
    g.add(new THREE.Mesh(geo, hm));
    const inner = std({ color: 0x8a6a46, side: THREE.DoubleSide }); const mi = new THREE.Mesh(geo, inner); mi.scale.set(0.96, 0.98, 0.9); mi.position.y = 0.03; g.add(mi);
    box(0.4, 0.05, 1.0, M.wood, -0.3, 0.28, 0, g); box(0.4, 0.05, 1.0, M.wood, 0.7, 0.28, 0, g);
    const o1 = cyl(0.025, 0.025, 1.8, 6, M.woodD, 0.1, 0.42, 0.95, g); o1.rotation.x = 1.35; const o2 = cyl(0.025, 0.025, 1.8, 6, M.woodD, 0.1, 0.42, -0.95, g); o2.rotation.x = -1.35;
    return { g, phase: rng() * 6, base: WL + 0.04 };
  }

  /* ---------- hexagonal gazebo (viewing deck) ---------- */
  {
    const c = SPOTS.gazebo, gy = terrainH(c.x, c.z), R = 3.3, lakeDir = Math.atan2(LC.z - c.z, LC.x - c.x);
    const g = new THREE.Group(); g.position.set(c.x, gy, c.z); group.add(g);
    const hex = new THREE.Mesh(new THREE.CylinderGeometry(R + 0.25, R + 0.3, 0.4, 6), M.wood); hex.rotation.y = -lakeDir; add(hex, 0, 0.2, 0, g);
    const base = new THREE.Mesh(new THREE.CylinderGeometry(R + 0.4, R + 0.55, 0.22, 6), M.stone); base.rotation.y = -lakeDir; add(base, 0, 0.11, 0, g);
    const verts = []; for (let i = 0; i < 6; i++) { const a = lakeDir + Math.PI / 6 + i * Math.PI / 3; verts.push({ x: Math.cos(a) * R, z: Math.sin(a) * R }); }
    verts.forEach((v, i) => {
      box(0.2, 2.6, 0.2, M.woodD, v.x, 0.4 + 1.3, v.z, g); AABB(c.x + v.x, c.z + v.z, 0.22, 0.22);
      const n = verts[(i + 1) % 6];
      if (i !== 5 && i !== 0 || false) { /* handled below */ }
    });
    /* the side facing the lake is the entrance: skip the rail between the two vertices nearest to it */
    let gap = -1, best = 9; verts.forEach((v, i) => { const n = verts[(i + 1) % 6], mx = (v.x + n.x) / 2, mz = (v.z + n.z) / 2, d = Math.hypot(mx - Math.cos(lakeDir) * R * 0.87, mz - Math.sin(lakeDir) * R * 0.87); if (d < best) { best = d; gap = i; } });
    verts.forEach((v, i) => {
      const n = verts[(i + 1) % 6], mx = (v.x + n.x) / 2, mz = (v.z + n.z) / 2, len = Math.hypot(n.x - v.x, n.z - v.z), ang = Math.atan2(-(n.z - v.z), n.x - v.x);
      if (i === gap) return;
      const top = box(len, 0.1, 0.1, M.wood, mx, 1.4, mz, g); top.rotation.y = ang;
      const low = box(len, 0.08, 0.08, M.woodD, mx, 0.75, mz, g); low.rotation.y = ang;
      for (let k = 1; k < 6; k++) { const px = v.x + (n.x - v.x) * k / 6, pz = v.z + (n.z - v.z) * k / 6; box(0.05, 0.85, 0.05, M.woodD, px, 0.95, pz, g); }
      wall(c.x + v.x, c.z + v.z, c.x + n.x, c.z + n.z, 0.14);
    });
    box(0.14, 0.14, 0.14, M.woodD, 0, 3.0, 0, g);
    /* roof: slate cone + an eave ring + finial */
    const roof = new THREE.Mesh(new THREE.ConeGeometry(R + 1.1, 1.9, 6, 1, true), new THREE.MeshStandardMaterial({ color: 0x353a41, roughness: 0.65, side: THREE.DoubleSide })); roof.rotation.y = -lakeDir; add(roof, 0, 3.55, 0, g);
    patchTreeMaterial(roof.material, {});
    cyl(0.04, 0.04, 0.7, 6, M.iron, 0, 4.7, 0, g);
    for (let i = 0; i < 6; i++) { const a = lakeDir + i * Math.PI / 3, rb = box(R + 0.9, 0.08, 0.1, M.woodD, Math.cos(a) * (R + 0.9) / 2, 3.0, Math.sin(a) * (R + 0.9) / 2, g); rb.rotation.y = -a; rb.rotation.z = 0.0; }
    /* benches inside */
    for (const k of [1, 2, 3, 4]) { const v = verts[k % 6], n = verts[(k + 1) % 6]; if (k % 6 === gap || (k % 6) === (gap + 0)) continue; }
    /* steps toward the lake */
    for (let i = 0; i < 2; i++) { const d = R + 0.7 + i * 0.4; box(1.8, 0.22 - i * 0.1, 0.4, M.stone, Math.cos(lakeDir) * d, 0.11 - i * 0.04, Math.sin(lakeDir) * d, g).rotation.y = -lakeDir + Math.PI / 2; }
    floors.push((x, z) => {
      const dx = x - c.x, dz = z - c.z, d = Math.hypot(dx, dz); if (d > R + 1.45) return null;
      if (d < R + 0.2) return gy + 0.42;
      return gy + 0.2;                                           // two shallow steps on the lake side
    });
    SPOTS.gazebo.floorY = gy + 0.42;
  }

  /* ---------- lamp posts (instanced) + glow ---------- */
  const lampSpots = [];
  for (let th = -3.0; th < 3.0; th += 0.44) { const p = lakePoint(th, RING_Q), d = streamNearest(p.x, p.z).d; if (d < 8) continue; const o = outward(p); lampSpots.push({ x: p.x + o.x * 1.9, z: p.z + o.z * 1.9 }); }
  for (let i = 1; i <= 3; i++) { const t = i / 4, x = SPUR.a.x + (SPUR.b.x - SPUR.a.x) * t, z = SPUR.a.z + (SPUR.b.z - SPUR.a.z) * t, nx = -(SPUR.b.z - SPUR.a.z), nz = SPUR.b.x - SPUR.a.x, nl = Math.hypot(nx, nz); lampSpots.push({ x: x + nx / nl * 1.9, z: z + nz / nl * 1.9 }); }
  lampSpots.push({ x: bC.x + tanB.z * 2.2 + tanB.x * 7.6, z: bC.z - tanB.x * 2.2 + tanB.z * 7.6 });
  const nL = lampSpots.length, m4 = new THREE.Matrix4();
  const poles = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.035, 0.05, 3.1, 8), M.iron, nL);
  const heads = new THREE.InstancedMesh(new THREE.BoxGeometry(0.26, 0.38, 0.26), M.lamp, nL);
  const caps = new THREE.InstancedMesh(new THREE.ConeGeometry(0.24, 0.2, 4), M.iron, nL);
  const glowPos = new Float32Array(nL * 3);
  lampSpots.forEach((l, i) => {
    const y = terrainH(l.x, l.z);
    m4.makeTranslation(l.x, y + 1.55, l.z); poles.setMatrixAt(i, m4);
    m4.makeTranslation(l.x, y + 3.3, l.z); heads.setMatrixAt(i, m4);
    m4.makeRotationY(Math.PI / 4).setPosition(l.x, y + 3.58, l.z); caps.setMatrixAt(i, m4);
    glowPos.set([l.x, y + 3.3, l.z], i * 3); AABB(l.x, l.z, 0.12, 0.12);
  });
  [poles, heads, caps].forEach(m => { m.frustumCulled = false; group.add(m); });
  const glowTex = (() => { const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'); const gr = g.createRadialGradient(32, 32, 0, 32, 32, 32); gr.addColorStop(0, 'rgba(255,214,140,1)'); gr.addColorStop(0.25, 'rgba(255,180,90,0.55)'); gr.addColorStop(1, 'rgba(255,150,60,0)'); g.fillStyle = gr; g.fillRect(0, 0, 64, 64); return new THREE.CanvasTexture(c); })();
  const glowGeo = new THREE.BufferGeometry(); glowGeo.setAttribute('position', new THREE.BufferAttribute(glowPos, 3));
  const glow = new THREE.Points(glowGeo, new THREE.PointsMaterial({ map: glowTex, size: 2.6, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0, sizeAttenuation: true }));
  glow.frustumCulled = false; group.add(glow);

  /* ---------- picnic / bonfire area ---------- */
  const fire = { x: SPOTS.bonfire.x, z: SPOTS.bonfire.z, y: terrainH(SPOTS.bonfire.x, SPOTS.bonfire.z) };
  const flames = [], embers = {};
  {
    const g = new THREE.Group(); g.position.set(fire.x, fire.y, fire.z); group.add(g);
    const plaza = new THREE.Mesh(new THREE.CircleGeometry(5.4, 36), path); plaza.rotation.x = -Math.PI / 2; plaza.position.y = 0.03; g.add(plaza);
    { const uv = plaza.geometry.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * 4.2, uv.getY(i) * 4.2); }
    for (let i = 0; i < 11; i++) { const a = i / 11 * TAU, st = new THREE.Mesh(new THREE.DodecahedronGeometry(0.26, 0), M.rock); st.scale.set(1.2, 0.8, 1); add(st, Math.cos(a) * 0.95, 0.18, Math.sin(a) * 0.95, g); st.rotation.y = a; }
    box(0.1, 0.02, 0.1, M.ember, 0, 0.03, 0, g);
    for (let i = 0; i < 4; i++) { const l = cyl(0.07, 0.08, 1.2, 7, M.ember, 0, 0.22, 0, g); l.rotation.z = Math.PI / 2 - 0.25; l.rotation.y = i * Math.PI / 4 + 0.3; l.position.set(0, 0.2 + (i % 2) * 0.08, 0); }
    /* log seats on a ring, and tree stumps */
    for (let i = 0; i < 5; i++) {
      const a = i / 5 * TAU + 0.4, r = 3.3, x = Math.cos(a) * r, z = Math.sin(a) * r;
      const lg = cyl(0.23, 0.23, 1.9, 10, M.log, x, 0.23, z, g); lg.rotation.z = Math.PI / 2; lg.rotation.y = -a + Math.PI / 2 + 0; lg.rotation.order = 'YXZ';
      lg.rotation.set(0, -a + Math.PI / 2, 0); lg.rotation.z = 0; lg.rotation.x = 0; lg.quaternion.setFromEuler(new THREE.Euler(0, -a - Math.PI / 2, Math.PI / 2, 'YXZ'));
      wall(fire.x + x - Math.sin(a) * 0.9 * -1 * 0 + Math.sin(a) * 0.85, fire.z + z - Math.cos(a) * 0.85, fire.x + x - Math.sin(a) * 0.85, fire.z + z + Math.cos(a) * 0.85, 0.25);
    }
    /* flames: a few crossed sprites with an animated, additive canvas flame */
    const fc = document.createElement('canvas'); fc.width = 64; fc.height = 128; const fx = fc.getContext('2d');
    const fg = fx.createRadialGradient(32, 90, 2, 32, 80, 52); fg.addColorStop(0, 'rgba(255,250,200,1)'); fg.addColorStop(0.3, 'rgba(255,190,70,0.95)'); fg.addColorStop(0.65, 'rgba(255,100,20,0.55)'); fg.addColorStop(1, 'rgba(200,40,0,0)');
    fx.fillStyle = fg; fx.beginPath(); fx.moveTo(32, 4); fx.bezierCurveTo(56, 50, 62, 90, 32, 124); fx.bezierCurveTo(2, 90, 8, 50, 32, 4); fx.fill();
    const ft = new THREE.CanvasTexture(fc);
    for (let i = 0; i < 6; i++) {
      const m = new THREE.Mesh(new THREE.PlaneGeometry(0.75, 1.5), new THREE.MeshBasicMaterial({ map: ft, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, fog: false }));
      m.position.set(0, 0.7, 0); m.rotation.y = i * Math.PI / 3; m.userData.keep = true; g.add(m); flames.push({ m, ph: rng() * 6, sp: 5 + rng() * 4 });
    }
    const light = new THREE.PointLight(0xff8a3a, 0, 24, 1.6); light.position.set(0, 1.1, 0); g.add(light); embers.light = light;
    const N = 40, ep = new Float32Array(N * 3), eg = new THREE.BufferGeometry(); eg.setAttribute('position', new THREE.BufferAttribute(ep, 3));
    const em = new THREE.Points(eg, new THREE.PointsMaterial({ color: 0xffa040, size: 0.07, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false }));
    em.frustumCulled = false; g.add(em); Object.assign(embers, { pts: em, pos: ep, N, age: new Float32Array(N).map(() => rng() * 2) });
    AABB(fire.x, fire.z, 1.0, 1.0);
  }

  /* ---------- queries + per-frame ---------- */
  function floorAt(x, z) { for (const f of floors) { const y = f(x, z); if (y !== null) return y; } return null; }
  const night = { n: 0 };
  function setNight(n) {
    night.n = n; M.lamp.emissiveIntensity = 2.4 * n; glow.material.opacity = 0.9 * n;
  }
  function update(t, dt) {
    for (const b of boats) { const k = t * 0.9 + b.phase; b.g.position.y = b.base + Math.sin(k) * 0.025; b.g.rotation.z = Math.sin(k * 0.8) * 0.02; b.g.rotation.x = Math.sin(k * 0.6 + 1) * 0.012; }
    const fl = 0.8 + 0.2 * Math.sin(t * 11) * Math.sin(t * 7.3 + 1);
    flames.forEach(f => { const s = 0.85 + 0.35 * Math.sin(t * f.sp + f.ph) * Math.sin(t * 3.1 + f.ph * 2); f.m.scale.set(0.9 + 0.2 * Math.sin(t * f.sp * 0.7 + f.ph), s, 1); f.m.position.y = 0.55 + 0.12 * s; });
    embers.light.intensity = (0.8 + 2.2 * night.n) * fl * 1.8;
    const e = embers; for (let i = 0; i < e.N; i++) {
      e.age[i] += dt * (0.6 + (i % 5) * 0.12); if (e.age[i] > 2.2) { e.age[i] = 0; e.pos[i * 3] = (Math.random() - 0.5) * 0.5; e.pos[i * 3 + 1] = 0.5; e.pos[i * 3 + 2] = (Math.random() - 0.5) * 0.5; }
      e.pos[i * 3] += Math.sin(t * 2 + i) * dt * 0.25; e.pos[i * 3 + 1] += dt * (0.7 + (i % 4) * 0.25); e.pos[i * 3 + 2] += Math.cos(t * 1.7 + i) * dt * 0.25;
    }
    e.pts.geometry.attributes.position.needsUpdate = true;
  }
  /* bake the ~1500 small static meshes into a handful of draw calls (boats, flames and the sign board stay separate) */
  mergeStaticMeshes(group);
  const deckAt = (x, z) => floorAt(x, z) !== null;                       // docks, bridge, gazebo floor: feet stay dry there
  return { group, colliders, floorAt, deckAt, setNight, update, bridge, fire, lampSpots, docks: [d3, d6], boats };
}
