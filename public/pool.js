/* ==========================================================================
   pool.js — the pool: mosaic-tiled basin with animated caustics, a Fresnel water surface that reflects the real sky and the
   glowing house, eight underwater LED fixtures (cyan glow, light falloff computed per pixel), a warm LED line under the coping,
   light pools on the deck, steps, a stainless rail and two loungers.
   Day: sun caustics dancing on the tiles.  Night: the water glows turquoise from within and throws light over the deck.
   ========================================================================== */
/* global THREE */
import { SKYU, GLSL_SKY, GLSL_FOG } from './environment.js';
import { F, POOL } from './villaplan.js';
import { mx } from './mesher.js';

const COMMON = `
float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123); }
float caustic(vec2 p, float t){
  vec2 a = p*2.1 + vec2(t*0.21, t*0.17), b = p*3.3 - vec2(t*0.19, -t*0.23);
  float c1 = abs(sin(a.x + sin(a.y*1.3 + t*0.7)*1.4) * sin(a.y + sin(a.x*1.1 - t*0.5)*1.4));
  float c2 = abs(sin(b.x + sin(b.y*1.2 - t*0.6)*1.5) * sin(b.y + sin(b.x*0.9 + t*0.4)*1.5));
  return pow(1.0 - min(c1, c2), 6.0);
}`;

