/* wilds.js: the shape of the northern wilderness, as plain data + math (no THREE):
     * MOUNTAIN : the owner's mountain (peaksdata.js, 204 x 198 x 152 m: 20% bigger than the old one), with its lake,
                  a climbing trail to the summit and the three cave ledges
     * HOLLOW   : the haunted clearing in the far north-west
   The rise is ADDED to flat ground (MOUNTAIN.y, flattened in parkfield.js). The lake bed is a negative rise.
   Used by the terrain, mountain mesh, trees, cabins, collisions, minimap and the residents' nav grid. */
import { clamp, smooth, MOUNTAIN, mountainQ, LAKE_F, lakeFQ } from './config.js';
import { BAKE, HEIGHTS_B64 } from './peaksdata.js';

export { MOUNTAIN, LAKE_F, lakeFQ };
export const HOLLOW = { name: 'THE HOLLOW', x: -255, z: -258, r: 38 };

/* ---------- the baked rock ---------- */
const bytes = b64 => { const s = atob(b64), a = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) a[i] = s.charCodeAt(i); return a; };
const RAW = (() => { const u = bytes(HEIGHTS_B64), out = new Float32Array(u.length / 2); for (let i = 0; i < out.length; i++) out[i] = (u[i * 2] | u[i * 2 + 1] << 8) / 100; return out; })();
const S = BAKE.scale, mid = k => (BAKE.bboxModel.min[k] + BAKE.bboxModel.max[k]) / 2;
export const MODEL = { s: S, ox: MOUNTAIN.x - mid(0) * S, oz: MOUNTAIN.z - mid(2) * S };      // world = o + model * s
export const GRID = { nx: BAKE.nx, nz: BAKE.nz, cell: BAKE.cell, x0: MODEL.ox + BAKE.mx0 * S, z0: MODEL.oz + BAKE.mz0 * S };
function bakedH(x, z) {
  const fx = (x - GRID.x0) / GRID.cell, fz = (z - GRID.z0) / GRID.cell;
  if (fx < 0 || fz < 0 || fx >= GRID.nx - 1 || fz >= GRID.nz - 1) return 0;
  const i = fx | 0, j = fz | 0, u = fx - i, v = fz - j, k = j * GRID.nx + i;
  const h = (RAW[k] * (1 - u) + RAW[k + 1] * u) * (1 - v) + (RAW[k + GRID.nx] * (1 - u) + RAW[k + GRID.nx + 1] * u) * v;
  return h < 0.12 ? 0 : h;
}

/* the rock with the lake cut into it: gentle shelf round the front, a drop to deep water, a cliff at the back */
export const lakeBack = z => smooth(0.35, 0.75, (LAKE_F.z - z) / LAKE_F.b);
function rawRise(x, z) {
  let h = bakedH(x, z);
  /* behind the lake the sheer cut is smoothed sideways: neighbouring grid columns of very different heights read as a picket fence */
  const soft = (1 - smooth(LAKE_F.a, LAKE_F.a + 10, Math.abs(x - LAKE_F.x))) * smooth(LAKE_F.z - LAKE_F.b - 16, LAKE_F.z - LAKE_F.b - 6, z) * (1 - smooth(LAKE_F.z - 6, LAKE_F.z + 2, z));
  if (soft > 0) { let sum = 0, n = 0; for (let k = -6; k <= 6; k += 1.5) { const w = 7 - Math.abs(k); sum += bakedH(x + k, z) * w; n += w; } h += (sum / n - h) * soft; }
  /* the model sinks its lake into a plateau, which hides it from anyone on the ground: open the whole front */
  h *= 1 - smooth(LAKE_F.z - 8, LAKE_F.z + 4, z) * (1 - smooth(LAKE_F.a * 1.1, LAKE_F.a * 1.1 + 16, Math.abs(x - LAKE_F.x) - Math.max(0, z - LAKE_F.z) * 0.35));
  const q = lakeFQ(x, z);
  if (q >= 1.35) return h;
  const back = lakeBack(z);
  if (q >= 1) return h * smooth(1, 1.35, q) * (1 - back) + h * back;
  const d = (1 - q) * LAKE_F.b;                                              // metres in from the shore
  const front = -1.45 * smooth(0, 3.5, d) - (LAKE_F.deep - 1.45) * smooth(4, 12, d)
    + Math.sin(x * 0.5) * Math.sin(z * 0.43) * 0.7 * smooth(6, 11, d);
  return front * (1 - back) + Math.min(front, -4.5) * back;
}

