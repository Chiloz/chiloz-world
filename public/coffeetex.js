/* ==========================================================================
   coffeetex.js — procedural canvas textures + signage for "The Daily Cup" (no image files needed):
   white-washed brick, plaster, oak floor, ceiling boards, concrete, the car park, leather and fabric,
   the cup logo, tower sign, wall sign, chalk menu boards, neon sign, framed black-and-white photos.
   Fonts: Great Vibes / Caveat are requested from Google Fonts in index.html; when they are not
   available (offline) the canvas falls back to a cursive system font, so nothing breaks.
   ========================================================================== */
/* global THREE */
import { mulberry32, TAU } from './config.js';

export const SCRIPT = '"Great Vibes","Brush Script MT","Segoe Script","Snell Roundhand","Lucida Handwriting",cursive';
export const CHALK = '"Caveat","Segoe Print","Bradley Hand","Comic Sans MS",cursive';
export const SERIF = '"Playfair Display",Georgia,"Times New Roman",serif';

const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
export function tex(c, { srgb = true, repeat = true, aniso = 8 } = {}) {
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = repeat ? THREE.RepeatWrapping : THREE.ClampToEdgeWrapping; t.anisotropy = aniso;
  if (srgb) t.encoding = THREE.sRGBEncoding; return t;
}
const speck = (g, rng, W, H, n, lo, hi, a0 = 0.08, a1 = 0.25, sz = 3) => {
  for (let i = 0; i < n; i++) { const v = lo + rng() * (hi - lo); g.fillStyle = `rgba(${v | 0},${v | 0},${(v * 0.97) | 0},${a0 + rng() * (a1 - a0)})`; g.fillRect(rng() * W, rng() * H, 1 + rng() * sz, 1 + rng() * sz); }
};

