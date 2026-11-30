/* ==========================================================================
   environment.js — terrain, wind, grass, sky and the day/night cycle (real sun, moon, planets and stars over Lusaka: see astro.js).
   Sections: 1 terrain height · 2 shared GLSL + uniforms · 3 wind · 4 sky
             5 terrain mesh · 6 grass · 7 time of day
   `createEnvironment()` owns everything that changes with the sky and wind;
   main.js just builds it, feeds it textures and calls applyTime()/update().
   ========================================================================== */
/* global THREE */
import { DEG, TAU, SIZE, HALF, TILE, HOUSE, houseBox, clamp, smooth, mulberry32 } from './config.js';
import * as AS from './astro.js';
import { baseH, parkHeight, glslPark, glslLake, lakeQ, streamNearest, waterY, WL, seaD, BEACH_W } from './parkfield.js';
import { COFFEE_Y, coffeePadMask, MALL_Y, mallPadMask, VILLA_Y, villaPadMask, TOWN_Y, townPadMask, CITY_Y, cityPadMask, SPORT_Y, sportPadMask, TERRAIN_HOLES, glslLayoutDefs, glslLayout } from './layout.js';
import { mountainRise, wildPaint, LAKE_F } from './wilds.js';

/* ---------- 1. terrain height (JS side; the GLSL copy in parkfield.js / below must match) ---------- */
/* The hills ease into a flat pad under the house so the foundation sits level. */
export const PAD_Y = baseH(HOUSE.x, HOUSE.z);
function padMask(x, z) {
  const dx = Math.max(Math.abs(x - HOUSE.x) - HOUSE.padHalf, 0), dz = Math.max(Math.abs(z - HOUSE.z) - HOUSE.padHalf, 0);
  return 1 - smooth(0, HOUSE.padBlend, Math.hypot(dx, dz));
}
function padH(x, z) {
  const b = baseH(x, z);
  const h = b + (PAD_Y - b) * padMask(x, z);
  const h2 = h + (COFFEE_Y - h) * coffeePadMask(x, z);       // and a second flat pad under the coffee shop (layout.js)
  const h3 = h2 + (MALL_Y - h2) * mallPadMask(x, z);          // and a third under Riverdale Mall
  const h4 = h3 + (VILLA_Y - h3) * villaPadMask(x, z);        // and a fourth under the Villa (south-centre)
  const h5 = h4 + (TOWN_Y - h4) * townPadMask(x, z);          // Phase 2: the town (flat, so streets and plots are level)
  const h6 = h5 + (CITY_Y - h5) * cityPadMask(x, z);          // KOPALA City
  return h6 + (SPORT_Y - h6) * sportPadMask(x, z);            // and the football ground
}
/* final ground height: hills + the flat house pad, then the park (lake bowl, plateau, stream bed) carved into it.
   The GLSL twin lives in parkfield.js (glslPark) and must stay in step with this. */
const flatH = (x, z) => parkHeight(padH(x, z), x, z);     // what the terrain mesh draws (peaks.js draws the mountain on top of it)
export function terrainH(x, z) { return flatH(x, z) + mountainRise(x, z); }   // what you stand on: no GLSL twin needed, no grass grows on the mountain

/* ---------- 2. shared GLSL + uniforms (sky, ground and grass all read the same palette) ---------- */
export const SKYU = {
  uTime: { value: 0 },
  uSunDir: { value: new THREE.Vector3(0, 1, 0) },
  uMoonDir: { value: new THREE.Vector3(0, -1, 0) },
  uZenith: { value: new THREE.Color() },
  uHorizon: { value: new THREE.Color() },
  uGlowCol: { value: new THREE.Color() },
  uGlowAmt: { value: 0 },
  uMoonGlow: { value: new THREE.Color() },
  uFog: { value: 0.004 },
  uSunLight: { value: new THREE.Color() },   // sun colour x intensity, for the grass backlight
  uPeriod: { value: 112 },                   // wrap size (m) of the camera-following grass field
  uHalf: { value: HALF },
  uWind: { value: new THREE.Vector2(1, 0) },  // x,y = direction (unit) ; see wind below
  /* Phase 3: season, weather and the night sky (shared by the sky dome, the star points, the ground and the grass) */
  uSeason: { value: 0.15 },                  // 0 end of the dry season .. 1 mid rains (astro.js greenness)
  uWet: { value: 0 },                        // 0 dry .. 1 soaked: the ground and grass darken
  uCover: { value: 0.4 },                    // cloud cover 0 clear .. 1 overcast (0.4 = the cloud picture as drawn)
  uCloudTex: { value: null },
  uCloudAmt: { value: 0.9 },
  uStarVis: { value: 0 },                    // how dark the sky is (palette key): 1 = stars to the limit, 0 = none
  uStarLimit: { value: 6.5 },                // faintest magnitude visible right now (twilight, moon and cloud lower it)
  uMoonWash: { value: 0 },                   // 0..1 how much the moon's light washes out the stars
  uFlash: { value: 0 },                      // lightning flash 0..1
  uCelInv: { value: new THREE.Matrix3() }    // world -> J2000 equatorial (for the Milky Way map)
};
const f5 = n => n.toFixed(5);

