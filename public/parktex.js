/* ==========================================================================
   parktex.js — small procedural canvas textures for the park (no image files needed):
   wood planks, flagstone path, boulders, the entrance sign, lily pads, reeds.
   ========================================================================== */
/* global THREE */
import { mulberry32, TAU } from './config.js';

const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
function tex(c, { srgb = true, repeat = [1, 1], aniso = 4 } = {}) {
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(repeat[0], repeat[1]); t.anisotropy = aniso;
  if (srgb) t.encoding = THREE.sRGBEncoding;
  return t;
}

export function woodTexture(seed = 3, base = [122, 84, 54]) {
  const c = cv(256, 256), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = `rgb(${base})`; g.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 4; i++) {                                   // four boards
    const y = i * 64, k = 0.82 + rng() * 0.3;
    g.fillStyle = `rgb(${base.map(v => Math.min(255, v * k) | 0)})`; g.fillRect(0, y, 256, 62);
    for (let n = 0; n < 26; n++) {                                 // grain
      const gy = y + 2 + rng() * 58; g.strokeStyle = `rgba(40,24,12,${0.08 + rng() * 0.16})`; g.lineWidth = 0.6 + rng() * 1.2;
      g.beginPath(); g.moveTo(0, gy); for (let x = 0; x <= 256; x += 32) g.lineTo(x, gy + Math.sin(x * 0.03 + n) * 1.8 + (rng() - 0.5) * 1.2); g.stroke();
    }
    g.fillStyle = 'rgba(20,12,6,0.65)'; g.fillRect(0, y + 62, 256, 2);   // gap between boards
  }
  return tex(c);
}

export function stoneTexture(seed = 9) {
  const S = 256, c = cv(S, S), g = c.getContext('2d'), rng = mulberry32(seed);
  const pts = []; for (let i = 0; i < 26; i++) pts.push({ x: rng() * S, y: rng() * S, k: rng() });
  const img = g.createImageData(S, S), pal = [[186, 170, 142], [160, 148, 128], [198, 184, 156], [140, 132, 120], [172, 150, 120]];
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    let d1 = 1e9, d2 = 1e9, b = null;
    for (const p of pts) {                                       // tile-wrapped distance (so the texture repeats seamlessly)
      let dx = Math.abs(x - p.x), dy = Math.abs(y - p.y); if (dx > S / 2) dx = S - dx; if (dy > S / 2) dy = S - dy;
      const d = Math.sqrt(dx * dx + dy * dy);
      if (d < d1) { d2 = d1; d1 = d; b = p; } else if (d < d2) d2 = d;
    }
    const col = pal[(b.k * pal.length) | 0], edge = d2 - d1, n = (Math.sin(x * 0.9 + y * 1.3) + Math.sin(x * 2.3 - y * 1.7)) * 3;
    const m = edge < 2.4 ? 0.34 + edge * 0.1 : 1 - Math.max(0, 5 - edge) * 0.02;
    const i = (y * S + x) * 4;
    img.data[i] = Math.min(255, (col[0] + n) * m); img.data[i + 1] = Math.min(255, (col[1] + n) * m); img.data[i + 2] = Math.min(255, (col[2] + n) * m); img.data[i + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  return tex(c);
}

export function rockTexture(seed = 21) {
  const c = cv(128, 128), g = c.getContext('2d'), rng = mulberry32(seed);
  g.fillStyle = '#8b8a82'; g.fillRect(0, 0, 128, 128);
  for (let i = 0; i < 700; i++) { const v = 90 + rng() * 90; g.fillStyle = `rgba(${v},${v - 2},${v - 8},${0.1 + rng() * 0.22})`; g.fillRect(rng() * 128, rng() * 128, 1 + rng() * 9, 1 + rng() * 5); }
  for (let i = 0; i < 18; i++) { g.strokeStyle = `rgba(40,38,34,${0.15 + rng() * 0.2})`; g.lineWidth = 0.7; g.beginPath(); const x = rng() * 128, y = rng() * 128; g.moveTo(x, y); g.lineTo(x + (rng() - 0.5) * 50, y + (rng() - 0.5) * 50); g.stroke(); }
  for (let i = 0; i < 40; i++) { g.fillStyle = `rgba(70,100,50,${0.08 + rng() * 0.15})`; g.beginPath(); g.arc(rng() * 128, rng() * 128, 2 + rng() * 6, 0, TAU); g.fill(); }   // moss
  return tex(c);
}

export function signTexture(text = 'LAKE PARK') {
  const c = cv(512, 160), g = c.getContext('2d');
  g.fillStyle = '#6b4a2c'; g.fillRect(0, 0, 512, 160);
  for (let i = 0; i < 60; i++) { g.strokeStyle = `rgba(30,18,8,${0.1 + Math.random() * 0.15})`; g.beginPath(); const y = Math.random() * 160; g.moveTo(0, y); g.lineTo(512, y + (Math.random() - 0.5) * 6); g.stroke(); }
  g.strokeStyle = '#3d2a17'; g.lineWidth = 8; g.strokeRect(6, 6, 500, 148);
  g.fillStyle = '#f0dfba'; g.font = '700 64px Georgia, serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 256, 84);
  return tex(c, { aniso: 8 });
}

/* lily pad with a V notch, drawn on an alpha canvas */
export function lilyTexture() {
  const c = cv(128, 128), g = c.getContext('2d');
  const gr = g.createRadialGradient(64, 64, 4, 64, 64, 60); gr.addColorStop(0, '#4c8f3a'); gr.addColorStop(1, '#2f6a2a');
  g.fillStyle = gr; g.beginPath(); g.moveTo(64, 64); g.arc(64, 64, 58, 0.22, TAU - 0.22); g.closePath(); g.fill();
  g.strokeStyle = 'rgba(20,60,20,0.55)'; g.lineWidth = 1.2;
  for (let i = 0; i < 9; i++) { const a = 0.4 + i * (TAU - 0.8) / 8; g.beginPath(); g.moveTo(64, 64); g.lineTo(64 + Math.cos(a) * 56, 64 + Math.sin(a) * 56); g.stroke(); }
  return tex(c, { aniso: 2 });
}

/* a tuft of cattail / reed blades on an alpha canvas (used on two crossed quads) */
export function reedTexture(seed = 5) {
  const c = cv(128, 256), g = c.getContext('2d'), rng = mulberry32(seed);
  for (let i = 0; i < 16; i++) {
    const x0 = 30 + rng() * 68, h = 120 + rng() * 130, lean = (rng() - 0.5) * 60, w = 2.5 + rng() * 3;
    g.strokeStyle = `hsl(${78 + rng() * 22},${42 + rng() * 20}%,${26 + rng() * 18}%)`; g.lineWidth = w; g.lineCap = 'round';
    g.beginPath(); g.moveTo(x0, 256); g.quadraticCurveTo(x0 + lean * 0.3, 256 - h * 0.55, x0 + lean, 256 - h); g.stroke();
    if (rng() < 0.28) { g.strokeStyle = '#4a2e18'; g.lineWidth = 6.5; g.beginPath(); g.moveTo(x0 + lean * 0.9, 256 - h * 0.93); g.lineTo(x0 + lean, 256 - h); g.stroke(); }   // cattail head
  }
  return tex(c, { aniso: 4 });
}
