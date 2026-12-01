/* ==========================================================================
   townbuild.js — Phase 2: builds the town, the housing lanes, the football ground and the fields from townplan.js.

   How it stays cheap (PLAN.md §3): nothing here is one-mesh-per-object. Every wall, roof, window, sign, step and pavement
   is written into a Batch keyed by (material, 72 m map cell); at the end each bucket becomes ONE mesh. A whole district is
   ~7 materials x the few cells you can see = a few dozen draw calls, and a 72 m cell far behind you is frustum-culled.
   Windows are two materials (lit / dark): at night the lit one glows. Signs share one canvas atlas that also glows.

   createTown({ scene, terrainH }) -> { group, colliders, homes, places, setNight, lamps, treeSpots, buildings, spawn }
   ========================================================================== */
/* global THREE */
import { waterDisc, fountainJets } from './waterfx.js';
import { patchTreeMaterial } from './trees.js';
import { plan, STREET, LANE } from './townplan.js';
import { mulberry32, TAU, clamp } from './config.js';
import { loadHouseKit } from './townhouses.js';

const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
function tex(c, { repeat = true, srgb = true, aniso = 8 } = {}) { const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = repeat ? THREE.RepeatWrapping : THREE.ClampToEdgeWrapping; t.anisotropy = aniso; if (srgb) t.encoding = THREE.sRGBEncoding; return t; }
const hexRGB = h => { const n = parseInt(h.slice(1), 16); return [(n >> 16 & 255) / 255, (n >> 8 & 255) / 255, (n & 255) / 255]; };
const mul = (c, k) => [c[0] * k, c[1] * k, c[2] * k];

/* ---------------- textures (all drawn once, small) ---------------- */
function plasterTex() { const c = cv(128, 128), g = c.getContext('2d'), r = mulberry32(3); g.fillStyle = '#e8e8e8'; g.fillRect(0, 0, 128, 128); for (let i = 0; i < 1400; i++) { const v = 200 + r() * 55; g.fillStyle = `rgba(${v},${v},${v},${0.18 + r() * 0.3})`; g.fillRect(r() * 128, r() * 128, 1 + r() * 3, 1 + r() * 3); } for (let i = 0; i < 40; i++) { g.fillStyle = `rgba(120,110,100,${0.03 + r() * 0.05})`; g.beginPath(); g.ellipse(r() * 128, r() * 128, 6 + r() * 20, 4 + r() * 12, r() * 3, 0, TAU); g.fill(); } return tex(c); }
function roofTex() { const c = cv(128, 128), g = c.getContext('2d'), r = mulberry32(5); g.fillStyle = '#d4d4d4'; g.fillRect(0, 0, 128, 128); for (let x = 0; x < 128; x += 8) { const gr = g.createLinearGradient(x, 0, x + 8, 0); gr.addColorStop(0, 'rgba(255,255,255,0.35)'); gr.addColorStop(0.5, 'rgba(0,0,0,0.12)'); gr.addColorStop(1, 'rgba(0,0,0,0.3)'); g.fillStyle = gr; g.fillRect(x, 0, 8, 128); } for (let i = 0; i < 300; i++) { g.fillStyle = `rgba(90,60,40,${r() * 0.12})`; g.fillRect(r() * 128, r() * 128, 2 + r() * 8, 1); } return tex(c); }
function asphaltTex(dash = true, full = false) {
  const W = 256, H = 512, c = cv(W, H), g = c.getContext('2d'), r = mulberry32(dash ? 21 : 22);
  g.fillStyle = full ? '#3a3c40' : '#c9c4b8'; g.fillRect(0, 0, W, H);                                             // pavement (outer sixths)
  for (let i = 0; i < 2400; i++) { const v = 150 + r() * 60; g.fillStyle = `rgba(${v},${v - 4},${v - 12},0.25)`; g.fillRect(r() * W, r() * H, 1 + r() * 3, 1 + r() * 2); }
  g.strokeStyle = 'rgba(90,86,78,0.5)'; g.lineWidth = 1; for (let y = 0; y < H; y += 64) { g.beginPath(); g.moveTo(0, y); g.lineTo(W, y); g.stroke(); }
  const x0 = full ? 0 : W / 6, x1 = full ? W : W * 5 / 6;
  g.fillStyle = '#3a3c40'; g.fillRect(x0, 0, x1 - x0, H);
  for (let i = 0; i < 5200; i++) { const v = 44 + r() * 38; g.fillStyle = `rgba(${v},${v},${v + 3},${0.2 + r() * 0.3})`; g.fillRect(x0 + r() * (x1 - x0), r() * H, 1 + r() * 3, 1 + r() * 3); }
  for (const u of [0.38, 0.62]) { const gr = g.createLinearGradient((u - 0.08) * W, 0, (u + 0.08) * W, 0); gr.addColorStop(0, 'rgba(8,8,10,0)'); gr.addColorStop(0.5, 'rgba(8,8,10,0.2)'); gr.addColorStop(1, 'rgba(8,8,10,0)'); g.fillStyle = gr; g.fillRect((u - 0.08) * W, 0, 0.16 * W, H); }
  if (!full) { g.fillStyle = '#6e6a60'; g.fillRect(x0 - 4, 0, 4, H); g.fillRect(x1, 0, 4, H); g.fillStyle = 'rgba(228,224,206,0.5)'; g.fillRect(x0 + 6, 0, 3, H); g.fillRect(x1 - 9, 0, 3, H); }   // kerbs + edge lines
  if (dash) { g.fillStyle = 'rgba(238,214,120,0.92)'; g.fillRect(W / 2 - 3, 0, 6, 200); }
  return tex(c);
}
function murramTex() { const c = cv(128, 256), g = c.getContext('2d'), r = mulberry32(31); g.fillStyle = '#b98a5c'; g.fillRect(0, 0, 128, 256); for (let i = 0; i < 2600; i++) { const v = r(); g.fillStyle = v < 0.5 ? `rgba(120,76,44,${0.15 + r() * 0.2})` : `rgba(226,184,138,${0.12 + r() * 0.2})`; g.fillRect(r() * 128, r() * 256, 1 + r() * 4, 1 + r() * 3); } for (const u of [0.3, 0.7]) { const gr = g.createLinearGradient((u - 0.12) * 128, 0, (u + 0.12) * 128, 0); gr.addColorStop(0, 'rgba(70,40,20,0)'); gr.addColorStop(0.5, 'rgba(70,40,20,0.3)'); gr.addColorStop(1, 'rgba(70,40,20,0)'); g.fillStyle = gr; g.fillRect((u - 0.12) * 128, 0, 0.24 * 128, 256); } for (const side of [0, 1]) { const gr = g.createLinearGradient(side ? 128 : 0, 0, side ? 100 : 28, 0); gr.addColorStop(0, 'rgba(70,98,50,0.7)'); gr.addColorStop(1, 'rgba(70,98,50,0)'); g.fillStyle = gr; g.fillRect(side ? 100 : 0, 0, 28, 256); } return tex(c); }
function pavingTex(kind) {
  const c = cv(256, 256), g = c.getContext('2d'), r = mulberry32(kind === 'market' ? 41 : kind === 'yard' ? 43 : 42);
  const base = kind === 'market' ? [176, 150, 122] : kind === 'yard' ? [170, 140, 112] : [200, 190, 170];
  g.fillStyle = `rgb(${base})`; g.fillRect(0, 0, 256, 256);
  const cell = kind === 'yard' ? 128 : 32;
  for (let y = 0; y < 256; y += cell) for (let x = 0; x < 256; x += cell) { const v = (r() - 0.5) * 22; g.fillStyle = `rgb(${base[0] + v},${base[1] + v},${base[2] + v})`; g.fillRect(x + 1, y + 1, cell - 2, cell - 2); }
  for (let i = 0; i < 1500; i++) { g.fillStyle = `rgba(0,0,0,${r() * 0.06})`; g.fillRect(r() * 256, r() * 256, 2, 2); }
  return tex(c);
}
function pitchTex() {
  const W = 1040, H = 680, c = cv(W, H), g = c.getContext('2d'), m = 20;
  for (let i = 0; i < 20; i++) { g.fillStyle = i % 2 ? '#4f9a43' : '#58a54a'; g.fillRect(i * W / 20, 0, W / 20 + 1, H); }
  g.strokeStyle = 'rgba(255,255,255,0.92)'; g.lineWidth = 5; const x0 = m + 10, y0 = m + 10, x1 = W - m - 10, y1 = H - m - 10, mx = W / 2, my = H / 2;
  g.strokeRect(x0, y0, x1 - x0, y1 - y0); g.beginPath(); g.moveTo(mx, y0); g.lineTo(mx, y1); g.stroke(); g.beginPath(); g.arc(mx, my, 92, 0, TAU); g.stroke(); g.beginPath(); g.arc(mx, my, 5, 0, TAU); g.fillStyle = '#fff'; g.fill();
  for (const s of [0, 1]) { const bx = s ? x1 : x0, d = s ? -1 : 1; g.strokeRect(s ? x1 - 165 : x0, my - 200, 165, 400); g.strokeRect(s ? x1 - 55 : x0, my - 90, 55, 180); g.beginPath(); g.arc(bx + d * 110, my, 92, d > 0 ? -0.93 : Math.PI - 0.93, d > 0 ? 0.93 : Math.PI + 0.93); g.stroke(); }
  return tex(c, { repeat: false });
}
function fieldTex(kind) { const c = cv(256, 128), g = c.getContext('2d'), r = mulberry32(60 + kind); g.fillStyle = kind % 2 ? '#7a6a3c' : '#5d3f27'; g.fillRect(0, 0, 256, 128); for (let y = 4; y < 128; y += 11) { g.fillStyle = kind % 2 ? '#8fae48' : '#4f8a34'; for (let x = 0; x < 256; x += 6) { g.fillRect(x + r() * 2, y, 4 + r() * 2, 7 + r() * 6); } } return tex(c); }

