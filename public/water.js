/* ==========================================================================
   water.js — the lake, the stream and the waterfall chute.

   One custom shader (sky reflection + Fresnel + sun/moon glints + depth colour + foam) drives all of it:
     lake    flat surface, wind-driven multi-octave ripples, depth tint from the real lake-bed shape,
             animated shoreline foam, a churning plunge pool where the stream arrives
     stream  a ribbon that follows the carved channel; its ripple texture is scrolled ALONG the stream's own
             arc length, faster where the bed is steeper, so the water visibly runs downhill; whitewater on
             the steep chute (the waterfall) and along the banks
     ripples footsteps / splashes push expanding rings into the surface (8 slots, shared by lake and stream)
   Water queries for gameplay: depthAt(x,z), surfaceY(x,z).
   ========================================================================== */
/* global THREE */
import { SKYU, GLSL_SKY, GLSL_FOG } from './environment.js';
import { LC, LAKE, WL, lakeQ, lakePoint, lakeBedY, streamNearest, waterY, STREAM, STREAM_FINE, STREAM_PTS, glslLake, SEA_Y, seaX, seaD } from './parkfield.js';
import { clamp, smooth, HOTEL, HOTEL_POOL as HP } from './config.js';
const inHotelPool = (x, z) => x > HP.x0 && x < HP.x1 && z > HP.z0 && z < HP.z1;

const RIP_N = 12;
const COMMON = `
precision highp float;
varying vec3 vWPos;
uniform float uTime; uniform float uAmb; uniform vec4 uRip[${RIP_N}]; uniform vec3 uSunLight; uniform float uWindS; uniform vec2 uWind;
float vh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123); }
float vnoise(vec2 p){
  vec2 i = floor(p), f = fract(p); f = f*f*(3.0 - 2.0*f);
  return mix(mix(vh(i), vh(i + vec2(1.0, 0.0)), f.x), mix(vh(i + vec2(0.0, 1.0)), vh(i + vec2(1.0, 1.0)), f.x), f.y);
}
${GLSL_SKY}
/* expanding rings from footsteps / splashes: returns the surface slope (xz) they add */
vec2 ripples(vec2 p){
  vec2 g = vec2(0.0);
  for (int i = 0; i < ${RIP_N}; i++) {
    vec4 r = uRip[i];
    float age = uTime - r.z;
    if (r.w > 0.0 && age > 0.0 && age < 4.5) {
      vec2 d = p - r.xy; float dist = length(d) + 1e-4;
      float R = age * 1.6 + 0.12;                      // ring front moves out at 1.6 m/s
      float x = dist - R;
      float env = exp(-x*x*9.0) * exp(-age*0.85) * r.w;
      float k = 15.0;
      g += (d / dist) * cos(k*x) * k * env * 0.035;
      g += (d / dist) * sin(k*0.55*(dist - R*0.6)) * exp(-age*1.4) * exp(-dist*0.9) * r.w * 0.06;   // calmer inner wobble
    }
  }
  return g;
}
vec3 shade(vec3 N, vec3 base, float alpha, float foam, vec3 V){
  float cosT = clamp(dot(N, -V), 0.0, 1.0);
  float F = 0.03 + 0.97 * pow(1.0 - cosT, 4.2);
  F = clamp(F, 0.04, 0.96);
  vec3 R = reflect(V, N); R.y = abs(R.y);
  vec3 refl = skyBase(normalize(vec3(R.x, max(R.y, 0.02), R.z)));
  /* sun and moon glints */
  float sg = pow(max(dot(R, uSunDir), 0.0), 380.0) * 14.0 + pow(max(dot(R, uSunDir), 0.0), 40.0) * 0.6;
  refl += uSunLight * 0.12 * sg * smoothstep(-0.02, 0.1, uSunDir.y);
  refl += uMoonGlow * pow(max(dot(R, uMoonDir), 0.0), 260.0) * 24.0;
  vec3 col = mix(base, refl, F);
  float lum = 0.12 + 1.15 * uAmb;
  col = mix(col, vec3(0.92, 0.96, 1.0) * clamp(lum, 0.1, 1.0) + uSunLight * 0.05, clamp(foam, 0.0, 1.0));
  return col;
}`;

