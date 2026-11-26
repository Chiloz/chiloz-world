/* ==========================================================================
   mallmesh.js — geometry batching + materials for the mall.
   Mesher   : collects boxes / quads / arbitrary geometry per material and builds ONE mesh per material (few draw calls).
   frame()  : a small coordinate frame for rotated furniture (x/z in its own axes, yawed by ry).
   Materials: `interior` ones get a shader patch that adds "the mall's own lighting" (albedo x a soft ceiling-light
              pattern), so the inside looks lit by day and night without a single real light source.
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';
import * as X from './malltex.js';
import { floorTexture, leatherTexture, fabricTexture } from './coffeetex.js';
import { mulberry32 } from './config.js';

export const MALL_U = { uMallLight: { value: 1 } };

export class Mesher {
  constructor() { this.b = new Map(); }
  bucket(m) { let k = this.b.get(m); if (!k) { k = { pos: [], nor: [], uv: [] }; this.b.set(m, k); } return k; }
  tri(k, a, b, c, n, ua, ub, uc) { k.pos.push(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]); k.nor.push(...n, ...n, ...n); k.uv.push(...ua, ...ub, ...uc); }
  /* axis aligned box. `m` = material or { def, px, nx, py, ny, pz, nz } (null = skip that face). UVs are world aligned in metres / tile. */
  box(x0, x1, y0, y1, z0, z1, m) {
    if (x1 < x0) [x0, x1] = [x1, x0]; if (y1 < y0) [y0, y1] = [y1, y0]; if (z1 < z0) [z0, z1] = [z1, z0];
    const mm = f => (m instanceof THREE.Material) ? m : (f in m ? m[f] : m.def);
    const faces = [
      ['px', [1, 0, 0], [[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], p => [-p[2], p[1]]],
      ['nx', [-1, 0, 0], [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], p => [p[2], p[1]]],
      ['py', [0, 1, 0], [[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], p => [p[0], -p[2]]],
      ['ny', [0, -1, 0], [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], p => [p[0], p[2]]],
      ['pz', [0, 0, 1], [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], p => [p[0], p[1]]],
      ['nz', [0, 0, -1], [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], p => [-p[0], p[1]]]
    ];
    for (const [f, n, q, uvf] of faces) {
      const mat = mm(f); if (!mat) continue;
      const tile = (mat.userData && mat.userData.tile) || 1, k = this.bucket(mat), u = q.map(p => uvf(p).map(v => v / tile));
      this.tri(k, q[0], q[1], q[2], n, u[0], u[1], u[2]); this.tri(k, q[0], q[2], q[3], n, u[0], u[2], u[3]);
    }
  }
  /* a single quad a,b,c,d (counter-clockwise seen from the front) with UVs (0,0) (1,0) (1,1) (0,1) scaled by `uv` = [su, sv] */
  quad(m, a, b, c, d, su = 1, sv = 1) {
    const k = this.bucket(m), e1 = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], e2 = [d[0] - a[0], d[1] - a[1], d[2] - a[2]];
    let n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]]; const l = Math.hypot(...n) || 1; n = n.map(v => v / l);
    this.tri(k, a, b, c, n, [0, 0], [su, 0], [su, sv]); this.tri(k, a, c, d, n, [0, 0], [su, sv], [0, sv]);
  }
  geo(g, m, matrix) {
    g = g.index ? g.toNonIndexed() : g.clone(); if (matrix) g.applyMatrix4(matrix);
    const k = this.bucket(m); k.pos.push(...g.attributes.position.array); k.nor.push(...g.attributes.normal.array);
    k.uv.push(...(g.attributes.uv ? g.attributes.uv.array : new Float32Array(g.attributes.position.count * 2)));
  }
  build(parent, { cast = false } = {}) {
    const out = [];
    this.b.forEach((k, m) => {
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(k.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(k.nor, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(k.uv, 2));
      const mesh = new THREE.Mesh(g, m), clear = !!m.userData.clear;
      mesh.castShadow = cast && !clear && !m.userData.noShadow; mesh.receiveShadow = !clear && !m.userData.glow;
      if (clear) mesh.renderOrder = 3;
      mesh.matrixAutoUpdate = false; parent.add(mesh); out.push(mesh);
    });
    return out;
  }
}
const TMP = new THREE.Matrix4(), TMP2 = new THREE.Matrix4(), EUL = new THREE.Euler();
export function frame(S, px, pz, ry = 0, y0 = 0) {
  const place = (lx, ly, lz, rot) => { TMP.makeTranslation(px, y0, pz).multiply(TMP2.makeRotationY(ry)).multiply(TMP2.makeTranslation(lx, ly, lz)); if (rot) TMP.multiply(TMP2.makeRotationFromEuler(EUL.set(rot[0] || 0, rot[1] || 0, rot[2] || 0))); return TMP.clone(); };
  return {
    box: (mat, lx, ly, lz, w, h, d, rot) => S.geo(new THREE.BoxGeometry(w, h, d), mat, place(lx, ly, lz, rot)),
    cyl: (mat, lx, ly, lz, r0, r1, h, seg = 10, rot) => S.geo(new THREE.CylinderGeometry(r0, r1, h, seg), mat, place(lx, ly, lz, rot)),
    sph: (mat, lx, ly, lz, r, det = 1, sc) => { const m = place(lx, ly, lz); if (sc) m.scale(new THREE.Vector3(sc[0], sc[1], sc[2])); S.geo(new THREE.IcosahedronGeometry(r, det), mat, m); }
  };
}

