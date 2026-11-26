/* ==========================================================================
   cabins.js — 12 log cabins in the northern woods (see CABINS in layout.js for where).
   Modelled on the reference sheet: warm timber siding, dark shingle gable roof, stone foundation and chimney,
   a front porch with a timber-truss gable, railings, lanterns, a 1-bedroom / 1-bathroom interior with a living area
   and kitchen (about 8 m x 6 m = 48 m2).

   LOCAL FRAME (per cabin): +Z = front (porch + steps), +X = right seen from the front, y = 0 = top of the floor.
   Everything static is built into one Mesher (world-aligned UVs in metres) and baked into a handful of draw calls.

   Public API:  const cabins = createCabins({ scene, terrainH });
     cabins.colliders    world AABBs [{x0,x1,z0,z1}] (walls, furniture, porch rails) -> push into the player's collider list
     cabins.floorAt(x,z) floor height inside / on a cabin (porch, steps) else null
     cabins.list         [{ id, x, z, rot, spawn:{x,z,yaw,pitch} }]
     cabins.setNight(n)  0..1  lanterns + window glow
   ========================================================================== */
/* global THREE */
import { CABINS, cabinToWorld } from './layout.js';
import { mulberry32 } from './config.js';

/* ============================ procedural textures ============================ */
const rng0 = mulberry32(4242);
function canvasTex(size, draw) {
  const c = document.createElement('canvas'); c.width = c.height = size;
  draw(c.getContext('2d'), size);
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8; t.encoding = THREE.sRGBEncoding;
  return t;
}
function grain(g, x, y, w, h, n, dark) {
  for (let k = 0; k < n; k++) {
    g.strokeStyle = (rng0() < 0.6 ? 'rgba(45,22,8,' : 'rgba(255,205,150,') + (0.04 + rng0() * dark) + ')';
    g.lineWidth = 0.6 + rng0() * 1.3;
    const yy = y + 1.5 + rng0() * (h - 3); g.beginPath(); g.moveTo(x, yy);
    for (let xx = x; xx <= x + w; xx += 48) g.lineTo(xx, yy + (rng0() - 0.5) * 2.2);
    g.stroke();
  }
}
const TEX = {
  siding: canvasTex(512, (g, s) => {                          // horizontal boards, warm orange-brown, dark shadow gaps
    const rows = 7, h = s / rows;
    for (let r = 0; r < rows; r++) {
      const v = Math.floor((rng0() - 0.5) * 34);
      g.fillStyle = `rgb(${166 + v},${96 + v * 0.7},${50 + v * 0.4})`; g.fillRect(0, r * h, s, h);
      grain(g, 0, r * h, s, h, 30, 0.12);
      if (rng0() < 0.45) { const kx = rng0() * s, ky = r * h + h * (0.3 + rng0() * 0.4); g.fillStyle = 'rgba(55,25,8,0.35)'; g.beginPath(); g.ellipse(kx, ky, 5 + rng0() * 4, 2.5 + rng0() * 2, 0, 0, 6.3); g.fill(); }
      g.fillStyle = 'rgba(22,10,3,0.55)'; g.fillRect(rng0() * s, r * h, 2, h);                  // butt joint
      g.fillStyle = 'rgba(18,8,2,0.78)'; g.fillRect(0, (r + 1) * h - 3, s, 3);                  // gap
      g.fillStyle = 'rgba(255,225,175,0.17)'; g.fillRect(0, r * h, s, 1.5);
    }
  }),
  inside: canvasTex(512, (g, s) => {                          // lighter pine boards for the interior
    const rows = 8, h = s / rows;
    for (let r = 0; r < rows; r++) {
      const v = Math.floor((rng0() - 0.5) * 22);
      g.fillStyle = `rgb(${206 + v},${158 + v},${98 + v})`; g.fillRect(0, r * h, s, h);
      grain(g, 0, r * h, s, h, 18, 0.1);
      g.fillStyle = 'rgba(70,40,14,0.5)'; g.fillRect(0, (r + 1) * h - 2, s, 2);
    }
  }),
  floor: canvasTex(512, (g, s) => {                           // wide plank floor
    const rows = 5, h = s / rows;
    for (let r = 0; r < rows; r++) {
      let x = -rng0() * 200;
      while (x < s) {
        const w = 220 + rng0() * 200, v = Math.floor((rng0() - 0.5) * 26);
        g.fillStyle = `rgb(${184 + v},${124 + v},${70 + v})`; g.fillRect(x, r * h, w, h);
        grain(g, x, r * h, w, h, 20, 0.12);
        g.fillStyle = 'rgba(30,14,4,0.6)'; g.fillRect(x, r * h, 2, h); g.fillRect(x, (r + 1) * h - 2, w, 2);
        x += w;
      }
    }
  }),
  deck: canvasTex(512, (g, s) => {                            // porch decking
    const rows = 6, h = s / rows;
    for (let r = 0; r < rows; r++) {
      const v = Math.floor((rng0() - 0.5) * 26);
      g.fillStyle = `rgb(${170 + v},${104 + v * 0.8},${56 + v * 0.5})`; g.fillRect(0, r * h, s, h);
      grain(g, 0, r * h, s, h, 24, 0.14);
      g.fillStyle = 'rgba(20,9,3,0.7)'; g.fillRect(0, (r + 1) * h - 3, s, 3);
    }
  }),
  beam: canvasTex(256, (g, s) => {                            // dark structural timber
    g.fillStyle = '#5b351a'; g.fillRect(0, 0, s, s);
    for (let r = 0; r < 4; r++) { const v = Math.floor((rng0() - 0.5) * 18); g.fillStyle = `rgba(${v > 0 ? 255 : 0},${v > 0 ? 200 : 0},${v > 0 ? 140 : 0},${Math.abs(v) / 120})`; g.fillRect(0, r * s / 4, s, s / 4); }
    grain(g, 0, 0, s, s, 60, 0.18);
  }),
  roof: canvasTex(256, (g, s) => {                            // dark slate-grey shingles in staggered rows
    g.fillStyle = '#1d1f23'; g.fillRect(0, 0, s, s);
    const rows = 8, cols = 5, rh = s / rows, cw = s / cols;
    for (let r = -1; r < rows; r++) for (let c = -1; c <= cols; c++) {
      const x = c * cw + (r % 2 ? cw / 2 : 0), y = r * rh, v = 54 + Math.floor(rng0() * 24);
      g.fillStyle = `rgb(${v},${v + 3},${v + 9})`;
      g.beginPath(); g.moveTo(x + 1.5, y); g.lineTo(x + cw - 1.5, y); g.lineTo(x + cw - 1.5, y + rh * 1.5); g.quadraticCurveTo(x + cw / 2, y + rh * 1.95, x + 1.5, y + rh * 1.5); g.closePath(); g.fill();
      g.fillStyle = 'rgba(255,255,255,0.06)'; g.fillRect(x + 3, y + 2, cw - 6, 3);
      g.fillStyle = 'rgba(0,0,0,0.28)'; g.fillRect(x + 1.5, y + rh * 1.38, cw - 3, 3);
    }
  }),
  stone: canvasTex(512, (g, s) => {                           // dry-stone foundation, grey fieldstone
    g.fillStyle = '#34322e'; g.fillRect(0, 0, s, s);
    let y = 0;
    while (y < s) {
      const rh = 34 + rng0() * 26; let x = -rng0() * 70;
      while (x < s) {
        const w = 52 + rng0() * 70, v = 96 + Math.floor(rng0() * 60), warm = rng0() * 14;
        g.fillStyle = `rgb(${v + warm},${v + warm * 0.6},${v})`;
        const rr = 9; g.beginPath(); g.moveTo(x + 3 + rr, y + 3); g.arcTo(x + w - 3, y + 3, x + w - 3, y + rh - 3, rr); g.arcTo(x + w - 3, y + rh - 3, x + 3, y + rh - 3, rr); g.arcTo(x + 3, y + rh - 3, x + 3, y + 3, rr); g.arcTo(x + 3, y + 3, x + w - 3, y + 3, rr); g.fill();
        g.fillStyle = 'rgba(255,255,255,0.13)'; g.fillRect(x + 8, y + 5, w - 16, 3);
        g.fillStyle = 'rgba(0,0,0,0.22)'; g.fillRect(x + 8, y + rh - 8, w - 16, 4);
        for (let k = 0; k < 14; k++) { g.fillStyle = `rgba(${rng0() < 0.5 ? 0 : 255},${rng0() < 0.5 ? 0 : 255},${rng0() < 0.5 ? 0 : 255},0.06)`; g.fillRect(x + 4 + rng0() * (w - 8), y + 4 + rng0() * (rh - 8), 2 + rng0() * 3, 2 + rng0() * 3); }
        x += w;
      }
      y += rh;
    }
  })
};

