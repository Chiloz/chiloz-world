/* ==========================================================================
   malltex.js — procedural canvas textures + signage for Riverdale Mall (no image files needed):
   polished tile / marble / carpet / ceiling / cladding / timber slats / render / lawn, the car park,
   product shelves, brand signs (Shoprite, McDonald's, Starbucks, Hungry Lion, Riverdale Mall, Cinema ...),
   shop signs, movie posters, the directory board, escalator arrows and the animated cinema screen.
   ========================================================================== */
/* global THREE */
import { mulberry32, TAU } from './config.js';
import { tex } from './coffeetex.js';

const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
const SANS = '"Arial Black","Helvetica Neue",Impact,Arial,sans-serif';
const BODY = '"Bricolage Grotesque","Helvetica Neue",Arial,sans-serif';
const rr = (g, x, y, w, h, r) => { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); };
const speck = (g, rng, W, H, n, lo, hi, a0, a1, sz) => { for (let i = 0; i < n; i++) { const v = lo + rng() * (hi - lo); g.fillStyle = `rgba(${v | 0},${v | 0},${v | 0},${a0 + rng() * (a1 - a0)})`; g.fillRect(rng() * W, rng() * H, 1 + rng() * sz, 1 + rng() * sz); } };
function fit(g, text, maxW, size, weight = 900, family = SANS) {
  let s = size; g.font = `${weight} ${s}px ${family}`;
  while (g.measureText(text).width > maxW && s > 10) { s -= 2; g.font = `${weight} ${s}px ${family}`; }
  return s;
}
const T = (c, o) => { const t = tex(c, o); return t; };

