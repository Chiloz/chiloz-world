/* ==========================================================================
   rain.js — rain you can see: a box of falling streaks that follows the camera.

   One THREE.LineSegments (one draw call, none at all when it is dry). Each streak is two vertices; the vertex shader makes it fall,
   wraps it round the camera box, leans it with the wind and fades it with distance, so there is nothing to update on the CPU
   except four uniforms. Streak count comes from quality.js (rain: 700 / 1600 / 3200). Indoors the streaks fade out (you see rain
   through a window only as the sky + sound, not as streaks inside the room).
   ========================================================================== */
/* global THREE */
import { mulberry32 } from './config.js';

const BOX = 15, HEIGHT = 13;           // metres: half-width of the box round the camera, and its height

export function createRain({ scene, SKYU, wind }) {
  const u = { uTime: SKYU.uTime, uCam: { value: new THREE.Vector3() }, uAmount: { value: 0 }, uLean: { value: new THREE.Vector2(0.1, 0) }, uLight: { value: 1 }, uFogK: SKYU.uFog, uBox: { value: BOX }, uH: { value: HEIGHT } };
  const mat = new THREE.ShaderMaterial({
    uniforms: u, transparent: true, depthWrite: false, fog: false,
    vertexShader: `
      attribute vec3 aBase; attribute float aEnd; attribute float aSeed;
      uniform float uTime; uniform vec3 uCam; uniform float uAmount; uniform vec2 uLean; uniform float uBox; uniform float uH; uniform float uFogK;
      varying float vA;
      void main(){
        float speed = 8.5 + 3.0*aSeed;
        float y = mod(aBase.y - uTime*speed, uH);
        vec2 xz = aBase.xz + uLean*(uH - y)*0.9;                         // streaks lean downwind
        vec3 rel = vec3(xz.x, y, xz.y) + vec3(0.0, -1.0, 0.0);
        rel.xz = mod(rel.xz - uCam.xz + uBox, 2.0*uBox) - uBox;          // wrap round the camera
        vec3 p = vec3(uCam.x + rel.x, uCam.y + rel.y - 0.5*uH + 2.0, uCam.z + rel.z);
        float len = 0.55 + 0.35*aSeed;
        p -= vec3(uLean.x, 0.0, uLean.y) * aEnd * len * 0.9; p.y -= aEnd * len;   // the tail trails up-wind
        float d = length(p - uCam);
        float edge = 1.0 - smoothstep(uBox*0.55, uBox, d);
        float live = step(aSeed, uAmount + 0.08);                       // heavier rain switches more streaks on
        vA = edge * live * (1.0 - 0.55*aEnd) * smoothstep(0.35, 1.0, 0.35 + uAmount);
        gl_Position = projectionMatrix * viewMatrix * vec4(p, 1.0);
      }`,
    fragmentShader: `
      precision highp float; uniform float uLight; uniform float uAmount; varying float vA;
      void main(){ gl_FragColor = vec4(vec3(0.74, 0.80, 0.90) * uLight, vA * (0.16 + 0.22*uAmount)); }`
  });
  let mesh = null, count = 0, indoor = 0, amount = 0;
  function build(n) {
    if (mesh) { scene.remove(mesh); mesh.geometry.dispose(); }
    count = n;
    const rng = mulberry32(2024), base = new Float32Array(n * 2 * 3), end = new Float32Array(n * 2), seed = new Float32Array(n * 2), pos = new Float32Array(n * 2 * 3);
    for (let i = 0; i < n; i++) {
      const x = (rng() * 2 - 1) * BOX, y = rng() * HEIGHT, z = (rng() * 2 - 1) * BOX, sd = rng();
      for (let k = 0; k < 2; k++) { const j = i * 2 + k; base.set([x, y, z], j * 3); end[j] = k; seed[j] = sd; }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('aBase', new THREE.BufferAttribute(base, 3));
    g.setAttribute('aEnd', new THREE.BufferAttribute(end, 1)); g.setAttribute('aSeed', new THREE.BufferAttribute(seed, 1));
    mesh = new THREE.LineSegments(g, mat); mesh.frustumCulled = false; mesh.renderOrder = 5; mesh.visible = amount * (1 - indoor) > 0.01; scene.add(mesh);
  }
  function refresh() { const a = amount * (1 - indoor); u.uAmount.value = a; if (mesh) mesh.visible = a > 0.01; }
  return {
    setCount: n => { n = Math.max(0, Math.round(n)); if (n !== count) build(n); },
    /* amount 0..1 (rain intensity), indoor 0..1, light 0..1 (how bright the day is: rain is nearly invisible at night) */
    set(a, ind, light) { amount = a; indoor = ind; u.uLight.value = 0.22 + 0.78 * light; refresh(); },
    update(camPos) {
      if (!mesh || !mesh.visible) return;
      u.uCam.value.copy(camPos);
      const ang = wind.angle, s = Math.min(1.6, wind.strength);
      u.uLean.value.set(Math.cos(ang) * 0.10 * s, Math.sin(ang) * 0.10 * s);     // a gentle lean; gales lean it more
    },
    get count() { return count; }, get visible() { return !!(mesh && mesh.visible); }
  };
}