/* ============================ materials ============================ */
const MATS = {};
function mat(name, o, tex, tile, tinted) {
  const m = new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.85, metalness: 0, vertexColors: true }, o));
  if (tex) m.map = tex;
  m.userData.tile = tile || 1; m.userData.tinted = !!tinted;
  MATS[name] = m; return m;
}
const M = {
  siding: mat('siding', { roughness: 0.78 }, TEX.siding, 1.0, true),
  inside: mat('inside', { roughness: 0.8, emissive: 0x2b1d10 }, TEX.inside, 1.0),
  floor: mat('floor', { roughness: 0.65, emissive: 0x2b1d10 }, TEX.floor, 1.2),
  deck: mat('deck', { roughness: 0.8 }, TEX.deck, 0.9, true),
  beam: mat('beam', { roughness: 0.75 }, TEX.beam, 0.6),
  roof: mat('roof', { roughness: 0.6, metalness: 0.1 }, TEX.roof, 1.1),
  stone: mat('stone', { roughness: 0.95 }, TEX.stone, 1.5),
  frame: mat('frame', { color: 0x1c1e21, roughness: 0.5, metalness: 0.3 }),
  glass: mat('glass', { color: 0xa9c4d2, roughness: 0.05, metalness: 0.1, transparent: true, opacity: 0.3, depthWrite: false, emissive: 0xffa94d, emissiveIntensity: 0 }),
  door: mat('door', { color: 0x5a2e16, roughness: 0.6 }),
  lamp: mat('lamp', { color: 0xfff1d0, emissive: 0xffb45a, emissiveIntensity: 0, roughness: 0.5 }),
  black: mat('black', { color: 0x15161a, roughness: 0.4, metalness: 0.5 }),
  white: mat('white', { color: 0xe6e4de, roughness: 0.35 }),
  counter: mat('counter', { color: 0x4a2c18, roughness: 0.55 }),
  cabinet: mat('cabinet', { color: 0x7a5434, roughness: 0.65 }),
  bedding: mat('bedding', { color: 0x4f6b4a, roughness: 1 }),
  linen: mat('linen', { color: 0xe9e3d3, roughness: 1 }),
  sofa: mat('sofa', { color: 0x68705a, roughness: 1 }),
  rug: mat('rug', { color: 0x6b3f2c, roughness: 1 }),
  pot: mat('pot', { color: 0x9a5a3a, roughness: 0.9 }),
  leaf: mat('leaf', { color: 0x2c5a26, roughness: 1 }),
  log: mat('log', { color: 0x8a5a32, roughness: 0.95 }),
  logEnd: mat('logEnd', { color: 0xd2a86a, roughness: 0.9 })
};
/* shade is lit by a blue sky only, so give every surface a warm self-light of its own colour (the house does the same); setNight() dims it again */
const EXTERIOR = [M.siding, M.deck, M.beam, M.roof, M.stone], INTERIOR = [];
Object.keys(M).forEach(k => {
  const mm = M[k]; if (k === 'lamp' || k === 'glass') return;
  if (mm.map) { mm.emissiveMap = mm.map; mm.emissive.setRGB(0.44, 0.38, 0.32); } else mm.emissive.copy(mm.color).multiplyScalar(0.5);
  if (!EXTERIOR.includes(mm)) INTERIOR.push(mm);
});

