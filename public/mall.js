/* ==========================================================================
   mall.js — RIVERDALE MALL: a three-storey shopping mall (see malldata.js for the layout).

   exterior : tan render with timber-slat fins and charcoal cladding, glass entrance tower with the big lit name sign,
              canopy, brand boards (Shoprite / McDonald's / Starbucks / Hungry Lion), side signs, glass skylight, roof plant
   interior : atrium open to the roof with a penguin fountain, glass balustrades, escalators (mallesc.js), ~36 shops
              (mallstores.js) each with automatic sliding doors, a food court, a 2-screen cinema on level 2
   site     : car park, cars, lamps, palms, plaza, loading dock (mallsite.js)

   Public API:  const mall = createMall({ scene, terrainH });
     mall.floorAt(x, z, footY)    walkable height at (x,z) for a player whose feet are at footY (several floors!) or null
     mall.blockedAt(x, z, footY)  true when a wall / counter / rail blocks that spot at that height
     mall.drift(x, z, footY, dt)  {dx, dz} the escalator carries you this frame, or null
     mall.where(x, z, footY)      'Ground floor' | 'Level 1' | 'Level 2' | null (outside)
     mall.setNight(n) · mall.update(dt, t, player) · mall.spawn / mall.levelSpawn(level)
   ========================================================================== */
/* global THREE */
import { waterDisc, fountainJets } from './waterfx.js';
import { MALL, MALL_Y, mallToWorld } from './layout.js';
import { patchTreeMaterial } from './trees.js';
import { mulberry32, TAU } from './config.js';
import { mergeGeometries } from './merge.js';
import { Mesher, frame, createMaterials, MALL_U, indoor as indoorPatch } from './mallmesh.js';
import { HW, HD, Y, SLAB, CLEAR, ROOF_Y, PAR_Y, INNER, VOID, STORES, FACE, CINEMA, cinemaRampY, wellRect, ESC, LEVEL_NAMES, MALL_NAME } from './malldata.js';
import * as X from './malltex.js';
import { buildStore } from './mallstores.js';
import { buildEscalators } from './mallesc.js';
import { buildSite } from './mallsite.js';

const r3 = v => Math.round(v * 1000) / 1000;

