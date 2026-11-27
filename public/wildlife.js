/* wildlife.js: village animals (cattle, donkeys, dogs) and the SILENT GOLDY tortoise statue (Phase 7, part 1).
   Loads after the world is up so it never delays the start; if anything fails the world just has no animals. ?animals=0 turns it off.
   Only the nearest few are drawn and animated; how many comes from quality.js (animals / animalDist). */
import { mulberry32, TAU, HALF } from './config.js';

const BASE = 'assets/models/life/';
const KINDS = {
  cow:    { height: 1.55, walk: 0.8, shy: 3.2 },
  bull:   { height: 1.7,  walk: 0.75, shy: 3.5 },
  donkey: { height: 1.5,  walk: 0.9, shy: 2.8 },
  dog:    { height: 0.75, walk: 1.5, shy: 0, friendly: true }
};
const STATUE = { x: -135, z: -52, height: 2.8 };           // civic square, between the fountain and the town-hall view point

const script = src => new Promise((res, rej) => { const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = () => rej(new Error(src)); document.head.appendChild(s); });

export function createWildlife({ scene, terrainH, blocked, colliders, herds }) {
  const group = new THREE.Group(); group.name = 'wildlife'; scene.add(group);
  const animals = [], status = { loaded: [], errors: [], statue: false };
  let cap = 5, reach = 50, shadows = true, shown = 0;
  const rng = mulberry32(7712);

  const solid = (x, z) => Math.abs(x) > HALF - 8 || Math.abs(z) > HALF - 8 || blocked(x, z) ||
    colliders.some(c => x > c.x0 - 0.9 && x < c.x1 + 0.9 && z > c.z0 - 0.9 && z < c.z1 + 0.9);
  /* nearest open spot to a wanted point */
  function open(x, z) {
    for (let r = 0; r < 60; r += 3) for (let a = 0; a < 12; a++) {
      const px = x + Math.cos(a / 12 * TAU) * r, pz = z + Math.sin(a / 12 * TAU) * r;
      if (!solid(px, pz) && !solid(px + 2, pz) && !solid(px - 2, pz) && !solid(px, pz + 2) && !solid(px, pz - 2)) return { x: px, z: pz };
    }
    return null;
  }

  function spawn(kind, tpl, home) {
    const spot = open(home.x + (rng() - 0.5) * 12, home.z + (rng() - 0.5) * 12); if (!spot) return;
    const K = KINDS[kind], model = THREE.SkeletonUtils.clone(tpl.scene), root = new THREE.Group();
    model.scale.multiplyScalar(tpl.scale * (0.9 + rng() * 0.2)); root.add(model);
    root.position.set(spot.x, terrainH(spot.x, spot.z), spot.z); root.rotation.y = rng() * TAU; root.visible = false;
    const meshes = []; model.traverse(o => { if (o.isSkinnedMesh) { o.material = tpl.material; o.frustumCulled = false; meshes.push(o); } });
    const mixer = new THREE.AnimationMixer(model), act = {};
    tpl.clips.forEach(c => act[c.name] = mixer.clipAction(c));
    animals.push({ kind, K, root, mixer, act, meshes, home: spot, state: '', t: 0, goal: root.rotation.y, lag: 0 });
    const a = animals[animals.length - 1]; setState(a, 'idle'); mixer.update(rng() * 3);
  }

  function setState(a, s, seconds) {
    a.t = seconds !== undefined ? seconds : s === 'walk' ? 3 + rng() * 5 : 4 + rng() * 8;
    if (a.state === s) return;
    const next = a.act[s] || a.act.idle, prev = a.act[a.state];
    if (next) { next.reset().fadeIn(0.35).play(); if (prev && prev !== next) prev.fadeOut(0.35); }
    a.state = s;
  }

  function think(a, dt, player) {
    const p = a.root.position, dx = player.x - p.x, dz = player.z - p.z, d = Math.hypot(dx, dz);
    a.t -= dt;
    if (a.K.friendly && d < 9 && d > 2.2) { a.goal = Math.atan2(dx, dz); setState(a, 'walk', 0.5); }           // dogs come to say hello
    else if (a.K.friendly && d <= 2.2) { a.goal = Math.atan2(dx, dz); setState(a, 'idle', 1); }
    else if (a.K.shy && d < a.K.shy) { a.goal = Math.atan2(-dx, -dz); setState(a, 'walk', 2); }                // cattle and donkeys step away
    else if (a.t <= 0) {
      const r = rng();
      if (r < 0.35) { const far = Math.hypot(a.home.x - p.x, a.home.z - p.z) > 12; a.goal = far ? Math.atan2(a.home.x - p.x, a.home.z - p.z) : rng() * TAU; setState(a, 'walk'); }
      else setState(a, r < 0.75 && !a.K.friendly ? 'eating' : 'idle');
    }
    let turn = a.goal - a.root.rotation.y; turn = Math.atan2(Math.sin(turn), Math.cos(turn));
    a.root.rotation.y += Math.max(-2.2 * dt, Math.min(2.2 * dt, turn));
    if (a.state === 'walk') {
      const step = a.K.walk * dt, fx = Math.sin(a.root.rotation.y), fz = Math.cos(a.root.rotation.y);
      if (solid(p.x + fx * (step + 0.9), p.z + fz * (step + 0.9))) { a.goal = a.root.rotation.y + Math.PI * (0.6 + rng() * 0.8); }
      else { p.x += fx * step; p.z += fz * step; p.y = terrainH(p.x, p.z); }
    }
  }

  let sortIn = 0;
  function update(dt, cam, player) {
    sortIn -= dt;
    if (sortIn <= 0) {
      sortIn = 0.5; shown = 0;
      animals.map(a => [Math.hypot(a.root.position.x - cam.x, a.root.position.z - cam.z), a]).sort((p, q) => p[0] - q[0]).forEach(([d, a]) => {
        a.root.visible = d < reach && shown < cap; if (a.root.visible) shown++;
        a.near = d < 20;
        a.meshes.forEach(m => m.castShadow = shadows && a.near);
      });
    }
    for (const a of animals) {
      if (!a.root.visible) continue;
      think(a, dt, player);
      a.lag += dt;                                            // far animals animate at about 12 fps
      if (a.near || a.lag > 0.08) { a.mixer.update(a.lag); a.lag = 0; }
    }
  }

  function setQuality(s) { cap = s.animals; reach = s.animalDist; shadows = s.tier > 0; sortIn = 0; }

  async function load() {
    try {
      if (!THREE.GLTFLoader) await script('vendor/GLTFLoader.js');
      if (!THREE.SkeletonUtils) await script('vendor/SkeletonUtils.js');
    } catch (e) { status.errors.push(e.message); return; }
    const loader = new THREE.GLTFLoader(), get = f => new Promise((res, rej) => loader.load(BASE + f + '.glb', res, undefined, rej));
    const fail = (what, e) => { status.errors.push(what); console.warn('[wildlife] ' + what + ' not loaded', e); };
    for (const [kind, K] of Object.entries(KINDS)) {
      try {
        const g = await get(kind), material = new THREE.MeshLambertMaterial({ vertexColors: true, skinning: true });   // plain: the tree haze patch mis-places skinned rigs and washes them grey
        /* real height of the posed model (the rig carries its own scale) */
        g.scene.updateMatrixWorld(true);
        let lo = 1e9, hi = -1e9; const v = new THREE.Vector3();
        g.scene.traverse(o => { if (!o.isSkinnedMesh) return; o.skeleton.update(); const pos = o.geometry.attributes.position;
          for (let i = 0; i < pos.count; i += 3) { v.fromBufferAttribute(pos, i); o.boneTransform(i, v); v.applyMatrix4(o.matrixWorld); lo = Math.min(lo, v.y); hi = Math.max(hi, v.y); } });
        const tpl = { scene: g.scene, clips: g.animations, material, scale: K.height / Math.max(0.01, hi - lo) };
        (herds[kind] || []).forEach(home => spawn(kind, tpl, home));
        status.loaded.push(kind); sortIn = 0;
      } catch (e) { fail(kind, e); }
    }
    try {
      const g = await get('goldy'), statue = g.scene, box = new THREE.Box3().setFromObject(statue), sc = STATUE.height / (box.max.y - box.min.y);
      const mats = new Map();
      statue.traverse(o => {
        if (!o.isMesh) return;
        const m = o.material;
        if (!mats.has(m.name)) {                                // the game has no reflection map, so gold is painted: warm colour + highlight
          const dark = /obsidian/i.test(m.name), c = m.color.clone(); if (!dark) c.multiply(new THREE.Color(0.9, 0.7, 0.32));
          mats.set(m.name, new THREE.MeshPhongMaterial({ color: c, specular: new THREE.Color(dark ? 0x333344 : 0xb88a2a), shininess: dark ? 60 : 28, emissive: c.clone().multiplyScalar(dark ? 0 : 0.06) }));
        }
        o.material = mats.get(m.name); o.castShadow = o.receiveShadow = true;
      });
      statue.scale.setScalar(sc);
      statue.position.set(STATUE.x, terrainH(STATUE.x, STATUE.z) - box.min.y * sc, STATUE.z);
      group.add(statue); status.statue = true;
      const half = (box.max.x - box.min.x) * sc * 0.4;
      colliders.push({ x0: STATUE.x - half, x1: STATUE.x + half, z0: STATUE.z - half, z1: STATUE.z + half });
    } catch (e) { fail('goldy', e); }
  }

  const add = a => group.add(a);
  const ready = load().then(() => { animals.forEach(a => add(a.root)); sortIn = 0; });
  return { group, update, setQuality, ready, stats: () => ({ total: animals.length, shown, loaded: status.loaded.slice(), statue: status.statue, errors: status.errors.slice() }),
    list: () => animals.map(a => ({ kind: a.kind, x: a.root.position.x, z: a.root.position.z, state: a.state })) };
}
