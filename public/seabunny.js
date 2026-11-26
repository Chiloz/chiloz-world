/* ==========================================================================
   seabunny.js — the sea bunny nudibranch from "Sea Bunny - Three.js Viewer", ported from three r160 to r128 and made cheap:
   * identical body (translucent dome + ruffled lavender/blue skirt, wrinkle bump), tubercles, face, rhinophores and gill plume
   * r160-only material fields (sheen colour / roughness, envMapIntensity) are replaced by a small emissive lift
   * the ~400 little meshes of the original (frond leaves, rhinophore discs, tubercles) are baked into one mesh per material
   * animated like the original: ruffling skirt, blinking eyes, the occasional open mouth, swaying rhinophores and plume
   createSeaBunny({ seed }) -> { group, materials, update(t, dt) }   (group is in the original's units: ~2 m long; scale it)
   ========================================================================== */
/* global THREE */

const sm = (a, b, x) => { x = Math.min(1, Math.max(0, (x - a) / (b - a))); return x * x * (3 - 2 * x); };

/* merge the given child meshes of `root` (their transforms relative to root) into one mesh per material */
function bake(root, meshes) {
  root.updateMatrixWorld(true);
  const inv = new THREE.Matrix4().copy(root.matrixWorld).invert(), buckets = new Map(), rel = new THREE.Matrix4(), nm = new THREE.Matrix3();
  meshes.forEach(m => {
    const g = m.geometry.index ? m.geometry.toNonIndexed() : m.geometry.clone();
    rel.multiplyMatrices(inv, m.matrixWorld); g.applyMatrix4(rel);
    let b = buckets.get(m.material); if (!b) buckets.set(m.material, b = { p: [], n: [], u: [] });
    b.p.push(g.attributes.position.array); b.n.push(g.attributes.normal.array); b.u.push(g.attributes.uv ? g.attributes.uv.array : new Float32Array(g.attributes.position.count * 2));
    root.remove(m);
  });
  void nm;
  buckets.forEach((b, mat) => {
    const cat = a => { const n = a.reduce((s, x) => s + x.length, 0), o = new Float32Array(n); let i = 0; a.forEach(x => { o.set(x, i); i += x.length; }); return o; };
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(cat(b.p), 3)); g.setAttribute('normal', new THREE.BufferAttribute(cat(b.n), 3)); g.setAttribute('uv', new THREE.BufferAttribute(cat(b.u), 2));
    const mesh = new THREE.Mesh(g, mat); root.add(mesh);
  });
}

