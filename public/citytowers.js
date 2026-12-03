/* citytowers.js: the code-built part of NEW CITY: 5 skyscrapers, 2 big blocks, 5 normal shop buildings.
   One window texture per style and everything of a style merged into one mesh, so 12 buildings cost about a dozen draw calls.
   Coordinates are relative to CITY (city.js): fronts face +Z (south).
   The lots are mixed like a grown city (no two towers side by side, uneven setbacks). The three city-pack lots are in tools/glb/packcity.mjs:
   (-49, 1), (0, -29), (48, 26) as (x, front). */
import { placeCars } from './cars.js';
import { mulberry32 } from './config.js';

const CELL = 3.2;                                   // one window bay / storey, metres
export const CITY_NAME = 'KOPALA';
const TOWER_REL = { x: 14, z: 0 };                 // JOKACHI TOWER's plan centre in city-relative metres (world 24, -155)
const SIGN = { x: 10, z: -56.5 };                  // the KOPALA CITY gantry, world coordinates, just south of the south road and FIN TOWER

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
  /* a building can be moved as a whole (JOKACHI TOWER took the middle of the city, 2026-12-03): while OX/OZ are set every box, drum and footprint is shifted */
  let OX = 0, OZ = 0; const moved = (dx, dz, fn) => { OX = dx; OZ = dz; fn(); OX = OZ = 0; };
  /* add a geometry: facade styles get window UVs in metres; '#rrggbb' keys are flat colour */
  function put(key, geo, x, yy, z, rot = 0) {
    geo = geo.index ? geo.toNonIndexed() : geo;
    const pos = geo.attributes.position, nor = geo.attributes.normal, uv = geo.attributes.uv;
    if (key[0] !== '#') for (let i = 0; i < pos.count; i++) {
      const nx = nor.getX(i), ny = nor.getY(i), nz = nor.getZ(i);
      if (Math.abs(ny) > 0.7) uv.setXY(i, 0.004, 0.004);
      else uv.setXY(i, (Math.abs(nx) > Math.abs(nz) ? pos.getZ(i) * Math.sign(-nx) : pos.getX(i) * Math.sign(nz || 1)) / (CELL * 4), (yy + pos.getY(i)) / (CELL * 4));
    }
    geo.applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(x + OX, yy, z + OZ), new THREE.Quaternion().setFromAxisAngle(up, rot), new THREE.Vector3(1, 1, 1)));
    (buckets.get(key) || buckets.set(key, []).get(key)).push(geo);
  }
  const box = (key, x, z, w, h, d, base = 0, rot = 0) => put(key, new THREE.BoxGeometry(w, h, d).translate(0, h / 2, 0), x, base, z, rot);
  const drum = (key, x, z, r0, r1, h, base = 0, sides = 20) => put(key, new THREE.CylinderGeometry(r1, r0, h, sides).translate(0, h / 2, 0), x, base, z);
  const foot = (x, front, w, d) => solids.push({ x0: x + OX - w / 2, x1: x + OX + w / 2, z0: front + OZ - d, z1: front + OZ });

  /* ---- 5 skyscrapers, spread over all three rows ---- */
  { const x = -48, S = -26, z = S - 8;                                     // 1: blue glass with set-backs
    box('blue', x, z, 15, 30, 15); box('blue', x, z, 12, 20, 12, 30); box('blue', x, z, 8, 14, 8, 50); box('#dfe6ee', x, z, 8.6, 0.8, 8.6, 64); drum('#9aa6b2', x, z, 0.35, 0.08, 12, 64.8, 6); foot(x, S, 15, 15); }
  moved(32, -2, () => { const x = 48, S = 2, z = S - 8;  // 2: round teal tower with a ringed crown
    drum('teal', x, z, 8, 8, 58); drum('#eef2f0', x, z, 9, 9, 1.2, 20); drum('#eef2f0', x, z, 9, 9, 1.2, 40); drum('#eef2f0', x, z, 9.2, 9.2, 1.6, 58); drum('#1f8a86', x, z, 6, 0.4, 7, 59.6); foot(x, S, 14, 15); });
  { const x = -24, S = 2.5, z = S - 8.5;                                   // 3: stepped sandstone with a spire (the tallest)
    let h = 0; [[17, 28], [13.5, 22], [10, 18], [6.5, 12]].forEach(([w, hh]) => { box('sand', x, z, w, hh, w, h); box('#f3e3bf', x, z, w + 0.6, 0.7, w + 0.6, h + hh); h += hh; });
    drum('#d9a520', x, z, 2.2, 0.15, 14, h + 0.7, 8); foot(x, S, 17, 17); }
  { const x = 24, S = -27, z = S - 8;                                      // 4: twisting bronze tower
    for (let i = 0; i < 18; i++) box('bronze', x, z, 12, 3.2, 12, i * 3.2, i * 0.085);
    box('#d9a520', x, z, 12.4, 0.8, 12.4, 57.6, 17 * 0.085); foot(x, S, 14, 15); }
  moved(0, -70, () => { const x = 0, S = 27, z = S - 8;  // 5: twin slabs joined by a sky bridge
    box('dark', x - 4.8, z, 6.5, 62, 13); box('dark', x + 4.8, z, 6.5, 52, 13); box('white', x, z, 4, 4, 6, 34); box('#5ec8e5', x - 4.8, z, 6.9, 0.9, 13.4, 62); box('#5ec8e5', x + 4.8, z, 6.9, 0.9, 13.4, 52); foot(x, S, 16.1, 14.5); });

  /* ---- 2 code-built big blocks (the other 3 big ones are the city-pack buildings) ---- */
  { const x = -24, f = 26;                                                 // terraced block with roof gardens
    [[18, 9.6, 15], [18, 6.4, 11], [18, 6.4, 7]].reduce((h, [w, hh, d]) => { box('white', x, f - d / 2, w, hh, d, h); box('#5c9440', x, f - d / 2, w - 1, 0.6, d - 1, h + hh); return h + hh; }, 0); foot(x, f, 18, 15); }
  moved(56, 25, () => { const x = 24, f = -1, z = f - 8;  // office block with a roof frame
    box('blue', x, z, 18, 24, 15); box('#2b3440', x, z, 19, 1, 16, 24); box('#2b3440', x - 8, z, 0.8, 4, 15, 25); box('#2b3440', x + 8, z, 0.8, 4, 15, 25); box('#2b3440', x, z, 17, 0.8, 15, 29); foot(x, f, 18, 15); });

  /* ---- 5 normal buildings with shop fronts ---- */
  const shops = [['CAFE', 'brick', '#d9483b', 3, -24, -25], ['BOOKS', 'cream', '#2f7d5b', 4, -48, 28], ['PHARMACY', 'white', '#2573c2', 3, 80, -28], ['MARKET', 'sand', '#e0922f', 2, 48, -25.5], ['TAILOR', 'brick', '#7a4a9e', 4, 80, 52]];
  const signs = []; let gateSign = null;
  shops.forEach(([name, style, accent, floors, x, front]) => {
    const w = 15, d = 11, h = floors * CELL;
    box('#2c3945', x, front - d / 2, w - 0.4, 3.4, d - 0.4); box(style, x, front - d / 2, w, h, d, 3.4);
    box('#e9e4da', x, front - d / 2, w + 0.5, 0.5, d + 0.5, 3.4 + h); box(accent, x, front + 0.55, w - 1, 0.25, 1.4, 2.9);
    box('#cfd8dc', x - 4, front - d / 2, 2.4, 1.4, 2.4, 3.9 + h);
    signs.push([name, accent, x, 3.9, front + 0.08, 7, 1.1]);
    foot(x, front, w, d);
  });

  /* ---- architectural detail layer (2026-12-01): podiums, glazed lobbies with canopies, pilasters, floor bands, balconies, rooftop plant.
     Built only from boxes and drums written into flat-colour buckets that already exist, so it adds triangles but no draw calls and no downloads.
     The kit-derived rooftop and shopfront parts (AC units, cornices, door frames) come with the kit-based city pass. ---- */
  const TRIM = '#e9e4da', MET = '#2b3440', GLS = '#2c3945', CON = '#cfd8dc', GRN = '#5c9440', MAST = '#9aa6b2';
  const aroundDrum = (key, x, z, r, n, w, h, d, base) => { for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2; put(key, new THREE.BoxGeometry(w, h, d).translate(0, h / 2, 0), x + Math.cos(a) * r, base, z + Math.sin(a) * r, -a); } };
  /* podium + lobby + canopy on the +Z front of a w x d tower centred (x, z) */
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
  const bands = (x, z, w, d, base, h, every, key = TRIM) => { for (let y = base + every; y < base + h; y += every) box(key, x, z, w + 0.5, 0.34, d + 0.5, y); };
  const roofPlant = (x, z, y, w, d, seed = 0) => {                                      // plant room, AC units, water tank, mast
    box(CON, x - w * 0.18, z + d * 0.1, w * 0.34, 2.4, d * 0.36, y); box(MET, x - w * 0.18, z + d * 0.1, w * 0.36, 0.2, d * 0.38, y + 2.4);
    for (let i = 0; i < 3; i++) box(MET, x + w * 0.15 + i * 1.1, z - d * 0.2, 0.9, 0.7, 0.9, y);
    drum(MAST, x + w * 0.28, z + d * 0.22, 0.8, 0.8, 1.6, y, 10); drum(MAST, x - w * 0.3, z - d * 0.3, 0.07, 0.04, 6 + seed, y);
    box(TRIM, x, z, w, 0.35, d, y - 0.35);                                              // parapet slab under it all
  };
  const balconies = (x, z, w, d, y0, y1, every, n, key = TRIM) => { for (let y = y0; y < y1; y += every) for (let i = 0; i < n; i++) { const u = (i - (n - 1) / 2) * (w / n); box(key, x + u, z + d / 2 + 0.6, 2.6, 0.2, 1.3, y); box(MET, x + u, z + d / 2 + 1.2, 2.6, 0.95, 0.06, y + 0.2); box(MET, x + u - 1.3, z + d / 2 + 0.6, 0.06, 0.95, 1.3, y + 0.2); box(MET, x + u + 1.3, z + d / 2 + 0.6, 0.06, 0.95, 1.3, y + 0.2); } };
  /* 1: blue glass tower with set-backs */
  { const x = -48, z = -34; lobby(x, z, 15, 15); fins(x, z, 15, 15, 4.2, 25.8, 2.5); bands(x, z, 15, 15, 0, 30, 9.6); bands(x, z, 12, 12, 30, 20, 6.4); balconies(x, z, 12, 12, 30, 48, 6.4, 2); roofPlant(x, z, 64.8, 7.6, 7.6, 6); }
  /* 2: round teal tower */
  moved(32, -2, () => { const x = 48, z = -6; drum(CON, x, z, 9.4, 9.4, 4.2); drum(MET, x, z, 10.2, 10.2, 0.28, 4.2); aroundDrum(TRIM, x, z, 8.15, 18, 0.3, 54, 0.5, 4.2); box(GLS, x, z + 8.4, 8, 3.4, 1.4, 0.3); box(MET, x, z + 9.6, 9.2, 0.28, 2.6, 4.2); roofPlant(x, z, 66.6, 5, 5, 4); });
  /* 3: stepped sandstone tower with a spire: balconies on the lower tiers */
  { const x = -24, z = -6; lobby(x, z, 17, 17, 9, 4.6); balconies(x, z, 17, 17, 5.5, 28, 3.2, 3); balconies(x, z + 1.75, 13.5, 13.5, 28, 50, 3.2, 3); fins(x, z, 17, 17, 4.6, 23.4, 3.4, '#f3e3bf'); roofPlant(x, z, 80.7, 4, 4, 2); }
  /* 4: twisting bronze tower: podium, lobby, crown rail */
  { const x = 24, z = -35; lobby(x, z, 12, 12, 8, 4.2); [-1, 1].forEach(sg => { box('#d9a520', x + sg * 5.8, z, 0.3, 1.2, 12.2, 58.4); box('#d9a520', x, z + sg * 5.8, 12.2, 1.2, 0.3, 58.4); }); roofPlant(x, z, 58.4, 6, 6, 5); }
  /* 5: twin slabs: lobbies at the foot of both, a glazed sky bridge, crown fins */
  moved(0, -70, () => { const z = 19; [-4.8, 4.8].forEach((sx, k) => { lobby(sx, z, 6.5, 13, 5, 4.2); fins(sx, z, 6.5, 13, 4.2, k ? 47.8 : 57.8, 1.6, MET); roofPlant(sx, z, k ? 52.9 : 62.9, 5, 9, 4); }); box(GLS, 0, z, 4.2, 3.2, 6.2, 34.4); box(MET, 0, z, 4.4, 0.3, 6.4, 37.6); });
  /* blocks */
  { const x = -24; lobby(x, 26 - 7.5, 18, 15, 9, 4); box(MET, x, 26 - 0.05, 16, 0.25, 0.1, 9.6 + 0.9); }
  moved(56, 25, () => { const x = 24, z = -9; lobby(x, z, 18, 15, 10, 4.2); fins(x, z, 18, 15, 4.2, 19.8, 3, TRIM); bands(x, z, 18, 15, 0, 24, 8); roofPlant(x, z, 29.8, 12, 10, 4); });
  /* shops: storefront mullions, planters, door frames, small upper balconies, roof AC */
  shops.forEach(([name, style, accent, floors, x, front], i) => {
    const w = 15, d = 11, h = floors * CELL;
    for (let u = -w / 2 + 1.3; u < w / 2; u += 1.6) if (Math.abs(u - (i % 2 ? 2.4 : -2.4)) > 0.9) box(MET, x + u, front + 0.1, 0.07, 3.1, 0.1, 0.25);
    box(MET, x + (i % 2 ? 2.4 : -2.4), front + 0.12, 1.5, 0.12, 0.14, 2.7); [-0.8, 0.8].forEach(sg => box(MET, x + (i % 2 ? 2.4 : -2.4) + sg, front + 0.12, 0.12, 2.7, 0.14, 0.25));
    [-1, 1].forEach(sg => { box(CON, x + sg * 5.6, front + 0.9, 1.7, 0.55, 0.7, 0); box(GRN, x + sg * 5.6, front + 0.9, 1.5, 0.15, 0.55, 0.55); });
    if (floors >= 3) { [-1, 1].forEach(sg => { box(TRIM, x + sg * 4, front + 0.55, 2.6, 0.16, 1.1, 3.4 + CELL * 2); box(MET, x + sg * 4, front + 1.08, 2.6, 0.9, 0.05, 3.4 + CELL * 2 + 0.16); }); }
    box(MET, x + 3, front - d + 3, 1.3, 0.8, 1.0, 3.4 + h + 0.5); box(MET, x + 4.6, front - d + 3, 1.0, 0.7, 0.9, 3.4 + h + 0.5);
  });

  /* ---- parked cars and blue-and-white minibuses (reuse colours already drawn, so no extra draw calls) ---- */
  const parked = [];                                       // cars come from the car pack; minibuses stay hand-built
  const PAINT = { '#d9483b': 'red', '#2573c2': 'blue', '#e0922f': 'orange' };
  const vehicle = (x, z, colour, bus) => {
    if (!bus) {
      const model = ['NormalCar1', 'SUV', 'SportsCar', 'NormalCar2', 'SportsCar2'][parked.length % 5];
      parked.push({ model, paint: PAINT[colour], x, y: y + 0.16, z, yaw: Math.PI / 2 });
      solids.push({ x0: x - 2.2, x1: x + 2.2, z0: z - 1.0, z1: z + 1.0 });
      return;
    }
    const w = bus ? 4.6 : 3.8, h = bus ? 1.5 : 0.75, d = 1.8;
    box(colour, x, z, w, h, d, 0.45);
    box('#2b3440', x - (bus ? 0 : 0.25), z, bus ? w - 0.5 : 2, 0.6, d + 0.04, bus ? 1.15 : 1.2);
    if (bus) { box('#e9e4da', x, z, w - 0.2, 0.2, d - 0.1, 1.95); box('#2573c2', x, z, w + 0.04, 0.22, d + 0.06, 0.85); }
    else box(colour, x - 0.25, z, 2.1, 0.12, d, 1.8);
    [-1, 1].forEach(i => [-1, 1].forEach(k => box('#2b3440', x + i * (w / 2 - 0.8), z + k * (d / 2 - 0.1), 0.7, 0.65, 0.3, 0.1)));
    solids.push({ x0: x - w / 2, x1: x + w / 2, z0: z - d / 2, z1: z + d / 2 });
  };
  [[-52, 30.2, '#e9e4da', true], [-18, 33.8, '#d9483b'], [52, 33.8, '#e9e4da', true], [-44, 9.4, '#2573c2'], [-29, -19.2, '#e0922f'],
   [66, 11, '#d9483b'], [66, -17, '#2573c2'], [92, 2, '#e9e4da', true], [-8, -52, '#e0922f']].forEach(v => vehicle(...v));
  placeCars(group, parked, { name: 'cityCars' });

  /* ---- streets and the city sign ---- */
  /* streets: the three cross streets and the two west avenues run up to the JOKACHI court (centre TOWER_REL, drive ring radius 32) and stop there;
     the east side (x 60..100) is served by two avenues. Nothing is drawn through the tower. */
  const T0 = TOWER_REL, RING = 32;
  const hstreet = (x0, x1, z) => { box('#3a3d42', (x0 + x1) / 2, z, x1 - x0, 0.16, 6.4); for (let x = x0 + 4; x <= x1 - 4; x += 8) box('#e8e4d0', x, z, 3.2, 0.18, 0.22); };
  [32, 7.5, -21].forEach(z => { const half = Math.sqrt(Math.max(0, RING * RING - (z - T0.z) * (z - T0.z))), cut = z === 32 ? 28 : half; hstreet(-61, T0.x - cut, z); hstreet(T0.x + cut, 100, z); });
  [-36, -12].forEach(x => box('#3a3d42', x, 0, 5, 0.15, 80));
  box('#3a3d42', 62, 0, 5, 0.15, 90); box('#3a3d42', 98, 0, 5, 0.15, 90);
  /* the drive ring round the tower: a flat ring of tarmac from just outside the tower's own slab (r 27.3) to r 32, open at the entrance */
  put('#3a3d42', new THREE.RingGeometry(27.4, RING, 64, 1, (290 * Math.PI) / 180, (320 * Math.PI) / 180).rotateX(-Math.PI / 2), T0.x, 0.16, T0.z);
  /* the KOPALA CITY gantry moved from the inside of the city (where it faced FIN TOWER across the lawn) to the south entrance of the whole district,
     on the road side of FIN TOWER, so FIN stands inside the sign */
  if (terrainH) {
    const gx = SIGN.x - origin.x, gz = SIGN.z - origin.z, gy = terrainH;
    const post = new THREE.MeshLambertMaterial({ color: new THREE.Color('#2b3440').convertSRGBToLinear() });
    [-10, 10].forEach(sx => { const g = gy(SIGN.x + sx, SIGN.z), m = new THREE.Mesh(new THREE.BoxGeometry(0.8, 8.4, 0.8), post); m.position.set(gx + sx, g + 4.2, gz); group.add(m);
      solids.push({ x0: gx + sx - 0.5, x1: gx + sx + 0.5, z0: gz - 0.5, z1: gz + 0.5 }); });
    const top = Math.max(gy(SIGN.x - 10, SIGN.z), gy(SIGN.x + 10, SIGN.z)) + 8.4; gateSign = [CITY_NAME + ' CITY', '#12324a', gx, top - 1.6, gz, 19, 2.6];
    const bar = new THREE.Mesh(new THREE.BoxGeometry(21, 0.5, 0.7), post); bar.position.set(gx, top - 0.25, gz); group.add(bar);
  }

  /* merge each style into one mesh */
  buckets.forEach((list, key) => {
    const geo = new THREE.BufferGeometry();
    ['position', 'normal', 'uv'].forEach(a => {
      const size = a === 'uv' ? 2 : 3, out = new Float32Array(list.reduce((n, g) => n + g.attributes[a].count * size, 0));
      let o = 0; list.forEach(g => { out.set(g.attributes[a].array, o); o += g.attributes[a].array.length; });
      geo.setAttribute(a, new THREE.BufferAttribute(out, size));
    });
    list.forEach(g => g.dispose());
    const mat = styles[key] || plain.get(key) || plain.set(key, new THREE.MeshLambertMaterial({ color: new THREE.Color(key).convertSRGBToLinear() })).get(key);
    /* road paint and tarmac must win over the town paving underneath, which is itself depth-offset */
    if (key === '#3a3d42' || key === '#e8e4d0') Object.assign(mat, { polygonOffset: true, polygonOffsetFactor: key === '#3a3d42' ? -6 : -8, polygonOffsetUnits: key === '#3a3d42' ? -12 : -16 });
    const mesh = new THREE.Mesh(geo, mat); mesh.position.y = y; mesh.castShadow = mesh.receiveShadow = true; mesh.name = 'city:' + key; group.add(mesh);
  });
  if (gateSign) signs.push(gateSign);
  signs.forEach(([text, colour, x, yy, z, w, h], si) => {
    const c = document.createElement('canvas'); c.width = 512; c.height = Math.round(512 * h / w); const g = c.getContext('2d');
    g.fillStyle = colour; g.fillRect(0, 0, c.width, c.height); g.fillStyle = '#fff'; g.textAlign = 'center'; g.textBaseline = 'middle';
    g.font = 'bold ' + Math.round(c.height * 0.68) + 'px system-ui, sans-serif'; g.fillText(text, c.width / 2, c.height / 2 + 2, c.width - 20);
    const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding;
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: t, side: THREE.DoubleSide }));
    m.position.set(x, (gateSign && si === signs.length - 1 ? 0 : y) + yy, z); group.add(m);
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