/* ---------------------------------------------------------------- surfaces (tiled) */
/* cream white-washed brick; one tile = 1.5 m x 1.5 m */
export function brickTexture(seed = 3) {
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = '#b9ad98'; g.fillRect(0, 0, S, S);                       // mortar
  const rows = 20, rh = S / rows, bw = S / 6.8;
  for (let r = 0; r < rows; r++) {
    let x = -(r % 2 ? bw / 2 : 0) - rng() * 2;
    while (x < S) {
      const v = 228 + (rng() - 0.5) * 22, tint = (rng() - 0.5) * 12;
      g.fillStyle = `rgb(${v + tint},${v - 4 + tint * 0.6},${v - 18 + tint * 0.3})`;
      g.fillRect(x + 2, r * rh + 2, bw - 4, rh - 4);
      g.fillStyle = 'rgba(255,255,255,0.18)'; g.fillRect(x + 2, r * rh + 2, bw - 4, 2);
      g.fillStyle = 'rgba(80,60,40,0.10)'; g.fillRect(x + 2, (r + 1) * rh - 4, bw - 4, 2);
      x += bw;
    }
  }
  speck(g, rng, S, S, 2600, 120, 255, 0.05, 0.16, 3);
  return tex(c);
}
export function plasterTexture(seed = 4, base = [233, 222, 200]) {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${base})`; g.fillRect(0, 0, S, S);
  speck(g, rng, S, S, 3000, 150, 255, 0.04, 0.12, 4); speck(g, rng, S, S, 1200, 60, 140, 0.03, 0.08, 3);
  return tex(c);
}
/* oak floor, planks run along u; one tile = 2 m x 2 m */
export function floorTexture(seed = 8) {
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  const rows = 14, rh = S / rows;
  for (let r = 0; r < rows; r++) {
    let x = -rng() * 200;
    while (x < S) {
      const len = 180 + rng() * 200, k = 0.85 + rng() * 0.3;
      g.fillStyle = `rgb(${(168 * k) | 0},${(116 * k) | 0},${(72 * k) | 0})`; g.fillRect(x + 1, r * rh + 1, len - 2, rh - 2);
      for (let n = 0; n < 9; n++) { const gy = r * rh + 2 + rng() * (rh - 4); g.strokeStyle = `rgba(60,34,16,${0.07 + rng() * 0.14})`; g.lineWidth = 0.6 + rng(); g.beginPath(); g.moveTo(x, gy); for (let xx = 0; xx <= len; xx += 28) g.lineTo(x + xx, gy + (rng() - 0.5) * 1.6); g.stroke(); }
      g.fillStyle = 'rgba(30,16,8,0.55)'; g.fillRect(x, r * rh, 2, rh);
      x += len;
    }
    g.fillStyle = 'rgba(30,16,8,0.5)'; g.fillRect(0, r * rh, S, 2);
  }
  return tex(c);
}
export function ceilingTexture(seed = 9) {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  const rows = 8, rh = S / rows;
  for (let r = 0; r < rows; r++) {
    const k = 0.85 + rng() * 0.3; g.fillStyle = `rgb(${(112 * k) | 0},${(78 * k) | 0},${(52 * k) | 0})`; g.fillRect(0, r * rh, S, rh);
    for (let n = 0; n < 6; n++) { g.strokeStyle = `rgba(30,16,8,${0.08 + rng() * 0.12})`; g.lineWidth = 1; const y = r * rh + rng() * rh; g.beginPath(); g.moveTo(0, y); g.lineTo(S, y + (rng() - 0.5) * 3); g.stroke(); }
    g.fillStyle = 'rgba(20,10,4,0.6)'; g.fillRect(0, r * rh, S, 1.5);
  }
  return tex(c);
}
/* poured concrete with saw-cut joints every 1.5 m; one tile = 3 m x 3 m */
export function concreteTexture(seed = 12, tint = [170, 168, 160]) {
  const S = 512, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${tint})`; g.fillRect(0, 0, S, S);
  for (let i = 0; i < 30; i++) { const x = rng() * S, y = rng() * S, r = 20 + rng() * 60; g.fillStyle = `rgba(${rng() < 0.5 ? '120,118,110' : '200,198,190'},${0.05 + rng() * 0.08})`; g.beginPath(); g.ellipse(x, y, r, r * 0.7, rng() * 3, 0, TAU); g.fill(); }
  speck(g, rng, S, S, 6000, 90, 230, 0.05, 0.22, 2);
  g.fillStyle = 'rgba(40,40,38,0.55)'; for (const p of [0, S / 2]) { g.fillRect(p - 1, 0, 3, S); g.fillRect(0, p - 1, S, 3); }
  return tex(c);
}
export function leatherTexture(base = [128, 78, 44], seed = 14) {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${base})`; g.fillRect(0, 0, S, S); speck(g, rng, S, S, 4500, 0, 255, 0.04, 0.14, 2);
  g.strokeStyle = 'rgba(20,10,4,0.4)'; g.lineWidth = 2; for (let x = 0; x <= S; x += 64) { g.beginPath(); g.moveTo(x, 0); g.lineTo(x, S); g.stroke(); }
  return tex(c);
}
export function fabricTexture(base = [70, 98, 62], seed = 15) {
  const S = 128, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${base})`; g.fillRect(0, 0, S, S);
  for (let y = 0; y < S; y += 2) { g.fillStyle = `rgba(255,255,255,${0.03 + rng() * 0.05})`; g.fillRect(0, y, S, 1); }
  for (let x = 0; x < S; x += 2) { g.fillStyle = `rgba(0,0,0,${0.03 + rng() * 0.05})`; g.fillRect(x, 0, 1, S); }
  return tex(c);
}
export function standingSeamTexture() {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(21);
  g.fillStyle = '#2b2d31'; g.fillRect(0, 0, S, S);
  for (let x = 0; x < S; x += 32) { g.fillStyle = 'rgba(255,255,255,0.12)'; g.fillRect(x, 0, 3, S); g.fillStyle = 'rgba(0,0,0,0.35)'; g.fillRect(x + 3, 0, 3, S); }
  speck(g, rng, S, S, 800, 40, 120, 0.04, 0.1, 2);
  return tex(c);
}

