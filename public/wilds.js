/* wilds.js — the shape of the northern wilderness, as plain data + math (no THREE):
     * MOUNTAIN : a ~108 m peak in the northern woods, with a spiral trail to the summit
     * CAVES    : three sites cut into the mountain beside the trail, sealed until caves.open(id)
     * HOLLOW   : the haunted clearing in the far north-west corner
   Used by the terrain, trees, cabins, collisions, minimap and the residents' nav grid. Imports only config.js. */
import { clamp, smooth } from './config.js';

import { PEAKS, peaksQ } from './config.js';
export const MOUNTAIN = { name: 'THE MOUNTAIN', x: 66, z: -236, rx: 100, rz: 82, h: 125 };   // names are placeholders until the owner picks them
export const HOLLOW = { name: 'THE HOLLOW', x: -255, z: -258, r: 38 };
export const SUMMIT_Q = 0.11;                 // inside this the top is flat

const TAU = Math.PI * 2;
/* normalised distance from the peak: 0 at the middle, 1 at the foot. The lumps only ever pull the foot IN. */
function qOf(x, z) {
  const dx = (x - MOUNTAIN.x) / MOUNTAIN.rx, dz = (z - MOUNTAIN.z) / MOUNTAIN.rz, q = Math.hypot(dx, dz);
  if (q >= 1) return q;
  const a = Math.atan2(dz, dx);
  return q * (1 + (0.09 + 0.06 * Math.sin(5 * a + 1.1) + 0.035 * Math.sin(11 * a + 0.4)) * smooth(0.12, 0.45, q));
}
/* the bare mountain, before the trail and cave ledges are cut into it */
function rawRise(x, z) {
  const q = qOf(x, z);
  if (q >= 1) return 0;
  const body = MOUNTAIN.h * Math.pow(1 - Math.max(q, SUMMIT_Q), 1.25);
  const crag = (Math.sin(x * 0.19 + z * 0.07) * Math.sin(z * 0.17 - x * 0.05) * 1.7 + Math.sin(x * 0.43) * Math.sin(z * 0.39) * 0.6);
  return body + crag * smooth(SUMMIT_Q, 0.3, q) * (1 - smooth(0.75, 1, q));
}

/* ---------- the trail: a steady spiral (about 1 in 4) from the south foot, facing the town and football ground, to the top ---------- */
export const TRAIL = (() => {
  const N = 300, GRADE = 0.27, top = MOUNTAIN.h * Math.pow(1 - SUMMIT_Q, 1.25), pts = [];
  let th = Math.PI / 2;
  for (let i = 0; i <= N; i++) {
    const t = i / N, y = 1.5 + (top - 1.5) * t, r = Math.max(SUMMIT_Q - 0.02, 1 - Math.pow(y / MOUNTAIN.h, 0.8));   // the radius where the rock is that high
    /* walk out along this bearing until the lumpy radius equals r, so the trail follows the shape of the rock */
    let lo = 0, hi = 1.05;
    for (let k = 0; k < 22; k++) { const m = (lo + hi) / 2; if (qOf(MOUNTAIN.x + Math.cos(th) * MOUNTAIN.rx * m, MOUNTAIN.z + Math.sin(th) * MOUNTAIN.rz * m) < r) lo = m; else hi = m; }
    pts.push({ x: MOUNTAIN.x + Math.cos(th) * MOUNTAIN.rx * lo, z: MOUNTAIN.z + Math.sin(th) * MOUNTAIN.rz * lo, y, t });
    th += (top - 1.5) / N / GRADE / Math.max(8, lo * Math.hypot(Math.sin(th) * MOUNTAIN.rx, Math.cos(th) * MOUNTAIN.rz));   // turn just far enough to climb that step
  }
  return pts;
})();

export function trailNearest(x, z) {
  let bd = 1e9, by = 0;
  for (let i = 0; i < TRAIL.length - 1; i++) {
    const a = TRAIL[i], b = TRAIL[i + 1], abx = b.x - a.x, abz = b.z - a.z;
    if (Math.abs(x - a.x) > 12 || Math.abs(z - a.z) > 12) continue;
    const t = clamp(((x - a.x) * abx + (z - a.z) * abz) / (abx * abx + abz * abz || 1), 0, 1);
    const d = Math.hypot(x - a.x - abx * t, z - a.z - abz * t);
    if (d < bd) { bd = d; by = a.y + (b.y - a.y) * t; }
  }
  return { d: bd, y: by };
}

/* ---------- cave sites: a flat ledge cut into the uphill side of the trail, with a rock face behind it ----------
   Local frame of a site: u = along the face, v = INTO the mountain (0 at the trail). */
