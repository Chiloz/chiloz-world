/* ==========================================================================
   trees.js — procedural trees for the meadow (Three.js r128).

   17 species modelled on the reference sheets: oak, scots pine, birch, maple, weeping willow,
   flat-top acacia, cedar, jacaranda (purple bloom), baobab, palm, eucalyptus, cypress, olive,
   mango, cork oak, poplar and spruce.

   How a tree is made
     1. a skeleton of tapered, curved tubes (trunk -> limbs -> twigs) is grown recursively
        (or by a species-specific routine for pines, cedars, cypress, palms and willow strands);
     2. leaf "cards" (alpha-cut quads, textured from a canvas atlas painted at start-up) are
        scattered around the twig tips in ellipsoid blobs; shading normals point out of the crown
        and cards are darker deep inside it, which is what makes the foliage read as volume;
     3. every vertex carries a baked wind weight (aWind): bend for the trunk/limbs, flutter for
        leaves. The vertex shader turns that into sway using the SAME wind (direction, strength,
        gust formula) as the grass, so the whole meadow moves together;
     4. the finished geometry is cached per species/variant/LOD and shared by every tree.

   Trees get the scene's custom distance haze (environment.js GLSL_FOG), a little sun
   translucency on the leaves, scatter in groves, add trunk colliders, and publish their crowns
   so leaves.js can shed leaves from them and ambience.js can hear the rustle.

   Public API
     createTrees({ scene, terrainH, colliders, coarse })  ->  { group, list, update, setQuality, countNear, bakeImpostors, stats }
     Three levels of detail per tree: full mesh, simplified mesh (fewer cards, no twigs), and a baked camera-facing card.
     drawLeaf / leafPath   (shared with leaves.js for the falling-leaf atlas)
   ========================================================================== */
/* global THREE */
import { seaD } from './parkfield.js';
import { nearBillboard } from './billboardplan.js';
import { TAU, DEG, HALF, HOUSE, houseToWorld, clamp, smooth, mulberry32, inHotel } from './config.js';
import { SKYU, GLSL_FOG, GLSL_SKY } from './environment.js';
import { parkKeepClear, lakePoint, streamNearest } from './parkfield.js';
import { roadKeepClear, roadNearest } from './layout.js';
import { wildNoTree } from './wilds.js';

const V3 = THREE.Vector3;
const lerp = (a, b, t) => a + (b - a) * t;
const rr = (rng, a, b) => a + (b - a) * rng();
const rpick = (rng, arr) => arr[(rng() * arr.length) | 0];
const lin = hex => { const c = new THREE.Color(hex).convertSRGBToLinear(); return [c.r, c.g, c.b]; };
function shade(hex, f) {
  const n = parseInt(hex.slice(1), 16);
  const r = clamp(((n >> 16) & 255) * f, 0, 255) | 0, g = clamp(((n >> 8) & 255) * f, 0, 255) | 0, b = clamp((n & 255) * f, 0, 255) | 0;
  return 'rgb(' + r + ',' + g + ',' + b + ')';
}
const mkCanvas = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };

/* ==========================================================================
   1. LEAF + TEXTURE PAINTING (canvas, runs once at start-up)
   ========================================================================== */

/* Path of one leaf with its base at (0,0) and tip at (0,-L); W is the half width. */
export function leafPath(ctx, shape, L, W) {
  ctx.beginPath();
  switch (shape) {
    case 'lance':
      ctx.moveTo(0, 0); ctx.bezierCurveTo(W * 0.8, -L * 0.28, W * 0.5, -L * 0.8, 0, -L);
      ctx.bezierCurveTo(-W * 0.5, -L * 0.8, -W * 0.8, -L * 0.28, 0, 0); break;
    case 'tri':
      ctx.moveTo(0, 0); ctx.quadraticCurveTo(W * 1.1, -L * 0.1, W * 0.9, -L * 0.42);
      ctx.quadraticCurveTo(W * 0.4, -L * 0.75, 0, -L); ctx.quadraticCurveTo(-W * 0.4, -L * 0.75, -W * 0.9, -L * 0.42);
      ctx.quadraticCurveTo(-W * 1.1, -L * 0.1, 0, 0); break;
    case 'round':
      ctx.ellipse(0, -L * 0.5, W, L * 0.5, 0, 0, TAU); break;
    case 'oak': {                                     // lobed outline: envelope x lobe modulation
      const N = 36, pr = [], pl = [];
      for (let i = 0; i <= N; i++) {
        const t = i / N, e = Math.sin(Math.PI * Math.pow(t, 0.78)), m = 0.58 + 0.42 * Math.abs(Math.cos(t * Math.PI * 3.5));
        pr.push([W * e * m, -L * t]); pl.push([-W * e * m, -L * t]);
      }
      ctx.moveTo(0, 0); pr.forEach(p => ctx.lineTo(p[0], p[1])); for (let i = N; i >= 0; i--) ctx.lineTo(pl[i][0], pl[i][1]); break;
    }
    case 'maple': {                                   // five pointed lobes around a centre
      const cy = -L * 0.42, R = L * 0.58, tips = [[0, 1.0], [0.9, 0.82], [-0.9, 0.82], [1.75, 0.55], [-1.75, 0.55]];
      tips.sort((a, b) => a[0] - b[0]);
      ctx.moveTo(0, 0);
      let first = true;
      tips.forEach((t, i) => {
        const x = Math.sin(t[0]) * R * t[1] * (W / (L * 0.5)) * 0.62, y = cy - Math.cos(t[0]) * R * t[1];
        const nx = (i < tips.length - 1) ? tips[i + 1] : null;
        if (first) { ctx.lineTo(Math.sin(t[0] - 0.45) * R * 0.3, cy - Math.cos(t[0] - 0.45) * R * 0.3); first = false; }
        ctx.lineTo(x, y);
        if (nx) { const am = (t[0] + nx[0]) / 2; ctx.lineTo(Math.sin(am) * R * 0.38 * (W / (L * 0.5)) * 0.62, cy - Math.cos(am) * R * 0.38); }
      });
      ctx.lineTo(0, 0); break;
    }
    default:                                          // 'ovate'
      ctx.moveTo(0, 0); ctx.bezierCurveTo(W * 1.05, -L * 0.18, W * 0.8, -L * 0.72, 0, -L);
      ctx.bezierCurveTo(-W * 0.8, -L * 0.72, -W * 1.05, -L * 0.18, 0, 0);
  }
  ctx.closePath();
}

/* One shaded, veined leaf. `ang` rotates it (0 = tip up). */
export function drawLeaf(ctx, shape, x, y, ang, L, W, hex, f1 = 1.14, f2 = 0.8) {
  ctx.save(); ctx.translate(x, y); ctx.rotate(ang);
  const g = ctx.createLinearGradient(-W, 0, W, 0);
  g.addColorStop(0, shade(hex, f1)); g.addColorStop(1, shade(hex, f2));
  leafPath(ctx, shape, L, W); ctx.fillStyle = g; ctx.fill();
  ctx.lineWidth = 0.8; ctx.strokeStyle = 'rgba(0,0,0,0.22)'; ctx.stroke();
  if (L > 14) {
    ctx.strokeStyle = 'rgba(255,255,255,0.30)'; ctx.lineWidth = Math.max(0.7, W * 0.09);
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0, -L * 0.92); ctx.stroke();
    if (L > 26) {
      ctx.lineWidth = 0.6; ctx.strokeStyle = 'rgba(255,255,255,0.16)'; ctx.beginPath();
      for (let k = 1; k <= 4; k++) { const t = k / 5; ctx.moveTo(0, -L * t); ctx.lineTo(W * 0.62, -L * (t + 0.14)); ctx.moveTo(0, -L * t); ctx.lineTo(-W * 0.62, -L * (t + 0.14)); }
      ctx.stroke();
    }
  }
  ctx.restore();
}

