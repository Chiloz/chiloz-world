/* citytowers.js: the code-built part of KOPALA City: 5 skyscrapers, 2 big blocks, 5 normal shop buildings, the two avenues, crossings and the court inlay.
   One window texture per style and everything of a style merged into one mesh, so 12 buildings cost about a dozen draw calls.
   2026-12-05 reorganisation: WHERE things stand now comes from cityplan.js (lots, avenues, crossings). Every building below is authored in its own local frame
   (centre 0,0; front +Z; the same boxes, drums, podiums, lobbies and details as before) and `at(lot, fn)` stands it on its lot, turned to face its avenue.
   Coordinates handed out (solids, cars) are relative to CITY (city.js) like before. The three kit buildings are baked by tools/glb/packcity.mjs from the same plan. */
import { placeCars } from './cars.js';
import { mulberry32 } from './config.js';
import * as CP from './cityplan.js';

const CELL = 3.2;                                   // one window bay / storey, metres
export const CITY_NAME = 'KOPALA';
const SIGN = { x: CP.CITY_C.x, z: -56.5 };         // the KOPALA CITY gantry, world coordinates, on the road side of FIN TOWER (same axis)

const DAY_LIFT = new THREE.Color(0.26, 0.2, 0.13);  // warm self-light so shaded walls keep their colour under the blue sky
/* facade textures: 4 x 4 windows, plus a matching "which windows are lit" map for the night */
function facade(wall, glass, frameW, frameH, seed) {
  const make = night => {
    const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'), rng = mulberry32(seed);
    g.fillStyle = night ? '#000' : wall; g.fillRect(0, 0, 128, 128);
    for (let i = 0; i < 4; i++) for (let k = 0; k < 4; k++) {
      const lit = rng() < 0.38;
      g.fillStyle = night ? (lit ? '#ffd58a' : '#000') : glass; g.fillRect(i * 32 + frameW, k * 32 + frameH, 32 - frameW * 2, 32 - frameH * 2);
      if (!night) { g.fillStyle = 'rgba(255,255,255,' + (0.08 + rng() * 0.2) + ')'; g.fillRect(i * 32 + frameW, k * 32 + frameH, 32 - frameW * 2, (32 - frameH * 2) * 0.4); }
    }
    const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.encoding = THREE.sRGBEncoding; t.anisotropy = 4; return t;
  };
  const day = make(false), lights = make(true);
  const mat = new THREE.MeshLambertMaterial({ map: day, emissiveMap: day, emissive: DAY_LIFT.clone() });
  mat.userData = { day, lights };
  return mat;
}

