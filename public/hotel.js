/* ==========================================================================
   hotel.js — JOKACHI GRAND SAMFYA: a 5-star hotel on the lake front. Ground floor + 3 floors.
     ground  lobby + reception, lounge, gift shop, restaurant + bar, kitchen, gym, spa
     1, 2    36 guest rooms with bathrooms; lake-side rooms have balconies
     3       conference hall, library lounge, two executive suites, the presidential suite
     core    switchback stairs and a working lift (walk in; buttons, or E = up / Q = down)
     outside arrival court + fountain, parking, infinity pool, loungers, cabanas, braai deck, fire pit, tennis, boardwalk
   Building frame: u = metres south from the north wall (world z), v = metres east from the front wall (world x).
   Everything static is merged into a few vertex-coloured meshes (outside, grounds, one per floor). Furniture comes from
   assets/models/furniture.json (tools/packfurniture.py) and is merged into the same floor meshes.
   Walls are boxes with a height range, so four floors can share the same x,z.
   ========================================================================== */
/* global THREE */
import { poolWaterMaterial, basinMaterial, waterDisc, fountainJets } from './waterfx.js';
import { placeCars } from './cars.js';
import { HOTEL, HOTEL_B as B, HOTEL_POOL as PL, mulberry32, TAU, clamp, smooth } from './config.js';

const FH = 3.8, FLOORS = 4, Y = HOTEL.y, F0 = Y + 0.15, R = 0.28;
const LEN = B.z1 - B.z0, DEP = B.x1 - B.x0, ROOF = F0 + FH * FLOORS;
const STAIR = { u0: 12, um: 16, u1: 20, v0: 2, v1: 7 };           // two flights side by side, landing at v 0..2
const LIFT = { u0: 20.2, u1: 23, v0: 4, v1: 8 };                  // door on the v1 (east) side
const LEVELS = ['Ground floor', 'Floor 1', 'Floor 2', 'Floor 3'];
const C = {
  wall: '#f4ecdc', trim: '#c9a24a', stone: '#d9cdb4', dark: '#2a2f3a', navy: '#18305c', cream: '#efe3c8', marble: '#eee9e0', marble2: '#c7bfb0',
  carpet: '#541022', carpetRoom: '#b9a98e', wood: '#8a5a36', walnut: '#5a3822', white: '#fbfaf6', black: '#17181c', metal: '#9aa1ab', green: '#3f8f45', leaf: '#4da352',
  tile: '#b9d9de', water: '#2f9fd0', basin: '#3f9fc4', paving: '#cdbfa3', road: '#44474e', grass: '#5f9b45', court: '#2f7d6a', sand: '#d9c493', red: '#c0392b', orange: '#e08a2a', glow: '#ffd79a', blue: '#2573c2'
};
const FURN = {                                                    // material of the pack -> colour, per style
  classic: { Wood: '#7a4a2a', DarkWood: '#4a2c1a', DarkBrown: '#4a2c1a', White: '#fbfaf6', Sheets: '#18305c', Sofa: '#e5d6b8', Top: '#f2e7c9', Metal: '#c9a24a', Red: '#8e2438', Vase: '#7fc4d8', Green: '#4da352', Pages: '#efe6d0', Cover2: '#2c6e9b', Cover3: '#3f8f45', Cover4: '#8e2438' }
};
FURN.navy = Object.assign({}, FURN.classic, { Sofa: '#23426f', Sheets: '#e9dcc0' });
FURN.wine = Object.assign({}, FURN.classic, { Sofa: '#7c2438', Sheets: '#7c2438' });