/* Tile painters. ctx is translated so the 256x256 tile spans (0,0)-(256,256); canvas y points down. */
export const PAINT = {
  /* leaves sprinkled in a disc on a few twigs */
  scatter(ctx, d, rng) {
    const cx = 128, cy = d.cy || 128, R = d.R || 108, shapes = Array.isArray(d.shape) ? d.shape : [d.shape];
    if (d.twig !== false) {
      ctx.strokeStyle = d.twig || '#4a3b2a'; ctx.lineCap = 'round';
      for (let k = 0; k < 5; k++) {
        const a = rng() * TAU, l = R * (0.55 + 0.45 * rng()); ctx.lineWidth = 1.6 + rng() * 1.6;
        ctx.beginPath(); ctx.moveTo(cx, cy);
        ctx.quadraticCurveTo(cx + Math.cos(a) * l * 0.5 + (rng() - 0.5) * 24, cy + Math.sin(a) * l * 0.5 + (rng() - 0.5) * 24, cx + Math.cos(a) * l, cy + Math.sin(a) * l * (d.squash || 1)); ctx.stroke();
      }
    }
    const items = [];
    for (let i = 0; i < d.n; i++) {
      const a = rng() * TAU, r = R * Math.pow(rng(), d.core || 0.6);
      const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r * (d.squash || 1);
      let th = d.dir === 'down' ? Math.PI + (rng() - 0.5) * 1.5 : d.dir === 'rand' ? rng() * TAU : a + Math.PI / 2 + (rng() - 0.5) * 1.2;
      items.push({ x, y, th, L: rr(rng, d.L[0], d.L[1]), s: rpick(rng, shapes), hex: rpick(rng, d.pal) });
    }
    items.sort((p, q) => p.y - q.y);
    items.forEach(it => drawLeaf(ctx, it.s, it.x, it.y, it.th, it.L, it.L * (d.asp || 0.5), it.hex, 1.1 + rng() * 0.1, 0.78 + rng() * 0.1));
  },
  /* pine needles: fans of fine lines on twigs */
  needles(ctx, d, rng) {
    const nodes = [];
    for (let i = 0; i < (d.nodes || 15); i++) { const a = rng() * TAU, r = 96 * Math.pow(rng(), 0.7); nodes.push({ x: 128 + Math.cos(a) * r, y: 128 + Math.sin(a) * r, a }); }
    ctx.lineCap = 'round'; ctx.strokeStyle = '#4a3a2a'; ctx.lineWidth = 3;
    nodes.forEach(n => { ctx.beginPath(); ctx.moveTo(128, 128); ctx.lineTo(n.x, n.y); ctx.stroke(); });
    nodes.forEach(n => {
      for (let k = 0; k < (d.per || 28); k++) {
        const a = n.a + (rng() - 0.5) * 2.2, l = rr(rng, d.L[0], d.L[1]);
        ctx.strokeStyle = shade(rpick(rng, d.pal), 0.85 + rng() * 0.35); ctx.lineWidth = 1.2 + rng() * 0.5;
        ctx.beginPath(); ctx.moveTo(n.x, n.y); ctx.lineTo(n.x + Math.cos(a) * l, n.y + Math.sin(a) * l); ctx.stroke();
      }
    });
  },
  /* cedar / spruce: a flat spray, stem up the middle, feathery branchlets */
  spray(ctx, d, rng) {
    ctx.lineCap = 'round'; ctx.strokeStyle = '#3d2f22'; ctx.lineWidth = 3;
    ctx.beginPath(); ctx.moveTo(128, 252); ctx.lineTo(128, 6); ctx.stroke();
    const m = 15;
    for (let k = 0; k < m; k++) {
      const t = k / m, y = 244 - 226 * t, len = 112 * (1 - t * 0.78) * (0.55 + 0.45 * Math.min(1, t * 5));
      for (const sd of [-1, 1]) {
        const ex = 128 + sd * len * 0.86, ey = y - len * 0.5;
        ctx.strokeStyle = shade(rpick(rng, d.pal), 0.75); ctx.lineWidth = 2.2;
        ctx.beginPath(); ctx.moveTo(128, y); ctx.lineTo(ex, ey); ctx.stroke();
        for (let j = 1; j <= 9; j++) {
          const u = j / 10, bx = lerp(128, ex, u), by = lerp(y, ey, u), nl = d.fur * (1 - u * 0.5);
          for (const sg of [-1, 1]) {
            ctx.strokeStyle = shade(rpick(rng, d.pal), 0.8 + rng() * 0.45); ctx.lineWidth = 1.4;
            ctx.beginPath(); ctx.moveTo(bx, by); ctx.lineTo(bx + sd * nl * 0.5 + sg * nl * 0.2, by - nl * 0.45 * (sg > 0 ? 1.1 : 0.4) + sg * nl * 0.8); ctx.stroke();
          }
        }
      }
    }
  },
  /* palm frond: rachis + two rows of narrow leaflets */
  frond(ctx, d, rng) {
    ctx.lineCap = 'round';
    for (let k = 0; k < 64; k++) {
      const t = k / 64, y = 252 - 238 * t, len = 124 * Math.sin(Math.PI * Math.pow(Math.min(1, t * 0.92 + 0.02), 0.62)) + 4;
      for (const sd of [-1, 1]) {
        const ex = 128 + sd * len, ey = y - len * 0.42 + 4 + rng() * 5;
        const g = ctx.createLinearGradient(128, y, ex, ey);
        g.addColorStop(0, shade(rpick(rng, d.pal), 1.0)); g.addColorStop(1, shade(rpick(rng, d.pal), 1.2));
        ctx.strokeStyle = g; ctx.lineWidth = 2.6 - t * 1.0;
        ctx.beginPath(); ctx.moveTo(128, y); ctx.quadraticCurveTo(128 + sd * len * 0.55, y - len * 0.42, ex, ey); ctx.stroke();
      }
    }
    ctx.strokeStyle = '#b9c76a'; ctx.lineWidth = 3; ctx.beginPath(); ctx.moveTo(128, 254); ctx.lineTo(128, 8); ctx.stroke();
  },
  /* willow: hanging stems with small narrow leaves (tile is stretched ~1.6x vertically in use) */
  curtain(ctx, d, rng) {
    const stems = 7;
    for (let s = 0; s < stems; s++) {
      const x0 = 18 + (s + rng() * 0.6) * (220 / stems), ph = rng() * TAU;
      ctx.strokeStyle = '#6b5a2e'; ctx.lineWidth = 1.6; ctx.beginPath();
      for (let y = 0; y <= 256; y += 16) { const x = x0 + Math.sin(y * 0.03 + ph) * 5; y ? ctx.lineTo(x, y) : ctx.moveTo(x, y); }
      ctx.stroke();
      for (let y = 4; y < 252; y += 9 + rng() * 3) {
        const x = x0 + Math.sin(y * 0.03 + ph) * 5, sd = rng() < 0.5 ? -1 : 1;
        drawLeaf(ctx, 'lance', x, y, Math.PI + sd * (0.55 + rng() * 0.4), 24 + rng() * 8, 4.2 + rng() * 1.5, rpick(rng, d.pal), 1.15, 0.85);
      }
    }
  },
  /* acacia / jacaranda foliage: bipinnate fern with tiny leaflets */
  fern(ctx, d, rng) {
    for (let r = 0; r < (d.rach || 6); r++) {
      const a = (r / (d.rach || 6)) * TAU + (rng() - 0.5) * 0.35, len = rr(rng, 84, 104);
      const ex = 128 + Math.cos(a) * len, ey = 128 + Math.sin(a) * len;
      ctx.strokeStyle = '#4a4a22'; ctx.lineWidth = 1.8; ctx.lineCap = 'round';
      ctx.beginPath(); ctx.moveTo(128, 128); ctx.lineTo(ex, ey); ctx.stroke();
      const np = 9;
      for (let p = 1; p <= np; p++) {
        const u = p / (np + 1), bx = lerp(128, ex, u), by = lerp(128, ey, u), pl = 30 * Math.sin(Math.PI * Math.min(1, u * 1.1 + 0.1)) + 10;
        for (const sd of [-1, 1]) {
          const pa = a + sd * 1.15, qx = bx + Math.cos(pa) * pl, qy = by + Math.sin(pa) * pl;
          ctx.strokeStyle = '#55612b'; ctx.lineWidth = 1; ctx.beginPath(); ctx.moveTo(bx, by); ctx.lineTo(qx, qy); ctx.stroke();
          for (let l = 1; l <= 6; l++) {
            const v = l / 6.5, lx = lerp(bx, qx, v), ly = lerp(by, qy, v);
            for (const s2 of [-1, 1]) drawLeaf(ctx, 'ovate', lx, ly, pa + Math.PI / 2 + s2 * 1.25, 11 - v * 3, 2.4, rpick(rng, d.pal), 1.1, 0.85);
          }
        }
      }
    }
  },
  /* jacaranda: clusters of tubular purple flowers */
  bloom(ctx, d, rng) {
    const clusters = [];
    for (let i = 0; i < 8; i++) { const a = rng() * TAU, r = 70 * Math.sqrt(rng()); clusters.push({ x: 128 + Math.cos(a) * r, y: 128 + Math.sin(a) * r }); }
    const items = [];
    clusters.forEach(c => { for (let k = 0; k < 22; k++) { const a = rng() * TAU, r = 38 * Math.sqrt(rng()); items.push({ x: c.x + Math.cos(a) * r, y: c.y + Math.sin(a) * r, a }); } });
    items.sort((p, q) => p.y - q.y);
    items.forEach(f => {
      const hex = rpick(rng, d.pal);
      ctx.save(); ctx.translate(f.x, f.y); ctx.rotate(f.a + Math.PI / 2 + (rng() - 0.5) * 0.8);
      const g = ctx.createLinearGradient(0, 0, 0, -18);
      g.addColorStop(0, shade(hex, 0.7)); g.addColorStop(0.6, shade(hex, 1.0)); g.addColorStop(1, shade(hex, 1.25));
      ctx.fillStyle = g; ctx.beginPath(); ctx.moveTo(-2, 0); ctx.bezierCurveTo(-8, -8, -8, -17, -3, -19); ctx.lineTo(3, -19); ctx.bezierCurveTo(8, -17, 8, -8, 2, 0); ctx.closePath(); ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,0.22)'; ctx.lineWidth = 0.8; ctx.beginPath(); ctx.moveTo(0, -3); ctx.lineTo(0, -16); ctx.stroke();
      ctx.restore();
    });
  },
  /* mango: long glossy leaves plus a few hanging fruit */
  fruit(ctx, d, rng) {
    PAINT.scatter(ctx, Object.assign({}, d, { n: 12 }), rng);
    for (let i = 0; i < 3; i++) {
      const x = 62 + rng() * 132, y = 90 + rng() * 80;
      ctx.strokeStyle = '#4a3a22'; ctx.lineWidth = 1.6; ctx.beginPath(); ctx.moveTo(x, y - 24); ctx.lineTo(x, y - 8); ctx.stroke();
      const g = ctx.createRadialGradient(x - 3, y - 2, 2, x, y, 16);
      g.addColorStop(0, '#f0b24a'); g.addColorStop(0.55, '#d9582a'); g.addColorStop(1, '#8c2a18');
      ctx.fillStyle = g; ctx.beginPath(); ctx.ellipse(x, y + 4, 10, 15, 0.12, 0, TAU); ctx.fill();
    }
  }
};

/* Paint a 2x2 atlas (4 tiles, 256 px each). desc = [A] or [A, B]: tiles 0-1 use A, 2-3 use B (or A again). */
function paintAtlas(desc, seed) {
  const c = mkCanvas(512, 512), ctx = c.getContext('2d'), rng = mulberry32(seed);
  for (let t = 0; t < 4; t++) {
    const d = desc[t >= 2 && desc[1] ? 1 : 0];
    ctx.save(); ctx.translate((t % 2) * 256, (t >> 1) * 256);
    ctx.beginPath(); ctx.rect(0, 0, 256, 256); ctx.clip();
    PAINT[d.kind](ctx, d, rng);
    ctx.restore();
  }
  return c;
}

/* canvas -> texture with the RGB of transparent texels filled with the average leaf colour,
   so mip-mapped alpha edges don't turn into dark fringes. Rows are flipped to match v-up. */
export function leafTexture(canvas) {
  const w = canvas.width, h = canvas.height, src = canvas.getContext('2d').getImageData(0, 0, w, h).data;
  let r = 0, g = 0, b = 0, n = 0;
  for (let i = 0; i < src.length; i += 4) if (src[i + 3] > 200) { r += src[i]; g += src[i + 1]; b += src[i + 2]; n++; }
  if (n) { r = (r / n) | 0; g = (g / n) | 0; b = (b / n) | 0; } else { r = g = b = 90; }
  const out = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const s = (y * w + x) * 4, d = ((h - 1 - y) * w + x) * 4, a = src[s + 3];
      if (a < 200) { out[d] = r; out[d + 1] = g; out[d + 2] = b; } else { out[d] = src[s]; out[d + 1] = src[s + 1]; out[d + 2] = src[s + 2]; }
      out[d + 3] = a;
    }
  }
  const t = new THREE.DataTexture(out, w, h, THREE.RGBAFormat);
  t.encoding = THREE.sRGBEncoding; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.magFilter = THREE.LinearFilter;
  t.anisotropy = 4; t.needsUpdate = true;
  return t;
}

/* ---- bark textures (grey-ish; the species colour comes from vertex colours) ---- */
function barkTexture(kind) {
  const c = mkCanvas(256, 256), g = c.getContext('2d'), rng = mulberry32(kind.length * 977 + 13);
  const wrap = fn => { for (const dx of [-256, 0, 256]) for (const dy of [-256, 0, 256]) fn(dx, dy); };
  if (kind === 'rough') {
    g.fillStyle = '#8c8074'; g.fillRect(0, 0, 256, 256);
    for (let i = 0; i < 95; i++) {
      const x0 = rng() * 256, w = rr(rng, 2, 6.5), k = 1 + ((rng() * 2) | 0), ph = rng() * TAU, am = rr(rng, 2, 7), a = 0.3 + rng() * 0.4;
      for (const dx of [-256, 0, 256]) {
        g.strokeStyle = 'rgba(24,17,11,' + a + ')'; g.lineWidth = w; g.beginPath();
        for (let y = -8; y <= 264; y += 8) { const x = x0 + dx + Math.sin(y / 256 * TAU * k + ph) * am; y === -8 ? g.moveTo(x, y) : g.lineTo(x, y); }
        g.stroke();
        g.strokeStyle = 'rgba(232,216,196,0.2)'; g.lineWidth = w * 0.45; g.beginPath();
        for (let y = -8; y <= 264; y += 8) { const x = x0 + dx + w * 0.9 + Math.sin(y / 256 * TAU * k + ph) * am; y === -8 ? g.moveTo(x, y) : g.lineTo(x, y); }
        g.stroke();
      }
    }
  } else if (kind === 'birch') {
    g.fillStyle = '#ebe7df'; g.fillRect(0, 0, 256, 256);
    for (let i = 0; i < 260; i++) { g.fillStyle = 'rgba(120,112,100,' + (0.03 + rng() * 0.05) + ')'; g.fillRect(rng() * 256, rng() * 256, rr(rng, 6, 40), rr(rng, 1, 3)); }
    for (let i = 0; i < 70; i++) {
      const x = rng() * 256, y = rng() * 256, w = rr(rng, 10, 48), h = rr(rng, 3, 7);
      for (const dx of [-256, 0, 256]) { g.fillStyle = 'rgba(30,26,22,' + (0.55 + rng() * 0.4) + ')'; g.beginPath(); g.ellipse(x + dx, y, w / 2, h / 2, 0, 0, TAU); g.fill(); }
    }
  } else if (kind === 'smooth' || kind === 'gum') {
    g.fillStyle = kind === 'gum' ? '#d8ccb6' : '#a0958a'; g.fillRect(0, 0, 256, 256);
    const n = kind === 'gum' ? 60 : 40;
    for (let i = 0; i < n; i++) {
      const x = rng() * 256, y = rng() * 256, rx = kind === 'gum' ? rr(rng, 6, 18) : rr(rng, 18, 55), ry = kind === 'gum' ? rr(rng, 30, 80) : rr(rng, 18, 55);
      const dark = rng() < 0.5, col = kind === 'gum' ? (dark ? (rng() < 0.5 ? '120,84,60' : '170,110,70') : '240,232,215') : (dark ? '70,58,46' : '222,210,190');
      wrap((dx, dy) => {
        const gr = g.createRadialGradient(x + dx, y + dy, 1, x + dx, y + dy, Math.max(rx, ry));
        gr.addColorStop(0, 'rgba(' + col + ',0.34)'); gr.addColorStop(1, 'rgba(' + col + ',0)');
        g.save(); g.translate(x + dx, y + dy); g.scale(rx / Math.max(rx, ry), ry / Math.max(rx, ry)); g.translate(-(x + dx), -(y + dy));
        g.fillStyle = gr; g.beginPath(); g.arc(x + dx, y + dy, Math.max(rx, ry), 0, TAU); g.fill(); g.restore();
      });
    }
    for (let i = 0; i < 130; i++) { g.strokeStyle = 'rgba(40,30,20,' + (0.04 + rng() * 0.07) + ')'; g.lineWidth = 1; const x = rng() * 256; g.beginPath(); g.moveTo(x, 0); g.lineTo(x + (rng() - 0.5) * 6, 256); g.stroke(); }
  } else {                                           // palm: ringed
    g.fillStyle = '#8f7f64'; g.fillRect(0, 0, 256, 256);
    for (let k = 0; k < 16; k++) {
      const y = k * 16 + 4;
      g.strokeStyle = 'rgba(40,30,18,0.55)'; g.lineWidth = 3.2; g.beginPath(); g.moveTo(0, y); g.lineTo(256, y); g.stroke();
      g.strokeStyle = 'rgba(235,220,190,0.22)'; g.lineWidth = 2; g.beginPath(); g.moveTo(0, y + 4); g.lineTo(256, y + 4); g.stroke();
    }
    for (let i = 0; i < 110; i++) { g.strokeStyle = 'rgba(40,30,20,' + (0.05 + rng() * 0.08) + ')'; g.lineWidth = 1; const x = rng() * 256; g.beginPath(); g.moveTo(x, 0); g.lineTo(x + (rng() - 0.5) * 4, 256); g.stroke(); }
  }
  for (let i = 0; i < 1400; i++) { g.fillStyle = (rng() < 0.5 ? 'rgba(0,0,0,' : 'rgba(255,255,255,') + (0.03 + rng() * 0.05) + ')'; g.fillRect(rng() * 256, rng() * 256, 1 + rng() * 2, 1 + rng() * 2); }
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.encoding = THREE.sRGBEncoding; t.anisotropy = 4;
  return t;
}

