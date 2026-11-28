/* ==========================================================================
   waterfx.js — the shared "real water" kit. Lake, river, sea (water.js), the villa pool (pool.js), the hotel pool,
   jacuzzis and every fountain all shade with the same code, so they react to the same sky, sun, wind and splashes.

     textures   built once in code: a tiling wave-slope map and a tiling caustic / foam map (no downloads)
     surface    Fresnel reflection of the real sky AND clouds, sun / moon glitter, see-through body that gets
                denser with the length of water you look through. Premultiplied alpha, so reflections stay
                bright even where the water itself is clear.
     extras     flat pool surfaces, tiled basins with caustics, ballistic fountain jets
   ========================================================================== */
/* global THREE */
import { SKYU, GLSL_SKY, GLSL_FOG } from './environment.js';

export const RIP_N = 12;
const TEX = 256, TAU = Math.PI * 2;

function dataTex(fill) {
  const data = new Uint8Array(TEX * TEX * 4);
  fill(data);
  const t = new THREE.DataTexture(data, TEX, TEX, THREE.RGBAFormat);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearMipmapLinearFilter;
  t.generateMipmaps = true; t.anisotropy = 4; t.needsUpdate = true;
  return t;
}
let seed = 20261129;
const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);

/* wave map: R,G = surface slope (0.5 = flat), B = height. Whole-number wave vectors make it tile perfectly. */
function waveTex() {
  const waves = [];
  while (waves.length < 46) {
    const kx = Math.round((rnd() * 2 - 1) * 14), kz = Math.round((rnd() * 2 - 1) * 14), k = Math.hypot(kx, kz);
    if (k >= 2) waves.push({ kx, kz, ph: rnd() * TAU, a: 1 / Math.pow(k, 1.55) });
  }
  const H = new Float32Array(TEX * TEX);
  for (let y = 0; y < TEX; y++) for (let x = 0; x < TEX; x++) {
    let h = 0;
    for (const w of waves) { const s = Math.sin(TAU * (w.kx * x + w.kz * y) / TEX + w.ph); h += w.a * (1 - 2 * Math.pow(0.5 - 0.5 * s, 0.75)); }   // sharper crests, flatter troughs
    H[y * TEX + x] = h;
  }
  const at = (x, y) => H[((y + TEX) % TEX) * TEX + (x + TEX) % TEX];
  let mS = 1e-6, mH = 1e-6;
  for (let y = 0; y < TEX; y++) for (let x = 0; x < TEX; x++) { mS = Math.max(mS, Math.abs(at(x + 1, y) - at(x - 1, y)), Math.abs(at(x, y + 1) - at(x, y - 1))); mH = Math.max(mH, Math.abs(at(x, y))); }
  return dataTex(d => {
    for (let y = 0; y < TEX; y++) for (let x = 0; x < TEX; x++) {
      const o = (y * TEX + x) * 4;
      d[o] = 127.5 + 127 * (at(x + 1, y) - at(x - 1, y)) / mS; d[o + 1] = 127.5 + 127 * (at(x, y + 1) - at(x, y - 1)) / mS;
      d[o + 2] = 127.5 + 127 * at(x, y) / mH; d[o + 3] = 255;
    }
  });
}

/* cell map: R = thin bright caustic lines, G = lacy foam, B = soft blotches */
function cellTex() {
  const N = 7, pts = [];
  for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) pts.push([(i + 0.1 + 0.8 * rnd()) / N, (j + 0.1 + 0.8 * rnd()) / N]);
  const near = (u, v) => {
    let a = 9, b = 9; const ci = Math.floor(u * N), cj = Math.floor(v * N);
    for (let dj = -2; dj <= 2; dj++) for (let di = -2; di <= 2; di++) {
      const i = ci + di, j = cj + dj, p = pts[((j + N) % N) * N + (i + N) % N], x = p[0] + Math.floor(i / N) - u, y = p[1] + Math.floor(j / N) - v, d = Math.hypot(x, y) * N;
      if (d < a) { b = a; a = d; } else if (d < b) b = d;
    }
    return [a, b];
  };
  return dataTex(d => {
    for (let y = 0; y < TEX; y++) for (let x = 0; x < TEX; x++) {
      const u = x / TEX, v = y / TEX, wu = u + 0.025 * Math.sin(TAU * (3 * v + u)), wv = v + 0.025 * Math.sin(TAU * (2 * u - 3 * v));
      const [a, b] = near((wu + 1) % 1, (wv + 1) % 1), [c, e] = near((wv * 2 + 0.37) % 1, (wu * 2 + 0.11) % 1), o = (y * TEX + x) * 4;
      const line = Math.pow(Math.max(0, 1 - (b - a) * 1.9), 3), lace = Math.max(0, 1 - (e - c) * 2.2);
      d[o] = 255 * line; d[o + 1] = 255 * Math.min(1, lace * 0.8 + Math.max(0, 1 - (b - a) * 3) * 0.5); d[o + 2] = 255 * Math.min(1, a); d[o + 3] = 255;
    }
  });
}

