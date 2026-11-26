/* ==========================================================================
   splash.js — everything you SEE when water is disturbed.

     droplets   a pool of physically moving drops (gravity, drag) thrown up by a foot hitting the water
     foam rings flat white rings that spread over the surface at the impact point (on top of the ripple the
                water shader already draws), fading out as they go
     lens drops water that lands on the "camera": droplets that bead on the screen and run down, so a big
                splash (running in, a hard step) is visibly in your face
     waterfall  fine spray thrown up where each little fall lands, and a soft mist over the plunge pool

   splash(ev) is called by main.js for every wading event from controls.js ({type:'enter'|'step'|'exit', x, z, y, power, run}).
   ========================================================================== */
/* global THREE */
import { streamPointAt, STREAM } from './parkfield.js';
import { wind } from './environment.js';
import { clamp, smooth, mulberry32, TAU } from './config.js';

const POINT_VS = `
attribute float aSize; attribute float aAlpha; varying float vA;
uniform float uScale;
void main(){
  vec4 mv = modelViewMatrix * vec4(position, 1.0);
  gl_Position = projectionMatrix * mv;
  gl_PointSize = clamp(aSize * uScale / max(-mv.z, 0.05), 0.0, 96.0);
  vA = aAlpha;
}`;
const POINT_FS = `
precision highp float;
varying float vA; uniform vec3 uLight; uniform float uSoft;
void main(){
  vec2 c = gl_PointCoord - 0.5; float d = length(c) * 2.0;
  float a = mix(smoothstep(1.0, 0.55, d), smoothstep(1.0, 0.0, d), uSoft);
  if (a * vA < 0.01) discard;
  float spec = smoothstep(0.55, 0.0, length(c - vec2(-0.14, -0.14)) * 2.0) * (1.0 - uSoft);   // a little highlight so drops read as water
  gl_FragColor = vec4(uLight * (0.8 + 0.22 * spec), a * vA);
}`;
const RING_VS = `varying vec2 vP; void main(){ vP = position.xz * 2.0; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`;
const RING_FS = `
precision highp float;
varying vec2 vP; uniform float uAge; uniform float uAmp; uniform vec3 uLight; uniform float uSeed;
float vh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0 - 2.0*f); return mix(mix(vh(i), vh(i + vec2(1.0, 0.0)), f.x), mix(vh(i + vec2(0.0, 1.0)), vh(i + vec2(1.0, 1.0)), f.x), f.y); }
void main(){
  float r = length(vP);
  if (r > 1.0) discard;
  float R = 0.07 + uAge * 0.62, w = 0.045 + 0.05 * uAge;
  float ring = exp(-pow((r - R) / w, 2.0));
  float n = vn(vP * 14.0 + uSeed) * 0.65 + vn(vP * 33.0 - uSeed) * 0.35;
  float fade = exp(-uAge * 1.9) * uAmp * (1.0 - smoothstep(0.7, 1.0, r));
  float blob = smoothstep(0.30, 0.0, r) * exp(-uAge * 5.5) * 0.9;      // the white boil right at the impact
  float a = (ring * (0.35 + 0.9 * n) + blob * (0.5 + 0.7 * n)) * fade * 1.4;
  gl_FragColor = vec4(uLight, clamp(a, 0.0, 0.85));
}`;