/* ==========================================================================
   2. GEOMETRY BUILDER
   ========================================================================== */
const bendAt = (y, H) => H * 0.022 * Math.pow(clamp(y / H, 0, 1.3), 2);   // metres of sway at wind 1, full gust

class Mesher {
  constructor() { this.pos = []; this.nor = []; this.uv = []; this.col = []; this.wnd = []; this.idx = []; this.n = 0; }
  v(x, y, z, nx, ny, nz, u, v, c, w0, w1, w2) {
    this.pos.push(x, y, z); this.nor.push(nx, ny, nz); this.uv.push(u, v); this.col.push(c[0], c[1], c[2]); this.wnd.push(w0, w1, w2);
    return this.n++;
  }
  quad(a, b, c, d) { this.idx.push(a, b, c, a, c, d); }
  geometry() {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.pos, 3));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(this.nor, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(this.uv, 2));
    g.setAttribute('color', new THREE.Float32BufferAttribute(this.col, 3));
    g.setAttribute('aWind', new THREE.Float32BufferAttribute(this.wnd, 3));
    g.setIndex(this.n > 65535 ? new THREE.Uint32BufferAttribute(this.idx, 1) : new THREE.Uint16BufferAttribute(this.idx, 1));
    g.computeBoundingSphere(); g.boundingSphere.radius += 1.6;     // sway margin for frustum culling
    g.computeBoundingBox();
    /* the tree library is ~1.5 million triangles: once a mesh is on the GPU its JavaScript copy is dead weight (tens of MB
       on a phone), so let it go. Bounds are computed above, and nothing reads tree vertices afterwards. */
    const free = function () { this.array = null; };
    Object.values(g.attributes).forEach(a => a.onUpload(free)); g.index.onUpload(free);
    return g;
  }
}

const _t = new V3(), _n = new V3(), _b = new V3(), _a = new V3();
/* Tapered tube along a polyline with parallel-transport frames. */
function addTube(M, pts, rads, o) {
  const n = pts.length, sides = o.sides, T = [], N = [], B = [];
  for (let i = 0; i < n; i++) T.push(new V3().subVectors(pts[Math.min(i + 1, n - 1)], pts[Math.max(i - 1, 0)]).normalize());
  _a.set(0, 1, 0); if (Math.abs(T[0].y) > 0.9) _a.set(1, 0, 0);
  N.push(new V3().crossVectors(T[0], _a).normalize()); B.push(new V3().crossVectors(T[0], N[0]).normalize());
  for (let i = 1; i < n; i++) {
    const nn = N[i - 1].clone().addScaledVector(T[i], -N[i - 1].dot(T[i])).normalize();
    N.push(nn); B.push(new V3().crossVectors(T[i], nn).normalize());
  }
  const rMean = (rads[0] + rads[n - 1]) / 2, uRep = Math.max(1, Math.round(TAU * rMean / 0.9));
  let len = 0, base = -1;
  const rows = [];
  for (let i = 0; i < n; i++) {
    if (i) len += pts[i].distanceTo(pts[i - 1]);
    const col = o.colAt ? o.colAt(i / (n - 1)) : o.c0, jit = 0.93 + 0.14 * o.rng(), w0 = bendAt(pts[i].y, o.H);
    const row = [];
    for (let j = 0; j <= sides; j++) {
      const a = j / sides * TAU, ca = Math.cos(a), sa = Math.sin(a);
      const dx = N[i].x * ca + B[i].x * sa, dy = N[i].y * ca + B[i].y * sa, dz = N[i].z * ca + B[i].z * sa;
      row.push(M.v(pts[i].x + dx * rads[i], pts[i].y + dy * rads[i], pts[i].z + dz * rads[i], dx, dy, dz, j / sides * uRep, len / 0.9, [col[0] * jit, col[1] * jit, col[2] * jit], w0, 0, 0));
    }
    rows.push(row);
  }
  for (let i = 0; i < n - 1; i++) for (let j = 0; j < sides; j++) M.quad(rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]);
  if (o.cap) {                                   // close the tip so thin twigs aren't hollow
    const e = pts[n - 1], col = o.colAt ? o.colAt(1) : o.c0, tip = M.v(e.x + T[n - 1].x * rads[n - 1], e.y + T[n - 1].y * rads[n - 1], e.z + T[n - 1].z * rads[n - 1], T[n - 1].x, T[n - 1].y, T[n - 1].z, 0, len / 0.9, col, bendAt(e.y, o.H), 0, 0);
    for (let j = 0; j < sides; j++) M.idx.push(rows[n - 1][j], rows[n - 1][j + 1], tip);
  }
}

/* atlas tile -> uv rect (u0, v0, u1, v1), canvas row 0 is the top (v = 1) */
function tileRect(t) { const u0 = (t & 1) * 0.5 + 0.004, v0 = (1 - (t >> 1)) * 0.5 + 0.004; return [u0, v0, u0 + 0.492, v0 + 0.492]; }

/* One alpha card from explicit axes. fl = per-vertex flutter [bl, br, tr, tl]. */
function addCardAxes(F, c, right, up, w, h, tile, rgb, sn, fl, ph, H) {
  const r = tileRect(tile), w0 = bendAt(c.y, H), hw = w / 2, hh = h / 2;
  const cs = [[-1, -1, r[0], r[1]], [1, -1, r[2], r[1]], [1, 1, r[2], r[3]], [-1, 1, r[0], r[3]]], ids = [];
  for (let k = 0; k < 4; k++) {
    const s = cs[k];
    ids.push(F.v(c.x + right.x * hw * s[0] + up.x * hh * s[1], c.y + right.y * hw * s[0] + up.y * hh * s[1], c.z + right.z * hw * s[0] + up.z * hh * s[1], sn.x, sn.y, sn.z, s[2], s[3], rgb, w0, fl[k], ph));
  }
  F.quad(ids[0], ids[1], ids[2], ids[3]);
}
const _r = new V3(), _u = new V3(), _t1 = new V3(), _t2 = new V3();
/* Card whose plane has normal n, rolled by `roll`. */
function addCard(F, c, n, w, h, roll, tile, rgb, sn, flut, ph, H) {
  _a.set(0, 1, 0); if (Math.abs(n.y) > 0.95) _a.set(1, 0, 0);
  _t1.crossVectors(n, _a).normalize(); _t2.crossVectors(n, _t1);
  const cr = Math.cos(roll), sr = Math.sin(roll);
  _r.set(_t1.x * cr + _t2.x * sr, _t1.y * cr + _t2.y * sr, _t1.z * cr + _t2.z * sr);
  _u.crossVectors(n, _r);
  addCardAxes(F, c, _r, _u, w, h, tile, rgb, sn, [flut, flut, flut, flut], ph, H);
}

const randUnit = rng => { let x, y, z, l; do { x = rng() * 2 - 1; y = rng() * 2 - 1; z = rng() * 2 - 1; l = x * x + y * y + z * z; } while (l > 1 || l < 0.01); l = Math.sqrt(l); return new V3(x / l, y / l, z / l); };

/* A blob of leaf cards inside an ellipsoid. C = whole-crown frame (for shading), L = species leaf options. */
function addBlob(B, ctr, rad, count, L, C) {
  const { F, rng, lod, H } = B;
  count = Math.max(3, Math.round(count * lod.dens));
  for (let k = 0; k < count; k++) {
    let dx, dy, dz, l2;
    do { dx = rng() * 2 - 1; dy = rng() * 2 - 1; dz = rng() * 2 - 1; l2 = dx * dx + dy * dy + dz * dz; } while (l2 > 1 || l2 < 0.02);
    const ln = Math.sqrt(l2), f = lerp(ln, 1, L.shell), s = f / ln;
    const pos = new V3(ctr.x + dx * s * rad[0], ctr.y + dy * s * rad[1], ctr.z + dz * s * rad[2]);
    const q = new V3((pos.x - C.x) / C.rx, (pos.y - C.y) / C.ry, (pos.z - C.z) / C.rz), ql = q.length();
    const bright = lerp(L.ao, 1, smooth(0.12, 1.05, ql)) * lerp(0.8, 1.08, clamp((pos.y - (C.y - C.ry)) / (2 * C.ry), 0, 1));
    const sn = ql > 0.001 ? q.clone().normalize() : new V3(0, 1, 0); sn.y += 0.28; sn.normalize();
    let n;
    if (L.flat && rng() < L.flat) n = new V3((rng() - 0.5) * 0.4, 1, (rng() - 0.5) * 0.4).normalize();
    else n = sn.clone().lerp(randUnit(rng), 0.78).normalize();
    const set = (L.alt && rng() < L.alt.p * smooth(0.05, 0.55, ql)) ? L.alt.tiles : L.tiles;
    const size = rr(rng, L.size[0], L.size[1]) * lod.size, tt = rng();
    const a = L.tint[0], b = L.tint[1], m = bright * (0.92 + 0.16 * rng());
    addCard(F, pos, n, size * (L.asp || 1), size, rng() * TAU, rpick(rng, set), [lerp(a[0], b[0], tt) * m, lerp(a[1], b[1], tt) * m, lerp(a[2], b[2], tt) * m], sn, L.flut, rng() * TAU, H);
  }
}

/* ---------- recursive skeleton ---------- */
function perp(d, out) { out.set(0, 1, 0); if (Math.abs(d.y) > 0.9) out.set(1, 0, 0); return out.crossVectors(d, out).normalize(); }

function branch(B, org, dir, len, r0, r1, L) {
  const { S, T, rng, tips, lod, samples } = B, lv = S.levels[L], segs = lv.segs;
  const sides = Math.max(lod.minSides || 4, Math.round(lv.sides * lod.sk));
  const pts = [org.clone()], dirs = [dir.clone()], d = dir.clone(), p = org.clone();
  const radAt = u => {
    let r = lerp(r0, r1, Math.pow(u, lv.tp || 1));
    if (L === 0) r *= (S.prof ? S.prof(u) : 1) * (1 + (S.flare === undefined ? 0.5 : S.flare) * Math.exp(-u * len / 0.5));
    return Math.max(0.01, r);
  };
  const rads = [radAt(0)];
  let prev = 0;
  for (let s = 1; s <= segs; s++) {
    const u = L === 0 ? Math.pow(s / segs, 1.2) : s / segs, seg = len * (u - prev); prev = u;
    d.x += (rng() - 0.5) * lv.bend; d.z += (rng() - 0.5) * lv.bend; d.y += (rng() - 0.5) * lv.bend * 0.5 + (lv.up || 0) / segs - (lv.droop || 0) / segs;
    d.normalize(); p.addScaledVector(d, seg); pts.push(p.clone()); dirs.push(d.clone()); rads.push(radAt(u));
    if (L > 0 && samples) samples.push({ p: p.clone(), d: d.clone(), L });
  }
  const colAt = S.colAt ? (t => S.colAt(t, pts[Math.round(t * segs)].y / S.H)) : null;
  /* the simplified level drops the last generation of twigs: at 40 m+ the leaf blobs hide where they were */
  if (!(lod.noTwigs && L >= 2 && L === S.levels.length - 1)) addTube(T, pts, rads, { sides, c0: S.bark1, colAt, H: S.H, rng, cap: L > 0 });

  if (L + 1 < S.levels.length) {
    const cl = S.levels[L + 1], n = Math.max(1, cl.n + ((rng() * 3) | 0) - 1);
    const ax = new V3(), ay = new V3(), cd = new V3();
    for (let k = 0; k < n; k++) {
      const t = lerp(cl.start, 1, (k + 0.25 + rng() * 0.5) / n), fi = Math.min(segs - 0.001, t * segs), i0 = fi | 0, ff = fi - i0;
      const pos = pts[i0].clone().lerp(pts[i0 + 1], ff), pd = dirs[i0 + 1];
      const az = k * 2.39996 + rng() * 0.8 + L * 1.3, ang = rr(rng, cl.ang[0], cl.ang[1]) * DEG;
      perp(pd, ax); ay.crossVectors(pd, ax);
      cd.set(0, 0, 0).addScaledVector(pd, Math.cos(ang)).addScaledVector(ax, Math.cos(az) * Math.sin(ang)).addScaledVector(ay, Math.sin(az) * Math.sin(ang));
      cd.y += cl.up * 0.35; cd.normalize();
      const clen = len * rr(rng, cl.lenR[0], cl.lenR[1]) * (cl.lenT === undefined ? 1 : lerp(1, cl.lenT, t));
      const crad = lerp(rads[i0], rads[i0 + 1], ff) * cl.radR;
      branch(B, pos, cd, clen, crad, crad * (cl.end === undefined ? 0.3 : cl.end), L + 1);
    }
  } else {
    tips.push(p.clone());
    if (S.leaf.mid) tips.push(pts[Math.max(1, segs - 1)].clone());
  }
  if (L === 0 && S.capTip) tips.push(p.clone());
}

