/* ==========================================================================
   layout.js — where the ROADS and the COFFEE SHOP site are, as one analytic description shared by
     * the terrain (a flat pad under the coffee shop),
     * the grass shader (no tufts on the road / the site),
     * the tree scatter (nothing grows through the tarmac),
     * roads.js, coffeeshop.js and the minimap.
   Units: metres. +X east, +Z south (-Z north), exactly as in the rest of the project.
   It only imports config.js + parkfield.js (never environment.js) so environment.js can import it.

   The road network follows the black lines on the 3D world map:
       house front path  ->  trunk road south  ->  fork F
                                                     |-- park branch  (south-west, crosses the stream on a bridge, meets the lake's stone ring path)
                                                     '-- coffee branch (east, crosses the stream on a bridge, ends in the coffee shop car park)
   ========================================================================== */
import { clamp, smooth, mulberry32, HOUSE, VILLA, HOTEL_POOL } from './config.js';
import { baseH, parkHeight, streamNearest, LC } from './parkfield.js';
import { POOL } from './villaplan.js';
import * as TP from './townplan.js';
import { inWilds, wildNoTree, glslWildClear } from './wilds.js';
import * as CP from './cityplan.js';

/* ---------- the coffee shop site ---------- */
/* Local frame of the shop (like the house): +Z = front (street side), +X = right seen from the front.
   rot = -90 deg turns the front to face WEST (-X), toward the road that reaches it. Local (lx, lz) -> world:
     x = COFFEE.x - lz,   z = COFFEE.z + lx                                                                      */
export const COFFEE = {
  x: 207, z: 0, rot: -Math.PI / 2,
  hw: 8.0, hd: 5.75,                     // building half width (local x) and half depth (local z)
  pad: { x: 200, z: 0, hx: 27, hz: 25, blend: 12 },            // flat terrain pad (world box)
  site: { x: 199, z: 0, hx: 21.5, hz: 19.5 },                  // no grass / no trees inside (world box)
  lot: { x0: -17, x1: 17, z0: 13, z1: 27 }                     // car park, local box
};
export const COFFEE_Y = baseH(COFFEE.x, COFFEE.z);             // ground level of the whole site
export function coffeeToWorld(lx, lz, out = {}) { out.x = COFFEE.x - lz; out.z = COFFEE.z + lx; return out; }
/* world box {x,z,hx,hz} of a local box (centre + half sizes) — the rotation is a quarter turn so it stays axis-aligned */
export function coffeeBox(lcx, lcz, lhx, lhz) { const c = coffeeToWorld(lcx, lcz); return { x: c.x, z: c.z, hx: lhz, hz: lhx }; }

export function coffeePadMask(x, z) {
  const P = COFFEE.pad, dx = Math.max(Math.abs(x - P.x) - P.hx, 0), dz = Math.max(Math.abs(z - P.z) - P.hz, 0);
  return 1 - smooth(0, P.blend, Math.hypot(dx, dz));
}

/* ---------- Riverdale Mall site (south-east corner of the map, the yellow zone on the world map) ----------
   Same local frame as the coffee shop: front (entrance, car park) = +Z, local (lx, lz) -> world x = MALL.x - lz, z = MALL.z + lx. */
export const MALL = {
  x: 20, z: 45, rot: -Math.PI / 2, hw: 50, hd: 35,                       // building centre + half sizes (100 x 70 m)
  land: { x: 22, z: 47, hx: 69, hz: 69 },                                   // fenced plot (world box) x -47..91, z -22..116
  pad: { x: 23, z: 48, hx: 70, hz: 70, blend: 16 }                          // flat terrain pad
};
export const MALL_Y = baseH(MALL.x, MALL.z);
export function mallToWorld(lx, lz, out = {}) { out.x = MALL.x - lz; out.z = MALL.z + lx; return out; }
export function mallBox(lcx, lcz, lhx, lhz) { const c = mallToWorld(lcx, lcz); return { x: c.x, z: c.z, hx: lhz, hz: lhx }; }
export function mallPadMask(x, z) {
  const P = MALL.pad, dx = Math.max(Math.abs(x - P.x) - P.hx, 0), dz = Math.max(Math.abs(z - P.z) - P.hz, 0);
  return 1 - smooth(0, P.blend, Math.hypot(dx, dz));
}
export function inMallLand(x, z, margin = 0) { const L = MALL.land; return Math.abs(x - L.x) < L.hx + margin && Math.abs(z - L.z) < L.hz + margin; }