/* ================================ surfaces (tiled) ================================ */
/* polished porcelain, 3 x 3 large tiles per texture (2.4 m) */
export function tileFloor(seed = 21, base = [232, 224, 208], vein = true) {
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed), n = 3, t = S / n;
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const k = 0.96 + rng() * 0.07;
    g.fillStyle = `rgb(${base[0] * k | 0},${base[1] * k | 0},${base[2] * k | 0})`; g.fillRect(i * t, j * t, t, t);
    const gr = g.createLinearGradient(i * t, j * t, (i + 1) * t, (j + 1) * t); gr.addColorStop(0, 'rgba(255,255,255,0.22)'); gr.addColorStop(0.5, 'rgba(255,255,255,0)'); gr.addColorStop(1, 'rgba(120,100,70,0.1)');
    g.fillStyle = gr; g.fillRect(i * t, j * t, t, t);
    if (vein) for (let v = 0; v < 5; v++) { g.strokeStyle = `rgba(150,130,100,${0.05 + rng() * 0.08})`; g.lineWidth = 0.7 + rng() * 1.3; g.beginPath(); let x = i * t + rng() * t, y = j * t + rng() * t; g.moveTo(x, y); for (let s = 0; s < 6; s++) { x += (rng() - 0.3) * 40; y += (rng() - 0.3) * 40; g.lineTo(x, y); } g.stroke(); }
  }
  g.fillStyle = 'rgba(140,128,108,0.9)'; for (let i = 0; i <= n; i++) { g.fillRect(i * t - 1, 0, 2, S); g.fillRect(0, i * t - 1, S, 2); }
  return T(c);
}
export function marbleFloor(seed = 5) {          // dark inlay border + light centre, 4.8 m texture
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = '#b9b0a0'; g.fillRect(0, 0, S, S);
  for (let v = 0; v < 40; v++) { g.strokeStyle = `rgba(110,98,84,${0.04 + rng() * 0.07})`; g.lineWidth = 1 + rng() * 2; g.beginPath(); let x = rng() * S, y = rng() * S; g.moveTo(x, y); for (let s = 0; s < 8; s++) { x += (rng() - 0.4) * 70; y += (rng() - 0.4) * 70; g.lineTo(x, y); } g.stroke(); }
  g.strokeStyle = '#5c4a3a'; g.lineWidth = 14; g.strokeRect(0, 0, S, S);
  g.strokeStyle = '#c9a96b'; g.lineWidth = 3; g.strokeRect(14, 14, S - 28, S - 28);
  g.fillStyle = '#7a6552'; g.beginPath(); g.moveTo(S / 2, 70); g.lineTo(S - 70, S / 2); g.lineTo(S / 2, S - 70); g.lineTo(70, S / 2); g.closePath(); g.globalAlpha = 0.18; g.fill(); g.globalAlpha = 1;
  return T(c);
}
export function carpet(rgb = [90, 20, 36], seed = 3) {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${rgb})`; g.fillRect(0, 0, S, S);
  for (let i = 0; i < 9000; i++) { const k = 0.8 + rng() * 0.4; g.fillStyle = `rgba(${rgb[0] * k | 0},${rgb[1] * k | 0},${rgb[2] * k | 0},0.55)`; g.fillRect(rng() * S, rng() * S, 1.5, 1.5); }
  return T(c);
}
export function paint(rgb = [236, 232, 224], seed = 4) {
  const S = 128, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${rgb})`; g.fillRect(0, 0, S, S); speck(g, rng, S, S, 900, 140, 255, 0.03, 0.09, 2); speck(g, rng, S, S, 400, 40, 120, 0.02, 0.05, 2);
  return T(c);
}
export function ceilingTile() {                // white suspended tiles, 0.6 m, texture = 2.4 m
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(8);
  g.fillStyle = '#f2f0ea'; g.fillRect(0, 0, S, S); speck(g, rng, S, S, 1500, 190, 240, 0.05, 0.15, 2);
  g.fillStyle = 'rgba(70,70,70,0.55)'; for (let i = 0; i <= 4; i++) { g.fillRect(i * 64 - 1, 0, 2, S); g.fillRect(0, i * 64 - 1, S, 2); }
  return T(c);
}
export function steelTex() {
  const S = 128, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(2);
  g.fillStyle = '#b9bec4'; g.fillRect(0, 0, S, S);
  for (let i = 0; i < 90; i++) { const v = 150 + rng() * 90; g.fillStyle = `rgba(${v},${v},${v + 4},0.35)`; g.fillRect(0, rng() * S, S, 1 + rng() * 2); }
  return T(c);
}
export function cladding() {                    // charcoal composite panels, 3 m
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(6);
  g.fillStyle = '#2b2d31'; g.fillRect(0, 0, S, S); speck(g, rng, S, S, 1400, 20, 90, 0.04, 0.12, 2);
  g.fillStyle = 'rgba(0,0,0,0.5)'; for (let i = 0; i < 4; i++) g.fillRect(i * 64, 0, 2, S); g.fillStyle = 'rgba(255,255,255,0.05)'; for (let i = 0; i < 4; i++) g.fillRect(i * 64 + 2, 0, 2, S);
  g.fillStyle = 'rgba(0,0,0,0.5)'; g.fillRect(0, S - 2, S, 2);
  return T(c);
}
export function slats() {                       // vertical timber battens, 1.2 m
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(14), n = 12, w = S / n;
  for (let i = 0; i < n; i++) {
    const k = 0.85 + rng() * 0.3; g.fillStyle = `rgb(${150 * k | 0},${88 * k | 0},${52 * k | 0})`; g.fillRect(i * w, 0, w - 3, S);
    for (let l = 0; l < 6; l++) { g.strokeStyle = `rgba(60,30,14,${0.1 + rng() * 0.15})`; g.beginPath(); const x = i * w + 2 + rng() * (w - 6); g.moveTo(x, 0); g.lineTo(x + (rng() - 0.5) * 3, S); g.stroke(); }
    g.fillStyle = 'rgba(0,0,0,0.65)'; g.fillRect(i * w + w - 3, 0, 3, S);
  }
  return T(c);
}
export function renderWall() {                  // tan rendered facade with panel joints, 4.8 m
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(31);
  g.fillStyle = '#cdb996'; g.fillRect(0, 0, S, S); speck(g, rng, S, S, 5000, 150, 255, 0.03, 0.1, 3); speck(g, rng, S, S, 2500, 60, 120, 0.02, 0.06, 3);
  for (let i = 0; i < 8; i++) { const gr = g.createLinearGradient(0, 0, 0, S); gr.addColorStop(0, 'rgba(0,0,0,0)'); gr.addColorStop(1, `rgba(90,70,40,${0.03 + rng() * 0.05})`); g.fillStyle = gr; g.fillRect(i * 64 + rng() * 20, 0, 12 + rng() * 30, S); }
  g.fillStyle = 'rgba(70,56,36,0.45)'; for (let i = 0; i < 4; i++) g.fillRect(0, i * 128, S, 2); for (let i = 0; i < 4; i++) g.fillRect(i * 128, 0, 2, S);
  return T(c);
}
export function lawn() {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(17);
  g.fillStyle = '#4f8a3a'; g.fillRect(0, 0, S, S);
  for (let i = 0; i < 6000; i++) { const k = 0.7 + rng() * 0.6; g.fillStyle = `rgba(${70 * k | 0},${140 * k | 0},${50 * k | 0},0.5)`; g.fillRect(rng() * S, rng() * S, 1.5, 3); }
  return T(c);
}
export function paverTex() {                    // red-grey concrete pavers, 2.4 m
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(44), n = 12, t = S / n;
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) { const k = 0.9 + rng() * 0.2, a = (i + j) % 2; g.fillStyle = a ? `rgb(${176 * k | 0},${150 * k | 0},${132 * k | 0})` : `rgb(${190 * k | 0},${180 * k | 0},${168 * k | 0})`; g.fillRect(i * t, j * t, t, t); }
  g.fillStyle = 'rgba(60,50,40,0.5)'; for (let i = 0; i <= n; i++) { g.fillRect(i * t, 0, 1.5, S); g.fillRect(0, i * t, S, 1.5); }
  speck(g, rng, S, S, 3000, 90, 220, 0.04, 0.12, 2);
  return T(c);
}

/* the car park: asphalt, oil stains, painted stalls. rows: [{x0,z0,w,d,n,vertical}] in metres of the plane */
export function lotTexture(wm, hm, rows, seed = 9) {
  const PX = 7, W = Math.min(2048, Math.round(wm * PX)), H = Math.min(2048, Math.round(hm * PX)), c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(seed), sx = W / wm, sy = H / hm;
  g.fillStyle = '#3a3c40'; g.fillRect(0, 0, W, H);
  for (let i = 0; i < W * H / 40; i++) { const v = 44 + rng() * 40; g.fillStyle = `rgba(${v},${v},${v + 3},${0.18 + rng() * 0.3})`; g.fillRect(rng() * W, rng() * H, 1 + rng() * 2, 1 + rng() * 2); }
  for (let i = 0; i < 50; i++) { const x = rng() * W, y = rng() * H, r = 10 + rng() * 40; g.fillStyle = `rgba(${rng() < 0.5 ? '16,16,18' : '78,78,82'},${0.06 + rng() * 0.08})`; g.beginPath(); g.ellipse(x, y, r, r * 0.6, rng() * 3, 0, TAU); g.fill(); }
  g.strokeStyle = 'rgba(235,235,225,0.9)'; g.lineWidth = Math.max(1.5, 0.1 * sx);
  rows.forEach(r => {
    g.beginPath();
    for (let i = 0; i <= r.n; i++) {
      if (r.vertical) { const y = (r.z0 + r.w * i / r.n) * sy; g.moveTo(r.x0 * sx, y); g.lineTo((r.x0 + r.d) * sx, y); }
      else { const x = (r.x0 + r.w * i / r.n) * sx; g.moveTo(x, r.z0 * sy); g.lineTo(x, (r.z0 + r.d) * sy); }
    }
    g.stroke();
  });
  return T(c);
}

