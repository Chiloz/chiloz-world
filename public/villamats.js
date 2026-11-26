/* ==========================================================================
   villamats.js — every material of the Villa in one place, so the day / night switch is a single function.
   * all lit materials go through patchTreeMaterial (world haze that matches the terrain and the sky)
   * `glass` is a custom Fresnel shader that reflects the REAL sky colours of the world (day, sunset, night)
   * emissive fixtures carry userData.day / userData.night intensities and are driven by setNight(n)
   ========================================================================== */
/* global THREE */
import { patchTreeMaterial } from './trees.js';
import { SKYU, GLSL_SKY, GLSL_FOG } from './environment.js';
import * as X from './villatex.js';

const fog = m => patchTreeMaterial(m, {});
function std(o = {}, map = null, tile = 1, bump = null, bumpScale = 1) {
  const m = new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.85, metalness: 0 }, o));
  if (map) { m.map = map; m.userData.tile = map.userData.tile || tile; } else m.userData.tile = tile;
  if (bump) { m.bumpMap = bump; m.bumpScale = bumpScale; }
  return fog(m);
}
function phys(o = {}, map = null, tile = 1) {
  const m = new THREE.MeshPhysicalMaterial(Object.assign({ roughness: 0.5, metalness: 0 }, o));
  if (map) { m.map = map; m.userData.tile = map.userData.tile || tile; } else m.userData.tile = tile;
  return fog(m);
}
const emissive = (color, day, night, o = {}) => {
  const m = new THREE.MeshStandardMaterial(Object.assign({ color: 0x151515, emissive: color, emissiveIntensity: day, roughness: 0.6 }, o));
  m.userData.day = day; m.userData.night = night; m.userData.tile = 1; m.userData.noShadow = true; return fog(m);
};