function crownOf(tips, rad) {
  let sx = 0, sz = 0, mn = 1e9, mx = -1e9, n = tips.length;
  tips.forEach(t => { sx += t.x; sz += t.z; mn = Math.min(mn, t.y); mx = Math.max(mx, t.y); });
  const cx = sx / n, cz = sz / n; let hr = 0;
  tips.forEach(t => { hr = Math.max(hr, Math.hypot(t.x - cx, t.z - cz)); });
  const top = mx + rad[1], bot = mn - rad[1] * 0.6;
  return { x: cx, y: (top + bot) / 2, z: cz, rx: hr + rad[0], ry: (top - bot) / 2, rz: hr + rad[2] };
}

function buildBroadleaf(S, rng, lod) {
  const T = new Mesher(), F = new Mesher(), tips = [], samples = [];
  const B = { S, T, F, rng, tips, samples, lod, H: S.H };
  const stems = S.stems || 1, l0 = S.levels[0];
  for (let s = 0; s < stems; s++) {
    const a = rng() * TAU, off = stems > 1 ? 0.14 : 0, lean = (S.lean || 0.05) * (stems > 1 ? 3.2 : 1);
    branch(B, new V3(Math.cos(a) * off, -0.1, Math.sin(a) * off), new V3(Math.cos(a) * lean + (rng() - 0.5) * 0.04, 1, Math.sin(a) * lean + (rng() - 0.5) * 0.04).normalize(), l0.len * rr(rng, 0.92, 1.08), l0.r0 / (stems > 1 ? 1.5 : 1), l0.r1, 0);
  }
  const C = crownOf(tips, S.leaf.rad);
  tips.forEach(t => addBlob(B, t, S.leaf.rad, S.leaf.cards, S.leaf, C));
  if (S.post) S.post(B, C);
  return finish(S, T, F, C);
}

/* ---------- species-specific builders ---------- */
function buildPine(S, rng, lod) {
  const T = new Mesher(), F = new Mesher(), H = S.H, B = { S, T, F, rng, lod, H };
  const pts = [], rads = [], n = 9;
  const bx = (rng() - 0.5) * 0.7, bz = (rng() - 0.5) * 0.7;
  for (let i = 0; i <= n; i++) { const u = i / n; pts.push(new V3(bx * u * u + Math.sin(u * 3 + 1) * 0.12 * u, -0.1 + u * H, bz * u * u)); rads.push(lerp(0.3, 0.06, Math.pow(u, 0.8)) * (1 + 0.5 * Math.exp(-u * H / 0.5))); }
  addTube(T, pts, rads, { sides: Math.max(5, Math.round(10 * lod.sk)), colAt: S.colAt0, H, rng });
  const nb = S.boughs, L = S.leaf, tips = [];
  for (let k = 0; k < nb; k++) {
    const t = k / (nb - 1), y = H * (S.crownStart + (0.965 - S.crownStart) * Math.pow(t, 0.85)), az = k * 2.4 + rng() * 0.7;
    const bl = H * S.boughLen * (1 - t * 0.72) * rr(rng, 0.8, 1.15), el = rr(rng, 8, 28) * DEG + t * 0.25;
    const dir = new V3(Math.cos(az) * Math.cos(el), Math.sin(el), Math.sin(az) * Math.cos(el));
    const base = new V3(pts[Math.min(n, Math.round(y / H * n))].x, y, pts[Math.min(n, Math.round(y / H * n))].z);
    const bp = [base.clone()], br = [0.1 * (1 - t * 0.5)];
    for (let s = 1; s <= 3; s++) { bp.push(base.clone().addScaledVector(dir, bl * s / 3).add(new V3(0, 0.25 * s * s * 0.3 * bl / 3, 0))); br.push(br[0] * (1 - s * 0.26)); }
    addTube(T, bp, br, { sides: Math.max(4, Math.round(6 * lod.sk)), colAt: () => S.bark2, H, rng, cap: true });
    const e = bp[3];
    tips.push(e, bp[2]);
    B.pend = B.pend || []; B.pend.push([e, 1, bl], [bp[2], 0.65, bl]);
  }
  tips.push(new V3(pts[n].x, H - 0.6, pts[n].z));
  const C = { x: 0, y: H * (S.crownStart + 0.5 * (0.965 - S.crownStart)) + 0.4, z: 0, rx: H * S.boughLen + L.rad[0], ry: H * (0.965 - S.crownStart) / 2 + 1, rz: H * S.boughLen + L.rad[2] };
  B.pend.forEach(([p, f, bl]) => { const r = L.rad; addBlob(B, p, [r[0] * f * (0.7 + bl / (H * S.boughLen) * 0.4), r[1] * f, r[2] * f * (0.7 + bl / (H * S.boughLen) * 0.4)], L.cards * f, L, C); });
  addBlob(B, tips[tips.length - 1], [1.3, 1.6, 1.3], L.cards * 0.8, L, C);
  return finish(S, T, F, C);
}

function buildTiered(S, rng, lod) {            // cedar + spruce
  const T = new Mesher(), F = new Mesher(), H = S.H, L = S.leaf, B = { S, T, F, rng, lod, H };
  const pts = [], rads = [], n = 7;
  for (let i = 0; i <= n; i++) { const u = i / n; pts.push(new V3(0, -0.1 + u * H, 0)); rads.push(lerp(0.24, 0.03, Math.pow(u, 0.9)) * (1 + 0.4 * Math.exp(-u * H / 0.5))); }
  addTube(T, pts, rads, { sides: Math.max(5, Math.round(9 * lod.sk)), c0: S.bark1, H, rng });
  const tiers = Math.max(5, Math.round(S.tiers * (lod.dens > 0.5 ? 1 : 0.7))), C = { x: 0, y: H * 0.52, z: 0, rx: S.R, ry: H * 0.5, rz: S.R };
  const right = new V3(), up = new V3(), nrm = new V3(), sn = new V3();
  for (let i = 0; i < tiers; i++) {
    const t = i / (tiers - 1), y = H * (S.lowStart + (0.96 - S.lowStart) * t), R = S.R * Math.pow(1 - t, S.taper) + 0.5;
    const nb = Math.max(3, Math.round(S.per * (1 - 0.5 * t))), az0 = rng() * TAU + i * 0.9;
    for (let b = 0; b < nb; b++) {
      const az = az0 + b / nb * TAU + (rng() - 0.5) * 0.4, ca = Math.cos(az), sa = Math.sin(az), len = R * rr(rng, 0.82, 1.1);
      const p0 = new V3(0, y, 0), p1 = new V3(ca * len * 0.5, y + S.rise * len * 0.5 + 0.1, sa * len * 0.5), p2 = new V3(ca * len, y + S.rise * len - S.droop * len, sa * len);
      addTube(T, [p0, p1, p2], [0.05 * (1 - t * 0.6), 0.028, 0.01], { sides: Math.max(4, Math.round(5 * lod.sk)), c0: S.branchCol || S.bark1, H, rng, cap: true });
      const m = Math.max(2, Math.round(len / (1.4 / Math.sqrt(lod.dens))));
      for (let j = 0; j < m; j++) {
        const s = (j + 0.55) / m, c = new V3().lerpVectors(p0, p2, s); c.y = lerp(y, p2.y, s * s) + 0.08;
        const w = rr(rng, 1.9, 2.5) * lod.size * lerp(1, 0.75, t), h = w * 1.15;
        up.set(ca, S.rise * 0.6 - S.droop * 1.1, sa).normalize();          // spray points along the (drooping) branch
        const side = right.set(-sa, 0, ca);
        nrm.crossVectors(side, up).normalize();                          // plane tilted up-and-out: seen from the side AND from below
        if (nrm.y < 0) nrm.negate();
        sn.set(ca * 0.55, 0.8, sa * 0.55).normalize();
        const br = lerp(0.62, 1, s) * lerp(0.8, 1.06, t) * (0.92 + 0.16 * rng()), col = [L.tint[0][0] * br, L.tint[0][1] * br, L.tint[0][2] * br], tl = rpick(rng, L.tiles);
        addCardAxes(F, c, side, up, w, h, tl, col, sn, [0, 0, L.flut, L.flut], rng() * TAU, H);
        // second card turned 55 deg about the branch axis so the foliage has depth from every side
        const r2 = new V3().copy(side).multiplyScalar(0.57).addScaledVector(nrm, 0.82).normalize();
        addCardAxes(F, c, r2, up, w * 0.85, h * 0.9, rpick(rng, L.tiles), col.map(v => v * 0.9), sn, [0, 0, L.flut, L.flut], rng() * TAU, H);
        if (j === m - 1) {                       // a card hanging off the tip
          const c2 = c.clone().addScaledVector(up, h * 0.4); c2.y -= 0.4;
          addCardAxes(F, c2, side, up, w * 0.8, h * 0.8, tl, col, sn, [0, 0, L.flut * 1.4, L.flut * 1.4], rng() * TAU, H);
        }
      }
    }
  }
  for (let k = 0; k < 2; k++) {                  // leader spray at the very top
    const a = k * Math.PI / 2 + rng(), c = new V3(0, H - 0.5, 0);
    right.set(Math.cos(a), 0, Math.sin(a)); up.set(0, 1, 0); sn.set(0, 1, 0);
    addCardAxes(F, c, right, up, 1.3 * lod.size, 2.2 * lod.size, rpick(rng, L.tiles), [L.tint[0][0], L.tint[0][1], L.tint[0][2]], sn, [0, 0, L.flut, L.flut], rng() * TAU, H);
  }
  return finish(S, T, F, C);
}

function buildCypress(S, rng, lod) {
  const T = new Mesher(), F = new Mesher(), H = S.H, L = S.leaf, B = { S, T, F, rng, lod, H };
  addTube(T, [new V3(0, -0.1, 0), new V3(0, 0.9, 0)], [0.17, 0.12], { sides: 6, c0: S.bark1, H, rng });
  const cards = Math.round(L.cards * lod.dens), sn = new V3(), n = new V3();
  const lean = new V3((rng() - 0.5) * 0.5, 0, (rng() - 0.5) * 0.5);
  for (let k = 0; k < cards; k++) {
    const t = Math.pow(rng(), 0.92), y = 0.7 + t * (H - 0.7), R = S.R * Math.pow(Math.sin(Math.PI * Math.pow(t, 0.62)), 0.8) * (1 - 0.1 * t) + 0.12;
    const az = rng() * TAU, rho = lerp(0.5, 1, Math.pow(rng(), 0.5)), ca = Math.cos(az), sa = Math.sin(az);
    const lx = lean.x * t * t * H * 0.15, lz = lean.z * t * t * H * 0.15;
    const pos = new V3(lx + ca * R * rho, y, lz + sa * R * rho);
    sn.set(ca, 0.18, sa).normalize(); n.copy(sn).lerp(randUnit(rng), 0.35).normalize();
    const br = lerp(0.52, 1, smooth(0.5, 1, rho)) * lerp(0.75, 1.05, t) * (0.9 + 0.2 * rng()), size = rr(rng, L.size[0], L.size[1]) * lod.size, tt = rng();
    addCard(F, pos, n, size, size * 1.15, rng() * TAU, rpick(rng, L.tiles), [lerp(L.tint[0][0], L.tint[1][0], tt) * br, lerp(L.tint[0][1], L.tint[1][1], tt) * br, lerp(L.tint[0][2], L.tint[1][2], tt) * br], sn, L.flut, rng() * TAU, H);
  }
  return finish(S, T, F, { x: 0, y: H * 0.5, z: 0, rx: S.R, ry: H * 0.5, rz: S.R });
}

