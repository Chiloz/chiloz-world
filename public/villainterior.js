/* ==========================================================================
   villainterior.js — rooms, partitions, furniture and lighting of the Villa (everything except the aquarium, which has its own module).
   Ground floor : kitchen (island, pendants, tall units), open living room with the stone feature wall, circular dining, study.
   First floor  : lounge with stone fireplace round the curved glass, library nook, master suite + marble ensuite, guest bedroom,
                  balcony + roof-terrace furniture.
   Lighting     : recessed downlights with floor light-pools, ceiling coves with wall washes, pendants, lamps, fireplace glow.
   ========================================================================== */
/* global THREE */
import { F, TOP1, F2, TOP2, UF } from './villaplan.js';
import { kit } from './villafurn.js';
import { mx } from './mesher.js';

export function buildInterior(ctx) {
  const { S, M, T, col, box, wall, slab, glowP, lightPool, wallWash, anim, nightFns } = ctx;
  const K = kit(ctx);
  const PI = Math.PI;
  const faces = { def: M.plasterIn };
  const U = F2;

  /* =========================== PARTITIONS (first floor) =========================== */
  wall('z', 2.2, -7.35, 3.65, 0.12, U, TOP2, faces, [{ c: 2.05, w: 1.1, sill: 0, head: 2.3, kind: 'open' }, { c: -5.5, w: 1.0, sill: 0, head: 2.3, kind: 'open' }]);
  wall('x', -3.4, 2.2, 10.7, 0.12, U, TOP2, faces, [{ c: 8.3, w: 0.9, sill: 0, head: 2.3, kind: 'open' }]);
  wall('z', 6.2, -7.35, -3.4, 0.12, U, TOP2, faces, []);
  /* thin oak door frames (lintels already formed by the wall pieces) */
  [[2.2, 2.05, 1.1, 'z'], [2.2, -5.5, 1.0, 'z'], [-3.4, 8.3, 0.9, 'x']].forEach(([at, c, w, ax]) => {
    const t = 0.03;
    if (ax === 'z') { box(at - 0.07, at + 0.07, U, U + 2.3, c - w / 2 - t, c - w / 2, M.oak); box(at - 0.07, at + 0.07, U, U + 2.3, c + w / 2, c + w / 2 + t, M.oak); box(at - 0.07, at + 0.07, U + 2.3, U + 2.33, c - w / 2 - t, c + w / 2 + t, M.oak); }
    else { box(c - w / 2 - t, c - w / 2, U, U + 2.3, at - 0.07, at + 0.07, M.oak); box(c + w / 2, c + w / 2 + t, U, U + 2.3, at - 0.07, at + 0.07, M.oak); box(c - w / 2 - t, c + w / 2 + t, U + 2.3, U + 2.33, at - 0.07, at + 0.07, M.oak); }
  });
  /* skirting along the main walls: a dark slim shadow-gap line (modern, no moulding) */
  box(-3.5, 10.7, F, F + 0.06, -7.35, -7.31, M.dark); box(-3.5, 10.7, U, U + 0.06, -7.35, -7.31, M.dark);

  /* =========================== GROUND FLOOR =========================== */
  /* ---- study oak floor ---- */
  slab([[-10.35, 0.15], [-3.65, 0.15], [-3.65, 5.35], [-10.35, 5.35]], null, F, F + 0.012, { top: M.oak });
  /* ---- kitchen: west run under the window, tall units on the z = 0 wall, island ---- */
  const kz0 = -5.8, kz1 = -0.4;
  box(-10.35, -9.7, F, F + 0.9, kz0, kz1, { def: M.cabinet, py: M.countertop }); col(-10.35, -9.7, kz0, kz1, F, F + 1.0);
  box(-10.35, -9.66, F + 0.9, F + 0.95, kz0, kz1, M.countertop);
  box(-10.33, -9.69, F + 0.06, F + 0.1, kz0 + 0.02, kz1 - 0.02, M.black);                                  // recessed plinth shadow
  for (let z = kz0 + 0.55; z < kz1; z += 0.55) box(-9.70, -9.69, F + 0.1, F + 0.9, z - 0.004, z + 0.004, M.black);   // door joints
  for (let z = kz0 + 0.27; z < kz1; z += 1.1) box(-9.72, -9.66, F + 0.76, F + 0.8, z, z + 0.35, M.brass);          // handles
  box(-10.35, -10.0, F + 1.55, F + 2.35, -1.95, kz1, M.cabinet); col(-10.35, -10.0, -1.95, kz1, F + 1.55, F + 2.4);  // upper cabinets beside the window
  box(-10.0, -9.95, F + 1.6, F + 2.3, -1.95, kz1, M.black);
  { // sink + tap (under the west window)
    box(-10.1, -9.75, F + 0.93, F + 0.97, -4.15, -3.2, M.steel); box(-10.0, -9.85, F + 0.97, F + 0.98, -4.0, -3.3, M.black);
    S.geo(new THREE.CylinderGeometry(0.014, 0.014, 0.34, 8), M.brass, mx(-10.2, F + 1.12, -3.65)); S.geo(new THREE.CylinderGeometry(0.014, 0.014, 0.2, 8), M.brass, mx(-10.1, F + 1.28, -3.65, 0, 0, PI / 2));
  }
  { // induction hob + oven stack at the end of the run
    box(-10.2, -9.8, F + 0.955, F + 0.965, -1.5, -0.7, M.black);
    for (let i = 0; i < 4; i++) S.geo(new THREE.TorusGeometry(0.07, 0.005, 6, 20), M.ledWarm, mx(-10.0 + 0.0, F + 0.97, -1.38 + (i % 2) * 0.35 - 0.0 + (i > 1 ? 0.0 : 0), 0, 0, PI / 2));
  }
  /* tall units on the study wall: fridge-freezer, pantry */
  box(-10.3, -9.5, F, F + 2.1, -0.7, -0.15, M.steel); box(-10.3, -9.5, F + 1.1, F + 1.11, -0.7, -0.15, M.black); col(-10.3, -9.5, -0.7, -0.15, F, F + 2.2);
  box(-9.5, -6.2, F, F + 2.45, -0.62, -0.15, M.cabinet); col(-9.5, -6.2, -0.62, -0.15, F, F + 2.5);
  for (let x = -9.5 + 0.55; x < -6.2; x += 0.55) box(x - 0.004, x + 0.004, F + 0.02, F + 2.43, -0.63, -0.62, M.black);
  for (let x = -9.2; x < -6.4; x += 1.1) box(x, x + 0.04, F + 1.0, F + 1.4, -0.66, -0.62, M.brass);
  /* island */
  const isl = { x: -6.1, z: -3.0, w: 2.7, d: 1.1 };
  box(isl.x - isl.w / 2, isl.x + isl.w / 2, F, F + 0.9, isl.z - isl.d / 2, isl.z + isl.d / 2, M.walnutD); col(isl.x - isl.w / 2, isl.x + isl.w / 2, isl.z - isl.d / 2, isl.z + isl.d / 2, F, F + 1.0);
  box(isl.x - isl.w / 2 - 0.04, isl.x + isl.w / 2 + 0.04, F + 0.9, F + 0.96, isl.z - isl.d / 2 - 0.05, isl.z + isl.d / 2 + 0.12, M.countertop);          // overhang to the stool side
  box(isl.x + isl.w / 2, isl.x + isl.w / 2 + 0.04, F, F + 0.96, isl.z - isl.d / 2 - 0.05, isl.z + isl.d / 2 + 0.12, M.countertop);                      // waterfall end
  box(isl.x - isl.w / 2 - 0.04, isl.x - isl.w / 2, F, F + 0.96, isl.z - isl.d / 2 - 0.05, isl.z + isl.d / 2 + 0.12, M.countertop);
  box(isl.x - 0.55, isl.x + 0.55, F + 0.96, F + 0.972, isl.z - 0.25, isl.z + 0.25, M.black);                                                            // hob
  box(isl.x - isl.w / 2 + 0.02, isl.x + isl.w / 2 - 0.02, F + 0.06, F + 0.09, isl.z - isl.d / 2 - 0.004, isl.z - isl.d / 2 + 0.004, M.ledWarm);
  for (let i = 0; i < 4; i++) S.geo(new THREE.TorusGeometry(0.075, 0.005, 6, 20), M.ledWarm, mx(isl.x + (i % 2 ? 0.28 : -0.28), F + 0.975, isl.z + (i > 1 ? 0.13 : -0.13), 0, 0, PI / 2));
  { // extractor hood: slim brass collar + steel box to the ceiling
    box(isl.x - 0.45, isl.x + 0.45, TOP1 - 1.0, TOP1 - 0.9, isl.z - 0.3, isl.z + 0.3, M.steel); S.geo(new THREE.CylinderGeometry(0.17, 0.17, 0.95, 16), M.steel, mx(isl.x, TOP1 - 0.47, isl.z));
    box(isl.x - 0.4, isl.x + 0.4, TOP1 - 1.02, TOP1 - 1.0, isl.z - 0.25, isl.z + 0.25, M.ledWhite);
  }
  [-0.95, 0, 0.95].forEach(dx => K.stool(isl.x + dx, F, isl.z + isl.d / 2 + 0.42));
  [-0.85, 0, 0.85].forEach(dx => {                                                                                                                         // globe pendants over the stool side
    const x = isl.x + dx, z = isl.z + 0.62; S.geo(new THREE.CylinderGeometry(0.004, 0.004, 1.15, 4), M.black, mx(x, TOP1 - 0.58, z));
    S.geo(new THREE.SphereGeometry(0.13, 18, 12), M.bulb, mx(x, TOP1 - 1.2, z)); S.geo(new THREE.CylinderGeometry(0.045, 0.06, 0.1, 10), M.brass, mx(x, TOP1 - 1.05, z)); glowP('m', x, TOP1 - 1.2, z, 0xffd9a8, 1.0);
  });
  lightPool(isl.x, F, isl.z, 2.4, 0xffd09a, 0.5);
  K.rug(-7.2, F, -2.0, 2.4, 3.6, 0, M.rug);
  K.plant(-4.1, F, -0.9, 1.5);
  K.art(-6.2, F + 2.0, -7.33, 0, 1.4, 0.9, M.p2);                                                                                                         // above the stair, visible from the island
  /* ---- living room ---- */
  K.rug(6.8, F, -3.3, 4.6, 3.4, 0, M.rug);
  K.sofa(9.45, F, -3.3, -PI / 2, 3.6, 1.0, M.fabricW, { pillows: [[0.5, M.fabricB, 0.3], [2.4, M.fabricD, -0.2]] });
  K.sofa(6.9, F, -0.75, PI, 2.4, 0.95, M.fabricB, { pillows: [[0.6, M.fabricW, 0.2]] });
  K.chair(5.7, F, -5.9, 0.35, M.leatherC); K.chair(8.2, F, -5.9, -0.35, M.leatherC);
  K.roundTable(7.2, F, -3.2, 0.62, 0.36, M.marble); K.roundTable(8.35, F, -4.6, 0.3, 0.52, M.walnut);
  K.lamp(10.1, F, -6.1, 1.6); K.lamp(5.3, F, -0.35, 1.5);
  K.plant(10.0, F, -0.65, 1.7); K.plant(4.6, F, -6.8, 1.4);
  /* sculpture on a plinth beside the aquarium, a console and mirror at the entry */
  K.begin(-1.9, F, -6.5, 0); K.b(0, 0.45, 0, 0.4, 0.9, 0.4, M.trav); K.sph(0, 1.08, 0, 0.17, M.brass); K.tor(0, 1.08, 0, 0.17, 0.035, M.black, 0.5); K.block(-0.2, 0.2, -0.2, 0.2, F, F + 1.3); K.end();
  K.begin(-2.4, F, -7.15, 0); K.b(0, 0.38, 0, 2.0, 0.76, 0.42, M.walnut, 0.01); K.b(0, 0.78, 0, 2.04, 0.04, 0.46, M.marble); K.b(0.2, 0.2, 0.0, 1.4, 0.003, 0.43, M.black); K.block(-1.0, 1.0, -0.22, 0.22, F, F + 0.85); K.end();
  K.art(-2.4, F + 1.85, -7.34, 0, 1.5, 1.1, M.p0, { light: true });
  K.rug(0.2, F, -5.9, 1.3, 2.6, 0, M.rug);
  /* ---- circular dining ---- */
  const dx = -0.9, dz = -2.9;
  K.roundTable(dx, F, dz, 1.2, 0.75, M.walnut, M.brass);
  for (let i = 0; i < 6; i++) { const a = i / 6 * PI * 2 + 0.3; K.dchair(dx + Math.cos(a) * 1.62, F, dz + Math.sin(a) * 1.62, Math.atan2(-Math.cos(a), -Math.sin(a)), M.fabricD); }
  K.rug(dx, F, dz, 4.2, 4.2, 0, M.rug);
  K.begin(dx, F, dz, 0);                                                                                                                                 // centrepiece + pendant ring
  K.cyl(0, 0.82, 0, 0.12, 0.09, 0.14, M.ceramic, 16); K.sph(0, 1.0, 0, 0.1, M.hedgeD, 1, 1.2, 1, 10);
  K.tor(0, 2.55, 0, 0.85, 0.022, M.ledWarm, PI / 2, 64); K.tor(0, 2.55, 0, 0.55, 0.014, M.ledWhite, PI / 2, 48);
  for (let i = 0; i < 3; i++) { const a = i * PI * 2 / 3 + 0.5; K.cyl(Math.cos(a) * 0.85, 2.55 + (TOP1 - F - 2.55) / 2, Math.sin(a) * 0.85, 0.004, 0.004, TOP1 - F - 2.55, M.black, 4); }
  K.end();
  for (let i = 0; i < 8; i++) { const a = i / 8 * PI * 2; glowP('m', dx + Math.cos(a) * 0.85, F + 2.5, dz + Math.sin(a) * 0.85, 0xffc27a, 0.8); }
  lightPool(dx, F, dz, 2.4, 0xffd09a, 0.5);
  /* ---- study ---- */
  K.rug(-7.0, F, 3.4, 3.0, 2.4, 0, M.rug);
  K.table(-7.0, F, 4.3, 0, 1.9, 0.82, 0.75, M.walnut, { leg: M.black });
  K.begin(-7.0, F, 4.3, 0); K.b(-0.5, 0.82, 0.05, 0.5, 0.01, 0.3, M.black); K.b(-0.5, 0.97, -0.12, 0.5, 0.3, 0.012, M.screen); K.b(0.6, 0.8, 0.0, 0.28, 0.05, 0.2, M.leather); K.end();
  K.dchair(-7.0, F, 3.45, PI, M.leather);
  K.shelf(-10.15, F, 2.65, PI / 2, 4.0, 2.7, 0.36, 5, { led: true });
  K.shelf(-8.1, F, 0.33, 0, 3.6, 2.7, 0.36, 5, { gap: true, led: true, gapSeed: 1 });
  K.chair(-4.6, F, 4.5, -PI * 0.7, M.leather, { w: 0.9 }); K.lamp(-4.3, F, 3.4, 1.55);
  K.plant(-9.6, F, 5.0, 1.4);
  K.art(-4.0, F + 1.7, 1.6, -PI / 2, 1.1, 0.8, M.p1);
  /* ---- ground-floor lighting: downlights, a ceiling cove round the living room, glowing wall washes ---- */
  const dl = (x, z, y, fy, pool = 0.2, r = 1.3) => K.downlight(x, y, z, fy, 0xfff0dc, pool, r);
  [[-9.0, -5.0], [-7.4, -5.0], [-9.0, -1.2], [-8.0, -1.2], [-5.0, -1.2], [-5.0, -5.0]].forEach(([x, z]) => dl(x, z, TOP1, F, 0.16));       // kitchen
  [[2.0, -6.8], [5.0, -6.8], [8.5, -6.8], [5.0, -1.2], [8.5, -1.2], [-1.5, -6.8], [0.2, -8.0]].forEach(([x, z]) => z < -7.35 ? 0 : dl(x, z, TOP1, F, 0.16));  // living / entry
  [[-8.6, 1.0], [-5.6, 1.0], [-8.6, 4.5], [-5.6, 4.5]].forEach(([x, z]) => dl(x, z, TOP1, F, 0.16));                                              // study
  [[0.6, -0.6], [-2.4, -0.6]].forEach(([x, z]) => dl(x, z, TOP1, F, 0.14));
  box(-3.3, 10.6, TOP1 - 0.1, TOP1 - 0.075, -7.34, -7.26, M.ledWarm);                                                                             // cove, back wall
  box(10.58, 10.66, TOP1 - 0.1, TOP1 - 0.075, -7.3, -0.3, M.ledWarm);                                                                             // cove, stone wall
  wallWash('x', -7.35, 1, 3.6, TOP1 - 0.1, 13.8, 2.2, 0xffc27a, 0.3);
  wallWash('z', 10.7, -1, -3.7, TOP1 - 0.1, 7.2, 2.6, 0xffb066, 0.65);
  box(-10.3, -3.7, TOP1 - 0.1, TOP1 - 0.075, -0.2, -0.16, M.ledWarm);                                                                             // cove, kitchen/study wall
  wallWash('x', -0.15, -1, -6.9, TOP1 - 0.1, 7.2, 1.4, 0xffc27a, 0.4);
  lightPool(8.0, F, -3.3, 3.2, 0xffc27a, 0.4); lightPool(-7.0, F, 3.4, 2.4, 0xffc27a, 0.35);

  /* =========================== FIRST FLOOR =========================== */
  /* ---- stone fireplace on the partition (west face), linear firebox ---- */
  {
    const fx0 = 1.55, fx1 = 2.14, z0 = -3.9, z1 = -0.7, oz0 = -3.25, oz1 = -1.35, oy0 = U + 0.45, oy1 = U + 1.2;
    box(fx0, fx1, U, U + 3.15, z0, oz0, M.stone); box(fx0, fx1, U, U + 3.15, oz1, z1, M.stone);
    box(fx0, fx1, U, oy0, oz0, oz1, M.stone); box(fx0, fx1, oy1, U + 3.15, oz0, oz1, M.stone);
    box(fx0 - 0.02, fx1, oy0 - 0.04, oy0, oz0 - 0.02, oz1 + 0.02, M.black); box(fx0 - 0.02, fx1, oy1, oy1 + 0.04, oz0 - 0.02, oz1 + 0.02, M.black);
    box(fx1 - 0.04, fx1, oy0, oy1, oz0 + 0.02, oz1 - 0.02, M.black);                                                                          // firebox back
    box(fx1 - 0.2, fx1 - 0.03, oy0, oy0 + 0.17, oz0 + 0.2, oz1 - 0.2, M.fire);                                                                  // embers bed
    for (let i = 0; i < 6; i++) { const z = oz0 + 0.4 + i * 0.3, h = 0.28 + (i % 3) * 0.12; S.geo(new THREE.ConeGeometry(0.1, h, 5), M.fire, mx(fx1 - 0.14, oy0 + 0.17 + h / 2, z, i)); }
    box(fx0 - 0.3, fx1, U, U + 0.1, z0 - 0.0, z1, M.trav);                                                                                      // hearth
    box(fx0 - 0.02, fx0 + 0.0, oy0 + 0.02, oy1 - 0.02, oz0 + 0.02, oz1 - 0.02, M.glass);                                                        // glass pane
    col(fx0 - 0.3, fx1, z0, z1, U, U + 3.2);
    glowP('l', fx0 - 0.1, oy0 + 0.35, (oz0 + oz1) / 2, 0xff8a2a, 1.1); glowP('m', fx0 - 0.1, oy0 + 0.25, (oz0 + oz1) / 2, 0xffb050, 1.0);
    lightPool(0.2, U, (oz0 + oz1) / 2, 2.8, 0xff8a3a, 0.5);
    K.art(2.14 + 0.0, U + 1.9, 1.0, -PI / 2, 0.9, 1.3, M.p1);
    box(fx0 - 0.0, fx1, U + 3.15, U + 3.2, z0, z1, M.black);
  }
  /* ---- lounge ---- */
  K.rug(-1.6, U, -1.6, 4.4, 3.4, 0, M.rug);
  K.sofa(-4.3, U, -1.7, PI / 2, 3.4, 1.0, M.fabricB, { pillows: [[0.5, M.fabricD, 0.25], [2.5, M.fabricW, -0.2]] });
  K.sofa(-1.7, U, 1.05, PI, 2.5, 0.95, M.fabricW, { pillows: [[0.7, M.fabricD, 0.1]] });
  K.chair(0.5, U, -4.1, -PI / 2 - 0.3, M.leather); K.chair(0.5, U, -0.1, -PI / 2 + 0.3, M.leather);
  K.roundTable(-1.7, U, -1.6, 0.62, 0.36, M.marble, M.brass); K.lamp(-6.2, U, 1.5, 1.6); K.lamp(-0.2, U, 2.5, 1.5);
  K.plant(-7.6, U, 1.6, 1.6); K.plant(-2.6, U, 3.05, 1.5); K.plant(-8.6, U, -3.8, 1.2);
  K.art(-10.34, U + 1.8, -5.0, PI / 2, 1.0, 1.5, M.p0);
  /* ---- library nook along the back wall ---- */
  K.shelf(-2.5, U, -7.17, 0, 1.7, 2.7, 0.36, 5, { led: true, gap: true });
  K.shelf(0.95, U, -7.17, 0, 2.4, 2.7, 0.36, 5, { led: true });
  K.chair(-1.0, U, -5.9, PI + 0.4, M.leatherC, { w: 0.9 }); K.lamp(-2.0, U, -6.3, 1.5);
  K.rug(-1.0, U, -5.7, 1.8, 1.6, 0, M.rug);
  /* ---- master suite ---- */
  K.rug(5.9, U, -0.9, 3.6, 3.4, 0, M.rug);
  K.bed(5.8, U, -1.9, 0, 2.0, 2.2, {});
  K.art(5.8, U + 1.85, -3.33, 0, 1.6, 0.9, M.p2, { light: true });
  K.begin(5.8, U, 0.5, 0); K.b(0, 0.22, 0, 1.7, 0.44, 0.45, M.leatherC, 0.05); K.block(-0.85, 0.85, -0.22, 0.22, U, U + 0.5); K.end();
  K.begin(10.45, U, 0.2, -PI / 2); K.b(0, 0.4, 0, 2.6, 0.8, 0.5, M.walnut, 0.01); K.b(0, 0.82, 0, 2.64, 0.04, 0.54, M.marble); for (let i = 0; i < 4; i++) K.b(-0.97 + i * 0.65, 0.4, 0.255, 0.58, 0.7, 0.008, M.walnutD); K.block(-1.3, 1.3, -0.25, 0.25, U, U + 0.9); K.end();
  K.art(10.66, U + 1.7, 0.2, -PI / 2, 1.2, 1.1, M.p0);
  K.chair(3.5, U, 2.6, 0.6, M.fabricD); K.chair(9.3, U, 2.6, -0.5, M.fabricD); K.roundTable(9.0, U, 1.4, 0.3, 0.5, M.marble); K.lamp(9.9, U, 2.2, 1.5);
  K.plant(3.0, U, -2.9, 1.5);
  /* ---- guest bedroom ---- */
  K.rug(4.2, U, -5.7, 2.6, 2.6, 0, M.rug);
  K.bed(4.2, U, -6.2, 0, 1.5, 2.0, { cover: M.fabricW, head: M.fabricB });
  K.begin(5.75, U, -4.1, -PI / 2); K.b(0, 1.05, 0, 1.0, 2.1, 0.55, M.walnut, 0.01); for (let i = 0; i < 2; i++) K.b(-0.25 + i * 0.5, 1.05, 0.28, 0.46, 2.0, 0.008, M.walnutD); K.block(-0.5, 0.5, -0.28, 0.28, U, U + 2.1); K.end();
  K.art(4.2, U + 1.7, -7.33, 0, 1.0, 0.7, M.p1);
  K.begin(2.8, U, -3.9, 0); K.b(0, 0.35, 0, 0.9, 0.7, 0.4, M.walnut, 0.01); K.b(0, 0.72, 0, 0.94, 0.03, 0.44, M.marble); K.block(-0.45, 0.45, -0.2, 0.2, U, U + 0.8); K.end();
  /* ---- ensuite (marble floor already laid by the shell) ---- */
  {
    const bx = 8.2, bz = -6.5;
    K.begin(bx, U, bz, 0);                                                                                                                         // freestanding tub
    K.b(0, 0.31, 0, 1.8, 0.62, 0.85, M.ceramic, 0.3); K.b(0, 0.55, 0, 1.5, 0.12, 0.55, M.water, 0.2); K.cyl(0.85, 0.62, 0, 0.012, 0.012, 0.8, M.brass, 8, 0, 0);
    K.cyl(0.85, 0.95, 0.0, 0.012, 0.012, 0.3, M.brass, 8, PI / 2, 0); K.block(-0.95, 0.95, -0.45, 0.45, U, U + 0.7); K.end();
    K.begin(10.4, U, -5.3, -PI / 2);                                                                                                               // double vanity
    K.b(0, 0.38, 0, 2.0, 0.6, 0.5, M.walnutD, 0.01); K.b(0, 0.7, 0, 2.06, 0.05, 0.54, M.marble); for (const sx of [-0.5, 0.5]) { K.b(sx, 0.735, 0.0, 0.46, 0.01, 0.32, M.ceramic, 0.005); K.cyl(sx, 0.86, -0.18, 0.011, 0.011, 0.24, M.brass, 8); }
    K.b(0, 1.55, -0.24, 1.9, 0.9, 0.012, M.glassBalustrade); K.b(0, 1.55, -0.245, 1.94, 0.94, 0.006, M.steel); K.b(0, 1.12, -0.23, 1.8, 0.012, 0.03, M.ledWhite); K.block(-1.0, 1.0, -0.27, 0.27, U, U + 0.8); K.end();
    K.begin(10.3, U, -3.85, -PI / 2); K.b(0, 0.2, 0, 0.38, 0.4, 0.55, M.ceramic, 0.08); K.b(0, 0.6, -0.2, 0.4, 0.4, 0.12, M.ceramic, 0.04); K.end();
    box(6.3, 7.42, U, U + 2.4, -7.33, -7.31, M.marble); box(6.3, 6.32, U, U + 2.4, -7.33, -5.9, M.marble);                                           // shower niche walls
    box(7.38, 7.4, U + 0.02, U + 2.1, -7.3, -5.9, M.glass); box(6.3, 7.4, U + 0.02, U + 2.1, -5.92, -5.9, M.glass); box(6.3, 7.4, U + 2.1, U + 2.13, -5.93, -5.89, M.steel);
    S.geo(new THREE.CylinderGeometry(0.15, 0.15, 0.02, 20), M.steel, mx(6.9, U + 2.3, -6.8)); S.geo(new THREE.CylinderGeometry(0.01, 0.01, 0.2, 6), M.brass, mx(6.9, U + 2.4, -7.28));
    col(6.3, 7.42, -7.33, -5.9, U, U + 2.4);
    K.plant(6.55, U, -4.0, 1.0);
    S.geo(new THREE.BoxGeometry(0.9, 0.012, 0.5), M.linen, mx(8.3, U + 0.02, -4.5));
  }
  /* ---- balcony + roof terrace ---- */
  [6.3, 7.7].forEach(x => { K.begin(x, U, 4.3, PI + 0.15); K.b(0, 0.3, 0.0, 0.7, 0.2, 1.6, M.fabricW, 0.08); K.b(0, 0.55, -0.7, 0.7, 0.45, 0.2, M.fabricW, 0.08, 0); K.b(0, 0.12, 0, 0.74, 0.12, 1.6, M.dark, 0.02); K.block(-0.35, 0.35, -0.8, 0.8, U, U + 0.6); K.end(); });
  K.roundTable(7.0, U, 4.3, 0.28, 0.42, M.marble, M.potD);
  K.plant(10.3, U, 4.4, 1.3); K.plant(2.5, U, 4.4, 1.3);
  [[-8.6, 3.2], [-6.2, 3.2]].forEach(([x, z], i) => { K.begin(x, U, z, i ? 0.2 : -0.2); K.b(0, 0.2, 0, 0.72, 0.26, 2.0, M.fabricW, 0.06); K.b(0, 0.4, -0.78, 0.72, 0.1, 0.5, M.fabricW, 0.06, 0, 0); K.block(-0.37, 0.37, -1.0, 1.0, U, U + 0.5); K.end(); });
  K.plant(-9.7, U, 4.7, 1.3); K.plant(-4.3, U, 4.7, 1.3);
  /* ---- first-floor lighting ---- */
  const T2 = TOP2;
  [[-6.5, -1.0], [-3.8, -4.8], [-4.2, 1.5], [-1.2, -3.2], [-1.0, 0.2], [-6.5, -4.4]].forEach(([x, z]) => K.downlight(x, T2, z, U, 0xfff0dc, 0.16, 1.4));
  [[0.8, -1.8], [0.8, 1.8]].forEach(([x, z]) => K.downlight(x, T2, z, U, 0xffd8a0, 0.14, 1.2));
  [[-3.0, -6.4], [0.0, -6.4]].forEach(([x, z]) => K.downlight(x, T2, z, U, 0xfff0dc, 0.16, 1.2));
  [[4.0, -1.0], [7.5, -1.0], [4.0, 2.0], [7.5, 2.0]].forEach(([x, z]) => K.downlight(x, T2, z, U, 0xfff0dc, 0.14, 1.3));
  [[3.4, -5.8], [5.0, -5.8]].forEach(([x, z]) => K.downlight(x, T2, z, U, 0xfff0dc, 0.14, 1.2));
  [[7.4, -4.7], [9.2, -6.4], [9.2, -4.4]].forEach(([x, z]) => K.downlight(x, T2, z, U, 0xfff0dc, 0.16, 1.1));
  [[7.0, 4.3], [-7.2, 3.0], [-7.2, 4.6]].forEach(([x, z]) => K.downlight(x, T2 + 0.0, z, U, 0xffd8a0, 0.12, 1.2));
  box(-10.3, 2.1, T2 - 0.1, T2 - 0.075, -7.34, -7.26, M.ledWarm); wallWash('x', -7.35, 1, -4.2, T2 - 0.1, 12, 2.0, 0xffc27a, 0.45);
  box(2.3, 10.6, T2 - 0.1, T2 - 0.075, -7.34, -7.26, M.ledWarm);
  box(-10.3, -10.22, T2 - 0.1, T2 - 0.075, -7.3, -1.2, M.ledWarm); wallWash('z', -10.35, 1, -4.2, T2 - 0.1, 6, 2.0, 0xffc27a, 0.4);
  wallWash('z', 6.2, -1, -5.4, T2 - 0.2, 3.8, 1.4, 0xffc27a, 0.2);
  S.arcWall(UF.cx, UF.cz, UF.glassR - 0.5, UF.glassR - 0.3, PI / 2 + 0.05, PI - 0.05, T2 - 0.08, T2 - 0.05, { in: M.ledWarm, out: M.ledWarm, bot: M.ledWarm }, 20);   // cove following the curved glass

  /* =========================== night-time behaviour: a living fire =========================== */
  let nn = 0; nightFns.push(n => { nn = n; });
  anim.push((t, dt, near) => { if (!near) return; M.fire.emissiveIntensity = (M.fire.userData.day + (M.fire.userData.night - M.fire.userData.day) * nn) * (0.82 + 0.18 * Math.sin(t * 9.0) * Math.sin(t * 3.7 + 1.3) + 0.08 * Math.sin(t * 23.0)); });
  void T; void lightPool;
  return {};
}