/* ============================ geometry batching ============================ */
const UP = [0, 1, 0];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const crs = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const nrm = a => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };

class Mesher {
  constructor() { this.b = new Map(); this.base = { x: 0, y: 0, z: 0, c: 1, s: 0 }; this.stack = []; this.tint = [1, 1, 1]; }
  bucket(m) { let k = this.b.get(m); if (!k) { k = { pos: [], nor: [], uv: [], col: [] }; this.b.set(m, k); } return k; }
  group(x, y, z, ang, fn) { this.stack.push({ x, y, z, c: Math.cos(ang), s: Math.sin(ang) }); fn(); this.stack.pop(); }
  tp(x, y, z) {
    for (let i = this.stack.length - 1; i >= 0; i--) { const t = this.stack[i], nx = t.x + x * t.c + z * t.s, nz = t.z - x * t.s + z * t.c; x = nx; z = nz; y += t.y; }
    const B = this.base; return [B.x + x * B.c + z * B.s, B.y + y, B.z - x * B.s + z * B.c];
  }
  tn(x, y, z) {
    for (let i = this.stack.length - 1; i >= 0; i--) { const t = this.stack[i], nx = x * t.c + z * t.s, nz = -x * t.s + z * t.c; x = nx; z = nz; }
    const B = this.base; return [x * B.c + z * B.s, y, -x * B.s + z * B.c];
  }
  /* one planar convex polygon, vertices given in local coords; `ref` (a point inside the solid) fixes the winding to face outward */
  face(m, pts, ref, uHint) {
    if (!m) return;
    let n = nrm(crs(sub(pts[1], pts[0]), sub(pts[2], pts[0])));
    if (ref) { const c = [0, 1, 2].map(i => (pts.reduce((s, p) => s + p[i], 0)) / pts.length); if (dot(n, sub(c, ref)) < 0) { pts = pts.slice().reverse(); n = [-n[0], -n[1], -n[2]]; } }
    let u, v;
    if (Math.abs(n[1]) < 0.8) { u = nrm(crs(UP, n)); v = UP; }
    else { const h = uHint || [1, 0, 0]; const d = dot(h, n); u = nrm([h[0] - n[0] * d, h[1] - n[1] * d, h[2] - n[2] * d]); v = crs(n, u); }
    const k = this.bucket(m), tile = m.userData.tile || 1, col = m.userData.tinted ? this.tint : [1, 1, 1];
    const P = pts.map(p => ({ w: this.tp(p[0], p[1], p[2]), uv: [dot(sub(p, pts[0]), u) / tile, dot(sub(p, pts[0]), v) / tile] }));
    const wn = this.tn(n[0], n[1], n[2]);
    for (let i = 1; i < P.length - 1; i++) for (const q of [P[0], P[i], P[i + 1]]) { k.pos.push(...q.w); k.nor.push(...wn); k.uv.push(...q.uv); k.col.push(...col); }
  }
  /* hexahedron from 8 verts (bottom ring 0-3, top ring 4-7) */
  convex(v, mm, uHint) {
    const ctr = [0, 1, 2].map(i => v.reduce((s, p) => s + p[i], 0) / v.length);
    const F = [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]];
    for (const f of F) {
      const pts = f.map(i => v[i]), n = nrm(crs(sub(pts[1], pts[0]), sub(pts[2], pts[0])));
      const fc = [0, 1, 2].map(i => pts.reduce((s, p) => s + p[i], 0) / 4), nn = dot(n, sub(fc, ctr)) < 0 ? [-n[0], -n[1], -n[2]] : n;
      const mt = typeof mm === 'function' ? mm(nn) : mm; this.face(mt, pts, ctr, uHint);
    }
  }
  box(x0, x1, y0, y1, z0, z1, m) {
    const v = [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], [x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]];
    const pick = n => {
      if (m instanceof THREE.Material) return m;
      const ax = Math.abs(n[0]) > 0.5 ? (n[0] > 0 ? 'px' : 'nx') : Math.abs(n[1]) > 0.5 ? (n[1] > 0 ? 'py' : 'ny') : (n[2] > 0 ? 'pz' : 'nz');
      return ax in m ? m[ax] : m.def;
    };
    this.convex(v, pick);
  }
  /* straight timber from p0 to p1 with a w x h cross-section (h is measured roughly "up") */
  beam(p0, p1, w, h, m) {
    const d = nrm(sub(p1, p0)); let side = crs(UP, d); if (Math.hypot(...side) < 1e-3) side = [1, 0, 0]; side = nrm(side);
    const up = nrm(crs(d, side)), ring = (p, s) => [[p[0] - side[0] * w / 2 - up[0] * h / 2, p[1] - side[1] * w / 2 - up[1] * h / 2, p[2] - side[2] * w / 2 - up[2] * h / 2],
      [p[0] + side[0] * w / 2 - up[0] * h / 2, p[1] + side[1] * w / 2 - up[1] * h / 2, p[2] + side[2] * w / 2 - up[2] * h / 2],
      [p[0] + side[0] * w / 2 + up[0] * h / 2, p[1] + side[1] * w / 2 + up[1] * h / 2, p[2] + side[2] * w / 2 + up[2] * h / 2],
      [p[0] - side[0] * w / 2 + up[0] * h / 2, p[1] - side[1] * w / 2 + up[1] * h / 2, p[2] - side[2] * w / 2 + up[2] * h / 2]];
    const a = ring(p0), b = ring(p1);
    this.convex([a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3]], m);
  }
  /* convex polygon in the XY plane extruded along Z */
  prism(pts2, z0, z1, mm) {
    const n = pts2.length, ctr = [pts2.reduce((s, p) => s + p[0], 0) / n, pts2.reduce((s, p) => s + p[1], 0) / n, (z0 + z1) / 2];
    const A = pts2.map(p => [p[0], p[1], z0]), B = pts2.map(p => [p[0], p[1], z1]);
    const emit = pts => { const nn = nrm(crs(sub(pts[1], pts[0]), sub(pts[2], pts[0]))); const fc = [0, 1, 2].map(i => pts.reduce((s, p) => s + p[i], 0) / pts.length); const o = dot(nn, sub(fc, ctr)) < 0 ? [-nn[0], -nn[1], -nn[2]] : nn; this.face(typeof mm === 'function' ? mm(o) : mm, pts, ctr); };
    emit(A); emit(B);
    for (let i = 0; i < n; i++) { const j = (i + 1) % n; emit([A[i], A[j], B[j], B[i]]); }
  }
  /* prism along an axis ('x' | 'y' | 'z') centred on (cx,cy,cz) */
  cyl(cx, cy, cz, r, len, axis, m, seg = 8, mEnd) {
    const ring = (o) => { const pts = []; for (let i = 0; i < seg; i++) { const a = i / seg * Math.PI * 2, c = Math.cos(a) * r, s = Math.sin(a) * r; pts.push(axis === 'y' ? [cx + c, cy + o, cz + s] : axis === 'x' ? [cx + o, cy + c, cz + s] : [cx + c, cy + s, cz + o]); } return pts; };
    const A = ring(-len / 2), B = ring(len / 2), ctr = [cx, cy, cz];
    for (let i = 0; i < seg; i++) { const j = (i + 1) % seg; this.face(m, [A[i], A[j], B[j], B[i]], ctr); }
    this.face(mEnd || m, A, ctr); this.face(mEnd || m, B, ctr);
  }
  build() {
    const out = [];
    this.b.forEach((k, m) => {
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(k.pos), 3));
      g.setAttribute('normal', new THREE.BufferAttribute(new Float32Array(k.nor), 3));
      g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(k.uv), 2));
      g.setAttribute('color', new THREE.BufferAttribute(new Float32Array(k.col), 3));
      g.computeBoundingSphere();
      const mesh = new THREE.Mesh(g, m);
      mesh.castShadow = !m.transparent; mesh.receiveShadow = true; mesh.matrixAutoUpdate = false; mesh.userData.merged = true;
      if (m.transparent) mesh.renderOrder = 2;
      out.push(mesh);
    });
    return out;
  }
}