function buildPalm(S, rng, lod) {
  const T = new Mesher(), F = new Mesher(), H = S.H, L = S.leaf, B = { S, T, F, rng, lod, H };
  const lx = (rng() - 0.5) * 2.2, lz = (rng() - 0.5) * 2.2, pts = [], rads = [], n = 9;
  for (let i = 0; i <= n; i++) { const u = i / n; pts.push(new V3(lx * u * u, -0.1 + u * H, lz * u * u)); rads.push(lerp(0.2, 0.13, u) * (1 + 0.7 * Math.exp(-u * H / 0.45))); }
  addTube(T, pts, rads, { sides: Math.max(5, Math.round(9 * lod.sk)), colAt: t => lerp3(S.bark1, S.bark2, t), H, rng });
  const top = pts[n], nf = Math.max(8, Math.round(S.fronds * (lod.dens > 0.5 ? 1 : 0.65))), m = 6;
  const sn = new V3();
  for (let f = 0; f < nf; f++) {
    const t = f / (nf - 1), el = lerp(78, 8, Math.pow(t, 0.75)) * DEG + (rng() - 0.5) * 0.18, az = f * 2.39996 + rng() * 0.3, len = rr(rng, 3.5, 4.3) * (0.85 + 0.15 * (1 - t));
    const d = new V3(Math.cos(el) * Math.cos(az), Math.sin(el), Math.cos(el) * Math.sin(az)), p = top.clone().add(new V3(0, 0.15, 0));
    const rows = [], tile = rpick(rng, L.tiles), ph = rng() * TAU, br = rr(rng, 0.85, 1.1), tr = lin('#ffffff');
    for (let k = 0; k <= m; k++) {
      const u = k / m;
      const rt = new V3(-d.z, 0, d.x); if (rt.lengthSq() < 1e-4) rt.set(1, 0, 0); rt.normalize();
      const hw = 1.18 * Math.sin(Math.PI * Math.pow(Math.min(1, u * 1.02 + 0.01), 0.58)) * (0.75 + 0.25 * (1 - t)) + 0.04;
      const droop = hw * 0.42;
      rows.push({ c: p.clone(), l: p.clone().addScaledVector(rt, -hw).add(new V3(0, -droop, 0)), r: p.clone().addScaledVector(rt, hw).add(new V3(0, -droop, 0)), u });
      d.y -= (1.15 + 0.7 * (1 - t) + (k > 2 ? 0.25 : 0)) / m; d.normalize(); p.addScaledVector(d, len / m);
    }
    const r = tileRect(tile);
    const ids = rows.map(rw => [rw.l, rw.c, rw.r].map((q, j) => {
      sn.set(0, 1, 0);
      return F.v(q.x, q.y, q.z, sn.x, sn.y, sn.z, lerp(r[0], r[2], j / 2), lerp(r[1], r[3], rw.u), [br, br, br], bendAt(q.y, H), S.leaf.flut * rw.u * rw.u, ph);
    }));
    for (let k = 0; k < m; k++) { F.quad(ids[k][0], ids[k][1], ids[k + 1][1], ids[k + 1][0]); F.quad(ids[k][1], ids[k][2], ids[k + 1][2], ids[k + 1][1]); }
  }
  return finish(S, T, F, { x: lx * 0.9, y: H, z: lz * 0.9, rx: 3.0, ry: 1.6, rz: 3.0 });
}
const lerp3 = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];

/* willow: after the limbs are grown, hang strands of leaf curtains from them */
function willowPost(B, C) {
  const { S, F, rng, lod, samples } = B, L = S.leaf;
  const ns = Math.round(S.strands * lod.dens), nrm = new V3(), right = new V3(), up = new V3(0, 1, 0), sn = new V3();
  const pool = samples.filter(s => s.p.y > 1.2);
  for (let k = 0; k < ns && pool.length; k++) {
    const s = pool[(rng() * pool.length) | 0], dist = Math.hypot(s.p.x - C.x, s.p.z - C.z), hang = clamp((s.p.y - 0.4) * (rng() < 0.55 ? 1 : rr(rng, 0.45, 0.85)) * (0.45 + 0.55 * smooth(0, 4.5, dist)), 0.8, 6.2), m = Math.max(2, Math.ceil(hang / 1.15));
    const out = new V3(s.p.x - C.x, 0, s.p.z - C.z); if (out.lengthSq() < 0.01) out.set(1, 0, 0); out.normalize();
    const th = Math.atan2(out.z, out.x) + (rng() - 0.5) * 1.4; right.set(Math.cos(th + Math.PI / 2), 0, Math.sin(th + Math.PI / 2));
    const w = rr(rng, 0.85, 1.25) * lod.size, tile = rpick(rng, L.tiles), ph = rng() * TAU, br = rr(rng, 0.78, 1.1);
    for (let j = 0; j < m; j++) {
      const t0 = j / m, t1 = (j + 1) / m, c = new V3(s.p.x + out.x * 0.35 * (t0 + t1) / 2 + Math.sin(ph + t0 * 3) * 0.1, s.p.y - hang * (t0 + t1) / 2, s.p.z + out.z * 0.35 * (t0 + t1) / 2);
      sn.set(out.x * 0.8, 0.25, out.z * 0.8).normalize();
      const shade_ = br * lerp(1.05, 0.7, smooth(0, 1, (s.p.y - c.y) / 5)) * lerp(0.95, 1, rng());
      addCardAxes(F, c, right, up, w, hang / m * 1.04, tile, [L.tint[0][0] * shade_, L.tint[0][1] * shade_, L.tint[0][2] * shade_], sn, [L.flut * Math.pow(t1, 1.3), L.flut * Math.pow(t1, 1.3), L.flut * Math.pow(t0, 1.3), L.flut * Math.pow(t0, 1.3)], ph, S.H);
    }
  }
}

function finish(S, T, F, C) {
  return { trunk: T.geometry(), foliage: F.n ? F.geometry() : null, crown: C };
}

/* ==========================================================================
   3. SPECIES TABLE
   ========================================================================== */
const W = lin('#ffffff'), LEAFG = [lin('#ffffff'), lin('#f0ffd6')];
const lv = (n, start, ang, lenR, radR, up, bend, segs, sides, extra) => Object.assign({ n, start, ang, lenR, radR, up, bend, segs, sides }, extra);
const L0 = (len, r0, r1, segs, sides, bend, extra) => Object.assign({ len, r0, r1, segs, sides, bend, up: 0 }, extra);
const AUTUMN = [['#d6b43a', 3], ['#d9822b', 2], ['#7a5230', 3], ['#a8431f', 1], ['#a8a83a', 2]];