/* ================================ product / display textures ================================ */
export function shelfTex(kind = 'grocery', seed = 1) {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed + kind.length * 7);
  g.fillStyle = '#d9d6cf'; g.fillRect(0, 0, S, S);
  const pal = { grocery: ['#e63946', '#f1c40f', '#2a9d8f', '#ff8c42', '#3a86ff', '#8ac926', '#ffffff', '#6a4c93', '#ff5d8f'], clothes: ['#f4f1de', '#3d405b', '#e07a5f', '#81b29a', '#f2cc8f', '#264653', '#e63946', '#bde0fe', '#222'], shoes: ['#fff', '#222', '#e63946', '#3a86ff', '#ffb703', '#8ecae6', '#6a994e'], books: ['#8d99ae', '#ef233c', '#2b2d42', '#ffb703', '#3a5a40', '#bc6c25', '#4361ee', '#9d4edd', '#f4f1de'], toys: ['#ff006e', '#ffbe0b', '#3a86ff', '#8338ec', '#06d6a0', '#fb5607', '#ffffff'], tech: ['#111', '#2b2d42', '#adb5bd', '#4361ee', '#e5e5e5', '#ef476f'], beauty: ['#ffc8dd', '#cdb4db', '#bde0fe', '#fff', '#ffafcc', '#a2d2ff'], sports: ['#073b4c', '#ef476f', '#ffd166', '#06d6a0', '#118ab2', '#fff', '#222'] }[kind] || ['#ccc'];
  const tiers = kind === 'books' ? 4 : 3, th = S / tiers;
  for (let t = 0; t < tiers; t++) {
    const y0 = t * th; g.fillStyle = '#b8b4aa'; g.fillRect(0, y0 + th - 7, S, 7); g.fillStyle = '#8a867c'; g.fillRect(0, y0 + th - 7, S, 2);
    let x = 3;
    while (x < S - 6) {
      const col = pal[(rng() * pal.length) | 0];
      if (kind === 'books') { const w = 7 + rng() * 9, h = th - 14 - rng() * 14; g.fillStyle = col; g.fillRect(x, y0 + th - 7 - h, w, h); g.fillStyle = 'rgba(255,255,255,0.35)'; g.fillRect(x + 2, y0 + th - 7 - h + 6, w - 4, 3); x += w + 1; }
      else if (kind === 'clothes') { const w = 26 + rng() * 8, h = 10 + rng() * 4; for (let k = 0; k < 3 + (rng() * 3 | 0); k++) { g.fillStyle = col; g.fillRect(x, y0 + th - 7 - (k + 1) * h, w, h - 1); g.fillStyle = 'rgba(0,0,0,0.18)'; g.fillRect(x, y0 + th - 7 - (k + 1) * h + h - 3, w, 2); } x += w + 4; }
      else { const w = 14 + rng() * 12, h = 22 + rng() * (th - 38); for (let r = 0; r < 2; r++) { g.fillStyle = col; rr(g, x, y0 + th - 8 - h, w, h, 3); g.fill(); g.fillStyle = 'rgba(255,255,255,0.65)'; g.fillRect(x + 2, y0 + th - 8 - h * 0.7, w - 4, h * 0.26); g.fillStyle = 'rgba(0,0,0,0.15)'; g.fillRect(x, y0 + th - 8 - h, 2, h); x += w + 1; if (x > S - 20) break; } x += 3; }
    }
  }
  return T(c);
}
export function fridgeTex(seed = 2) {            // glass-fronted chiller: bottles / cartons
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = '#cfe3ee'; g.fillRect(0, 0, S, S);
  for (let t = 0; t < 4; t++) { const y0 = t * 64; g.fillStyle = '#9fb7c4'; g.fillRect(0, y0 + 58, S, 6); let x = 4; while (x < S - 8) { const col = ['#e63946', '#2a9d8f', '#ffb703', '#3a86ff', '#ffffff', '#8ecae6', '#6a4c93'][(rng() * 7) | 0], w = 11 + rng() * 6, h = 30 + rng() * 22; g.fillStyle = col; rr(g, x, y0 + 58 - h, w, h, 4); g.fill(); g.fillStyle = 'rgba(255,255,255,0.5)'; g.fillRect(x + 2, y0 + 58 - h * 0.6, w - 4, h * 0.22); x += w + 3; } }
  g.fillStyle = 'rgba(255,255,255,0.18)'; g.fillRect(0, 0, S, S); return T(c);
}
export function jewelryTex(seed = 5) {           // velvet with rings, necklaces, watches
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  const gr = g.createLinearGradient(0, 0, 0, S); gr.addColorStop(0, '#2a1220'); gr.addColorStop(1, '#4a1c34'); g.fillStyle = gr; g.fillRect(0, 0, S, S);
  for (let r = 0; r < 3; r++) for (let i = 0; i < 4; i++) {
    const x = 32 + i * 64, y = 40 + r * 80; const k = rng();
    g.strokeStyle = '#f2c14e'; g.lineWidth = 4;
    if (k < 0.4) { g.beginPath(); g.arc(x, y, 14, 0, TAU); g.stroke(); g.fillStyle = '#9be7ff'; g.beginPath(); g.moveTo(x, y - 24); g.lineTo(x + 7, y - 15); g.lineTo(x, y - 8); g.lineTo(x - 7, y - 15); g.closePath(); g.fill(); }
    else if (k < 0.75) { g.beginPath(); g.arc(x, y - 20, 24, 0.2 * Math.PI, 0.8 * Math.PI); g.stroke(); g.fillStyle = '#ff6b9d'; g.beginPath(); g.arc(x, y + 6, 6, 0, TAU); g.fill(); }
    else { g.strokeStyle = '#999'; g.lineWidth = 6; g.beginPath(); g.moveTo(x - 6, y - 24); g.lineTo(x - 6, y + 24); g.moveTo(x + 6, y - 24); g.lineTo(x + 6, y + 24); g.stroke(); g.fillStyle = '#e8e8e8'; g.beginPath(); g.arc(x, y, 14, 0, TAU); g.fill(); g.fillStyle = '#222'; g.beginPath(); g.arc(x, y, 11, 0, TAU); g.fill(); g.strokeStyle = '#f2c14e'; g.lineWidth = 2; g.beginPath(); g.moveTo(x, y); g.lineTo(x, y - 8); g.moveTo(x, y); g.lineTo(x + 6, y + 2); g.stroke(); }
    g.fillStyle = 'rgba(255,255,255,0.9)'; g.fillRect(x + 16 + rng() * 6, y - 14, 3, 3);
  }
  return T(c);
}
export function screenTex(kind = 0, seed = 1) {   // TV / laptop / arcade screens
  const S = 256, c = cv(S, 160), g = c.getContext('2d'), rng = mulberry32(seed + kind * 13);
  const pal = [['#ff006e', '#3a86ff'], ['#06d6a0', '#073b4c'], ['#ffbe0b', '#8338ec'], ['#fb5607', '#14213d'], ['#00f5d4', '#9b5de5']][kind % 5];
  const gr = g.createLinearGradient(0, 0, S, 160); gr.addColorStop(0, pal[0]); gr.addColorStop(1, pal[1]); g.fillStyle = gr; g.fillRect(0, 0, S, 160);
  for (let i = 0; i < 14; i++) { g.fillStyle = `rgba(255,255,255,${0.1 + rng() * 0.25})`; g.beginPath(); g.arc(rng() * S, rng() * 160, 8 + rng() * 40, 0, TAU); g.fill(); }
  g.fillStyle = 'rgba(0,0,0,0.35)'; g.fillRect(0, 118, S, 42); g.fillStyle = '#fff'; g.font = `700 22px ${BODY}`; g.fillText(['NEW ARRIVAL', 'HYPER GAME', 'ULTRA HD', 'SALE 40% OFF', 'PLAY NOW'][kind % 5], 14, 146);
  return T(c, { repeat: false });
}

