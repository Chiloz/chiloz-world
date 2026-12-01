/* packhouses.mjs: builds public/assets/models/houses_v1.glb, the residential kit for the 48 town and lane houses.
   node packhouses.mjs        (run in tools/glb after `npm install`; reads the Downtown City MegaKit in incoming/)

   What it makes: MODULES, not finished houses. townbuild.js assembles each house from housedata.js (width, style, veranda, tank, seed) by picking
     BODY_<hw>_<ws>   walls with real window openings, reveals, frames, sills, door opening + kit door   (ws = 0 plain, 1 burglar bars, 2 shutters)
     ROOF_<g|h|f>_<hw> gable (corrugated sheet), hip (concrete tile), flat (parapet + coping)
     PORCH_<v|s>_<hw>  veranda with posts and lean-to roof | small stoop with canopy
     TANK, CHIMNEY, AC extras
   Every module is built for a door at local x = +0.9; the game mirrors it for houses whose door is at -0.9.
   Frame: x right seen from the front, z toward the front (+hd), y up from the floor (0). Footprint is exactly +-hw by +-hd (3.2), wall height 2.75,
   like the old code-built shell, so homes.js (rooms, doorway, door glimpse) and the colliders do not change.
   Three glTF materials share ONE atlas: M_HWALL (game tints it with the wall colour), M_HROOF (tinted with the roof colour), M_HFIX (never tinted, carries the
   night window glow as emissive). Kit parts used: Door_1/2/3, Trim_Column_Center, Metal_Column_Small_Center, Prop_ACUnit (re-skinned onto the atlas, simplified). */
import { NodeIO, Document } from '@gltf-transform/core';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
import fs from 'fs';

const KIT = '../../incoming/buildings_props/Downtown_City_MegaKit_Standard_/glTF/', OUT = '../../public/assets/models/houses_v1.glb';
const WH = 2.75, HD = 3.2, DX = 0.9;

/* ---------------- atlas: 4 x 4 cells of 128 px, neutral colours (tint comes from vertex colours in the game) ---------------- */
const CELL = { plaster: 0, trim: 1, concrete: 2, wood: 3, sheet: 4, metal: 5, glass: 6, stone: 7, tile: 8 };
let seed = 12345; const rnd = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296);
async function atlas() {
  const S = 512, rgb = Buffer.alloc(S * S * 3), glow = Buffer.alloc(S * S * 3);
  const put = (cx, cy, f) => { for (let y = 0; y < 128; y++) for (let x = 0; x < 128; x++) { const c = f(x, y), i = ((cy * 128 + y) * S + cx * 128 + x) * 3; rgb[i] = c[0]; rgb[i + 1] = c[1]; rgb[i + 2] = c[2]; } };
  const n = k => (rnd() - 0.5) * k;
  put(0, 0, (x, y) => { const v = 238 + n(14) - (y % 41 < 2 ? 5 : 0); return [v, v, v - 2]; });                                     // plaster, near white
  put(1, 0, () => [242, 238, 228]);                                                                                                  // trim paint
  put(2, 0, (x, y) => { const v = 176 + n(26); return [v, v - 3, v - 10]; });                                                        // concrete
  put(3, 0, (x, y) => { const pl = (x % 32 < 2) ? -25 : 0, pn = (y > 18 && y < 50 || y > 70 && y < 110) && x % 32 > 5 && x % 32 < 27 ? -8 : 0; return [92 + pl + pn + n(8), 60 + pl + pn + n(6), 36 + pl / 2 + pn / 2 + n(4)]; });   // door wood: planks + panels
  put(0, 1, (x, y) => { const r = Math.cos(x / 128 * Math.PI * 2 * 12) * 0.5 + 0.5, v = 98 + r * 44 + n(6); return [v, v, v + 2]; });    // corrugated sheet, 12 ridges across the cell
  put(1, 1, () => [42, 45, 51]);                                                                                                     // dark metal
  put(2, 1, (x, y) => { const k = 1 - y / 128, s = Math.abs(x - y * 0.8 - 40) < 9 ? 34 : 0; return [24 + k * 22 + s, 40 + k * 30 + s, 58 + k * 38 + s]; });   // window glass with a reflection streak
  put(3, 1, (x, y) => { const row = (y / 16) | 0, off = row % 2 ? 16 : 0, edge = (y % 16 < 2 || (x + off) % 32 < 2) ? -22 : 0, v = 156 + edge + n(18); return [v, v - 4, v - 14]; });   // stone plinth
  put(0, 2, (x, y) => { const row = (y / 14) | 0, edge = (y % 14 < 2) ? -34 : 0, col = ((x + (row % 2) * 8) % 16 < 2) ? -18 : 0, v = 118 + edge * 0.7 + col * 0.7 + n(10); return [v, v, v + 2]; });   // concrete roof tile
  for (let y = 0; y < 128; y++) for (let x = 0; x < 128; x++) { const i = ((1 * 128 + y) * S + 2 * 128 + x) * 3; const e = y > 6 && y < 122 && x > 6 && x < 122; glow[i] = e ? 255 : 80; glow[i + 1] = e ? 196 : 50; glow[i + 2] = e ? 112 : 20; }   // glass cell glows warm at night
  return { color: await sharp(rgb, { raw: { width: S, height: S, channels: 3 } }).jpeg({ quality: 84 }).toBuffer(), glow: await sharp(glow, { raw: { width: S, height: S, channels: 3 } }).jpeg({ quality: 70 }).toBuffer() };
}
const cuv = (cell, a, b) => { const c = cell % 4, r = (cell / 4) | 0; return [(c * 128 + 6 + a * 116) / 512, (r * 128 + 6 + (1 - b) * 116) / 512]; };   // glTF V runs top-down

