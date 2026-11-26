/* ==========================================================================
   house.js — the 3-bedroom bungalow: geometry, materials, furniture, placement.
   Built from the supplied plan + elevations: stucco walls, stone piers, dark hip roof,
   front gable porch, chimney, back porch, interior walls with doorways, furniture, night lamps.

   LOCAL FRAME (before placement): front faces +Z, +X is the right side seen from the front,
   floor level is y = F. The group is rotated by HOUSE.rot and dropped on the flattened terrain pad
   at HOUSE.x/z (config.js), so in the world the front door faces west (-X) into the meadow.

   Public API:  const house = buildHouse({ scene, terrainH });
     house.colliders   world-space AABBs [{x0,x1,z0,z1}] (walls + furniture) for the player
     house.floorAt(x,z) floor height if (x,z) is on the house/porch/steps, else null
     house.spawn       { x, z, yaw, pitch }  where the character starts
     house.setNight(n) 0..1  lamps, wall lights and window glow
     house.update(elapsed)   wind sway of the tree
   ========================================================================== */
/* global THREE */
import { HOUSE, houseToWorld, mulberry32 } from './config.js';
import { PAD_Y, wind } from './environment.js';

/* ---- key dimensions (metres) ---- */
const F = 0.30;              // floor height above the ground pad
const CH = 2.75;             // ceiling height
const TOP = F + CH;          // underside of ceiling
const RE = TOP + 0.12;       // roof eave height (on top of the ceiling slab)
const XW = 8.0, ZW = 6.5;    // interior half-width / half-depth
const WT = 0.25, PT = 0.12;  // exterior / partition wall thickness
const DX = HOUSE.doorX;      // front door centre (local x)

/* ============================ materials & procedural textures ============================ */
const rng = mulberry32(7);
function canvasTex(size, draw, tile, srgb = true) {
  const c = document.createElement('canvas'); c.width = c.height = size;
  draw(c.getContext('2d'), size);
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8;
  if (srgb) t.encoding = THREE.sRGBEncoding;
  t.userData = { tile };
  return t;
}
function speckle(g, s, n, base, amt) {
  for (let i = 0; i < n; i++) {
    const v = Math.floor((rng() - 0.5) * amt);
    g.fillStyle = `rgba(${v > 0 ? 255 : 0},${v > 0 ? 255 : 0},${v > 0 ? 255 : 0},${Math.abs(v) / 255})`;
    g.fillRect(rng() * s, rng() * s, 1 + rng() * 2.5, 1 + rng() * 2.5);
  }
}
const T = {
  stucco: canvasTex(256, (g, s) => { g.fillStyle = '#c2aa7e'; g.fillRect(0, 0, s, s); speckle(g, s, 5000, 0, 46); }, 2.0),
  concrete: canvasTex(256, (g, s) => { g.fillStyle = '#8b877e'; g.fillRect(0, 0, s, s); speckle(g, s, 6000, 0, 60); }, 2.0),
  stone: canvasTex(512, (g, s) => {
    g.fillStyle = '#6b5b44'; g.fillRect(0, 0, s, s);
    const pal = ['#a08256', '#8f7048', '#b09566', '#7a623f', '#a58a62', '#86704f', '#b59d73'];
    const rows = 10, rh = s / rows;
    for (let r = 0; r < rows; r++) {
      let x = -rng() * 60;
      while (x < s) {
        const w = 60 + rng() * 70;
        g.fillStyle = pal[Math.floor(rng() * pal.length)];
        g.fillRect(x + 2, r * rh + 2, w - 4, rh - 4);
        g.fillStyle = 'rgba(255,255,255,0.10)'; g.fillRect(x + 2, r * rh + 2, w - 4, 3);
        g.fillStyle = 'rgba(0,0,0,0.14)'; g.fillRect(x + 2, (r + 1) * rh - 6, w - 4, 4);
        x += w;
      }
    }
    speckle(g, s, 3000, 0, 50);
  }, 1.2),
  roof: canvasTex(256, (g, s) => {
    g.fillStyle = '#24262b'; g.fillRect(0, 0, s, s);
    const cols = 4, rows = 6, cw = s / cols, rh = s / rows;
    for (let r = -1; r < rows; r++) for (let c = -1; c <= cols; c++) {
      const x = c * cw + (r % 2 ? cw / 2 : 0), y = r * rh, v = 58 + Math.floor(rng() * 18);
      g.fillStyle = `rgb(${v},${v + 2},${v + 6})`;
      g.beginPath(); g.moveTo(x + 2, y); g.lineTo(x + cw - 2, y); g.lineTo(x + cw - 2, y + rh * 1.4); g.quadraticCurveTo(x + cw / 2, y + rh * 1.9, x + 2, y + rh * 1.4); g.closePath(); g.fill();
      g.fillStyle = 'rgba(255,255,255,0.07)'; g.fillRect(x + 4, y + 2, cw - 8, 4);
    }
  }, 1.0),
  wood: canvasTex(256, (g, s) => {
    const pw = s / 4;
    for (let p = 0; p < 4; p++) {
      let y = -rng() * 120;
      while (y < s) {
        const l = 100 + rng() * 120, v = 100 + Math.floor(rng() * 36);
        g.fillStyle = `rgb(${v + 52},${v + 12},${v - 36})`; g.fillRect(p * pw + 1, y + 1, pw - 2, l - 2);
        for (let k = 0; k < 6; k++) { g.fillStyle = 'rgba(40,20,5,0.07)'; g.fillRect(p * pw + 3 + rng() * (pw - 8), y, 1.5, l); }
        y += l;
      }
    }
  }, 2.0),
  tile: canvasTex(256, (g, s) => {
    g.fillStyle = '#9d968a'; g.fillRect(0, 0, s, s);
    const n = 4, w = s / n;
    for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) { const v = 200 + Math.floor(rng() * 14); g.fillStyle = `rgb(${v},${v - 6},${v - 18})`; g.fillRect(i * w + 3, j * w + 3, w - 6, w - 6); }
  }, 1.6),
  door: canvasTex(128, (g, s) => {
    g.fillStyle = '#6e3416'; g.fillRect(0, 0, s, s);
    for (let i = 0; i < 6; i++) { const v = Math.floor(rng() * 24); g.fillStyle = `rgb(${120 + v},${58 + v / 2},${26})`; g.fillRect(i * s / 6 + 2, 0, s / 6 - 4, s); }
  }, 1.0)
};
const std = (o, tex) => { const m = new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.9, metalness: 0 }, o)); if (tex) { m.map = tex; m.userData.tile = tex.userData.tile; } return m; };
const WARM = [];
const M = {
  stucco: std({ roughness: 0.95 }, T.stucco), concrete: std({ roughness: 0.95 }, T.concrete), stone: std({ roughness: 0.92 }, T.stone),
  roof: std({ roughness: 0.55, metalness: 0.1, side: THREE.DoubleSide }, T.roof),
  wood: std({ roughness: 0.6 }, T.wood), tile: std({ roughness: 0.35 }, T.tile), door: std({ roughness: 0.55 }, T.door),
  paint: std({ color: 0xd8cdb6 }), ceiling: std({ color: 0xe0dacc }), trim: std({ color: 0xcfc4a8, roughness: 0.8 }),
  frame: std({ color: 0x1f2124, roughness: 0.5, metalness: 0.3 }), metal: std({ color: 0x2a2c30, roughness: 0.45, metalness: 0.6 }),
  steel: std({ color: 0xa9adb2, roughness: 0.35, metalness: 0.8 }),
  glass: std({ color: 0x9fb4bd, roughness: 0.05, metalness: 0.1, transparent: true, opacity: 0.22, depthWrite: false }),
  white: std({ color: 0xe4e4de, roughness: 0.3 }), black: std({ color: 0x0c0c0e, roughness: 0.3 }),
  sofa: std({ color: 0x6c6a68 }), rug: std({ color: 0x4e4a47, roughness: 1 }), darkwood: std({ color: 0x4a2c18, roughness: 0.6 }),
  bedding: std({ color: 0xd8d3c8 }), navy: std({ color: 0x353b63 }), counter: std({ color: 0x8a867f, roughness: 0.4 }),
  cabinet: std({ color: 0x6b4228, roughness: 0.6 }), curtain: std({ color: 0xd9cfb8, roughness: 1 }),
  pot: std({ color: 0x7a4b32 }), leaf: std({ color: 0x1f4a22, roughness: 1 }), leaf2: std({ color: 0x2f5724, roughness: 1 }),
  bark: std({ color: 0x4d3a28 }), prod: std({ color: 0xb06a3a }),
  lamp: new THREE.MeshStandardMaterial({ color: 0xfff1d0, emissive: 0xffbe6a, emissiveIntensity: 0, roughness: 0.6 })
};

