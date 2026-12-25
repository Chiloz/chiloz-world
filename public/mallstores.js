/* ==========================================================================
   mallstores.js — what is inside each shop. Every generator works in the SHOP's own frame:
     u = along the shop front (left/right), v = from the shop front (v = 0) into the shop (v = D), y = height above the floor.
   st = { W, D, f (frame), S, M, col(u,v,hu,hv), sg(map,w,h,u,y,v,face,opts), rng, name, st }
   ========================================================================== */
/* global THREE */
import { mulberry32, TAU } from './config.js';
import * as X from './malltex.js';

const chair = (st, u, v, mat) => { const { f, M } = st; f.box(mat || M.woodL, u, 0.46, v, 0.42, 0.05, 0.42); f.box(mat || M.woodL, u, 0.74, v - 0.2, 0.42, 0.5, 0.05); for (const a of [-1, 1]) for (const b of [-1, 1]) f.box(M.black, u + a * 0.18, 0.22, v + b * 0.18, 0.03, 0.44, 0.03); };
const round = (st, u, v, r = 0.45, mat) => { const { f, M } = st; f.cyl(mat || M.white, u, 0.74, v, r, r, 0.05, 20); f.cyl(M.chrome, u, 0.37, v, 0.04, 0.04, 0.74, 8); f.cyl(M.black, u, 0.02, v, 0.26, 0.28, 0.04, 12); st.col(u, v, r, r); };
const bistro = (st, u, v, n = 3, mat) => { round(st, u, v, 0.5); for (let i = 0; i < n; i++) { const a = i * TAU / n + 0.4; chair(st, u + Math.sin(a) * 0.85, v + Math.cos(a) * 0.85, mat); } };
const plant = (st, u, v, s = 1) => { const { f, M } = st, r = st.rng; f.cyl(M.pot, u, 0.3 * s, v, 0.26 * s, 0.2 * s, 0.6 * s, 10); for (let i = 0; i < 6; i++) f.sph(i % 2 ? M.leaf : M.leaf2, u + (r() - 0.5) * 0.4 * s, (0.9 + r() * 0.7) * s, v + (r() - 0.5) * 0.4 * s, (0.24 + r() * 0.12) * s, 1, [1, 1.3, 1]); st.col(u, v, 0.28 * s, 0.28 * s); };
const backWall = (st, mat) => { st.f.box(mat, 0, 2.3, st.D - 0.05, st.W - 0.3, 4.5, 0.06); };
const counter = (st, u, v, w, d, base, top, h = 1.0) => { const { f, M } = st; f.box(base, u, h / 2, v, w, h, d); f.box(top || M.white, u, h + 0.025, v, w + 0.1, 0.05, d + 0.1); st.col(u, v, w / 2 + 0.05, d / 2 + 0.05); };
const register = (st, u, v) => { const { f, M } = st; f.box(M.black, u, 1.15, v, 0.36, 0.2, 0.3); f.box(M.black, u, 1.3, v - 0.05, 0.32, 0.22, 0.03, [-0.4, 0, 0]); };
const menus = (st, key, bg, fg, n = 3, y = 3.1, span = 0.7) => { for (let i = 0; i < n; i++) { const u = (i - (n - 1) / 2) * 2.5 * span * 1.6; st.sg(X.menuBoard(key.toUpperCase().slice(0, 12), X.MENUS[key], bg, fg, 384, 512, i + 3), 2.0, 1.5, u, y, st.D - 0.4, 'door', { glow: true, k: 0.9 }); } };
const lightBars = (st, n, cols) => { const { f, M } = st; for (let i = 0; i < n; i++) f.box(M.light, (i - (n - 1) / 2) * (st.W / n), 4.55, st.D / 2, 0.25, 0.04, st.D - 2); };
const mannequin = (st, u, v, c1, c2) => { const { f, M } = st; f.cyl(M.chrome, u, 0.04, v, 0.2, 0.2, 0.04, 12); f.cyl(M.chrome, u, 0.5, v, 0.025, 0.025, 1.0, 6); f.cyl(M.c(c2, 0.8), u, 0.85, v, 0.11, 0.14, 0.7, 8); f.cyl(M.c(c1, 0.7), u, 1.4, v, 0.17, 0.12, 0.56, 10); f.sph(M.white, u, 1.82, v, 0.11, 1); f.cyl(M.white, u, 1.7, v, 0.04, 0.04, 0.12, 6); st.col(u, v, 0.22, 0.22); };
const roundRack = (st, u, v, kind = 0) => { const { f, M } = st, cols = [0xd9534f, 0x2a6f97, 0x6a994e, 0xf2cc8f, 0x9d4edd, 0x2b2d42, 0xf4f1de, 0xe76f51]; f.cyl(M.chrome, u, 0.8, v, 0.025, 0.025, 1.6, 6); f.cyl(M.chrome, u, 1.5, v, 0.55, 0.55, 0.03, 18); f.cyl(M.chrome, u, 0.04, v, 0.3, 0.3, 0.04, 12); for (let i = 0; i < 14; i++) { const a = i * TAU / 14; f.box(M.c(cols[(i + kind) % 8], 0.9), u + Math.cos(a) * 0.45, 1.05, v + Math.sin(a) * 0.45, 0.04, 0.8, 0.28, [0, -a, 0]); } st.col(u, v, 0.6, 0.6); };
const wallShelf = (st, side, kind, v0, v1, h = 2.4) => { const { f, M } = st, len = v1 - v0, u = side * (st.W / 2 - 0.35); f.box(M['shelf_' + kind], u, h / 2 + 0.1, (v0 + v1) / 2, 0.5, h, len); st.col(u, (v0 + v1) / 2, 0.3, len / 2); };
const gond = (st, u, v0, v1, kind, h = 1.6) => { const { f, M } = st, len = v1 - v0; f.box(M['shelf_' + kind], u, h / 2, (v0 + v1) / 2, 0.9, h, len); f.box(M.c(0xcfcfcf), u, h + 0.02, (v0 + v1) / 2, 0.92, 0.04, len + 0.04); st.col(u, (v0 + v1) / 2, 0.47, len / 2); };
const cash = (st, u, v) => { counter(st, u, v, 1.9, 0.7, st.M.dark, st.M.white, 0.95); register(st, u, v); };
const fitting = (st, n, u0, v) => { const { f, M } = st; for (let i = 0; i < n; i++) { const u = u0 + i * 1.5; f.box(M.woodD, u - 0.7, 1.1, v, 0.05, 2.2, 1.4); f.box(M.c(0x8e3b46, 0.9), u, 1.05, v - 0.6, 1.3, 2.1, 0.04); } st.col(u0 + (n - 1) * 0.75, v, n * 0.75 + 0.1, 0.8); };
const tvs = (st, n, y, v, u0, du, size = 1.4) => { for (let i = 0; i < n; i++) st.sg(X.screenTex(i, st.st.id), size, size * 0.62, u0 + i * du, y, v, 'door', { glow: true, k: 1.0 }); };
const hanging = (st, u, v, y = 4.0) => { const { f, M } = st; f.cyl(M.black, u, 4.4, v, 0.008, 0.008, 0.8, 4); f.cyl(M.gold, u, y, v, 0.3, 0.05, 0.2, 14); };