/* ---------- The Villa (Expensive House, south-centre of the map) ---------- */
export const VILLA_Y = baseH(VILLA.x, VILLA.z);
export function villaPadMask(x, z) {
  const P = VILLA.pad, dx = Math.max(Math.abs(x - P.x) - P.hx, 0), dz = Math.max(Math.abs(z - P.z) - P.hz, 0);
  return 1 - smooth(0, P.blend, Math.hypot(dx, dz));
}
export function inVillaPlot(x, z, margin = 0) { const L = VILLA.plot; return Math.abs(x - L.x) < L.hx + margin && Math.abs(z - L.z) < L.hz + margin; }
/* world rectangles where the terrain is cut away (the pool basin, see villaplan.js) */
export const TERRAIN_HOLES = [Object.assign({}, HOTEL_POOL), (() => { const t = POOL.wall; return { x0: VILLA.x - (POOL.x1 + t), x1: VILLA.x - (POOL.x0 - t), z0: VILLA.z - (POOL.z1 + t), z1: VILLA.z - (POOL.z0 - t) }; })()];

/* ---------- Phase 2: the town pad and the football-ground pad (flat terrain, JS + GLSL twins) ---------- */
export const TOWN_PAD = { x: -201, z: 110, hx: 90, hz: 100, blend: 22 };   // MINI TOWN (south-west)
export const TOWN_Y = (() => { let s = 0, n = 0; for (let x = -281; x <= -121; x += 20) for (let z = 20; z <= 200; z += 20) { s += baseH(x, z); n++; } return s / n; })();   // mean of the hills under it
/* KOPALA City: everything below comes from cityplan.js (the 2026-12-05 reorganisation): the pad is the whole district inside the ring road, JOKACHI TOWER and FIN TOWER
   stand on one north-south axis (x 20) with their entrances facing each other across the court. CITY_Y stays the old sample so floor heights (and the database rules' y band) do not move. */
export const CITY_PAD = CP.PAD;
export const CITY_Y = baseH(10, -160);
/* JOKACHI TOWER (incoming/JOKACHI_TOWER_ASSET, baked to assets/models/jokachi-tower/): plan centre in the north of the civic block, entrance (+Z) facing south onto the court and FIN TOWER. */
export const JOKACHI_TOWER = { x: CP.TOWER.x, z: CP.TOWER.z, rot: 0, name: 'JOKACHI TOWER', radius: CP.TOWER.radius };
/* FIN TOWER (fintower.js): origin = centre of the podium at ground level, turned half a circle so the entrance faces NORTH onto the court.
   FIN_FOOT = its footprint plus 2.5 m, kept clear of trees, grass and scatter. */
export const FIN_TOWER = { x: CP.FIN.x, z: CP.FIN.z, rot: CP.FIN.rot, name: 'FIN TOWER' };
export const FIN_FOOT = CP.FIN_FOOT;
export const SPORT_PAD = { x: -200, z: -110, hx: 58, hz: 44, blend: 16 };
export const SPORT_Y = baseH(-200, -110);
const boxMask = (P, x, z) => { const dx = Math.max(Math.abs(x - P.x) - P.hx, 0), dz = Math.max(Math.abs(z - P.z) - P.hz, 0); return 1 - smooth(0, P.blend, Math.hypot(dx, dz)); };
export const townPadMask = (x, z) => boxMask(TOWN_PAD, x, z);
export const cityPadMask = (x, z) => boxMask(CITY_PAD, x, z);
export const sportPadMask = (x, z) => boxMask(SPORT_PAD, x, z);

/* ---------- roads ---------- */
export const ROAD = { halfW: 2.6 };                            // 5.2 m wide

/* Road control points (world x, z), 2026-11-30 master map. Roads that meet share the exact same point; those points are
   JUNCTIONS and get one filleted tarmac patch each (roads.js). The park ring is a closed loop. */
