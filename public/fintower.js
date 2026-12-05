/* fintower.js: FIN TOWER, the landmark skyscraper of KOPALA (exterior only; the interior is a separate task).
   Model: assets/models/buildings/chiloz-tower/exterior_v1.glb (JOKACHI Labs, 2,576 triangles, 12 meshes, 14 materials). Immutable cache: a changed
   model needs a NEW file name (exterior_v2.glb). Node names, anchors and collider boxes are kept exactly as supplied.
   Frame: the GLB origin is the centre of the podium at ground level and its entrance faces +Z. FIN_TOWER (layout.js) turns it half a circle so the
   entrance faces north onto the city plaza; every collider and anchor below is derived from that one transform.
   Loading: after the world is playable, GLTFLoader from vendor/, never blocks. If the GLB fails, a plain code-built massing of the same footprint is
   shown instead and the colliders stay, so the lot is never an empty hole. ?fintower=0 turns it off. */
/* global THREE */
import { FIN_TOWER } from './layout.js';

const URL = 'assets/models/buildings/chiloz-tower/exterior_v1.glb';
const script = src => new Promise((res, rej) => { const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = () => rej(new Error(src)); document.head.appendChild(s); });

/* collider boxes in model space (centre, size), copied from the GLB `Colliders` group; the GLB is read again once loaded and wins if it differs */
export const FIN_COLS = [
  ['COL_PODIUM', 0, 3.6, 0, 56, 7.2, 36], ['COL_WING_L', -36, 1.8, 6, 16, 3.6, 24], ['COL_WING_R', 35, 3.6, 1, 14, 7.2, 22], ['COL_CORE', 0, 9, -3, 15, 3.6, 13],
  ['COL_SHAFT', 0, 36, -3, 29, 50.4, 26], ['COL_CROWN', 0, 65, -3, 30.8, 7.2, 27.8], ['COL_CANOPY_COLUMN_L', -6.4, 1.95, 24.8, 0.7, 3.9, 0.7], ['COL_CANOPY_COLUMN_R', 6.4, 1.95, 24.8, 0.7, 3.9, 0.7]
];
const FAR = 900;                                       // the tower is a landmark: drawn from almost anywhere on the 1000 m map

