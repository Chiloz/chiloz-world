/* ==========================================================================
   parkfield.js — the shape of the Park & Lake: ONE analytic description used by
     * the JS terrain (terrainH), trees, collisions, water queries, and
     * the GLSL terrain used by the grass shader (so tufts sit on the ground, never in the lake).
   Everything here is deterministic. JS and GLSL versions of each function are kept side by side.

   Layout (world metres, +X east, +Z south, -Z north):
     lake centre LC, a lobed blob ~80 x 64 m, sunk into a flat park plateau
     stone ring path around it (q = RING_Q), spur to the entrance (NW), docks, gazebo, bonfire
     a stream that enters from the north-east corner of the map, runs across the meadow and
     arrives at the lake over a small waterfall (a steep chute) on its east shore.
   ========================================================================== */
import { smooth, clamp, HOTEL, MOUNTAIN, mountainQ } from './config.js';
const hotelDist = (x, z) => Math.hypot(Math.max(HOTEL.x0 - x, 0, x - HOTEL.x1), Math.max(HOTEL.z0 - z, 0, z - HOTEL.z1));

/* ---------- base hills (moved here from environment.js so every module can share it) ---------- */
export function baseH(x, z) {
  return 1.6 * Math.sin(x * 0.0105 + 0.7) * Math.cos(z * 0.0125 - 0.3)
       + 0.8 * Math.sin(x * 0.024 + z * 0.019 + 2.1)
       + 0.10 * Math.sin(x * 0.061 - z * 0.047 + 0.4);
}

export const LC = { x: 20, z: 225 };          // lower centre of the master map
export const LAKE = { ax: 40, az: 32 };
export const PARK_R = 78, PARK_BLEND = 40;     // flat plateau radius, then it eases into the hills
export const RING_Q = 1.38;                    // stone path ring, in lake-radius units
export const STREAM = { halfW: 2.3, bed: 0.55, bank: 0.4, infl: 14, chute: 6, drop: 1.35 };   // chute = length (m) of the cascade, drop = its total fall (m)

const lakeR = th => 1 + 0.10 * Math.sin(3 * th + 0.8) + 0.06 * Math.sin(5 * th + 2.0);
export function lakeQ(x, z) {
  const dx = x - LC.x, dz = z - LC.z;
  return Math.hypot(dx / LAKE.ax, dz / LAKE.az) / lakeR(Math.atan2(dz, dx));
}
/* point at polar angle th (radians, from +X toward +Z) and lake-radius q */
export function lakePoint(th, q) {
  const c = Math.cos(th), s = Math.sin(th);
  const t = q * lakeR(th) / Math.hypot(c / LAKE.ax, s / LAKE.az);
  return { x: LC.x + c * t, z: LC.z + s * t };
}

/* ---------- the stream centre line: Catmull-Rom through hand-placed points, re-sampled every 12 m ----------
   Listed from the lake UPSTREAM: it rises in the north-west woods near The Hollow, runs down between the football
   ground and KOPALA City, passes west of the mall and enters the park lake from the west. */
const e0 = lakePoint(3.05, 1.0);
const CTRL = [[e0.x, e0.z], [-45, 231], [-64, 221], [-80, 202], [-85, 170], [-87, 110], [-86, 40], [-92, -10], [-108, -55], [-113, -105],
  [-106, -150], [-118, -190], [-139, -228], [-135, -265], [-150, -300], [-175, -325]];