/* the car park, ONE texture for the whole 34 x 14 m rectangle (not tiled): worn asphalt, stall lines, kerb stripe */
export function carParkTexture(w, d, stalls) {
  const PPM = 30, W = Math.round(w * PPM), H = Math.round(d * PPM), c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(31);
  g.fillStyle = '#3a3c40'; g.fillRect(0, 0, W, H);
  speck(g, rng, W, H, 22000, 30, 90, 0.18, 0.4, 3);
  for (let i = 0; i < 70; i++) { const x = rng() * W, y = rng() * H, r = 15 + rng() * 60; g.fillStyle = `rgba(${rng() < 0.5 ? '18,18,20' : '72,72,76'},${0.05 + rng() * 0.07})`; g.beginPath(); g.ellipse(x, y, r, r * 0.55, rng() * 3, 0, TAU); g.fill(); }
  for (let i = 0; i < 22; i++) { g.fillStyle = 'rgba(10,10,10,0.22)'; g.beginPath(); g.ellipse(rng() * W, rng() * H, 6 + rng() * 10, 4 + rng() * 6, rng() * 3, 0, TAU); g.fill(); }   // oil
  g.strokeStyle = 'rgba(15,15,16,0.5)'; g.lineWidth = 1; for (let i = 0; i < 10; i++) { let x = rng() * W, y = rng() * H; g.beginPath(); g.moveTo(x, y); for (let k = 0; k < 8; k++) { x += (rng() - 0.5) * 40; y += (rng() - 0.5) * 40; g.lineTo(x, y); } g.stroke(); }
  /* stall lines: [{ u0, u1 (fractions of width), v, depth (fraction of depth), n }] */
  g.strokeStyle = 'rgba(232,230,214,0.82)'; g.lineWidth = Math.max(3, 0.1 * PPM);
  stalls.forEach(s => {
    const v0 = s.v * H, v1 = (s.v + s.depth) * H;
    for (let i = 0; i <= s.n; i++) { const x = (s.u0 + (s.u1 - s.u0) * i / s.n) * W; g.beginPath(); g.moveTo(x, v0); g.lineTo(x, v1); g.stroke(); }
    g.beginPath(); g.moveTo(s.u0 * W, s.back ? v1 : v0); g.lineTo(s.u1 * W, s.back ? v1 : v0); g.stroke();
  });
  const t = tex(c, { repeat: false }); return t;
}

/* ---------------------------------------------------------------- logo + signage */
export function drawCup(g, cx, cy, s, col = '#1d1b1a', steam = true) {
  g.save(); g.translate(cx, cy); g.scale(s, s); g.fillStyle = col; g.strokeStyle = col; g.lineCap = 'round'; g.lineJoin = 'round';
  g.beginPath(); g.ellipse(0, 0.62, 0.78, 0.13, 0, 0, TAU); g.fill();                                  // saucer
  g.beginPath(); g.moveTo(-0.58, -0.08); g.lineTo(0.58, -0.08); g.quadraticCurveTo(0.56, 0.58, 0, 0.6); g.quadraticCurveTo(-0.56, 0.58, -0.58, -0.08); g.fill();   // body
  g.lineWidth = 0.13; g.beginPath(); g.moveTo(0.57, 0.04); g.bezierCurveTo(0.98, 0.0, 0.98, 0.4, 0.5, 0.42); g.stroke();   // handle
  g.globalCompositeOperation = 'destination-out'; g.fillStyle = 'rgba(0,0,0,1)'; g.beginPath(); g.ellipse(0, -0.08, 0.5, 0.075, 0, 0, TAU); g.fill();       // coffee surface opening
  g.globalCompositeOperation = 'source-over';
  if (steam) { g.lineWidth = 0.075; for (const dx of [-0.2, 0.2]) { g.beginPath(); g.moveTo(dx, -0.2); g.bezierCurveTo(dx - 0.2, -0.45, dx + 0.2, -0.65, dx, -0.95); g.stroke(); } }
  g.restore();
}
function text(g, str, x, y, font, size, color, align = 'center', base = 'alphabetic') {
  g.font = `${size}px ${font}`; g.fillStyle = color; g.textAlign = align; g.textBaseline = base; g.fillText(str, x, y);
}
function roughen(g, W, H, bg, rng, n = 900) {            // chalk dust: knock tiny specks out of the lettering
  g.fillStyle = bg; for (let i = 0; i < n; i++) g.fillRect(rng() * W, rng() * H, 1 + rng() * 2, 1 + rng() * 2);
}

