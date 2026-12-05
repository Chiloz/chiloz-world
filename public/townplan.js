/* ==========================================================================
   townplan.js — Phase 2: WHERE everything in the town is. Pure data + maths (no THREE, no DOM), so the terrain,
   the grass shader, the tree scatter, the nav grid, the minimap and tools/survey.mjs all read the same description.

   plan() is built lazily on first call (layout.js and this file import each other; nothing here runs at import time).

   Frames (same as cabins / the old house):  rot 0 = front faces SOUTH (+Z) · PI/2 = EAST · -PI/2 = WEST · PI = NORTH.
   A building at (x,z) with half sizes hw (local x) and hd (local z): local (lx,lz) -> world x = x + lx cos + lz sin, z = z - lx sin + lz cos.

   THE TOWN (flat pad TOWN_PAD, layout.js): avenues x = -60 -110 -160 -210, streets z = -130 -85 -40 5 50, 7.2 m tarmac + 1.8 m pavements.
   Blocks (interior, metres):  columns c1 x -104..-66 · c2 -154..-116 · c3 -204..-166     rows r1 z -124..-91 · r2 -79..-46 · r3 -34..-1 · r4 11..44
   ========================================================================== */
import { mulberry32, clamp } from './config.js';
import { baseH, parkHeight } from './parkfield.js';
import { HOUSES } from './housedata.js';
import * as L from './layout.js';
import * as CP from './cityplan.js';

export const STREET = { halfW: 3.6, walk: 1.8 };          // tarmac half width + pavement width
export const LANE = { halfW: 2.2 };                        // dirt ("murram") lanes
/* MINI TOWN moved as one piece on 2026-11-30. The grid, buildings and plazas below are written in their ORIGINAL frame
   and shifted by TD once, in buildStreets() / plan(), so everything keeps its relationship to its neighbours. */
export const TD = { x: -60, z: 150 };
let P = null;

const rect = (x, z, hw, hd, rot) => { const q = Math.abs(Math.sin(rot)) > 0.5; return { x, z, hx: q ? hd : hw, hz: q ? hw : hd }; };

/* ---------------- street grid ---------------- */
const AVE = [[-60, -130, 50], [-110, -130, 50], [-160, -130, 50], [-210, -85, 50]];          // [x, z0, z1]
const STR = [[-130, -160, -60], [-85, -222, -60], [-40, -222, -60], [5, -222, -60], [50, -222, -60]];   // [z, x0, x1]
const LINKS = [];                                              // (the old curves to the trunk road are gone: ROADS join the town now)

function buildStreets() {
  const axis = [];                                              // full spans, axis aligned: { a:[x,z], b:[x,z], o:'x'|'z' }
  AVE.forEach(([x, z0, z1]) => axis.push({ a: [x, z0], b: [x, z1], o: 'z', c: x }));
  STR.forEach(([z, x0, x1]) => axis.push({ a: [x0, z], b: [x1, z], o: 'x', c: z }));
  /* junctions: where an avenue meets a street (anywhere within both spans, ends included) */
  const nodes = [];
  AVE.forEach(([x, z0, z1]) => STR.forEach(([z, x0, x1]) => { if (z >= z0 - 0.1 && z <= z1 + 0.1 && x >= x0 - 0.1 && x <= x1 + 0.1) nodes.push({ x, z }); }));
  /* ribbons between junctions, trimmed so squares and ribbons never overlap */
  const hw = STREET.halfW, rib = [];
  axis.forEach(s => {
    const al = s.o === 'x' ? 0 : 1, lo = Math.min(s.a[al], s.b[al]), hi = Math.max(s.a[al], s.b[al]);
    const js = nodes.filter(n => Math.abs((s.o === 'x' ? n.z : n.x) - s.c) < 0.1).map(n => (s.o === 'x' ? n.x : n.z)).sort((p, q) => p - q);   // junction coordinates along this street
    const pts = [lo, ...js.filter(t => t > lo + 0.1 && t < hi - 0.1), hi], isJ = t => js.some(q => Math.abs(q - t) < 0.1);
    for (let i = 0; i < pts.length - 1; i++) {
      const a = pts[i] + (isJ(pts[i]) ? hw : 0), b = pts[i + 1] - (isJ(pts[i + 1]) ? hw : 0);
      if (b - a < 1) continue;
      rib.push(s.o === 'x' ? { a: [a, s.c], b: [b, s.c] } : { a: [s.c, a], b: [s.c, b] });
    }
  });
  axis.forEach(s => { const dc = s.o === 'x' ? TD.z : TD.x; s.a = [s.a[0] + TD.x, s.a[1] + TD.z]; s.b = [s.b[0] + TD.x, s.b[1] + TD.z]; s.c += dc; });
  nodes.forEach(n => { n.x += TD.x; n.z += TD.z; });
  rib.forEach(r => { r.a = [r.a[0] + TD.x, r.a[1] + TD.z]; r.b = [r.b[0] + TD.x, r.b[1] + TD.z]; });
  return { axis, nodes, rib };
}