export const FORK = { x: -72, z: -60 };                        // south-west corner of the city ring
export const MALL_JUNCTION = { x: 112, z: -60 };               // south-east corner of the city ring
const NW = [-72, -228], NE = [112, -228], HC = [158, -40], HS = [104, 5.5], FE = [-140, -47], FT = [-170, -48];
const PNW = [-45, 161], PNE = [92, 167], PSE = [85, 290], PW = [-61, 177];     // where roads meet the park ring
const F = [FORK.x, FORK.z], M = [MALL_JUNCTION.x, MALL_JUNCTION.z];
const CTRL = {
  trunk: [[114, 5.5], [109, 5.5], HS],                                          // the old house's front path
  cityS: [F, [-30, -60], [20, -60], [70, -60], M],
  cityE: [M, [112, -100], [112, -190], NE],
  cityN: [NE, [70, -228], [-30, -228], NW],
  cityW: [NW, [-72, -190], [-72, -100], F],
  coffee: [HC, [164, -24], [170, -6], [176, 5], [181, 8]],
  hotel: [M, [135, -52], HC, [172, -31], [180, -34], [184.2, -39], [184.2, -45], [184.2, -50]],   // arrives dead straight through the middle of the hotel gate
  mall: [F, [-60, -48], [-57, -28], [-57, 20], [-57, 70], [-57, 120], [-53, 142], PNW],
  east: [M, [106, -42], [104, -22], HS, [104, 60], [102, 112], PNE],
  park: [PNW, [-37, 170], [-30, 179]],                                          // into the park, meets the lake's stone spur
  ring: [PNW, [-18, 146], [20, 139], [62, 147], PNE, [114, 205], [116, 240], [108, 268], PSE, [55, 307], [20, 311], [-28, 300], [-64, 268], [-78, 225], PW, PNW],
  villa: [PSE, [118, 299], [160, 305], [192, 308], [204, 313], [204, 316], [204, 318.6]],
  pitchlink: [F, [-90, -54], [-110, -50], FE],
  pitch: [FE, FT, [-215, -48], [-255, -49], [-270, -57], [-274, -75], [-274, -145], [-266, -164], [-248, -172], [-190, -172], [-148, -170], [-133, -162], [-128, -145], [-128, -75], [-131, -57], FE],
  town: [FT, [-170, -15], [-170, 20]],
  market: [[-120, 200], [-106, 196], [-92, 183], [-76, 177], PW],
  hollow: [NW, [-98, -246], [-122, -256], [-150, -260], [-185, -260], [-214, -258]],
  north: [NE, [134, -248], [147, -285], [150, -340], [150, -395], [140, -440]]
};
export const JUNCTIONS = [FORK, MALL_JUNCTION, ...[NW, NE, HC, HS, FE, FT, PNW, PNE, PSE, PW].map(p => ({ x: p[0], z: p[1] }))];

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
const DENSE = {}; Object.keys(CTRL).forEach(k => { DENSE[k] = catmull(CTRL[k], 24); });

/* sampled centre lines: 2 m for the meshes, 4 m for CPU queries, 6 m for the shader */
export const ROADS = {}; Object.keys(CTRL).forEach(k => { ROADS[k] = resample(DENSE[k], 2); });
const COARSE = Object.keys(CTRL).map(k => resample(DENSE[k], 4));
const SHADER = Object.keys(CTRL).map(k => resample(DENSE[k], 6));
export const ROAD_NAMES = Object.keys(CTRL);

/* distance from (x,z) to the nearest road centre line */
export function roadNearestBase(x, z) {
  let bd = 1e9;
  for (const P of COARSE) for (let i = 0; i < P.length - 1; i++) {
    const a = P[i], b = P[i + 1], abx = b.x - a.x, abz = b.z - a.z;
    const t = clamp(((x - a.x) * abx + (z - a.z) * abz) / (abx * abx + abz * abz), 0, 1);
    const d = Math.hypot(x - a.x - abx * t, z - a.z - abz * t);
    if (d < bd) bd = d;
  }
  return bd;
}
/* every road: the old network + the town streets (distance minus their extra width) + the dirt lanes */
export function roadNearest(x, z) { return Math.min(roadNearestBase(x, z), TP.townRoadDist(x, z)); }
/* the shop site (building + patio + car park + service yard) as a world rectangle test */
export function inSite(x, z, margin = 0) { const S = COFFEE.site; return (Math.abs(x - S.x) < S.hx + margin && Math.abs(z - S.z) < S.hz + margin) || inMallLand(x, z, margin) || inCabin(x, z, margin) || inVillaPlot(x, z, margin) || TP.inTownLand(x, z, margin); }
/* trees (and other scatter) keep out of the tarmac, the junction and the shop site */
export function roadKeepClear(x, z, margin = 0) {
  if (roadNearest(x, z) < ROAD.halfW + 1.6 + margin) return true;
  if (inCabin(x, z, 3 + margin)) return true;
  return inSite(x, z, 3 + margin);
}
/* house front-path end, where the trunk road starts */
export const ROAD_START = { x: CTRL.trunk[0][0], z: CTRL.trunk[0][1] };

