/* ==========================================================================
   coffeeshop.js — "The Daily Cup", built from the supplied reference pictures (exterior front / side / upper / back,
   interior front / left / right / back / plan).

   LOCAL FRAME (before placement): front (the street / car park side) is +Z, +X is the right seen from the front,
   y = 0 is the ground of the flat site pad. The group is rotated by COFFEE.rot, so in the world the front door faces
   WEST (-X), toward the road. local (lx, lz) -> world: x = COFFEE.x - lz, z = COFFEE.z + lx   (see layout.js)

   What is in it
     exterior : cream brick, black awning, central tower with the big script sign, 4 big windows, open double door,
                lanterns, flower planters, chalk A-frame, patio with umbrellas + string lights, covered pergola on the
                left with tables, conifer planters, side wall sign, rear service doors, rooftop AC units, fenced dumpster,
                a car park with painted stalls and parked cars, lamp posts and a monument sign at the road entrance
     interior : oak floor, wood-beam ceiling, dark-green back wall with three menu boards (coffee / arch logo / tea),
                counter with pastry case, espresso machines and register, pendant lamps, green banquette with round tables,
                brown leather banquette under shelves with plants + coffee bags + neon sign, communal high table with
                stools, brick wall with the cup decal, restrooms, framed photos, plants everywhere
   Public API:  const shop = createCoffeeShop({ scene, terrainH });
     shop.colliders   world AABBs [{x0,x1,z0,z1}]        shop.floorAt(x,z)  floor height (building / patio) or null
     shop.setNight(n) 0..1 lamps, string lights, neon, window glow     shop.spawn  where "go to the coffee shop" puts you
   ========================================================================== */
/* global THREE */
import { COFFEE, COFFEE_Y } from './layout.js';
import { patchTreeMaterial } from './trees.js';
import { mulberry32, TAU } from './config.js';
import * as X from './coffeetex.js';

const HW = COFFEE.hw, HD = COFFEE.hd;            // outer half width / half depth of the building
const WO = 0.2, WI = 0.1, WT = WO + WI;          // outer brick layer, inner plaster layer
const IW = HW - WT, ID = HD - WT;                // inner half sizes
const FI = 0.15, FP = 0.08, H = 4.4, PAR = 5.0;  // interior floor, patio level, ceiling height, parapet top

/* ============================ materials ============================ */
const fog = m => patchTreeMaterial(m, {});
function std(o = {}, map = null, tile = 1) {
  const m = new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.85, metalness: 0 }, o));
  if (map) m.map = map; m.userData.tile = tile; return fog(m);
}
const T = {
  brick: X.brickTexture(), plaster: X.plasterTexture(), plasterW: X.plasterTexture(5, [238, 232, 220]), floor: X.floorTexture(), ceil: X.ceilingTexture(),
  concrete: X.concreteTexture(), leather: X.leatherTexture(), fabric: X.fabricTexture(), seam: X.standingSeamTexture()
};
const M = {
  brick: std({ roughness: 0.95 }, T.brick, 1.5), plaster: std({ roughness: 0.95 }, T.plaster, 1.2), plasterW: std({ roughness: 0.95 }, T.plasterW, 1.2),
  green: std({ color: 0x2e5a3c, roughness: 0.9 }), floor: std({ roughness: 0.5 }, T.floor, 2.0), ceil: std({ roughness: 0.8 }, T.ceil, 1.0),
  concrete: std({ roughness: 0.95 }, T.concrete, 3.0), coping: std({ color: 0xcfcbc2, roughness: 0.9 }), roofTop: std({ color: 0x55575a, roughness: 0.95 }),
  beam: std({ color: 0x4a3322, roughness: 0.7 }), frame: std({ color: 0x17191b, roughness: 0.45, metalness: 0.4 }), dark: std({ color: 0x232628, roughness: 0.55 }),
  awning: std({ roughness: 0.5, metalness: 0.35 }, T.seam, 1.2), wood: std({ color: 0x8a5a36, roughness: 0.6 }), woodD: std({ color: 0x4d3322, roughness: 0.65 }),
  woodL: std({ color: 0xb98a5a, roughness: 0.55 }), slat: std({ color: 0x252a2c, roughness: 0.6 }), steel: std({ color: 0xb4b8bc, roughness: 0.3, metalness: 0.85 }),
  leather: std({ roughness: 0.55 }, T.leather, 1.0), fabric: std({ roughness: 0.95 }, T.fabric, 1.0), pillow: std({ color: 0xc9c2b2, roughness: 0.95 }),
  pillowG: std({ color: 0x2f4d33, roughness: 0.95 }), white: std({ color: 0xe9e6dd, roughness: 0.4 }), black: std({ color: 0x0f1011, roughness: 0.35 }),
  pot: std({ color: 0x8a5438, roughness: 0.8 }), potW: std({ color: 0xd9d4c8, roughness: 0.7 }), leaf: std({ color: 0x2d5a2b, roughness: 0.9 }), leaf2: std({ color: 0x3e6e30, roughness: 0.9 }),
  conifer: std({ color: 0x244a2c, roughness: 0.95 }), conifer2: std({ color: 0x2c5a34, roughness: 0.95 }),
  flowerW: std({ color: 0xf1efe6, roughness: 0.9 }), flowerP: std({ color: 0xe8b9c9, roughness: 0.9 }),
  umbrella: std({ color: 0xece3cf, roughness: 0.85, side: THREE.DoubleSide }), rattan: std({ color: 0x6b4a2c, roughness: 0.9 }),
  pastry1: std({ color: 0xc98a45, roughness: 0.8 }), pastry2: std({ color: 0xe3b66b, roughness: 0.8 }), pastry3: std({ color: 0x8a4b2a, roughness: 0.8 }),
  bottleA: std({ color: 0x8b4a1c, roughness: 0.25 }), bottleB: std({ color: 0xd8c690, roughness: 0.25 }), bottleC: std({ color: 0x2a5d4a, roughness: 0.25 }),
  bag1: std({ color: 0x2f5e45, roughness: 0.8 }), bag2: std({ color: 0xe8e0cd, roughness: 0.8 }), bag3: std({ color: 0x3a3a3a, roughness: 0.8 }), bag4: std({ color: 0x8a5a36, roughness: 0.8 }),
  dumpster: std({ color: 0x2d5a3a, roughness: 0.6, metalness: 0.2 }), fence: std({ color: 0x70492b, roughness: 0.8 }), steelDoor: std({ color: 0x8b9094, roughness: 0.5, metalness: 0.5 }),
  carWhite: std({ color: 0xe8e8e4, roughness: 0.3, metalness: 0.4 }), carRed: std({ color: 0x8b1d1d, roughness: 0.3, metalness: 0.4 }), carBlue: std({ color: 0x1d2c52, roughness: 0.3, metalness: 0.4 }),
  carGlass: std({ color: 0x141a1e, roughness: 0.1, metalness: 0.6 }), tyre: std({ color: 0x151515, roughness: 0.9 }),
  glass: std({ color: 0xa5bcc4, roughness: 0.05, metalness: 0.1, transparent: true, opacity: 0.2, depthWrite: false }),
  case: std({ color: 0xcfe0e6, roughness: 0.05, transparent: true, opacity: 0.22, depthWrite: false }),
  bulb: new THREE.MeshStandardMaterial({ color: 0x2a2418, emissive: 0xffc070, emissiveIntensity: 0.1, roughness: 0.4 }),
  lanternGlass: new THREE.MeshStandardMaterial({ color: 0x3a2e1c, emissive: 0xffb866, emissiveIntensity: 0.1, roughness: 0.3 })
};
fog(M.bulb); fog(M.lanternGlass);
/* a faint warm lift in daylight (as on the house) so shaded walls / the interior don't go sky-blue */
const WARM = ['brick', 'plaster', 'plasterW', 'green', 'floor', 'ceil', 'concrete', 'coping', 'beam', 'wood', 'woodD', 'woodL', 'slat', 'leather', 'fabric', 'pillow', 'pillowG', 'white', 'pot', 'potW', 'leaf', 'leaf2', 'conifer', 'conifer2', 'flowerW', 'flowerP', 'umbrella', 'rattan', 'fence', 'dumpster', 'steelDoor', 'roofTop', 'dark', 'frame', 'awning', 'bag1', 'bag2', 'bag3', 'bag4'].map(k => M[k]);
WARM.forEach(m => m.emissive.set(0x6b5a45));
WARM.forEach(m => { m.userData.lift = 0.14; });
['brick', 'plaster', 'plasterW', 'concrete', 'floor', 'ceil', 'coping', 'white', 'umbrella', 'pillow', 'woodL', 'flowerW', 'flowerP'].forEach(k => { M[k].userData.lift = 0.5; });
M.green.userData.lift = 0.2;

