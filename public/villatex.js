/* ==========================================================================
   villatex.js — procedural textures for the Villa (all painted on <canvas> at start-up, no image files):
   white lime plaster, rubble stone cladding (+ bump), large-format travertine, oak planks, walnut veneer, Carrara marble,
   a clipped-lawn texture with mowing stripes, dense leaf foliage (hedges / topiary), gravel, woven rug / fabric, book spines,
   abstract canvases, and the light textures (soft glow, vertical wall-wash, light pool, ring).
   Every texture records its size in metres in userData.tile (the Mesher divides world coordinates by it).
   ========================================================================== */
/* global THREE */
import { mulberry32, TAU } from './config.js';

const cv = (w, h = w) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
function wrap(c, { tile = 1, srgb = true, repeat = true, aniso = 8 } = {}) {
  const t = new THREE.CanvasTexture(c);
  if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping; else t.wrapS = t.wrapT = THREE.ClampToEdgeWrapping;
  t.anisotropy = aniso; if (srgb) t.encoding = THREE.sRGBEncoding; t.userData = { tile };
  return t;
}
const rgb = (r, g, b, a = 1) => `rgba(${r | 0},${g | 0},${b | 0},${a})`;
const clamp255 = v => Math.max(0, Math.min(255, v));
/* seamless value noise written straight into image data (cheap, tileable) */
function noiseField(S, cell, seed) {
  const r = mulberry32(seed), n = Math.ceil(S / cell), g = []; for (let i = 0; i < n * n; i++) g.push(r());
  const at = (x, y) => g[((y % n + n) % n) * n + ((x % n + n) % n)];
  return (x, y) => {
    const fx = x / cell, fy = y / cell, ix = Math.floor(fx), iy = Math.floor(fy); let tx = fx - ix, ty = fy - iy;
    tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty);
    return (at(ix, iy) * (1 - tx) + at(ix + 1, iy) * tx) * (1 - ty) + (at(ix, iy + 1) * (1 - tx) + at(ix + 1, iy + 1) * tx) * ty;
  };
}
function paintNoise(g, S, base, amp, cells, seed, tint = [1, 1, 1]) {
  const img = g.getImageData(0, 0, S, S), d = img.data, fs = cells.map((c, i) => noiseField(S, c, seed + i * 17));
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    let v = 0, w = 0; fs.forEach((f, i) => { const k = 1 / (i + 1); v += (f(x, y) - 0.5) * k; w += k; });
    v = v / w * amp; const o = (y * S + x) * 4;
    d[o] = clamp255(d[o] + v * tint[0]); d[o + 1] = clamp255(d[o + 1] + v * tint[1]); d[o + 2] = clamp255(d[o + 2] + v * tint[2]);
  }
  g.putImageData(img, 0, 0);
}

/* ---------- white lime plaster ---------- */
export function plaster(tile = 3, base = [236, 233, 226]) {
  const S = 512, c = cv(S), g = c.getContext('2d'); g.fillStyle = rgb(...base); g.fillRect(0, 0, S, S);
  paintNoise(g, S, 0, 16, [64, 24, 9], 11);
  const r = mulberry32(5); for (let i = 0; i < 2600; i++) { const v = r() < 0.5 ? 0 : 255; g.fillStyle = rgb(v, v, v, 0.028 + r() * 0.03); g.fillRect(r() * S, r() * S, 1 + r() * 2, 1 + r() * 2); }
  return wrap(c, { tile });
}
export function plasterBump(tile = 3) {
  const S = 256, c = cv(S), g = c.getContext('2d'); g.fillStyle = '#808080'; g.fillRect(0, 0, S, S);
  paintNoise(g, S, 0, 34, [128, 64, 24], 21); return wrap(c, { tile, srgb: false });
}