/* distance from a point to a polyline list */
const segD = (x, z, a, b) => { const abx = b[0] - a[0], abz = b[1] - a[1], t = clamp(((x - a[0]) * abx + (z - a[1]) * abz) / (abx * abx + abz * abz || 1), 0, 1); return Math.hypot(x - a[0] - abx * t, z - a[1] - abz * t); };

/* ---------------- lanes + houses ---------------- */
const LANES = [                                            // world coordinates (final)
  { id: 'riverside', pts: [[140, 60], [140, 138]] },
  { id: 'eastbank',  pts: [[190, 38], [190, 98]] },
  { id: 'villalane', pts: [[100, 320], [100, 440]] },
  { id: 'westend',   pts: [[-350, 10], [-350, 364]] },
  { id: 'mainwest',  pts: [[-282, 110], [-350, 110]], join: true },
  { id: 'villajoin', pts: [[100, 344], [158, 344]], join: true },
  { id: 'sports',    pts: [[-251, -110], [-262, -108], [-272, -105]], join: true }
];

/* ground height as the terrain will have it (hills + the flat pads); good enough for siting */
function hApprox(x, z) {
  let h = parkHeight(baseH(x, z), x, z);
  h += (L.TOWN_Y - h) * L.townPadMask(x, z); h += (L.SPORT_Y - h) * L.sportPadMask(x, z);
  return h;
}