/* ---------- textures ---------- */
const stoneT = X.stone(2.0);
export const T = {
  plaster: X.plaster(3), plasterBump: X.plasterBump(3), stone: stoneT.map, stoneBump: stoneT.bump, trav: X.travertine(2.4), travWarm: X.travertine(2.4, [226, 206, 176]),
  oak: X.oak(2.0), walnut: X.walnut(1.2), walnutD: X.walnut(1.2, true), marble: X.marble(2.4), lawn: X.lawn(6), foliage: X.foliage(1.0), foliageD: X.foliage(1.0, [38, 82, 36]), foliageBump: X.foliageBump(1.0),
  gravel: X.gravel(1.6), fabric: X.fabric(0.5), fabricD: X.fabric(0.5, [70, 72, 78]), rug: X.rug(4), books: X.books(1.0), glow: X.glow(), wash: X.wash(), pool: X.pool(), star: X.star(),
  paint: [X.painting(0), X.painting(1), X.painting(2)]
};
export const M = {
  plaster: std({ roughness: 0.92 }, T.plaster, 3, T.plasterBump, 0.12), plasterIn: std({ color: 0xf4f1ea, roughness: 0.95 }, T.plaster, 3), ceiling: std({ color: 0xfbfaf6, roughness: 0.96 }),
  stone: std({ roughness: 0.95 }, T.stone, 2.0, T.stoneBump, 1.4), trav: std({ roughness: 0.55 }, T.trav, 2.4), travWarm: std({ roughness: 0.6 }, T.travWarm, 2.4),
  oak: std({ roughness: 0.42 }, T.oak, 2.0), walnut: std({ roughness: 0.38 }, T.walnut, 1.2), walnutD: std({ roughness: 0.4 }, T.walnutD, 1.2), marble: std({ roughness: 0.18, metalness: 0.02 }, T.marble, 2.4),
  lawn: std({ roughness: 1 }, T.lawn, 6), gravel: std({ roughness: 1 }, T.gravel, 1.6),
  slat: std({ color: 0x1a212b, roughness: 0.42, metalness: 0.55 }), frame: std({ color: 0x14171b, roughness: 0.36, metalness: 0.65 }),
  steel: std({ color: 0xb8bcc2, roughness: 0.28, metalness: 0.9 }), brass: std({ color: 0xb98e4a, roughness: 0.32, metalness: 0.85 }), black: std({ color: 0x0e0f11, roughness: 0.3 }),
  white: std({ color: 0xf0eee8, roughness: 0.32 }), whiteMatte: std({ color: 0xe9e6de, roughness: 0.9 }), dark: std({ color: 0x2c2f33, roughness: 0.6 }),
  countertop: phys({ color: 0xf2f0ea, roughness: 0.16, clearcoat: 0.6, clearcoatRoughness: 0.12 }), granite: phys({ color: 0x1b1d20, roughness: 0.2, clearcoat: 0.4 }),
  cabinet: std({ color: 0xf1efe9, roughness: 0.34 }), ceramic: phys({ color: 0xf4f4f1, roughness: 0.12, clearcoat: 0.9, clearcoatRoughness: 0.08 }),
  fabricW: std({ color: 0xeceae3, roughness: 0.98 }, T.fabric, 0.5), fabricB: std({ color: 0xcdbfa7, roughness: 0.98 }, T.fabric, 0.5), fabricD: std({ color: 0x4a4d54, roughness: 0.98 }, T.fabricD, 0.5),
  leather: phys({ color: 0x8a5b3a, roughness: 0.48, clearcoat: 0.25, clearcoatRoughness: 0.4 }), leatherC: phys({ color: 0xc9b79a, roughness: 0.5, clearcoat: 0.2, clearcoatRoughness: 0.4 }),
  rug: std({ roughness: 1 }, T.rug, 4), books: std({ roughness: 0.8 }, T.books, 1.0), linen: std({ color: 0xe6dfd0, roughness: 1 }),
  hedge: fog(new THREE.MeshStandardMaterial({ map: T.foliage, bumpMap: T.foliageBump, bumpScale: 0.5, roughness: 0.9, color: 0xffffff })),
  hedgeD: fog(new THREE.MeshStandardMaterial({ map: T.foliageD, bumpMap: T.foliageBump, bumpScale: 0.5, roughness: 0.9, color: 0xffffff })),
  trunk: std({ color: 0x4b3a2a, roughness: 0.95 }), pot: std({ color: 0xd9d3c6, roughness: 0.7 }), potD: std({ color: 0x2b2d30, roughness: 0.55 }), soil: std({ color: 0x3b2c20, roughness: 1 }),
  water: std({ color: 0x2a8faa, roughness: 0.05, transparent: true, opacity: 0.5 }),
  p0: std({ roughness: 0.6 }, T.paint[0], 1), p1: std({ roughness: 0.6 }, T.paint[1], 1), p2: std({ roughness: 0.6 }, T.paint[2], 1),
  /* emissive fixtures */
  lamp: emissive(0xffc884, 0.0, 2.4), lampBright: emissive(0xffd9a8, 0.0, 3.2), ledWarm: emissive(0xffa95a, 0.15, 2.6), ledWhite: emissive(0xfff0dc, 0.1, 2.8), ledCool: emissive(0xbfe9ff, 0.35, 2.6),
  ledAqua: emissive(0x58f0ff, 0.6, 3.4), fire: emissive(0xff7a1c, 0.5, 3.2), screen: emissive(0xcfe6ff, 0.0, 0.9), window: emissive(0xffd9a0, 0.0, 1.3, { color: 0x222222 }),
  bulb: emissive(0xffe2b0, 0.0, 3.6)
};
/* Daylight reaches the inside only as cold sky-hemisphere light, which turns cream rugs blue and walnut black.
   A texture-preserving warm fill (emissiveMap = the albedo) restores natural colour; exterior materials get a lighter dose. */