/* =========================  GLSL twin (grass mask + terrain pad)  ========================= */
const f = n => n.toFixed(5);
export function glslLayoutDefs() {
  const P = COFFEE.pad;
  return `
#define COF_PAD_C vec2(${f(P.x)}, ${f(P.z)})
#define COF_PAD_H vec2(${f(P.hx)}, ${f(P.hz)})
#define COF_PAD_B ${f(P.blend)}
#define COF_Y ${f(COFFEE_Y)}
#define MAL_PAD_C vec2(${f(MALL.pad.x)}, ${f(MALL.pad.z)})
#define MAL_PAD_H vec2(${f(MALL.pad.hx)}, ${f(MALL.pad.hz)})
#define MAL_PAD_B ${f(MALL.pad.blend)}
#define MAL_Y ${f(MALL_Y)}
#define VIL_PAD_C vec2(${f(VILLA.pad.x)}, ${f(VILLA.pad.z)})
#define VIL_PAD_H vec2(${f(VILLA.pad.hx)}, ${f(VILLA.pad.hz)})
#define VIL_PAD_B ${f(VILLA.pad.blend)}
#define VIL_Y ${f(VILLA_Y)}
#define TWN_PAD_C vec2(${f(TOWN_PAD.x)}, ${f(TOWN_PAD.z)})
#define TWN_PAD_H vec2(${f(TOWN_PAD.hx)}, ${f(TOWN_PAD.hz)})
#define TWN_PAD_B ${f(TOWN_PAD.blend)}
#define TWN_Y ${f(TOWN_Y)}
#define CTY_PAD_C vec2(${f(CITY_PAD.x)}, ${f(CITY_PAD.z)})
#define CTY_PAD_H vec2(${f(CITY_PAD.hx)}, ${f(CITY_PAD.hz)})
#define CTY_PAD_B ${f(CITY_PAD.blend)}
#define CTY_Y ${f(CITY_Y)}
#define SPT_PAD_C vec2(${f(SPORT_PAD.x)}, ${f(SPORT_PAD.z)})
#define SPT_PAD_H vec2(${f(SPORT_PAD.hx)}, ${f(SPORT_PAD.hz)})
#define SPT_PAD_B ${f(SPORT_PAD.blend)}
#define SPT_Y ${f(SPORT_Y)}
`;
}
/* grass scale: 0 on the tarmac + the shop site, a short mown verge next to it, 1 in the open meadow */
export function glslLayout() {
  const chunks = [], PER = 6;
  const LANE_LINES = TP.plan().lanes.map(l => resample(l.pts, 6));
  SHADER.concat(LANE_LINES).forEach(P => {
    for (let i = 0; i < P.length - 1; i += PER) {
      const seg = P.slice(i, Math.min(P.length, i + PER + 1));
      let cx = 0, cz = 0; seg.forEach(p => { cx += p.x; cz += p.z; }); cx /= seg.length; cz /= seg.length;
      let r = 0; seg.forEach(p => { r = Math.max(r, Math.hypot(p.x - cx, p.z - cz)); });
      chunks.push({ cx, cz, r: r + 11, seg });
    }
  });
  const code = chunks.map(c => {
    let s = `  if (dot(p - vec2(${f(c.cx)}, ${f(c.cz)}), p - vec2(${f(c.cx)}, ${f(c.cz)})) < ${f(c.r * c.r)}) {\n`;
    for (let k = 0; k < c.seg.length - 1; k++) { const a = c.seg[k], b = c.seg[k + 1]; s += `    rseg(p, vec2(${f(a.x)}, ${f(a.z)}), vec2(${f(b.x)}, ${f(b.z)}), bd);\n`; }
    return s + '  }\n';
  }).join('');
  const bx = coffeeBox(0, 3.45, 14.9, 9.45), bl = coffeeBox(0, 20.25, 17.5, 7.25);
  const cabBoxes = CABINS.map(c => { const b = cabinBox(c, 0, 2.0, 4.9, 6.2); return `sdb_(p, vec2(${f(b.x)}, ${f(b.z)}), vec2(${f(b.hx)}, ${f(b.hz)}))`; });
  const cabExpr = cabBoxes.length ? cabBoxes.reduce((a, b) => `min(${a}, ${b})`) : '1e9';
  const boxA = `vec2(${f(bx.x)}, ${f(bx.z)}), vec2(${f(bx.hx)}, ${f(bx.hz)})`, boxB = `vec2(${f(bl.x)}, ${f(bl.z)}), vec2(${f(bl.hx)}, ${f(bl.hz)})`;
  return `
float sdb_(vec2 p, vec2 c, vec2 h){ vec2 d = abs(p - c) - h; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
void rseg(vec2 p, vec2 a, vec2 b, inout float bd){
  vec2 ab = b - a; float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
  bd = min(bd, length(p - a - ab*t));
}
float roadDist(vec2 p){
  float bd = 1e9;
${code}  return bd;
}
${TP.glslTown(f)}
float roadClear(vec2 p){
  float d = roadDist(p);
  float bare = smoothstep(${f(ROAD.halfW + 0.7)}, ${f(ROAD.halfW + 2.0)}, d);        // nothing grows on the tarmac or its shoulder
  float mown = mix(0.5, 1.0, smoothstep(${f(ROAD.halfW + 2.0)}, ${f(ROAD.halfW + 8.0)}, d));   // a short verge, meadow beyond
  float site = min(min(min(sdb_(p, ${boxA}), sdb_(p, ${boxB})), sdb_(p, vec2(${f(MALL.land.x)}, ${f(MALL.land.z)}), vec2(${f(MALL.land.hx)}, ${f(MALL.land.hz)}))), min(sdb_(p, vec2(${f(VILLA.plot.x)}, ${f(VILLA.plot.z)}), vec2(${f(VILLA.plot.hx)}, ${f(VILLA.plot.hz)})), ${cabExpr}));
  float sitec = smoothstep(0.0, 1.2, site) * mix(0.4, 1.0, smoothstep(1.2, 9.0, site));
  return bare * mown * sitec * townClear(p) * ${glslWildClear(f)};
}`;
}


