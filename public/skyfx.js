/* ==========================================================================
   skyfx.js — the night sky's furniture: 5,044 real stars, the five naked-eye planets, and optional constellation guides.

   * Stars are ONE THREE.Points object (one draw call). Positions are the catalogue's J2000 RA/Dec, rotated every few seconds by astro.js's
     celestial matrix, so they stand exactly where Lusaka's sky puts them: the Southern Cross low in the south, Orion upside down, the
     Milky Way's bright core overhead in the southern winter. Size and brightness come from the magnitude, colour from B-V.
   * The vertex shader fades each star by how dark the sky is right now (SKYU.uStarLimit: twilight, moonlight), by atmosphere near the horizon,
     twinkles it more near the horizon, and the fragment shader lets clouds hide it with the very same cloud picture the sky dome uses.
   * Planets are a second 5-point cloud in world space (positions come from astro.js each time the sun moves a little).
   * Guides (Settings -> Night sky) draw the stick-figure constellations as LineSegments and put small DOM labels on the named stars and
     constellations that are in view. Off by default; costs nothing when off.
   * Star count by tier comes from quality.js (starMag): Low 5.0 (~1,600 stars), Medium 5.7, High 6.1 (all).

   Data (public/assets, made by tools/buildsky.py): stars.bin, constellations.json, stars.names.json.
   ========================================================================== */
/* global THREE */
import { skyAt, starAltAz, altAz, DEG } from './astro.js';

const R = 900;                       // radius of the star sphere (inside the sky dome, which is 1000)

export async function loadSkyData(base = 'assets/') {
  const get = (n, kind) => fetch(base + n).then(r => { if (!r.ok) throw new Error(n + ' ' + r.status); return kind === 'buf' ? r.arrayBuffer() : r.json(); });
  try {
    const [buf, lines, names] = await Promise.all([get('stars.bin', 'buf'), get('constellations.json'), get('stars.names.json')]);
    return { buf, lines: lines.lines, names: names.stars, constellations: names.constellations };
  } catch (e) { console.warn('skyfx: sky data missing, the night sky will be empty', e); return null; }
}

/* B-V colour index -> a gentle RGB (blue-white .. white .. yellow .. orange .. red) */
function bvColour(bv) {
  const stops = [[-0.3, 0.66, 0.78, 1.0], [0.0, 0.82, 0.88, 1.0], [0.35, 1.0, 0.98, 0.94], [0.65, 1.0, 0.93, 0.78], [1.0, 1.0, 0.82, 0.60], [1.5, 1.0, 0.68, 0.45], [2.0, 1.0, 0.55, 0.38]];
  if (bv <= stops[0][0]) return stops[0].slice(1);
  for (let i = 1; i < stops.length; i++) if (bv <= stops[i][0]) { const a = stops[i - 1], b = stops[i], f = (bv - a[0]) / (b[0] - a[0]); return [a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f]; }
  return stops[stops.length - 1].slice(1);
}
const PLANET_COL = { Mercury: [0.85, 0.82, 0.78], Venus: [1.0, 0.97, 0.88], Mars: [1.0, 0.62, 0.42], Jupiter: [1.0, 0.93, 0.80], Saturn: [1.0, 0.90, 0.68] };

/* one shader pair for stars, planets and guide lines; the cloud lookup is the sky dome's own */
const COMMON_VS = `
  attribute float aMag; attribute vec3 aCol; attribute float aSeed;
  uniform float uTime; uniform float uPx; uniform float uStarLimit; uniform float uMoonWash; uniform vec3 uMoonDir; uniform float uTwinkle; uniform float uBoost;
  varying vec3 vCol; varying float vAlpha; varying vec3 vDir;
  void main(){
    vec4 wp = modelMatrix * vec4(position, 1.0);
    vec3 d = normalize(wp.xyz - cameraPosition);
    float alt = d.y;
    float vis = clamp((uStarLimit - aMag)*0.75 + 0.06, 0.0, 1.0);
    vis *= 1.0 - uMoonWash*0.85*exp(-acos(clamp(dot(d, uMoonDir), -1.0, 1.0))*5.0);     // moonlight drowns its neighbours
    vis *= smoothstep(-0.01, 0.16, alt) * mix(0.45, 1.0, smoothstep(0.0, 0.45, alt));      // atmosphere
    float tw = 1.0 + uTwinkle*(0.10 + 0.40*(1.0 - clamp(alt*2.2, 0.0, 1.0)))*sin(uTime*(1.8 + aSeed*5.0) + aSeed*61.0);
    float size = clamp(1.45 + (6.6 - aMag)*0.42, 1.4, 6.8) * uBoost;
    vAlpha = clamp(0.48 + (6.6 - aMag)*0.17, 0.45, 1.0) * vis * tw;
    vCol = aCol; vDir = d;
    gl_PointSize = size * uPx;
    gl_Position = (projectionMatrix * viewMatrix * wp).xyww;                 // pinned to the far plane like the sky dome: hills and trees hide stars
  }`;