function catmull(P, step) {
  const out = [];
  for (let i = 0; i < P.length - 1; i++) {
    const p0 = P[Math.max(0, i - 1)], p1 = P[i], p2 = P[i + 1], p3 = P[Math.min(P.length - 1, i + 2)];
    for (let k = 0; k < step; k++) {
      const t = k / step, t2 = t * t, t3 = t2 * t;
      out.push([0, 1].map(a => 0.5 * ((2 * p1[a]) + (-p0[a] + p2[a]) * t + (2 * p0[a] - 5 * p1[a] + 4 * p2[a] - p3[a]) * t2 + (-p0[a] + 3 * p1[a] - 3 * p2[a] + p3[a]) * t3)));
    }
  }
  out.push(P[P.length - 1].slice());
  return out;
}
function resample(pts, spacing) {
  const cum = [0]; for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  const total = cum[cum.length - 1], n = Math.max(2, Math.round(total / spacing)), out = [];
  let j = 0;
  for (let i = 0; i <= n; i++) {
    const L = total * i / n; while (j < cum.length - 2 && cum[j + 1] < L) j++;
    const f = (L - cum[j]) / Math.max(1e-6, cum[j + 1] - cum[j]);
    out.push({ x: pts[j][0] + (pts[j + 1][0] - pts[j][0]) * f, z: pts[j][1] + (pts[j + 1][1] - pts[j][1]) * f, L });
  }
  return out;
}
const DENSE = catmull(CTRL, 24);
export const STREAM_FINE = resample(DENSE, 2);          // 2 m samples (water ribbon)
export const STREAM_PTS = resample(DENSE, 12);          // 12 m samples (the analytic field)
export const STREAM_LEN = STREAM_PTS[STREAM_PTS.length - 1].L;

/* the stream field: nearest distance d to the centre line and arc length L from the lake */
export function streamNearest(x, z) {
  let bd = 1e9, bL = 0;
  for (let i = 0; i < STREAM_PTS.length - 1; i++) {
    const a = STREAM_PTS[i], b = STREAM_PTS[i + 1], abx = b.x - a.x, abz = b.z - a.z;
    const t = clamp(((x - a.x) * abx + (z - a.z) * abz) / (abx * abx + abz * abz), 0, 1);
    const d = Math.hypot(x - a.x - abx * t, z - a.z - abz * t);
    if (d < bd) { bd = d; bL = a.L + (b.L - a.L) * t; }
  }
  return { d: bd, L: bL };
}

/* centre-line point (x,z) at arc length L from the lake */
export function streamPointAt(L) {
  const P = STREAM_PTS, i = clamp(Math.floor(L / 12), 0, P.length - 2), a = P[i], b = P[i + 1], f = clamp((L - a.L) / (b.L - a.L), 0, 1);
  return { x: a.x + (b.x - a.x) * f, z: a.z + (b.z - a.z) * f };
}

/* ---------- vertical profile: water level along the stream, and the lake level ---------- */
const hPlateau = (h, x, z, py) => h + (py - h) * (1 - smooth(PARK_R, PARK_R + PARK_BLEND, Math.hypot(x - LC.x, z - LC.z)));
export let PARK_Y = -1.0, WL = -2.5, BED_Y = -4.1;
export let WATER_KNOTS = [];             // [L, y] pairs, y = stream surface
(function solve() {
  /* The surface must sit STREAM.bank below the ground at every point upstream of it and rise at least
     `slope` per metre, so the water always flows downhill. Park level and lake level follow from that. */
  const slope = 0.0012, step = 10;
  let py = -1.0, knots = [];
  for (let it = 0; it < 8; it++) {
    const Ls = []; for (let L = STREAM.chute; L < STREAM_LEN + step; L += step) Ls.push(Math.min(L, STREAM_LEN));
    const cap = Ls.map(L => {
      let i = Math.min(STREAM_PTS.length - 2, Math.max(0, Math.floor(L / 12))), a = STREAM_PTS[i], b = STREAM_PTS[i + 1];
      const f = clamp((L - a.L) / (b.L - a.L), 0, 1), x = a.x + (b.x - a.x) * f, z = a.z + (b.z - a.z) * f;
      return hPlateau(baseH(x, z), x, z, py) - STREAM.bank;
    });
    const y = Ls.map((L, i) => { let m = 1e9; for (let j = i; j < Ls.length; j++) m = Math.min(m, cap[j] - slope * (Ls[j] - L)); return m; });
    knots = Ls.map((L, i) => [L, y[i]]);
    py = y[0] + 0.5;                                    // park plateau sits just above the cascade lip
  }
  PARK_Y = py; WL = knots[0][1] - STREAM.drop; BED_Y = WL - 1.6;
  /* the cascade: two steep little falls with calm ledges between them, then the stream proper from L = chute */
  const y9 = knots[0][1], R = y9 - (WL + 0.06);
  const prof = [[0, 0], [0.9, 0.03], [1.9, 0.40], [2.7, 0.46], [3.7, 0.82], [4.6, 0.88], [5.3, 0.98]];
  WATER_KNOTS = prof.map(([L, f]) => [L, WL + 0.06 + R * f]).concat(knots);
})();
export function waterY(L) {
  const K = WATER_KNOTS; if (L <= K[0][0]) return K[0][1];
  for (let i = 0; i < K.length - 1; i++) if (L <= K[i + 1][0]) return K[i][1] + (K[i + 1][1] - K[i][1]) * (L - K[i][0]) / (K[i + 1][0] - K[i][0]);
  return K[K.length - 1][1];
}
export const lakeBedY = q => PARK_Y + (BED_Y - PARK_Y) * (1 - smooth(0.7, 1.25, q));

