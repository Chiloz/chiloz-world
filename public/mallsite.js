/* ==========================================================================
   mallsite.js — everything OUTSIDE Riverdale Mall, in the mall's local frame (y = 0 is the pad level):
   lawn, car park with ~200 painted stalls and parked cars (instanced), entrance plaza with palms and planters,
   lamp posts that glow with a pool of light at night, a halo behind the tower sign, perimeter fence,
   the loading dock with trucks and bins, a roadside totem sign.
   ========================================================================== */
/* global THREE */
import { mulberry32, TAU } from './config.js';
import { mergeGeometries } from './merge.js';
import { Mesher, frame } from './mallmesh.js';
import { patchTreeMaterial } from './trees.js';
import * as X from './malltex.js';
import { HW, HD, ROOF_Y } from './malldata.js';

const LX = [-67, 71], LZ = [-71, 67];        // land in local coords (world box x 108..246, z 108..246)

export function buildSite({ group, M, addCol, terrainH, addSign }) {
  const S = new Mesher(), rng = mulberry32(2468), pools = [], lampHeads = [];
  const plane = (mat, x0, x1, z0, z1, y) => { const g = new THREE.PlaneGeometry(x1 - x0, z1 - z0); g.rotateX(-Math.PI / 2); const m = new THREE.Mesh(g, mat); m.position.set((x0 + x1) / 2, y, (z0 + z1) / 2); m.receiveShadow = true; group.add(m); return m; };
  const asphalt = (x0, x1, z0, z1, rows, seed, y = 0.05) => {
    const mat = patchTreeMaterial(new THREE.MeshStandardMaterial({ map: X.lotTexture(x1 - x0, z1 - z0, rows, seed), roughness: 0.92, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }), {});
    return plane(mat, x0, x1, z0, z1, y);
  };

  /* ---------- ground ---------- */
  plane(M.lawn, LX[0], LX[1], LZ[0], LZ[1], 0.02);
  const stallW = 2.6, stallD = 5.4;
  /* front car park (lz 35..67): rows measured from lz = 35 */
  const frontN = Math.floor((LX[1] - LX[0]) / stallW);
  const frontRows = [{ x0: 0, z0: 2, w: frontN * stallW, d: stallD, n: frontN }, { x0: 0, z0: 14, w: frontN * stallW, d: stallD, n: frontN }, { x0: 0, z0: 19.4, w: frontN * stallW, d: stallD, n: frontN }];
  asphalt(LX[0], LX[1], HD, LZ[1], frontRows, 9);
  /* side car parks run along the building: stalls are perpendicular to the wall */
  const sideN = Math.floor(70 / stallW);
  asphalt(LX[0], -HW, -HD, HD, [{ x0: 0.5, z0: 0, w: sideN * stallW, d: stallD, n: sideN, vertical: true }, { x0: 11.6, z0: 0, w: sideN * stallW, d: stallD, n: sideN, vertical: true }], 10);
  asphalt(HW, LX[1], -HD, HD, [{ x0: 0.5, z0: 0, w: sideN * stallW, d: stallD, n: sideN, vertical: true }, { x0: 15.6, z0: 0, w: sideN * stallW, d: stallD, n: sideN, vertical: true }], 11);
  asphalt(LX[0], LX[1], LZ[0], -HD, [], 12);
  /* connectors to the road (x = 98 is lz = 77, a few metres outside the plot) */
  for (const lx of [-46, 4, 42]) { const m = asphalt(lx - 4, lx + 4, LZ[1] - 0.2, 77.5, [], 13 + lx, 0.055); }
  /* entrance plaza */
  S.box(-26, 26, 0, 0.07, HD, 48, M.paver); S.box(-26.3, 26.3, 0, 0.12, 47.8, 48.3, M.kerb); S.box(-26.3, -26, 0, 0.12, HD, 48.3, M.kerb); S.box(26, 26.3, 0, 0.12, HD, 48.3, M.kerb);
  for (let i = 0; i < 9; i++) S.box(-4.5 + i, -4.5 + i + 0.5, 0.06, 0.075, 48.5, 51.5, M.stripe);      // zebra crossing
  /* kerb + hedge along the far edge of the front car park */
  S.box(LX[0], LX[1], 0, 0.15, 64.6, 65.0, M.kerb);

  /* ---------- cars (instanced) ---------- */
  const part = (w, h, d, x, y, z) => { const g = new THREE.BoxGeometry(w, h, d); g.translate(x, y, z); return g.toNonIndexed(); };
  const bodyGeo = mergeGeometries([part(4.4, 0.62, 1.8, 0, 0.6, 0), part(2.25, 0.62, 1.62, -0.2, 1.2, 0), part(1.4, 0.1, 1.76, 1.15, 0.94, 0)]);
  const darkParts = [part(2.3, 0.36, 1.66, -0.2, 1.18, 0)]; for (const sx of [-1, 1]) for (const sz of [-1, 1]) { const g = new THREE.CylinderGeometry(0.34, 0.34, 0.24, 12); g.rotateX(Math.PI / 2); g.translate(sx * 1.4, 0.34, sz * 0.88); darkParts.push(g.toNonIndexed()); }
  const darkGeo = mergeGeometries(darkParts);
  const cars = []; const colors = [0xe8e8e4, 0x8b1d1d, 0x1d2c52, 0x303236, 0xb9bcc2, 0x2f5d3a, 0x7a5a2a, 0xc9c9c9, 0x111111, 0xa8322d];
  const park = (lx, lz, ry) => { cars.push({ lx, lz, ry, c: colors[(rng() * colors.length) | 0] }); };
  for (let r of [1, 2]) for (let i = 0; i < frontN; i++) { if (rng() > 0.55) continue; const lx = LX[0] + (i + 0.5) * stallW, lz = HD + (r === 1 ? 14 + stallD / 2 : 19.4 + stallD / 2); park(lx, lz, Math.PI / 2 + (rng() - 0.5) * 0.06); }
  for (let i = 0; i < frontN; i++) { const lx = LX[0] + (i + 0.5) * stallW; if (Math.abs(lx) < 28 || rng() > 0.5) continue; park(lx, HD + 2 + stallD / 2, Math.PI / 2); }
  for (const [x0, offs] of [[LX[0], [0.5, 11.6]], [HW, [0.5, 15.6]]]) for (const o of offs) for (let i = 0; i < sideN; i++) { if (rng() > 0.5) continue; park(x0 + o + stallD / 2, -HD + (i + 0.5) * stallW, 0); }
  const bodyMat = patchTreeMaterial(new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.3, metalness: 0.4 }), {});
  const carMesh = new THREE.InstancedMesh(bodyGeo, bodyMat, cars.length), darkMesh = new THREE.InstancedMesh(darkGeo, M.carGlass, cars.length);
  const m4 = new THREE.Matrix4(), col = new THREE.Color();
  cars.forEach((c, i) => { m4.makeRotationY(c.ry); m4.setPosition(c.lx, 0.05, c.lz); carMesh.setMatrixAt(i, m4); darkMesh.setMatrixAt(i, m4); carMesh.setColorAt(i, col.setHex(c.c)); const side = Math.abs(Math.sin(c.ry)) > 0.5; addCol(c.lx - (side ? 2.3 : 1.0), c.lx + (side ? 2.3 : 1.0), c.lz - (side ? 1.0 : 2.3), c.lz + (side ? 1.0 : 2.3)); });
  [carMesh, darkMesh].forEach(m => { m.castShadow = true; m.receiveShadow = true; m.frustumCulled = false; group.add(m); });

  /* ---------- trees and palms ---------- */
  const greens = [M.cx(0x2f6b2c, 0.9), M.cx(0x3f7f33, 0.9), M.cx(0x2a5e2f, 0.9)], trunkM = M.cx(0x5a3f2a, 0.9), palmTrunk = M.cx(0x8a6a48, 0.9), frond = M.cx(0x3a7d2c, 0.85); frond.side = THREE.DoubleSide;
  const tree = (x, z, s = 1) => {
    const f = frame(S, x, z, 0, 0); f.cyl(trunkM, 0, 1.6 * s, 0, 0.18 * s, 0.26 * s, 3.2 * s, 7);
    for (let i = 0; i < 5; i++) f.sph(greens[i % 3], (rng() - 0.5) * 1.8 * s, (3.6 + rng() * 1.6) * s, (rng() - 0.5) * 1.8 * s, (1.3 + rng() * 0.6) * s, 1, [1, 0.85, 1]);
    addCol(x - 0.3, x + 0.3, z - 0.3, z + 0.3);
  };
  const palm = (x, z, h = 7, lean = 0.12) => {
    const ry = rng() * TAU, f = frame(S, x, z, ry, 0);
    for (let i = 0; i < 6; i++) { const t = i / 6; f.cyl(palmTrunk, Math.sin(lean * t * 3) * 0.6, h * (t + 1 / 12), 0, 0.22 - t * 0.06, 0.26 - t * 0.06, h / 6 + 0.05, 7); }
    const topX = Math.sin(lean * 3) * 0.6; for (let i = 0; i < 10; i++) { const a = i * TAU / 10 + rng() * 0.3, g = frame(S, x, z, ry + a, h); const tilt = 0.5 + rng() * 0.45; for (let k = 0; k < 3; k++) { g.box(frond, topX + 0.0, 0.1 - k * 0.25 - k * k * 0.12, 0.9 + k * 0.95, 0.5 - k * 0.1, 0.04, 1.1, [tilt * 0.4 * (k + 1), 0, 0]); } }
    f.sph(palmTrunk, topX, h, 0, 0.3, 1); addCol(x - 0.3, x + 0.3, z - 0.3, z + 0.3);
  };
  for (let x = -60; x <= 66; x += 9) { if (Math.abs(x - 4) < 6 || Math.abs(x + 46) < 6 || Math.abs(x - 42) < 6) continue; tree(x, 65.8, 0.9 + rng() * 0.3); }
  [-24, -18, -12, 12, 18, 24].forEach(x => palm(x, 46, 6.5 + rng() * 2)); [-46, -38, -30, 30, 38, 46].forEach(x => palm(x, 39.5, 6 + rng() * 2.5));
  for (const z of [-44, -20, 0, 20]) { tree(-67 + 1.5, z, 1); tree(LX[1] - 1.5, z, 1); }
  for (let x = -60; x <= 66; x += 14) tree(x, -66, 1);
  /* planters and benches on the plaza */
  const planter = (x, z) => { const f = frame(S, x, z, 0, 0); f.box(M.kerb, 0, 0.3, 0, 1.6, 0.6, 1.6); f.box(M.cx(0x3b2a1c, 1), 0, 0.62, 0, 1.4, 0.06, 1.4); for (let i = 0; i < 6; i++) f.sph(i % 2 ? greens[0] : M.cx([0xe63946, 0xffb703, 0xff6fa5][i % 3], 0.8), (rng() - 0.5) * 1.0, 0.9 + rng() * 0.2, (rng() - 0.5) * 1.0, 0.3, 1); addCol(x - 0.85, x + 0.85, z - 0.85, z + 0.85); };
  [-14, -7, 7, 14].forEach(x => planter(x, 45.2)); [-22, 22].forEach(x => planter(x, 40));
  for (const x of [-19, 19]) { const f = frame(S, x, 44, Math.PI, 0); f.box(M.woodL, 0, 0.45, 0, 2.0, 0.07, 0.5); f.box(M.woodL, 0, 0.75, -0.22, 2.0, 0.5, 0.05); f.box(M.frame, -0.9, 0.22, 0, 0.06, 0.44, 0.4); f.box(M.frame, 0.9, 0.22, 0, 0.06, 0.44, 0.4); addCol(x - 1.05, x + 1.05, 43.6, 44.4); }
  for (let x = -25; x <= 25; x += 5) { if (Math.abs(x) < 9) continue; const f = frame(S, x, 47.7, 0, 0); f.cyl(M.frameL, 0, 0.45, 0, 0.07, 0.07, 0.9, 8); f.sph(M.light, 0, 0.92, 0, 0.07, 1); addCol(x - 0.1, x + 0.1, 47.6, 47.8); }

  /* ---------- lamp posts ---------- */
  const lampSpots = []; for (const z of [44, 58]) for (let x = -56; x <= 66; x += 20) lampSpots.push([x, z + (x % 40 === 4 ? 0 : 0)]);
  for (const z of [-20, 0, 20]) { lampSpots.push([-58, z], [66, z]); } for (const x of [-50, -25, 0, 25, 50]) lampSpots.push([x, -52]);
  lampSpots.forEach(([x, z]) => {
    const f = frame(S, x, z, 0, 0); f.cyl(M.frame, 0, 4.0, 0, 0.09, 0.14, 8.0, 8); f.box(M.frame, 0, 8.05, 0, 0.7, 0.12, 0.45); f.box(M.lampHead, 0, 7.92, 0, 0.62, 0.1, 0.38); addCol(x - 0.16, x + 0.16, z - 0.16, z + 0.16); lampHeads.push([x, z]);
  });
  const glow = X.glowTex(), poolMat = new THREE.MeshBasicMaterial({ map: glow, color: 0xffd9a0, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false });
  lampHeads.forEach(([x, z]) => { const g = new THREE.PlaneGeometry(17, 17); g.rotateX(-Math.PI / 2); const m = new THREE.Mesh(g, poolMat); m.position.set(x, 0.09, z); m.renderOrder = 2; group.add(m); });
  /* halo behind the big sign + a soft wash on the tower */
  const haloMat = new THREE.MeshBasicMaterial({ map: glow, color: 0x7fd4ff, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false });
  const halo = new THREE.Mesh(new THREE.PlaneGeometry(30, 11), haloMat); halo.position.set(0, ROOF_Y + 2.1, 38.16); halo.renderOrder = 5; group.add(halo);
  const washMat = new THREE.MeshBasicMaterial({ map: glow, color: 0xffe2b0, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false });
  [[-38, 4.2], [-17, 4.2], [17, 4.2], [38, 4.2]].forEach(([x, y]) => { const w = new THREE.Mesh(new THREE.PlaneGeometry(26, 9), washMat); w.position.set(x, y + 1, HD + 0.2); w.renderOrder = 5; group.add(w); });

  /* ---------- perimeter fence (north / south / east) ---------- */
  const fenceM = M.cx(0x25282c, 0.5, 0.5);
  for (const [x0, x1, z0, z1] of [[LX[0], LX[1], LZ[0], LZ[0]], [LX[0], LX[0], LZ[0], LZ[1]], [LX[1], LX[1], LZ[0], LZ[1]]]) {
    const len = Math.hypot(x1 - x0, z1 - z0), n = Math.round(len / 4);
    for (let i = 0; i <= n; i++) S.box(x0 + (x1 - x0) * i / n - 0.05, x0 + (x1 - x0) * i / n + 0.05, 0, 2.2, z0 + (z1 - z0) * i / n - 0.05, z0 + (z1 - z0) * i / n + 0.05, fenceM);
    for (const y of [0.3, 1.1, 2.0]) S.box(Math.min(x0, x1) - 0.02, Math.max(x0, x1) + 0.02, y, y + 0.05, Math.min(z0, z1) - 0.02, Math.max(z0, z1) + 0.02, fenceM);
  }
  addCol(LX[0], LX[1], LZ[0] - 0.2, LZ[0] + 0.1); addCol(LX[1] - 0.1, LX[1] + 0.2, LZ[0], LZ[1]);

  /* ---------- loading dock: trucks, bins, pallets ---------- */
  const truck = (x, z, body, ry = 0) => {
    const f = frame(S, x, z, ry, 0); f.box(M.cx(body, 0.5, 0.2), 0, 2.0, 0, 2.5, 2.8, 6.8); f.box(M.cx(0xdcdcdc, 0.4, 0.3), 0, 1.3, 0, 2.55, 0.15, 6.85);
    f.box(M.cx(0x2b3a55, 0.5), 0, 1.5, 4.6, 2.4, 2.2, 2.2); f.box(M.carGlass, 0, 2.2, 5.5, 2.3, 0.8, 0.1); f.box(M.frame, 0, 0.4, 0, 2.2, 0.4, 8.6);
    for (const sx of [-1, 1]) for (const z of [-2.4, -1.2, 4.6]) f.cyl(M.tyre, sx * 1.05, 0.5, z, 0.5, 0.5, 0.35, 12, [0, 0, Math.PI / 2]);
    addCol(x - 1.4, x + 1.4, z - 3.6, z + 5.8);
  };
  truck(-30, -42, 0xf2f2f0); truck(0, -43, 0x2a6f97); truck(15, -41, 0xc4161c); truck(-52, -50, 0x888b90, 0.3);
  [[-42, -39], [38, -39], [46, -46]].forEach(([x, z]) => { const f = frame(S, x, z, 0, 0); f.box(M.cx(0x2d5a3a, 0.6, 0.2), 0, 0.7, 0, 2.3, 1.2, 1.2); f.box(M.black, 0, 1.3, 0, 2.4, 0.08, 1.3); addCol(x - 1.2, x + 1.2, z - 0.7, z + 0.7); });
  for (let i = 0; i < 6; i++) { const f = frame(S, 26 + (i % 3) * 1.4, -39 - (i >> 2) * 1.4, 0.1 * i, 0); f.box(M.cx(0xb08a5a, 0.9), 0, 0.15, 0, 1.2, 0.15, 1.0); f.box(M.cx(0xc9a86a, 0.9), 0, 0.5, 0, 1.0, 0.55, 0.8); }
  addCol(25, 31, -42, -37);

  /* ---------- roadside totem sign ---------- */
  { const x = -36, z = 62.5, f = frame(S, x, z, 0, 0); f.box(M.clad, 0, 2.6, 0, 3.2, 5.2, 0.5); f.box(M.coping, 0, 5.25, 0, 3.3, 0.12, 0.6); addCol(x - 1.7, x + 1.7, z - 0.4, z + 0.4);
    for (const s of [-1, 1]) addSign(X.simpleLabel('RIVERDALE MALL', '#17191d', '#ffffff', 512, 160), 2.9, 0.9, x, 4.2, z + s * 0.27, s > 0 ? 0 : Math.PI, { ext: false, k: 1.0 });
    for (const s of [-1, 1]) addSign(X.simpleLabel('OPEN 8am - 9pm', '#17191d', '#8de1ff', 512, 120), 2.9, 0.68, x, 3.0, z + s * 0.27, s > 0 ? 0 : Math.PI, { k: 0.9 }); }

  S.build(group, { cast: true });
  /* the car park / lawn planes live outside the Mesher; the cars + props are done */
  function setNight(n) {
    M.lampHead.emissiveIntensity = 0.1 + 2.8 * n; poolMat.opacity = 0.75 * n; haloMat.opacity = 0.85 * n; washMat.opacity = 0.3 * n;
  }
  setNight(0);
  return { setNight };
}