const HB = houseBox(0, 0, 9.8, 10.4), HP = houseBox(HOUSE.doorX, 14.5, 0.8, 5.0);   // house body / front path, as world boxes
const GLSL_TERRAIN = `
#define HB_C vec2(${f5(HB.x)}, ${f5(HB.z)})
#define HB_H vec2(${f5(HB.hx)}, ${f5(HB.hz)})
#define HP_C vec2(${f5(HP.x)}, ${f5(HP.z)})
#define HP_H vec2(${f5(HP.hx)}, ${f5(HP.hz)})
#define PAD_C vec2(${f5(HOUSE.x)}, ${f5(HOUSE.z)})
#define PAD_H ${f5(HOUSE.padHalf)}
#define PAD_B ${f5(HOUSE.padBlend)}
#define PAD_Y ${f5(PAD_Y)}
${glslLayoutDefs()}
float baseH(vec2 p){
  return 1.6*sin(p.x*0.0105+0.7)*cos(p.y*0.0125-0.3)
       + 0.8*sin(p.x*0.024+p.y*0.019+2.1)
       + 0.10*sin(p.x*0.061-p.y*0.047+0.4);
}
float padH(vec2 p){
  vec2 d = max(abs(p - PAD_C) - vec2(PAD_H), 0.0);
  float t = clamp(length(d)/PAD_B, 0.0, 1.0);
  float h = mix(baseH(p), PAD_Y, 1.0 - t*t*(3.0 - 2.0*t));
  vec2 e = max(abs(p - COF_PAD_C) - COF_PAD_H, 0.0);
  float u = clamp(length(e)/COF_PAD_B, 0.0, 1.0);
  float h2 = mix(h, COF_Y, 1.0 - u*u*(3.0 - 2.0*u));
  vec2 m = max(abs(p - MAL_PAD_C) - MAL_PAD_H, 0.0);
  float w = clamp(length(m)/MAL_PAD_B, 0.0, 1.0);
  float h3 = mix(h2, MAL_Y, 1.0 - w*w*(3.0 - 2.0*w));
  vec2 v = max(abs(p - VIL_PAD_C) - VIL_PAD_H, 0.0);
  float vv = clamp(length(v)/VIL_PAD_B, 0.0, 1.0);
  float h4 = mix(h3, VIL_Y, 1.0 - vv*vv*(3.0 - 2.0*vv));
  vec2 tt = max(abs(p - TWN_PAD_C) - TWN_PAD_H, 0.0);
  float t5 = clamp(length(tt)/TWN_PAD_B, 0.0, 1.0);
  float h5 = mix(h4, TWN_Y, 1.0 - t5*t5*(3.0 - 2.0*t5));
  vec2 cc = max(abs(p - CTY_PAD_C) - CTY_PAD_H, 0.0);
  float c7 = clamp(length(cc)/CTY_PAD_B, 0.0, 1.0);
  h5 = mix(h5, CTY_Y, 1.0 - c7*c7*(3.0 - 2.0*c7));
  vec2 ss = max(abs(p - SPT_PAD_C) - SPT_PAD_H, 0.0);
  float s6 = clamp(length(ss)/SPT_PAD_B, 0.0, 1.0);
  return mix(h5, SPT_Y, 1.0 - s6*s6*(3.0 - 2.0*s6));
}
${glslPark()}
${glslLayout()}
/* grass scale: 0 on the house, porches and front path, a short mown ring around them, 1 in the open meadow */
float sdBox(vec2 p, vec2 c, vec2 h){ vec2 d = abs(p - c) - h; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
float houseClear(vec2 p){
  float a = sdBox(p, HB_C, HB_H);
  float b = sdBox(p, HP_C, HP_H);
  float d = min(a, b);
  float bare = smoothstep(0.0, 1.5, d);                             // nothing grows on the house or path
  float mown = mix(0.45, 1.0, smoothstep(1.5, 6.0, d));             // short lawn round it, meadow beyond
  return bare * mown;
}`;
const GLSL_NOISE = `
float vh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123); }
float vnoise(vec2 p){
  vec2 i = floor(p), f = fract(p); f = f*f*(3.0 - 2.0*f);
  return mix(mix(vh(i), vh(i + vec2(1.0, 0.0)), f.x), mix(vh(i + vec2(0.0, 1.0)), vh(i + vec2(1.0, 1.0)), f.x), f.y);
}
uniform float uSeason; uniform float uWet;
vec3 macroTint(vec2 p){
  float n = vnoise(p*0.035)*0.6 + vnoise(p*0.11)*0.3 + vnoise(p*0.4)*0.1;
  float dry = smoothstep(0.55, 0.8, n);
  float lush = smoothstep(0.45, 0.2, n);
  float sc = uSeason - 0.15;                                            // 0 = the look the game was tuned in (early October)
  vec3 t = vec3(1.0);
  t = mix(t, vec3(1.22, 1.12, 0.62), dry*0.8*clamp(1.0 - sc*1.2, 0.0, 1.3));        // dry patches shrink in the rains
  t = mix(t, vec3(0.78, 0.95, 0.80), lush*0.6*clamp(1.0 + sc*1.2, 0.3, 1.8));
  t *= sc > 0.0 ? mix(vec3(1.0), vec3(0.76, 1.07, 0.80), sc/0.85) : mix(vec3(1.0), vec3(1.16, 1.05, 0.82), -sc/0.15);   // whole land greener in the rains, straw-coloured at the end of the dry season
  t *= mix(1.0, 0.64, uWet);                                            // wet ground is darker
  return t;
}`;
export const GLSL_SKY = `
uniform vec3 uSunDir; uniform vec3 uMoonDir; uniform vec3 uZenith; uniform vec3 uHorizon;
uniform vec3 uGlowCol; uniform float uGlowAmt; uniform vec3 uMoonGlow; uniform float uFog;
vec3 skyBase(vec3 d){
  float y = clamp(d.y, 0.0, 1.0);
  vec3 col = mix(uZenith, uHorizon, pow(1.0 - y, 2.6));
  float sd = max(dot(d, uSunDir), 0.0);
  col += uGlowCol * uGlowAmt * (0.30*pow(sd, 5.0) + 0.55*pow(sd, 48.0));
  vec2 hd = normalize(d.xz + vec2(1e-5)); vec2 sh = normalize(uSunDir.xz + vec2(1e-5));
  float az = max(dot(hd, sh), 0.0);
  col += uGlowCol * uGlowAmt * 0.45 * pow(az, 5.0) * pow(1.0 - y, 6.0);
  float md = max(dot(d, uMoonDir), 0.0);
  col += uMoonGlow * (0.35*pow(md, 12.0) + 0.5*pow(md, 220.0));
  return col;
}
vec3 fogSky(vec3 d){ return skyBase(normalize(vec3(d.x, 0.03, d.z))); }`;
/* Distance haze that fades into the sky colour *behind* it, so the 500 m edge never shows. */
export const GLSL_FOG = `
vec3 wv_ = vWPos - cameraPosition; float dist_ = length(wv_);
float ff_ = 1.0 - exp(-uFog*uFog*dist_*dist_);
gl_FragColor.rgb = mix(gl_FragColor.rgb, fogSky(wv_/dist_), ff_);`;

/* ---------- 3. wind ----------
   One direction + strength drive every swaying thing. Grass reads them in the vertex shader;
   other modules can import `wind` (e.g. for flags or trees) and call windAt() for the same gust. */
export const wind = {
  angle: 0,          // radians, direction the wind blows TOWARD (0 = +X / east)
  strength: 1,       // 0 calm ... 2 storm
  set(angleDeg, strength) {
    this.angle = angleDeg * DEG; if (strength !== undefined) this.strength = strength;
    SKYU.uWind.value.set(Math.cos(this.angle), Math.sin(this.angle));
  },
  /* same gust formula as the shader, for CPU-side use: returns 0..1 */
  gustAt(x, z, t) {
    const dx = Math.cos(this.angle), dz = Math.sin(this.angle);
    return 0.5 + 0.5 * Math.sin(t * 0.55 - (x * dx + z * dz) * 0.045 + (-x * dz + z * dx) * 0.02);
  }
};
const GLSL_WIND = `
uniform vec2 uWind; uniform float uWindStrength;
/* returns the xz offset of a blade tip: along the wind plus a little sideways flutter */
vec2 windBend(vec2 wp, float seed, float hk, float th){
  vec2 dir = uWind, side = vec2(-uWind.y, uWind.x);
  float ph = uTime*1.9 + wp.x*0.23 + wp.y*0.19 + seed*6.2831;
  float gust = 0.5 + 0.5*sin(uTime*0.55 - dot(wp, dir)*0.045 + dot(wp, side)*0.02);
  return (dir*(0.10*gust + 0.05*sin(ph)) + side*(0.03*cos(ph*0.8))) * uWindStrength * hk * th;
}`;
SKYU.uWindStrength = { value: 1 };