['stucco', 'paint', 'trim', 'ceiling', 'concrete', 'stone', 'wood', 'tile', 'white'].forEach(k => { M[k].emissive.set(0x6b5a45); WARM.push(M[k]); });

/* ============================ geometry batching ============================
   Everything static is merged into one mesh per material (≈ 25 draw calls for the whole house).
   Textures are tiled in metres, using world-aligned UVs so stucco and stone run continuously. */
class Mesher {
  constructor() { this.b = new Map(); }
  bucket(m) { let k = this.b.get(m); if (!k) { k = { pos: [], nor: [], uv: [] }; this.b.set(m, k); } return k; }
  tri(k, a, b, c, n, ua, ub, uc) { k.pos.push(...a, ...b, ...c); k.nor.push(...n, ...n, ...n); k.uv.push(...ua, ...ub, ...uc); }
  /* axis-aligned box; `m` is one material or { px, nx, py, ny, pz, nz, def } (null = skip face) */
  box(x0, x1, y0, y1, z0, z1, m) {
    const mm = f => (m instanceof THREE.Material) ? m : (f in m ? m[f] : m.def);
    const faces = [
      ['px', [1, 0, 0], [[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], p => [-p[2], p[1]]],
      ['nx', [-1, 0, 0], [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], p => [p[2], p[1]]],
      ['py', [0, 1, 0], [[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], p => [p[0], -p[2]]],
      ['ny', [0, -1, 0], [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], p => [p[0], p[2]]],
      ['pz', [0, 0, 1], [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], p => [p[0], p[1]]],
      ['nz', [0, 0, -1], [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], p => [-p[0], p[1]]]
    ];
    for (const [f, n, q, uvf] of faces) {
      const mat = mm(f); if (!mat) continue;
      const tile = (mat.userData && mat.userData.tile) || 1, k = this.bucket(mat);
      const u = q.map(p => uvf(p).map(v => v / tile));
      this.tri(k, q[0], q[1], q[2], n, u[0], u[1], u[2]); this.tri(k, q[0], q[2], q[3], n, u[0], u[2], u[3]);
    }
  }
  /* planar polygon (fan); first edge is the "along" axis for UVs; normal forced upward-ish */
  poly(m, v, flip = false) {
    const A = new THREE.Vector3(...v[0]), B = new THREE.Vector3(...v[1]), C = new THREE.Vector3(...v[2]);
    let n = new THREE.Vector3().crossVectors(B.clone().sub(A), C.clone().sub(A)).normalize(); if (flip) n.negate();
    const e1 = B.clone().sub(A).normalize(), e2 = new THREE.Vector3().crossVectors(n, e1);
    const tile = (m.userData && m.userData.tile) || 1, k = this.bucket(m);
    const uv = v.map(p => { const d = new THREE.Vector3(...p).sub(A); return [d.dot(e1) / tile, d.dot(e2) / tile]; });
    for (let i = 1; i < v.length - 1; i++) {
      const ok = new THREE.Vector3().crossVectors(new THREE.Vector3(...v[i]).sub(A), new THREE.Vector3(...v[i + 1]).sub(A)).dot(n) > 0;
      if (ok) this.tri(k, v[0], v[i], v[i + 1], n.toArray(), uv[0], uv[i], uv[i + 1]);
      else this.tri(k, v[0], v[i + 1], v[i], n.toArray(), uv[0], uv[i + 1], uv[i]);
    }
  }
  /* bake any three.js geometry through a matrix (rotated trims, spheres, cylinders) */
  geo(g, m, matrix) {
    g = (g.index ? g.toNonIndexed() : g.clone()); if (matrix) g.applyMatrix4(matrix);
    const k = this.bucket(m); k.pos.push(...g.attributes.position.array); k.nor.push(...g.attributes.normal.array);
    k.uv.push(...(g.attributes.uv ? g.attributes.uv.array : new Float32Array(g.attributes.position.count * 2)));
  }
  build(parent, castShadowFor = m => m !== M.glass) {
    this.b.forEach((k, m) => {
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(k.pos, 3));
      g.setAttribute('normal', new THREE.Float32BufferAttribute(k.nor, 3));
      g.setAttribute('uv', new THREE.Float32BufferAttribute(k.uv, 2));
      const mesh = new THREE.Mesh(g, m);
      mesh.castShadow = castShadowFor(m); mesh.receiveShadow = m !== M.glass && m !== M.lamp;
      if (m === M.glass) mesh.renderOrder = 2;
      parent.add(mesh);
    });
  }
}
const mx = (x, y, z, ry = 0, rz = 0) => new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(0, ry, rz)), new THREE.Vector3(1, 1, 1));

