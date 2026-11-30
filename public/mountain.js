/* mountain.js — what stands on the mountain: boulders, trail posts, base-camp sign, summit cairn + flag, and the
   three sealed cave mouths. The ground itself is in wilds.js. Rocks are merged per material to keep draw calls low. */
/* global THREE */
import { mulberry32, TAU } from './config.js';
import { MOUNTAIN, TRAIL, CAVE_SITES, CAVE_DEPTH, caveToWorld, trailNearest, mountainRise, SUMMIT, lakeFQ } from './wilds.js';
import { CAVES } from './cavemaps.js';
const MOUTH = { halfW: 1.7, height: 3.0 };

function signTexture(title, sub) {
  const c = document.createElement('canvas'); c.width = 256; c.height = 128; const g = c.getContext('2d');
  g.fillStyle = '#4a321d'; g.fillRect(0, 0, 256, 128); g.strokeStyle = '#d9b77a'; g.lineWidth = 6; g.strokeRect(6, 6, 244, 116);
  g.fillStyle = '#f6e7c4'; g.textAlign = 'center'; g.font = 'bold 30px system-ui, sans-serif'; g.fillText(title, 128, 56, 230); g.font = '20px system-ui, sans-serif'; g.fillText(sub, 128, 94, 230);
  const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t;
}