/* ---------- rubble stone cladding: returns { map, bump } ---------- */
export function stone(tile = 2.0) {
  const S = 1024, c = cv(S), b = cv(S), g = c.getContext('2d'), gb = b.getContext('2d'), r = mulberry32(77);
  g.fillStyle = '#3b352d'; g.fillRect(0, 0, S, S); gb.fillStyle = '#101010'; gb.fillRect(0, 0, S, S);
  const pal = [[150, 134, 108], [128, 112, 90], [168, 150, 120], [112, 100, 84], [140, 126, 104], [96, 90, 80], [176, 158, 128], [122, 108, 88], [158, 140, 112], [104, 94, 84]];
  const rows = []; let y = 0; while (y < S) { const h = 56 + r() * 62; rows.push([y, Math.min(h, S - y)]); y += h; }
  rows.forEach(([y0, h]) => {
    let x = -r() * 120; while (x < S) {
      const w = 80 + r() * 130, jit = () => (r() - 0.5) * 7, k = 3.5;
      const pts = [[x + k + jit(), y0 + k + jit()], [x + w * 0.5 + jit() * 2, y0 + k - 1 + jit()], [x + w - k + jit(), y0 + k + jit()], [x + w - k + jit(), y0 + h - k + jit()], [x + w * 0.5 + jit() * 2, y0 + h - k + 1 + jit()], [x + k + jit(), y0 + h - k + jit()]];
      const base = pal[(r() * pal.length) | 0], sh = 0.74 + r() * 0.3;
      for (const off of [0, -S, S]) {
        if (x + off > S || x + off + w < 0) continue;
        const path = () => { g.beginPath(); pts.forEach((p, i) => { i ? g.lineTo(p[0] + off, p[1]) : g.moveTo(p[0] + off, p[1]); }); g.closePath(); };
        path(); const gr = g.createLinearGradient(0, y0, 0, y0 + h); gr.addColorStop(0, rgb(base[0] * sh * 1.14, base[1] * sh * 1.14, base[2] * sh * 1.14)); gr.addColorStop(0.6, rgb(base[0] * sh, base[1] * sh, base[2] * sh)); gr.addColorStop(1, rgb(base[0] * sh * 0.74, base[1] * sh * 0.74, base[2] * sh * 0.74)); g.fillStyle = gr; g.fill();
        for (let i = 0; i < 28; i++) { g.fillStyle = rgb(r() < 0.5 ? 255 : 0, r() < 0.5 ? 255 : 0, 0, 0.03 + r() * 0.05); g.fillRect(x + off + r() * w, y0 + r() * h, 2 + r() * 8, 1 + r() * 4); }
        path(); gb.save(); gb.clip(); const gg = gb.createRadialGradient(x + w / 2 + off, y0 + h / 2, 2, x + w / 2 + off, y0 + h / 2, w * 0.62); const hh = 150 + r() * 70; gg.addColorStop(0, rgb(hh, hh, hh)); gg.addColorStop(1, rgb(hh * 0.45, hh * 0.45, hh * 0.45)); gb.fillStyle = gg; gb.fillRect(x + off - 4, y0 - 4, w + 8, h + 8); gb.restore();
      }
      x += w;
    }
  });
  paintNoise(g, S, 0, 22, [48, 18, 7], 31, [1, 0.97, 0.9]);
  return { map: wrap(c, { tile }), bump: wrap(b, { tile, srgb: false }) };
}

/* ---------- large-format travertine: slabs 1.2 x 0.6 m with thin joints; the texture is 2.4 m square ---------- */
export function travertine(tile = 2.4, tone = [214, 200, 178]) {
  const S = 1024, c = cv(S), g = c.getContext('2d'), r = mulberry32(131), sw = S / 2, sh = S / 4;
  g.fillStyle = rgb(120, 112, 98); g.fillRect(0, 0, S, S);
  for (let j = 0; j < 4; j++) for (let i = 0; i < 2; i++) {
    const x = i * sw + (j % 2 ? sw / 2 : 0), y = j * sh, v = 0.92 + r() * 0.14;
    for (const off of [0, -S]) {
      if (x + off > S) continue;
      g.save(); g.beginPath(); g.rect(x + off + 3, y + 3, sw - 6, sh - 6); g.clip();
      g.fillStyle = rgb(tone[0] * v, tone[1] * v, tone[2] * v); g.fillRect(x + off, y, sw, sh);
      for (let k = 0; k < 16; k++) {                                      // long horizontal travertine veining
        const yy = y + r() * sh, th = 0.6 + r() * 2.6; g.strokeStyle = rgb(150 + r() * 30, 132 + r() * 30, 104 + r() * 24, 0.16 + r() * 0.2); g.lineWidth = th; g.beginPath(); g.moveTo(x + off, yy);
        for (let q = 1; q <= 6; q++) g.lineTo(x + off + q * sw / 6, yy + (r() - 0.5) * 7); g.stroke();
      }
      for (let k = 0; k < 90; k++) { g.fillStyle = rgb(110, 92, 70, 0.1 + r() * 0.16); g.beginPath(); g.ellipse(x + off + r() * sw, y + r() * sh, 1 + r() * 4, 0.6 + r() * 1.4, 0, 0, TAU); g.fill(); }
      g.restore();
    }
  }
  paintNoise(g, S, 0, 12, [40, 14], 41);
  return wrap(c, { tile });
}