/* big sign on the tower: dark script on cream brick */
export function towerSignTexture() {
  const W = 1536, H = 512, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(41);
  g.fillStyle = '#efe7d6'; g.fillRect(0, 0, W, H); speck(g, rng, W, H, 4000, 150, 250, 0.04, 0.12, 4);
  g.strokeStyle = 'rgba(60,45,30,0.5)'; g.lineWidth = 6; g.strokeRect(14, 14, W - 28, H - 28);
  text(g, 'The Daily Cup', W / 2, 330, SCRIPT, 250, '#241f1c');
  drawCup(g, W / 2, 432, 52, '#241f1c', false);
  return tex(c, { repeat: false });
}
/* wall sign on the side elevation (square) */
export function wallSignTexture() {
  const W = 512, H = 640, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(42);
  g.fillStyle = '#f1e9d8'; g.fillRect(0, 0, W, H); speck(g, rng, W, H, 3000, 150, 250, 0.04, 0.1, 4);
  text(g, 'The', W / 2, 190, SCRIPT, 170, '#241f1c'); text(g, 'Daily Cup', W / 2, 340, SCRIPT, 170, '#241f1c');
  drawCup(g, W / 2, 500, 70, '#241f1c', false);
  return tex(c, { repeat: false });
}
/* free-standing sign at the car park entrance, readable from the road */
export function monumentSignTexture() {
  const W = 1024, H = 640, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(43);
  g.fillStyle = '#26382f'; g.fillRect(0, 0, W, H); speck(g, rng, W, H, 5000, 40, 160, 0.03, 0.1, 3);
  g.strokeStyle = '#e8dcc0'; g.lineWidth = 8; g.strokeRect(24, 24, W - 48, H - 48);
  drawCup(g, W / 2, 168, 100, '#efe3c6', true);
  text(g, 'The Daily Cup', W / 2, 410, SCRIPT, 170, '#f3ead3');
  text(g, 'Good Coffee, Brighter Days', W / 2, 520, CHALK, 62, 'rgba(243,234,211,0.9)');
  text(g, '←  open daily  ·  7 am – 9 pm', W / 2, 590, CHALK, 40, 'rgba(243,234,211,0.7)');
  return tex(c, { repeat: false });
}
/* chalk menu board */
export function menuBoardTexture(title, items, seed = 51) {
  const W = 768, H = 640, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = '#1f2220'; g.fillRect(0, 0, W, H);
  for (let i = 0; i < 40; i++) { g.fillStyle = `rgba(255,255,255,${0.012 + rng() * 0.02})`; g.beginPath(); g.ellipse(rng() * W, rng() * H, 40 + rng() * 120, 14 + rng() * 40, rng() * 3, 0, TAU); g.fill(); }
  text(g, title, W / 2, 100, SERIF, 68, '#f1eee4');
  g.strokeStyle = 'rgba(241,238,228,0.8)'; g.lineWidth = 3; g.beginPath(); g.moveTo(W * 0.2, 126); g.lineTo(W * 0.8, 126); g.stroke();
  const y0 = 188, dy = (H - y0 - 38) / items.length;
  items.forEach(([n, p], i) => {
    const y = y0 + i * dy;
    text(g, n, 56, y, CHALK, 50, '#f1eee4', 'left'); text(g, p, W - 56, y, CHALK, 50, '#f1eee4', 'right');
    const wN = g.measureText ? (g.font = `50px ${CHALK}`, g.measureText(n).width) : 200; g.fillStyle = 'rgba(241,238,228,0.4)';
    for (let x = 56 + wN + 14; x < W - 56 - 92; x += 9) g.fillRect(x, y - 6, 2.4, 2.4);
  });
  roughen(g, W, H, '#1f2220', rng, 1400);
  return tex(c, { repeat: false });
}
/* green arched centre board: "The Daily Cup" with a cup, wooden arch frame; transparent outside the arch (use alphaTest) */
export function archBoardTexture() {
  const W = 704, H = 640, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(52);
  const path = (ins) => { g.beginPath(); const r = W / 2 - ins; g.moveTo(ins, H - ins); g.lineTo(ins, r + ins + 6); g.arc(W / 2, r + ins + 6, r, Math.PI, 0); g.lineTo(W - ins, H - ins); g.closePath(); };
  path(2); g.fillStyle = '#7a4f2d'; g.fill();
  path(34); g.fillStyle = '#2b4a3c'; g.fill();
  g.save(); path(34); g.clip(); for (let i = 0; i < 60; i++) { g.fillStyle = `rgba(255,255,255,${0.008 + rng() * 0.015})`; g.beginPath(); g.ellipse(rng() * W, rng() * H, 30 + rng() * 120, 10 + rng() * 40, rng() * 3, 0, TAU); g.fill(); } g.restore();
  drawCup(g, W / 2, 168, 70, '#f0e6cd', true);
  text(g, 'The', W / 2, 330, SCRIPT, 120, '#f6efdc'); text(g, 'Daily Cup', W / 2, 465, SCRIPT, 150, '#f6efdc');
  g.strokeStyle = 'rgba(246,239,220,0.55)'; g.lineWidth = 3; g.beginPath(); g.moveTo(W * 0.28, 520); g.lineTo(W * 0.72, 520); g.stroke();
  text(g, 'FRESH · LOCAL · DAILY', W / 2, 570, SERIF, 30, 'rgba(246,239,220,0.8)');
  return tex(c, { repeat: false });
}
/* "Good Coffee Brighter Days" chalkboard with a heart */
export function chalkQuoteTexture() {
  const W = 512, H = 640, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(53);
  g.fillStyle = '#1f2220'; g.fillRect(0, 0, W, H);
  g.strokeStyle = '#7a4f2d'; g.lineWidth = 26; g.strokeRect(13, 13, W - 26, H - 26);
  ['Good', 'Coffee', 'Brighter', 'Days'].forEach((w, i) => text(g, w, W / 2, 150 + i * 120, CHALK, 118, '#f1eee4'));
  g.strokeStyle = '#f1eee4'; g.lineWidth = 7; g.lineCap = 'round'; g.beginPath(); g.moveTo(W - 120, 560); g.bezierCurveTo(W - 150, 520, W - 190, 548, W - 150, 585); g.bezierCurveTo(W - 120, 610, W - 90, 585, W - 90, 560); g.stroke();
  roughen(g, W, H, '#1f2220', rng, 900);
  return tex(c, { repeat: false });
}
/* A-frame chalk sign outside (with a heart) — same drawing, a touch smaller frame */
export const aFrameTexture = chalkQuoteTexture;