/* ---------------- hand-placed town buildings ---------------- */
/* kind, centre, half sizes, rot, plus style options read by townbuild.js */
function townBuildings() {
  const B = [], add = (kind, x, z, hw, hd, rot, o = {}) => B.push(Object.assign({ kind, x, z, hw, hd, rot, civic: true }, o));
  /* r1 */ add('church', -85, -106, 6.5, 10, 0, { name: 'St Michael’s Church' });
  /* r2 : clinic, civic square */
  add('clinic', -85, -62, 12, 6, 0, { name: 'Riverdale Clinic' });
  add('hall', -135, -72.5, 12, 5, 0, { name: 'TOWN HALL' });
  add('library', -148, -52, 5.5, 4, 0, { name: 'LIBRARY' });
  add('police', -122, -52, 5, 4, 0, { name: 'POLICE POST' });
  /* r3 : Main Street (north side of the row faces Main St) */
  add('bank', -94, -28.5, 6, 5, Math.PI, { name: 'RIVER BANK', colour: 0 });
  add('post', -75, -28.5, 5, 4.5, Math.PI, { name: 'POST OFFICE', colour: 1 });
  add('grocery', -85, -8, 9, 5, 0, { name: 'FRESH GROCERY', colour: 2 });
  add('shop', -148, -28.5, 6, 5, Math.PI, { name: 'SWEET BAKERY', colour: 3 });
  add('shop', -135, -28.5, 6, 5, Math.PI, { name: 'BARBER & SALON', colour: 4 });
  add('shop', -122, -28.5, 6, 5, Math.PI, { name: 'DAILY MARKET SHOP', colour: 5 });
  add('restaurant', -135, -8, 9, 5, 0, { name: 'KALAMBA GRILL', colour: 6 });
  /* r4 : mosque; east of the avenue: fire station + fuel station */
  add('mosque', -135, 28, 8, 9, 0, { name: 'Masjid' });
  add('fire', -48, 37, 6, 4.5, -Math.PI / 2, { name: 'FIRE STATION' });
  add('fuel', -46, 17, 7, 7, -Math.PI / 2, { name: 'FUEL' });
  /* school (NW) */
  add('school', -188, -136, 16, 4, 0, { name: 'RIVERDALE PRIMARY' });
  add('school', -188, -108, 16, 4, Math.PI, { name: '' });
  /* west-end corner shop */
  add('shop', -283, -49, 5, 4, 0, { name: 'CORNER SHOP', colour: 7 });
  return B;
}
/* paved plazas / yards (axis-aligned, world): { x, z, hx, hz, tex } */
const PLAZAS = [
  { x: -135, z: -62, hx: 19, hz: 16.5, tex: 'plaza' },         // civic square
  { x: -85, z: 27, hx: 19, hz: 16, tex: 'market' },             // market + taxi rank
  { x: -46, z: 17, hx: 8.5, hz: 10.5, tex: 'plaza' },           // fuel forecourt
  { x: -188, z: -122, hx: 17, hz: 8, tex: 'yard' },             // school yard
  { x: -85, z: -90.5, hx: 9, hz: 2.2, tex: 'plaza' },           // church forecourt strip
  { x: CP.PLAZA.x, z: CP.PLAZA.z, hx: CP.PLAZA.hx, hz: CP.PLAZA.hz, tex: 'plaza', fixed: true }  // KOPALA CITY: the whole district inside the ring road (cityplan.js)
];