const INT = ['rug', 'fabricD', 'fabricW', 'fabricB', 'leather', 'leatherC', 'walnut', 'walnutD', 'cabinet', 'marble', 'plasterIn', 'oak', 'linen', 'whiteMatte'];
const EXT = ['plaster', 'stone', 'trav', 'travWarm', 'white'];
[...INT, ...EXT].forEach(k => { const x = M[k]; if (x.map) { x.emissiveMap = x.map; x.emissive.set(0xffe6c8); } else x.emissive.copy(x.color); });
export const WARM_INT = INT.map(k => M[k]), WARM_EXT = EXT.map(k => M[k]);
export const WARM = WARM_INT.concat(WARM_EXT);
M.ceiling.emissive.set(0xfff0dc);
M.hedge.userData.tile = 1; M.hedgeD.userData.tile = 1; M.hedge.vertexColors = false;
M.lawn.userData.noShadow = false;

/* ---------- glass: a Fresnel window that reflects the world's sky; clear when you look straight through it ---------- */
export const GLASS = { uNight: { value: 0 } };
export function makeGlass({ tint = [0.62, 0.76, 0.8], strength = 0.85, base = 0.05 } = {}) {
  const m = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, side: THREE.DoubleSide,
    uniforms: Object.assign({}, SKYU, { uNight: GLASS.uNight, uTint: { value: new THREE.Color(...tint) }, uStrength: { value: strength }, uBase: { value: base } }),
    vertexShader: `varying vec3 vWPos; varying vec3 vN;
      void main(){ vec4 w = modelMatrix * vec4(position, 1.0); vWPos = w.xyz; vN = normalize(mat3(modelMatrix) * normal); gl_Position = projectionMatrix * viewMatrix * w; }`,
    fragmentShader: `precision highp float; varying vec3 vWPos; varying vec3 vN;
      uniform float uNight; uniform vec3 uTint; uniform float uStrength; uniform float uBase; uniform vec3 uSunLight;
      ${GLSL_SKY}
      void main(){
        vec3 V = normalize(vWPos - cameraPosition), N = normalize(vN); if (dot(N, V) > 0.0) N = -N;
        float cosT = clamp(dot(N, -V), 0.0, 1.0);
        float F = 0.04 + 0.96 * pow(1.0 - cosT, 5.0);
        vec3 R = reflect(V, N);
        vec3 sky = skyBase(normalize(vec3(R.x, max(R.y, 0.04), R.z)));
        float sg = pow(max(dot(R, uSunDir), 0.0), 220.0) * 5.0 * smoothstep(-0.02, 0.1, uSunDir.y);
        vec3 refl = sky + uSunLight * 0.12 * sg;
        float fall = smoothstep(-0.2, 0.25, R.y);                     // mirrors the ground (dark) when the glass tilts down
        refl = mix(refl * 0.3, refl, fall);
        vec3 col = mix(uTint * 0.6, refl, clamp(F * uStrength + 0.12, 0.0, 1.0));
        float a = clamp(uBase + F * uStrength * 0.9 + 0.035 * (1.0 - uNight), 0.0, 0.92);
        gl_FragColor = vec4(col, a);
        ${GLSL_FOG}
      }`
  });
  m.userData.noShadow = true; m.userData.order = 3; m.fog = false;
  return m;
}
M.glass = makeGlass();
M.glassDark = makeGlass({ tint: [0.2, 0.3, 0.34], strength: 0.9, base: 0.2 });
M.glassBalustrade = makeGlass({ tint: [0.7, 0.85, 0.88], strength: 0.7, base: 0.03 });

/* ---------- day / night: one call drives every fixture + the warm daylight lift ---------- */
const FIXTURES = ['lamp', 'lampBright', 'ledWarm', 'ledWhite', 'ledCool', 'ledAqua', 'fire', 'screen', 'window', 'bulb'].map(k => M[k]);
export function setNightMats(n) {
  FIXTURES.forEach(m => { m.emissiveIntensity = m.userData.day + (m.userData.night - m.userData.day) * n; });
  WARM_INT.forEach(m => { m.emissiveIntensity = 0.5 * (1 - n); });
  WARM_EXT.forEach(m => { m.emissiveIntensity = (m === M.stone ? 0.75 : (m === M.trav || m === M.travWarm) ? 0.5 : 0.2) * (1 - n); });
  M.ceiling.emissiveIntensity = 0.55 * (1 - n) + 0.16 * n;
  GLASS.uNight.value = n;
}
setNightMats(0);
