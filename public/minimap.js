/* ==========================================================================
   minimap.js — a round heading-up minimap (top-right) that doubles as a full north-up map.
   Click it (or press M) to enlarge, again to shrink. The static map (hill shading, lake, stream, roads,
   trees, house, park, coffee shop) is painted once into an off-screen canvas at 2 px per metre; each
   frame only the crop around you is drawn, plus your arrow and the labels.
   createMinimap({ terrainH, trees, getPlayer, getYaw }) -> { update(dt), toggle(big), setBig }
   ========================================================================== */
import { HOUSE, VILLA, villaBox, SIZE, HALF, TAU, clamp, smooth, HOTEL, HOTEL_B, HOTEL_POOL } from './config.js';
import { BODY, POOL, UF } from './villaplan.js';
import { LC, RING_Q, STREAM_FINE, lakePoint, lakeQ, streamNearest, seaD, BEACH_W } from './parkfield.js';
import { plan as townPlan, STREET, LANE } from './townplan.js';
import { ROADS, ROAD_NAMES, ROAD, COFFEE, coffeeBox, MALL, mallBox, CABINS, cabinBox } from './layout.js';
import { MOUNTAIN, HOLLOW, TRAIL, CAVE_SITES, wildPaint } from './wilds.js';

const PPM = 2;                                            // static map pixels per metre