/* ---------------- the plan ---------------- */
export function plan() {
  if (P) return P;
  const streets = buildStreets();
  const town = townBuildings();
  town.forEach(b => { b.x += TD.x; b.z += TD.z; });
  const plazas = PLAZAS.map(q => q.fixed ? q : Object.assign({}, q, { x: q.x + TD.x, z: q.z + TD.z }));
  const houses = HOUSES.map(h => Object.assign({}, h));

  /* ---- sports ground, water tower, fields ---- */
  const sports = { pitch: { x: -200, z: -110, hw: 50, hd: 32 }, stand: { x: -200, z: -146, hw: 22, hd: 3.5, rot: Math.PI }, tower: { x: -151, z: -143 }, gate: { x: -251, z: -110 } };
  const fields = [{ x: -230, z: 296, hx: 24, hz: 14 }, { x: -180, z: 296, hx: 14, hz: 14 }, { x: -140, z: 298, hx: 20, hz: 12 }, { x: -40, z: 380, hx: 26, hz: 14 }];

  /* ---- lamps: along the grid, the lanes, the plazas and the pitch ---- */
  const lamps = [], hw = STREET.halfW;
  const lampOK = (x, z) => !plazaAt(x, z, 0, plazas) && !town.some(b => { const r = rect(b.x, b.z, b.hw + 0.6, b.hd + 0.6, b.rot); return Math.abs(x - r.x) < r.hx && Math.abs(z - r.z) < r.hz; });
  streets.axis.forEach(s => {
    const al = s.o === 'x' ? 0 : 1, lo = Math.min(s.a[al], s.b[al]), hi = Math.max(s.a[al], s.b[al]);
    let side = 1;
    for (let t = lo + 14; t < hi - 8; t += 30) {
      if (streets.nodes.some(n => Math.hypot(n.x - (al ? s.c : t), n.z - (al ? t : s.c)) < 9)) continue;
      const off = (hw + 0.9) * side; side = -side;
      const x = al ? s.c + off : t, z = al ? t : s.c + off;
      if (lampOK(x, z)) lamps.push({ x, z, h: 6.2, k: 'street' });
    }
  });
  streets.nodes.forEach(n => { if (n.x === -110 + TD.x || n.x === -60 + TD.x) lamps.push({ x: n.x + hw + 1.2, z: n.z + hw + 1.2, h: 6.8, k: 'street' }); });
  LINKS.forEach(l => { const m = l[Math.floor(l.length / 2)]; lamps.push({ x: m[0], z: m[1] + hw + 1, h: 6.2, k: 'street' }); });
  LANES.forEach(Ln => { if (Ln.join) return; const [a, b] = Ln.pts, len = Math.hypot(b[0] - a[0], b[1] - a[1]), ux = (b[0] - a[0]) / len, uz = (b[1] - a[1]) / len; for (let s = 10; s < len; s += 48) lamps.push({ x: a[0] + ux * s - uz * 3.2, z: a[1] + uz * s + ux * 3.2, h: 5.4, k: 'lane' }); });
  plazas.filter(p => p.tex !== 'yard').forEach(p => { [[-1, -1], [1, -1], [-1, 1], [1, 1]].forEach(([sx, sz]) => lamps.push({ x: p.x + sx * (p.hx - 1.5), z: p.z + sz * (p.hz - 1.5), h: 5, k: 'plaza' })); });
  [[-1, -1], [1, -1], [-1, 1], [1, 1]].forEach(([sx, sz]) => lamps.push({ x: sports.pitch.x + sx * (sports.pitch.hw + 4), z: sports.pitch.z + sz * (sports.pitch.hd + 4), h: 14, k: 'flood' }));

  /* ---- street trees (forced placements for trees.js `extras`): jacarandas on the avenues, shade trees on Main Street ---- */
  const treeSpots = [];
  const tr = mulberry32(7771), mix = ['jacaranda', 'jacaranda', 'maple', 'mango', 'jacaranda', 'oak'];
  const clearOfTown = (x, z) => !town.some(b => { const r = rect(b.x, b.z, b.hw + 2.5, b.hd + 2.5, b.rot); return Math.abs(x - r.x) < r.hx && Math.abs(z - r.z) < r.hz; }) && !houses.some(h => { const r = rect(h.x, h.z, h.hw + 2.5, h.hd + 3.5, h.rot); return Math.abs(x - r.x) < r.hx && Math.abs(z - r.z) < r.hz; }) && !plazaAt(x, z, 1, plazas);
  streets.axis.forEach(s => {
    const al = s.o === 'x' ? 0 : 1, lo = Math.min(s.a[al], s.b[al]), hi = Math.max(s.a[al], s.b[al]);
    let side = -1;
    for (let t = lo + 22; t < hi - 10; t += 30) {
      if (streets.nodes.some(n => Math.hypot(n.x - (al ? s.c : t), n.z - (al ? t : s.c)) < 12)) continue;
      const off = (hw + STREET.walk + 1.6) * side; side = -side;
      const x = al ? s.c + off : t, z = al ? t : s.c + off;
      if (clearOfTown(x, z)) treeSpots.push([mix[(tr() * mix.length) | 0], x, z]);
    }
  });
  /* a few trees in the lawns of the civic square and church, and a belt round the pitch */
  [[-150, -62], [-120, -62], [-135, -48], [-100, -100], [-70, -100], [-100, -72], [-70, -72]].map(([x, z]) => [x + TD.x, z + TD.z]).forEach(([x, z]) => { if (clearOfTown(x, z)) treeSpots.push(['jacaranda', x, z]); });
  for (let i = 0; i < 14; i++) { const x = sports.pitch.x - 70 + i * 10.5; for (const z of [sports.pitch.z - 53, sports.pitch.z + 53]) if (Math.abs(x - sports.stand.x) > 26 || z > sports.pitch.z) treeSpots.push([mix[(tr() * mix.length) | 0], x + (tr() - 0.5) * 3, z + (tr() - 0.5) * 3]); }

  /* ---- homes for the residents (same shape as a cabin: id, x, z, rot, spawn) ---- */
  const homes = houses.map((h, i) => {
    const co = Math.round(Math.cos(h.rot)), si = Math.round(Math.sin(h.rot));
    return { id: 12 + i, num: h.id, x: h.x, z: h.z, rot: h.rot, house: h, spawn: { x: h.x + 5.8 * si, z: h.z + 5.8 * co, yaw: h.rot } };
  });

  /* ---- places residents like to visit in town (the nav grid snaps each to the nearest walkable cell) ---- */
  const places = [];
  const pl = (x, z, tag) => places.push({ x: x + (tag === 'pitch' ? 0 : TD.x), z: z + (tag === 'pitch' ? 0 : TD.z), tag });
  [[-135, -60], [-146, -66], [-124, -66], [-135, -48], [-126, -58], [-144, -58]].forEach(p => pl(p[0], p[1], 'square'));
  [[-95, 24], [-88, 30], [-80, 22], [-74, 34], [-100, 34], [-90, 18]].forEach(p => pl(p[0], p[1], 'market'));
  [[-85, -86], [-85, -97], [-80, -92]].forEach(p => pl(p[0], p[1], 'church'));
  [[-135, -3], [-148, -22], [-135, -22], [-122, -22], [-94, -22], [-75, -22], [-85, 0]].forEach(p => pl(p[0], p[1], 'shops'));
  [[-135, 40], [-128, 20]].forEach(p => pl(p[0], p[1], 'mosque'));
  [[-188, -122], [-175, -118], [-200, -118]].forEach(p => pl(p[0], p[1], 'school'));
  [[-200, -71], [-225, -71], [-175, -71], [-250, -110], [-200, -153]].forEach(p => pl(p[0], p[1], 'pitch'));

  P = { streets, links: LINKS, lanes: LANES.map(l => ({ id: l.id, pts: l.pts.map(p => p.slice()), join: !!l.join })), town, houses, plazas, sports, fields, lamps, treeSpots, homes, places, hApprox };
  return P;
}