/* ============================ the build ============================ */
export function buildHouse({ scene, terrainH }) {
  const group = new THREE.Group();
  group.position.set(HOUSE.x, PAD_Y, HOUSE.z);
  group.rotation.y = HOUSE.rot;                   // local +Z (front) -> world -X (west)
  const S = new Mesher();                          // static, shadow-casting
  const colliders = [];                            // local-space boxes
  const col = (x0, x1, z0, z1) => colliders.push({ x0: Math.min(x0, x1), x1: Math.max(x0, x1), z0: Math.min(z0, z1), z1: Math.max(z0, z1) });
  const floors = [];                               // walkable surfaces: { x0,x1,z0,z1,y }
  const floor = (x0, x1, z0, z1, y) => floors.push({ x0, x1, z0, z1, y });

  /* ---------- foundation + floor ---------- */
  S.box(-XW - WT - 0.1, XW + WT + 0.1, -0.6, F, -ZW - WT - 0.1, ZW + WT + 0.1, { def: M.concrete });
  floor(-XW - WT, XW + WT, -ZW - WT, ZW + WT, F);
  const wood = (x0, x1, z0, z1) => S.box(x0, x1, F, F + 0.012, z0, z1, { def: M.wood, ny: null });
  const tiled = (x0, x1, z0, z1) => S.box(x0, x1, F, F + 0.012, z0, z1, { def: M.tile, ny: null });
  wood(-3.5, 8, 0.5, 6.5); wood(-3.5, 0, -6.5, 0.5); wood(0, 4, -2.5, 0.5);        // living, dining + hall
  tiled(0, 4, -6.5, -2.5);                                                          // kitchen
  wood(-8, -3.5, -6.5, -2.5); tiled(-8, -3.5, -2.5, 0.5);                          // bedroom 2, shared bathroom
  wood(-8, -3.5, 2.8, 6.5); wood(-5.5, -3.5, 0.5, 2.8); tiled(-8, -5.5, 0.5, 2.8); // master + en-suite
  wood(4, 8, -6.5, -2.5); tiled(4, 8, -2.5, 0.5);                                  // bedroom 3, utility
  S.box(-XW, XW, TOP, TOP + 0.12, -ZW, ZW, { def: M.ceiling });                    // ceiling slab (overhang added below)

  /* ---------- walls with openings ----------
     ax 'x': wall runs along X at z = at ;  ax 'z': runs along Z at x = at.
     s = position along the wall, d = depth from the wall centre (+ = outward side). */
  function wb(ax, at, out, s0, s1, y0, y1, d0, d1, m) {
    const a = out > 0 ? [d0, d1] : [-d1, -d0];
    if (ax === 'x') S.box(s0, s1, y0, y1, at + a[0], at + a[1], faceMap(ax, out, m));
    else S.box(at + a[0], at + a[1], y0, y1, s0, s1, faceMap(ax, out, m));
  }
  /* m = {out, in, def}: map to px/nx/pz/nz depending on which way the wall faces */
  function faceMap(ax, out, m) {
    if (m instanceof THREE.Material) return m;
    const r = { def: m.def || m.out };
    if (ax === 'x') { r[out > 0 ? 'pz' : 'nz'] = m.out; r[out > 0 ? 'nz' : 'pz'] = m.in; }
    else { r[out > 0 ? 'px' : 'nx'] = m.out; r[out > 0 ? 'nx' : 'px'] = m.in; }
    return r;
  }
  const EXT = { out: M.stucco, in: M.paint, def: M.stucco }, INT = { out: M.paint, in: M.paint, def: M.paint };
  /* openings: { c, w, sill, head } (sill/head above floor). Pieces: full-height between, under-sill and over-head at each. */
  function wall(ax, at, out, s0, s1, th, mat, openings = [], extra = {}) {
    const a = at, ops = openings.slice().sort((p, q) => p.c - q.c), h = th / 2;
    const piece = (p0, p1, y0, y1, solid) => {
      if (p1 - p0 < 1e-3) return;
      wb(ax, a, out, p0, p1, y0, y1, -h, h, mat);
      if (solid) { if (ax === 'x') col(p0, p1, a - h, a + h); else col(a - h, a + h, p0, p1); }
    };
    let cur = s0;
    for (const o of ops) {
      const o0 = o.c - o.w / 2, o1 = o.c + o.w / 2;
      piece(cur, o0, F, TOP, true);
      if (o.sill > 0) piece(o0, o1, F, F + o.sill, true);
      piece(o0, o1, F + o.head, TOP, false);
      if (o.closed) { if (ax === 'x') col(o0, o1, a - h, a + h); else col(a - h, a + h, o0, o1); }
      cur = o1;
    }
    piece(cur, s1, F, TOP, true);
  }
  const win = (c, w, sill = 0.9, head = 2.1) => ({ c, w, sill, head, window: true });
  const door = (c, w = 1.0, closed = false) => ({ c, w, sill: 0, head: 2.1, closed, door: true });

  const W = XW + WT / 2, D = ZW + WT / 2;  // exterior wall centre lines (8.125, 6.625)
  const front = [win(-5.75, 1.6), { c: DX, w: 1.1, sill: 0, head: 2.15, front: true }, win(5.5, 2.0)];
  const back = [win(-5.75, 1.4), door(-1.0, 1.0, true), win(2.6, 1.2, 1.1, 2.1), win(6.0, 1.4)];
  const west = [win(-5.5, 1.0), win(-1.0, 0.6, 1.5), win(1.6, 0.6, 1.5), win(5.3, 1.2)];
  const east = [win(-5.5, 1.0), win(-1.0, 0.6, 1.5), win(3.5, 1.6)];
  wall('x', D, +1, -XW - WT, XW + WT, WT, EXT, front);
  wall('x', -D, -1, -XW - WT, XW + WT, WT, EXT, back);
  wall('z', -W, -1, -ZW, ZW, WT, EXT, west);
  wall('z', W, +1, -ZW, ZW, WT, EXT, east);

  /* interior partitions (all doorways are open, 1.0 m wide) */
  wall('z', -3.5, 1, -ZW, ZW, PT, INT, [door(-3.3), door(-1.0), door(1.6)]);   // left wing / open-plan divider
  wall('z', 4.0, 1, -ZW, 0.5, PT, INT, [door(-3.3), door(-1.0)]);              // bedroom 3 + utility
  wall('x', -2.5, 1, -XW, -3.5, PT, INT); wall('x', 0.5, 1, -XW, -3.5, PT, INT);
  wall('x', -2.5, 1, 4.0, XW, PT, INT);   wall('x', 0.5, 1, 4.0, XW, PT, INT);
  wall('z', -5.5, 1, 0.5, 2.8, PT, INT);                                       // en-suite
  wall('x', 2.8, 1, -XW, -5.5, PT, INT, [door(-7.0, 0.9)]);

  /* ---------- window / door dressing ---------- */
  const lampPoints = [];
  function dress(ax, at, out, ops) {
    for (const o of ops) {
      const s0 = o.c - o.w / 2, s1 = o.c + o.w / 2;
      if (o.window) {
        const y0 = F + o.sill, y1 = F + o.head, b = 0.05;
        wb(ax, at, out, s0, s1, y0, y1, -0.012, 0.012, M.glass);
        wb(ax, at, out, s0, s1, y0, y0 + b, -0.07, 0.07, M.frame); wb(ax, at, out, s0, s1, y1 - b, y1, -0.07, 0.07, M.frame);
        wb(ax, at, out, s0, s0 + b, y0, y1, -0.07, 0.07, M.frame); wb(ax, at, out, s1 - b, s1, y0, y1, -0.07, 0.07, M.frame);
        wb(ax, at, out, o.c - 0.02, o.c + 0.02, y0, y1, -0.05, 0.05, M.frame);
        // cream surround, lintel and projecting sill on the outside face
        const t = 0.1, dd = WT / 2;
        wb(ax, at, out, s0 - t, s1 + t, y1, y1 + t, dd - 0.02, dd + 0.05, M.trim);
        wb(ax, at, out, s0 - t, s0, y0 - 0.08, y1, dd - 0.02, dd + 0.05, M.trim); wb(ax, at, out, s1, s1 + t, y0 - 0.08, y1, dd - 0.02, dd + 0.05, M.trim);
        wb(ax, at, out, s0 - t, s1 + t, y0 - 0.08, y0, dd - 0.02, dd + 0.12, M.trim);
        if (o.w > 1.3 && o.sill < 1) {            // curtains inside the bigger windows
          wb(ax, at, out, s0 + 0.02, s0 + 0.3, y0 - 0.1, y1 + 0.2, -0.28, -0.16, M.curtain); wb(ax, at, out, s1 - 0.3, s1 - 0.02, y0 - 0.1, y1 + 0.2, -0.28, -0.16, M.curtain);
        }
      } else if (o.door) {                         // back door: closed, wooden with a glass lite
        wb(ax, at, out, s0, s1, F, F + o.head, -0.04, 0.04, M.door);
        wb(ax, at, out, s0 + 0.2, s1 - 0.2, F + 1.2, F + 1.9, 0.035, 0.05, M.glass);
        wb(ax, at, out, s0 - 0.05, s0, F, F + o.head + 0.05, -0.1, 0.1, M.frame); wb(ax, at, out, s1, s1 + 0.05, F, F + o.head + 0.05, -0.1, 0.1, M.frame);
        wb(ax, at, out, s0 - 0.05, s1 + 0.05, F + o.head, F + o.head + 0.05, -0.1, 0.1, M.frame);
      }
    }
  }
  dress('x', D, +1, front.filter(o => o.window)); dress('x', -D, -1, back);
  dress('z', -W, -1, west); dress('z', W, +1, east);

  /* ---------- front door (open, leaf swung against the inside wall) + stone piers ---------- */
  {
    const d0 = DX - 0.55, d1 = DX + 0.55, y1 = F + 2.15, fz = D;
    S.box(d0 - 0.06, d0, F, y1 + 0.06, fz - 0.14, fz + 0.14, { def: M.darkwood });
    S.box(d1, d1 + 0.06, F, y1 + 0.06, fz - 0.14, fz + 0.14, { def: M.darkwood });
    S.box(d0 - 0.06, d1 + 0.06, y1, y1 + 0.06, fz - 0.14, fz + 0.14, { def: M.darkwood });
    S.geo(new THREE.BoxGeometry(1.0, 2.1, 0.05), M.door, mx(d0 + 0.02, F + 1.05, fz - 0.55, Math.PI / 2).multiply(new THREE.Matrix4().makeTranslation(0.5, 0, 0)));
    S.box(d0 + 0.02 - 0.03, d0 + 0.02 + 0.03, F + 0.95, F + 1.05, fz - 1.0, fz - 0.9, M.steel);
    for (const sx of [DX - 1.55, DX + 1.55]) {                 // stone piers either side of the door
      S.box(sx - 0.4, sx + 0.4, F, TOP, fz + 0.1, fz + 0.2, { def: M.stone });
      S.box(sx - 0.05, sx + 0.05, F + 1.7, F + 2.0, fz + 0.2, fz + 0.3, M.lamp);        // sconce
    }
    for (const sx of [-7.8, 7.8]) S.box(sx - 0.55, sx + 0.55, F, TOP, fz - 0.14, fz + 0.2, { def: M.stone }); // corner quoins
  }

  /* ---------- front porch: slab, steps, stone columns, gable roof ---------- */
  {
    const px0 = DX - 2.5, px1 = DX + 2.5, pz0 = D + 0.12, pz1 = pz0 + 2.7;
    S.box(px0, px1, -0.6, F, pz0 - 0.1, pz1, { def: M.concrete }); floor(px0, px1, pz0, pz1, F);
    S.box(DX - 1.8, DX + 1.8, -0.6, 0.15, pz1, pz1 + 0.5, { def: M.concrete }); floor(DX - 1.8, DX + 1.8, pz1, pz1 + 0.5, 0.15);
    for (const cx of [DX - 2.2, DX + 2.2]) {
      S.box(cx - 0.3, cx + 0.3, F, F + 2.6, pz1 - 0.55, pz1 - 0.05, { def: M.stone });
      S.box(cx - 0.36, cx + 0.36, F + 2.6, F + 2.72, pz1 - 0.61, pz1 + 0.01, { def: M.trim });
      col(cx - 0.3, cx + 0.3, pz1 - 0.55, pz1 - 0.05);
    }
    // gable roof: two planes, rising to a ridge along Z; they run back into the main roof so the valleys form themselves
    const pe = DX, hw = 2.75, ey = RE - 0.1, ry = ey + hw * Math.tan(30 * Math.PI / 180), zf = pz1 + 0.25, zb = 3.0;
    S.poly(M.roof, [[pe - hw, ey, zf], [pe, ry, zf], [pe, ry, zb], [pe - hw, ey, zb]]);
    S.poly(M.roof, [[pe, ry, zf], [pe + hw, ey, zf], [pe + hw, ey, zb], [pe, ry, zb]]);
    S.poly(M.stucco, [[pe - hw, ey, zf - 0.02], [pe + hw, ey, zf - 0.02], [pe, ry, zf - 0.02]]);           // gable end
    S.box(pe - 2.6, pe + 2.6, ey - 0.12, ey - 0.04, pz0, zf, { def: M.ceiling });                         // porch soffit
    const ang = 30 * Math.PI / 180, L = hw / Math.cos(ang);
    for (const sgn of [-1, 1]) {
      const m = new THREE.Matrix4().compose(new THREE.Vector3(pe + sgn * hw / 2, (ey + ry) / 2, zf + 0.02), new THREE.Quaternion().setFromEuler(new THREE.Euler(0, 0, -sgn * ang)), new THREE.Vector3(1, 1, 1));
      S.geo(new THREE.BoxGeometry(L + 0.1, 0.2, 0.08), M.trim, m);                                       // barge boards
    }
  }

  /* ---------- back porch ---------- */
  {
    const bx0 = -3.0, bx1 = 1.0, bz1 = -D - 0.12, bz0 = bz1 - 2.5;
    S.box(bx0, bx1, -0.6, F, bz0, bz1 + 0.1, { def: M.concrete }); floor(bx0, bx1, bz0, bz1, F);
    S.box(bx0 + 0.3, bx1 - 0.3, -0.6, 0.15, bz0 - 0.45, bz0, { def: M.concrete }); floor(bx0 + 0.3, bx1 - 0.3, bz0 - 0.45, bz0, 0.15);
    for (const px of [bx0 + 0.15, bx1 - 0.15]) { S.box(px - 0.1, px + 0.1, F, F + 2.4, bz0 + 0.05, bz0 + 0.25, { def: M.trim }); col(px - 0.1, px + 0.1, bz0 + 0.05, bz0 + 0.25); }
    S.box(bx0 - 0.2, bx1 + 0.2, F + 2.4, F + 2.5, bz0 - 0.1, bz1, { def: M.roof });                       // low shed roof
  }

  /* ---------- hip roof ---------- */
  const Ex = XW + WT + 0.6, Ez = ZW + WT + 0.6, pitch = 25 * Math.PI / 180, RT = RE + Ez * Math.tan(pitch), rl = Ex - Ez;
  {
    const A = [-Ex, RE, -Ez], B = [Ex, RE, -Ez], C = [Ex, RE, Ez], Dd = [-Ex, RE, Ez], R1 = [-rl, RT, 0], R2 = [rl, RT, 0];
    S.poly(M.roof, [Dd, C, R2, R1]); S.poly(M.roof, [B, A, R1, R2]); S.poly(M.roof, [C, B, R2]); S.poly(M.roof, [A, Dd, R1]);
    S.box(-rl, rl, RT - 0.02, RT + 0.1, -0.12, 0.12, { def: M.metal });                                    // ridge cap
    S.box(-Ex, Ex, TOP - 0.1, TOP + 0.12, -Ez, Ez, { def: M.ceiling, py: null });                           // soffit under the overhang
    // fascia + gutters round the eaves, downspouts at two corners
    const f = 0.06, fy0 = RE - 0.14, fy1 = RE + 0.1;
    S.box(-Ex - f, Ex + f, fy0, fy1, Ez, Ez + f, { def: M.metal }); S.box(-Ex - f, Ex + f, fy0, fy1, -Ez - f, -Ez, { def: M.metal });
    S.box(Ex, Ex + f, fy0, fy1, -Ez, Ez, { def: M.metal }); S.box(-Ex - f, -Ex, fy0, fy1, -Ez, Ez, { def: M.metal });
    for (const sx of [-8.31, 8.31]) S.box(sx - 0.04, sx + 0.04, 0, fy0, -6.85, -6.77, { def: M.metal });
  }
  /* chimney on the back slope (stone), cap on top */
  { const cx = -2.6, cz = -1.9; S.box(cx - 0.45, cx + 0.45, RE + 0.3, RE + 3.75, cz - 0.45, cz + 0.45, { def: M.stone }); S.box(cx - 0.55, cx + 0.55, RE + 3.75, RE + 3.85, cz - 0.55, cz + 0.55, { def: M.metal }); S.box(cx - 0.3, cx + 0.3, RE + 3.85, RE + 4.0, cz - 0.3, cz + 0.3, { def: M.metal }); }
  /* A/C unit on the back wall */
  S.box(6.9, 7.9, 0, 0.75, -D - 0.55, -D - 0.2, { def: M.steel, nz: M.steel }); col(6.9, 7.9, -D - 0.55, -D - 0.2);

  /* ---------- furniture (boxes; recognisable, cheap) ---------- */
  const fb = (x0, x1, z0, z1, y0, y1, m, solid = false) => { S.box(x0, x1, F + y0, F + y1, z0, z1, m instanceof THREE.Material ? m : { def: m }); if (solid) col(x0, x1, z0, z1); };
  const bed = (hx, cz, dir, pillowM) => {       // head against a side wall at x = hx, dir = +1 (extends +x) or -1
    const a = hx, b = hx + dir * 2.1, z0 = cz - 0.8, z1 = cz + 0.8;
    fb(Math.min(a, b), Math.max(a, b), z0, z1, 0, 0.3, M.darkwood, true);
    fb(Math.min(a, b + dir * -0.05), Math.max(a, b + dir * -0.05), z0 + 0.03, z1 - 0.03, 0.3, 0.55, M.bedding);
    fb(Math.min(a, a + dir * 0.1), Math.max(a, a + dir * 0.1), z0, z1, 0, 1.0, M.darkwood);
    fb(Math.min(a + dir * 0.2, a + dir * 0.6), Math.max(a + dir * 0.2, a + dir * 0.6), z0 + 0.1, z0 + 0.7, 0.55, 0.65, M.white);
    fb(Math.min(a + dir * 0.2, a + dir * 0.6), Math.max(a + dir * 0.2, a + dir * 0.6), z1 - 0.7, z1 - 0.1, 0.55, 0.65, M.white);
    fb(Math.min(a + dir * 1.0, b), Math.max(a + dir * 1.0, b), z0 + 0.02, z1 - 0.02, 0.55, 0.6, pillowM);
  };
  // living room
  fb(2.6, 5.4, 1.9, 5.2, 0, 0.01, M.rug);
  fb(2.6, 2.9, 2.2, 5.0, 0, 0.9, M.sofa); fb(2.9, 3.8, 2.2, 5.0, 0, 0.45, M.sofa); fb(2.9, 3.8, 2.2, 2.4, 0.45, 0.65, M.sofa); fb(2.9, 3.8, 4.8, 5.0, 0.45, 0.65, M.sofa);
  fb(2.9, 4.8, 1.4, 2.2, 0, 0.45, M.sofa); col(2.6, 3.8, 2.2, 5.0); col(2.9, 4.8, 1.4, 2.2);
  fb(4.6, 5.6, 3.0, 4.2, 0, 0.4, M.wood, true);
  fb(7.4, 7.95, 2.5, 4.7, 0, 0.5, M.darkwood, true); fb(7.84, 7.9, 2.8, 4.4, 0.85, 1.75, M.black);
  fb(2.4, 2.5, 5.4, 5.5, 0, 1.5, M.metal); fb(2.25, 2.65, 5.25, 5.65, 1.5, 1.7, M.lamp);
  fb(7.4, 7.8, 5.6, 6.0, 0, 0.4, M.pot, true); fb(7.35, 7.85, 5.55, 6.05, 0.4, 1.2, M.leaf);
  // dining
  fb(-2.8, -0.9, -5.6, -4.4, 0.72, 0.76, M.wood);
  for (const [lx, lz] of [[-2.75, -5.55], [-0.95, -5.55], [-2.75, -4.45], [-0.95, -4.45]]) fb(lx - 0.04, lx + 0.04, lz - 0.04, lz + 0.04, 0, 0.72, M.darkwood);
  col(-2.8, -0.9, -5.6, -4.4);
  for (const cx of [-2.4, -1.3]) for (const [cz, bz] of [[-6.2, -6.35], [-3.8, -3.65]]) { fb(cx - 0.22, cx + 0.22, cz - 0.22, cz + 0.22, 0.42, 0.47, M.darkwood); fb(cx - 0.22, cx + 0.22, bz - 0.02, bz + 0.02, 0.47, 0.95, M.darkwood); fb(cx - 0.2, cx - 0.16, cz - 0.2, cz - 0.16, 0, 0.42, M.darkwood); fb(cx + 0.16, cx + 0.2, cz + 0.16, cz + 0.2, 0, 0.42, M.darkwood); }
  fb(-3.4, -3.0, -3.0, -2.0, 0, 0.9, M.darkwood, true);
  // kitchen
  fb(0.4, 3.3, -6.5, -5.9, 0, 0.88, M.cabinet, true); fb(0.4, 3.3, -6.5, -5.88, 0.88, 0.92, M.counter);
  fb(0.4, 1.9, -6.5, -6.15, 1.5, 2.2, M.cabinet); fb(2.0, 3.2, -6.5, -6.2, 0.92, 0.94, M.black);
  fb(3.3, 3.95, -6.45, -5.8, 0, 1.85, M.steel, true);
  fb(1.0, 3.0, -4.6, -3.8, 0, 0.88, M.cabinet, true); fb(0.95, 3.05, -4.65, -3.75, 0.88, 0.93, M.counter);
  fb(1.45, 1.55, -4.25, -4.15, 0.93, 1.1, M.steel);
  // bedrooms
  bed(-7.95, -3.8, +1, M.navy); fb(-7.95, -7.5, -5.1, -4.65, 0, 0.5, M.darkwood, true); fb(-4.5, -3.6, -6.45, -6.0, 0, 2.0, M.darkwood, true); fb(-7.1, -5.1, -5.2, -3.2, 0, 0.01, M.rug);
  bed(7.95, -3.8, -1, M.navy); fb(7.5, 7.95, -5.1, -4.65, 0, 0.5, M.darkwood, true); fb(4.1, 5.0, -6.45, -5.95, 0, 2.0, M.darkwood, true);
  bed(-7.95, 4.2, +1, M.bedding); fb(-7.95, -7.55, 2.9, 3.3, 0, 0.5, M.darkwood, true); fb(-7.95, -7.55, 5.1, 5.5, 0, 0.5, M.darkwood, true);
  fb(-4.05, -3.56, 3.8, 6.3, 0, 2.0, M.darkwood, true); fb(-5.5, -5.0, 3.6, 4.8, 0, 0.4, M.navy, true); fb(-7.1, -4.9, 3.0, 5.4, 0, 0.01, M.rug);
  // bathrooms (ceramic + glass shower cubicles)
  const wc = (x, z) => { fb(x - 0.2, x + 0.2, z - 0.1, z + 0.3, 0, 0.4, M.white); fb(x - 0.2, x + 0.2, z + 0.2, z + 0.35, 0.4, 0.85, M.white); col(x - 0.2, x + 0.2, z - 0.1, z + 0.35); };
  const shower = (x0, x1, z0, z1) => { fb(x0, x1, z0, z1, 0, 0.04, M.white); fb(x0, x1, z1 - 0.02, z1, 0.04, 2.0, M.glass); fb(x1 - 0.02, x1, z0, z1, 0.04, 2.0, M.glass); col(x0, x1, z0, z1); };
  shower(-8, -6.8, -2.5, -1.4); wc(-6.3, -0.05); fb(-5.0, -4.0, -2.45, -1.95, 0, 0.85, M.cabinet, true); fb(-5.0, -4.0, -2.45, -1.95, 0.85, 0.9, M.white); fb(-4.85, -4.15, -2.49, -2.47, 1.2, 1.9, M.steel);
  shower(-8, -7.0, 0.5, 1.5); wc(-6.2, 2.4); fb(-7.9, -7.4, 1.8, 2.6, 0, 0.85, M.cabinet, true);
  // utility: shelving
  for (const y of [0.3, 0.9, 1.5, 2.1]) fb(7.45, 7.95, -2.4, 0.4, y, y + 0.04, M.darkwood);
  col(7.45, 7.95, -2.4, 0.4);
  for (const [z, y] of [[-2.0, 0.34], [-1.0, 0.94], [-0.2, 0.94], [-1.6, 1.54], [0.0, 1.54]]) fb(7.55, 7.85, z - 0.2, z + 0.2, y, y + 0.28, M.prod);
  fb(4.1, 4.8, -2.45, -1.85, 0, 0.85, M.white, true);

  /* ---------- ceiling lamps ---------- */
  for (const [x, z] of [[2, 3.5], [0.5, -4.0], [0, -1.0], [-5.8, -4.4], [-6, 4.0], [6, -4.4], [-5.8, -1.0], [6, -1.0]]) S.box(x - 0.22, x + 0.22, TOP - 0.04, TOP, z - 0.22, z + 0.22, M.lamp);

  /* ---------- front path (pavers follow the ground) + shrubs + tree ---------- */
  const rp = mulberry32(31);
  for (let i = 0; i < 10; i++) {
    const lx = DX + (rp() - 0.5) * 0.25, lz = 10.6 + i * 0.85, w = 0.8 + rp() * 0.15;
    const pw = houseToWorld(lx, lz), wy = terrainH(pw.x, pw.z) - PAD_Y;
    S.box(lx - w / 2, lx + w / 2, wy - 0.06, wy + 0.035, lz - 0.3, lz + 0.3, { def: M.concrete });
  }
  const shrubs = [[-7.3, 7.35, 0.6], [-5.1, 7.4, 0.5], [-3.2, 7.35, 0.65], [3.9, 7.4, 0.55], [5.6, 7.35, 0.6], [7.4, 7.4, 0.5], [8.9, 5.0, 0.55], [8.9, -1.0, 0.6], [-8.9, 1.0, 0.6], [-8.9, 6.0, 0.5], [3.6, -9.2, 0.5], [-4.4, -7.4, 0.6]];
  shrubs.forEach(([x, z, r], i) => {
    const s = mulberry32(i * 17 + 3);
    for (let k = 0; k < 3; k++) {
      const g = new THREE.IcosahedronGeometry(r * (0.55 + s() * 0.3), 1);
      S.geo(g, k % 2 ? M.leaf2 : M.leaf, mx(x + (s() - 0.5) * r, F * 0.4 + r * 0.45 + s() * r * 0.3, z + (s() - 0.5) * r));
    }
  });
  S.build(group);

  /* tree at the front left of the facade (own group so the canopy can sway with the wind) */
  const canopy = new THREE.Group(), tx = -10.2, tz = 8.6, th = 2.6;
  {
    const T2 = new Mesher();
    T2.geo(new THREE.CylinderGeometry(0.08, 0.14, th, 7), M.bark, mx(tx, th / 2, tz));
    T2.build(group);
    const C = new Mesher(), rt = mulberry32(5);
    for (let k = 0; k < 5; k++) C.geo(new THREE.IcosahedronGeometry(0.9 + rt() * 0.5, 1), k % 2 ? M.leaf2 : M.leaf, mx((rt() - 0.5) * 1.3, 0.4 + rt() * 1.1, (rt() - 0.5) * 1.3));
    C.build(canopy); canopy.position.set(tx, th + 0.2, tz); group.add(canopy);
  }

  /* ---------- lamps: two warm interior lights + sconces, driven by setNight ---------- */
  const lights = [new THREE.PointLight(0xffc98a, 0, 16, 1.6), new THREE.PointLight(0xffc98a, 0, 11, 1.6)];
  lights[0].position.set(2.0, F + 2.3, -0.5); lights[1].position.set(-5.8, F + 2.3, 0.5);
  lights.forEach(l => group.add(l));
  scene.add(group);

  /* ---------- world-space queries ---------- */
  const toW = c => { const a = houseToWorld(c.x0, c.z0), b = houseToWorld(c.x1, c.z1); return { x0: Math.min(a.x, b.x), x1: Math.max(a.x, b.x), z0: Math.min(a.z, b.z), z1: Math.max(a.z, b.z) }; };
  const worldColliders = colliders.map(toW);
  const worldFloors = floors.map(f => Object.assign(toW(f), { y: PAD_Y + f.y }));
  function floorAt(x, z) {
    let y = null;
    for (const f of worldFloors) if (x >= f.x0 && x <= f.x1 && z >= f.z0 && z <= f.z1 && (y === null || f.y > y)) y = f.y;
    return y;
  }

  const sp = houseToWorld(DX, 17.5), hp = houseToWorld(DX, 0);                      // stand on the path, face the door
  const spawn = { x: sp.x, z: sp.z, yaw: Math.atan2(-(hp.x - sp.x), -(hp.z - sp.z)), pitch: 0.02 };

  function setNight(n) {
    M.lamp.emissiveIntensity = 1.7 * n;
    lights[0].intensity = 1.0 * n; lights[1].intensity = 0.9 * n;
    M.glass.opacity = 0.22 - 0.08 * n;
    /* a faint warm lift on the plaster/stone in daylight takes the blue edge off the sky-tinted ambient light */
    const day = 0.4 * (1 - n);
    WARM.forEach(m => { m.emissiveIntensity = day; });
  }
  function update(elapsed) {
    const tw = houseToWorld(tx, tz), g = wind.gustAt(tw.x, tw.z, elapsed), tilt = (0.5 * g + 0.2 * Math.sin(elapsed * 1.7)) * 0.04 * wind.strength;
    const wx = Math.cos(wind.angle), wz = Math.sin(wind.angle);          // world wind direction -> house-local
    const o = houseToWorld(0, 0), ex = houseToWorld(1, 0), ez = houseToWorld(0, 1);
    const lx = wx * (ex.x - o.x) + wz * (ex.z - o.z), lz = wx * (ez.x - o.x) + wz * (ez.z - o.z);
    canopy.rotation.z = -tilt * lx; canopy.rotation.x = tilt * lz;
  }
  setNight(0);
  return { group, colliders: worldColliders, floorAt, spawn, setNight, update };
}
