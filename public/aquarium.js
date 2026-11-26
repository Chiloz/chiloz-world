/* ==========================================================================
   aquarium.js — the floor-to-ceiling oval reef tank in the living room.
   * plinth with LED toe-kick, curved Fresnel glass, black hood + LED canopy, rippling water surface seen from below
   * UNDERWATER LOOK: every material inside the tank gets a per-fragment water-path fog (how much water the ray travelled through,
     computed analytically against the tank ellipse) + animated caustics, so depth, colour and light behave like real water
   * reef: displaced live-rock tower, branching / brain / table / mushroom corals, a sea anemone, sea fans, kelp + seagrass (GPU sway)
   * 5 species of fish (~60 fish) as instanced meshes whose schooling paths, banking and tail beat run entirely in the vertex shader
   * the supplied Sea Bunny (seabunny.js) crawls the sand, plus a smaller second one; bubbles, light shafts, caustic spill on the floor
   ========================================================================== */
/* global THREE */
import { VILLA } from './config.js';
import { F, TOP1, AQ } from './villaplan.js';
import { VILLA_Y } from './layout.js';
import { mx } from './mesher.js';
import { makeGlass } from './villamats.js';
import { createSeaBunny } from './seabunny.js';

const TAU = Math.PI * 2;
const CAUSTIC = `
float caustic(vec2 p, float t){
  vec2 a = p*2.1 + vec2(t*0.21, t*0.17), b = p*3.3 - vec2(t*0.19, -t*0.23);
  float c1 = abs(sin(a.x + sin(a.y*1.3 + t*0.7)*1.4) * sin(a.y + sin(a.x*1.1 - t*0.5)*1.4));
  float c2 = abs(sin(b.x + sin(b.y*1.2 - t*0.6)*1.5) * sin(b.y + sin(b.x*0.9 + t*0.4)*1.5));
  return pow(1.0 - min(c1, c2), 6.0);
}`;
const UWDIST = `
uniform float uT; uniform vec4 uAq; uniform vec2 uYB;
float uwDist(vec3 wp){
  vec2 o = (cameraPosition.xz - uAq.xy) / uAq.zw, d = (wp.xz - cameraPosition.xz) / uAq.zw;
  float a = dot(d, d); if (a < 1e-8) return 0.0;
  float b = dot(o, d), c = dot(o, o) - 1.0, t0 = 0.0;
  if (c > 0.0) { float disc = b*b - a*c; if (disc < 0.0) return 0.0; t0 = (-b - sqrt(disc)) / a; }
  t0 = clamp(t0, 0.0, 1.0); return (1.0 - t0) * length(wp - cameraPosition);
}`;

/* ---------- tiny value noise for rocks ---------- */
const hash = (x, y, z) => { const s = Math.sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453; return s - Math.floor(s); };
function vnoise(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z); let fx = x - ix, fy = y - iy, fz = z - iz;
  fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); fz = fz * fz * (3 - 2 * fz);
  const L = (a, b, t) => a + (b - a) * t;
  return L(L(L(hash(ix, iy, iz), hash(ix + 1, iy, iz), fx), L(hash(ix, iy + 1, iz), hash(ix + 1, iy + 1, iz), fx), fy), L(L(hash(ix, iy, iz + 1), hash(ix + 1, iy, iz + 1), fx), L(hash(ix, iy + 1, iz + 1), hash(ix + 1, iy + 1, iz + 1), fx), fy), fz);
}
const fbm = (x, y, z) => 0.5 * vnoise(x, y, z) + 0.3 * vnoise(x * 2.1, y * 2.1, z * 2.1) + 0.2 * vnoise(x * 4.3, y * 4.3, z * 4.3);
function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