/* ---------------- queries (used by layout.js, trees, nav, minimap) ---------------- */
function plazaAt(x, z, m, list = plan().plazas) { for (const q of list) if (Math.abs(x - q.x) < q.hx + m && Math.abs(z - q.z) < q.hz + m) return true; return false; }
/* distance to the nearest town street or lane, minus the extra width so the old "halfW + 1.6" keep-clear rule still works */
export function townRoadDist(x, z) {
  const T = L.TOWN_PAD;
  let bd = 1e9;
  const p = plan();
  if (Math.abs(x - T.x) < T.hx + 14 && Math.abs(z - T.z) < T.hz + 14) {
    for (const s of p.streets.axis) bd = Math.min(bd, segD(x, z, s.a, s.b) - (STREET.halfW + STREET.walk - 2.6));
    for (const l of LINKS) for (let i = 0; i < l.length - 1; i++) bd = Math.min(bd, segD(x, z, l[i], l[i + 1]) - (STREET.halfW + STREET.walk - 2.6));
  }
  for (const l of p.lanes) { const q = l.pts; for (let i = 0; i < q.length - 1; i++) { if (Math.abs(x - q[i][0]) > 80 && Math.abs(x - q[i + 1][0]) > 80 && Math.abs(z - q[i][1]) > 260) continue; bd = Math.min(bd, segD(x, z, q[i], q[i + 1]) - (LANE.halfW - 2.6)); } }
  return bd;
}
/* trees / scatter keep out of the town grid, the houses, the pitch and the fields */
export function inTownLand(x, z, margin = 0) {
  const K = L.CITY_PAD; if (Math.abs(x - K.x) < K.hx + margin && Math.abs(z - K.z) < K.hz + margin) return true;
  const F = L.FIN_FOOT; if (Math.abs(x - F.x) < F.hx + margin && Math.abs(z - F.z) < F.hz + margin) return true;
  const T = L.TOWN_PAD;
  if (Math.abs(x - T.x) < T.hx - 4 + margin && Math.abs(z - T.z) < T.hz - 4 + margin) return true;
  const S = L.SPORT_PAD; if (Math.abs(x - S.x) < S.hx - 6 + margin && Math.abs(z - S.z) < S.hz - 6 + margin) return true;
  const p = plan();
  for (const h of p.houses) { if (h.inTown) continue; const dx = x - h.x, dz = z - h.z; if (dx * dx + dz * dz < (10 + margin) * (10 + margin)) return true; }
  for (const f of p.fields) if (Math.abs(x - f.x) < f.hx + 2 + margin && Math.abs(z - f.z) < f.hz + 2 + margin) return true;
  const c = p.town.find(b => b.x < -320); if (c && Math.hypot(x - c.x, z - c.z) < 9 + margin) return true;
  return false;
}
export const townBuildingRects = () => { const p = plan(); return p.town.concat(p.houses).map(b => ({ b, r: rect(b.x, b.z, b.hw, b.hd, b.rot) })); };