/* ---------- the factory ---------- */
export function createEnvironment({ scene, renderer, lights }) {
  const { sun: sunLight, moon: moonLight, hemi } = lights;
  const maxAniso = renderer.capabilities.getMaxAnisotropy();
  const state = { elevDeg: 0, moonElev: 0, moonIllum: 0.5, night: 0, day: 0, sky: null };

  /* ---------- 4. sky: gradient + sun + moon + clouds + night skybox + rotating stars ---------- */
  const skyMat = new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false,
    uniforms: Object.assign({
      uMWTex: { value: null },
      uMW: { value: 0 },
      uNight: { value: 0 },
      uMoonRad: { value: 0.017 },                     // real moon is 0.0045 rad; about 3.8x so the phase reads on a phone
      uSunDisk: { value: new THREE.Color(1, 1, 1) },
      uCloudLit: { value: new THREE.Color(1, 1, 1) },
      uCloudShade: { value: new THREE.Color(0.6, 0.7, 0.85) },
      uSunRad: { value: 0.0115 },
      uMoonVis: { value: 0 },
      uMoonCol: { value: new THREE.Color(0.93, 0.95, 1.0) }
    }, SKYU),
    vertexShader: `
      varying vec3 vDir;
      void main(){
        vDir = position;
        vec4 p = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        gl_Position = p.xyww;            // pin to the far plane
      }`,
    fragmentShader: `
      precision highp float;
      varying vec3 vDir;
      uniform sampler2D uMWTex; uniform sampler2D uCloudTex;
      uniform float uMW; uniform float uNight; uniform float uTime; uniform float uMoonRad;
      uniform float uCover; uniform float uFlash; uniform mat3 uCelInv;
      uniform vec3 uSunDisk; uniform vec3 uCloudLit; uniform vec3 uCloudShade; uniform float uCloudAmt;
      uniform float uMoonVis; uniform vec3 uMoonCol; uniform float uSunRad;
      ${GLSL_NOISE}
      ${GLSL_SKY}
      void main(){
        vec3 d = normalize(vDir);
        vec3 col = skyBase(d);
        float above = smoothstep(-0.01, 0.10, d.y);

        /* the Milky Way and the two Magellanic Clouds: a baked map of the real thing (assets/milkyway.jpg, J2000 RA / Dec), grained with noise */
        float moonDim = 1.0 - 0.85*exp(-acos(clamp(dot(d, uMoonDir), -1.0, 1.0))*5.0)*uMoonVis;
        if (uMW > 0.002) {
          vec3 c = uCelInv * d;
          vec2 muv = vec2(fract(atan(c.y, c.x)*0.15915494), asin(clamp(c.z, -1.0, 1.0))*0.31830989 + 0.5);
          float mw = texture2D(uMWTex, muv).r;
          float grain = vnoise(c.xy*55.0 + c.z*31.0)*0.55 + vnoise(c.yz*130.0 + 3.0)*0.45;
          vec3 mwc = mix(vec3(0.55, 0.64, 0.92), vec3(1.0, 0.86, 0.64), smoothstep(0.15, 0.8, mw));
          col += mwc * (pow(mw, 1.35) * (0.45 + 1.0*grain)) * uMW * above * moonDim * 0.30;
        }

        /* moon disc: soft maria, lit by the real sun direction so it shows the real phase (crescent, quarter, gibbous), faint earthshine on the dark side */
        if (uMoonVis > 0.001) {
          float mr = uMoonRad;
          float mang = acos(clamp(dot(d, uMoonDir), -1.0, 1.0));
          if (mang < mr*1.08) {
            vec3 t = normalize(cross(uMoonDir, vec3(0.0, 1.0, 0.0))); vec3 b = cross(t, uMoonDir);
            vec2 q = vec2(dot(d, t), dot(d, b)) / sin(mr);
            float r = length(q);
            float edge = smoothstep(1.0, 0.95, r);
            float z = sqrt(max(1.0 - r*r, 0.0));
            float n = vnoise(q*3.5 + 4.0)*0.55 + vnoise(q*9.0)*0.3 + vnoise(q*22.0)*0.15;
            float maria = smoothstep(0.42, 0.62, vnoise(q*2.2 + vec2(7.0, 3.0)))*0.32;
            vec3 N = t*q.x + b*q.y - uMoonDir*z;                         // surface normal of the lunar ball, seen from here
            float lit = smoothstep(-0.03, 0.10, dot(N, uSunDir));
            float shade = 0.045 + 0.955*lit;
            col = mix(col, uMoonCol * (0.8 + 0.22*n - maria) * (0.6 + 0.4*z) * shade, edge*uMoonVis);
          }
        }

        /* sun: bloom, then a disc cut off by the horizon */
        float ang = acos(clamp(dot(d, uSunDir), -1.0, 1.0));
        float horizonCut = smoothstep(-0.004, 0.004, d.y);
        col += uSunDisk * (exp(-ang*38.0)*0.55 + exp(-ang*9.0)*0.12) * horizonCut;
        col = mix(col, vec3(1.0, 0.985, 0.93), smoothstep(uSunRad*1.08, uSunRad*0.92, ang) * horizonCut);

        /* clouds cut from the day-sky reference; lit by whatever colour the sun is right now */
        float ch = max(d.y, 0.0);
        vec2 cuv = d.xz/(ch + 0.22)*0.42 + vec2(uTime*0.004, uTime*0.0016);
        vec4 ct = texture2D(uCloudTex, cuv);
        float ca = clamp(ct.g + (uCover - 0.4)*2.2, 0.0, 1.0) * smoothstep(0.0, 0.22, ch) * uCloudAmt;
        vec3 ccol = mix(uCloudShade, uCloudLit, clamp(ct.r*1.15, 0.0, 1.0));
        col = mix(col, ccol, ca);
        col += vec3(0.62, 0.68, 0.95) * uFlash * (0.18 + 0.7*ca) * (0.4 + 0.6*smoothstep(-0.1, 0.5, d.y));   // lightning lights the cloud base

        gl_FragColor = vec4(col, 1.0);        // display-space on purpose: fog uses the same numbers
      }`
  });
  SKYU.uCloudLit = skyMat.uniforms.uCloudLit; SKYU.uCloudShade = skyMat.uniforms.uCloudShade;   // water mirrors the same clouds
  const sky = new THREE.Mesh(new THREE.SphereGeometry(1000, 48, 24), skyMat);
  sky.frustumCulled = false; sky.renderOrder = -10;
  scene.add(sky);

  /* ---------- 5. terrain: 500 x 500 m, tiled albedo / normal / roughness ---------- */
  function buildTerrain(tex) {
    const rep = SIZE / TILE;
    [tex.albedo, tex.normal, tex.rough].forEach(t => {
      t.wrapS = t.wrapT = THREE.RepeatWrapping;
      t.repeat.set(rep, rep);
      t.anisotropy = maxAniso;
    });
    tex.albedo.encoding = THREE.sRGBEncoding;

    const mat = new THREE.MeshStandardMaterial({
      map: tex.albedo, normalMap: tex.normal, roughnessMap: tex.rough,
      roughness: 1, metalness: 0, normalScale: new THREE.Vector2(1.25, 1.25)
    });
    mat.onBeforeCompile = (shader) => {
      Object.keys(SKYU).forEach(k => { shader.uniforms[k] = SKYU[k]; });
      shader.vertexShader = shader.vertexShader
        .replace('#include <common>', '#include <common>\nvarying vec3 vWPos; attribute vec2 aShore; varying vec2 vShore; attribute vec3 aWild; varying vec3 vWild; varying float vUp;')
        .replace('#include <project_vertex>', '#include <project_vertex>\nvWPos = (modelMatrix * vec4(transformed, 1.0)).xyz; vShore = aShore; vWild = aWild; vUp = normal.y;');
      shader.fragmentShader = shader.fragmentShader
        .replace('#include <common>', `#include <common>
          varying vec3 vWPos; varying vec3 vWild; varying float vUp; uniform float uHalf; varying vec2 vShore; uniform float uTime; uniform vec3 uSunLight;
          ${GLSL_NOISE}
          ${GLSL_SKY}
          ${glslLake()}
          /* animated caustics: two drifting layers of cellular-ish light lines, only used on the lake / stream bed */
          float caustic(vec2 p, float t){
            vec2 a = p*1.7 + vec2(t*0.21, t*0.17), b = p*2.6 - vec2(t*0.19, -t*0.23);
            float c1 = abs(sin(a.x + sin(a.y*1.3 + t*0.7)*1.4) * sin(a.y + sin(a.x*1.1 - t*0.5)*1.4));
            float c2 = abs(sin(b.x + sin(b.y*1.2 - t*0.6)*1.5) * sin(b.y + sin(b.x*0.9 + t*0.4)*1.5));
            return pow(1.0 - min(c1, c2), 6.0);
          }`)
        .replace('#include <map_fragment>', `
          ${TERRAIN_HOLES.map(h => `if (vWPos.x > ${h.x0.toFixed(3)} && vWPos.x < ${h.x1.toFixed(3)} && vWPos.z > ${h.z0.toFixed(3)} && vWPos.z < ${h.z1.toFixed(3)}) discard;`).join('\n          ')}
          if (length((vWPos.xz - vec2(${LAKE_F.x.toFixed(2)}, ${LAKE_F.z.toFixed(2)})) / vec2(${LAKE_F.a.toFixed(2)}, ${LAKE_F.b.toFixed(2)})) < 0.995) discard;   // the mountain lake is a real hole
          #ifdef USE_MAP
            vec3 g1 = mapTexelToLinear(texture2D(map, vUv)).rgb;
            vec3 g2 = mapTexelToLinear(texture2D(map, vUv*0.29 + vec2(0.37, 0.11))).rgb;
            vec3 g3 = mapTexelToLinear(texture2D(map, vUv*6.7 + vec2(0.2, 0.6))).rgb;
            vec3 g = mix(g1, g2, 0.4);
            g *= clamp(0.9 + (dot(g3, vec3(0.3333)) - 0.09)*3.0, 0.55, 1.45);   // fine detail so it holds up close
            g *= mix(vec3(1.25, 1.25, 1.1), vec3(1.6, 1.65, 1.2), smoothstep(20.0, 80.0, length(vWPos - cameraPosition)));   // match the grass canopy once tufts fade out
            diffuseColor.rgb = g * macroTint(vWPos.xz);                          // lush / dry patches
            {   /* beaches and pebbly stream banks: warm sand where it is near the water, dark wet sand / pebbles below it */
              float sn_ = vnoise(vWPos.xz*1.6)*0.6 + vnoise(vWPos.xz*5.5)*0.4;
              float sand_ = smoothstep(0.30, 0.62, vShore.x + (sn_ - 0.5)*0.42);
              float peb_ = smoothstep(0.6, 0.9, vnoise(vWPos.xz*13.0)) * 0.5 + 0.5*vnoise(vWPos.xz*31.0);
              vec3 sandCol_ = mix(vec3(0.43, 0.34, 0.20), vec3(0.34, 0.31, 0.26), peb_ * 0.6) * (0.85 + 0.3*peb_);
              float wet_ = smoothstep(0.0, 0.7, vShore.y);
              sandCol_ = mix(sandCol_, vec3(0.085, 0.07, 0.05) * (0.8 + 0.5*peb_), wet_ * 0.85);
              diffuseColor.rgb = mix(diffuseColor.rgb, sandCol_, sand_);
            }
            if (vWild.x + vWild.y + vWild.z > 0.001) {   /* mountain rock, the trail, and the dead ground of the hollow */
              vec2 tp_ = vec2(vWPos.x + vWPos.y*0.8, vWPos.z - vWPos.y*0.9);
              float n1_ = vnoise(tp_*0.21), n2_ = vnoise(vec2(vWPos.x + vWPos.z, vWPos.y*3.2)*0.55), n3_ = vnoise(tp_*1.7);
              vec3 rock_ = mix(vec3(0.085, 0.060, 0.042), vec3(0.20, 0.165, 0.125), n2_*0.7 + n3_*0.3);
              rock_ = mix(rock_, vec3(0.25, 0.23, 0.205) * (0.75 + 0.5*n3_), smoothstep(62.0, 98.0, vWPos.y + n1_*14.0));       // pale granite near the top
              float bare_ = max(smoothstep(0.66, 0.46, vUp + (n1_ - 0.5)*0.34), smoothstep(34.0, 70.0, vWPos.y + (n1_ - 0.5)*44.0));
              vec3 scrub_ = diffuseColor.rgb * mix(vec3(0.95, 0.88, 0.62), vec3(0.42, 0.55, 0.34), smoothstep(0.45, 0.75, vnoise(tp_*0.09) * 0.65 + n3_*0.35));   // bush patches
              diffuseColor.rgb = mix(diffuseColor.rgb, mix(scrub_, rock_, bare_), vWild.x);
              diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.21, 0.12, 0.055) * (0.7 + 0.6*n3_), vWild.y);
              diffuseColor.rgb = mix(diffuseColor.rgb, mix(vec3(0.030, 0.028, 0.024), vec3(0.085, 0.075, 0.055), n3_*0.6 + n1_*0.4), vWild.z);
            }
          #endif`)
        .replace('#include <roughnessmap_fragment>', `#include <roughnessmap_fragment>
          roughnessFactor = clamp(0.62 + 0.38*roughnessFactor, 0.62, 1.0);   // the reference map is glossy; keep grass matte`)
        .replace('#include <normal_fragment_maps>', `vec3 flatN_ = normal;
          #include <normal_fragment_maps>
          normal = normalize(mix(normal, flatN_, vWild.x));       // the grass bump map smears on cliffs`)
        .replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
          reflectedLight.indirectDiffuse *= mix(vec3(1.0), vec3(1.35, 1.08, 0.78), vWild.x);   // warm the shaded rock
          reflectedLight.directSpecular *= 0.35;
          {   /* dancing sunlight on the lake bed (fades out with depth and when the sun is down) */
            float lk_ = step(lakeQ(vWPos.xz), 1.15) * smoothstep(0.0, 0.12, WL_ - vWPos.y);
            float uw_ = lk_;
            float dep_ = clamp((WL_ - vWPos.y) / 1.6, 0.0, 1.0);
            reflectedLight.indirectDiffuse += uw_ * caustic(vWPos.xz, uTime) * uSunLight * 0.045 * (1.0 - dep_*0.75) * diffuseColor.rgb;
          }`)
        .replace('#include <fog_fragment>', `
          ${GLSL_FOG}
          float edge_ = max(abs(vWPos.x), abs(vWPos.z));
          gl_FragColor.rgb = mix(gl_FragColor.rgb, fogSky(normalize(vWPos - cameraPosition)), smoothstep(uHalf - 26.0, uHalf - 2.0, edge_) * (1.0 - vWild.x));`);
    };
    terrainMat = mat;
    terrainGroup = new THREE.Group(); terrainGroup.name = 'terrain'; scene.add(terrainGroup);
    /* the coarse level of every chunk is built right away (a few thousand vertices in total); finer levels arrive on demand */
    for (let j = 0; j < T_N; j++) for (let i = 0; i < T_N; i++) {
      const x0 = -HALF + i * T_CH, z0 = -HALF + j * T_CH, c = { x0, z0, x1: x0 + T_CH, z1: z0 + T_CH, geo: [null, null, null], lod: 2, want: 2, mesh: null };
      const g = chunkGen(c, 2); while (!g.next().done) { /* run to the end */ }
      c.mesh = new THREE.Mesh(c.geo[2], mat); c.mesh.receiveShadow = true; c.mesh.matrixAutoUpdate = false; terrainGroup.add(c.mesh);
      chunks.push(c);
    }
    return terrainGroup;
  }

  /* ---------- 5b. terrain chunks with three levels of detail ----------
     The map is cut into T_N x T_N square chunks (~62 m). Each chunk can be drawn at 1 m, 2 m or 4 m cells:
       level 0 (1 m)  near the camera: shore lines, the stream bed and the pads stay crisp where you can see them
       level 1 (2 m)  the middle distance
       level 2 (4 m)  everything else (built for the whole map at start-up: it is tiny)
     Finer levels are built on demand, a few rows per frame (a generator run inside a small time budget), so walking never
     hitches, and level-0 buffers of chunks left far behind are freed again. Coarse levels use the LOWEST height near each
     vertex, so distant ground can never rise above a road, a floor or the water it is supposed to sit under; each chunk
     has a short skirt hanging from its edge, which hides the step between neighbours of different levels.
     Chunks are separate meshes, so three.js frustum-culls the ones behind you for free. */
  const T_N = Math.max(4, Math.round(SIZE / 100)), T_CH = SIZE / T_N;
  const T_CELLS = [Math.round(T_CH), Math.round(T_CH / 2), Math.round(T_CH / 4)];
  const chunks = [];
  let terrainMat = null, terrainGroup = null, terrainNear = 70, tJob = null, tAcc = 1, tBuilt = 0;

  function* chunkGen(c, lod) {
    const n = T_CELLS[lod], cs = T_CH / n, W = n + 3, H = new Float32Array(W * W), coarse = lod > 0, hc = cs / 2;
    for (let j = 0; j < W; j++) {
      const z = c.z0 + (j - 1) * cs;
      for (let i = 0; i < W; i++) H[j * W + i] = flatH(c.x0 + (i - 1) * cs, z);
      if ((j & 7) === 7) yield;
    }
    const nv = (n + 1) * (n + 1), ns = 8 * (n + 1), pos = new Float32Array((nv + ns) * 3), nor = new Float32Array((nv + ns) * 3), uv = new Float32Array((nv + ns) * 2), sh = new Float32Array((nv + ns) * 2), wd = new Float32Array((nv + ns) * 3);
    const mx = (c.x0 + c.x1) / 2, mz = (c.z0 + c.z1) / 2, nearStream = streamNearest(mx, mz).d < T_CH * 0.72 + 10;
    let ymin = 1e9, ymax = -1e9;
    for (let j = 0; j <= n; j++) {
      const z = c.z0 + j * cs;
      for (let i = 0; i <= n; i++) {
        const x = c.x0 + i * cs, k = j * (n + 1) + i, hi = (j + 1) * W + i + 1, h = H[hi];
        let y = h;
        if (coarse) for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) { if (a || b) { const v = flatH(x + a * hc, z + b * hc); if (v < y) y = v; } }
        pos[k * 3] = x; pos[k * 3 + 1] = y; pos[k * 3 + 2] = z; if (y < ymin) ymin = y; if (y > ymax) ymax = y;
        const nx = (H[hi - 1] - H[hi + 1]) / (2 * cs), nz = (H[hi - W] - H[hi + W]) / (2 * cs), nl = 1 / Math.sqrt(nx * nx + 1 + nz * nz);
        nor[k * 3] = nx * nl; nor[k * 3 + 1] = nl; nor[k * 3 + 2] = nz * nl;
        uv[k * 2] = (x + HALF) / SIZE; uv[k * 2 + 1] = 1 - (z + HALF) / SIZE;
        /* shore attribute: x = how sandy/pebbly (near and under water), y = how far under water (0 dry .. 1 deep) */
        let rel = 9, lim = 0.6;
        if (lakeQ(x, z) < 1.4) rel = h - WL;
        if (nearStream) { const sn = streamNearest(x, z); if (sn.d < 9) { const r = h - waterY(sn.L); if (r < rel) { rel = r; lim = 0.5; } } }
        sh[k * 2] = 1 - smooth(0.04, lim, rel); sh[k * 2 + 1] = 1 - smooth(-0.9, 0.0, rel);
        const sea = seaD(x, z);
        if (sea > -BEACH_W - 8) { sh[k * 2] = Math.max(sh[k * 2], smooth(-BEACH_W - 3, -BEACH_W + 5, sea)); sh[k * 2 + 1] = Math.max(sh[k * 2 + 1], smooth(-3, 1.5, sea)); }
        const wp = wildPaint(x, z); wd[k * 3 + 2] = wp.dead;
      }
      if ((j & 7) === 7) yield;
    }
    const idx = new Uint16Array(n * n * 6 + 8 * n * 6); let q = 0;
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
      const a = j * (n + 1) + i, b = a + 1, d = a + n + 1, e = d + 1;
      idx[q++] = a; idx[q++] = d; idx[q++] = b; idx[q++] = b; idx[q++] = d; idx[q++] = e;
    }
    /* skirts: each edge is repeated and dropped straight down */
    const drop = ymax - ymin > 14 ? 9 : lod === 0 ? 1.2 : 2.5;          // steep chunks need longer skirts
    let v = nv;
    const edge = (at, flip) => {
      const base = v;
      for (let s = 0; s <= n; s++) {
        const k = at(s);
        for (let t = 0; t < 2; t++, v++) {
          pos[v * 3] = pos[k * 3]; pos[v * 3 + 1] = pos[k * 3 + 1] - t * drop; pos[v * 3 + 2] = pos[k * 3 + 2];
          nor[v * 3] = nor[k * 3]; nor[v * 3 + 1] = nor[k * 3 + 1]; nor[v * 3 + 2] = nor[k * 3 + 2];
          uv[v * 2] = uv[k * 2]; uv[v * 2 + 1] = uv[k * 2 + 1]; sh[v * 2] = sh[k * 2]; sh[v * 2 + 1] = sh[k * 2 + 1]; wd[v * 3] = wd[k * 3]; wd[v * 3 + 1] = wd[k * 3 + 1]; wd[v * 3 + 2] = wd[k * 3 + 2];
        }
      }
      for (let s = 0; s < n; s++) {
        const t0 = base + s * 2, b0 = t0 + 1, t1 = t0 + 2, b1 = t0 + 3;
        if (flip) { idx[q++] = t0; idx[q++] = b0; idx[q++] = t1; idx[q++] = t1; idx[q++] = b0; idx[q++] = b1; }
        else { idx[q++] = t0; idx[q++] = t1; idx[q++] = b0; idx[q++] = t1; idx[q++] = b1; idx[q++] = b0; }
      }
    };
    edge(s => s, false); edge(s => n * (n + 1) + s, true); edge(s => s * (n + 1), true); edge(s => s * (n + 1) + n, false);
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 3));
    g.setAttribute('uv', new THREE.BufferAttribute(uv, 2)); g.setAttribute('aShore', new THREE.BufferAttribute(sh, 2)); g.setAttribute('aWild', new THREE.BufferAttribute(wd, 3));
    g.setIndex(new THREE.BufferAttribute(idx, 1));
    const cy = (ymin + ymax) / 2 - drop / 2, ry = (ymax - ymin) / 2 + drop;
    g.boundingSphere = new THREE.Sphere(new THREE.Vector3(mx, cy, mz), Math.hypot(T_CH * 0.7072, ry));
    c.geo[lod] = g; tBuilt++;
  }
  const chunkDist = (c, x, z) => Math.hypot(Math.max(c.x0 - x, 0, x - c.x1), Math.max(c.z0 - z, 0, z - c.z1));
  const showBest = c => { let l = c.want; while (l < 2 && !c.geo[l]) l++; if (c.mesh.geometry !== c.geo[l]) c.mesh.geometry = c.geo[l]; c.lod = l; };
  function terrainPlan(cam) {
    let best = null, bd = 1e9;
    for (const c of chunks) {
      const d = c.d = chunkDist(c, cam.x, cam.z);
      c.want = d < terrainNear ? 0 : d < terrainNear * 2.6 + 20 ? 1 : 2;
      if (c.geo[0] && d > terrainNear * 3 + T_CH && c.mesh.geometry !== c.geo[0]) { c.geo[0].dispose(); c.geo[0] = null; }   // free fine ground left far behind
      showBest(c);
      if (c.lod !== c.want && d < bd && !(tJob && tJob.c === c)) { bd = d; best = c; }
    }
    return best;
  }
  /* per frame: re-plan a few times a second, and spend at most `ms` building the nearest missing chunk level */
  function terrainUpdate(cam, dt, ms = 3) {
    tAcc += dt;
    if (tAcc >= 0.25) { tAcc = 0; const next = terrainPlan(cam); if (!tJob && next) tJob = { c: next, lod: next.want, gen: null }; }
    if (tJob) {
      if (!tJob.gen) tJob.gen = chunkGen(tJob.c, tJob.lod);
      const t0 = performance.now(); let done = false;
      do { done = tJob.gen.next().done; } while (!done && performance.now() - t0 < ms);
      if (done) { showBest(tJob.c); tJob = null; tAcc = 1; }
    }
  }
  /* loading screen: build everything the first view needs before the first frame (a generator, so the loader can slice it) */
  function* terrainWarm(cam) {
    for (let guard = 0; guard < 200; guard++) {
      const next = terrainPlan(cam); if (!next) return;
      const g = chunkGen(next, next.want); while (!g.next().done) yield;
      showBest(next);
    }
  }
  function setTerrainDetail(near) { terrainNear = near; tAcc = 1; }
  const terrainStats = () => ({ chunks: chunks.length, built: tBuilt, lod: [0, 1, 2].map(l => chunks.filter(c => c.lod === l).length), tris: chunks.reduce((s, c) => s + c.mesh.geometry.index.count / 3, 0) });

  /* ---------- 6. grass: InstancedMesh tufts that wrap around the camera ---------- */
  /* Every instance stores a fixed random spot in the unit square. The vertex shader tiles that
     square across the world and snaps each tuft to the copy nearest the camera, so a small
     fixed budget of instances covers the whole 500 m field wherever you walk. Positions are
     world-stable (no popping), edges fade by shrinking, and nothing draws outside the terrain.
     Tufts also shrink to nothing on the house footprint + path (houseClear) and sway with the wind. */
  const GRASS_HEIGHT = 0.5;           // trim: 1 = the original tall meadow
  const MAX_PER_TYPE = 30000;          // the High tier; quality.js decides how many are drawn

  function tuftGeometry(w, h) {
    const pos = [], uv = [], nor = [], idx = [];
    for (let k = 0; k < 3; k++) {
      const a = k * Math.PI / 3, c = Math.cos(a) * w / 2, s = Math.sin(a) * w / 2, o = pos.length / 3;
      pos.push(-c, 0, -s,  c, 0, s,  c, h, s,  -c, h, -s);
      uv.push(0, 0,  1, 0,  1, 1,  0, 1);
      nor.push(0, 1, 0,  0, 1, 0,  0, 1, 0,  0, 1, 0);
      idx.push(o, o + 1, o + 2,  o, o + 2, o + 3);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
    g.setIndex(idx);
    return g;
  }

  function grassMaterial(map, alphaMap) {
    const mat = new THREE.MeshStandardMaterial({ map, alphaMap, side: THREE.DoubleSide, alphaTest: 0.42, roughness: 0.85, metalness: 0 });
    mat.onBeforeCompile = (shader) => {
      Object.keys(SKYU).forEach(k => { shader.uniforms[k] = SKYU[k]; });
      shader.vertexShader = shader.vertexShader
        .replace('#include <common>', `#include <common>
          uniform float uTime; uniform float uPeriod; uniform float uHalf;
          varying vec3 vWPos; varying vec3 vTint;
          ${GLSL_TERRAIN}
          ${GLSL_NOISE}
          ${GLSL_WIND}`)
        /* grass is lit as if every blade faced up, so both sides of each quad shade the same */
        .replace('#include <beginnormal_vertex>', 'vec3 objectNormal = vec3(0.0, 1.0, 0.0);')
        .replace('#include <project_vertex>', `
          vec3 ib = instanceMatrix[3].xyz;                       // x,z = spot in unit square, y = random seed
          vec2 base = ib.xz * uPeriod;
          vec2 rel = mod(base - cameraPosition.xz + 0.5*uPeriod, uPeriod) - 0.5*uPeriod;
          vec2 wp = cameraPosition.xz + rel;                     // nearest world copy of this tuft
          float fade = 1.0 - smoothstep(0.31*uPeriod, 0.49*uPeriod, length(rel));
          fade *= 1.0 - smoothstep(uHalf - 6.0, uHalf - 0.5, max(abs(wp.x), abs(wp.y)));
          fade *= houseClear(wp);                                // keep the house and its path clear
          fade *= roadClear(wp);                                 // no tufts on the roads or the coffee shop site
          vec2 sf_ = streamField(wp);                            // (distance to the stream, arc length): drives the park's height + lawn mask
          fade *= parkGrass(wp, sf_.x);                          // no grass in the lake / stream / on stone paths, a mown lawn in the park
          mat3 im = mat3(instanceMatrix);
          vec3 local = im * transformed * fade;
          float th = length(im[1]) * ${GRASS_HEIGHT.toFixed(2)};   // tuft height scale (short grass sways less)
          float hk = uv.y*uv.y;
          local.xz += windBend(wp, ib.y, hk, th);
          vec3 world = vec3(wp.x, parkHeightS(padH(wp), wp, sf_) - 0.03, wp.y) + local;
          vWPos = world;
          vTint = macroTint(wp) * (0.82 + 0.36*ib.y);
          vec4 mvPosition = viewMatrix * vec4(world, 1.0);
          gl_Position = projectionMatrix * mvPosition;`)
        /* shadow lookups need the real (wrapped + swayed) world position, not the instance-local one */
        .replace('#include <worldpos_vertex>', 'vec4 worldPosition = vec4(world, 1.0);');
      shader.fragmentShader = shader.fragmentShader
        .replace('#include <common>', `#include <common>
          varying vec3 vWPos; varying vec3 vTint; uniform vec3 uSunLight;
          ${GLSL_SKY}`)
        .replace('#include <map_fragment>', `#include <map_fragment>
          diffuseColor.rgb *= vTint * (0.55 + 0.45*smoothstep(0.0, 0.6, vUv.y));   // darker at the roots`)
        .replace('#include <normal_fragment_begin>', `#include <normal_fragment_begin>
          vec3 sunV_ = normalize((viewMatrix * vec4(uSunDir, 0.0)).xyz);
          normal = normalize(mix(normalize(vNormal), sunV_, 0.45*smoothstep(-0.05, 0.2, uSunDir.y)));   // blades catch low sun; also undoes the back-face flip`)
        .replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
          reflectedLight.directSpecular *= 0.2;`)
        .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
          {   /* light shining through the blades when you look toward the sun */
            float bl = pow(max(dot(normalize(vWPos - cameraPosition), uSunDir), 0.0), 5.0);
            totalEmissiveRadiance += diffuseColor.rgb * uSunLight * 0.22 * bl * smoothstep(-0.02, 0.15, uSunDir.y);
          }`)
        .replace('#include <fog_fragment>', GLSL_FOG);
    };
    return mat;
  }

  const grassMeshes = [];
  function buildGrass(tex) {
    const rng = mulberry32(20261008);
    const types = [
      { map: tex.tuft1, alpha: tex.a1, h: 0.62 },
      { map: tex.tuft2, alpha: tex.a2, h: 0.58 },
      { map: tex.tuft3, alpha: tex.a3, h: 0.72 }
    ];
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), up = new THREE.Vector3(0, 1, 0);
    const pos = new THREE.Vector3(), scl = new THREE.Vector3();
    types.forEach(t => {
      t.map.encoding = THREE.sRGBEncoding;
      t.map.anisotropy = Math.min(4, maxAniso);
      const img = t.map.image;
      const geo = tuftGeometry(t.h * img.width / img.height, t.h * GRASS_HEIGHT);
      const mesh = new THREE.InstancedMesh(geo, grassMaterial(t.map, t.alpha), MAX_PER_TYPE);
      for (let i = 0; i < MAX_PER_TYPE; i++) {
        pos.set(rng(), rng(), rng());
        q.setFromAxisAngle(up, rng() * TAU);
        const s = 0.7 + rng() * 0.75;
        scl.set(s, s * (0.85 + rng() * 0.4), s);
        m4.compose(pos, q, scl);
        mesh.setMatrixAt(i, m4);
      }
      mesh.instanceMatrix.setUsage(THREE.StaticDrawUsage);
      mesh.frustumCulled = false;          // the shader moves the instances, so the CPU bounds are meaningless
      mesh.receiveShadow = true;           // the house's shadow falls on the tufts too
      scene.add(mesh);
      grassMeshes.push(mesh);
    });
  }

  /* c = { grass (tufts per type), grassPeriod (m), grassQuads (2 or 3 crossed quads per tuft) } from quality.js */
  function setGrass(c) {
    grassMeshes.forEach(m => { m.count = Math.min(MAX_PER_TYPE, c.grass); m.geometry.setDrawRange(0, (c.grassQuads || 3) * 6); });
    SKYU.uPeriod.value = c.grassPeriod;
  }

  /* ---------- 7. time of day ---------- */
  const sunDir = new THREE.Vector3(), moonDir = new THREE.Vector3();
  const tmpA = new THREE.Vector3(), tmpB = new THREE.Vector3(), tmpC = new THREE.Vector3();
  const NIGHT_AMBIENT = new THREE.Color(0.38, 0.48, 0.68).convertSRGBToLinear();
  const NIGHT_GROUND = new THREE.Color(0.14, 0.18, 0.22);
  const MOON_LIGHT = new THREE.Color(0.55, 0.68, 1.0);

  /* palette keyed on sun elevation in degrees (display-space colours) */
  const KEYS = [
    { e: -20, zen: [.004, .008, .030], hor: [.018, .035, .085], glow: [.20, .30, .60], gA: 0.00, disk: [1, .30, .12], cl: [.03, .04, .08], cs: [.010, .015, .030], fog: .0046, exp: 1.15, sun: [1, .40, .20], sunI: 0.0, hemi: 0.0, star: 1.00 },
    { e: -13, zen: [.015, .025, .075], hor: [.060, .075, .180], glow: [.40, .28, .55], gA: 0.05, disk: [1, .30, .12], cl: [.06, .06, .12], cs: [.020, .025, .050], fog: .0048, exp: 1.2, sun: [1, .40, .20], sunI: 0.0, hemi: 0.25, star: 0.85 },
    { e: -9,  zen: [.030, .045, .130], hor: [.140, .130, .270], glow: [.55, .30, .55], gA: 0.15, disk: [1, .30, .12], cl: [.16, .13, .24], cs: [.050, .050, .100], fog: .0050, exp: 1.22, sun: [1, .40, .20], sunI: 0.0, hemi: 0.6, star: 0.45 },
    { e: -4.5,zen: [.070, .090, .240], hor: [.520, .260, .400], glow: [.95, .35, .35], gA: 0.50, disk: [1, .32, .14], cl: [.58, .32, .42], cs: [.200, .150, .260], fog: .0055, exp: 1.15, sun: [1, .40, .20], sunI: 0.0, hemi: 1.0, star: 0.00 },
    { e: -1,  zen: [.110, .150, .380], hor: [.950, .400, .240], glow: [1.0, .38, .18], gA: 0.95, disk: [1, .36, .15], cl: [.98, .46, .40], cs: [.420, .260, .350], fog: .0060, exp: 1.05, sun: [1, .42, .20], sunI: 0.2, hemi: 0.55, star: 0.00 },
    { e: 2,   zen: [.150, .260, .560], hor: [1.00, .600, .330], glow: [1.0, .50, .22], gA: 1.10, disk: [1, .56, .26], cl: [1.0, .62, .42], cs: [.560, .360, .400], fog: .0058, exp: 1.00, sun: [1, .56, .28], sunI: 1.7, hemi: 0.78, star: 0.00 },
    { e: 6,   zen: [.170, .340, .680], hor: [.930, .770, .620], glow: [1.0, .72, .42], gA: 0.80, disk: [1, .80, .52], cl: [1.0, .84, .68], cs: [.600, .560, .640], fog: .0048, exp: 0.97, sun: [1, .74, .48], sunI: 2.6, hemi: 0.88, star: 0.00 },
    { e: 15,  zen: [.090, .340, .760], hor: [.660, .790, .930], glow: [1.0, .90, .65], gA: 0.45, disk: [1, .95, .80], cl: [1.0, .98, .92], cs: [.560, .660, .830], fog: .0040, exp: 0.95, sun: [1, .90, .74], sunI: 3.00, hemi: 0.95, star: 0.00 },
    { e: 40,  zen: [.030, .310, .700], hor: [.500, .740, .920], glow: [1.0, .97, .85], gA: 0.25, disk: [1, .98, .90], cl: [1.0, 1.0, 1.0], cs: [.540, .650, .830], fog: .0036, exp: 0.93, sun: [1, .96, .88], sunI: 3.40, hemi: 1.10, star: 0.00 }
  ];
  const mixv = (a, b, f) => Array.isArray(a) ? a.map((v, i) => v + (b[i] - v) * f) : a + (b - a) * f;
  function sampleKeys(e) {
    let i = 0;
    while (i < KEYS.length - 2 && e > KEYS[i + 1].e) i++;
    const a = KEYS[i], b = KEYS[i + 1];
    let f = clamp((e - a.e) / (b.e - a.e), 0, 1); f = f * f * (3 - 2 * f);
    const out = {};
    Object.keys(a).forEach(k => { if (k !== 'e') out[k] = mixv(a[k], b[k], f); });
    return out;
  }

  function phaseName(t, e) {
    const pm = t >= 12;
    if (e > 14) return 'Daylight';
    if (e > 4) return pm ? 'Late afternoon' : 'Morning';
    if (e > -1.5) return pm ? (e > 1.5 ? 'Golden hour' : 'Sunset') : (e > 1.5 ? 'Early light' : 'Sunrise');
    if (e > -12) return pm ? 'Dusk' : 'Dawn';
    return 'Night';
  }

  /* ---------- weather + season, pushed in by main.js (from skyweather.js and the calendar) ---------- */
  const wx = { cover: 0.4, gloom: 0, rain: 0, wet: 0, haze: 0, flash: 0, green: 0.15 };
  let skyNow = null, curT = 16.5, curDay = AS.dayNumber(2026, 10, 8);
  const luma3 = a => 0.30 * a[0] + 0.59 * a[1] + 0.11 * a[2];
  const toGrey = (a, mul, amt) => { const l = luma3(a) * mul; return [a[0] + (l - a[0]) * amt, a[1] + (l - a[1]) * amt, a[2] + (l - a[2]) * amt]; };
  const DUST = [0.80, 0.68, 0.52];

  /* t = civil hours since midnight in Lusaka, day = whole days since 2000-01-01 (astro.js dayNumber). Works out where everything in the sky is. */
  function applyTime(t, day = curDay) {
    curT = t; curDay = day;
    skyNow = state.sky = AS.skyAt(day, t);
    sunDir.fromArray(skyNow.sun.w); moonDir.fromArray(skyNow.moon.w);
    const c = skyNow.cel;                                     // J2000 -> world; the Milky Way shader wants the inverse (the transpose)
    SKYU.uCelInv.value.set(c[0], c[3], c[6], c[1], c[4], c[7], c[2], c[5], c[8]);
    relight();
  }
  /* weather = { cover, gloom, rain, wet, haze, flash, green }: re-lights the world when anything moved enough to see */
  function applyWeather(w) {
    let moved = false;
    for (const k in wx) if (w[k] !== undefined && Math.abs(w[k] - wx[k]) > (k === 'flash' ? 0.004 : 0.003)) { wx[k] = w[k]; moved = true; }
    if (moved) relight();
    return moved;
  }

  function relight() {
    const sky = skyNow; if (!sky) return;
    const elevDeg = state.elevDeg = sky.sun.alt, g = wx.gloom, hz = wx.haze;
    state.moonElev = moonDir.y; state.moonIllum = sky.moon.illum; state.day = curDay;
    const k = sampleKeys(elevDeg);

    /* palette, then the weather's say: grey and dim under heavy cloud, dusty and tan at the end of the dry season */
    const zen = toGrey(k.zen, 0.80, g * 0.75);
    let hor = toGrey(k.hor, 0.85, g * 0.65);
    const dust = hz * 0.34 * (1 - g) * smooth(-3, 9, elevDeg);
    if (dust > 0.001) { const l = luma3(hor) * 1.05 + 0.03; hor = [hor[0] + (DUST[0] * l - hor[0]) * dust, hor[1] + (DUST[1] * l - hor[1]) * dust, hor[2] + (DUST[2] * l - hor[2]) * dust]; }
    SKYU.uSunDir.value.copy(sunDir);
    SKYU.uMoonDir.value.copy(moonDir);
    SKYU.uZenith.value.setRGB(zen[0], zen[1], zen[2]);
    SKYU.uHorizon.value.setRGB(hor[0], hor[1], hor[2]);
    SKYU.uGlowCol.value.setRGB(k.glow[0], k.glow[1], k.glow[2]);
    SKYU.uGlowAmt.value = k.gA * (1 - 0.8 * g);
    SKYU.uFog.value = k.fog * (1 + 1.1 * wx.rain + 0.5 * hz + 0.3 * g);

    /* moon: real position and phase. The disc is also faintly visible by day; the halo, the light and the star-wash belong to the night. */
    const illum = sky.moon.illum, moonUp = smooth(-0.02, 0.2, moonDir.y);
    const moonNight = moonUp * (1 - smooth(-6, 4, elevDeg));
    const moonVis = Math.max(moonNight, moonUp * smooth(-3, 8, elevDeg) * 0.55 * (0.35 + 0.65 * illum));
    SKYU.uMoonGlow.value.setRGB(0.20, 0.27, 0.45).multiplyScalar(moonNight * (0.12 + 0.88 * Math.pow(illum, 0.8)));
    SKYU.uMoonWash.value = moonNight * illum * smooth(0.02, 0.45, moonDir.y);
    SKYU.uStarVis.value = k.star;
    SKYU.uStarLimit.value = clamp(-1.5 + 8.2 * Math.pow(k.star, 0.9) - 3.8 * SKYU.uMoonWash.value, -2, 6.7);

    skyMat.uniforms.uNight.value = k.star;
    skyMat.uniforms.uMW.value = k.star * (1 - 0.8 * SKYU.uMoonWash.value) * (1 - 0.9 * smooth(0.3, 0.9, wx.cover));
    SKYU.uCloudAmt.value = Math.min(1, 0.9 - 0.5 * k.star + 0.12 * wx.cover);
    SKYU.uCover.value = wx.cover; SKYU.uWet.value = wx.wet; SKYU.uSeason.value = wx.green; SKYU.uFlash.value = wx.flash;
    skyMat.uniforms.uSunRad.value = 0.0115 * (1 + 0.55 * (1 - smooth(0, 14, elevDeg)));
    skyMat.uniforms.uMoonVis.value = moonVis;
    skyMat.uniforms.uSunDisk.value.setRGB(k.disk[0], k.disk[1], k.disk[2]);
    const cl = toGrey(k.cl, 0.86, g * 0.8), cs = toGrey(k.cs, 0.8, g * 0.8);
    skyMat.uniforms.uCloudLit.value.setRGB(cl[0] * (1 - 0.35 * g), cl[1] * (1 - 0.35 * g), cl[2] * (1 - 0.32 * g));
    skyMat.uniforms.uCloudShade.value.setRGB(cs[0] * (1 - 0.55 * g), cs[1] * (1 - 0.55 * g), cs[2] * (1 - 0.5 * g));

    /* sun light: direction is what matters; the box that casts shadows is parked on the house */
    const sunI = k.sunI * (1 - 0.9 * g);
    sunLight.position.set(HOUSE.x, 0, HOUSE.z).addScaledVector(sunDir, 200);
    sunLight.color.setRGB(k.sun[0], k.sun[1], k.sun[2]);
    sunLight.intensity = sunI;
    SKYU.uSunLight.value.setRGB(k.sun[0], k.sun[1], k.sun[2]).multiplyScalar(sunI);

    /* moon light: cool blue, brighter the fuller the moon (a new moon gives almost none, a full one lights the paths) */
    moonLight.position.copy(moonDir).multiplyScalar(200);
    moonLight.color.copy(MOON_LIGHT);
    moonLight.intensity = 0.40 * moonNight * (0.06 + 0.94 * illum) * (1 - 0.7 * g);

    /* ambient: sky-tinted by day, dark cool blue at night */
    const nt = k.star;
    const tw = 0.5 * (1 - smooth(-6, 6, elevDeg));              // twilight: the horizon glow lights the ground too
    hemi.color.setRGB(
      mixv(zen[0] * 1.2 + 0.05, hor[0], tw), mixv(zen[1] * 1.2 + 0.05, hor[1], tw), mixv(zen[2] * 1.2 + 0.05, hor[2], tw)
    ).convertSRGBToLinear().lerp(NIGHT_AMBIENT, nt);
    hemi.groundColor.setRGB(hor[0] * 0.35, hor[1] * 0.4, hor[2] * 0.22).convertSRGBToLinear().lerp(NIGHT_GROUND, nt);
    hemi.intensity = Math.max(k.hemi * (1 + 0.12 * g), 0.9 * nt) + 1.4 * wx.flash;
    renderer.toneMappingExposure = k.exp * (1 + 0.06 * g);

    /* what the lamps listen to: night, or a storm dark enough to switch them on */
    state.night = Math.max(1 - smooth(-4, 6, elevDeg), 0.55 * g * smooth(-2, 8, elevDeg));
  }

  /* per-frame: clock uniforms + keep the sky dome centred on the camera */
  function update(elapsed, cameraPos, dt = 0.016) {
    if (chunks.length) terrainUpdate(cameraPos, dt);
    SKYU.uTime.value = elapsed;
    SKYU.uWindStrength.value = wind.strength;
    sky.position.copy(cameraPos);
  }

  /* Direction (unit) from the world toward the sun at hour t on the current game day, for other modules (e.g. facing the sunset). */
  function sunDirAt(t, out) { const w = AS.skyAt(curDay, t).sun.w; return out.set(w[0], w[1], w[2]); }

  return {
    sky, skyMat, state,
    buildTerrain, buildGrass, setGrass, setTerrainDetail, terrainWarm, terrainStats,
    applyTime, applyWeather, update, phaseName, sunDirAt, weatherNow: wx, skyNow: () => skyNow
  };
}