/* ============================== materials ============================== */
/* Adds indoor illumination to a standard material: emissive = albedo x uMallLight x k x (soft light pattern from the ceiling fixtures) */
export function indoor(m, k) {
  patchTreeMaterial(m, {});
  const base = m.onBeforeCompile;
  m.onBeforeCompile = shader => {
    base(shader); shader.uniforms.uMallLight = MALL_U.uMallLight;
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', '#include <common>\nuniform float uMallLight;')
      .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
        { float lp_ = 0.80 + 0.20 * (0.5 + 0.5 * cos(vWPos.x * 1.0472) * cos(vWPos.z * 1.0472));
          totalEmissiveRadiance += diffuseColor.rgb * vec3(1.04, 1.0, 0.95) * uMallLight * lp_ * ${k.toFixed(3)}; }`);
  };
  m.customProgramCacheKey = () => 'mallin' + k.toFixed(3);
  return m;
}
const outdoor = m => patchTreeMaterial(m, {});

export function createMaterials() {
  const cache = new Map(), M = {};
  const mk = (o, map, tile, kind = 'in', k = 0.32) => {
    const m = new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.85, metalness: 0 }, o)); if (map) m.map = map; m.userData.tile = tile || 1;
    return kind === 'out' ? outdoor(m) : indoor(m, kind === 'dim' ? 0.08 : k);
  };
  /* colour factory (interior, cached) */
  M.c = (hex, rough = 0.8, metal = 0, kind = 'in') => { const key = hex + '|' + rough + '|' + metal + kind; if (!cache.has(key)) cache.set(key, mk({ color: hex, roughness: rough, metalness: metal }, null, 1, kind)); return cache.get(key); };
  M.cd = (hex, rough = 0.8) => M.c(hex, rough, 0, 'dim');
  M.cx = (hex, rough = 0.8, metal = 0) => M.c(hex, rough, metal, 'out');

  /* ----- surfaces ----- */
  M.tile = mk({ roughness: 0.25, metalness: 0.05 }, X.tileFloor(21, [150, 138, 120]), 2.4, 'in', 0.28); M.tileW = mk({ roughness: 0.25 }, X.tileFloor(22, [160, 158, 150], false), 2.4, 'in', 0.28);
  M.marble = mk({ roughness: 0.18 }, X.marbleFloor(), 4.8, 'in', 0.24); M.wood = mk({ roughness: 0.5 }, floorTexture(), 2.0);
  M.carpetR = mk({ roughness: 1 }, X.carpet([104, 22, 40]), 1.6); M.carpetN = mk({ roughness: 1 }, X.carpet([26, 40, 78], 4), 1.6); M.carpetG = mk({ roughness: 1 }, X.carpet([84, 86, 92], 7), 1.6);
  M.carpetD = mk({ roughness: 1 }, X.carpet([22, 14, 26], 8), 1.6, 'dim');
  M.ceil = mk({ roughness: 0.9 }, X.ceilingTile(), 2.4, 'in', 0.30);
  M.paint = mk({ roughness: 0.9 }, X.paint([238, 233, 224]), 2.0); M.paintW = mk({ roughness: 0.9 }, X.paint([248, 247, 244], 6), 2.0);
  M.steel = mk({ roughness: 0.3, metalness: 0.8 }, X.steelTex(), 1.0); M.chrome = mk({ color: 0xdfe3e8, roughness: 0.15, metalness: 0.95 });
  M.black = mk({ color: 0x14151a, roughness: 0.4 }); M.dark = mk({ color: 0x26282d, roughness: 0.55 }); M.white = mk({ color: 0xf1efe9, roughness: 0.4 });
  M.woodL = mk({ color: 0xb98a5a, roughness: 0.55 }); M.woodD = mk({ color: 0x4d3322, roughness: 0.65 }); M.oak = mk({ color: 0x8a5a36, roughness: 0.6 });
  M.leather = mk({ roughness: 0.55 }, leatherTexture(), 1.0); M.fabric = mk({ roughness: 0.95 }, fabricTexture(), 1.0);
  M.leaf = mk({ color: 0x2d6a2f, roughness: 0.9 }); M.leaf2 = mk({ color: 0x3f8a37, roughness: 0.9 }); M.pot = mk({ color: 0xd9d4c8, roughness: 0.7 }); M.potD = mk({ color: 0x2a2a2e, roughness: 0.6 });
  M.gold = mk({ color: 0xd4a73c, roughness: 0.25, metalness: 0.9 }); M.red = M.c(0xc4161c, 0.5); M.yellow = M.c(0xffc72c, 0.5); M.green = M.c(0x00704a, 0.6);
  M.glassIn = mk({ color: 0xbfd9e2, roughness: 0.05, transparent: true, opacity: 0.2, depthWrite: false }); M.glassIn.userData.clear = true;
  M.caseG = mk({ color: 0xd8ecf3, roughness: 0.05, transparent: true, opacity: 0.22, depthWrite: false }); M.caseG.userData.clear = true;
  M.light = new THREE.MeshBasicMaterial({ color: 0xfff4dc }); M.light.userData.glow = true; M.light.userData.noShadow = true; M.light.userData.lamp = true;
  M.neon = new THREE.MeshBasicMaterial({ color: 0x66ccff }); M.neon.userData.glow = true; M.neon.userData.noShadow = true;
  /* product / display textures */
  ['grocery', 'clothes', 'shoes', 'books', 'toys', 'tech', 'beauty', 'sports'].forEach((k, i) => { M['shelf_' + k] = mk({ roughness: 0.7 }, X.shelfTex(k, i + 1), 2.0); });
  M.fridge = mk({ roughness: 0.3 }, X.fridgeTex(), 2.0, 'in', 0.6); M.jewel = mk({ roughness: 0.4 }, X.jewelryTex(), 2.0, 'in', 0.6);

  /* ----- exterior ----- */
  M.render = mk({ roughness: 0.95 }, X.renderWall(), 4.8, 'out'); M.clad = mk({ roughness: 0.6, metalness: 0.2 }, X.cladding(), 3.0, 'out'); M.slats = mk({ roughness: 0.7 }, X.slats(), 1.2, 'out');
  M.roof = M.cx(0x4a4d52, 0.95); M.coping = M.cx(0xcfc7b8, 0.9); M.frame = M.cx(0x17191b, 0.45, 0.4); M.frameL = M.cx(0x9aa0a6, 0.4, 0.6); M.concrete = M.cx(0xa8a59d, 0.95);
  M.paver = mk({ roughness: 0.95 }, X.paverTex(), 2.4, 'out'); M.lawn = mk({ roughness: 1 }, X.lawn(), 4.0, 'out'); M.kerb = M.cx(0xb9b6ae, 0.9);
  M.glass = mk({ color: 0x9fc0cc, roughness: 0.05, metalness: 0.15, transparent: true, opacity: 0.2, depthWrite: false }, null, 1, 'out'); M.glass.userData.clear = true;
  M.glassDark = mk({ color: 0x6f9aab, roughness: 0.05, metalness: 0.2, transparent: true, opacity: 0.3, depthWrite: false }, null, 1, 'out'); M.glassDark.userData.clear = true;
  M.lampHead = new THREE.MeshStandardMaterial({ color: 0x2b2418, emissive: 0xffd9a0, emissiveIntensity: 0.1, roughness: 0.4 }); outdoor(M.lampHead);
  M.car = [0xe8e8e4, 0x8b1d1d, 0x1d2c52, 0x303236, 0xb9bcc2, 0x2f5d3a, 0x6b4a2a].map(h => M.cx(h, 0.3, 0.4));
  M.carGlass = M.cx(0x141a1e, 0.1, 0.6); M.tyre = M.cx(0x151515, 0.9);
  M.stripe = M.cx(0xe8d96a, 0.8);
  return M;
}