/* detail < 1 thins every sphere (segments scale with it, so triangles scale with its square): phones get 0.55 */
export function createSeaBunny({ seed: sd = 7, detail = 1 } = {}) {
  let seed = sd; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647;
  const sgeo = {}; const geo = s0 => { const s = detail >= 1 ? s0 : Math.max(6, Math.round(s0 * detail)); return sgeo[s] || (sgeo[s] = new THREE.SphereGeometry(1, s, Math.max(detail >= 1 ? 8 : 5, s >> 1))); };
  const mats = [];
  const phys = o => { const m = new THREE.MeshPhysicalMaterial(o); mats.push(m); return m; };
  const std = o => { const m = new THREE.MeshStandardMaterial(o); mats.push(m); return m; };
  function ell(parent, mat, pos, scale, seg = 16) { const m = new THREE.Mesh(geo(seg), mat); m.position.set(...pos); m.scale.set(...scale); parent.add(m); return m; }
  const ramp = (cs, n = 6) => Array.from({ length: n }, (_, i) => {
    const t = i / (n - 1) * (cs.length - 1), k = Math.min(Math.floor(t), cs.length - 2);
    const c = new THREE.Color(cs[k]).lerp(new THREE.Color(cs[k + 1]), t - k);
    return phys({ color: c, roughness: 0.35, clearcoat: 0.5, emissive: c, emissiveIntensity: 0.16 });
  });

  const bunny = new THREE.Group();
  const LX = 1.05, LZ = 1.85, H = 0.7, EG = 0.3, N = 200;
  const rsOf = (x, z) => Math.hypot(x / LX, z / LZ);
  const topY = (x, z) => EG + H * Math.pow(1 - Math.pow(Math.min(rsOf(x, z) / 0.9, 1), 2.6), 0.65);

  /* ---------- body: translucent dome + ruffled skirt ---------- */
  const prof = [], sk = [], uv = [];
  const nrmAt = (x, z) => { const e = 0.01; return new THREE.Vector3(-(topY(x + e, z) - topY(x - e, z)) / (2 * e), 1, -(topY(x, z + e) - topY(x, z - e)) / (2 * e)).normalize(); };
  const wrink = (x, z) => (Math.pow(1 - Math.abs(Math.sin(x * 7 + Math.sin(z * 4.3) * 1.6 + Math.sin(x * 2 + z * 3) * 0.8)), 2) * 0.5 + Math.pow(1 - Math.abs(Math.sin(z * 6.1 + Math.sin(x * 5.2) * 1.4)), 2) * 0.35 + Math.sin(x * 13 + z * 11) * Math.sin(x * 9 - z * 14) * 0.12) * 0.03;
  for (let i = 0; i <= 44; i++) { const u = i / 44; prof.push([u * 0.9, EG + H * Math.pow(1 - Math.pow(u, 2.6), 0.65), 0]); }
  prof.push([0.97, 0.3, 0.4], [1.03, 0.32, 0.9], [1.08, 0.38, 1], [1.1, 0.34, 1], [1.06, 0.24, 0.9], [0.97, 0.15, 0.5], [0.8, 0.08, 0], [0.4, 0.04, 0], [0, 0.04, 0]);
  const pos = [], col = [], idx = [];
  const cW = new THREE.Color(0xfff4ec), cL = new THREE.Color(0x9a6af2), cB = new THREE.Color(0x6f7cf2);
  prof.forEach(([rs, y0, w]) => {
    for (let i = 0; i < N; i++) {
      const th = i / N * 6.2832, wv = Math.sin(th * 17) * 0.6 + Math.sin(th * 29 + 1.3) * 0.4, r = rs * (1 + w * 0.035 * wv);
      const vi = pos.length / 3, zz = Math.sin(th) * LZ * r, xx = Math.cos(th) * LX * r;
      pos.push(xx, y0 + w * 0.09 * wv + (w === 0 && y0 > 0.28 ? wrink(xx, zz) : 0), zz);
      uv.push((xx / (LX * 1.25) + 1) / 2, (zz / (LZ * 1.25) + 1) / 2);
      if (w) sk.push([vi, th, w, y0, zz]);
      const c = cW.clone().lerp(cL, sm(0.82, 1.0, rs)).lerp(cB, sm(1.0, 1.08, rs) * (0.55 + 0.45 * wv));
      col.push(c.r, c.g, c.b);
    }
  });
  for (let j = 0; j < prof.length - 1; j++) for (let i = 0; i < N; i++) {
    const a = j * N + i, b = j * N + (i + 1) % N, c = (j + 1) * N + i, d = (j + 1) * N + (i + 1) % N;
    idx.push(a, b, c, b, d, c);
  }
  const bg = new THREE.BufferGeometry();
  bg.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); bg.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); bg.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  bg.setIndex(idx); bg.computeVertexNormals();
  const sc = document.createElement('canvas'); sc.width = sc.height = 256;
  const sx2 = sc.getContext('2d'), sd2 = sx2.createImageData(256, 256);
  for (let y = 0; y < 256; y++) for (let x = 0; x < 256; x++) {
    const u = x / 256 * 6.283, v = y / 256 * 6.283;
    const a = 1 - Math.abs(Math.sin(u * 3 + Math.sin(v * 2) * 1.5)), b = 1 - Math.abs(Math.sin(v * 4 + Math.sin(u * 3) * 1.3)), c = Math.sin(u * 9) * Math.sin(v * 8);
    const h = Math.max(0, Math.min(1, 0.3 + a * a * 0.35 + b * b * 0.25 + c * 0.1)), i = (y * 256 + x) * 4;
    sd2.data[i] = sd2.data[i + 1] = sd2.data[i + 2] = h * 255; sd2.data[i + 3] = 255;
  }
  sx2.putImageData(sd2, 0, 0);
  const skinTex = new THREE.CanvasTexture(sc); skinTex.wrapS = skinTex.wrapT = THREE.RepeatWrapping; skinTex.repeat.set(3, 3);
  const body = new THREE.Mesh(bg, phys({ vertexColors: true, bumpMap: skinTex, bumpScale: 2, roughness: 0.34, clearcoat: 0.9, clearcoatRoughness: 0.2, emissive: 0x3a2f70, emissiveIntensity: 0.55 }));
  bunny.add(body);

  /* ---------- tubercles (baked into one mesh) ---------- */
  const spotMat = phys({ color: 0x4a22b8, roughness: 0.1, clearcoat: 1, clearcoatRoughness: 0.05, emissive: 0x1a0a50, emissiveIntensity: 0.4 });
  const sp = [], spotMeshes = [];
  for (let tries = 0; sp.length < 36 && tries < 3000; tries++) {
    const x = (rnd() * 2 - 1) * LX * 0.95, z = (rnd() * 2 - 1) * LZ * 0.95, rs = rsOf(x, z);
    if (rs > 0.88 || rs < 0.12 || z > 0.85 || Math.hypot(x, z + 0.55) < 0.5 || Math.hypot(Math.abs(x) - 0.34, z - 0.78) < 0.28) continue;
    if (sp.some(p => Math.hypot(p[0] - x, p[1] - z) < 0.3)) continue;
    sp.push([x, z]); const r = 0.07 + rnd() * 0.05;
    spotMeshes.push(ell(bunny, spotMat, [x, topY(x, z) + r * 0.1, z], [r, r * 0.85, r], 14));
  }
  bake(bunny, spotMeshes);

  /* ---------- face ---------- */
  const eyeMat = phys({ color: 0x2a1472, roughness: 0.05, clearcoat: 1, emissive: 0x120a3a, emissiveIntensity: 0.5 });
  const hlMat = new THREE.MeshBasicMaterial({ color: 0xffffff }); mats.push(hlMat);
  const eyes = [];
  for (const s of [-1, 1]) {
    const g = new THREE.Group(); g.position.set(s * 0.35, topY(s * 0.35, 1.36), 1.36); g.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), nrmAt(s * 0.35, 1.36)); bunny.add(g);
    ell(g, eyeMat, [0, 0, 0], [0.1, 0.115, 0.075], 22); ell(g, hlMat, [-0.03, 0.05, 0.067], [0.024, 0.03, 0.012], 8); eyes.push(g);
  }
  const mouthG = new THREE.Group(); mouthG.position.set(0, topY(0, 1.58), 1.58); mouthG.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), nrmAt(0, 1.58)); bunny.add(mouthG);
  const smile = new THREE.Mesh(new THREE.TorusGeometry(0.07, 0.008, 6, 24, Math.PI * 0.7), std({ color: 0x5b3c9a, roughness: 0.45, emissive: 0x2a1a50, emissiveIntensity: 0.5 }));
  smile.position.set(0, 0.05, 0.03); smile.rotation.z = Math.PI * 1.15; mouthG.add(smile);
  const mouthO = ell(mouthG, std({ color: 0x24104a, roughness: 0.5 }), [0, -0.035, 0.03], [0.05, 0.01, 0.025], 12);
  const tongue = ell(mouthG, std({ color: 0xff7fa8, roughness: 0.4, emissive: 0x802040, emissiveIntensity: 0.4 }), [0, -0.05, 0.032], [0.025, 0.01, 0.015], 10);
  mouthO.visible = tongue.visible = false;

  /* ---------- rhinophores: ridged, flattened, purple to orange ---------- */
  const rh = ramp([0x6a3fe0, 0x7d5cf0, 0x8e72f4, 0xffa020]);
  const wm = phys({ color: 0xf3eeff, roughness: 0.3, clearcoat: 0.8, emissive: 0x3a2f70, emissiveIntensity: 0.4 });
  const rhinos = [];
  function rhino(s) {
    const g = new THREE.Group(); g.position.set(s * 0.3, 0.72, 1.0); g.rotation.z = -s * 0.14; g.rotation.x = 0.1; bunny.add(g);
    const ms = [ell(g, wm, [0, 0.08, 0], [0.11, 0.2, 0.11], 12)];
    for (let k = 0; k < 20; k++) {
      const t = k / 19, w = (0.09 + 0.14 * Math.sin(Math.PI * Math.pow(t, 0.8))) * (1 - 0.3 * t) * 1.05;
      ms.push(ell(g, rh[Math.min(5, Math.floor(Math.pow(t, 1.15) * 5.99))], [0, 0.15 + t * 0.95, 0], [w * 0.9, 0.03, w * 0.78], 14));
    }
    ms.push(ell(g, rh[5], [0, 1.1, 0], [0.035, 0.05, 0.05], 10));
    bake(g, ms); rhinos.push(g);
  }
  rhino(-1); rhino(1);

  /* ---------- gill plume: rosette of pinnate fronds ---------- */
  const gl = ramp([0xc9bbfa, 0xa38ff0, 0xff9a40]);
  const plume = new THREE.Group(); bunny.add(plume);
  const pm = [ell(plume, wm, [0, 0.95, -0.55], [0.36, 0.2, 0.32], 20)];
  const M4 = new THREE.Matrix4(), V = new THREE.Vector3();
  function leaf(g, mat, c, dir, nrm, sx, sy, sz) {
    const m = new THREE.Mesh(geo(8), mat); m.position.copy(c);
    M4.makeBasis(new THREE.Vector3().crossVectors(dir, nrm).normalize(), dir, nrm); m.quaternion.setFromRotationMatrix(M4); m.scale.set(sx, sy, sz); g.add(m); pm.push(m);
  }
  function frond(al, ps, L) {
    const g = plume;
    const base = new THREE.Vector3(Math.cos(ps) * 0.12, 0.9, -0.55 + Math.sin(ps) * 0.12);
    const d = new THREE.Vector3(Math.sin(al) * Math.cos(ps), Math.cos(al), Math.sin(al) * Math.sin(ps));
    const t = new THREE.Vector3(-Math.sin(ps), 0, Math.cos(ps)), n = new THREE.Vector3().crossVectors(d, t).normalize();
    for (let k = 0; k < 9; k++) {
      const s = (k + 1.5) / 10, l = 0.4 * L * (1 - 0.6 * s), m = gl[Math.min(5, Math.floor(Math.pow(s, 1.3) * 6))];
      for (const sg of [-1, 1]) {
        const dir = d.clone().multiplyScalar(0.58).addScaledVector(t, sg * 0.81).normalize();
        leaf(g, m, V.copy(d).multiplyScalar(s * L).addScaledVector(dir, l * 0.5).add(base), dir, n, l * 0.16, l * 0.5, l * 0.045);
      }
    }
    leaf(g, gl[1], V.copy(d).multiplyScalar(L * 0.5).add(base), d, n, 0.03, L * 0.5, 0.02);
    leaf(g, gl[5], V.copy(d).multiplyScalar(L * 0.96).add(base), d, n, 0.06 * L, 0.16 * L, 0.035);
  }
  for (let i = 0; i < 8; i++) frond(0.95 + (i % 2) * 0.12, i / 8 * 6.283, 0.8);
  for (let i = 0; i < 7; i++) frond(0.5, i / 7 * 6.283 + 0.3, 1.0);
  for (let i = 0; i < 4; i++) frond(0.15, i / 4 * 6.283, 1.15);
  bake(plume, pm);

  /* ---------- animation ---------- */
  let nextBlink = 1.5, blinkStart = -9, nextOpen = 3, openStart = -9, openDur = 1, wp = 0;
  const pa = bg.attributes.position;
  function update(t, dt, ripple = true) {
    wp += dt;
    if (ripple) {
      for (const [vi, th, w, y0, z] of sk) pa.setY(vi, y0 + w * (0.07 * (Math.sin(th * 17 - wp * 1.5) * 0.6 + Math.sin(th * 29 + 1.3 - wp * 0.9) * 0.4) + 0.05 * Math.sin(z * 4.5 - wp * 2.2)));
      pa.needsUpdate = true; bg.computeVertexNormals();
    }
    rhinos.forEach((g, i) => { g.rotation.x = 0.1 + Math.sin(t * 1.5 + i) * 0.03; });
    plume.rotation.z = Math.cos(t * 0.9) * 0.02; plume.rotation.x = Math.sin(t * 1.1) * 0.02;
    if (t > nextBlink) { blinkStart = t; nextBlink = t + (Math.random() < 0.2 ? 0.35 : 2 + Math.random() * 3.5); }
    const bp = (t - blinkStart) / 0.16, bl = bp >= 0 && bp <= 1 ? 1 - 0.93 * Math.sin(Math.PI * bp) : 1;
    eyes.forEach(g => { g.scale.y = bl; });
    if (t > nextOpen) { openStart = t; openDur = 1 + Math.random() * 0.8; nextOpen = t + openDur + 2.5 + Math.random() * 4; }
    const op = (t - openStart) / openDur, open = op >= 0 && op <= 1 ? Math.pow(Math.sin(Math.PI * op), 0.7) * (0.8 + 0.2 * Math.sin(t * 12)) : 0;
    mouthO.visible = tongue.visible = open > 0.05;
    mouthO.scale.set(0.04 + 0.015 * open, 0.05 * open + 0.001, 0.025); tongue.scale.set(0.025, 0.02 * open + 0.001, 0.015); smile.position.y = 0.05 + 0.012 * open;
  }
  bunny.traverse(o => { if (o.isMesh) o.frustumCulled = false; });
  const materials = []; bunny.traverse(o => { if (o.isMesh && materials.indexOf(o.material) < 0) materials.push(o.material); });
  return { group: bunny, materials, update };
}