/* ---------- Samfya Beach: the big water along the whole east edge. ---------- */
export const SEA_Y = -0.323;                                        // sea level (the river no longer starts at the sea)
export const seaX = z => 276 + 7 * Math.sin(z * 0.028) + 3 * Math.sin(z * 0.071 + 1);   // shoreline, the whole length of the map
export const seaD = (x, z) => x - seaX(z);                          // metres into the water (negative = on land)
export const BEACH_W = 22;                                          // sand width
function seaShape(h, x, z) {
  const d = seaD(x, z); if (d < -45) return h;
  const t = d < 0 ? SEA_Y + 0.12 - d * 0.028 : SEA_Y + 0.12 - Math.min(1.35, d * 0.09);
  return h + (t - h) * smooth(-45, -BEACH_W, d);
}

/* ---------- final terrain height: house-pad terrain `h` goes in, park-shaped terrain comes out ---------- */
export function parkHeight(h, x, z) {
  const dx = x - LC.x, dz = z - LC.z;
  if (Math.abs(dx) < PARK_R + PARK_BLEND) h = hPlateau(h, x, z, PARK_Y);
  const q = lakeQ(x, z);
  if (q < 1.25) h += (BED_Y - h) * (1 - smooth(0.7, 1.25, q));
  h = seaShape(h, x, z);
  const s = streamNearest(x, z);
  if (s.d < STREAM.infl) {
    const yw = waterY(s.L);
    const tgt = yw + (-STREAM.bed + (STREAM.bank + STREAM.bed) * smooth(0, 3.2, s.d)) + 0.12 * Math.max(s.d - 3.2, 0);
    const cut = h + (tgt - h) * (1 - smooth(3.0, STREAM.infl, s.d));
    h = cut + (Math.min(h, cut) - cut) * smooth(-24, -12, seaD(x, z));      // at the mouth the river may only dig, never build banks into the sea
  }
  const hd = hotelDist(x, z);
  if (hd < HOTEL.blend) h += (HOTEL.y - h) * (1 - smooth(0, HOTEL.blend, hd));      // the hotel stands on level ground
  const pq = mountainQ(x, z);
  if (pq < 1.22) h += (MOUNTAIN.y - h) * (1 - smooth(1.0, 1.22, pq));                // so does the mountain
  return h;
}

/* ---------- park layout shared by the grass mask and the props ---------- */
export const ENTRANCE_DIR = -2.4;
export const SPUR = (() => { const a = lakePoint(ENTRANCE_DIR, RING_Q), r = 68; return { a, b: { x: LC.x + Math.cos(ENTRANCE_DIR) * r, z: LC.z + Math.sin(ENTRANCE_DIR) * r } }; })();
export const SPOTS = {
  gazebo: Object.assign(lakePoint(-0.78, 1.85), { r: 5.5 }),
  bonfire: Object.assign(lakePoint(1.35, 1.78), { r: 7 }),
  entrance: Object.assign({ x: SPUR.b.x, z: SPUR.b.z }, { r: 4 }),
  dock3: Object.assign(lakePoint(-1.95, 1.2), { r: 3 }),
  dock6: Object.assign(lakePoint(2.35, 1.2), { r: 3 })
};
export const discs = Object.values(SPOTS);