/* ---------------- lake ---------------- */
const LAKE_FS = `
${COMMON}
${glslLake()}
uniform vec2 uMouth;
float hLake(vec2 p, float t){
  float h = vnoise(p*0.30 + vec2(t*0.050, t*0.030));
  h += vnoise(p*0.75 + vec2(-t*0.080, t*0.060)) * 0.55;
  h += vnoise(p*1.90 + vec2(t*0.130, -t*0.100)) * 0.28;
  h += vnoise(p*4.30 + vec2(-t*0.200, -t*0.170)) * 0.12;
  return h;
}
void main(){
  vec3 wv = vWPos - cameraPosition; float dist = length(wv); vec3 V = wv / dist;
  float q = lakeQ(vWPos.xz);
  float depth = max(WL_ - lakeBedY(q), 0.0);
  float chop = (0.10 + 0.07*uWindS) / (1.0 + 0.012*dist);
  vec2 p = vWPos.xz, e = vec2(0.07, 0.0);
  vec2 pw = p - uWind * (uTime * (0.10 + 0.14*uWindS));          // the whole ripple field drifts with the wind
  float h0 = hLake(pw, uTime);
  vec2 gr = vec2(hLake(pw + e.xy, uTime) - h0, hLake(pw + e.yx, uTime) - h0) / e.x;
  vec2 rp = ripples(p);
  /* the stream feeds the lake: a few steady rings spreading from the plunge pool */
  vec2 dm = p - uMouth; float dmm = length(dm) + 1e-3;
  rp += (dm / dmm) * sin(dmm*6.0 - uTime*3.4) * exp(-dmm*0.28) * 0.06;
  vec3 N = normalize(vec3(-(gr.x*chop) - rp.x, 1.0, -(gr.y*chop) - rp.y));

  vec3 shallow = vec3(0.12, 0.40, 0.36), deep = vec3(0.010, 0.095, 0.17);
  vec3 body = mix(shallow, deep, 1.0 - exp(-depth*0.75));
  body *= 0.06 + 1.45*uAmb;
  body += uSunLight * 0.012;
  float alpha = mix(0.50, 0.97, 1.0 - exp(-depth*1.5));
  alpha *= smoothstep(0.0, 0.07, depth);

  /* shoreline foam lines lapping on the beach, and the churning plunge pool */
  float shore = 1.0 - smoothstep(0.0, 0.22, depth);
  float lap = 0.5 + 0.5*sin(depth*34.0 - uTime*1.7 + vnoise(p*0.9)*5.0);
  float foam = shore * (0.25 + 0.55*lap) * smoothstep(0.0, 0.03, depth) * (0.6 + 0.4*vnoise(p*3.0));
  float pool = 1.0 - smoothstep(1.2, 6.5, dmm);
  float fn = vnoise(p*1.8 + vec2(uTime*0.9, -uTime*0.6)) * 0.6 + vnoise(p*4.5 - uTime*0.7) * 0.4;
  foam += pool * smoothstep(0.45, 0.8, fn) * 0.9;
  vec3 col = shade(N, body, alpha, foam, V);
  gl_FragColor = vec4(col, clamp(alpha + foam*0.5, 0.0, 1.0));
  ${GLSL_FOG}
}`;