/* one set of live uniforms for all water; water.js update() drives uTime / uAmb / uWindS */
export const FX = {
  uTime: { value: 0 }, uAmb: { value: 0.5 }, uWindS: { value: 1 }, uNightW: { value: 0 },
  uRip: { value: Array.from({ length: RIP_N }, () => new THREE.Vector4(0, 0, -100, 0)) },
  uWaveTex: { value: waveTex() }, uCellTex: { value: cellTex() }
};
/* sky + water uniforms together (call after createEnvironment, so the cloud colours exist) */
export function waterUniforms(extra = {}) {
  return Object.assign({}, SKYU, { uSunLight: SKYU.uSunLight }, FX, extra);
}

/* shared fragment code; the including shader must declare `varying vec3 vWPos` first */
export const GLSL_WATER = `
uniform float uTime; uniform float uAmb; uniform float uWindS; uniform vec4 uRip[${RIP_N}]; uniform vec3 uSunLight; uniform float uNightW;
uniform sampler2D uWaveTex; uniform sampler2D uCellTex;
uniform sampler2D uCloudTex; uniform float uCover; uniform float uCloudAmt; uniform vec3 uCloudLit; uniform vec3 uCloudShade;
${GLSL_SKY}
vec2 waveSlope(vec2 uv){ return texture2D(uWaveTex, uv).rg * 2.0 - 1.0; }
/* three drifting layers of different sizes, so the pattern never visibly repeats. p in metres */
vec2 windSlope(vec2 p, float t){
  vec2 g = waveSlope(p*0.071 + t*vec2(0.017, 0.009)) * 0.9;
  g += waveSlope(mat2(0.80, 0.60, -0.60, 0.80)*p*0.193 + t*vec2(-0.031, 0.024)) * 0.7;
  g += waveSlope(mat2(0.28, -0.96, 0.96, 0.28)*p*0.527 + t*vec2(0.062, -0.055)) * 0.45;
  return g;
}
float causticAt(vec2 p, float t){
  float a = texture2D(uCellTex, p*0.23 + t*vec2(0.021, 0.013)).r;
  float b = texture2D(uCellTex, mat2(0.6, 0.8, -0.8, 0.6)*p*0.31 - t*vec2(0.017, 0.025)).r;
  return min(a, b)*1.6 + a*b;
}
/* expanding rings from footsteps / splashes: the surface slope (xz) they add */
vec2 ripples(vec2 p){
  vec2 g = vec2(0.0);
  for (int i = 0; i < ${RIP_N}; i++) {
    vec4 r = uRip[i];
    float age = uTime - r.z;
    if (r.w > 0.0 && age > 0.0 && age < 4.5) {
      vec2 d = p - r.xy; float dist = length(d) + 1e-4;
      float R = age * 1.6 + 0.12;
      float x = dist - R;
      float env = exp(-x*x*9.0) * exp(-age*0.85) * r.w;
      float k = 15.0;
      g += (d / dist) * cos(k*x) * k * env * 0.035;
      g += (d / dist) * sin(k*0.55*(dist - R*0.6)) * exp(-age*1.4) * exp(-dist*0.9) * r.w * 0.06;
    }
  }
  return g;
}
/* what the surface mirrors: sky gradient plus the same drifting clouds the sky dome draws */
vec3 skyMirror(vec3 d){
  vec3 col = skyBase(d);
  float ch = max(d.y, 0.0);
  vec4 ct = texture2D(uCloudTex, d.xz/(ch + 0.22)*0.42 + vec2(uTime*0.004, uTime*0.0016));
  float ca = clamp(ct.g + (uCover - 0.4)*2.2, 0.0, 1.0) * smoothstep(0.0, 0.22, ch) * uCloudAmt;
  return mix(col, mix(uCloudShade, uCloudLit, clamp(ct.r*1.15, 0.0, 1.0)), ca);
}
/* N normal, V view direction (eye -> surface), body = water colour, a = how much it hides what is below,
   foam 0..1, bank = colour mirrored near the horizon, bankAmt = how much. Returns PREMULTIPLIED rgba. */
vec4 waterSurface(vec3 N, vec3 V, vec3 body, float a, float foam, vec3 bank, float bankAmt){
  float cosT = clamp(dot(N, -V), 0.0, 1.0);
  float F = 0.02 + 0.98 * pow(1.0 - cosT, 5.0);
  F = clamp(F * 1.15, 0.025, 0.95);
  vec3 R = reflect(V, N); R.y = abs(R.y);
  vec3 refl = skyMirror(normalize(vec3(R.x, max(R.y, 0.015), R.z)));
  refl = mix(refl, bank, bankAmt * (1.0 - smoothstep(0.03, 0.16, R.y)));
  float al = a * (1.0 - F) + F;
  vec3 col = body * a * (1.0 - F) + refl * F;
  float sunUp = smoothstep(-0.02, 0.1, uSunDir.y);
  float sd = max(dot(R, uSunDir), 0.0);
  col += uSunLight * sunUp * (pow(sd, 900.0)*5.0 + pow(sd, 180.0)*0.55 + pow(sd, 22.0)*0.035);
  col += uMoonGlow * (pow(max(dot(R, uMoonDir), 0.0), 400.0)*26.0 + pow(max(dot(R, uMoonDir), 0.0), 40.0)*0.8);
  float f = clamp(foam, 0.0, 1.0);
  vec3 fc = vec3(0.93, 0.97, 1.0) * clamp(0.12 + 1.15*uAmb, 0.1, 1.0) + uSunLight * 0.04;
  col = col*(1.0 - f) + fc*f;
  al = al*(1.0 - f) + f;
  return vec4(col, al);
}`;
/* fog for premultiplied colour */
export const GLSL_FOG_PM = `
vec3 wv_ = vWPos - cameraPosition; float dist_ = length(wv_);
float ff_ = 1.0 - exp(-uFog*uFog*dist_*dist_);
gl_FragColor.rgb = mix(gl_FragColor.rgb, fogSky(wv_/dist_)*gl_FragColor.a, ff_);`;