/* highest point */
export const SUMMIT = (() => {
  let best = 0, k = 0; for (let i = 0; i < RAW.length; i++) if (RAW[i] > best) { best = RAW[i]; k = i; }
  return { x: GRID.x0 + (k % GRID.nx) * GRID.cell, z: GRID.z0 + Math.floor(k / GRID.nx) * GRID.cell, peak: best, y: best - 6, r: 6.5 };
})();

/* ---------- the trail: one climbing spiral (about 1 in 2.2) from the south-west foot, facing the city, to the top.
   It sets off westward, so it only passes over the waterfall side once it is above the river's source. ---------- */
export const TRAIL = (() => {
  const GRADE = 0.45, DS = 1.4, pts = [];
  const at = (th, r) => ({ x: SUMMIT.x + Math.cos(th) * r, z: SUMMIT.z + Math.sin(th) * r });
  const hit = (th, y) => { for (let r = 125; r > 3; r -= 0.6) { const p = at(th, r); if (bakedH(p.x, p.z) >= y) return r; } return 3; };
  let th = 1.85, y = 0.2, r = hit(th, 1) + 6;
  for (let i = 0; i < 900; i++) {
    const p = at(th, r); pts.push({ x: p.x, z: p.z, y });
    if (y >= SUMMIT.y) break;
    const nth = th + DS / Math.max(7, r), want = hit(nth, Math.max(1, y + 0.4)), nr = Math.max(3.5, r + clamp(want - r, -DS * 0.5, DS * 0.15));
    const q = at(nth, nr);
    y = Math.min(SUMMIT.y, y + GRADE * Math.hypot(q.x - p.x, q.z - p.z)); th = nth; r = nr;
  }
  pts.forEach((p, i) => { p.t = i / (pts.length - 1); });
  return pts;
})();

export function trailNearest(x, z) {
  let bd = 1e9, by = 0;
  for (let i = 0; i < TRAIL.length - 1; i++) {
    const a = TRAIL[i], b = TRAIL[i + 1];
    if (Math.abs(x - a.x) > 12 || Math.abs(z - a.z) > 12) continue;
    const abx = b.x - a.x, abz = b.z - a.z;
    const t = clamp(((x - a.x) * abx + (z - a.z) * abz) / (abx * abx + abz * abz || 1), 0, 1);
    const d = Math.hypot(x - a.x - abx * t, z - a.z - abz * t);
    if (d < bd) { bd = d; by = a.y + (b.y - a.y) * t; }
  }
  return { d: bd, y: by };
}

/* ---------- cave sites: a flat ledge cut into the uphill side of the trail, with a rock face behind it ----------
   Local frame of a site: u = along the face, v = INTO the mountain (0 at the trail). */
export const CAVE_DEPTH = 7;                  // how far the ledge reaches from the trail to the rock face (m)
export const CAVE_SITES = [0.17, 0.43, 0.68].map((t, n) => {
  const i = Math.round(t * (TRAIL.length - 1)), p = TRAIL[i], a = TRAIL[i - 3], b = TRAIL[i + 3];
  let ix = -(b.z - a.z), iz = b.x - a.x; const l = Math.hypot(ix, iz); ix /= l; iz /= l;
  if (ix * (SUMMIT.x - p.x) + iz * (SUMMIT.z - p.z) < 0) { ix = -ix; iz = -iz; }        // point uphill
  return { id: 'cave-' + (n + 1), n: n + 1, x: p.x, z: p.z, y: p.y, ix, iz };
});
export function caveLocal(c, x, z) { const dx = x - c.x, dz = z - c.z; return { u: dx * -c.iz + dz * c.ix, v: dx * c.ix + dz * c.iz }; }
export function caveToWorld(c, u, v) { return { x: c.x - c.iz * u + c.ix * v, z: c.z + c.ix * u + c.iz * v }; }

const inBox = (x, z) => Math.abs(x - MOUNTAIN.x) < MOUNTAIN.rx + 6 && Math.abs(z - MOUNTAIN.z) < MOUNTAIN.rz + 6;