/* ============================ the cabin ============================ */
const TINTS = [[1, 1, 1], [0.84, 0.74, 0.66], [1.08, 0.94, 0.8], [0.82, 0.86, 0.92]];   // siding + decking colour per cabin: golden, weathered, honey, grey-brown
const WT = 0.2;                 // exterior wall thickness
const WH = 2.6;                 // wall height (floor to top plate)
const SL = 0.625;               // main roof slope (rise / run), ~32 degrees
const Y0 = -0.06;               // bottom of the walls (top of the stone sill)

function buildCabin(m, C, cols, terrainAt) {
  const rnd = mulberry32(C.seed), T = TINTS[C.tint % TINTS.length];
  m.tint = T;
  const D = C.depth, R = C.rise, N = C.steps, RUN = C.stepRun, Z0S = C.step0;
  const col = (x0, x1, z0, z1) => cols.push([x0, x1, z0, z1]);

  /* ---- wall helper: a wall run along `axis` with window/door openings ---- */
  const wall = (axis, fixed, out, a0, a1, y0, y1, t, ops, ext) => {
    const bx = (aa, bb, ya, yb, d0, d1, mm) => {
      const p = fixed + out * d0, q = fixed + out * d1, lo = Math.min(p, q), hi = Math.max(p, q);
      if (axis === 'x') m.box(aa, bb, ya, yb, lo, hi, mm); else m.box(lo, hi, ya, yb, aa, bb, mm);
    };
    const extKey = axis === 'x' ? (out > 0 ? 'pz' : 'nz') : (out > 0 ? 'px' : 'nx'), intKey = axis === 'x' ? (out > 0 ? 'nz' : 'pz') : (out > 0 ? 'nx' : 'px');
    const mm = ext ? { def: M.beam, [extKey]: M.siding, [intKey]: M.inside } : { def: M.inside };
    let cur = a0;
    ops.slice().sort((p, q) => p.a0 - q.a0).forEach(o => {
      if (o.a0 > cur) bx(cur, o.a0, y0, y1, -t, 0, mm);
      if (o.y0 > y0) bx(o.a0, o.a1, y0, o.y0, -t, 0, mm);
      if (o.y1 < y1) bx(o.a0, o.a1, o.y1, y1, -t, 0, mm);
      cur = o.a1;
    });
    if (cur < a1) bx(cur, a1, y0, y1, -t, 0, mm);
    return bx;
  };
  /* window: dark frame, 3x2 mullions, glass, timber casing + sill */
  const windowAt = (axis, fixed, out, a0, a1, y0, y1) => {
    const bx = (aa, bb, ya, yb, d0, d1, mm) => {
      const p = fixed + out * d0, q = fixed + out * d1, lo = Math.min(p, q), hi = Math.max(p, q);
      if (axis === 'x') m.box(aa, bb, ya, yb, lo, hi, mm); else m.box(lo, hi, ya, yb, aa, bb, mm);
    };
    const J = 0.06;
    bx(a0, a0 + J, y0, y1, -WT, 0, M.frame); bx(a1 - J, a1, y0, y1, -WT, 0, M.frame);
    bx(a0, a1, y1 - J, y1, -WT, 0, M.frame); bx(a0, a1, y0, y0 + J, -WT, 0, M.frame);
    const w3 = (a1 - a0) / 3;
    bx(a0 + w3 - 0.015, a0 + w3 + 0.015, y0, y1, -0.13, -0.07, M.frame); bx(a0 + 2 * w3 - 0.015, a0 + 2 * w3 + 0.015, y0, y1, -0.13, -0.07, M.frame);
    bx(a0, a1, (y0 + y1) / 2 - 0.015, (y0 + y1) / 2 + 0.015, -0.13, -0.07, M.frame);
    bx(a0 + J, a1 - J, y0 + J, y1 - J, -0.11, -0.09, M.glass);
    bx(a0 - 0.1, a0, y0 - 0.02, y1 + 0.1, 0, 0.04, M.beam); bx(a1, a1 + 0.1, y0 - 0.02, y1 + 0.1, 0, 0.04, M.beam); bx(a0 - 0.1, a1 + 0.1, y1, y1 + 0.1, 0, 0.04, M.beam);
    bx(a0 - 0.12, a1 + 0.12, y0 - 0.06, y0, 0, 0.11, M.beam);
  };

  /* ---- foundation, floor, porch deck, steps ---- */
  m.box(-4.05, 4.05, -D, Y0, -3.05, 3.05, M.stone);
  m.box(-3.8, 3.8, Y0, 0, -2.8, 2.8, M.floor);
  m.box(-3.1, 3.1, -D, -0.07, 3.0, 5.25, M.stone);
  m.box(-3.12, 3.12, -0.07, 0, 3.0, 5.36, M.deck);
  for (let i = 1; i < N; i++) {
    const top = -i * (R / N), z1 = Z0S + i * RUN;
    m.box(-1.0, 1.0, -R - 0.5, top, 5.25, z1, { def: M.stone, py: M.deck, pz: M.deck });
  }
  const FOOT = Z0S + (N - 1) * RUN;

  /* ---- exterior walls (front, back, left, right) + corner boards ---- */
  wall('x', 3.0, 1, -4, 4, Y0, WH, WT, [{ a0: -0.5, a1: 0.5, y0: 0, y1: 2.12 }, { a0: -2.5, a1: -1.4, y0: 0.85, y1: 2.15 }, { a0: 1.4, a1: 2.5, y0: 0.85, y1: 2.15 }], true);
  wall('x', -3.0, -1, -4, 4, Y0, WH, WT, [{ a0: -0.6, a1: 0.6, y0: 0.9, y1: 2.15 }], true);
  wall('z', -4.0, -1, -3, 3, Y0, WH, WT, [{ a0: -1.8, a1: -0.6, y0: 0.9, y1: 2.15 }, { a0: 1.1, a1: 2.2, y0: 0.9, y1: 2.15 }], true);
  wall('z', 4.0, 1, -3, 3, Y0, WH, WT, [{ a0: 0.1, a1: 0.95, y0: 1.1, y1: 2.15 }, { a0: -2.2, a1: -1.3, y0: 1.5, y1: 2.1 }], true);
  windowAt('x', 3.0, 1, -2.5, -1.4, 0.85, 2.15); windowAt('x', 3.0, 1, 1.4, 2.5, 0.85, 2.15); windowAt('x', -3.0, -1, -0.6, 0.6, 0.9, 2.15);
  windowAt('z', -4.0, -1, -1.8, -0.6, 0.9, 2.15); windowAt('z', -4.0, -1, 1.1, 2.2, 0.9, 2.15);
  windowAt('z', 4.0, 1, 0.1, 0.95, 1.1, 2.15); windowAt('z', 4.0, 1, -2.2, -1.3, 1.5, 2.1);
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) m.box(sx > 0 ? 3.84 : -4.1, sx > 0 ? 4.1 : -3.84, Y0, WH + 0.05, sz > 0 ? 2.84 : -3.1, sz > 0 ? 3.1 : -2.84, M.beam);
  col(-4, 4, -3, -2.8); col(-4, -3.8, -3, 3); col(3.8, 4, -3, 3); col(-4, -0.5, 2.8, 3); col(0.5, 4, 2.8, 3);

  /* ---- front door: casing, threshold and an open leaf swung against the inside wall ---- */
  m.box(-0.58, -0.5, Y0, 2.14, 2.78, 3.04, M.beam); m.box(0.5, 0.58, Y0, 2.14, 2.78, 3.04, M.beam); m.box(-0.58, 0.58, 2.1, 2.2, 2.78, 3.06, M.beam);
  m.box(-0.5, 0.5, Y0, 0.02, 2.8, 3.1, M.beam);
  m.box(-0.5, -0.43, 0, 2.08, 1.85, 2.78, M.door);
  m.box(-0.5, -0.43, 1.3, 1.9, 1.95, 2.2, { def: M.frame, nx: M.glass, px: M.glass });
  m.box(-0.43, -0.4, 1.0, 1.04, 1.9, 2.0, M.black);

  /* ---- gables (siding triangles) + main roof ---- */
  const RIDGE = WH + 4 * SL;                                                     // underside of the ridge
  const gab = (zA, zB, extPos) => m.prism([[-4, WH], [4, WH], [0, RIDGE]], zA, zB, n => (n.z > 0.5) === extPos ? (Math.abs(n.z) > 0.5 ? M.siding : M.beam) : (Math.abs(n.z) > 0.5 ? M.inside : M.beam));
  gab(2.8, 3.0, true); gab(-3.0, -2.8, false);
  const EAVE = WH - 0.6 * SL, ZB = -3.55, ZF = 3.4, RT = 0.15;
  const slab = sgn => {                                                          // one roof plane
    const xe = sgn * 4.6;
    m.convex([[xe, EAVE, ZB], [0, RIDGE, ZB], [0, RIDGE, ZF], [xe, EAVE, ZF], [xe, EAVE + RT, ZB], [0, RIDGE + RT, ZB], [0, RIDGE + RT, ZF], [xe, EAVE + RT, ZF]],
      n => n.y > 0.5 ? M.roof : M.beam, [0, 0, 1]);
  };
  slab(-1); slab(1);
  m.box(-0.2, 0.2, RIDGE + 0.1, RIDGE + 0.24, ZB - 0.05, ZF + 0.05, M.beam);
  for (const sgn of [-1, 1]) {                                                    // barge boards on both gable ends
    for (const z of [ZB, ZF]) m.beam([sgn * 4.6, EAVE + 0.05, z], [0, RIDGE + 0.05, z], 0.06, 0.2, M.beam);
  }
  /* interior: tie beams, collar beams and a ridge beam, left exposed under the roof */
  for (const z of [-2.5, -0.8, 0.9, 2.5]) { m.box(-4.0, 4.0, WH + 0.02, WH + 0.2, z - 0.07, z + 0.07, M.beam); m.box(-2.4, 2.4, 3.9, 4.08, z - 0.06, z + 0.06, M.beam); }
  m.box(-0.09, 0.09, RIDGE - 0.16, RIDGE, -2.9, 2.9, M.beam);

  /* ---- porch: posts, beams, front-gable roof with a king-post truss ---- */
  const PY = 2.62, PZ = 5.15;
  for (const x of [-2.85, -1.05, 1.05, 2.85]) { m.box(x - 0.09, x + 0.09, 0, PY, PZ - 0.09, PZ + 0.09, M.beam); m.box(x - 0.13, x + 0.13, -0.02, 0.2, PZ - 0.13, PZ + 0.13, M.stone); col(x - 0.1, x + 0.1, PZ - 0.1, PZ + 0.1); }
  m.box(-3.1, 3.1, PY - 0.2, PY, PZ - 0.08, PZ + 0.08, M.beam);                                   // front beam
  for (const x of [-2.85, 2.85]) m.box(x - 0.07, x + 0.07, PY - 0.2, PY, 3.0, PZ, M.beam);          // side beams back to the wall
  const PE = 2.53, PX = 3.45, PR = PE + PX * 0.55, PZB = 2.95, PZF = 5.72;                          // porch roof: eave height, half width, ridge, back/front z
  const pslab = sgn => {
    const xe = sgn * PX;
    m.convex([[xe, PE, PZB], [0, PR, PZB], [0, PR, PZF], [xe, PE, PZF], [xe, PE + 0.14, PZB], [0, PR + 0.14, PZB], [0, PR + 0.14, PZF], [xe, PE + 0.14, PZF]], n => n.y > 0.5 ? M.roof : M.beam, [0, 0, 1]);
  };
  pslab(-1); pslab(1);
  m.box(-0.18, 0.18, PR + 0.08, PR + 0.2, PZB, PZF + 0.04, M.beam);
  const TZ = 5.5;                                                                                   // truss plane
  m.prism([[-3.0, PY + 0.16], [3.0, PY + 0.16], [0, PR - 0.02]], TZ - 0.12, TZ - 0.02, n => Math.abs(n.z) > 0.5 ? M.siding : M.beam);
  m.box(-3.2, 3.2, PY, PY + 0.17, TZ - 0.1, TZ + 0.06, M.beam);                                     // tie beam
  m.beam([0, PY + 0.1, TZ], [0, PR, TZ], 0.16, 0.12, M.beam);                                       // king post
  for (const sgn of [-1, 1]) {
    m.beam([sgn * 0.02, PR - 0.7, TZ + 0.02], [sgn * 1.9, PY + 0.14, TZ + 0.02], 0.12, 0.1, M.beam);                 // struts
    m.beam([sgn * 3.55, PE + 0.12, TZ + 0.04], [0, PR + 0.06, TZ + 0.04], 0.07, 0.19, M.beam);                       // rake boards
  }
  m.box(-0.24, 0.24, PY + 0.6, PY + 0.7, TZ - 0.02, TZ + 0.06, M.beam);

  /* ---- porch railings (balusters between the posts) + wall lanterns ---- */
  const rail = (x0, x1, z0, z1, alongX) => {
    m.box(alongX ? x0 : x0 - 0.05, alongX ? x1 : x0 + 0.05, 0.96, 1.06, alongX ? z0 - 0.06 : z0, alongX ? z0 + 0.06 : z1, M.beam);
    m.box(alongX ? x0 : x0 - 0.04, alongX ? x1 : x0 + 0.04, 0.14, 0.2, alongX ? z0 - 0.04 : z0, alongX ? z0 + 0.04 : z1, M.beam);
    const len = alongX ? x1 - x0 : z1 - z0, nb = Math.max(2, Math.round(len / 0.13));
    for (let i = 0; i < nb; i++) { const t = (i + 0.5) / nb, a = (alongX ? x0 : z0) + t * len; if (alongX) m.box(a - 0.02, a + 0.02, 0.2, 0.96, z0 - 0.02, z0 + 0.02, M.beam); else m.box(x0 - 0.02, x0 + 0.02, 0.2, 0.96, a - 0.02, a + 0.02, M.beam); }
    if (alongX) col(x0, x1, z0 - 0.08, z0 + 0.08); else col(x0 - 0.08, x0 + 0.08, z0, z1);
  };
  rail(-2.85, -1.05, PZ, PZ, true); rail(1.05, 2.85, PZ, PZ, true); rail(-2.9, -2.9, 3.0, PZ, false); rail(2.9, 2.9, 3.0, PZ, false);
  for (const x of [-0.95, 0.95]) {
    m.box(x - 0.05, x + 0.05, 1.55, 1.6, 3.0, 3.16, M.black);
    m.box(x - 0.07, x + 0.07, 1.6, 1.82, 3.04, 3.18, M.lamp); m.box(x - 0.09, x + 0.09, 1.82, 1.86, 3.03, 3.2, M.black);
  }

  /* ---- porch: chairs, side table, planters ---- */
  const chair = (x, z, ang) => m.group(x, 0, z, ang, () => {
    m.box(-0.3, 0.3, 0.4, 0.45, -0.28, 0.26, M.beam);
    m.box(-0.3, 0.3, 0.45, 1.0, -0.3, -0.24, M.beam);
    for (const sx of [-1, 1]) { m.box(sx * 0.3 - 0.03, sx * 0.3 + 0.03, 0.42, 0.7, -0.3, 0.26, M.beam); m.box(sx * 0.27 - 0.03, sx * 0.27 + 0.03, 0, 0.42, 0.18, 0.24, M.beam); m.box(sx * 0.27 - 0.03, sx * 0.27 + 0.03, 0, 0.42, -0.28, -0.22, M.beam); }
  });
  chair(-2.0, 4.3, 0.25); chair(-1.55, 4.55, -0.15);
  m.box(-1.95, -1.55, 0, 0.5, 4.0, 4.3, M.beam); m.box(-2.0, -1.5, 0.5, 0.54, 3.95, 4.35, M.beam);
  col(-2.4, -1.2, 4.05, 4.8);
  for (const x of [-2.2, 2.2]) { m.cyl(x, 0.14, 3.55, 0.17, 0.28, 'y', M.pot, 8); m.box(x - 0.2, x + 0.2, 0.28, 0.6, 3.35, 3.75, M.leaf); }

  /* ---- chimney + wood stove (stone stack rises through the roof near the ridge) ---- */
  m.box(0.85, 1.65, Y0, 5.45, -2.8, -2.1, M.stone);
  m.box(0.78, 1.72, 5.45, 5.58, -2.88, -2.02, M.stone);
  m.box(0.95, 1.55, 5.58, 5.75, -2.7, -2.2, M.black);
  m.box(0.7, 1.78, 0, 0.05, -2.8, -1.25, M.stone);
  m.box(0.9, 1.6, 0.25, 0.95, -2.05, -1.5, M.black); for (const sx of [0.95, 1.55]) for (const sz of [-2.0, -1.55]) m.box(sx - 0.03, sx + 0.03, 0.05, 0.25, sz - 0.03, sz + 0.03, M.black);
  m.box(1.2, 1.3, 0.95, 2.4, -2.12, -2.02, M.black);
  m.box(1.0, 1.5, 0.55, 0.8, -1.52, -1.5, M.glass);
  col(0.7, 1.78, -2.8, -1.25);

  /* ---- interior partitions: bedroom (back-left) and bathroom (back-right) ---- */
  wall('z', -1.4, 1, -2.8, 0.4, 0, WH, 0.12, [], false);      // bedroom east wall
  wall('x', 0.4, 1, -3.8, -1.4, 0, WH, 0.12, [{ a0: -2.5, a1: -1.6, y0: 0, y1: 2.05 }], false);   // bedroom front wall with a doorway
  wall('z', 2.02, 1, -2.8, -0.5, 0, WH, 0.12, [], false);      // bathroom west wall
  wall('x', -0.5, 1, 1.9, 3.8, 0, WH, 0.12, [{ a0: 2.0, a1: 2.85, y0: 0, y1: 2.05 }], false);     // bathroom front wall with a doorway
  col(-1.52, -1.4, -2.8, 0.4); col(-3.8, -2.5, 0.28, 0.4); col(-1.6, -1.4, 0.28, 0.4); col(1.9, 2.02, -2.8, -0.5); col(1.9, 2.0, -0.62, -0.5); col(2.85, 3.8, -0.62, -0.5);

  /* ---- bedroom ---- */
  m.box(-3.4, -1.65, 0, 0.3, -2.7, -0.55, M.beam);                                   // bed frame
  m.box(-3.35, -1.7, 0.3, 0.55, -2.65, -0.6, M.linen); m.box(-3.37, -1.68, 0.5, 0.62, -1.7, -0.58, M.bedding);
  m.box(-3.4, -1.65, 0, 1.15, -2.74, -2.68, M.beam);                                  // headboard
  m.box(-3.25, -2.7, 0.55, 0.7, -2.6, -2.2, M.linen); m.box(-2.4, -1.85, 0.55, 0.7, -2.6, -2.2, M.linen);
  m.box(-3.78, -3.45, 0, 0.5, -2.7, -2.3, M.cabinet); m.box(-3.72, -3.55, 0.5, 0.52, -2.62, -2.38, M.lamp);
  m.box(-3.8, -3.2, 0, 1.9, -0.25, 0.38, M.cabinet);                                  // wardrobe
  m.box(-3.2, -1.7, 0.0, 0.012, -0.5, 0.0, M.rug);
  col(-3.4, -1.65, -2.74, -0.55); col(-3.8, -3.45, -2.7, -2.3); col(-3.8, -3.2, -0.25, 0.4);

  /* ---- bathroom ---- */
  m.box(2.0, 2.6, 0, 0.4, -2.8, -2.35, M.white); m.box(2.0, 2.6, 0.4, 0.95, -2.8, -2.65, M.white);        // toilet
  m.box(3.0, 3.8, 0, 0.1, -2.8, -1.95, M.white); m.box(3.0, 3.04, 0, 2.0, -2.8, -1.95, M.glass); m.box(3.0, 3.8, 0, 2.0, -1.97, -1.95, M.glass);   // shower tray + glass
  m.box(3.2, 3.8, 0, 0.82, -1.75, -0.9, M.cabinet); m.box(3.3, 3.8, 0.82, 0.88, -1.65, -1.0, M.white);        // vanity + basin
  m.box(3.78, 3.8, 1.2, 1.9, -1.7, -1.0, M.glass);                                                             // mirror
  col(2.0, 2.6, -2.8, -2.3); col(3.0, 3.8, -2.8, -1.9); col(3.2, 3.8, -1.75, -0.9);

  /* ---- kitchen (right wall), living area, dining ---- */
  m.box(3.2, 3.8, 0, 0.9, -0.2, 2.05, M.cabinet); m.box(3.15, 3.8, 0.9, 0.96, -0.2, 2.05, M.counter);
  m.box(3.3, 3.65, 0.96, 1.0, 0.1, 0.7, M.white); m.box(3.4, 3.5, 1.0, 1.25, 0.34, 0.38, M.black);                 // sink + tap
  m.box(3.3, 3.7, 0.97, 1.0, 1.1, 1.7, M.black);                                                                    // hob
  m.box(3.35, 3.8, 1.5, 2.1, 1.15, 2.0, M.cabinet);                                                                   // wall cupboards
  m.box(3.1, 3.8, 0, 1.85, 2.1, 2.8, M.white); m.box(3.08, 3.1, 1.2, 1.5, 2.2, 2.28, M.black);                       // fridge
  col(3.15, 3.8, -0.2, 2.05); col(3.1, 3.8, 2.1, 2.8);
  m.box(-3.8, -3.05, 0, 0.45, 0.7, 2.5, M.sofa); m.box(-3.8, -3.55, 0.45, 0.95, 0.7, 2.5, M.sofa);                 // sofa (back to the west wall, clear of both doorways)
  m.box(-3.8, -3.05, 0.45, 0.62, 0.7, 0.85, M.sofa); m.box(-3.8, -3.05, 0.45, 0.62, 2.35, 2.5, M.sofa);
  m.box(-2.4, -1.7, 0, 0.4, 1.05, 1.9, M.beam); m.box(-3.0, -1.3, 0, 0.012, 0.5, 2.45, M.rug);                      // coffee table + rug
  col(-3.8, -3.05, 0.7, 2.5); col(-2.4, -1.7, 1.05, 1.9);
  m.group(1.9, 0, 1.2, 0.0, () => {                                                                                 // dining table + 2 chairs
    m.box(-0.5, 0.5, 0.72, 0.77, -0.4, 0.4, M.beam); for (const sx of [-1, 1]) for (const sz of [-1, 1]) m.box(sx * 0.45 - 0.03, sx * 0.45 + 0.03, 0, 0.72, sz * 0.35 - 0.03, sz * 0.35 + 0.03, M.beam);
    for (const sz of [-1, 1]) { m.box(-0.2, 0.2, 0.43, 0.47, sz * 0.62 - 0.2, sz * 0.62 + 0.2, M.beam); m.box(-0.2, 0.2, 0.47, 0.95, sz * 0.62 + sz * 0.17, sz * 0.62 + sz * 0.2, M.beam); }
  });
  col(1.3, 2.5, 0.45, 1.95);
  m.box(-1.9, -0.7, 0, 0.9, -2.8, -2.2, M.cabinet); m.box(-1.95, -0.7, 0.9, 0.96, -2.82, -2.15, M.counter);          // back counter by the bedroom
  col(-1.4, -0.7, -2.8, -2.2);
  m.box(-1.2, -0.5, 1.7, 1.78, -2.78, -2.5, M.beam);                                                                // shelf
  /* ceiling lamp hanging from the ridge beam */
  m.box(-0.015, 0.015, 4.2, RIDGE - 0.16, -0.015, 0.015, M.black); m.box(-0.18, 0.18, 3.95, 4.2, -0.18, 0.18, M.lamp);

  /* ---- outside: firewood stack, stepping-stone path ---- */
  for (let r = 0; r < 4; r++) for (let i = 0; i < 6 - r; i++) m.cyl(-4.58, 0.12 + r * 0.2, -1.1 + i * 0.2 + r * 0.1, 0.1, 0.9, 'x', M.log, 7, M.logEnd);
  col(-5.1, -4.1, -1.3, 0.1);
  let px = 0;
  for (let i = 0, z = FOOT + 0.7; i < 16; i++, z += 0.62 + rnd() * 0.25) {
    px = px * 0.7 + (rnd() - 0.5) * 0.7;
    const w = cabinToWorld(C, px, z), y = terrainAt(w.x, w.z) - C.Fy;
    m.group(px, y, z, (rnd() - 0.5) * 0.7, () => m.box(-0.28 - rnd() * 0.08, 0.28 + rnd() * 0.08, -0.12, 0.035, -0.22, 0.22, M.stone));
  }
}