export function waterMaterial({ vertexShader, fragmentShader, uniforms = {} }) {
  return new THREE.ShaderMaterial({
    uniforms: waterUniforms(uniforms), vertexShader, fragmentShader, transparent: true, depthWrite: false, side: THREE.DoubleSide, fog: false,
    blending: THREE.CustomBlending, blendEquation: THREE.AddEquation, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor
  });
}
export const WORLD_VS = `varying vec3 vWPos; void main(){ vec4 w = modelMatrix * vec4(position, 1.0); vWPos = w.xyz; gl_Position = projectionMatrix * viewMatrix * w; }`;

/* ---------- flat water for pools, jacuzzis and fountain bowls ----------
   depth      metres at the deep part;  slope: optional {x0, len} so depth grows from 0 at world x0 over len metres
   churn      extra small waves;  bubbles 0..1 jacuzzi froth;  indoor: mirrors a warm ceiling instead of the sky
   glow       THREE.Color of underwater lamps at night */
const POOL_FS = `
precision highp float; varying vec3 vWPos;
${GLSL_WATER}
uniform float uDepth; uniform vec2 uSlope; uniform float uChurn; uniform float uBubbles; uniform float uIndoor; uniform vec3 uGlow; uniform vec3 uTint;
void main(){
  vec3 wv = vWPos - cameraPosition; float dist = length(wv); vec3 V = wv / dist;
  vec2 p = vWPos.xz; float t = uTime;
  vec2 g = waveSlope(p*0.31 + t*vec2(0.041, 0.023)) * 0.055 + waveSlope(mat2(0.6, 0.8, -0.8, 0.6)*p*0.83 - t*vec2(0.052, 0.071)) * 0.038;
  g *= (1.0 + uChurn*2.2) / (1.0 + 0.015*dist);
  g += ripples(p);
  vec3 N = normalize(vec3(-g.x, 1.0, -g.y));
  float depth = uDepth;
  if (uSlope.y > 0.0) depth *= clamp((p.x - uSlope.x) / uSlope.y, 0.04, 1.0);
  float path = depth / max(abs(V.y), 0.16);                       // how much water the eye looks through
  float a = clamp(1.0 - exp(-path*0.34), 0.06, 0.82);
  float lit = mix(clamp(0.14 + 1.1*uAmb, 0.1, 1.0), 0.8, uIndoor);
  vec3 body = uTint * lit + uGlow * uNightW * 0.75;
  float foam = 0.0;
  if (uBubbles > 0.0) {
    float b1 = texture2D(uCellTex, p*0.9 + vec2(t*0.21, -t*0.17)).g, b2 = texture2D(uCellTex, p*1.7 - vec2(t*0.29, t*0.23)).g;
    float patch_ = smoothstep(0.30, 0.80, texture2D(uCellTex, p*0.37 + vec2(sin(t*0.4), t*0.09)).b);   // froth boils up in patches, over the jets
    foam = smoothstep(0.80, 1.45, b1 + b2) * patch_ * uBubbles;
    a = max(a, 0.68);
  }
  vec4 c;
  if (uIndoor > 0.5) {
    float F = 0.04 + 0.9 * pow(1.0 - clamp(dot(N, -V), 0.0, 1.0), 5.0);
    vec3 R = reflect(V, N);
    vec3 room = mix(vec3(0.42, 0.33, 0.24), vec3(0.95, 0.86, 0.68), smoothstep(0.2, 0.9, abs(R.y))) + vec3(1.0, 0.85, 0.6) * pow(max(dot(R, normalize(vec3(0.3, 0.8, 0.2))), 0.0), 120.0);
    c = vec4(body*a*(1.0 - F) + room*F, a*(1.0 - F) + F);
    c = c*(1.0 - foam) + vec4(vec3(0.92, 0.96, 1.0), 1.0)*foam;
  } else c = waterSurface(N, V, body, a, foam, vec3(0.0), 0.0);
  c.rgb += uTint * causticAt(p + g*3.0, t) * uNightW * 0.18 * dot(uGlow, vec3(0.33));
  gl_FragColor = c;
  ${GLSL_FOG_PM}
}`;
export function poolWaterMaterial({ depth = 1.2, slope = null, churn = 0, bubbles = 0, indoor = false, glow = 0x1fa8c8, tint = 0x0a7fa6 } = {}) {
  return waterMaterial({
    vertexShader: WORLD_VS, fragmentShader: POOL_FS,
    uniforms: {
      uDepth: { value: depth }, uSlope: { value: new THREE.Vector2(slope ? slope.x0 : 0, slope ? slope.len : 0) }, uChurn: { value: churn },
      uBubbles: { value: bubbles }, uIndoor: { value: indoor ? 1 : 0 }, uGlow: { value: new THREE.Color(glow) }, uTint: { value: new THREE.Color(tint) }
    }
  });
}
/* a ready-made round water surface (world or parent-local position) */
export function waterDisc(r, x, y, z, opts) {
  const g = new THREE.CircleGeometry(r, Math.max(24, Math.round(r * 14))); g.rotateX(-Math.PI / 2);
  const m = new THREE.Mesh(g, poolWaterMaterial(opts)); m.position.set(x, y, z); m.renderOrder = 3; m.name = 'water';
  return m;
}