export const CAVE_DEPTH = 7;                  // how far the ledge reaches from the trail to the rock face (m)
export const CAVE_SITES = [0.15, 0.45, 0.72].map((t, n) => {
  const i = Math.round(t * (TRAIL.length - 1)), p = TRAIL[i], a = TRAIL[i - 2], b = TRAIL[i + 2];
  let ix = -(b.z - a.z), iz = b.x - a.x; const l = Math.hypot(ix, iz); ix /= l; iz /= l;
  if (ix * (MOUNTAIN.x - p.x) + iz * (MOUNTAIN.z - p.z) < 0) { ix = -ix; iz = -iz; }        // point uphill
  return { id: 'cave-' + (n + 1), n: n + 1, x: p.x, z: p.z, y: p.y, ix, iz };
});
export function caveLocal(c, x, z) { const dx = x - c.x, dz = z - c.z; return { u: dx * -c.iz + dz * c.ix, v: dx * c.ix + dz * c.iz }; }
export function caveToWorld(c, u, v) { return { x: c.x - c.iz * u + c.ix * v, z: c.z + c.ix * u + c.iz * v }; }

const inBox = (x, z) => Math.abs(x - MOUNTAIN.x) < MOUNTAIN.rx && Math.abs(z - MOUNTAIN.z) < MOUNTAIN.rz;

/* height the wilderness ADDS to the normal ground */
export function mountainRise(x, z) {
  if (!inBox(x, z)) return 0;
  let h = rawRise(x, z);
  for (const c of CAVE_SITES) {                                        // ledges first, the trail wins where they meet
    if (Math.abs(x - c.x) > 14 || Math.abs(z - c.z) > 14) continue;
    const L = caveLocal(c, x, z);
    const m = (1 - smooth(3.6, 5.2, Math.abs(L.u))) * smooth(-1, 1, L.v) * (1 - smooth(CAVE_DEPTH, CAVE_DEPTH + 1.2, L.v));
    if (m > 0) h += (c.y - h) * m;
  }
  const T = trailNearest(x, z);
  if (T.d < 6) h += (T.y - h) * (1 - smooth(2.4, 5.6, T.d));
  return Math.max(0, h);
}

/* paint weights for the terrain shader: how rocky, on the trail, how haunted */
export function wildPaint(x, z) {
  const out = { rock: 0, trail: 0, dead: 0 };
  if (inBox(x, z)) {
    out.rock = smooth(0.4, 7, rawRise(x, z));
    out.trail = 1 - smooth(1.5, 2.6, trailNearest(x, z).d);
    for (const c of CAVE_SITES) { const L = caveLocal(c, x, z); if (Math.abs(L.u) < 3.6 && L.v > -1 && L.v < CAVE_DEPTH) out.trail = 1; }
  }
  out.dead = 1 - smooth(HOLLOW.r - 9, HOLLOW.r + 5, Math.hypot(x - HOLLOW.x, z - HOLLOW.z));
  return out;
}
export const inHollow = (x, z, margin = 0) => Math.hypot(x - HOLLOW.x, z - HOLLOW.z) < HOLLOW.r + margin;
/* is this ground part of the wilderness (cabins must not stand here) */
export const inWilds = (x, z, margin = 0) => peaksQ(x, z) < 1 + margin / PEAKS.rz || qOf(x, z) < 1 + margin / MOUNTAIN.rz || inHollow(x, z, margin);
/* no ordinary green trees: the haunted clearing, the high slopes, the trail and the cave ledges */
export function wildNoTree(x, z) {
  if (inHollow(x, z, 1) || peaksQ(x, z) < 1.04) return true;
  if (x > HOLLOW.x && x < HOLLOW.x + HOLLOW.r + 16 && Math.abs(z - HOLLOW.z) < 9) return true;   // keep the way in (and its sign) in view
  if (!inBox(x, z)) return false;
  if (mountainRise(x, z) > 26 || trailNearest(x, z).d < 4.5) return true;
  return CAVE_SITES.some(c => Math.hypot(x - c.x, z - c.z) < 12);
}
/* residents and animals stay off the mountain and out of the hollow */
export const wildNoWalk = (x, z) => peaksQ(x, z) < 1.02 || inHollow(x, z) || (inBox(x, z) && mountainRise(x, z) > 2.5);

/* too steep to walk UP (walking down is always allowed). The trail is the way to the top. */
export function tooSteep(groundH, x0, z0, x1, z1) {
  if (!inBox(x1, z1)) return false;
  const h0 = groundH(x0, z0), h1 = groundH(x1, z1);
  if (h1 <= h0 + 0.002) return false;
  const e = 0.35, gx = (groundH(x1 + e, z1) - groundH(x1 - e, z1)) / (2 * e), gz = (groundH(x1, z1 + e) - groundH(x1, z1 - e)) / (2 * e);
  return Math.hypot(gx, gz) > 0.95;
}

/* GLSL: 0 = no grass tufts (bare rock / dead soil), 1 = normal meadow */
export function glslWildClear(f) {
  return `smoothstep(0.98, 1.04, length((p - vec2(${f(PEAKS.x)}, ${f(PEAKS.z)})) / vec2(${f(PEAKS.rx)}, ${f(PEAKS.rz)}))) * smoothstep(1.0, 1.07, length((p - vec2(${f(MOUNTAIN.x)}, ${f(MOUNTAIN.z)})) / vec2(${f(MOUNTAIN.rx)}, ${f(MOUNTAIN.rz)}))) * smoothstep(${f(HOLLOW.r - 6)}, ${f(HOLLOW.r + 4)}, distance(p, vec2(${f(HOLLOW.x)}, ${f(HOLLOW.z)})))`;
}