/* ============================ all cabins ============================ */
export function createCabins({ scene, terrainH }) {
  const group = new THREE.Group(); group.name = 'cabins'; scene.add(group);
  const m = new Mesher(), colliders = [], list = [], placed = [];
  CABINS.forEach(C => {
    const cols = [], [co, si] = [Math.round(Math.cos(C.rot)), Math.round(Math.sin(C.rot))];
    m.base = { x: C.x, y: C.Fy, z: C.z, c: co, s: si };
    buildCabin(m, C, cols, terrainH);
    cols.forEach(([x0, x1, z0, z1]) => {                                              // local box -> world AABB
      const a = cabinToWorld(C, x0, z0), b = cabinToWorld(C, x1, z1);
      colliders.push({ x0: Math.min(a.x, b.x), x1: Math.max(a.x, b.x), z0: Math.min(a.z, b.z), z1: Math.max(a.z, b.z) });
    });
    const foot = C.step0 + (C.steps - 1) * C.stepRun, sp = cabinToWorld(C, 0, foot + 3.2);
    list.push({ id: C.id, x: C.x, z: C.z, rot: C.rot, spawn: { x: sp.x, z: sp.z, yaw: C.rot, pitch: -0.03 } });
    placed.push(C);
  });
  m.build().forEach(mesh => group.add(mesh));

  /* floor height on a cabin: the interior, the porch and the steps (a smooth ramp over the treads) */
  function floorAt(x, z) {
    for (const C of placed) {
      const dx = x - C.x, dz = z - C.z; if (dx * dx + dz * dz > 150) continue;
      const co = Math.round(Math.cos(C.rot)), si = Math.round(Math.sin(C.rot)), lx = dx * co - dz * si, lz = dx * si + dz * co;
      if (lx > -4 && lx < 4 && lz > -3 && lz < 3) return C.Fy;
      if (lx > -3.1 && lx < 3.1 && lz >= 3 && lz < C.step0) return C.Fy;
      if (lx > -1.0 && lx < 1.0 && lz >= C.step0 && lz < C.step0 + C.steps * C.stepRun) return C.Fy - C.rise * (lz - C.step0) / (C.steps * C.stepRun);
    }
    return null;
  }
  function setNight(n) {
    M.lamp.emissiveIntensity = n * 2.4 + 0.15;
    M.glass.emissiveIntensity = n * 0.9;
    EXTERIOR.forEach(mm => { mm.emissiveIntensity = 1 - 0.85 * n; });
    INTERIOR.forEach(mm => { mm.emissiveIntensity = 1 - 0.2 * n; });
  }
  return { group, colliders, floorAt, setNight, list, materials: M };
}