const COMMON_FS = `
  precision highp float;
  uniform sampler2D uCloudTex; uniform float uTime; uniform float uCover; uniform float uCloudAmt;
  varying vec3 vCol; varying float vAlpha; varying vec3 vDir;
  float cloudHide(vec3 d){
    float ch = max(d.y, 0.0);
    vec2 cuv = d.xz/(ch + 0.22)*0.42 + vec2(uTime*0.004, uTime*0.0016);
    return clamp(texture2D(uCloudTex, cuv).g + (uCover - 0.4)*2.2, 0.0, 1.0) * smoothstep(0.0, 0.22, ch) * uCloudAmt;
  }
  void main(){
    vec2 q = gl_PointCoord - 0.5; float r = length(q)*2.0;
    float a = 1.0 - smoothstep(0.0, 1.0, r); a *= a;
    float hide = 1.0 - cloudHide(normalize(vDir));
    gl_FragColor = vec4(vCol, a * vAlpha * hide);
  }`;
const LINE_VS = `
  uniform float uStarLimit; uniform float uLineAmt; varying float vAlpha; varying vec3 vDir;
  void main(){
    vec4 wp = modelMatrix * vec4(position, 1.0); vec3 d = normalize(wp.xyz - cameraPosition);
    vDir = d; vAlpha = uLineAmt * smoothstep(-1.0, 4.0, uStarLimit) * smoothstep(0.0, 0.12, d.y);
    gl_Position = (projectionMatrix * viewMatrix * wp).xyww;
  }`;
const LINE_FS = `
  precision highp float;
  uniform sampler2D uCloudTex; uniform float uTime; uniform float uCover; uniform float uCloudAmt;
  varying float vAlpha; varying vec3 vDir;
  void main(){
    vec3 d = normalize(vDir); float ch = max(d.y, 0.0);
    vec2 cuv = d.xz/(ch + 0.22)*0.42 + vec2(uTime*0.004, uTime*0.0016);
    float hide = 1.0 - clamp(texture2D(uCloudTex, cuv).g + (uCover - 0.4)*2.2, 0.0, 1.0) * smoothstep(0.0, 0.22, ch) * uCloudAmt;
    gl_FragColor = vec4(0.45, 0.62, 1.0, 0.30 * vAlpha * hide);
  }`;