/* ---------- tiled pool basin: mosaic, dancing sun caustics, deeper = bluer, glows at night ---------- */
const BASIN_FS = `
precision highp float; varying vec3 vWPos; varying vec3 vWN;
${GLSL_WATER}
uniform float uTop; uniform vec3 uGlow;
void main(){
  vec3 n = abs(normalize(vWN));
  vec2 uv = n.y > 0.5 ? vWPos.xz : (n.x > 0.5 ? vWPos.zy : vWPos.xy);
  vec2 c = floor(uv/0.16), f = fract(uv/0.16);
  float h = fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
  float tile = smoothstep(0.0, 0.07, f.x) * smoothstep(0.0, 0.07, f.y) * smoothstep(1.0, 0.93, f.x) * smoothstep(1.0, 0.93, f.y);
  vec3 col = mix(vec3(0.70, 0.80, 0.82), mix(vec3(0.46, 0.80, 0.87), vec3(0.24, 0.62, 0.78), h), tile);
  float depth = max(uTop - vWPos.y, 0.0);
  float sunUp = smoothstep(-0.04, 0.3, uSunDir.y);
  float day = clamp(0.14 + 1.0*uAmb, 0.1, 0.9);
  float wet = step(0.0, uTop - vWPos.y);
  float cs = causticAt(uv*2.1 + vec2(vWPos.y*0.3), uTime) * wet;
  vec3 lit = col * day * (n.y > 0.5 ? 1.0 : 0.82) + col * cs * (0.55*sunUp + 0.4*uNightW);
  lit = mix(lit, vec3(0.02, 0.38, 0.55)*day, (1.0 - exp(-depth*0.7)) * 0.55);
  lit += col * uGlow * uNightW * 0.9;
  gl_FragColor = vec4(lit, 1.0);
  ${GLSL_FOG}
}`;
export function basinMaterial({ top, glow = 0x1fa8c8 }) {
  return new THREE.ShaderMaterial({
    uniforms: waterUniforms({ uTop: { value: top }, uGlow: { value: new THREE.Color(glow) } }),
    vertexShader: `varying vec3 vWPos; varying vec3 vWN; void main(){ vec4 w = modelMatrix * vec4(position, 1.0); vWPos = w.xyz; vWN = normalize(mat3(modelMatrix) * normal); gl_Position = projectionMatrix * viewMatrix * w; }`,
    fragmentShader: BASIN_FS, fog: false
  });
}