export function createTowers({ group, y, terrainH = null, origin = { x: 0, z: 0 } }) {
  const styles = {
    blue: facade('#c9d6e2', '#2f6f9f', 2, 3, 1), teal: facade('#dfe8e4', '#1f8a86', 3, 5, 2), sand: facade('#d9b98a', '#3d4a5c', 9, 5, 3),
    bronze: facade('#4a3426', '#b8833f', 2, 2, 4), dark: facade('#23272e', '#46627a', 1, 4, 5), white: facade('#eef0ee', '#33566e', 1, 8, 6),
    brick: facade('#a4553d', '#2c3945', 8, 7, 7), cream: facade('#e8d9b0', '#3c5466', 8, 7, 8)
  };
  const buckets = new Map(), solids = [], plain = new Map(), up = new THREE.Vector3(0, 1, 0);
  const rel = (wx, wz) => [wx - origin.x, wz - origin.z];                    // world -> relative to CITY
  /* the frame of the lot being built: local (x, z) -> CITY-relative, turned by th about Y (front +Z -> (sin th, cos th)) */
  let FR = { x: 0, z: 0, c: 1, s: 0, th: 0 };
  const fx = (x, z) => FR.x + x * FR.c + z * FR.s, fz = (x, z) => FR.z - x * FR.s + z * FR.c;
  const at = (lot, fn) => { const [px, pz] = rel(lot.x, lot.z); FR = { x: px, z: pz, c: Math.cos(lot.th), s: Math.sin(lot.th), th: lot.th }; fn(); FR = { x: 0, z: 0, c: 1, s: 0, th: 0 }; };
  /* add a geometry: facade styles get window UVs in metres; '#rrggbb' keys are flat colour */
  function put(key, geo, x, yy, z, rot = 0) {
    geo = geo.index ? geo.toNonIndexed() : geo;
    const pos = geo.attributes.position, nor = geo.attributes.normal, uv = geo.attributes.uv;
    if (key[0] !== '#') for (let i = 0; i < pos.count; i++) {
      const nx = nor.getX(i), ny = nor.getY(i), nz = nor.getZ(i);
      if (Math.abs(ny) > 0.7) uv.setXY(i, 0.004, 0.004);
      else uv.setXY(i, (Math.abs(nx) > Math.abs(nz) ? pos.getZ(i) * Math.sign(-nx) : pos.getX(i) * Math.sign(nz || 1)) / (CELL * 4), (yy + pos.getY(i)) / (CELL * 4));
    }
    geo.applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(fx(x, z), yy, fz(x, z)), new THREE.Quaternion().setFromAxisAngle(up, rot + FR.th), new THREE.Vector3(1, 1, 1)));
    (buckets.get(key) || buckets.set(key, []).get(key)).push(geo);
  }
  const box = (key, x, z, w, h, d, base = 0, rot = 0) => put(key, new THREE.BoxGeometry(w, h, d).translate(0, h / 2, 0), x, base, z, rot);
  const drum = (key, x, z, r0, r1, h, base = 0, sides = 20) => put(key, new THREE.CylinderGeometry(r1, r0, h, sides).translate(0, h / 2, 0), x, base, z);
  const lots = CP.PLACED, byId = Object.fromEntries(lots.map(l => [l.id, l]));
  /* every code-built lot is solid over its planned rectangle (podium, canopy-free body); the kit buildings' solids come with their baked model (city.json) */
  lots.filter(l => l.kind.indexOf('Building_') !== 0).forEach(l => { const [x, z] = rel(l.x, l.z); solids.push({ x0: x - l.hx, x1: x + l.hx, z0: z - l.hz, z1: z + l.hz }); });

  const TRIM = '#e9e4da', MET = '#2b3440', GLS = '#2c3945', CON = '#cfd8dc', GRN = '#5c9440', MAST = '#9aa6b2';
  /* ---- detail helpers (2026-12-01): podium + lobby + canopy on the +Z front of a w x d tower centred (x, z) ---- */
  const aroundDrum = (key, x, z, r, n, w, h, d, base) => { for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2; put(key, new THREE.BoxGeometry(w, h, d).translate(0, h / 2, 0), x + Math.cos(a) * r, base, z + Math.sin(a) * r, -a); } };
  const lobby = (x, z, w, d, lw = Math.min(10, w - 4), ph = 4.2) => {
    const f = z + d / 2;
    box(CON, x, z, w + 1.0, ph, d + 1.0);                                              // stone podium, a little wider than the shaft
    box(GLS, x, f + 0.55, lw, ph - 0.8, 0.12, 0.3);                                    // glazed lobby front
    for (let i = -2; i <= 2; i++) box(MET, x + i * lw / 4, f + 0.6, 0.1, ph - 0.7, 0.16, 0.3);   // mullions
    box(MET, x, f + 1.9, lw + 1.6, 0.28, 3.0, ph - 0.1);                               // canopy
    box(TRIM, x, f + 1.9, lw + 1.6, 0.12, 3.0, ph + 0.18);
    [-1, 1].forEach(sg => box(MET, x + sg * (lw / 2 + 0.6), f + 3.2, 0.34, ph - 0.1, 0.34));          // canopy posts
  };
  const fins = (x, z, w, d, base, h, step, key = TRIM) => { for (let u = -w / 2 + step / 2; u < w / 2; u += step) { box(key, x + u, z + d / 2 + 0.12, 0.34, h, 0.3, base); box(key, x + u, z - d / 2 - 0.12, 0.34, h, 0.3, base); } };
  const bands = (x, z, w, d, base, h, every, key = TRIM) => { for (let yb = base + every; yb < base + h; yb += every) box(key, x, z, w + 0.5, 0.34, d + 0.5, yb); };
  const roofPlant = (x, z, yb, w, d, seed = 0) => {                                     // plant room, AC units, water tank, mast
    box(CON, x - w * 0.18, z + d * 0.1, w * 0.34, 2.4, d * 0.36, yb); box(MET, x - w * 0.18, z + d * 0.1, w * 0.36, 0.2, d * 0.38, yb + 2.4);
    for (let i = 0; i < 3; i++) box(MET, x + w * 0.15 + i * 1.1, z - d * 0.2, 0.9, 0.7, 0.9, yb);
    drum(MAST, x + w * 0.28, z + d * 0.22, 0.8, 0.8, 1.6, yb, 10); drum(MAST, x - w * 0.3, z - d * 0.3, 0.07, 0.04, 6 + seed, yb);
    box(TRIM, x, z, w, 0.35, d, yb - 0.35);                                             // parapet slab under it all
  };
  const balconies = (x, z, w, d, y0, y1, every, n, key = TRIM) => { for (let yb = y0; yb < y1; yb += every) for (let i = 0; i < n; i++) { const u = (i - (n - 1) / 2) * (w / n); box(key, x + u, z + d / 2 + 0.6, 2.6, 0.2, 1.3, yb); box(MET, x + u, z + d / 2 + 1.2, 2.6, 0.95, 0.06, yb + 0.2); box(MET, x + u - 1.3, z + d / 2 + 0.6, 0.06, 0.95, 1.3, yb + 0.2); box(MET, x + u + 1.3, z + d / 2 + 0.6, 0.06, 0.95, 1.3, yb + 0.2); } };

  /* ---- 5 skyscrapers (each: massing, then the detail layer) ---- */
  at(byId.skyBlue, () => {                                                   // blue glass with set-backs
    box('blue', 0, 0, 15, 30, 15); box('blue', 0, 0, 12, 20, 12, 30); box('blue', 0, 0, 8, 14, 8, 50); box('#dfe6ee', 0, 0, 8.6, 0.8, 8.6, 64); drum('#9aa6b2', 0, 0, 0.35, 0.08, 12, 64.8, 6);
    lobby(0, 0, 15, 15); fins(0, 0, 15, 15, 4.2, 25.8, 2.5); bands(0, 0, 15, 15, 0, 30, 9.6); bands(0, 0, 12, 12, 30, 20, 6.4); balconies(0, 0, 12, 12, 30, 48, 6.4, 2); roofPlant(0, 0, 64.8, 7.6, 7.6, 6);
  });
  at(byId.skyTeal, () => {                                                   // round teal tower with a ringed crown
    drum('teal', 0, 0, 8, 8, 58); drum('#eef2f0', 0, 0, 9, 9, 1.2, 20); drum('#eef2f0', 0, 0, 9, 9, 1.2, 40); drum('#eef2f0', 0, 0, 9.2, 9.2, 1.6, 58); drum('#1f8a86', 0, 0, 6, 0.4, 7, 59.6);
    drum(CON, 0, 0, 9.4, 9.4, 4.2); drum(MET, 0, 0, 10.2, 10.2, 0.28, 4.2); aroundDrum(TRIM, 0, 0, 8.15, 18, 0.3, 54, 0.5, 4.2); box(GLS, 0, 8.4, 8, 3.4, 1.4, 0.3); box(MET, 0, 9.6, 9.2, 0.28, 2.6, 4.2); roofPlant(0, 0, 66.6, 5, 5, 4);
  });
  at(byId.skySand, () => {                                                   // stepped sandstone with a spire (the tallest)
    let h = 0; [[17, 28], [13.5, 22], [10, 18], [6.5, 12]].forEach(([w, hh]) => { box('sand', 0, 0, w, hh, w, h); box('#f3e3bf', 0, 0, w + 0.6, 0.7, w + 0.6, h + hh); h += hh; });
    drum('#d9a520', 0, 0, 2.2, 0.15, 14, h + 0.7, 8);
    lobby(0, 0, 17, 17, 9, 4.6); balconies(0, 0, 17, 17, 5.5, 28, 3.2, 3); balconies(0, 0, 13.5, 13.5, 28, 50, 3.2, 3); fins(0, 0, 17, 17, 4.6, 23.4, 3.4, '#f3e3bf'); roofPlant(0, 0, 80.7, 4, 4, 2);
  });
  at(byId.skyBronze, () => {                                                 // twisting bronze tower
    for (let i = 0; i < 18; i++) box('bronze', 0, 0, 12, 3.2, 12, i * 3.2, i * 0.085);
    box('#d9a520', 0, 0, 12.4, 0.8, 12.4, 57.6, 17 * 0.085);
    lobby(0, 0, 12, 12, 8, 4.2); [-1, 1].forEach(sg => { box('#d9a520', sg * 5.8, 0, 0.3, 1.2, 12.2, 58.4); box('#d9a520', 0, sg * 5.8, 12.2, 1.2, 0.3, 58.4); }); roofPlant(0, 0, 58.4, 6, 6, 5);
  });
  at(byId.skyTwin, () => {                                                   // twin slabs joined by a sky bridge
    box('dark', -4.8, 0, 6.5, 62, 13); box('dark', 4.8, 0, 6.5, 52, 13); box('white', 0, 0, 4, 4, 6, 34); box('#5ec8e5', -4.8, 0, 6.9, 0.9, 13.4, 62); box('#5ec8e5', 4.8, 0, 6.9, 0.9, 13.4, 52);
    [-4.8, 4.8].forEach((sx, k) => { lobby(sx, 0, 6.5, 13, 5, 4.2); fins(sx, 0, 6.5, 13, 4.2, k ? 47.8 : 57.8, 1.6, MET); roofPlant(sx, 0, k ? 52.9 : 62.9, 5, 9, 4); });
    box(GLS, 0, 0, 4.2, 3.2, 6.2, 34.4); box(MET, 0, 0, 4.4, 0.3, 6.4, 37.6);
  });

  /* ---- 2 code-built big blocks (the other 3 big ones are the kit buildings) ---- */
  at(byId.blockTerrace, () => {                                              // terraced block with roof gardens (fronts flush, tiers step back)
    [[18, 9.6, 15], [18, 6.4, 11], [18, 6.4, 7]].reduce((h, [w, hh, d]) => { box('white', 0, 7.5 - d / 2, w, hh, d, h); box(GRN, 0, 7.5 - d / 2, w - 1, 0.6, d - 1, h + hh); return h + hh; }, 0);
    lobby(0, 0, 18, 15, 9, 4); box(MET, 0, 7.45, 16, 0.25, 0.1, 10.5);
  });
  at(byId.blockOffice, () => {                                               // office block with a roof frame
    box('blue', 0, 0, 18, 24, 15); box(MET, 0, 0, 19, 1, 16, 24); box(MET, -8, 0, 0.8, 4, 15, 25); box(MET, 8, 0, 0.8, 4, 15, 25); box(MET, 0, 0, 17, 0.8, 15, 29);
    lobby(0, 0, 18, 15, 10, 4.2); fins(0, 0, 18, 15, 4.2, 19.8, 3, TRIM); bands(0, 0, 18, 15, 0, 24, 8); roofPlant(0, 0, 29.8, 12, 10, 4);
  });

  /* ---- 5 normal buildings with shop fronts: storefront mullions, planters, door frames, small upper balconies, roof AC ---- */
  const signs = []; let gateSign = null;
  lots.filter(l => l.kind === 'shop').forEach((l, i) => {
    const { name, style, accent, floors } = l.extra, w = 15, d = 11, h = floors * CELL, f = d / 2;
    at(l, () => {
      box('#2c3945', 0, 0, w - 0.4, 3.4, d - 0.4); box(style, 0, 0, w, h, d, 3.4);
      box('#e9e4da', 0, 0, w + 0.5, 0.5, d + 0.5, 3.4 + h); box(accent, 0, f + 0.55, w - 1, 0.25, 1.4, 2.9);
      box('#cfd8dc', -4, 0, 2.4, 1.4, 2.4, 3.9 + h);
      const door = i % 2 ? 2.4 : -2.4;
      for (let u = -w / 2 + 1.3; u < w / 2; u += 1.6) if (Math.abs(u - door) > 0.9) box(MET, u, f + 0.1, 0.07, 3.1, 0.1, 0.25);
      box(MET, door, f + 0.12, 1.5, 0.12, 0.14, 2.7); [-0.8, 0.8].forEach(sg => box(MET, door + sg, f + 0.12, 0.12, 2.7, 0.14, 0.25));
      [-1, 1].forEach(sg => { box(CON, sg * 5.6, f + 0.9, 1.7, 0.55, 0.7, 0); box(GRN, sg * 5.6, f + 0.9, 1.5, 0.15, 0.55, 0.55); });
      if (floors >= 3) { [-1, 1].forEach(sg => { box(TRIM, sg * 4, f + 0.55, 2.6, 0.16, 1.1, 3.4 + CELL * 2); box(MET, sg * 4, f + 1.08, 2.6, 0.9, 0.05, 3.4 + CELL * 2 + 0.16); }); }
      box(MET, 3, f - d + 3, 1.3, 0.8, 1.0, 3.4 + h + 0.5); box(MET, 4.6, f - d + 3, 1.0, 0.7, 0.9, 3.4 + h + 0.5);
      signs.push([name, accent, fx(0, f + 0.08), 3.9, fz(0, f + 0.08), 7, 1.1, l.th]);                  // the name plate stands on the front and turns with it
    });
  });

  /* ---- the minibus rank in the one open east-flank slot, and two kerb-side cars: cars come from the car pack, minibuses stay hand-built ---- */
  const parked = [];
  const PAINT = { '#d9483b': 'red', '#2573c2': 'blue', '#e0922f': 'orange' };
  const vehicle = (wx, wz, colour, bus, yaw = 0) => {                         // yaw 0 = nose to +Z (south), PI = north; both run along the avenue
    const [x, z] = rel(wx, wz);
    if (!bus) {
      const model = ['NormalCar1', 'SUV', 'SportsCar', 'NormalCar2', 'SportsCar2'][parked.length % 5];
      parked.push({ model, paint: PAINT[colour], x, y: y + 0.16, z, yaw });
      solids.push({ x0: x - 1.0, x1: x + 1.0, z0: z - 2.2, z1: z + 2.2 });
      return;
    }
    const w = 4.6, hgt = 1.5, d = 1.8;                                         // built along X, then turned to run along Z
    FR = { x, z, c: Math.cos(Math.PI / 2 + yaw), s: Math.sin(Math.PI / 2 + yaw), th: Math.PI / 2 + yaw };
    box(colour, 0, 0, w, hgt, d, 0.45); box(MET, 0, 0, w - 0.5, 0.6, d + 0.04, 1.15); box('#e9e4da', 0, 0, w - 0.2, 0.2, d - 0.1, 1.95); box('#2573c2', 0, 0, w + 0.04, 0.22, d + 0.06, 0.85);
    [-1, 1].forEach(i => [-1, 1].forEach(k => box(MET, i * (w / 2 - 0.8), k * (d / 2 - 0.1), 0.7, 0.65, 0.3, 0.1)));
    FR = { x: 0, z: 0, c: 1, s: 0, th: 0 };
    solids.push({ x0: x - d / 2, x1: x + d / 2, z0: z - w / 2, z1: z + w / 2 });
  };
  { const B = CP.BUS_BAY, bx = (B.x0 + B.x1) / 2;
    vehicle(bx - 6, B.z - 7, '#e9e4da', true, 0); vehicle(bx - 6, B.z + 7, '#e9e4da', true, Math.PI);
    vehicle(bx + 6, B.z - 8, '#d9483b'); vehicle(bx + 6, B.z, '#2573c2', false, Math.PI); vehicle(bx + 6, B.z + 8, '#e0922f'); }
  placeCars(group, parked, { name: 'cityCars' });

  /* ---- streets: flat tarmac (no kerb step against the ring road), rounded T corners, centre dashes, zebra crossings, the court inlay ---- */
  const flat = (key, cx, cz, w, d, yy = 0.0) => put(key, new THREE.PlaneGeometry(w, d).rotateX(-Math.PI / 2), cx - origin.x, yy, cz - origin.z);   // identity frame
  const TAR = '#3a3d42', LINE = '#e8e4d0', INLAY = '#d6cfbd';
  const ri = CP.RING_INNER;
  CP.AVENUES.forEach(av => {
    flat(TAR, av.x, (ri.z0 + ri.z1) / 2, CP.AVE.halfW * 2, ri.z1 - ri.z0 + 0.6);                 // ring edge to ring edge (0.3 m under each ring road)
    for (let zz = ri.z0 + 5; zz <= ri.z1 - 5; zz += 8) if (!CP.CROSSINGS.some(c => Math.abs(zz - c) < 5)) flat(LINE, av.x, zz, 0.22, 3.2, 0.02);
    CP.CROSSINGS.forEach(c => { for (let k = -2.5; k <= 2.5; k += 1) flat(LINE, av.x + k, c, 0.5, 3.6, 0.02); });
    /* the four rounded corners where the avenue meets the ring (radius 3.2) */
    [[ri.z0, 1], [ri.z1, -1]].forEach(([zr, into]) => [-1, 1].forEach(sd => {
      const R = 3.2, C = [av.x + sd * CP.AVE.halfW, zr], u = [0, into], v = [sd, 0], c0 = [C[0] + R * u[0] + R * v[0], C[1] + R * u[1] + R * v[1]], a0 = [-v[0], -v[1]], a1 = [-u[0], -u[1]];
      const pts = []; for (let k = 0; k <= 8; k++) { const ph = k / 8 * Math.PI / 2; pts.push([c0[0] + R * (a0[0] * Math.cos(ph) + a1[0] * Math.sin(ph)), c0[1] + R * (a0[1] * Math.cos(ph) + a1[1] * Math.sin(ph))]); }
      const pos = []; for (let k = 0; k < 8; k++) { let A = C, B = pts[k], D = pts[k + 1]; if ((B[0] - A[0]) * (D[1] - A[1]) - (B[1] - A[1]) * (D[0] - A[0]) > 0) [B, D] = [D, B]; pos.push(A[0], 0, A[1], B[0], 0, B[1], D[0], 0, D[1]); }
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(pos), 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Float32Array(pos.length).map((_, i) => i % 3 === 1 ? 1 : 0), 3)); g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(pos.length / 3 * 2), 2));
      put(TAR, g, -origin.x, 0, -origin.z);
    }));
  });
  /* the court: a paved promenade on the axis from JOKACHI's door to FIN's canopy, and a ring of stone inlay round the tower's foot */
  { const C = CP.COURT, z0 = C.z0 + 1.6, z1 = C.z1;
    flat(INLAY, CP.TOWER.x, (z0 + z1) / 2, 12, z1 - z0, 0.01);
    put(INLAY, new THREE.RingGeometry(CP.TOWER.ground + 0.2, CP.TOWER.ground + 2.2, 72).rotateX(-Math.PI / 2), CP.TOWER.x - origin.x, 0.01, CP.TOWER.z - origin.z); }
  /* the KOPALA CITY gantry stands on the road side of FIN TOWER, on the same axis, so FIN is inside the sign */
  if (terrainH) {
    const gx = SIGN.x - origin.x, gz = SIGN.z - origin.z, gy = terrainH;
    const post = new THREE.MeshLambertMaterial({ color: new THREE.Color('#2b3440').convertSRGBToLinear() });
    [-10, 10].forEach(sx => { const g = gy(SIGN.x + sx, SIGN.z), m = new THREE.Mesh(new THREE.BoxGeometry(0.8, 8.4, 0.8), post); m.position.set(gx + sx, g + 4.2, gz); group.add(m);
      solids.push({ x0: gx + sx - 0.5, x1: gx + sx + 0.5, z0: gz - 0.5, z1: gz + 0.5 }); });
    const top = Math.max(gy(SIGN.x - 10, SIGN.z), gy(SIGN.x + 10, SIGN.z)) + 8.4; gateSign = [CITY_NAME + ' CITY', '#12324a', gx, top - 1.6, gz, 19, 2.6, 0];
    const bar = new THREE.Mesh(new THREE.BoxGeometry(21, 0.5, 0.7), post); bar.position.set(gx, top - 0.25, gz); group.add(bar);
  }

  /* merge each style into one mesh */
  const OFFSETS = { [TAR]: [-6, -12], [LINE]: [-8, -16], [INLAY]: [-4, -8] };     // road paint and tarmac must win over the town paving underneath, which is itself depth-offset
  buckets.forEach((list, key) => {
    const geo = new THREE.BufferGeometry();
    ['position', 'normal', 'uv'].forEach(a => {
      const size = a === 'uv' ? 2 : 3, out = new Float32Array(list.reduce((n, g) => n + g.attributes[a].count * size, 0));
      let o = 0; list.forEach(g => { out.set(g.attributes[a].array, o); o += g.attributes[a].array.length; });
      geo.setAttribute(a, new THREE.BufferAttribute(out, size));
    });
    list.forEach(g => g.dispose());
    const mat = styles[key] || plain.get(key) || plain.set(key, new THREE.MeshLambertMaterial({ color: new THREE.Color(key).convertSRGBToLinear() })).get(key);
    if (OFFSETS[key]) Object.assign(mat, { polygonOffset: true, polygonOffsetFactor: OFFSETS[key][0], polygonOffsetUnits: OFFSETS[key][1] });
    const mesh = new THREE.Mesh(geo, mat); mesh.position.y = y; mesh.castShadow = !OFFSETS[key]; mesh.receiveShadow = true; mesh.name = 'city:' + key; group.add(mesh);
  });
  if (gateSign) signs.push(gateSign);
  signs.forEach(([text, colour, x, yy, z, w, h, yaw], si) => {
    const c = document.createElement('canvas'); c.width = 512; c.height = Math.round(512 * h / w); const g = c.getContext('2d');
    g.fillStyle = colour; g.fillRect(0, 0, c.width, c.height); g.fillStyle = '#fff'; g.textAlign = 'center'; g.textBaseline = 'middle';
    g.font = 'bold ' + Math.round(c.height * 0.68) + 'px system-ui, sans-serif'; g.fillText(text, c.width / 2, c.height / 2 + 2, c.width - 20);
    const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding;
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: t, side: THREE.DoubleSide }));
    m.position.set(x, (gateSign && si === signs.length - 1 ? 0 : y) + yy, z); m.rotation.y = yaw; group.add(m);
  });
  /* the same emissive slot lifts the walls by day and lights the windows by night (no shader rebuild) */
  const setNight = n => Object.values(styles).forEach(m => {
    const dark = n > 0.15;
    m.emissiveMap = dark ? m.userData.lights : m.userData.day;
    if (dark) m.emissive.setRGB(1, 1, 1); else m.emissive.copy(DAY_LIFT);
    m.emissiveIntensity = dark ? n * 0.95 : 1;
  });
  return { solids, setNight };
}
