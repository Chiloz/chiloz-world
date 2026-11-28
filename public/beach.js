/* beach.js: SAMFYA BEACH. Palms, umbrellas and loungers, fishing canoes, a lifeguard tower, a volleyball net and the name sign.
   All code-built and merged per colour, so the whole beach is about a dozen draw calls. The water itself is in water.js. */
/* global THREE */
import { mulberry32, TAU } from './config.js';
import { seaX, SEA_Y } from './parkfield.js';

export function createBeach({ scene, terrainH, colliders }) {
  const group = new THREE.Group(); group.name = 'beach'; scene.add(group);
  const rng = mulberry32(70707), buckets = new Map(), mats = new Map();
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler(), one = new THREE.Vector3(1, 1, 1), v = new THREE.Vector3();
  const put = (colour, geo, x, y, z, rx = 0, ry = 0, rz = 0) => {
    geo = geo.index ? geo.toNonIndexed() : geo;
    geo.applyMatrix4(m4.compose(v.set(x, y, z), q.setFromEuler(e.set(rx, ry, rz, 'YXZ')), one));
    (buckets.get(colour) || buckets.set(colour, []).get(colour)).push(geo);
  };
  const box = (c, w, h, d, x, y, z, rx, ry, rz) => put(c, new THREE.BoxGeometry(w, h, d), x, y, z, rx, ry, rz);
  const block = (x, z, hx, hz) => colliders.push({ x0: x - hx, x1: x + hx, z0: z - hz, z1: z + hz });
  const at = (d, z) => { const x = seaX(z) + d; return { x, z, y: terrainH(x, z) }; };      // d = metres from the water line (negative = sand)

  function palm(d, z) {
    const p = at(d, z), H = 5 + rng() * 2.5, lean = 0.1 + rng() * 0.18, dir = -0.4 + rng() * 0.8;
    let x = p.x, y = p.y - 0.1, zz = p.z, tilt = 0;
    for (let i = 0; i < 7; i++) {
      tilt += lean / 5; const L = H / 7, dx = Math.sin(tilt) * Math.cos(dir) * L, dz = Math.sin(tilt) * Math.sin(dir) * L, dy = Math.cos(tilt) * L;
      put(i % 2 ? '#8a6b45' : '#7a5c3a', new THREE.CylinderGeometry(0.17 - i * 0.011, 0.19 - i * 0.011, L * 1.06, 7), x + dx / 2, y + dy / 2, zz + dz / 2, 0, -dir, -tilt);
      x += dx; y += dy; zz += dz;
    }
    for (let k = 0; k < 8; k++) {                                            // fronds: two drooping blades each
      const a = k / 8 * TAU + rng() * 0.4;
      [[0.7, 0.18, 0.75], [1.9, -0.28, 0.5]].forEach(([r, rise, w]) => box(k % 2 ? '#3f8f3a' : '#4da345', 1.4, 0.04, w, x + Math.cos(a) * r, y + rise, zz - Math.sin(a) * r, 0, a, rise > 0 ? 0.22 : -0.5));
    }
    put('#6b4a22', new THREE.SphereGeometry(0.24, 8, 6), x, y - 0.12, zz);
    block(p.x, p.z, 0.25, 0.25);
  }
  function umbrella(d, z, colour) {
    const p = at(d, z);
    box('#d8d2c4', 0.08, 2.3, 0.08, p.x, p.y + 1.15, p.z);
    for (let i = 0; i < 8; i++) put(i % 2 ? '#f7f2e6' : colour, new THREE.ConeGeometry(1.5, 0.55, 2, 1, true, i / 8 * TAU, TAU / 8), p.x, p.y + 2.4, p.z);
    [-0.95, 0.95].forEach(dz => {
      const g = at(d + 0.6, z + dz);
      box('#a9743f', 1.7, 0.1, 0.65, g.x, g.y + 0.32, g.z); box(colour, 1.2, 0.07, 0.6, g.x + 0.2, g.y + 0.4, g.z);
      box('#a9743f', 0.1, 0.75, 0.65, g.x - 0.82, g.y + 0.62, g.z, 0, 0, 0.45);
      [-0.7, 0.7].forEach(dx => box('#7c5530', 0.09, 0.3, 0.55, g.x + dx, g.y + 0.14, g.z));
    });
    block(p.x, p.z, 0.1, 0.1);
  }
  function canoe(d, z, rot, hull) {                                          // the long wooden fishing canoes of Bangweulu
    const p = at(d, z), y = Math.max(p.y, SEA_Y - 0.15) + 0.28, c = Math.cos(rot), s = Math.sin(rot);
    const w = (lx, lz) => ({ x: p.x + lx * c + lz * s, z: p.z - lx * s + lz * c });
    box('#5c3d22', 4.2, 0.1, 0.7, p.x, y - 0.2, p.z, 0, rot);
    [-0.45, 0.45].forEach(lz => { const a = w(0, lz); box(hull, 4.2, 0.42, 0.1, a.x, y, a.z, 0, rot); });
    [-1, 1].forEach(k => [-1, 1].forEach(side => { const a = w(k * 2.55, side * 0.23); box(hull, 1.02, 0.42, 0.1, a.x, y + 0.02, a.z, 0, rot + side * k * 0.47); }));
    [-1.2, 0.2, 1.4].forEach(lx => { const a = w(lx, 0); box('#8b6034', 0.22, 0.07, 0.9, a.x, y + 0.1, a.z, 0, rot); });
    { const a = w(0.4, 0.2); box('#a9804a', 2.6, 0.06, 0.1, a.x, y + 0.2, a.z, 0, rot + 0.12); }
    block(p.x, p.z, Math.abs(c) * 2.6 + 0.4, Math.abs(s) * 2.6 + 0.4);
  }

  /* layout, south to north; the river mouth (around z -262) stays clear */
  const colours = ['#e2483d', '#1f77c9', '#f0a01c', '#1f9d74', '#8a4fbf'];
  for (let i = 0, z = -22; z >= -212; z -= 19, i++) umbrella(-10 - (i % 2) * 3.5, z, colours[i % colours.length]);
  [6, -14, -33, -52, -88, -118, -146, -171, -196, -224, -292, -312].forEach(z => palm(-19 - rng() * 4, z));
  canoe(-3.5, -44, 0.35, '#2b6c8f'); canoe(-2.5, -128, -0.2, '#a63b2e'); canoe(3.5, -163, 1.25, '#3c7a45'); canoe(-4, -229, 0.15, '#d08a22');

  { /* lifeguard tower */
    const p = at(-7, -76);
    [-0.8, 0.8].forEach(dx => [-0.8, 0.8].forEach(dz => box('#e9e4da', 0.14, 2.4, 0.14, p.x + dx, p.y + 1.2, p.z + dz)));
    box('#a9743f', 2.2, 0.14, 2.2, p.x, p.y + 2.4, p.z); box('#e2483d', 1.8, 1.2, 0.1, p.x, p.y + 3.1, p.z - 0.95); box('#e2483d', 0.1, 1.2, 1.8, p.x - 0.95, p.y + 3.1, p.z);
    box('#f7f2e6', 2.5, 0.12, 2.5, p.x, p.y + 4.4, p.z); [-1, 1].forEach(k => box('#e9e4da', 0.1, 2.0, 0.1, p.x - 0.95, p.y + 3.4, p.z + k * 0.95));
    block(p.x, p.z, 0.95, 0.95);
  }
  { /* beach volleyball */
    const p = at(-12, -240);
    [-4.5, 4.5].forEach(dz => { box('#e9e4da', 0.12, 2.5, 0.12, p.x, p.y + 1.25, p.z + dz); block(p.x, p.z + dz, 0.1, 0.1); });
    [1.55, 1.9, 2.25, 2.42].forEach(h => box('#f7f2e6', 0.03, 0.04, 9, p.x, p.y + h, p.z));
    for (let k = -4; k <= 4; k++) box('#f7f2e6', 0.02, 0.9, 0.02, p.x, p.y + 1.97, p.z + k);
    put('#f4d23c', new THREE.SphereGeometry(0.18, 10, 8), p.x - 2.2, terrainH(p.x - 2.2, p.z + 1) + 0.18, p.z + 1);
  }

  /* the name, big, at the way in from the coffee shop side; it faces west, toward whoever is arriving */
  const sign = (() => {
    const c = document.createElement('canvas'); c.width = 1024; c.height = 320; const g = c.getContext('2d');
    const sky = g.createLinearGradient(0, 0, 0, 320); sky.addColorStop(0, '#0b4f8a'); sky.addColorStop(1, '#1aa3b8'); g.fillStyle = sky; g.fillRect(0, 0, 1024, 320);
    g.fillStyle = '#ffd36a'; g.beginPath(); g.arc(900, 80, 46, 0, TAU); g.fill();
    g.strokeStyle = '#e9fbff'; g.lineWidth = 7; for (let r = 0; r < 2; r++) { g.beginPath(); for (let x = 0; x <= 1024; x += 8) { const y = 268 + r * 26 + Math.sin(x / 38 + r) * 8; x ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke(); }
    g.textAlign = 'center'; g.fillStyle = '#fff'; g.font = '900 150px system-ui, sans-serif'; g.fillText('SAMFYA', 512, 150, 780); g.font = '700 76px system-ui, sans-serif'; g.fillText('B E A C H', 512, 238);
    const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; t.anisotropy = 4; return t;
  })();
  const signMat = new THREE.MeshBasicMaterial({ map: sign });
  const sp = at(-20, -66), face = new THREE.Mesh(new THREE.PlaneGeometry(8, 2.5), signMat);
  face.position.set(sp.x - 0.1, sp.y + 3.5, sp.z); face.rotation.y = -Math.PI / 2; group.add(face);
  const back = face.clone(); back.position.x = sp.x + 0.1; back.rotation.y = Math.PI / 2; group.add(back);
  [-3.4, 3.4].forEach(dz => { box('#6b4a2f', 0.18, 4.8, 0.18, sp.x, sp.y + 2.4, sp.z + dz); block(sp.x, sp.z + dz, 0.2, 0.2); });

  buckets.forEach((list, colour) => {
    const n = list.reduce((a, g) => a + g.attributes.position.count, 0), pos = new Float32Array(n * 3), nor = new Float32Array(n * 3); let o = 0;
    list.forEach(g => { pos.set(g.attributes.position.array, o); nor.set(g.attributes.normal.array, o); o += g.attributes.position.array.length; g.dispose(); });
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); g.computeBoundingSphere();
    const mat = new THREE.MeshLambertMaterial({ color: new THREE.Color(colour).convertSRGBToLinear(), side: THREE.DoubleSide }); mats.set(colour, mat);
    const mesh = new THREE.Mesh(g, mat); mesh.castShadow = mesh.receiveShadow = true; group.add(mesh);
  });

  const start = at(-30, -74);
  return {
    group, spawn: { x: start.x, z: start.z, yaw: -Math.PI / 2 - 0.15, pitch: 0.03 },
    setNight(n) { signMat.color.setScalar(1 - 0.15 * n); },
    update(cam) { group.visible = cam.x > -60; }
  };
}
