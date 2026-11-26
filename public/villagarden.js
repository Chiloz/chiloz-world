/* ==========================================================================
   villagarden.js — the grounds of the Villa: manicured lawn (with the deck cut out), boundary wall + hedge, a gated entrance with
   lantern pillars, a gravel drive edged in travertine, stepping-stone path, clipped box hedges, ornamental trees, flower beds,
   and the garden lighting (bollards, tree up-lights, gate lanterns). Everything is merged into the villa mesher; light is faked
   with emissive caps + additive glows + light-pool decals so the whole garden costs no real light.
   ========================================================================== */
/* global THREE */
import { PLOT, DECK, F } from './villaplan.js';
import { mx } from './mesher.js';
import { patchTreeMaterial } from './trees.js';

function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

export function buildGarden(ctx) {
  const { S, M, T, col, box, glowP, lightPool, nightFns, anim } = ctx;
  const r = rng(2024);
  const LY = 0.03;                                                          // lawn level above the pad (never z-fights the terrain)
  const { x0, x1, z0, z1, gateX } = PLOT;

  /* ---------- lawn: the whole plot with the deck / pool area cut out ---------- */
  const hole = [[DECK.x0 - 0.02, DECK.z0 - 7.7], [DECK.x1 + 0.02, DECK.z0 - 7.7], [DECK.x1 + 0.02, DECK.z1 + 0.02], [DECK.x0 - 0.02, DECK.z1 + 0.02]];
  S.prism([[x0, z0], [x1, z0], [x1, z1], [x0, z1]], [hole], LY - 0.06, LY, { top: M.lawn });
  /* mown-stripe feel: two darker, wide bands of lawn colour (a thin overlay of the same texture, tinted) */
  const stripeMat = M.lawnStripe || (M.lawnStripe = (() => { const m = M.lawn.clone(); m.color = new THREE.Color(0.82, 0.9, 0.78); m.polygonOffset = true; m.polygonOffsetFactor = -1; m.polygonOffsetUnits = -1; m.userData = Object.assign({}, M.lawn.userData); return m; })());
  stripeMat.onBeforeCompile = M.lawn.onBeforeCompile; stripeMat.customProgramCacheKey = M.lawn.customProgramCacheKey;
  for (let x = x0 + 2; x < x1 - 2; x += 8) { const a = Math.max(x, DECK.x1 + 0.02), b = x + 4; if (b > a && (x > DECK.x1 || x + 4 < DECK.x0)) S.box(x, Math.min(b, x1 - 0.5), LY, LY + 0.004, 12.9, z1 - 0.4, { def: null, py: stripeMat }); }

  /* ---------- boundary wall (1.9 m plaster, travertine cap) with the gate opening in the front wall ---------- */
  const wallMat = { def: M.plaster, py: M.travWarm }, H = 1.9, T0 = 0.3;
  const wallRun = (a0, a1, b0, b1) => { box(a0, a1, 0, H, b0, b1, wallMat); box(a0 - 0.05, a1 + 0.05, H, H + 0.07, b0 - 0.05, b1 + 0.05, { def: M.travWarm }); col(a0, a1, b0, b1, 0, H + 0.1); };
  wallRun(x0 - T0, x0, z0 - T0, z1 + T0);                                    // west
  wallRun(x1, x1 + T0, z0 - T0, z1 + T0);                                    // east
  wallRun(x0, x1, z0 - T0, z0);                                              // back
  wallRun(x0, gateX - 2.3, z1, z1 + T0);                                     // front, left of the gate
  wallRun(gateX + 2.3, x1, z1, z1 + T0);                                     // front, right of the gate
  /* ---------- gate pillars (stone), lantern caps, open iron gate leaves ---------- */
  [gateX - 2.0, gateX + 2.0].forEach((px, i) => {
    box(px - 0.38, px + 0.38, 0, 2.35, z1 - 0.2, z1 + 0.5, { def: M.stone, py: M.trav }); col(px - 0.38, px + 0.38, z1 - 0.2, z1 + 0.5, 0, 2.4);
    box(px - 0.46, px + 0.46, 2.35, 2.45, z1 - 0.28, z1 + 0.58, M.travWarm);
    box(px - 0.24, px + 0.24, 2.45, 2.95, z1 + 0.0, z1 + 0.3, M.ledWarm);                         // lantern box
    box(px - 0.3, px + 0.3, 2.95, 3.03, z1 - 0.06, z1 + 0.36, M.black);
    box(px - 0.28, px + 0.28, 2.33, 2.37, z1 - 0.18, z1 + 0.48, M.brass);
    glowP('m', px, 2.7, z1 + 0.15, 0xffc27a, 1.0); lightPool(px, LY, z1 - 1.6, 2.4, 0xffc27a, 0.35);
    const lf = i ? -1 : 1;                                                                           // each gate leaf swung open, inward
    const hx = px + (i ? -0.42 : 0.42), len = 1.9;
    for (let k = 0; k < 7; k++) box(hx + lf * 0.0 - 0.015, hx + 0.015, 0.35, 1.7, z1 - 0.15 - (k * len / 6), z1 - 0.13 - (k * len / 6), M.black);
    box(hx - 0.02, hx + 0.02, 0.3, 0.38, z1 - 0.15 - len, z1 - 0.1, M.black); box(hx - 0.02, hx + 0.02, 1.66, 1.72, z1 - 0.15 - len, z1 - 0.1, M.black);
    box(hx - 0.02, hx + 0.02, 0.3, 1.72, z1 - 0.16 - len, z1 - 0.12, M.black);
    col(hx - 0.04, hx + 0.04, z1 - 0.17 - len, z1 - 0.1, 0, 1.8);
    void lf;
  });
  box(gateX - 1.7, gateX + 1.7, 0.02, 0.05, z1 - 0.2, z1 + 0.5, M.trav);                          // threshold stone

  /* ---------- hedges (rounded-top boxes) ---------- */
  const hedge = (a0, a1, b0, b1, h = 1.1, mat = M.hedge) => {
    box(a0, a1, 0, h - 0.18, b0, b1, mat);
    const sx = a1 - a0, sz = b1 - b0, L = Math.max(sx, sz), rr = Math.min(sx, sz) / 2;
    const g = new THREE.CylinderGeometry(rr, rr, L, 10, 1, false); g.rotateZ(Math.PI / 2); if (sz > sx) g.rotateY(Math.PI / 2);
    S.geo(g, mat, mx((a0 + a1) / 2, h - 0.18, (b0 + b1) / 2));
    col(a0, a1, b0, b1, 0, h);
  };
  hedge(x0 + 0.2, x0 + 1.1, z0 + 0.2, z1 - 0.2, 2.1, M.hedgeD);             // privacy hedge inside the west wall
  hedge(x1 - 1.1, x1 - 0.2, z0 + 0.2, z1 - 0.2, 2.1, M.hedgeD);             // east
  hedge(x0 + 1.1, x1 - 1.1, z0 + 0.2, z0 + 1.1, 2.1, M.hedgeD);             // back
  hedge(x0 + 0.2, gateX - 2.6, z1 - 1.1, z1 - 0.2, 1.4, M.hedgeD); hedge(gateX + 2.6, x1 - 0.2, z1 - 1.1, z1 - 0.2, 1.4, M.hedgeD);
  /* low box hedges framing the deck + the front lawn terrace */
  hedge(DECK.x0 - 1.2, DECK.x0 - 0.5, DECK.z0 + 6.0, DECK.z1 + 0.7, 0.7); hedge(DECK.x1 + 0.5, DECK.x1 + 1.2, DECK.z0 + 0.5, DECK.z1 + 0.7, 0.7);
  hedge(DECK.x0 - 1.2, -1.6, DECK.z1 + 0.5, DECK.z1 + 1.2, 0.7); hedge(4.8, DECK.x1 + 1.2, DECK.z1 + 0.5, DECK.z1 + 1.2, 0.7);

  /* ---------- the drive: gravel field edged in travertine setts, plus a stepping-stone path to the pool steps ---------- */
  const path = (pts, w, mat, y0 = LY, y1 = LY + 0.025) => {
    for (let i = 0; i < pts.length - 1; i++) {
      const [ax, az] = pts[i], [bx, bz] = pts[i + 1], dx = bx - ax, dz = bz - az, L = Math.hypot(dx, dz), a = Math.atan2(dx, dz);
      S.geo(new THREE.BoxGeometry(w, y1 - y0, L + (i < pts.length - 2 ? w * 0.5 : 0.01)), mat, mx((ax + bx) / 2, (y0 + y1) / 2, (az + bz) / 2, a));
    }
  };
  const drive = [[gateX, z1 + 0.4], [gateX, 15.8], [gateX + 0.2, 12.4], [gateX + 2.2, 9.6], [-6.6, 7.4], [-5.0, 6.9]];
  path(drive, 4.2, M.travWarm, LY, LY + 0.02);                                       // edge
  path(drive, 3.5, M.gravel, LY + 0.02, LY + 0.045);
  /* clipped lawn-edge lines either side of the drive are implied by the travertine; a round turning court in front of the study */
  const courtC = [-9.6, 8.0];
  S.geo(new THREE.CylinderGeometry(3.4, 3.4, 0.02, 40), M.travWarm, mx(courtC[0], LY + 0.01, courtC[1]));
  S.geo(new THREE.CylinderGeometry(3.0, 3.0, 0.025, 40), M.gravel, mx(courtC[0], LY + 0.03, courtC[1]));
  S.geo(new THREE.CylinderGeometry(0.9, 0.9, 0.2, 24), M.travWarm, mx(courtC[0], LY + 0.1, courtC[1]));       // centre planter
  S.geo(new THREE.CylinderGeometry(0.78, 0.78, 0.05, 24), M.soil, mx(courtC[0], LY + 0.2, courtC[1]));
  /* stepping stones from the pool steps toward the lawn */
  for (let i = 0; i < 9; i++) { const t = i / 8, x = 2.0 - t * 4.5 + Math.sin(t * 3) * 0.5, z = 15.1 + t * 3.4; box(x - 0.45, x + 0.45, LY, LY + 0.04, z - 0.3, z + 0.3, M.trav); }
  /* landing stone in front of the steps */
  box(-0.8, 4.4, LY, LY + 0.03, 13.4, 14.2, M.trav);

  /* ---------- bollard lights along the drive (emissive slot + glow + pool of light) ---------- */
  const bollards = [[gateX - 2.35, 18.2], [gateX + 2.35, 18.2], [gateX - 2.5, 14.4], [gateX + 2.5, 14.4], [gateX + 1.2, 11.0], [gateX + 4.4, 8.4], [-7.0, 5.2], [-12.4, 5.0]];
  bollards.forEach(([x, z]) => {
    S.geo(new THREE.CylinderGeometry(0.06, 0.07, 0.62, 10), M.dark, mx(x, LY + 0.31, z));
    S.geo(new THREE.CylinderGeometry(0.075, 0.075, 0.08, 10), M.ledWarm, mx(x, LY + 0.6, z));
    S.geo(new THREE.CylinderGeometry(0.09, 0.09, 0.03, 10), M.black, mx(x, LY + 0.655, z));
    glowP('s', x, LY + 0.6, z, 0xffbe7a, 0.9); lightPool(x, LY, z, 1.7, 0xffbe7a, 0.34);
  });

  /* ---------- trees ---------- */
  const trees = [];
  const tree = (x, z, h, rr, mat = M.hedge, up = true) => {
    S.geo(new THREE.CylinderGeometry(0.1 * rr / 1.4, 0.2 * rr / 1.4, h * 0.62, 8), M.trunk, mx(x, LY + h * 0.31, z));
    const n = 5;
    for (let i = 0; i < n; i++) {
      const a = i / n * Math.PI * 2 + r() * 1.5, d = i === 0 ? 0 : rr * (0.35 + r() * 0.25), s = rr * (i === 0 ? 0.82 : 0.58 + r() * 0.2);
      const g = new THREE.IcosahedronGeometry(1, 2); g.scale(s, s * 0.82, s);
      S.geo(g, mat, mx(x + Math.cos(a) * d, LY + h * 0.66 + (i === 0 ? rr * 0.25 : r() * rr * 0.4), z + Math.sin(a) * d, r() * 6));
    }
    col(x - 0.2, x + 0.2, z - 0.2, z + 0.2, 0, 3);
    trees.push([x, z]);
    if (up) { glowP('s', x + 0.5, LY + 0.1, z + 0.5, 0xffd9a0, 0.7); lightPool(x, LY, z, rr * 1.5, 0xffd9a0, 0.2); }
  };
  const TP = [[-19.5, 14.8, 5.2, 2.1], [-20.5, 3.5, 6.0, 2.4], [-19.6, -6.4, 5.4, 2.1], [-15.5, -11.5, 5.6, 2.2], [-3.5, -11.7, 5.8, 2.3], [8.5, -11.3, 5.2, 2.0], [19.5, -11.5, 6.0, 2.4], [26, -3.2, 5.6, 2.3], [26.4, 8.6, 6.2, 2.5], [23.8, 16.2, 5.0, 2.0], [16.8, 15.4, 4.4, 1.8], [-8.6, 15.4, 4.2, 1.7]];
  TP.forEach(([x, z, h, rr], i) => tree(x, z, h, rr, i % 3 === 0 ? M.hedgeD : M.hedge));
  /* topiary balls beside the gate and the court */
  [[gateX - 3.4, 17.4], [gateX + 3.4, 17.4], [courtC[0] - 4.1, courtC[1]], [courtC[0] + 4.1, courtC[1]]].forEach(([x, z]) => {
    S.geo(new THREE.CylinderGeometry(0.03, 0.04, 0.6, 6), M.trunk, mx(x, LY + 0.3, z));
    S.geo(new THREE.IcosahedronGeometry(0.5, 2), M.hedge, mx(x, LY + 0.95, z)); col(x - 0.4, x + 0.4, z - 0.4, z + 0.4, 0, 1.6);
  });

  /* ---------- flower beds (vertex-coloured blossoms on soil) ---------- */
  const bloomMats = new Map();
  const bloomMat = hex => { let m = bloomMats.get(hex); if (!m) { m = patchTreeMaterial(new THREE.MeshStandardMaterial({ color: hex, roughness: 0.8 }), {}); m.userData.tile = 1; bloomMats.set(hex, m); } return m; };
  const bed = (bx0, bx1, bz0, bz1, pal) => {
    box(bx0, bx1, LY, LY + 0.14, bz0, bz1, M.soil);
    const n = Math.round((bx1 - bx0) * (bz1 - bz0) * 7);
    for (let i = 0; i < n; i++) {
      const x = bx0 + 0.12 + r() * (bx1 - bx0 - 0.24), z = bz0 + 0.12 + r() * (bz1 - bz0 - 0.24), s = 0.09 + r() * 0.1;
      const g = new THREE.IcosahedronGeometry(s, 1); S.geo(g, bloomMat(pal[(r() * pal.length) | 0]), mx(x, LY + 0.2 + r() * 0.22, z));
    }
    col(bx0, bx1, bz0, bz1, 0, 0.3);
  };
  bed(DECK.x0 - 3.2, DECK.x0 - 1.4, 7.0, 13.8, [0xf4f0e6, 0xe9a6c0, 0xd9c8ff, 0xffffff]);
  bed(DECK.x1 + 1.4, DECK.x1 + 3.4, 1.0, 12.2, [0xf3b84c, 0xf6efe0, 0xe96d3d, 0xffe9a8]);
  bed(-1.0, 4.6, 16.2, 17.4, [0xf4f0e6, 0xf6a8b8, 0xc9b4ff]);
  bed(DECK.x1 + 1.4, DECK.x1 + 6, 13.4, 15.0, [0xb3a1ff, 0xffffff, 0xf4a6c8]);
  /* feature planter walls flanking the back door side lawn */
  bed(-6.5, -3.4, -12.6, -11.0, [0xf6efe0, 0xe9a6c0, 0xffd27a]);

  /* ---------- statement pieces: a stone sculpture on a plinth, and a pair of urns at the front steps ---------- */
  box(-14.3, -13.7, LY, LY + 0.5, 4.9, 5.5, M.trav);
  S.geo(new THREE.SphereGeometry(0.34, 20, 14), M.stone, mx(-14.0, LY + 0.86, 5.2)); S.geo(new THREE.TorusGeometry(0.34, 0.07, 10, 28), M.brass, mx(-14.0, LY + 0.86, 5.2, 0.4, 0, 0));
  [[-1.2, 13.0], [4.8, 13.0]].forEach(([x, z]) => { S.geo(new THREE.CylinderGeometry(0.3, 0.2, 0.7, 14), M.potD, mx(x, LY + 0.35, z)); S.geo(new THREE.IcosahedronGeometry(0.34, 2), M.hedge, mx(x, LY + 0.88, z)); col(x - 0.3, x + 0.3, z - 0.3, z + 0.3, 0, 1.2); });
  col(-14.3, -13.7, 4.9, 5.5, 0, 1.3);

  /* ---------- wash lights on the boundary wall behind the hedge and the facade up-lights ---------- */
    [-6.0, 3.0, 8.0].forEach(x => lightPool(x, F + 0.0, 14.1, 1.3, 0xffd2a0, 0.1));

  void T; void nightFns; void anim;
  return { trees };
}