/* ================================ signs ================================ */
function plate(w, h, bg, edge) { const c = cv(w, h), g = c.getContext('2d'); g.fillStyle = bg; rr(g, 3, 3, w - 6, h - 6, h * 0.12); g.fill(); if (edge) { g.strokeStyle = edge; g.lineWidth = 4; rr(g, 10, 10, w - 20, h - 20, h * 0.1); g.stroke(); } return [c, g]; }
export function glyph(g, kind, cx, cy, s, col) {
  g.save(); g.translate(cx, cy); g.fillStyle = col; g.strokeStyle = col; g.lineWidth = s * 0.09; g.lineCap = 'round'; g.lineJoin = 'round';
  if (kind === 'jewel') { g.beginPath(); g.moveTo(-s * 0.5, -s * 0.15); g.lineTo(-s * 0.25, -s * 0.5); g.lineTo(s * 0.25, -s * 0.5); g.lineTo(s * 0.5, -s * 0.15); g.lineTo(0, s * 0.5); g.closePath(); g.stroke(); g.beginPath(); g.moveTo(-s * 0.5, -s * 0.15); g.lineTo(s * 0.5, -s * 0.15); g.moveTo(-s * 0.15, -s * 0.15); g.lineTo(0, s * 0.5); g.lineTo(s * 0.15, -s * 0.15); g.stroke(); }
  else if (kind === 'hanger') { g.beginPath(); g.arc(0, -s * 0.35, s * 0.1, Math.PI * 0.2, Math.PI * 1.6); g.stroke(); g.beginPath(); g.moveTo(0, -s * 0.2); g.lineTo(0, -s * 0.08); g.lineTo(-s * 0.55, s * 0.3); g.lineTo(s * 0.55, s * 0.3); g.lineTo(0, -s * 0.08); g.stroke(); }
  else if (kind === 'star') { g.beginPath(); for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? s * 0.22 : s * 0.5; g.lineTo(Math.cos(a) * r, Math.sin(a) * r); } g.closePath(); g.fill(); }
  else if (kind === 'bolt') { g.beginPath(); g.moveTo(s * 0.1, -s * 0.5); g.lineTo(-s * 0.3, s * 0.08); g.lineTo(-s * 0.02, s * 0.08); g.lineTo(-s * 0.1, s * 0.5); g.lineTo(s * 0.3, -s * 0.1); g.lineTo(s * 0.02, -s * 0.1); g.closePath(); g.fill(); }
  else if (kind === 'shoe') { g.beginPath(); g.moveTo(-s * 0.5, s * 0.3); g.lineTo(-s * 0.5, -s * 0.2); g.lineTo(-s * 0.1, -s * 0.2); g.lineTo(s * 0.1, s * 0.05); g.lineTo(s * 0.5, s * 0.15); g.lineTo(s * 0.5, s * 0.3); g.closePath(); g.fill(); }
  else if (kind === 'watch') { g.beginPath(); g.arc(0, 0, s * 0.3, 0, TAU); g.stroke(); g.beginPath(); g.moveTo(0, 0); g.lineTo(0, -s * 0.2); g.moveTo(0, 0); g.lineTo(s * 0.15, s * 0.05); g.stroke(); g.strokeRect(-s * 0.15, -s * 0.5, s * 0.3, s * 0.14); g.strokeRect(-s * 0.15, s * 0.36, s * 0.3, s * 0.14); }
  else if (kind === 'cup') { g.beginPath(); g.moveTo(-s * 0.35, -s * 0.25); g.lineTo(s * 0.35, -s * 0.25); g.lineTo(s * 0.25, s * 0.4); g.lineTo(-s * 0.25, s * 0.4); g.closePath(); g.stroke(); g.beginPath(); g.arc(s * 0.4, 0, s * 0.14, -1.3, 1.3); g.stroke(); }
  else if (kind === 'book') { g.strokeRect(-s * 0.4, -s * 0.4, s * 0.8, s * 0.8); g.beginPath(); g.moveTo(-s * 0.2, -s * 0.4); g.lineTo(-s * 0.2, s * 0.4); g.stroke(); }
  else if (kind === 'home') { g.beginPath(); g.moveTo(-s * 0.5, 0); g.lineTo(0, -s * 0.5); g.lineTo(s * 0.5, 0); g.moveTo(-s * 0.35, -s * 0.05); g.lineTo(-s * 0.35, s * 0.45); g.lineTo(s * 0.35, s * 0.45); g.lineTo(s * 0.35, -s * 0.05); g.stroke(); }
  else if (kind === 'wc') { g.beginPath(); g.arc(-s * 0.3, -s * 0.38, s * 0.12, 0, TAU); g.fill(); g.fillRect(-s * 0.42, -s * 0.22, s * 0.24, s * 0.5); g.beginPath(); g.arc(s * 0.3, -s * 0.38, s * 0.12, 0, TAU); g.fill(); g.beginPath(); g.moveTo(s * 0.3, -s * 0.22); g.lineTo(s * 0.5, s * 0.3); g.lineTo(s * 0.1, s * 0.3); g.closePath(); g.fill(); }
  g.restore();
}
/* a shop sign for the concourse side: coloured plate, icon, name */
export function shopSign(name, bg, fg, icon) {
  const [c, g] = plate(1024, 192, bg, fg); g.fillStyle = fg;
  const s = fit(g, name, icon ? 700 : 900, 100, 900); g.font = `900 ${s}px ${SANS}`; g.textBaseline = 'middle'; g.textAlign = icon ? 'left' : 'center';
  if (icon) { glyph(g, icon, 120, 96, 95, fg); g.fillText(name, 205, 100); } else g.fillText(name, 512, 100);
  return T(c, { repeat: false });
}
/* the large exterior brand boards (1024 x 320) */
export function brandSign(kind) {
  const W = 1024, H = 320, c = cv(W, H), g = c.getContext('2d'); g.textBaseline = 'middle'; g.textAlign = 'center';
  if (kind === 'shoprite') {
    g.fillStyle = '#e1251b'; g.fillRect(0, 0, W, H); const gr = g.createLinearGradient(0, 0, 0, H); gr.addColorStop(0, 'rgba(255,255,255,0.15)'); gr.addColorStop(1, 'rgba(0,0,0,0.12)'); g.fillStyle = gr; g.fillRect(0, 0, W, H);
    g.save(); g.transform(1, 0, -0.18, 1, 0, 0); const s = fit(g, 'SHOPRITE', 840, 190, 900); g.font = `900 italic ${s}px ${SANS}`; g.fillStyle = '#fff'; g.fillText('SHOPRITE', 540, 150); g.restore();
    g.fillStyle = '#fff'; g.font = `700 34px ${BODY}`; g.fillText('Low prices. Every day.', 512, 272);
  } else if (kind === 'mcd') {
    g.fillStyle = '#d6001c'; g.fillRect(0, 0, W, H); g.strokeStyle = '#ffc72c'; g.lineWidth = 46; g.lineCap = 'round';
    g.beginPath(); g.moveTo(352, 270); g.bezierCurveTo(352, 20, 512, 20, 512, 270); g.stroke(); g.beginPath(); g.moveTo(512, 270); g.bezierCurveTo(512, 20, 672, 20, 672, 270); g.stroke();
    g.fillStyle = '#ffc72c'; g.font = `800 40px ${BODY}`; g.textAlign = 'left'; g.fillText("McDonald's", 40, 280);
  } else if (kind === 'starbucks') {
    g.fillStyle = '#16181b'; g.fillRect(0, 0, W, H); g.fillStyle = '#00704a'; g.beginPath(); g.arc(210, 160, 118, 0, TAU); g.fill(); g.fillStyle = '#fff'; g.beginPath(); g.arc(210, 160, 86, 0, TAU); g.fill();
    g.fillStyle = '#00704a'; g.beginPath(); for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? 22 : 56; g.lineTo(210 + Math.cos(a) * r, 150 + Math.sin(a) * r); } g.closePath(); g.fill(); g.beginPath(); g.arc(210, 208, 22, 0, Math.PI); g.fill();
    g.fillStyle = '#fff'; g.textAlign = 'left'; const s = fit(g, 'STARBUCKS', 640, 120, 800, BODY); g.font = `800 ${s}px ${BODY}`; g.fillText('STARBUCKS', 360, 150); g.fillStyle = '#6fd1a5'; g.font = `600 34px ${BODY}`; g.fillText('C O F F E E', 366, 230);
  } else if (kind === 'lion') {
    g.fillStyle = '#17120c'; g.fillRect(0, 0, W, H); g.fillStyle = '#ffc20e'; g.beginPath(); g.arc(210, 160, 118, 0, TAU); g.fill(); g.fillStyle = '#d4291c'; g.beginPath(); g.arc(210, 160, 96, 0, TAU); g.fill();
    g.fillStyle = '#ffc20e'; for (let i = 0; i < 14; i++) { const a = i * TAU / 14; g.beginPath(); g.moveTo(210 + Math.cos(a) * 60, 164 + Math.sin(a) * 60); g.lineTo(210 + Math.cos(a - 0.2) * 92, 164 + Math.sin(a - 0.2) * 92); g.lineTo(210 + Math.cos(a + 0.2) * 92, 164 + Math.sin(a + 0.2) * 92); g.closePath(); g.fill(); }
    g.fillStyle = '#f08a1c'; g.beginPath(); g.arc(210, 166, 52, 0, TAU); g.fill(); g.fillStyle = '#17120c'; g.beginPath(); g.arc(192, 156, 7, 0, TAU); g.arc(228, 156, 7, 0, TAU); g.fill(); g.fillRect(204, 176, 12, 20);
    g.fillStyle = '#ffc20e'; g.textAlign = 'left'; const s = fit(g, 'HUNGRY LION', 640, 130, 900); g.font = `900 ${s}px ${SANS}`; g.fillText('HUNGRY LION', 350, 160);
  }
  return T(c, { repeat: false });
}
export function mallSign() {                      // the big tower sign (2048 x 512), drawn white-on-dark so it glows
  const W = 2048, H = 560, c = cv(W, H), g = c.getContext('2d'); g.textAlign = 'center'; g.textBaseline = 'middle';
  g.fillStyle = '#17191d'; g.fillRect(0, 0, W, H);
  const bx = 1024, by = 120; g.strokeStyle = '#ffffff'; g.lineWidth = 16; g.lineJoin = 'round'; g.lineCap = 'round';
  g.beginPath(); g.moveTo(bx - 70, by - 25); g.lineTo(bx + 70, by - 25); g.lineTo(bx + 82, by + 78); g.lineTo(bx - 82, by + 78); g.closePath(); g.stroke();
  g.beginPath(); g.arc(bx, by - 34, 40, Math.PI, 0); g.stroke();
  const s = fit(g, 'RIVERDALE MALL', 1800, 250, 900, SANS); g.font = `900 ${s}px ${SANS}`; g.fillStyle = '#fff'; g.fillText('RIVERDALE MALL', 1024, 380);
  g.fillStyle = '#9fd8ff'; g.font = `600 40px ${BODY}`; g.fillText('S H O P   ·   D I N E   ·   R E L A X   ·   E N J O Y', 1024, 505);
  return T(c, { repeat: false });
}
export function sideSign(kind) {                  // "CINEMA" / "CLOTHING & FASHION" wall signs
  const W = 1024, H = 360, c = cv(W, H), g = c.getContext('2d'); g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#17191d'; g.fillRect(0, 0, W, H);
  g.strokeStyle = '#fff'; g.fillStyle = '#fff'; g.lineWidth = 12;
  if (kind === 'cinema') { g.beginPath(); g.arc(180, 180, 90, 0, TAU); g.stroke(); for (let i = 0; i < 6; i++) { const a = i * TAU / 6; g.beginPath(); g.arc(180 + Math.cos(a) * 46, 180 + Math.sin(a) * 46, 20, 0, TAU); g.fill(); } g.font = `900 150px ${SANS}`; g.textAlign = 'left'; g.fillText('CINEMA', 320, 190); }
  else { glyph(g, 'hanger', 512, 100, 170, '#fff'); g.font = `900 70px ${SANS}`; g.fillText('CLOTHING', 512, 235); g.font = `900 52px ${SANS}`; g.fillText('& FASHION', 512, 305); }
  return T(c, { repeat: false });
}
export function arrowSign(up) {                   // lit "UP" / "DOWN" board over each escalator
  const c = cv(256, 128), g = c.getContext('2d'); g.fillStyle = up ? '#0a6b3b' : '#9b1c1c'; rr(g, 2, 2, 252, 124, 14); g.fill(); g.fillStyle = '#fff'; g.font = `900 52px ${SANS}`; g.textAlign = 'left'; g.textBaseline = 'middle'; g.fillText(up ? 'UP' : 'DOWN', 20, 66);
  g.beginPath(); if (up) { g.moveTo(212, 22); g.lineTo(244, 62); g.lineTo(224, 62); g.lineTo(224, 108); g.lineTo(200, 108); g.lineTo(200, 62); g.lineTo(180, 62); } else { g.moveTo(212, 106); g.lineTo(244, 66); g.lineTo(224, 66); g.lineTo(224, 20); g.lineTo(200, 20); g.lineTo(200, 66); g.lineTo(180, 66); } g.closePath(); g.fill();
  return T(c, { repeat: false });
}
export function stepTex() {                       // unused helper kept for tinting escalator rails
  const c = cv(64, 16), g = c.getContext('2d'); g.fillStyle = '#17181a'; g.fillRect(0, 0, 64, 16); g.fillStyle = '#4b4e53'; g.fillRect(0, 0, 8, 16); return T(c);
}
export function railTex() {
  const c = cv(64, 16), g = c.getContext('2d'); g.fillStyle = '#121315'; g.fillRect(0, 0, 64, 16); g.fillStyle = '#5a5d63'; g.fillRect(0, 0, 6, 16); return T(c);
}
export function directoryTex(stores) {            // a floor-by-floor list of the shops
  const c = cv(768, 1024), g = c.getContext('2d'); g.fillStyle = '#13213a'; g.fillRect(0, 0, 768, 1024);
  g.fillStyle = '#fff'; g.font = `900 54px ${SANS}`; g.textAlign = 'center'; g.fillText('MALL DIRECTORY', 384, 80); g.fillStyle = '#f2c14e'; g.fillRect(60, 104, 648, 5);
  const names = ['LEVEL 2', 'LEVEL 1', 'GROUND FLOOR']; let y = 160;
  [2, 1, 0].forEach((lv, i) => {
    g.fillStyle = '#f2c14e'; g.textAlign = 'left'; g.font = `800 34px ${BODY}`; g.fillText(names[i], 60, y); y += 14;
    const list = stores.filter(s => s.level === lv && s.type !== 'wc').map(s => s.name); g.fillStyle = '#e8eefb'; g.font = `500 25px ${BODY}`;
    for (let k = 0; k < list.length; k += 2) { y += 33; g.fillText(list[k], 70, y); if (list[k + 1]) g.fillText(list[k + 1], 400, y); }
    y += 46;
  });
  g.fillStyle = '#8de1ff'; g.font = `600 26px ${BODY}`; g.fillText('Escalators in the atrium · Restrooms at the back left', 60, 986);
  return T(c, { repeat: false });
}
const POSTERS = [['PENGUIN KINGDOM', '#0b3c5d', '#8de1ff'], ['STAR FRONTIER', '#240046', '#ff5dc8'], ['THE LAST HARVEST', '#582f0e', '#ffd166'], ['NIGHT RIDERS', '#10002b', '#00f5d4'], ['OCEAN DEEP', '#003049', '#4cc9f0'], ['LOVE IN LUSAKA', '#9d0208', '#ffccd5']];
export function posterTex(i) {
  const [title, c1, c2] = POSTERS[i % POSTERS.length], rng = mulberry32(i * 31 + 5), c = cv(256, 384), g = c.getContext('2d');
  const gr = g.createLinearGradient(0, 0, 0, 384); gr.addColorStop(0, c1); gr.addColorStop(1, '#000'); g.fillStyle = gr; g.fillRect(0, 0, 256, 384);
  g.fillStyle = c2; g.globalAlpha = 0.25; for (let k = 0; k < 8; k++) { g.beginPath(); g.arc(rng() * 256, rng() * 250, 20 + rng() * 80, 0, TAU); g.fill(); } g.globalAlpha = 1;
  g.fillStyle = '#000'; g.globalAlpha = 0.7; g.beginPath(); g.ellipse(128, 300, 70, 110, 0, 0, TAU); g.fill(); g.beginPath(); g.arc(128, 176, 30, 0, TAU); g.fill(); g.globalAlpha = 1;
  g.fillStyle = c2; g.textAlign = 'center'; const words = title.split(' '); g.font = `900 34px ${SANS}`; words.forEach((w, k) => { fit(g, w, 220, 40, 900); g.fillText(w, 128, 40 + k * 40); });
  g.fillStyle = '#fff'; g.font = `600 14px ${BODY}`; g.fillText('NOW SHOWING', 128, 366);
  return T(c, { repeat: false });
}
export function simpleLabel(text, bg = '#1f2937', fg = '#fff', w = 512, h = 128) {
  const [c, g] = plate(w, h, bg, null); g.fillStyle = fg; g.textAlign = 'center'; g.textBaseline = 'middle'; const s = fit(g, text, w - 50, h * 0.55, 800, BODY); g.font = `800 ${s}px ${BODY}`; g.fillText(text, w / 2, h / 2 + 2); return T(c, { repeat: false });
}
export function menuBoard(title, items, bg = '#7a0a0a', fg = '#ffd23f', w = 384, h = 512, seed = 1) {
  const c = cv(w, h), g = c.getContext('2d'), rng = mulberry32(seed); g.fillStyle = bg; g.fillRect(0, 0, w, h);
  g.fillStyle = 'rgba(255,255,255,0.08)'; g.fillRect(0, 0, w, 70); g.fillStyle = fg; g.font = `900 40px ${SANS}`; g.textAlign = 'center'; g.fillText(title, w / 2, 52);
  g.textAlign = 'left'; items.forEach((it, i) => { const y = 112 + i * 48; g.fillStyle = '#fff'; g.font = `600 25px ${BODY}`; g.fillText(it[0], 24, y); g.fillStyle = fg; g.textAlign = 'right'; g.fillText(it[1], w - 24, y); g.textAlign = 'left'; g.fillStyle = 'rgba(255,255,255,0.18)'; g.fillRect(24, y + 12, w - 48, 1.5); });
  return T(c, { repeat: false });
}
export const MENUS = {
  mcd: [['Big Mac', 'K65'], ['Cheeseburger', 'K38'], ['McChicken', 'K52'], ['Fries', 'K24'], ['Nuggets x6', 'K45'], ['McFlurry', 'K30'], ['Coke', 'K15']],
  lion: [['2 Piece Meal', 'K59'], ['Lion Burger', 'K49'], ['Wings x6', 'K55'], ['Chips', 'K22'], ['Hot Wrap', 'K42'], ['Shake', 'K28'], ['Sprite', 'K15']],
  coffee: [['Latte', 'K42'], ['Cappuccino', 'K40'], ['Americano', 'K32'], ['Mocha', 'K46'], ['Cold Brew', 'K44'], ['Hot Chocolate', 'K38'], ['Muffin', 'K28']],
  wok: [['Fried Rice', 'K48'], ['Chow Mein', 'K52'], ['Spring Rolls', 'K30'], ['Sweet & Sour', 'K58'], ['Noodle Bowl', 'K50'], ['Dumplings', 'K44'], ['Iced Tea', 'K18']],
  pizza: [['Margherita', 'K70'], ['Pepperoni', 'K85'], ['BBQ Chicken', 'K88'], ['Veggie', 'K75'], ['Garlic Bread', 'K32'], ['Calzone', 'K80'], ['Cola', 'K15']],
  grill: [['Ribs Platter', 'K110'], ['Grilled Chicken', 'K78'], ['Boerewors Roll', 'K45'], ['T-Bone', 'K135'], ['Nshima & Beef', 'K60'], ['Coleslaw', 'K20'], ['Juice', 'K18']],
  sweet: [['Ice Cream', 'K25'], ['Waffle', 'K42'], ['Donut x3', 'K36'], ['Cheesecake', 'K45'], ['Milkshake', 'K38'], ['Churros', 'K34'], ['Brownie', 'K28']],
  taco: [['Beef Taco', 'K32'], ['Chicken Burrito', 'K58'], ['Nachos', 'K44'], ['Quesadilla', 'K50'], ['Guacamole', 'K20'], ['Churros', 'K30'], ['Lemonade', 'K18']]
};