/* ============================ geometry batching ============================ */
class Mesher {
  constructor() { this.b = new Map(); }
  bucket(m) { let k = this.b.get(m); if (!k) { k = { pos: [], nor: [], uv: [] }; this.b.set(m, k); } return k; }
  tri(k, a, b, c, n, ua, ub, uc) { k.pos.push(...a, ...b, ...c); k.nor.push(...n, ...n, ...n); k.uv.push(...ua, ...ub, ...uc); }
  /* axis-aligned box; `m` is a material or { def, px, nx, py, ny, pz, nz } (null = skip face). UVs are world aligned, in metres / tile. */
  box(x0, x1, y0, y1, z0, z1, m) {
    if (x1 < x0) [x0, x1] = [x1, x0]; if (y1 < y0) [y0, y1] = [y1, y0]; if (z1 < z0) [z0, z1] = [z1, z0];
    const mm = f => (m instanceof THREE.Material) ? m : (f in m ? m[f] : m.def);
    const faces = [
      ['px', [1, 0, 0], [[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], p => [-p[2], p[1]]],
      ['nx', [-1, 0, 0], [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], p => [p[2], p[1]]],
      ['py', [0, 1, 0], [[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], p => [p[0], -p[2]]],
      ['ny', [0, -1, 0], [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], p => [p[0], p[2]]],
      ['pz', [0, 0, 1], [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], p => [p[0], p[1]]],
      ['nz', [0, 0, -1], [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], p => [-p[0], p[1]]]
    ];
    for (const [f, n, q, uvf] of faces) {
      const mat = mm(f); if (!mat) continue;
      const tile = (mat.userData && mat.userData.tile) || 1, k = this.bucket(mat), u = q.map(p => uvf(p).map(v => v / tile));
      this.tri(k, q[0], q[1], q[2], n, u[0], u[1], u[2]); this.tri(k, q[0], q[2], q[3], n, u[0], u[2], u[3]);
    }
  }
  geo(g, m, matrix) {
    g = g.index ? g.toNonIndexed() : g.clone(); if (matrix) g.applyMatrix4(matrix);
    const k = this.bucket(m); k.pos.push(...g.attributes.position.array); k.nor.push(...g.attributes.normal.array);
    k.uv.push(...(g.attributes.uv ? g.attributes.uv.array : new Float32Array(g.attributes.position.count * 2)));
  }
  build(parent, noShadow = []) {
    this.b.forEach((k, m) => {
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(k.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(k.nor, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(k.uv, 2));
      const mesh = new THREE.Mesh(g, m), clear = m === M.glass || m === M.case;
      mesh.castShadow = !(clear || m === M.bulb || m === M.lanternGlass || noShadow.includes(m)); mesh.receiveShadow = !clear && m !== M.bulb && m !== M.lanternGlass;
      if (clear) mesh.renderOrder = 3;
      parent.add(mesh);
    });
  }
}
const TMP = new THREE.Matrix4(), TMP2 = new THREE.Matrix4(), EUL = new THREE.Euler();
/* a little coordinate frame for rotated furniture: everything is given in the object's own x/z, then yawed by ry and moved to (px, pz) */
function frame(S, px, pz, ry = 0, y0 = 0) {
  const place = (lx, ly, lz, rot) => {
    TMP.makeTranslation(px, y0, pz).multiply(TMP2.makeRotationY(ry)).multiply(TMP2.makeTranslation(lx, ly, lz));
    if (rot) TMP.multiply(TMP2.makeRotationFromEuler(EUL.set(rot[0] || 0, rot[1] || 0, rot[2] || 0)));
    return TMP.clone();
  };
  return {
    box: (mat, lx, ly, lz, w, h, d, rot) => S.geo(new THREE.BoxGeometry(w, h, d), mat, place(lx, ly, lz, rot)),
    cyl: (mat, lx, ly, lz, r0, r1, h, seg = 10, rot) => S.geo(new THREE.CylinderGeometry(r0, r1, h, seg), mat, place(lx, ly, lz, rot)),
    sph: (mat, lx, ly, lz, r, det = 1, sc) => { const m = place(lx, ly, lz); if (sc) m.scale(new THREE.Vector3(sc[0], sc[1], sc[2])); S.geo(new THREE.IcosahedronGeometry(r, det), mat, m); }
  };
}

/* ============================ the build ============================ */
export function createCoffeeShop({ scene, terrainH }) {
  const group = new THREE.Group(); group.name = 'coffeeshop';
  group.position.set(COFFEE.x, COFFEE_Y, COFFEE.z); group.rotation.y = COFFEE.rot; scene.add(group);
  const S = new Mesher(), colL = [], rng = mulberry32(2026);
  const B = (x0, x1, y0, y1, z0, z1, m) => S.box(x0, x1, y0, y1, z0, z1, m);
  const col = (lx0, lx1, lz0, lz1) => colL.push({ x0: Math.min(lx0, lx1), x1: Math.max(lx0, lx1), z0: Math.min(lz0, lz1), z1: Math.max(lz0, lz1) });
  const colC = (cx, cz, hx, hz) => col(cx - hx, cx + hx, cz - hz, cz + hz);
  const planes = new THREE.Group(); group.add(planes);                 // textured sign planes (not merged)
  const lights = [], glow = [];

  /* a textured, optionally alpha-cut / emissive plane (signs, menus, photos, decals) */
  function sign(map, w, h, x, y, z, ry = 0, o = {}) {
    const mat = o.basic ? new THREE.MeshBasicMaterial({ map, transparent: true, depthWrite: false, side: THREE.DoubleSide }) : new THREE.MeshStandardMaterial({ map, roughness: o.rough || 0.8, alphaTest: o.alpha ? 0.5 : 0, transparent: !!o.transparent, side: o.double ? THREE.DoubleSide : THREE.FrontSide, polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 });
    if (o.glow) { mat.emissive.set(0xffffff); mat.emissiveMap = map; glow.push(mat); }
    fog(mat); const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), mat);
    m.position.set(x, y, z); m.rotation.set(o.rx || 0, ry, 0); m.rotation.order = 'YXZ'; m.castShadow = false; m.receiveShadow = false; if (o.basic) m.renderOrder = 4; planes.add(m); return m;
  }

  /* ---------- wall with openings (windows / door) ---------- */
  /* axis 'x': wall runs along x, thickness along z in [c0,c1];  axis 'z': runs along z, thickness along x */
  function wallLayer(mat, axis, c0, c1, a0, a1, y0, y1, ops = []) {
    const put = (u0, u1, v0, v1) => { if (u1 - u0 < 1e-4 || v1 - v0 < 1e-4) return; axis === 'x' ? B(u0, u1, v0, v1, c0, c1, mat) : B(c0, c1, v0, v1, u0, u1, mat); };
    let cur = a0; ops = ops.slice().sort((p, q) => p.a0 - q.a0);
    for (const o of ops) { put(cur, o.a0, y0, y1); put(o.a0, o.a1, y0, o.y0); put(o.a0, o.a1, o.y1, y1); cur = o.a1; }
    put(cur, a1, y0, y1);
  }
  /* black window unit with mullions and a glass pane, centred in the wall thickness */
  function windowUnit(axis, fixed, a0, a1, y0, y1, nx = 2, transomAt = 0.72) {
    const FT = 0.07, D = 0.2, mid = fixed - WT / 2 * Math.sign(fixed);
    const box = (u0, u1, v0, v1) => axis === 'x' ? B(u0, u1, v0, v1, mid - D / 2, mid + D / 2, M.frame) : B(mid - D / 2, mid + D / 2, v0, v1, u0, u1, M.frame);
    box(a0, a1, y0, y0 + FT); box(a0, a1, y1 - FT, y1); box(a0, a0 + FT, y0, y1); box(a1 - FT, a1, y0, y1);
    for (let i = 1; i < nx; i++) { const u = a0 + (a1 - a0) * i / nx; box(u - FT / 2, u + FT / 2, y0, y1); }
    const vt = y0 + (y1 - y0) * transomAt; box(a0, a1, vt - FT / 2, vt + FT / 2);
    axis === 'x' ? B(a0, a1, y0, y1, mid - 0.01, mid + 0.01, M.glass) : B(mid - 0.01, mid + 0.01, y0, y1, a0, a1, M.glass);
  }

  /* ================= ground, slabs, floor ================= */
  B(-HW, HW, -0.5, FI, -HD, HD, { def: M.concrete, py: M.floor });
  B(-14.5, 14.5, -0.4, FP, HD, 12.5, M.concrete);                       // front patio / pavement
  B(-14.5, -HW, -0.4, FP, -3.0, HD, M.concrete);                        // left wing under the pergola
  B(-14.8, 14.8, -0.4, 0.14, 12.5, 12.78, M.concrete);                  // kerb between the patio and the car park
  B(-14.8, -14.5, -0.4, 0.14, -3.0, 12.5, M.concrete); B(14.5, 14.8, -0.4, 0.14, HD, 12.5, M.concrete);
  B(-HW - 0.1, HW + 0.1, -0.5, 0.45, HD, HD + 0.1, M.concrete); B(-HW - 0.1, HW + 0.1, -0.5, 0.45, -HD - 0.1, -HD, M.concrete);   // plinth ring
  B(HW, HW + 0.1, -0.5, 0.45, -HD, HD, M.concrete); B(-HW - 0.1, -HW, -0.5, 0.45, -HD, HD, M.concrete);

  /* ================= walls ================= */
  const WIN = { y0: 0.72, y1: 3.25 };
  const frontOps = [[-6.8, -4.3], [-3.9, -1.7], [1.7, 3.9], [4.3, 6.8]].map(([a0, a1]) => ({ a0, a1, y0: WIN.y0, y1: WIN.y1 })).concat([{ a0: -1.15, a1: 1.15, y0: 0, y1: 2.75 }]);
  const rightOps = [[-0.2, 2.1], [2.7, 5.0]].map(([a0, a1]) => ({ a0, a1, y0: WIN.y0, y1: WIN.y1 }));
  const leftOps = [{ a0: -4.6, a1: -2.8, y0: 1.1, y1: 3.0 }];
  /* outer brick layers */
  wallLayer(M.brick, 'x', HD - WO, HD, -HW, HW, 0, H, frontOps);
  wallLayer(M.brick, 'x', -HD, -HD + WO, -HW, HW, 0, H);
  wallLayer(M.brick, 'z', HW - WO, HW, -HD, HD, 0, H, rightOps);
  wallLayer(M.brick, 'z', -HW, -HW + WO, -HD, HD, 0, H, leftOps);
  /* inner layers: plaster, dark green behind the counter, brick accent wall on the right */
  wallLayer(M.plaster, 'x', HD - WT, HD - WO, -HW, HW, FI, H, frontOps);
  wallLayer(M.green, 'x', -HD + WO, -HD + WT, -HW, 4.6, FI, H);
  wallLayer(M.plaster, 'x', -HD + WO, -HD + WT, 4.6, HW, FI, H);
  wallLayer(M.brick, 'z', HW - WT, HW - WO, -HD, -0.4, FI, H);
  wallLayer(M.plaster, 'z', HW - WT, HW - WO, -0.4, HD, FI, H, rightOps);
  wallLayer(M.plaster, 'z', -HW + WO, -HW + WT, -HD, HD, FI, H, leftOps);
  /* windows */
  frontOps.filter(o => o.y0 > 0).forEach(o => windowUnit('x', HD, o.a0, o.a1, o.y0, o.y1, 2));
  rightOps.forEach(o => windowUnit('z', HW, o.a0, o.a1, o.y0, o.y1, 2));
  leftOps.forEach(o => windowUnit('z', -HW, o.a0, o.a1, o.y0, o.y1, 2, 0.5));
  /* door frame + open double door + lintel */
  { const D = 0.3, z0 = HD - D, z1 = HD; B(-1.25, -1.15, 0, 2.85, z0, z1, M.frame); B(1.15, 1.25, 0, 2.85, z0, z1, M.frame); B(-1.25, 1.25, 2.75, 2.85, z0, z1, M.frame);
    for (const s of [-1, 1]) {                                                // leaves swung open inward, lying against the inner wall
      const x = s * 1.32, z = HD - 0.45;
      B(x - 0.03, x + 0.03, 0.05, 2.7, z - 0.55, z + 0.55, M.frame);
      B(x - 0.02, x + 0.02, 0.35, 2.55, z - 0.45, z + 0.45, M.glass);
      B(x - 0.04, x + 0.04, 0.05, 0.3, z - 0.55, z + 0.55, M.frame);
    }
  }
  /* wall colliders (door gap at the front) */
  col(-HW, -1.15, ID, HD); col(1.15, HW, ID, HD); col(-HW, HW, -HD, -ID); col(-HW, -IW, -HD, HD); col(IW, HW, -HD, HD);

  /* ================= roof, parapet, ceiling, beams, tower ================= */
  B(-HW, HW, H, H + 0.22, -HD, HD, { def: M.concrete, ny: M.ceil, py: M.roofTop });
  for (const z of [-4.5, -2.5, -0.5, 1.5, 3.5]) B(-IW, IW, H - 0.3, H, z - 0.09, z + 0.09, M.beam);
  B(-HW, HW, H + 0.22, PAR, HD - WO, HD, M.brick); B(-HW, HW, H + 0.22, PAR, -HD, -HD + WO, M.brick); B(HW - WO, HW, H + 0.22, PAR, -HD, HD, M.brick); B(-HW, -HW + WO, H + 0.22, PAR, -HD, HD, M.brick);
  B(-HW - 0.05, HW + 0.05, PAR, PAR + 0.07, HD - 0.3, HD + 0.05, M.coping); B(-HW - 0.05, HW + 0.05, PAR, PAR + 0.07, -HD - 0.05, -HD + 0.3, M.coping); B(HW - 0.3, HW + 0.05, PAR, PAR + 0.07, -HD, HD, M.coping); B(-HW - 0.05, -HW + 0.3, PAR, PAR + 0.07, -HD, HD, M.coping);
  /* tower with the big sign */
  B(-3.4, 3.4, PAR, 7.25, HD - 0.9, HD, M.brick); B(-3.5, 3.5, 7.25, 7.34, HD - 1.0, HD + 0.1, M.coping);
  B(-3.4, -3.3, PAR, 7.25, HD - 0.9, HD + 0.05, M.coping); B(3.3, 3.4, PAR, 7.25, HD - 0.9, HD + 0.05, M.coping);
  sign(X.towerSignTexture(), 6.5, 2.17, 0, 6.12, HD + 0.02, 0, { glow: true });
  for (const x of [-2.1, 0, 2.1]) {                                           // three black barn lights over the sign
    const f = frame(S, x, HD + 0.55); f.cyl(M.frame, 0, 7.3, 0, 0.1, 0.27, 0.2, 14); f.box(M.frame, 0, 7.36, -0.28, 0.05, 0.05, 0.6); f.sph(M.bulb, 0, 7.2, 0, 0.06, 1);
  }
  /* roof units */
  [[-5.4, 0.2, 1.7, 1.2], [-2.2, 0.8, 1.5, 1.2], [3.0, -0.6, 1.9, 1.3], [5.9, 1.3, 1.4, 1.1], [0.2, -3.0, 1.2, 0.9]].forEach(([x, z, w, d], i) => {
    const f = frame(S, x, z, i * 0.5), hgt = 0.9 + (i % 2) * 0.2; f.box(M.steelDoor, 0, H + 0.22 + 0.2 + hgt / 2, 0, w, hgt, d); f.box(M.dark, 0, H + 0.22 + 0.1, 0, w + 0.1, 0.2, d + 0.1);
    f.cyl(M.black, 0, H + 0.22 + 0.2 + hgt + 0.01, 0, Math.min(w, d) * 0.4, Math.min(w, d) * 0.4, 0.03, 16);
  });
  { const f = frame(S, 6.4, -3.6); for (let i = 0; i < 3; i++) f.cyl(M.steel, i * 0.5, H + 0.22 + 0.5, 0, 0.1, 0.1, 1.0, 8); }

  /* ================= front awning, lanterns, planters, door mat, A-frame ================= */
  { const L = Math.hypot(1.9, 0.5), th = Math.atan2(0.5, 1.9);
    S.geo(new THREE.BoxGeometry(15.4, 0.1, L), M.awning, TMP.makeTranslation(0, 3.7, HD + 0.95).multiply(TMP2.makeRotationX(th)));
    B(-7.7, 7.7, 3.28, 3.58, HD + 1.86, HD + 1.94, M.frame);
    for (const s of [-1, 1]) { S.geo(new THREE.BoxGeometry(0.1, 0.42, L), M.frame, TMP.makeTranslation(s * 7.65, 3.6, HD + 0.95).multiply(TMP2.makeRotationX(th))); }
  }
  for (const x of [-1.85, 1.85]) {                                            // lanterns beside the door
    const f = frame(S, x, HD + 0.14); f.box(M.frame, 0, 2.47, 0.03, 0.22, 0.05, 0.22); f.box(M.lanternGlass, 0, 2.3, 0.03, 0.15, 0.28, 0.15); f.box(M.frame, 0, 2.12, 0.03, 0.2, 0.05, 0.2); for (const sx of [-1, 1]) for (const sz of [-1, 1]) f.box(M.frame, sx * 0.085, 2.3, 0.03 + sz * 0.085, 0.02, 0.3, 0.02); f.box(M.frame, 0, 2.3, -0.06, 0.06, 0.06, 0.1);
  }
  const planter = (px, pz, w, flowers = 'white') => {
    const f = frame(S, px, pz); f.box(M.woodD, 0, 0.32 + FP, 0, w, 0.64, 0.7); f.box(M.frame, 0, FP + 0.64, 0, w + 0.06, 0.05, 0.76);
    const fm = flowers === 'white' ? M.flowerW : M.flowerP, fm2 = flowers === 'white' ? M.flowerP : M.flowerW, r = mulberry32((px * 31 + pz * 17) | 0);
    for (let i = 0; i < 7; i++) f.sph(M.leaf, (r() - 0.5) * (w - 0.3), FP + 0.85 + r() * 0.12, (r() - 0.5) * 0.35, 0.28 + r() * 0.12, 1);
    for (let i = 0; i < 6; i++) f.sph(i % 3 ? fm : fm2, (r() - 0.5) * (w - 0.35), FP + 1.05 + r() * 0.2, (r() - 0.5) * 0.35, 0.2 + r() * 0.07, 1);
    colC(px, pz, w / 2 + 0.05, 0.4);
  };
  [-5.55, -2.75, 2.75, 5.55].forEach((x, i) => planter(x, HD + 0.55, 1.7, i % 2 ? 'white' : 'pink'));
  { const f = frame(S, 0, 6.65); f.box(M.dark, 0, FP + 0.015, 0, 1.5, 0.03, 0.9);                                              // door mat
    sign(X.plaqueTexture('The Daily Cup'), 1.4, 0.7, 0, FP + 0.034, 6.65, 0, { rx: -Math.PI / 2 }); }
  { /* A-frame chalk sign */
    const px = -3.9, pz = 8.2, ry = 0.35, f = frame(S, px, pz, ry);
    f.box(M.woodD, 0, FP + 0.46, 0.17, 0.66, 0.92, 0.04, [-0.19, 0, 0]); f.box(M.woodD, 0, FP + 0.46, -0.17, 0.66, 0.92, 0.04, [0.19, 0, 0]); f.box(M.woodD, 0, FP + 0.95, 0, 0.7, 0.06, 0.08);
    sign(X.aFrameTexture(), 0.56, 0.7, px + Math.sin(ry) * 0.215 + 0, FP + 0.47, pz + Math.cos(ry) * 0.215, ry, { rx: -0.19 });
    colC(px, pz, 0.4, 0.4);
  }

  /* ================= patio: umbrellas, bistro sets ================= */
  const chairOutdoor = (px, pz, ry) => { const f = frame(S, px, pz, ry, FP); f.box(M.rattan, 0, 0.46, 0, 0.44, 0.05, 0.44); f.box(M.rattan, 0, 0.78, -0.2, 0.44, 0.58, 0.04, [-0.1, 0, 0]); for (const sx of [-1, 1]) for (const sz of [-1, 1]) f.box(M.black, sx * 0.19, 0.22, sz * 0.19, 0.03, 0.44, 0.03); };
  const bistro = (px, pz, umb, nCh = 3, r0 = 0) => {
    const f = frame(S, px, pz, 0, FP); f.cyl(M.black, 0, 0.72, 0, 0.42, 0.42, 0.04, 20); f.cyl(M.black, 0, 0.36, 0, 0.03, 0.03, 0.7, 8); f.cyl(M.black, 0, 0.02, 0, 0.26, 0.26, 0.04, 14);
    for (let i = 0; i < nCh; i++) { const a = r0 + i * TAU / nCh; chairOutdoor(px + Math.sin(a) * 0.78, pz + Math.cos(a) * 0.78, a + Math.PI); }
    colC(px, pz, 0.85, 0.85);
    if (umb) { f.cyl(M.frame, 0.0, 1.35, -0.0, 0.025, 0.025, 2.5, 8); f.cyl(M.umbrella, 0, 2.55, 0, 0.04, 1.45, 0.42, 14); f.cyl(M.frame, 0, 2.8, 0, 0.02, 0.02, 0.12, 6); }
  };
  bistro(-5.2, 9.6, true, 3, 0.4); bistro(5.2, 9.6, true, 3, 2.4); bistro(9.8, 7.3, true, 3, 1.0); bistro(-1.0 - 7.0, 11.1, false, 2, 0.2);
  { const f = frame(S, 11.8, 10.4, 0, FP); f.cyl(M.black, 0, 0.72, 0, 0.42, 0.42, 0.04, 20); f.cyl(M.black, 0, 0.36, 0, 0.03, 0.03, 0.7, 8); f.cyl(M.frame, 0, 1.35, 0, 0.025, 0.025, 2.5, 8); f.cyl(M.umbrella, 0, 2.55, 0, 0.04, 1.45, 0.42, 14); chairOutdoor(11.8 + 0.78, 10.4, -Math.PI / 2 - 0.0); chairOutdoor(11.8 - 0.78, 10.4, Math.PI / 2); colC(11.8, 10.4, 0.85, 0.85); }
  { /* bench + planter on the right of the patio */ const f = frame(S, 12.7, 6.6, 0, FP); f.box(M.woodL, 0, 0.45, 0, 0.5, 0.06, 1.7); f.box(M.woodL, 0.2, 0.8, 0, 0.06, 0.6, 1.7, [0, 0, -0.15]); for (const z of [-0.75, 0.75]) f.box(M.black, 0, 0.22, z, 0.44, 0.44, 0.05); colC(12.7, 6.6, 0.4, 0.95); }

  /* ================= pergola (left) with string lights ================= */
  { const x0 = -14.1, x1 = -HW, z0 = -2.6, z1 = 9.0, top = 3.15;
    for (const z of [z0, 3.2, z1]) { const f = frame(S, x0, z, 0, FP); f.box(M.woodD, 0, top / 2, 0, 0.22, top, 0.22); colC(x0, z, 0.14, 0.14); }
    for (const z of [z0, 3.2, z1]) B(x0 - 0.2, x1, FP + top, FP + top + 0.2, z - 0.12, z + 0.12, M.woodD);
    for (let z = z0; z <= z1; z += 0.5) B(x0 - 0.3, x1, FP + top + 0.2, FP + top + 0.28, z - 0.05, z + 0.05, M.woodD);
    bistro(-11.4, 0.7, false, 3, 0.8); bistro(-11.4, 6.0, false, 3, 2.2);
  }
  /* string lights: bulbs on a sagging cable between poles / posts */
  function stringLights(ax, ay, az, bx, by, bz, sag = 0.4, spacing = 0.55) {
    const len = Math.hypot(bx - ax, bz - az), n = Math.max(2, Math.round(len / spacing)); let px = ax, py = ay, pz = az;
    for (let i = 1; i <= n; i++) {
      const t = i / n, x = ax + (bx - ax) * t, z = az + (bz - az) * t, y = ay + (by - ay) * t - sag * 4 * t * (1 - t);
      const dx = x - px, dy = y - py, dz = z - pz, l = Math.hypot(dx, dy, dz);
      S.geo(new THREE.CylinderGeometry(0.008, 0.008, l, 4), M.black, new THREE.Matrix4().compose(new THREE.Vector3((x + px) / 2, (y + py) / 2, (z + pz) / 2), new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), new THREE.Vector3(dx, dy, dz).normalize()), new THREE.Vector3(1, 1, 1)));
      S.geo(new THREE.IcosahedronGeometry(0.05, 0), M.bulb, TMP.makeTranslation(x, y - 0.07, z)); px = x; py = y; pz = z;
    }
  }
  { const top = FP + 3.15;
    stringLights(-14.1, top - 0.1, -2.6, -8.3, top - 0.1, -2.6 + 0.0, 0.0); stringLights(-14.1, top - 0.1, 3.2, -8.3, top - 0.1, 3.2, 0.25); stringLights(-14.1, top - 0.1, 9.0, -8.3, top - 0.1, 9.0, 0.25);
    stringLights(-12.2, top - 0.15, -2.6, -12.2, top - 0.15, 9.0, 0.35, 0.6); stringLights(-10.2, top - 0.15, -2.6, -10.2, top - 0.15, 9.0, 0.35, 0.6);
  }
  /* poles along the front of the patio + strings across to the awning */
  [-13.8, -7, 7, 13.8].forEach(x => { const f = frame(S, x, 12.1, 0, 0); f.cyl(M.woodD, 0, 1.5, 0, 0.07, 0.09, 3.0, 8); colC(x, 12.1, 0.12, 0.12); });
  for (let i = 0; i < 3; i++) { const xa = [-13.8, -7, 7][i], xb = [-7, 7, 13.8][i]; stringLights(xa, 3.0, 12.1, xb, 3.0, 12.1, i === 1 ? 0.8 : 0.45); }   // the middle stays pole-free so the way to the door is open
  stringLights(-7, 3.0, 12.1, -7.2, 3.35, HD + 1.9, 0.3); stringLights(7, 3.0, 12.1, 7.2, 3.35, HD + 1.9, 0.3);

  /* ================= conifer / flower planters along the kerb ================= */
  const conifer = (px, pz) => {
    const f = frame(S, px, pz, 0, FP); f.box(M.woodD, 0, 0.4, 0, 1.1, 0.8, 0.9);
    f.cyl(M.conifer, 0, 1.55, 0, 0.05, 0.55, 1.5, 9); f.cyl(M.conifer2, 0, 2.3, 0, 0.04, 0.45, 1.3, 9); f.cyl(M.conifer, 0, 2.95, 0, 0.02, 0.32, 1.0, 9);
    colC(px, pz, 0.58, 0.5);
  };
  [-13.2, -6.6, 6.6, 13.2].forEach(x => conifer(x, 12.0)); [-9.9, 9.9].forEach(x => planter(x, 12.0, 1.7, 'pink'));

  /* ================= side (right) wall sign + lamps ================= */
  sign(X.wallSignTexture(), 1.9, 2.375, HW + 0.02, 2.55, -3.55, Math.PI / 2, { glow: true });
  for (let i = 0; i < 3; i++) { const z = [-4.9, -2.2, -0.6 + 0.0][i]; if (i === 2) continue; const f = frame(S, HW + 0.02, z); f.cyl(M.frame, 0.2, 3.4, 0, 0.02, 0.02, 0.2, 6); f.box(M.frame, 0.5, 3.3, 0, 0.5, 0.04, 0.04); f.cyl(M.frame, 0.7, 3.2, 0, 0.1, 0.22, 0.2, 12); f.sph(M.bulb, 0.7, 3.1, 0, 0.06, 1); }
  for (const z of [1.0, 3.9]) { const f = frame(S, HW + 0.02, z); f.box(M.frame, 0.45, 3.5, 0, 0.9, 0.04, 0.04); f.cyl(M.frame, 0.85, 3.4, 0, 0.1, 0.22, 0.2, 12); f.sph(M.bulb, 0.85, 3.3, 0, 0.06, 1); }

  /* ================= rear: service doors, utility bits, fenced dumpster, AC ================= */
  for (const x of [-5.0, 2.0]) {
    B(x - 0.55, x + 0.55, 0, 2.25, -HD - 0.04, -HD, M.steelDoor); B(x - 0.6, x + 0.6, 2.25, 2.35, -HD - 0.07, -HD, M.frame); B(x - 0.6, x - 0.55, 0, 2.25, -HD - 0.07, -HD, M.frame); B(x + 0.55, x + 0.6, 0, 2.25, -HD - 0.07, -HD, M.frame);
    B(x + 0.4, x + 0.46, 1.0, 1.1, -HD - 0.1, -HD - 0.04, M.steel);
    const f = frame(S, x, -HD - 0.04, Math.PI); f.box(M.frame, 0, 2.75, -0.15, 0.2, 0.2, 0.3); f.sph(M.bulb, 0, 2.65, -0.2, 0.06, 1);
  }
  B(-3.4, -2.8, 0.9, 1.9, -HD - 0.12, -HD, M.steelDoor); B(-3.3, -3.0, 0.0, 0.9, -HD - 0.05, -HD, M.frame);
  B(-1.6, -1.52, 0, 4.2, -HD - 0.1, -HD - 0.02, M.steel);
  for (const [x, z] of [[-6.9, -7.0], [-5.4, -7.0]]) { const f = frame(S, x, z); f.box(M.steelDoor, 0, 0.55, 0, 1.0, 1.1, 0.9); f.cyl(M.black, 0, 1.12, 0, 0.36, 0.36, 0.04, 14); colC(x, z, 0.55, 0.5); }
  B(-4.2, -3.9, 0.3, 0.9, -HD - 0.9, -HD - 0.6, M.dark);
  { /* dumpster enclosure */
    const x0 = 3.0, x1 = 8.2, z0 = -HD - 0.2, z1 = -9.4;
    const slats = (xa, xb, za, zb) => { const L = Math.hypot(xb - xa, zb - za), n = Math.round(L / 0.16), ang = Math.atan2(xb - xa, zb - za); for (let i = 0; i < n; i++) { const t = (i + 0.5) / n, f = frame(S, xa + (xb - xa) * t, za + (zb - za) * t, ang); f.box(M.fence, 0, 0.95, 0, 0.14, 1.9, 0.05); } };
    slats(x0, x1, z1, z1); slats(x0, x0, z0, z1); slats(x1, x1, z0, z1);
    for (const [x, z] of [[x0, z1], [x1, z1], [x0, z0], [x1, z0], [(x0 + x1) / 2, z1]]) { const f = frame(S, x, z); f.box(M.woodD, 0, 1.0, 0, 0.2, 2.0, 0.2); }
    B(x0, x1, 1.8, 1.9, z1 - 0.04, z1 + 0.04, M.woodD);
    colC((x0 + x1) / 2, z1, (x1 - x0) / 2, 0.15); colC(x0, (z0 + z1) / 2, 0.15, Math.abs(z0 - z1) / 2); colC(x1, (z0 + z1) / 2, 0.15, Math.abs(z0 - z1) / 2);
    const f = frame(S, 5.6, -8.0, 0.1); f.box(M.dumpster, 0, 0.7, 0, 2.3, 1.1, 1.2); f.box(M.black, 0, 1.3, 0, 2.4, 0.08, 1.3, [0, 0, 0.04]); for (const sx of [-1, 1]) f.cyl(M.black, sx * 0.9, 0.12, 0.6, 0.12, 0.12, 0.08, 10, [Math.PI / 2, 0, 0]);
    colC(5.6, -8.0, 1.2, 0.7);
  }

  /* ================= INTERIOR ================= */
  const Y = FI;                                                   // everything below stands on the interior floor
  /* --- counter (front) + back counter + staff gap --- */
  B(-IW, -0.9, Y, Y + 1.02, -2.55, -1.7, { def: M.slat, py: M.woodL });
  B(-IW, -0.8, Y + 1.02, Y + 1.08, -2.62, -1.62, M.woodL);
  B(-IW, 0.2, Y, Y + 0.9, -ID, -4.8, { def: M.slat, py: M.woodL });
  B(-IW, 0.25, Y + 0.9, Y + 0.95, -ID, -4.72, M.woodL);
  col(-IW, -0.8, -2.62, -1.62); col(-IW, 0.25, -ID, -4.72);
  /* shelf above the back counter + bottles + cups */
  B(-IW, 0.2, Y + 1.35, Y + 1.4, -ID, -5.1, M.woodD);
  { const cols = [M.bottleA, M.bottleB, M.bottleC, M.bottleA, M.bottleB, M.bottleC];
    for (let i = 0; i < 14; i++) { const f = frame(S, -7.1 + i * 0.5, -5.15, 0, Y + 0.95); f.cyl(cols[i % 6], 0, 0.2, 0, 0.055, 0.055, 0.4, 8); f.cyl(M.black, 0, 0.42, 0, 0.02, 0.02, 0.06, 6); }
    for (let i = 0; i < 9; i++) { const f = frame(S, -6.8 + i * 0.7, -5.15, 0, Y + 1.4); f.cyl(M.white, 0, 0.06, 0, 0.06, 0.045, 0.12, 8); } }
  /* menu boards (wood framed) */
  const board = (cx, w, h, tex, alpha = false) => {
    const y = Y + 2.45, z = -ID + 0.04;
    if (!alpha) { B(cx - w / 2 - 0.07, cx + w / 2 + 0.07, y - h / 2 - 0.07, y + h / 2 + 0.07, -ID, -ID + 0.04, M.woodD); }
    sign(tex, w, h, cx, y, z + 0.0, 0, alpha ? { alpha: true, double: false } : {});
  };
  board(-5.7, 2.28, 1.9, X.menuBoardTexture('COFFEE', X.MENU.coffee, 51));
  board(-3.2, 2.1, 1.9, X.archBoardTexture(), true);
  board(-0.7, 2.28, 1.9, X.menuBoardTexture('TEA & MORE', X.MENU.tea, 52));
  /* espresso machines, grinders, register, pastry case on the counter */
  { const T0 = Y + 1.08, mach = (x) => { const f = frame(S, x, -2.12, 0, T0); f.box(M.steel, 0, 0.3, 0, 1.0, 0.55, 0.6); f.box(M.black, 0, 0.62, 0, 1.02, 0.06, 0.62); for (const g of [-0.25, 0.25]) { f.box(M.black, g, 0.2, 0.34, 0.12, 0.12, 0.1); f.cyl(M.steel, g, 0.08, 0.38, 0.04, 0.04, 0.16, 8); } for (const g of [-0.3, 0.3]) f.cyl(M.steel, g, 0.66, 0, 0.06, 0.06, 0.12, 8); };
    mach(-2.6); mach(-1.45 + 0.0 + 0.0);
    for (const x of [-3.5, -3.15]) { const f = frame(S, x, -2.15, 0, T0); f.box(M.black, 0, 0.22, 0, 0.22, 0.44, 0.26); f.cyl(M.glass, 0, 0.5, 0, 0.1, 0.07, 0.16, 8); }
    { const f = frame(S, -0.2 - 0.3, -2.1, 0, T0); f.box(M.black, 0, 0.1, 0, 0.4, 0.2, 0.36); f.box(M.black, 0, 0.32, -0.08, 0.34, 0.24, 0.04, [-0.35, 0, 0]); }
    /* pastry case */
    const f = frame(S, -5.15, -2.1, 0, T0); f.box(M.slat, 0, 0.06, 0, 2.5, 0.12, 0.7);
    f.box(M.case, 0, 0.45, 0, 2.46, 0.72, 0.66); for (const y of [0.26, 0.55]) f.box(M.white, 0, y, 0, 2.4, 0.02, 0.6); f.box(M.black, 0, 0.83, 0, 2.52, 0.04, 0.72);
    for (const [y, n] of [[0.28, 11], [0.57, 11]]) for (let i = 0; i < n; i++) { const m = [M.pastry1, M.pastry2, M.pastry3][(i + (y > 0.4 ? 1 : 0)) % 3]; f.cyl(m, -1.1 + i * 0.22, y + 0.06, (i % 2) * 0.1 - 0.05, 0.075, 0.09, 0.1, 8); f.sph(m, -1.1 + i * 0.22, y + 0.13, (i % 2) * 0.1 - 0.05, 0.085, 1, [1, 0.6, 1]); }
    for (let i = 0; i < 5; i++) { const g = frame(S, -3.2 - 0.0 + i * 0.0, -2.1, 0, T0); }
    /* jars on the counter next to the case: sugar / lids */
    for (const [x, m] of [[-3.95, M.bottleB], [-3.78, M.bottleA], [-1.0, M.bottleC]]) { const g = frame(S, x, -1.95, 0, T0); g.cyl(m, 0, 0.16, 0, 0.06, 0.06, 0.32, 8); g.cyl(M.black, 0, 0.34, 0, 0.05, 0.05, 0.04, 8); }
  }
  /* pendant lamps */
  const pendant = (x, z, drop = 1.15) => {
    const f = frame(S, x, z, 0, 0); f.cyl(M.black, 0, H - drop / 2, 0, 0.01, 0.01, drop, 5); f.cyl(M.black, 0, H - drop - 0.08, 0, 0.1, 0.3, 0.2, 16); f.sph(M.bulb, 0, H - drop - 0.2, 0, 0.07, 1);
  };
  [[-5.7, -2.1], [-3.2, -2.1], [-0.7, -2.1], [-5.8, 1.5], [-5.8, 3.8], [0, 1.8], [4.6, -0.2], [4.6, 1.8], [2.6, -3.9], [6.4, 3.6]].forEach(([x, z], i) => pendant(x, z, 1.0 + (i % 3) * 0.2));
  /* chairs, stools, tables */
  const chair = (px, pz, ry) => { const f = frame(S, px, pz, ry, Y); f.box(M.leather, 0, 0.46, 0, 0.45, 0.07, 0.45); f.box(M.leather, 0, 0.78, -0.2, 0.45, 0.5, 0.05, [-0.12, 0, 0]); for (const sx of [-1, 1]) for (const sz of [-1, 1]) f.box(M.black, sx * 0.19, 0.22, sz * 0.19, 0.035, 0.44, 0.035); colC(px, pz, 0.24, 0.24); };
  const stool = (px, pz) => { const f = frame(S, px, pz, 0, Y); f.cyl(M.leather, 0, 0.76, 0, 0.2, 0.2, 0.07, 14); f.cyl(M.black, 0, 0.38, 0, 0.025, 0.025, 0.74, 6); f.cyl(M.black, 0, 0.02, 0, 0.18, 0.18, 0.03, 12); f.cyl(M.black, 0, 0.28, 0.0, 0.13, 0.13, 0.015, 12); };
  const roundTable = (px, pz, r = 0.46, h = 0.75) => { const f = frame(S, px, pz, 0, Y); f.cyl(M.woodL, 0, h, 0, r, r, 0.05, 22); f.cyl(M.black, 0, h / 2, 0, 0.04, 0.04, h, 8); f.cyl(M.black, 0, 0.02, 0, 0.26, 0.28, 0.04, 14); colC(px, pz, r, r); };
  /* left: green banquette + photos */
  B(-IW, -IW + 0.7, Y, Y + 0.42, 0.9, 5.2, M.slat); B(-IW, -IW + 0.7, Y + 0.42, Y + 0.54, 0.9, 5.2, M.fabric); B(-IW, -IW + 0.2, Y + 0.54, Y + 1.25, 0.9, 5.2, M.fabric);
  col(-IW, -IW + 0.75, 0.9, 5.2);
  for (const [z, c] of [[1.3, 0], [2.4, 1], [3.5, 0], [4.5, 1]]) { const f = frame(S, -IW + 0.38, z, 0.2, Y + 0.54); f.box(c ? M.pillow : M.pillowG, 0, 0.27, 0, 0.14, 0.42, 0.42, [0.0, 0, -0.2]); }
  [[1.7, 0], [3.2, 1], [4.7, 2]].forEach(([z, k]) => { roundTable(-5.9, z); chair(-5.0, z, -Math.PI / 2); });
  [[1.6, 0], [2.9, 1], [4.2, 2]].forEach(([z, k]) => {
    const w = 0.62, h = 0.78, y = Y + 1.95; B(-IW - 0.0, -IW + 0.04, y - h / 2 - 0.04, y + h / 2 + 0.04, z - w / 2 - 0.04, z + w / 2 + 0.04, M.black);
    sign(X.photoTexture(k), w, h, -IW + 0.045, y, z, Math.PI / 2);
  });
  sign(X.chalkQuoteTexture(), 1.25, 1.56, -IW + 0.03, Y + 2.0, -0.4, Math.PI / 2);
  /* back-right: brown banquette, shelves with plants + bags, neon */
  B(0.8, 4.4, Y, Y + 0.42, -ID, -4.7, M.slat); B(0.8, 4.4, Y + 0.42, Y + 0.54, -ID, -4.7, M.leather); B(0.8, 4.4, Y + 0.54, Y + 1.25, -ID, -ID + 0.2, M.leather); col(0.8, 4.4, -ID, -4.65);
  [[1.7, -3.7], [3.5, -3.7]].forEach(([x, z]) => { roundTable(x, z, 0.4); chair(x, z + 0.8, Math.PI); });
  const shelfUnit = (x0, x1, seed) => {
    const r = mulberry32(seed);
    B(x0, x0 + 0.05, Y + 1.0, Y + 3.2, -ID, -ID + 0.28, M.woodD); B(x1 - 0.05, x1, Y + 1.0, Y + 3.2, -ID, -ID + 0.28, M.woodD);
    for (const y of [1.35, 2.0, 2.65, 3.2]) B(x0, x1, Y + y - 0.025, Y + y + 0.025, -ID, -ID + 0.28, M.woodD);
    for (const y of [1.375, 2.025, 2.675]) {
      let x = x0 + 0.15;
      while (x < x1 - 0.2) {
        const k = r(), f = frame(S, x + 0.08, -ID + 0.14, 0, Y + y);
        if (k < 0.34) { f.cyl(M.pot, 0, 0.09, 0, 0.09, 0.07, 0.18, 8); for (let i = 0; i < 3; i++) f.sph(i % 2 ? M.leaf : M.leaf2, (r() - 0.5) * 0.1, 0.27 + r() * 0.08, (r() - 0.5) * 0.08, 0.1 + r() * 0.04, 1); x += 0.28; }
        else if (k < 0.8) { f.box([M.bag1, M.bag2, M.bag3, M.bag4][(r() * 4) | 0], 0, 0.16, 0, 0.14, 0.32, 0.08, [0, (r() - 0.5) * 0.3, 0]); x += 0.19; }
        else { f.cyl(M.bottleB, 0, 0.1, 0, 0.05, 0.05, 0.2, 8); x += 0.14; }
      }
    }
    col(x0, x1, -ID, -ID + 0.28);
  };
  shelfUnit(0.8, 1.75, 5); shelfUnit(3.45, 4.4, 9);
  sign(X.neonTexture(), 1.6, 1.33, 2.6, Y + 2.15, -ID + 0.05, 0, { basic: true });
  /* centre-right: communal high table with stools */
  { const f = frame(S, 4.6, 0.9, 0, Y); f.box(M.woodL, 0, 1.05, 0, 0.9, 0.07, 3.8); f.box(M.black, 0, 0.5, -1.7, 0.7, 1.0, 0.07); f.box(M.black, 0, 0.5, 1.7, 0.7, 1.0, 0.07); f.box(M.black, 0, 0.45, 0, 0.08, 0.08, 3.4); f.box(M.black, 0, 0.22, 0, 0.5, 0.04, 3.4);
    for (const sx of [-1, 1]) for (let i = 0; i < 4; i++) stool(4.6 + sx * 0.98, -0.5 + i * 0.95);
    f.cyl(M.pot, 0, 1.2, -0.9, 0.09, 0.07, 0.18, 8); f.sph(M.leaf, 0, 1.38, -0.9, 0.13, 1); f.cyl(M.pot, 0, 1.2, 1.0, 0.09, 0.07, 0.18, 8); f.sph(M.leaf2, 0, 1.38, 1.0, 0.13, 1);
    colC(4.6, 0.9, 1.4, 2.0);
  }
  /* brick wall cup decal */
  sign(X.cupDecalTexture(), 2.1, 2.1, IW - 0.01, Y + 2.35, -1.7, -Math.PI / 2, { transparent: true });
  /* restrooms */
  { const x0 = 4.65, x1 = IW, z0 = -ID, z1 = -3.0, t = 0.12;
    B(x0, x0 + t, Y, H, z0, z1, M.plasterW); B(x0, 5.25, Y, H, z1 - t, z1, M.plasterW); B(6.25, x1, Y, H, z1 - t, z1, M.plasterW); B(5.25, 6.25, 2.3, H, z1 - t, z1, M.plasterW);
    B(5.25, 6.25, Y, 2.3, z1 - 0.07, z1 - 0.02, M.woodD);
    sign(X.plaqueTexture('RESTROOMS'), 0.7, 0.35, 5.75, Y + 1.85, z1 + 0.004, 0);
    col(x0, x1, z0, z1);
  }
  sign(X.openSignTexture(), 0.5, 0.25, 2.05, Y + 1.9, ID - 0.02, Math.PI, { basic: true });
  /* plants */
  const plant = (px, pz, s = 1, tall = false) => {
    const r = mulberry32((px * 13 + pz * 7 + 3) | 0), f = frame(S, px, pz, 0, Y);
    f.cyl(M.pot, 0, 0.3 * s, 0, 0.26 * s, 0.2 * s, 0.6 * s, 10); f.cyl(M.woodD, 0, 0.6 * s, 0, 0.23 * s, 0.23 * s, 0.03, 10);
    const n = tall ? 7 : 6;
    for (let i = 0; i < n; i++) f.sph(i % 2 ? M.leaf : M.leaf2, (r() - 0.5) * 0.5 * s, (0.95 + (tall ? 0.9 : 0.4) * r() + i * 0.04 * (tall ? 3 : 1)) * s, (r() - 0.5) * 0.5 * s, (0.26 + r() * 0.14) * s, 1, [1, tall ? 1.4 : 1.1, 1]);
    colC(px, pz, 0.28 * s, 0.28 * s);
  };
  plant(-1.7, 4.9, 1.1, true); plant(1.7, 4.9, 1.0, true); plant(IW - 0.4, 5.0, 0.9); plant(-IW + 0.4, 5.1, 0.0 + 0.9); plant(-0.5, -1.0, 0.9); plant(IW - 0.5, -0.2 - 0.0, 0.8);
  { /* hanging plants on the beams */
    for (const [x, z] of [[-3, 2.5], [1.5, 0.5], [7.0, 2.8]]) { const f = frame(S, x, z, 0, 0); f.cyl(M.black, 0, H - 0.5, 0, 0.008, 0.008, 1.0, 4); f.cyl(M.pot, 0, H - 1.1, 0, 0.17, 0.12, 0.2, 10); for (let i = 0; i < 5; i++) f.sph(i % 2 ? M.leaf : M.leaf2, (rng() - 0.5) * 0.3, H - 0.95 + rng() * 0.1, (rng() - 0.5) * 0.3, 0.13 + rng() * 0.05, 1); for (let i = 0; i < 4; i++) f.cyl(M.leaf, (rng() - 0.5) * 0.25, H - 1.4 - rng() * 0.2, (rng() - 0.5) * 0.25, 0.015, 0.01, 0.5 + rng() * 0.3, 4); }
  }
  /* entrance mat (inside) */
  B(-0.8, 0.8, Y, Y + 0.02, 4.0, 5.1, M.dark);

  /* ================= car park, parked cars, lamp posts, monument sign ================= */
  const LOT = COFFEE.lot, lw = LOT.x1 - LOT.x0, ld = LOT.z1 - LOT.z0;
  { const stalls = [{ u0: 1 / lw, u1: 21 / lw, v: (21 - LOT.z0) / ld, depth: (LOT.z1 - 21) / ld, n: 8, back: false }, { u0: 29 / lw, u1: 33.9 / lw, v: (21 - LOT.z0) / ld, depth: (LOT.z1 - 21) / ld, n: 2, back: false }];
    const mat = fog(new THREE.MeshStandardMaterial({ map: X.carParkTexture(lw, ld, stalls), roughness: 0.92, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));
    const g = new THREE.PlaneGeometry(lw, ld); g.rotateX(-Math.PI / 2); const m = new THREE.Mesh(g, mat); m.position.set((LOT.x0 + LOT.x1) / 2, 0.03, (LOT.z0 + LOT.z1) / 2); m.receiveShadow = true; group.add(m);
  }
  const car = (px, pz, ry, body) => {
    const f = frame(S, px, pz, ry, 0);
    f.box(body, 0, 0.58, 0, 4.4, 0.55, 1.8); f.box(body, 0.9, 0.9, 0, 1.4, 0.12, 1.76); f.box(M.carGlass, -0.15, 1.12, 0, 2.3, 0.52, 1.6); f.box(body, -0.15, 1.4, 0, 2.15, 0.07, 1.56);
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) f.box(body, -0.15 + sx * 1.05, 1.12, sz * 0.78, 0.07, 0.52, 0.06);
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) f.cyl(M.tyre, sx * 1.4, 0.33, sz * 0.88, 0.33, 0.33, 0.24, 14, [Math.PI / 2, 0, 0]);
    f.box(M.bulb, 2.2, 0.72, -0.62, 0.04, 0.1, 0.3); f.box(M.bulb, 2.2, 0.72, 0.62, 0.04, 0.1, 0.3); f.box(M.carRed, -2.2, 0.72, -0.62, 0.04, 0.1, 0.3); f.box(M.carRed, -2.2, 0.72, 0.62, 0.04, 0.1, 0.3);
    colC(px, pz, 0.95, 2.25);
  };
  car(-12.25, 24.0, Math.PI / 2, M.carRed); car(-4.75, 24.2, Math.PI / 2, M.carWhite); car(0.25, 23.9, Math.PI / 2, M.carBlue); car(13.2, 24.1, Math.PI / 2, M.carWhite);
  const lampPost = (px, pz) => { const f = frame(S, px, pz, 0, 0); f.cyl(M.frame, 0, 2.3, 0, 0.05, 0.08, 4.6, 8); f.box(M.frame, 0, 4.58, 0, 0.5, 0.1, 0.5); f.box(M.lanternGlass, 0, 4.4, 0, 0.36, 0.2, 0.36); colC(px, pz, 0.12, 0.12); };
  [[-16.2, 14.5], [16.2, 14.5], [-8.5, 20.5], [9.0, 20.5], [-16.2, 26.0]].forEach(([x, z]) => lampPost(x, z));
  { /* wheel stops */ for (const x of [-12.25, -4.75, 0.25, 13.2]) B(x - 0.9, x + 0.9, 0, 0.12, 21.6, 21.9, M.concrete); }
  { /* monument sign at the road entrance */
    const f = frame(S, 13.8, 28.6, 0, 0); f.box(M.woodD, -1.4, 1.0, 0, 0.2, 2.0, 0.2); f.box(M.woodD, 1.4, 1.0, 0, 0.2, 2.0, 0.2); f.box(M.woodD, 0, 2.0, 0, 3.2, 0.14, 0.2); f.box(M.dark, 0, 1.2, 0, 2.7, 1.7, 0.14);
    sign(X.monumentSignTexture(), 2.6, 1.625, 13.8, 1.2, 28.6 + 0.075, 0, { glow: true });
    sign(X.monumentSignTexture(), 2.6, 1.625, 13.8, 1.2, 28.6 - 0.075, Math.PI, { glow: true });
    colC(13.8, 28.6, 1.6, 0.2);
  }

  S.build(group);

  /* ---------- interior lights (two soft warm point lights, driven by setNight) ---------- */
  [[-2.2, 3.4, 0.2, 16], [4.2, 3.4, 1.0, 13]].forEach(([x, y, z, d]) => { const l = new THREE.PointLight(0xffc98a, 0, d, 1.6); l.position.set(x, y, z); group.add(l); lights.push(l); });

  /* ---------- world-space queries ---------- */
  const toW = c => ({ x0: COFFEE.x - c.z1, x1: COFFEE.x - c.z0, z0: COFFEE.z + c.x0, z1: COFFEE.z + c.x1 });
  const colliders = colL.map(toW);
  function floorAt(x, z) {
    const lx = z - COFFEE.z, lz = COFFEE.x - x;
    if (Math.abs(lx) <= HW && Math.abs(lz) <= HD) return COFFEE_Y + FI;
    if (lz >= HD && lz <= 12.55 && Math.abs(lx) <= 14.5) return COFFEE_Y + FP;
    if (lx <= -HW && lx >= -14.5 && lz >= -3.0 && lz <= HD) return COFFEE_Y + FP;
    return null;
  }
  const inside = (x, z) => { const lx = z - COFFEE.z, lz = COFFEE.x - x; return Math.abs(lx) < IW && Math.abs(lz) < ID; };
  const sp = { x: COFFEE.x - 15.5, z: COFFEE.z + 1.5 };                      // on the car park, facing the door
  const spawn = { x: sp.x, z: sp.z, yaw: Math.atan2(-(COFFEE.x - sp.x), -(COFFEE.z - sp.z)), pitch: 0.03 };      // look at the shop

  function setNight(n) {
    M.bulb.emissiveIntensity = 0.12 + 2.6 * n; M.lanternGlass.emissiveIntensity = 0.1 + 2.0 * n;
    lights[0].intensity = 0.55 + 0.7 * n; lights[1].intensity = 0.5 + 0.6 * n;                // soft warm fill by day, glow at night
    M.glass.opacity = 0.2 - 0.08 * n; glow.forEach(m => { m.emissiveIntensity = 0.12 + 0.55 * n; });
    const day = 1 - n; WARM.forEach(m => { m.emissiveIntensity = (m.userData.lift === undefined ? 0.5 : m.userData.lift) * day; });
    planes.children.forEach(p => { if (p.material.isMeshBasicMaterial) p.material.opacity = 0.55 + 0.45 * n; });
  }
  setNight(0);
  return { group, colliders, floorAt, inside, setNight, spawn, update() {} };
}
