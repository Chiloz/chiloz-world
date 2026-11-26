/* ==========================================================================
   villa.js — "The Villa" (the Expensive House): a two-storey modern villa with a curved, slatted upper volume,
   stone cheek wall, covered terrace, pool, double-skinned interior with a floor-to-ceiling aquarium, garden and gate.
   Built from the supplied reference pictures (front / back / left / right elevations, roof plan, interior portfolio).

   Public API:  const villa = buildVilla({ scene, terrainH });
     villa.colliders / villa.blockedAt(x, z, feetY)   walls with a height range (two floors share the same x,z)
     villa.floorAt(x, z, feetY)                       floor height (feetY picks the right storey) or null
     villa.spawn / villa.spawnInside                  where "go to the villa" puts you
     villa.setNight(n)  0..1  lamps, LEDs, pool + aquarium lighting       villa.update(t, dt, player)
   ========================================================================== */
/* global THREE */
import { VILLA, villaToWorld } from './config.js';
import { VILLA_Y } from './layout.js';
import { F, TOP1, F2, TOP2, ROOF, UF, POOL, DECK, AQ, PLOT } from './villaplan.js';
import { Mesher, mx } from './mesher.js';
import { M, T, setNightMats } from './villamats.js';
import { buildInterior } from './villainterior.js';
import { buildPool } from './pool.js';
import { buildAquarium } from './aquarium.js';
import { buildGarden } from './villagarden.js';

const WX0 = -10.65, WX1 = 11.0, WZ0 = -7.65;            // outer faces of the body: west, east, back