/* ---------------- stream ---------------- */
const STREAM_VS = `
attribute vec4 aFlow;      // xz = unit flow direction, y.. see below
varying vec3 vWPos; varying vec2 vUv; varying vec4 vFlow; varying float vHW;
attribute float aHW;
void main(){
  vWPos = position; vUv = uv; vFlow = aFlow; vHW = aHW;
  gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0);
}`;
const STREAM_FS = `
${COMMON}
varying vec2 vUv; varying vec4 vFlow; varying float vHW;
/* vFlow = (dir.x, dir.z, speed m/s, foam 0..1)   vUv = (-1..1 across, arc length L) */
float hS(float a, float c){
  float h = vnoise(vec2(a*0.9, c*1.5));
  h += vnoise(vec2(a*2.1 + 3.3, c*3.1)) * 0.5;
  h += vnoise(vec2(a*4.7 + 1.7, c*6.0)) * 0.25;
  return h;
}
float fN(float a, float c){ return vnoise(vec2(a*1.3, c*1.6)) * 0.55 + vnoise(vec2(a*3.5 + 5.0, c*3.7)) * 0.45; }
void main(){
  vec3 wv = vWPos - cameraPosition; float dist = length(wv); vec3 V = wv / dist;
  vec2 f = normalize(vFlow.xy), perp = vec2(-f.y, f.x);
  float spd = vFlow.z, fo = vFlow.w;
  float u = vUv.x, c = u * vHW, t = uTime;
  spd *= 1.0 - 0.45*u*u;                                  // the middle runs faster than the banks

  /* Two-phase flow: each layer of ripples scrolls downstream for one cycle while it fades out and the other fades in.
     The pattern keeps travelling with the current but never stretches, however long you watch. */
  const float T = 1.7;
  float p0 = fract(t / T), p1 = fract(t / T + 0.5);
  float w0 = 1.0 - abs(2.0*p0 - 1.0), w1 = 1.0 - abs(2.0*p1 - 1.0);
  /* arc length L grows from the lake to the sea, so ADD time: the pattern then travels toward smaller L = sea -> lake */
  float a0 = vUv.y + spd*p0*T, a1 = vUv.y + spd*p1*T + 7.3;
  float e = 0.08;
  float g00 = hS(a0, c), g01 = hS(a1, c);
  float ha = (w0*(hS(a0 + e, c) - g00) + w1*(hS(a1 + e, c) - g01)) / e;
  float hc = (w0*(hS(a0, c + e) - g00) + w1*(hS(a1, c + e) - g01)) / e;
  float k = (0.10 + 0.07*fo) / (1.0 + 0.02*dist);
  vec2 gw = (-ha * f + hc * perp) * k;                    // f points downstream = toward smaller L
  vec2 rp = ripples(vWPos.xz);
  vec3 N = normalize(vec3(-gw.x - rp.x, 1.0, -gw.y - rp.y));

  float depth = 0.05 + 0.55*(1.0 - u*u);
  vec3 shallow = vec3(0.16, 0.42, 0.36), deep = vec3(0.03, 0.17, 0.20);
  vec3 body = mix(shallow, deep, 1.0 - exp(-depth*1.1)) * (0.06 + 1.45*uAmb);
  float alpha = mix(0.55, 0.92, 1.0 - exp(-depth*2.0));
  alpha *= 1.0 - smoothstep(0.80, 1.0, abs(u));

  /* whitewater: steep chute + gentle foam streaks at the banks and over stones */
  float fn = w0*fN(a0, c) + w1*fN(a1, c);
  fn = 0.5 + (fn - 0.5) * 1.55;                           // blending two layers flattens the noise: put the contrast back
  float foam = smoothstep(1.0 - fo*0.85, 1.0, fn + fo*0.35) * fo;
  float bn = w0*vnoise(vec2(a0*1.1, c*3.0 + 9.0)) + w1*vnoise(vec2(a1*1.1, c*3.0 + 9.0));
  float bank = smoothstep(0.55, 0.95, abs(u)) * (0.30 + 0.5*bn) * (0.4 + 0.6*smoothstep(0.1, 0.5, spd - 0.6));
  float fs = w0*vnoise(vec2(a0*5.0, c*5.5)) + w1*vnoise(vec2(a1*5.0, c*5.5));
  foam += bank * 0.55 + fo * smoothstep(0.55, 0.9, 0.5 + (fs - 0.5)*1.5) * 0.4;
  vec3 col = shade(N, body, alpha, foam, V);
  gl_FragColor = vec4(col, clamp(alpha + foam*0.6, 0.0, 1.0) * (1.0 - smoothstep(0.88, 1.0, abs(u))));
  ${GLSL_FOG}
}`;