/* ====================== the generators ====================== */
const G = {};

G.supermarket = st => {
  const { f, M, W, D } = st; backWall(st, M.c(0xf2f0eb));
  f.box(M.red, 0, 3.7, D - 0.08, W - 0.4, 1.0, 0.08);
  for (let i = 0; i < 8; i++) { const u = -W / 2 + 1.6 + i * 2.8; f.box(M.fridge, u, 1.05, D - 0.7, 2.4, 2.1, 0.8); f.box(M.steel, u, 2.15, D - 0.7, 2.45, 0.1, 0.85); st.col(u, D - 0.7, 1.25, 0.45); }
  st.sg(X.brandSign('shoprite'), 6.0, 1.9, 0, 3.7, D - 0.45, 'door', { glow: true, k: 0.9 });
  [-9, -5.2, -1.4, 2.4, 6.2, 9.6].forEach((u, i) => gond(st, u, 3.2, 10.0, i % 2 ? 'grocery' : 'grocery'));
  for (const u of [-W / 2 + 1.0]) wallShelf(st, -1, 'grocery', 3.2, 11, 2.1);
  [-4.6, -3, 3, 4.6].forEach(u => cash(st, u, 1.4)); [-9, 9].forEach(u => cash(st, u, 1.4));
  for (let i = 0; i < 6; i++) { const u = -2 + (i % 3) * 0.7, v = 0.4 + (i >> 2) * 0.8; f.box(M.chrome, u + 6, 0.55, v + 0.4, 0.55, 0.6, 0.9); }
  [-8, -3.6, 0.8].forEach((u, i) => { f.box(M.woodL, u + 0, 0.5, 11.6, 2.2, 0.8, 1.0); for (let k = 0; k < 14; k++) f.sph(M.c([0xe63946, 0xffb703, 0x8ac926, 0xff7b00][(k + i) % 4], 0.6), u - 0.9 + (k % 7) * 0.3, 1.0, 11.4 + (k >> 3) * 0.4, 0.13, 1); st.col(u, 11.6, 1.1, 0.5); });
  for (let i = 0; i < 4; i++) st.sg(X.simpleLabel(['DAIRY', 'BAKERY', 'FRESH PRODUCE', 'DRINKS'][i], '#e1251b', '#fff', 384, 96), 1.5, 0.4, -9 + i * 3.8, 3.1, 6.6, 'door', { glow: true, k: 0.8 });
};
const fastFood = (st, o) => {
  const { f, M, W, D } = st; backWall(st, M.c(o.wall)); f.box(M.c(o.band), 0, 0.5, D - 0.05, W - 0.3, 1.0, 0.07);
  counter(st, 0, D - 3.0, W * 0.62, 1.1, M.c(o.base), M.c(0xf2f0eb), 1.0); [-3, 0, 3].forEach(u => register(st, u, D - 3.0));
  f.box(M.steel, 0, 0.9, D - 1.2, W * 0.6, 1.8, 0.9); f.box(M.black, 0, 2.0, D - 1.4, W * 0.5, 0.1, 0.5); st.col(0, D - 1.2, W * 0.3, 0.5);
  menus(st, o.menu, o.mbg, o.mfg, 3, 3.0, 0.8); st.sg(X.brandSign(o.logo), 5.2, 1.6, 0, 4.0, D - 0.2, 'door', { glow: true, k: 0.9 });
  for (let i = 0; i < 3; i++) { const u = -4 + i * 4; f.box(M.black, u, 1.2, 2.2, 0.55, 0.9, 0.1); st.sg(X.screenTex(i, 2), 0.46, 0.7, u, 1.3, 2.14, 'door', { glow: true, k: 1.0 }); st.col(u, 2.2, 0.35, 0.2); }
  const bm = M.c(o.seat, 0.6);
  for (const s of [-1, 1]) { f.box(bm, s * (W / 2 - 0.5), 0.3, 6.5, 0.8, 0.6, 5.5); f.box(bm, s * (W / 2 - 0.15), 0.9, 6.5, 0.1, 1.0, 5.5); st.col(s * (W / 2 - 0.5), 6.5, 0.45, 2.8); for (let k = 0; k < 3; k++) { f.cyl(M.white, s * (W / 2 - 1.5), 0.74, 4.6 + k * 1.8, 0.4, 0.4, 0.05, 16); f.cyl(M.chrome, s * (W / 2 - 1.5), 0.37, 4.6 + k * 1.8, 0.04, 0.04, 0.7, 6); } }
  for (let i = 0; i < 3; i++) { bistro(st, -2.5 + i * 2.6, 5.6 + (i % 2) * 1.6, 3, bm); }
  f.box(M.steel, W / 2 - 1.0, 0.6, 2.2, 0.6, 1.2, 0.6); st.col(W / 2 - 1.0, 2.2, 0.35, 0.35); plant(st, -W / 2 + 0.7, 1.0);
};
G.mcd = st => fastFood(st, { wall: 0xfff1cf, band: 0xd6001c, base: 0xc4161c, menu: 'mcd', mbg: '#8e0a12', mfg: '#ffc72c', seat: 0xffc72c, logo: 'mcd' });
G.lion = st => fastFood(st, { wall: 0x2a2118, band: 0xffc20e, base: 0x17120c, menu: 'lion', mbg: '#1b1308', mfg: '#ffc20e', seat: 0xd4291c, logo: 'lion' });
const coffee = (st, o) => {
  const { f, M, W, D } = st; backWall(st, M.c(o.wall));
  counter(st, 0, D - 2.6, W * 0.7, 0.9, M.woodD, M.c(0xe9e1d3), 1.0); f.box(M.steel, -2.0, 1.4, D - 2.6, 0.9, 0.5, 0.55); f.box(M.steel, 0.4, 1.4, D - 2.6, 0.9, 0.5, 0.55); register(st, 3.0, D - 2.6);
  f.box(M.caseG, -W * 0.22, 1.35, D - 2.6, 1.8, 0.6, 0.7); for (let i = 0; i < 6; i++) f.cyl(M.c([0xc98a45, 0xe3b66b, 0x8a4b2a][i % 3]), -W * 0.22 - 0.7 + i * 0.28, 1.12, D - 2.6, 0.09, 0.09, 0.1, 8);
  for (let i = 0; i < 3; i++) st.sg(X.menuBoard('COFFEE', X.MENUS.coffee, o.mbg, '#fff', 384, 512, i), 1.8, 1.35, (i - 1) * 2.4, 3.0, D - 0.2, 'door', { glow: true, k: 0.9 });
  st.sg(X.brandSign(o.logo || 'starbucks'), 4.4, 1.4, 0, 4.05, D - 0.2, 'door', { glow: true, k: 0.9 });
  f.box(M.woodD, 0, 1.6, D - 0.3, W * 0.8, 0.06, 0.4); for (let i = 0; i < 12; i++) f.cyl(M.c([0xffffff, 0x00704a, 0x222222][i % 3]), -W * 0.34 + i * 0.6, 1.7, D - 0.3, 0.07, 0.06, 0.14, 8);
  [-1, 1].forEach(s => { const u = s * (W / 2 - 1.6); f.box(M.c(o.sofa, 0.9), u, 0.3, 6.5, 1.0, 0.6, 2.4); f.box(M.c(o.sofa, 0.9), u + s * 0.4, 0.8, 6.5, 0.25, 0.9, 2.4); f.box(M.woodL, u - s * 1.3, 0.35, 6.5, 0.7, 0.06, 0.9); st.col(u, 6.5, 0.8, 1.3); });
  for (let i = 0; i < 4; i++) bistro(st, -3.2 + i * 2.2, 4.4 + (i % 2) * 2.4, 2, M.woodL);
  for (let i = 0; i < 4; i++) hanging(st, -3 + i * 2, 5, 3.9); plant(st, W / 2 - 0.8, 1.0); plant(st, -W / 2 + 0.8, 1.0);
};
G.starbucks = st => coffee(st, { wall: 0x1e3932, mbg: '#0f2a22', sofa: 0x6b4a2a });
G.cafe = st => {
  coffee(st, { wall: 0x203a5a, mbg: '#0b2545', sofa: 0x2f6f9f, logo: 'cafe' });
};
G.jewelry = st => {
  const { f, M, W, D, rng } = st; const gl = st.st.sign ? st.st.sign[1] : '#f2c14e';
  for (const s of [-1, 1]) { f.box(M.jewel, s * (W / 2 - 0.3), 1.6, D / 2 + 0.5, 0.4, 2.4, D - 3); f.box(M.black, s * (W / 2 - 0.5), 0.35, D / 2 + 0.5, 0.2, 0.7, D - 3); st.col(s * (W / 2 - 0.4), D / 2 + 0.5, 0.35, (D - 3) / 2); }
  f.box(M.jewel, 0, 1.6, D - 0.35, W - 1.2, 2.4, 0.4); f.box(M.black, 0, 0.35, D - 0.55, W - 1.2, 0.7, 0.2); st.col(0, D - 0.4, W / 2 - 0.6, 0.35);
  for (const [u, v] of [[-2.6, 4.2], [2.6, 4.2], [-2.6, 8.4], [2.6, 8.4]]) { f.box(M.black, u, 0.45, v, 3.2, 0.9, 0.9); f.box(M.caseG, u, 1.05, v, 3.1, 0.34, 0.85); f.box(M.jewel, u, 0.93, v, 3.0, 0.02, 0.8); f.box(M.gold, u, 1.24, v, 3.2, 0.03, 0.95); st.col(u, v, 1.65, 0.5); for (let k = 0; k < 4; k++) f.sph(M.light, u - 1.1 + k * 0.7, 1.12, v, 0.04, 0); }
  counter(st, 0, D - 2.2, 3.0, 0.8, M.black, M.c(0x6a1b2a), 0.95); register(st, 0, D - 2.2);
  for (let i = 0; i < 3; i++) hanging(st, -4 + i * 4, D / 2 + 1, 3.6); f.box(M.c(0x1b1020), 0, 0.01, D / 2, W - 1.0, 0.02, D - 1.0);
  st.sg(X.simpleLabel(st.st.name, '#14100c', gl, 640, 140), 3.2, 0.7, 0, 3.6, D - 0.2, 'door', { glow: true, k: 0.9 });
};
const retail = (st, o) => {
  const { f, M, W, D, rng } = st; backWall(st, M.c(o.wall || 0xf4f1ea));
  wallShelf(st, -1, o.kind, 1.5, D - 1, 2.6); wallShelf(st, 1, o.kind, 1.5, D - 1, 2.6);
  f.box(M['shelf_' + o.kind], 0, 1.3, D - 0.4, W - 1.2, 2.6, 0.4); st.col(0, D - 0.4, W / 2 - 0.6, 0.3);
  f.box(M.c(o.accent, 0.5), 0, 3.3, D - 0.15, W - 0.4, 0.9, 0.08);
  st.sg(X.simpleLabel(st.st.name, '#' + o.accent.toString(16).padStart(6, '0'), '#ffffff', 640, 140), 3.6, 0.8, 0, 3.3, D - 0.25, 'door', { glow: true, k: 0.9 });
  const nr = Math.max(2, Math.floor((W * D) / 60)); for (let i = 0; i < nr; i++) { const u = (i % 3 - 1) * Math.min(3.2, W / 4), v = 3.0 + Math.floor(i / 3) * 2.6; if (v < D - 3) { if (o.kind === 'shoes' || o.kind === 'toys') gond(st, u, v - 0.5, v + 0.8, o.kind, 1.2); else roundRack(st, u, v, i); } }
  const nm = Math.min(5, Math.floor(W / 3)); for (let i = 0; i < nm; i++) mannequin(st, (i - (nm - 1) / 2) * Math.min(3.2, W / nm), 1.4, [0xe63946, 0x2a6f97, 0x6a994e, 0x9d4edd, 0xf4a261][i % 5], [0x2b2d42, 0x1d3557, 0x7a5c3e][i % 3]);
  if (o.fit !== false && D > 9) fitting(st, Math.min(3, Math.floor(W / 4)), -W / 2 + 2.0, D - 1.6);
  cash(st, W / 2 - 2.0, 2.4); if (o.bench) { f.box(M.woodL, 0, 0.25, D - 2.6, 1.8, 0.5, 0.5); st.col(0, D - 2.6, 1, 0.3); } plant(st, -W / 2 + 0.7, 1.2);
};
G.fashion = st => retail(st, { kind: 'clothes', accent: 0x1f2937 });
G.kids = st => retail(st, { kind: 'clothes', accent: 0xff7b00, wall: 0xfff3d6, fit: false });
G.shoes = st => retail(st, { kind: 'shoes', accent: 0x2a2d34, bench: true, fit: false });
G.sports = st => retail(st, { kind: 'sports', accent: 0x073b4c, wall: 0xe8f1f5 });
G.beauty = st => retail(st, { kind: 'beauty', accent: 0xf4acb7, wall: 0xfff0f3, fit: false });
G.toys = st => {
  retail(st, { kind: 'toys', accent: 0xe63946, wall: 0xfff6dd, fit: false });
  const { f, M, D } = st; f.sph(M.c(0xb5835a, 0.9), 4, 1.0, 5, 0.8, 2); f.sph(M.c(0xb5835a, 0.9), 4, 2.0, 5, 0.55, 2); for (const s of [-1, 1]) f.sph(M.c(0xb5835a), 4 + s * 0.4, 2.45, 5, 0.18, 1); st.col(4, 5, 0.9, 0.9);
};
G.books = st => {
  const { f, M, W, D } = st; backWall(st, M.c(0xf3e7d1)); wallShelf(st, -1, 'books', 1, D - 1, 3.2); wallShelf(st, 1, 'books', 1, D - 1, 3.2); f.box(M.shelf_books, 0, 1.6, D - 0.35, W - 1, 3.2, 0.4);
  [-2.6, 0, 2.6].forEach(u => gond(st, u, 3.5, 8.5, 'books', 2.0));
  st.sg(X.simpleLabel(st.st.name, '#3d2c1e', '#f4e3c1', 640, 140), 3.0, 0.7, 0, 3.6, D - 0.2, 'door', { glow: true, k: 0.9 });
  for (const u of [-3.4, 3.4]) { f.box(M.c(0x7a3e2b, 0.8), u, 0.4, 10.6, 1.0, 0.8, 1.0); f.box(M.c(0x7a3e2b), u, 0.9, 11.0, 1.0, 0.9, 0.2); st.col(u, 10.6, 0.6, 0.6); } cash(st, W / 2 - 1.6, 2.2); plant(st, -W / 2 + 0.7, 1.2);
};
G.tech = st => {
  const { f, M, W, D } = st; backWall(st, M.c(0x10151f)); tvs(st, 6, 2.2, D - 0.35, -W * 0.3, W * 0.12, 1.9); tvs(st, 6, 3.7, D - 0.35, -W * 0.3, W * 0.12, 1.9);
  for (const s of [-1, 1]) { f.box(M.shelf_tech, s * (W / 2 - 0.3), 1.2, D / 2 + 1, 0.5, 2.4, D - 4); st.col(s * (W / 2 - 0.3), D / 2 + 1, 0.3, (D - 4) / 2); }
  for (let r = 0; r < 2; r++) for (let i = 0; i < 4; i++) { const u = -W * 0.3 + i * W * 0.2, v = 4 + r * 3.6; f.box(M.black, u, 0.45, v, 2.2, 0.9, 0.9); f.box(M.white, u, 0.92, v, 2.25, 0.03, 0.95); st.col(u, v, 1.15, 0.5); for (let k = 0; k < 2; k++) { f.box(M.dark, u - 0.5 + k * 1.0, 1.0, v, 0.5, 0.02, 0.35); st.sg(X.screenTex(i + k + r, 3), 0.5, 0.31, u - 0.5 + k * 1.0, 1.2, v - 0.1, 'door', { glow: true, k: 1.0 }); } }
  st.sg(X.simpleLabel('TECH HUB', '#0b132b', '#5bc0be', 640, 140), 3.6, 0.8, 0, 4.2, D - 0.2, 'door', { glow: true, k: 0.9 }); cash(st, W / 2 - 2, 2.4);
};
G.home = st => {
  const { f, M, W, D } = st; backWall(st, M.c(0xe9e4d8));
  for (let i = 0; i < 3; i++) { const u = -W * 0.3 + i * W * 0.3; f.box(M.c(0x6b7a8f, 0.9), u, 0.3, 8, 2.4, 0.6, 1.0); f.box(M.c(0x6b7a8f), u, 0.8, 8.4, 2.4, 0.9, 0.2); f.box(M.c(0xc9b79c, 0.95), u, 0.01, 6.8, 3.2, 0.02, 2.6); f.box(M.woodL, u, 0.35, 6.6, 1.0, 0.06, 0.8); st.col(u, 8, 1.3, 0.6); f.cyl(M.chrome, u + 1.6, 0.8, 8, 0.02, 0.02, 1.6, 6); f.cyl(M.c(0xfff0c8), u + 1.6, 1.7, 8, 0.2, 0.14, 0.3, 10); }
  for (let i = 0; i < 2; i++) { const u = -W * 0.2 + i * W * 0.4, v = 3.5; f.box(M.woodD, u, 0.75, v, 1.8, 0.06, 1.0); for (const a of [-1, 1]) for (const b of [-1, 1]) f.box(M.woodD, u + a * 0.8, 0.37, v + b * 0.4, 0.06, 0.74, 0.06); st.col(u, v, 0.95, 0.55); for (let k = 0; k < 4; k++) chair(st, u + (k % 2 ? 0.55 : -0.55), v + (k < 2 ? -0.8 : 0.8), M.woodL); }
  wallShelf(st, -1, 'clothes', 1.5, D - 1, 2.4); wallShelf(st, 1, 'clothes', 1.5, D - 1, 2.4); cash(st, W / 2 - 2, 2.2); plant(st, -W / 2 + 0.8, 1.2);
};
G.arcade = st => {
  const { f, M, W, D } = st; backWall(st, M.cd(0x120824, 0.8)); f.box(M.neon, 0, 3.8, D - 0.1, W - 1, 0.08, 0.05);
  for (let r = 0; r < 3; r++) for (let i = 0; i < 6; i++) { const u = -W * 0.38 + i * W * 0.15, v = 4 + r * 2.8, c = [0xff2d95, 0x2d9cff, 0x7cff2d, 0xffd02d][(i + r) % 4]; f.box(M.c(c, 0.4), u, 0.9, v, 0.9, 1.8, 0.8); f.box(M.black, u, 1.35, v - 0.38, 0.7, 0.5, 0.06, [0.2, 0, 0]); st.sg(X.screenTex(i + r * 2, 9), 0.64, 0.4, u, 1.35, v - 0.42, 'door', { glow: true, k: 1.1 }); st.col(u, v, 0.5, 0.45); }
  st.sg(X.simpleLabel('FUN ZONE  •  PLAY NOW', '#240046', '#ff5dc8', 768, 140), 4.4, 0.8, 0, 4.1, D - 0.2, 'door', { glow: true, k: 0.9 }); cash(st, W / 2 - 2, 2.2);
  for (let i = 0; i < 6; i++) f.box(M.neon, -W / 2 + 0.2, 0.2, 2 + i * 1.8, 0.04, 0.04, 1.0);
};
G.wc = st => {
  const { f, M, W, D } = st; f.box(M.c(0xdfe8ee, 0.4), 0, 0.01, D / 2, W - 0.2, 0.02, D - 0.2);
  for (let i = 0; i < 4; i++) { const u = -W / 2 + 1.0 + i * 2.4; f.box(M.c(0x7f9bb5, 0.5), u + 1.1, 1.0, D - 1.6, 0.04, 2.0, 2.8); f.box(M.white, u, 0.25, D - 0.7, 0.4, 0.5, 0.6); st.col(u + 1.1, D - 1.6, 0.05, 1.4); }
  for (let i = 0; i < 2; i++) { const u = -2 + i * 3; f.box(M.white, u, 0.9, 1.0, 0.7, 0.15, 0.5); f.box(M.chrome, u, 1.0, 0.8, 0.06, 0.2, 0.06); f.box(M.glassIn, u, 1.6, 0.4, 1.0, 0.8, 0.02); }
  st.sg(X.simpleLabel('RESTROOMS', '#2b3a55', '#fff', 512, 110), 1.6, 0.35, 0, 2.7, 0.2, 'back', { glow: true, k: 0.9 });
};