/* ---------------- GLSL twin: "how much grass may grow here" inside / around the town ---------------- */
export function glslTown(f) {
  const p = plan(), T = L.TOWN_PAD;
  const segs = [];
  p.streets.axis.forEach(s => segs.push(`    rseg(p, vec2(${f(s.a[0])}, ${f(s.a[1])}), vec2(${f(s.b[0])}, ${f(s.b[1])}), bd);`));
  LINKS.forEach(l => { for (let i = 0; i < l.length - 1; i++) segs.push(`    rseg(p, vec2(${f(l[i][0])}, ${f(l[i][1])}), vec2(${f(l[i + 1][0])}, ${f(l[i + 1][1])}), bd);`); });
  const pz = p.plazas.map(q => `sdb_(p, vec2(${f(q.x)}, ${f(q.z)}), vec2(${f(q.hx + 0.5)}, ${f(q.hz + 0.5)}))`).reduce((a, b) => `min(${a}, ${b})`);
  const hs = p.houses.filter(h => !h.inTown).map(h => { const q = rect(h.x, h.z, h.hw + 0.4, 5.0, h.rot), c = { x: h.x + 1.4 * Math.round(Math.sin(h.rot)), z: h.z + 1.4 * Math.round(Math.cos(h.rot)) }; return `sdb_(p, vec2(${f(c.x)}, ${f(c.z)}), vec2(${f(q.hx)}, ${f(q.hz)}))`; });
  const houseExpr = hs.length ? hs.reduce((a, b) => `min(${a}, ${b})`) : '1e9';
  const sp = p.sports, S = L.SPORT_PAD;
  return `
float townClear(vec2 p){
  float m = 1.0;
  float hd = ${houseExpr};
  m *= smoothstep(0.0, 1.0, hd) * mix(0.35, 1.0, smoothstep(1.0, 7.0, hd));
  vec2 q = abs(p - vec2(${f(T.x)}, ${f(T.z)})) - vec2(${f(T.hx - 4)}, ${f(T.hz - 4)});
  float inside = 1.0 - smoothstep(0.0, 10.0, max(q.x, q.y));
  if (inside > 0.0) {
    float bd = 1e9;
${segs.join('\n')}
    float bare = smoothstep(${f(STREET.halfW + STREET.walk - 0.4)}, ${f(STREET.halfW + STREET.walk + 0.9)}, bd);
    float pv = smoothstep(0.0, 1.0, ${pz});
    m *= mix(1.0, bare * pv * 0.5, inside);
  }
  float sd = sdb_(p, vec2(${f(S.x)}, ${f(S.z)}), vec2(${f(S.hx - 3)}, ${f(S.hz - 3)}));
  m *= mix(0.0, 1.0, smoothstep(0.0, 4.0, sd));
  m *= smoothstep(0.0, 2.0, sdb_(p, vec2(${f(L.FIN_FOOT.x)}, ${f(L.FIN_FOOT.z)}), vec2(${f(L.FIN_FOOT.hx - 1)}, ${f(L.FIN_FOOT.hz - 1)})));
  m *= smoothstep(0.0, 2.0, sdb_(p, vec2(${f(L.CITY_PAD.x)}, ${f(L.CITY_PAD.z)}), vec2(${f(L.CITY_PAD.hx - 2)}, ${f(L.CITY_PAD.hz - 2)})));
  return m;
}`;
}
