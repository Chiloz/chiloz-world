/* peaks.js: the second mountain (THE FALLS), next to the old one. The rock is the owner's model
   (assets/models/peaks/); this file lights it, makes it walkable, fills its carved river and lake with the shared
   water, pours the four waterfalls and plants it. */
/* global THREE */
import { PEAKS, mulberry32, TAU } from './config.js';
import { waterMaterial, poolWaterMaterial, fountainJets, GLSL_WATER, GLSL_FOG_PM, WORLD_VS } from './waterfx.js';

const BASE = 'assets/models/peaks/', EXT = 11, G = 150, LAKE_Y = 0.13;
const script = src => new Promise((res, rej) => { const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = rej; document.head.appendChild(s); });

export function createPeaks({ scene, colliders, coarse }) {
  const group = new THREE.Group(); group.name = 'peaks'; scene.add(group);
  const rng = mulberry32(40426);
  const toX = x => PEAKS.x + x * PEAKS.sx, toY = y => PEAKS.y + y * PEAKS.sy, toZ = z => PEAKS.z + z * PEAKS.sz;
  const heights = new Float32Array(G * G);                    // model-unit heights sampled from the mesh itself
  let ready = false;
  const cell = 2 * EXT / (G - 1);
  const hModel = (mx, mz) => {
    const fx = (mx + EXT) / cell, fz = (mz + EXT) / cell;
    if (fx < 0 || fz < 0 || fx >= G - 1 || fz >= G - 1) return 0;
    const i = fx | 0, j = fz | 0, u = fx - i, v = fz - j, at = (a, b) => heights[b * G + a];
    return (at(i, j) * (1 - u) + at(i + 1, j) * u) * (1 - v) + (at(i, j + 1) * (1 - u) + at(i + 1, j + 1) * u) * v;
  };
  const heightAt = (x, z) => ready ? toY(hModel((x - PEAKS.x) / PEAKS.sx, (z - PEAKS.z) / PEAKS.sz)) : PEAKS.y;

  /* walkable where the rock rises above the ground; too steep to climb = blocked (walking down is always fine) */
  const floorAt = (x, z) => {
    if (Math.abs(x - PEAKS.x) > EXT * PEAKS.sx || Math.abs(z - PEAKS.z) > EXT * PEAKS.sz) return null;
    const h = heightAt(x, z); return h > PEAKS.y + 0.12 ? h : null;
  };
  const tooSteep = (x0, z0, x1, z1) => {
    const h1 = floorAt(x1, z1); if (h1 === null) return false;
    const h0 = heightAt(x0, z0); if (h1 <= h0 + 0.002) return false;
    const e = 0.7, gx = (heightAt(x1 + e, z1) - heightAt(x1 - e, z1)) / (2 * e), gz = (heightAt(x1, z1 + e) - heightAt(x1, z1 - e)) / (2 * e);
    return Math.hypot(gx, gz) > 1.15;
  };

  /* rock: the model's colours plus strata bands, grain and flat facets */
  const rockMat = new THREE.MeshStandardMaterial({ vertexColors: true, flatShading: true, roughness: 0.96, metalness: 0 });
  rockMat.onBeforeCompile = sh => {
    sh.vertexShader = 'varying vec3 vRockW;\n' + sh.vertexShader.replace('#include <worldpos_vertex>', '#include <worldpos_vertex>\nvRockW = (modelMatrix * vec4(transformed, 1.0)).xyz;');
    sh.fragmentShader = `varying vec3 vRockW;
float rh_(vec3 p){ return fract(sin(dot(p, vec3(127.1,311.7,74.7)))*43758.5453); }
float rn_(vec3 p){ vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
  return mix(mix(mix(rh_(i),rh_(i+vec3(1,0,0)),f.x),mix(rh_(i+vec3(0,1,0)),rh_(i+vec3(1,1,0)),f.x),f.y),
             mix(mix(rh_(i+vec3(0,0,1)),rh_(i+vec3(1,0,1)),f.x),mix(rh_(i+vec3(0,1,1)),rh_(i+vec3(1,1,1)),f.x),f.y),f.z); }
` + sh.fragmentShader.replace('#include <color_fragment>', `#include <color_fragment>
  float big = rn_(vRockW*0.17), mid = rn_(vRockW*0.9), fine = rn_(vRockW*3.6);
  float strata = rn_(vec3(0.0, vRockW.y*0.9 + big*1.5, 0.0));
  float ledge = smoothstep(0.12, 0.0, abs(fract(vRockW.y*0.42 + big*0.8) - 0.5));
  float crack = smoothstep(0.0, 0.05, abs(rn_(vRockW*vec3(0.8,0.22,0.8)) - 0.5));
  diffuseColor.rgb = pow(diffuseColor.rgb, vec3(1.9));                    // the model stores screen colours, lighting wants linear
  diffuseColor.rgb *= (0.38 + 0.55*strata + 0.28*mid + 0.2*fine) * mix(0.8, 1.0, crack) * (0.8 + 0.3*big) * (1.0 - 0.3*ledge);`);
  };

  /* ---------- water: river ribbon with falls, the lake, spray ---------- */
  function addWater(A) {
    const P = A.river.points, pos = [], uv = [], steep = [], idx = [], ACR = [-1, -0.5, 0, 0.5, 1];
    let L = 0;
    for (let i = 0; i < P.length; i++) {
      const p = P[i], a = P[Math.max(0, i - 1)], b = P[Math.min(P.length - 1, i + 1)];
      let dx = (b[0] - a[0]) * PEAKS.sx, dz = (b[2] - a[2]) * PEAKS.sz; const l = Math.hypot(dx, dz) || 1; dx /= l; dz /= l;
      if (i) L += Math.hypot((p[0] - P[i - 1][0]) * PEAKS.sx, (p[1] - P[i - 1][1]) * PEAKS.sy, (p[2] - P[i - 1][2]) * PEAKS.sz);
      const slope = Math.min(1, Math.abs((b[1] - a[1]) * PEAKS.sy) / (Math.hypot(l, 0.001) * 0.9));
      ACR.forEach(u => { pos.push(toX(p[0]) - dz * u * p[3] * PEAKS.sx * 1.15, toY(p[1]) + 0.12 + (1 - u * u) * slope * 0.7, toZ(p[2]) + dx * u * p[3] * PEAKS.sx * 1.15); uv.push(u, L); steep.push(slope); });
    }
    for (let i = 0; i < P.length - 1; i++) for (let k = 0; k < ACR.length - 1; k++) { const a = i * ACR.length + k, b = a + ACR.length; idx.push(a, b, a + 1, a + 1, b, b + 1); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('aUv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('aSteep', new THREE.Float32BufferAttribute(steep, 1)); g.setIndex(idx);
    const river = new THREE.Mesh(g, waterMaterial({
      vertexShader: `attribute vec2 aUv; attribute float aSteep; varying vec2 vU; varying float vS; varying vec3 vWPos;
        void main(){ vU = aUv; vS = aSteep; vec4 w = modelMatrix*vec4(position,1.0); vWPos = w.xyz; gl_Position = projectionMatrix*viewMatrix*w; }`,
      fragmentShader: `precision highp float; varying vec3 vWPos; varying vec2 vU; varying float vS;
        ${GLSL_WATER}
        void main(){
          vec3 V = normalize(vWPos - cameraPosition);
          float fo = smoothstep(0.18, 0.75, vS), speed = mix(1.4, 7.0, fo);
          vec2 s = waveSlope(vec2(vU.x*0.7, (vU.y - uTime*speed)*0.16)) * (0.08 + 0.1*fo);
          vec3 N = normalize(vec3(s.x, 1.0, s.y));
          float lit = 0.08 + 1.2*uAmb;
          float streak = texture2D(uCellTex, vec2(vU.x*0.9, (vU.y - uTime*speed)*0.06)).g * 0.8 + texture2D(uCellTex, vec2(vU.x*1.9 + 0.3, (vU.y - uTime*speed*1.3)*0.11)).g * 0.6;
          float foam = fo * (0.38 + smoothstep(0.35, 1.0, streak)*0.7) + smoothstep(0.6, 1.0, abs(vU.x)) * smoothstep(0.5, 1.0, streak) * 0.5;
          vec4 c = waterSurface(N, V, vec3(0.04, 0.27, 0.31)*lit, 0.8, foam, vec3(0.05,0.12,0.08)*lit, 0.5);
          gl_FragColor = c * (1.0 - smoothstep(0.8, 1.0, abs(vU.x)));
          ${GLSL_FOG_PM}
        }`
    }));
    river.renderOrder = 3; group.add(river);

    const C = A.lake.center, S = A.lake.shoreline_xz, v = [toX(C[0]), toY(A.lake.level), toZ(C[2])], f = [];
    S.forEach(q => v.push(toX(C[0] + (q[0] - C[0]) * 1.12), toY(A.lake.level), toZ(C[2] + (q[1] - C[2]) * 1.12)));
    S.forEach((_, i) => f.push(0, 1 + (i + 1) % S.length, 1 + i));
    const lg = new THREE.BufferGeometry(); lg.setAttribute('position', new THREE.Float32BufferAttribute(v, 3)); lg.setIndex(f);
    const lake = new THREE.Mesh(lg, poolWaterMaterial({ depth: 1.8, churn: 0.35, glow: 0x103a44, tint: 0x0a6a78 })); lake.renderOrder = 2; group.add(lake);

    A.waterfalls.forEach(w => {                                  // spray where each fall lands
      const x = toX(w.bottom[0]), z = toZ(w.bottom[2]), y = toY(w.bottom[1]) + 0.15;
      group.add(fountainJets(x, z, [{ n: coarse ? 90 : 220, y, speed: 2.2 + w.drop, out: 1.3, from: 0.9, floor: y - 0.1, streams: 37 }, { n: coarse ? 40 : 90, y, speed: 1.4, out: 2.2, from: 0.5, floor: y - 0.1, streams: 29 }]));
    });
    return { lake: A.lake, S };
  }

  /* ---------- plants and loose rock, placed on gentle ground away from the water ---------- */
  function plant(A) {
    const wet = (mx, mz) => A.river.points.some(p => Math.hypot(mx - p[0], mz - p[2]) < p[3] + 0.35) || Math.hypot((mx - A.lake.center[0]) / 2.6, (mz - A.lake.center[2]) / 1.9) < 1.05;
    const pick = (n, test) => {
      const out = [];
      for (let k = 0; k < n * 40 && out.length < n; k++) {
        const mx = (rng() * 2 - 1) * 10, mz = (rng() * 2 - 1) * 10, h = hModel(mx, mz), s = Math.hypot(hModel(mx + 0.15, mz) - hModel(mx - 0.15, mz), hModel(mx, mz + 0.15) - hModel(mx, mz - 0.15)) / 0.3;
        if (h > 0.25 && !wet(mx, mz) && !(mz > 4.2 && Math.abs(mx - C0[0]) < 3.9) && test(h, s)) out.push({ x: toX(mx), y: toY(h), z: toZ(mz), s: 0.7 + rng() * 0.7, r: rng() * TAU });
      }
      return out;
    };
    const d = new THREE.Object3D(), C0 = A.lake.center;
    const inst = (geo, color, list, sc = 1, lift = 0, tilt = 0) => {
      const m = new THREE.InstancedMesh(geo, new THREE.MeshLambertMaterial({ color: new THREE.Color(color).convertSRGBToLinear(), emissive: new THREE.Color(color).convertSRGBToLinear().multiplyScalar(0.12) }), list.length);
      list.forEach((q, i) => { d.position.set(q.x, q.y + lift * q.s, q.z); d.rotation.set(tilt * Math.sin(q.r * 7), q.r, tilt * Math.cos(q.r * 5)); d.scale.setScalar(q.s * sc); d.updateMatrix(); m.setMatrixAt(i, d.matrix); });
      m.castShadow = !coarse; m.receiveShadow = true; m.frustumCulled = false; group.add(m);
    };
    const merge = parts => { const pos = [], nor = []; parts.forEach(p => { const g = p.index ? p.toNonIndexed() : p; pos.push(...g.attributes.position.array); nor.push(...g.attributes.normal.array); }); const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); return g; };
    const cone = (r, h, y) => { const g = new THREE.ConeGeometry(r, h, 7); g.translate(0, y, 0); return g; };
    const blob = (r, x, y, z) => { const g = new THREE.IcosahedronGeometry(r, 0); g.translate(x, y, z); return g; };
    const trunk = h => { const g = new THREE.CylinderGeometry(0.16, 0.24, h, 6); g.translate(0, h / 2, 0); return g; };
    const green = (h, s) => h < 6.5 && s < 0.8;
    const pines = pick(coarse ? 150 : 320, green), rounds = pick(coarse ? 60 : 130, (h, s) => h < 3.6 && s < 0.7);
    inst(trunk(1.2), 0x4a3524, pines); inst(merge([cone(1.25, 2.2, 1.9), cone(0.95, 1.9, 2.9), cone(0.62, 1.5, 3.9)]), 0x1f4a2a, pines);
    inst(trunk(1.8), 0x5a3f28, rounds); inst(merge([blob(1.15, 0, 2.6, 0), blob(0.8, 0.8, 2.1, 0.3), blob(0.75, -0.7, 2.2, -0.4)]), 0x5d7a28, rounds);
    inst(blob(0.65, 0, 0, 0), 0x3f6b24, pick(coarse ? 200 : 520, (h, s) => h < 7 && s < 1.1), 1, 0.25);
    inst(blob(1, 0, 0, 0), 0x6b5a4a, pick(coarse ? 140 : 340, h => h < 4), 0.55, -0.15, 0.6);
    inst(blob(1, 0, 0, 0), 0x5f6672, pick(coarse ? 60 : 150, (h, s) => h > 6.2 && s > 0.6), 1.1, -0.5, 0.8);
    inst(merge([blob(1, 0, 0, 0)]), 0x8a6444, pick(coarse ? 50 : 120, (h, s) => h > 2 && h < 5.5 && s > 0.9), 0.9, -0.45, 0.5);
    /* boulders ringing the lake */
    const ring = A.lake.shoreline_xz.filter((_, i) => i % 2 === 0).map(q => ({ x: toX(C0[0] + (q[0] - C0[0]) * 1.17), y: toY(A.lake.level), z: toZ(C0[2] + (q[1] - C0[2]) * 1.17), s: 0.6 + rng() * 0.9, r: rng() * TAU })).filter(q => q.z < toZ(C0[2] + 1.2));
    inst(blob(1, 0, 0, 0), 0x70655a, ring, 1, 0.1, 0.5);
    /* lily pads and reeds round the lake */
    const S = A.lake.shoreline_xz, C = A.lake.center, pads = [], reeds = [];
    for (let i = 0; i < 90; i++) { const q = S[(rng() * S.length) | 0], k = 0.62 + rng() * 0.3; pads.push({ x: toX(C[0] + (q[0] - C[0]) * k), y: toY(C[1]) + 0.05, z: toZ(C[2] + (q[1] - C[2]) * k), s: 0.5 + rng() * 0.6, r: rng() * TAU }); }
    for (let i = 0; i < 160; i++) { const q = S[(rng() * S.length) | 0], k = 1.0 + rng() * 0.12, mx = C[0] + (q[0] - C[0]) * k + (rng() - 0.5) * 0.15, mz = C[2] + (q[1] - C[2]) * k; reeds.push({ x: toX(mx), y: toY(Math.max(hModel(mx, mz), C[1] - 0.05)), z: toZ(mz), s: 0.3 + rng() * 0.45, r: rng() * TAU }); }
    const pad = new THREE.CircleGeometry(0.55, 10, 0.35, TAU - 0.7); pad.rotateX(-Math.PI / 2); inst(pad, 0x3f7a35, pads);
    inst(cone(0.07, 1.8, 0.9), 0x7c8a3a, reeds);
  }

  /* ---------- load ---------- */
  const load = (async () => {
    if (!THREE.GLTFLoader) await script('vendor/GLTFLoader.js');
    const [gltf, A] = await Promise.all([
      new Promise((res, rej) => new THREE.GLTFLoader().load(BASE + (coarse ? 'mountain_lod.glb' : 'mountain_hi.glb'), res, undefined, rej)),
      fetch(BASE + 'water_anchors.json').then(r => r.json())
    ]);
    let src = null; gltf.scene.traverse(o => { if (o.isMesh && !src) src = o; });
    const geo = src.geometry, p = geo.attributes.position;
    /* open the front: the model sinks its lake into a high plateau, which hides it from anyone on the ground.
       So the lake and its surroundings are lowered, and the last waterfall gets taller to reach it. */
    const Lc = A.lake.center, lv = LAKE_Y, Z0 = 4.55;
    for (let i = 0; i < p.count; i++) {
      const mx = p.getX(i), mz = p.getZ(i), y = p.getY(i);
      if (mz < 3.6 || y <= 0) continue;
      const d = Math.hypot((mx - Lc[0]) / 2.8, (mz - Lc[2]) / 1.9);
      if (mz < Z0) continue;
      if (d < 1.0) { p.setY(i, lv - 0.1); continue; }                                  // shallow bed: wade, don't drown
      const front = mz > Lc[2] && Math.abs(mx - Lc[0]) < 3.4 + (mz - Lc[2]) * 0.4;
      const cap = front ? (lv + 0.025) * Math.max(0, Math.min(1, (8.9 - mz) / 2.0))    // a low bank down to the grass
        : lv + 0.03 + Math.max(0, d - 1.15) * 0.8 + Math.max(0, 5.4 - mz) * 1.0;
      if (y > cap) p.setY(i, cap);
    }
    A.lake.level = lv;
    A.lake.shoreline_xz = A.lake.shoreline_xz.map(q => [q[0], Math.max(q[1], Z0 - 0.1)]);
    A.river.points.forEach(q => { if (q[2] >= 4.46) q[1] = lv + 0.01; });
    A.waterfalls[A.waterfalls.length - 1].bottom[1] = lv;
    p.needsUpdate = true; geo.computeBoundingBox(); geo.computeBoundingSphere();
    for (let i = 0; i < p.count; i++) {
      const gx = Math.round((p.getX(i) + EXT) / cell), gz = Math.round((p.getZ(i) + EXT) / cell), k = gz * G + gx;
      if (p.getY(i) > heights[k]) heights[k] = p.getY(i);
    }
    ready = true;
    const mesh = new THREE.Mesh(geo, rockMat); mesh.scale.set(PEAKS.sx, PEAKS.sy, PEAKS.sz); mesh.position.set(PEAKS.x, PEAKS.y, PEAKS.z);
    geo.computeVertexNormals(); mesh.castShadow = false; mesh.receiveShadow = true; group.add(mesh);
    addWater(A); plant(A);
  })().catch(e => console.warn('peaks failed to load', e));

  /* name board in front of the lake */
  const c = document.createElement('canvas'); c.width = 256; c.height = 96; const g = c.getContext('2d');
  g.fillStyle = '#4a321d'; g.fillRect(0, 0, 256, 96); g.fillStyle = '#f6e7c4'; g.textAlign = 'center'; g.font = 'bold 34px system-ui, sans-serif'; g.fillText(PEAKS.name, 128, 60, 235);
  const tex = new THREE.CanvasTexture(c); tex.encoding = THREE.sRGBEncoding;
  const bx = PEAKS.x + 30, bz = PEAKS.z + PEAKS.rz + 5;
  const sign = new THREE.Mesh(new THREE.BoxGeometry(5, 1.9, 0.15), new THREE.MeshBasicMaterial({ map: tex })); sign.position.set(bx, PEAKS.y + 2.2, bz); group.add(sign);
  for (const sx of [-2, 2]) { const post = new THREE.Mesh(new THREE.BoxGeometry(0.2, 2.2, 0.2), new THREE.MeshLambertMaterial({ color: 0x4a321d })); post.position.set(bx + sx, PEAKS.y + 1.1, bz); group.add(post); }
  colliders.push({ x0: bx - 2.6, x1: bx + 2.6, z0: bz - 0.2, z1: bz + 0.2 });

  return { group, load, floorAt, tooSteep, heightAt, spawn: { x: toX(2.6), z: PEAKS.z + PEAKS.rz + 18, yaw: 0, pitch: 0.2 } };
}