export function buildVilla({ scene, terrainH, lite = false }) {
  const group = new THREE.Group(); group.name = 'villa';
  group.position.set(VILLA.x, VILLA_Y, VILLA.z); group.rotation.y = VILLA.rot;
  const S = new Mesher();
  const colliders = [], floors = [], anim = [], nightFns = [], lights = [];
  const col = (x0, x1, z0, z1, y0 = -1, y1 = 9) => colliders.push({ x0: Math.min(x0, x1), x1: Math.max(x0, x1), z0: Math.min(z0, z1), z1: Math.max(z0, z1), y0, y1 });
  const floor = (x0, x1, z0, z1, y) => floors.push({ x0: Math.min(x0, x1), x1: Math.max(x0, x1), z0: Math.min(z0, z1), z1: Math.max(z0, z1), y });
  const box = (x0, x1, y0, y1, z0, z1, m) => S.box(x0, x1, y0, y1, z0, z1, m);

  /* ---- glowing points (bulbs, lanterns, LED spots): additive round sprites, three sizes, one draw call each ---- */
  const glowSets = { s: { pos: [], col: [], size: 0.34 }, m: { pos: [], col: [], size: 0.6 }, l: { pos: [], col: [], size: 2.2 } };
  const glowP = (k, x, y, z, hex = 0xffc884, a = 1) => { const g = glowSets[k], c = new THREE.Color(hex); g.pos.push(x, y, z); g.col.push(c.r * a, c.g * a, c.b * a); };
  /* additive light pools / wall washes: one merged mesh each */
  const decalM = new THREE.MeshBasicMaterial({ map: T.pool, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0, fog: false, color: 0xffffff }); decalM.userData = { tile: 1, noShadow: true, order: 2, night: 0.85 };
  const washM = new THREE.MeshBasicMaterial({ map: T.wash, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0, fog: false, color: 0xffffff, side: THREE.DoubleSide }); washM.userData = { tile: 1, noShadow: true, order: 2, night: 0.6 };
  const decals = new Mesher();
  /* a pool of light on a floor (y) centred at (x,z), radius r, colour */
  const lightPool = (x, y, z, r, hex = 0xffbe7a, a = 0.5) => { const c = new THREE.Color(hex).multiplyScalar(a); const g = new THREE.PlaneGeometry(r * 2, r * 2); g.rotateX(-Math.PI / 2); g.translate(x, y + 0.012, z); decals.geo(g, decalM, null, [c.r, c.g, c.b]); };
  const decalVC = decalM; decalVC.vertexColors = true; washM.vertexColors = true;
  /* a vertical wash on a wall: wall plane at `at` along axis ax ('x': wall runs along x at z=at, faces +z if dir>0), centred on s, top y, width w, height h */
  const wallWash = (ax, at, dir, s, yTop, w, h, hex = 0xffc27a, a = 0.55) => {
    const c = new THREE.Color(hex).multiplyScalar(a), g = new THREE.PlaneGeometry(w, h); g.translate(0, -h / 2, 0);   // top edge at y = 0
    if (ax === 'x') { if (dir < 0) g.rotateY(Math.PI); g.translate(s, yTop, at + dir * 0.012); } else { g.rotateY(dir > 0 ? Math.PI / 2 : -Math.PI / 2); g.translate(at + dir * 0.012, yTop, s); }
    decals.geo(g, washM, null, [c.r, c.g, c.b]);
  };

  /* ---------- shared builders ---------- */
  /* a straight wall with openings. ax 'x': runs along x at z = at;  ax 'z': runs along z at x = at.
     faces { def, p, n, top }: p = +normal side material, n = -normal side. ops: { c, w, sill, head, kind: 'win' | 'door' | 'open' } */
  function wall(ax, at, s0, s1, th, y0, y1, faces, ops = [], o = {}) {
    const h = th / 2, def = faces.def, top = faces.top || def;
    const mats = ax === 'x' ? { def, pz: faces.p || def, nz: faces.n || def, py: top, ny: null } : { def, px: faces.p || def, nx: faces.n || def, py: top, ny: null };
    const piece = (p0, p1, ya, yb, solid) => {
      if (p1 - p0 < 1e-3 || yb - ya < 1e-3) return;
      if (ax === 'x') { box(p0, p1, ya, yb, at - h, at + h, mats); if (solid) col(p0, p1, at - h, at + h, ya, yb); }
      else { box(at - h, at + h, ya, yb, p0, p1, mats); if (solid) col(at - h, at + h, p0, p1, ya, yb); }
    };
    let cur = s0;
    for (const op of ops.slice().sort((a, b) => a.c - b.c)) {
      const o0 = op.c - op.w / 2, o1 = op.c + op.w / 2, sill = op.sill || 0, head = op.head === undefined ? 2.4 : op.head;
      piece(cur, o0, y0, y1, true);
      if (sill > 0) piece(o0, o1, y0, y0 + sill, true);
      piece(o0, o1, y0 + head, y1, false);
      if (op.kind === 'win') { if (ax === 'x') col(o0, o1, at - h, at + h, y0, y0 + head); else col(at - h, at + h, o0, o1, y0, y0 + head); }
      cur = o1;
    }
    piece(cur, s1, y0, y1, true);
  }
  /* glazing in a wall opening: frame + glass; the wall pane at (ax, at), from s0 to s1, ya..yb */
  function glaze(ax, at, s0, s1, ya, yb, o = {}) {
    const ft = o.frame || 0.06, fd = o.depth || 0.12, gl = o.glass || M.glass, mull = o.mull === undefined ? 0 : o.mull, fm = o.fm || M.frame;
    const B = (a0, a1, b0, b1, c0, c1) => ax === 'x' ? box(a0, a1, b0, b1, at - c1, at + c1, fm) : box(at - c1, at + c1, b0, b1, a0, a1, fm);
    const P = (a0, a1, b0, b1) => ax === 'x' ? box(a0, a1, b0, b1, at - 0.008, at + 0.008, gl) : box(at - 0.008, at + 0.008, b0, b1, a0, a1, gl);
    B(s0, s1, ya, ya + ft, 0, fd / 2); B(s0, s1, yb - ft, yb, 0, fd / 2);
    B(s0, s0 + ft, ya, yb, 0, fd / 2); B(s1 - ft, s1, ya, yb, 0, fd / 2);
    const n = mull > 0 ? Math.max(1, Math.round((s1 - s0) / mull)) : 1;
    for (let i = 1; i < n; i++) { const x = s0 + (s1 - s0) * i / n; B(x - ft / 2, x + ft / 2, ya, yb, 0, fd / 2 * 0.9); }
    if (o.transom) B(s0, s1, o.transom - ft / 2, o.transom + ft / 2, 0, fd / 2 * 0.9);
    P(s0 + ft, s1 - ft, ya + ft, yb - ft);
  }
  /* a floor-to-ceiling glass wall with optional open gaps (sliding doors, with a slid-back panel beside each gap) */
  function glassWall(ax, at, s0, s1, ya, yb, gaps = [], o = {}) {
    const edges = [s0]; gaps.forEach(g => edges.push(g[0], g[1])); edges.push(s1);
    for (let i = 0; i < edges.length; i += 2) {
      const a = edges[i], b = edges[i + 1]; if (b - a < 0.05) continue;
      glaze(ax, at, a, b, ya, yb, Object.assign({ mull: o.mull || 1.7 }, o));
      if (ax === 'x') col(a, b, at - 0.07, at + 0.07, ya - 0.2, yb); else col(at - 0.07, at + 0.07, a, b, ya - 0.2, yb);
    }
    gaps.forEach(g => {                                      // the slid-back leaf of each opening, offset so it overlaps the fixed pane beside it
      const w = g[1] - g[0], off = o.slideOff || 0.1;
      if (ax === 'x') glaze('x', at + off, g[1] - 0.15 + 0.0, g[1] + w - 0.15, ya, yb, { glass: o.glass, frame: 0.05, depth: 0.07 });
    });
  }
  const slab = (outline, holes, y0, y1, mats) => S.prism(outline, holes, y0, y1, mats);
  const arcPts = (cx, cz, r, a0, a1, n) => Array.from({ length: n + 1 }, (_, i) => { const a = a0 + (a1 - a0) * i / n; return [cx + r * Math.cos(a), cz + r * Math.sin(a)]; });

  const plasterFaces = { def: M.plaster, n: M.plasterIn, p: M.plaster };
  const ctx = { lite, group, S, M, T, col, floor, box, wall, glaze, glassWall, slab, arcPts, glowP, lightPool, wallWash, anim, nightFns, lights, decals, scene, terrainH, mx, add: (o) => group.add(o), VILLA_Y, villaToWorld };

  /* =====================================================================================
     1.  GROUND FLOOR: slab, walls, terrace cheek wall, glazing
     ===================================================================================== */
  const trimBase = { def: M.plaster, py: M.trav };
  box(WX0, WX1, -0.45, F, WZ0, 0.0, trimBase); floor(WX0, WX1, WZ0, 0.0, F);                       // main slab (finished floor = travertine)
  box(WX0, -3.35, -0.45, F, 0.0, 5.65, trimBase); floor(WX0, -3.35, 0.0, 5.65, F);                  // study box slab

  /* --- exterior walls (0.30) --- */
  const westOps = [{ c: -3.6, w: 3.2, sill: 0.95, head: 2.55, kind: 'win' }, { c: 2.9, w: 2.2, sill: 0.9, head: 2.5, kind: 'win' }];
  wall('z', -10.5, WZ0, 5.65, 0.30, F, TOP1, { def: M.plaster, p: M.plasterIn, n: M.plaster }, westOps);               // west wall (for a 'z' wall p = +x side = interior, n = outside)
  glaze('z', -10.5, -3.6 - 1.6, -3.6 + 1.6, F + 0.95, F + 2.55, { mull: 1.6 });
  glaze('z', -10.5, 2.9 - 1.1, 2.9 + 1.1, F + 0.9, F + 2.5, { mull: 1.1 });
  /* back wall: entry door (open doorway with sidelights), kitchen/stair clerestory, a slit */
  const backOps = [{ c: -6.2, w: 4.6, sill: 2.35, head: 3.05, kind: 'win' }, { c: 0.2, w: 1.7, sill: 0, head: 2.65, kind: 'open' }, { c: 9.4, w: 0.7, sill: 0.4, head: 2.9, kind: 'win' }];
  wall('x', -7.5, WX0, WX1, 0.30, F, TOP1, { def: M.plaster, p: M.plasterIn, n: M.plaster }, backOps);
  glaze('x', -7.5, -6.2 - 2.3, -6.2 + 2.3, F + 2.35, F + 3.05, { mull: 2.3 });
  glaze('x', -7.5, 9.05, 9.75, F + 0.4, F + 2.9, { mull: 0 });
  /* east wall (the stone cheek): stone outside, stone feature wall inside the living room */
  wall('z', 10.85, WZ0, 0.0, 0.30, F, TOP1, { def: M.stone, p: M.stone, n: M.stone }, []);
  box(10.4, 11.0, F, TOP1, 0.0, 5.0, { def: M.stone, py: M.stone });                                 // the terrace cheek: solid stone, 0.6 thick
  col(10.4, 11.0, 0.0, 5.0, F, TOP1);
  /* front glass wall of the living room (z = 0) with a wide sliding opening, under the cantilever */
  glassWall('x', 0.0, -3.35, 10.4, F, TOP1 - 0.4, [[3.5, 6.7]], { mull: 1.7 });
  box(-3.35, 10.4, TOP1 - 0.4, TOP1, -0.16, 0.16, { def: M.plaster, ny: M.ceiling });                // header beam over the glass
  /* --- study (the lower box that projects forward) --- */
  wall('x', 5.5, WX0, -3.35, 0.30, F, TOP1, { def: M.plaster, p: M.plaster, n: M.plasterIn }, [{ c: -7.0, w: 5.8, sill: 0.55, head: 2.95, kind: 'win' }]);
  glaze('x', 5.5, -9.9, -4.1, F + 0.55, F + 2.95, { mull: 2.9, transom: F + 1.9, glass: M.glass });
  {                                                                                                     // the thick white picture-frame round the big window, as in the front elevation
    const y0 = F + 0.55, y1 = F + 2.95, fx0 = -9.9, fx1 = -4.1, d = 0.34, t = 0.30;
    box(fx0 - t, fx1 + t, y1, y1 + t, 5.5 - 0.15, 5.5 + d, M.plaster); box(fx0 - t, fx1 + t, y0 - t, y0, 5.5 - 0.15, 5.5 + d, M.plaster);
    box(fx0 - t, fx0, y0, y1, 5.5 - 0.15, 5.5 + d, M.plaster); box(fx1, fx1 + t, y0, y1, 5.5 - 0.15, 5.5 + d, M.plaster);
  }
  wall('z', -3.5, 0.0, 5.65, 0.30, F, TOP1, plasterFaces, [{ c: 3.0, w: 1.3, sill: 0, head: 2.45, kind: 'open' }]);       // study | terrace
  wall('x', 0.0, WX0, -3.35, 0.14, F, TOP1, plasterFaces, [{ c: -5.4, w: 1.2, sill: 0, head: 2.4, kind: 'open' }]);       // study | kitchen
  /* kitchen | living: an almost fully open partition (a tall cased opening with a slim post) */
  wall('z', -3.5, WZ0 + 0.15, 0.0, 0.30, F, TOP1, { def: M.plaster, p: M.plasterIn, n: M.plasterIn }, [{ c: -3.45, w: 6.0, sill: 0, head: 2.9, kind: 'open' }]);

  /* =====================================================================================
     2.  FIRST-FLOOR SLAB + stair slot, roof slab, fascia
     ===================================================================================== */
  const slabOutline = [[WX0, WZ0], [WX1, WZ0], [WX1, 5.0], [-3.35, 5.0], [-3.35, 5.65], [WX0, 5.65]];
  const slotHole = [[-9.0, -7.35], [-3.5, -7.35], [-3.5, -6.0], [-9.0, -6.0]];
  slab(slabOutline, [slotHole], TOP1, F2, { top: M.trav, bot: M.ceiling, side: M.plaster });
  /* oak flooring + marble in the upper rooms (thin overlays sitting on the slab) */
  {
    const arc = arcPts(UF.cx, UF.cz, UF.glassR - 0.02, Math.PI / 2, Math.PI, 20);                         // front-left curve, from (cx, front) round to the west
    const lounge = [[2.2, -7.35], [2.2, 3.65]].concat(arc.map(p => [p[0], p[1]])).concat([[-10.35, UF.cz], [-10.35, -7.35]]);
    // arc goes from (cx, cz+R) [front] to (cx-R, cz) [west]; outline orientation handled by the mesher
    const ring = [[-10.35, -7.35], [2.2, -7.35], [2.2, UF.cz + UF.glassR]].concat(arc).concat([[-10.35, UF.cz]]);
    void lounge;
    slab(ring, [slotHole], F2, F2 + 0.014, { top: M.oak });
    slab([[2.2, -7.35], [10.7, -7.35], [10.7, 3.65], [2.2, 3.65]], null, F2, F2 + 0.014, { top: M.oak });
    slab([[6.2, -7.35], [10.7, -7.35], [10.7, -3.4], [6.2, -3.4]], null, F2 + 0.014, F2 + 0.02, { top: M.marble });
  }
  floor(WX0, -9.0, -7.35, 5.65, F2); floor(-9.0, -3.5, -6.0, 5.65, F2); floor(-3.5, WX1, -7.65, 5.0, F2);    // walkable upper floor (the stair slot is left open)

  /* roof slab over the whole upper volume (front-left corner rounded) */
  const roofArc = arcPts(UF.cx, UF.cz, UF.R, Math.PI / 2, Math.PI, 28);
  const roofOutline = [[WX0, WZ0], [WX1, WZ0], [WX1, UF.cz + UF.R]].concat(roofArc).concat([[WX0, UF.cz]]);
  slab(roofOutline, null, TOP2, ROOF, { top: M.whiteMatte, bot: M.ceiling, side: M.plaster });
  /* parapet rim round the roof */
  {
    const rim = 0.25, h = 0.38;
    box(WX0, WX1, ROOF, ROOF + h, WZ0, WZ0 + rim, M.plaster); box(WX1 - rim, WX1, ROOF, ROOF + h, WZ0, UF.cz + UF.R, M.plaster); box(WX0, WX0 + rim, ROOF, ROOF + h, WZ0, UF.cz, M.plaster);
    box(UF.cx, WX1, ROOF, ROOF + h, UF.cz + UF.R - rim, UF.cz + UF.R, M.plaster);
    S.arcWall(UF.cx, UF.cz, UF.R - rim, UF.R, Math.PI / 2, Math.PI, ROOF, ROOF + h, { out: M.plaster, in: M.plaster, top: M.plaster }, 28);
    box(WX0 + 0.3, WX1 - 0.3, ROOF + 0.012, ROOF + 0.05, WZ0 + 0.5, WZ0 + 4.0, M.dark);                    // low roof plant strip (reads as solar / skylight)
  }
  /* thick white "picture frame" round the recessed front balcony (as in the front elevation) */
  box(UF.cx, WX1, TOP2 - 0.15, ROOF + 0.38, UF.cz + UF.R - 0.62, UF.cz + UF.R, M.plaster);              // top beam
  box(UF.cx, WX1, TOP1 - 0.0, F2, 3.65, UF.cz + UF.R, M.plaster);                                         // slab nose (already in slab; keeps the edge crisp)
  /* the stone cheek continues as the east edge of the frame */

  /* =====================================================================================
     3.  FIRST-FLOOR WALLS, curved glass + slat screen
     ===================================================================================== */
  const U0 = F2, U1 = TOP2;
  wall('x', -7.5, WX0, WX1, 0.30, U0, U1, { def: M.plaster, p: M.plasterIn, n: M.plaster }, [
    { c: -6.0, w: 3.0, sill: 0.9, head: 2.3, kind: 'win' }, { c: -1.0, w: 1.0, sill: 0.9, head: 2.3, kind: 'win' }, { c: 5.0, w: 0.6, sill: 0.3, head: 2.85, kind: 'win' }, { c: 8.2, w: 2.0, sill: 1.15, head: 2.3, kind: 'win' }]);
  glaze('x', -7.5, -7.5, -4.5, U0 + 0.9, U0 + 2.3, { mull: 1.5 }); glaze('x', -7.5, -1.5, -0.5, U0 + 0.9, U0 + 2.3, {}); glaze('x', -7.5, 4.7, 5.3, U0 + 0.3, U0 + 2.85, {}); glaze('x', -7.5, 7.2, 9.2, U0 + 1.15, U0 + 2.3, { mull: 1.0 });
  wall('z', -10.5, WZ0, UF.cz, 0.30, U0, U1, { def: M.plaster, p: M.plasterIn, n: M.plaster }, [{ c: -3.0, w: 2.4, sill: 0.9, head: 2.4, kind: 'win' }, { c: -5.9, w: 0.5, sill: 0.3, head: 2.8, kind: 'win' }]);
  glaze('z', -10.5, -4.2, -1.8, U0 + 0.9, U0 + 2.4, { mull: 1.2 }); glaze('z', -10.5, -6.15, -5.65, U0 + 0.3, U0 + 2.8, {});
  wall('z', 10.85, WZ0, 3.65, 0.30, U0, U1, { def: M.plaster, p: M.plaster, n: M.plasterIn }, []);                    // east wall, plaster outside (the stone ends at the first floor)
  box(10.7, 11.0, U0, U1, 3.65, 5.0, M.plaster); col(10.7, 11.0, 3.65, 5.0, U0, U1);                           // east end of the balcony (the right-hand side of the frame)
  /* the curved glass wall (r = 4.8) with a sliding opening on the west flank; glass + slim steel mullions every 7.5 deg */
  {
    const r = UF.glassR, c0 = Math.PI / 2, c1 = Math.PI, seg = 12, gap = [seg - 3, seg - 1];              // the last two bays on the west side slide open
    for (let i = 0; i < seg; i++) {
      const a0 = c1 - (c1 - c0) * i / seg, a1 = c1 - (c1 - c0) * (i + 1) / seg;
      const open = i >= gap[0] && i < gap[1];
      const ma = (a0 + a1) / 2;
      S.arcWall(UF.cx, UF.cz, r - 0.012, r + 0.012, Math.min(a0, a1), Math.max(a0, a1), U0 + 0.1, U1 - 0.12, { out: open ? null : M.glass, in: open ? null : M.glass }, 3);
      S.geo(new THREE.BoxGeometry(0.07, U1 - U0, 0.13), M.frame, mx(UF.cx + r * Math.cos(a0), (U0 + U1) / 2, UF.cz + r * Math.sin(a0), -a0 + Math.PI / 2));
      if (!open) for (let k = 0; k < 4; k++) { const p = a0 + (a1 - a0) * (k + 0.5) / 4; void p; }
      if (!open) { const cxm = UF.cx + r * Math.cos(ma), czm = UF.cz + r * Math.sin(ma); col(cxm - 0.45, cxm + 0.45, czm - 0.45, czm + 0.45, U0, U1); }
    }
    S.geo(new THREE.BoxGeometry(0.07, U1 - U0, 0.13), M.frame, mx(UF.cx + r * Math.cos(c0), (U0 + U1) / 2, UF.cz + r * Math.sin(c0), -c0 + Math.PI / 2));
    S.arcWall(UF.cx, UF.cz, r - 0.05, r + 0.05, c0, c1, U0, U0 + 0.1, { out: M.frame, in: M.frame, top: M.frame }, 24);   // sill rail
    S.arcWall(UF.cx, UF.cz, r - 0.05, r + 0.05, c0, c1, U1 - 0.12, U1, { out: M.frame, in: M.frame, bot: M.frame }, 24);  // head rail
  }
  /* the dark vertical slat screen on the curved flank (r = 5.85): 0.07 x 0.30 louvres every 0.36 m, with a doorway at the diagonal */
  {
    const R = UF.slatR, a0 = Math.PI / 2, a1 = Math.PI, n = Math.round(R * (a1 - a0) / 0.355), g0 = a0 + (a1 - a0) * 0.58, g1 = a0 + (a1 - a0) * 0.58 + 1.15 / R;
    for (let i = 0; i <= n; i++) {
      const a = a0 + (a1 - a0) * i / n; if (a > g0 && a < g1) continue;
      const x = UF.cx + R * Math.cos(a), z = UF.cz + R * Math.sin(a);
      S.geo(new THREE.BoxGeometry(0.075, TOP2 - F2 + 0.45, 0.30), M.slat, mx(x, (F2 - 0.0 + TOP2 + 0.45) / 2 - 0.0, z, -a + Math.PI / 2));
      if (i % 3 === 0) col(x - 0.28, x + 0.28, z - 0.28, z + 0.28, U0, U1);
    }
    S.arcWall(UF.cx, UF.cz, R - 0.06, R + 0.06, a0, g0, F2, F2 + 0.08, { out: M.frame, in: M.frame, top: M.frame }, 14); S.arcWall(UF.cx, UF.cz, R - 0.06, R + 0.06, g1, a1, F2, F2 + 0.08, { out: M.frame, in: M.frame, top: M.frame }, 10);
    S.arcWall(UF.cx, UF.cz, R - 0.06, R + 0.06, a0, a1, TOP2 + 0.28, TOP2 + 0.4, { out: M.frame, in: M.frame, top: M.frame }, 28);
    // end cap where the band meets the west wall (z = cz): a short white return so the balcony band is closed
    box(WX0, UF.cx - UF.glassR, U0, U1, UF.cz - 0.07, UF.cz + 0.07, M.plaster); col(WX0, UF.cx - UF.glassR, UF.cz - 0.12, UF.cz + 0.12, U0, U1);
  }
  /* front straight glass (z = 3.65) with two sliding doors onto the balcony */
  glassWall('x', 3.65, UF.cx, 10.7, U0, U1, [[-2.6, 0.2], [5.4, 8.4]], { mull: 2.0 });
  /* balcony band: glass balustrade along the front edge, steel handrail, ceiling downlights are added by the interior */
  {
    const z = 4.88, y0 = F2, y1 = F2 + 1.12;
    box(UF.cx, 10.7, y0, y1, z - 0.01, z + 0.01, M.glassBalustrade);
    box(UF.cx, 10.7, y1, y1 + 0.05, z - 0.04, z + 0.04, M.steel); box(UF.cx, 10.7, y0, y0 + 0.06, z - 0.05, z + 0.05, M.steel);
    col(UF.cx, 10.7, z - 0.1, z + 0.1, y0, y1 + 0.1);
  }
  /* roof terrace on the study box (outside the curve): glass balustrade round its edge */
  {
    const y0 = F2, y1 = F2 + 1.1;
    box(WX0 + 0.05, -3.35, y0, y1, 5.65 - 0.12, 5.65 - 0.1, M.glassBalustrade); box(WX0 + 0.05, -3.35, y1, y1 + 0.05, 5.65 - 0.16, 5.65 - 0.06, M.steel); col(WX0, -3.35, 5.52, 5.68, y0, y1);
    box(WX0 + 0.1, WX0 + 0.12, y0, y1, UF.cz, 5.65, M.glassBalustrade); box(WX0 + 0.06, WX0 + 0.16, y1, y1 + 0.05, UF.cz, 5.65, M.steel); col(WX0, WX0 + 0.2, UF.cz, 5.65, y0, y1);
    box(-3.37, -3.35, y0, y1, 5.0, 5.65, M.glassBalustrade); col(-3.45, -3.3, 5.0, 5.65, y0, y1);
  }

  /* =====================================================================================
     4.  STAIR (solid white stringer, walnut treads, LED under every tread) + balustrades
     ===================================================================================== */
  {
    const n = 19, run = 0.29, rise = (F2 - F) / (n + 1), x0 = -9.0, z0 = -7.35, z1 = -6.2;
    for (let i = 0; i < n; i++) {
      const xa = x0 + run * i, xb = xa + run, y = F + rise * (i + 1);
      box(xa, xb, F, y - 0.06, z0, z1, { def: M.plaster, pz: M.plaster });                                  // solid mass under the flight
      box(xa - 0.02, xb + (i === n - 1 ? 0.0 : 0.0), y - 0.06, y, z0, z1 + 0.03, { def: M.walnut, py: M.walnut });  // tread (slight nosing)
      box(xa + 0.02, xb - 0.02, y - 0.075, y - 0.06, z1 + 0.01, z1 + 0.035, M.ledWarm);                      // LED slot under each tread
      floor(xa, xb, z0, z1, y);
      col(xa, xb, z0, z1, F, y - 0.35);
    }
    // glass balustrade with a walnut handrail along the open side of the flight
    box(x0, x0 + run * n, F + 0.0, F + 0.01, z1, z1 + 0.01, M.plaster);
    const hy = (i) => F + rise * (i + 1);
    for (let i = 0; i < n; i += 1) { const xa = x0 + run * i, y = hy(i); box(xa, xa + run, y, y + 0.9, z1 + 0.02, z1 + 0.034, M.glassBalustrade); box(xa, xa + run, y + 0.9, y + 0.95, z1 + 0.0, z1 + 0.06, M.walnut); }
    col(x0, x0 + run * n, z1, z1 + 0.06, F, F2 + 1.3);
    // landing balustrade round the slot on the first floor (hall side)
    box(-9.0, -3.5, F2, F2 + 1.05, -6.03, -6.0, M.glassBalustrade); box(-9.0, -3.5, F2 + 1.05, F2 + 1.1, -6.06, -5.97, M.walnut); col(-9.0, -3.5, -6.08, -5.95, F2, F2 + 1.4);
    box(-9.03, -9.0, F2, F2 + 1.05, -7.35, -6.0, M.glassBalustrade); col(-9.08, -8.95, -7.35, -6.0, F2, F2 + 1.4);
    box(-9.0, -3.5, -7.35, -7.34, F2, F2 + 0.02, M.plaster);
  }

  /* =====================================================================================
     5.  DECK, COPING, STEPS (travertine)  — the pool basin itself is built by pool.js
     ===================================================================================== */
  {
    const D = (x0, x1, z0, z1) => { box(x0, x1, -0.4, F, z0, z1, { def: M.trav, py: M.trav }); floor(x0, x1, z0, z1, F); };
    const cz0 = POOL.z0 - 0.35, cz1 = POOL.z1 + 0.35, cx0 = POOL.x0 - 0.35, cx1 = POOL.x1 + 0.35;
    D(-3.35, DECK.x1, 0.0, cz0); D(DECK.x0, -3.35, 5.65, cz0); D(DECK.x0, cx0, cz0, cz1); D(cx1, DECK.x1, cz0, cz1); D(DECK.x0, DECK.x1, cz1, DECK.z1);
    // pale coping stones round the water, standing 3 cm proud
    const C = (x0, x1, z0, z1) => box(x0, x1, F - 0.05, F + 0.03, z0, z1, { def: M.travWarm, py: M.travWarm });
    C(cx0, cx1, cz0, POOL.z0); C(cx0, cx1, POOL.z1, cz1); C(cx0, POOL.x0, POOL.z0, POOL.z1); C(POOL.x1, cx1, POOL.z0, POOL.z1);
    floor(cx0, cx1, cz0, POOL.z0, F); floor(cx0, cx1, POOL.z1, cz1, F); floor(cx0, POOL.x0, POOL.z0, POOL.z1, F); floor(POOL.x1, cx1, POOL.z0, POOL.z1, F);
    col(POOL.x0 + 0.05, POOL.x1 - 0.05, POOL.z0 + 0.05, POOL.z1 - 0.05, -2, 9);                             // you cannot walk into the water
    // two wide steps down to the lawn at the front of the deck, and one to the lawn on the east side
    for (let k = 0; k < 2; k++) { const z = DECK.z1 + 0.34 * k, h = F - 0.15 * (k + 1); box(-0.8, 4.4, -0.4, h, z, z + 0.34, { def: M.trav, py: M.trav }); floor(-0.8, 4.4, z, z + 0.34, h); }
  }
  /* shallow entry steps at the back door */
  box(-1.2, 1.6, -0.4, F - 0.15, -8.35, -7.65, M.trav); floor(-1.2, 1.6, -8.35, -7.65, F - 0.15);

  /* =====================================================================================
     6.  Furniture + light fixtures, the pool, the aquarium and the garden
     ===================================================================================== */
  const interior = buildInterior(ctx);
  const pool = buildPool(ctx);
  const aquarium = buildAquarium(ctx);
  const garden = buildGarden(ctx);

  S.build(group);
  decals.build(group);
  /* glow points */
  const glowTex = T.glow, glowMeshes = [];
  Object.values(glowSets).forEach(g => {
    if (!g.pos.length) return;
    const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(g.pos, 3)); geo.setAttribute('color', new THREE.Float32BufferAttribute(g.col, 3));
    const m = new THREE.PointsMaterial({ map: glowTex, size: g.size, sizeAttenuation: true, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, vertexColors: true, opacity: 0, fog: false });
    const p = new THREE.Points(geo, m); p.frustumCulled = false; p.renderOrder = 4; group.add(p); glowMeshes.push(m);
  });

  /* ---------- point lights (few, shaped like real fixtures; the rest of the "glow" is emissive + additive decals) ---------- */
  const mkLight = (hex, x, y, z, dist, decay, day, night) => { const l = new THREE.PointLight(hex, 0, dist, decay); l.position.set(x, y, z); l.userData = { day, night }; group.add(l); lights.push(l); return l; };
  mkLight(0xffc98a, 1.0, F + 3.0, -2.4, 17, 1.6, 0.0, 0.8);                  // living + kitchen
  mkLight(0xffc27c, 4.5, F + 2.6, 2.6, 15, 1.6, 0.0, 1.0);                    // covered terrace
  mkLight(0xffc98a, -1.0, F2 + 2.6, -2.5, 20, 1.6, 0.0, 1.0);                 // upper floor (hall + lounge + master)
  lights.push(...aquarium.lights, ...pool.lights);

  scene.add(group);

  /* ---------- world-space queries ---------- */
  const R = 0.28, wc = colliders.map(c => { const a = villaToWorld(c.x0, c.z0), b = villaToWorld(c.x1, c.z1); return { x0: Math.min(a.x, b.x), x1: Math.max(a.x, b.x), z0: Math.min(a.z, b.z), z1: Math.max(a.z, b.z), y0: VILLA_Y + c.y0, y1: VILLA_Y + c.y1 }; });
  const wf = floors.map(f => { const a = villaToWorld(f.x0, f.z0), b = villaToWorld(f.x1, f.z1); return { x0: Math.min(a.x, b.x), x1: Math.max(a.x, b.x), z0: Math.min(a.z, b.z), z1: Math.max(a.z, b.z), y: VILLA_Y + f.y }; });
  const nearPlot = (x, z) => x > VILLA.plot.x - VILLA.plot.hx - 4 && x < VILLA.plot.x + VILLA.plot.hx + 4 && z > VILLA.plot.z - VILLA.plot.hz - 4 && z < VILLA.plot.z + VILLA.plot.hz + 4;
  function blockedAt(x, z, fy) {
    if (!nearPlot(x, z)) return false;
    for (let i = 0; i < wc.length; i++) { const c = wc[i]; if (x > c.x0 - R && x < c.x1 + R && z > c.z0 - R && z < c.z1 + R && c.y1 > fy + 0.3 && c.y0 < fy + 1.5) return true; }
    return garden.blockedAt ? garden.blockedAt(x, z, fy) : false;
  }
  function floorAt(x, z, fy) {
    if (!nearPlot(x, z)) return null;
    const lim = (fy === undefined ? 99 : fy + 0.82); let best = null;
    for (let i = 0; i < wf.length; i++) { const f = wf[i]; if (x >= f.x0 && x <= f.x1 && z >= f.z0 && z <= f.z1 && f.y <= lim && (best === null || f.y > best)) best = f.y; }
    return best;
  }
  const where = (x, z, fy) => {
    const l = { x: VILLA.x - x, z: VILLA.z - z };
    if (l.x > WX0 && l.x < WX1 && l.z > WZ0 && l.z < 5.65) { if (fy > VILLA_Y + F2 - 0.4) return 'upper floor'; if (l.z < 0 || l.x < -3.35) return 'ground floor'; }
    return '';
  };
  const sp = villaToWorld(-0.6, 17.2), tgt = villaToWorld(2.0, 4.0);
  const spawn = { x: sp.x, z: sp.z, yaw: Math.atan2(-(tgt.x - sp.x), -(tgt.z - sp.z)), pitch: 0.08 };
  const si = villaToWorld(0.2, -9.6), ti = villaToWorld(0.8, -3.0);
  const spawnInside = { x: si.x, z: si.z, yaw: Math.atan2(-(ti.x - si.x), -(ti.z - si.z)), pitch: 0.0 };

  /* ---------- day / night ---------- */
  function setNight(n) {
    setNightMats(n);
    decalM.opacity = decalM.userData.night * n; washM.opacity = washM.userData.night * n;
    glowMeshes.forEach(m => { m.opacity = n; });
    lights.forEach(l => { const u = l.userData || { day: 0, night: 1 }; l.intensity = u.day + (u.night - u.day) * n; });
    nightFns.forEach(f => f(n));
  }
  let tAcc = 0, tankDist = 30;
  function update(t, dt, player) {
    tAcc = t;
    const near = player && Math.hypot(player.x - VILLA.x, player.z - VILLA.z) < 70;
    /* the aquarium is ~240k triangles of reef, fish and sea bunnies that never frustum-cull: only draw it from close by */
    if (player && aquarium.tank) { const a = villaToWorld(AQ.x, AQ.z); aquarium.tank.visible = Math.hypot(player.x - a.x, player.z - a.z) < tankDist; }
    anim.forEach(f => f(t, dt, near, player));
  }
  setNight(0);
  void tAcc; void interior; void pool; void aquarium;
  return { group, colliders: wc, blockedAt, floorAt, where, spawn, spawnInside, setNight, update, pool, aquarium, garden, setTankDist(d) { tankDist = d; } };
}
