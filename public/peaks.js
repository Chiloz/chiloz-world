/* peaks.js: how THE MOUNTAIN looks. The rock mesh is built from the same numbers you walk on (wilds.js: the owner's
   baked model plus the trail, cave ledges and lake carved into it), so nothing floats or clips. Also here: the stream
   and the great waterfall, the deep lake with its bed, the fish, and the trees and loose rock. */
/* global THREE */
import { MOUNTAIN, LAKE_F, lakeFQ, FALLS, mulberry32, clamp, smooth, TAU } from './config.js';
import { GRID, MODEL, mountainRise, trailNearest, CAVE_SITES, SUMMIT, lakeBack } from './wilds.js';
import { BAKE, COLOURS_B64 } from './peaksdata.js';
import { waterMaterial, poolWaterMaterial, fountainJets, GLSL_WATER, GLSL_FOG_PM } from './waterfx.js';

const Y0 = MOUNTAIN.y, WL = LAKE_F.y;
const rise = (x, z) => mountainRise(x, z);
const surf = (x, z) => Y0 + mountainRise(x, z);
const lin = hex => new THREE.Color(hex).convertSRGBToLinear();

export function createPeaks({ scene, colliders, coarse }) {
  const group = new THREE.Group(); group.name = 'peaks'; scene.add(group);
  const rng = mulberry32(40426);

  /* ---------- the rock ---------- */
  const rockMat = new THREE.MeshStandardMaterial({ vertexColors: true, flatShading: true, roughness: 0.96, metalness: 0 });
  rockMat.onBeforeCompile = sh => {
    sh.vertexShader = 'varying vec3 vRockW;\n' + sh.vertexShader.replace('#include <worldpos_vertex>', '#include <worldpos_vertex>\nvRockW = (modelMatrix * vec4(transformed, 1.0)).xyz;');
    sh.fragmentShader = `varying vec3 vRockW;
float rh_(vec3 p){ return fract(sin(dot(p, vec3(127.1,311.7,74.7)))*43758.5453); }
float rn_(vec3 p){ vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
  return mix(mix(mix(rh_(i),rh_(i+vec3(1,0,0)),f.x),mix(rh_(i+vec3(0,1,0)),rh_(i+vec3(1,1,0)),f.x),f.y),
             mix(mix(rh_(i+vec3(0,0,1)),rh_(i+vec3(1,0,1)),f.x),mix(rh_(i+vec3(0,1,1)),rh_(i+vec3(1,1,1)),f.x),f.y),f.z); }
` + sh.fragmentShader.replace('#include <color_fragment>', `#include <color_fragment>
  float big = rn_(vRockW*0.11), mid = rn_(vRockW*0.7), fine = rn_(vRockW*3.1);
  float strata = rn_(vec3(0.0, vRockW.y*0.55 + big*1.5, 0.0));
  float ledge = smoothstep(0.12, 0.0, abs(fract(vRockW.y*0.24 + big*0.8) - 0.5));
  float crack = smoothstep(0.0, 0.05, abs(rn_(vRockW*vec3(0.6,0.16,0.6)) - 0.5));
  diffuseColor.rgb = pow(diffuseColor.rgb, vec3(1.8));                    // colours are stored as screen colours, lighting wants linear
  diffuseColor.rgb *= (0.45 + 0.45*strata + 0.28*mid + 0.2*fine) * mix(0.8, 1.0, crack) * (0.82 + 0.3*big) * (1.0 - 0.22*ledge);`);
  };

  function buildRock() {
    const step = coarse ? 2 : 1, nx = Math.floor((GRID.nx - 1) / step) + 1, nz = Math.floor((GRID.nz - 1) / step) + 1;
    const cols = (() => { const s = atob(COLOURS_B64), a = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) a[i] = s.charCodeAt(i); return a; })();
    const pos = new Float32Array(nx * nz * 3), col = new Float32Array(nx * nz * 3), live = new Uint8Array(nx * nz);
    const mix = (c, d, k) => { c[0] += (d[0] - c[0]) * k; c[1] += (d[1] - c[1]) * k; c[2] += (d[2] - c[2]) * k; };
    for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) {
      const k = j * nx + i, x = GRID.x0 + i * step * GRID.cell, z = GRID.z0 + j * step * GRID.cell, r = rise(x, z), q = lakeFQ(x, z);
      const g = ((j * step) * GRID.nx + i * step) * 3, c = [cols[g] / 255, cols[g + 1] / 255, cols[g + 2] / 255];
      if (q < 1.06) {                                                       // the lake bed: sand, then weed-green, then dark
        const depth = Math.max(0, -r);
        mix(c, [0.62, 0.55, 0.38], 1 - smooth(1.2, 2.4, depth));
        mix(c, [0.16, 0.30, 0.26], smooth(1.0, 3.0, depth));
        mix(c, [0.05, 0.10, 0.13], smooth(3.5, 9, depth));
      } else if (r < 2.5) mix(c, [0.36, 0.45, 0.22], 1 - smooth(0.4, 2.5, r));   // grassy at the foot
      const T = trailNearest(x, z); if (T.d < 3) mix(c, [0.55, 0.42, 0.27], 1 - smooth(1.7, 3, T.d));
      pos[k * 3] = x; pos[k * 3 + 2] = z;
      live[k] = Math.abs(r) > 0.03 || q < 1.02 ? 1 : 0;
      pos[k * 3 + 1] = Y0 + (live[k] ? r : -0.06);
      col[k * 3] = c[0]; col[k * 3 + 1] = c[1]; col[k * 3 + 2] = c[2];
    }
    /* split into tiles so the camera can skip the parts behind it */
    const T = 40;
    for (let tj = 0; tj < nz - 1; tj += T) for (let ti = 0; ti < nx - 1; ti += T) {
      const w = Math.min(T, nx - 1 - ti), h = Math.min(T, nz - 1 - tj), p = new Float32Array((w + 1) * (h + 1) * 3), c = new Float32Array(p.length), idx = [];
      for (let j = 0; j <= h; j++) for (let i = 0; i <= w; i++) { const s = ((tj + j) * nx + ti + i) * 3, d = (j * (w + 1) + i) * 3; for (let a = 0; a < 3; a++) { p[d + a] = pos[s + a]; c[d + a] = col[s + a]; } }
      for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) {
        const s = (tj + j) * nx + ti + i; if (!(live[s] || live[s + 1] || live[s + nx] || live[s + nx + 1])) continue;
        const a = j * (w + 1) + i, b = a + 1, d = a + w + 1, e = d + 1; idx.push(a, d, b, b, d, e);
      }
      if (!idx.length) continue;
      const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(p, 3)); geo.setAttribute('color', new THREE.BufferAttribute(c, 3)); geo.setIndex(idx); geo.computeVertexNormals(); geo.computeBoundingSphere();
      /* two levels of detail sharing one set of vertices: tiles far from the camera draw every second grid line */
      const far = [], even = (k, n) => { const out = []; for (let v = 0; v < n; v += k) out.push(v); out.push(n); return out; };
      const is = even(2, w), js = even(2, h);
      for (let j = 0; j < js.length - 1; j++) for (let i = 0; i < is.length - 1; i++) {
        const a = js[j] * (w + 1) + is[i], b = js[j] * (w + 1) + is[i + 1], d = js[j + 1] * (w + 1) + is[i], e = js[j + 1] * (w + 1) + is[i + 1];
        const g = (tj + js[j]) * nx + ti + is[i]; if (live[g] || live[g + 1] || live[g + nx] || live[g + nx + 1]) far.push(a, d, b, b, d, e);
      }
      const geoFar = new THREE.BufferGeometry(); ['position', 'color', 'normal'].forEach(n => geoFar.setAttribute(n, geo.attributes[n])); geoFar.setIndex(far.length ? far : idx); geoFar.boundingSphere = geo.boundingSphere;
      const lod = new THREE.LOD(), mid = geo.boundingSphere.center; lod.position.copy(mid);
      [[geo, 0], [geoFar, coarse ? 150 : 120]].forEach(([g, dist]) => { const m = new THREE.Mesh(g, rockMat); m.receiveShadow = true; m.position.copy(mid).negate(); lod.addLevel(m, dist); });
      group.add(lod);
    }
  }

  /* ---------- water: the stream off the summit, the great fall, the lake ---------- */
  function ribbon(pts) {                                  // pts: [x, y, z, halfWidth]
    const pos = [], uv = [], steep = [], idx = [], ACR = [-1, -0.5, 0, 0.5, 1];
    let L = 0;
    for (let i = 0; i < pts.length; i++) {
      const p = pts[i], a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      let dx = b[0] - a[0], dz = b[2] - a[2]; const run = Math.hypot(dx, dz), l = run || 1; dx /= l; dz /= l;
      if (run < 0.05) { dx = 0; dz = 1; }
      if (i) L += Math.hypot(p[0] - pts[i - 1][0], p[1] - pts[i - 1][1], p[2] - pts[i - 1][2]);
      const slope = Math.min(1, Math.abs(b[1] - a[1]) / (run * 0.9 + 0.05));
      ACR.forEach(u => { pos.push(p[0] - dz * u * p[3], p[1] + (1 - u * u) * slope * 0.5, p[2] + dx * u * p[3] + (1 - u * u) * slope * 0.5); uv.push(u, L); steep.push(slope); });
    }
    for (let i = 0; i < pts.length - 1; i++) for (let k = 0; k < ACR.length - 1; k++) { const a = i * ACR.length + k, b = a + ACR.length; idx.push(a, b, a + 1, a + 1, b, b + 1); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('aUv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('aSteep', new THREE.Float32BufferAttribute(steep, 1)); g.setIndex(idx);
    return g;
  }
  const streamMat = waterMaterial({
    vertexShader: `attribute vec2 aUv; attribute float aSteep; varying vec2 vU; varying float vS; varying vec3 vWPos;
      void main(){ vU = aUv; vS = aSteep; vec4 w = modelMatrix*vec4(position,1.0); vWPos = w.xyz; gl_Position = projectionMatrix*viewMatrix*w; }`,
    fragmentShader: `precision highp float; varying vec3 vWPos; varying vec2 vU; varying float vS;
      ${GLSL_WATER}
      void main(){
        vec3 V = normalize(vWPos - cameraPosition);
        float fo = smoothstep(0.18, 0.75, vS), speed = mix(1.4, 8.0, fo);
        vec2 s = waveSlope(vec2(vU.x*0.7, (vU.y - uTime*speed)*0.13)) * (0.08 + 0.1*fo);
        vec3 N = normalize(vec3(s.x, 1.0, s.y));
        float lit = 0.08 + 1.2*uAmb;
        float streak = texture2D(uCellTex, vec2(vU.x*0.9, (vU.y - uTime*speed)*0.045)).g * 0.8 + texture2D(uCellTex, vec2(vU.x*1.9 + 0.3, (vU.y - uTime*speed*1.3)*0.085)).g * 0.6;
        float foam = fo * (0.5 + smoothstep(0.35, 1.0, streak)*0.65) + smoothstep(0.6, 1.0, abs(vU.x)) * smoothstep(0.5, 1.0, streak) * 0.5;
        vec4 c = waterSurface(N, V, vec3(0.04, 0.27, 0.31)*lit, 0.82, foam, vec3(0.05,0.12,0.08)*lit, 0.5);
        gl_FragColor = c * (1.0 - smoothstep(0.82, 1.0, abs(vU.x)));
        ${GLSL_FOG_PM}
      }`
  });
  streamMat.side = THREE.DoubleSide;

  function addWater() {
    const S = MODEL.s, W = p => [MODEL.ox + p[0] * S, Math.max(Y0 + p[1] * S, 0), MODEL.oz + p[2] * S, p[3] * S * 1.1];
    /* the model's stream as far as the lip of the great cliff, then down the rock face and off it into the lake */
    const upper = BAKE.river.slice(0, 26).map(W).map(p => [p[0], Math.max(p[1], surf(p[0], p[2]) + 0.35), p[2], p[3]]);
    const lip = upper[upper.length - 1], face = [], lipZ = FALLS.z - 1.2;
    for (let i = 1; i <= 10; i++) { const t = i / 10, z = lip[2] + (lipZ - lip[2]) * t, x = lip[0] + (FALLS.x - lip[0]) * t; face.push([x, Math.min(lip[1], Math.max(surf(x, z) + 0.9, 9)), z, lip[3] + t * 1.1]); }
    const drop = [], top = face[face.length - 1];
    for (let i = 1; i <= 12; i++) { const t = i / 12; drop.push([FALLS.x, top[1] + (WL - top[1]) * t * t, lipZ + (FALLS.z - lipZ) * Math.sqrt(t), top[3] + t * 1.1]); }
    const all = upper.concat(face, drop);
    const river = new THREE.Mesh(ribbon(all), streamMat); river.renderOrder = 3; group.add(river);
    const veil = new THREE.Mesh(ribbon(face.slice(5).concat(drop).map(p => [p[0] + 0.5, p[1], p[2] + 0.55, p[3] * 0.8])), streamMat); veil.renderOrder = 4; group.add(veil);

    const lg = new THREE.CircleGeometry(1, 96); lg.rotateX(-Math.PI / 2); lg.scale(LAKE_F.a, 1, LAKE_F.b);
    const lake = new THREE.Mesh(lg, poolWaterMaterial({ depth: 2.6, churn: 0.3, glow: 0x103a44, tint: 0x0a5a68 })); lake.position.set(LAKE_F.x, WL, LAKE_F.z); lake.renderOrder = 2; group.add(lake);

    group.add(fountainJets(FALLS.x, FALLS.z, [{ n: coarse ? 160 : 420, y: WL + 0.2, speed: 4.2, out: 2.6, from: 2.6, floor: WL, streams: 41 }, { n: coarse ? 70 : 180, y: WL + 0.1, speed: 2.4, out: 4.5, from: 1.4, floor: WL, streams: 31 }]));
  }

  /* ---------- plants, loose rock, lake bed dressing ---------- */
  const dummy = new THREE.Object3D();
  const inst = (geo, color, list, sc = 1, lift = 0, tilt = 0) => {
    const m = new THREE.InstancedMesh(geo, new THREE.MeshLambertMaterial({ color: lin(color), emissive: lin(color).multiplyScalar(0.12) }), Math.max(1, list.length));
    m.count = list.length;
    list.forEach((q, i) => { dummy.position.set(q.x, q.y + lift * q.s, q.z); dummy.rotation.set(tilt * Math.sin(q.r * 7), q.r, tilt * Math.cos(q.r * 5)); dummy.scale.setScalar(q.s * sc); dummy.updateMatrix(); m.setMatrixAt(i, dummy.matrix); });
    m.castShadow = !coarse; m.receiveShadow = true; m.frustumCulled = false; group.add(m); return m;
  };
  const merge = parts => { const pos = [], nor = []; parts.forEach(p => { const g = p.index ? p.toNonIndexed() : p; pos.push(...g.attributes.position.array); nor.push(...g.attributes.normal.array); }); const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); return g; };
  const cone = (r, h, y) => { const g = new THREE.ConeGeometry(r, h, 7); g.translate(0, y, 0); return g; };
  const blob = (r, x, y, z) => { const g = new THREE.IcosahedronGeometry(r, 0); g.translate(x, y, z); return g; };
  const trunk = h => { const g = new THREE.CylinderGeometry(0.16, 0.24, h, 6); g.translate(0, h / 2, 0); return g; };

  function plant() {
    const nearStream = (x, z) => BAKE.river.some(p => Math.hypot(x - (MODEL.ox + p[0] * MODEL.s), z - (MODEL.oz + p[2] * MODEL.s)) < p[3] * MODEL.s + 3);
    const clear = (x, z) => trailNearest(x, z).d > 4 && lakeFQ(x, z) > 1.2 && !nearStream(x, z) && CAVE_SITES.every(c => Math.hypot(x - c.x, z - c.z) > 13) && Math.hypot(x - SUMMIT.x, z - SUMMIT.z) > 11
      && !(z > LAKE_F.z - 4 && Math.abs(x - LAKE_F.x) < LAKE_F.a + 4);
    const pick = (n, test) => {
      const out = [];
      for (let k = 0; k < n * 30 && out.length < n; k++) {
        const x = MOUNTAIN.x + (rng() * 2 - 1) * 104, z = MOUNTAIN.z + (rng() * 2 - 1) * 101, h = rise(x, z);
        if (h < -0.02 || !clear(x, z)) continue;
        const s = Math.hypot(rise(x + 1, z) - rise(x - 1, z), rise(x, z + 1) - rise(x, z - 1)) / 2;
        if (test(h, s)) out.push({ x, y: Y0 + h, z, s: 0.8 + rng() * 0.9, r: rng() * TAU });
      }
      return out;
    };
    const pines = pick(coarse ? 260 : 620, (h, s) => h < 70 && s < 0.9), rounds = pick(coarse ? 110 : 260, (h, s) => h < 28 && s < 0.7);
    inst(trunk(1.2), 0x4a3524, pines); inst(merge([cone(1.25, 2.2, 1.9), cone(0.95, 1.9, 2.9), cone(0.62, 1.5, 3.9)]), 0x1f4a2a, pines);
    inst(trunk(1.8), 0x5a3f28, rounds); inst(merge([blob(1.15, 0, 2.6, 0), blob(0.8, 0.8, 2.1, 0.3), blob(0.75, -0.7, 2.2, -0.4)]), 0x5d7a28, rounds);
    /* trunks low on the mountain are solid */
    pines.concat(rounds).filter(q => q.y < 14).forEach(q => colliders.push({ x0: q.x - 0.22 * q.s, x1: q.x + 0.22 * q.s, z0: q.z - 0.22 * q.s, z1: q.z + 0.22 * q.s }));
    inst(blob(0.65, 0, 0, 0), 0x3f6b24, pick(coarse ? 250 : 700, (h, s) => h < 80 && s < 1.1), 1, 0.25);
    inst(blob(1, 0, 0, 0), 0x6b5a4a, pick(coarse ? 160 : 400, h => h < 60), 0.7, -0.15, 0.6);
    inst(blob(1, 0, 0, 0), 0x5f6672, pick(coarse ? 90 : 220, (h, s) => h > 40 && s > 0.8), 1.5, -0.5, 0.8);

    /* round the lake: boulders on the bank, reeds in the shallows, lily pads */
    const shore = (q, th) => ({ x: LAKE_F.x + Math.cos(th) * LAKE_F.a * q, z: LAKE_F.z + Math.sin(th) * LAKE_F.b * q });
    const ring = (n, q0, q1, make) => { const out = []; for (let i = 0; i < n; i++) { const th = rng() * TAU, p = shore(q0 + rng() * (q1 - q0), th); if (lakeBack(p.z) > 0.2) continue; out.push(make(p)); } return out; };
    inst(blob(1, 0, 0, 0), 0x70655a, ring(110, 1.02, 1.1, p => ({ x: p.x, y: surf(p.x, p.z), z: p.z, s: 0.35 + rng() * 0.8, r: rng() * TAU })), 1, 0.1, 0.5);
    inst(cone(0.06, 1.7, 0.85), 0x7c8a3a, ring(420, 0.93, 1.01, p => ({ x: p.x, y: Math.min(WL - 0.25, surf(p.x, p.z)), z: p.z, s: 0.5 + rng() * 0.55, r: rng() * TAU })), 1, 0, 0.12);
    const pad = new THREE.CircleGeometry(0.55, 10, 0.35, TAU - 0.7); pad.rotateX(-Math.PI / 2);
    inst(pad, 0x3f7a35, ring(120, 0.68, 0.9, p => ({ x: p.x, y: WL + 0.03, z: p.z, s: 0.6 + rng() * 0.8, r: rng() * TAU })));
    inst(blob(0.12, 0, 0, 0), 0xf6c1d8, ring(36, 0.7, 0.88, p => ({ x: p.x, y: WL + 0.12, z: p.z, s: 0.8 + rng() * 0.6, r: rng() * TAU })));
    /* the cliff behind the lake: broken rock, ledges and hanging green over the sheer cut, clear of the water curtain */
    /* a continuous rock wall hugging the back shore: the height grid steps in 1 m teeth along that curve, this hides them */
    const rimZ = x => { const u = (x - LAKE_F.x) / LAKE_F.a; return LAKE_F.z - LAKE_F.b * Math.sqrt(Math.max(0, 1 - u * u)); };
    const crest = x => { let sum = 0; for (let k = -4; k <= 4; k += 2) sum += Math.max(0, surf(x + k, rimZ(x + k) - 2.4)); return sum / 5; };
    const wall = (xa, xb) => {
      const NX = Math.max(2, Math.ceil((xb - xa) / 1.3)), NY = 10, p = [], c = [], idx = [];
      for (let i = 0; i <= NX; i++) {
        const x = xa + (xb - xa) * i / NX, z = rimZ(x), top = crest(x) + 0.5;
        for (let j = 0; j <= NY + 1; j++) {
          const lip = j > NY, t = Math.min(1, j / NY), y = lip ? WL + top - 1.6 : WL - 2.5 + t * (top + 2.5);
          const h = Math.sin((i * 127.1 + j * 311.7 + xa)) * 43758.5453, bump = (h - Math.floor(h) - 0.5) * 0.16;      // irregular, never banded
          p.push(x, y, lip ? z - 3.2 : z + 1.0 - t * 1.3 + bump);
          const warm = lip ? 1 : Math.min(1, t * 1.6);                     // damp olive rock at the waterline, the mountain's tan above
          c.push(0.50 + 0.28 * warm, 0.47 + 0.17 * warm, 0.37 + 0.09 * warm);
        }
      }
      const R = NY + 2;
      for (let i = 0; i < NX; i++) for (let j = 0; j < R - 1; j++) { const a = i * R + j, b = a + R; idx.push(a, b, a + 1, a + 1, b, b + 1); }
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(c, 3)); g.setIndex(idx); g.computeVertexNormals(); g.computeBoundingSphere();
      const m = new THREE.Mesh(g, rockMat); m.name = 'lakeWall'; group.add(m);
    };
    wall(LAKE_F.x - LAKE_F.a * 0.94, FALLS.x - 4.2); wall(FALLS.x + 4.2, LAKE_F.x + LAKE_F.a * 0.94);

    const face = [], green = [];
    for (let x = LAKE_F.x - LAKE_F.a * 0.93; x < LAKE_F.x + LAKE_F.a * 0.93; x += 3.4) {
      if (Math.abs(x - FALLS.x) < 6) continue;
      const u = (x - LAKE_F.x) / LAKE_F.a, edge = LAKE_F.z - LAKE_F.b * Math.sqrt(1 - u * u);
      const top = surf(x, edge - 1.2); if (top < 2.5) continue;
      for (let y = WL - 0.4; y < top - 1; y += 3.2 + rng() * 2.6) {
        const k = (y - WL) / Math.max(1, top - WL), low = y < WL + 1;
        if (!low && rng() < 0.65) continue;
        face.push({ x: x + rng() * 2.6 - 1.3, y, z: edge - k * 1.3 + 0.7, s: (low ? 1.4 : 0.8) + rng() * 0.9, r: rng() * 0.6 - 0.3 });
        if (rng() < 0.4 && k > 0.2) green.push({ x: x + rng() * 1.6 - 0.8, y: y + 1.1, z: edge - k * 1.3 + 1.2, s: 0.5 + rng() * 0.9, r: rng() * TAU });
      }
    }
    const slab = k => { const g = new THREE.IcosahedronGeometry(1, 0); g.scale(1.5, k, 0.8); return g; };    // flat ledges, not a rubble heap
    inst(slab(0.75), 0xa88663, face.filter((_, i) => i % 2), 1, 0, 0.18);
    inst(slab(1.35), 0x8a7054, face.filter((_, i) => !(i % 2)), 1, 0, 0.22);
    inst(blob(0.8, 0, 0, 0), 0x4c7a2c, green, 1, 0, 0.4);
    /* the deep: boulders and tall weed on the bed */
    const bed = (n, qMax, make) => Array.from({ length: n }, () => { const p = shore(Math.sqrt(rng()) * qMax, rng() * TAU); return make(p, surf(p.x, p.z)); });
    inst(blob(1, 0, 0, 0), 0x33444a, bed(90, 0.85, (p, y) => ({ x: p.x, y, z: p.z, s: 0.5 + rng() * rng() * 2.2, r: rng() * TAU })), 1, 0.1, 0.7);
    inst(merge([cone(0.1, 3.2, 1.6), cone(0.07, 2.4, 1.2).translate(0.35, 0, 0.1), cone(0.07, 2.0, 1.0).translate(-0.28, 0, -0.2)]), 0x1d6b4a, bed(coarse ? 90 : 220, 0.88, (p, y) => ({ x: p.x, y: y - 0.1, z: p.z, s: 0.5 + rng() * 0.9, r: rng() * TAU })), 1, 0, 0.18);
  }

  /* ---------- fish: small schools that cruise the lake and dart away from a swimmer ---------- */
  const fish = [];
  let fishMesh = null;
  function addFish() {
    const body = new THREE.OctahedronGeometry(0.5, 1); body.scale(0.34, 0.5, 1);
    const tail = new THREE.BufferGeometry();
    tail.setAttribute('position', new THREE.Float32BufferAttribute([0, 0, -0.42, 0, 0.26, -0.8, 0, -0.26, -0.8, 0, 0, -0.42, 0, -0.26, -0.8, 0, 0.26, -0.8], 3));
    tail.computeVertexNormals();
    const geo = merge([body, tail]);
    const N = coarse ? 60 : 130, TINT = [0xff8a2a, 0xffb52e, 0xd9dde2, 0xc9d4de, 0x3f6f8f, 0xe0452a];
    fishMesh = new THREE.InstancedMesh(geo, new THREE.MeshLambertMaterial({ color: 0xffffff, emissive: 0x1a120a }), N);
    fishMesh.frustumCulled = false; group.add(fishMesh);
    let school = null;
    for (let i = 0; i < N; i++) {
      if (i % 10 === 0) {
        const th = rng() * TAU, q = Math.sqrt(rng()) * 0.45, deep = (i / 10) % 4 === 3;
        school = { cx: LAKE_F.x + Math.cos(th) * LAKE_F.a * q, cz: LAKE_F.z + Math.sin(th) * LAKE_F.b * q + 1, r: 3 + rng() * 7, w: (0.7 + rng() * 0.8) * (rng() < 0.5 ? -1 : 1), y: deep ? WL - 3 - rng() * 4.5 : WL - 0.25 - rng() * 0.8, th: rng() * TAU, tint: TINT[(rng() * TINT.length) | 0] };
      }
      fish.push({ s: school, off: rng() * 1.1 - 0.55, dr: rng() * 2 - 1, dy: rng() * 0.5 - 0.25, size: 0.32 + rng() * 0.38, ph: rng() * TAU, fx: 0, fz: 0 });
      fishMesh.setColorAt(i, lin(school.tint));
    }
  }
  function update(t, dt, player) {
    if (!fishMesh || Math.hypot(player.x - LAKE_F.x, player.z - LAKE_F.z) > 130) return;
    for (let i = 0; i < fish.length; i++) {
      const f = fish[i], s = f.s, dir = Math.sign(s.w), a = s.th + t * s.w / s.r + f.off * 0.5, r = s.r + f.dr * 0.9;
      let x = s.cx + Math.cos(a) * r, z = s.cz + Math.sin(a) * r * 0.62;
      const px = x + f.fx - player.x, pz = z + f.fz - player.z, d = Math.hypot(px, pz);
      if (d < 3.5) { const push = (3.5 - d) * dt * 5 / (d || 1); f.fx += px * push; f.fz += pz * push; }
      const calm = Math.exp(-dt * 0.9); f.fx *= calm; f.fz *= calm;
      x += f.fx; z += f.fz;
      const q = lakeFQ(x, z); if (q > 0.84) { const k = 0.84 / q; x = LAKE_F.x + (x - LAKE_F.x) * k; z = LAKE_F.z + (z - LAKE_F.z) * k; }
      const y = clamp(s.y + f.dy + Math.sin(t * 0.7 + f.ph) * 0.12, surf(x, z) + 0.35, WL - 0.14);
      dummy.position.set(x, y, z);
      dummy.rotation.set(0, Math.atan2(-Math.sin(a) * dir, Math.cos(a) * 0.62 * dir) + Math.sin(t * 9 + f.ph) * 0.22, 0);
      dummy.scale.setScalar(f.size); dummy.updateMatrix(); fishMesh.setMatrixAt(i, dummy.matrix);
    }
    fishMesh.instanceMatrix.needsUpdate = true;
  }

  buildRock(); addWater(); plant(); addFish();
  return { group, update, heightAt: surf, spawn: { x: LAKE_F.x + 6, z: LAKE_F.z + LAKE_F.b + 26, yaw: 0.05, pitch: 0.22 } };
}
