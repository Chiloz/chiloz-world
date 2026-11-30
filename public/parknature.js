/* ==========================================================================
   parknature.js — the living side of the park (what the illustration shows around the lake):
     boulders      mossy rocks along the shore, flanking the waterfall and in the stream (instanced, big ones block you)
     lily pads     floating clusters in the shallows, a few with white / pink blooms
     reeds         cattail + reed clumps on the shore and stream banks, swaying in the wind
     shrubs        flowering bushes (purple, violet, pink, white, yellow) in beds along the stone path, gazebo and spur
     ducks         a few white ducks paddling slowly around the lake
   createParkNature({ scene, terrainH, docks, bridge }) -> { group, colliders, update(t, dt) }
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';
import { LC, LAKE, WL, RING_Q, SPUR, discs, STREAM, lakePoint, lakeQ, streamNearest, streamPointAt, waterY } from './parkfield.js';
import { roadNearestBase } from './layout.js';
import { rockTexture, lilyTexture, reedTexture } from './parktex.js';
import { mergeGeometries } from './merge.js';
import { mulberry32, TAU, clamp, smooth } from './config.js';

const lin = (r, g, b) => new THREE.Color(r, g, b).convertSRGBToLinear();
const distSeg = (x, z, ax, az, bx, bz) => {
  const dx = bx - ax, dz = bz - az, t = clamp(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1), 0, 1);
  return Math.hypot(x - ax - dx * t, z - az - dz * t);
};

export function createParkNature({ scene, terrainH, docks = [], bridge = null }) {
  const group = new THREE.Group(); group.name = 'parkNature'; scene.add(group);
  const rng = mulberry32(90210), colliders = [];
  const lam = (o, p = {}) => patchTreeMaterial(new THREE.MeshLambertMaterial(o), p);
  const std = (o, p = {}) => patchTreeMaterial(new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.92, metalness: 0 }, o)), p);

  const nearDock = (x, z, m) => docks.some(d => distSeg(x, z, d.s.x, d.s.z, d.s.x + d.inx * (d.len + 3.2), d.s.z + d.inz * (d.len + 3.2)) < m + d.w);
  const nearBridge = (x, z, m) => bridge && Math.hypot(x - bridge.x, z - bridge.z) < m;
  const mouth = streamPointAt(0);
  const m4 = new THREE.Matrix4(), qt = new THREE.Quaternion(), eu = new THREE.Euler(), v3 = new THREE.Vector3(), sc = new THREE.Vector3();

  /* ======================================================================== boulders */
  const VARIANTS = 6, rockSets = Array.from({ length: VARIANTS }, () => []);
  function rockGeometry(seed, detail) {
    const r = mulberry32(seed), g = new THREE.IcosahedronGeometry(1, detail), p = g.attributes.position;
    const ph = [r() * 6, r() * 6, r() * 6, r() * 6], sx = 0.95 + r() * 0.5, sy = 0.55 + r() * 0.3, sz = 0.95 + r() * 0.5;
    for (let i = 0; i < p.count; i++) {
      const x = p.getX(i), y = p.getY(i), z = p.getZ(i);
      const d = 1 + 0.20 * Math.sin(x * 2.3 + ph[0]) * Math.cos(z * 2.1 + ph[1]) + 0.12 * Math.sin(y * 4.1 + x * 3.3 + ph[2]) + 0.05 * Math.sin(x * 9 + z * 8 + ph[3]);
      let yy = y * sy; const fl = -0.35 * sy; if (yy < fl) yy = fl + (yy - fl) * 0.12;       // flat-ish underside
      p.setXYZ(i, x * d * sx, yy * d, z * d * sz);
    }
    g.computeVertexNormals();
    const n = g.attributes.normal, col = new Float32Array(p.count * 3), moss = new THREE.Color(0.62, 0.7, 0.4);
    for (let i = 0; i < p.count; i++) {
      const up = smooth(0.35, 0.85, n.getY(i)), v = 0.82 + 0.28 * Math.sin(p.getX(i) * 7 + p.getZ(i) * 5 + seed);
      const c = new THREE.Color(v * 0.72, v * 0.66, v * 0.56).lerp(moss, up * 0.55);
      col.set([c.r, c.g, c.b], i * 3);
    }
    g.setAttribute('color', new THREE.BufferAttribute(col, 3));
    return g;
  }
  function addRock(x, z, s, opt = {}) {
    if (roadNearestBase(x, z) < 3.2 + s) return;                       // never on a road or bridge
    const set = rockSets[(rng() * VARIANTS) | 0], y = terrainH(x, z) + s * (opt.lift === undefined ? 0.12 : opt.lift);
    set.push({ x, y, z, s, yaw: rng() * TAU, tilt: (rng() - 0.5) * 0.35, sq: 0.8 + rng() * 0.45 });
    if (s > 0.42) { const h = s * 0.78; colliders.push({ x0: x - h, x1: x + h, z0: z - h, z1: z + h }); }
  }
  /* shore: little clusters of stones at the waterline and in the shallows */
  for (let c = 0, made = 0; c < 400 && made < 20; c++) {
    const th = (rng() - 0.5) * TAU, q = 0.93 + rng() * 0.09, p = lakePoint(th, q);
    if (nearDock(p.x, p.z, 4) || Math.hypot(p.x - mouth.x, p.z - mouth.z) < 9) continue;
    made++;
    for (let k = 0, n = 2 + ((rng() * 4) | 0); k < n; k++) {
      const a = rng() * TAU, r = rng() * 2.2, s = 0.25 + Math.pow(rng(), 1.6) * 0.75;
      addRock(p.x + Math.cos(a) * r, p.z + Math.sin(a) * r, s);
    }
  }
  /* the cascade: boulders heaped on both banks, a few right at the lips of the two little falls, and a ring round the plunge pool */
  for (let L = 0.5; L < 14; L += 1.5) {
    const a = streamPointAt(L - 0.5), b = streamPointAt(L + 0.5), tx = b.x - a.x, tz = b.z - a.z, tl = Math.hypot(tx, tz) || 1, nx = -tz / tl, nz = tx / tl, c = streamPointAt(L);
    const hw = STREAM.halfW * (1 + 0.55 * (1 - smooth(0, 14, L))) * 0.78;
    for (const side of [-1, 1]) {
      const off = hw + 0.5 + rng() * 1.3, s = (L < 7 ? 0.45 : 0.3) + rng() * 0.45;
      addRock(c.x + nx * off * side, c.z + nz * off * side, s, { lift: 0.0 });
      if (L < 7 && rng() < 0.5) addRock(c.x + nx * (off + 1.0 + rng()) * side, c.z + nz * (off + 1.0 + rng()) * side, 0.3 + rng() * 0.45);
    }
  }
  for (const L of [1.9, 3.7]) {                                           // stones breaking the falls
    const c = streamPointAt(L), a = streamPointAt(L - 0.5), b = streamPointAt(L + 0.5), tx = b.x - a.x, tz = b.z - a.z, tl = Math.hypot(tx, tz) || 1;
    for (const side of [-0.9, 0.2, 1.1]) addRock(c.x - tz / tl * side, c.z + tx / tl * side, 0.22 + rng() * 0.25, { lift: 0.0 });
  }
  for (let i = 0; i < 9; i++) { const a = -0.6 + i * 0.5 + rng() * 0.3, r = 4.5 + rng() * 2.6; addRock(mouth.x + Math.cos(a + 2.4) * r, mouth.z + Math.sin(a + 2.4) * r, 0.25 + rng() * 0.4, { lift: 0.04 }); }
  /* scattered along the stream and by the bridge */
  for (let L = 18; L < 300; L += 7 + rng() * 14) {
    const c = streamPointAt(L), a = streamPointAt(L - 0.5), b = streamPointAt(L + 0.5), tx = b.x - a.x, tz = b.z - a.z, tl = Math.hypot(tx, tz) || 1, side = rng() < 0.5 ? -1 : 1, off = 1.7 + rng() * 1.8;
    if (nearBridge(c.x, c.z, 9)) continue;
    addRock(c.x - tz / tl * off * side, c.z + tx / tl * off * side, 0.25 + rng() * 0.55, { lift: 0.0 });
  }
  const rockMat = std({ map: rockTexture(), vertexColors: true, roughness: 0.95, emissive: 0x0e0c0a });
  rockSets.forEach((set, i) => {
    if (!set.length) return;
    const mesh = new THREE.InstancedMesh(rockGeometry(31 + i * 17, i % 2 ? 2 : 1), rockMat, set.length);
    set.forEach((r, k) => { eu.set(r.tilt, r.yaw, -r.tilt * 0.6); qt.setFromEuler(eu); v3.set(r.x, r.y, r.z); sc.set(r.s, r.s * r.sq, r.s); m4.compose(v3, qt, sc); mesh.setMatrixAt(k, m4); });
    mesh.instanceMatrix.needsUpdate = true; mesh.castShadow = true; mesh.receiveShadow = true; mesh.frustumCulled = false; group.add(mesh);
  });

  /* ======================================================================== lily pads */
  {
    const pads = [], blooms = [];
    for (let c = 0, made = 0; c < 300 && made < 9; c++) {
      const th = (rng() - 0.5) * TAU, q = 0.62 + rng() * 0.26, p = lakePoint(th, q);
      if (nearDock(p.x, p.z, 4.5) || Math.hypot(p.x - mouth.x, p.z - mouth.z) < 16) continue;
      made++;
      const n = 10 + ((rng() * 10) | 0), spread = 1.6 + rng() * 1.8;
      for (let k = 0; k < n; k++) {
        const a = rng() * TAU, r = Math.sqrt(rng()) * spread, x = p.x + Math.cos(a) * r, z = p.z + Math.sin(a) * r;
        if (WL - terrainH(x, z) < 0.2 || lakeQ(x, z) > 0.93 || nearDock(x, z, 3.2)) continue;
        const s = 0.34 + rng() * 0.3; pads.push({ x, z, s, yaw: rng() * TAU });
        if (rng() < 0.16) blooms.push({ x: x + (rng() - 0.5) * 0.1, z: z + (rng() - 0.5) * 0.1, s: 0.8 + rng() * 0.5, pink: rng() < 0.45 });
      }
    }
    const padGeo = new THREE.PlaneGeometry(1, 1); padGeo.rotateX(-Math.PI / 2);
    const mesh = new THREE.InstancedMesh(padGeo, lam({ map: lilyTexture(), alphaTest: 0.5, side: THREE.DoubleSide }), Math.max(1, pads.length));
    pads.forEach((r, k) => { eu.set(0, r.yaw, 0); qt.setFromEuler(eu); v3.set(r.x, WL + 0.018, r.z); sc.set(r.s, 1, r.s); m4.compose(v3, qt, sc); mesh.setMatrixAt(k, m4); });
    mesh.count = pads.length; mesh.instanceMatrix.needsUpdate = true; mesh.frustumCulled = false; mesh.receiveShadow = true; group.add(mesh);
    if (blooms.length) {
      const fg = new THREE.ConeGeometry(0.1, 0.13, 9, 1, true); fg.translate(0, 0.065, 0);
      const fm = new THREE.InstancedMesh(fg, lam({ color: 0xffffff, side: THREE.DoubleSide }), blooms.length);
      blooms.forEach((b, k) => { v3.set(b.x, WL + 0.02, b.z); sc.set(b.s, b.s, b.s); qt.identity(); m4.compose(v3, qt, sc); fm.setMatrixAt(k, m4); fm.setColorAt(k, b.pink ? lin(1, 0.62, 0.78) : lin(1, 0.97, 0.93)); });
      fm.instanceMatrix.needsUpdate = true; fm.instanceColor.needsUpdate = true; fm.frustumCulled = false; group.add(fm);
    }
  }

  /* ======================================================================== reeds / cattails */
  {
    const geos = [], quad = new THREE.PlaneGeometry(1, 1); quad.translate(0, 0.5, 0);
    const clump = (x, z, big) => {
      const n = 5 + ((rng() * 5) | 0);
      for (let k = 0; k < n; k++) {
        const h = (0.9 + rng() * 0.9) * big, w = h * 0.55, a = rng() * Math.PI, ox = (rng() - 0.5) * 0.9, oz = (rng() - 0.5) * 0.9, px = x + ox, pz = z + oz;
        const g = quad.clone(); g.scale(w, h, 1); g.rotateY(a); g.translate(px, terrainH(px, pz) - 0.05, pz); geos.push(g);
      }
    };
    for (let c = 0, made = 0; c < 500 && made < 26; c++) {                      // lake shore, partly in the shallows
      const th = (rng() - 0.5) * TAU, q = 0.97 + rng() * 0.08, p = lakePoint(th, q);
      if (nearDock(p.x, p.z, 5) || Math.hypot(p.x - mouth.x, p.z - mouth.z) < 7) continue;
      made++; clump(p.x, p.z, 1);
    }
    for (let L = 12; L < 260; L += 5 + rng() * 9) {                              // stream banks
      const c = streamPointAt(L), a = streamPointAt(L - 0.5), b = streamPointAt(L + 0.5), tx = b.x - a.x, tz = b.z - a.z, tl = Math.hypot(tx, tz) || 1, side = rng() < 0.5 ? -1 : 1, off = 2.1 + rng() * 1.1;
      if (nearBridge(c.x, c.z, 9)) continue;
      clump(c.x - tz / tl * off * side, c.z + tx / tl * off * side, 1.05);
    }
    for (let k = 0; k < 7; k++) { const a = rng() * TAU, r = 5 + rng() * 3; clump(mouth.x + Math.cos(a) * r, mouth.z + Math.sin(a) * r, 0.9); }
    const mat = lam({ map: reedTexture(), alphaTest: 0.45, side: THREE.DoubleSide, color: 0xffe9a0, emissive: 0x1c2410 });
    const patched = mat.onBeforeCompile;
    mat.onBeforeCompile = shader => {                                            // reeds lean with the wind: the tips move, the roots stay put
      patched(shader);
      shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', `#include <begin_vertex>
        { float k_ = uv.y * uv.y, ph_ = uTime*1.6 + position.x*0.8 + position.z*0.65;
          transformed.xz += (uWind * (0.04 + 0.05*sin(ph_)) * (0.5 + uWindStrength) + vec2(cos(ph_*1.3), sin(ph_*1.1)) * 0.02) * k_ * 1.6; }`);
    };
    mat.customProgramCacheKey = () => 'reeds';
    const mesh = new THREE.Mesh(mergeGeometries(geos), mat); mesh.frustumCulled = false; mesh.receiveShadow = true; group.add(mesh);
  }

  /* ======================================================================== flowering shrubs */
  {
    const r = mulberry32(1337), PAL = [
      lin(0.62, 0.30, 0.88), lin(0.48, 0.34, 0.92), lin(0.92, 0.46, 0.72), lin(0.97, 0.96, 0.93), lin(1, 0.84, 0.22), lin(1, 0.52, 0.2), lin(0.78, 0.4, 0.95)
    ], W = [0.26, 0.18, 0.16, 0.1, 0.1, 0.06, 0.14];
    const spots = [];
    const ok = (x, z) => {
      const q = lakeQ(x, z);
      if (q < 1.24 || Math.abs(q - RING_Q) < 0.083) return false;
      if (distSeg(x, z, SPUR.a.x, SPUR.a.z, SPUR.b.x, SPUR.b.z) < 2.9 || Math.hypot(x - SPUR.b.x, z - SPUR.b.z) < 4.8) return false;
      if (discs.some(d => Math.hypot(x - d.x, z - d.z) < d.r + 0.6)) return false;
      if (streamNearest(x, z).d < 5 || nearBridge(x, z, 9) || nearDock(x, z, 3.5)) return false;
      return true;
    };
    const pick = bed => { let t = ((Math.sin(bed * 12.9898) * 43758.5453) % 1 + 1) % 1 * 0.999, i = 0; while (i < W.length - 1 && t > W[i]) { t -= W[i]; i++; } return i; };
    const push = (x, z, bed, s) => { if (ok(x, z)) spots.push({ x, z, s, col: r() < 0.14 ? -1 : pick(bed), yaw: r() * TAU }); };
    for (let th = -Math.PI; th < Math.PI; th += 0.06 + r() * 0.03) {          // beds hugging the stone ring path
      const p = lakePoint(th, RING_Q), dx = p.x - LC.x, dz = p.z - LC.z, l = Math.hypot(dx, dz), ox = dx / l, oz = dz / l, bed = Math.floor(th / 0.42);
      const out = 3.2 + r() * 2.4; push(p.x + ox * out, p.z + oz * out, bed, 0.75 + r() * 0.7);
      if (r() < 0.55) { const o2 = 3.0 + r() * 1.3; push(p.x - ox * o2, p.z - oz * o2, bed + 40, 0.65 + r() * 0.55); }
    }
    for (let i = 0; i < 24; i++) {                                              // along the spur to the entrance
      const t = (i + 1) / 25, x = SPUR.a.x + (SPUR.b.x - SPUR.a.x) * t, z = SPUR.a.z + (SPUR.b.z - SPUR.a.z) * t, nx = -(SPUR.b.z - SPUR.a.z), nz = SPUR.b.x - SPUR.a.x, nl = Math.hypot(nx, nz), side = i % 2 ? 1 : -1;
      push(x + nx / nl * side * (3.4 + r() * 1.6), z + nz / nl * side * (3.4 + r() * 1.6), 90 + Math.floor(i / 3), 0.8 + r() * 0.6);
    }
    for (const d of [discs[0], discs[1], discs[2]]) for (let k = 0; k < 9; k++) { const a = k / 9 * TAU + r() * 0.4, rr = d.r + 1.6 + r() * 1.6; push(d.x + Math.cos(a) * rr, d.z + Math.sin(a) * rr, 120 + k + discs.indexOf(d) * 3, 0.7 + r() * 0.6); }
    for (let k = 0; k < 14; k++) { const a = r() * TAU, rr = 7 + r() * 5; const x = mouth.x + Math.cos(a) * rr, z = mouth.z + Math.sin(a) * rr; if (Math.hypot(x - mouth.x, z - mouth.z) > 0 && lakeQ(x, z) > 1.24 && streamNearest(x, z).d > 5) spots.push({ x, z, s: 0.8 + r() * 0.6, col: pick(200 + k), yaw: r() * TAU }); }

    /* foliage: six lumpy spheres, green, darker at the bottom; blossoms: dots scattered over the top */
    const fol = [], blo = [];
    for (let i = 0; i < 6; i++) {
      const g = new THREE.IcosahedronGeometry(1, 1), p = g.attributes.position, rad = 0.34 + r() * 0.2, cx = (r() - 0.5) * 0.7, cz = (r() - 0.5) * 0.7, cy = 0.26 + r() * 0.2;
      const base = lin(0.34 + r() * 0.12, 0.55 + r() * 0.14, 0.1 + r() * 0.06), col = new Float32Array(p.count * 3);
      for (let k = 0; k < p.count; k++) {
        const x = p.getX(k), y = p.getY(k), z = p.getZ(k), d = 1 + 0.12 * Math.sin(x * 5 + i) * Math.sin(z * 4 + y * 3);
        p.setXYZ(k, cx + x * rad * d * 1.1, cy + y * rad * d * 0.85, cz + z * rad * d * 1.1);
        const sh = 0.55 + 0.45 * smooth(-0.9, 0.8, y); col.set([base.r * sh, base.g * sh, base.b * sh], k * 3);
      }
      g.setAttribute('color', new THREE.BufferAttribute(col, 3)); g.computeVertexNormals(); fol.push(g);
    }
    for (let i = 0; i < 30; i++) {
      const g = new THREE.IcosahedronGeometry(0.075 + r() * 0.035, 0), a = r() * TAU, e = 0.25 + r() * 1.05, R = 0.55 + r() * 0.12;
      g.translate(Math.cos(a) * Math.cos(e) * R * 1.15, 0.28 + Math.sin(e) * R * 0.78, Math.sin(a) * Math.cos(e) * R * 1.15); blo.push(g);
    }
    const foliage = new THREE.InstancedMesh(mergeGeometries(fol, true), lam({ vertexColors: true, emissive: 0x16240a }), spots.length);
    const blossom = new THREE.InstancedMesh(mergeGeometries(blo), lam({ color: 0xffffff, emissive: 0x2a2030 }), spots.length);
    const green = new THREE.Color(), none = new THREE.Color(0, 0, 0);
    spots.forEach((s, k) => {
      eu.set(0, s.yaw, 0); qt.setFromEuler(eu); v3.set(s.x, terrainH(s.x, s.z) - 0.04, s.z); sc.set(s.s, s.s * (0.85 + r() * 0.3), s.s); m4.compose(v3, qt, sc);
      foliage.setMatrixAt(k, m4); blossom.setMatrixAt(k, m4);
      const j = 0.85 + r() * 0.3; foliage.setColorAt(k, green.setRGB(j, j, j));
      if (s.col < 0) { sc.set(0, 0, 0); m4.compose(v3, qt, sc); blossom.setMatrixAt(k, m4); blossom.setColorAt(k, none); }
      else blossom.setColorAt(k, PAL[s.col].clone().multiplyScalar(0.9 + r() * 0.2));
    });
    [foliage, blossom].forEach(m => { m.instanceMatrix.needsUpdate = true; if (m.instanceColor) m.instanceColor.needsUpdate = true; m.frustumCulled = false; m.castShadow = m === foliage; m.receiveShadow = true; group.add(m); });
    group.userData.shrubCount = spots.length;
  }

  /* ======================================================================== ducks */
  const ducks = [];
  {
    const white = lin(0.93, 0.93, 0.9), grey = lin(0.7, 0.72, 0.74), orange = lin(0.95, 0.52, 0.12), dark = lin(0.05, 0.05, 0.05);
    const part = (g, c, sx = 1, sy = 1, sz = 1, x = 0, y = 0, z = 0, rz = 0) => {
      g = g.index ? g.toNonIndexed() : g; g.scale(sx, sy, sz); if (rz) g.rotateZ(rz); g.translate(x, y, z);
      const n = g.attributes.position.count, col = new Float32Array(n * 3); for (let i = 0; i < n; i++) col.set([c.r, c.g, c.b], i * 3);
      g.setAttribute('color', new THREE.BufferAttribute(col, 3)); return g;
    };
    const parts = [
      part(new THREE.SphereGeometry(0.2, 12, 9), white, 1.5, 0.78, 0.92, 0, 0.1, 0),
      part(new THREE.SphereGeometry(0.15, 10, 8), white, 1.1, 0.9, 0.9, 0.18, 0.2, 0),
      part(new THREE.ConeGeometry(0.1, 0.24, 7), white, 1, 1, 0.8, -0.38, 0.2, 0, Math.PI / 2 - 0.5),
      part(new THREE.CylinderGeometry(0.045, 0.065, 0.26, 8), white, 1, 1, 1, 0.28, 0.33, 0, -0.35),
      part(new THREE.SphereGeometry(0.072, 10, 8), white, 1.05, 1, 0.95, 0.34, 0.47, 0),
      part(new THREE.ConeGeometry(0.03, 0.11, 6), orange, 1, 1, 1.5, 0.45, 0.45, 0, -Math.PI / 2),
      part(new THREE.SphereGeometry(0.012, 6, 5), dark, 1, 1, 1, 0.36, 0.5, 0.058), part(new THREE.SphereGeometry(0.012, 6, 5), dark, 1, 1, 1, 0.36, 0.5, -0.058),
      part(new THREE.SphereGeometry(0.17, 10, 7), grey, 1.25, 0.34, 0.3, -0.04, 0.17, 0.16), part(new THREE.SphereGeometry(0.17, 10, 7), grey, 1.25, 0.34, 0.3, -0.04, 0.17, -0.16)
    ];
    const geo = mergeGeometries(parts, true), mat = std({ vertexColors: true, roughness: 0.7, emissive: 0x30302c });
    const orbit = (cx, cz, rx, rz, speed, phase, n, gap) => {
      for (let i = 0; i < n; i++) {
        const mesh = new THREE.Mesh(geo, mat); mesh.castShadow = true; mesh.scale.setScalar(0.92 + rng() * 0.2); group.add(mesh);
        ducks.push({ mesh, cx, cz, rx, rz, speed, phase: phase - i * gap, bob: rng() * 6 });
      }
    };
    orbit(LC.x - 4, LC.z + 3, 17, 12, 0.020, 0.3, 3, 0.11);
    orbit(LC.x + 3, LC.z - 3, 12, 9, -0.026, 2.4, 2, 0.14);
    orbit(LC.x - 8, LC.z - 5, 9, 7, 0.032, 4.6, 2, 0.16);
  }
  function update(t) {
    for (const d of ducks) {
      const a = d.phase + t * d.speed, sgn = Math.sign(d.speed), x = d.cx + Math.cos(a) * d.rx, z = d.cz + Math.sin(a) * d.rz;
      const vx = -Math.sin(a) * d.rx * sgn, vz = Math.cos(a) * d.rz * sgn;
      d.mesh.position.set(x, WL + 0.012 + Math.sin(t * 1.3 + d.bob) * 0.012, z);
      d.mesh.rotation.set(0, -Math.atan2(vz, vx), Math.sin(t * 0.9 + d.bob) * 0.03);
    }
  }
  return { group, colliders, update };
}