/* neon sign: glowing orange script on a dark green panel */
export function neonTexture() {
  const W = 768, H = 640, c = cv(W, H), g = c.getContext('2d');
  g.clearRect(0, 0, W, H);
  const words = ['Good', 'Coffee', 'Brighter', 'Days'];
  [[28, 0.35, '#ff6a2a'], [12, 0.55, '#ff8f4a'], [0, 1, '#ffe9c4']].forEach(([blur, a, col]) => {
    g.save(); g.shadowColor = '#ff7a30'; g.shadowBlur = blur; g.globalAlpha = a;
    words.forEach((w, i) => text(g, w, 60 + i * 26, 130 + i * 128, SCRIPT, i === 1 ? 190 : 160, col, 'left'));
    g.restore();
  });
  g.strokeStyle = '#ffe9c4'; g.shadowColor = '#ff7a30'; g.shadowBlur = 16; g.lineWidth = 9; g.lineCap = 'round';
  g.beginPath(); g.moveTo(650, 575); g.bezierCurveTo(620, 530, 570, 560, 612, 598); g.bezierCurveTo(645, 625, 680, 598, 680, 570); g.stroke();
  return tex(c, { repeat: false });
}
/* big black cup decal on the brick wall */
export function cupDecalTexture() {
  const S = 512, c = cv(S, S), g = c.getContext('2d'); g.clearRect(0, 0, S, S);
  drawCup(g, S / 2, S * 0.56, 190, '#17120f', true); return tex(c, { repeat: false });
}
export function plaqueTexture(label) {
  const W = 256, H = 128, c = cv(W, H), g = c.getContext('2d');
  g.fillStyle = '#2b2d31'; g.fillRect(0, 0, W, H); g.strokeStyle = '#d9d2c0'; g.lineWidth = 4; g.strokeRect(6, 6, W - 12, H - 12);
  text(g, label, W / 2, 80, SERIF, 46, '#efe7d6'); return tex(c, { repeat: false });
}
export function openSignTexture() {
  const W = 256, H = 128, c = cv(W, H), g = c.getContext('2d'); g.fillStyle = '#16181a'; g.fillRect(0, 0, W, H);
  g.strokeStyle = '#ff5a3c'; g.lineWidth = 5; g.shadowColor = '#ff3a1c'; g.shadowBlur = 14; g.strokeRect(10, 10, W - 20, H - 20);
  text(g, 'OPEN', W / 2, 88, SERIF, 70, '#ff7a5c'); return tex(c, { repeat: false });
}
/* framed black-and-white photographs (3 little landscapes) */
export function photoTexture(kind = 0) {
  const W = 256, H = 320, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(60 + kind);
  const sky = g.createLinearGradient(0, 0, 0, H * 0.7); sky.addColorStop(0, '#d9d9d6'); sky.addColorStop(1, '#f4f4f1'); g.fillStyle = sky; g.fillRect(0, 0, W, H);
  if (kind === 0) {                                                       // city skyline
    g.fillStyle = '#4a4a4a'; for (let x = 0; x < W; x += 18) { const h = 60 + rng() * 120; g.fillRect(x, H * 0.72 - h, 16, h); }
    g.fillStyle = '#222'; for (let x = 8; x < W; x += 26) { const h = 40 + rng() * 80; g.fillRect(x, H * 0.8 - h, 20, h); }
    g.fillStyle = '#6a6a6a'; g.fillRect(0, H * 0.8, W, H * 0.2);
  } else if (kind === 1) {                                                // tree-lined road
    g.fillStyle = '#8c8c8a'; g.beginPath(); g.moveTo(W * 0.42, H * 0.55); g.lineTo(W * 0.58, H * 0.55); g.lineTo(W * 0.95, H); g.lineTo(W * 0.05, H); g.fill();
    for (const s of [-1, 1]) for (let i = 0; i < 6; i++) { const t = i / 6, x = W / 2 + s * (W * (0.1 + 0.35 * t * t * 2.2)), y = H * (0.55 + 0.4 * t * t), r = 8 + 40 * t; g.fillStyle = `rgba(30,30,30,${0.8})`; g.beginPath(); g.arc(x, y - r * 1.4, r, 0, TAU); g.fill(); g.fillRect(x - r * 0.12, y - r * 1.2, r * 0.24, r * 1.3); }
  } else {                                                                // mountains + lake
    g.fillStyle = '#6b6b69'; g.beginPath(); g.moveTo(0, H * 0.62); for (let x = 0; x <= W; x += 16) g.lineTo(x, H * 0.62 - 20 - Math.abs(Math.sin(x * 0.03 + 1) * 90) - rng() * 14); g.lineTo(W, H * 0.62); g.fill();
    g.fillStyle = '#9d9d9a'; g.fillRect(0, H * 0.62, W, H * 0.38);
    g.fillStyle = 'rgba(40,40,40,0.35)'; for (let i = 0; i < 10; i++) g.fillRect(rng() * W, H * 0.64 + i * 12, 40 + rng() * 80, 2);
  }
  speck(g, rng, W, H, 1500, 0, 255, 0.03, 0.09, 2);
  return tex(c, { repeat: false });
}
/* bag-of-beans label for the shelves */
export function bagTexture(seed = 70) {
  const W = 128, H = 192, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(seed);
  const cols = ['#2f5e45', '#e8e0cd', '#3a3a3a', '#8a5a36']; const bg = cols[seed % 4]; g.fillStyle = bg; g.fillRect(0, 0, W, H);
  g.fillStyle = bg === '#e8e0cd' ? '#2f2a26' : '#efe7d4'; g.fillRect(14, 54, W - 28, 76);
  drawCup(g, W / 2, 92, 22, bg === '#e8e0cd' ? '#efe7d4' : '#2f2a26', false);
  speck(g, rng, W, H, 300, 0, 255, 0.03, 0.08, 2); return tex(c, { repeat: false });
}
export const MENU = {
  coffee: [['Espresso', '3.00'], ['Americano', '3.50'], ['Latte', '4.50'], ['Cappuccino', '4.50'], ['Mocha', '4.50'], ['Cold Brew', '4.00'], ['Nitro Cold Brew', '4.50']],
  tea: [['Chai Latte', '4.50'], ['Matcha Latte', '5.00'], ['Hot Tea', '3.00'], ['Iced Tea', '3.50'], ['Smoothies', '5.00'], ['Italian Soda', '4.00'], ['Hot Chocolate', '4.00']]
};