export function createMall({ scene, terrainH }) {
  const group = new THREE.Group(); group.name = 'mall'; group.position.set(MALL.x, MALL_Y, MALL.z); group.rotation.y = MALL.rot; scene.add(group);
  const M = createMaterials(); M.glass.side = THREE.DoubleSide; M.glassIn.side = THREE.DoubleSide;
  const SX = new Mesher(), SE = new Mesher(), SL = [new Mesher(), new Mesher(), new Mesher()];     // exterior shell, escalators, interior per level
  const levelGroups = [0, 1, 2].map(i => { const g = new THREE.Group(); g.name = 'level' + i; group.add(g); return g; });
  const planes = new THREE.Group(); group.add(planes);
  const ycols = [], glowMats = [], nightSigns = [], doors = [];
  const BIG = 1e5;
  let cinemaScreenObj = null;

  /* ----- collision boxes in mall-local coords -> world AABBs with an absolute y range ----- */
  const addCol = (lx0, lx1, lz0, lz1, y0 = -BIG, y1 = BIG) => {
    const a = Math.min(lx0, lx1), b = Math.max(lx0, lx1), c = Math.min(lz0, lz1), d = Math.max(lz0, lz1);
    ycols.push({ x0: MALL.x - d, x1: MALL.x - c, z0: MALL.z + a, z1: MALL.z + b, y0: y0 <= -BIG ? -BIG : MALL_Y + y0, y1: y1 >= BIG ? BIG : MALL_Y + y1 });
  };
  const colLevel = (lv, lx0, lx1, lz0, lz1, h = 3.2) => addCol(lx0, lx1, lz0, lz1, Y[lv] - 0.3, Y[lv] + h);

  /* ----- sign planes (textured, emissive) ----- */
  function addSign(map, w, h, x, y, z, ry = 0, o = {}) {
    const mat = new THREE.MeshStandardMaterial({ map, roughness: 0.6, emissive: 0xffffff, emissiveMap: map, emissiveIntensity: o.k !== undefined ? o.k : 0.9, side: o.double ? THREE.DoubleSide : THREE.FrontSide, polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 });
    patchTreeMaterial(mat, {});
    if (o.ext) nightSigns.push({ mat, day: o.day !== undefined ? o.day : 0.18, night: o.night || 1.15 });
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), mat); m.position.set(x, y, z); m.rotation.set(0, ry, 0); if (o.level !== undefined) levelGroups[o.level].add(m); else planes.add(m);
    return m;
  }

  /* ----- walls with openings ----- */
  function wall(S, mat, axis, c0, c1, a0, a1, y0, y1, ops = []) {
    const put = (u0, u1, v0, v1) => { if (u1 - u0 < 1e-4 || v1 - v0 < 1e-4) return; axis === 'x' ? S.box(u0, u1, v0, v1, c0, c1, mat) : S.box(c0, c1, v0, v1, u0, u1, mat); };
    let cur = a0; ops.slice().sort((p, q) => p.a0 - q.a0).forEach(o => { put(cur, o.a0, y0, y1); put(o.a0, o.a1, y0, o.y0); put(o.a0, o.a1, o.y1, y1); cur = o.a1; }); put(cur, a1, y0, y1);
  }
  function windowUnit(S, axis, fixed, a0, a1, y0, y1, n = 2, mat = M.glass) {
    const FT = 0.07, D = 0.2, B = (u0, u1, v0, v1) => axis === 'x' ? S.box(u0, u1, v0, v1, fixed - D / 2, fixed + D / 2, M.frame) : S.box(fixed - D / 2, fixed + D / 2, v0, v1, u0, u1, M.frame);
    B(a0, a1, y0, y0 + FT); B(a0, a1, y1 - FT, y1); B(a0, a0 + FT, y0, y1); B(a1 - FT, a1, y0, y1);
    for (let i = 1; i < n; i++) { const u = a0 + (a1 - a0) * i / n; B(u - FT / 2, u + FT / 2, y0, y1); }
    axis === 'x' ? S.box(a0, a1, y0, y1, fixed - 0.01, fixed + 0.01, mat) : S.box(fixed - 0.01, fixed + 0.01, y0, y1, a0, a1, mat);
  }

  /* ===================== slabs: one cell per grid square so the atrium and escalator wells are real holes ===================== */
  const footprint = [[-HW, HW, -HD, HD], [-8, 8, HD, 38.2]];
  const hallRects = { A: CINEMA.hallA, B: CINEMA.hallB };
  const inR = (x, z, r) => x > r[0] && x < r[1] && z > r[2] && z < r[3];
  const wellR = (c, side) => { const w = wellRect(c, side); return [w.x0, w.x1, w.z0, w.z1]; };
  const inVoid = (x, z) => Math.abs(x) < VOID.x && Math.abs(z) < VOID.z;
  const inWell = (lv, x, z) => lv >= 1 && [-1, 1].some(s => inR(x, z, wellR(lv - 1, s)));
  const storesAt = lv => STORES.filter(s => s.level === lv);
  const FLOOR = { supermarket: M.tileW, mcd: M.tile, lion: M.tile, starbucks: M.wood, cafe: M.wood, jewelry: M.carpetN, fashion: M.carpetG, kids: M.tileW, shoes: M.tile, wc: M.tileW, tech: M.carpetG, toys: M.tile, books: M.wood, home: M.wood, sports: M.tile, beauty: M.tileW, arcade: M.carpetD, foodcourt: M.tile, cinema: M.carpetD };
  const xsB = new Set(), zsB = new Set();
  const addB = (a, b, c, d) => { xsB.add(r3(a)); xsB.add(r3(b)); zsB.add(r3(c)); zsB.add(r3(d)); };
  STORES.forEach(s => addB(...s.rect)); footprint.forEach(r => addB(...r)); addB(-INNER.x, INNER.x, -INNER.z, INNER.z); addB(-VOID.x, VOID.x, -VOID.z, VOID.z); addB(-8, 8, 12, 21);
  for (const c of [0, 1]) for (const s of [-1, 1]) addB(...wellR(c, s)); Object.values(hallRects).forEach(r => addB(...r)); addB(-6, 6, -6, 6);
  const xs = [...xsB].sort((a, b) => a - b), zs = [...zsB].sort((a, b) => a - b);
  function floorMatAt(lv, cx, cz) {
    for (const s of storesAt(lv)) if (inR(cx, cz, s.rect)) return FLOOR[s.type] || M.tile;
    if (lv === 0 && inVoid(cx, cz)) return M.marble; if (Math.abs(cx) < 8 && cz > 21) return M.marble; return M.tile;
  }
  for (let lv = 0; lv < 3; lv++) for (let i = 0; i < xs.length - 1; i++) for (let j = 0; j < zs.length - 1; j++) {
    const cx = (xs[i] + xs[i + 1]) / 2, cz = (zs[j] + zs[j + 1]) / 2; if (!footprint.some(r => inR(cx, cz, r))) continue;
    if (lv >= 1 && (inVoid(cx, cz) || inWell(lv, cx, cz))) continue;
    SX.box(xs[i], xs[i + 1], lv ? Y[lv] - SLAB : -0.7, Y[lv], zs[j], zs[j + 1], { def: M.concrete, py: floorMatAt(lv, cx, cz), ny: M.ceil });
  }
  /* roof deck with the skylight opening */
  for (let i = 0; i < xs.length - 1; i++) for (let j = 0; j < zs.length - 1; j++) {
    const cx = (xs[i] + xs[i + 1]) / 2, cz = (zs[j] + zs[j + 1]) / 2; if (!footprint.some(r => inR(cx, cz, r)) || inVoid(cx, cz)) continue;
    SX.box(xs[i], xs[i + 1], ROOF_Y - SLAB, ROOF_Y, zs[j], zs[j + 1], { def: M.concrete, py: M.roof, ny: M.ceil });
  }
  /* cinema halls: raked floor on level 2 */
  for (const k of ['A', 'B']) {
    const r = hallRects[k], n = 14, x0 = r[0] + 0.0, x1 = r[1];
    for (let i = 0; i < n; i++) { const a = x0 + (x1 - x0) * i / n, b = x0 + (x1 - x0) * (i + 1) / n, ha = cinemaRampY(a, k), hb = cinemaRampY(b, k); if (ha < 0.001 && hb < 0.001) continue; SL[2].quad(M.carpetD, [a, Y[2] + ha, r[3]], [a, Y[2] + ha, r[2]], [b, Y[2] + hb, r[2]], [b, Y[2] + hb, r[3]], 6, 6); }
  }

  /* ===================== envelope ===================== */
  const T0 = 0.25, T1 = 0.15, BASE = -0.7;
  const bands = [[BASE, Y[1]], [Y[1], Y[2]], [Y[2], PAR_Y]];
  const layered = (axis, cOut, sgn, a0, a1, opsFor) => bands.forEach((b, lv) => {
    const ops = opsFor(lv), c0 = sgn * (cOut - T0), c1 = sgn * cOut, i0 = sgn * (cOut - T0 - T1);
    const lo = [Math.min(c0, c1), Math.max(c0, c1)], li = [Math.min(c0, i0), Math.max(c0, i0)];
    wall(SX, M.render, axis, lo[0], lo[1], a0, a1, b[0], b[1], ops); wall(SX, M.paint, axis, li[0], li[1], a0, a1, Math.max(b[0], lv ? Y[lv] : 0), b[1], ops);
  });
  const bay = (c, w, lv, yo = 1.2, yh = 3.1) => ({ a0: c - w / 2, a1: c + w / 2, y0: Y[lv] + yo, y1: Y[lv] + yo + yh });
  /* ---- front (lz = +35) ---- */
  const frontOps = lv => {
    const ops = [{ a0: -8, a1: 8, y0: -BIG, y1: BIG }];
    if (lv === 0) STORES.filter(s => s.ext).forEach(s => { const mid = (s.rect[0] + s.rect[1]) / 2, dw = (s.doorW || 3.2) + 0.2; ops.push({ a0: mid - dw / 2, a1: mid + dw / 2, y0: Y[0], y1: Y[0] + 3.5 }, { a0: s.rect[0] + 1.0, a1: mid - dw / 2 - 0.35, y0: Y[0] + 0.5, y1: Y[0] + 3.5 }, { a0: mid + dw / 2 + 0.35, a1: s.rect[1] - 1.0, y0: Y[0] + 0.5, y1: Y[0] + 3.5 }); });
    else for (const s of [-1, 1]) for (const c of [14, 20, 26, 32, 38, 44]) ops.push(bay(s * c, 4.2, lv));
    return ops;
  };
  layered('x', HD, 1, -HW, HW, frontOps);
  /* ---- back ---- */
  layered('x', HD, -1, -HW, HW, lv => lv === 1 ? [-40, -30, -20, -10, 0, 10, 20, 30, 40].map(c => bay(c, 2.6, lv, 2.2, 1.4)) : []);
  /* ---- left / right sides ---- */
  const sideOps = side => lv => { const ops = []; if (lv === 0) return ops; const skip = lv === 2 ? (side < 0 ? [[-6, 6]] : [[8, 22]]) : []; for (const c of [-28, -21, -14, -7, 0, 7, 14, 21, 28]) { if (skip.some(([a, b]) => c + 2.1 > a && c - 2.1 < b)) continue; if (lv === 1 && ((side < 0 && c > -4 && c < 4) || false)) { /* keep */ } ops.push(bay(c, 4.2, lv)); } return ops; };
  layered('z', HW, 1, -HD, HD, sideOps(1)); layered('z', HW, -1, -HD, HD, sideOps(-1));
  /* window glass + frames */
  frontOps(0).slice(1).forEach(o => { if (o.y0 > Y[0] + 0.1) windowUnit(SX, 'x', HD - 0.12, o.a0, o.a1, o.y0, o.y1, Math.max(2, Math.round((o.a1 - o.a0) / 2.2)), M.glassDark); });
  for (const lv of [1, 2]) { frontOps(lv).slice(1).forEach(o => windowUnit(SX, 'x', HD - 0.12, o.a0, o.a1, o.y0, o.y1, 2)); sideOps(1)(lv).forEach(o => windowUnit(SX, 'z', HW - 0.12, o.a0, o.a1, o.y0, o.y1, 2)); sideOps(-1)(lv).forEach(o => windowUnit(SX, 'z', -HW + 0.12, o.a0, o.a1, o.y0, o.y1, 2)); }
  [1].forEach(() => backWindows());
  function backWindows() { [-40, -30, -20, -10, 0, 10, 20, 30, 40].forEach(c => { const o = bay(c, 2.6, 1, 2.2, 1.4); windowUnit(SX, 'x', -HD + 0.12, o.a0, o.a1, o.y0, o.y1, 2); }); }
  /* envelope colliders (solid walls; openings are closed by glass or doors that the shop code opens up) */
  { const gaps = [[-8, 8]].concat(STORES.filter(x => x.ext).map(x => { const m = (x.rect[0] + x.rect[1]) / 2, w = (x.doorW || 3.2) + 0.2; return [m - w / 2, m + w / 2]; })).sort((p, q) => p[0] - q[0]);
    let cur = -HW; gaps.forEach(g => { addCol(cur, g[0], HD - 0.4, HD, -1, BIG); cur = g[1]; }); addCol(cur, HW, HD - 0.4, HD, -1, BIG);
    addCol(-HW, HW, -HD, -HD + 0.4, -1, BIG); addCol(-HW, -HW + 0.4, -HD, HD, -1, BIG); addCol(HW - 0.4, HW, -HD, HD, -1, BIG); }

  /* ---- parapet cap, roof edge, plant, skylight ---- */
  SX.box(-HW - 0.1, HW + 0.1, PAR_Y, PAR_Y + 0.14, HD - 0.4, HD + 0.1, M.coping); SX.box(-HW - 0.1, HW + 0.1, PAR_Y, PAR_Y + 0.14, -HD - 0.1, -HD + 0.4, M.coping); SX.box(HW - 0.4, HW + 0.1, PAR_Y, PAR_Y + 0.14, -HD, HD, M.coping); SX.box(-HW - 0.1, -HW + 0.4, PAR_Y, PAR_Y + 0.14, -HD, HD, M.coping);
  SX.box(-HW - 0.05, HW + 0.05, ROOF_Y - 0.5, ROOF_Y + 0.25, HD, HD + 0.12, M.clad);              // dark fascia band along the front
  [[-34, -10, 3], [-22, 15, 3], [22, -16, 3], [36, 12, 3], [-8, 26, 3], [10, -24, 3]].forEach(([x, z], i) => { const f = frame(SX, x, z, i * 0.4, ROOF_Y); f.box(M.frameL, 0, 0.9, 0, 3.4, 1.8, 2.2); f.cyl(M.black, 0, 1.82, 0, 0.9, 0.9, 0.05, 18); f.box(M.dark, 0, 0.1, 0, 3.6, 0.2, 2.4); });
  { const x0 = -VOID.x - 0.4, x1 = VOID.x + 0.4, z0 = -VOID.z - 0.4, z1 = VOID.z + 0.4, hr = 3.4, ye = ROOF_Y + 0.5;
    SX.box(x0, x1, ROOF_Y, ye, z0, z0 + 0.25, M.concrete); SX.box(x0, x1, ROOF_Y, ye, z1 - 0.25, z1, M.concrete); SX.box(x0, x0 + 0.25, ROOF_Y, ye, z0, z1, M.concrete); SX.box(x1 - 0.25, x1, ROOF_Y, ye, z0, z1, M.concrete);
    SX.quad(M.glass, [x0, ye, z1], [x1, ye, z1], [x1, ye + hr, 0], [x0, ye + hr, 0]); SX.quad(M.glass, [x1, ye, z0], [x0, ye, z0], [x0, ye + hr, 0], [x1, ye + hr, 0]);
    SX.quad(M.glass, [x0, ye, z0], [x0, ye, z1], [x0, ye + hr, 0], [x0, ye + hr, 0]); SX.quad(M.glass, [x1, ye, z1], [x1, ye, z0], [x1, ye + hr, 0], [x1, ye + hr, 0]);
    SX.box(x0, x1, ye + hr - 0.1, ye + hr + 0.1, -0.12, 0.12, M.frameL);
    const ang = Math.atan2(hr, z1);
    for (let x = x0 + 0.1; x <= x1; x += 4.2) for (const s of [-1, 1]) { const T = new THREE.Matrix4().makeTranslation(x, ye + hr / 2, s * z1 / 2).multiply(new THREE.Matrix4().makeRotationX(s * ang)); SX.geo(new THREE.BoxGeometry(0.12, 0.1, Math.hypot(hr, z1) + 0.1), M.frameL, T); }
  }

  /* ===================== the tower and entrance ===================== */
  const FZ = 38.2;
  SX.box(-10, -8, -0.2, PAR_Y + 3.4, HD, FZ, M.clad); SX.box(8, 10, -0.2, PAR_Y + 3.4, HD, FZ, M.clad);
  SX.box(-10, 10, ROOF_Y - 0.4, PAR_Y + 3.4, HD, FZ, M.clad); SX.box(-10.1, 10.1, PAR_Y + 3.4, PAR_Y + 3.55, HD - 0.1, FZ + 0.1, M.coping);
  const doorsX = [-4, 4], DW = 3.6;
  wall(SX, M.glass, 'x', FZ - 0.03, FZ + 0.01, -8, 8, 0, ROOF_Y - 0.4, doorsX.map(c => ({ a0: c - DW / 2, a1: c + DW / 2, y0: 0, y1: 3.2 })));
  for (let x = -8; x <= 8.01; x += 2) SX.box(x - 0.05, x + 0.05, 0, ROOF_Y - 0.4, FZ - 0.1, FZ + 0.1, M.frame);
  for (const y of [3.3, Y[1] - 0.3, Y[2] - 0.3, Y[2] + 2.6, ROOF_Y - 0.5]) SX.box(-8, 8, y - 0.06, y + 0.06, FZ - 0.1, FZ + 0.1, M.frame);
  for (const c of doorsX) { SX.box(c - DW / 2 - 0.08, c - DW / 2 + 0.02, 0, 3.3, FZ - 0.12, FZ + 0.12, M.frame); SX.box(c + DW / 2 - 0.02, c + DW / 2 + 0.08, 0, 3.3, FZ - 0.12, FZ + 0.12, M.frame); }
  addCol(-8, -DW / 2 - 4 - 0.1, FZ - 0.1, FZ + 0.1, -1, BIG); addCol(-4 + DW / 2, 4 - DW / 2, FZ - 0.1, FZ + 0.1, -1, BIG); addCol(4 + DW / 2, 8, FZ - 0.1, FZ + 0.1, -1, BIG);
  addCol(-10, -8, HD, FZ, -1, BIG); addCol(8, 10, HD, FZ, -1, BIG);
  addSign(X.mallSign(), 14.2, 3.9, 0, ROOF_Y + 2.1, FZ + 0.03, 0, { ext: true, day: 0.25, night: 1.7 });
  /* canopy */
  SX.box(-12, 12, 5.7, 6.1, FZ, FZ + 4.2, { def: M.clad, ny: M.steel }); SX.box(-12.05, 12.05, 5.6, 6.2, FZ + 4.1, FZ + 4.25, M.frameL);
  for (const x of [-11.6, -8, 8, 11.6]) { SX.box(x - 0.15, x + 0.15, 0, 5.7, FZ + 3.85, FZ + 4.15, M.frameL); addCol(x - 0.15, x + 0.15, FZ + 3.85, FZ + 4.15, -1, BIG); }
  for (let i = 0; i < 9; i++) SX.box(-10.4 + i * 2.6, -10.4 + i * 2.6 + 0.5, 5.66, 5.7, FZ + 1.5, FZ + 3.6, M.light);
  /* slat fins, flanking the tower and at the corners */
  for (const s of [-1, 1]) { SX.box(s * 10.1 - 0.0 + (s > 0 ? 0 : -3.2), s * 10.1 + (s > 0 ? 3.2 : 0), -0.2, PAR_Y - 0.5, HD, HD + 0.2, M.slats); SX.box(s * 47.5 - 1.5, s * 47.5 + 1.5, -0.2, PAR_Y, HD, HD + 0.2, M.slats); SX.box(HW, HW + 0.2, -0.2, PAR_Y, -3 * s - 3, -3 * s + 3, M.slats); }
  for (const s of [-1, 1]) { SX.box(s * HW - 0.1, s * HW + 0.1, -0.2, PAR_Y, HD - 1.4, HD + 0.1, M.clad); SX.box(s * HW - 0.1, s * HW + 0.1, -0.2, PAR_Y, -HD - 0.1, -HD + 1.4, M.clad); }
  /* exterior brand boards and side signs */
  STORES.filter(s => s.ext).forEach(s => addSign(X.brandSign(s.logo), 8.4, 2.62, (s.rect[0] + s.rect[1]) / 2, Y[0] + 4.95, HD + 0.03, 0, { ext: true, day: 0.22, night: 1.2 }));
  addSign(X.sideSign('cinema'), 7.4, 2.6, -HW - 0.03, Y[2] + 2.3, 0, -Math.PI / 2, { ext: true, day: 0.2, night: 1.2 });
  addSign(X.sideSign('fashion'), 6.2, 2.18, HW + 0.03, Y[2] + 2.3, 15, Math.PI / 2, { ext: true, day: 0.2, night: 1.2 });
  /* back: loading docks */
  for (const c of [-30, -15, 0, 15]) { SX.box(c - 1.8, c + 1.8, 0, 3.7, -HD - 0.2, -HD, M.steel); for (let i = 0; i < 8; i++) SX.box(c - 1.8, c + 1.8, i * 0.46, i * 0.46 + 0.04, -HD - 0.25, -HD - 0.2, M.dark); SX.box(c - 2.0, c + 2.0, 3.7, 3.9, -HD - 0.3, -HD, M.frame); SX.box(c - 1.6, c + 1.6, 0, 1.0, -HD - 1.2, -HD - 0.2, M.concrete); }
  SX.box(-34, 20, 4.6, 4.8, -HD - 4.5, -HD, M.clad); for (const x of [-33.6, -6.5, 19.6]) SX.box(x - 0.12, x + 0.12, 0, 4.6, -HD - 4.4, -HD - 4.2, M.frameL);

  /* ===================== interior: walls, shopfronts, doors ===================== */
  const wallSeen = new Set();
  function partyWall(lv, axis, c, a0, a1, mat = M.paint, ops = []) {
    if (Math.abs(c) === (axis === 'x' ? HD : HW)) return;
    const key = [axis, r3(c), r3(a0), r3(a1), lv].join('|'); if (wallSeen.has(key)) return; wallSeen.add(key);
    wall(SL[lv], mat, axis, c - 0.1, c + 0.1, a0, a1, Y[lv], Y[lv] + CLEAR, ops);
    if (axis === 'x') { const gaps = ops.slice().sort((p, q) => p.a0 - q.a0); let cur = a0; gaps.forEach(g => { colLevel(lv, cur, g.a0, c - 0.1, c + 0.1, CLEAR); cur = g.a1; }); colLevel(lv, cur, a1, c - 0.1, c + 0.1, CLEAR); }
    else { const gaps = ops.slice().sort((p, q) => p.a0 - q.a0); let cur = a0; gaps.forEach(g => { colLevel(lv, c - 0.1, c + 0.1, cur, g.a0, CLEAR); cur = g.a1; }); colLevel(lv, c - 0.1, c + 0.1, cur, a1, CLEAR); }
  }
  /* sliding-door panels (shared geometry per width) */
  const panelGeo = {};
  function panel(w) {
    if (panelGeo[w]) return panelGeo[w];
    const g = new THREE.BoxGeometry(w - 0.06, 3.0, 0.03); g.translate(0, 1.5, 0);
    const fr = [[w, 0.07, 0.07, 0, 0.03], [w, 0.07, 0.07, 0, 3.0], [0.07, 3.0, 0.07, -w / 2 + 0.035, 1.5], [0.07, 3.0, 0.07, w / 2 - 0.035, 1.5]].map(([a, b, c, x, y]) => { const q = new THREE.BoxGeometry(a, b, c); q.translate(x, y, 0); return q; });
    return panelGeo[w] = { glass: g, frame: mergeGeometries(fr) };
  }
  function addDoor(axis, c, a, w, y, lv, dirOut, ext = false) {
    /* axis 'x': wall runs along lx at lz = c, door centred at lx = a, opens toward dirOut (+1/-1 along lz). axis 'z': wall at lx = c, door at lz = a. */
    const pg = panel(w / 2), pa = [], rot = axis === 'z' ? Math.PI / 2 : 0;
    for (const s of [-1, 1]) {
      const g = new THREE.Group(); g.add(new THREE.Mesh(pg.glass, M.glass)); g.add(new THREE.Mesh(pg.frame, M.frame)); g.children[0].renderOrder = 3;
      g.rotation.y = rot; (ext ? group : levelGroups[lv]).add(g); pa.push({ g, s });
    }
    doors.push({ axis, c, a, w, y, lv, off: dirOut * 0.07, pa, open: 0 });
  }
  const doorGap = (mid, dw) => ({ a0: mid - dw / 2, a1: mid + dw / 2, y0: -BIG, y1: BIG });

  STORES.forEach(st => {
    const lv = st.level, [x0, x1, z0, z1] = st.rect, [fx, fz] = FACE[st.face], S = SL[lv], Yl = Y[lv];
    const cx = (x0 + x1) / 2, cz = (z0 + z1) / 2;
    if (st.type === 'cinema') { buildCinema(st); return; }
    /* store frame: origin at the middle of the shop front, v runs into the shop */
    const fxp = fx > 0 ? x1 : fx < 0 ? x0 : cx, fzp = fz > 0 ? z1 : fz < 0 ? z0 : cz, din = [-fx, -fz], ry = Math.atan2(din[0], din[1]);
    const backLine = fx ? (fx > 0 ? x0 : x1) : (fz > 0 ? z0 : z1), onEnv = Math.abs(backLine) === (fx ? HW : HD);
    const W = fx ? (z1 - z0) : (x1 - x0), D = (fx ? (x1 - x0) : (z1 - z0)) - (onEnv ? 0.4 : 0);        // the envelope's inner face is 0.4 m inside the outer line
    const F = frame(S, fxp, fzp, ry, Yl), rng = mulberry32(1000 + st.id * 17);
    const toL = (u, v) => ({ x: fxp + Math.cos(ry) * u + Math.sin(ry) * v, z: fzp - Math.sin(ry) * u + Math.cos(ry) * v });
    const ctx = {
      st, W, D, f: F, S, M, rng,
      col(u, v, hu, hv) { const a = toL(u - hu, v - hv), b = toL(u + hu, v + hv); colLevel(lv, a.x, b.x, a.z, b.z, 2.2); },
      sg(map, w, h, u, y, v, face, o = {}) { const p = toL(u, v), th = { door: ry + Math.PI, back: ry, left: ry - Math.PI / 2, right: ry + Math.PI / 2 }[face || 'door']; return addSign(map, w, h, p.x, Yl + y, p.z, th, Object.assign({ level: lv }, o)); }
    };
    const lightGrid = () => { for (let u = -W / 2 + 2; u < W / 2 - 1; u += 4) for (let v = 2; v < D - 1; v += 4) { const p = toL(u, v); S.box(p.x - 0.6, p.x + 0.6, Yl + CLEAR - 0.03, Yl + CLEAR, p.z - 0.6, p.z + 0.6, M.light); } };
    if (st.open) { buildStore(ctx); lightGrid(); return; }
    /* walls: two sides + back (dedupe handles shared party walls) */
    if (fx) { partyWall(lv, 'x', z0, x0, x1); partyWall(lv, 'x', z1, x0, x1); partyWall(lv, 'z', fx > 0 ? x0 : x1, z0, z1); }
    else { partyWall(lv, 'z', x0, z0, z1); partyWall(lv, 'z', x1, z0, z1); partyWall(lv, 'x', fz > 0 ? z0 : z1, x0, x1); }
    /* shop front on the concourse side */
    const dw = st.doorW || 3.2, axis = fx ? 'z' : 'x', c = fx ? fxp : fzp, a0 = fx ? z0 : x0, a1 = fx ? z1 : x1, mid = st.doorAt !== undefined ? st.doorAt : (a0 + a1) / 2, out = fx ? fx : fz;
    wall(S, M.dark, axis, c - 0.1, c + 0.1, a0, a1, Yl, Yl + 0.45, [doorGap(mid, dw)]);
    wall(S, M.dark, axis, c - 0.1, c + 0.1, a0, a1, Yl + 3.5, Yl + CLEAR, []);
    wall(S, M.glassIn, axis, c - 0.02, c + 0.02, a0, a1, Yl + 0.45, Yl + 3.5, [doorGap(mid, dw)]);
    const nM = Math.floor((a1 - a0) / 2.4); for (let i = 0; i <= nM; i++) { const u = a0 + (a1 - a0) * i / nM; axis === 'x' ? S.box(u - 0.04, u + 0.04, Yl + 0.45, Yl + 3.5, c - 0.07, c + 0.07, M.frame) : S.box(c - 0.07, c + 0.07, Yl + 0.45, Yl + 3.5, u - 0.04, u + 0.04, M.frame); }
    for (const e of [mid - dw / 2, mid + dw / 2]) axis === 'x' ? S.box(e - 0.05, e + 0.05, Yl, Yl + 3.55, c - 0.1, c + 0.1, M.frameL) : S.box(c - 0.1, c + 0.1, Yl, Yl + 3.55, e - 0.05, e + 0.05, M.frameL);
    if (axis === 'x') { colLevel(lv, a0, mid - dw / 2, c - 0.1, c + 0.1, CLEAR); colLevel(lv, mid + dw / 2, a1, c - 0.1, c + 0.1, CLEAR); } else { colLevel(lv, c - 0.1, c + 0.1, a0, mid - dw / 2, CLEAR); colLevel(lv, c - 0.1, c + 0.1, mid + dw / 2, a1, CLEAR); }
    addDoor(axis, c, mid, dw, Yl, lv, out, false);
    /* sign over the door (concourse side) */
    const sc = X.shopSign(st.name, st.sign[0], st.sign[1], st.sign[2]);
    const sw = Math.min(a1 - a0 - 0.4, 8.0);
    addSign(sc, sw, sw * 0.1875, axis === 'x' ? mid : c + out * 0.13, Yl + 4.08, axis === 'x' ? c + out * 0.13 : mid, axis === 'x' ? (out > 0 ? 0 : Math.PI) : (out > 0 ? Math.PI / 2 : -Math.PI / 2), { level: lv, k: 0.9 });
    /* ground-floor shops with an outside entrance: a second door on the street side */
    if (st.ext) addDoor('x', HD, mid_ext(st), dw, Y[0], 0, 1, true);
    buildStore(ctx);
    /* ceiling light panels */
    lightGrid();
  });
  function mid_ext(st) { return (st.rect[0] + st.rect[1]) / 2; }
  function buildCinema(st) {
    const lv = 2, Yl = Y[2], S = SL[2], dim = M.cd(0x140d1f, 0.9), scr = X.cinemaScreen(); cinemaScreenObj = scr;
    /* lobby (open to the concourse) */
    const lob = CINEMA.lobby, lfp = [(lob[0] + lob[1]) / 2, lob[3]], F = frame(S, lfp[0], lfp[1], Math.PI, Yl), rng = mulberry32(333);
    const mk = (fxp, fzp, ry, W, D) => { const toL = (u, v) => ({ x: fxp + Math.cos(ry) * u + Math.sin(ry) * v, z: fzp - Math.sin(ry) * u + Math.cos(ry) * v }); return { toL, f: frame(S, fxp, fzp, ry, Yl), ry, W, D, S, M, rng, st, col(u, v, hu, hv) { const a = toL(u - hu, v - hv), b = toL(u + hu, v + hv); colLevel(lv, a.x, b.x, a.z, b.z, 2.2); }, sg(map, w, h, u, y, v, face, o = {}) { const p = toL(u, v), th = { door: ry + Math.PI, back: ry, left: ry - Math.PI / 2, right: ry + Math.PI / 2 }[face || 'door']; return addSign(map, w, h, p.x, Yl + y, p.z, th, Object.assign({ level: lv }, o)); } }; };
    const L = mk(lfp[0], lfp[1], Math.PI, lob[1] - lob[0], 13.6); L.ctx = { part: 'lobby' }; buildStore(Object.assign(L, { ctx: { part: 'lobby' } }));
    /* two halls: walls against the concourse and the lobby (with a door), dark finishes */
    const doorZ = -28;
    for (const [k, r, lx] of [['A', CINEMA.hallA, -14], ['B', CINEMA.hallB, 14]]) {
      partyWall(2, 'x', -21, r[0], r[1], dim); partyWall(2, 'z', lx, -35, -21, dim, [doorGap(doorZ, 3.2)]);
      const fxp = lx, fzp = doorZ, ry = k === 'A' ? -Math.PI / 2 : Math.PI / 2, W = 14, D = (r[1] - r[0]) - (k === 'B' ? 0.4 : 0.1);
      const H = mk(fxp, fzp, ry, W, D); H.ctx = { part: 'hall', screen: scr.texture, rampY: v => cinemaRampY(k === 'A' ? lx - v : lx + v, k) };
      buildStore(Object.assign(H, { ctx: H.ctx }));
      addDoor('z', lx, doorZ, 3.2, Yl, 2, 1, false); const lastDoor = doors[doors.length - 1]; lastDoor.dim = true;
      for (let u = r[0] + 2; u < r[1] - 1; u += 4) for (let z = -33; z < -21; z += 4) S.box(u - 0.4, u + 0.4, Yl + CLEAR - 0.03, Yl + CLEAR, z - 0.4, z + 0.4, M.neon);
      addSign(X.simpleLabel(k === 'A' ? 'SCREEN 1' : 'SCREEN 2', '#240046', '#ff5dc8', 384, 100), 2.4, 0.62, (r[0] + r[1]) / 2 > 0 ? r[0] + 8 : r[1] - 8, Yl + 3.5, -20.88, Math.PI, { level: 2, k: 0.9 });
    }
    const lights = lob; for (let u = lob[0] + 2; u < lob[1]; u += 4) for (let z = -33; z < -21; z += 4) S.box(u - 0.6, u + 0.6, Yl + CLEAR - 0.03, Yl + CLEAR, z - 0.6, z + 0.6, M.light);
  }

  /* ===================== concourse: balustrades, ceiling lights, furniture ===================== */
  for (const lv of [1, 2]) {
    const S = SL[lv], y = Y[lv], vx = VOID.x, vz = VOID.z;
    const rail = (x0, x1, z0, z1) => { S.box(x0, x1, y, y + 0.12, z0, z1, M.steel); S.box(x0 + 0.02, x1 - 0.02, y + 0.12, y + 1.1, z0 + 0.04, z1 - 0.04, M.glassIn); S.box(x0 - 0.02, x1 + 0.02, y + 1.1, y + 1.18, z0 - 0.02, z1 + 0.02, M.chrome); colLevel(lv, x0, x1, z0, z1, 1.2); };
    rail(-vx - 0.1, vx + 0.1, -vz - 0.1, -vz + 0.1); rail(-vx - 0.1, vx + 0.1, vz - 0.1, vz + 0.1); rail(-vx - 0.1, -vx + 0.1, -vz, vz); rail(vx - 0.1, vx + 0.1, -vz, vz);
    for (const c of [lv - 1]) for (const s of [-1, 1]) { const w = wellRect(c, s); S.box(w.x0, w.x0 + 0.05, y, y + 0.12, w.z0, w.z1, M.steel); S.box(w.x1 - 0.05, w.x1, y, y + 0.12, w.z0, w.z1, M.steel); }
    for (let x = -33; x <= 33; x += 6) for (let z = -18; z <= 18; z += 6) { if (inVoid(x, z) || inWell(lv, x, z) || Math.abs(x) < 3 && false) continue; if (Math.abs(x) > INNER.x - 1 && false) continue; SL[lv].box(x - 0.7, x + 0.7, y + CLEAR - 0.03, y + CLEAR, z - 0.7, z + 0.7, M.light); }
  }
  for (let x = -33; x <= 33; x += 6) for (let z = -18; z <= 18; z += 6) { if (inVoid(x, z) && false) continue; if (Math.abs(x) < VOID.x && Math.abs(z) < VOID.z) continue; SL[0].box(x - 0.7, x + 0.7, Y[0] + CLEAR - 0.03, Y[0] + CLEAR, z - 0.7, z + 0.7, M.light); }
  for (let x = -VOID.x + 3; x < VOID.x; x += 6) { SL[2].box(x - 0.1, x + 0.1, ROOF_Y - 0.5, ROOF_Y - 0.3, -VOID.z, VOID.z, M.frameL); }
  const rngF = mulberry32(88);
  const plantAt = (lv, x, z, s = 1) => { const f = frame(SL[lv], x, z, 0, Y[lv]); f.box(M.potD, 0, 0.3 * s, 0, 0.7 * s, 0.6 * s, 0.7 * s); for (let i = 0; i < 7; i++) f.sph(i % 2 ? M.leaf : M.leaf2, (rngF() - 0.5) * 0.5 * s, (0.9 + rngF() * 0.9) * s, (rngF() - 0.5) * 0.5 * s, (0.26 + rngF() * 0.14) * s, 1, [1, 1.3, 1]); colLevel(lv, x - 0.4 * s, x + 0.4 * s, z - 0.4 * s, z + 0.4 * s, 1.5); };
  const benchAt = (lv, x, z, ry = 0) => { const f = frame(SL[lv], x, z, ry, Y[lv]); f.box(M.woodL, 0, 0.45, 0, 1.8, 0.07, 0.5); f.box(M.woodL, 0, 0.75, -0.22, 1.8, 0.5, 0.05); for (const s of [-1, 1]) f.box(M.black, s * 0.8, 0.22, 0, 0.06, 0.44, 0.4); const c = Math.abs(Math.sin(ry)) > 0.5; colLevel(lv, x - (c ? 0.3 : 0.95), x + (c ? 0.3 : 0.95), z - (c ? 0.95 : 0.3), z + (c ? 0.95 : 0.3), 1.0); };
  const kiosk = (lv, x, z, label, col) => { const f = frame(SL[lv], x, z, 0, Y[lv]); f.box(M.c(col, 0.5), 0, 0.55, 0, 2.2, 1.1, 1.0); f.box(M.white, 0, 1.13, 0, 2.3, 0.06, 1.1); for (const sx of [-1, 1]) for (const sz of [-1, 1]) f.box(M.chrome, sx * 1.05, 1.7, sz * 0.45, 0.04, 1.2, 0.04); f.box(M.c(col, 0.6), 0, 2.35, 0, 2.4, 0.12, 1.2); colLevel(lv, x - 1.2, x + 1.2, z - 0.6, z + 0.6, 2.2); addSign(X.simpleLabel(label, '#' + col.toString(16).padStart(6, '0'), '#fff', 384, 80), 2.0, 0.42, x, Y[lv] + 2.0, z + 0.62, 0, { level: lv, k: 0.9 }); addSign(X.simpleLabel(label, '#' + col.toString(16).padStart(6, '0'), '#fff', 384, 80), 2.0, 0.42, x, Y[lv] + 2.0, z - 0.62, Math.PI, { level: lv, k: 0.9 }); };
  for (const lv of [0, 1, 2]) {
    for (const x of [-30, -18, 18, 30]) plantAt(lv, x, -19.2, 1.1);
    for (const x of [-22, -12, 12, 22]) plantAt(lv, x, 19.2, 1.1);
    for (const s of [-1, 1]) { benchAt(lv, s * 33, -9, s > 0 ? -Math.PI / 2 : Math.PI / 2); benchAt(lv, s * 33, 9, s > 0 ? -Math.PI / 2 : Math.PI / 2); }
    for (const x of [-VOID.x - 2.6, VOID.x + 2.6]) { benchAt(lv, x, -8.6, x < 0 ? Math.PI / 2 : -Math.PI / 2); benchAt(lv, x, 8.6, x < 0 ? Math.PI / 2 : -Math.PI / 2); }
  }
  kiosk(0, -9, 15.5, 'PHONE REPAIR', 0x3a86ff); kiosk(0, 9, -15.5, 'SWEET TREATS', 0xd63384); kiosk(1, -9, 15.5, 'SUNGLASSES', 0xe08a00); kiosk(1, 9, -15.5, 'FRESH JUICE', 0x2a9d8f); kiosk(2, -9, 15.5, 'GIFTS & CARDS', 0x7b2cbf); kiosk(2, 9, -15.5, 'COOKIES', 0xbc6c25);
  /* directory boards beside the entrance */
  for (const x of [-12, 12]) { const f = frame(SL[0], x, 17.0, 0, Y[0]); f.box(M.dark, 0, 1.25, 0, 1.6, 2.5, 0.12); addSign(X.directoryTex(STORES), 1.45, 1.93, x, Y[0] + 1.3, 17.07, 0, { level: 0, k: 0.8 }); colLevel(0, x - 0.85, x + 0.85, 16.9, 17.1, 2.6); }

  /* ----- the penguin fountain in the middle of the atrium (ground floor) ----- */
  { const f = frame(SL[0], 0, 0, 0, Y[0]);
    f.cyl(M.marble, 0, 0.3, 0, 3.6, 3.6, 0.6, 40); 
    f.cyl(M.marble, 0, 0.9, 0, 1.2, 1.5, 0.55, 24);       // plinth
    f.sph(M.c(0x14181f, 0.4), 0, 2.0, 0, 0.62, 2, [1, 1.7, 0.85]); f.sph(M.white, 0, 1.95, 0.22, 0.46, 2, [0.95, 1.55, 0.6]);       // body + belly
    f.sph(M.c(0x14181f, 0.4), 0, 3.15, 0, 0.36, 2); f.box(M.c(0xff9f1c, 0.5), 0, 3.12, 0.36, 0.14, 0.07, 0.3, [0.2, 0, 0]);
    f.sph(M.white, -0.14, 3.2, 0.3, 0.07, 1); f.sph(M.white, 0.14, 3.2, 0.3, 0.07, 1);
    for (const s of [-1, 1]) { f.box(M.c(0x14181f, 0.4), s * 0.66, 2.0, 0, 0.1, 1.2, 0.5, [0, 0, s * 0.35]); f.box(M.c(0xff9f1c, 0.5), s * 0.25, 1.3, 0.28, 0.3, 0.07, 0.4); }
    for (let i = 0; i < 40; i++) { const a = i * TAU / 40; f.box(M.marble, Math.cos(a) * 3.55, 0.7, Math.sin(a) * 3.55, 0.3, 0.2, 0.58, [0, -a, 0]); }   // rim round the open bowl
    f.cyl(M.c(0x2f8fc4, 0.3), 0, 0.605, 0, 3.45, 3.45, 0.01, 40);                                                    // blue tile floor of the bowl
    group.add(waterDisc(3.45, 0, Y[0] + 0.74, 0, { depth: 0.45, churn: 0.7, indoor: true }), fountainJets(0, 0, [{ n: 420, y: Y[0] + 0.76, speed: 3.3, out: -1.1, from: 3.2, floor: Y[0] + 0.74, streams: 14 }]));
    addCol(-3.9, 3.9, -3.9, 3.9, Y[0] - 0.2, Y[0] + 3.5);
    addSign(X.simpleLabel("CHILOZ WORLD", '#0b3c5d', '#e6f7ff', 512, 110), 2.6, 0.56, 0, Y[0] + 0.78, 3.82, 0, { level: 0, k: 0.8 });
  }
  /* ----- planters round the void edge on the ground floor ----- */
  [[-VOID.x + 1, -VOID.z + 1], [VOID.x - 1, -VOID.z + 1], [-VOID.x + 1, VOID.z - 1], [VOID.x - 1, VOID.z - 1]].forEach(([x, z]) => plantAt(0, x, z, 1.5));

  /* ===================== escalators ===================== */
  const esc = buildEscalators({
    S: SE, M, group, addCol,
    addSign: (map, w, h, x, y, z, ry) => addSign(map, w, h, x, y, z, ry, { k: 0.9 }),
    indoor: (mat, k) => indoorPatch(mat, k)
  });

  /* ===================== the site (car park, cars, lamps, palms, plaza ...) ===================== */
  const site = buildSite({ group, M, addCol, terrainH, addSign });

  /* ===================== build all meshes ===================== */
  SX.build(group, { cast: true }); SE.build(group, { cast: false });
  SL.forEach((S, i) => S.build(levelGroups[i], { cast: false }));
  levelGroups.forEach(g => g.traverse(o => { if (o.isMesh && o.material && o.material.map === undefined) o.frustumCulled = true; }));

  /* ===================== queries ===================== */
  const toLocal = (x, z) => ({ lx: z - MALL.z, lz: MALL.x - x });
  const inFoot = (lx, lz) => Math.abs(lx) <= HW && Math.abs(lz) <= HD, inFoyer = (lx, lz) => Math.abs(lx) <= 8 && lz > HD && lz <= 38.2;
  const inLand = (x, z) => Math.abs(x - MALL.land.x) < MALL.land.hx && Math.abs(z - MALL.land.z) < MALL.land.hz;
  function slabAt(lv, lx, lz) {
    if (!(inFoot(lx, lz) || inFoyer(lx, lz))) return false;
    if (lv >= 1 && (inVoid(lx, lz) || inWell(lv, lx, lz))) return false;
    return true;
  }
  function floorAt(x, z, fy = 0) {
    const { lx, lz } = toLocal(x, z); if (!inLand(x, z)) return null;
    const c = [];
    if (inFoot(lx, lz) || inFoyer(lx, lz)) {
      c.push(Y[0]);
      for (const lv of [1, 2]) if (slabAt(lv, lx, lz)) { let h = Y[lv]; if (lv === 2) for (const k of ['A', 'B']) if (inR(lx, lz, hallRects[k])) h += cinemaRampY(lx, k); c.push(h); }
      esc.floorCandidates(lx, lz, c);
    } else if (lz > HD && lz < 48 && Math.abs(lx) < 30) c.push(0.06); else c.push(0.04);
    const rel = fy - MALL_Y; let best = null; c.sort((a, b) => a - b);
    for (const h of c) if (h <= rel + 0.75) best = h; if (best === null) best = c[0];
    return MALL_Y + best;
  }
  const box = { x0: 1e9, x1: -1e9, z0: 1e9, z1: -1e9 };
  function blockedAt(x, z, fy) {
    const R = 0.28;
    for (let i = 0; i < ycols.length; i++) { const c = ycols[i]; if (x > c.x0 - R && x < c.x1 + R && z > c.z0 - R && z < c.z1 + R && fy < c.y1 - 0.25 && fy + 1.7 > c.y0) return true; }
    return false;
  }
  function drift(x, z, fy, dt) {
    const { lx, lz } = toLocal(x, z); if (!inFoot(lx, lz)) return null;
    const d = esc.drift(lx, lz, fy - MALL_Y, dt); return d ? { dx: -d.dlz, dz: d.dlx } : null;
  }
  function where(x, z, fy) {
    const { lx, lz } = toLocal(x, z); if (!(inFoot(lx, lz) || inFoyer(lx, lz))) return null;
    const rel = fy - MALL_Y; return LEVEL_NAMES[rel < Y[1] - 1 ? 0 : rel < Y[2] - 1 ? 1 : 2];
  }
  const sp = mallToWorld(0, 62); const spawn = { x: sp.x, z: sp.z, yaw: -Math.PI / 2, pitch: 0.05 };
  function levelSpawn(lv, lx = 0, lz = 26) { const p = mallToWorld(lx, lz); return { x: p.x, z: p.z, y: MALL_Y + Y[lv], yaw: -Math.PI / 2, pitch: 0 }; }

  /* ===================== night, update ===================== */
  function setNight(n) {
    nightSigns.forEach(s => { s.mat.emissiveIntensity = s.day + (s.night - s.day) * n; });
    site.setNight(n); M.frame.emissive.setScalar(0); M.clad.emissive.setScalar(0.05 * n);
  }
  let doorT = 0, scrT = 0, levelDist = 130, levelSpan = 2;                            // shop floors are only drawn this close to the mall (quality tier sets it)
  const near = { v: false };
  function update(dt, t, player) {
    const dx = player.x - MALL.x, dz = player.z - MALL.z, d = Math.hypot(dx, dz), active = d < 130;
    near.v = active;
    /* shop floors: all of them from close by on good hardware; on the phone tier only the floor you are on and its neighbours
       (from outside: the two lower floors), which is all you can really see */
    { const w = levelSpan < 2 ? where(player.x, player.z, player.y - 1.7) : null, cur = w ? LEVEL_NAMES.indexOf(w) : -1;
      levelGroups.forEach((g, i) => { g.visible = d < levelDist && (levelSpan >= 2 || (cur < 0 ? i <= 1 : Math.abs(i - cur) <= levelSpan)); }); } esc.update(dt, d < 90);
    if (!active) return;
    const lxp = player.z - MALL.z, lzp = MALL.x - player.x, py = player.y - 1.7 - MALL_Y;
    for (const dr of doors) {
      const along = dr.axis === 'x' ? lxp : lzp, across = dr.axis === 'x' ? lzp : lxp;
      const dist = Math.hypot(along - dr.a, across - dr.c), sameLevel = Math.abs(py - dr.y) < 3.2 || dr.c > HD - 0.01 && py < 2;
      const target = dist < 4.2 && sameLevel ? 1 : 0; dr.open += (target - dr.open) * Math.min(1, dt * 5);
      const w2 = dr.w / 2, shift = dr.open * (w2 - 0.05);
      dr.pa.forEach(({ g, s }) => { const along2 = dr.a + s * (w2 / 2 + s * s * 0 ) + s * shift; if (dr.axis === 'x') g.position.set(along2, dr.y, dr.c + dr.off); else g.position.set(dr.c + dr.off, dr.y, along2); });
    }
    if (cinemaScreenObj && player.y - MALL_Y > Y[2] - 1.5 && Math.abs(lxp) < 62 && lzp < -10 && (scrT += dt) > 0.12) { scrT = 0; cinemaScreenObj.draw(t); }
  }
  /* closed positions on the first frame */
  update(0.0, 0, { x: MALL.x - 200, z: MALL.z, y: 0 }); doors.forEach(dr => { const w2 = dr.w / 2; dr.pa.forEach(({ g, s }) => { const a = dr.a + s * w2 / 2; dr.axis === 'x' ? g.position.set(a, dr.y, dr.c + dr.off) : g.position.set(dr.c + dr.off, dr.y, a); }); });
  setNight(0);
  return { group, colliders: [], floorAt, blockedAt, drift, where, setNight, update, spawn, levelSpawn, esc, doors, site, cols: ycols, MALL_NAME, setLevelDist(v, span = 2) { levelDist = v; levelSpan = span; } };
}
