/* ==========================================================================
   detail.js — "don't draw what you can't see": distance culling for small things, and the pooled point lights.

   1. SMALL-PROP CULLING
      register(group)  walks a static building / district once, measures every mesh (a world-space bounding sphere) and
      from then on hides a mesh when it is too small on screen to matter: hidden beyond  max(minDist, radius x K)  metres.
      Big merged meshes (radius over `keep` metres) are judged by the size of their TRIANGLES instead: a mesh made of
      wall-sized triangles (the silhouette) stays visible from anywhere, one made of furniture-sized triangles goes at ~50-100 m.
      K scales with the quality tier (setScale). Meshes are hidden through their LAYER mask, not `.visible`, so a module
      that shows / hides its own meshes (doors, signs, night glow) is never fought over.
      registerInstanced(mesh, dist)  does the same for a static InstancedMesh (shrubs, rocks): only the instances within
      `dist` metres are kept in the draw.
      Checks run 4 times a second and cost a few hundred distance tests.

   2. LIGHT POOL
      three.js r128 is a forward renderer: every real light is paid for by every lit pixel, and changing HOW MANY lights
      exist recompiles every shader (a visible hitch). So the scene keeps a FIXED small number of PointLights (2 / 4 / 6 by
      tier) and lends them, a few times a second, to whichever "virtual" lights matter most where the camera is. A module
      keeps creating its PointLights as before and sets their intensity as before; adopt(group) quietly lifts them out of
      the scene graph and turns them into virtual lights (three.js only charges for lights that are IN the scene).
      A pooled light fades out, moves, and fades in, so a hand-over never pops. Everything that glows but is not among the
      nearest few is carried by its emissive material / glow sprite, which costs nothing.
   ========================================================================== */
/* global THREE */

