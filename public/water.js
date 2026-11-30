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
import { LAKE_F, lakeFQ } from './config.js';
import { SKYU } from './environment.js';
import { FX, RIP_N, GLSL_WATER, GLSL_FOG_PM, waterMaterial, waterUniforms, WORLD_VS } from './waterfx.js';
import { LC, LAKE, WL, lakeQ, lakePoint, lakeBedY, streamNearest, waterY, STREAM, STREAM_FINE, STREAM_PTS, glslLake, SEA_Y, seaX, seaD } from './parkfield.js';
import { clamp, smooth, HOTEL, HOTEL_POOL as HP } from './config.js';
const inHotelPool = (x, z) => x > HP.x0 && x < HP.x1 && z > HP.z0 && z < HP.z1;

const COMMON = `
precision highp float;
varying vec3 vWPos;
uniform vec2 uWind;
${GLSL_WATER}`;

/* ---------------- lake ---------------- */
const LAKE_FS = `
${COMMON}
${glslLake()}
uniform vec2 uMouth;
void main(){
  vec3 wv = vWPos - cameraPosition; float dist = length(wv); vec3 V = wv / dist;
  float q = lakeQ(vWPos.xz);
  float depth = max(WL_ - lakeBedY(q), 0.0);
  vec2 p = vWPos.xz;
  vec2 pw = p - uWind * (uTime * (0.10 + 0.14*uWindS));          // the whole ripple field drifts with the wind
  float chop = (0.045 + 0.035*uWindS) / (1.0 + 0.009*dist);
  vec2 g = windSlope(pw, uTime) * chop + ripples(p);
  /* the stream feeds the lake: a few steady rings spreading from the plunge pool */
  vec2 dm = p - uMouth; float dmm = length(dm) + 1e-3;
  g += (dm / dmm) * sin(dmm*6.0 - uTime*3.4) * exp(-dmm*0.28) * 0.06;
  vec3 N = normalize(vec3(-g.x, 1.0, -g.y));

  float lit = 0.06 + 1.25*uAmb;
  float path = depth / max(abs(V.y), 0.2);
  vec3 body = mix(vec3(0.13, 0.36, 0.29), vec3(0.012, 0.11, 0.15), 1.0 - exp(-depth*0.9)) * lit;
  float a = clamp(1.0 - exp(-path*0.85), 0.0, 0.96) * smoothstep(0.0, 0.06, depth);

  /* shoreline foam lace lapping on the beach, and the churning plunge pool */
  float lace = texture2D(uCellTex, p*0.55 + vec2(uTime*0.012, -uTime*0.009)).g;
  float shore = 1.0 - smoothstep(0.0, 0.16, depth);
  float lap = 0.5 + 0.5*sin(depth*38.0 - uTime*1.6 + texture2D(uCellTex, p*0.11).b*7.0);
  float foam = shore * smoothstep(0.55, 1.0, lace + lap*0.45) * smoothstep(0.0, 0.025, depth) * 0.75;
  float pool = 1.0 - smoothstep(1.2, 6.5, dmm);
  float churn = texture2D(uCellTex, p*0.4 + vec2(uTime*0.31, -uTime*0.22)).g * 0.6 + texture2D(uCellTex, p*0.9 - uTime*0.27).g * 0.55;
  foam += pool * smoothstep(0.5, 0.95, churn) * 0.9;

  /* the treeline mirrored along the far banks */
  float ang = atan(V.z, V.x);
  float tree = texture2D(uCellTex, vec2(ang*1.9, 0.5)).b;
  vec4 c = waterSurface(N, V, body, a, foam, vec3(0.05, 0.15, 0.07) * lit, clamp(0.35 + tree*0.8, 0.0, 0.8));
  c *= smoothstep(0.0, 0.025, depth);
  /* sunlight netting on the shallow bed */
  c.rgb += vec3(0.55, 0.75, 0.55) * causticAt(p*1.3 + g*2.0, uTime) * smoothstep(0.03, 0.12, depth) * exp(-depth*2.6) * smoothstep(0.0, 0.35, uSunDir.y) * 0.22;
  gl_FragColor = c;
  ${GLSL_FOG_PM}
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
vec2 sS(float a, float c){ return waveSlope(vec2(c*0.23, a*0.17)) + waveSlope(vec2(c*0.55 + 0.37, a*0.41)) * 0.6; }
float fN(float a, float c){ return texture2D(uCellTex, vec2(c*0.31, a*0.19)).g * 0.65 + texture2D(uCellTex, vec2(c*0.77 + 0.3, a*0.47)).g * 0.55; }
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
  vec2 s2 = sS(a0, c)*w0 + sS(a1, c)*w1;                 // x = across slope, y = along slope
  float k = (0.07 + 0.08*fo) / (1.0 + 0.02*dist);
  vec2 gw = (-s2.y * f + s2.x * perp) * k;                // f points downstream = toward smaller L
  vec2 rp = ripples(vWPos.xz);
  vec3 N = normalize(vec3(-gw.x - rp.x, 1.0, -gw.y - rp.y));

  float depth = 0.05 + 0.55*(1.0 - u*u);
  vec3 shallow = vec3(0.14, 0.37, 0.30), deep = vec3(0.025, 0.15, 0.17);
  vec3 body = mix(shallow, deep, 1.0 - exp(-depth*1.1)) * (0.06 + 1.45*uAmb);
  float path = depth / max(abs(V.y), 0.25);
  float a = clamp(1.0 - exp(-path*1.2), 0.25, 0.94);

  /* whitewater: steep chute + gentle foam streaks at the banks and over stones */
  float fn = w0*fN(a0, c) + w1*fN(a1, c);
  float foam = smoothstep(1.05 - fo*0.85, 1.15, fn + fo*0.35) * fo;
  float bank = smoothstep(0.62, 0.97, abs(u)) * (0.4 + 0.6*smoothstep(0.1, 0.5, spd - 0.6));
  foam += bank * smoothstep(0.45, 0.95, fn) * 0.6 + fo * smoothstep(0.6, 1.0, fn) * 0.45;
  float edge = 1.0 - smoothstep(0.84, 1.0, abs(u));
  gl_FragColor = waterSurface(N, V, body, a, foam, vec3(0.05, 0.14, 0.07) * (0.06 + 1.25*uAmb), 0.6) * edge;
  ${GLSL_FOG_PM}
}`;