const SP = {
  oak: {
    group: 'temperate', weight: 1.0, scale: [0.8, 1.25], H: 11, bark: 'rough', bark1: lin('#6d5a48'), flare: 0.7,
    levels: [L0(3.6, 0.55, 0.3, 7, 12, 0.05), lv(5, 0.7, [38, 62], [0.9, 1.35], 0.55, 0.3, 0.22, 5, 8, { droop: 0.1 }), lv(4, 0.25, [30, 58], [0.45, 0.7], 0.55, 0.2, 0.3, 4, 6), lv(3, 0.35, [30, 60], [0.45, 0.75], 0.55, 0.1, 0.35, 3, 5)],
    atlas: [{ kind: 'scatter', shape: 'oak', n: 30, L: [34, 46], asp: 0.48, pal: ['#5f9230', '#4f8228', '#6da23a', '#578a2b'], R: 100 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 15, rad: [1.5, 1.1, 1.5], size: [0.95, 1.35], shell: 0.35, flut: 0.07, ao: 0.5, tint: LEAFG, trans: 0.3 },
    fall: { tile: 0, size: [0.13, 0.19], pal: AUTUMN, green: '#5f9230', greenP: 0.5, shed: 1.0 }
  },
  corkoak: {
    group: 'temperate', weight: 0.6, scale: [0.8, 1.2], H: 8, bark: 'rough', bark1: lin('#756252'), flare: 0.6,
    levels: [L0(2.4, 0.42, 0.25, 6, 11, 0.07), lv(5, 0.6, [40, 65], [1.0, 1.5], 0.55, 0.25, 0.28, 4, 7, { droop: 0.05 }), lv(4, 0.3, [30, 60], [0.5, 0.8], 0.55, 0.15, 0.3, 3, 5), lv(3, 0.4, [30, 60], [0.5, 0.8], 0.5, 0.1, 0.3, 3, 4)],
    atlas: [{ kind: 'scatter', shape: 'round', n: 70, L: [18, 26], asp: 0.42, pal: ['#3c6a2a', '#2f5a24', '#47782f'], R: 104 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 15, rad: [1.4, 1.1, 1.4], size: [0.9, 1.3], shell: 0.3, flut: 0.05, ao: 0.5, tint: [lin('#e8f2e0'), lin('#d0e4c4')], trans: 0.2 },
    fall: { tile: 2, size: [0.07, 0.1], pal: [['#7a5a34', 3], ['#5a6a2a', 2], ['#8a6a30', 1]], green: '#3c6a2a', greenP: 0.5, shed: 0.5 }
  },
  maple: {
    group: 'temperate', weight: 0.8, scale: [0.85, 1.2], H: 11, bark: 'rough', bark1: lin('#8a7766'), flare: 0.4, capTip: true, lean: 0.03,
    levels: [L0(5.2, 0.24, 0.1, 7, 10, 0.03), lv(7, 0.42, [28, 52], [0.55, 0.95], 0.45, 0.35, 0.2, 4, 6, {}), lv(4, 0.3, [30, 55], [0.45, 0.75], 0.55, 0.2, 0.3, 3, 5), lv(3, 0.35, [30, 60], [0.5, 0.8], 0.55, 0.1, 0.3, 3, 4)],
    atlas: [{ kind: 'scatter', shape: 'maple', n: 15, L: [44, 60], asp: 0.72, pal: ['#6aa82c', '#5c9a26', '#79b434'], R: 92 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 14, rad: [1.25, 1.1, 1.25], size: [0.8, 1.15], shell: 0.35, flut: 0.07, ao: 0.52, tint: [lin('#ffffff'), lin('#f5ffd8')], trans: 0.35 },
    fall: { tile: 1, size: [0.15, 0.21], pal: [['#d9822b', 3], ['#b83a1c', 3], ['#d6b43a', 2]], green: '#6aa82c', greenP: 0.35, shed: 1.0 }
  },
  birch: {
    group: 'temperate', weight: 0.9, scale: [0.85, 1.2], H: 9, bark: 'birch', bark1: lin('#ffffff'), flare: 0.25, stems: 3, capTip: true, lean: 0.03,
    levels: [L0(7.6, 0.17, 0.05, 7, 8, 0.045), lv(9, 0.34, [26, 50], [0.28, 0.5], 0.45, 0.25, 0.25, 4, 5, { droop: 0.2 }), lv(3, 0.35, [26, 55], [0.4, 0.7], 0.55, 0.05, 0.3, 3, 4, { droop: 0.25 })],
    atlas: [{ kind: 'scatter', shape: ['tri', 'ovate'], n: 70, L: [22, 30], asp: 0.52, pal: ['#6f9c34', '#62902c', '#7eab3c'], R: 104, twig: '#6a5a40' }],
    leaf: { tiles: [0, 1, 2, 3], cards: 8, rad: [1.1, 0.95, 1.1], size: [0.6, 0.85], shell: 0.3, flut: 0.1, ao: 0.55, tint: [lin('#ffffff'), lin('#f0ffd0')], trans: 0.5, mid: true },
    fall: { tile: 2, size: [0.05, 0.075], pal: [['#e0c030', 5], ['#c8a428', 2], ['#8a7030', 1]], green: '#8cb83c', greenP: 0.3, shed: 1.2 }
  },
  poplar: {
    group: 'temperate', weight: 0.7, scale: [0.85, 1.2], H: 14, bark: 'rough', bark1: lin('#9a8c7e'), flare: 0.3, capTip: true, lean: 0.02,
    levels: [L0(12.5, 0.22, 0.05, 9, 9, 0.02), lv(18, 0.12, [14, 30], [0.07, 0.2], 0.4, 0.5, 0.2, 3, 5, { lenT: 0.5 }), lv(2, 0.4, [20, 40], [0.4, 0.7], 0.6, 0.3, 0.2, 2, 4)],
    atlas: [{ kind: 'scatter', shape: 'tri', n: 46, L: [28, 38], asp: 0.62, pal: ['#628f34', '#55822c', '#6e9c3c'], R: 98 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 8, rad: [1.0, 1.5, 1.0], size: [0.65, 0.95], shell: 0.4, flut: 0.09, ao: 0.5, tint: LEAFG, trans: 0.4, mid: true },
    fall: { tile: 2, size: [0.07, 0.1], pal: [['#d8b830', 4], ['#8a7030', 2]], green: '#628f34', greenP: 0.3, shed: 0.9 }
  },
  jacaranda: {
    group: 'garden', weight: 1.15, scale: [0.85, 1.25], H: 8, bark: 'smooth', bark1: lin('#7a6552'), flare: 0.45, lean: 0.07,
    levels: [L0(3.0, 0.24, 0.13, 6, 9, 0.12), lv(5, 0.5, [30, 56], [1.0, 1.6], 0.55, 0.28, 0.3, 5, 6, { droop: 0.05 }), lv(4, 0.3, [30, 56], [0.45, 0.7], 0.55, 0.2, 0.3, 4, 5), lv(3, 0.4, [30, 60], [0.5, 0.8], 0.5, 0.1, 0.3, 3, 4)],
    atlas: [{ kind: 'fern', pal: ['#5f8f3a', '#74a443', '#4f7e30'], rach: 6 }, { kind: 'bloom', pal: ['#8e5cc9', '#7a47b8', '#a67fe0', '#6c3fae'] }],
    leaf: { tiles: [0, 1], alt: { p: 0.96, tiles: [2, 3] }, cards: 26, rad: [1.55, 1.0, 1.55], size: [0.9, 1.25], shell: 0.5, flut: 0.07, ao: 0.62, tint: [lin('#ffffff'), lin('#f4ecff')], trans: 0.45 },
    fall: { tile: 4, size: [0.035, 0.055], pal: [['#8e5cc9', 4], ['#a67fe0', 3], ['#6c3fae', 2]], green: '#6f9a3a', greenP: 0.08, shed: 2.2, vt: [0.35, 0.7] }
  },
  acacia: {
    group: 'savanna', weight: 1.3, scale: [0.85, 1.3], H: 7, bark: 'rough', bark1: lin('#5e4c3e'), flare: 0.5, lean: 0.08,
    levels: [L0(2.6, 0.3, 0.16, 5, 9, 0.12), lv(3, 0.7, [24, 40], [0.9, 1.3], 0.6, 0.18, 0.28, 5, 6, {}), lv(4, 0.35, [38, 64], [0.55, 0.85], 0.55, 0.3, 0.3, 4, 5), lv(3, 0.4, [30, 60], [0.5, 0.85], 0.55, 0.2, 0.3, 3, 4)],
    atlas: [{ kind: 'fern', pal: ['#6ea23a', '#82b646', '#5d9132'], rach: 7 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 24, rad: [2.3, 0.85, 2.3], size: [1.0, 1.5], shell: 0.2, flat: 0.6, flut: 0.07, ao: 0.62, tint: [lin('#ffffff'), lin('#efffcc')], trans: 0.4 },
    fall: { tile: 7, size: [0.12, 0.2], pal: [['#c8b040', 3], ['#8a7a30', 2]], green: '#6ea23a', greenP: 0.3, shed: 0.8 }
  },
  baobab: {
    group: 'savanna', weight: 0.45, scale: [0.8, 1.2], H: 11, bark: 'smooth', bark1: lin('#9b8c78'), flare: 0.35, prof: u => (u < 0.5 ? 1 : lerp(1, 0.5, smooth(0.5, 1, u))) * (0.9 + 0.1 * Math.sin(u * 9)),
    levels: [L0(7.0, 2.1, 1.1, 10, 22, 0.015), lv(8, 0.9, [42, 75], [0.4, 0.65], 0.42, 0.1, 0.25, 4, 8, { droop: 0.04 }), lv(3, 0.3, [30, 62], [0.6, 0.9], 0.6, 0.15, 0.3, 4, 6), lv(3, 0.4, [30, 60], [0.5, 0.8], 0.55, 0.1, 0.3, 3, 4)],
    atlas: [{ kind: 'scatter', shape: 'ovate', n: 40, L: [24, 32], asp: 0.5, pal: ['#6b9c3a', '#5e8c32', '#7aab44'], R: 100 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 7, rad: [1.2, 0.8, 1.2], size: [0.8, 1.1], shell: 0.3, flut: 0.06, ao: 0.58, tint: LEAFG, trans: 0.3 },
    fall: { tile: 2, size: [0.07, 0.1], pal: [['#c8b040', 3], ['#8a7a30', 2]], green: '#6b9c3a', greenP: 0.3, shed: 0.5 }
  },
  eucalyptus: {
    group: 'savanna', weight: 1.0, scale: [0.85, 1.25], H: 15, bark: 'gum', bark1: lin('#ffffff'), flare: 0.4, capTip: false, lean: 0.06,
    colAt: (t, hf) => lerp3(lin('#8c7360'), lin('#f4ecdc'), smooth(0.05, 0.4, hf)),
    levels: [L0(10.0, 0.34, 0.07, 9, 10, 0.07), lv(9, 0.5, [22, 48], [0.3, 0.5], 0.4, 0.3, 0.3, 4, 5, { droop: 0.08 }), lv(3, 0.35, [26, 55], [0.4, 0.7], 0.55, 0.1, 0.3, 3, 4, { droop: 0.15 })],
    atlas: [{ kind: 'scatter', shape: 'lance', n: 16, L: [58, 72], asp: 0.16, pal: ['#6f9e72', '#7fae7c', '#5d8c60'], R: 56, dir: 'down', twig: '#7a5a42' }],
    leaf: { tiles: [0, 1, 2, 3], cards: 12, rad: [1.5, 1.1, 1.5], size: [1.1, 1.6], shell: 0.35, flut: 0.12, ao: 0.6, tint: [lin('#ffffff'), lin('#e8f4e4')], trans: 0.45, mid: true },
    fall: { tile: 5, size: [0.15, 0.22], pal: [['#a89a50', 3], ['#8a6a40', 2], ['#6f9e72', 1]], green: '#6f9e72', greenP: 0.35, shed: 1.2 }
  },
  mango: {
    group: 'savanna', weight: 1.0, scale: [0.85, 1.2], H: 8, bark: 'rough', bark1: lin('#4e4036'), flare: 0.6, lean: 0.04,
    levels: [L0(1.9, 0.42, 0.28, 5, 11, 0.05), lv(6, 0.55, [38, 66], [1.3, 2.0], 0.5, 0.3, 0.25, 4, 7, { droop: 0.05 }), lv(5, 0.25, [30, 58], [0.5, 0.8], 0.55, 0.2, 0.3, 3, 5), lv(3, 0.4, [30, 60], [0.5, 0.8], 0.5, 0.1, 0.3, 3, 4)],
    atlas: [{ kind: 'scatter', shape: 'lance', n: 17, L: [58, 70], asp: 0.2, pal: ['#2f6428', '#3a742e', '#285a24'], R: 62, dir: 'down', twig: '#4a3a22' }, { kind: 'fruit', shape: 'lance', L: [56, 66], asp: 0.2, pal: ['#2f6428', '#3a742e'], R: 62, dir: 'down', twig: '#4a3a22' }],
    leaf: { tiles: [0, 1, 2, 3], cards: 22, rad: [1.9, 1.5, 1.9], size: [0.95, 1.35], shell: 0.3, flut: 0.07, ao: 0.5, tint: [lin('#ffffff'), lin('#e8f6dc')], trans: 0.2 },
    fall: { tile: 5, size: [0.2, 0.3], pal: [['#c0a030', 3], ['#7a5230', 3], ['#a8431f', 1]], green: '#2f6428', greenP: 0.5, shed: 0.9 }
  },
  olive: {
    group: 'garden', weight: 0.8, scale: [0.85, 1.2], H: 5.5, bark: 'rough', bark1: lin('#8a8070'), flare: 0.9, stems: 2, lean: 0.12,
    levels: [L0(2.2, 0.32, 0.18, 7, 9, 0.2), lv(6, 0.45, [30, 62], [1.0, 1.6], 0.55, 0.3, 0.4, 4, 6, { droop: 0.05 }), lv(4, 0.3, [30, 60], [0.5, 0.8], 0.55, 0.2, 0.4, 3, 5), lv(3, 0.4, [30, 60], [0.5, 0.8], 0.5, 0.1, 0.35, 3, 4)],
    atlas: [{ kind: 'scatter', shape: 'lance', n: 80, L: [30, 40], asp: 0.2, pal: ['#7d9274', '#8fa088', '#6c8266', '#a2b09a'], R: 100, dir: 'rand' }],
    leaf: { tiles: [0, 1, 2, 3], cards: 14, rad: [1.2, 0.95, 1.2], size: [0.85, 1.15], shell: 0.3, flut: 0.1, ao: 0.62, tint: [lin('#e8eee4'), lin('#d8e2d2')], trans: 0.35 },
    fall: { tile: 3, size: [0.06, 0.09], pal: [['#a2b09a', 3], ['#8a8a60', 2]], green: '#8fa088', greenP: 0.6, shed: 0.5 }
  },
  willow: {
    group: 'water', weight: 0.7, scale: [0.85, 1.2], H: 11, bark: 'rough', bark1: lin('#5e5040'), flare: 0.8, lean: 0.06, strands: 230, post: willowPost,
    levels: [L0(4.2, 0.45, 0.27, 6, 11, 0.08), lv(6, 0.72, [26, 46], [0.95, 1.3], 0.5, 0.5, 0.2, 5, 7, { droop: 0.55 }), lv(4, 0.3, [28, 55], [0.4, 0.65], 0.55, 0.15, 0.3, 4, 5, { droop: 0.5 }), lv(2, 0.5, [20, 50], [0.5, 0.8], 0.5, 0.0, 0.3, 3, 4, { droop: 0.55 })],
    atlas: [{ kind: 'curtain', pal: ['#86a83a', '#97bb48', '#789a32'] }],
    leaf: { tiles: [0, 1, 2, 3], cards: 5, rad: [1.2, 0.8, 1.2], size: [0.9, 1.2], shell: 0.3, flut: 0.42, ao: 0.6, tint: [lin('#ffffff'), lin('#f2ffc8')], trans: 0.55 },
    fall: { tile: 3, size: [0.09, 0.13], pal: [['#c8c050', 4], ['#a8a040', 2]], green: '#86a83a', greenP: 0.45, shed: 1.3 }
  },
  scotspine: {
    kind: 'pine', group: 'temperate', weight: 0.9, scale: [0.8, 1.15], H: 16, bark: 'rough', bark1: lin('#ffffff'), flare: 0.5, boughs: 12, crownStart: 0.5, boughLen: 0.2,
    colAt0: t => lerp3(lin('#5a4a3e'), lin('#c06a3c'), smooth(0.35, 0.7, t)), bark2: lin('#b8683a'),
    atlas: [{ kind: 'needles', pal: ['#2f5a2a', '#3a6a32', '#27502a'], L: [40, 64], nodes: 15, per: 28 }],
    leaf: { tiles: [0, 1, 2, 3], cards: 22, rad: [1.9, 0.95, 1.9], size: [1.1, 1.6], shell: 0.3, flat: 0.5, flut: 0.07, ao: 0.55, tint: [lin('#ffffff'), lin('#f0ffe0')], trans: 0.25 },
    fall: { tile: 6, size: [0.09, 0.13], pal: [['#a8743a', 4], ['#7a5230', 3], ['#8a8a40', 1]], green: '#3a6a32', greenP: 0.12, shed: 0.35 }
  },
  cedar: {
    kind: 'tiered', group: 'temperate', weight: 0.7, scale: [0.8, 1.2], H: 13, bark1: lin('#4e3e32'), branchCol: lin('#6a5848'), bark: 'rough', R: 5.6, taper: 0.85, tiers: 11, per: 6, lowStart: 0.14, rise: 0.06, droop: 0.12,
    atlas: [{ kind: 'spray', pal: ['#3e6f5c', '#4a7c66', '#37634f'], fur: 22 }],
    leaf: { tiles: [0, 1, 2, 3], flut: 0.07, tint: [lin('#ffffff')] },
    fall: { tile: 6, size: [0.08, 0.12], pal: [['#7a5a3a', 3], ['#5a6a3a', 2]], green: '#3e6f5c', greenP: 0.2, shed: 0.3 }
  },
  spruce: {
    kind: 'tiered', group: 'temperate', weight: 0.8, scale: [0.8, 1.2], H: 12, bark1: lin('#4a3a30'), branchCol: lin('#6a5444'), bark: 'rough', R: 3.4, taper: 0.9, tiers: 14, per: 8, lowStart: 0.08, rise: -0.12, droop: 0.28,
    atlas: [{ kind: 'spray', pal: ['#2c5a3a', '#34663f', '#254f33'], fur: 20 }],
    leaf: { tiles: [0, 1, 2, 3], flut: 0.06, tint: [lin('#f4fff0')] },
    fall: { tile: 6, size: [0.07, 0.1], pal: [['#6a4a30', 3], ['#4a5a30', 2]], green: '#2c5a3a', greenP: 0.2, shed: 0.3 }
  },
  cypress: {
    kind: 'cypress', group: 'garden', weight: 0.85, scale: [0.85, 1.2], H: 9.5, bark: 'rough', bark1: lin('#5a4a3a'), R: 1.45,
    atlas: [{ kind: 'scatter', shape: 'round', n: 260, L: [12, 18], asp: 0.55, pal: ['#2d5a34', '#336640', '#285030', '#3a7044'], R: 108, twig: false, core: 0.9, dir: 'rand' }],
    leaf: { tiles: [0, 1, 2, 3], cards: 520, size: [0.85, 1.15], flut: 0.04, tint: [lin('#ffffff'), lin('#e8f4e0')] },
    fall: { tile: 6, size: [0.05, 0.08], pal: [['#6a5a30', 3], ['#4a5a30', 2]], green: '#2d5a34', greenP: 0.2, shed: 0.2 }
  },
  palm: {
    kind: 'palm', group: 'garden', weight: 0.8, scale: [0.8, 1.2], H: 9, bark: 'palm', bark1: lin('#b0a080'), bark2: lin('#8a7a5e'), fronds: 16,
    atlas: [{ kind: 'frond', pal: ['#4f8a2a', '#5e9a32', '#427a24'] }],
    leaf: { tiles: [0, 1, 2, 3], flut: 0.5, tint: [lin('#ffffff')] },
    fall: { tile: 7, size: [0.5, 0.75], pal: [['#8a6a30', 4], ['#a89040', 2], ['#6a5a28', 1]], green: '#4f8a2a', greenP: 0.05, shed: 0.12, vt: [0.9, 1.4] }
  }
};
Object.keys(SP).forEach(k => { SP[k].id = k; });

/* ==========================================================================
   4. MATERIALS (Lambert + shared wind sway, haze, translucency)
   ========================================================================== */
const SWAY = `
{
  float sc_ = length(modelMatrix[0].xyz);
  vec3 org_ = modelMatrix[3].xyz;
  vec2 sd_ = vec2(-uWind.y, uWind.x);
  float gust_ = 0.5 + 0.5*sin(uTime*0.55 - dot(org_.xz, uWind)*0.045 + dot(org_.xz, sd_)*0.02);
  float ph_ = uTime*1.15 + org_.x*0.31 + org_.z*0.27;
  vec3 dl_ = (vec3(uWind.x, 0.0, uWind.y) * mat3(modelMatrix)) / sc_;
  vec3 sl_ = (vec3(sd_.x, 0.0, sd_.y) * mat3(modelMatrix)) / sc_;
  float s_ = 0.07 + uWindStrength;
  float bend_ = aWind.x * s_ * (0.30 + 0.95*gust_ + 0.12*sin(ph_*2.3));
  transformed += dl_ * bend_ + sl_ * aWind.x * s_ * 0.22 * sin(ph_);
  float fp_ = aWind.z + dot(position, vec3(1.9, 2.7, 1.3));
  vec3 osc_ = vec3(sin(uTime*5.3 + fp_), sin(uTime*4.1 + fp_*1.7 + 1.3), sin(uTime*6.2 + fp_*0.8 + 2.1));
  transformed += (osc_*0.5 + dl_*0.8) * aWind.y * s_ * (0.35 + 0.9*gust_);
}`;
const ATLAS_UV = `
#ifdef USE_UV
  vUv = (uvTransform * vec3(uv, 1.0)).xy;
  vUv = (vUv + vec2(floor(mod(aType, 4.0)), floor(aType / 4.0))) * vec2(0.25, 0.5);
#endif`;
const WPOS = `
#ifdef USE_INSTANCING
  vWPos = (modelMatrix * instanceMatrix * vec4(transformed, 1.0)).xyz;
#else
  vWPos = (modelMatrix * vec4(transformed, 1.0)).xyz;
#endif`;

/* Shared by trees and falling leaves: wind sway (o.sway), leaf-atlas lookup (o.atlas), haze, sun translucency (o.trans). */
export function patchTreeMaterial(mat, o) {
  mat.customProgramCacheKey = () => 'tree' + (o.sway ? 'S' : '') + (o.atlas ? 'A' : '') + (o.trans ? 'T' + o.trans : '');
  mat.onBeforeCompile = shader => {
    Object.keys(SKYU).forEach(k => { shader.uniforms[k] = SKYU[k]; });
    let vs = shader.vertexShader, fs = shader.fragmentShader;
    vs = vs.replace('#include <common>', '#include <common>\nvarying vec3 vWPos; uniform float uTime; uniform vec2 uWind; uniform float uWindStrength;\n' + (o.sway ? 'attribute vec3 aWind;\n' : '') + (o.atlas ? 'attribute float aType;\n' : ''));
    if (o.sway) vs = vs.replace('#include <begin_vertex>', '#include <begin_vertex>\n' + SWAY);
    if (o.atlas) vs = vs.replace('#include <uv_vertex>', ATLAS_UV);
    vs = vs.replace('#include <project_vertex>', '#include <project_vertex>\n' + WPOS);
    fs = fs.replace('#include <common>', '#include <common>\nvarying vec3 vWPos; uniform vec3 uSunLight;\n' + GLSL_SKY);
    if (o.trans) fs = fs.replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
      { float bl_ = pow(max(dot(normalize(vWPos - cameraPosition), uSunDir), 0.0), 4.0);
        totalEmissiveRadiance += diffuseColor.rgb * uSunLight * ${o.trans.toFixed(2)} * bl_ * smoothstep(-0.02, 0.15, uSunDir.y); }`);
    fs = fs.replace('#include <fog_fragment>', GLSL_FOG);
    shader.vertexShader = vs; shader.fragmentShader = fs;
  };
  return mat;
}

/* ==========================================================================
   5. SCATTER + SCENE OBJECTS
   ========================================================================== */
const hash2 = (x, z) => { const s = Math.sin(x * 127.1 + z * 311.7) * 43758.5453; return s - Math.floor(s); };
function vnoise(x, z) {
  const ix = Math.floor(x), iz = Math.floor(z); let fx = x - ix, fz = z - iz; fx = fx * fx * (3 - 2 * fx); fz = fz * fz * (3 - 2 * fz);
  return lerp(lerp(hash2(ix, iz), hash2(ix + 1, iz), fx), lerp(hash2(ix, iz + 1), hash2(ix + 1, iz + 1), fx), fz);
}

export function createTrees({ scene, terrainH, colliders = [], coarse = false, extras = [], glb = null }) {
  const group = new THREE.Group(); group.name = 'trees'; scene.add(group);
  const LODS = [{ dens: 1, size: 1, sk: 1 }, { dens: 0.3, size: 1.6, sk: 0.4, minSides: 3, noTwigs: true }];
  const lib = {}, barkMats = {}, foliageMats = {};

  const barkMat = kind => barkMats[kind] || (barkMats[kind] = patchTreeMaterial(new THREE.MeshLambertMaterial({ map: barkTexture(kind), vertexColors: true }), { sway: true }));
  const foliageMat = id => foliageMats[id] || (foliageMats[id] = patchTreeMaterial(new THREE.MeshLambertMaterial({
    map: leafTexture(paintAtlas(SP[id].atlas, 1000 + id.length * 37 + id.charCodeAt(0))), vertexColors: true, side: THREE.DoubleSide, alphaTest: 0.4
  }), { sway: true, trans: SP[id].leaf.trans || 0.3 }));

  function variant(id, v, l) {
    const key = id + v + l; if (lib[key]) return lib[key];
    const S = SP[id], rng = mulberry32(7919 * (v + 1) + id.length * 131 + id.charCodeAt(1) * 17 + l);
    const f = S.kind === 'pine' ? buildPine : S.kind === 'tiered' ? buildTiered : S.kind === 'cypress' ? buildCypress : S.kind === 'palm' ? buildPalm : buildBroadleaf;
    return (lib[key] = f(S, rng, LODS[l]));
  }

  /* ---- Phase 6: species replaced by GLB models (?glb=1). Placement below still uses the code-built sizes, so trees stand
     in exactly the same spots with and without GLB; only the geometry and the two textures change. ---- */
  const real = (glb && glb.trees) || {};
  const toCanvas = (img, tint) => {
    const c = document.createElement('canvas'); c.width = img.width; c.height = img.height; const g = c.getContext('2d'); g.drawImage(img, 0, 0);
    if (tint) {                                                         // recolour, keeping the alpha shape (jacaranda)
      const d = g.getImageData(0, 0, c.width, c.height), p = d.data, rgb = [1, 3, 5].map(i => parseInt(tint.slice(i, i + 2), 16));
      for (let i = 0; i < p.length; i += 4) { p[i] = rgb[0]; p[i + 1] = rgb[1]; p[i + 2] = rgb[2]; }
      g.putImageData(d, 0, 0);
    }
    return c;
  };
  Object.keys(real).forEach(id => {
    if (!SP[id]) return;
    const r = real[id], bark = new THREE.CanvasTexture(toCanvas(r.barkImage));
    bark.encoding = THREE.sRGBEncoding; bark.wrapS = bark.wrapT = THREE.RepeatWrapping; bark.anisotropy = 4;
    barkMats['glb:' + id] = patchTreeMaterial(new THREE.MeshLambertMaterial({ map: bark, vertexColors: true }), { sway: true });
    foliageMats[id] = patchTreeMaterial(new THREE.MeshLambertMaterial({ map: leafTexture(toCanvas(r.leafImage, r.tint)), vertexColors: true, side: THREE.DoubleSide, alphaTest: 0.4 }), { sway: true, trans: SP[id].leaf.trans || 0.3 });
  });
  const barkOf = id => real[id] ? barkMats['glb:' + id] : barkMat(SP[id].bark);
  const shown = (id, v, l) => real[id] ? real[id].lods[l] : variant(id, v, l);

  /* ---- choose where trees go ---- */
  const rng = mulberry32(20261009), placed = [], cell = 9, grid = new Map();
  const cellKey = (x, z) => ((Math.floor(x / cell) + 100) * 1000 + Math.floor(z / cell) + 100);
  const cosR = Math.cos(HOUSE.rot), sinR = Math.sin(HOUSE.rot);
  const toLocal = (x, z) => { const dx = x - HOUSE.x, dz = z - HOUSE.z; return { lx: dx * cosR - dz * sinR, lz: dx * sinR + dz * cosR }; };
  const blocked = (x, z) => {
    if (Math.abs(x - 20) < 92 && Math.abs(z + 144) < 85) return true;            // KOPALA City: the whole district inside the ring road (cityplan.js)
    const l = toLocal(x, z);
    if (Math.abs(l.lx) < HOUSE.padHalf + 6 && Math.abs(l.lz) < HOUSE.padHalf + 6) return true;               // house + yard
    if (Math.abs(l.lx - HOUSE.doorX) < 5 && l.lz > 0 && l.lz < 58) return true;                              // the approach, kept open
    if (inHotel(x, z, 4) || seaD(x, z) > -28 || nearBillboard(x, z, 5)) return true;                                             // Samfya sand + water, billboards
    if (wildNoTree(x, z)) return true;                                                                        // haunted clearing, high rock, the trail
    if (parkKeepClear(x, z, 2)) return true;                                                                  // lake, stream, stone paths and park props
    if (roadKeepClear(x, z, 0)) return true;                                                                  // the roads and the coffee shop site
    return false;
  };
  const ids = Object.keys(SP), groupMul = (g, x, z) => {
    const a = vnoise(x * 0.008 + 50, z * 0.008), b = vnoise(x * 0.015, z * 0.015 + 90), c = vnoise(x * 0.012 + 20, z * 0.012 + 20);
    return g === 'temperate' ? 0.35 + 1.1 * a : g === 'savanna' ? 0.35 + 1.1 * (1 - a) : g === 'garden' ? 0.3 + 1.4 * b : 0.05 + 2.4 * smooth(0.55, 0.78, c);
  };
  function pick(x, z) {
    const wet = 1 + 7 * (1 - smooth(5, 26, streamNearest(x, z).d));                 // willows gather along the stream
    let tot = 0; const w = ids.map(id => { const v = SP[id].weight * groupMul(SP[id].group, x, z) * (SP[id].group === 'water' ? wet : 1); tot += v; return v; });
    let r = rng() * tot; for (let i = 0; i < ids.length; i++) { r -= w[i]; if (r <= 0) return ids[i]; }
    return ids[0];
  }
  function tryPlace(id, x, z, force) {
    if (force ? roadNearest(x, z) < 3.3 : roadKeepClear(x, z, 0.5)) return false;                                 // never in the road
    if (inHotel(x, z, 3) || wildNoTree(x, z) || seaD(x, z) > -28 || nearBillboard(x, z, 4)) return false;
    const S = SP[id], sc = rr(rng, S.scale[0], S.scale[1]), v = rng() < 0.5 ? 0 : 1, info = variant(id, v, 0);
    const R = Math.max(info.crown.rx, info.crown.rz) * sc * 0.62;
    if (!force) {
      const gx = Math.floor(x / cell), gz = Math.floor(z / cell);
      for (let i = -2; i <= 2; i++) for (let j = -2; j <= 2; j++) {
        const arr = grid.get(((gx + i) + 100) * 1000 + (gz + j) + 100); if (!arr) continue;
        for (const o of arr) if (Math.hypot(o.x - x, o.z - z) < (o.R + R) * 0.8) return false;
      }
    }
    const t = { id, x, z, y: Math.min(terrainH(x, z), terrainH(x + 0.4, z), terrainH(x - 0.4, z), terrainH(x, z + 0.4), terrainH(x, z - 0.4)) - 0.12, sc, v, yaw: rng() * TAU, R, info };
    placed.push(t); const k = cellKey(x, z); (grid.get(k) || grid.set(k, []).get(k)).push(t);
    return true;
  }
  /* a couple of showpiece trees framing the house */
  [['jacaranda', -15, 30], ['jacaranda', 17, 38], ['mango', 14, 24], ['acacia', -26, 52]].forEach(([id, lx, lz]) => {
    const w = houseToWorld(lx, lz); tryPlace(id, w.x, w.z, true);
  });
  extras.forEach(([id, x, z]) => { if (Math.abs(x - 20) >= 92 || Math.abs(z + 144) >= 85) tryPlace(id, x, z, true); });   // forced extras (coffee shop trees etc.), never inside NEW CITY
  /* the park's framing trees (see the illustration): purple jacarandas, autumn maples and poplars, willows by the water */
  {
    const prng = mulberry32(5150), mix = ['jacaranda', 'jacaranda', 'maple', 'willow', 'poplar', 'mango', 'jacaranda', 'maple', 'birch', 'oak'];
    for (let i = 0, n = 0; i < 400 && n < (coarse ? 26 : 44); i++) {
      const th = prng() * Math.PI * 2, q = 1.78 + prng() * 0.95, p = lakePoint(th, q);
      if (parkKeepClear(p.x, p.z, 1.5)) continue;
      if (tryPlace(mix[(prng() * mix.length) | 0], p.x, p.z, false)) n++;
    }
    for (let i = 0, n = 0; i < 200 && n < 10; i++) {                               // willows trailing their fronds over the stream and the lake mouth
      const th = -0.3 + (prng() - 0.5) * 1.3, q = 1.55 + prng() * 0.5, p = lakePoint(th, q);
      if (streamNearest(p.x, p.z).d < 8.5 || parkKeepClear(p.x, p.z, 0.5)) continue;
      if (tryPlace('willow', p.x, p.z, false)) n++;
    }
  }
  const target = coarse ? 300 : 560, lim = HALF - 20;       // 1000 m map (was 640 m): more trees, but the town and its lanes take much of the land
  for (let a = 0; a < 14000 && placed.length < target; a++) {
    const x = (rng() * 2 - 1) * lim, z = (rng() * 2 - 1) * lim;
    if (blocked(x, z)) continue;
    const f = vnoise(x * 0.012, z * 0.012) * 0.65 + vnoise(x * 0.034, z * 0.034) * 0.35;
    if (rng() > 0.1 + 0.9 * smooth(0.36, 0.64, f)) continue;
    tryPlace(pick(x, z), x, z, false);
  }

  /* the code-built geometry of replaced species was only needed for sizing: let it go (it would never reach the GPU,
     so it would never be released from JavaScript memory) */
  Object.keys(lib).forEach(k => { if (Object.keys(real).some(id => k.startsWith(id))) delete lib[k]; });
  placed.forEach(t => { if (real[t.id]) t.info = { crown: t.info.crown }; });

  /* ---- scene objects: 2 LOD groups per tree sharing cached geometry ---- */
  const list = [];
  placed.forEach(t => {
    const S = SP[t.id], g = new THREE.Group();
    g.position.set(t.x, t.y, t.z); g.rotation.y = t.yaw; g.scale.setScalar(t.sc); g.updateMatrix(); g.matrixAutoUpdate = false;
    const lods = [0, 1].map(l => {
      const info = shown(t.id, t.v, l), lg = new THREE.Group();
      const tm = new THREE.Mesh(info.trunk, barkOf(t.id)); tm.castShadow = l === 0; lg.add(tm);
      if (info.foliage) { const fm = new THREE.Mesh(info.foliage, foliageMat(t.id)); fm.castShadow = l === 0; lg.add(fm); }
      lg.visible = false; g.add(lg); return lg;
    });
    group.add(g);
    const c = (real[t.id] || t.info).crown, ca = Math.cos(t.yaw), sa = Math.sin(t.yaw);
    t.group = g; t.lods = lods; t.lod = -1; t.shadow1 = false;
    t.crown = { x: t.x + (c.x * ca + c.z * sa) * t.sc, y: t.y + c.y * t.sc, z: t.z + (-c.x * sa + c.z * ca) * t.sc, rx: c.rx * t.sc, ry: c.ry * t.sc, rz: c.rz * t.sc };
    t.fall = S.fall; t.hgt = (c.y + c.ry) * t.sc;
    t.bark = S.bark;
    const lv0 = S.levels && S.levels[0], tr = (lv0 ? lv0.r0 : S.id === 'palm' ? 0.16 : S.id === 'cypress' ? 0.14 : S.id === 'scotspine' ? 0.28 : 0.22) * t.sc;
    const h = Math.max(0.28, tr * 0.9); colliders.push({ x0: t.x - h, x1: t.x + h, z0: t.z - h, z1: t.z + h });
    list.push(t);
  });

  /* ---- far trees: one camera-facing card each, all 270 in ONE draw call ----
     Every species/variant in use is photographed once at start-up (its simplified mesh, unlit colours, straight on) into a
     tile of one small atlas. Beyond the mid distance a tree is just that picture on a quad that turns to face the camera
     about its trunk. It is lit like a crown seen from that side (the shading normal leans toward the viewer), takes the
     same haze as everything else, casts no shadow and costs 2 triangles. */
  let imp = null;
  function bakeImpostors(renderer, tile = 128) {
    if (imp) return imp;
    const COLS = 8, keys = [], seen = new Map();
    list.forEach(t => { const k = t.id + '|' + t.v; if (!seen.has(k)) { seen.set(k, keys.length); keys.push([t.id, t.v]); } t.tile = seen.get(k); });
    const rows = Math.max(1, Math.ceil(keys.length / COLS)), rt = new THREE.WebGLRenderTarget(COLS * tile, rows * tile, { minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, generateMipmaps: false, depthBuffer: true });
    const bscene = new THREE.Scene(), cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0.1, 200), dims = [];
    const flat = {}, flatMat = (key, map, leaf) => flat[key] || (flat[key] = new THREE.MeshBasicMaterial(Object.assign({ map, vertexColors: true, toneMapped: false, fog: false }, leaf ? { alphaTest: 0.4, side: THREE.DoubleSide } : {})));
    const oldTarget = renderer.getRenderTarget(), oldAuto = renderer.autoClear, oldCol = renderer.getClearColor(new THREE.Color()), oldA = renderer.getClearAlpha();
    renderer.autoClear = false; renderer.setClearColor(0x2c3a1c, 0);
    rt.scissorTest = false; rt.viewport.set(0, 0, rt.width, rt.height); renderer.setRenderTarget(rt); renderer.clear();
    rt.scissorTest = true;
    keys.forEach(([id, v], i) => {
      const info = shown(id, v, 1), bb = new THREE.Box3();
      [info.trunk, info.foliage].forEach(g => { if (g) { if (!g.boundingBox) g.computeBoundingBox(); bb.union(g.boundingBox); } });
      const r = Math.max(-bb.min.x, bb.max.x, -bb.min.z, bb.max.z) * 1.02, y0 = Math.min(0, bb.min.y), y1 = bb.max.y * 1.01;
      const tm = new THREE.Mesh(info.trunk, flatMat('b' + barkOf(id).uuid, barkOf(id).map, false)); bscene.add(tm);
      const fm = info.foliage ? new THREE.Mesh(info.foliage, flatMat('f' + id, foliageMat(id).map, true)) : null; if (fm) bscene.add(fm);
      cam.left = -r; cam.right = r; cam.top = y1; cam.bottom = y0; cam.near = 0.1; cam.far = 4 * r + 20; cam.position.set(0, 0, 2 * r + 10); cam.updateProjectionMatrix(); cam.updateMatrixWorld();
      const x = (i % COLS) * tile, y = Math.floor(i / COLS) * tile;
      rt.viewport.set(x, y, tile, tile); rt.scissor.set(x, y, tile, tile); renderer.setRenderTarget(rt); renderer.render(bscene, cam);
      bscene.remove(tm); if (fm) bscene.remove(fm);
      dims.push({ w: 2 * r, h: y1 - y0, y0 });
    });
    renderer.setRenderTarget(oldTarget); renderer.autoClear = oldAuto; renderer.setClearColor(oldCol, oldA);
    Object.values(flat).forEach(m => m.dispose());

    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.Float32BufferAttribute([-0.5, 0, 0, 0.5, 0, 0, 0.5, 1, 0, -0.5, 1, 0], 3));
    geo.setAttribute('normal', new THREE.Float32BufferAttribute([0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0], 3));
    geo.setAttribute('uv', new THREE.Float32BufferAttribute([0, 0, 1, 0, 1, 1, 0, 1], 2));
    geo.setIndex([0, 1, 2, 0, 2, 3]);
    const tiles = new Float32Array(list.length); list.forEach((t, i) => { tiles[i] = t.tile; });
    geo.setAttribute('aTile', new THREE.InstancedBufferAttribute(tiles, 1));
    const mat = new THREE.MeshLambertMaterial({ map: rt.texture, color: 0xb4b4b4, alphaTest: 0.22 });   // a little darker than the flat photo: real crowns shade themselves; low alpha cut keeps thin crowns full
    mat.customProgramCacheKey = () => 'treeImpostor';
    mat.onBeforeCompile = shader => {
      Object.keys(SKYU).forEach(k => { shader.uniforms[k] = SKYU[k]; });
      shader.vertexShader = shader.vertexShader
        .replace('#include <common>', '#include <common>\nvarying vec3 vWPos; attribute float aTile;')
        .replace('#include <uv_vertex>', `#ifdef USE_UV\n  vUv = (uv + vec2(mod(aTile, ${COLS}.0), floor(aTile / ${COLS}.0))) / vec2(${COLS}.0, ${rows}.0);\n#endif`)
        .replace('#include <defaultnormal_vertex>', `
          vec3 org_ = (modelMatrix * vec4(instanceMatrix[3].xyz, 1.0)).xyz;
          vec2 tc_ = cameraPosition.xz - org_.xz; tc_ /= max(length(tc_), 0.001);
          vec3 transformedNormal = normalize((viewMatrix * vec4(tc_.x * 0.7, 0.72, tc_.y * 0.7, 0.0)).xyz);`)
        .replace('#include <project_vertex>', `
          vec3 wp_ = org_ + vec3(tc_.y, 0.0, -tc_.x) * (position.x * length(instanceMatrix[0].xyz)) + vec3(0.0, position.y * length(instanceMatrix[1].xyz), 0.0);
          vec4 mvPosition = viewMatrix * vec4(wp_, 1.0);
          gl_Position = projectionMatrix * mvPosition;
          vWPos = wp_;`);
      shader.fragmentShader = shader.fragmentShader
        .replace('#include <common>', '#include <common>\nvarying vec3 vWPos; uniform vec3 uSunLight;\n' + GLSL_SKY)
        .replace('#include <fog_fragment>', GLSL_FOG);
    };
    const mesh = new THREE.InstancedMesh(geo, mat, list.length); mesh.name = 'treeImpostors'; mesh.frustumCulled = false; mesh.castShadow = false; mesh.receiveShadow = false;
    const m4 = new THREE.Matrix4();
    list.forEach((t, i) => { m4.makeScale(0, 0, 0); mesh.setMatrixAt(i, m4); });
    group.add(mesh);
    imp = { mesh, rt, dims, m4 };
    list.forEach(t => { t.lod = -1; }); acc = 1;
    return imp;
  }
  function setImpostor(i, t, on) {
    if (!imp) return;
    const d = imp.dims[t.tile], e = imp.m4.elements;
    imp.m4.identity();
    if (on) { e[0] = d.w * t.sc; e[5] = d.h * t.sc; e[12] = t.x; e[13] = t.y + d.y0 * t.sc; e[14] = t.z; } else { e[0] = e[5] = e[10] = 0; e[12] = t.x; e[13] = t.y; e[14] = t.z; }
    imp.mesh.setMatrixAt(i, imp.m4); imp.mesh.instanceMatrix.needsUpdate = true;
  }

  /* ---- per-frame: level of detail by distance (0 full · 1 simplified · 2 impostor card) ---- */
  let fullDist = coarse ? 24 : 44, midDist = coarse ? 90 : 150, shadowDist = 34, acc = 1;
  function update(dt, elapsed, cam) {
    acc += dt; if (acc < 0.2) return; acc = 0;
    for (let i = 0; i < list.length; i++) {
      const t = list[i], d = Math.hypot(t.x - cam.x, t.z - cam.z), h = t.R * 0.5;
      /* 3 m of hysteresis so a tree on the boundary does not flip back and forth as you shuffle about */
      let want = d < fullDist + h ? 0 : d < midDist + h || !imp ? 1 : 2;
      if (want !== t.lod && t.lod >= 0) { const edge = (Math.min(want, t.lod) === 0 ? fullDist : midDist) + h; if (Math.abs(d - edge) < 3) want = t.lod; }
      if (want !== t.lod) {
        t.lods[0].visible = want === 0; t.lods[1].visible = want === 1;
        if ((want === 2) !== (t.lod === 2) || t.lod < 0) setImpostor(i, t, want === 2);
        t.lod = want;
      }
      const sh = want === 1 && d < shadowDist + t.R;
      if (sh !== t.shadow1) { t.shadow1 = sh; t.lods[1].children.forEach(m => { m.castShadow = sh; }); }
    }
  }
  /* s = quality.js settings: treeFull / treeMid distances (m) and the shadow box half-width */
  function setQuality(s) {
    if (typeof s === 'number') s = [{ treeFull: 24, treeMid: 90 }, { treeFull: 44, treeMid: 150 }, { treeFull: 70, treeMid: 220 }][clamp(s, 0, 2)];
    fullDist = s.treeFull; midDist = s.treeMid; shadowDist = (s.shadowBox || 30) * 1.45; acc = 1;
  }
  const stats = () => { const c = [0, 0, 0]; list.forEach(t => { if (t.lod >= 0) c[t.lod]++; }); return { full: c[0], mid: c[1], card: c[2] }; };
  /* how much tree cover is near (x,z): used by the wind audio for foliage rustle */
  function countNear(x, z, r) { let s = 0; for (const t of list) { const d = Math.hypot(t.x - x, t.z - z); if (d < r) s += (1 - d / r) * Math.min(2.5, (t.crown.rx * t.crown.ry) / 30); } return s; }

  return { group, list, update, setQuality, countNear, bakeImpostors, stats, species: SP, build: variant, blocked };
}