function paintStatic(terrainH, trees) {
  const N = SIZE * PPM, c = document.createElement('canvas'); c.width = c.height = N;
  const g = c.getContext('2d');
  /* 1. hill-shaded ground + water, sampled every 2 m and stretched up */
  const G = SIZE / 2, small = document.createElement('canvas'); small.width = small.height = G;
  const sg = small.getContext('2d'), img = sg.createImageData(G, G);
  const W2 = G + 2, hg = new Float32Array(W2 * W2);                                // one terrainH per cell (plus a 1-cell border for the slopes)
  for (let j = 0; j < W2; j++) for (let i = 0; i < W2; i++) hg[j * W2 + i] = terrainH(-HALF + (i - 0.5) * 2, -HALF + (j - 0.5) * 2);
  for (let j = 0; j < G; j++) for (let i = 0; i < G; i++) {
    const x = -HALF + (i + 0.5) * 2, z = -HALF + (j + 0.5) * 2, c = (j + 1) * W2 + i + 1;
    const h = hg[c], hx = hg[c + 1] - hg[c - 1], hz = hg[c + W2] - hg[c - W2];
    const shade = clamp(1 - (hx + hz) * 0.8, 0.7, 1.25);                              // light from the north-west
    let r = 96, gr = 138, b = 66;
    const warm = smooth(-1, 3, h) * 0.5; r += warm * 30; gr += warm * 6;
    const lq = lakeQ(x, z), sn = lq < 3 || x > -150 ? streamNearest(x, z).d : 99;
    const sea = seaD(x, z), water = lq < 1.0 || sn < 2.4 || sea > 0;
    const wp = wildPaint(x, z);
    if (wp.rock > 0) { const hi = smooth(10, 90, h); r += (132 + hi * 70 - r) * wp.rock; gr += (116 + hi * 66 - gr) * wp.rock; b += (94 + hi * 66 - b) * wp.rock; }
    if (wp.dead > 0) { r += (44 - r) * wp.dead; gr += (46 - gr) * wp.dead; b += (46 - b) * wp.dead; }
    if (water) { r = 62; gr = 120; b = 176; }
    else if (sea > -BEACH_W) { r = 224; gr = 203; b = 146; }
    else if (lq < 1.12 || sn < 3.4) { r = 196; gr = 184; b = 140; }                  // sandy shore
    const k = water ? 1 : shade, o = (j * G + i) * 4;
    img.data[o] = clamp(r * k, 0, 255); img.data[o + 1] = clamp(gr * k, 0, 255); img.data[o + 2] = clamp(b * k, 0, 255); img.data[o + 3] = 255;
  }
  sg.putImageData(img, 0, 0);
  g.imageSmoothingEnabled = true; g.imageSmoothingQuality = 'high'; g.drawImage(small, 0, 0, N, N);
  const P = (x, z) => [(x + HALF) * PPM, (z + HALF) * PPM];
  const line = (pts, w, col, cap = 'round') => { g.beginPath(); pts.forEach((p, i) => { const [x, y] = P(p.x, p.z); i ? g.lineTo(x, y) : g.moveTo(x, y); }); g.lineWidth = w; g.strokeStyle = col; g.lineCap = cap; g.lineJoin = 'round'; g.stroke(); };

  /* 2. trees */
  if (trees && trees.list) trees.list.forEach(t => { const [x, y] = P(t.x, t.z), r = Math.max(2.2, Math.min(7, (t.R || 3) * PPM * 0.5)); g.fillStyle = 'rgba(32,82,40,0.75)'; g.beginPath(); g.arc(x, y, r, 0, TAU); g.fill(); });
  line(TRAIL, 2.4 * PPM, '#d8a766');
  CAVE_SITES.forEach(c => { const [x, y] = P(c.x + c.ix * 5, c.z + c.iz * 5); g.fillStyle = '#17120e'; g.beginPath(); g.arc(x, y, 3 * PPM, 0, TAU); g.fill(); });
  /* 3. stream + lake outline + stone ring path */
  line(STREAM_FINE, 5.5 * PPM, '#3f78b4');
  g.beginPath(); for (let i = 0; i <= 64; i++) { const p = lakePoint(i / 64 * TAU, 1.0), [x, y] = P(p.x, p.z); i ? g.lineTo(x, y) : g.moveTo(x, y); } g.closePath(); g.fillStyle = '#3f78b4'; g.fill();
  g.beginPath(); for (let i = 0; i <= 96; i++) { const p = lakePoint(i / 96 * TAU, RING_Q), [x, y] = P(p.x, p.z); i ? g.lineTo(x, y) : g.moveTo(x, y); } g.closePath(); g.lineWidth = 2.2 * PPM; g.strokeStyle = 'rgba(214,200,164,0.9)'; g.stroke();
  /* 4. roads: pale casing, dark tarmac, dashed centre line */
  ROAD_NAMES.forEach(n => line(ROADS[n], (ROAD.halfW * 2 + 2.6) * PPM, '#e8dfc6'));
  ROAD_NAMES.forEach(n => line(ROADS[n], ROAD.halfW * 2 * PPM, '#43464c'));
  g.setLineDash([5 * PPM, 6 * PPM]); ROAD_NAMES.forEach(n => line(ROADS[n], 0.5 * PPM, 'rgba(238,214,120,0.9)', 'butt')); g.setLineDash([]);
  /* 4b. Phase 2: the town streets, dirt lanes, plazas, football ground, fields and every building */
  { const T = townPlan(), seg = (a, b, w, c) => line([{ x: a[0], z: a[1] }, { x: b[0], z: b[1] }], w, c), rr = (r, fill, stroke) => { const [x, y] = P(r.x, r.z); g.fillStyle = fill; g.fillRect(x - r.hx * PPM, y - r.hz * PPM, r.hx * 2 * PPM, r.hz * 2 * PPM); if (stroke) { g.strokeStyle = stroke; g.lineWidth = 1.2; g.strokeRect(x - r.hx * PPM, y - r.hz * PPM, r.hx * 2 * PPM, r.hz * 2 * PPM); } };
    T.fields.forEach((f, i) => rr(f, i % 2 ? '#a99a52' : '#6f8f3c'));
    rr({ x: T.sports.pitch.x, z: T.sports.pitch.z, hx: T.sports.pitch.hw, hz: T.sports.pitch.hd }, '#58a54a', '#f3efe4');
    T.lanes.forEach(l => line(l.pts.map(p => ({ x: p[0], z: p[1] })), LANE.halfW * 2 * PPM, '#c9a073'));
    const hwid = STREET.halfW * 2 + STREET.walk * 2;
    T.streets.axis.forEach(s => seg(s.a, s.b, (hwid + 1) * PPM, '#e8dfc6')); T.links.forEach(l => line(l.map(p => ({ x: p[0], z: p[1] })), (hwid + 1) * PPM, '#e8dfc6'));
    T.streets.axis.forEach(s => seg(s.a, s.b, STREET.halfW * 2 * PPM, '#43464c')); T.links.forEach(l => line(l.map(p => ({ x: p[0], z: p[1] })), STREET.halfW * 2 * PPM, '#43464c'));
    T.plazas.forEach(q => rr(q, '#cfc4a8'));
    T.town.forEach(b => { const q = Math.abs(Math.sin(b.rot)) > 0.5; rr({ x: b.x, z: b.z, hx: q ? b.hd : b.hw, hz: q ? b.hw : b.hd }, b.kind === 'church' || b.kind === 'mosque' ? '#e8e2d2' : '#8d8f98', '#f3efe4'); });
    T.houses.forEach(h => { const q = Math.abs(Math.sin(h.rot)) > 0.5; rr({ x: h.x, z: h.z, hx: q ? h.hd : h.hw, hz: q ? h.hw : h.hd }, '#b9795a', '#f3efe4'); }); }
  /* 5. buildings: house, coffee shop + car park */
  { const [x, y] = P(HOUSE.x, HOUSE.z); g.save(); g.translate(x, y); g.fillStyle = '#6b6f78'; g.strokeStyle = '#f3efe4'; g.lineWidth = 2; g.fillRect(-10 * PPM, -10.4 * PPM, 20 * PPM, 20.8 * PPM); g.strokeRect(-10 * PPM, -10.4 * PPM, 20 * PPM, 20.8 * PPM); g.restore(); }
  { const lot = coffeeBox(0, 20.25, 17, 7), b = coffeeBox(0, 0, COFFEE.hw, COFFEE.hd), pa = coffeeBox(0, 9.1, 14.5, 3.4);
    const rect = (bx, fill, stroke) => { const [x, y] = P(bx.x, bx.z); g.fillStyle = fill; g.fillRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); if (stroke) { g.strokeStyle = stroke; g.lineWidth = 2; g.strokeRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); } };
    rect(lot, '#4a4d52'); rect(pa, '#bdb8a8'); rect(b, '#8a5a36', '#f3efe4'); }
  { /* log cabins: roof + porch */
    CABINS.forEach(c => { const b = cabinBox(c, 0, 0, 4.2, 3.2), pb = cabinBox(c, 0, 4.2, 3.1, 1.2), r = (bx, fill, stroke) => { const [x, y] = P(bx.x, bx.z); g.fillStyle = fill; g.fillRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); if (stroke) { g.strokeStyle = stroke; g.lineWidth = 1.5; g.strokeRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); } }; r(pb, '#b78a55'); r(b, '#6a4630', '#f3efe4'); });
  }
  { /* YOUR HOUSE = the Expensive House (the Villa): fenced plot, lawn, pool, house with the rounded upper-floor corner, gate */
    const rect = (bx, fill, stroke, lw = 2) => { const [x, y] = P(bx.x, bx.z); g.fillStyle = fill; g.fillRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); if (stroke) { g.strokeStyle = stroke; g.lineWidth = lw; g.strokeRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); } };
    const L = VILLA.plot, mid = (a, b) => (a + b) / 2, half = (a, b) => Math.abs(b - a) / 2;
    rect({ x: L.x, z: L.z, hx: L.hx, hz: L.hz }, '#86ad6c', '#f3efe4', 2.5);                                           // fenced plot
    rect(villaBox(mid(-10.5, 11), mid(-7.5, 0), half(-10.5, 11), half(-7.5, 0)), '#e9e4da', '#2b2f3a');             // main body
    rect(villaBox(mid(-10.5, -3.5), mid(0, 5.5), half(-10.5, -3.5), half(0, 5.5)), '#e9e4da', '#2b2f3a');           // study box
    rect(villaBox(mid(-4.4, 11.9), mid(0, 12.7), half(-4.4, 11.9), half(0, 12.7)), '#cfc7b8');                       // pool deck
    rect(villaBox(mid(POOL.x0, POOL.x1), mid(POOL.z0, POOL.z1), half(POOL.x0, POOL.x1), half(POOL.z0, POOL.z1)), '#4aa8dc', '#e8f6ff', 1.5);   // pool
    const gate = { x: VILLA.x + 14, z: VILLA.z - 19 }; { const [x, y] = P(gate.x, gate.z); g.fillStyle = '#e2b24a'; g.fillRect(x - 3 * PPM, y - 1 * PPM, 6 * PPM, 2 * PPM); }   // gate in the front (north) wall
    void UF; void BODY;
  }
  { const rect = (r, fill, stroke) => { const [x, y] = P(r.x0, r.z0); g.fillStyle = fill; g.fillRect(x, y, (r.x1 - r.x0) * PPM, (r.z1 - r.z0) * PPM); if (stroke) { g.strokeStyle = stroke; g.lineWidth = 2; g.strokeRect(x, y, (r.x1 - r.x0) * PPM, (r.z1 - r.z0) * PPM); } };
    rect(HOTEL, '#9db585', '#f3efe4'); rect(HOTEL_B, '#e8e0cd', '#8a6d2f'); rect(HOTEL_POOL, '#4aa8dc', '#e8f6ff'); }
  { /* Riverdale Mall: fenced plot, car park, building */
    const L = MALL.land, rect = (bx, fill, stroke) => { const [x, y] = P(bx.x, bx.z); g.fillStyle = fill; g.fillRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); if (stroke) { g.strokeStyle = stroke; g.lineWidth = 2; g.strokeRect(x - bx.hx * PPM, y - bx.hz * PPM, bx.hx * 2 * PPM, bx.hz * 2 * PPM); } };
    rect({ x: L.x, z: L.z, hx: L.hx, hz: L.hz }, '#7fa468', 'rgba(40,40,44,0.7)'); rect(mallBox(2, 50, 69, 17), '#4a4d52'); rect(mallBox(0, 0, MALL.hw, MALL.hd), '#d8c7a8', '#f3efe4'); rect(mallBox(0, 0, 14, 12), '#8fc3e6'); }
  return c;
}