/* ---------- fountain jets: droplets on real parabolas, all animated on the graphics chip ----------
   rings: [{ n, y, speed (up, m/s), out (m/s), from (start radius), floor (y where they land) }] */
export function fountainJets(x, z, rings) {
  const pos = [], vel = [], phase = [], life = [];
  let top = 0;
  for (const R of rings) {
    const T = (R.speed + Math.sqrt(R.speed * R.speed + 2 * 9.8 * Math.max(R.y - R.floor, 0))) / 9.8;
    top = Math.max(top, R.y + R.speed * R.speed / 19.6);
    for (let i = 0; i < R.n; i++) {
      const streams = R.streams || 12, a = (Math.floor(rnd() * streams) + (rnd() - 0.5) * 0.12) / streams * TAU, j = 0.94 + rnd() * 0.12;
      pos.push(x + Math.cos(a) * (R.from || 0), R.y, z + Math.sin(a) * (R.from || 0));
      vel.push(Math.cos(a) * R.out * j, R.speed * j, Math.sin(a) * R.out * j);
      phase.push(rnd()); life.push(T);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('aVel', new THREE.Float32BufferAttribute(vel, 3));
  g.setAttribute('aPhase', new THREE.Float32BufferAttribute(phase, 1)); g.setAttribute('aLife', new THREE.Float32BufferAttribute(life, 1));
  g.computeBoundingSphere(); g.boundingSphere.radius += top + 3;
  const mat = new THREE.ShaderMaterial({
    uniforms: waterUniforms(), transparent: true, depthWrite: false, fog: false,
    vertexShader: `attribute vec3 aVel; attribute float aPhase; attribute float aLife; uniform float uTime; varying float vA; varying vec3 vWPos;
      void main(){
        float s = fract(uTime/aLife + aPhase) * aLife;
        vec3 p = position + aVel*s; p.y -= 4.9*s*s;
        vec4 w = modelMatrix * vec4(p, 1.0); vWPos = w.xyz;
        vec4 mv = viewMatrix * w;
        gl_Position = projectionMatrix * mv;
        gl_PointSize = clamp(70.0 / max(-mv.z, 0.5), 1.5, 14.0);
        vA = 0.75 * smoothstep(0.0, 0.05, s) * (1.0 - 0.45*s/aLife);
      }`,
    fragmentShader: `precision highp float; varying vec3 vWPos; varying float vA; uniform float uAmb; uniform float uNightW;
      ${GLSL_SKY}
      void main(){
        float d = length(gl_PointCoord - 0.5);
        if (d > 0.5) discard;
        vec3 col = vec3(0.86, 0.94, 1.0) * clamp(0.2 + 1.1*uAmb, 0.15, 1.05) + vec3(0.1, 0.35, 0.45) * uNightW;
        gl_FragColor = vec4(col, vA * (1.0 - smoothstep(0.2, 0.5, d)));
        ${GLSL_FOG}
      }`
  });
  const pts = new THREE.Points(g, mat); pts.renderOrder = 4; pts.name = 'jets';
  return pts;
}