/* ---- food court (open to the concourse): five stalls along the back wall, tables in the middle ---- */
G.foodcourt = st => {
  const { f, M, W, D } = st, keys = ['wok', 'pizza', 'grill', 'sweet', 'taco'], names = ['WOK & ROLL', 'PIZZA PALACE', 'GRILL HOUSE', 'SWEET SPOT', 'TACO TOWN'], cols = ['#b5171e', '#2d6a2f', '#7a3e12', '#d63384', '#e08a00'];
  keys.forEach((k, i) => {
    const u = (i - 2) * 15.0, v = D - 0.1;
    f.box(M.c(0xe8e1d2), u, 2.4, v - 0.05, 14.2, 4.8, 0.08);
    counter(st, u, D - 4.4, 9.0, 1.0, M.c(0x23262c), M.c(0xf2efe8), 1.05); register(st, u - 2, D - 4.4); register(st, u + 2, D - 4.4);
    f.box(M.steel, u, 0.95, D - 2.4, 8.5, 1.9, 1.2); f.box(M.black, u, 2.0, D - 3.6, 6, 0.1, 0.5); st.col(u, D - 2.4, 4.3, 0.65);
    st.sg(X.menuBoard(names[i], X.MENUS[k], '#16181d', '#ffd23f', 384, 512, i), 2.4, 1.8, u - 2.8, 3.2, D - 0.6, 'door', { glow: true, k: 0.9 });
    st.sg(X.menuBoard(names[i], X.MENUS[k], '#16181d', '#ffd23f', 384, 512, i + 9), 2.4, 1.8, u + 2.8, 3.2, D - 0.6, 'door', { glow: true, k: 0.9 });
    st.sg(X.simpleLabel(names[i], cols[i], '#fff', 640, 140), 4.4, 0.95, u, 4.15, D - 4.0, 'door', { glow: true, k: 0.95 });
    f.box(M.c(parseInt(cols[i].slice(1), 16), 0.6), u, 0.5, D - 4.95, 9.0, 1.0, 0.05);
  });
  /* seating */
  for (let r = 0; r < 3; r++) for (let i = 0; i < 7; i++) { const u = -W / 2 + 6 + i * ((W - 12) / 6), v = 2.6 + r * 2.6; if (Math.abs(u) < 3 && r < 1) continue; bistro(st, u, v, 4, M.c([0xd4291c, 0x1f6f8b, 0xe9a100][(i + r) % 3], 0.7)); }
  for (let i = 0; i < 4; i++) { const u = -W / 2 + 4 + i * 24; f.box(M.pot, u, 0.35, 8.8, 1.8, 0.7, 0.8); for (let k = 0; k < 5; k++) f.sph(M.leaf, u - 0.7 + k * 0.35, 1.0 + (k % 2) * 0.2, 8.8, 0.35, 1); st.col(u, 8.8, 0.95, 0.45); }
  st.sg(X.simpleLabel('FOOD COURT', '#16181d', '#ffd23f', 640, 140), 5.5, 1.2, 0, 4.5, D - 0.2, 'door', { glow: true, k: 0.9 });
  for (let i = 0; i < 6; i++) hanging(st, -W / 2 + 8 + i * 12, 6.0, 3.8);
};