/* trees stay out of the lake, stream, paths and the lawn around them */
export function parkKeepClear(x, z, margin = 0) {
  if (lakeQ(x, z) < RING_Q + 0.22 + margin / 30) return true;
  if (streamNearest(x, z).d < 7 + margin) return true;
  const sx = SPUR.b.x - SPUR.a.x, sz = SPUR.b.z - SPUR.a.z, t = clamp(((x - SPUR.a.x) * sx + (z - SPUR.a.z) * sz) / (sx * sx + sz * sz), 0, 1);
  if (Math.hypot(x - SPUR.a.x - sx * t, z - SPUR.a.z - sz * t) < 5 + margin) return true;
  return discs.some(d => Math.hypot(x - d.x, z - d.z) < d.r + 2 + margin);
}

/* =========================  GLSL twin (identical maths)  ========================= */
const f = n => n.toFixed(5);
export function glslLake() {
  return `
#define LC_ vec2(${f(LC.x)}, ${f(LC.z)})
#define LAKE_AX_ vec2(${f(LAKE.ax)}, ${f(LAKE.az)})
#define PARK_Y_ ${f(PARK_Y)}
#define BED_Y_ ${f(BED_Y)}
#define WL_ ${f(WL)}
float lakeR_(float th){ return 1.0 + 0.10*sin(3.0*th + 0.8) + 0.06*sin(5.0*th + 2.0); }
float lakeQ(vec2 p){ vec2 d = p - LC_; return length(d / LAKE_AX_) / lakeR_(atan(d.y, d.x)); }
float lakeBedY(float q){ return PARK_Y_ + (BED_Y_ - PARK_Y_) * (1.0 - smoothstep(0.7, 1.25, q)); }`;
}
export function glslPark() {
  const P = STREAM_PTS, chunks = [], PER = 6;
  for (let i = 0; i < P.length - 1; i += PER) {
    const seg = P.slice(i, Math.min(P.length, i + PER + 1));
    let cx = 0, cz = 0; seg.forEach(p => { cx += p.x; cz += p.z; }); cx /= seg.length; cz /= seg.length;
    let r = 0; seg.forEach(p => { r = Math.max(r, Math.hypot(p.x - cx, p.z - cz)); });
    chunks.push({ i, cx, cz, r: r + STREAM.infl + 2, seg });
  }
  const segCode = chunks.map(c => {
    let s = `  if (dot(p - vec2(${f(c.cx)}, ${f(c.cz)}), p - vec2(${f(c.cx)}, ${f(c.cz)})) < ${f(c.r * c.r)}) {\n`;
    for (let k = 0; k < c.seg.length - 1; k++) { const a = c.seg[k], b = c.seg[k + 1]; s += `    seg(p, vec2(${f(a.x)}, ${f(a.z)}), vec2(${f(b.x)}, ${f(b.z)}), ${f(a.L)}, ${f(b.L)}, bd, bL);\n`; }
    return s + '  }\n';
  }).join('');
  const K = WATER_KNOTS;
  let wy = `  float y = ${f(K[0][1])};\n`;
  for (let i = 0; i < K.length - 1; i++) wy += `  y += ${f(K[i + 1][1] - K[i][1])} * clamp((L - ${f(K[i][0])}) / ${f(K[i + 1][0] - K[i][0])}, 0.0, 1.0);\n`;
  const discCode = discs.map(d => `  g = min(g, smoothstep(${f(d.r)}, ${f(d.r + 2.5)}, length(p - vec2(${f(d.x)}, ${f(d.z)}))));\n`).join('');
  return glslLake() + `
#define PARK_R_ ${f(PARK_R)}
#define PARK_B_ ${f(PARK_BLEND)}
#define RING_Q_ ${f(RING_Q)}
void seg(vec2 p, vec2 a, vec2 b, float La, float Lb, inout float bd, inout float bL){
  vec2 ab = b - a; float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
  float d = length(p - a - ab*t);
  if (d < bd) { bd = d; bL = mix(La, Lb, t); }
}
vec2 streamField(vec2 p){
  float bd = 1e9; float bL = 0.0;
${segCode}  return vec2(bd, bL);
}
float waterY(float L){
${wy}  return y;
}
float seaD_(vec2 p){ return p.x - (276.0 + 7.0*sin(p.y*0.028) + 3.0*sin(p.y*0.071 + 1.0)); }
float parkHeightS(float h, vec2 p, vec2 s){
  float r = length(p - LC_);
  h += (PARK_Y_ - h) * (1.0 - smoothstep(PARK_R_, PARK_R_ + PARK_B_, r));
  float q = lakeQ(p);
  if (q < 1.25) h += (BED_Y_ - h) * (1.0 - smoothstep(0.7, 1.25, q));
  float sd_ = seaD_(p);
  if (sd_ > -45.0) {
    float st_ = sd_ < 0.0 ? ${f(SEA_Y + 0.12)} - sd_*0.028 : ${f(SEA_Y + 0.12)} - min(1.35, sd_*0.09);
    h += (st_ - h) * smoothstep(-45.0, -${f(BEACH_W)}, sd_);
  }
  if (s.x < ${f(STREAM.infl)}) {
    float tgt = waterY(s.y) + (-${f(STREAM.bed)} + ${f(STREAM.bank + STREAM.bed)} * smoothstep(0.0, 3.2, s.x)) + 0.12*max(s.x - 3.2, 0.0);
    float cut_ = h + (tgt - h) * (1.0 - smoothstep(3.0, ${f(STREAM.infl)}, s.x));
    h = mix(cut_, min(h, cut_), smoothstep(-24.0, -12.0, sd_));
  }
  vec2 hq_ = max(abs(p - vec2(${f((HOTEL.x0 + HOTEL.x1) / 2)}, ${f((HOTEL.z0 + HOTEL.z1) / 2)})) - vec2(${f((HOTEL.x1 - HOTEL.x0) / 2)}, ${f((HOTEL.z1 - HOTEL.z0) / 2)}), 0.0);
  h += (${f(HOTEL.y)} - h) * (1.0 - smoothstep(0.0, ${f(HOTEL.blend)}, length(hq_)));
  h += (${f(MOUNTAIN.y)} - h) * (1.0 - smoothstep(1.0, 1.22, length((p - vec2(${f(MOUNTAIN.x)}, ${f(MOUNTAIN.z)})) / vec2(${f(MOUNTAIN.rx)}, ${f(MOUNTAIN.rz)}))));
  return h;
}
/* grass scale for the park: 0 in the lake / stream / on paths and plazas, a short mown lawn elsewhere inside the plateau */
float parkGrass(vec2 p, float sd){
  float g = smoothstep(2.4, 4.0, sd) * (1.0 - smoothstep(-${f(BEACH_W + 3)}, -${f(BEACH_W - 3)}, seaD_(p)));
  vec2 hg_ = abs(p - vec2(${f((HOTEL.x0 + HOTEL.x1) / 2)}, ${f((HOTEL.z0 + HOTEL.z1) / 2)})) - vec2(${f((HOTEL.x1 - HOTEL.x0) / 2)}, ${f((HOTEL.z1 - HOTEL.z0) / 2)});
  g *= smoothstep(0.0, 1.2, max(hg_.x, hg_.y));
  float r = length(p - LC_);
  if (r > PARK_R_ + PARK_B_) return g;
  float q = lakeQ(p);
  g = min(g, smoothstep(1.06, 1.22, q));
  g = min(g, smoothstep(0.05, 0.10, abs(q - RING_Q_)));
  vec2 a = vec2(${f(SPUR.a.x)}, ${f(SPUR.a.z)}), ab = vec2(${f(SPUR.b.x - SPUR.a.x)}, ${f(SPUR.b.z - SPUR.a.z)});
  float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
  g = min(g, smoothstep(1.6, 3.2, length(p - a - ab*t)));
${discCode}  float mown = mix(0.42, 1.0, smoothstep(PARK_R_ - 6.0, PARK_R_ + PARK_B_, r));
  return g * mown;
}`;
}

/* grass scale the CPU side can use too (flowers, reeds placement etc.) */
export function parkLawn(x, z) {
  const r = Math.hypot(x - LC.x, z - LC.z); if (r > PARK_R + PARK_BLEND) return 1;
  return parkKeepClear(x, z, -3) ? 0 : 1;
}