/* ---------------- Samfya: swell rolling in to the shore ---------------- */
const SEA_VS = `
attribute float aShore; uniform float uTime; uniform float uWindS; varying vec3 vWPos; varying float vShore; varying vec2 vSwell; varying float vCrest;
void main(){
  vec3 p = position; float h = 0.0; vec2 g = vec2(0.0);
  /* four travelling swells, mostly heading west onto the beach; they die out in the shallows */
  float grow = smoothstep(1.0, 18.0, aShore) * (1.0 - smoothstep(120.0, 220.0, aShore)) * (0.7 + 0.3*uWindS);
  vec4 W[4];
  W[0] = vec4( 1.00,  0.12, 17.0, 0.085); W[1] = vec4( 0.88, -0.47, 11.0, 0.050);
  W[2] = vec4( 0.74,  0.67,  7.3, 0.028); W[3] = vec4( 0.97,  0.26, 29.0, 0.075);
  for (int i = 0; i < 4; i++) {
    vec2 d = normalize(W[i].xy); float k = 6.2831 / W[i].z, ph = dot(d, p.xz)*k + uTime*sqrt(9.8*k), a = W[i].w * grow;
    h += a * sin(ph); g += d * a * k * cos(ph);
  }
  p.y += h; vWPos = p; vShore = aShore; vSwell = g; vCrest = h;
  gl_Position = projectionMatrix * viewMatrix * vec4(p, 1.0);
}`;
const SEA_FS = `
${COMMON}
varying float vShore; varying vec2 vSwell; varying float vCrest;
void main(){
  vec3 wv = vWPos - cameraPosition; float dist = length(wv); vec3 V = wv / dist;
  vec2 p = vWPos.xz;
  float chop = (0.075 + 0.055*uWindS) / (1.0 + 0.006*dist);
  vec2 g = vSwell + windSlope(p*0.8 - uWind*uTime*0.3, uTime) * chop + ripples(p);
  vec3 N = normalize(vec3(-g.x, 1.0, -g.y));
  float d = max(vShore, 0.0);
  float lit = 0.06 + 1.3*uAmb;
  vec3 body = mix(vec3(0.07, 0.46, 0.44), vec3(0.006, 0.12, 0.23), smoothstep(2.0, 40.0, d)) * lit;
  /* light shining through the lifted water when you look toward the sun */
  body += vec3(0.02, 0.35, 0.27) * clamp(vCrest*4.0, 0.0, 1.0) * pow(max(dot(V, uSunDir), 0.0), 3.0) * smoothstep(-0.02, 0.2, uSunDir.y);
  float a = mix(0.16, 0.97, smoothstep(0.0, 16.0, d));
  /* breakers rolling in, then the thin wash sliding up and down the sand */
  float lace = texture2D(uCellTex, p*0.21 + vec2(uTime*0.025, 0.0)).g * 0.7 + texture2D(uCellTex, p*0.57 - vec2(uTime*0.04, uTime*0.013)).g * 0.5;
  float wob = texture2D(uCellTex, p*0.031).b;
  float roll = smoothstep(0.80, 1.0, sin(d*0.75 + uTime*1.5 + wob*5.0)) * (1.0 - smoothstep(4.0, 15.0, d));
  float wash = vShore - 0.2 - 0.75*sin(uTime*0.9 + p.y*0.11 + wob*2.0);
  float edge = 1.0 - smoothstep(0.15, 2.4, abs(wash));
  float foam = smoothstep(0.62, 1.05, lace + roll*0.55 + edge*0.65) * clamp(roll + edge, 0.0, 1.0);
  foam += (1.0 - smoothstep(0.0, 0.22, abs(wash))) * 0.7;
  foam += smoothstep(0.17, 0.25, vCrest) * smoothstep(0.7, 1.0, lace) * 0.35 * uWindS;
  float shoreFade = smoothstep(-1.6, -0.3, vShore);
  vec4 c = waterSurface(N, V, body, a, foam, vec3(0.0), 0.0);
  c *= shoreFade * smoothstep(-0.35, 0.15, wash + 0.3);
  c.rgb += vec3(0.6, 0.8, 0.65) * causticAt(p*0.9 + g, uTime) * smoothstep(0.0, 1.0, vShore) * (1.0 - smoothstep(2.0, 11.0, d)) * smoothstep(0.0, 0.35, uSunDir.y) * 0.16;
  gl_FragColor = c;
  ${GLSL_FOG_PM}
}`;