export function createHotel({ scene, terrainH }) {
  const root = new THREE.Group(); root.name = 'hotel'; scene.add(root);
  const rng = mulberry32(90210);
  const tubs = [];                                                // [floor, radius, x, y, z] of indoor tubs
  const walls = [];                                               // {x0,x1,z0,z1,y0,y1}: height-ranged, answered by blockedAt
  const solids = [];                                              // ground things outside: added to the world's ordinary colliders
  const glow = { int: { value: 0.34 }, out: { value: 0.16 } };

  /* ---------- merged vertex-coloured geometry ---------- */
  const buckets = {};
  const bucket = k => buckets[k] || (buckets[k] = { pos: [], nor: [], col: [] });
  const colours = {}; const lin = h => colours[h] || (colours[h] = new THREE.Color(h).convertSRGBToLinear());
  const tmp = new THREE.BoxGeometry(1, 1, 1).toNonIndexed();
  function geo(k, g, colour, m) {
    const gg = g.index ? g.toNonIndexed() : g.clone(); if (m) gg.applyMatrix4(m);
    const b = bucket(k), p = gg.attributes.position.array, n = gg.attributes.normal.array, c = lin(colour);
    const indoor = k.startsWith('int');
    for (let i = 0; i < p.length; i += 3) { const up = indoor && n[i + 1] < -0.5; b.pos.push(p[i], p[i + 1], p[i + 2]); b.nor.push(n[i], n[i + 1], n[i + 2]); b.col.push(c.r * (up ? 2.1 : 1), c.g * (up ? 1.7 : 1), c.b * (up ? 1.6 : 1)); }
    gg.dispose();
  }
  const M = new THREE.Matrix4(), Q = new THREE.Quaternion(), E = new THREE.Euler(), V = new THREE.Vector3(), S = new THREE.Vector3();
  /* world box by centre; y = centre height */
  const box = (k, colour, x, y, z, w, h, d, ry = 0, rz = 0) => geo(k, tmp, colour, M.compose(V.set(x, y, z), Q.setFromEuler(E.set(0, ry, rz, 'YXZ')), S.set(w, h, d)));
  const cyl = (k, colour, x, y, z, rt, rb, h, seg = 14) => geo(k, new THREE.CylinderGeometry(rt, rb, h, seg), colour, M.compose(V.set(x, y, z), Q.identity(), S.set(1, 1, 1)));
  const ball = (k, colour, x, y, z, r, sy = 1) => geo(k, new THREE.SphereGeometry(r, 10, 7), colour, M.compose(V.set(x, y, z), Q.identity(), S.set(1, sy, 1)));
  /* building-frame helpers */
  const wx = v => B.x0 + v, wz = u => B.z0 + u;
  const floorY = k => F0 + FH * k;
  const ub = (k, colour, u0, u1, v0, v1, y0, y1) => box(k, colour, wx((v0 + v1) / 2), (y0 + y1) / 2, wz((u0 + u1) / 2), v1 - v0, y1 - y0, u1 - u0);
  const wallBox = (u0, u1, v0, v1, y0, y1) => walls.push({ x0: wx(v0), x1: wx(v1), z0: wz(u0), z1: wz(u1), y0, y1 });
  const block = (u0, u1, v0, v1, k, h = 1.1) => wallBox(u0, u1, v0, v1, floorY(k), floorY(k) + h);

  /* glass is one see-through mesh */
  const glass = [];
  const pane = (x, y, z, w, h, d) => glass.push([x, y, z, w, h, d]);

  /* a wall on floor k. axis 'u': runs north-south at fixed v. axis 'v': runs east-west at fixed u.
     openings: [from, to, sill, head, glazed] along the running axis. */
  function wall(key, axis, fixed, from, to, k, openings = [], colour = C.wall, t = 0.24, h = FH - 0.2) {
    const y = floorY(k), seg = (a, b, y0, y1, solid = true) => {
      if (b - a < 0.01 || y1 - y0 < 0.01) return;
      if (axis === 'u') { ub(key, colour, a, b, fixed - t / 2, fixed + t / 2, y + y0, y + y1); if (solid) wallBox(a, b, fixed - t / 2, fixed + t / 2, y + y0, y + y1); }
      else { ub(key, colour, fixed - t / 2, fixed + t / 2, a, b, y + y0, y + y1); if (solid) wallBox(fixed - t / 2, fixed + t / 2, a, b, y + y0, y + y1); }
    };
    let at = from;
    openings.slice().sort((p, q) => p[0] - q[0]).forEach(([a, b, sill, head, glazed]) => {
      seg(at, a, 0, h); seg(a, b, 0, sill); seg(a, b, head, h, false);
      if (glazed) {
        const mid = (a + b) / 2, yy = y + (sill + head) / 2;
        if (axis === 'u') { pane(wx(fixed), yy, wz(mid), 0.05, head - sill, b - a); wallBox(a, b, fixed - 0.1, fixed + 0.1, y + sill, y + head); ub(key, C.trim, mid - 0.04, mid + 0.04, fixed - 0.07, fixed + 0.07, y + sill, y + head); }
        else { pane(wx(mid), yy, wz(fixed), b - a, head - sill, 0.05); wallBox(fixed - 0.1, fixed + 0.1, a, b, y + sill, y + head); ub(key, C.trim, fixed - 0.07, fixed + 0.07, mid - 0.04, mid + 0.04, y + sill, y + head); }
      }
      at = b;
    });
    seg(at, to, 0, h);
  }

  /* ---------- things you can use (actions.js shows a button when you stand next to one) ---------- */
  const spots = [], rooms = [];
  const heading = face => ({ e: Math.PI / 2, w: -Math.PI / 2, s: 0, n: Math.PI }[face]);
  const spot = (kind, label, x, y, z, r, seat, face) => spots.push({ kind, label, x, y, z, r, seat, face });
  /* same, in building coordinates: floor k, stand near (u, v); seat = [u, v, height above the floor, facing] */
  const inSpot = (kind, label, k, u, v, r, seat) => spot(kind, label, B.x0 + v, F0 + FH * k, B.z0 + u, r, seat ? { x: B.x0 + seat[1], y: F0 + FH * k + seat[2], z: B.z0 + seat[0], yaw: heading(seat[3]) } : undefined);

  /* ============================ SHELL ============================ */
  const ROOMS_E = Array.from({ length: 10 }, (_, i) => i * 6);
  const ROOMS_W = [0, 6, 24, 30, 36, 42, 48, 54];
  /* floor slabs: leave the stair well and the lift shaft open above the ground */
  for (let k = 0; k <= FLOORS; k++) {
    const y = k < FLOORS ? floorY(k) : ROOF, key = k < FLOORS ? 'int' + k : 'out', col = k === 0 ? C.marble : k === FLOORS ? C.marble2 : C.carpet;
    const slab = (u0, u1, v0, v1) => ub(key, col, u0, u1, v0, v1, y - 0.2, y);
    if (k === 0 || k === FLOORS) slab(0, LEN, 0, DEP);
    else { slab(0, STAIR.u0, 0, DEP); slab(LIFT.u1, LEN, 0, DEP); slab(STAIR.u0, STAIR.u1, STAIR.v1, DEP); slab(STAIR.u1, LIFT.u1, 0, LIFT.v0); slab(STAIR.u1, LIFT.u1, LIFT.v1, DEP); }
    if (k > 0) {                                                     // white ceiling under it, same openings
      const ceil = (u0, u1, v0, v1) => ub('int' + (k - 1), C.white, u0, u1, v0, v1, y - 0.23, y - 0.2);
      ceil(0.2, STAIR.u0, 0.2, DEP - 0.2); ceil(LIFT.u1, LEN - 0.2, 0.2, DEP - 0.2); ceil(STAIR.u0, STAIR.u1, STAIR.v1, DEP - 0.2); ceil(STAIR.u1, LIFT.u1, 0.2, LIFT.v0); ceil(STAIR.u1, LIFT.u1, LIFT.v1, DEP - 0.2);
    }
    /* the gold band that runs round the outside */
    ub('out', k === FLOORS ? C.trim : C.stone, -0.35, 0, -0.35, DEP + 0.35, y - 0.28, y + 0.05); ub('out', k === FLOORS ? C.trim : C.stone, LEN, LEN + 0.35, -0.35, DEP + 0.35, y - 0.28, y + 0.05);
    ub('out', k === FLOORS ? C.trim : C.stone, 0, LEN, -0.35, 0, y - 0.28, y + 0.05); ub('out', k === FLOORS ? C.trim : C.stone, 0, LEN, DEP, DEP + 0.35, y - 0.28, y + 0.05);
  }
  for (let k = 0; k < FLOORS; k++) {
    const win = (a, b) => [a, b, 0.8, 2.9, true], door = (a, b) => [a, b, 0, 2.7, false];
    if (k === 0) {
      wall('out', 'u', 0, 0, LEN, 0, [win(2, 10), win(24.5, 27), door(28, 36), win(37, 41), win(43.5, 49), win(51, 58)]);
      wall('out', 'u', DEP, 0, LEN, 0, [win(2, 10), win(13, 19), win(20.5, 26.5), door(28, 32), win(33.5, 40), win(43, 47), door(48, 51), win(52, 58)]);
      wall('out', 'v', 0, 0, DEP, 0, [win(3, 9), win(15, 21)]); wall('out', 'v', LEN, 0, DEP, 0, [win(10, 22)]);
    } else {
      wall('out', 'u', 0, 0, LEN, k, ROOMS_W.map(u => win(u + 2.9, u + 5.2)).concat([win(13, 15), win(17, 19)]));
      wall('out', 'u', DEP, 0, LEN, k, ROOMS_E.map(u => door(u + 3.7, u + 5.3)).concat(ROOMS_E.map(u => win(u + 0.9, u + 3.1))));
      wall('out', 'v', 0, 0, DEP, k, [win(3, 8), win(16, 21), win(11, 13)]); wall('out', 'v', LEN, 0, DEP, k, [win(3, 8), win(16, 21), win(11, 13)]);
      /* lake-side balconies */
      ROOMS_E.forEach(u => {
        const y = floorY(k);
        ub('out', C.stone, u + 0.4, u + 5.6, DEP, DEP + 1.9, y - 0.18, y);
        ub('out', C.trim, u + 0.4, u + 5.6, DEP + 1.8, DEP + 1.9, y + 1.0, y + 1.08); for (let p = 0.45; p < 5.6; p += 0.5) ub('out', C.metal, u + p, u + p + 0.04, DEP + 1.83, DEP + 1.87, y, y + 1.0);
        [0.4, 5.52].forEach(p => { ub('out', C.trim, u + p, u + p + 0.08, DEP, DEP + 1.9, y + 1.0, y + 1.08); block(u + p, u + p + 0.08, DEP, DEP + 1.9, k); });
        block(u + 0.4, u + 5.6, DEP + 1.8, DEP + 1.9, k);
      });
    }
  }
  /* corner pilasters, parapet, roof plant and the name */
  [[0, 0], [0, DEP], [LEN, 0], [LEN, DEP]].forEach(([u, v]) => ub('out', C.stone, u - 0.45, u + 0.45, v - 0.45, v + 0.45, Y, ROOF + 1.3));
  ub('out', C.wall, 0, LEN, 0, 0.3, ROOF, ROOF + 1.1); ub('out', C.wall, 0, LEN, DEP - 0.3, DEP, ROOF, ROOF + 1.1); ub('out', C.wall, 0, 0.3, 0, DEP, ROOF, ROOF + 1.1); ub('out', C.wall, LEN - 0.3, LEN, 0, DEP, ROOF, ROOF + 1.1);
  ub('out', C.navy, 14, 22, 3, 9, ROOF, ROOF + 2.4); ub('out', C.trim, 13.8, 22.2, 2.8, 9.2, ROOF + 2.4, ROOF + 2.6);
  for (let i = 0; i < 4; i++) ub('out', C.metal, 40 + i * 4, 42.4 + i * 4, 8, 11, ROOF, ROOF + 0.9);

  const signTex = (() => {
    const c = document.createElement('canvas'); c.width = 1536; c.height = 256; const g = c.getContext('2d');
    g.fillStyle = '#10234a'; g.fillRect(0, 0, 1536, 256); g.strokeStyle = '#d9b25a'; g.lineWidth = 10; g.strokeRect(10, 10, 1516, 236);
    g.fillStyle = '#ffe9ae'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.font = '800 104px Georgia, serif'; g.fillText(HOTEL.name, 768, 105, 1440);
    g.font = '54px Georgia, serif'; g.fillStyle = '#d9b25a'; g.fillText('★ ★ ★ ★ ★', 768, 200);
    const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; t.anisotropy = 8; return t;
  })();
  const signMat = new THREE.MeshBasicMaterial({ map: signTex });
  const sign = (x, y, z, w, ry) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, w / 6), signMat); m.position.set(x, y, z); m.rotation.y = ry; root.add(m); };
  sign(B.x0 - 0.4, ROOF + 2.9, wz(32), 26, -Math.PI / 2); sign(B.x1 + 0.4, ROOF + 2.9, wz(32), 26, Math.PI / 2);
  box('out', C.navy, B.x0 - 0.2, ROOF + 2.9, wz(32), 0.3, 4.5, 26.4); box('out', C.navy, B.x1 + 0.2, ROOF + 2.9, wz(32), 0.3, 4.5, 26.4);

  /* porte-cochere: cars drop guests off under it; columns stand clear of the driveway */
  ub('out', C.navy, 22.6, 41.4, -7, 0, F0 + 3.4, F0 + 3.8); ub('out', C.trim, 22.4, 41.6, -7.2, 0, F0 + 3.8, F0 + 3.92); ub('out', C.trim, 22.4, 41.6, -7.2, -7.0, F0 + 3.32, F0 + 3.4);
  ub('out', C.navy, 28, 36, -6.2, 0, F0 + 3.92, F0 + 4.35); ub('out', C.trim, 27.8, 36.2, -6.4, 0, F0 + 4.35, F0 + 4.45);
  [[23.4, -6.4], [40.6, -6.4], [23.4, -1.4], [40.6, -1.4]].forEach(([u, v]) => { cyl('out', C.marble, wx(v), Y + 1.8, wz(u), 0.28, 0.34, 3.6); cyl('out', C.trim, wx(v), Y + 0.15, wz(u), 0.45, 0.5, 0.3); cyl('out', C.trim, wx(v), F0 + 3.28, wz(u), 0.44, 0.3, 0.24); solids.push({ x0: wx(v) - 0.35, x1: wx(v) + 0.35, z0: wz(u) - 0.35, z1: wz(u) + 0.35 }); });
  ub('ground', C.carpet, 30, 34, -2.4, 0, Y + 0.02, Y + 0.085);
  [29.4, 34.6].forEach(u => [-2.2, -0.7].forEach(v => { cyl('ground', C.trim, wx(v), Y + 0.5, wz(u), 0.05, 0.07, 1.0, 8); ball('ground', C.trim, wx(v), Y + 1.05, wz(u), 0.09); }));
  [29.0, 35.0].forEach(u => { cyl('ground', C.marble2, wx(-0.6), Y + 0.4, wz(u), 0.42, 0.3, 0.8, 12); ball('ground', C.leaf, wx(-0.6), Y + 1.15, wz(u), 0.48, 1.35); solids.push({ x0: wx(-0.6) - 0.4, x1: wx(-0.6) + 0.4, z0: wz(u) - 0.4, z1: wz(u) + 0.4 }); });

  /* ============================ STAIRS ============================ */
  for (let k = 0; k < FLOORS - 1; k++) {
    const y = floorY(k), key = 'int' + k, run = (STAIR.v1 - STAIR.v0) / 10;
    for (let i = 0; i < 10; i++) {
      const hi = (i + 1) * 0.19;
      ub(key, C.marble, STAIR.u0 + 0.15, STAIR.um - 0.1, STAIR.v1 - (i + 1) * run, STAIR.v1 - i * run, y + hi - 0.3, y + hi);
      ub(key, C.marble, STAIR.um + 0.1, STAIR.u1 - 0.15, STAIR.v0 + i * run, STAIR.v0 + (i + 1) * run, y + 1.9 + hi - 0.3, y + 1.9 + hi);
      const a = STAIR.v1 - (i + 1) * run, b = STAIR.v1 - i * run; ub(key, C.navy, STAIR.um - 0.05, STAIR.um + 0.05, a, b, y, y + Math.max(hi, 1.9 + (10 - i) * 0.19 - 0.3) + 0.95); ub(key, C.trim, STAIR.um - 0.08, STAIR.um + 0.08, a, b, y + Math.max(hi, 1.9 + (10 - i) * 0.19 - 0.3) + 0.95, y + Math.max(hi, 1.9 + (10 - i) * 0.19 - 0.3) + 1.02);
    }
    ub(key, C.marble2, STAIR.u0, STAIR.u1, 0.15, STAIR.v0, y + 1.7, y + 1.9);
  }
  wallBox(STAIR.um - 0.08, STAIR.um + 0.08, STAIR.v0, STAIR.v1, F0, ROOF);                       // hand rail between the flights
  wallBox(STAIR.um, STAIR.u1, STAIR.v1 - 0.1, STAIR.v1 + 0.05, F0, F0 + 1.5);                     // no walking under the upper flight
  wallBox(STAIR.u0, STAIR.um, STAIR.v1 - 0.1, STAIR.v1 + 0.05, floorY(3), floorY(3) + 1.2);        // rail at the top
  ub('int3', C.trim, STAIR.u0, STAIR.um, STAIR.v1 - 0.06, STAIR.v1 + 0.02, floorY(3) + 1.0, floorY(3) + 1.08);
  for (let k = 0; k < FLOORS; k++) { wall('int' + k, 'v', STAIR.u0, 0.2, 10.4, k, [], C.cream, 0.2, FH); wall('int' + k, 'v', STAIR.u1 + 0.05, 0.2, LIFT.v1, k, [], C.cream, 0.2, FH); }

  /* ============================ LIFT ============================ */
  for (let k = 0; k < FLOORS; k++) {
    const y = floorY(k);
    wall('int' + k, 'v', LIFT.u1, 0.2, LIFT.v1, k, [], C.navy, 0.2, FH);
    wall('int' + k, 'u', LIFT.v0, LIFT.u0, LIFT.u1, k, [], C.navy, 0.2, FH);
    wall('int' + k, 'u', LIFT.v1, LIFT.u0, LIFT.u1, k, [[LIFT.u0 + 0.4, LIFT.u1 - 0.4, 0, 2.5, false]], C.navy, 0.2, FH);
    ub('int' + k, C.trim, LIFT.u0 + 0.3, LIFT.u1 - 0.3, LIFT.v1 + 0.08, LIFT.v1 + 0.14, y + 2.5, y + 2.65);
  }
  const liftMat = c => new THREE.MeshLambertMaterial({ color: lin(c), emissive: lin(c).clone().multiplyScalar(0.4) });
  const mesh = (w, h, d, c, parent) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), liftMat(c)); parent.add(m); return m; };
  const car = new THREE.Group(); root.add(car);
  const cw = LIFT.v1 - LIFT.v0 - 0.4, cd = LIFT.u1 - LIFT.u0 - 0.3;
  car.position.set(wx((LIFT.v0 + LIFT.v1) / 2), floorY(0), wz((LIFT.u0 + LIFT.u1) / 2));
  mesh(cw, 0.1, cd, C.walnut, car).position.y = -0.04; mesh(cw, 0.08, cd, C.white, car).position.y = 2.7;
  mesh(0.06, 2.7, cd, C.walnut, car).position.set(-cw / 2, 1.35, 0); [-1, 1].forEach(s => mesh(cw, 2.7, 0.06, C.walnut, car).position.set(0, 1.35, s * cd / 2));
  mesh(0.04, 0.06, cd - 0.2, C.trim, car).position.set(-cw / 2 + 0.07, 1.0, 0);
  const bulb = new THREE.Mesh(new THREE.BoxGeometry(0.8, 0.04, 0.8), new THREE.MeshBasicMaterial({ color: 0xfff0c8 })); bulb.position.y = 2.65; car.add(bulb);
  const doorW = (LIFT.u1 - LIFT.u0 - 0.8) / 2, doorMid = wz((LIFT.u0 + LIFT.u1) / 2);
  const doors = Array.from({ length: FLOORS }, (_, k) => [-1, 1].map(s => { const m = mesh(0.08, 2.5, doorW, C.metal, root); m.position.set(wx(LIFT.v1), floorY(k) + 1.25, doorMid + s * doorW / 2); m.userData.s = s; return m; }));
  const lift = { y: floorY(0), at: 0, to: 0, open: 0, wait: 0, call: 0 };

  const panel = document.createElement('div');
  panel.setAttribute('role', 'group'); panel.setAttribute('aria-label', 'Lift buttons');
  panel.style.cssText = 'position:fixed;left:50%;bottom:max(18px,env(safe-area-inset-bottom));transform:translateX(-50%);z-index:30;display:none;gap:8px;align-items:center;padding:8px 12px;border-radius:999px;background:#10234aee;border:1px solid #d9b25a;color:#ffe9ae;font:700 13px system-ui,sans-serif;white-space:nowrap';
  panel.append('LIFT');
  const buttons = LEVELS.map((n, k) => {
    const b = document.createElement('button'); b.type = 'button'; b.textContent = k ? String(k) : 'G'; b.title = n;
    b.style.cssText = 'width:40px;height:40px;border-radius:50%;border:2px solid #d9b25a;background:transparent;color:#ffe9ae;font:800 16px system-ui,sans-serif;cursor:pointer';
    b.addEventListener('click', () => send(k)); panel.appendChild(b); return b;
  });
  ['pointerdown', 'pointerup', 'click', 'touchstart', 'touchend'].forEach(ev => panel.addEventListener(ev, e => e.stopPropagation()));
  document.body.appendChild(panel);
  function send(k) { if (k >= 0 && k < FLOORS) lift.to = k; }
  let riding = false;
  window.addEventListener('keydown', e => {
    if (!riding || /^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) return;
    if (e.code === 'KeyE') send(Math.min(FLOORS - 1, lift.to + 1)); else if (e.code === 'KeyQ') send(Math.max(0, lift.to - 1));
  });

  /* ---------- wayfinding ---------- */
  const labels = [];
  function label(text, k, u, v, face, h = 2.75, w = 1.7) {
    const c = document.createElement('canvas'); c.width = 512; c.height = 128; const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; t.anisotropy = 4;
    const paint = words => { const g = c.getContext('2d'); g.fillStyle = '#10234a'; g.fillRect(0, 0, 512, 128); g.strokeStyle = '#d9b25a'; g.lineWidth = 8; g.strokeRect(6, 6, 500, 116);
      g.fillStyle = '#ffe9ae'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.font = '700 58px Georgia, serif'; g.fillText(words, 256, 66, 470); t.needsUpdate = true; };
    paint(text);
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, w / 4), new THREE.MeshBasicMaterial({ map: t }));
    m.position.set(wx(v), floorY(k) + h, wz(u)); m.rotation.y = { e: Math.PI / 2, w: -Math.PI / 2, s: 0, n: Math.PI }[face]; m.userData.k = k; m.userData.paint = paint; m.userData.text = text; root.add(m); labels.push(m); return m;
  }
  for (let k = 0; k < FLOORS; k++) label('LIFT · ' + (k || 'G'), k, (LIFT.u0 + LIFT.u1) / 2, LIFT.v1 + 0.16, 'e', 2.95, 1.6);
  for (let k = 0; k < FLOORS; k++) label(k < FLOORS - 1 ? 'STAIRS ▲' : 'STAIRS ▼', k, (STAIR.u0 + STAIR.um) / 2, STAIR.v1 + 0.1, 'e', 3.0, 1.5);
  label('RECEPTION', 0, 41.5, 4.4, 'n', 3.0, 2.6); label('GIFT SHOP', 0, 15.2, 14.6, 'e', 2.7, 2.2);
  label('RESTAURANT & BAR', 0, 41.84, 13, 'n', 3.3, 3.4); label('GYM', 0, 11.84, 15.5, 's', 3.15); label('GYM', 0, 12.16, 15.5, 's', 3.15);
  label('SPA', 0, 12.12, 9.5, 's', 3.05); label('CONFERENCE HALL', 3, 11, 13.38, 'w', 3.0, 2.6); label('PRESIDENTIAL SUITE', 3, 34, 13.38, 'w', 3.0, 2.8); label('LIBRARY', 3, 31, 10.62, 'e', 3.0, 2);

  /* ============================ ROOMS ============================ */
  const placed = [];                                              // furniture to add once the pack has arrived
  /* name, floor, u, v, y offset, facing ('n' 's' 'e' 'w'), scale, style, solid */
  const YAW = { e: 0, w: Math.PI, s: -Math.PI / 2, n: Math.PI / 2 };   // the pack's fronts face +x
  function put(name, k, u, v, face = 'e', scale = 1.2, style = 'classic', dy = 0, solid = true) { placed.push({ name, k, u, v, face, scale, style, dy, solid }); }
  const lampAt = (k, u, v) => { put('Lamp', k, u, v, 'e', 1.35, 'classic', 0, false); ball('int' + k, C.glow, wx(v), floorY(k) + 1.36, wz(u), 0.13); };
  const plant = (k, u, v, s = 1) => { const y = floorY(k); cyl('int' + k, C.white, wx(v), y + 0.25 * s, wz(u), 0.24 * s, 0.18 * s, 0.5 * s, 10); ball('int' + k, C.leaf, wx(v), y + 0.85 * s, wz(u), 0.42 * s, 1.3); ball('int' + k, C.green, wx(v + 0.15 * s), y + 1.2 * s, wz(u - 0.1 * s), 0.27 * s, 1.3); block(u - 0.25, u + 0.25, v - 0.25, v + 0.25, k); };
  const rug = (k, u0, u1, v0, v1, c = C.navy) => { ub('int' + k, C.trim, u0, u1, v0, v1, floorY(k), floorY(k) + 0.015); ub('int' + k, c, u0 + 0.15, u1 - 0.15, v0 + 0.15, v1 - 0.15, floorY(k), floorY(k) + 0.025); };
  const counter = (k, u0, u1, v0, v1, body = C.walnut, top = C.marble, h = 1.05) => { const y = floorY(k); ub('int' + k, body, u0, u1, v0, v1, y, y + h); ub('int' + k, top, u0 - 0.06, u1 + 0.06, v0 - 0.06, v1 + 0.06, y + h, y + h + 0.08); block(u0, u1, v0, v1, k); };
  const art = (k, axis, fixed, at, colour) => { const y = floorY(k) + 1.9; if (axis === 'v') { ub('int' + k, C.trim, fixed - 0.03, fixed + 0.03, at - 0.8, at + 0.8, y - 0.55, y + 0.55); ub('int' + k, colour, fixed - 0.045, fixed + 0.045, at - 0.68, at + 0.68, y - 0.43, y + 0.43); } else { ub('int' + k, C.trim, at - 0.8, at + 0.8, fixed - 0.03, fixed + 0.03, y - 0.55, y + 0.55); ub('int' + k, colour, at - 0.68, at + 0.68, fixed - 0.045, fixed + 0.045, y - 0.43, y + 0.43); } };
  const chandelier = (k, u, v, r = 0.9, drop = 0.7) => { const y = floorY(k) + FH - 0.2, x = wx(v), z = wz(u); cyl('int' + k, C.trim, x, y - drop / 2, z, 0.025, 0.025, drop, 6); cyl('int' + k, C.trim, x, y - drop, z, r, r, 0.06, 18); for (let i = 0; i < 10; i++) { const a = i / 10 * TAU; ball('int' + k, C.glow, x + Math.cos(a) * r, y - drop - 0.14, z + Math.sin(a) * r, 0.09, 1.6); } ball('int' + k, C.glow, x, y - drop - 0.25, z, 0.17, 1.5); };

  function bathroom(k, u0, u1, v0, v1, faceDoor) {                // walls are built by the caller; this fills it
    const y = floorY(k), key = 'int' + k;
    ub(key, C.tile, u0, u1, v0, v1, y, y + 0.03);
    /* tub along the far (south) wall */
    ub(key, C.white, u1 - 1.0, u1 - 0.15, v0 + 0.2, v1 - 0.2, y, y + 0.55); inSpot('soak', 'Take a bath', k, u1 - 1.35, (v0 + v1) / 2, 1.1, [u1 - 0.58, (v0 + v1) / 2, 0.55, 'n']); ub(key, C.water, u1 - 0.9, u1 - 0.25, v0 + 0.32, v1 - 0.32, y + 0.5, y + 0.565); block(u1 - 1.0, u1 - 0.15, v0 + 0.2, v1 - 0.2, k, 0.7);
    const vm = faceDoor > 0 ? v0 + 0.35 : v1 - 0.35;
    ub(key, C.white, u0 + 0.2, u0 + 0.7, vm - 0.25, vm + 0.25, y, y + 0.42); ub(key, C.white, u0 + 0.2, u0 + 0.35, vm - 0.27, vm + 0.27, y + 0.42, y + 0.85);
    ub(key, C.walnut, u0 + 1.2, u0 + 2.1, vm - 0.25, vm + 0.25, y, y + 0.8); ub(key, C.marble, u0 + 1.17, u0 + 2.13, vm - 0.28, vm + 0.28, y + 0.8, y + 0.87); ub(key, C.tile, u0 + 1.3, u0 + 2.0, vm - (faceDoor > 0 ? 0.27 : -0.23), vm - (faceDoor > 0 ? 0.23 : -0.27), y + 1.15, y + 2.05);
  }

  /* a standard room: 6 m wide, 10.5 m from corridor to window. side +1 = lake (east), -1 = town (west) */
  function guestRoom(k, u0, side, n) {
    const vAt = a => side > 0 ? 13.5 + a : 10.5 - a, key = 'int' + k, y = floorY(k), toWin = side > 0 ? 'e' : 'w', toDoor = side > 0 ? 'w' : 'e', style = ['navy', 'classic', 'wine'][n % 3];
    const vr = (a0, a1) => [Math.min(vAt(a0), vAt(a1)), Math.max(vAt(a0), vAt(a1))];
    ub(key, C.carpetRoom, u0 + 0.12, u0 + 5.88, ...vr(0.12, 10.35), y, y + 0.012);
    /* bathroom in the corner by the door */
    wall(key, 'v', u0 + 2.5, ...vr(0.1, 3.2), k, [], C.cream, 0.12, FH - 0.2);
    wall(key, 'u', vAt(3.2), u0 + 2.5, u0 + 6, k, [[u0 + 2.8, u0 + 3.9, 0, 2.4, false]], C.cream, 0.12, FH - 0.2);
    bathroom(k, u0 + 2.55, u0 + 5.9, ...vr(0.12, 3.14), side);
    /* bed with its head on the north wall */
    put('BedKing', k, u0 + 1.2, vAt(5.9), 's', 1.5, style);
    [4.5, 7.3].forEach(a => { ub(key, C.walnut, u0 + 0.15, u0 + 0.65, ...vr(a - 0.25, a + 0.25), y, y + 0.55); ball(key, C.glow, wx(vAt(a)), y + 0.78, wz(u0 + 0.4), 0.13); });
    rug(k, u0 + 0.5, u0 + 3.4, ...vr(4.4, 7.6), style === 'navy' ? C.navy : C.carpet);
    if (u0 === 0) ub(key, C.cream, u0 + 0.06, u0 + 0.11, ...vr(4.0, 7.8), y, y + 3.1);          // end rooms: the north side is glass, so the bed and picture get a solid panel
    art(k, 'v', u0 + 0.14, vAt(5.9), [C.blue, C.orange, C.court][n % 3]);
    put(n % 2 ? 'Closet' : 'Closet2', k, u0 + 5.55, vAt(4.0), 'n', 1.35);
    /* TV wall + desk */
    ub(key, C.walnut, u0 + 5.45, u0 + 5.9, ...vr(5.0, 6.8), y, y + 0.6); block(u0 + 5.45, u0 + 5.9, ...vr(5.0, 6.8), k);
    ub(key, C.black, u0 + 5.8, u0 + 5.86, ...vr(5.1, 6.7), y + 1.1, y + 2.0);
    ub(key, C.walnut, u0 + 5.2, u0 + 5.9, ...vr(7.5, 8.7), y + 0.72, y + 0.8); put('ChairCushioned', k, u0 + 4.7, vAt(8.1), 's', 1.05, style);
    /* sitting corner at the window */
    put('Sofa', k, u0 + 0.75, vAt(9.0), 's', 1.15, style); put('CoffeeTable', k, u0 + 1.9, vAt(9.1), 'e', 0.85, style); put('Vase2', k, u0 + 1.9, vAt(9.1), 'e', 1, style, 0.24, false);
    lampAt(k, u0 + 0.45, vAt(10.1)); plant(k, u0 + 5.5, vAt(9.9), 0.8);
    ub(key, C.cream, u0 + 0.15, u0 + 0.75, ...vr(10.26, 10.36), y, y + 3.1); ub(key, C.cream, u0 + 5.25, u0 + 5.85, ...vr(10.26, 10.36), y, y + 3.1);   // curtains
    if (side > 0) { put('ChairHandle', k, u0 + 1.4, DEP + 1.0, 'e', 1.05, style); put('ChairHandle', k, u0 + 2.9, DEP + 1.0, 'e', 1.05, style); put('Stool', k, u0 + 2.15, DEP + 1.0, 'e', 0.8); }
    void toWin; void toDoor;
  }

  /* floors 1 and 2: corridor, 18 rooms each */
  for (let k = 1; k <= 2; k++) {
    const key = 'int' + k, door = u => [u + 0.7, u + 2.1, 0, 2.5, false];
    wall(key, 'u', 13.5, 0, LEN, k, ROOMS_E.map(door), C.wall, 0.18);
    wall(key, 'u', 10.5, 0, STAIR.u0, k, [door(0), door(6)], C.wall, 0.18);
    wall(key, 'u', 10.5, 24, LEN, k, ROOMS_W.slice(2).map(door), C.wall, 0.18);
    ROOMS_E.slice(1).forEach(u => wall(key, 'v', u, 13.5, DEP, k, [], C.wall, 0.18));
    [6, 30, 36, 42, 48, 54].forEach(u => wall(key, 'v', u, 0, 10.5, k, [], C.wall, 0.18));
    wall(key, 'v', 24, 0, 10.5, k, [], C.wall, 0.18);
    ROOMS_E.forEach((u, i) => guestRoom(k, u, 1, i + k));
    ROOMS_W.forEach((u, i) => guestRoom(k, u, -1, i + k + 1));
    const room = (u, side, no) => {
      const id = 'r' + no, y = floorY(k), v = side > 0 ? 15 : 9;
      rooms.push({ id, name: String(no), x: wx(v), y, z: wz(u + 1.4), yaw: side > 0 ? -Math.PI / 2 : Math.PI / 2, sign: label(String(no), k, u + 1.4, side > 0 ? 13.38 : 10.62, side > 0 ? 'w' : 'e', 2.8, 1.2) });
    };
    ROOMS_E.forEach((u, i) => room(u, 1, k * 100 + i + 1));
    ROOMS_W.forEach((u, i) => room(u, -1, k * 100 + 11 + i));
    for (let u = 3; u < LEN; u += 9) { ball(key, C.glow, wx(12), floorY(k) + 3.45, wz(u), 0.2, 0.4); }
    rug(k, 0.5, LEN - 0.5, 11.2, 12.8, C.navy);
    plant(k, 0.6, 12); plant(k, LEN - 0.6, 12);
    put('SofaDouble', k, 23.2, 9.2, 'n', 1.1, 'navy', 0, false);
  }

  rooms.push({ id: 'pres', name: 'the Presidential Suite', x: wx(17), y: floorY(3), z: wz(33), yaw: 0, sign: null });

  /* floor 3 */
  {
    const k = 3, key = 'int3', y = floorY(3), d2 = (a, b) => [a, b, 0, 2.6, false];
    wall(key, 'u', 13.5, 0, LEN, k, [d2(10, 12), d2(24, 26), d2(33, 35)], C.wall, 0.18);
    wall(key, 'u', 10.5, 0, STAIR.u0, k, [d2(8, 10)], C.wall, 0.18);
    wall(key, 'u', 10.5, 24, LEN, k, [d2(28, 34), d2(44, 46)], C.wall, 0.18);
    wall(key, 'v', 30, 13.5, DEP, k, [], C.wall, 0.18); wall(key, 'v', 24, 0, 10.5, k, [], C.wall, 0.18); wall(key, 'v', 42, 0, 10.5, k, [], C.wall, 0.18);
    rug(k, 0.5, LEN - 0.5, 11.2, 12.8, C.carpet);
    /* conference hall */
    counter(k, 6, 22, 17.6, 19.4, C.walnut, C.walnut, 0.72);
    for (let u = 7; u <= 21.5; u += 1.8) { put('ChairCushioned', k, u, 16.8, 'e', 1.15, 'navy'); put('ChairCushioned', k, u, 20.2, 'w', 1.15, 'navy'); ub(key, C.black, u - 0.2, u + 0.2, 18.0, 18.3, y + 0.8, y + 1.05); }
    ub(key, C.black, 0.2, 0.3, 15.5, 22, y + 0.9, y + 3.0); ub(key, C.blue, 0.3, 0.34, 15.8, 21.7, y + 1.1, y + 2.8);
    chandelier(k, 14, 18.5, 0.8, 0.5); plant(k, 29, 23); plant(k, 29, 14.5); plant(k, 1.2, 23);
    /* library + business lounge */
    [25.5, 27.2, 36.8, 38.6, 40.4].forEach(u => put('BookCaseLargeBooks', k, u, 0.55, 'e', 1.3));
    [28, 36].forEach(u => { put('Sofa', k, u, 4.2, 's', 1.2, 'wine'); put('Sofa', k, u, 7.4, 'n', 1.2, 'wine'); put('CoffeeTable2', k, u, 5.8, 'e', 1.1); lampAt(k, u + 1.4, 4.2); });
    rug(k, 26, 40, 3.2, 8.4, C.navy); chandelier(k, 32, 5.8, 0.7, 0.5);
    /* presidential suite: lounge, dining, bedroom, spa bathroom */
    wall(key, 'v', 44, 13.5, DEP, k, [d2(17, 19)], C.cream, 0.18); wall(key, 'v', 54, 13.5, DEP, k, [d2(17, 19)], C.cream, 0.18);
    rug(k, 31, 43, 14.5, 23, C.carpet);
    put('SofaLong', k, 34, 21, 'e', 1.35, 'classic'); put('SofaDouble', k, 38.5, 21, 'w', 1.35, 'classic'); put('CoffeeTable', k, 36.4, 21, 'e', 1.3); put('Vase', k, 36.4, 21, 'e', 1.2, 'classic', 0.37, false);
    ub(key, C.black, 30.2, 30.3, 18, 23, y + 1.0, y + 2.6);
    put('Table', k, 38, 16, 'e', 1.5); [[36.6, 16, 's'], [39.4, 16, 'n'], [38, 14.8, 'e'], [38, 17.3, 'w']].forEach(([u, v, f]) => put('ChairCushioned', k, u, v, f, 1.15, 'wine'));
    chandelier(k, 36.5, 19, 1.1, 0.5); lampAt(k, 31, 23.2); plant(k, 43, 23, 1.2); plant(k, 31, 14.6, 1.2);
    put('BedKing', k, 47, 19.5, 's', 1.8, 'navy'); rug(k, 45, 50.5, 16.8, 22.4, C.navy); [18, 21].forEach(v => { ub(key, C.walnut, 44.15, 44.8, v - 0.3 + (v > 19 ? 0.2 : -0.2), v + 0.3 + (v > 19 ? 0.2 : -0.2), y, y + 0.6); });
    put('Closet', k, 52, 14.2, 's', 1.6); put('Closet', k, 50.8, 14.2, 's', 1.6); put('Sofa', k, 52, 22, 'n', 1.2); chandelier(k, 49, 19, 0.7, 0.4);
    ub(key, C.tile, 54.1, 59.8, 13.6, 23.8, y, y + 0.03);
    cyl(key, C.white, wx(20.5), y + 0.35, wz(57), 1.7, 1.55, 0.7, 24); tubs.push([k, 1.45, wx(20.5), y + 0.725, wz(57)]); block(55.4, 58.6, 18.9, 22.1, k, 0.8);
    counter(k, 55, 59, 13.8, 14.5, C.walnut, C.marble, 0.8); ub(key, C.tile, 55.2, 58.8, 13.62, 13.68, y + 1.1, y + 2.3); plant(k, 59.2, 23.2);
    /* two executive suites on the town side */
    [[0, 12], [42, LEN]].forEach(([a, b], i) => {
      const m = a + (b - a) / 2;
      put('BedKing', k, a + 1.6, 4.5, 's', 1.65, i ? 'wine' : 'navy'); rug(k, a + 0.8, a + 4.8, 2.4, 6.8);
      put('Closet2', k, a + 0.7, 8.6, 'e', 1.5); put('SofaDouble', k, m + 3.2, 2, 's', 1.25, i ? 'wine' : 'navy'); put('CoffeeTable', k, m + 3.2, 3.6, 's', 1);
      put('Table', k, b - 2.4, 7.6, 'e', 1); put('ChairCushioned', k, b - 3.4, 7.6, 's', 1.1); put('ChairCushioned', k, b - 1.4, 7.6, 'n', 1.1);
      lampAt(k, a + 0.6, 1.2); plant(k, b - 0.8, 0.9); chandelier(k, m, 5, 0.6, 0.4);
      put('BookCaseBooks', k, b - 0.45, 4.5, 'n', 1.25);
    });
  }

  /* ---------- ground floor ---------- */
  {
    const k = 0, key = 'int0', y = floorY(0);
    /* lobby */
    rug(k, 28, 36, 0.4, 14, C.carpet);
    chandelier(k, 32, 9, 1.5, 0.6); chandelier(k, 32, 17.5, 1.1, 0.6);
    [[27, 13], [37, 13], [27, 20], [37, 20]].forEach(([u, v]) => { cyl(key, C.marble, wx(v), y + 1.8, wz(u), 0.32, 0.32, 3.6); cyl(key, C.trim, wx(v), y + 3.4, wz(u), 0.45, 0.34, 0.25); cyl(key, C.trim, wx(v), y + 0.15, wz(u), 0.42, 0.45, 0.3); block(u - 0.35, u + 0.35, v - 0.35, v + 0.35, 0, 3); });
    counter(k, 38.6, 39.5, 3, 9, C.navy, C.marble, 1.1); ub(key, C.trim, 38.55, 38.6, 3, 9, y + 0.35, y + 0.45);
    ub(key, C.walnut, 41.6, 41.85, 2, 6.8, y, y + 3.2); ub(key, C.trim, 41.52, 41.6, 3, 5.8, y + 2.0, y + 2.8);
    [4, 7].forEach(v => ub(key, C.black, 39.0, 39.3, v - 0.25, v + 0.25, y + 1.2, y + 1.55));
    /* lounge by the lake windows */
    [[16.5, 19.5], [23.5, 19.5]].forEach(([u, v]) => { rug(k, u - 2.6, u + 2.6, v - 3, v + 3); put('SofaDouble', k, u - 1.8, v, 's', 1.3, 'classic'); put('SofaDouble', k, u + 1.8, v, 'n', 1.3, 'classic'); put('CoffeeTable', k, u, v, 'e', 1.15); put('Vase', k, u, v, 'e', 1.1, 'classic', 0.33, false); lampAt(k, u - 2.3, v + 2.4); });
    plant(k, 13, 23.2, 1.4); plant(k, 27.2, 23.3, 1.2); plant(k, 25, 1.2, 1.4); plant(k, 37.3, 1.1, 1.4); plant(k, 25, 10, 1.2);
    /* gift shop corner */
    [13, 15.5].forEach(u => put('BookCase', k, u, 10.2, 'e', 1.2, 'classic', 0, true));
    counter(k, 13, 17, 13.8, 14.5, C.walnut, C.marble);
    for (let i = 0; i < 6; i++) put(i % 2 ? 'Vase' : 'Vase2', k, 13.4 + i * 0.65, 14.15, 'e', 1, 'classic', 1.13, false);
    art(k, 'u', 0.2, 26, C.blue);
    /* restaurant + bar (south), kitchen behind */
    wall(key, 'v', 42, 0.2, DEP - 0.2, 0, [[9, 17, 0, 3.0, false]], C.cream);
    wall(key, 'u', 7.5, 42, LEN, 0, [[44, 46, 0, 2.6, false]], C.cream, 0.18);
    ub(key, C.walnut, 42.1, 59.8, 7.6, 23.8, y, y + 0.014);
    for (let u = 45.5; u <= 57; u += 5.5) for (const v of [16.5, 21]) {
      put('Table', k, u, v, 'e', 1.15); ub(key, C.white, u - 0.6, u + 0.6, v - 0.65, v + 0.65, y + 0.715, y + 0.735); put('Vase2', k, u, v, 'e', 0.8, 'classic', 0.74, false); ball(key, C.red, wx(v), y + 1.06, wz(u), 0.07);
      put('ChairCushioned', k, u - 1.1, v, 's', 1.05, 'wine'); put('ChairCushioned', k, u + 1.1, v, 'n', 1.05, 'wine');
    }
    chandelier(k, 48, 18.5, 0.8, 0.6); chandelier(k, 56, 18.5, 0.8, 0.6);
    counter(k, 48, 57, 10.2, 11.1, C.walnut, C.marble, 1.1);
    for (let u = 49; u <= 56.5; u += 1.5) put('Stool', k, u, 11.9, 'e', 1.35);
    ub(key, C.walnut, 48, 57, 7.62, 8.0, y, y + 2.6); for (let u = 48.4; u < 56.8; u += 0.34) for (const h of [1.2, 1.75, 2.3]) cyl(key, [C.green, C.orange, C.red, C.blue, C.trim][(rng() * 5) | 0], wx(8.1), y + h, wz(u), 0.06, 0.07, 0.34, 6);
    /* kitchen */
    ub(key, C.tile, 42.1, 59.8, 0.2, 7.4, y, y + 0.02);
    counter(k, 47, 59.5, 0.35, 1.2, C.metal, C.marble2, 0.9); counter(k, 49, 56, 3.4, 4.8, C.metal, C.metal, 0.9);
    for (let u = 48; u < 52; u += 0.8) cyl(key, C.black, wx(0.75), y + 1.0, wz(u), 0.24, 0.24, 0.04, 10);
    cyl(key, C.metal, wx(0.75), y + 1.16, wz(48), 0.22, 0.2, 0.3, 12); ub(key, C.metal, 58, 59.6, 5.6, 7.2, y, y + 2.3); ub(key, C.metal, 47, 52, 0.25, 1.4, y + 2.2, y + 2.8);
    /* gym (lake side) and spa (town side) */
    wall(key, 'v', STAIR.u0, 10.4, DEP - 0.2, 0, [[14, 17, 0, 2.8, false]], C.cream);
    wall(key, 'u', 12, 0.2, 12, 0, [[8.5, 10.5, 0, 2.7, false]], C.cream, 0.18);
    ub(key, C.dark, 0.2, 11.8, 12.2, 23.8, y, y + 0.02);
    for (let i = 0; i < 4; i++) { const u = 1.6 + i * 2.3; ub(key, C.black, u - 0.45, u + 0.45, 20.8, 22.8, y, y + 0.24); ub(key, C.metal, u - 0.45, u - 0.39, 22.6, 22.7, y, y + 1.2); ub(key, C.metal, u + 0.39, u + 0.45, 22.6, 22.7, y, y + 1.2); ub(key, C.red, u - 0.45, u + 0.45, 22.55, 22.7, y + 1.15, y + 1.35); block(u - 0.45, u + 0.45, 20.8, 22.8, 0); }
    for (let i = 0; i < 3; i++) { const u = 2.5 + i * 3; ub(key, C.navy, u - 0.3, u + 0.3, 15.5, 17.3, y + 0.35, y + 0.55); ub(key, C.metal, u - 0.1, u + 0.1, 15.7, 17.1, y, y + 0.35); ub(key, C.metal, u - 0.9, u + 0.9, 15.4, 15.46, y + 1.05, y + 1.11); [-0.85, 0.85].forEach(o => ub(key, C.black, u + o - 0.07, u + o + 0.07, 15.2, 15.66, y + 0.86, y + 1.3)); block(u - 0.9, u + 0.9, 15.3, 17.3, 0); }
    ub(key, C.tile, 0.22, 0.3, 13, 23, y + 0.3, y + 2.8);
    ub(key, C.tile, 0.2, 11.8, 0.2, 11.8, y, y + 0.02);
    for (const u of [2.2, 5.6]) { ub(key, C.walnut, u - 0.5, u + 0.5, 2.2, 4.4, y, y + 0.7); ub(key, C.white, u - 0.48, u + 0.48, 2.22, 4.38, y + 0.7, y + 0.82); ub(key, C.court, u - 0.48, u + 0.48, 3.2, 4.38, y + 0.82, y + 0.86); ball(key, C.white, wx(2.55), y + 0.9, wz(u), 0.18, 0.5); block(u - 0.5, u + 0.5, 2.2, 4.4, 0); }
    cyl(key, C.marble2, wx(8.4), y + 0.25, wz(3), 1.8, 1.8, 0.5, 28); tubs.push([k, 1.55, wx(8.4), y + 0.55, wz(3)]); block(1.4, 4.6, 6.8, 10, 0, 0.6);
    ub(key, C.wood, 8, 11.8, 0.2, 5.5, y, y + 0.05); ub(key, C.walnut, 10.6, 11.7, 0.4, 5.2, y + 0.4, y + 0.55); ub(key, C.walnut, 8.2, 11.7, 0.4, 1.3, y + 0.4, y + 0.55); block(10.6, 11.7, 0.4, 5.2, 0); block(8.2, 11.7, 0.4, 1.3, 0);
    plant(k, 7, 11, 1); plant(k, 0.9, 11, 1); plant(k, 11, 23, 1);
  }

  /* ---------- indoor things to use ---------- */
  inSpot('reception', 'Reception', 0, 37.8, 6, 2.4);
  inSpot('shop', 'Browse the gift shop', 0, 15, 12.9, 1.8);
  for (let i = 0; i < 4; i++) { const u = 1.6 + i * 2.3; inSpot('run', 'Use the treadmill', 0, u, 20.3, 1.2, [u, 21.6, 0.24, 'e']); }
  for (let i = 0; i < 3; i++) { const u = 2.5 + i * 3; inSpot('lift', 'Lift weights', 0, u, 18.1, 1.3, [u, 18.1, 0, 'w']); }
  for (const u of [2.2, 5.6]) inSpot('massage', 'Get a massage', 0, u, 5, 1.2, [u, 3.3, 0.86, 'e']);
  inSpot('soak', 'Get in the hot tub', 0, 3, 6.3, 1.5, [3, 7.4, 0.5, 'e']);
  inSpot('sit', 'Sit in the sauna', 0, 10, 3, 1.4, [11.1, 3, 0.55, 'w']);
  inSpot('soak', 'Get in the jacuzzi', 3, 55, 20.5, 1.7, [57, 19.8, 0.68, 'w']);
  [29, 33, 37].forEach(u => inSpot('read', 'Read a book', 3, u, 1.7, 1.4));

  /* ============================ GROUNDS ============================ */
  const cars = [];
  /* lamp globes that really glow after dark, with a soft pool of light on the paving (no real lights: costs nothing) */
  const globeGeo = [], poolSpots = [];
  const globe = (x, y, z, r) => globeGeo.push([x, y, z, r]);
  const pool = (x, z, r) => poolSpots.push([x, z, r]);
  const gb = (colour, x0, x1, z0, z1, y0, y1) => box('ground', colour, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, x1 - x0, y1 - y0, z1 - z0);
  const solid = (x0, x1, z0, z1) => solids.push({ x0, x1, z0, z1 });
  const paveAround = (colour, x0, x1, z0, z1, h = 0.03) => gb(colour, x0, x1, z0, z1, Y - 0.2, Y + h);
  paveAround(C.grass, HOTEL.x0, PL.x0, HOTEL.z0, HOTEL.z1, 0.005); paveAround(C.grass, PL.x1, HOTEL.x1, HOTEL.z0, HOTEL.z1, 0.005);
  paveAround(C.grass, PL.x0, PL.x1, HOTEL.z0, PL.z0, 0.005); paveAround(C.grass, PL.x0, PL.x1, PL.z1, HOTEL.z1, 0.005);
  /* ---------- arrival court: straight drive in from the gate, a turning circle round the fountain that runs
     under the porte-cochere, a separate footpath on the west and parking on the east ---------- */
  const AX = 184.2, AZ = -108, R_IN = 4.4, R_OUT = 7.8, DRIVE = 2.6;
  /* flat ring of any colour, draped level at height h (the hotel plot is level) */
  const ringFlat = (colour, cx, cz, r0, r1, h, seg = 56, a0 = 0, a1 = TAU) => {
    const b = bucket('ground'), c = lin(colour), y = Y + h, P = (r, a) => [cx + Math.cos(a) * r, y, cz + Math.sin(a) * r];
    for (let i = 0; i < seg; i++) {
      const a = a0 + (a1 - a0) * i / seg, d = a0 + (a1 - a0) * (i + 1) / seg;
      for (const p of [P(r0, a), P(r1, d), P(r1, a), P(r0, a), P(r0, d), P(r1, d)]) { b.pos.push(p[0], p[1], p[2]); b.nor.push(0, 1, 0); b.col.push(c.r, c.g, c.b); }
    }
  };
  /* mown stripes and clipped shrubs so the front lawn reads as a garden, not a blank green sheet */
  for (let z = -78; z < -50; z += 4) gb('#5f8f45', 193.45, 219, z, z + 2, Y - 0.1, Y + 0.022);
  for (let z = -92; z < -50; z += 3.6) { ball('ground', C.leaf, 194.4, Y + 0.38, z, 0.55, 0.9); ball('ground', C.leaf, 195.1, Y + 0.24, z + 1.5, 0.34, 0.85); }
  paveAround(C.paving, 176.8, B.x0, -122, -94, 0.02);                                    // stone forecourt
  paveAround(C.road, AX - DRIVE, AX + DRIVE, AZ + R_OUT - 0.4, -49.5, 0.045);                  // avenue from the gate
  ringFlat(C.road, AX, AZ, R_IN, R_OUT, 0.05);
  ringFlat(C.marble, AX, AZ, R_IN - 0.3, R_IN, 0.09); ringFlat(C.marble, AX, AZ, R_OUT, R_OUT + 0.22, 0.062);
  /* flares where the avenue meets the circle, and a dashed centre line */
  for (const k of [-1, 1]) for (let i = 0; i < 8; i++) { const t = i / 8, w = 1.9 * (1 - t) * (1 - t), z = AZ + R_OUT - 0.6 + i * 0.55; gb(C.road, AX + k * DRIVE - (k < 0 ? w : 0), AX + k * DRIVE + (k > 0 ? w : 0), z, z + 0.55, Y - 0.1, Y + 0.044); }
  for (let z = AZ + R_OUT + 3; z < -52; z += 4) gb('#e6d27a', AX - 0.08, AX + 0.08, z, z + 2, Y + 0.04, Y + 0.052);
  /* zebra crossings on both sides of the fountain: street side → fountain → front doors */
  for (let i = 0; i < 4; i++) { const dz = -1.2 + i * 0.8; gb(C.white, AX - R_OUT + 0.25, AX - R_IN - 0.35, AZ + dz - 0.2, AZ + dz + 0.2, Y, Y + 0.058); gb(C.white, AX + R_IN + 0.35, AX + R_OUT - 0.25, AZ + dz - 0.2, AZ + dz + 0.2, Y, Y + 0.058); }
  /* footpath from the pedestrian gate, kerbed and kept apart from the cars */
  paveAround(C.marble2, 177.3, 180.1, AZ + R_OUT - 1.5, -46.2, 0.06);
  for (let z = -98; z < -48; z += 1.6) gb(C.paving, 177.5, 179.9, z, z + 1.35, Y, Y + 0.068);
  gb(C.stone, 180.1, 180.3, -97, -49, Y - 0.1, Y + 0.14);
  /* fountain at the heart of the circle, ringed with flowers */
  ringFlat('#4a3322', AX, AZ, 3.4, R_IN - 0.3, 0.07, 40);
  for (let i = 0; i < 46; i++) { const a = i / 46 * TAU, r = 3.62 + (i % 2) * 0.3; if (Math.abs(Math.sin(a)) < 0.2) continue; ball('ground', [C.red, C.orange, '#e86aa6', C.white][i % 4], AX + Math.cos(a) * r, Y + 0.22, AZ + Math.sin(a) * r, 0.16); ball('ground', C.leaf, AX + Math.cos(a) * (r + 0.12), Y + 0.12, AZ + Math.sin(a) * (r + 0.12), 0.18, 0.7); }
  cyl('ground', C.marble, AX, Y + 0.3, AZ, 3.2, 3.4, 0.6, 28); cyl('ground', C.trim, AX, Y + 0.62, AZ, 3.22, 3.22, 0.07, 28); root.add(waterDisc(2.85, AX, Y + 0.67, AZ, { depth: 0.6, churn: 0.8 }), fountainJets(AX, AZ, [{ n: 420, y: Y + 2.75, speed: 3.2, out: 1.1, from: 0.1, floor: Y + 0.67 }, { n: 520, y: Y + 0.7, speed: 3.6, out: -1.25, from: 2.65, floor: Y + 0.67, streams: 16 }])); cyl('ground', C.marble, AX, Y + 1.2, AZ, 0.3, 0.45, 1.3); cyl('ground', C.marble, AX, Y + 1.9, AZ, 1.1, 0.4, 0.3, 20); ball('ground', C.trim, AX, Y + 2.3, AZ, 0.22, 1.8); solid(AX - 3, AX + 3, AZ - 3, AZ + 3);
  /* parking bays east of the avenue; the cars themselves come from the car pack */
  const BAY = i => -97 + i * 3.3;
  paveAround(C.road, AX + DRIVE, 193.2, -97, BAY(10), 0.043);
  for (let i = 0; i <= 10; i++) gb(C.white, 188.2, 193, BAY(i) - 0.07, BAY(i) + 0.07, Y, Y + 0.052);
  gb(C.stone, 193.2, 193.45, -97, BAY(10), Y - 0.1, Y + 0.2);
  [[0, 'SportsCar', 'black'], [1, 'NormalCar1', 'white'], [3, 'SUV', 'red'], [4, 'NormalCar2', 'blue'], [6, 'SportsCar2', 'silver'], [8, 'Taxi', null]].forEach(([i, model, paint]) => { const z = BAY(i) + 1.65; cars.push({ model, paint, x: 190.7, y: Y + 0.045, z, yaw: -Math.PI / 2 }); solid(188.6, 192.8, z - 1.0, z + 1.0); });

  /* ---------- the grand gate ---------- */
  const GZ = -47, pillar = (x, big) => {
    const h = big ? 4.3 : 3.1, r = big ? 0.6 : 0.46;
    gb(C.marble2, x - r - 0.18, x + r + 0.18, GZ - r - 0.18, GZ + r + 0.18, Y - 0.5, Y + 0.45);
    gb(C.stone, x - r, x + r, GZ - r, GZ + r, Y + 0.45, Y + h);
    for (let k = 1; k * 0.7 < h - 0.5; k++) gb(C.marble2, x - r - 0.015, x + r + 0.015, GZ - r - 0.015, GZ + r + 0.015, Y + 0.45 + k * 0.7, Y + 0.49 + k * 0.7);
    gb(C.trim, x - r - 0.1, x + r + 0.1, GZ - r - 0.1, GZ + r + 0.1, Y + h - 0.22, Y + h - 0.08);
    gb(C.marble, x - r - 0.2, x + r + 0.2, GZ - r - 0.2, GZ + r + 0.2, Y + h, Y + h + 0.22);
    solid(x - r - 0.05, x + r + 0.05, GZ - r - 0.05, GZ + r + 0.05);
  };
  pillar(176.9, false); pillar(180.2, true); pillar(188.2, true);
  /* arch beam and name over the vehicle lane (high enough for anything that drives) */
  gb(C.navy, 180.2, 188.2, GZ - 0.3, GZ + 0.3, Y + 4.52, Y + 4.95); gb(C.trim, 179.5, 188.9, GZ - 0.36, GZ + 0.36, Y + 4.95, Y + 5.08);
  gb(C.navy, 180.15, 188.25, GZ - 0.16, GZ + 0.16, Y + 5.08, Y + 6.5); gb(C.trim, 180.05, 188.35, GZ - 0.2, GZ + 0.2, Y + 6.5, Y + 6.62);
  sign(AX, Y + 5.79, GZ + 0.17, 8.0, 0); sign(AX, Y + 5.79, GZ - 0.17, 8.0, Math.PI);
  [182.2, 186.2].forEach(x => { gb(C.dark, x - 0.03, x + 0.03, GZ - 0.03, GZ + 0.03, Y + 4.15, Y + 4.52); globe(x, Y + 4.05, GZ, 0.16); });
  gb(C.trim, 176.9, 180.2, GZ - 0.12, GZ + 0.12, Y + 2.75, Y + 2.9);                              // small arch for people on foot
  [[176.9, 3.55], [180.2, 4.75], [188.2, 4.75]].forEach(([x, h]) => globe(x, Y + h, GZ, 0.27));
  [180.2, 188.2].forEach(x => { globe(x, Y + 2.5, GZ + 0.72, 0.14); globe(x, Y + 2.5, GZ - 0.72, 0.14); });

  /* ---------- boundary hedges: open at the gate and at the west footpath ---------- */
  const hedge = (x0, x1, z0, z1) => { gb(C.green, x0, x1, z0, z1, Y - 0.2, Y + 1.0); solid(x0, x1, z0, z1); };
  hedge(176, 244, -163.8, -163); hedge(176, 176.8, -163, -113); hedge(176, 176.8, -103, -47.6); hedge(188.9, 244, -47.4, -46.6);
  [-113, -103].forEach(z => { gb(C.stone, 175.8, 177, z - 0.5, z + 0.5, Y - 0.4, Y + 2.6); gb(C.trim, 175.65, 177.15, z - 0.65, z + 0.65, Y + 2.6, Y + 2.8); globe(176.4, Y + 3.05, z, 0.28); solid(175.8, 177, z - 0.5, z + 0.5); });

  /* ---------- planting and lighting along the way in ---------- */
  const flowers = (x, z0, z1) => { gb(C.walnut, x - 0.32, x + 0.32, z0, z1, Y - 0.1, Y + 0.2); for (let z = z0 + 0.3; z < z1; z += 0.42) { ball('ground', C.leaf, x, Y + 0.22, z, 0.27, 0.7); ball('ground', [C.red, C.orange, '#e86aa6', C.white][(rng() * 4) | 0], x + (rng() - 0.5) * 0.35, Y + 0.4, z, 0.12); } };
  for (let z = -95; z < -55; z += 10) { flowers(180.9, z + 1.4, z + 8.6); flowers(187.5, z + 1.4, z + 8.6); }
  const bollard = (x, z) => { cyl('ground', C.dark, x, Y + 0.45, z, 0.07, 0.1, 0.9, 8); cyl('ground', C.trim, x, Y + 0.93, z, 0.12, 0.12, 0.06, 8); globe(x, Y + 1.06, z, 0.13); pool(x, z, 1.7); solid(x - 0.12, x + 0.12, z - 0.12, z + 0.12); };
  for (let z = -95; z < -52; z += 10) { bollard(180.9, z); bollard(187.5, z); }
  const lampPost = (x, z) => { cyl('ground', C.dark, x, Y + 1.6, z, 0.07, 0.12, 3.2, 8); cyl('ground', C.trim, x, Y + 3.22, z, 0.2, 0.08, 0.14, 8); globe(x, Y + 3.5, z, 0.26); pool(x, z, 3.6); solid(x - 0.18, x + 0.18, z - 0.18, z + 0.18); };
  [[178, -120.5], [178, -95.5], [190.8, -120.5], [190.8, -98.2]].forEach(([x, z]) => lampPost(x, z));
  pool(AX, -49, 4); pool(AX, AZ, 8);

  paveAround(C.paving, B.x1, PL.x0, -140, -80, 0.04); paveAround(C.paving, PL.x1, 245, -132, -90, 0.04); paveAround(C.paving, PL.x0, PL.x1, -132, PL.z0, 0.04); paveAround(C.paving, PL.x0, PL.x1, PL.z1, -90, 0.04);
  /* palms and flower beds */
  const palm = (x, z, h = 5.5) => { for (let i = 0; i < 6; i++) cyl('ground', i % 2 ? '#8a6b45' : '#7a5c3a', x, Y + h / 12 + i * h / 6, z, 0.17 - i * 0.012, 0.19 - i * 0.012, h / 6, 7); for (let i = 0; i < 8; i++) { const a = i / 8 * TAU; box('ground', i % 2 ? '#3f8f3a' : '#4da345', x + Math.cos(a) * 0.8, Y + h + 0.1, z - Math.sin(a) * 0.8, 1.7, 0.05, 0.6, a, 0.2); box('ground', '#3f8f3a', x + Math.cos(a) * 2.0, Y + h - 0.15, z - Math.sin(a) * 2.0, 1.2, 0.05, 0.4, a, -0.45); } solid(x - 0.25, x + 0.25, z - 0.25, z + 0.25); };
  [[191, -124.5], [180.9, -96.4], [190, -140], [187.5, -96.4], [180.9, -76], [180.9, -56], [187.5, -76], [187.5, -56], [178.5, -126], [222, -142], [222, -78], [243, -134], [243, -88], [200, -73], [238, -73]].forEach(([x, z]) => palm(x, z, 5 + rng() * 1.6));
  [[189, -124, -118]].forEach(([x, z0, z1]) => { gb(C.walnut, x - 0.8, x + 0.8, z0, z1, Y, Y + 0.35); for (let i = 0; i < 14; i++) ball('ground', [C.red, C.orange, '#e86aa6', C.white][i % 4], x + (rng() - 0.5) * 1.3, Y + 0.5, z0 + rng() * (z1 - z0), 0.2); });
  /* pool: tiled basin with a beach-style slope from the hotel side */
  const POOL_D = 1.15, depthX = x => POOL_D * clamp((x - PL.x0) / 4, 0, 1);
  {                                                                   // tiled basin: sun caustics by day, lit blue at night
    const tiles = basinMaterial({ top: Y - 0.06 });
    const slab = (x0, x1, z0, z1, y0, y1) => { const m = new THREE.Mesh(new THREE.BoxGeometry(x1 - x0, y1 - y0, z1 - z0), tiles); m.position.set((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2); root.add(m); return m; };
    slab(PL.x0 + 4, PL.x1, PL.z0, PL.z1, Y - POOL_D - 0.2, Y - POOL_D);
    const ramp = slab(PL.x0, PL.x0 + Math.hypot(4, POOL_D), PL.z0, PL.z1, -0.09, 0.09); ramp.position.set(PL.x0 + 2, Y - POOL_D / 2 - 0.09, (PL.z0 + PL.z1) / 2); ramp.rotation.z = -Math.atan2(POOL_D, 4);
    slab(PL.x0, PL.x1, PL.z0 - 0.2, PL.z0, Y - POOL_D, Y); slab(PL.x0, PL.x1, PL.z1, PL.z1 + 0.2, Y - POOL_D, Y); slab(PL.x1, PL.x1 + 0.2, PL.z0, PL.z1, Y - POOL_D, Y - 0.03);
    for (let i = 1; i < 4; i++) gb(C.navy, PL.x0 + 4.2, PL.x1 - 0.8, PL.z0 + i * 7.5 - 0.12, PL.z0 + i * 7.5 + 0.12, Y - POOL_D + 0.001, Y - POOL_D + 0.006);   // lane lines
  }
  gb(C.marble, PL.x0 - 0.4, PL.x1, PL.z0 - 0.45, PL.z0, Y, Y + 0.07); gb(C.marble, PL.x0 - 0.4, PL.x1, PL.z1, PL.z1 + 0.45, Y, Y + 0.07);
  { const poolGeo = new THREE.PlaneGeometry(PL.x1 - PL.x0, PL.z1 - PL.z0); poolGeo.rotateX(-Math.PI / 2);
    const m = new THREE.Mesh(poolGeo, poolWaterMaterial({ depth: POOL_D, slope: { x0: PL.x0, len: 4 } })); m.position.set((PL.x0 + PL.x1) / 2, Y - 0.06, (PL.z0 + PL.z1) / 2); m.renderOrder = 3; m.name = 'hotelPool'; root.add(m); }
  /* swim-up bar, loungers, umbrellas */
  gb(C.walnut, 236, 239, -127.6, -126.3, Y, Y + 1.1); gb(C.marble, 235.8, 239.2, -127.8, -126.1, Y + 1.1, Y + 1.18); cyl('ground', C.walnut, 237.5, Y + 1.6, -127.6, 0.12, 0.12, 3.2); cyl('ground', C.sand, 237.5, Y + 3.4, -127.4, 0.2, 2.6, 0.9, 16); solid(236, 239, -127.7, -126.3);
  const lounger = (x, z, face) => { spot('lounge', 'Lie on the lounger', x, Y, z, 1.7, { x, y: Y + 0.42, z, yaw: -face * Math.PI / 2 }); gb(C.walnut, x - 1.0, x + 1.0, z - 0.4, z + 0.4, Y + 0.22, Y + 0.34); gb(C.white, x - 0.95, x + 0.95, z - 0.36, z + 0.36, Y + 0.34, Y + 0.42); box('ground', C.navy, x + face * 0.85, Y + 0.64, z, 0.14, 0.62, 0.74, 0, -face * 0.5); [-0.85, 0.85].forEach(dx => gb(C.walnut, x + dx - 0.05, x + dx + 0.05, z - 0.36, z + 0.36, Y, Y + 0.22)); solid(x - 1, x + 1, z - 0.4, z + 0.4); };
  const brolly = (x, z, c) => { cyl('ground', C.metal, x, Y + 1.2, z, 0.04, 0.04, 2.4, 6); cyl('ground', c, x, Y + 2.5, z, 0.06, 1.5, 0.5, 12); };
  for (let i = 0; i < 5; i++) { const z = -123 + i * 6.2; lounger(243, z, 1); if (i % 2 === 0) brolly(243, z + 2.8, C.navy); lounger(223.5, z + 1, -1); if (i % 2) brolly(223.5, z + 3.8, C.white); }
  /* south garden: cabanas, braai deck, fire pit */
  paveAround(C.wood, 220, 242, -76, -56, 0.08);
  [223, 229, 235].forEach(x => { [-1.8, 1.8].forEach(dx => [-1.5, 1.5].forEach(dz => { gb(C.walnut, x + dx - 0.08, x + dx + 0.08, -53 + dz - 0.08, -53 + dz + 0.08, Y, Y + 2.7); solid(x + dx - 0.1, x + dx + 0.1, -53 + dz - 0.1, -53 + dz + 0.1); })); gb(C.white, x - 2.1, x + 2.1, -54.8, -51.2, Y + 2.7, Y + 2.85); gb(C.cream, x - 1.8, x + 1.8, -51.55, -51.5, Y + 0.3, Y + 2.7); lounger(x, -53, 1); });
  gb(C.black, 222, 225.2, -72.5, -71, Y + 0.75, Y + 1.0); gb(C.metal, 222.1, 225.1, -72.4, -71.1, Y + 1.0, Y + 1.03); [222.15, 225.05].forEach(x => gb(C.black, x - 0.06, x + 0.06, -72.4, -71.1, Y, Y + 0.75)); for (let i = 0; i < 6; i++) gb(C.red, 222.4 + i * 0.45, 222.55 + i * 0.45, -72.1, -71.4, Y + 1.04, Y + 1.12); solid(222, 225.2, -72.5, -71);
  [[229, -70], [229, -62], [237, -70]].forEach(([x, z]) => { cyl('ground', C.walnut, x, Y + 0.4, z, 0.1, 0.14, 0.8); cyl('ground', C.marble, x, Y + 0.82, z, 0.85, 0.85, 0.06, 18); [[-1.35, 0], [1.35, 0], [0, 1.35]].forEach(([dx, dz]) => { spot('sit', 'Sit down', x + dx, Y, z + dz, 1.0, { x: x + dx, y: Y + 0.5, z: z + dz, yaw: Math.atan2(-dx, -dz) }); gb(C.navy, x + dx - 0.3, x + dx + 0.3, z + dz - 0.3, z + dz + 0.3, Y + 0.4, Y + 0.5); gb(C.walnut, x + dx - 0.07, x + dx + 0.07, z + dz - 0.07, z + dz + 0.07, Y, Y + 0.4); }); brolly(x, z, C.orange); solid(x - 0.9, x + 0.9, z - 0.9, z + 0.9); });
  cyl('ground', C.stone, 238, Y + 0.3, -60, 1.1, 1.2, 0.45, 16); solid(236.8, 239.2, -61.2, -58.8);
  for (let i = 0; i < 6; i++) { const a = i / 6 * TAU, lx = 238 + Math.cos(a) * 2.6, lz = -60 + Math.sin(a) * 2.6; spot('warm', 'Sit by the fire', lx, Y, lz, 1.1, { x: lx, y: Y + 0.45, z: lz, yaw: Math.atan2(238 - lx, -60 - lz) }); gb(C.walnut, 238 + Math.cos(a) * 2.6 - 0.45, 238 + Math.cos(a) * 2.6 + 0.45, -60 + Math.sin(a) * 2.6 - 0.3, -60 + Math.sin(a) * 2.6 + 0.3, Y, Y + 0.45); }
  const flames = [0xffb028, 0xff6a14, 0xffe27a].map((c, i) => { const m = new THREE.Mesh(new THREE.ConeGeometry(0.42 - i * 0.1, 1.1 - i * 0.2, 8), new THREE.MeshBasicMaterial({ color: c, transparent: true, opacity: 0.8, depthWrite: false, blending: THREE.AdditiveBlending })); m.position.set(238 + (i - 1) * 0.15, Y + 0.95, -60); root.add(m); return m; });
  spot('cook', 'Braai some meat', 223.6, Y, -70.2, 1.6, undefined, Math.PI);
  spot('wish', 'Make a wish', 184.2, Y, -108, 4.8);
  spot('play', 'Play tennis', 216, Y, -153, 7);
  /* tennis court */
  paveAround(C.court, 200, 232, -161, -145, 0.05);
  [[200.5, 231.5, -160.6, -160.5], [200.5, 231.5, -145.5, -145.4], [200.5, 200.6, -160.6, -145.4], [231.4, 231.5, -160.6, -145.4], [209, 209.1, -158.5, -147.5], [223, 223.1, -158.5, -147.5], [209, 223, -153.05, -152.95]].forEach(([a, b2, c, d]) => gb(C.white, a, b2, c, d, Y + 0.05, Y + 0.062));
  gb(C.dark, 215.97, 216.03, -160, -146, Y + 0.35, Y + 0.95); gb(C.white, 215.95, 216.05, -160, -146, Y + 0.95, Y + 1.02); solid(215.9, 216.1, -160, -146);
  /* boardwalk down to the sand */
  for (let x = 244; x < 258; x += 0.9) { const yy = Math.max(terrainH(x, -85), Y - 0.6); gb(x % 1.8 < 0.9 ? C.wood : C.walnut, x, x + 0.85, -86.4, -83.6, yy - 0.1, yy + 0.05); }
  /* garden lights */
  [[187.5, -128], [221, -136], [221, -84], [244.5, -111], [220, -66], [242, -66]].forEach(([x, z]) => { cyl('ground', C.dark, x, Y + 0.55, z, 0.06, 0.08, 1.1, 8); ball('ground', C.glow, x, Y + 1.2, z, 0.16); });

  /* ============================ MERGE ============================ */
  const groups = {};
  function bake(key) {
    const b = buckets[key]; if (!b || !b.pos.length) return;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(b.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(b.nor, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(b.col, 3)); g.computeBoundingSphere();
    const inside = key.startsWith('int');
    const mat = new THREE.MeshLambertMaterial({ vertexColors: true });
    const u = inside ? glow.int : glow.out;
    mat.onBeforeCompile = sh => { sh.uniforms.uSelf = u; sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nuniform float uSelf;').replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance += vColor * uSelf * ' + (inside ? 'vec3(1.3, 1.0, 0.66)' : 'vec3(1.0)') + ';'); };
    mat.customProgramCacheKey = () => 'hotel-' + (inside ? 'in' : 'out');
    const m = new THREE.Mesh(g, mat); m.castShadow = !inside; m.receiveShadow = !inside; m.name = 'hotel-' + key; root.add(m); groups[key] = m;
    delete buckets[key];
  }
  bake('out'); bake('ground');
  placeCars(root, cars, { name: 'hotelCars' });
  /* the entrance lanterns, merged into one mesh, plus soft pools of light that fade in at dusk */
  const globeMat = new THREE.MeshStandardMaterial({ color: 0x6b5a3c, emissive: lin('#ffcf85'), emissiveIntensity: 0.15, roughness: 0.4 });
  {
    const pos = [], nor = [], unit = new THREE.SphereGeometry(1, 10, 8).toNonIndexed();
    globeGeo.forEach(([x, y, z, r]) => { const g = unit.clone(); g.scale(r, r, r); g.translate(x, y, z); pos.push(...g.attributes.position.array); nor.push(...g.attributes.normal.array); g.dispose(); });
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.computeBoundingSphere();
    const m = new THREE.Mesh(g, globeMat); m.name = 'hotelLanterns'; root.add(m); unit.dispose();
  }
  const poolTex = (() => { const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'), r = g.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, 'rgba(255,214,140,1)'); r.addColorStop(1, 'rgba(255,214,140,0)'); g.fillStyle = r; g.fillRect(0, 0, 64, 64); return new THREE.CanvasTexture(c); })();
  const poolMat = new THREE.MeshBasicMaterial({ map: poolTex, transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending });
  const pools = new THREE.Group(); pools.visible = false; root.add(pools);
  poolSpots.forEach(([x, z, r]) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(r * 2, r * 2), poolMat); m.rotation.x = -Math.PI / 2; m.position.set(x, Y + 0.11, z); m.renderOrder = 2; pools.add(m); });
  const glassMat = new THREE.MeshPhongMaterial({ color: 0x9fd3ea, specular: 0xffffff, shininess: 120, transparent: true, opacity: 0.28, depthWrite: false });
  {
    const pos = [], nor = [];
    glass.forEach(([x, y, z, w, h, d]) => { const g = new THREE.BoxGeometry(w, h, d).toNonIndexed(); g.translate(x, y, z); pos.push(...g.attributes.position.array); nor.push(...g.attributes.normal.array); g.dispose(); });
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.computeBoundingSphere();
    const m = new THREE.Mesh(g, glassMat); m.renderOrder = 5; root.add(m);
  }

  /* furniture arrives after; rooms are built either way */
  function addFurniture(pack) {
    placed.forEach(p => {
      const model = pack[p.name]; if (!model) return;
      const yaw = YAW[p.face], c = Math.cos(yaw), s = Math.sin(yaw), x = wx(p.v), z = wz(p.u), y = floorY(p.k) + p.dy, b = bucket('int' + p.k), pal = FURN[p.style];
      Object.keys(model.parts).forEach(mat => {
        const a = model.parts[mat], col = lin(pal[mat] || C.wood);
        for (let i = 0; i < a.length; i += 9) {
          const t = [];
          for (let j = 0; j < 9; j += 3) { const px = a[i + j] * p.scale, py = a[i + j + 1] * p.scale, pz = a[i + j + 2] * p.scale; t.push(x + px * c + pz * s, y + py, z - px * s + pz * c); }
          const ax = t[3] - t[0], ay = t[4] - t[1], az = t[5] - t[2], bx = t[6] - t[0], by = t[7] - t[1], bz = t[8] - t[2];
          let nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx; const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l;
          for (let j = 0; j < 9; j += 3) { b.pos.push(t[j], t[j + 1], t[j + 2]); b.nor.push(nx, ny, nz); b.col.push(col.r, col.g, col.b); }
        }
      });
      if (p.dy === 0 && /^(Chair|ChairCushioned|ChairHandle|Stool|Sofa|SofaDouble|SofaLong|Bed|BedKing)$/.test(p.name)) seatFor(p, model, x, floorY(p.k), z, yaw);
      if (p.solid && p.dy === 0 && p.name !== 'Stool') {
        const w = model.size[0] * p.scale / 2 * 0.9, d = model.size[2] * p.scale / 2 * 0.9, turned = Math.abs(s) > 0.5;
        const hx = turned ? d : w, hz = turned ? w : d;
        walls.push({ x0: x - hx, x1: x + hx, z0: z - hz, z1: z + hz, y0: y, y1: y + 1.0 });
      }
    });
  }
  /* height of the surface you sit or lie on: the highest triangle under the middle of the piece */
  function topAtMiddle(model, ox) {
    let best = 0;
    Object.values(model.parts).forEach(a => {
      for (let i = 0; i < a.length; i += 9) {
        const ax = a[i], az = a[i + 2], bx = a[i + 3], bz = a[i + 5], cx = a[i + 6], cz = a[i + 8], d = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz);
        if (Math.abs(d) < 1e-9) continue;
        const l1 = ((bz - cz) * (ox - cx) + (cx - bx) * (0.01 - cz)) / d, l2 = ((cz - az) * (ox - cx) + (ax - cx) * (0.01 - cz)) / d, l3 = 1 - l1 - l2;
        if (l1 >= -0.001 && l2 >= -0.001 && l3 >= -0.001) best = Math.max(best, l1 * a[i + 1] + l2 * a[i + 4] + l3 * a[i + 7]);
      }
    });
    return best;
  }
  function seatFor(p, model, x, y, z, yaw) {
    const bed = /^Bed/.test(p.name), top = topAtMiddle(model, bed ? 0 : 0.04) * p.scale || 0.45, h = yaw + Math.PI / 2, fwd = bed ? 0 : 0.06;
    const seat = { x: x + Math.sin(h) * fwd, y: y + top, z: z + Math.cos(h) * fwd, yaw: h };
    const u = p.u, v = p.v;
    let kind = 'sit', label = 'Sit down';
    if (bed) { kind = 'sleep'; label = 'Lie on the bed'; }
    else if (p.k === 0 && p.name === 'Stool' && v > 11 && v < 13 && u > 48) { kind = 'bar'; label = 'Order a drink'; }
    else if (p.k === 0 && u > 43 && v > 13 && /^Chair/.test(p.name)) { kind = 'dine'; label = 'Sit and order food'; }
    else if (p.k === 3 && u < 23 && v > 15 && v < 22) { kind = 'meet'; label = 'Join the meeting'; }
    spot(kind, label, x, y, z, bed ? 2.1 : 1.35, seat);
  }
  const finish = () => { for (let k = 0; k < FLOORS; k++) bake('int' + k); };
  const ready = fetch('assets/models/furniture.json').then(r => { if (!r.ok) throw new Error('furniture.json ' + r.status); return r.json(); })
    .then(addFurniture).catch(e => console.warn('[hotel] furniture not loaded', e)).then(finish);

  /* ============================ QUERIES ============================ */
  const uvOf = (x, z) => [z - B.z0, x - B.x0];
  const inShaft = (u, v) => u > LIFT.u0 && u < LIFT.u1 && v > LIFT.v0 && v < LIFT.v1 - 0.05;
  function floorAt(x, z, fy = 0) {
    if (x > PL.x0 && x < PL.x1 && z > PL.z0 && z < PL.z1) return Y - depthX(x);
    const [u, v] = uvOf(x, z);
    if (u < 0 || u > LEN || v < 0 || v > DEP + 1.9) return null;
    if (v > DEP + 0.15) {                                          // balconies
      let best = null; for (let k = 1; k < FLOORS; k++) if (floorY(k) <= fy + 0.65) best = floorY(k);
      return best;
    }
    if (inShaft(u, v)) return Math.abs(fy - lift.y) < 1.2 ? lift.y : F0;
    let best = F0; const take = h => { if (h <= fy + 0.65 && h > best) best = h; };
    const well = u > STAIR.u0 && u < STAIR.u1 && v < STAIR.v1;
    if (well) {
      for (let k = 0; k < FLOORS - 1; k++) {
        const y = floorY(k);
        if (v <= STAIR.v0) take(y + 1.9);
        else if (u < STAIR.um) take(y + 1.9 * (STAIR.v1 - v) / (STAIR.v1 - STAIR.v0));
        else take(y + 1.9 + 1.9 * (v - STAIR.v0) / (STAIR.v1 - STAIR.v0));
      }
    } else for (let k = 1; k < FLOORS; k++) take(floorY(k));
    return best;
  }
  const hit = (w, x, z, fy) => x > w.x0 - R && x < w.x1 + R && z > w.z0 - R && z < w.z1 + R && w.y1 > fy + 0.3 && w.y0 < fy + 1.5;
  function blockedAt(x, z, fy) {
    if (x < B.x0 - 4 || x > B.x1 + 3 || z < B.z0 - 1 || z > B.z1 + 1) { for (const w of walls) if (w.y0 < Y + 1 && (w.x0 > B.x1 + 3 || w.x1 < B.x0 - 1) && hit(w, x, z, fy)) return true; return false; }
    for (const w of walls) if (hit(w, x, z, fy)) return true;
    /* the lift door: solid unless the car is standing open at this floor */
    const [u, v] = uvOf(x, z);
    if (u > LIFT.u0 && u < LIFT.u1 && Math.abs(v - LIFT.v1) < 0.32) { const here = Math.abs(fy - lift.y) < 0.6 && lift.open > 0.75; if (!here) return true; }
    return false;
  }
  function where(x, z, fy) {
    const [u, v] = uvOf(x, z);
    if (u < 0 || u > LEN || v < 0 || v > DEP + 1.9 || fy < Y - 1 || fy > ROOF) return null;
    return LEVELS[clamp(Math.floor((fy - F0 + 0.4) / FH), 0, FLOORS - 1)];
  }

  /* ============================ UPDATE ============================ */
  function liftUpdate(dt, player) {
    const fy = player.y - 1.7, [u, v] = uvOf(player.x, player.z);
    const inCar = inShaft(u, v) && Math.abs(fy - lift.y) < 1.2;
    const atDoor = u > LIFT.u0 - 0.2 && u < LIFT.u1 + 0.2 && v >= LIFT.v1 - 0.05 && v < LIFT.v1 + 2.2;
    const inDoorway = u > LIFT.u0 && u < LIFT.u1 && Math.abs(v - LIFT.v1) < 0.45;
    const myFloor = clamp(Math.round((fy - F0) / FH), 0, FLOORS - 1), onALanding = Math.abs(fy - floorY(myFloor)) < 0.5;
    riding = inCar && v < LIFT.v1 - 0.4;
    panel.style.display = riding ? 'flex' : 'none';
    /* call it: stand at the doors for a moment */
    const parked = Math.abs(lift.y - floorY(lift.to)) < 0.001;
    if (parked && !inCar && atDoor && onALanding && myFloor !== lift.to) { lift.call += dt; if (lift.call > 0.5) { lift.to = myFloor; lift.call = 0; } } else lift.call = 0;
    const target = floorY(lift.to), moving = Math.abs(lift.y - target) > 0.001;
    const wantOpen = !moving && (inCar || (atDoor && onALanding && myFloor === lift.to));
    lift.open = clamp(lift.open + (wantOpen || (inDoorway && !moving) ? dt : -dt) * 1.8, 0, 1);
    if (moving && lift.open <= 0) { const step = Math.sign(target - lift.y) * Math.min(Math.abs(target - lift.y), 1.9 * dt); lift.y += step; }
    if (Math.abs(lift.y - target) <= 0.001) { lift.y = target; lift.at = lift.to; }
    car.position.y = lift.y;
    doors.forEach((pair, k) => { const o = Math.abs(lift.y - floorY(k)) < 0.01 ? lift.open : 0; pair.forEach(d => { d.position.z = doorMid + d.userData.s * (doorW / 2 + o * (doorW - 0.1)); d.scale.z = 1 - 0.8 * o; }); });
    buttons.forEach((b, k) => { b.style.background = k === lift.to ? '#d9b25a' : 'transparent'; b.style.color = k === lift.to ? '#10234a' : '#ffe9ae'; });
  }
  const centre = { x: (HOTEL.x0 + HOTEL.x1) / 2, z: (HOTEL.z0 + HOTEL.z1) / 2 };
  tubs.forEach(([k, r, x, y, z]) => { const m = waterDisc(r, x, y, z, { depth: 0.6, churn: 1, bubbles: 0.85, indoor: true }); (groups['int' + k] || root).add(m); });
  function update(dt, t, player, cam) {
    const d = Math.hypot(cam.x - centre.x, cam.z - centre.z);
    root.visible = d < 380;
    liftUpdate(dt, player);
    if (!root.visible) return;
    /* interiors are only drawn when they can be seen */
    const near = Math.hypot(Math.max(B.x0 - cam.x, 0, cam.x - B.x1), Math.max(B.z0 - cam.z, 0, cam.z - B.z1)), level = where(player.x, player.z, player.y - 1.7);
    const li = level ? LEVELS.indexOf(level) : -1;
    for (let k = 0; k < FLOORS; k++) if (groups['int' + k]) groups['int' + k].visible = li >= 0 ? Math.abs(k - li) <= 1 : near < 55;
    labels.forEach(m => { m.visible = !!groups['int' + m.userData.k] && groups['int' + m.userData.k].visible; });
    car.visible = near < 55; doors.forEach(p => p.forEach(m => { m.visible = near < 55; }));
    if (d < 140) {
      flames.forEach((m, i) => { m.scale.y = 0.85 + 0.28 * Math.sin(t * (9 + i * 3) + i); m.rotation.y = t * (1 + i); });
    }
  }
  function setNight(n) {
    glow.int.value = 0.34 + 0.3 * n; glow.out.value = 0.16 - 0.07 * n;
    glassMat.color.setRGB(0.62 + 0.38 * n, 0.83 - 0.03 * n, 0.92 - 0.42 * n); glassMat.opacity = 0.28 + 0.2 * n; glassMat.emissive.setRGB(0.35 * n, 0.24 * n, 0.08 * n);
    signMat.color.setScalar(0.92 + 0.08 * n);
    globeMat.emissiveIntensity = 0.15 + 1.5 * n; poolMat.opacity = 0.55 * n; pools.visible = n > 0.03;
  }
  setNight(0);

  /* who has booked what: paints names on the room doors */
  function setGuests(map) {
    rooms.forEach(r => { if (!r.sign) return; const g = map && map[r.id], words = g && typeof g.name === 'string' ? r.name + ' · ' + g.name.slice(0, 20) : r.name; if (r.sign.userData.text !== words) { r.sign.userData.text = words; r.sign.userData.paint(words); } });
  }

  return {
    spots, rooms, setGuests, name: HOTEL.name, group: root, solids, floorAt, blockedAt, where, update, setNight, ready,
    spawn: { x: 174, z: -108, yaw: -Math.PI / 2, pitch: 0.2 },
    lift: { send, state: () => Object.assign({}, lift) }, floorY, toWorld: (u, v) => ({ x: wx(v), z: wz(u) }),
    stats: () => ({ walls: walls.length, furniture: placed.length, triangles: Object.values(groups).reduce((n, m) => n + m.geometry.attributes.position.count / 3, 0) })
  };
}
