/* ==========================================================================
   streetlights.js — every lamp in the town, the lanes, the plazas and the football ground.

   Cost model (PLAN.md §3, "lights"): a lamp is NEVER a real light on its own.
     posts   : one InstancedMesh per height class (3 draw calls for all ~80 posts)
     bulbs   : one InstancedMesh, emissive, brightness = night factor
     glow    : one additive Points object (a soft halo round every bulb), 1 draw call
     pools   : one InstancedMesh of additive discs on the ground under each lamp (the "pool of light"), 1 draw call
     light   : one VIRTUAL PointLight per lamp (not in the scene graph). detail.adopt() lends the 2 / 4 / 6 real lights of the
               tier to the nearest lit lamps; the rest are carried by the glow + pool above.
   createStreetLights({ scene, lamps, terrainH, dirTo }) -> { group, setNight, count, lights }
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';

function glowTexture(inner = 0.12) {
  const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d');
  const gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  gr.addColorStop(0, 'rgba(255,236,190,1)'); gr.addColorStop(inner, 'rgba(255,214,140,0.75)'); gr.addColorStop(0.5, 'rgba(255,184,90,0.22)'); gr.addColorStop(1, 'rgba(255,170,70,0)');
  g.fillStyle = gr; g.fillRect(0, 0, 64, 64);
  const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t;
}

function postGeometry(h) {
  const parts = [];
  const cyl = (r0, r1, y0, y1, seg = 8) => { const g = new THREE.CylinderGeometry(r1, r0, y1 - y0, seg, 1); g.translate(0, (y0 + y1) / 2, 0); parts.push(g); };
  const box = (w, hh, d, x, y, z) => { const g = new THREE.BoxGeometry(w, hh, d); g.translate(x, y, z); parts.push(g); };
  cyl(0.11, 0.07, 0, h); cyl(0.17, 0.17, 0, 0.35);                                 // pole + foot
  box(1.3, 0.07, 0.07, 0.62, h - 0.05, 0);                                          // arm toward +x
  box(0.55, 0.1, 0.26, 1.18, h - 0.02, 0); box(0.46, 0.05, 0.2, 1.18, h - 0.1, 0);  // lamp head
  let n = 0; parts.forEach(g => { n += g.attributes.position.count; });
  const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3); let o = 0; const idx = [];
  parts.forEach(g => { pos.set(g.attributes.position.array, o * 3); nor.set(g.attributes.normal.array, o * 3); g.index.array.forEach(i => idx.push(i + o)); o += g.attributes.position.count; });
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); g.setIndex(idx); return g;
}

export function createStreetLights({ scene, lamps, terrainH, dirTo }) {
  const group = new THREE.Group(); group.name = 'streetlights'; scene.add(group);
  const classes = { street: 6.2, plaza: 5, lane: 5.4, flood: 14 };
  const byH = {}; lamps.forEach(l => { (byH[l.h] = byH[l.h] || []).push(l); });
  const postMat = patchTreeMaterial(new THREE.MeshStandardMaterial({ color: 0x25282d, roughness: 0.55, metalness: 0.5 }), {});
  const M4 = new THREE.Matrix4(), Q = new THREE.Quaternion(), V = new THREE.Vector3(), S1 = new THREE.Vector3(1, 1, 1), UP = new THREE.Vector3(0, 1, 0);
  const bulbs = [], lights = [], items = [];
  Object.keys(byH).forEach(hs => {
    const h = +hs, list = byH[hs], im = new THREE.InstancedMesh(postGeometry(h), postMat, list.length);
    im.castShadow = false; im.frustumCulled = false; im.userData.keep = true;
    list.forEach((l, i) => {
      const a = dirTo(l);                                                // yaw (radians): where the arm points (toward the road)
      const y = terrainH(l.x, l.z);
      Q.setFromAxisAngle(UP, -a); V.set(l.x, y, l.z); M4.compose(V, Q, S1); im.setMatrixAt(i, M4);
      const bx = l.x + Math.cos(a) * 1.18, bz = l.z + Math.sin(a) * 1.18, by = y + h - 0.16;
      bulbs.push({ x: bx, y: by, z: bz, gy: terrainH(bx, bz), k: l.k, h });
    });
    im.instanceMatrix.needsUpdate = true; group.add(im);
  });
  /* bulbs (emissive) */
  const bulbMat = new THREE.MeshBasicMaterial({ color: 0x3a3428, fog: true });
  const bm = new THREE.InstancedMesh(new THREE.SphereGeometry(0.17, 8, 6), bulbMat, bulbs.length); bm.frustumCulled = false; bm.userData.keep = true;
  bulbs.forEach((b, i) => { M4.makeTranslation(b.x, b.y, b.z); bm.setMatrixAt(i, M4); });
  group.add(bm);
  /* halos */
  const gp = new Float32Array(bulbs.length * 3); bulbs.forEach((b, i) => { gp[i * 3] = b.x; gp[i * 3 + 1] = b.y; gp[i * 3 + 2] = b.z; });
  const gg = new THREE.BufferGeometry(); gg.setAttribute('position', new THREE.BufferAttribute(gp, 3));
  const glowMat = new THREE.PointsMaterial({ map: glowTexture(), size: 2.6, sizeAttenuation: true, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0, fog: false });
  const glow = new THREE.Points(gg, glowMat); glow.frustumCulled = false; glow.userData.keep = true; group.add(glow);
  /* pools of light on the ground */
  const poolMat = new THREE.MeshBasicMaterial({ map: glowTexture(0.02), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0, polygonOffset: true, polygonOffsetFactor: -6, polygonOffsetUnits: -6, fog: false });
  const pg = new THREE.PlaneGeometry(1, 1); pg.rotateX(-Math.PI / 2);
  const pm = new THREE.InstancedMesh(pg, poolMat, bulbs.length); pm.frustumCulled = false; pm.userData.keep = true;
  bulbs.forEach((b, i) => { const r = b.k === 'flood' ? 34 : b.k === 'street' ? 15 : 11; V.set(b.x - Math.cos(0) * 0, b.gy + 0.13, b.z); M4.compose(V, Q.identity(), new THREE.Vector3(r, 1, r)); pm.setMatrixAt(i, M4); });
  group.add(pm);
  /* virtual real lights, adopted by detail.js */
  bulbs.forEach(b => {
    const flood = b.k === 'flood', l = new THREE.PointLight(0xffc77a, 0, flood ? 46 : 17, 1.6); l.position.set(b.x, b.y - 0.3, b.z); l.userData.flood = flood; group.add(l); lights.push(l);
  });
  function setNight(n) {
    const k = Math.max(0, Math.min(1, (n - 0.25) / 0.6));              // come on at dusk, fully lit when it is dark
    bulbMat.color.setRGB(0.23 + 0.77 * k, 0.2 + 0.7 * k, 0.16 + 0.45 * k);
    glowMat.opacity = k * 0.95; poolMat.opacity = k * 0.5;
    glow.visible = pm.visible = k > 0.01;
    lights.forEach(l => { l.intensity = k * (l.userData.flood ? 3.2 : 1.15); });
  }
  return { group, setNight, count: bulbs.length, lights, bulbs };
}