/* ---------------- Samfya: swell rolling in to the shore ---------------- */
const SEA_VS = `
attribute float aShore; varying vec3 vWPos; varying float vShore;
void main(){ vWPos = position; vShore = aShore; gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0); }`;
const SEA_FS = `
${COMMON}
varying float vShore;
float hSea(vec2 p, float t){
  float h = sin(p.x*0.42 + t*1.5 + vnoise(p*0.07)*4.0) * 0.35;      // swell moving west, onto the beach
  h += vnoise(p*0.35 + vec2(t*0.20, t*0.05));
  h += vnoise(p*1.10 + vec2(t*0.35, -t*0.15)) * 0.4;
  h += vnoise(p*3.10 + vec2(-t*0.25, -t*0.30)) * 0.15;
  return h;
}
void main(){
  vec3 wv = vWPos - cameraPosition; float dist = length(wv); vec3 V = wv / dist;
  vec2 p = vWPos.xz, e = vec2(0.09, 0.0);
  float h0 = hSea(p, uTime);
  float chop = (0.13 + 0.09*uWindS) / (1.0 + 0.012*dist);
  vec2 gr = vec2(hSea(p + e.xy, uTime) - h0, hSea(p + e.yx, uTime) - h0) / e.x;
  vec2 rp = ripples(p);
  vec3 N = normalize(vec3(-gr.x*chop - rp.x, 1.0, -gr.y*chop - rp.y));
  float d = max(vShore, 0.0);
  vec3 body = mix(vec3(0.10, 0.42, 0.40), vec3(0.008, 0.10, 0.22), smoothstep(2.0, 38.0, d)) * (0.06 + 1.45*uAmb) + uSunLight*0.012;
  float alpha = mix(0.35, 0.98, smoothstep(0.0, 14.0, d)) * smoothstep(-1.4, 0.2, vShore);
  float n = vnoise(p*0.8 + vec2(uTime*0.3, 0.0));
  float roll = smoothstep(0.78, 1.0, sin(d*0.85 + uTime*1.6 + n*3.0)) * (1.0 - smoothstep(3.0, 13.0, d));
  float edge = 1.0 - smoothstep(0.2, 1.8, abs(vShore - 0.3 - 0.7*sin(uTime*0.9 + p.y*0.11)));
  float foam = (roll*0.75 + edge*0.8) * (0.45 + 0.55*vnoise(p*2.6 - uTime*0.4));
  vec3 col = shade(N, body, alpha, foam, V);
  gl_FragColor = vec4(col, clamp(alpha + foam*0.6, 0.0, 1.0) * smoothstep(-1.6, -0.2, vShore));
  ${GLSL_FOG}
}`;

