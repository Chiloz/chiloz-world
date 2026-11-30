/* ==========================================================================
   roads.js — the tarmac road network (house -> fork -> park / coffee shop), two wooden-and-stone
   bridges where a road crosses the stream, lamp posts that glow at night, and the fork signpost.

   The centre lines come from layout.js (the same ones the grass shader and the tree scatter use), so the
   grass never grows through the tarmac and no tree stands in the road.

   createRoads({ scene, terrainH }) -> { group, colliders, floorAt, deckAt, setNight, bridges, lampSpots }
     colliders  world AABBs [{x0,x1,z0,z1}] (bridge rails, lamp posts, signpost) for controls.js
     floorAt    bridge-deck height at (x,z), or null when you are not on a bridge
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';
import { ROADS, ROAD_NAMES, ROAD, FORK, ROAD_START, MALL_JUNCTION } from './layout.js';
import { streamNearest } from './parkfield.js';
import { woodTexture, stoneTexture } from './parktex.js';
import { mulberry32, TAU, clamp } from './config.js';
import { mergeStaticMeshes } from './merge.js';

const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
function canvasTexture(c, { srgb = true, repeat = false } = {}) {
  const t = new THREE.CanvasTexture(c);
  t.wrapS = repeat ? THREE.RepeatWrapping : THREE.ClampToEdgeWrapping; t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 8; if (srgb) t.encoding = THREE.sRGBEncoding; return t;
}

/* asphalt tile: 5.2 m wide (u) x 8 m long (v) — worn tracks, dusty shoulders, faint edge lines, dashed centre line */
function roadTexture({ lines = true } = {}) {
  const W = 256, H = 512, c = cv(W, H), g = c.getContext('2d'), rng = mulberry32(lines ? 11 : 12);
  g.fillStyle = '#383a3e'; g.fillRect(0, 0, W, H);
  for (let i = 0; i < 5200; i++) { const v = 40 + rng() * 40; g.fillStyle = `rgba(${v},${v},${v + 3},${0.18 + rng() * 0.3})`; g.fillRect(rng() * W, rng() * H, 1 + rng() * 3, 1 + rng() * 3); }
  for (let i = 0; i < 26; i++) { const x = rng() * W, y = rng() * H, r = 12 + rng() * 40; g.fillStyle = `rgba(${rng() < 0.5 ? '20,20,22' : '70,70,74'},${0.05 + rng() * 0.07})`; g.beginPath(); g.ellipse(x, y, r, r * 0.6, rng() * 3, 0, TAU); g.fill(); }
  /* tyre tracks */
  for (const u of [0.3, 0.7]) { const gr = g.createLinearGradient((u - 0.1) * W, 0, (u + 0.1) * W, 0); gr.addColorStop(0, 'rgba(10,10,12,0)'); gr.addColorStop(0.5, 'rgba(10,10,12,0.22)'); gr.addColorStop(1, 'rgba(10,10,12,0)'); g.fillStyle = gr; g.fillRect((u - 0.1) * W, 0, 0.2 * W, H); }
  /* cracks */
  g.strokeStyle = 'rgba(15,15,16,0.5)'; g.lineWidth = 1;
  for (let i = 0; i < 7; i++) { let x = rng() * W, y = rng() * H; g.beginPath(); g.moveTo(x, y); for (let k = 0; k < 6; k++) { x += (rng() - 0.5) * 26; y += 6 + rng() * 14; g.lineTo(x, y); } g.stroke(); }
  if (lines) {
    g.fillStyle = 'rgba(225,222,205,0.5)'; g.fillRect(W * 0.075, 0, 4, H); g.fillRect(W * 0.925 - 4, 0, 4, H);      // edge lines
    g.fillStyle = 'rgba(238,214,120,0.9)';
    g.fillRect(W / 2 - 3, 0, 6, 190);                                                                              // centre dash: 3 m painted, 5 m gap
    for (let i = 0; i < 260; i++) { g.fillStyle = `rgba(56,58,62,${0.25 + rng() * 0.4})`; g.fillRect(W / 2 - 4 + rng() * 8, rng() * 190, 1 + rng() * 2, 1 + rng() * 3); }   // worn paint
  }
  /* dusty gravel shoulders blend into the verge */
  for (const side of [0, 1]) {
    const x0 = side ? W * 0.94 : 0, gr = g.createLinearGradient(side ? W : 0, 0, side ? W * 0.94 : W * 0.06, 0);
    gr.addColorStop(0, 'rgba(108,98,78,0.95)'); gr.addColorStop(1, 'rgba(108,98,78,0)');
    g.fillStyle = gr; g.fillRect(x0, 0, W * 0.06, H);
  }
  return canvasTexture(c);
}