/* ---------- geometry accumulator (vertex-coloured, with sway weights) ---------- */
function Acc() { return { p: [], n: [], c: [], w: [], ph: [], uv: [] }; }
function put(acc, g, m, colorFn, wFn, ph = 0) {
  g = g.index ? g.toNonIndexed() : g.clone(); if (m) g.applyMatrix4(m);
  const P = g.attributes.position, N = g.attributes.normal, UV = g.attributes.uv;
  for (let i = 0; i < P.count; i++) {
    const x = P.getX(i), y = P.getY(i), z = P.getZ(i), c = colorFn(x, y, z, i);
    acc.p.push(x, y, z); acc.n.push(N.getX(i), N.getY(i), N.getZ(i)); acc.c.push(c[0], c[1], c[2]);
    acc.w.push(wFn ? wFn(x, y, z) : 0); acc.ph.push(ph); acc.uv.push(UV ? UV.getX(i) : 0, UV ? UV.getY(i) : 0);
  }
}
function accMesh(acc, mat) {
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(acc.p, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(acc.n, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(acc.c, 3)); g.setAttribute('aW', new THREE.Float32BufferAttribute(acc.w, 1));
  g.setAttribute('aPh', new THREE.Float32BufferAttribute(acc.ph, 1)); g.setAttribute('uv', new THREE.Float32BufferAttribute(acc.uv, 2));
  const m = new THREE.Mesh(g, mat); m.frustumCulled = false; return m;
}
const ell = (rx, rz, n = 72, cx = 0, cz = 0) => Array.from({ length: n }, (_, i) => { const a = i / n * TAU; return [cx + rx * Math.cos(a), cz + rz * Math.sin(a)]; });

export function buildAquarium(ctx) {
  const LITE = !!ctx.lite;                                             // phones: the same reef from coarser spheres (about a third of the triangles)
  const { S, M, group, col, glowP, lightPool, wallWash, nightFns, anim, add } = ctx;
  const { x: cx, z: cz, rx, rz } = AQ;
  const y0 = AQ.glassBottom, wy = TOP1 - 0.25, lights = [];
  const aqW = { x: VILLA.x - cx, z: VILLA.z - cz };

  /* ---------- shared underwater uniforms ---------- */
  const UW = { uT: { value: 0 }, uAq: { value: new THREE.Vector4(aqW.x, aqW.z, rx, rz) }, uYB: { value: new THREE.Vector2(VILLA_Y + y0, wy - y0) } };
  const UWFRAG = `
    vec3 wn_ = inverseTransformDirection(normal, viewMatrix);
    float cs_ = caustic(vUW.xz * 1.7, uT) * (0.35 + 0.65 * caustic(vUW.xz * 0.9 + 3.0, uT * 0.7));
    gl_FragColor.rgb += gl_FragColor.rgb * cs_ * (0.25 + max(wn_.y, 0.0) * 0.9) * smoothstep(-0.2, 0.9, (vUW.y - uYB.x) / uYB.y) * 0.9;
    float dd_ = uwDist(vUW), hh_ = clamp((vUW.y - uYB.x) / uYB.y, 0.0, 1.0);
    vec3 uwc_ = vec3(0.006, 0.085, 0.16) * (0.5 + 0.8 * hh_);
    gl_FragColor.rgb = mix(gl_FragColor.rgb * vec3(0.85, 0.98, 1.04), uwc_, 1.0 - exp(-0.17 * dd_));`;
  /* make a standard material "live in the water": fog + caustics (+ optional vertex sway driven by attributes aW / aPh) */
  function wet(mat, sway = false) {
    mat.onBeforeCompile = sh => {
      Object.assign(sh.uniforms, UW);
      sh.vertexShader = `uniform float uT; varying vec3 vUW;${sway ? ' attribute float aW; attribute float aPh;' : ''}\n` + sh.vertexShader
        .replace('#include <begin_vertex>', `#include <begin_vertex>${sway ? `
          float sw_ = aW * (0.5 + 0.5 * sin(aPh * 1.7));
          transformed.x += sin(uT * 1.25 + aPh + position.y * 3.1) * sw_ * 0.09 + sin(uT * 2.3 + aPh * 2.0) * sw_ * 0.025;
          transformed.z += cos(uT * 0.95 + aPh * 1.3 + position.y * 2.4) * sw_ * 0.08;` : ''}`)
        .replace('#include <project_vertex>', '#include <project_vertex>\n vUW = (modelMatrix * vec4(transformed, 1.0)).xyz;');
      sh.fragmentShader = `varying vec3 vUW;\n${UWDIST}\n${CAUSTIC}\n` + sh.fragmentShader.replace('#include <tonemapping_fragment>', UWFRAG + '\n#include <tonemapping_fragment>');
    };
    mat.customProgramCacheKey = () => 'aqwet' + (sway ? 1 : 0);
    return mat;
  }
  const wetStd = (o, sway) => wet(new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.8, emissive: 0x0e3a47, emissiveIntensity: 0.55 }, o)), sway);

  const tank = new THREE.Group(); tank.position.set(cx, 0, cz); add(tank);

  /* =====================================================================================
     1. FURNITURE: plinth, frame, hood, LED canopy, glass
     ===================================================================================== */
  S.prism(ell(rx + 0.13, rz + 0.13, 80, cx, cz), null, F, y0, { top: M.black, side: M.walnutD });
  S.prism(ell(rx + 0.07, rz + 0.07, 80, cx, cz), null, F, F + 0.1, { side: M.black });                    // (reads as the recessed toe-kick shadow gap)
  S.prism(ell(rx + 0.145, rz + 0.145, 80, cx, cz), [ell(rx + 0.11, rz + 0.11, 80, cx, cz)], F + 0.1, F + 0.118, { top: M.ledCool, side: M.ledCool });
  S.prism(ell(rx + 0.135, rz + 0.135, 80, cx, cz), [ell(rx + 0.125, rz + 0.125, 80, cx, cz)], y0 - 0.5, y0 - 0.48, { top: M.brass });
  S.prism(ell(rx + 0.065, rz + 0.065, 80, cx, cz), [ell(rx - 0.02, rz - 0.02, 80, cx, cz)], y0, y0 + 0.05, { top: M.black, side: M.black });          // bottom frame
  S.prism(ell(rx + 0.095, rz + 0.095, 80, cx, cz), [ell(rx + 0.04, rz + 0.04, 80, cx, cz)], wy + 0.015, TOP1, { top: M.black, side: M.black });        // hood
  S.prism(ell(rx + 0.095, rz + 0.095, 80, cx, cz), [ell(rx + 0.045, rz + 0.045, 80, cx, cz)], wy - 0.012, wy + 0.015, { top: M.ledCool, side: M.ledCool, bot: M.ledCool });   // LED ring under the hood
  S.prism(ell(rx + 0.04, rz + 0.04, 80, cx, cz), null, TOP1 - 0.07, TOP1 - 0.03, { bot: M.ledCool, side: M.black });                                 // LED panel
  col(cx - rx - 0.15, cx + rx + 0.15, cz - rz - 0.15, cz + rz + 0.15, F, TOP1);

  /* the glass: one smooth elliptical tube (double-skinned so you see its inner and outer face) */
  const glass = makeGlass({ tint: [0.45, 0.85, 0.9], strength: 0.9, base: 0.025 });
  {
    const n = 96, pos = [], nor = [], idx = [], r0 = [rx + 0.04, rz + 0.04];
    for (let i = 0; i <= n; i++) {
      const a = i / n * TAU, c = Math.cos(a), s = Math.sin(a), nx = c / r0[0], nz = s / r0[1], L = Math.hypot(nx, nz);
      for (const y of [y0 + 0.05, wy + 0.02]) { pos.push(cx + r0[0] * c, y, cz + r0[1] * s); nor.push(nx / L, 0, nz / L); }
    }
    for (let i = 0; i < n; i++) { const a = i * 2, b = a + 1, c = a + 2, d = a + 3; idx.push(a, c, b, b, c, d); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setIndex(idx);
    const m = new THREE.Mesh(g, glass); m.renderOrder = 3; m.frustumCulled = false; add(m);
  }

  /* =====================================================================================
     2. SAND BED
     ===================================================================================== */
  const sandBase = y0 + 0.2;
  const sandY = (x, z) => sandBase + 0.2 * Math.exp(-((x / 0.95) ** 2 + (z / 0.7) ** 2)) + 0.02 * Math.sin(x * 13 + Math.sin(z * 5) * 2) + 0.012 * Math.sin(z * 17 + x * 4);
  {
    const rings = 26, seg = 96, pos = [], colr = [], idx = [];
    for (let j = 0; j <= rings; j++) for (let i = 0; i < seg; i++) {
      const a = i / seg * TAU, r = j / rings, x = Math.cos(a) * (rx - 0.005) * r, z = Math.sin(a) * (rz - 0.005) * r, y = sandY(x, z) - (j === rings ? 0.05 : 0);
      pos.push(x, y, z); const v = 0.86 + 0.14 * vnoise(x * 9, z * 9, 1), g = 0.7 + 0.2 * vnoise(x * 3, z * 3, 7);
      colr.push(0.95 * v * g, 0.85 * v * g, 0.64 * v * g);
    }
    for (let j = 0; j < rings; j++) for (let i = 0; i < seg; i++) { const a = j * seg + i, b = j * seg + (i + 1) % seg, c = (j + 1) * seg + i, d = (j + 1) * seg + (i + 1) % seg; idx.push(a, c, b, b, c, d); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(colr, 3)); g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, wetStd({ vertexColors: true, roughness: 1, emissive: 0x6a5a40, emissiveIntensity: 0.5 })); tank.add(m);
    // the sand skirt down to the base frame, so the rim of the bed never shows a gap
    const sk = new THREE.Mesh(new THREE.CylinderGeometry(1, 1, 0.3, 64, 1, true), wetStd({ color: 0xb8a37c, roughness: 1, side: THREE.DoubleSide })); sk.scale.set(rx - 0.004, 1, rz - 0.004); sk.position.y = y0 + 0.07; tank.add(sk);
  }

  /* =====================================================================================
     3. REEF: live rock + corals (static) and swaying life (kelp, seagrass, anemone, sea fans)
     ===================================================================================== */
  const R = rng(515), stat = Acc(), swy = Acc(), fans = Acc();
  const rockCol = (x, y, z) => {                                        // dark live rock, coralline-pink patches, green algae low down
    const n = fbm(x * 3.1, y * 3.1, z * 3.1), p = fbm(x * 5 + 9, y * 5, z * 5 - 4), low = Math.max(0, 1 - (y - sandBase) / 0.5);
    let r = 0.1 + n * 0.14, g = 0.09 + n * 0.12, b = 0.12 + n * 0.14;
    if (p > 0.6) { const k = (p - 0.6) * 2.4; r += 0.55 * k; g += 0.12 * k; b += 0.3 * k; }
    if (low > 0 && n > 0.45) { r *= 0.6; g += 0.2 * low; b *= 0.7; }
    return [r, g, b];
  };
  const rocks = [];
  function rock(x, z, yc, sx, sy, sz, seedv, rot = 0) {
    const g = new THREE.SphereGeometry(1, LITE ? 14 : 26, LITE ? 10 : 18), P = g.attributes.position;
    for (let i = 0; i < P.count; i++) { const v = new THREE.Vector3(P.getX(i), P.getY(i), P.getZ(i)), n = fbm(v.x * 1.8 + seedv, v.y * 1.8, v.z * 1.8 - seedv), s = 0.72 + n * 0.62 + (Math.abs(fbm(v.x * 5 + seedv, v.y * 5, v.z * 5)) - 0.5) * 0.18; P.setXYZ(i, v.x * s, v.y * s, v.z * s); }
    g.computeVertexNormals(); put(stat, g, mx(x, yc, z, rot).multiply(new THREE.Matrix4().makeScale(sx, sy, sz)), rockCol);
    rocks.push({ x, z, yc, sx, sy, sz, rot });
  }
  rock(0.0, 0.0, sandBase + 0.3, 0.52, 0.42, 0.42, 1.1, 0.4);
  rock(-0.16, 0.08, sandBase + 0.78, 0.38, 0.5, 0.34, 2.7, 1.2);
  rock(0.14, -0.08, sandBase + 1.22, 0.3, 0.42, 0.28, 4.3, 2.1);
  rock(0.1, 0.05, sandBase + 1.55, 0.2, 0.26, 0.2, 6.1, 0.3);
  rock(0.52, 0.16, sandBase + 0.18, 0.28, 0.24, 0.26, 7.7, 0.9);
  rock(-0.45, -0.14, sandBase + 0.16, 0.26, 0.22, 0.24, 9.2, 2.5);
  rock(0.3, -0.3, sandBase + 0.1, 0.2, 0.14, 0.2, 3.3);
  rock(-0.3, 0.32, sandBase + 0.1, 0.18, 0.12, 0.18, 5.5);
  /* pebbles and shells scattered on the sand */
  for (let i = 0; i < 70; i++) {
    const a = R() * TAU, r = 0.5 + R() * 0.5, x = Math.cos(a) * (rx - 0.15) * r, z = Math.sin(a) * (rz - 0.12) * r, s = 0.012 + R() * 0.03, k = R();
    const g = new THREE.SphereGeometry(1, 8, 6); put(stat, g, mx(x, sandY(x, z) + s * 0.2, z, R() * 6).multiply(new THREE.Matrix4().makeScale(s * 1.4, s * 0.7, s)), () => [0.55 + k * 0.4, 0.5 + k * 0.3, 0.42 + k * 0.2]);
  }
  /* point on a rock's surface (roughly): direction (az, el) from its centre */
  const onRock = (rk, az, el) => {
    const dx = Math.cos(el) * Math.cos(az), dy = Math.sin(el), dz = Math.cos(el) * Math.sin(az), ca = Math.cos(rk.rot), sa = Math.sin(rk.rot);
    const lx = dx * rk.sx * 0.98, ly = dy * rk.sy * 0.98, lz = dz * rk.sz * 0.98;
    return { p: new THREE.Vector3(rk.x + lx * ca + lz * sa, rk.yc + ly, rk.z - lx * sa + lz * ca), n: new THREE.Vector3(dx, dy, dz).normalize() };
  };
  const upTo = n => new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), n);
  const cyl = (rt, rb, h) => { const g = new THREE.CylinderGeometry(rt, rb, h, 7, 1, false); g.translate(0, h / 2, 0); return g; };
  /* branching coral colony */
  function branchCoral(origin, dir, len, rad, depth, c0, c1, ph) {
    const q = upTo(dir), m = new THREE.Matrix4().compose(origin, q, new THREE.Vector3(1, 1, 1));
    const tip = depth === 0, t = 1 - depth / 3;
    put(stat, cyl(rad * 0.62, rad, len), m, () => tip ? c1 : c0);
    if (depth === 0) { put(stat, new THREE.SphereGeometry(rad * 0.7, 8, 6), new THREE.Matrix4().compose(origin.clone().add(dir.clone().multiplyScalar(len)), q, new THREE.Vector3(1, 1, 1)), () => [c1[0] * 1.15, c1[1] * 1.15, c1[2] * 1.15]); return; }
    const end = origin.clone().add(dir.clone().multiplyScalar(len)), kids = depth === 3 ? 3 : 2 + (R() < 0.5 ? 1 : 0);
    for (let k = 0; k < kids; k++) {
      const a = k / kids * TAU + R() * 1.2, tilt = 0.45 + R() * 0.35, d = dir.clone().applyAxisAngle(new THREE.Vector3(Math.cos(a), 0, Math.sin(a)).cross(dir).normalize().lengthSq() > 0.01 ? new THREE.Vector3(Math.cos(a), 0, Math.sin(a)).cross(dir).normalize() : new THREE.Vector3(1, 0, 0), tilt).normalize();
      d.y += 0.25; d.normalize();
      branchCoral(end, d, len * (0.7 + R() * 0.12), rad * 0.68, depth - 1, c0, c1, ph);
    }
    void t;
  }
  const PAL = [[[0.85, 0.12, 0.4], [1.0, 0.45, 0.7]], [[0.1, 0.55, 0.6], [0.4, 1.0, 0.8]], [[0.9, 0.4, 0.05], [1.0, 0.85, 0.2]], [[0.45, 0.2, 0.85], [0.8, 0.6, 1.0]], [[0.9, 0.15, 0.1], [1.0, 0.55, 0.25]]];
  [[0, 0.6, 0.5], [0, 2.3, 0.7], [1, 3.8, 0.2], [1, 0.4, 0.5], [2, 1.4, 0.4], [2, 4.5, 0.45], [3, 2.2, 0.6], [3, 5.0, 0.3], [5, 0.9, 0.6], [4, 2.9, 0.4], [0, 4.2, 0.55], [6, 1.2, 0.5], [7, 3.3, 0.5], [0, 5.4, 0.3], [1, 1.5, 0.5], [2, 0.2, 0.3], [3, 2.8, 0.5], [4, 4.0, 0.7], [5, 3.7, 0.9], [1, 5.3, 0.8], [0, 1.2, 0.2]].forEach(([ri, az, el], i) => {
    const o = onRock(rocks[ri], az, el), pal = PAL[i % PAL.length]; branchCoral(o.p, o.n.clone().lerp(new THREE.Vector3(0, 1, 0), 0.45).normalize(), 0.14 + R() * 0.06, 0.026 + R() * 0.01, 3, pal[0], pal[1], i);
  });
  /* brain corals + mushroom corals on the sand, table corals high on the tower */
  const wrinkleCol = base => (x, y, z) => { const w = Math.abs(Math.sin(x * 60 + Math.sin(z * 40) * 2) * Math.sin(z * 55 + Math.sin(y * 30))); const k = 0.7 + 0.45 * w; return [base[0] * k, base[1] * k, base[2] * k]; };
  [[0.62, -0.32, 0.17, [0.6, 0.62, 0.18]], [-0.7, 0.3, 0.14, [0.85, 0.5, 0.16]], [0.2, 0.45, 0.12, [0.45, 0.6, 0.28]], [-0.2, -0.46, 0.15, [0.7, 0.3, 0.3]]].forEach(([x, z, r, c]) => {
    const g = new THREE.SphereGeometry(1, LITE ? 12 : 20, LITE ? 7 : 12, 0, TAU, 0, Math.PI / 2), P = g.attributes.position;
    for (let i = 0; i < P.count; i++) { const w = Math.pow(Math.abs(Math.sin(P.getX(i) * 14 + Math.sin(P.getZ(i) * 9) * 1.6)), 0.6) * 0.07; P.setXYZ(i, P.getX(i) * (1 + w), P.getY(i) * (1 + w), P.getZ(i) * (1 + w)); }
    g.computeVertexNormals(); put(stat, g, mx(x, sandY(x, z) - 0.02, z).multiply(new THREE.Matrix4().makeScale(r, r * 0.7, r)), wrinkleCol(c));
  });
  for (let i = 0; i < 9; i++) {
    const a = R() * TAU, r = 0.35 + R() * 0.4, x = Math.cos(a) * r * 1.1, z = Math.sin(a) * r * 0.7, s = 0.04 + R() * 0.04, k = [[0.2, 0.9, 0.5], [0.9, 0.3, 0.8], [0.2, 0.6, 1.0]][i % 3];
    put(stat, new THREE.CylinderGeometry(s, s * 0.3, s * 0.7, 14), mx(x, sandY(x, z) + s * 0.25, z), (px, py, pz) => { const q = 0.7 + 0.5 * Math.abs(Math.sin(Math.atan2(pz - z, px - x) * 7)); return [k[0] * q, k[1] * q, k[2] * q]; });
  }
  [[2, 1.0, 0.8, 0.2], [1, 3.6, 0.45, 0.17]].forEach(([ri, az, el, r]) => {
    const o = onRock(rocks[ri], az, el), g = new THREE.CylinderGeometry(r, r * 0.25, 0.04, 22); put(stat, g, new THREE.Matrix4().compose(o.p.clone().add(new THREE.Vector3(0, 0.06, 0)), upTo(o.n.clone().lerp(new THREE.Vector3(0, 1, 0), 0.7).normalize()), new THREE.Vector3(1, 1, 1)), (x, y, z) => [0.35 + 0.35 * vnoise(x * 40, z * 40, 1), 0.55, 0.75]);
    put(stat, new THREE.CylinderGeometry(0.03, 0.05, 0.08, 8), new THREE.Matrix4().compose(o.p.clone(), new THREE.Quaternion(), new THREE.Vector3(1, 1, 1)), () => [0.3, 0.3, 0.38]);
  });
  /* sea anemone on the right-hand rock: disc + 70 swaying tentacles */
  const aneRock = rocks[4], aneTop = onRock(aneRock, 0.3, 1.0);
  const anemone = { x: aneTop.p.x, y: aneTop.p.y, z: aneTop.p.z };
  put(stat, new THREE.CylinderGeometry(0.1, 0.07, 0.05, 20), mx(anemone.x, anemone.y - 0.02, anemone.z), () => [0.75, 0.2, 0.45]);
  for (let i = 0; i < 74; i++) {
    const a = R() * TAU, r = Math.sqrt(R()) * 0.085, h = 0.1 + R() * 0.06, g = new THREE.ConeGeometry(0.009, h, 5, 4); g.translate(0, h / 2, 0);
    const m = new THREE.Matrix4().compose(new THREE.Vector3(anemone.x + Math.cos(a) * r, anemone.y + 0.01, anemone.z + Math.sin(a) * r), new THREE.Quaternion().setFromEuler(new THREE.Euler((R() - 0.5) * 0.8, 0, (R() - 0.5) * 0.8)), new THREE.Vector3(1, 1, 1));
    put(swy, g, m, (x, y) => { const t = Math.min(1, (y - anemone.y) / h); return [0.9 + 0.1 * t, 0.2 + 0.7 * t, 0.5 - 0.2 * t]; }, (x, y) => Math.min(1, Math.max(0, (y - anemone.y) / 0.14)) * 0.8, R() * 6);
  }
  /* sea fans (gorgonians) — lace alpha texture */
  const lace = (() => {
    const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'), r = rng(88);
    g.strokeStyle = '#fff'; g.lineCap = 'round';
    const br = (x, y, a, l, w, d) => { if (d > 6 || l < 5) return; const x2 = x + Math.sin(a) * l, y2 = y - Math.cos(a) * l; g.lineWidth = w; g.beginPath(); g.moveTo(x, y); g.lineTo(x2, y2); g.stroke(); br(x2, y2, a - 0.35 - r() * 0.25, l * 0.78, Math.max(1.2, w * 0.7), d + 1); br(x2, y2, a + 0.35 + r() * 0.25, l * 0.78, Math.max(1.2, w * 0.7), d + 1); if (r() < 0.5) br(x2, y2, a + (r() - 0.5) * 0.3, l * 0.7, w * 0.6, d + 1); };
    br(128, 256, 0, 50, 6, 0); for (let i = 0; i < 40; i++) { const y = 60 + i * 4.5; g.lineWidth = 1; g.beginPath(); g.moveTo(40 + r() * 20, y + (r() - 0.5) * 8); g.lineTo(216 - r() * 20, y + (r() - 0.5) * 8); g.globalAlpha = 0.5; g.stroke(); g.globalAlpha = 1; }
    const t = new THREE.CanvasTexture(c); return t;
  })();
  [[1, 2.6, 0.15, 0.55, [0.8, 0.2, 0.6]], [2, 5.4, 0.05, 0.45, [0.9, 0.45, 0.2]], [0, 3.6, 0.2, 0.5, [0.55, 0.3, 0.85]]].forEach(([ri, az, el, s, c], i) => {
    const o = onRock(rocks[ri], az, el), dirN = new THREE.Vector3(o.n.x, 0, o.n.z).normalize();
    const g = new THREE.PlaneGeometry(s, s * 1.15, 1, 6); g.translate(0, s * 0.575, 0);
    const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 0, 1), dirN);
    put(fans, g, new THREE.Matrix4().compose(o.p, q, new THREE.Vector3(1, 1, 1)), () => c, (x, y) => Math.max(0, (y - o.p.y) / (s * 1.15)) * 0.9, i * 2.1);
  });
  /* kelp + seagrass along the glass */
  const blade = (x, z, h, wd, c0, c1, ph, sw, bend) => {
    const g = new THREE.PlaneGeometry(wd, h, 1, 8), P = g.attributes.position; g.translate(0, h / 2, 0);
    for (let i = 0; i < P.count; i++) { const t = P.getY(i) / h; P.setX(i, P.getX(i) * (1 - 0.7 * t) + Math.sin(t * 3 + ph) * bend * t); }
    g.computeVertexNormals(); put(swy, g, mx(x, sandY(x, z) - 0.01, z, R() * TAU), (px, py) => { const t = (py - sandY(x, z)) / h; return [c0[0] + (c1[0] - c0[0]) * t, c0[1] + (c1[1] - c0[1]) * t, c0[2] + (c1[2] - c0[2]) * t]; }, (px, py) => Math.pow(Math.max(0, (py - sandY(x, z)) / h), 1.4) * sw, ph);
  };
  for (let i = 0; i < 22; i++) { const a = R() * TAU, r = 0.9 + R() * 0.07, x = Math.cos(a) * (rx - 0.05) * r, z = Math.sin(a) * (rz - 0.05) * r; blade(x, z, 0.6 + R() * 0.8, 0.045 + R() * 0.02, [0.03, 0.17, 0.05], [0.2, 0.55, 0.12], R() * 6, 0.8, (R() - 0.5) * 0.12); }
  for (let i = 0; i < 110; i++) { const a = R() * TAU, r = 0.62 + R() * 0.3, x = Math.cos(a) * rx * r, z = Math.sin(a) * rz * r; if (Math.hypot(x / 0.85, z / 0.55) < 1.05) continue; blade(x, z, 0.16 + R() * 0.26, 0.03, [0.05, 0.25, 0.08], [0.3, 0.65, 0.15], R() * 6, 0.9, (R() - 0.5) * 0.06); }
  tank.add(accMesh(stat, wetStd({ vertexColors: true, roughness: 0.85, emissiveIntensity: 0.45 })));
  tank.add(accMesh(swy, wetStd({ vertexColors: true, roughness: 0.6, side: THREE.DoubleSide, emissiveIntensity: 0.7 }, true)));
  { const fm = accMesh(fans, wetStd({ vertexColors: true, map: lace, alphaTest: 0.45, side: THREE.DoubleSide, roughness: 0.7, emissiveIntensity: 0.7 }, true)); tank.add(fm); }

  /* =====================================================================================
     4. FISH — instanced; paths, banking and tail-beat are computed in the vertex shader
     ===================================================================================== */
  function fishGeometry(sp) {
    const { len, hgt, wid, pat, tail, dorsal } = sp, P = [], Nn = [], C = [], W = [];
    const push = (p, n, c, w) => { P.push(p[0], p[1], p[2]); Nn.push(n[0], n[1], n[2]); C.push(c[0], c[1], c[2]); W.push(w); };
    const wOf = x => Math.min(1.2, Math.max(0, (len / 2 - x) / len));
    { // body
      const g = new THREE.SphereGeometry(1, LITE ? 12 : 20, LITE ? 8 : 14).toNonIndexed(), p = g.attributes.position, n = g.attributes.normal;
      for (let i = 0; i < p.count; i++) {
        const u = p.getX(i), taper = u < 0 ? Math.pow(1 + u * 0.62, 0.9) : 1 - 0.18 * u * u;
        const x = u * len / 2, y = p.getY(i) * hgt / 2 * taper, z = p.getZ(i) * wid / 2 * taper;
        push([x, y, z], [n.getX(i) / (len / 2), n.getY(i) / (hgt / 2), n.getZ(i) / (wid / 2)].map((v, k, a) => v / Math.hypot(a[0], a[1], a[2])), pat(u, p.getY(i), 'body'), wOf(x));
      }
    }
    const tri = (a, b, c, col, n = [0, 0, 1]) => [a, b, c].forEach(p => push(p, n, col(p), wOf(p[0]) * (p[0] < -len * 0.4 ? 1.15 : 1)));
    const tl = tail.len * len, th = tail.h * hgt, bx = -len * 0.46;                                                                    // tail fin
    const fc = p => pat((p[0] / (len / 2)), p[1] / hgt, 'tail');
    tri([bx, 0, 0], [bx - tl, th / 2, 0], [bx - tl * 0.7, 0, 0], fc); tri([bx, 0, 0], [bx - tl * 0.7, 0, 0], [bx - tl, -th / 2, 0], fc);
    const dh = dorsal * hgt; const dc = p => pat(p[0] / (len / 2), p[1] / hgt, 'fin');                                                // dorsal + anal fins
    tri([len * 0.28, hgt * 0.42, 0], [-len * 0.28, hgt * 0.38, 0], [-len * 0.06, hgt * 0.42 + dh, 0], dc); tri([len * 0.05, -hgt * 0.4, 0], [-len * 0.25, -hgt * 0.36, 0], [-len * 0.14, -hgt * 0.4 - dh * 0.7, 0], dc);
    for (const s of [-1, 1]) tri([len * 0.2, -hgt * 0.08, s * wid * 0.4], [len * 0.02, -hgt * 0.02, s * wid * 1.2], [len * 0.04, -hgt * 0.28, s * wid * 0.9], dc, [0, 0, s]);   // pectoral fins
    for (const s of [-1, 1]) { const g = new THREE.SphereGeometry(1, 8, 6).toNonIndexed(), p = g.attributes.position, n = g.attributes.normal;
      for (let i = 0; i < p.count; i++) push([len * 0.34 + p.getX(i) * len * 0.035, hgt * 0.08 + p.getY(i) * len * 0.035, s * wid * 0.4 + p.getZ(i) * len * 0.02], [n.getX(i), n.getY(i), n.getZ(i)], [0.02, 0.02, 0.03], wOf(len * 0.34)); }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(Nn, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(C, 3)); g.setAttribute('aW', new THREE.Float32BufferAttribute(W, 1));
    return g;
  }
  const mixc = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
  const SPECIES = [
    { n: 40, len: 0.085, hgt: 0.036, wid: 0.017, tail: { len: 0.55, h: 1.5 }, dorsal: 0.4, school: true, speed: [0.30, 0.04], rs: [0.78, 1.0], pat: (u, v, part) => part === 'body' ? mixc([0.4, 1.0, 0.88], [0.1, 0.5, 1.0], Math.min(1, Math.max(0, v * 0.5 + 0.55))) : [0.25, 0.7, 1.0] },
    { n: 7, len: 0.26, hgt: 0.17, wid: 0.04, tail: { len: 0.42, h: 0.85 }, dorsal: 0.34, speed: [0.19, 0.07], rs: [0.8, 1.0], pat: (u, v, part) => part === 'body' ? (u < -0.78 ? [1, 1, 1] : mixc([1.0, 0.92, 0.1], [1.0, 0.8, 0.05], Math.abs(v))) : [1.0, 0.88, 0.15] },
    { n: 6, len: 0.23, hgt: 0.15, wid: 0.04, tail: { len: 0.4, h: 0.85 }, dorsal: 0.34, speed: [0.17, 0.06], rs: [0.8, 1.0], pat: (u, v, part) => { if (part === 'tail') return [1.0, 0.85, 0.1]; if (part === 'fin') return [0.04, 0.06, 0.4]; const pal = v > -0.15 + 0.2 * Math.sin(u * 3) && v < 0.55 + 0.3 * u * 0 && u > -0.55 && u < 0.7 && Math.abs(v - 0.15 * Math.sin(u * 3.2)) < 0.42; return pal ? [0.01, 0.02, 0.18] : [0.08, 0.28, 0.98]; } },
    { n: 4, len: 0.115, hgt: 0.05, wid: 0.034, tail: { len: 0.45, h: 1.3 }, dorsal: 0.45, clown: true, speed: [0.9, 0.2], rs: [0.5, 1.0], pat: (u, v, part) => { if (part !== 'body') return [1.0, 0.4, 0.03]; const band = (a, b) => u > a && u < b, edge = (a, b) => u > a - 0.04 && u < b + 0.04; if (band(0.42, 0.58) || band(-0.05, 0.1) || band(-0.62, -0.5)) return [1, 1, 1]; if (edge(0.42, 0.58) || edge(-0.05, 0.1) || edge(-0.62, -0.5)) return [0.05, 0.03, 0.03]; return [1.0, 0.36, 0.02]; } },
    { n: 4, len: 0.2, hgt: 0.17, wid: 0.036, tail: { len: 0.4, h: 0.9 }, dorsal: 0.4, speed: [0.15, 0.05], rs: [0.8, 1.0], pat: (u, v, part) => { if (part !== 'body') return [1.0, 0.82, 0.1]; if (u > 0.32 && u < 0.56) return [0.03, 0.03, 0.05]; if (u < 0.1 && u > -0.55) return mixc([1.0, 0.85, 0.1], [0.97, 0.97, 0.9], Math.max(0, v)); return [0.97, 0.97, 0.92]; } }
  ];
  const fishVS = `
    attribute vec3 color; attribute float aW; attribute vec4 aS; attribute vec4 aV;
    uniform float uT; uniform vec4 uPath; uniform vec2 uY; uniform float uLen;
    varying vec3 vCol; varying vec3 vN; varying vec3 vUW;
    void main(){
      float a = uT * aS.y + aS.x, wob = a * 1.7 + aV.y * 6.28;
      vec2 rad = uPath.zw * aS.z;
      vec3 c = vec3(uPath.x + rad.x * cos(a), uY.x + aS.w * uY.y + sin(wob) * 0.07 * uY.y, uPath.y + rad.y * sin(a));
      float sg = aS.y < 0.0 ? -1.0 : 1.0;
      vec3 f = normalize(vec3(-rad.x * sin(a), cos(wob) * 0.07 * uY.y * 1.7 * aS.y, rad.y * cos(a)) * sg);
      vec3 sd = normalize(cross(f, vec3(0.0, 1.0, 0.0))), up = cross(sd, f);
      vec3 p = position * aV.x;
      float beat = sin(uT * (5.5 + 2.0 * aV.z) * (0.6 + abs(aS.y) * 1.4) - aW * 5.0 + aV.y * 6.28);
      p.z += beat * uLen * 0.11 * aW * (aW + 0.3) * aV.x; p.x -= abs(beat) * 0.0;
      vec3 lp = c + f * p.x + up * p.y + sd * p.z;
      vec3 nn = f * normal.x + up * normal.y + sd * normal.z;
      vUW = (modelMatrix * vec4(lp, 1.0)).xyz; vN = normalize(mat3(modelMatrix) * nn); vCol = color;
      gl_Position = projectionMatrix * viewMatrix * vec4(vUW, 1.0);
    }`;
  const fishFS = `
    precision highp float; varying vec3 vCol; varying vec3 vN; varying vec3 vUW;
    ${UWDIST}
    ${CAUSTIC}
    void main(){
      vec3 N = normalize(vN); if (!gl_FrontFacing) N = -N;
      vec3 V = normalize(cameraPosition - vUW), L = normalize(vec3(0.25, 1.0, 0.35));
      float lam = max(dot(N, L), 0.0), hemi = 0.5 + 0.5 * N.y;
      float cs = caustic(vUW.xz * 1.7, uT) * (0.35 + 0.65 * caustic(vUW.xz * 0.9 + 3.0, uT * 0.7));
      vec3 col = vCol * (0.42 + 0.55 * lam + 0.22 * hemi + 0.5 * cs * max(N.y, 0.0));
      float fr = pow(1.0 - max(dot(N, V), 0.0), 3.0);
      col += vec3(0.5, 0.9, 1.0) * fr * 0.22 + vec3(1.0) * pow(max(dot(reflect(-L, N), V), 0.0), 40.0) * 0.28;
      float dd = uwDist(vUW), hh = clamp((vUW.y - uYB.x) / uYB.y, 0.0, 1.0);
      vec3 uwc = vec3(0.07, 0.34, 0.5) * (0.6 + 0.55 * hh);
      gl_FragColor = vec4(mix(col, uwc, 1.0 - exp(-0.17 * dd)), 1.0);
    }`;
  const fishMeshes = [];
  SPECIES.forEach((sp, si) => {
    const base = fishGeometry(sp), g = new THREE.InstancedBufferGeometry(); g.index = base.index;
    Object.keys(base.attributes).forEach(k => g.setAttribute(k, base.attributes[k]));
    const n = sp.n, aS = new Float32Array(n * 4), aV = new Float32Array(n * 4), r = rng(900 + si * 31);
    for (let i = 0; i < n; i++) {
      const dir = sp.school ? 1 : (r() < 0.5 ? -1 : 1);
      aS.set([sp.school ? (i / n) * 1.6 + r() * 0.5 : r() * TAU, dir * (sp.speed[0] + (r() - 0.5) * sp.speed[1] * 2), sp.rs[0] + r() * (sp.rs[1] - sp.rs[0]), sp.school ? 0.25 + r() * 0.2 : r()], i * 4);
      aV.set([0.88 + r() * 0.26, r(), r(), 0], i * 4);
    }
    g.setAttribute('aS', new THREE.InstancedBufferAttribute(aS, 4)); g.setAttribute('aV', new THREE.InstancedBufferAttribute(aV, 4)); g.instanceCount = n;
    const lowY = sandBase + 0.45, hiY = wy - 0.35;
    const path = sp.clown ? new THREE.Vector4(anemone.x, anemone.z, 0.2, 0.17) : new THREE.Vector4(0, 0, (rx - 0.05) * 0.8, (rz - 0.05) * 0.72);
    const U = Object.assign({}, UW, { uPath: { value: path }, uY: { value: sp.clown ? new THREE.Vector2(anemone.y + 0.1, 0.14) : sp.school ? new THREE.Vector2(sandBase + 0.7, 1.2) : new THREE.Vector2(lowY, hiY - lowY) }, uLen: { value: sp.len } });
    const m = new THREE.Mesh(g, new THREE.ShaderMaterial({ vertexShader: fishVS, fragmentShader: fishFS, uniforms: U, side: THREE.DoubleSide }));
    m.frustumCulled = false; tank.add(m); fishMeshes.push(m);
  });

  /* =====================================================================================
     5. THE SEA BUNNIES (from the supplied viewer)
     ===================================================================================== */
  const bunnies = [[0.162, 0.95, 0.52, 0.17, 0, 7], [0.1, 1.04, 0.56, -0.12, 3.4, 21]].map(([sc, ax, az, speed, ph0, seedv]) => {
    const b = createSeaBunny({ seed: seedv, detail: ctx.lite ? 0.42 : 1 }); b.group.scale.setScalar(sc); tank.add(b.group);
    b.materials.forEach(mm => { if (mm.isMeshBasicMaterial) return; wet(mm, false); mm.customProgramCacheKey = () => 'aqwetb'; });
    return Object.assign(b, { sc, ax, az, speed, ph0, frame: 0 });
  });

  /* =====================================================================================
     6. BUBBLES, LIGHT SHAFTS, WATER SURFACE
     ===================================================================================== */
  {
    const stones = [[-0.9, 0.3], [-0.7, -0.45], [0.85, -0.45], [1.0, 0.25], [0.2, 0.6]], per = 18, n = stones.length * per, P = new Float32Array(n * 3), A = new Float32Array(n * 4);
    stones.forEach(([sx, sz], i) => { for (let k = 0; k < per; k++) { const j = i * per + k; P[j * 3] = sx; P[j * 3 + 1] = sandBase; P[j * 3 + 2] = sz; A.set([0.12 + Math.random() * 0.1, Math.random() * 6, 0.006 + Math.random() * 0.01, Math.random() * 6.28], j * 4); } });
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(P, 3)); g.setAttribute('aB', new THREE.BufferAttribute(A, 4));
    const m = new THREE.Points(g, new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms: Object.assign({}, UW, { uTop: { value: wy - 0.02 }, uH: { value: wy - sandBase } }),
      vertexShader: `attribute vec4 aB; uniform float uT; uniform float uTop; uniform float uH; void main(){
          float h = mod(uT * (0.18 + aB.x) + aB.y, uH), y = position.y + h, k = h / uH;
          vec3 p = vec3(position.x + sin(uT * 1.7 + aB.w + h * 5.0) * 0.03 * (0.2 + k), y, position.z + cos(uT * 1.3 + aB.w + h * 4.0) * 0.03 * (0.2 + k));
          vec4 mv = modelViewMatrix * vec4(p, 1.0); gl_PointSize = (0.008 + aB.z + k * 0.01) * 900.0 / -mv.z; gl_Position = projectionMatrix * mv; }`,
      fragmentShader: `void main(){ float d = length(gl_PointCoord - 0.5); if (d > 0.5) discard; float rim = smoothstep(0.22, 0.48, d), core = smoothstep(0.5, 0.3, d); gl_FragColor = vec4(vec3(0.7, 0.95, 1.0) * (0.1 + 0.8 * rim * core), 1.0); }`
    }));
    m.frustumCulled = false; tank.add(m);
  }
  { // god rays from the LED canopy
    const m = new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, uniforms: Object.assign({}, UW),
      vertexShader: 'varying vec2 vU; void main(){ vU = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
      fragmentShader: `varying vec2 vU; uniform float uT; void main(){
          float fade = pow(1.0 - vU.y, 1.6) * smoothstep(0.0, 0.3, vU.x) * smoothstep(1.0, 0.7, vU.x);
          float st = 0.55 + 0.45 * sin(vU.x * 22.0 + uT * 0.5 + sin(vU.y * 3.0 + uT * 0.3) * 1.5) * sin(vU.x * 9.0 - uT * 0.35);
          gl_FragColor = vec4(vec3(0.35, 0.8, 1.0) * fade * st * 0.16, 1.0); }`
    });
    const H = wy - sandBase - 0.05;
    for (let i = 0; i < 7; i++) {
      const a = i / 7 * TAU + 0.4, r = 0.25 + (i % 3) * 0.28, g = new THREE.PlaneGeometry(0.5 + (i % 2) * 0.25, H); g.translate(0, -H / 2, 0);
      const p = new THREE.Mesh(g, m); p.position.set(Math.cos(a) * r * 1.3, wy - 0.02, Math.sin(a) * r * 0.8); p.rotation.set(0.12 * Math.cos(a), a * 0.9, 0.16 * Math.sin(a), 'YXZ'); p.frustumCulled = false; p.renderOrder = 4; tank.add(p);
    }
  }
  { // the water surface, seen from below: moving bright ripples
    const g = new THREE.CircleGeometry(1, 64); g.rotateX(Math.PI / 2);
    const m = new THREE.Mesh(g, new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, side: THREE.DoubleSide, uniforms: Object.assign({}, UW),
      vertexShader: 'varying vec3 vP; void main(){ vP = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
      fragmentShader: `varying vec3 vP; uniform float uT; ${CAUSTIC} void main(){
          vec2 p = vP.xz * vec2(1.4, 2.2); float c = caustic(p * 1.3, uT * 1.3) * 0.7 + caustic(p * 2.4 + 5.0, uT) * 0.5, e = smoothstep(0.55, 1.0, length(vP.xz));
          gl_FragColor = vec4(mix(vec3(0.1, 0.45, 0.6), vec3(0.8, 1.0, 1.0), clamp(c, 0.0, 1.0)), 0.5 + 0.35 * c + 0.2 * e); }`
    }));
    m.scale.set(rx - 0.01, 1, rz - 0.01); m.position.y = wy; m.renderOrder = 5; m.frustumCulled = false; tank.add(m);
  }

  /* =====================================================================================
     7. ROOM LIGHT: spill of caustics on the floor + a cool point light (always on, strongest at night)
     ===================================================================================== */
  {
    const U = { uT: { value: 0 }, uNight: { value: 0 }, uC: { value: new THREE.Vector2(cx, cz) }, uR: { value: new THREE.Vector2(rx + 0.15, rz + 0.15) } };
    const g = new THREE.PlaneGeometry(10, 8); g.rotateX(-Math.PI / 2); g.translate(cx, F + 0.02, cz);
    const m = new THREE.Mesh(g, new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms: U, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2,
      vertexShader: 'varying vec3 vP; void main(){ vP = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
      fragmentShader: `varying vec3 vP; uniform float uT; uniform float uNight; uniform vec2 uC; uniform vec2 uR; ${CAUSTIC} void main(){
          vec2 d = vP.xz - uC; float e = length(d / uR), r = length(d / vec2(3.6, 2.8));
          float c = caustic(vP.xz * 1.5, uT) * 0.8 + caustic(vP.xz * 2.6 + 4.0, uT * 0.8) * 0.5;
          float a = smoothstep(1.0, 0.1, r) * smoothstep(1.02, 1.28, e) * (0.12 + 0.88 * c) * (0.22 + 0.9 * uNight);
          gl_FragColor = vec4(vec3(0.22, 0.85, 1.0) * a * 0.6, 1.0); }`
    }));
    m.renderOrder = 2; m.frustumCulled = false; add(m);
    nightFns.push(n => { U.uNight.value = n; });
    anim.push((t, dt, near) => { if (near) U.uT.value = t; });
  }
  lightPool(cx, F, cz, 3.4, 0x58f0ff, 0.22);
  wallWash('x', -7.35, 1, cx, TOP1 - 0.2, 4.2, 2.6, 0x58e0ff, 0.14);
  for (let i = 0; i < 14; i++) { const a = i / 14 * TAU; glowP('s', cx + Math.cos(a) * (rx + 0.1), wy + 0.0, cz + Math.sin(a) * (rz + 0.1), 0x8fe9ff, 1.0); }
  const L1 = new THREE.PointLight(0x9fe6ff, 0, 7.5, 1.5); L1.position.set(cx, wy - 0.5, cz); L1.userData = { day: 0.45, night: 1.7 }; group.add(L1); lights.push(L1);

  /* =====================================================================================
     8. ANIMATION
     ===================================================================================== */
  const aqWorld = aqW;
  anim.push((t, dt, near, player) => {
    if (!near) return;
    UW.uT.value = t;
    const close = player ? Math.hypot(player.x - aqWorld.x, player.z - aqWorld.z) < 22 : true;
    bunnies.forEach((b, i) => {
      const ph = b.ph0 + t * b.speed, x = Math.cos(ph) * b.ax, z = Math.sin(ph) * b.az * 1.0;
      const dx = -Math.sin(ph) * b.ax * Math.sign(b.speed), dz = Math.cos(ph) * b.az * Math.sign(b.speed);
      b.group.position.set(x, sandY(x, z) - 0.025 * b.sc * 10 * 0 - 0.012 + Math.sin(t * 1.4 + i) * 0.003, z);
      b.group.rotation.y = Math.atan2(dx, dz) + Math.sin(t * 0.9 + i) * 0.04;
      if (close && ((b.frame++ + i) & 1) === 0) b.update(t, dt * 2, true); else if (close) b.update(t, 0, false);
    });
  });
  void glass; void fishMeshes;
  return { lights, tank, sandY, anemone };
}
