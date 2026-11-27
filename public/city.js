/* city.js: NEW CITY, 15 buildings: 3 from the Downtown City MegaKit and 12 built in citytowers.js (Phase 8). Packed by tools/glb/packcity.mjs.
   .glb files are cached immutable for a year: any change to the model needs a NEW file name (v3, v4...).
   Loads after the world is playable; if it fails there is just an empty paved square. ?city=0 turns it off. */
export const CITY = { x: -135, z: -165 };           // front line of the middle row, facing south to town; the plaza is in townplan.js
import { createTowers } from './citytowers.js';

const BASE = 'assets/models/city/';

const script = src => new Promise((res, rej) => { const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = () => rej(new Error(src)); document.head.appendChild(s); });

export function createCity({ scene, terrainH, colliders }) {
  const group = new THREE.Group(); group.name = 'city'; scene.add(group);
  const status = { loaded: false, error: '', buildings: 0 };
  /* the code-built towers and shops need no download, so they are there from the first frame */
  const towerGroup = new THREE.Group(); towerGroup.position.set(CITY.x, 0, CITY.z); group.add(towerGroup);
  const towers = createTowers({ group: towerGroup, y: terrainH(CITY.x, CITY.z) + 0.04 });
  towers.solids.forEach(s => colliders.push({ x0: CITY.x + s.x0, x1: CITY.x + s.x1, z0: CITY.z + s.z0, z1: CITY.z + s.z1 }));
  status.buildings = 12;
  const centre = new THREE.Vector3(CITY.x, 0, CITY.z);
  async function load() {
    if (!THREE.GLTFLoader) await script('vendor/GLTFLoader.js');
    const [info, gltf] = await Promise.all([
      fetch(BASE + 'city.json', { cache: 'no-cache' }).then(r => { if (!r.ok) throw new Error('city.json ' + r.status); return r.json(); }),
      new Promise((res, rej) => new THREE.GLTFLoader().load(BASE + 'city_v2.glb', res, undefined, rej))
    ]);
    const y = terrainH(CITY.x, CITY.z) + 0.04;
    gltf.scene.traverse(o => {
      if (!o.isMesh) return;
      const m = o.material, cut = m.alphaTest > 0 || m.transparent;
      o.material = new THREE.MeshLambertMaterial({ map: m.map, color: m.color, emissiveMap: m.map, emissive: new THREE.Color(0.22, 0.2, 0.18),   // lifts the shaded side 
        alphaTest: cut ? 0.4 : 0, side: cut ? THREE.DoubleSide : THREE.FrontSide });
      o.castShadow = o.receiveShadow = true;
    });
    gltf.scene.position.set(CITY.x, y, CITY.z);
    group.add(gltf.scene);
    info.solids.forEach(s => colliders.push({ x0: CITY.x + s.x0, x1: CITY.x + s.x1, z0: CITY.z + s.z0, z1: CITY.z + s.z1 }));
    status.loaded = true; status.buildings += info.solids.length;
  }
  const ready = load().catch(e => { status.error = String((e && e.message) || e); console.warn('[city] not loaded', e); });
  return { group, ready, setNight: towers.setNight, stats: () => Object.assign({}, status),
    /* not drawn from far across the map */
    update: cam => { group.visible = Math.hypot(cam.x - centre.x, cam.z - centre.z) < 460; } };
}