/* ---------- oak planks (first floor) ---------- */
export function oak(tile = 2.0) {
  const S = 1024, c = cv(S), g = c.getContext('2d'), r = mulberry32(201), pw = S / 10;
  for (let p = 0; p < 10; p++) {
    let y = -r() * 300;
    while (y < S) {
      const L = 360 + r() * 380, v = 0.9 + r() * 0.2, br = [206, 170, 124];
      g.fillStyle = rgb(br[0] * v, br[1] * v, br[2] * v); g.fillRect(p * pw + 1.5, y + 1.5, pw - 3, L - 3);
      for (let k = 0; k < 26; k++) { g.strokeStyle = rgb(120, 82, 44, 0.05 + r() * 0.09); g.lineWidth = 0.6 + r() * 1.5; const x0 = p * pw + 3 + r() * (pw - 6); g.beginPath(); g.moveTo(x0, y); g.bezierCurveTo(x0 + (r() - 0.5) * 6, y + L * 0.3, x0 + (r() - 0.5) * 6, y + L * 0.7, x0 + (r() - 0.5) * 4, y + L); g.stroke(); }
      y += L;
    }
  }
  paintNoise(g, S, 0, 10, [40, 15], 51);
  return wrap(c, { tile });
}
/* ---------- walnut veneer: vertical grain (plinth, cabinetry, doors) ---------- */
export function walnut(tile = 1.2, dark = false) {
  const S = 512, c = cv(S), g = c.getContext('2d'), r = mulberry32(211), k = dark ? 0.7 : 1;
  g.fillStyle = rgb(92 * k, 58 * k, 36 * k); g.fillRect(0, 0, S, S);
  for (let i = 0; i < 160; i++) { const x = r() * S, w = 0.8 + r() * 3.6, a = 0.07 + r() * 0.16; g.strokeStyle = r() < 0.5 ? rgb(40, 22, 10, a) : rgb(150 * k, 100 * k, 62 * k, a); g.lineWidth = w; g.beginPath(); g.moveTo(x, 0); g.bezierCurveTo(x + (r() - 0.5) * 24, S * 0.3, x + (r() - 0.5) * 24, S * 0.7, x + (r() - 0.5) * 12, S); g.stroke(); }
  paintNoise(g, S, 0, 12, [30, 10], 61);
  return wrap(c, { tile });
}
/* ---------- white marble with grey veins (bathrooms) ---------- */
export function marble(tile = 2.4) {
  const S = 1024, c = cv(S), g = c.getContext('2d'), r = mulberry32(301);
  g.fillStyle = rgb(240, 240, 238); g.fillRect(0, 0, S, S); paintNoise(g, S, 0, 14, [128, 48, 16], 71);
  for (let i = 0; i < 16; i++) {
    let x = r() * S, y = r() * S, a = r() * TAU; g.strokeStyle = rgb(110 + r() * 40, 118 + r() * 40, 126 + r() * 40, 0.16 + r() * 0.22); g.lineWidth = 0.6 + r() * 2.2; g.beginPath(); g.moveTo(x, y);
    for (let s = 0; s < 36; s++) { a += (r() - 0.5) * 0.7; x += Math.cos(a) * 24; y += Math.sin(a) * 24; g.lineTo(x, y); } g.stroke();
  }
  g.strokeStyle = rgb(120, 126, 134, 0.18); g.lineWidth = 3; g.strokeRect(0, 0, S, S); g.strokeRect(S / 2, 0, 0, S); g.strokeRect(0, S / 2, S, 0);
  return wrap(c, { tile });
}