/* ---------------- palettes ---------------- */
const WALLS = ['#f1e6cf', '#ecc98a', '#cfe3ea', '#d7e8c9', '#f4f0e8', '#e8b9a4', '#f0d2d8', '#dcd0b8'].map(hexRGB);
const ROOFS = ['#9b3b2e', '#2f6b4a', '#4a4f58', '#7a4a2c', '#2c4f7c'].map(hexRGB);
const SHOPC = [['#e8c34a', '#8a2b2b'], ['#f2efe6', '#2d5a8a'], ['#9ad07a', '#2f6b3a'], ['#f4b8c8', '#a0305a'], ['#7fc3dd', '#1f5a76'], ['#f1d27a', '#6a4a1a'], ['#e07a4a', '#5a2a14'], ['#dde8d0', '#3e6b3e']].map(a => a.map(hexRGB));
const TRIM = hexRGB('#f2eee4'), DOOR = hexRGB('#5a3b22'), CONC = hexRGB('#b9b4aa'), DARK = hexRGB('#2a2d33');

/* ---------------- the batch ---------------- */
class Batch {
  constructor() { this.b = new Map(); }
  bucket(mat, x, z) { const k = mat + '|' + Math.floor((x + 330) / 72) + '|' + Math.floor((z + 330) / 72); let o = this.b.get(k); if (!o) { o = { mat, pos: [], nor: [], uv: [], col: [] }; this.b.set(k, o); } return o; }
  /* a quad (4 world points, CCW from outside), flat colour, uv from the dominant axis (1 uv unit = `us` metres) */
  quadW(mat, p, col, us = 4, uvr = null) {
    const o = this.bucket(mat, p[0][0], p[0][2]);
    const ax = p[1][0] - p[0][0], ay = p[1][1] - p[0][1], az = p[1][2] - p[0][2], bx = p[2][0] - p[0][0], by = p[2][1] - p[0][1], bz = p[2][2] - p[0][2];
    let nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx; const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l;
    const uvs = p.map((q, i) => uvr ? [[uvr[0], uvr[2]], [uvr[1], uvr[2]], [uvr[1], uvr[3]], [uvr[0], uvr[3]]][i] : Math.abs(ny) > 0.7 ? [q[0] / us, q[2] / us] : Math.abs(nx) > Math.abs(nz) ? [q[2] / us, q[1] / us] : [q[0] / us, q[1] / us]);
    for (const i of [0, 1, 2, 0, 2, 3]) { o.pos.push(p[i][0], p[i][1], p[i][2]); o.nor.push(nx, ny, nz); o.uv.push(uvs[i][0], uvs[i][1]); o.col.push(col[0], col[1], col[2]); }
  }
  triW(mat, p, col, us = 4) {
    const o = this.bucket(mat, p[0][0], p[0][2]);
    const ax = p[1][0] - p[0][0], ay = p[1][1] - p[0][1], az = p[1][2] - p[0][2], bx = p[2][0] - p[0][0], by = p[2][1] - p[0][1], bz = p[2][2] - p[0][2];
    let nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx; const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l;
    for (const q of p) { o.pos.push(q[0], q[1], q[2]); o.nor.push(nx, ny, nz); o.uv.push(Math.abs(ny) > 0.7 ? q[0] / us : Math.abs(nx) > Math.abs(nz) ? q[2] / us : q[0] / us, Math.abs(ny) > 0.7 ? q[2] / us : q[1] / us); o.col.push(col[0], col[1], col[2]); }
  }
}