export function createDetail({ scene }) {
  /* ---------------- 1. small-prop culling ---------------- */
  const sets = [], inst = [];
  let scale = 1, acc = 1, hiddenCount = 0;
  const _s = new THREE.Sphere(), _v = new THREE.Vector3(), _sc = new THREE.Vector3();

  /* typical triangle edge (m) of a mesh, weighted by area: sqrt( sum(area^2) / sum(area) ), in world scale */
  const _a = new THREE.Vector3(), _b = new THREE.Vector3(), _c = new THREE.Vector3();
  function triSize(o) {
    const g = o.geometry, P = g.attributes.position, I = g.index, n = (I ? I.count : P.count) / 3, stride = Math.max(1, Math.floor(n / 4000));   // sample big meshes
    let sa = 0, sa2 = 0;
    for (let t = 0; t < n; t += stride) {
      const i0 = I ? I.getX(t * 3) : t * 3, i1 = I ? I.getX(t * 3 + 1) : t * 3 + 1, i2 = I ? I.getX(t * 3 + 2) : t * 3 + 2;
      _a.fromBufferAttribute(P, i0); _b.fromBufferAttribute(P, i1).sub(_a); _c.fromBufferAttribute(P, i2).sub(_a);
      const ar = _b.cross(_c).length() * 0.5; sa += ar; sa2 += ar * ar;
    }
    o.getWorldScale(_sc);
    const sc = Math.max(_sc.x, _sc.y, _sc.z); triSize.area = sa * stride * sc * sc;
    return sa > 0 ? Math.sqrt(sa2 / sa) * sc : 0;
  }
  function register(group, { k = 60, k2 = 900, minDist = 30, keep = 9, core = 12, far = 230, name = group.name || 'set' } = {}) {
    group.updateMatrixWorld(true);
    const items = []; const box = new THREE.Box3();
    group.traverse(o => {
      if (!(o.isMesh || o.isPoints || o.isLine) || o.isInstancedMesh || !o.geometry || o.userData.keep) return;
      const g = o.geometry; if (!g.boundingSphere) g.computeBoundingSphere(); if (!g.boundingSphere || !isFinite(g.boundingSphere.radius)) return;
      _s.copy(g.boundingSphere).applyMatrix4(o.matrixWorld);
      box.expandByPoint(_s.center);
      if (o.frustumCulled === false) return;                                      // shader-moved things stay
      /* two measures of "too small to see": the whole mesh (radius), and, for big merged meshes, the size of its
         triangles. Area-weighted, so a wall mesh that also carries a few small trims still counts as big wall. */
      let d = _s.radius * k, big = false, area = 0;
      if (_s.radius >= keep) { const e = triSize(o); d = e * k2; big = true; area = triSize.area; if (d > 2500) d = Infinity; }
      items.push({ o, x: _s.center.x, y: _s.center.y, z: _s.center.z, r: _s.radius, d: Math.max(minDist, d), mask: o.layers.mask, off: false, big, area, core: false });
    });
    if (!items.length) return null;
    /* from very far away a building is only its `core`: the handful of big meshes with the most surface (walls, roof, glass) */
    items.filter(i => i.big).sort((a, b) => b.area - a.area).slice(0, core).forEach(i => { i.core = true; });
    const c = box.getCenter(new THREE.Vector3()), set = { name, items, x: c.x, z: c.z, r: box.getSize(_v).length() / 2, maxD: Math.max(...items.map(i => isFinite(i.d) ? i.d : 0)), far, idle: false };
    sets.push(set); acc = 1; return set;
  }
  function registerInstanced(mesh, dist) {
    mesh.updateMatrixWorld(true);
    const n = mesh.count, src = mesh.instanceMatrix.array.slice(0, n * 16), col = mesh.instanceColor ? mesh.instanceColor.array.slice(0, n * 3) : null, pos = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) { _v.set(src[i * 16 + 12], src[i * 16 + 13], src[i * 16 + 14]).applyMatrix4(mesh.matrixWorld); pos[i * 3] = _v.x; pos[i * 3 + 1] = _v.y; pos[i * 3 + 2] = _v.z; }
    inst.push({ mesh, n, src, col, pos, dist, last: -1, cx: 1e9, cz: 1e9 }); acc = 1;
  }
  function cull(cam) {
    hiddenCount = 0;
    for (const set of sets) {
      const ds = Math.hypot(cam.x - set.x, cam.z - set.z) - set.r, farSet = ds > set.far * scale, key = farSet ? 2 : ds > set.maxD * scale ? 1 : 0;
      if (key && set.idle === key) { hiddenCount += set.hiddenN; continue; }      // far away and already sorted out: nothing to do
      let n = 0;
      for (const it of set.items) {
        const dx = cam.x - it.x, dy = cam.y - it.y, dz = cam.z - it.z, lim = it.d * scale + it.r, off = (farSet && !it.core) || dx * dx + dy * dy + dz * dz > lim * lim;
        if (off !== it.off) { it.off = off; it.o.layers.mask = off ? 0 : it.mask; }
        if (off) n++;
      }
      set.idle = key; set.hiddenN = n; hiddenCount += n;
    }
    for (const I of inst) {
      if (Math.hypot(cam.x - I.cx, cam.z - I.cz) < 4 && I.last === scale) continue;       // nothing changed enough to matter
      I.cx = cam.x; I.cz = cam.z; I.last = scale;
      const lim = I.dist * scale, l2 = lim * lim, dst = I.mesh.instanceMatrix.array, dc = I.col ? I.mesh.instanceColor.array : null; let c = 0;
      for (let i = 0; i < I.n; i++) {
        const dx = cam.x - I.pos[i * 3], dz = cam.z - I.pos[i * 3 + 2]; if (dx * dx + dz * dz > l2) continue;
        for (let j = 0; j < 16; j++) dst[c * 16 + j] = I.src[i * 16 + j];
        if (dc) { dc[c * 3] = I.col[i * 3]; dc[c * 3 + 1] = I.col[i * 3 + 1]; dc[c * 3 + 2] = I.col[i * 3 + 2]; }
        c++;
      }
      if (c !== I.mesh.count || c) { I.mesh.instanceMatrix.needsUpdate = true; if (dc) I.mesh.instanceColor.needsUpdate = true; }
      I.mesh.count = c; I.mesh.visible = c > 0;
    }
  }

  /* ---------------- 2. light pool ---------------- */
  const virtual = [], pool = [];
  function adopt(root) {
    root.updateMatrixWorld(true);
    const found = []; root.traverse(o => { if (o.isPointLight && !o.userData.pooled) found.push(o); });
    found.forEach(l => {
      const p = l.getWorldPosition(new THREE.Vector3());
      if (l.parent) l.parent.remove(l);
      l.userData.pooled = true;
      virtual.push({ light: l, pos: p, score: 0, slot: null });
    });
    return found.length;
  }
  function setPoolSize(n) {
    while (pool.length > n) { const s = pool.pop(); if (s.v) s.v.slot = null; scene.remove(s.light); }
    while (pool.length < n) { const light = new THREE.PointLight(0xffffff, 0, 10, 1.6); light.userData.pooled = true; light.name = 'pooledLight' + pool.length; scene.add(light); pool.push({ light, v: null, fade: 0, next: null }); }
  }
  function assign(cam) {
    for (const v of virtual) {
      const l = v.light, d = cam.distanceTo(v.pos), reach = (l.distance || 20) + 25;
      v.score = l.intensity > 0.01 && d < reach * 2.2 ? l.intensity * (l.distance || 20) / (1 + d * d / (reach * reach) * 6) : 0;
    }
    const want = virtual.filter(v => v.score > 0).sort((a, b) => b.score - a.score).slice(0, pool.length);
    for (const s of pool) {
      if (s.v) s.drop = want.indexOf(s.v) < 0;                                  // lost its place: fade out (or won it back: stay)
      if (s.next && want.indexOf(s.next) < 0) { s.next.slot = null; s.next = null; }
    }
    for (const v of want) {
      if (v.slot) continue;
      const s = pool.find(q => !q.v && !q.next) || pool.find(q => q.drop && !q.next);
      if (s) { s.next = v; v.slot = s; }
    }
  }
  function lightsFrame(dt) {
    for (const s of pool) {
      if (s.v && s.drop) { s.fade -= dt * 3.5; if (s.fade <= 0) { s.v.slot = null; s.v = null; s.drop = false; s.fade = 0; } }
      else if (s.v) s.fade = Math.min(1, s.fade + dt * 3.5);
      if (!s.v && s.next) { const v = s.v = s.next, l = v.light; s.next = null; s.fade = 0; s.drop = false; s.light.position.copy(v.pos); s.light.distance = l.distance; s.light.decay = l.decay; }
      if (s.v) { s.light.color.copy(s.v.light.color); s.light.intensity = s.v.light.intensity * s.fade; } else s.light.intensity = 0;
    }
  }

  let lAcc = 1;
  function update(dt, cam) {
    acc += dt; if (acc >= 0.25) { acc = 0; cull(cam); }
    lAcc += dt; if (lAcc >= 0.3) { lAcc = 0; assign(cam); }
    lightsFrame(dt);
  }
  return {
    register, registerInstanced, adopt, setPoolSize, update,
    setScale(s) { if (s !== scale) { scale = s; acc = 1; sets.forEach(q => { q.idle = -1; }); } },
    stats: () => ({ sets: sets.length, tracked: sets.reduce((n, s) => n + s.items.length, 0), hidden: hiddenCount, instanced: inst.map(i => i.mesh.count + '/' + i.n), virtualLights: virtual.length, pool: pool.length, lit: pool.filter(s => s.v).length, lamps: virtual.map(v => +v.light.intensity.toFixed(2) + '@' + Math.round(v.score * 10) / 10 + (v.slot ? '*' : '')).join(' ') })
  };
}