/* ---------------- builders ---------------- */
export function createWater({ scene, terrainH }) {
  const ripples = []; for (let i = 0; i < RIP_N; i++) ripples.push(new THREE.Vector4(0, 0, -100, 0));
  const uni = Object.assign({
    uAmb: { value: 0.5 }, uRip: { value: ripples }, uSunLight: SKYU.uSunLight, uWindS: { value: 1 },
    uMouth: { value: new THREE.Vector2(STREAM_PTS[0].x, STREAM_PTS[0].z) }
  }, SKYU);
  const mk = (vs, fs) => new THREE.ShaderMaterial({ uniforms: uni, vertexShader: vs, fragmentShader: fs, transparent: true, depthWrite: false, side: THREE.DoubleSide, fog: false });

  /* lake: polar fan out to q = 1.14 (the terrain climbs above the water well before that, so the edge is hidden) */
  {
    const NA = 160, NR = 18, pos = [], idx = [];
    pos.push(LC.x, WL, LC.z);
    for (let r = 1; r <= NR; r++) for (let a = 0; a < NA; a++) {
      const p = lakePoint(-Math.PI + a / NA * Math.PI * 2, 1.14 * r / NR);
      pos.push(p.x, WL, p.z);
    }
    for (let a = 0; a < NA; a++) idx.push(0, 1 + a, 1 + (a + 1) % NA);
    for (let r = 0; r < NR - 1; r++) for (let a = 0; a < NA; a++) {
      const i0 = 1 + r * NA + a, i1 = 1 + r * NA + (a + 1) % NA, j0 = i0 + NA, j1 = i1 + NA;
      idx.push(i0, j0, i1, i1, j0, j1);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx);
    const lake = new THREE.Mesh(g, mk(`varying vec3 vWPos; void main(){ vWPos = position; gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.0); }`, LAKE_FS));
    lake.frustumCulled = false; lake.renderOrder = 3; lake.name = 'lake'; scene.add(lake);
  }

  /* stream ribbon: 2 m samples, a little wider where it fans out over the chute, and 2 samples out into the lake */
  {
    const F = STREAM_FINE.slice(), pos = [], uv = [], flow = [], hws = [], idx = [];
    const y = L => (L <= 0 ? WL + 0.06 : waterY(L));
    const first = F[0], second = F[1], tx = second.x - first.x, tz = second.z - first.z, tl = Math.hypot(tx, tz);
    const ext = [{ x: first.x - tx / tl * 4, z: first.z - tz / tl * 4, L: -4 }, { x: first.x - tx / tl * 2, z: first.z - tz / tl * 2, L: -2 }];
    const S = ext.concat(F).filter(p => seaD(p.x, p.z) < 2.5);   // the ribbon ends where the sea takes over
    for (let i = 0; i < S.length; i++) {
      const a = S[Math.max(0, i - 1)], b = S[Math.min(S.length - 1, i + 1)];
      let dx = a.x - b.x, dz = a.z - b.z; const dl = Math.hypot(dx, dz); dx /= dl; dz /= dl;   // flow direction: toward the lake
      const px = -dz, pz = dx, p = S[i];
      const hw = STREAM.halfW * (1 + 0.55 * (1 - smooth(0, 14, Math.max(p.L, 0)))) + 0.15;
      const slope = Math.max(0, (waterY(Math.max(p.L, 0) + 1.5) - waterY(Math.max(p.L, 0))) / 1.5);
      const spd = clamp(0.7 + 16 * slope, 0.7, 6.5);
      const foam = clamp((slope - 0.03) * 7, 0, 1) * (1 - smooth(14, 30, Math.max(p.L, 0)) * 0.0);
      for (const s of [-1, 1]) {
        pos.push(p.x + px * hw * s, y(p.L), p.z + pz * hw * s);
        uv.push(s, p.L); flow.push(dx, dz, spd, foam); hws.push(hw);
      }
      if (i > 0) { const o = (i - 1) * 2; idx.push(o, o + 1, o + 2, o + 1, o + 3, o + 2); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('aFlow', new THREE.Float32BufferAttribute(flow, 4));
    g.setAttribute('aHW', new THREE.Float32BufferAttribute(hws, 1));
    g.setIndex(idx);
    const stream = new THREE.Mesh(g, mk(STREAM_VS, STREAM_FS));
    stream.frustumCulled = false; stream.renderOrder = 4; stream.name = 'stream'; scene.add(stream);
  }

  /* the sea: strips that follow the shoreline and run out to the horizon, past the map edge */
  {
    const OFF = [-1.6, 0, 3, 7, 13, 24, 45, 90, 220, 700], pos = [], sh = [], idx = [], zs = [];
    for (let z = -700; z < -330; z += 37) zs.push(z);
    for (let z = -330; z <= 60; z += 3) zs.push(z);
    zs.forEach(z => OFF.forEach(o => { pos.push(seaX(z) + o, SEA_Y, z); sh.push(o); }));
    const W = OFF.length;
    for (let j = 0; j < zs.length - 1; j++) for (let i = 0; i < W - 1; i++) { const a = j * W + i, b = a + 1, c = a + W, d = c + 1; idx.push(a, c, b, b, c, d); }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('aShore', new THREE.Float32BufferAttribute(sh, 1)); g.setIndex(idx);
    const sea = new THREE.Mesh(g, mk(SEA_VS, SEA_FS)); sea.frustumCulled = false; sea.renderOrder = 3; sea.name = 'sea'; scene.add(sea);
  }

  /* ---- gameplay queries ---- */
  function surfaceY(x, z) {
    if (inHotelPool(x, z)) return HOTEL.y - 0.06;
    if (lakeQ(x, z) < 1.2) return WL;
    if (seaD(x, z) > -3) return SEA_Y;
    const s = streamNearest(x, z); return waterY(s.L);
  }
  function depthAt(x, z) {
    if (inHotelPool(x, z)) return Math.max(0, HOTEL.y - 0.06 - (HOTEL.y - 1.15 * Math.min(1, (x - HP.x0) / 4)));
    const q = lakeQ(x, z);
    if (q < 1.2) { const d = WL - terrainH(x, z); if (d > 0) return d; }
    if (seaD(x, z) > -3) { const d = SEA_Y - terrainH(x, z); if (d > 0) return d; }
    const s = streamNearest(x, z);
    if (s.d < STREAM.halfW * 1.7 + 0.4) { const d = waterY(s.L) - terrainH(x, z); if (d > 0) return d; }
    return 0;
  }
  /* push a ring into the next free (or oldest) slot */
  let slot = 0;
  function ripple(x, z, amp, t) { ripples[slot].set(x, z, t, amp); slot = (slot + 1) % RIP_N; }

  const lum = c => 0.3 * c.r + 0.55 * c.g + 0.15 * c.b;
  function update(elapsed, windStrength) {
    uni.uAmb.value = clamp(0.5 * (lum(SKYU.uZenith.value) + lum(SKYU.uHorizon.value)), 0.02, 1.1);
    uni.uWindS.value = windStrength === undefined ? 1 : windStrength;
  }
  return { update, depthAt, surfaceY, ripple, mouth: STREAM_PTS[0], uniforms: uni };
}