export function createFinTower({ scene, terrainH, colliders }) {
  const T = FIN_TOWER, c = Math.cos(T.rot), s = Math.sin(T.rot);
  /* model (x, z) -> world, for a rotation about Y by T.rot */
  const toWorld = (x, z) => [T.x + x * c + z * s, T.z - x * s + z * c];
  const box = (cx, cz, sx, sz) => { const a = toWorld(cx - sx / 2, cz - sz / 2), b = toWorld(cx + sx / 2, cz + sz / 2); return { x0: Math.min(a[0], b[0]), x1: Math.max(a[0], b[0]), z0: Math.min(a[1], b[1]), z1: Math.max(a[1], b[1]), tower: true }; };
  const y0 = terrainH(T.x, T.z - 20) + 0.03;           // ground in front of the entrance; the back of the podium is let into the rise behind it
  const group = new THREE.Group(); group.name = 'FIN_TOWER'; group.position.set(T.x, y0, T.z); group.rotation.y = T.rot; scene.add(group);
  const status = { loaded: false, fallback: false, error: '', tris: 0, colliders: 0 };
  let mine = [], tower = null, night = 0;
  const addCols = list => { mine.forEach(m => { const i = colliders.indexOf(m); if (i >= 0) colliders.splice(i, 1); }); mine = list; list.forEach(m => colliders.push(m)); status.colliders = list.length; };
  addCols(FIN_COLS.map(([, cx, , cz, sx, , sz]) => box(cx, cz, sx, sz)));            // solid from the first frame, whether or not the model arrives

  function fallbackMassing() {
    const m = new THREE.MeshLambertMaterial({ color: 0x8a96a2 }), g = new THREE.Group(); g.name = 'FIN_TOWER_fallback';
    FIN_COLS.slice(0, 6).forEach(([, cx, cy, cz, sx, sy, sz]) => { const b = new THREE.Mesh(new THREE.BoxGeometry(sx, sy, sz), m); b.position.set(cx, cy, cz); g.add(b); });
    group.add(g); status.fallback = true;
  }

  /* Lambert like the rest of the city: cheaper than the glTF PBR material on a phone, and there is no environment map for metal to reflect */
  function convert(root) {
    const done = new Map();
    root.traverse(o => {
      if (!o.isMesh) return;
      const m = o.material; status.tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3;
      let n = done.get(m);
      if (!n) {
        n = new THREE.MeshLambertMaterial({ name: m.name, map: m.map, color: m.color, emissive: m.emissive, emissiveMap: m.emissiveMap, emissiveIntensity: m.emissiveIntensity, transparent: m.transparent, opacity: m.opacity });
        if (m.name === 'M_TOWER_GLASS') n.color.setRGB(0.1, 0.2, 0.3);                                  // by day the glass reads blue, not black
        if (m.name === 'M_GLASS_PODIUM' || m.name === 'M_GLASS_DOOR') n.color.setRGB(0.12, 0.2, 0.26);
        done.set(m, n);
      }
      o.material = n; o.castShadow = o.receiveShadow = !/^BRAND_|^BillboardFrame|^ExteriorLights/.test(o.name);
    });
    return done;
  }

  /* day / night: the supplied recipe (README), scaled by how dark it is */
  function setNight(n) {
    night = n; if (!tower) return;
    const d = n > 0.15 ? n : 0;
    tower.traverse(o => {
      if (!o.isMesh) return; const m = o.material, name = m.name;
      if (name === 'M_TOWER_GLASS') m.emissiveIntensity = d * 1.6 + (d ? 0 : 0.18);
      else if (name.startsWith('M_BRAND_') || name === 'M_SIGN') m.emissiveIntensity = 0.3 + d * 0.7;
      else if (name === 'M_LIGHT_EMISSIVE') m.emissiveIntensity = d;
      else if (name === 'M_GLASS_PODIUM' || name === 'M_GLASS_DOOR') m.emissiveIntensity = 0.15 + d * 0.85;
    });
  }

  /* the glass entrance door: the supplied model has it as ONE quad (M_GLASS_DOOR, 4.8 m wide, z 18.12). It is split here into two sliding leaves, meshes and
     materials untouched, so the door opens when somebody walks up to it. The geometry and the bronze frame stay exactly as supplied. */
  const leaves = []; let doorOpen = 0, lastT = 0;
  function splitDoor() {
    let quad = null; tower.traverse(o => { if (o.isMesh && o.material.name === 'M_GLASS_DOOR') quad = o; });
    if (!quad || !quad.parent) return;
    const parent = quad.parent;
    [-1, 1].forEach(side => {
      const m = new THREE.Mesh(quad.geometry, quad.material); m.name = 'ENTRANCE_DOOR_' + (side < 0 ? 'L' : 'R');
      m.scale.x = 0.5; m.position.copy(quad.position); m.position.x += side * 1.2; m.userData.baseX = m.position.x; m.userData.side = side;
      m.castShadow = m.receiveShadow = false; parent.add(m); leaves.push(m);
    });
    parent.remove(quad);
  }
  const door = toWorld(0, 18.12);

  async function load() {
    if (!THREE.GLTFLoader) await script('vendor/GLTFLoader.js');
    const gltf = await new Promise((res, rej) => { const t = setTimeout(() => rej(new Error('timeout')), 30000); new THREE.GLTFLoader().load(URL, g => { clearTimeout(t); res(g); }, undefined, e => { clearTimeout(t); rej(e); }); });
    tower = gltf.scene; tower.name = 'CHILOZ_TOWER';
    const cols = tower.getObjectByName('Colliders'), anchors = tower.getObjectByName('Anchors');
    if (cols) {                                            // the model's own boxes are the truth
      const list = []; cols.children.forEach(n => { const z = n.userData && n.userData.size; if (z && n.userData.type === 'box') list.push(box(n.position.x, n.position.z, z[0], z[2])); });
      if (list.length === FIN_COLS.length) addCols(list);
      cols.visible = false;
    }
    if (anchors) anchors.visible = false;
    convert(tower);
    splitDoor();
    group.add(tower); status.loaded = true;
    setNight(night);
  }
  const ready = (new URLSearchParams(location.search).get('fintower') === '0' ? Promise.resolve() : load())
    .catch(e => { status.error = String((e && e.message) || e); console.warn('[fintower] not loaded, using a plain massing', e); fallbackMassing(); });

  return {
    group, ready, setNight, stats: () => Object.assign({}, status),
    /* anchors for the interior task, in world space: entrance, exit spawn, rooftop deck / lounge door, brand panels, beacons */
    anchor(name) { const n = tower && tower.getObjectByName(name); if (!n) return null; const v = new THREE.Vector3(); n.getWorldPosition(v); return { x: v.x, y: v.y, z: v.z, yaw: T.rot, data: n.userData }; },
    /* swap the artwork of a brand panel: name BRAND_CHILOZ | BRAND_JOKACHI | BRAND_SILENT | BRAND_BUNNY, texture ratio 4:1 (1024 x 256) */
    setBrandTexture(name, tex) { const o = tower && tower.getObjectByName(name); if (!o) return false; o.material.map = o.material.emissiveMap = tex; o.material.needsUpdate = true; return true; },
    update(cam) {
      group.visible = Math.hypot(cam.x - T.x, cam.z - T.z) < FAR;
      if (!leaves.length || !group.visible) return;
      const now = performance.now(), dt = Math.min(0.1, (now - (lastT || now)) / 1000); lastT = now;
      const want = Math.hypot(cam.x - door[0], cam.z - door[1]) < 11 ? 1 : 0;           // the camera trails the player by a few metres
      doorOpen += Math.max(-dt * 1.4, Math.min(dt * 1.4, want - doorOpen));
      leaves.forEach(m => { m.position.x = m.userData.baseX + m.userData.side * doorOpen * 1.0; });
    },
    footprint: () => mine.map(m => Object.assign({}, m))
  };
}