export function createMountain({ scene, terrainH, colliders }) {
  const group = new THREE.Group(); group.name = 'mountain'; scene.add(group);
  const rng = mulberry32(190877);
  const rockMat = new THREE.MeshLambertMaterial({ color: 0x352c23, emissive: 0x0c0805 });
  const darkRock = new THREE.MeshLambertMaterial({ color: 0x221b15, emissive: 0x0a0705 });
  const wood = new THREE.MeshLambertMaterial({ color: 0x6b4a2f, emissive: 0x1c120a });
  const paint = new THREE.MeshLambertMaterial({ color: 0xe2582f, emissive: 0x3a1206 });

  /* a few lumpy boulder shapes, instanced everywhere */
  const shapes = [0, 1, 2].map(k => {
    const g = new THREE.DodecahedronGeometry(1, 0), p = g.attributes.position, r = mulberry32(50 + k), seen = new Map();
    for (let i = 0; i < p.count; i++) {
      const key = [p.getX(i), p.getY(i), p.getZ(i)].map(v => v.toFixed(3)).join();
      if (!seen.has(key)) seen.set(key, 0.7 + r() * 0.6);
      const s = seen.get(key); p.setXYZ(i, p.getX(i) * s, p.getY(i) * s, p.getZ(i) * s);
    }
    g.computeVertexNormals(); return g;
  });
  const dummy = new THREE.Object3D();
  const instanced = (geo, mat, places) => {
    const m = new THREE.InstancedMesh(geo, mat, places.length);
    places.forEach((q, i) => { dummy.position.set(q.x, q.y, q.z); dummy.rotation.set(q.rx || 0, q.ry || 0, q.rz || 0); dummy.scale.set(q.sx, q.sy, q.sz); dummy.updateMatrix(); m.setMatrixAt(i, dummy.matrix); });
    m.frustumCulled = false; m.castShadow = m.receiveShadow = true; group.add(m); return m;
  };

  /* ---- boulders over the slopes, never on the trail or the ledges ---- */
  const field = [[], [], []];
  for (let a = 0, n = 0; a < 3000 && n < 230; a++) {
    const th = rng() * TAU, r = 0.14 + rng() * 0.88, x = MOUNTAIN.x + Math.cos(th) * MOUNTAIN.rx * r, z = MOUNTAIN.z + Math.sin(th) * MOUNTAIN.rz * r;
    const s = 0.5 + Math.pow(rng(), 2.4) * 2.6;
    if (trailNearest(x, z).d < 3.4 + s || CAVE_SITES.some(c => Math.hypot(x - c.x, z - c.z) < 11 + s) || mountainRise(x, z) < 2.5 || lakeFQ(x, z) < 1.4) continue;
    field[(rng() * 3) | 0].push({ x, y: terrainH(x, z) - s * 0.25, z, rx: rng() * 3, ry: rng() * 6, rz: rng() * 3, sx: s, sy: s * (0.6 + rng() * 0.5), sz: s });
    if (s > 1.4 && mountainRise(x, z) < 20) colliders.push({ x0: x - s * 0.7, x1: x + s * 0.7, z0: z - s * 0.7, z1: z + s * 0.7 });
    n++;
  }
  field.forEach((list, k) => instanced(shapes[k], rockMat, list));

  /* ---- trail posts with orange tips on the downhill edge, so explorers can follow the path ---- */
  const posts = [], tips = [];
  for (let i = 6; i < TRAIL.length - 4; i += 7) {
    const p = TRAIL[i], b = TRAIL[i + 1];
    let ox = -(b.z - p.z), oz = b.x - p.x; const l = Math.hypot(ox, oz) || 1; ox /= l; oz /= l;
    if (ox * (p.x - MOUNTAIN.x) + oz * (p.z - MOUNTAIN.z) < 0) { ox = -ox; oz = -oz; }
    const x = p.x + ox * 2.1, z = p.z + oz * 2.1, y = terrainH(x, z);
    posts.push({ x, y: y + 0.5, z, sx: 1, sy: 1, sz: 1 }); tips.push({ x, y: y + 1.08, z, sx: 1, sy: 1, sz: 1 });
  }
  instanced(new THREE.CylinderGeometry(0.07, 0.09, 1.1, 6), wood, posts);
  instanced(new THREE.BoxGeometry(0.17, 0.16, 0.17), paint, tips);

  const board = (title, sub, x, y, z, ry, w = 2.2) => {
    const g = new THREE.Group(); g.position.set(x, y, z); g.rotation.y = ry;
    [-w * 0.4, w * 0.4].forEach(px => { const m = new THREE.Mesh(new THREE.BoxGeometry(0.12, 1.9, 0.12), wood); m.position.set(px, 0.95, 0); g.add(m); });
    const face = new THREE.Mesh(new THREE.PlaneGeometry(w, w / 2), new THREE.MeshBasicMaterial({ map: signTexture(title, sub), side: THREE.DoubleSide })); face.position.set(0, 1.75, 0.08); g.add(face);
    group.add(g); return g;
  };
  const metres = Math.round(TRAIL[TRAIL.length - 1].y);
  const foot = TRAIL[3];
  board(MOUNTAIN.name, 'Summit trail · ' + metres + ' m climb', foot.x + 3.6, terrainH(foot.x + 3.6, foot.z + 2), foot.z + 2, 0, 3);

  /* ---- summit: cairn, flag pole, waving flag ---- */
  const top = { x: SUMMIT.x, z: SUMMIT.z }; top.y = terrainH(top.x, top.z);
  const cairn = [];
  for (let k = 0, y = top.y; k < 6; k++) { const s = 1.15 - k * 0.16; y += s * 0.45; cairn.push({ x: top.x + (rng() - 0.5) * 0.15, y, z: top.z + (rng() - 0.5) * 0.15, ry: rng() * 6, sx: s, sy: s * 0.6, sz: s }); y += s * 0.35; }
  instanced(shapes[1], darkRock, cairn);
  colliders.push({ x0: top.x - 1.1, x1: top.x + 1.1, z0: top.z - 1.1, z1: top.z + 1.1 });
  const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.1, 9, 8), new THREE.MeshLambertMaterial({ color: 0xd8dde2 })); pole.position.set(top.x, top.y + 6, top.z); group.add(pole);
  const flagGeo = new THREE.PlaneGeometry(3.2, 1.8, 12, 1); flagGeo.translate(1.6, 0, 0);
  const flag = new THREE.Mesh(flagGeo, new THREE.MeshLambertMaterial({ color: 0xe2582f, emissive: 0x4a1608, side: THREE.DoubleSide })); flag.position.set(top.x, top.y + 9.5, top.z); group.add(flag);
  const flagBase = Float32Array.from(flagGeo.attributes.position.array);
  const sx = top.x + SUMMIT.r * 0.7;
  board('SUMMIT', 'You made it. Mwacita!', sx, terrainH(sx, top.z), top.z, -Math.PI / 2, 2);

  /* ---- the cave mouths: a rock arch around a black way in ---- */
  const flames = [], breath = [];
  const haze = (() => { const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'), r = g.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, 'rgba(255,255,255,1)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, 64, 64); return new THREE.CanvasTexture(c); })();
  CAVE_SITES.forEach(c => {
    const faceYaw = Math.atan2(-c.ix, -c.iz);                       // local +z points out of the mountain, toward the trail
    const at = (u, v, y) => { const w = caveToWorld(c, u, v); return { x: w.x, y: c.y + y, z: w.z }; };
    const stone = (u, v, y, s) => Object.assign(at(u, v, y), { rx: rng() * 3, ry: rng() * 6, rz: rng() * 3, sx: s, sy: s, sz: s });
    const arch = [];
    for (let k = 0; k <= 4; k++) [-1, 1].forEach(side => arch.push(stone(side * (MOUTH.halfW + 0.55 + (k % 2) * 0.15), CAVE_DEPTH - 0.9, k * 0.78, 0.72)));
    for (let k = -2; k <= 2; k++) arch.push(stone(k * 0.8, CAVE_DEPTH - 0.8, MOUTH.height + 0.55 + (2 - Math.abs(k)) * 0.2, 0.8));
    instanced(shapes[0], darkRock, arch);
    /* the black throat you walk into (underworld.js takes over there), a dim glow of the cave's colour, two torches */
    const dark = new THREE.Mesh(new THREE.PlaneGeometry(MOUTH.halfW * 2, MOUTH.height), new THREE.MeshBasicMaterial({ color: 0x020202, side: THREE.DoubleSide }));
    const d = at(0, CAVE_DEPTH - 1.0, MOUTH.height / 2); dark.position.set(d.x, d.y, d.z); dark.rotation.y = faceYaw; group.add(dark);
    const tint = [0x58e0ff, 0xffb040, 0xff3018][c.n - 1];
    const glow = (u, v, y, color, size, opacity) => { const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: haze, color, transparent: true, opacity, depthWrite: false, blending: THREE.AdditiveBlending })); const w = at(u, v, y); s.position.set(w.x, w.y, w.z); s.scale.set(size, size, 1); group.add(s); return s; };
    breath.push(glow(0, CAVE_DEPTH - 1.15, 1.0, tint, 2.4, 0.45));
    [-2.5, 2.5].forEach(u => { const w = at(u, CAVE_DEPTH - 1.2, 0.8); const stick = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.1, 1.6, 6), wood); stick.position.set(w.x, w.y, w.z); group.add(stick); flames.push(glow(u, CAVE_DEPTH - 1.2, 1.75, 0xff8a30, 0.8, 0.95)); });
    const sg = at(3.6, 2.6, 0); board('CAVE ' + c.n, CAVES[c.n - 1].name, sg.x, sg.y, sg.z, faceYaw, 2.2);
  });

  return {
    group,
    spawn: (() => { const p = TRAIL[0], q = TRAIL[8]; return { x: p.x, z: p.z + 9, yaw: Math.atan2(-(MOUNTAIN.x - p.x), -(MOUNTAIN.z - p.z - 9)), pitch: 0.38, trailYaw: Math.atan2(-(q.x - p.x), -(q.z - p.z)) }; })(),
    update(t) {
      const a = flagGeo.attributes.position;
      for (let i = 0; i < a.count; i++) { const x = flagBase[i * 3]; a.setZ(i, Math.sin(x * 2.2 - t * 6) * 0.14 * x); }
      a.needsUpdate = true;
      flames.forEach((f, i) => f.scale.setScalar(0.75 + 0.2 * Math.sin(t * 15 + i) * Math.sin(t * 6 + i * 2)));
      breath.forEach((f, i) => { f.material.opacity = 0.3 + 0.25 * Math.sin(t * 1.1 + i * 2); });
    }
  };
}