/* =========================  LOG CABINS in "the woods" (north strip of the map)  =========================
   12 cabins, scattered along the northern woods band (the area marked "THE WOODS AND SOME CABINS" on the world map).
   Local frame of a cabin (like the house): +Z = front (porch + steps), +X = right seen from the front, y = 0 at the floor.
   Rotations are quarter turns, so every cabin box stays axis-aligned for collisions and the grass mask.
   Sites are fixed; first picked, deterministically, on gentle ground away from the stream, roads, park and the other buildings. */
export const CABIN_BAND = { x0: -210, x1: 210, z0: -222, z1: -176 };
export const CABIN_COUNT = 12;
const gH = (x, z) => parkHeight(baseH(x, z), x, z);              // terrain height outside the flat pads (cabins are far from all of them)
function cs(r) { return [Math.round(Math.cos(r)), Math.round(Math.sin(r))]; }
export function cabinToWorld(c, lx, lz, out = {}) { const [co, si] = cs(c.rot); out.x = c.x + lx * co + lz * si; out.z = c.z - lx * si + lz * co; return out; }
/* world AABB {x,z,hx,hz} of a local box (centre + half sizes) */
export function cabinBox(c, lcx, lcz, lhx, lhz) { const w = cabinToWorld(c, lcx, lcz), sw = Math.abs(Math.sin(c.rot)) > 0.5; return { x: w.x, z: w.z, hx: sw ? lhz : lhx, hz: sw ? lhx : lhz }; }
/* fixed sites [x, z, rot, tint, seed]: players claim cabins by number, so a change elsewhere on the map must never move them */
const CABIN_SITES = [
  [-158.53, -194.51, -Math.PI / 2, 3, 445956],
  [-232.17, -303.89, 0, 0, 935346],
  [-285, -318, 0, 0, 546545],
  [-248, -208, 0, 2, 431987],
  [-302, -184, 0, 2, 430170],
  [-209.72, -184.97, 0, 3, 548207],
  [-215, -214, 0, 0, 577831],
  [190, -250, 0, 1, 712394],
  [206.49, -176.98, Math.PI / 2, 0, 343620],
  [-189.42, -302.40, 0, 2, 70416],
  [215, -310, 0, 2, 328981],
  [190, -370, Math.PI / 2, 3, 280025]
];
export const CABINS = (() => {
  const STEP_RUN = 0.3, STEP0 = 5.35;
  const list = CABIN_SITES.map(([x, z, rot, tint, seed]) => {
    const c = { x, z, rot, tint, seed }; let gb = -1e9;
    for (let lx = -4.4; lx <= 4.4; lx += 2.2) for (let lz = -4; lz <= 5.4; lz += 1.8) { const w = cabinToWorld(c, lx, lz); gb = Math.max(gb, gH(w.x, w.z)); }
    c.gb = gb; return c;
  });
  list.forEach((c, id) => {
    c.id = id; c.Fy = Math.round((c.gb + 0.45) * 100) / 100;
    /* sample the terrain properly over the footprint for the stone foundation depth */
    let gmin = 1e9; for (let lx = -4.6; lx <= 4.6; lx += 1.15) for (let lz = -3.6; lz <= 5.5; lz += 1.15) { const w = cabinToWorld(c, lx, lz); gmin = Math.min(gmin, gH(w.x, w.z)); }
    c.depth = Math.max(0.5, c.Fy - gmin + 0.4);
    let n = 3, R = 0.6;
    for (let i = 0; i < 4; i++) { const w = cabinToWorld(c, 0, STEP0 + n * STEP_RUN + 0.2); R = Math.max(0.2, c.Fy - gH(w.x, w.z)); n = clamp(Math.ceil(R / 0.19), 2, 9); }
    c.steps = n; c.rise = R; c.stepRun = STEP_RUN; c.step0 = STEP0;
  });
  return list;
})();
/* is (x,z) inside a cabin's keep-clear box (footprint + porch + steps + the start of the path)? */
export function inCabin(x, z, margin = 0) {
  for (const c of CABINS) {
    const dx = x - c.x, dz = z - c.z; if (dx * dx + dz * dz > 400) continue;
    const [co, si] = cs(c.rot), lx = dx * co - dz * si, lz = dx * si + dz * co;
    if (Math.abs(lx) < 4.9 + margin && lz > -3.8 - margin && lz < 8.6 + margin) return true;
  }
  return false;
}
/* extra woodland: a ring of conifers + broadleaves around every cabin and denser forest across the whole band (forced placements for trees.js `extras`) */
export function cabinTreeExtras(coarse) {
  const r = mulberry32(31337), out = [], mix = ['scotspine', 'spruce', 'oak', 'birch', 'spruce', 'cedar', 'maple', 'scotspine', 'poplar', 'oak'];
  const ok = (x, z, gap) => !inCabin(x, z, 5) && !out.some(o => Math.hypot(o[1] - x, o[2] - z) < gap) && roadNearest(x, z) > 6 && streamNearest(x, z).d > 10;
  CABINS.forEach(c => {
    for (let i = 0, n = 0; i < 60 && n < (coarse ? 5 : 8); i++) {
      const a = r() * Math.PI * 2, d = 13 + r() * 18, w = { x: c.x + Math.cos(a) * d, z: c.z + 2 + Math.sin(a) * d };
      if (Math.abs(w.x) > 236 || w.z < -312 || wildNoTree(w.x, w.z)) continue;
      if (ok(w.x, w.z, 7)) { out.push([mix[(r() * mix.length) | 0], w.x, w.z]); n++; }
    }
  });
  for (let i = 0, n = 0; i < 900 && n < (coarse ? 34 : 60); i++) {
    const x = CABIN_BAND.x0 - 10 + r() * (CABIN_BAND.x1 - CABIN_BAND.x0 + 30), z = -232 + r() * 68;
    if (ok(x, z, 9)) { out.push([mix[(r() * mix.length) | 0], x, z]); n++; }
  }
  return out;
}

/* Phase 2: the deeper forest on the new land behind the cabins (z -318 .. -236, the whole width) */
export function northWoodExtras(coarse) {
  const r = mulberry32(90417), out = [], mix = ['scotspine', 'spruce', 'oak', 'birch', 'spruce', 'cedar', 'maple', 'scotspine', 'poplar', 'oak'];
  for (let i = 0, n = 0; i < 1400 && n < (coarse ? 44 : 80); i++) {
    const x = -300 + r() * 600, z = -318 + r() * 80;
    if (streamNearest(x, z).d < 12 || out.some(o => Math.hypot(o[1] - x, o[2] - z) < 10)) continue;
    out.push([mix[(r() * mix.length) | 0], x, z]); n++;
  }
  return out;
}