export function buildPool(ctx) {
  const { S, M, T, group, anim, nightFns, glowP, lightPool, box, villaToWorld, VILLA_Y } = ctx;
  const { x0, x1, z0, z1, floor: fy, water: wy, wall: wt } = POOL;
  const lights = [];

  /* underwater fixtures, in villa-local coordinates: [x, y, z, facing] (facing: +z / -z / +x) */
  const fx = [[0.4, -0.62, z0, 1], [3.7, -0.62, z0, 1], [7.0, -0.62, z0, 1], [9.6, -0.62, z0, 1], [1.5, -0.62, z1, -1], [4.8, -0.62, z1, -1], [8.1, -0.62, z1, -1], [x0, -0.62, (z0 + z1) / 2, 2]];
  const LW = fx.map(f => { const w = villaToWorld(f[0], f[2]); return new THREE.Vector3(w.x, VILLA_Y + f[1], w.z); });
  const U = {
    uTime: { value: 0 }, uNight: { value: 0 }, uWaterY: { value: wy }, uLW: { value: LW }, uLC: { value: new THREE.Color(0.35, 0.95, 1.0) },
    uWaterWY: { value: VILLA_Y + wy }
  };
  const uni = Object.assign({}, SKYU, U);

  /* ---------- tiled basin interior (custom shader; uses villa-local position for the tile grid) ---------- */
  const basinMat = new THREE.ShaderMaterial({
    uniforms: uni, side: THREE.DoubleSide,
    vertexShader: `varying vec3 vWPos; varying vec3 vWN; varying vec3 vLP; varying vec3 vLN;
      void main(){ vLP = position; vLN = normal; vec4 w = modelMatrix * vec4(position, 1.0); vWPos = w.xyz; vWN = normalize(mat3(modelMatrix) * normal); gl_Position = projectionMatrix * viewMatrix * w; }`,
    fragmentShader: `precision highp float; varying vec3 vWPos; varying vec3 vWN; varying vec3 vLP; varying vec3 vLN;
      uniform float uTime; uniform float uNight; uniform float uWaterY; uniform vec3 uLW[8]; uniform vec3 uLC; uniform vec3 uSunLight;
      ${GLSL_SKY}
      ${COMMON}
      void main(){
        vec3 N = normalize(vWN); if (!gl_FrontFacing) N = -N;
        vec3 LN = normalize(vLN), lp = vLP;
        vec2 uv = abs(LN.y) > 0.5 ? lp.xz : (abs(LN.x) > 0.5 ? lp.zy : lp.xy);
        float ts = 0.095; vec2 c = floor(uv / ts), f = fract(uv / ts);
        float g = smoothstep(0.0, 0.09, f.x) * smoothstep(0.0, 0.09, f.y) * smoothstep(1.0, 0.91, f.x) * smoothstep(1.0, 0.91, f.y);
        float hh = h21(c);
        vec3 tile = mix(vec3(0.62, 0.86, 0.90), vec3(0.50, 0.78, 0.86), hh) * (0.92 + 0.14 * h21(c + 7.3));
        tile *= 0.94 + 0.06 * sin(f.x * 3.1416) * sin(f.y * 3.1416);
        vec3 col = mix(vec3(0.60, 0.70, 0.72), tile, g);
        float depth = max(uWaterY - lp.y, 0.0);
        float sunUp = smoothstep(-0.04, 0.3, uSunDir.y);
        float dayL = 0.34 + 0.66 * sunUp * (0.55 + 0.45 * max(dot(N, uSunDir), 0.0));
        vec2 cp = abs(LN.y) > 0.5 ? lp.xz : (abs(LN.x) > 0.5 ? lp.zy : lp.xy);
        float cs = caustic(cp * 1.15 + lp.y * 0.35, uTime);
        float depthFade = exp(-depth * 0.55);
        vec3 lit = col * dayL * 0.78 + col * cs * sunUp * (0.6 + 0.9 * depthFade);
        /* the LED fixtures: inverse-square-ish falloff + a wall-wash lambert term, caustics ride on top at night */
        vec3 glow = vec3(0.0);
        for (int i = 0; i < 8; i++) {
          vec3 d = uLW[i] - vWPos; float dist2 = dot(d, d); vec3 L = d * inversesqrt(dist2 + 1e-4);
          float att = 1.0 / (1.0 + 0.55 * dist2);
          float lam = 0.22 + 0.78 * max(dot(N, L), 0.0);
          glow += uLC * att * lam;
        }
        lit += col * glow * uNight * 1.35 + glow * cs * uNight * 0.55 + col * 0.05 * uNight;
        float absb = 1.0 - exp(-depth * 0.46);
        vec3 deep = vec3(0.02, 0.36, 0.50) * (0.30 + 0.70 * dayL) + uLC * 0.10 * uNight * (0.5 + glow.g * 0.4);
        lit = mix(lit, deep, absb * 0.62);
        gl_FragColor = vec4(min(lit, vec3(1.6)), 1.0);
        ${GLSL_FOG}
      }`
  });
  basinMat.userData = { tile: 1, noShadow: true };

  /* ---------- the water surface ---------- */
  const waterMat = new THREE.ShaderMaterial({
    uniforms: uni, transparent: true, depthWrite: false, side: THREE.DoubleSide,
    vertexShader: `varying vec3 vWPos; void main(){ vec4 w = modelMatrix * vec4(position, 1.0); vWPos = w.xyz; gl_Position = projectionMatrix * viewMatrix * w; }`,
    fragmentShader: `precision highp float; varying vec3 vWPos;
      uniform float uTime; uniform float uNight; uniform vec3 uLW[8]; uniform vec3 uLC; uniform vec3 uSunLight;
      ${GLSL_SKY}
      ${COMMON}
      void main(){
        vec2 p = vWPos.xz; float t = uTime; vec2 g = vec2(0.0);
        const int NW = 5;
        for (int i = 0; i < NW; i++) {
          float fi = float(i); float a = 0.7 + fi * 1.37; vec2 dir = vec2(cos(a), sin(a));
          float k = 3.2 + fi * 2.9, w = 1.1 + fi * 0.55, amp = 0.0105 / (1.0 + fi * 0.9);
          g += dir * amp * k * cos(dot(dir, p) * k + w * t + fi * 2.0);
        }
        vec3 N = normalize(vec3(-g.x, 1.0, -g.y));
        vec3 V = normalize(vWPos - cameraPosition);
        float cosT = clamp(dot(N, -V), 0.0, 1.0);
        float F = 0.02 + 0.98 * pow(1.0 - cosT, 5.0);
        vec3 R = reflect(V, N); R.y = abs(R.y);
        vec3 refl = skyBase(normalize(vec3(R.x, max(R.y, 0.03), R.z)));
        float sg = pow(max(dot(R, uSunDir), 0.0), 300.0) * 16.0 + pow(max(dot(R, uSunDir), 0.0), 40.0) * 0.5;
        refl += uSunLight * 0.12 * sg * smoothstep(-0.02, 0.1, uSunDir.y);
        refl += uMoonGlow * pow(max(dot(R, uMoonDir), 0.0), 260.0) * 20.0;
        /* the lit house reflected in the water: a warm band toward the house (villa-local -z = world +z ... the rotation is a half turn) */
        vec3 Rl = vec3(-R.x, R.y, -R.z);
        float toHouse = smoothstep(0.0, 0.55, -Rl.z) * smoothstep(0.015, 0.09, R.y) * (1.0 - smoothstep(0.09, 0.5, R.y));
        refl += vec3(1.0, 0.68, 0.38) * toHouse * uNight * 0.9 * (0.55 + 0.45 * sin(vWPos.x * 7.0 + g.x * 90.0));
        float day = smoothstep(-0.05, 0.3, uSunDir.y);
        vec3 tint = vec3(0.05, 0.42, 0.52) * (0.35 + 0.65 * day) + uLC * 0.22 * uNight;
        vec3 col = mix(tint, refl, F);
        /* the pool lights glow up through the surface */
        vec3 halo = vec3(0.0);
        for (int i = 0; i < 8; i++) { vec2 d = vWPos.xz - uLW[i].xz; halo += uLC * exp(-dot(d, d) * 0.55); }
        float cs = caustic(p * 1.4 + g * 3.0, t);
        halo *= (0.55 + 0.9 * cs) * uNight;
        col += halo * 0.55;
        float a = clamp(0.20 + F * 0.9 + length(halo) * 0.35, 0.0, 0.96);
        gl_FragColor = vec4(col, a);
        ${GLSL_FOG}
      }`
  });
  waterMat.userData = { tile: 1, noShadow: true, order: 2 };

  /* basin geometry: floor, four walls (inner faces), steps */
  const B = (xa, xb, ya, yb, za, zb) => S.box(xa, xb, ya, yb, za, zb, basinMat);
  const top = F - 0.04;
  B(x0 - wt, x1 + wt, fy - 0.3, fy, z0 - wt, z1 + wt);                                                    // floor slab (inner face = floor)
  B(x0 - wt, x0, fy, top, z0 - wt, z1 + wt); B(x1, x1 + wt, fy, top, z0 - wt, z1 + wt);                   // end walls
  B(x0, x1, fy, top, z0 - wt, z0); B(x0, x1, fy, top, z1, z1 + wt);                                         // long walls
  for (let k = 1; k <= 3; k++) B(x1 - 0.45 * (4 - k), x1, fy, fy + 0.37 * k, z1 - 1.8, z1);               // three steps in the front-east corner
  /* the water surface */
  {
    const g = new THREE.PlaneGeometry(x1 - x0, z1 - z0); g.rotateX(-Math.PI / 2); g.translate((x0 + x1) / 2, wy, (z0 + z1) / 2);
    const m = new THREE.Mesh(g, waterMat); m.renderOrder = 2; group.add(m);
  }

  /* ---------- LED fixtures (emissive discs + sprites), the warm line under the coping, deck light pools ---------- */
  fx.forEach(([x, y, z, face]) => {
    const t = 0.035;
    if (face === 2) box(x, x + t, y - 0.11, y + 0.11, z - 0.11, z + 0.11, M.ledAqua);
    else box(x - 0.11, x + 0.11, y - 0.11, y + 0.11, face > 0 ? z : z - t, face > 0 ? z + t : z, M.ledAqua);
    glowP('m', x + (face === 2 ? 0.25 : 0), y, z + (face === 2 ? 0 : face * 0.25), 0x40f0ff, 0.9);
    glowP('l', x + (face === 2 ? 0.6 : 0), y, z + (face === 2 ? 0 : face * 0.6), 0x2ad8ff, 0.35);
  });
  {
    const lw = 0.025, y = F - 0.058;                                                                       // the line of light just above the water, all round
    box(x0, x1, y, y + lw, z0, z0 + 0.012, M.ledWhite); box(x0, x1, y, y + lw, z1 - 0.012, z1, M.ledWhite);
    box(x0, x0 + 0.012, y, y + lw, z0, z1, M.ledWhite); box(x1 - 0.012, x1, y, y + lw, z0, z1, M.ledWhite);
    for (let x = x0 + 1; x < x1; x += 2.4) { glowP('s', x, y, z0 + 0.05, 0xdff8ff, 0.6); glowP('s', x, y, z1 - 0.05, 0xdff8ff, 0.6); }
    // light spilling out over the deck
    for (let x = x0; x <= x1 + 0.1; x += 2.2) { lightPool(x, F, z0 - 0.7, 1.25, 0x58e8ff, 0.30); lightPool(x, F, z1 + 0.9, 1.25, 0x58e8ff, 0.30); }
    lightPool(x0 - 0.8, F, (z0 + z1) / 2, 1.3, 0x58e8ff, 0.3); lightPool(x1 + 0.9, F, (z0 + z1) / 2, 1.3, 0x58e8ff, 0.3);
  }

  /* ---------- stainless rail at the steps + two loungers on the front deck ---------- */
  {
    const rx = x1 - 0.18, rz = z1 - 1.6;
    [[rx, z1 - 0.05], [rx, rz]].forEach(([x, z]) => S.geo(new THREE.CylinderGeometry(0.022, 0.022, 1.0, 10), M.steel, mx(x, F + 0.46, z)));
    S.geo(new THREE.CylinderGeometry(0.022, 0.022, z1 - 0.05 - rz, 10), M.steel, mx(rx, F + 0.96, (z1 - 0.05 + rz) / 2, 0, 0, Math.PI / 2));
    S.geo(new THREE.TorusGeometry(0.0, 0.0, 2, 2), M.steel, mx(0, -9, 0));
    const lounger = (cx, cz) => {
      box(cx - 1.0, cx + 1.0, F + 0.18, F + 0.24, cz - 0.38, cz + 0.38, M.whiteMatte);
      for (const [dx, dz] of [[-0.9, -0.3], [0.9, -0.3], [-0.9, 0.3], [0.9, 0.3]]) box(cx + dx - 0.03, cx + dx + 0.03, F, F + 0.18, cz + dz - 0.03, cz + dz + 0.03, M.steel);
      S.geo(new THREE.BoxGeometry(1.25, 0.1, 0.72), M.fabricW, mx(cx - 0.35, F + 0.3, cz, 0, 0, 0)); S.geo(new THREE.BoxGeometry(0.8, 0.1, 0.72), M.fabricW, mx(cx + 0.55, F + 0.52, cz, 0, 0.0, 0.5));
      ctx.col(cx - 1.0, cx + 1.0, cz - 0.4, cz + 0.4, F, F + 0.8);
    };
    lounger(1.2, 11.93); lounger(5.4, 11.93);
    box(2.55, 3.15, F, F + 0.42, 11.7, 12.3, M.whiteMatte); ctx.col(2.55, 3.15, 11.7, 12.3, F, F + 0.42);
    S.geo(new THREE.CylinderGeometry(0.17, 0.17, 0.32, 18), M.potD, mx(2.85, F + 0.58, 12.0));
    // a tall potted topiary at each end of the front deck
    for (const px of [-3.4, 11.3]) { S.geo(new THREE.CylinderGeometry(0.34, 0.27, 0.62, 24), M.potD, mx(px, F + 0.31, 12.2)); S.geo(new THREE.CylinderGeometry(0.035, 0.05, 0.9, 8), M.trunk, mx(px, F + 1.05, 12.2)); S.geo(new THREE.IcosahedronGeometry(0.46, 3), M.hedge, mx(px, F + 1.78, 12.2)); ctx.col(px - 0.35, px + 0.35, 11.85, 12.55, F, F + 2); }
  }

  /* ---------- point light + animation ---------- */
  const pl = new THREE.PointLight(0x55e6ff, 0, 11, 1.5); pl.position.set((x0 + x1) / 2, -0.35, (z0 + z1) / 2); pl.userData = { day: 0.0, night: 2.3 }; group.add(pl); lights.push(pl);
  const pl2 = new THREE.PointLight(0x55e6ff, 0, 7, 1.6); pl2.position.set((x0 + x1) / 2, 0.9, z0 - 0.8); pl2.userData = { day: 0.0, night: 0.9 }; group.add(pl2); lights.push(pl2);
  nightFns.push(n => { U.uNight.value = n; });
  anim.push((t, dt, near) => { if (near) U.uTime.value = t; });
  return { lights, uniforms: U, basinMat, waterMat };
}