function boardTexture(text, sub, bg = '#5a3b22', fg = '#f3e6c8') {
  const c = cv(512, 128), g = c.getContext('2d');
  g.fillStyle = bg; g.fillRect(0, 0, 512, 128);
  for (let i = 0; i < 40; i++) { g.fillStyle = `rgba(0,0,0,${0.04 + Math.random() * 0.06})`; g.fillRect(0, Math.random() * 128, 512, 1 + Math.random() * 2); }
  g.strokeStyle = fg; g.lineWidth = 4; g.strokeRect(8, 8, 496, 112);
  g.fillStyle = fg; g.textBaseline = 'middle';
  g.font = '700 50px Georgia, "Times New Roman", serif'; g.textAlign = 'left'; g.fillText(text, 30, 52);
  g.font = '500 28px Georgia, serif'; g.fillStyle = 'rgba(243,230,200,0.8)'; g.fillText(sub, 32, 98);
  return canvasTexture(c, { repeat: false });
}

export function createRoads({ scene, terrainH }) {
  const group = new THREE.Group(); group.name = 'roads'; scene.add(group);
  const colliders = [];
  const AABB = (x, z, h) => colliders.push({ x0: x - h, x1: x + h, z0: z - h, z1: z + h });
  const fog = (m, o = {}) => patchTreeMaterial(m, o);

  const roadMat = fog(new THREE.MeshStandardMaterial({ map: roadTexture({ lines: true }), roughness: 0.93, metalness: 0, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));
  const plainTex = roadTexture({ lines: false }); plainTex.wrapS = THREE.RepeatWrapping;
  const plainMat = fog(new THREE.MeshStandardMaterial({ map: plainTex, roughness: 0.93, metalness: 0, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -3 }));
  const woodMap = woodTexture(5, [116, 82, 52]), woodDarkMap = woodTexture(17, [70, 48, 31]);
  woodMap.repeat.set(1, 1);
  const M = {
    wood: fog(new THREE.MeshStandardMaterial({ map: woodMap, roughness: 0.86, side: THREE.DoubleSide })),
    woodD: fog(new THREE.MeshStandardMaterial({ map: woodDarkMap, roughness: 0.9, side: THREE.DoubleSide })),
    stone: fog(new THREE.MeshStandardMaterial({ map: stoneTexture(6), roughness: 0.95 })),
    iron: fog(new THREE.MeshStandardMaterial({ color: 0x1f2226, roughness: 0.5, metalness: 0.55 })),
    lamp: new THREE.MeshStandardMaterial({ color: 0x2b2418, emissive: 0xffc070, emissiveIntensity: 0, roughness: 0.45 })
  };
  patchTreeMaterial(M.lamp, {});

  /* ---------- ribbon geometry that hugs the terrain ---------- */
  function ribbon(pts, halfW, lift, mat, tile = 8) {
    if (pts.length < 2) return null;
    const pos = [], uv = [], idx = []; let s = 0;
    for (let i = 0; i < pts.length; i++) {
      const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      let tx = b.x - a.x, tz = b.z - a.z; const tl = Math.hypot(tx, tz) || 1; tx /= tl; tz /= tl;
      if (i > 0) s += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z);
      /* one height for the whole cross-section: the highest ground under it, so the tarmac never dips below a bulging bank */
      const xl = pts[i].x + tz * halfW, zl = pts[i].z - tx * halfW, xr = pts[i].x - tz * halfW, zr = pts[i].z + tx * halfW;
      const y = Math.max(terrainH(xl, zl), terrainH(pts[i].x, pts[i].z), terrainH(xr, zr), terrainH((xl + pts[i].x) / 2, (zl + pts[i].z) / 2), terrainH((xr + pts[i].x) / 2, (zr + pts[i].z) / 2)) + lift;
      for (const k of [-1, 1]) { pos.push(pts[i].x - tz * halfW * k, y, pts[i].z + tx * halfW * k); uv.push(k < 0 ? 0 : 1, s / tile); }
      if (i > 0) { const o = (i - 1) * 2; idx.push(o, o + 1, o + 2, o + 1, o + 3, o + 2); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, mat); m.receiveShadow = true; m.castShadow = false; m.frustumCulled = true; group.add(m); return m;
  }
  /* a round patch of tarmac that follows the ground (junction, driveway apron) */
  function disc(cx, cz, r, lift, mat) {
    const pos = [], uv = [], idx = [], RINGS = 4, SEG = 40;
    pos.push(cx, terrainH(cx, cz) + lift, cz); uv.push(cx / 6, cz / 6);
    for (let k = 1; k <= RINGS; k++) for (let i = 0; i < SEG; i++) {
      const a = i / SEG * TAU, x = cx + Math.cos(a) * r * k / RINGS, z = cz + Math.sin(a) * r * k / RINGS;
      pos.push(x, terrainH(x, z) + lift, z); uv.push(x / 6, z / 6);
    }
    for (let i = 0; i < SEG; i++) idx.push(0, 1 + (i + 1) % SEG, 1 + i);
    for (let k = 1; k < RINGS; k++) for (let i = 0; i < SEG; i++) {
      const a = 1 + (k - 1) * SEG + i, b = 1 + (k - 1) * SEG + (i + 1) % SEG, c = 1 + k * SEG + i, d = 1 + k * SEG + (i + 1) % SEG;
      idx.push(a, b, c, b, d, c);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, mat); m.receiveShadow = true; group.add(m); return m;
  }

  /* ---------- find where each road crosses the stream, lay tarmac everywhere else ---------- */
  const bridges = [];                                                       // { pts:[{x,z,y,nx,nz}], halfW }
  const bridgeGroup = new THREE.Group(); bridgeGroup.name = 'bridges'; group.add(bridgeGroup);
  const rng = mulberry32(4242);
  const WOOD_TILE = 1.6;
  const box = (w, h, d, mat, x, y, z, ry = 0, rx = 0) => {
    const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat); m.position.set(x, y, z); m.rotation.set(rx, ry, 0); m.rotation.order = 'YXZ'; bridgeGroup.add(m); return m;
  };

  const hidden = {}; ROAD_NAMES.forEach(n => { hidden[n] = new Set(); });
  junction(FORK, 11);
  junction(MALL_JUNCTION, 10);
  junction({ x: -60, z: 136 }, 11);                                     // the villa road leaving the park road
  /* tarmac along samples i0..i1 of a road, skipping whatever a junction patch already covers */
  function tarmac(name, i0, i1) {
    const P = ROADS[name]; let run = [];
    for (let i = i0; i <= i1; i++) {
      if (!hidden[name].has(i)) { run.push(P[i]); continue; }
      ribbon(run, ROAD.halfW, 0.06, roadMat); run = [];
    }
    ribbon(run, ROAD.halfW, 0.06, roadMat);
  }

  ROAD_NAMES.forEach(name => {
    const P = ROADS[name], near = P.map(p => streamNearest(p.x, p.z).d < 5.6);
    let i0 = near.indexOf(true), i1 = near.lastIndexOf(true);
    if (i0 < 0) { tarmac(name, 0, P.length - 1); return; }
    const EXT = 3; i0 = Math.max(1, i0 - EXT); i1 = Math.min(P.length - 2, i1 + EXT);
    tarmac(name, 0, i0);
    tarmac(name, i1, P.length - 1);
    buildBridge(P.slice(i0, i1 + 1));
  });

  function ribbonY(p, q) {                      // same height rule as the tarmac, so the deck meets the road exactly
    let tx = q.x - p.x, tz = q.z - p.z; const l = Math.hypot(tx, tz) || 1; tx /= l; tz /= l; const h = ROAD.halfW;
    const xl = p.x - tz * h, zl = p.z + tx * h, xr = p.x + tz * h, zr = p.z - tx * h;
    return Math.max(terrainH(xl, zl), terrainH(p.x, p.z), terrainH(xr, zr), terrainH((xl + p.x) / 2, (zl + p.z) / 2), terrainH((xr + p.x) / 2, (zr + p.z) / 2)) + 0.06;
  }
  function buildBridge(path) {
    const hw = ROAD.halfW, n = path.length;
    const yA = ribbonY(path[0], path[1]), yB = ribbonY(path[n - 1], path[n - 2]);
    const rise = 0.75;
    const pts = path.map((p, i) => {
      const t = i / (n - 1), a = path[Math.max(0, i - 1)], b = path[Math.min(n - 1, i + 1)];
      let tx = b.x - a.x, tz = b.z - a.z; const l = Math.hypot(tx, tz) || 1; tx /= l; tz /= l;
      return { x: p.x, z: p.z, y: yA + (yB - yA) * t + rise * 4 * t * (1 - t), tx, tz, nx: -tz, nz: tx };
    });
    bridges.push({ pts, hw });

    /* deck surface (planks run across the road) + dark fascia down each side */
    const dpos = [], duv = [], didx = [], fpos = [], fuv = [], fidx = []; let s = 0;
    pts.forEach((p, i) => {
      if (i > 0) s += Math.hypot(p.x - pts[i - 1].x, p.z - pts[i - 1].z);
      for (const k of [-1, 1]) { dpos.push(p.x + p.nx * hw * k, p.y, p.z + p.nz * hw * k); duv.push(k < 0 ? 0 : 1, s / WOOD_TILE); }
      for (const k of [-1, 1]) for (const dy of [0, -0.55]) { fpos.push(p.x + p.nx * hw * k, p.y + dy - 0.0, p.z + p.nz * hw * k); fuv.push(s / 2.2, dy ? 1 : 0); }
      if (i > 0) {
        const o = (i - 1) * 2; didx.push(o, o + 1, o + 2, o + 1, o + 3, o + 2);
        const q = (i - 1) * 4; for (const k of [0, 2]) fidx.push(q + k, q + k + 1, q + k + 4, q + k + 1, q + k + 5, q + k + 4);
      }
    });
    const mk = (pos, uv, idx, mat) => { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals(); const m = new THREE.Mesh(g, mat); bridgeGroup.add(m); return m; };
    mk(dpos, duv, didx, M.wood);
    mk(fpos, fuv, fidx, M.woodD);

    /* under-deck beams across the road every 3 m, and the stone abutments at both ends */
    for (let i = 1; i < n - 1; i += 2) { const p = pts[i], ry = Math.atan2(-p.nz, p.nx); box(hw * 2 + 0.3, 0.3, 0.3, M.woodD, p.x, p.y - 0.4, p.z, ry); }
    [[0, 1], [n - 1, -1]].forEach(([i, dir]) => {
      const p = pts[i], ry = Math.atan2(-p.nz, p.nx), ox = p.tx * dir * 0.5, oz = p.tz * dir * 0.5;
      box(hw * 2 + 0.6, 1.4, 1.1, M.stone, p.x - ox * 0.0, p.y - 0.62, p.z, ry);
      for (const k of [-1, 1]) box(0.5, 1.1, 0.5, M.stone, p.x + p.nx * (hw + 0.1) * k - p.tx * dir * 0.1, p.y + 0.35, p.z + p.nz * (hw + 0.1) * k - p.tz * dir * 0.1, ry);
    });

    /* railings: posts every ~2 m, a top rail and a lower rail that follow the arch */
    for (const k of [-1, 1]) {
      const off = (hw - 0.14) * k;
      for (let i = 0; i < n; i += 1) {
        const p = pts[i], x = p.x + p.nx * off, z = p.z + p.nz * off;
        if (i % 1 === 0) box(0.14, 1.1, 0.14, M.woodD, x, p.y + 0.55, z, Math.atan2(p.tx, p.tz));
        if (i < n - 1) {
          const q = pts[i + 1], x2 = q.x + q.nx * off, z2 = q.z + q.nz * off, dx = x2 - x, dz = z2 - z, dy = q.y - p.y, len = Math.hypot(dx, dz, dy);
          const ry = Math.atan2(dx, dz), rx = -Math.atan2(dy, Math.hypot(dx, dz));
          for (const h of [1.08, 0.62]) box(h > 1 ? 0.17 : 0.1, h > 1 ? 0.1 : 0.1, len + 0.04, M.wood, (x + x2) / 2, (p.y + q.y) / 2 + h, (z + z2) / 2, ry, rx);
        }
      }
    }
    /* rail collision chain */
    for (const k of [-1, 1]) {
      const off = (hw - 0.08) * k;
      for (let i = 0; i < n - 1; i++) {
        const p = pts[i], q = pts[i + 1], steps = 4;
        for (let j = 0; j <= steps; j++) { const f = j / steps; AABB(p.x + (q.x - p.x) * f + (p.nx + (q.nx - p.nx) * f) * off, p.z + (q.z - p.z) * f + (p.nz + (q.nz - p.nz) * f) * off, 0.2); }
      }
    }
  }
  mergeStaticMeshes(bridgeGroup);

  /* ---------- junctions: one filleted tarmac patch shaped by the roads that actually meet there ---------- */
  function junction(J, reach) {
    const arms = [];
    ROAD_NAMES.forEach(name => {
      const P = ROADS[name]; let k = 0, bd = 1e9;
      P.forEach((p, i) => { const d = Math.hypot(p.x - J.x, p.z - J.z); if (d < bd) { bd = d; k = i; } });
      if (bd > 2.5) return;
      for (const dir of [1, -1]) {                                     // walk both ways along this road until we are `reach` away
        let i = k; while (P[i + dir] && Math.hypot(P[i].x - J.x, P[i].z - J.z) < reach) i += dir;
        const p = P[i], d = Math.hypot(p.x - J.x, p.z - J.z); if (d < reach * 0.8) continue;
        const q = P[i - dir]; let tx = p.x - q.x, tz = p.z - q.z; const l = Math.hypot(tx, tz) || 1; tx /= l; tz /= l;
        arms.push({ a: Math.atan2(p.z - J.z, p.x - J.x), x: p.x, z: p.z, tx, tz });
        for (let h = k; h !== i; h += dir) hidden[name].add(h);     // the road ribbons stop where the junction patch takes over
      }
    });
    arms.sort((a, b) => a.a - b.a);
    if (arms.length < 2) return;
    const hw = ROAD.halfW, ring = [];
    const edge = (m, s) => [m.x - m.tz * hw * s, m.z + m.tx * hw * s];  // s=+1: the side facing the next arm round
    arms.forEach((m, i) => {
      const n = arms[(i + 1) % arms.length], A = edge(m, -1), B = edge(m, 1), C = edge(n, -1);
      for (let k = 0; k < 4; k++) ring.push([A[0] + (B[0] - A[0]) * k / 4, A[1] + (B[1] - A[1]) * k / 4]);
      const den = m.tx * n.tz - m.tz * n.tx;                           // inner corner = where the two road edges would cross
      let cx = (B[0] + C[0]) / 2, cz = (B[1] + C[1]) / 2;
      if (Math.abs(den) > 0.05) {
        const t = ((C[0] - B[0]) * n.tz - (C[1] - B[1]) * n.tx) / den, x = B[0] + m.tx * t, z = B[1] + m.tz * t;
        if (Math.hypot(x - J.x, z - J.z) < reach) { cx = x; cz = z; }
      }
      for (let k = 0; k < 10; k++) { const t = k / 10, u = 1 - t; ring.push([u * u * B[0] + 2 * u * t * cx + t * t * C[0], u * u * B[1] + 2 * u * t * cz + t * t * C[1]]); }
    });
    surface(J, ring, plainMat);
  }
  /* tarmac filling a closed outline, fanned from a point inside it and draped on the ground */
  function surface(J, ring, mat) {
    const RINGS = 5, n = ring.length, pos = [], uv = [], idx = [];
    const h = ROAD.halfW, high = (x, z) => Math.max(terrainH(x, z), terrainH(x + h, z), terrainH(x - h, z), terrainH(x, z + h), terrainH(x, z - h)) + 0.08;   // always above the ribbons it covers
    const put = (x, z) => { pos.push(x, high(x, z), z); uv.push(0.46 + (x - J.x) / 260, z / 7); };   // sample the middle of the tile: no stripes
    put(J.x, J.z);
    for (let k = 1; k <= RINGS; k++) ring.forEach(([x, z]) => put(J.x + (x - J.x) * k / RINGS, J.z + (z - J.z) * k / RINGS));
    const tri = (a, b, c) => {                                          // wind every triangle so it faces the sky
      const up = (pos[b * 3 + 2] - pos[a * 3 + 2]) * (pos[c * 3] - pos[a * 3]) - (pos[b * 3] - pos[a * 3]) * (pos[c * 3 + 2] - pos[a * 3 + 2]);
      if (up >= 0) idx.push(a, b, c); else idx.push(a, c, b);
    };
    for (let i = 0; i < n; i++) tri(0, 1 + i, 1 + (i + 1) % n);
    for (let k = 1; k < RINGS; k++) for (let i = 0; i < n; i++) {
      const a = 1 + (k - 1) * n + i, b = 1 + (k - 1) * n + (i + 1) % n, c = a + n, d = b + n;
      tri(a, c, b); tri(b, c, d);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, mat); m.receiveShadow = true; group.add(m); return m;
  }
  disc(ROAD_START.x - 0.8, ROAD_START.z, 3.4, 0.052, plainMat);
  /* the villa road narrows neatly into its gate instead of ploughing into the pillars */
  surface({ x: 20, z: 191.6 }, [[17.4, 190.4], [18.7, 190.4], [20, 190.4], [21.3, 190.4], [22.6, 190.4], [21.8, 193.2], [20, 193.2], [18.2, 193.2]], plainMat);

  /* ---------- lamp posts (they only glow at night; no real lights, so it costs nothing) ---------- */
  const lampSpots = [], lampGroup = new THREE.Group(); group.add(lampGroup);
  ROAD_NAMES.forEach((name, ri) => {
    const P = ROADS[name], spacing = 38; let next = ri === 0 ? 10 : 24;
    P.forEach((p, i) => {
      if (p.L < next || i === 0 || i === P.length - 1) return;
      next = p.L + spacing;
      const a = P[i - 1], b = P[Math.min(P.length - 1, i + 1)]; let tx = b.x - a.x, tz = b.z - a.z; const l = Math.hypot(tx, tz) || 1; tx /= l; tz /= l;
      if (streamNearest(p.x, p.z).d < 14) return;                                     // none near the bridges
      if ([FORK, MALL_JUNCTION].some(j => Math.hypot(p.x - j.x, p.z - j.z) < 11)) return;
      if (Math.hypot(p.x - 184.2, p.z + 47) < 12 || Math.hypot(p.x - 20, p.z - 193) < 7) return;   // keep the two gates clear
      const side = (ri + lampSpots.length) % 2 ? 1 : -1, x = p.x - tz * (ROAD.halfW + 1.3) * side, z = p.z + tx * (ROAD.halfW + 1.3) * side, y = terrainH(x, z);
      lampSpots.push({ x, z, y });
      const post = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.09, 4.4, 8), M.iron); post.position.set(x, y + 2.2, z); lampGroup.add(post);
      const head = new THREE.Mesh(new THREE.BoxGeometry(0.34, 0.12, 0.34), M.iron); head.position.set(x, y + 4.46, z); lampGroup.add(head);
      const bulb = new THREE.Mesh(new THREE.SphereGeometry(0.15, 10, 8), M.lamp); bulb.position.set(x, y + 4.3, z); lampGroup.add(bulb);
      AABB(x, z, 0.14);
    });
  });
  lampGroup.children.forEach(m => { m.castShadow = true; });
  mergeStaticMeshes(lampGroup, { castShadow: true, receiveShadow: false });

  /* ---------- the fork signpost ---------- */
  const lenOf = n => ROADS[n][ROADS[n].length - 1].L;
  const junctionL = ROADS.coffee.reduce((b, p) => { const d = Math.hypot(p.x - MALL_JUNCTION.x, p.z - MALL_JUNCTION.z); return d < b.d ? { d, L: p.L } : b; }, { d: 1e9, L: 0 }).L;
  const sign = new THREE.Group(); group.add(sign);
  {
    const sx = FORK.x - 7.6, sz = FORK.z - 3.6, sy = terrainH(sx, sz);
    sign.position.set(sx, sy, sz);
    const post = new THREE.Mesh(new THREE.BoxGeometry(0.22, 3.0, 0.22), M.woodD); post.position.y = 1.5; sign.add(post);
    const cap = new THREE.Mesh(new THREE.BoxGeometry(0.34, 0.1, 0.34), M.woodD); cap.position.y = 3.05; sign.add(cap);
    const boards = [
      { t: 'COFFEE SHOP', s: Math.round(lenOf('coffee') / 10) * 10 + ' m  → east', y: 2.55, dx: -0.05, ry: 0.10 },
      { t: 'PARK & LAKE', s: Math.round(lenOf('park') / 10) * 10 + ' m  → south-west', y: 2.0, dx: 0.05, ry: -0.08 },
      { t: 'HOUSE', s: Math.round(lenOf('trunk') / 10) * 10 + ' m  ↑ north', y: 1.45, dx: 0.0, ry: 0.04 },
      { t: 'RIVERDALE MALL', s: Math.round((junctionL + lenOf('mall')) / 10) * 10 + ' m  → south-east', y: 0.9, dx: 0.0, ry: -0.05 }
    ];
    boards.forEach(b => {
      const tex = boardTexture(b.t, b.s), front = fog(new THREE.MeshStandardMaterial({ map: tex, roughness: 0.8 }));
      const side = M.woodD;
      const m = new THREE.Mesh(new THREE.BoxGeometry(1.9, 0.44, 0.07), [side, side, side, side, front, front]);
      m.position.set(b.dx * 4, b.y, -0.0); m.rotation.y = Math.PI + b.ry; m.castShadow = true; sign.add(m);
    });
    AABB(sx, sz, 0.3);
  }

  /* ---------- queries ---------- */
  function floorAt(x, z) {
    let best = null;
    for (const br of bridges) {
      const P = br.pts;
      for (let i = 0; i < P.length - 1; i++) {
        const a = P[i], b = P[i + 1], dx = b.x - a.x, dz = b.z - a.z, l2 = dx * dx + dz * dz;
        const t = ((x - a.x) * dx + (z - a.z) * dz) / l2;
        if (t < 0 || t > 1) continue;
        const px = a.x + dx * t, pz = a.z + dz * t;
        if (Math.hypot(x - px, z - pz) > br.hw) continue;
        const y = a.y + (b.y - a.y) * t + 0.03;
        if (best === null || y > best) best = y;
      }
    }
    return best;
  }
  const deckAt = (x, z) => floorAt(x, z) !== null;

  function setNight(n) { M.lamp.emissiveIntensity = 2.2 * n; }
  setNight(0);

  return { group, colliders, floorAt, deckAt, setNight, bridges, lampSpots };
}
