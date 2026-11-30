/* ==========================================================================
   navgrid.js — where the residents (NPCs) can walk.

   A 1 m grid over the whole 500 m map, built ONCE from the same things the player collides with:
     * every collider box of the world (house walls, tree trunks, park props, bridge rails, coffee shop, cabins ...)
     * the ground-floor walls of the mall (its y-ranged boxes) and the Villa (boxes + garden + pool basin)
     * water: the lake and stream are blocked once they are deeper than a puddle; bridge / dock decks stay open
   Cell values:  0 = blocked | 6 = road | 10 = open ground | 13 = next to an obstacle | 30 = shallow water
   find(x0, z0, x1, z1) is weighted A* (8 neighbours, no corner cutting, roads are cheaper) + string-pulling,
   so residents follow roads where that makes sense and cut across meadows where it does not.
   The build is a generator so the game can spread it over a few frames.
   ========================================================================== */
import { clamp } from './config.js';

export const NAV_N = 1000, NAV_ORG = -500;     // 1 m cells over the whole 1000 m map
const N = NAV_N, ORG = NAV_ORG, R = 0.34;                       // R = body radius used to inflate obstacles

export function createNavGrid() {
  const cost = new Uint8Array(N * N);                           // see header
  const reach = new Uint8Array(N * N);                          // 1 = connected to the main walkable area
  const cellOf = v => Math.floor(v - ORG);
  const inb = (i, j) => i >= 0 && j >= 0 && i < N && j < N;
  const cx = i => ORG + i + 0.5;

  /* ---------------------------------------------------------------- build */
  function* build({ colliders, mallCols, mallY, villa, villaY, holes, noWalk, water, deckAt, roads, roadHalfW, seed }) {
    cost.fill(10);
    /* world edge */
    for (let k = 0; k < N; k++) for (let e = 0; e < 4; e++) for (const [i, j] of [[k, e], [k, N - 1 - e], [e, k], [N - 1 - e, k]]) cost[j * N + i] = 0;
    const markBox = (x0, x1, z0, z1, r = R) => {
      const i0 = Math.max(0, cellOf(x0 - r)), i1 = Math.min(N - 1, cellOf(x1 + r)), j0 = Math.max(0, cellOf(z0 - r)), j1 = Math.min(N - 1, cellOf(z1 + r));
      for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) cost[j * N + i] = 0;
    };
    /* 1. everything the player bumps into */
    colliders.forEach(c => markBox(c.x0, c.x1, c.z0, c.z1));
    yield;
    /* 2. mall: only boxes that reach into the walking band of the ground floor (same test as mall.blockedAt for feet on the ground floor) */
    if (mallCols) { const fy = mallY; mallCols.forEach(c => { if (c.y1 > fy + 0.3 && c.y0 < fy + 1.5) markBox(c.x0, c.x1, c.z0, c.z1); }); }
    /* 3. villa: boxes at ground level, the garden and the pool basin */
    if (villa) {
      villa.colliders.forEach(c => { if (c.y1 > villaY + 0.3 + 0.3 && c.y0 < villaY + 0.3 + 1.5) markBox(c.x0, c.x1, c.z0, c.z1); });
      const P = villa.plot; for (let j = cellOf(P.z - P.hz - 2); j <= cellOf(P.z + P.hz + 2); j++) for (let i = cellOf(P.x - P.hx - 2); i <= cellOf(P.x + P.hx + 2); i++) {
        if (!inb(i, j) || !cost[j * N + i]) continue;
        const x = cx(i), z = cx(j) ; if (villa.blockedAt(x, z, villaY + 0.3) || villa.blockedAt(x + 0.4, z + 0.4, villaY + 0.3) || villa.blockedAt(x - 0.4, z - 0.4, villaY + 0.3)) cost[j * N + i] = 0;
      }
    }
    (holes || []).forEach(h => markBox(h.x0, h.x1, h.z0, h.z1, 0.7));
    if (noWalk) for (let j = 0; j < N / 2; j++) for (let i = 0; i < N; i++) if (cost[j * N + i] && noWalk(cx(i), cx(j))) cost[j * N + i] = 0;   // mountain + hollow (north half only)
    yield;
    /* 4. water: coarse 8 m blocks first (is there any water near?), then the fine test only there */
    const B = 8, NB = N / B;
    for (let bj = 0; bj < NB; bj++) {
      for (let bi = 0; bi < NB; bi++) {
        const bx = ORG + bi * B, bz = ORG + bj * B;
        let wet = false;
        for (let a = 0; a <= B && !wet; a += B / 4) for (let b = 0; b <= B && !wet; b += B / 4) if (water.depthAt(bx + a, bz + b) > 0.01) wet = true;
        if (!wet) continue;
        for (let j = bj * B; j < bj * B + B; j++) for (let i = bi * B; i < bi * B + B; i++) {
          const k = j * N + i; if (!cost[k]) continue;
          let dmax = 0;
          for (const [ox, oz] of [[0, 0], [-0.5, -0.5], [0.5, -0.5], [-0.5, 0.5], [0.5, 0.5]]) {
            const x = cx(i) + ox, z = cx(j) + oz;
            if (deckAt && deckAt(x, z)) continue;                       // bridge / dock: dry feet
            const d = water.depthAt(x, z); if (d > dmax) dmax = d;
          }
          if (dmax > 0.28) cost[k] = 0; else if (dmax > 0.02) cost[k] = 30;
        }
      }
      if (bj % 10 === 9) yield;
    }
    /* 5. roads are cheaper to walk on */
    const rr = roadHalfW + 0.9;
    roads.forEach(line => line.forEach(p => {
      const i0 = cellOf(p.x - rr), i1 = cellOf(p.x + rr), j0 = cellOf(p.z - rr), j1 = cellOf(p.z + rr);
      for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
        if (!inb(i, j)) continue; const k = j * N + i;
        if (cost[k] === 10 && Math.hypot(cx(i) - p.x, cx(j) - p.z) < rr) cost[k] = 6;
      }
    }));
    yield;
    /* 6. keep a little distance from walls and trunks */
    const snap = Uint8Array.from(cost);
    for (let j = 1; j < N - 1; j++) for (let i = 1; i < N - 1; i++) {
      const k = j * N + i; if (!snap[k] || snap[k] === 30) continue;
      if (!snap[k - 1] || !snap[k + 1] || !snap[k - N] || !snap[k + N]) cost[k] = Math.max(cost[k], 13);
    }
    yield;
    /* 7. reachable area (flood fill from the road) */
    const seedCell = nearestFree(seed.x, seed.z, 20, false);
    if (seedCell) {
      const q = new Int32Array(N * N); let h = 0, t = 0; q[t++] = seedCell.k; reach[seedCell.k] = 1;
      while (h < t) {
        const k = q[h++], i = k % N, j = (k / N) | 0;
        for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          const ni = i + di, nj = j + dj; if (!inb(ni, nj)) continue; const nk = nj * N + ni;
          if (cost[nk] && !reach[nk]) { reach[nk] = 1; q[t++] = nk; }
        }
      }
    }
    return true;
  }

  /* ---------------------------------------------------------------- queries */
  const free = (x, z) => { const i = cellOf(x), j = cellOf(z); return inb(i, j) && cost[j * N + i] > 0; };
  const costAt = (x, z) => { const i = cellOf(x), j = cellOf(z); return inb(i, j) ? cost[j * N + i] : 0; };
  const reachable = (x, z) => { const i = cellOf(x), j = cellOf(z); return inb(i, j) && reach[j * N + i] === 1; };
  function nearestFree(x, z, maxR = 10, needReach = true) {
    const i0 = cellOf(x), j0 = cellOf(z);
    for (let r = 0; r <= maxR; r++) {
      let best = null, bd = 1e9;
      for (let dj = -r; dj <= r; dj++) for (let di = -r; di <= r; di++) {
        if (Math.max(Math.abs(di), Math.abs(dj)) !== r) continue;
        const i = i0 + di, j = j0 + dj; if (!inb(i, j)) continue; const k = j * N + i;
        if (!cost[k] || (needReach && !reach[k])) continue;
        const d = Math.hypot(cx(i) - x, cx(j) - z); if (d < bd) { bd = d; best = { k, i, j, x: cx(i), z: cx(j) }; }
      }
      if (best) return best;
    }
    return null;
  }
  /* is the straight line between two cells free? (supercover walk, so no corner is clipped) */
  function los(i0, j0, i1, j1) {
    let dx = Math.abs(i1 - i0), dz = Math.abs(j1 - j0), x = i0, y = j0, n = 1 + dx + dz;
    const sx = i1 > i0 ? 1 : -1, sy = j1 > j0 ? 1 : -1; let err = dx - dz; dx *= 2; dz *= 2;
    for (; n > 0; n--) {
      const c = cost[y * N + x]; if (!c || c === 30) return false;
      if (err > 0) { x += sx; err -= dz; } else if (err < 0) { y += sy; err += dx; } else { x += sx; y += sy; err -= dz; err += dx; n--; }
    }
    return true;
  }
  const lineFree = (x0, z0, x1, z1) => los(cellOf(x0), cellOf(z0), cellOf(x1), cellOf(z1));

  /* ---------------------------------------------------------------- A* */
  const G = new Float32Array(N * N), parent = new Int32Array(N * N), seen = new Uint32Array(N * N), done = new Uint32Array(N * N);
  let stampId = 0;
  const HCAP = 600000, hk = new Int32Array(HCAP), hf = new Float32Array(HCAP); let hn = 0;
  function hpush(k, f) { let i = hn++; while (i > 0) { const p = (i - 1) >> 1; if (hf[p] <= f) break; hk[i] = hk[p]; hf[i] = hf[p]; i = p; } hk[i] = k; hf[i] = f; }
  function hpop() {
    const k0 = hk[0]; hn--; if (hn > 0) {
      const k = hk[hn], f = hf[hn]; let i = 0;
      for (;;) { let c = 2 * i + 1; if (c >= hn) break; if (c + 1 < hn && hf[c + 1] < hf[c]) c++; if (hf[c] >= f) break; hk[i] = hk[c]; hf[i] = hf[c]; i = c; }
      hk[i] = k; hf[i] = f;
    } return k0;
  }
  const DI = [1, -1, 0, 0, 1, 1, -1, -1], DJ = [0, 0, 1, -1, 1, -1, 1, -1];
  let lastExpanded = 0;
  /* returns [[x, z], ...] (world coordinates, smoothed) or null */
  function find(x0, z0, x1, z1, { weight = 2.0, maxExpand = 120000 } = {}) {
    const s = nearestFree(x0, z0, 8, false), g = nearestFree(x1, z1, 10, true);
    if (!s || !g) return null;
    if (s.k === g.k) return [[g.x, g.z]];
    stampId++; hn = 0;
    const si = s.i, sj = s.j, gi = g.i, gj = g.j;
    G[s.k] = 0; seen[s.k] = stampId; parent[s.k] = -1;
    const hh = (i, j) => { const dx = Math.abs(i - gi), dz = Math.abs(j - gj); return (Math.max(dx, dz) + 0.4142 * Math.min(dx, dz)) * 0.6 * weight; };
    hpush(s.k, hh(si, sj));
    let expanded = 0, found = false;
    while (hn > 0) {
      const k = hpop(); if (done[k] === stampId) continue; done[k] = stampId;
      if (k === g.k) { found = true; break; }
      if (++expanded > maxExpand || hn > HCAP - 16) break;
      const i = k % N, j = (k / N) | 0, ck = cost[k];
      for (let d = 0; d < 8; d++) {
        const ni = i + DI[d], nj = j + DJ[d]; if (ni < 0 || nj < 0 || ni >= N || nj >= N) continue;
        const nk = nj * N + ni, nc = cost[nk]; if (!nc) continue;
        if (d >= 4 && (!cost[j * N + ni] || !cost[nj * N + i])) continue;                 // no corner cutting
        const step = (d < 4 ? 1 : 1.4142) * (ck + nc) * 0.05, ng = G[k] + step;
        if (seen[nk] !== stampId || ng < G[nk]) { seen[nk] = stampId; G[nk] = ng; parent[nk] = k; hpush(nk, ng + hh(ni, nj)); }
      }
    }
    lastExpanded = expanded;
    if (!found) return null;
    const cells = []; for (let k = g.k; k !== -1; k = parent[k]) cells.push(k); cells.reverse();
    /* string pulling */
    const out = []; let a = 0;
    while (a < cells.length - 1) {
      const ai = cells[a] % N, aj = (cells[a] / N) | 0; let b = a + 1;
      for (let t = a + 2; t < cells.length && t < a + 60; t++) { const ti = cells[t] % N, tj = (cells[t] / N) | 0; if (los(ai, aj, ti, tj)) b = t; else if (t - b > 6) break; }
      out.push(cells[b]); a = b;
    }
    return out.map(k => [cx(k % N), cx((k / N) | 0)]);
  }

  return { build, free, costAt, reachable, nearestFree, lineFree, find, cost, reach, get lastExpanded() { return lastExpanded; }, N, ORG, cellOf, cx };
}