export function createTown({ scene, terrainH }) {
  const P = plan(), group = new THREE.Group(); group.name = 'town'; scene.add(group);
  /* B is the batch every helper writes to. House shells go to their own batch (HB) so they can be swapped for the GLB kit houses later; their plinths stay in the main one. */
  const colliders = [], B0 = new Batch(), HB = new Batch(), rng = mulberry32(90210); let B = B0;
  /* noon sun is nearly overhead, so vertical walls get only the blue sky light. Like cabins.js, add back a share of the surface's own
     colour as emissive (vertex colour x map), fading out at night: `lift` is that share, driven by setNight(). */
  const LIFT = [];
  const fog = (m, o = {}) => {
    patchTreeMaterial(m, o);
    const k = o.lift === undefined ? 0 : o.lift;
    if (k > 0) {
      const u = { value: k }; LIFT.push({ u, k });
      const prev = m.onBeforeCompile, key = m.customProgramCacheKey;
      m.customProgramCacheKey = () => key() + 'L';
      m.onBeforeCompile = sh => { prev(sh); sh.uniforms.uLift = u; sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nuniform float uLift;').replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance += diffuseColor.rgb * uLift;'); };
    }
    return m;
  };
  const MAT = {
    wall: fog(new THREE.MeshStandardMaterial({ map: plasterTex(), vertexColors: true, roughness: 0.92, side: THREE.DoubleSide }), { lift: 0.62 }),
    roof: fog(new THREE.MeshStandardMaterial({ map: roofTex(), vertexColors: true, roughness: 0.7, metalness: 0.25, side: THREE.DoubleSide }), { lift: 0.5 }),
    trim: fog(new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.8, side: THREE.DoubleSide }), { lift: 0.55 }),
    glassLit: fog(new THREE.MeshStandardMaterial({ color: 0x1b2530, emissive: 0xffc473, emissiveIntensity: 0, roughness: 0.25, metalness: 0.4 })),
    glassDark: fog(new THREE.MeshStandardMaterial({ color: 0x16202a, roughness: 0.22, metalness: 0.45 })),
    sign: null,
    tar: fog(new THREE.MeshStandardMaterial({ map: asphaltTex(true), roughness: 0.93, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }), { lift: 0.2 }),
    tarPlain: fog(new THREE.MeshStandardMaterial({ map: asphaltTex(false, true), roughness: 0.93, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -3 }), { lift: 0.2 }),
    murram: fog(new THREE.MeshStandardMaterial({ map: murramTex(), roughness: 1, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }), { lift: 0.2 }),
    plaza: fog(new THREE.MeshStandardMaterial({ map: pavingTex('plaza'), roughness: 0.95, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 }), { lift: 0.2 }),
    market: fog(new THREE.MeshStandardMaterial({ map: pavingTex('market'), roughness: 1, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 }), { lift: 0.2 }),
    yard: fog(new THREE.MeshStandardMaterial({ map: pavingTex('yard'), roughness: 1, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 }), { lift: 0.2 }),
    pitch: fog(new THREE.MeshStandardMaterial({ map: pitchTex(), roughness: 1, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 }), { lift: 0.2 }),
    field0: fog(new THREE.MeshStandardMaterial({ map: fieldTex(0), roughness: 1, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }), { lift: 0.2 }),
    field1: fog(new THREE.MeshStandardMaterial({ map: fieldTex(1), roughness: 1, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }), { lift: 0.2 })
  };
  Object.values(MAT).forEach(m => { if (m && m.map) m.map.repeat.set(1, 1); });

  /* ---- sign atlas (4 x 16 cells of 256 x 64) ---- */
  const SC = 4, SR = 16, signs = new Map();
  const signCell = (key, draw) => { let s = signs.get(key); if (!s) { s = { i: signs.size, draw }; if (s.i >= SC * SR) s.i = SC * SR - 1; signs.set(key, s); } const i = s.i, col = i % SC, row = (i / SC) | 0; return [col / SC, (col + 1) / SC, 1 - (row + 1) / SR, 1 - row / SR]; };

  /* ---- frame helpers: local (lx, ly, lz) of a building -> world ---- */
  const mkF = (x, y, z, rot) => ({ x, y, z, c: Math.cos(rot), s: Math.sin(rot) });
  const W = (F, lx, ly, lz) => [F.x + lx * F.c + lz * F.s, F.y + ly, F.z - lx * F.s + lz * F.c];
  const quad = (F, mat, pts, col, us, uvr) => B.quadW(mat, pts.map(p => W(F, p[0], p[1], p[2])), col, us, uvr);
  const tri = (F, mat, pts, col) => B.triW(mat, pts.map(p => W(F, p[0], p[1], p[2])), col);
  /* box spanning y0..y0+h, centred at (cx, cz) in the frame; sides + top (+ bottom when asked) */
  function box(F, mat, cx, y0, cz, w, h, d, col, o = {}) {
    const x0 = cx - w / 2, x1 = cx + w / 2, z0 = cz - d / 2, z1 = cz + d / 2, y1 = y0 + h, top = o.top || col;
    quad(F, mat, [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], col);
    quad(F, mat, [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], col);
    quad(F, mat, [[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], col);
    quad(F, mat, [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], col);
    if (!o.noTop) quad(F, mat, [[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], top);
  }
  function cyl(F, mat, cx, y0, cz, r, h, col, seg = 10, r1 = r, cap = true) {
    for (let i = 0; i < seg; i++) {
      const a0 = i / seg * TAU, a1 = (i + 1) / seg * TAU, c0 = Math.cos(a0), s0 = Math.sin(a0), c1 = Math.cos(a1), s1 = Math.sin(a1);
      quad(F, mat, [[cx + c0 * r, y0, cz + s0 * r], [cx + c1 * r, y0, cz + s1 * r], [cx + c1 * r1, y0 + h, cz + s1 * r1], [cx + c0 * r1, y0 + h, cz + s0 * r1]], col, 3);
      if (cap && r1 > 0.01) tri(F, mat, [[cx, y0 + h, cz], [cx + c0 * r1, y0 + h, cz + s0 * r1], [cx + c1 * r1, y0 + h, cz + s1 * r1]], col);
    }
  }
  function cone(F, mat, cx, y0, cz, r, h, col, seg = 12) {
    for (let i = 0; i < seg; i++) { const a0 = i / seg * TAU, a1 = (i + 1) / seg * TAU; tri(F, mat, [[cx + Math.cos(a1) * r, y0, cz + Math.sin(a1) * r], [cx + Math.cos(a0) * r, y0, cz + Math.sin(a0) * r], [cx, y0 + h, cz]], col); }
  }
  function dome(F, mat, cx, y0, cz, r, col, rings = 5, seg = 14) {
    for (let k = 0; k < rings; k++) {
      const p0 = k / rings * Math.PI / 2, p1 = (k + 1) / rings * Math.PI / 2, r0 = Math.cos(p0) * r, r1 = Math.cos(p1) * r, y_0 = Math.sin(p0) * r, y_1 = Math.sin(p1) * r;
      for (let i = 0; i < seg; i++) {
        const a0 = i / seg * TAU, a1 = (i + 1) / seg * TAU;
        const A = [cx + Math.cos(a0) * r0, y0 + y_0, cz + Math.sin(a0) * r0], Bp = [cx + Math.cos(a1) * r0, y0 + y_0, cz + Math.sin(a1) * r0], C = [cx + Math.cos(a1) * r1, y0 + y_1, cz + Math.sin(a1) * r1], D = [cx + Math.cos(a0) * r1, y0 + y_1, cz + Math.sin(a0) * r1];
        if (k === rings - 1) tri(F, mat, [Bp, A, [cx, y0 + r, cz]], col); else quad(F, mat, [Bp, A, D, C], col, 3);
      }
    }
  }
  /* a rectangle on one face of a body box (half sizes hw, hd), u along the face, y0..y1, pushed out by `off` */
  function face(F, mat, side, hw, hd, u0, u1, y0, y1, off, col, uvr) {
    let pts;
    if (side === 'f') pts = [[u0, y0, hd + off], [u1, y0, hd + off], [u1, y1, hd + off], [u0, y1, hd + off]];
    else if (side === 'b') pts = [[u1, y0, -hd - off], [u0, y0, -hd - off], [u0, y1, -hd - off], [u1, y1, -hd - off]];
    else if (side === 'r') pts = [[hw + off, y0, u1], [hw + off, y0, u0], [hw + off, y1, u0], [hw + off, y1, u1]];
    else pts = [[-hw - off, y0, u0], [-hw - off, y0, u1], [-hw - off, y1, u1], [-hw - off, y1, u0]];
    quad(F, mat, pts, col, 4, uvr);
  }
  const win = (F, side, hw, hd, u, y, w, h, lit) => { face(F, lit === undefined ? (rng() < 0.45 ? 'glassLit' : 'glassDark') : lit ? 'glassLit' : 'glassDark', side, hw, hd, u - w / 2, u + w / 2, y, y + h, 0.03, [1, 1, 1]); face(F, 'trim', side, hw, hd, u - w / 2 - 0.1, u + w / 2 + 0.1, y - 0.1, y, 0.06, TRIM); };
  const signOn = (F, side, hw, hd, u0, u1, y0, y1, key, draw, off = 0.05) => { const r = signCell(key, draw); face(F, 'sign', side, hw, hd, u0, u1, y0, y1, off, [1, 1, 1], r); };
  const collide = (b, pad = 0.15) => { const q = Math.abs(Math.sin(b.rot)) > 0.5, hx = (q ? b.hd : b.hw) + pad, hz = (q ? b.hw : b.hd) + pad; colliders.push({ x0: b.x - hx, x1: b.x + hx, z0: b.z - hz, z1: b.z + hz }); };
  const groundOf = (b) => {                                    // highest + lowest ground under the footprint
    const q = Math.abs(Math.sin(b.rot)) > 0.5, hx = (q ? b.hd : b.hw) + 1, hz = (q ? b.hw : b.hd) + 1; let mx = -1e9, mn = 1e9;
    for (const a of [-1, -0.5, 0, 0.5, 1]) for (const c of [-1, -0.5, 0, 0.5, 1]) { const h = terrainH(b.x + a * hx, b.z + c * hz); mx = Math.max(mx, h); mn = Math.min(mn, h); }
    return { mx, mn };
  };
  const plinth = (F, b, Fy, mn) => box(F, 'trim', 0, mn - Fy - 0.35, 0, b.hw * 2 + 0.3, Fy - mn + 0.35, b.hd * 2 + 0.3, hexRGB('#9c978c'), { noTop: true });

  /* ---------------- roofs ---------------- */
  /* ridge along local x (ridgeX) or z; double-sided materials make a swapped winding harmless */
  function gable(F, cx, y, cz, hw, hd, rise, ov, roofCol, wallCol, ridgeX = true) {
    const m = ridgeX ? (a, b) => [a, b] : (a, b) => [b, a];                       // (along ridge, across) -> (x, z)
    const A = ridgeX ? hw : hd, Bh = ridgeX ? hd : hw, e = y - 0.12;
    const P = (a, yy, b) => { const [x, z] = m(a, b); return [cx + x, yy, cz + z]; };
    quad(F, 'roof', [P(-A - ov, e, Bh + ov), P(A + ov, e, Bh + ov), P(A + ov, y + rise, 0), P(-A - ov, y + rise, 0)], roofCol, 3);
    quad(F, 'roof', [P(A + ov, e, -Bh - ov), P(-A - ov, e, -Bh - ov), P(-A - ov, y + rise, 0), P(A + ov, y + rise, 0)], roofCol, 3);
    tri(F, 'wall', [P(A, y, Bh), P(A, y, -Bh), P(A, y + rise, 0)], wallCol); tri(F, 'wall', [P(-A, y, -Bh), P(-A, y, Bh), P(-A, y + rise, 0)], wallCol);
  }
  function hip(F, cx, y, cz, hw, hd, rise, ov, col) {
    const long = hw >= hd, A = long ? hw : hd, Bh = long ? hd : hw, rl = A - Bh, e = y - 0.12;
    const P = (a, yy, b) => long ? [cx + a, yy, cz + b] : [cx + b, yy, cz + a];
    quad(F, 'roof', [P(-A - ov, e, Bh + ov), P(A + ov, e, Bh + ov), P(rl, y + rise, 0), P(-rl, y + rise, 0)], col, 3);
    quad(F, 'roof', [P(A + ov, e, -Bh - ov), P(-A - ov, e, -Bh - ov), P(-rl, y + rise, 0), P(rl, y + rise, 0)], col, 3);
    tri(F, 'roof', [P(A + ov, e, Bh + ov), P(A + ov, e, -Bh - ov), P(rl, y + rise, 0)], col); tri(F, 'roof', [P(-A - ov, e, -Bh - ov), P(-A - ov, e, Bh + ov), P(-rl, y + rise, 0)], col);
  }
  const flatRoof = (F, cx, y, cz, hw, hd, col, par = 0.45) => { box(F, 'trim', cx, y, cz, hw * 2 + 0.3, 0.2, hd * 2 + 0.3, col); [[0, hd + 0.1, hw * 2 + 0.3, 0.2], [0, -hd - 0.1, hw * 2 + 0.3, 0.2], [hw + 0.1, 0, 0.2, hd * 2], [-hw - 0.1, 0, 0.2, hd * 2]].forEach(([x, z, w, d]) => box(F, 'trim', cx + x, y + 0.2, cz + z, w, par, d, col)); };

  /* =========================================================  HOUSES  ========================================================= */
  function house(h) {
    const g = groundOf(h), Fy = g.mx + 0.2, F = mkF(h.x, Fy, h.z, h.rot), hw = h.hw, hd = h.hd, wh = 2.75, wc = WALLS[h.wall], rc = ROOFS[h.roof];
    plinth(F, h, Fy, g.mn); B = HB;
    box(F, 'wall', 0, 0, 0, hw * 2, wh, hd * 2, wc);
    if (h.style === 0) gable(F, 0, wh, 0, hw, hd, 1.5, 0.45, rc, wc, true);
    else if (h.style === 1) hip(F, 0, wh, 0, hw, hd, 1.35, 0.5, mul(rc, 1.15));
    else flatRoof(F, 0, wh, 0, hw, hd, mul(wc, 0.8), 0.35);
    /* front: door + two windows; sides and back: one window each */
    const door = h.seed % 2 ? 0.9 : -0.9;
    face(F, 'trim', 'f', hw, hd, door - 0.55, door + 0.55, 0, 2.1, 0.03, DOOR);
    win(F, 'f', hw, hd, door > 0 ? -hw + 1.7 : hw - 1.7, 1.0, 1.2, 1.15); if (hw >= 4.4) win(F, 'f', hw, hd, door > 0 ? -0.5 : 0.5, 1.0, 1.0, 1.15);
    win(F, 'l', hw, hd, 0, 1.0, 1.2, 1.15); win(F, 'r', hw, hd, 0, 1.0, 1.2, 1.15); win(F, 'b', hw, hd, -1.4, 1.0, 1.2, 1.15); win(F, 'b', hw, hd, 1.4, 1.0, 1.2, 1.15);
    /* porch: deck, posts, little roof, step */
    box(F, 'trim', 0, -0.12, hd + 0.8, hw * 2 - 0.6, 0.16, 1.6, CONC);
    box(F, 'trim', 0, -0.2, hd + 1.9, 1.8, 0.12, 0.5, CONC);
    if (h.veranda) {
      for (const sx of [-1, 1]) box(F, 'trim', sx * (hw - 0.5), 0, hd + 1.45, 0.14, 2.45, 0.14, TRIM);
      quad(F, 'roof', [[-hw + 0.1, 2.55, hd + 1.7], [hw - 0.1, 2.55, hd + 1.7], [hw - 0.1, 2.9, hd - 0.02], [-hw + 0.1, 2.9, hd - 0.02]], rc, 3);
    } else box(F, 'trim', 0, 2.45, hd + 0.9, hw * 2 - 0.8, 0.12, 1.8, mul(wc, 0.7));
    if (h.tank) { const tx = hw - 1.1, tz = -hd - 1.1; for (const [a, b] of [[-0.4, -0.4], [0.4, -0.4], [-0.4, 0.4], [0.4, 0.4]]) box(F, 'trim', tx + a, 0, tz + b, 0.08, 1.1, 0.08, DARK); cyl(F, 'trim', tx, 1.1, tz, 0.55, 1.0, hexRGB('#1d2226'), 10); }
    B = B0; collide(h); h.Fy = Fy; h.doorX = door; h.collider = colliders[colliders.length - 1];
    return { door: W(F, 0, 0, 3.5) };
  }

  /* =========================================================  TOWN BUILDINGS  ========================================================= */
  const drawSign = (bg, fg, text, font = 700) => (g, w, h) => { g.fillStyle = bg; g.fillRect(0, 0, w, h); g.strokeStyle = fg; g.lineWidth = 3; g.strokeRect(4, 4, w - 8, h - 8); g.fillStyle = fg; g.textAlign = 'center'; g.textBaseline = 'middle'; let sz = 34; g.font = `${font} ${sz}px "Bricolage Grotesque", Arial, sans-serif`; while (g.measureText(text).width > w - 24 && sz > 12) { sz -= 2; g.font = `${font} ${sz}px "Bricolage Grotesque", Arial, sans-serif`; } g.fillText(text, w / 2, h / 2 + 2); };
  const shopSign = (b, c) => signOn.bind(null);
  void shopSign;

  function shop(b, Fy, F, o = {}) {
    const hw = b.hw, hd = b.hd, pal = SHOPC[(b.colour || 0) % SHOPC.length], wc = o.wall || pal[0], ac = o.awn || pal[1], h = o.h || 4.0;
    box(F, 'wall', 0, 0, 0, hw * 2, h, hd * 2, wc); flatRoof(F, 0, h, 0, hw, hd, mul(wc, 0.75), 0.55);
    /* awning + windows + door */
    quad(F, 'roof', [[-hw + 0.3, 3.0, hd + 1.4], [hw - 0.3, 3.0, hd + 1.4], [hw - 0.3, 3.5, hd + 0.02], [-hw + 0.3, 3.5, hd + 0.02]], ac, 2);
    const n = Math.max(2, Math.round(hw / 2.6));
    for (let i = 0; i < n; i++) { const u = -hw + (i + 0.5) * (hw * 2 / n); if (Math.abs(u) < 1.3 && n % 2) continue; win(F, 'f', hw, hd, u, 0.75, Math.min(2.4, hw * 2 / n - 0.7), 1.9, true); }
    face(F, 'trim', 'f', hw, hd, -0.65, 0.65, 0, 2.2, 0.03, DOOR); face(F, 'glassLit', 'f', hw, hd, -0.5, 0.5, 0.9, 2.0, 0.05, [1, 1, 1]);
    win(F, 'l', hw, hd, 0, 1.2, 1.4, 1.4, false); win(F, 'r', hw, hd, 0, 1.2, 1.4, 1.4, false);
    signOn(F, 'f', hw, hd, -hw + 0.6, hw - 0.6, h - 0.35, h + 0.45, 'S:' + b.name, drawSign('#' + ac.map(v => Math.round(v * 255).toString(16).padStart(2, '0')).join(''), '#fff8e4', b.name), 0.08);
    if (o.pillars) for (const sx of [-1, 1]) for (const k of [0.45, 0.8]) cyl(F, 'trim', sx * hw * k, 0, hd + 1.2, 0.28, 3.4, TRIM, 8);
    if (o.tables) for (let i = 0; i < 4; i++) { const tx = (i - 1.5) * 3.2; cyl(F, 'trim', tx, 0, hd + 3.3, 0.45, 0.04, hexRGB('#eee8d8'), 8); cyl(F, 'trim', tx, 0, hd + 3.3, 0.04, 0.75, DARK, 5); box(F, 'trim', tx - 0.8, 0, hd + 3.3, 0.4, 0.45, 0.4, ac); box(F, 'trim', tx + 0.8, 0, hd + 3.3, 0.4, 0.45, 0.4, ac); }
  }
  function hall(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#e9dfc6'), H = 7.2;
    box(F, 'wall', 0, 0, 0, hw * 2, H, hd * 2, wc); hip(F, 0, H, 0, hw, hd, 2.2, 0.8, hexRGB('#5a4a44'));
    for (let i = 0; i < 6; i++) { const u = -hw + 2 + i * ((hw * 2 - 4) / 5); if (Math.abs(u) < 3) continue; win(F, 'f', hw, hd, u, 0.9, 1.3, 1.9, true); win(F, 'f', hw, hd, u, 4.2, 1.3, 1.9, i % 2 === 0); }
    for (const s of ['l', 'r']) for (let i = -1; i <= 1; i++) { win(F, s, hw, hd, i * 2.6, 0.9, 1.2, 1.8); win(F, s, hw, hd, i * 2.6, 4.2, 1.2, 1.8); }
    for (let i = 0; i < 4; i++) cyl(F, 'trim', -2.7 + i * 1.8, 0, hd + 2.2, 0.36, 6.2, TRIM, 10);
    box(F, 'trim', 0, 6.2, hd + 1.1, 8.6, 0.9, 2.4, hexRGB('#d9cfb4')); tri(F, 'trim', [[-4.6, 7.1, hd + 2.3], [4.6, 7.1, hd + 2.3], [0, 8.6, hd + 2.3]], hexRGB('#e9dfc6'));
    for (let i = 0; i < 4; i++) box(F, 'trim', 0, -0.3 + i * 0.2, hd + 3.0 + (3 - i) * 0.0 + i * 0.0, 5.4 - i * 0.0, 0.2, 0.7, CONC);
    face(F, 'trim', 'f', hw, hd, -1.1, 1.1, 0, 3.1, 0.03, DOOR);
    signOn(F, 'f', hw, hd, -4.0, 4.0, 5.55, 6.35, 'S:TOWN HALL', drawSign('#f3ecd8', '#2a2f4a', 'TOWN HALL'), 2.52 + 0.0);
    /* clock tower */
    box(F, 'wall', 0, H + 0.6, 0, 4.2, 6.6, 4.2, wc); hip(F, 0, H + 7.2, 0, 2.1, 2.1, 3.4, 0.35, hexRGB('#3a4a5a'));
    for (const s of ['f', 'b', 'l', 'r']) signOn(F, s, 2.1, 2.1, -1.0, 1.0, H + 3.7, H + 5.7, 'clock', (g, w, h) => { g.fillStyle = '#efe9d4'; g.fillRect(0, 0, w, h); const cx = w / 2, cy = h / 2, r = h * 0.46; g.fillStyle = '#fbf6e6'; g.beginPath(); g.arc(cx, cy, r, 0, TAU); g.fill(); g.strokeStyle = '#2a2a30'; g.lineWidth = 3; g.stroke(); for (let i = 0; i < 12; i++) { const a = i / 12 * TAU; g.beginPath(); g.moveTo(cx + Math.sin(a) * r * 0.8, cy - Math.cos(a) * r * 0.8); g.lineTo(cx + Math.sin(a) * r * 0.95, cy - Math.cos(a) * r * 0.95); g.stroke(); } g.lineWidth = 4; g.beginPath(); g.moveTo(cx, cy); g.lineTo(cx + r * 0.45, cy - r * 0.2); g.stroke(); g.lineWidth = 3; g.beginPath(); g.moveTo(cx, cy); g.lineTo(cx - r * 0.1, cy - r * 0.75); g.stroke(); }, 0.04);
    const fl = mkF(b.x, F.y, b.z, b.rot); void fl;
  }
  function church(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#f2eee2'), H = 5.6;
    box(F, 'wall', 0, 0, 0, hw * 2, H, hd * 2, wc); gable(F, 0, H, 0, hw, hd, 3.2, 0.6, hexRGB('#7a3a32'), wc, false);
    for (const s of ['l', 'r']) for (let i = 0; i < 5; i++) { const u = -hd + 4.5 + i * 3.1; face(F, 'glassLit', s, hw, hd, u - 0.45, u + 0.45, 1.4, 4.4, 0.04, [1, 1, 1]); }
    box(F, 'wall', 0, 0, hd - 2.1, 4.6, 10.5, 4.6, wc); cone(F, 'roof', 0, 10.5, hd - 2.1, 3.4, 5.5, hexRGB('#3b3f4a'), 8);
    box(F, 'trim', 0, 15.9, hd - 2.1, 0.12, 1.5, 0.12, hexRGB('#d9c06a')); box(F, 'trim', 0, 16.8, hd - 2.1, 0.8, 0.12, 0.12, hexRGB('#d9c06a'));
    face(F, 'trim', 'f', 2.3, hd + 0.0, -1.0, 1.0, 0, 3.2, 0.5, DOOR); face(F, 'glassLit', 'f', 2.3, hd, -0.4, 0.4, 7.2, 9.2, 0.5 + 0.0, [1, 1, 1]);
    for (let i = 0; i < 3; i++) box(F, 'trim', 0, -0.25 + i * 0.12, hd + 1.4 + (2 - i) * 0.3, 3.6, 0.14, 0.5, CONC);
  }
  function mosque(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#f1ecdc'), H = 5.2, gc = hexRGB('#3f8a6a');
    box(F, 'wall', 0, 0, 0, hw * 2, H, hd * 2, wc); box(F, 'trim', 0, H, 0, hw * 2 + 0.4, 0.3, hd * 2 + 0.4, hexRGB('#d8cfb6'));
    dome(F, 'roof', 0, H + 0.3, 0, 5.6, gc, 6, 18); cyl(F, 'trim', 0, H + 5.9, 0, 0.09, 1.6, hexRGB('#d9c06a'), 5, 0.02);
    for (const [sx, sz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) { const x = sx * (hw - 1.6), z = sz * (hd - 1.6); cyl(F, 'trim', x, H + 0.3, z, 1.5, 0.9, wc, 10); dome(F, 'roof', x, H + 1.2, z, 1.5, gc, 4, 10); }
    for (const s of ['f', 'b']) for (let i = -2; i <= 2; i++) face(F, i % 2 === 0 ? 'glassLit' : 'glassDark', s, hw, hd, i * 2.6 - 0.5, i * 2.6 + 0.5, 1.2, 3.7, 0.03, [1, 1, 1]);
    for (const s of ['l', 'r']) for (let i = -2; i <= 2; i++) face(F, 'glassLit', s, hw, hd, i * 3.0 - 0.5, i * 3.0 + 0.5, 1.2, 3.7, 0.03, [1, 1, 1]);
    const mx = hw + 1.6, mz = hd - 1.6; cyl(F, 'wall', mx, 0, mz, 1.0, 14, wc, 10, 0.85, false); cyl(F, 'trim', mx, 11, mz, 1.35, 0.3, hexRGB('#d8cfb6'), 10); cyl(F, 'trim', mx, 11.3, mz, 0.75, 2.2, wc, 10, 0.75, false); dome(F, 'roof', mx, 13.5, mz, 0.85, gc, 4, 10);
    box(F, 'trim', 0, 0, hd + 0.35, 3.2, 3.4, 0.7, hexRGB('#d8cfb6')); face(F, 'trim', 'f', hw, hd, -0.9, 0.9, 0, 3.0, 0.72, DOOR);
  }
  function clinic(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#f4f6f2'), H = 3.6;
    box(F, 'wall', 0, 0, 0, hw * 2, H, hd * 2, wc); gable(F, 0, H, 0, hw, hd, 1.4, 0.7, hexRGB('#3e7a63'), wc, true);
    face(F, 'trim', 'f', hw, hd, -hw, hw, 0.0, 0.7, 0.03, hexRGB('#3e7a63'));
    for (let i = 0; i < 6; i++) { const u = -hw + 2.2 + i * ((hw * 2 - 4.4) / 5); if (Math.abs(u) < 1.4) continue; win(F, 'f', hw, hd, u, 1.0, 1.5, 1.4, true); }
    face(F, 'trim', 'f', hw, hd, -0.8, 0.8, 0, 2.3, 0.03, hexRGB('#2f5d4a'));
    for (const sx of [-1, 1]) for (const k of [0.15, 0.45]) box(F, 'trim', sx * hw * k * 1.4, 0, hd + 1.5, 0.16, 2.8, 0.16, TRIM);
    quad(F, 'roof', [[-hw * 0.7, 2.8, hd + 1.8], [hw * 0.7, 2.8, hd + 1.8], [hw * 0.7, 3.1, hd - 0.02], [-hw * 0.7, 3.1, hd - 0.02]], hexRGB('#3e7a63'), 3);
    signOn(F, 'f', hw, hd, -3.4, 3.4, H - 0.2, H + 0.5, 'S:Riverdale Clinic', drawSign('#fdfdfb', '#c93a3a', '✚  RIVERDALE CLINIC'), 0.07);
    box(F, 'trim', hw + 4.5, 0, 2, 5.0, 2.2, 2.2, hexRGB('#f4f4f4')); box(F, 'trim', hw + 4.5, 2.2, 2, 5.0, 0.3, 2.2, hexRGB('#c93a3a'), { top: hexRGB('#c93a3a') });   // ambulance
    for (const sx of [-1, 1]) cyl(F, 'trim', hw + 4.5 + sx * 1.6, 0, 3.1, 0.38, 0.3, DARK, 8);
  }
  function police(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#e9e4d4');
    box(F, 'wall', 0, 0, 0, hw * 2, 3.4, hd * 2, wc); gable(F, 0, 3.4, 0, hw, hd, 1.3, 0.6, hexRGB('#2c4f7c'), wc, true);
    face(F, 'trim', 'f', hw, hd, -hw, hw, 0.0, 0.6, 0.03, hexRGB('#2c4f7c')); face(F, 'trim', 'f', hw, hd, -0.7, 0.7, 0, 2.2, 0.03, hexRGB('#2c4f7c'));
    win(F, 'f', hw, hd, -3.0, 1.0, 1.3, 1.3, true); win(F, 'f', hw, hd, 3.0, 1.0, 1.3, 1.3, false); win(F, 'l', hw, hd, 0, 1, 1.2, 1.2); win(F, 'r', hw, hd, 0, 1, 1.2, 1.2);
    signOn(F, 'f', hw, hd, -3.0, 3.0, 2.35, 3.05, 'S:POLICE POST', drawSign('#2c4f7c', '#f6f1e0', 'POLICE POST'), 0.06);
    cyl(F, 'trim', hw + 1.2, 0, hd + 0.5, 0.05, 4.2, DARK, 5); box(F, 'glassLit', hw + 1.2, 4.2, hd + 0.5, 0.3, 0.3, 0.3, [1, 1, 1], { noTop: false });
  }
  function fire(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#efe8da'), H = 4.8;
    box(F, 'wall', 0, 0, 0, hw * 2, H, hd * 2, wc); flatRoof(F, 0, H, 0, hw, hd, hexRGB('#8a2b2b'), 0.5);
    for (const u of [-3, 3]) { face(F, 'trim', 'f', hw, hd, u - 1.9, u + 1.9, 0, 3.8, 0.04, hexRGB('#b8322a')); for (let k = 0; k < 6; k++) face(F, 'trim', 'f', hw, hd, u - 1.9, u + 1.9, 0.5 + k * 0.6, 0.58 + k * 0.6, 0.06, hexRGB('#8f241e')); }
    box(F, 'wall', hw - 1.6, H, -hd + 1.6, 2.6, 5.0, 2.6, wc); flatRoof(F, hw - 1.6, H + 5.0, -hd + 1.6, 1.3, 1.3, hexRGB('#8a2b2b'), 0.3);
    signOn(F, 'f', hw, hd, -4.5, 4.5, 4.05, 4.65, 'S:FIRE STATION', drawSign('#8a2b2b', '#fff3e0', 'FIRE STATION'), 0.07);
    box(F, 'trim', -hw - 0.0, 0, hd + 5.0, 5.4, 2.4, 2.4, hexRGB('#b8322a'));   // a fire engine parked outside
  }
  function fuel(b, Fy, F) {
    const hw = b.hw, hd = b.hd;
    for (const [sx, sz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) cyl(F, 'trim', sx * (hw - 1.4), 0, sz * (hd - 2.2), 0.3, 5.0, TRIM, 8);
    box(F, 'trim', 0, 5.0, 0, hw * 2, 0.7, hd * 2 - 2, hexRGB('#d8392f'), { top: hexRGB('#d8392f') }); box(F, 'trim', 0, 5.7, 0, hw * 2, 0.12, hd * 2 - 2, TRIM);
    for (const sx of [-1, 1]) { box(F, 'trim', sx * 3.3, 0, 0, 0.5, 1.5, 0.9, hexRGB('#e6e2d6')); box(F, 'trim', sx * 3.3, 1.5, 0, 0.55, 0.45, 0.95, hexRGB('#2a2d33')); box(F, 'trim', sx * 3.3, 0, 0.0, 0.9, 0.18, 2.2, CONC); }
    box(F, 'wall', 0, 0, -hd - 2.0, 9, 3.4, 3.6, hexRGB('#efe8da')); flatRoof(F, 0, 3.4, -hd - 2.0, 4.5, 1.8, hexRGB('#d8392f'), 0.3); win(F, 'f', 4.5, -hd - 0.2, -2, 0.9, 2.6, 1.8, true); win(F, 'f', 4.5, -hd - 0.2, 2.2, 0.9, 2.6, 1.8, true);
    signOn(F, 'f', 4.5, -hd - 0.2, -4, 4, 3.4, 3.9, 'S:FUEL', drawSign('#d8392f', '#fff8e4', 'KALAMBA FUEL'), 0.07);
    cyl(F, 'trim', -hw - 1.2, 0, hd + 1.0, 0.18, 7, DARK, 6); box(F, 'sign', -hw - 1.2, 6.6, hd + 1.0, 0.1, 0.1, 0.1, TRIM, { noTop: true });
  }
  function school(b, Fy, F) {
    const hw = b.hw, hd = b.hd, wc = hexRGB('#f0e2a8'), H = 3.2;
    box(F, 'wall', 0, 0, 0, hw * 2, H, hd * 2, wc); gable(F, 0, H, 0, hw, hd, 1.2, 0.8, hexRGB('#2c6a9a'), wc, true);
    for (let i = 0; i < Math.floor(hw * 2 / 4); i++) { const u = -hw + 2 + i * 4; for (const s of ['f', 'b']) win(F, s, hw, hd, u, 0.9, 1.6, 1.4, i % 3 === 0); }
    for (let i = 0; i <= Math.floor(hw * 2 / 4); i++) box(F, 'trim', -hw + i * 4, 0, hd + 1.4, 0.18, 2.7, 0.18, hexRGB('#2c6a9a'));
    quad(F, 'roof', [[-hw, 2.7, hd + 1.5], [hw, 2.7, hd + 1.5], [hw, 3.0, hd - 0.02], [-hw, 3.0, hd - 0.02]], hexRGB('#2c6a9a'), 3);
    if (b.name) signOn(F, 'f', hw, hd, -6, 6, 3.5, 4.3, 'S:' + b.name, drawSign('#2c6a9a', '#fff3c4', b.name), 0.1);
    face(F, 'trim', 'f', hw, hd, -0.7, 0.7, 0, 2.2, 0.03, DOOR);
  }
  /* ---- architectural detail pass (2026-12-01): keeps every building's identity, adds depth. Same buckets as the shells, so no extra draw calls. ---- */
  const STONE = hexRGB('#d8cfb6'), SLATE = hexRGB('#4a4f58');
  const basePlinth = (F, hw, hd, c = CONC) => { box(F, 'trim', 0, 0, 0, hw * 2 + 0.3, 0.35, hd * 2 + 0.3, c); };           // stone base all round
  const cornice = (F, hw, hd, y, c = STONE) => { box(F, 'trim', 0, y, 0, hw * 2 + 0.5, 0.22, hd * 2 + 0.5, c); box(F, 'trim', 0, y - 0.28, 0, hw * 2 + 0.2, 0.28, hd * 2 + 0.2, mul(c, 0.92)); };
  const quoins = (F, hw, hd, h, c = STONE) => { for (const sx of [-1, 1]) for (const sz of [-1, 1]) for (let y = 0.4; y < h - 0.5; y += 0.9) box(F, 'trim', sx * (hw - 0.14), y, sz * (hd - 0.14), 0.42 + (y % 1.8 < 0.9 ? 0.06 : 0), 0.45, 0.42, c); };
  const steps = (F, hd, w, n = 3, z0 = 0) => { for (let i = 0; i < n; i++) box(F, 'trim', 0, 0, hd + z0 + 0.28 + (n - 1 - i) * 0.0 + i * 0.0 - 0.0 + (n - i) * 0.0, w, 0.12 * (n - i), 0.34 * (n - i) + 0.1, CONC); };
  const sills = (F, hw, hd, y, n, gap, w = 1.1) => { for (let i = 0; i < n; i++) box(F, 'trim', (i - (n - 1) / 2) * gap, y, hd + 0.05, w, 0.09, 0.2, TRIM); };
  const rooftop = (F, x, z, y, seed) => { box(F, 'trim', x, y, z, 1.1, 0.7, 0.9, hexRGB('#aab2b8')); cyl(F, 'trim', x + 1.5, y, z, 0.55, 1.1, hexRGB('#5d6770'), 8); cyl(F, 'trim', x - 1.3, y, z + 0.2, 0.05, 2.3 + (seed % 3) * 0.5, DARK, 4); };
  const DETAIL = {
    shop: (F, b, hw, hd) => { const h = 4.0; basePlinth(F, hw, hd); cornice(F, hw, hd, h - 0.05); quoins(F, hw, hd, h); steps(F, hd, 2.0, 2, 0.0); sills(F, hw, hd, 0.7, Math.max(2, Math.round(hw / 2.6)), hw * 2 / Math.max(2, Math.round(hw / 2.6))); rooftop(F, hw * 0.45, -hd * 0.3, h + 0.6, b.colour | 0); },
    bank: (F, b, hw, hd) => { basePlinth(F, hw, hd, STONE); cornice(F, hw, hd, 4.5, STONE); quoins(F, hw, hd, 4.6); steps(F, hd, 3.6, 3, 1.2); box(F, 'trim', 0, 4.6, hd + 0.6, hw * 1.3, 0.5, 1.4, STONE); rooftop(F, -hw * 0.4, 0, 5.2, 1); },
    library: (F, b, hw, hd) => { basePlinth(F, hw, hd, STONE); cornice(F, hw, hd, 4.7, STONE); steps(F, hd, 3.6, 3, 1.2); for (const sx of [-1, 1]) cyl(F, 'trim', sx * (hw - 0.5), 0.35, hd + 0.2, 0.22, 4.1, TRIM, 8); rooftop(F, hw * 0.3, 0, 5.4, 2); },
    hall: (F, b, hw, hd) => { basePlinth(F, hw, hd, STONE); quoins(F, hw, hd, 7.2); cornice(F, hw, hd, 7.15); steps(F, hd, 6, 3, 2.2); for (const sx of [-1, 1]) box(F, 'trim', sx * 5.2, 0, hd + 0.6, 0.9, 6.4, 0.5, STONE); for (let i = 0; i < 12; i++) box(F, 'trim', -hw + 0.8 + i * ((hw * 2 - 1.6) / 11), 7.2, hd + 0.15, 0.22, 0.5, 0.22, STONE); },
    church: (F, b, hw, hd) => { basePlinth(F, hw, hd, CONC); for (const s of [-1, 1]) for (let i = 0; i < 4; i++) box(F, 'trim', s * (hw + 0.2), 0, -hd + 3 + i * 3.4 + 1.5, 0.5, 4.2 - i * 0.0, 0.5, CONC); cyl(F, 'trim', 0, 7.8, hd + 0.05, 0.9, 0.12, STONE, 12); steps(F, hd, 3.4, 3, 0.4); },
    clinic: (F, b, hw, hd) => { basePlinth(F, hw, hd, CONC); cornice(F, hw, hd, 3.5, TRIM); steps(F, hd, 3.0, 2, 1.6); rooftop(F, hw * 0.5, 0, 4.2, 3); for (const sx of [-1, 1]) box(F, 'trim', sx * (hw * 0.62), 0, hd + 1.0, 0.7, 0.4, 2.2, hexRGB('#4f9a52')); },
    police: (F, b, hw, hd) => { basePlinth(F, hw, hd, CONC); cornice(F, hw, hd, 3.3, TRIM); steps(F, hd, 2.0, 2, 0.1); box(F, 'trim', 0, 3.45, hd - 0.2, 1.8, 0.6, 0.2, hexRGB('#2c4f7c')); rooftop(F, -hw * 0.5, 0, 3.9, 2); },
    fire: (F, b, hw, hd) => { basePlinth(F, hw, hd, CONC); cornice(F, hw, hd, 4.75, hexRGB('#d8cfc0')); quoins(F, hw, hd, 4.8, hexRGB('#d8cfc0')); box(F, 'trim', 0, 4.9, hd + 0.2, 2.0, 0.6, 0.2, hexRGB('#b8322a')); cyl(F, 'trim', -hw + 1.5, 4.8, 0, 0.12, 3.6, DARK, 5); },
    school: (F, b, hw, hd) => { basePlinth(F, hw, hd, CONC); cornice(F, hw, hd, 3.15, TRIM); steps(F, hd, 3.2, 3, 1.5); box(F, 'trim', 0, 3.1, hd - 0.0, 3.0, 1.4, 1.4, hexRGB('#f0e2a8')); tri(F, 'trim', [[-1.7, 4.5, hd + 0.8], [1.7, 4.5, hd + 0.8], [0, 5.5, hd + 0.8]], hexRGB('#2c6a9a')); box(F, 'trim', 0, 5.5, hd + 0.2, 0.7, 0.9, 0.7, hexRGB('#d9c06a')); cyl(F, 'trim', hw - 2, 0, hd + 3.6, 0.07, 6.5, hexRGB('#c9ced4'), 5); box(F, 'trim', hw - 1.6, 5.6, hd + 3.6, 0.8, 0.5, 0.04, hexRGB('#2f7a3a')); },
    restaurant: (F, b, hw, hd) => DETAIL.shop(F, b, hw, hd), post: (F, b, hw, hd) => DETAIL.shop(F, b, hw, hd), grocery: (F, b, hw, hd) => DETAIL.shop(F, b, hw, hd)
  };
  const withDetail = (k, fn) => (b, Fy, F) => { fn(b, Fy, F); const d = DETAIL[k]; if (d) try { d(F, b, b.hw, b.hd); } catch (e) { console.warn('[town] detail ' + k, e); } };
  const BUILD = { shop: (b, Fy, F) => shop(b, Fy, F), bank: (b, Fy, F) => shop(b, Fy, F, { pillars: true, wall: hexRGB('#ece6d4'), awn: hexRGB('#1f4f7a'), h: 4.6 }), post: (b, Fy, F) => shop(b, Fy, F, { wall: hexRGB('#f0d9a0'), awn: hexRGB('#b8322a') }), grocery: (b, Fy, F) => shop(b, Fy, F, { wall: hexRGB('#dff0cf'), awn: hexRGB('#2f7a3a') }), restaurant: (b, Fy, F) => shop(b, Fy, F, { tables: true, wall: hexRGB('#f2d9b8'), awn: hexRGB('#7a3a22') }), library: (b, Fy, F) => shop(b, Fy, F, { pillars: true, wall: hexRGB('#d9a88a'), awn: hexRGB('#5a3a2a'), h: 4.8 }), hall, church, mosque, clinic, police, fire, fuel, school };
  for (const k of Object.keys(BUILD)) BUILD[k] = withDetail(k, BUILD[k]);

  /* =========================================================  GROUND: roads, plazas, pitch, fields  ========================================================= */
  const ribbonTris = (mat, pts, halfW, lift, tile, col = [1, 1, 1]) => {
    let s = 0;
    for (let i = 0; i < pts.length - 1; i++) {
      const a = pts[i], b = pts[i + 1], dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1, nx = -dz / l * halfW, nz = dx / l * halfW;
      const y = p => terrainH(p.x, p.z) + lift, yl = (p, k) => Math.max(terrainH(p.x + nx * k, p.z + nz * k), terrainH(p.x, p.z), terrainH(p.x - nx * k, p.z - nz * k)) + lift;
      const ya = yl(a, 1), yb = yl(b, 1); void y;
      const o = B.bucket(mat, a.x, a.z), v0 = s / tile, v1 = (s + l) / tile;
      const P = [[a.x - nx, ya, a.z - nz, 0, v0], [a.x + nx, ya, a.z + nz, 1, v0], [b.x + nx, yb, b.z + nz, 1, v1], [b.x - nx, yb, b.z - nz, 0, v1]];
      for (const k of [0, 1, 2, 0, 2, 3]) { o.pos.push(P[k][0], P[k][1], P[k][2]); o.nor.push(0, 1, 0); o.uv.push(P[k][3], P[k][4]); o.col.push(col[0], col[1], col[2]); }
      s += l;
    }
  };
  const subdiv = (pts, step) => { const out = []; for (let i = 0; i < pts.length - 1; i++) { const a = pts[i], b = pts[i + 1], n = Math.max(1, Math.ceil(Math.hypot(b.x - a.x, b.z - a.z) / step)); for (let k = 0; k < n; k++) out.push({ x: a.x + (b.x - a.x) * k / n, z: a.z + (b.z - a.z) * k / n }); } out.push(pts[pts.length - 1]); return out; };
  const smoothLine = (ctl, step = 2) => { const out = []; for (let i = 0; i < ctl.length - 1; i++) { const p0 = ctl[Math.max(0, i - 1)], p1 = ctl[i], p2 = ctl[i + 1], p3 = ctl[Math.min(ctl.length - 1, i + 2)], n = Math.max(2, Math.ceil(Math.hypot(p2[0] - p1[0], p2[1] - p1[1]) / step)); for (let k = 0; k < n; k++) { const t = k / n, t2 = t * t, t3 = t2 * t; out.push({ x: 0.5 * (2 * p1[0] + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3), z: 0.5 * (2 * p1[1] + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3) }); } } out.push({ x: ctl[ctl.length - 1][0], z: ctl[ctl.length - 1][1] }); return out; };
  /* a flat rectangle that follows the ground (junction squares, plazas, fields) */
  function patch(mat, cx, cz, hx, hz, lift, step = 4, uvs = 8, rot = 0) {
    const nx = Math.max(1, Math.ceil(hx * 2 / step)), nz = Math.max(1, Math.ceil(hz * 2 / step)), o = B.bucket(mat, cx, cz);
    const at = (i, j) => { const x = cx - hx + i * hx * 2 / nx, z = cz - hz + j * hz * 2 / nz; return [x, terrainH(x, z) + lift, z, uvs ? x / uvs : i / nx, uvs ? z / uvs : j / nz]; };
    for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { const a = at(i, j), b = at(i + 1, j), c = at(i + 1, j + 1), d = at(i, j + 1); for (const q of [a, d, c, a, c, b]) { o.pos.push(q[0], q[1], q[2]); o.nor.push(0, 1, 0); o.uv.push(uvs ? q[3] : q[3], uvs ? q[4] : q[4]); o.col.push(1, 1, 1); } }
    void rot;
  }
  const hw = STREET.halfW, wk = STREET.walk;
  /* town streets: ribbons between junctions (tarmac + pavements as one texture), squares at junctions, pavement fill on the missing sides */
  P.streets.rib.forEach(r => ribbonTris('tar', subdiv([{ x: r.a[0], z: r.a[1] }, { x: r.b[0], z: r.b[1] }], 4), hw + wk, 0.05, 10.8 / 1.35));
  P.streets.nodes.forEach(n => {
    patch('tarPlain', n.x, n.z, hw, hw, 0.055, 3.6, 0);
    const has = { e: P.streets.axis.some(s => s.o === 'x' && Math.abs(s.c - n.z) < 0.1 && s.b[0] > n.x + 0.1), w: P.streets.axis.some(s => s.o === 'x' && Math.abs(s.c - n.z) < 0.1 && s.a[0] < n.x - 0.1), s: P.streets.axis.some(s => s.o === 'z' && Math.abs(s.c - n.x) < 0.1 && s.b[1] > n.z + 0.1), n: P.streets.axis.some(s => s.o === 'z' && Math.abs(s.c - n.x) < 0.1 && s.a[1] < n.z - 0.1) };
    const fill = (cx, cz, hx, hz) => patch('market', cx, cz, hx, hz, 0.06, 3, 6);
    if (!has.e) fill(n.x + hw + wk / 2, n.z, wk / 2, hw + wk); if (!has.w) fill(n.x - hw - wk / 2, n.z, wk / 2, hw + wk);
    if (!has.s) fill(n.x, n.z + hw + wk / 2, hw + wk, wk / 2); if (!has.n) fill(n.x, n.z - hw - wk / 2, hw + wk, wk / 2);
  });
  P.links.forEach(l => ribbonTris('tar', smoothLine(l, 3), hw + wk, 0.05, 10.8 / 1.35));
  P.lanes.forEach(l => ribbonTris('murram', subdiv(l.pts.length > 2 ? smoothLine(l.pts, 3) : l.pts.map(p => ({ x: p[0], z: p[1] })), 4), LANE.halfW, 0.04, 8));
  P.plazas.forEach(q => patch(q.tex, q.x, q.z, q.hx, q.hz, 0.07, 4, q.tex === 'yard' ? 8 : 6));
  { const S = P.sports.pitch; patch('pitch', S.x, S.z, S.hw + 2, S.hd + 2, 0.06, 6, 0); }
  P.fields.forEach((f, i) => patch('field' + (i % 2), f.x, f.z, f.hx, f.hz, 0.04, 6, 0));

  /* =========================================================  SET PIECES  ========================================================= */
  const flat = (x, z) => terrainH(x, z);
  const prop = (F, mat, ...a) => box(F, mat, ...a);
  function setPieces() {
    const F0 = (x, z, rot = 0) => mkF(x, flat(x, z), z, rot);
    /* civic square: fountain, benches, flower beds */
    { const F = F0(-135, -60); cyl(F, 'trim', 0, 0, 0, 3.6, 0.55, hexRGB('#b4aea0'), 20); scene.add(waterDisc(3.0, -135, flat(-135, -60) + 0.58, -60, { depth: 0.5, churn: 0.8 }), fountainJets(-135, -60, [{ n: 380, y: flat(-135, -60) + 2.35, speed: 3.0, out: 1.15, from: 0.15, floor: flat(-135, -60) + 0.58 }, { n: 420, y: flat(-135, -60) + 0.6, speed: 3.5, out: -1.2, from: 2.8, floor: flat(-135, -60) + 0.58, streams: 14 }])); cyl(F, 'trim', 0, 0, 0, 0.5, 2.2, hexRGB('#b4aea0'), 8, 0.3); cyl(F, 'trim', 0, 2.2, 0, 1.3, 0.12, hexRGB('#b4aea0'), 14);
      for (const [x, z, r] of [[-12, -5, 0], [12, -5, 0], [-12, 6, Math.PI], [12, 6, Math.PI], [0, -11, 0], [0, 11, Math.PI]]) { const Fb = F0(-135 + x, -60 + z, r); box(Fb, 'trim', 0, 0.4, 0, 1.7, 0.08, 0.5, hexRGB('#7a5a38')); box(Fb, 'trim', 0, 0.75, -0.22, 1.7, 0.3, 0.06, hexRGB('#7a5a38')); box(Fb, 'trim', -0.7, 0, 0, 0.08, 0.4, 0.4, DARK); box(Fb, 'trim', 0.7, 0, 0, 0.08, 0.4, 0.4, DARK); }
      for (const [x, z] of [[-9, 0], [9, 0]]) box(F0(-135 + x, -60 + z), 'trim', 0, 0, 0, 3.0, 0.35, 1.6, hexRGB('#4f8a3c'), { top: hexRGB('#d36a8c') }); }
    /* market: stalls in rows, crates; bus rank: shelter + minibuses */
    { const cols = ['#d8392f', '#e8a83a', '#3a8ac4', '#4f9a4a', '#c46aa0'].map(hexRGB);
      for (let r = 0; r < 3; r++) for (let c = 0; c < 4; c++) { const x = -97 + c * 6.2 + (r % 2) * 1.2, z = 14 + r * 7.2, F = F0(x, z, 0), col = cols[(r * 4 + c) % cols.length];
        box(F, 'trim', 0, 0, 0, 2.6, 0.9, 1.3, hexRGB('#8a6a46')); for (const sx of [-1, 1]) box(F, 'trim', sx * 1.3, 0, 0.6, 0.07, 2.3, 0.07, DARK); quad(F, 'roof', [[-1.6, 2.15, 1.6], [1.6, 2.15, 1.6], [1.6, 2.5, -0.5], [-1.6, 2.5, -0.5]], col, 2);
        box(F, 'trim', -0.6, 0.9, 0, 0.6, 0.3, 0.5, hexRGB('#d8923a')); box(F, 'trim', 0.5, 0.9, 0, 0.5, 0.25, 0.5, hexRGB('#5a9a3a')); }
      const Fs = F0(-72, 41, 0); for (const sx of [-1, 0, 1]) box(Fs, 'trim', sx * 3.2, 0, 0, 0.14, 2.6, 0.14, DARK); quad(Fs, 'roof', [[-4.2, 2.6, 1.6], [4.2, 2.6, 1.6], [4.2, 2.8, -1.0], [-4.2, 2.8, -1.0]], hexRGB('#3a8ac4'), 3); box(Fs, 'trim', 0, 0.45, -0.7, 7.4, 0.08, 0.5, hexRGB('#7a5a38'));
      [[-71, 24], [-71, 29], [-71, 34]].forEach(([x, z], i) => { const F = F0(x, z, Math.PI / 2 * (i % 2 ? 1 : 1)); box(F, 'trim', 0, 0.4, 0, 2.1, 1.7, 5.3, hexRGB('#f2f2f0')); box(F, 'trim', 0, 2.1, -0.3, 2.0, 0.4, 3.2, hexRGB('#f2f2f0')); face(F, 'glassDark', 'r', 1.05, 2.65, -2.4, 0.6, 1.2, 2.0, 0.02, [1, 1, 1]); face(F, 'glassDark', 'l', 1.05, 2.65, -0.6, 2.4, 1.2, 2.0, 0.02, [1, 1, 1]); box(F, 'trim', 0, 1.0, 0, 2.12, 0.3, 5.32, hexRGB('#2f6ea8'), { noTop: true }); for (const sx of [-1, 1]) for (const sz of [-1.6, 1.8]) cyl(F, 'trim', sx * 1.0, 0, sz, 0.38, 0.4, DARK, 8); }); }
    /* school playground: swings, slide, seesaw + goalposts at the little pitch */
    { for (const x of [-176, -170]) { const F = F0(x, -118, 0); for (const sx of [-1, 1]) { box(F, 'trim', sx * 1.6, 0, -0.5, 0.1, 2.5, 0.1, hexRGB('#2c6a9a')); box(F, 'trim', sx * 1.6, 0, 0.5, 0.1, 2.5, 0.1, hexRGB('#2c6a9a')); } box(F, 'trim', 0, 2.45, 0, 3.4, 0.1, 0.1, hexRGB('#2c6a9a')); for (const sx of [-0.5, 0.5]) { box(F, 'trim', sx, 0.5, 0, 0.03, 1.95, 0.03, DARK); box(F, 'trim', sx, 0.45, 0, 0.45, 0.06, 0.25, hexRGB('#d8392f')); } }
      const F = F0(-190, -116, 0); box(F, 'trim', 0, 0, 0, 0.9, 2.2, 0.9, hexRGB('#e8a83a')); quad(F, 'trim', [[-0.3, 2.0, 0.45], [0.3, 2.0, 0.45], [0.3, 0.2, 3.2], [-0.3, 0.2, 3.2]], hexRGB('#d8392f'), 3);
      for (const x of [-232, -214]) { const Fg = F0(x, -114, 0); box(Fg, 'trim', -1.8, 0, 0, 0.1, 2.2, 0.1, TRIM); box(Fg, 'trim', 1.8, 0, 0, 0.1, 2.2, 0.1, TRIM); box(Fg, 'trim', 0, 2.2, 0, 3.7, 0.1, 0.1, TRIM); } }
    /* football ground: goals, stand, water tower */
    { const S = P.sports.pitch; for (const s of [-1, 1]) { const F = F0(S.x + s * (S.hw - 0.0), S.z, 0); box(F, 'trim', 0, 0, -3.6, 0.12, 2.5, 0.12, TRIM); box(F, 'trim', 0, 0, 3.6, 0.12, 2.5, 0.12, TRIM); box(F, 'trim', 0, 2.5, 0, 0.12, 0.12, 7.32, TRIM); }
      const T = P.sports.stand, F = F0(T.x, T.z, T.rot);
      for (let i = 0; i < 5; i++) box(F, 'trim', 0, 0, i * 0.7 - 1.4, T.hw * 2, 0.5 + i * 0.5, 0.7, hexRGB('#a8a396'));
      for (let i = 0; i < 6; i++) cyl(F, 'trim', -T.hw + 1 + i * ((T.hw * 2 - 2) / 5), 0, 1.7, 0.1, 4.4, DARK, 6); quad(F, 'roof', [[-T.hw - 0.5, 4.3, 2.3], [T.hw + 0.5, 4.3, 2.3], [T.hw + 0.5, 4.9, -2.4], [-T.hw - 0.5, 4.9, -2.4]], hexRGB('#2f6b4a'), 3);
      colliders.push({ x0: T.x - T.hw - 0.5, x1: T.x + T.hw + 0.5, z0: T.z - 3.5, z1: T.z + 3.5 });
      const W0 = P.sports.tower, Ft = F0(W0.x, W0.z, 0); for (const [a, b] of [[-1.6, -1.6], [1.6, -1.6], [-1.6, 1.6], [1.6, 1.6]]) box(Ft, 'trim', a, 0, b, 0.28, 11, 0.28, hexRGB('#8a8f98'), { noTop: true }); cyl(Ft, 'trim', 0, 11, 0, 3.2, 4.2, hexRGB('#d8dde4'), 16, 3.2); cone(Ft, 'roof', 0, 15.2, 0, 3.4, 1.8, hexRGB('#4a4f58'), 16);
      colliders.push({ x0: W0.x - 2, x1: W0.x + 2, z0: W0.z - 2, z1: W0.z + 2 }); }
  }

  /* ---------------- build everything ---------------- */
  const homes = [], places = [], rects = [];
  P.houses.forEach((h, i) => { house(h); const hm = P.homes[i]; homes.push(hm); });
  P.town.forEach(b => {
    const g = groundOf(b), Fy = g.mx + 0.12, F = mkF(b.x, Fy, b.z, b.rot); plinth(F, b, Fy, g.mn);
    (BUILD[b.kind] || BUILD.shop)(b, Fy, F); collide(b);
  });
  setPieces();
  /* quarter-turn-aware rectangles (for the minimap + the survey) */
  P.town.concat(P.houses).forEach(b => { const q = Math.abs(Math.sin(b.rot)) > 0.5; rects.push({ x: b.x, z: b.z, hx: q ? b.hd : b.hw, hz: q ? b.hw : b.hd, kind: b.kind, rot: b.rot }); });
  P.places.forEach(p => places.push(p));

  /* ---- sign atlas texture ---- */
  { const c = cv(1024, 1024), g = c.getContext('2d'); g.fillStyle = '#222'; g.fillRect(0, 0, 1024, 1024);
    signs.forEach(s => { const col = s.i % SC, row = (s.i / SC) | 0; g.save(); g.translate(col * 256, row * 64); g.beginPath(); g.rect(0, 0, 256, 64); g.clip(); try { s.draw(g, 256, 64); } catch (_) {} g.restore(); });
    const t = tex(c, { repeat: false }); MAT.sign = fog(new THREE.MeshStandardMaterial({ map: t, emissiveMap: t, emissive: 0xffffff, emissiveIntensity: 0, roughness: 0.6, side: THREE.DoubleSide })); }

  /* ---- bake the batch into meshes ---- */
  const houseShell = new THREE.Group(); houseShell.name = 'town:houses-code'; group.add(houseShell);
  const bake = (batch, into) => batch.b.forEach(o => {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(o.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(o.nor, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(o.uv, 2)); g.setAttribute('color', new THREE.Float32BufferAttribute(o.col, 3));
    const m = new THREE.Mesh(g, MAT[o.mat]); m.castShadow = ['wall', 'roof', 'trim', 'houseKit'].includes(o.mat); m.receiveShadow = true; m.name = 'town:' + o.mat; into.add(m);
  });
  bake(B0, group); bake(HB, houseShell);
  /* no vertex colours on the textured ground materials: they read white; fine (colour attribute is all 1s) */

  const ground = Object.keys(MAT).filter(k => /^(tar|tarPlain|murram|plaza|market|yard|pitch|field)/.test(k));
  void ground;
  function setNight(n) {
    nightNow = n;
    MAT.glassLit.emissiveIntensity = n * 1.1; MAT.sign.emissiveIntensity = n * 0.85; if (MAT.houseKit) MAT.houseKit.emissiveIntensity = n * 1.1;
    LIFT.forEach(l => { l.u.value = l.k * (1 - 0.85 * n); });
  }
  /* ---- the GLB houses: assembled from houses_v1.glb modules, merged per 72 m cell into ONE material (one atlas), swapped in once loaded ---- */
  let houseGlb = null;
  async function upgradeHouses() {
    const kit = await loadHouseKit(), GB = new Batch(), M = kit.mods;
    /* walls and roofs are tinted through vertex colours; a little more saturation than the palette keeps them from washing out under the overhead sun */
    const sat = (c, k, d) => { const l = c[0] * 0.3 + c[1] * 0.59 + c[2] * 0.11; return [0, 1, 2].map(i => Math.min(1, Math.max(0, (l + (c[i] - l) * k) * d))); };
    MAT.houseKit = fog(new THREE.MeshStandardMaterial({ map: kit.map, emissiveMap: kit.emissiveMap, emissive: 0xffffff, emissiveIntensity: 0, vertexColors: true, roughness: 0.92, metalness: 0, side: THREE.DoubleSide }), { lift: 0.42 });
    kit.map.anisotropy = 4; kit.map.encoding = kit.emissiveMap.encoding = THREE.sRGBEncoding;
    const put = (name, F, mirror, wc, rc, ox = 0, oy = 0, oz = 0, rot = 0) => {
      const m = M[name]; if (!m) return; const rc0 = Math.cos(rot), rs0 = Math.sin(rot);
      for (const part of ['wall', 'roof', 'fix']) {
        const g = m[part]; if (!g) continue; const col = part === 'wall' ? wc : part === 'roof' ? rc : [1, 1, 1], o = GB.bucket('houseKit', F.x, F.z);
        const vp = [], vn = [];
        for (let i = 0; i < g.P.length; i += 3) {
          let x = g.P[i], y = g.P[i + 1], z = g.P[i + 2], nx = g.N[i], ny = g.N[i + 1], nz = g.N[i + 2];
          [x, z] = [x * rc0 + z * rs0 + ox, -x * rs0 + z * rc0 + oz]; [nx, nz] = [nx * rc0 + nz * rs0, -nx * rs0 + nz * rc0]; y += oy;
          if (mirror) { x = -x; nx = -nx; }
          vp.push(F.x + x * F.c + z * F.s, F.y + y, F.z - x * F.s + z * F.c); vn.push(nx * F.c + nz * F.s, ny, -nx * F.s + nz * F.c);
        }
        for (let t = 0; t < g.I.length; t += 3) for (const k of (mirror ? [0, 2, 1] : [0, 1, 2])) { const i = g.I[t + k]; o.pos.push(vp[i * 3], vp[i * 3 + 1], vp[i * 3 + 2]); o.nor.push(vn[i * 3], vn[i * 3 + 1], vn[i * 3 + 2]); o.uv.push(g.U[i * 2], g.U[i * 2 + 1]); o.col.push(col[0], col[1], col[2]); }
      }
    };
    let n = 0;
    for (const h of P.houses) {
      if (h.Fy === undefined) continue;
      const F = mkF(h.x, h.Fy, h.z, h.rot), k = String(Math.round(h.hw * 10)), mirror = h.doorX < 0, wc = sat(WALLS[h.wall], 1.5, 0.94), rc = sat(ROOFS[h.roof], 1.15, h.style === 1 ? 1.1 : 1);
      const ws = h.style === 2 ? 'm' : [0, 1, 2][((h.seed >> 2) % 3 + 3) % 3];
      put(`BODY_${k}_${ws}`, F, mirror, wc, rc); put(`ROOF_${h.style === 0 ? 'g' : h.style === 1 ? 'h' : 'f'}_${k}`, F, mirror, wc, rc);
      put(`PORCH_${h.veranda ? 'v' : 's'}${h.style === 2 ? 2 : 0}_${k}`, F, mirror, wc, rc);
      if (h.tank) put('TANK', F, mirror, wc, rc, h.hw - 1.1, 0, -h.hd - 1.1);
      if (h.style === 0 && h.seed % 5 === 0) put('CHIMNEY', F, mirror, wc, rc, h.hw - 1.3, 2.75 + 0.8, -0.8);
      if (h.seed % 4 === 1) put('AC', F, mirror, wc, rc, -h.hw + 1.5, 0.4, -h.hd - 0.18, Math.PI);
      n++;
    }
    const grp = new THREE.Group(); grp.name = 'town:houses-glb'; bake(GB, grp);
    group.add(grp); group.remove(houseShell); houseShell.traverse(o => { if (o.geometry) o.geometry.dispose(); });
    houseGlb = grp; MAT.houseKit.emissiveIntensity = nightNow * 1.1;
    return { group: grp, houses: n, meshes: grp.children.length };
  }
  let nightNow = 0;

  /* quick-trip spawn: the civic square, looking at the town hall */
  const spawn = { x: -195, z: 104, yaw: 0, pitch: -0.02 };
  /* the main "street" spawn the HUD button uses */
  const stats = () => ({ buckets: B.b.size, houses: P.houses.length, buildings: P.town.length, lamps: P.lamps.length, signs: signs.size, colliders: colliders.length });
  return { group, colliders, homes, places, setNight, upgradeHouses, houseGlb: () => houseGlb, lamps: P.lamps, treeSpots: P.treeSpots, rects, spawn, stats, plan: P };
}