/* the animated cinema screen: a little penguin sliding across the ice (redrawn a few times a second) */
export function cinemaScreen() {
  const W = 512, H = 214, c = cv(W, H), g = c.getContext('2d'), t0 = new THREE.CanvasTexture(c); t0.encoding = THREE.sRGBEncoding; t0.minFilter = THREE.LinearFilter; t0.generateMipmaps = false;
  const rng = mulberry32(77), stars = Array.from({ length: 40 }, () => [rng() * W, rng() * 110, 0.5 + rng() * 1.5]);
  function draw(t) {
    const sky = g.createLinearGradient(0, 0, 0, H); const k = 0.5 + 0.5 * Math.sin(t * 0.15); sky.addColorStop(0, `hsl(${230 + 20 * k},60%,${14 + 8 * k}%)`); sky.addColorStop(0.55, `hsl(${280 - 40 * k},60%,${40 + 10 * k}%)`); sky.addColorStop(1, '#bfe7ff'); g.fillStyle = sky; g.fillRect(0, 0, W, H);
    g.fillStyle = '#fff'; stars.forEach(s => { g.globalAlpha = 0.4 + 0.5 * Math.sin(t * 2 + s[0]); g.fillRect(s[0], s[1], s[2], s[2]); }); g.globalAlpha = 1;
    g.fillStyle = '#e9f6ff'; g.beginPath(); g.moveTo(0, 120); for (let x = 0; x <= W; x += 32) g.lineTo(x, 112 - 26 * Math.abs(Math.sin(x * 0.02 + 1.3))); g.lineTo(W, H); g.lineTo(0, H); g.closePath(); g.fill();
    g.fillStyle = '#cfe8f7'; g.fillRect(0, 150, W, H - 150);
    const px = ((t * 55) % (W + 120)) - 60, py = 160 + Math.sin(t * 3) * 3;
    g.save(); g.translate(px, py); g.rotate(Math.sin(t * 3) * 0.08); g.fillStyle = '#111'; g.beginPath(); g.ellipse(0, 0, 20, 32, 0, 0, TAU); g.fill(); g.fillStyle = '#fff'; g.beginPath(); g.ellipse(2, 5, 12, 22, 0, 0, TAU); g.fill(); g.fillStyle = '#ff9f1c'; g.beginPath(); g.moveTo(10, -22); g.lineTo(22, -18); g.lineTo(10, -14); g.fill(); g.fillStyle = '#fff'; g.beginPath(); g.arc(6, -24, 3, 0, TAU); g.fill(); g.fillStyle = '#111'; g.beginPath(); g.arc(7, -24, 1.5, 0, TAU); g.fill(); g.restore();
    g.fillStyle = 'rgba(255,255,255,0.9)'; g.font = `900 30px ${SANS}`; g.textAlign = 'center'; g.fillText('PENGUIN KINGDOM', W / 2, 44 + Math.sin(t) * 2);
    t0.needsUpdate = true;
  }
  draw(0); return { texture: t0, draw };
}

/* soft round glow used for light pools and sign halos (additive) */
export function glowTex() {
  const c = cv(128, 128), g = c.getContext('2d'), gr = g.createRadialGradient(64, 64, 0, 64, 64, 64); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.35, 'rgba(255,255,255,0.45)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, 128, 128);
  return T(c, { repeat: false });
}