export function createSkyFx({ scene, camera, renderer, SKYU, data, overlayParent = document.body }) {
  const fx = { guides: false, starMag: 6.1, nStars: 0, ready: !!data };
  let stars = null, planets = null, lines = null, sortedMags = null, lastSky = null, labelEls = null, labelT = 0;
  const mats = [];
  const shared = () => ({
    uTime: SKYU.uTime, uStarLimit: SKYU.uStarLimit, uMoonWash: SKYU.uMoonWash, uMoonDir: SKYU.uMoonDir, uCloudTex: SKYU.uCloudTex, uCover: SKYU.uCover, uCloudAmt: SKYU.uCloudAmt,
    uPx: { value: 1 }, uTwinkle: { value: 1 }, uBoost: { value: 1 }
  });

  if (data) {
    const n = data.buf.byteLength / 6, dv = new DataView(data.buf), recs = new Array(n);
    for (let i = 0; i < n; i++) recs[i] = { ra: dv.getUint16(i * 6, true) / 65535 * 360, dec: dv.getUint16(i * 6 + 2, true) / 65535 * 180 - 90, mag: dv.getUint8(i * 6 + 4) / 20 - 2, bv: dv.getUint8(i * 6 + 5) / 95 - 0.5, i };
    recs.sort((a, b) => a.mag - b.mag);                           // brightest first, so a tier is just a draw range
    const pos = new Float32Array(n * 3), col = new Float32Array(n * 3), mag = new Float32Array(n), seed = new Float32Array(n);
    sortedMags = new Float32Array(n);
    recs.forEach((r, k) => {
      const ra = r.ra * DEG, de = r.dec * DEG;
      pos[k * 3] = Math.cos(de) * Math.cos(ra) * R; pos[k * 3 + 1] = Math.cos(de) * Math.sin(ra) * R; pos[k * 3 + 2] = Math.sin(de) * R;     // J2000 equatorial (x to RA 0h, z to the north celestial pole)
      const c = bvColour(r.bv); col.set(c, k * 3); mag[k] = r.mag; sortedMags[k] = r.mag; seed[k] = (r.i * 0.6180339887) % 1;
    });
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('aCol', new THREE.BufferAttribute(col, 3));
    g.setAttribute('aMag', new THREE.BufferAttribute(mag, 1)); g.setAttribute('aSeed', new THREE.BufferAttribute(seed, 1));
    const m = new THREE.ShaderMaterial({ uniforms: shared(), vertexShader: COMMON_VS, fragmentShader: COMMON_FS, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false });
    mats.push(m);
    stars = new THREE.Points(g, m); stars.frustumCulled = false; stars.renderOrder = -9; stars.matrixAutoUpdate = false; scene.add(stars);
    fx.nStars = n;
  }
  {   /* planets */
    const g = new THREE.BufferGeometry(), pos = new Float32Array(15), col = new Float32Array(15), mag = new Float32Array(5), seed = new Float32Array(5);
    ['Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn'].forEach((nm, i) => { col.set(PLANET_COL[nm], i * 3); seed[i] = 0.5; mag[i] = 0; });
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('aCol', new THREE.BufferAttribute(col, 3));
    g.setAttribute('aMag', new THREE.BufferAttribute(mag, 1)); g.setAttribute('aSeed', new THREE.BufferAttribute(seed, 1));
    const m = new THREE.ShaderMaterial({ uniforms: shared(), vertexShader: COMMON_VS, fragmentShader: COMMON_FS, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false });
    m.uniforms.uTwinkle.value = 0.25; m.uniforms.uBoost.value = 1.25; mats.push(m);
    planets = new THREE.Points(g, m); planets.frustumCulled = false; planets.renderOrder = -9; scene.add(planets);
  }

  /* ---- guides ---- */
  function buildLines() {
    if (lines || !data) return;
    const seg = [];
    data.lines.forEach(pl => { for (let i = 0; i + 3 < pl.length; i += 2) seg.push(pl[i], pl[i + 1], pl[i + 2], pl[i + 3]); });
    const pos = new Float32Array(seg.length / 2 * 3);
    for (let i = 0, k = 0; i < seg.length; i += 2, k += 3) { const ra = seg[i] * DEG, de = seg[i + 1] * DEG; pos[k] = Math.cos(de) * Math.cos(ra) * R; pos[k + 1] = Math.cos(de) * Math.sin(ra) * R; pos[k + 2] = Math.sin(de) * R; }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    const m = new THREE.ShaderMaterial({ uniforms: Object.assign(shared(), { uLineAmt: { value: 1 } }), vertexShader: LINE_VS, fragmentShader: LINE_FS, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, fog: false });
    lines = new THREE.LineSegments(g, m); lines.frustumCulled = false; lines.renderOrder = -9; lines.matrixAutoUpdate = false; scene.add(lines);
  }
  function buildLabels() {
    if (labelEls || !data) return;
    const root = document.createElement('div'); root.id = 'skyLabels'; root.setAttribute('aria-hidden', 'true'); overlayParent.appendChild(root);
    const mk = (cls, text, ra, dec) => { const el = document.createElement('span'); el.className = cls; el.textContent = text; el.hidden = true; root.appendChild(el); return { el, ra, dec, text, star: cls === 'sl-star' }; };
    labelEls = { root, items: [].concat(data.names.filter(n => n[3] < 2.3).map(n => mk('sl-star', n[0], n[1], n[2])), data.constellations.map(c => mk('sl-con', c[0], c[2], c[3]))) };
  }
  fx.setGuides = on => {
    fx.guides = !!on;
    if (on) { buildLines(); buildLabels(); }
    if (lines) lines.visible = fx.guides;
    if (labelEls) labelEls.root.style.display = fx.guides ? '' : 'none';
  };

  /* ---- per frame / per sun-move ---- */
  const e = new Float32Array(16);
  function setRotation(cel) {                                     // 3x3 row-major -> the star cloud's matrix (column-major 4x4), keeping its translation
    if (!stars) return;
    const m = stars.matrix.elements;
    m[0] = cel[0]; m[1] = cel[3]; m[2] = cel[6]; m[4] = cel[1]; m[5] = cel[4]; m[6] = cel[7]; m[8] = cel[2]; m[9] = cel[5]; m[10] = cel[8];
    m[3] = m[7] = m[11] = 0; m[15] = 1;
    if (lines) { const l = lines.matrix.elements; for (let i = 0; i < 16; i++) l[i] = m[i]; }
    stars.matrixWorldNeedsUpdate = true; if (lines) lines.matrixWorldNeedsUpdate = true;
  }
  fx.update = sky => {                                             // call when the sky moved (astro.skyAt result)
    lastSky = sky; setRotation(sky.cel);
    const pa = planets.geometry.attributes, p = pa.position.array, mg = pa.aMag.array;
    sky.planets.forEach((b, i) => { p[i * 3] = b.w[0] * R; p[i * 3 + 1] = b.w[1] * R; p[i * 3 + 2] = b.w[2] * R; mg[i] = b.mag; });
    pa.position.needsUpdate = true; pa.aMag.needsUpdate = true;
  };
  fx.frame = (dt, camPos) => {                                     // every frame: follow the camera (the sky is infinitely far)
    const t = [camPos.x, camPos.y, camPos.z];
    if (stars) { const m = stars.matrix.elements; m[12] = t[0]; m[13] = t[1]; m[14] = t[2]; stars.matrixWorldNeedsUpdate = true; }
    if (lines) { const m = lines.matrix.elements; m[12] = t[0]; m[13] = t[1]; m[14] = t[2]; lines.matrixWorldNeedsUpdate = true; }
    planets.position.copy(camPos);
    if (fx.guides && labelEls && lastSky) { labelT -= dt; if (labelT <= 0) { labelT = 0.12; placeLabels(); } }
  };
  const v = new THREE.Vector3();
  function placeLabels() {
    const w = innerWidth, h = innerHeight, it = labelEls.items, cel = lastSky.cel; let shown = 0;
    for (let i = 0; i < it.length; i++) {
      const L = it[i], ra = L.ra * DEG, de = L.dec * DEG, x = Math.cos(de) * Math.cos(ra), y = Math.cos(de) * Math.sin(ra), z = Math.sin(de);
      const wx = cel[0] * x + cel[1] * y + cel[2] * z, wy = cel[3] * x + cel[4] * y + cel[5] * z, wz = cel[6] * x + cel[7] * y + cel[8] * z;
      let ok = wy > 0.03 && shown < 40;
      if (ok) {
        v.set(camera.position.x + wx * 100, camera.position.y + wy * 100, camera.position.z + wz * 100).project(camera);
        ok = v.z < 1 && Math.abs(v.x) < 1.02 && Math.abs(v.y) < 1.02;
        if (ok) { L.el.style.transform = `translate(${((v.x + 1) / 2 * w).toFixed(0)}px, ${((1 - v.y) / 2 * h).toFixed(0)}px)`; shown++; }
      }
      if (L.el.hidden === ok) L.el.hidden = !ok;
    }
  }
  fx.setQuality = c => {                                           // c = settings from quality.js: starMag, tier
    fx.starMag = c.starMag || 6.1;
    if (stars) { let n = 0; while (n < sortedMags.length && sortedMags[n] <= fx.starMag) n++; stars.geometry.setDrawRange(0, n); fx.nDrawn = n; }
    const px = Math.max(1, Math.min(2, renderer.getPixelRatio()));
    mats.forEach(m => { m.uniforms.uPx.value = px; m.uniforms.uTwinkle.value = c.tier === 0 ? 0.6 : 1; });
    planets.material.uniforms.uTwinkle.value = 0.25;
  };
  /* console helper: where is it right now?  meadow.sky.find('Canopus') / 'moon' / 'Venus' */
  fx.find = (name) => {
    if (!lastSky) return null; const k = String(name).toLowerCase();
    if (k === 'sun') return { alt: lastSky.sun.alt, az: lastSky.sun.az };
    if (k === 'moon') return { alt: lastSky.moon.alt, az: lastSky.moon.az, illum: lastSky.moon.illum };
    const p = lastSky.planets.find(b => b.name.toLowerCase() === k); if (p) return { alt: p.alt, az: p.az, mag: p.mag };
    const s = data && data.names.find(n => n[0].toLowerCase() === k); if (s) return Object.assign({ mag: s[3] }, starAltAz(s[1], s[2], lastSky));
    return null;
  };
  fx.stats = () => ({ stars: fx.nStars, drawn: fx.nDrawn || 0, guides: fx.guides, loaded: !!data });
  return fx;
}