/* ---------- clipped lawn with mowing stripes (tile = 6 m, stripes 1.5 m wide) ---------- */
export function lawn(tile = 6) {
  const S = 1024, c = cv(S), g = c.getContext('2d'), r = mulberry32(401);
  const bands = 4; for (let i = 0; i < bands; i++) { g.fillStyle = i % 2 ? rgb(70, 124, 52) : rgb(80, 138, 58); g.fillRect(0, i * S / bands, S, S / bands); }
  paintNoise(g, S, 0, 30, [64, 24, 10, 4], 81, [0.8, 1, 0.6]);
  for (let i = 0; i < 26000; i++) { const x = r() * S, y = r() * S, l = 3 + r() * 6, a = -Math.PI / 2 + (r() - 0.5) * 0.9; g.strokeStyle = r() < 0.5 ? rgb(40 + r() * 30, 90 + r() * 40, 30 + r() * 20, 0.35) : rgb(120 + r() * 50, 170 + r() * 40, 70 + r() * 30, 0.3); g.lineWidth = 1; g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a) * l, y + Math.sin(a) * l); g.stroke(); }
  return wrap(c, { tile });
}
/* ---------- dense small-leaf foliage (hedges, topiary, shrubs); alpha-less, shaded to read as leaves ---------- */
export function foliage(tile = 1.0, hue = [52, 104, 44]) {
  const S = 512, c = cv(S), g = c.getContext('2d'), r = mulberry32(501);
  g.fillStyle = rgb(hue[0] * 0.35, hue[1] * 0.35, hue[2] * 0.35); g.fillRect(0, 0, S, S);
  for (let i = 0; i < 4200; i++) {
    const x = r() * S, y = r() * S, w = 5 + r() * 9, h = 2.4 + r() * 4, a = r() * TAU, v = 0.55 + r() * 0.85;
    for (const ox of [0, -S, S]) for (const oy of [0, -S, S]) {
      const X = x + ox, Y = y + oy; if (X < -12 || X > S + 12 || Y < -12 || Y > S + 12) continue;
      g.fillStyle = rgb(hue[0] * v, hue[1] * v * (0.9 + r() * 0.25), hue[2] * v); g.beginPath(); g.ellipse(X, Y, w, h, a, 0, TAU); g.fill();
      g.strokeStyle = rgb(0, 0, 0, 0.12); g.lineWidth = 0.7; g.beginPath(); g.moveTo(X - Math.cos(a) * w, Y - Math.sin(a) * w); g.lineTo(X + Math.cos(a) * w, Y + Math.sin(a) * w); g.stroke();
    }
  }
  return wrap(c, { tile });
}
export function foliageBump(tile = 1.0) {
  const S = 256, c = cv(S), g = c.getContext('2d'), r = mulberry32(502); g.fillStyle = '#404040'; g.fillRect(0, 0, S, S);
  for (let i = 0; i < 1900; i++) { const v = 90 + r() * 150; g.fillStyle = rgb(v, v, v); g.beginPath(); g.ellipse(r() * S, r() * S, 3 + r() * 5, 1.4 + r() * 2.4, r() * TAU, 0, TAU); g.fill(); }
  return wrap(c, { tile, srgb: false });
}
/* ---------- warm gravel / pebbles for the courtyard and the planting beds ---------- */
export function gravel(tile = 1.6) {
  const S = 512, c = cv(S), g = c.getContext('2d'), r = mulberry32(601); g.fillStyle = rgb(150, 138, 120); g.fillRect(0, 0, S, S);
  for (let i = 0; i < 2600; i++) { const v = 0.6 + r() * 0.7, rr = 2 + r() * 5; g.fillStyle = rgb(176 * v, 164 * v, 144 * v); g.beginPath(); g.ellipse(r() * S, r() * S, rr, rr * (0.6 + r() * 0.3), r() * TAU, 0, TAU); g.fill(); g.fillStyle = rgb(0, 0, 0, 0.18); g.beginPath(); g.ellipse(r() * 0 + 0, 0, 0, 0, 0, 0, TAU); }
  paintNoise(g, S, 0, 20, [16, 6], 91); return wrap(c, { tile });
}
/* ---------- woven fabric / wool rug ---------- */
export function fabric(tile = 0.5, base = [200, 192, 178]) {
  const S = 256, c = cv(S), g = c.getContext('2d'), r = mulberry32(701); g.fillStyle = rgb(...base); g.fillRect(0, 0, S, S);
  for (let y = 0; y < S; y += 3) { g.fillStyle = rgb(0, 0, 0, 0.06 + r() * 0.05); g.fillRect(0, y, S, 1); } for (let x = 0; x < S; x += 3) { g.fillStyle = rgb(255, 255, 255, 0.05 + r() * 0.04); g.fillRect(x, 0, 1, S); }
  paintNoise(g, S, 0, 18, [16, 5], 101); return wrap(c, { tile });
}
export function rug(tile = 4) {
  const S = 512, c = cv(S), g = c.getContext('2d'), r = mulberry32(801); g.fillStyle = rgb(206, 198, 184); g.fillRect(0, 0, S, S);
  g.strokeStyle = rgb(150, 140, 124, 0.9); g.lineWidth = 10; g.strokeRect(26, 26, S - 52, S - 52);
  for (let i = 0; i < 6; i++) { g.strokeStyle = rgb(176 + r() * 20, 166 + r() * 20, 150 + r() * 14, 0.7); g.lineWidth = 3 + r() * 4; g.beginPath(); g.ellipse(S / 2 + (r() - 0.5) * 50, S / 2 + (r() - 0.5) * 50, 70 + i * 28, 46 + i * 20, r() * 0.6, 0, TAU); g.stroke(); }
  for (let y = 0; y < S; y += 2) { g.fillStyle = rgb(0, 0, 0, 0.05); g.fillRect(0, y, S, 1); }
  paintNoise(g, S, 0, 16, [20, 7], 111); return wrap(c, { tile, repeat: false });
}
/* ---------- book spines (shelves) ---------- */
export function books(tile = 1.0) {
  const S = 512, c = cv(S), g = c.getContext('2d'), r = mulberry32(901); g.fillStyle = '#1d1712'; g.fillRect(0, 0, S, S);
  const cols = [[120, 36, 32], [30, 62, 88], [196, 168, 98], [58, 92, 70], [210, 204, 190], [84, 54, 36], [38, 38, 46], [150, 96, 52], [176, 70, 52], [90, 110, 130]];
  const rowsN = 4, rh = S / rowsN;
  for (let j = 0; j < rowsN; j++) {
    let x = 4; while (x < S - 6) {
      const w = 9 + r() * 15, h = rh * (0.62 + r() * 0.34), col = cols[(r() * cols.length) | 0], v = 0.8 + r() * 0.4, lean = r() < 0.04 ? 0.18 : 0;
      g.save(); g.translate(x + w / 2, (j + 1) * rh - 3); g.rotate(lean); g.fillStyle = rgb(col[0] * v, col[1] * v, col[2] * v); g.fillRect(-w / 2, -h, w, h);
      g.fillStyle = rgb(255, 255, 255, 0.14); g.fillRect(-w / 2, -h, 2, h); g.fillStyle = rgb(0, 0, 0, 0.3); g.fillRect(w / 2 - 2, -h, 2, h);
      g.fillStyle = rgb(230, 210, 150, 0.7); g.fillRect(-w / 2 + 2, -h + 6, w - 4, 2); if (r() < 0.6) g.fillRect(-w / 2 + 2, -h + 12 + r() * 10, w - 4, 1.4); g.restore();
      x += w + (r() < 0.12 ? 7 : 0.6);
    }
    g.fillStyle = '#3a2a1c'; g.fillRect(0, (j + 1) * rh - 3, S, 3);
  }
  return wrap(c, { tile });
}
/* ---------- abstract paintings (three variants, 256 px each) ---------- */
export function painting(kind) {
  const S = 256, c = cv(S), g = c.getContext('2d'), r = mulberry32(1000 + kind * 7);
  const P = [[['#e9e1d2'], ['#1d3b5a', '#c46d3b', '#2a2a2e', '#d9a441']], [['#d9dfdf'], ['#2d4a4a', '#8fb3a4', '#e7e0cf', '#b24a3d']], [['#14232f'], ['#e8b04a', '#e7e0cf', '#7ba4b8', '#c85a46']]][kind % 3];
  g.fillStyle = P[0][0]; g.fillRect(0, 0, S, S);
  if (kind % 3 === 0) { for (let i = 0; i < 7; i++) { g.fillStyle = P[1][i % 4]; g.beginPath(); g.ellipse(40 + r() * 176, 40 + r() * 176, 14 + r() * 70, 10 + r() * 50, r() * 3, 0, TAU); g.globalAlpha = 0.88; g.fill(); } g.globalAlpha = 1; g.strokeStyle = '#1a1a1c'; g.lineWidth = 4; g.beginPath(); g.moveTo(20, 200 - r() * 40); g.bezierCurveTo(80, 40, 160, 240, 236, 70); g.stroke(); }
  else if (kind % 3 === 1) { for (let i = 0; i < 9; i++) { g.fillStyle = P[1][i % 4]; g.fillRect(r() * 190, r() * 190, 20 + r() * 80, 12 + r() * 90); } g.strokeStyle = '#111'; g.lineWidth = 3; for (let i = 0; i < 4; i++) { g.beginPath(); g.moveTo(r() * S, 0); g.lineTo(r() * S, S); g.stroke(); } }
  else { const gr = g.createRadialGradient(128, 150, 6, 128, 150, 130); gr.addColorStop(0, '#f1c964'); gr.addColorStop(0.5, '#d9803c'); gr.addColorStop(1, '#14232f'); g.fillStyle = gr; g.beginPath(); g.arc(128, 150, 96, 0, TAU); g.fill(); g.fillStyle = '#0d1a24'; g.fillRect(0, 168, S, 90); for (let i = 0; i < 24; i++) { g.fillStyle = rgb(240, 200, 110, 0.5); g.fillRect(48 + r() * 160, 172 + r() * 60, 10 + r() * 30, 1.6); } }
  g.strokeStyle = '#d6cdb8'; g.lineWidth = 8; g.strokeRect(4, 4, S - 8, S - 8);
  return wrap(c, { tile: 1, repeat: false });
}
/* ---------- soft round glow (sprites), vertical wall-wash, soft floor pool, thin ring ---------- */
export function glow() {
  const S = 128, c = cv(S), g = c.getContext('2d'), gr = g.createRadialGradient(S / 2, S / 2, 0, S / 2, S / 2, S / 2);
  gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.18, 'rgba(255,255,255,0.55)'); gr.addColorStop(0.5, 'rgba(255,255,255,0.14)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = gr; g.fillRect(0, 0, S, S); return wrap(c, { srgb: false, repeat: false });
}
/* a scallop of light thrown on a wall from a fixture above it: bright at the top, fading down (u: soft edges) */
export function wash() {
  const W = 128, H = 256, c = cv(W, H), g = c.getContext('2d'); const img = g.createImageData(W, H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const u = (x / (W - 1)) * 2 - 1, v = y / (H - 1), spread = 0.18 + 0.82 * v, a = Math.max(0, 1 - Math.pow(Math.abs(u) / spread, 2)) * Math.pow(1 - v, 1.5);
    const o = (y * W + x) * 4; img.data[o] = img.data[o + 1] = img.data[o + 2] = 255; img.data[o + 3] = Math.max(0, Math.min(255, a * 255));
  }
  g.putImageData(img, 0, 0); return wrap(c, { srgb: false, repeat: false });
}
export function pool() {
  const S = 128, c = cv(S), g = c.getContext('2d'), gr = g.createRadialGradient(S / 2, S / 2, 0, S / 2, S / 2, S / 2);
  gr.addColorStop(0, 'rgba(255,255,255,0.95)'); gr.addColorStop(0.35, 'rgba(255,255,255,0.45)'); gr.addColorStop(0.75, 'rgba(255,255,255,0.08)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = gr; g.fillRect(0, 0, S, S); return wrap(c, { srgb: false, repeat: false });
}
export function star() {
  const S = 128, c = cv(S), g = c.getContext('2d'); g.translate(S / 2, S / 2);
  const gr = g.createRadialGradient(0, 0, 0, 0, 0, S / 2); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.2, 'rgba(255,255,255,0.4)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(-S / 2, -S / 2, S, S);
  g.globalCompositeOperation = 'lighter'; for (const a of [0, Math.PI / 2]) { g.save(); g.rotate(a); const l = g.createLinearGradient(-S / 2, 0, S / 2, 0); l.addColorStop(0, 'rgba(255,255,255,0)'); l.addColorStop(0.5, 'rgba(255,255,255,0.7)'); l.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = l; g.fillRect(-S / 2, -1.5, S, 3); g.restore(); }
  return wrap(c, { srgb: false, repeat: false });
}