/* ---------------- builders ---------------- */
export function createWater({ scene, terrainH }) {
  const ripples = FX.uRip.value;
  const uni = waterUniforms();
  const mouth = { uMouth: { value: new THREE.Vector2(STREAM_PTS[0].x, STREAM_PTS[0].z) } };
  const mk = (vs, fs) => waterMaterial({ vertexShader: vs, fragmentShader: fs, uniforms: mouth });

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
    const lake = new THREE.Mesh(g, mk(WORLD_VS, LAKE_FS));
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

  /* the source: a tumble of boulders where the river rises in the north-west woods, so it does not just stop */
  {
    const a = STREAM_PTS[STREAM_PTS.length - 1], b = STREAM_PTS[STREAM_PTS.length - 2];
    let ux = a.x - b.x, uz = a.z - b.z; const l = Math.hypot(ux, uz) || 1; ux /= l; uz /= l;      // pointing upstream
    const mat = new THREE.MeshStandardMaterial({ color: 0x77736a, flatShading: true, roughness: 0.95 });
    [[0.6, 0, 1.9], [0.2, 2.6, 1.3], [0.1, -2.7, 1.5], [2.4, 1.2, 1.5], [2.6, -1.4, 1.1], [-1.2, 3.4, 0.8], [-1.6, -3.5, 0.9]].forEach(([along, side, r], i) => {
      const x = a.x + ux * along - uz * side, z = a.z + uz * along + ux * side;
      const rock = new THREE.Mesh(new THREE.IcosahedronGeometry(r, 0), mat);
      rock.position.set(x, terrainH(x, z) + r * 0.3, z); rock.rotation.set(i * 1.3, i * 2.1, i * 0.7); rock.scale.y = 0.75;
      rock.castShadow = rock.receiveShadow = true; scene.add(rock);
    });
  }

  /* the sea: strips that follow the shoreline and run out to the horizon, past the map edge */
  {
    const OFF = [-1.6, -0.6, 0, 1.2, 3, 5, 7, 10, 13, 16, 19, 22, 25, 28, 32, 36, 41, 47, 54, 62, 72, 85, 100, 120, 150, 220, 700], pos = [], sh = [], idx = [], zs = [];
    for (let z = -720; z < -330; z += 30) zs.push(z);
    for (let z = -330; z <= 420; z += 4) zs.push(z);
    for (let z = 432; z <= 720; z += 24) zs.push(z);
    zs.forEach(z => OFF.forEach(o => { pos.push(seaX(z) + o, SEA_Y, z); sh.push(o); }));
    const W = OFF.length;
    for (let j = 0; j < zs.length - 1; j++) for (let i = 0; i < W - 1; i++) { const a = j * W + i, b = a + 1, c = a + W, d = c + 1; idx.push(a, c, b, b, c, d); }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('aShore', new THREE.Float32BufferAttribute(sh, 1)); g.setIndex(idx);
    const sea = new THREE.Mesh(g, mk(SEA_VS, SEA_FS)); sea.frustumCulled = false; sea.renderOrder = 3; sea.name = 'sea'; scene.add(sea);
  }

  /* ---- gameplay queries ---- */
  function surfaceY(x, z) {
    if (lakeFQ(x, z) < 1) return LAKE_F.y;                          // the mountain lake
    if (inHotelPool(x, z)) return HOTEL.y - 0.06;
    if (lakeQ(x, z) < 1.2) return WL;
    if (seaD(x, z) > -3) return SEA_Y;
    const s = streamNearest(x, z); return waterY(s.L);
  }
  function depthAt(x, z) {
    if (lakeFQ(x, z) < 1) return Math.max(0, LAKE_F.y - terrainH(x, z));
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
    uni.uTime.value = elapsed;
    uni.uNightW.value = clamp(1 - (SKYU.uSunDir.value.y + 0.04) / 0.18, 0, 1);
    uni.uAmb.value = clamp(0.5 * (lum(SKYU.uZenith.value) + lum(SKYU.uHorizon.value)), 0.02, 1.1);
    uni.uWindS.value = windStrength === undefined ? 1 : windStrength;
  }
  return { update, depthAt, surfaceY, ripple, mouth: STREAM_PTS[0], uniforms: uni };
}