export function createSplashFX({ scene, camera, stage, water, trees = null }) {
  const rng = mulberry32(8080);
  const light = new THREE.Vector3(1, 1, 1), uScale = { value: 500 };
  const uAmb = water.uniforms.uAmb, sunL = water.uniforms.uSunLight;
  /* water-droplet colour: sky-white scaled by how bright the day is, plus a touch of sun */
  const refreshLight = () => {
    const k = 0.14 + 1.05 * clamp(uAmb.value, 0, 1);
    light.set(0.86 * k + sunL.value.r * 0.05, 0.93 * k + sunL.value.g * 0.05, 1.0 * k + sunL.value.b * 0.05);
  };

  /* ---------------------------------------------------------------- point pools */
  function pool(N, soft) {
    const pos = new Float32Array(N * 3), size = new Float32Array(N), alpha = new Float32Array(N);
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(pos, 3).setUsage(THREE.DynamicDrawUsage));
    geo.setAttribute('aSize', new THREE.BufferAttribute(size, 1).setUsage(THREE.DynamicDrawUsage));
    geo.setAttribute('aAlpha', new THREE.BufferAttribute(alpha, 1).setUsage(THREE.DynamicDrawUsage));
    const mat = new THREE.ShaderMaterial({
      vertexShader: POINT_VS, fragmentShader: POINT_FS, transparent: true, depthWrite: false, fog: false,
      uniforms: { uScale, uLight: { value: light }, uSoft: { value: soft } }
    });
    const pts = new THREE.Points(geo, mat); pts.frustumCulled = false; pts.renderOrder = 6; scene.add(pts);
    const P = { N, pos, size, alpha, geo, pts, vel: new Float32Array(N * 3), life: new Float32Array(N), max: new Float32Array(N), s0: new Float32Array(N), wy: new Float32Array(N), grow: new Float32Array(N), next: 0, live: 0 };
    for (let i = 0; i < N; i++) { pos[i * 3 + 1] = -999; }
    return P;
  }
  const drops = pool(900, 0), mist = pool(220, 1);
  function emit(P, x, y, z, vx, vy, vz, size, life, wy, a0 = 1, grow = 0) {
    const i = P.next; P.next = (P.next + 1) % P.N;
    P.pos[i * 3] = x; P.pos[i * 3 + 1] = y; P.pos[i * 3 + 2] = z; P.vel[i * 3] = vx; P.vel[i * 3 + 1] = vy; P.vel[i * 3 + 2] = vz;
    P.life[i] = life; P.max[i] = life; P.s0[i] = size; P.size[i] = size; P.wy[i] = wy; P.alpha[i] = a0; P.grow[i] = grow;
  }
  function stepPool(P, dt, grav, drag, t) {
    for (let i = 0; i < P.N; i++) {
      if (P.life[i] <= 0) continue;
      const o = i * 3; P.life[i] -= dt;
      let vx = P.vel[o], vy = P.vel[o + 1], vz = P.vel[o + 2];
      vy -= grav * dt; const k = Math.exp(-drag * dt); vx *= k; vz *= k; if (drag > 1.5) vy *= k;
      P.vel[o] = vx; P.vel[o + 1] = vy; P.vel[o + 2] = vz;
      P.pos[o] += vx * dt; P.pos[o + 1] += vy * dt; P.pos[o + 2] += vz * dt;
      const f = P.life[i] / P.max[i];
      if (grav > 0 && vy < 0 && P.pos[o + 1] < P.wy[i]) P.life[i] = 0;               // landed back in the water
      if (P.life[i] <= 0) { P.pos[o + 1] = -999; P.alpha[i] = 0; continue; }
      P.alpha[i] = grav > 0 ? Math.min(1, f * 4) * 0.62 : Math.sin(Math.min(1, f) * Math.PI) * 0.34 * (1 - f * 0.2);
      P.size[i] = P.s0[i] * (1 + P.grow[i] * (1 - f));
    }
    P.geo.attributes.position.needsUpdate = true; P.geo.attributes.aSize.needsUpdate = true; P.geo.attributes.aAlpha.needsUpdate = true;
  }

  /* ---------------------------------------------------------------- foam rings on the surface */
  const RINGS = 8, rings = [];
  {
    const g = new THREE.PlaneGeometry(1, 1); g.rotateX(-Math.PI / 2);
    for (let i = 0; i < RINGS; i++) {
      const mat = new THREE.ShaderMaterial({ vertexShader: RING_VS, fragmentShader: RING_FS, transparent: true, depthWrite: false, fog: false, side: THREE.DoubleSide,
        uniforms: { uAge: { value: 9 }, uAmp: { value: 0 }, uLight: { value: light }, uSeed: { value: i * 7.3 } } });
      const m = new THREE.Mesh(g, mat); m.visible = false; m.renderOrder = 5; m.frustumCulled = false; scene.add(m);
      rings.push({ m, age: 9, amp: 0 });
    }
  }
  let ringSlot = 0;
  function ring(x, y, z, amp, size) {
    const r = rings[ringSlot]; ringSlot = (ringSlot + 1) % RINGS;
    r.age = 0; r.amp = amp; r.m.position.set(x, y + 0.014, z); r.m.scale.set(size, 1, size); r.m.visible = true; r.m.material.uniforms.uSeed.value = rng() * 50;
  }

  /* ---------------------------------------------------------------- lens drops (2D overlay) */
  const lens = document.getElementById('lens'), lctx = lens ? lens.getContext('2d') : null;
  const lensDrops = []; let lensDirty = false;
  function resize() {
    if (!lens) return;
    const dpr = Math.min(window.devicePixelRatio || 1, 2), w = stage.clientWidth, h = stage.clientHeight;
    lens.width = Math.max(1, Math.round(w * dpr)); lens.height = Math.max(1, Math.round(h * dpr)); lens._dpr = dpr; lensDirty = true;
  }
  function lensSplash(n, power) {
    if (!lens) return;
    const w = lens.width, h = lens.height, u = Math.min(w, h) / 720 * (lens._dpr || 1) * 1.2;
    for (let i = 0; i < n; i++) {
      const edge = rng() < 0.55;                                                  // most drops land in the lower half, a few higher up
      lensDrops.push({
        x: (0.06 + rng() * 0.88) * w, y: (edge ? 0.45 + rng() * 0.55 : 0.1 + rng() * 0.5) * h,
        r: (3 + rng() * 9 * Math.min(1.3, 0.6 + power)) * u, life: 1.8 + rng() * 2.2, max: 4, vy: 0, grav: 5 + rng() * 25, tr: [], delay: rng() * 0.12
      });
    }
    if (lensDrops.length > 80) lensDrops.splice(0, lensDrops.length - 80);
    lensDirty = true;
  }
  function drawLens(dt) {
    if (!lctx) return;
    if (!lensDrops.length) { if (lensDirty) { lctx.clearRect(0, 0, lens.width, lens.height); lensDirty = false; } return; }
    lctx.clearRect(0, 0, lens.width, lens.height); lensDirty = true;
    const bright = clamp(0.35 + uAmb.value, 0.3, 1.2);
    for (let i = lensDrops.length - 1; i >= 0; i--) {
      const d = lensDrops[i];
      if (d.delay > 0) { d.delay -= dt; continue; }
      d.life -= dt; if (d.life <= 0) { lensDrops.splice(i, 1); continue; }
      /* a drop clings, then slowly slides and leaves a thin streak */
      if (d.life < d.max * 0.55) { d.vy += d.grav * dt * (1 - d.r / (30 * (lens._dpr || 1))); d.y += d.vy * dt * 0.5; d.tr.push(d.y); if (d.tr.length > 14) d.tr.shift(); d.r *= 1 - dt * 0.12; }
      const a = Math.min(1, d.life / 0.9) * 0.95;
      if (d.tr.length > 1) { lctx.strokeStyle = `rgba(215,235,255,${0.10 * a})`; lctx.lineWidth = Math.max(1, d.r * 0.55); lctx.beginPath(); lctx.moveTo(d.x, d.tr[0]); lctx.lineTo(d.x, d.y); lctx.stroke(); }
      const g = lctx.createRadialGradient(d.x - d.r * 0.25, d.y - d.r * 0.3, d.r * 0.05, d.x, d.y, d.r);
      g.addColorStop(0, `rgba(235,245,255,${0.20 * a * bright})`);
      g.addColorStop(0.7, `rgba(190,215,235,${0.10 * a * bright})`);
      g.addColorStop(0.93, `rgba(20,40,60,${0.40 * a})`);
      g.addColorStop(1, `rgba(220,238,255,${0.34 * a * bright})`);
      lctx.fillStyle = g; lctx.beginPath(); lctx.ellipse(d.x, d.y, d.r, d.r * 1.12, 0, 0, TAU); lctx.fill();
      lctx.fillStyle = `rgba(255,255,255,${0.75 * a * bright})`; lctx.beginPath(); lctx.arc(d.x - d.r * 0.32, d.y - d.r * 0.38, Math.max(0.8, d.r * 0.2), 0, TAU); lctx.fill();
    }
  }

  /* ---------------------------------------------------------------- public: one wading event */
  function splash(ev) {
    const { x, z, y, power: p, type } = ev, fwdX = -Math.sin(camera.rotation.y), fwdZ = -Math.cos(camera.rotation.y);
    if (type === 'exit') {                                                         // water running off: a few drips and a ring
      for (let i = 0; i < 8; i++) { const a = rng() * TAU; emit(drops, x + Math.cos(a) * 0.2, y + 0.05, z + Math.sin(a) * 0.2, Math.cos(a) * 0.3, 0.8 + rng() * 0.8, Math.sin(a) * 0.3, 0.02 + rng() * 0.02, 1, y); }
      ring(x, y, z, 0.45, 1.6); return;
    }
    const big = type === 'enter';
    const n = Math.round((big ? 80 : 34) * p + 12);
    for (let i = 0; i < n; i++) {
      const a = rng() * TAU, crown = rng() < 0.45;                               // part of the spray is a thin "crown" thrown outward, the rest a column
      const h = crown ? (0.7 + rng() * 1.5) * p : rng() * 0.8 * p, up = (1.3 + Math.pow(rng(), 0.7) * (big ? 3.8 : 2.8)) * (0.55 + 0.6 * p);
      const rad = crown ? 0.28 : 0.08 * rng();
      emit(drops, x + Math.cos(a) * rad, y + 0.03, z + Math.sin(a) * rad,
        Math.cos(a) * h + fwdX * (0.5 + rng() * 1.2) * p, up, Math.sin(a) * h + fwdZ * (0.5 + rng() * 1.2) * p,
        0.013 + rng() * (big ? 0.03 : 0.024), 1.6, y);
    }
    for (let i = 0; i < (big ? 8 : 3); i++) {                                       // bigger blobs of water that hang a moment
      const a = rng() * TAU;
      emit(drops, x, y + 0.05, z, Math.cos(a) * 0.9 * p, 1.2 + rng() * 1.6, Math.sin(a) * 0.9 * p, 0.03 + rng() * 0.03, 1.4, y);
    }
    for (let i = 0; i < (big ? 7 : 2); i++) { const a = rng() * TAU; emit(mist, x + Math.cos(a) * 0.3, y + 0.1, z + Math.sin(a) * 0.3, Math.cos(a) * 0.5, 0.4 + rng() * 0.5, Math.sin(a) * 0.5, 0.22 + rng() * 0.2, 0.9 + rng() * 0.5, y, 1, 1.3); }
    ring(x, y, z, (big ? 1.0 : 0.62) * Math.min(1.2, p + 0.2), big ? 3.4 : 2.3);
    if (big) setTimeout(() => ring(x, y, z, 0.55, 2.8), 130);
    water.ripple(x, z, (big ? 1.5 : 0.8) * p, ev.time !== undefined ? ev.time : performance.now() / 1000);
    /* water on the "lens": big splashes and hard running steps spatter the screen */
    if (big) lensSplash(Math.round(5 + 9 * p), p);
    else if (ev.run || p > 0.62) lensSplash(1 + ((rng() * 3) | 0), p);
  }

  /* ---------------------------------------------------------------- waterfall spray + mist */
  const falls = [1.0, 2.8], poolPt = streamPointAt(0.4);
  let accSpray = 0, accMist = 0;
  function waterfall(dt, elapsed) {
    const cam = camera.position, c = streamPointAt(2);
    if (Math.hypot(cam.x - c.x, cam.z - c.z) > 85) return;
    const lq = 1; accSpray += dt * 70 * lq; accMist += dt * 11 * lq;
    while (accSpray >= 1) {
      accSpray -= 1;
      const L = falls[(rng() * falls.length) | 0] + (rng() - 0.5) * 0.5, p = streamPointAt(L), q = streamPointAt(L + 0.5), tx = q.x - p.x, tz = q.z - p.z, tl = Math.hypot(tx, tz) || 1, nx = -tz / tl, nz = tx / tl, o = (rng() - 0.5) * 2.2;
      const wy = waterYAt(L);
      emit(drops, p.x + nx * o, wy + 0.05, p.z + nz * o, (rng() - 0.5) * 0.7 - tx / tl * 0.3, 0.9 + rng() * 1.6, (rng() - 0.5) * 0.7 - tz / tl * 0.3, 0.018 + rng() * 0.03, 1.1, wy - 0.02, 0.9);
    }
    while (accMist >= 1) {
      accMist -= 1;
      const L = 0.2 + rng() * 3.4, p = streamPointAt(L), o = (rng() - 0.5) * 2.4, q = streamPointAt(L + 0.5), tx = q.x - p.x, tz = q.z - p.z, tl = Math.hypot(tx, tz) || 1;
      const wy = waterYAt(L), wx = Math.cos(wind.angle), wz = Math.sin(wind.angle);
      emit(mist, p.x - tz / tl * o, wy + 0.2, p.z + tx / tl * o, wx * 0.25 + (rng() - 0.5) * 0.2, 0.25 + rng() * 0.35, wz * 0.25 + (rng() - 0.5) * 0.2, 0.55 + rng() * 0.5, 2.4 + rng() * 1.6, wy, 1, 1.6);
    }
  }
  let waterYAt = L => 0;
  function setWaterProfile(fn) { waterYAt = fn; }

  function update(dt, elapsed) {
    refreshLight();
    waterfall(dt, elapsed);
    stepPool(drops, dt, 9.8, 0.6, elapsed);
    stepPool(mist, dt, 0, 0.5, elapsed);
    for (const r of rings) {
      if (!r.m.visible) continue;
      r.age += dt; const u = r.m.material.uniforms; u.uAge.value = r.age; u.uAmp.value = r.amp;
      if (r.age > 3.2) r.m.visible = false;
    }
    drawLens(dt);
  }
  function setView(heightPx, fovDeg) { uScale.value = heightPx / (2 * Math.tan(fovDeg * Math.PI / 360)); }
  resize();
  return { splash, update, resize, setView, setWaterProfile, lensSplash, stats: () => ({ drops: drops.life.filter(l => l > 0).length, mist: mist.life.filter(l => l > 0).length, lens: lensDrops.length, rings: rings.filter(r => r.m.visible).length }) };
}
