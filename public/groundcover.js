/* groundcover.js: GLB rocks, ferns, flowers and plants around the player (Phase 6).
   One InstancedMesh per model part; the instances are re-picked from a fixed seeded layout as you move,
   so draw calls stay constant however big the map is. Radius and count come from quality.js. */
import { HALF, TAU, mulberry32 } from './config.js';
import { SKYU } from './environment.js';
import { leafTexture, patchTreeMaterial } from './trees.js';

const CELL = 8, MAX_R = 60, MAX_PER_CELL = 6;

export function createGroundCover({ scene, terrainH, blocked, models }) {
  const group = new THREE.Group(); group.name = 'groundcover'; scene.add(group);
  const textures = new Map();
  const texture = img => {
    if (!textures.has(img)) {
      const c = document.createElement('canvas'); c.width = img.width; c.height = img.height; c.getContext('2d').drawImage(img, 0, 0);
      textures.set(img, leafTexture(c));
    }
    return textures.get(img);
  };
  const materials = new Map();
  const material = p => materials.get(p.mat) || materials.set(p.mat, patchTreeMaterial(new THREE.MeshLambertMaterial({
    map: p.image ? texture(p.image) : null, vertexColors: true, side: p.rock ? THREE.FrontSide : THREE.DoubleSide, alphaTest: p.rock ? 0 : 0.4
  }), { sway: !p.rock, trans: p.rock ? 0 : 0.3 })).get(p.mat);

  const cap = [];   // instances per model
  const total = models.reduce((s, m) => s + m.cfg.weight, 0);
  const kinds = models.map(m => {
    const n = Math.ceil(Math.PI * MAX_R * MAX_R / (CELL * CELL) * MAX_PER_CELL * m.cfg.weight / total * 1.2);
    cap.push(n);
    return m.parts.map(p => {
      const mesh = new THREE.InstancedMesh(p.geo, material(p), n);
      mesh.name = 'cover:' + p.key; mesh.count = 0; mesh.frustumCulled = false; mesh.castShadow = false; mesh.receiveShadow = true;
      mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage); group.add(mesh); return mesh;
    });
  });

  /* the layout of one cell never changes, so a rock stays where you left it */
  const cells = new Map(), m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), pos = new THREE.Vector3(), scl = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0);
  function cell(i, j) {
    const key = (i + 512) * 1024 + (j + 512);
    let list = cells.get(key); if (list) return list;
    const rng = mulberry32(key * 31 + 17); list = [];
    for (let a = 0; a < MAX_PER_CELL; a++) {
      let r = rng() * total, k = 0; while (k < models.length - 1 && (r -= models[k].cfg.weight) > 0) k++;
      const x = (i + rng()) * CELL, z = (j + rng()) * CELL, yaw = rng() * TAU, s = 0.75 + rng() * 0.5;
      if (Math.abs(x) > HALF - 4 || Math.abs(z) > HALF - 4 || blocked(x, z)) continue;
      q.setFromAxisAngle(up, yaw);
      list.push({ k, x, z, order: a, m: new THREE.Matrix4().compose(pos.set(x, terrainH(x, z) - 0.04, z), q, scl.set(s, s, s)) });
    }
    cells.set(key, list); return list;
  }

  let radius = 30, perCell = 3, lastX = 1e9, lastZ = 1e9, shown = 0;
  function refill(cx, cz) {
    const n = new Array(models.length).fill(0), reach = Math.ceil(radius / CELL), ci = Math.floor(cx / CELL), cj = Math.floor(cz / CELL);
    shown = 0;
    for (let i = ci - reach; i <= ci + reach; i++) for (let j = cj - reach; j <= cj + reach; j++) {
      for (const it of cell(i, j)) {
        if (it.order >= perCell || n[it.k] >= cap[it.k] || Math.hypot(it.x - cx, it.z - cz) > radius) continue;
        kinds[it.k].forEach(mesh => mesh.setMatrixAt(n[it.k], it.m)); n[it.k]++; shown++;
      }
    }
    kinds.forEach((meshes, k) => meshes.forEach(mesh => { mesh.count = n[k]; mesh.visible = n[k] > 0; mesh.instanceMatrix.needsUpdate = true; }));
  }
  function update(cam) {
    if (Math.hypot(cam.x - lastX, cam.z - lastZ) < 4) return;
    lastX = cam.x; lastZ = cam.z; refill(cam.x, cam.z);
  }
  function setQuality(s) { radius = Math.min(MAX_R, s.coverDist); perCell = Math.min(MAX_PER_CELL, s.coverPerCell); lastX = 1e9; }
  return { group, update, setQuality, stats: () => ({ instances: shown, meshes: group.children.length, radius }) };
}