export function createMinimap({ terrainH, trees, getPlayer, getYaw, getNpcs = null, getRemotes = null }) {
  const wrap = document.getElementById('mapWrap'), cvs = document.getElementById('minimap'), g = cvs.getContext('2d');
  const base = paintStatic(terrainH, trees);
  let big = false, acc = 0, lastKey = '';
  const LABELS = [
    { t: 'House', x: HOUSE.x - 14, z: HOUSE.z - 17 }, { t: 'YOUR HOUSE', sub: 'Expensive House', x: VILLA.x, z: VILLA.z - 24, home: true }, { t: 'Park', x: LC.x, z: LC.z - 52 },
    { t: 'Coffee shop', x: COFFEE.x, z: COFFEE.z + 22 }, { t: 'Woods', x: -300, z: -330 }, { t: 'Woods', x: 205, z: -330 }, { t: 'The Mountain', x: MOUNTAIN.x, z: MOUNTAIN.z }, { t: 'The Falls', x: 28, z: -321 }, { t: 'The Hollow', x: HOLLOW.x + 8, z: HOLLOW.z }, { t: 'Riverdale Mall', x: MALL.x, z: MALL.z - 42 },
    { t: 'KOPALA City', x: 10, z: -190 }, { t: 'JOKACHI Tower', x: 24, z: -155 }, { t: 'FIN Tower', x: 10, z: -86 }, { t: 'JOKACHI Grand', x: 208, z: -150 }, { t: 'Samfya Beach', x: 252, z: -40 }, { t: 'Mini Town', x: -200, z: 60 }, { t: 'Football Pitch', x: -200, z: -155 }, { t: 'Market', x: -145, z: 190 }
  ];

  function size() {
    const r = cvs.getBoundingClientRect(), dpr = Math.min(2, window.devicePixelRatio || 1), w = Math.max(60, Math.round(r.width * dpr)), h = Math.max(60, Math.round(r.height * dpr));
    if (cvs.width !== w || cvs.height !== h) { cvs.width = w; cvs.height = h; lastKey = ''; }
    return { w, h, dpr };
  }
  function label(t, x, y, s, home) {
    g.font = `${home ? 800 : 600} ${(home ? 12 : 11) * s}px "Bricolage Grotesque", system-ui, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle';
    g.lineWidth = 3.5 * s; g.lineJoin = 'round'; g.strokeStyle = 'rgba(8,12,22,0.85)'; g.strokeText(t, x, y); g.fillStyle = home ? '#ffd36a' : '#f4f0e4'; g.fillText(t, x, y);
  }
  function homePin(x, y, s) {                                  // a gold house marker above the label
    g.save(); g.translate(x, y - 15 * s); g.fillStyle = '#ffd36a'; g.strokeStyle = '#10131c'; g.lineWidth = 2 * s;
    g.beginPath(); g.moveTo(0, -8 * s); g.lineTo(8 * s, 0); g.lineTo(5.5 * s, 0); g.lineTo(5.5 * s, 7 * s); g.lineTo(-5.5 * s, 7 * s); g.lineTo(-5.5 * s, 0); g.lineTo(-8 * s, 0); g.closePath(); g.stroke(); g.fill(); g.restore();
  }
  function playerDot(x, y, s, name) {                          // other people online: a bright dot with a white ring (and their name on the big map)
    g.beginPath(); g.arc(x, y, 5 * s, 0, TAU); g.fillStyle = '#7dffb0'; g.fill(); g.lineWidth = 2 * s; g.strokeStyle = '#ffffff'; g.stroke();
    if (name && big) { g.font = `600 ${10 * s}px system-ui, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'bottom'; g.lineWidth = 3 * s; g.strokeStyle = 'rgba(8,12,22,0.85)'; g.strokeText(name, x, y - 7 * s); g.fillStyle = '#e8fff0'; g.fillText(name, x, y - 7 * s); }
  }
  function npcDot(x, y, sp, s) {                               // residents: blue penguins, pink rabbits
    g.beginPath(); g.arc(x, y, 2.6 * s, 0, TAU); g.fillStyle = sp === 'bunny' ? '#ff9ab8' : '#6fa8ff'; g.fill(); g.lineWidth = 1 * s; g.strokeStyle = 'rgba(8,12,22,0.9)'; g.stroke();
  }
  function arrow(x, y, ang, s) {                                  // you: a white arrowhead pointing along `ang` (0 = up)
    g.save(); g.translate(x, y); g.rotate(ang);
    g.fillStyle = 'rgba(255,255,255,0.16)'; g.beginPath(); g.moveTo(0, 0); g.arc(0, 0, 30 * s, -Math.PI / 2 - 0.55, -Math.PI / 2 + 0.55); g.closePath(); g.fill();   // view cone
    g.fillStyle = '#ffb35c'; g.strokeStyle = '#10131c'; g.lineWidth = 2 * s; g.beginPath(); g.moveTo(0, -8 * s); g.lineTo(6 * s, 7 * s); g.lineTo(0, 3.5 * s); g.lineTo(-6 * s, 7 * s); g.closePath(); g.fill(); g.stroke();
    g.restore();
  }

  function draw() {
    const { w, h, dpr } = size(), p = getPlayer(), yaw = getYaw(), s = dpr * (big ? 1.25 : 1);
    g.clearRect(0, 0, w, h);
    const fx = -Math.sin(yaw), fz = -Math.cos(yaw);
    if (!big) {
      /* heading-up crop, ~115 m radius */
      const pxm = (Math.min(w, h) / 2) / 115;                         // canvas px per metre
      g.save(); g.beginPath(); g.arc(w / 2, h / 2, Math.min(w, h) / 2 - 1, 0, TAU); g.clip();
      g.fillStyle = '#101624'; g.fillRect(0, 0, w, h);
      const phi = -Math.PI / 2 - Math.atan2(fz, fx);                 // rotate so "forward" points up
      g.translate(w / 2, h / 2); g.rotate(phi); g.scale(pxm / PPM, pxm / PPM); g.translate(-(p.x + HALF) * PPM, -(p.z + HALF) * PPM);
      g.imageSmoothingEnabled = true; g.drawImage(base, 0, 0);
      g.setTransform(1, 0, 0, 1, 0, 0);
      /* labels (kept upright) */
      LABELS.forEach(L => {
        const dx = (L.x - p.x) * pxm, dz = (L.z - p.z) * pxm, c = Math.cos(phi), sn = Math.sin(phi), rx = dx * c - dz * sn, ry = dx * sn + dz * c;
        const d = Math.hypot(rx, ry), lim = Math.min(w, h) / 2 - 14 * s;
        if (d < lim) { label(L.t, w / 2 + rx, h / 2 + ry, s * 0.85, L.home); if (L.home) homePin(w / 2 + rx, h / 2 + ry, s * 0.85); }
        else { const k = lim / d; g.fillStyle = L.home ? '#ffd36a' : '#ffb35c'; g.beginPath(); g.arc(w / 2 + rx * k, h / 2 + ry * k, (L.home ? 5 : 3.2) * s, 0, TAU); g.fill(); if (L.home) { g.lineWidth = 1.5 * s; g.strokeStyle = '#10131c'; g.stroke(); } }
      });
      if (getNpcs) getNpcs().forEach(n => {
        const dx = (n.x - p.x) * pxm, dz = (n.z - p.z) * pxm, c = Math.cos(phi), sn = Math.sin(phi), rx = dx * c - dz * sn, ry = dx * sn + dz * c;
        if (Math.hypot(rx, ry) < Math.min(w, h) / 2 - 8 * s) npcDot(w / 2 + rx, h / 2 + ry, n.species, s * 0.8);
      });
      if (getRemotes) getRemotes().forEach(n => {
        const dx = (n.x - p.x) * pxm, dz = (n.z - p.z) * pxm, c = Math.cos(phi), sn = Math.sin(phi), rx = dx * c - dz * sn, ry = dx * sn + dz * c, d = Math.hypot(rx, ry), lim = Math.min(w, h) / 2 - 9 * s, k = d > lim ? lim / d : 1;
        playerDot(w / 2 + rx * k, h / 2 + ry * k, s * 0.9, n.name);
      });
      /* north marker rides the rim */
      { const a = phi - Math.PI / 2, r = Math.min(w, h) / 2 - 11 * s; g.fillStyle = 'rgba(8,12,22,0.8)'; g.beginPath(); g.arc(w / 2 + Math.cos(a) * r, h / 2 + Math.sin(a) * r, 8 * s, 0, TAU); g.fill(); g.fillStyle = '#ff8a6a'; g.font = `700 ${10 * s}px system-ui, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('N', w / 2 + Math.cos(a) * r, h / 2 + Math.sin(a) * r + 0.5); }
      g.restore();
      arrow(w / 2, h / 2, 0, s);
      g.beginPath(); g.arc(w / 2, h / 2, Math.min(w, h) / 2 - 1, 0, TAU); g.lineWidth = 2 * dpr; g.strokeStyle = 'rgba(176,196,240,0.45)'; g.stroke();
    } else {
      /* whole world, north up */
      const k = Math.min(w, h) / (SIZE * PPM);
      g.fillStyle = '#0c111c'; g.fillRect(0, 0, w, h);
      g.drawImage(base, (w - SIZE * PPM * k) / 2, (h - SIZE * PPM * k) / 2, SIZE * PPM * k, SIZE * PPM * k);
      const ox = (w - SIZE * PPM * k) / 2, oy = (h - SIZE * PPM * k) / 2, M = (x, z) => [ox + (x + HALF) * PPM * k, oy + (z + HALF) * PPM * k];
      if (getNpcs) getNpcs().forEach(n => { const [x, y] = M(n.x, n.z); npcDot(x, y, n.species, s * 1.1); });
      if (getRemotes) getRemotes().forEach(n => { const [x, y] = M(n.x, n.z); playerDot(x, y, s * 1.2, n.name); });
      LABELS.forEach(L => { const [x, y] = M(L.x, L.z); label(L.t, x, y, s * 1.05, L.home); if (L.home) { homePin(x, y, s * 1.15); label(L.sub, x, y + 13 * s, s * 0.85); } });
      { const [x, y] = M(p.x, p.z); arrow(x, y, Math.atan2(fz, fx) + Math.PI / 2, s * 1.2); }
      g.fillStyle = 'rgba(8,12,22,0.8)'; g.beginPath(); g.arc(w - 24 * s, 24 * s, 12 * s, 0, TAU); g.fill(); g.fillStyle = '#ff8a6a'; g.font = `700 ${14 * s}px system-ui, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('N', w - 24 * s, 24.5 * s);
    }
  }

  function setBig(b) { big = b; wrap.classList.toggle('big', b); lastKey = ''; draw(); }
  wrap.addEventListener('click', e => { e.stopPropagation(); setBig(!big); });
  window.addEventListener('keydown', e => {
    if (/^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) return;
    if (e.code === 'KeyM') setBig(!big); else if (e.code === 'Escape' && big) setBig(false);
  });
  window.addEventListener('resize', () => { lastKey = ''; });
  draw();
  return {
    toggle: () => setBig(!big), setBig,
    update(dt) { acc += dt; if (acc < 0.05) return; acc = 0; draw(); }      // 20 fps is plenty for a map
  };
}