/* height the wilderness ADDS to the flat ground (negative inside the lake) */
export function mountainRise(x, z) {
  if (!inBox(x, z)) return 0;
  let h = rawRise(x, z);
  const sd = Math.hypot(x - SUMMIT.x, z - SUMMIT.z);                    // a small flat top for the cairn and flag
  if (sd < SUMMIT.r + 5) h += (SUMMIT.y - h) * (1 - smooth(SUMMIT.r, SUMMIT.r + 5, sd));
  for (const c of CAVE_SITES) {                                        // ledges first, the trail wins where they meet
    if (Math.abs(x - c.x) > 16 || Math.abs(z - c.z) > 16) continue;
    const L = caveLocal(c, x, z);
    const m = (1 - smooth(3.6, 5.2, Math.abs(L.u))) * smooth(-1, 1, L.v) * (1 - smooth(CAVE_DEPTH, CAVE_DEPTH + 1.2, L.v));
    const wall = (1 - smooth(3.6, 6, Math.abs(L.u))) * smooth(CAVE_DEPTH, CAVE_DEPTH + 1.2, L.v) * (1 - smooth(CAVE_DEPTH + 3, CAVE_DEPTH + 7, L.v));
    if (wall > 0 && h < c.y + 5.5) h += (c.y + 5.5 - h) * wall;         // always a solid rock face behind the mouth
    if (m > 0) h += (c.y - h) * m;
  }
  const T = trailNearest(x, z);
  if (T.d < 7) h += (T.y - h) * (1 - smooth(2.4, 6.5, T.d));
  return h < 0 && lakeFQ(x, z) >= 1 ? 0 : h;
}

/* where your feet are: the ground, except that in deep water you float */
export const walkHeight = (ground, x, z) => lakeFQ(x, z) < 1 ? Math.max(ground, LAKE_F.y - LAKE_F.float) : ground;

/* paint weights for the terrain shader: how rocky, on the trail, how haunted */
export function wildPaint(x, z) {
  const out = { rock: 0, trail: 0, dead: 0 };
  if (inBox(x, z)) {
    out.rock = smooth(0.4, 7, mountainRise(x, z));
    out.trail = 1 - smooth(1.5, 2.6, trailNearest(x, z).d);
    for (const c of CAVE_SITES) { const L = caveLocal(c, x, z); if (Math.abs(L.u) < 3.6 && L.v > -1 && L.v < CAVE_DEPTH) out.trail = 1; }
  }
  out.dead = 1 - smooth(HOLLOW.r - 9, HOLLOW.r + 5, Math.hypot(x - HOLLOW.x, z - HOLLOW.z));
  return out;
}
export const inHollow = (x, z, margin = 0) => Math.hypot(x - HOLLOW.x, z - HOLLOW.z) < HOLLOW.r + margin;
/* is this ground part of the wilderness (cabins must not stand here) */
export const inWilds = (x, z, margin = 0) => mountainQ(x, z) < 1 + margin / MOUNTAIN.rz || inHollow(x, z, margin);
/* no ordinary trees: the haunted clearing and the mountain (which plants its own) */
export function wildNoTree(x, z) {
  if (inHollow(x, z, 1) || mountainQ(x, z) < 1.04) return true;
  return x > HOLLOW.x && x < HOLLOW.x + HOLLOW.r + 16 && Math.abs(z - HOLLOW.z) < 9;   // keep the way in (and its sign) in view
}
/* residents and animals stay off the mountain and out of the hollow */
export const wildNoWalk = (x, z) => mountainQ(x, z) < 1.02 || inHollow(x, z);

/* too steep to walk UP (walking down is always allowed). The trail is the way to the top. */
export function tooSteep(groundH, x0, z0, x1, z1) {
  if (!inBox(x1, z1)) return false;
  const h0 = groundH(x0, z0), h1 = groundH(x1, z1);
  if (h1 <= h0 + 0.002) return false;
  const e = 0.7, gx = (groundH(x1 + e, z1) - groundH(x1 - e, z1)) / (2 * e), gz = (groundH(x1, z1 + e) - groundH(x1, z1 - e)) / (2 * e);
  return Math.hypot(gx, gz) > 1.1;
}

/* GLSL: 0 = no grass tufts (the mountain / dead soil), 1 = normal meadow */
export function glslWildClear(f) {
  return `smoothstep(0.98, 1.04, length((p - vec2(${f(MOUNTAIN.x)}, ${f(MOUNTAIN.z)})) / vec2(${f(MOUNTAIN.rx)}, ${f(MOUNTAIN.rz)}))) * smoothstep(${f(HOLLOW.r - 6)}, ${f(HOLLOW.r + 4)}, distance(p, vec2(${f(HOLLOW.x)}, ${f(HOLLOW.z)})))`;
}
