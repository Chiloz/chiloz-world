/* Parked cars from the car pack (assets/models/cars.json, built by tools/packcars.py).
   All the cars of one car park are baked into a single vertex-coloured mesh: one draw call per site. */
import { patchTreeMaterial } from './trees.js';

const PAINTS = { red: '#a8231c', white: '#e8e8e4', black: '#15161a', blue: '#1f4f9a', silver: '#aab0b8', green: '#2f6b45', yellow: '#e8b012', orange: '#d4621a' };
const OWN = { Cop: '#e8e8e4', NormalCar1: '#3f6fae', NormalCar2: '#8fabc4', SUV: '#d8d8d4', SportsCar: '#d4621a', SportsCar2: '#e8e8e4', Taxi: '#e8b012' };
const PARTS = { glass: '#16222e', tyre: '#0d0e10', trim: '#4a4e55', head: '#fff2c4', tail: '#b3150f', chrome: '#d5d8dc', beacon: '#1a4fe0' };
const SCALE = 1.05;
let pack = null;
const load = () => pack || (pack = fetch('assets/models/cars.json').then(r => { if (!r.ok) throw new Error('cars.json ' + r.status); return r.json(); }));

/* list: [{ model, paint, x, y, z, yaw }]  (yaw 0 = nose towards +z). Colliders stay with whoever places the cars. */
export function placeCars(parent, list, { name = 'parkedCars', lite = false } = {}) {
  const mat = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.42, metalness: 0.25 });
  patchTreeMaterial(mat, {});
  const mesh = new THREE.Mesh(new THREE.BufferGeometry(), mat);
  mesh.name = name; mesh.castShadow = !lite; mesh.receiveShadow = true; mesh.visible = false;
  /* wrapped in a level-of-detail node so a car park too far off to make out costs nothing at all */
  const lod = new THREE.LOD(), mid = new THREE.Vector3();
  list.forEach(c => mid.add(new THREE.Vector3(c.x, c.y, c.z))); mid.multiplyScalar(1 / Math.max(1, list.length));
  lod.position.copy(mid); lod.addLevel(mesh, 0); lod.addLevel(new THREE.Object3D(), lite ? 190 : 170); parent.add(lod);
  return load().then(models => {
    const pos = [], col = [], tint = {};
    const lin = h => tint[h] || (tint[h] = new THREE.Color(h).convertSRGBToLinear());
    for (const car of list) {
      const m = models[car.model]; if (!m) continue;
      const c = Math.cos(car.yaw), s = Math.sin(car.yaw), body = PAINTS[car.paint] || OWN[car.model];
      const parts = lite ? m.lite : m.parts;
      for (const part in parts) {
        const k = lin(part === 'paint' ? body : part === 'paint2' ? '#2a2c31' : PARTS[part] || PARTS.trim);
        for (const i of parts[part]) {
          const x = m.v[i * 3] / 1000 * SCALE, y = m.v[i * 3 + 1] / 1000 * SCALE, z = m.v[i * 3 + 2] / 1000 * SCALE;
          pos.push(car.x - mid.x + x * c + z * s, car.y - mid.y + y, car.z - mid.z - x * s + z * c); col.push(k.r, k.g, k.b);
        }
      }
    }
    const g = mesh.geometry;
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
    g.computeVertexNormals(); g.computeBoundingSphere(); mesh.visible = true;
    return mesh;
  }).catch(err => { console.warn('parked cars unavailable:', err.message); return null; });
}