/* ---------------- geometry builder: three buckets (wall / roof / fix) ---------------- */
class Mod {
  constructor() { this.g = { wall: { P: [], N: [], U: [], I: [] }, roof: { P: [], N: [], U: [], I: [] }, fix: { P: [], N: [], U: [], I: [] } }; }
  /* quad p0..p3 (any order), outward normal n; uv maps the quad onto its cell: (a, b) per corner */
  quad(bucket, cell, p, n, uv = [[0, 0], [1, 0], [1, 1], [0, 1]]) {
    const g = this.g[bucket], e1 = sub(p[1], p[0]), e2 = sub(p[3], p[0]), c = cross(e1, e2);
    let ord = [0, 1, 2, 3]; if (dot(c, n) < 0) ord = [0, 3, 2, 1];
    const base = g.P.length / 3; ord.forEach(i => { g.P.push(...p[i]); g.N.push(...n); g.U.push(...cuv(cell, uv[i][0], uv[i][1])); });
    g.I.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }
  tri(bucket, cell, p, n, uv = [[0, 0], [1, 0], [0.5, 1]]) {
    const g = this.g[bucket], c = cross(sub(p[1], p[0]), sub(p[2], p[0])), o = dot(c, n) < 0 ? [0, 2, 1] : [0, 1, 2], base = g.P.length / 3;
    o.forEach(i => { g.P.push(...p[i]); g.N.push(...n); g.U.push(...cuv(cell, uv[i][0], uv[i][1])); }); g.I.push(base, base + 1, base + 2);
  }
  /* axis aligned box, no bottom face; flat-mapped onto one cell */
  box(bucket, cell, cx, y0, cz, sx, sy, sz, bottom = false) {
    const x0 = cx - sx / 2, x1 = cx + sx / 2, z0 = cz - sz / 2, z1 = cz + sz / 2, y1 = y0 + sy;
    this.quad(bucket, cell, [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], [0, 0, 1]);
    this.quad(bucket, cell, [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], [0, 0, -1]);
    this.quad(bucket, cell, [[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], [1, 0, 0]);
    this.quad(bucket, cell, [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], [-1, 0, 0]);
    this.quad(bucket, cell, [[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], [0, 1, 0]);
    if (bottom) this.quad(bucket, cell, [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], [0, -1, 0]);
  }
  /* a kit piece, re-skinned: parts[] from loadKit, transform = scale then rotate about Y then translate */
  kit(parts, { x = 0, y = 0, z = 0, sx = 1, sy = 1, sz = 1, rot = 0, skin }) {
    const c = Math.cos(rot), s = Math.sin(rot);
    for (const p of parts) {
      const cell = skin(p.mat); if (cell === null) continue;
      const g = this.g.fix, base = g.P.length / 3, [u, v] = cuv(cell, 0.5, 0.5);
      for (let i = 0; i < p.P.length; i += 3) {
        const X = p.P[i] * sx, Y = p.P[i + 1] * sy, Z = p.P[i + 2] * sz;
        g.P.push(x + X * c + Z * s, y + Y, z - X * s + Z * c);
        const nx = p.N[i] / sx, ny = p.N[i + 1] / sy, nz = p.N[i + 2] / sz, nl = Math.hypot(nx, ny, nz) || 1, rx = nx * c + nz * s, rz = -nx * s + nz * c;
        g.N.push(rx / nl, ny / nl, rz / nl); g.U.push(u, v);
      }
      p.I.forEach(i => g.I.push(base + i));
    }
  }
}
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];

/* ---------------- kit pieces ---------------- */
const io = new NodeIO(); await MeshoptSimplifier.ready;
async function loadKit(name, ratio = 1) {
  const doc = await io.read(KIT + name + '.gltf'), out = []; let mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
  for (const node of doc.getRoot().listNodes()) {
    if (!node.getMesh()) continue; const m = node.getWorldMatrix();
    for (const p of node.getMesh().listPrimitives()) {
      const pos = p.getAttribute('POSITION'), nor = p.getAttribute('NORMAL'), ix = p.getIndices(), P = [], N = [], e = [];
      for (let i = 0; i < pos.getCount(); i++) {
        const [a, b, c] = pos.getElement(i, e); const X = m[0] * a + m[4] * b + m[8] * c + m[12], Y = m[1] * a + m[5] * b + m[9] * c + m[13], Z = m[2] * a + m[6] * b + m[10] * c + m[14];
        P.push(X, Y, Z); mn = [Math.min(mn[0], X), Math.min(mn[1], Y), Math.min(mn[2], Z)]; mx = [Math.max(mx[0], X), Math.max(mx[1], Y), Math.max(mx[2], Z)];
        const [u, v, w] = nor.getElement(i, e); N.push(m[0] * u + m[4] * v + m[8] * w, m[1] * u + m[5] * v + m[9] * w, m[2] * u + m[6] * v + m[10] * w);
      }
      let I = Array.from(ix.getArray());
      if (ratio < 1 && I.length > 90) { const [s] = MeshoptSimplifier.simplify(new Uint32Array(I), new Float32Array(P), 3, Math.max(30, Math.floor(I.length * ratio / 3) * 3), 0.02); I = Array.from(s); }
      out.push({ mat: p.getMaterial().getName(), P, N, I });
    }
  }
  /* re-index to the used vertices only */
  for (const p of out) { const map = new Map(), P = [], N = [], I = []; for (const i of p.I) { if (!map.has(i)) { map.set(i, P.length / 3); P.push(p.P[i * 3], p.P[i * 3 + 1], p.P[i * 3 + 2]); N.push(p.N[i * 3], p.N[i * 3 + 1], p.N[i * 3 + 2]); } I.push(map.get(i)); } p.P = P; p.N = N; p.I = I; }
  return { parts: out, min: mn, max: mx };
}
const skinOf = def => m => (/Glass|FakeInterior/.test(m) ? CELL.glass : def);
const DOORS = [await loadKit('Door_1', 0.4), await loadKit('Door_3', 0.7), await loadKit('Door_2', 0.9)];
const COL_T = await loadKit('Trim_Column_Center', 1), COL_M = await loadKit('Metal_Column_Small_Center', 1), AC = await loadKit('Prop_ACUnit', 0.5);

/* ---------------- wall with openings ---------------- */
/* side: O = origin point (u = 0, y = 0), D = unit direction of u, N = outward normal.  ops: [{u0, u1, y0, y1, kind}] */
function wall(M, side, L0, L1, ops, opt = {}) {
  const { O, D, N } = side, P = (u, y, d = 0) => [O[0] + D[0] * u + N[0] * d, y, O[2] + D[2] * u + N[2] * d], R = 0.14;
  ops = ops.slice().sort((a, b) => a.u0 - b.u0);
  const face = (u0, u1, y0, y1) => { if (u1 - u0 < 1e-3 || y1 - y0 < 1e-3) return; const a = (u0 - L0) / (L1 - L0), b = (u1 - L0) / (L1 - L0); M.quad('wall', CELL.plaster, [P(u0, y0), P(u1, y0), P(u1, y1), P(u0, y1)], N, [[a, y0 / WH], [b, y0 / WH], [b, y1 / WH], [a, y1 / WH]]); };
  let u = L0;
  for (const o of ops) {
    face(u, o.u0, 0, WH); face(o.u0, o.u1, 0, o.y0); face(o.u0, o.u1, o.y1, WH); u = o.u1;
    /* reveals (the wall is 14 cm thick) */
    const up = [0, 1, 0], dn = [0, -1, 0];
    M.quad('wall', CELL.plaster, [P(o.u0, o.y0), P(o.u1, o.y0), P(o.u1, o.y0, -R), P(o.u0, o.y0, -R)], up);       // sill reveal (top face)
    M.quad('wall', CELL.plaster, [P(o.u0, o.y1), P(o.u1, o.y1), P(o.u1, o.y1, -R), P(o.u0, o.y1, -R)], dn);       // head reveal
    M.quad('wall', CELL.plaster, [P(o.u0, o.y0), P(o.u0, o.y1), P(o.u0, o.y1, -R), P(o.u0, o.y0, -R)], D);          // jamb facing +D
    M.quad('wall', CELL.plaster, [P(o.u1, o.y0), P(o.u1, o.y1), P(o.u1, o.y1, -R), P(o.u1, o.y0, -R)], [-D[0], 0, -D[2]]);
    if (o.kind === 'door') continue;
    /* glass, set back in the reveal, with a frame and cross bars */
    const w = o.u1 - o.u0, h = o.y1 - o.y0, dp = -R + 0.03;
    M.quad('fix', CELL.glass, [P(o.u0, o.y0, dp), P(o.u1, o.y0, dp), P(o.u1, o.y1, dp), P(o.u0, o.y1, dp)], N);
    const bx = (u0, u1, y0, y1, d, t, cell = CELL.trim) => { const a = P((u0 + u1) / 2, y0, d), s = Math.abs(D[0]) > 0.5 ? [u1 - u0, y1 - y0, t] : [t, y1 - y0, u1 - u0]; M.box('fix', cell, a[0], y0, a[2], s[0], s[1], s[2], true); };
    bx(o.u0, o.u1, o.y0, o.y0 + 0.06, -0.01, 0.07); bx(o.u0, o.u1, o.y1 - 0.06, o.y1, -0.01, 0.07); bx(o.u0, o.u0 + 0.06, o.y0, o.y1, -0.01, 0.07); bx(o.u1 - 0.06, o.u1, o.y0, o.y1, -0.01, 0.07);       // frame
    bx((o.u0 + o.u1) / 2 - 0.02, (o.u0 + o.u1) / 2 + 0.02, o.y0, o.y1, -0.03, 0.04); bx(o.u0, o.u1, (o.y0 + o.y1) / 2 - 0.02, (o.y0 + o.y1) / 2 + 0.02, -0.03, 0.04);     // cross
    bx(o.u0 - 0.1, o.u1 + 0.1, o.y0 - 0.05, o.y0 + 0.01, 0.04, 0.12, CELL.concrete);                                                                            // sill slab
    if (opt.ws === 1) {                                                                                                                                         // burglar bars
      for (let k = 0; k <= Math.round(w / 0.14); k++) { const uu = o.u0 + 0.05 + k * (w - 0.1) / Math.round(w / 0.14); bx(uu - 0.011, uu + 0.011, o.y0, o.y1, 0.05, 0.022, CELL.metal); }
      bx(o.u0, o.u1, o.y0 + 0.04, o.y0 + 0.07, 0.05, 0.03, CELL.metal); bx(o.u0, o.u1, o.y1 - 0.07, o.y1 - 0.04, 0.05, 0.03, CELL.metal); bx(o.u0, o.u1, (o.y0 + o.y1) / 2 - 0.015, (o.y0 + o.y1) / 2 + 0.015, 0.05, 0.03, CELL.metal);
    }
    if (opt.ws === 2) { for (const sgn of [-1, 1]) { const a = sgn < 0 ? o.u0 - 0.5 : o.u1, b = a + 0.5; bx(a, b, o.y0 - 0.04, o.y1 + 0.04, 0.03, 0.04, CELL.wood); for (let k = 1; k < 8; k++) bx(a + 0.02, b - 0.02, o.y0 - 0.04 + k * (h + 0.08) / 8, o.y0 - 0.04 + k * (h + 0.08) / 8 + 0.02, 0.055, 0.02, CELL.trim); } }
  }
  face(u, L1, 0, WH);
}

/* ---------------- BODY ---------------- */
function body(hw, ws, style) {
  const M = new Mod(), big = style === 2, wd = big ? 1.5 : 1.2, wh = big ? 1.25 : 1.15, sill = big ? 0.9 : 1.0;
  const F = { O: [0, 0, HD], D: [1, 0, 0], N: [0, 0, 1] }, B = { O: [0, 0, -HD], D: [-1, 0, 0], N: [0, 0, -1] }, Rt = { O: [hw, 0, 0], D: [0, 0, -1], N: [1, 0, 0] }, Lf = { O: [-hw, 0, 0], D: [0, 0, 1], N: [-1, 0, 0] };
  const win = (c, w = wd) => ({ u0: c - w / 2, u1: c + w / 2, y0: sill, y1: sill + wh, kind: 'win' });
  const front = [{ u0: DX - 0.58, u1: DX + 0.58, y0: 0, y1: 2.2, kind: 'door' }, win(-hw + 1.7)]; if (hw >= 4.4) front.push(win(-0.5, 1.0));
  wall(M, F, -hw, hw, front, { ws }); wall(M, B, -hw, hw, [win(1.4), win(-1.4)], { ws });                // back: u runs along -x, so +-1.4 is symmetric
  wall(M, Rt, -HD, HD, [win(0)], { ws }); wall(M, Lf, -HD, HD, [win(0)], { ws });
  /* the kit door, flush behind the front plane, with a trim surround */
  const d = DOORS[ws === 1 ? 1 : ws === 2 ? 2 : 0], dw = d.max[0] - d.min[0], dh = d.max[1] - d.min[1], dd = d.max[2] - d.min[2];
  M.kit(d.parts, { x: DX - (d.min[0] + d.max[0]) / 2 * 1.04, y: -d.min[1], z: HD - 0.1 - d.max[2] * 0.6, sx: 1.04, sy: 2.2 / dh, sz: 0.6, skin: m => /Glass/.test(m) ? CELL.glass : (ws === 0 ? CELL.wood : CELL.metal) });
  const t = (u0, u1, y0, y1, dz = 0.03, th = 0.06) => M.box('fix', CELL.trim, (u0 + u1) / 2, y0, HD + dz - 0.01, u1 - u0, y1 - y0, th, true);
  t(DX - 0.66, DX - 0.58, 0, 2.28); t(DX + 0.58, DX + 0.66, 0, 2.28); t(DX - 0.66, DX + 0.66, 2.2, 2.28);
  /* slab step at the door and a stone plinth band all round */
  M.box('fix', CELL.stone, 0, -0.35, 0, hw * 2 + 0.12, 0.5, HD * 2 + 0.12);                                                                   // plinth (reaches below the floor line; the game's own plinth hides the rest)
  /* ceiling-height eaves band so the roofs sit on something */
  M.box('fix', CELL.trim, 0, WH - 0.12, 0, hw * 2 + 0.1, 0.12, HD * 2 + 0.1);
  return M;
}

/* ---------------- ROOFS ---------------- */
function roof(kind, hw) {
  const M = new Mod(), ov = kind === 'h' ? 0.5 : 0.45, rise = kind === 'g' ? 1.5 : 1.35, y = WH, e = y - 0.12;
  const sheet = kind === 'h' ? CELL.tile : CELL.sheet;
  if (kind === 'g') {                                                                                // ridge along x
    const A = hw, Bh = HD;
    M.quad('roof', sheet, [[-A - ov, e, Bh + ov], [A + ov, e, Bh + ov], [A + ov, y + rise, 0], [-A - ov, y + rise, 0]], norm([0, Bh + ov, rise + 0.12]));
    M.quad('roof', sheet, [[A + ov, e, -Bh - ov], [-A - ov, e, -Bh - ov], [-A - ov, y + rise, 0], [A + ov, y + rise, 0]], norm([0, Bh + ov, -(rise + 0.12)]));
    M.tri('wall', CELL.plaster, [[A, y, Bh], [A, y, -Bh], [A, y + rise, 0]], [1, 0, 0]); M.tri('wall', CELL.plaster, [[-A, y, -Bh], [-A, y, Bh], [-A, y + rise, 0]], [-1, 0, 0]);
    M.box('fix', CELL.trim, 0, y + rise - 0.04, 0, A * 2 + ov * 2 + 0.1, 0.1, 0.34);                                                       // ridge cap
    for (const s of [-1, 1]) M.box('fix', CELL.trim, 0, e - 0.1, s * (Bh + ov), A * 2 + ov * 2 + 0.06, 0.16, 0.05);                         // fascia
    for (const s of [-1, 1]) { M.box('fix', CELL.metal, s * (A + 0.02), y + 0.55, 0, 0.04, 0.34, 0.5); M.box('fix', CELL.trim, s * (A + 0.03), y + 0.5, 0, 0.03, 0.44, 0.6); }    // gable louvre
  } else if (kind === 'h') {
    const long = hw >= HD, A = long ? hw : HD, Bh = long ? HD : hw, rl = A - Bh, P = (a, yy, b) => long ? [a, yy, b] : [b, yy, a];
    M.quad('roof', sheet, [P(-A - ov, e, Bh + ov), P(A + ov, e, Bh + ov), P(rl, y + rise, 0), P(-rl, y + rise, 0)], norm(long ? [0, Bh + ov, rise] : [rise, Bh + ov, 0]));
    M.quad('roof', sheet, [P(A + ov, e, -Bh - ov), P(-A - ov, e, -Bh - ov), P(-rl, y + rise, 0), P(rl, y + rise, 0)], norm(long ? [0, Bh + ov, -rise] : [-rise, Bh + ov, 0]));
    M.tri('roof', sheet, [P(A + ov, e, Bh + ov), P(A + ov, e, -Bh - ov), P(rl, y + rise, 0)], norm(long ? [rise, A - rl + ov, 0] : [0, A - rl + ov, rise]));
    M.tri('roof', sheet, [P(-A - ov, e, -Bh - ov), P(-A - ov, e, Bh + ov), P(-rl, y + rise, 0)], norm(long ? [-rise, A - rl + ov, 0] : [0, A - rl + ov, -rise]));
    M.box('fix', CELL.trim, 0, y + rise - 0.05, 0, long ? rl * 2 + 0.3 : 0.32, 0.1, long ? 0.32 : rl * 2 + 0.3);
    for (const s of [-1, 1]) { M.box('fix', CELL.trim, 0, e - 0.1, s * (HD + ov), hw * 2 + ov * 2 + 0.06, 0.16, 0.05); M.box('fix', CELL.trim, s * (hw + ov), e - 0.1, 0, 0.05, 0.16, HD * 2 + ov * 2 + 0.06); }
  } else {                                                                                            // flat roof with a parapet, coping and a feature band
    const o = 0.12;
    M.box('wall', CELL.plaster, 0, y, 0, hw * 2 + o * 2, 0.2, HD * 2 + o * 2);
    for (const [cx, cz, sx, sz] of [[0, HD + o - 0.07, hw * 2 + o * 2, 0.14], [0, -HD - o + 0.07, hw * 2 + o * 2, 0.14], [hw + o - 0.07, 0, 0.14, HD * 2 + o * 2 - 0.28], [-hw - o + 0.07, 0, 0.14, HD * 2 + o * 2 - 0.28]]) M.box('wall', CELL.plaster, cx, y + 0.2, cz, sx, 0.5, sz);
    M.box('fix', CELL.trim, 0, y + 0.7, HD + o - 0.07, hw * 2 + o * 2 + 0.1, 0.06, 0.24); M.box('fix', CELL.trim, 0, y + 0.7, -HD - o + 0.07, hw * 2 + o * 2 + 0.1, 0.06, 0.24);
    M.box('fix', CELL.trim, hw + o - 0.07, y + 0.7, 0, 0.24, 0.06, HD * 2 + o * 2 - 0.2); M.box('fix', CELL.trim, -hw - o + 0.07, y + 0.7, 0, 0.24, 0.06, HD * 2 + o * 2 - 0.2);
    M.box('roof', CELL.sheet, -hw * 0.4, y + 0.2, -0.4, hw * 0.9, 0.04, HD * 1.3);                                     // roofing membrane patch
    M.box('fix', CELL.concrete, hw - 1.0, y + 0.2, -HD + 1.1, 0.9, 0.5, 0.9); M.box('fix', CELL.metal, hw - 1.0, y + 0.7, -HD + 1.1, 1.0, 0.05, 1.0);   // roof hatch
    M.box('fix', CELL.metal, 0, y + 0.48, HD + 0.02, hw * 1.2, 0.06, 0.04);                                                                              // front gutter line
  }
  return M;
}
function norm(v) { const l = Math.hypot(...v) || 1; return v.map(a => a / l); }

const col = (M, k, x, z, w, h, cell) => M.kit(k.parts, { x: x - (k.min[0] + k.max[0]) / 2 * (w / (k.max[0] - k.min[0])), y: 0.02 - k.min[1] * (h / (k.max[1] - k.min[1])), z: z - (k.min[2] + k.max[2]) / 2 * (w / (k.max[2] - k.min[2])), sx: w / (k.max[0] - k.min[0]), sy: h / (k.max[1] - k.min[1]), sz: w / (k.max[2] - k.min[2]), skin: () => cell });
/* ---------------- PORCHES ---------------- */
function porch(kind, hw, style) {
  const M = new Mod(), z0 = HD, depth = 1.6;
  M.box('fix', CELL.concrete, 0, -0.14, z0 + depth / 2, hw * 2 - 0.6, 0.16, depth);                                           // deck (top at +0.02)
  M.box('fix', CELL.concrete, 0, -0.26, z0 + depth + 0.2, 2.0, 0.12, 0.5); M.box('fix', CELL.concrete, 0, -0.38, z0 + depth + 0.55, 2.4, 0.12, 0.4);   // two steps
  if (kind === 'v') {
    const px = hw - 0.5, z = z0 + depth - 0.2;
    const cx = style === 2 ? COL_M : COL_T, cw = style === 2 ? 0.1 : 0.2, cc = style === 2 ? CELL.metal : CELL.trim;
    for (const sg of [-1, 1]) col(M, cx, sg * px, z, cw, 2.5, cc);
    if (hw >= 4.4) col(M, cx, 0, z, cw, 2.5, cc);
    M.box('fix', CELL.trim, 0, 2.5, z, px * 2 + 0.3, 0.14, 0.2);                                                                // beam
    M.quad('roof', CELL.sheet, [[-hw + 0.1, 2.58, z0 + depth + 0.15], [hw - 0.1, 2.58, z0 + depth + 0.15], [hw - 0.1, 2.95, z0 - 0.02], [-hw + 0.1, 2.95, z0 - 0.02]], norm([0, 1.6, 0.4]));
    M.box('fix', CELL.trim, 0, 2.48, z0 + depth + 0.12, hw * 2 - 0.1, 0.1, 0.06);
  } else {
    M.box('fix', CELL.trim, 0, 2.42, z0 + 0.8, hw * 2 - 0.8, 0.12, 1.5);                                                         // flat canopy slab over the door
    for (const sg of [-1, 1]) col(M, COL_M, sg * (hw - 0.6), z0 + 1.45, 0.09, 2.4, CELL.metal);
  }
  return M;
}
function extras() {
  const tank = new Mod(), chim = new Mod(), ac = new Mod();
  for (const [a, b] of [[-0.4, -0.4], [0.4, -0.4], [-0.4, 0.4], [0.4, 0.4]]) tank.box('fix', CELL.metal, a, 0, b, 0.08, 1.1, 0.08);
  tank.box('fix', CELL.metal, 0, 1.1, 0, 1.0, 0.06, 1.0);
  for (let i = 0; i < 12; i++) { const a0 = i / 12 * Math.PI * 2, a1 = (i + 1) / 12 * Math.PI * 2, r = 0.5, am = (a0 + a1) / 2; tank.quad('fix', CELL.metal, [[Math.cos(a0) * r, 1.16, Math.sin(a0) * r], [Math.cos(a1) * r, 1.16, Math.sin(a1) * r], [Math.cos(a1) * r, 2.14, Math.sin(a1) * r], [Math.cos(a0) * r, 2.14, Math.sin(a0) * r]], [Math.cos(am), 0, Math.sin(am)]); tank.tri('fix', CELL.metal, [[0, 2.14, 0], [Math.cos(a1) * r, 2.14, Math.sin(a1) * r], [Math.cos(a0) * r, 2.14, Math.sin(a0) * r]], [0, 1, 0]); }
  chim.box('wall', CELL.plaster, 0, 0, 0, 0.55, 1.5, 0.55); chim.box('fix', CELL.concrete, 0, 1.5, 0, 0.7, 0.1, 0.7); chim.box('fix', CELL.metal, 0, 1.6, 0, 0.3, 0.3, 0.3);
  ac.kit(AC.parts, { x: 0, y: 0, z: 0, skin: () => CELL.trim });
  return { TANK: tank, CHIMNEY: chim, AC: ac };
}

/* ---------------- write the GLB ---------------- */
const doc = new Document(), buf = doc.createBuffer(), scene = doc.createScene(), at = await atlas();
const tex = doc.createTexture('atlas').setImage(at.color).setMimeType('image/jpeg'), glowT = doc.createTexture('glow').setImage(at.glow).setMimeType('image/jpeg');
const mat = (n, e) => { const m = doc.createMaterial(n).setBaseColorTexture(tex).setMetallicFactor(0).setRoughnessFactor(0.9).setDoubleSided(true); if (e) m.setEmissiveTexture(glowT).setEmissiveFactor([1, 1, 1]); return m; };
const MATS = { wall: mat('M_HWALL'), roof: mat('M_HROOF'), fix: mat('M_HFIX', true) };
const acc = (a, t, T) => doc.createAccessor().setArray(new T(a)).setType(t).setBuffer(buf);
const modules = {}; let totalTris = 0; const report = [];
const addModule = (name, M) => {
  const mesh = doc.createMesh(name); let tris = 0;
  for (const k of ['wall', 'roof', 'fix']) { const g = M.g[k]; if (!g.I.length) continue; tris += g.I.length / 3;
    mesh.addPrimitive(doc.createPrimitive().setMaterial(MATS[k]).setIndices(acc(g.I, 'SCALAR', Uint32Array)).setAttribute('POSITION', acc(g.P, 'VEC3', Float32Array)).setAttribute('NORMAL', acc(g.N, 'VEC3', Float32Array)).setAttribute('TEXCOORD_0', acc(g.U, 'VEC2', Float32Array))); }
  const node = doc.createNode(name).setMesh(mesh); scene.addChild(node); modules[name] = tris; totalTris += tris; report.push(name + ' ' + tris);
};
for (const hw of [3.5, 4, 4.5, 5]) {
  const k = String(Math.round(hw * 10));
  for (const ws of [0, 1, 2, 'm']) addModule(`BODY_${k}_${ws}`, body(hw, ws === 'm' ? 0 : ws, ws === 'm' ? 2 : 0));       // m = modern (flat roof houses): bigger windows
  for (const r of ['g', 'h', 'f']) addModule(`ROOF_${r}_${k}`, roof(r, hw));
  for (const p of ['v', 's']) for (const st of [0, 2]) addModule(`PORCH_${p}${st}_${k}`, porch(p, hw, st));
}
for (const [n, M] of Object.entries(extras())) addModule(n, M);
fs.writeFileSync(OUT, Buffer.from(await io.writeBinary(doc)));
console.log('houses_v1.glb', Math.round(fs.statSync(OUT).size / 1024), 'KB,', Object.keys(modules).length, 'modules,', totalTris, 'tris in all');
console.log(report.join('\n'));