/* ---- cinema (level 2 back band): lobby in the middle, a screening hall on each side ---- */
G.cinema = (st, ctx) => {
  const { f, M, W, D } = st, { hall } = ctx;
  if (ctx.part === 'lobby') {
    const lw = st.W;
    backWall(st, M.cd(0x120a24, 0.8)); f.box(M.neon, 0, 4.2, D - 0.1, lw - 1, 0.08, 0.05);
    for (let i = 0; i < 6; i++) { f.box(M.c(0x0a0a10, 0.5), (i - 2.5) * 2.2, 2.4, D - 0.2, 1.5, 2.1, 0.08); st.sg(X.posterTex(i), 1.35, 2.0, (i - 2.5) * 2.2, 2.4, D - 0.27, 'door', { glow: true, k: 0.8 }); }
    st.sg(X.sideSign('cinema'), 4.0, 1.4, 0, 4.3, D - 0.25, 'door', { glow: true, k: 0.9 });
    counter(st, -5.2, 3.0, 5.0, 1.0, M.c(0x1b1030), M.c(0x30204f), 1.05); [-6.5, -5.2, -3.9].forEach(u => register(st, u, 3.0)); st.sg(X.simpleLabel('TICKETS', '#4b1d8f', '#fff', 384, 90), 1.6, 0.4, -5.2, 2.5, 3.6, 'door', { glow: true, k: 0.9 });
    counter(st, 5.2, 3.0, 5.0, 1.0, M.c(0xa01822), M.c(0xf2efe8), 1.05); f.box(M.glassIn, 5.2, 1.5, 3.0, 1.2, 1.0, 0.8); for (let i = 0; i < 3; i++) f.cyl(M.red, 3.8 + i * 1.0, 1.2, 3.0, 0.14, 0.12, 0.35, 10); f.box(M.yellow, 6.8, 1.4, 3.0, 0.7, 0.8, 0.7); st.sg(X.simpleLabel('POPCORN & DRINKS', '#a01822', '#ffd23f', 512, 100), 2.2, 0.45, 5.2, 2.6, 3.6, 'door', { glow: true, k: 0.9 }); st.col(-5.2, 3, 2.55, 0.55); st.col(5.2, 3, 2.55, 0.55);
    for (const u of [-3, 3]) { f.box(M.c(0x4b1d8f, 0.8), u, 0.3, 7.4, 2.6, 0.6, 1.0); f.box(M.c(0x4b1d8f), u, 0.8, 7.8, 2.6, 0.9, 0.2); st.col(u, 7.4, 1.4, 0.6); }
    plant(st, -lw / 2 + 0.8, 1.2); plant(st, lw / 2 - 0.8, 1.2); return;
  }
  /* hall (st frame: v = 0 at the lobby door side, D = depth to the screen); rows rise toward v = 0 */
  const rows = 14, row0 = 3.2, pitch = (D - 8) / (rows - 1);
  for (const s of [-1, 1]) f.box(M.cd(0x140d1f, 0.9), s * 6.55, 2.3, D / 2, 0.1, 4.6, D);
  const sw = W * 0.8; f.box(M.black, 0, 3.0, D - 0.1, sw + 0.4, 5.0, 0.2);
  st.sg(ctx.screen, sw, sw * 0.42, 0, 2.9, D - 0.22, 'door', { glow: true, k: 1.0, screen: true });
  for (let r = 0; r < rows; r++) {
    const v = D - 3.5 - r * pitch, y = ctx.rampY ? ctx.rampY(v) : 0, sm = M.c(0x7a1020, 0.8, 0, 'dim'), sd = M.cd(0x2a1218);
    for (let i = 0; i < 12; i++) { const u = (i - 5.5) * 0.62 + (i > 5 ? 0.5 : -0.5); f.box(sm, u, y + 0.45, v, 0.5, 0.1, 0.5); f.box(sm, u, y + 0.8, v - 0.24, 0.5, 0.7, 0.1); f.box(sd, u + 0.27, y + 0.6, v, 0.05, 0.12, 0.45); }
    st.col(-3.4, v, 3.4, 0.28); st.col(3.4, v, 3.4, 0.28);
  }
  for (let i = 0; i < 8; i++) f.box(M.neon, -W / 2 + 0.1, 0.1, 1.5 + i * 1.5, 0.03, 0.03, 0.6);
};

export function buildStore(st) { const g = G[st.st.type]; if (g) g(st, st.ctx || {}); }
