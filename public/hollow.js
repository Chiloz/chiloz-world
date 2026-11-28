/* hollow.js — THE HOLLOW: the creepy place in the far north-west woods. Dead trees, a graveyard behind a broken
   fence, a collapsed shack with one lit window, an old well, a stone circle, low drifting mist, wisps, eyes that blink
   in the dark and vanish when you get close, and now and then a noise. Everything is code-built (no downloads). */
/* global THREE */
import { mulberry32, TAU, clamp, smooth } from './config.js';
import { HOLLOW } from './wilds.js';

function canvasTex(w, h, draw) { const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d'), w, h); const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t; }
const softDot = (inner, outer) => canvasTex(64, 64, g => { const r = g.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, inner); r.addColorStop(1, outer); g.fillStyle = r; g.fillRect(0, 0, 64, 64); });

export function createHollow({ scene, terrainH, colliders, audio }) {
  const group = new THREE.Group(); group.name = 'hollow'; scene.add(group);
  const rng = mulberry32(131313);
  const lam = (c, o = {}) => new THREE.MeshLambertMaterial(Object.assign({ color: c }, o));
  const bark = lam(0x120e0c, { emissive: 0x050303 }), plank = lam(0x1e1612, { emissive: 0x080503 }), rot = lam(0x2b231f, { emissive: 0x0a0705 }), stone = lam(0x2c3228, { emissive: 0x0c0d09 }), iron = lam(0x1d1e21), moss = lam(0x3d4a2c, { emissive: 0x0b1006 });
  const buckets = new Map();
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler(), one = new THREE.Vector3(1, 1, 1), v3 = new THREE.Vector3();
  /* collect geometry per material, merge at the end: the whole place is a handful of draw calls */
  const put = (mat, geo, x, y, z, rx = 0, ry = 0, rz = 0) => {
    geo = geo.index ? geo.toNonIndexed() : geo;
    geo.applyMatrix4(m4.compose(v3.set(x, y, z), q.setFromEuler(e.set(rx, ry, rz)), one));
    (buckets.get(mat) || buckets.set(mat, []).get(mat)).push(geo);
  };
  const X = HOLLOW.x, Z = HOLLOW.z, H = (x, z) => terrainH(x, z);
  const block = (x, z, hx, hz) => colliders.push({ x0: x - hx, x1: x + hx, z0: z - hz, z1: z + hz });

  /* ---- twisted dead trees ---- */
  const up = new THREE.Vector3(0, 1, 0);
  function limb(from, dir, len, r, depth) {
    const to = from.clone().addScaledVector(dir, len);
    const g = new THREE.CylinderGeometry(r * 0.6, r, len, 5).toNonIndexed();
    const quat = new THREE.Quaternion().setFromUnitVectors(up, dir);
    g.applyMatrix4(m4.compose(from.clone().add(to).multiplyScalar(0.5), quat, one));
    (buckets.get(bark) || buckets.set(bark, []).get(bark)).push(g);
    if (depth <= 0) return;
    const kids = depth > 1 ? 3 : 2;
    for (let k = 0; k < kids; k++) {
      const d = dir.clone().add(new THREE.Vector3(rng() - 0.5, rng() * 0.5 - 0.15, rng() - 0.5).multiplyScalar(1.9)).normalize();
      limb(from.clone().lerp(to, 0.55 + rng() * 0.45), d, len * (0.55 + rng() * 0.25), r * 0.5, depth - 1);
    }
  }
  const deadTree = (x, z, s) => { limb(new THREE.Vector3(x, H(x, z) - 0.2, z), new THREE.Vector3((rng() - 0.5) * 0.35, 1, (rng() - 0.5) * 0.35).normalize(), 3.4 * s, 0.34 * s, 3); block(x, z, 0.3 * s, 0.3 * s); };
  for (let i = 0, n = 0; i < 300 && n < 34; i++) {
    const a = rng() * TAU, d = 14 + rng() * (HOLLOW.r - 12), x = X + Math.cos(a) * d, z = Z + Math.sin(a) * d;
    if ((x > X + 8 && Math.abs(z - Z) < 6) || z < -300) continue;      // leave the way in open (from the east, the town side)
    deadTree(x, z, 0.8 + rng() * 0.9); n++;
  }

  /* ---- graveyard (south of the middle) ---- */
  const G = { x: X - 6, z: Z + 14, hx: 10, hz: 7 };
  for (let row = 0; row < 3; row++) for (let col = 0; col < 5; col++) {
    const x = G.x - 7 + col * 3.5 + (rng() - 0.5), z = G.z - 4 + row * 3.8 + (rng() - 0.5), y = H(x, z), tilt = (rng() - 0.5) * 0.35, lean = (rng() - 0.5) * 0.25;
    if (rng() < 0.3) { put(stone, new THREE.BoxGeometry(0.16, 1.3, 0.16), x, y + 0.6, z, lean, 0, tilt); put(stone, new THREE.BoxGeometry(0.75, 0.16, 0.16), x - tilt * 0.35, y + 0.9, z + lean * 0.3, lean, 0, tilt); }
    else { put(stone, new THREE.BoxGeometry(0.75, 0.9, 0.18), x, y + 0.4, z, lean, 0, tilt); put(stone, new THREE.CylinderGeometry(0.375, 0.375, 0.18, 10, 1, false, -Math.PI / 2, Math.PI), x - tilt * 0.45, y + 0.85, z + lean * 0.45, lean - Math.PI / 2, 0, tilt); }
    put(rot, new THREE.BoxGeometry(0.9, 0.18, 1.8), x, y + 0.02, z + 1.1);
  }
  const post = (x, z) => { if (rng() < 0.14) return; const y = H(x, z), t = (rng() - 0.5) * 0.3; put(iron, new THREE.BoxGeometry(0.07, 1.2, 0.07), x, y + 0.55, z, 0, 0, t); put(iron, new THREE.ConeGeometry(0.07, 0.2, 4), x - t * 0.65, y + 1.24, z, 0, 0, t); };
  for (let x = -G.hx; x <= G.hx; x += 0.7) { post(G.x + x, G.z + G.hz); if (Math.abs(x) > 1.8) post(G.x + x, G.z - G.hz); }      // gap in the north side = the gate
  for (let z = -G.hz; z <= G.hz; z += 0.7) { post(G.x - G.hx, G.z + z); post(G.x + G.hx, G.z + z); }
  [-1.9, 1.9].forEach(dx => { put(stone, new THREE.BoxGeometry(0.5, 2.4, 0.5), G.x + dx, H(G.x + dx, G.z - G.hz) + 1.1, G.z - G.hz); block(G.x + dx, G.z - G.hz, 0.3, 0.3); });

  /* ---- the collapsed shack (north-east of the middle), door facing south ---- */
  const S = { x: X + 10, z: Z - 12 }, sy = Math.max(H(S.x - 3.5, S.z - 3), H(S.x + 3.5, S.z + 3), H(S.x, S.z));
  put(rot, new THREE.BoxGeometry(7.2, 1.2, 6.2), S.x, sy - 0.55, S.z);
  for (let i = 0; i < 14; i++) {                                                     // wall boards, some missing, all crooked
    const u = -3.25 + i * 0.5, h = 2.3 + rng() * 0.9;
    put(plank, new THREE.BoxGeometry(0.46, h, 0.12), S.x + u, sy + h / 2, S.z - 3, 0, 0, (rng() - 0.5) * 0.06);
    if (Math.abs(u) > 0.8) put(plank, new THREE.BoxGeometry(0.46, u > 2 ? 1.0 : h, 0.12), S.x + u, sy + (u > 2 ? 0.5 : h / 2), S.z + 3, 0, 0, (rng() - 0.5) * 0.08);
  }
  for (let i = 0; i < 12; i++) { const u = -2.75 + i * 0.5, h = 2.2 + rng() * 0.9; put(plank, new THREE.BoxGeometry(0.12, h, 0.46), S.x - 3.4, sy + h / 2, S.z + u); if (rng() > 0.25) put(plank, new THREE.BoxGeometry(0.12, h * 0.8, 0.46), S.x + 3.4, sy + h * 0.4, S.z + u); }
  put(rot, new THREE.BoxGeometry(4.4, 0.16, 7), S.x - 1.9, sy + 3.5, S.z, 0, 0, 0.5);                        // one half of the roof holds
  put(rot, new THREE.BoxGeometry(4.0, 0.16, 5), S.x + 2.6, sy + 1.9, S.z + 0.6, 0.15, 0.2, -1.0);             // the other has slid off
  put(rot, new THREE.BoxGeometry(0.18, 0.18, 7.4), S.x + 0.4, sy + 4.3, S.z, 0, 0, 0.2);
  block(S.x, S.z, 3.6, 3.2);
  const winMat = new THREE.MeshBasicMaterial({ color: 0xb7ff7a });
  const win = new THREE.Mesh(new THREE.PlaneGeometry(0.85, 0.75), winMat); win.position.set(S.x - 2.0, sy + 1.55, S.z + 3.09); group.add(win);
  [[0.85, 0.07], [0.07, 0.75]].forEach(([w, h]) => put(rot, new THREE.BoxGeometry(w, h, 0.04), S.x - 2.0, sy + 1.55, S.z + 3.11));   // window cross

  /* ---- the old well ---- */
  const W = { x: X - 12, z: Z - 9 }, wy = H(W.x, W.z);
  for (let i = 0; i < 12; i++) { const a = i / 12 * TAU; put(stone, new THREE.BoxGeometry(0.62, 0.95, 0.35), W.x + Math.cos(a) * 1.15, wy + 0.4, W.z + Math.sin(a) * 1.15, 0, -a + Math.PI / 2, 0); }
  [-1.2, 1.2].forEach(dx => put(plank, new THREE.BoxGeometry(0.16, 2.6, 0.16), W.x + dx, wy + 1.3, W.z));
  put(plank, new THREE.BoxGeometry(2.8, 0.16, 0.16), W.x, wy + 2.55, W.z); put(iron, new THREE.BoxGeometry(0.03, 1.1, 0.03), W.x, wy + 1.95, W.z); put(rot, new THREE.CylinderGeometry(0.22, 0.18, 0.36, 8), W.x, wy + 1.25, W.z);
  const hole = new THREE.Mesh(new THREE.CircleGeometry(1.0, 20), new THREE.MeshBasicMaterial({ color: 0x020303 })); hole.rotation.x = -Math.PI / 2; hole.position.set(W.x, wy + 0.55, W.z); group.add(hole);
  block(W.x, W.z, 1.35, 1.35);

  /* ---- stone circle in the middle, with a faint green glow ---- */
  for (let i = 0; i < 9; i++) { const a = i / 9 * TAU, x = X + Math.cos(a) * 5, z = Z + Math.sin(a) * 5, h = 1.4 + rng() * 1.3; put(stone, new THREE.BoxGeometry(0.8, h, 0.45), x, H(x, z) + h / 2 - 0.15, z, (rng() - 0.5) * 0.2, -a + Math.PI / 2, (rng() - 0.5) * 0.2); put(moss, new THREE.BoxGeometry(0.84, 0.22, 0.49), x, H(x, z) + 0.08, z, 0, -a + Math.PI / 2, 0); block(x, z, 0.35, 0.35); }
  const glowMat = new THREE.MeshBasicMaterial({ map: softDot('rgba(120,255,160,0.9)', 'rgba(120,255,160,0)'), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0.3 });
  const glow = new THREE.Mesh(new THREE.PlaneGeometry(10, 10), glowMat); glow.rotation.x = -Math.PI / 2; glow.position.set(X, H(X, Z) + 0.12, Z); group.add(glow);

  /* ---- way in: a leaning sign and two big dead trees as a gateway on the east edge ---- */
  const wx = X + HOLLOW.r - 3, wz = Z, signY = H(wx, wz);
  const tex = canvasTex(256, 128, g => { g.fillStyle = '#2d241d'; g.fillRect(0, 0, 256, 128); g.strokeStyle = '#141009'; g.lineWidth = 8; g.strokeRect(4, 4, 248, 120); g.fillStyle = '#d7d0bd'; g.textAlign = 'center'; g.font = 'bold 34px Georgia, serif'; g.fillText(HOLLOW.name, 128, 56, 236); g.fillStyle = '#c0392b'; g.font = 'italic 26px Georgia, serif'; g.fillText('turn back', 128, 98); });
  const sign = new THREE.Mesh(new THREE.PlaneGeometry(2.4, 1.2), new THREE.MeshBasicMaterial({ map: tex, side: THREE.DoubleSide })); sign.position.set(wx, signY + 1.7, wz + 3.2); sign.rotation.set(0, Math.PI / 2, 0.13); group.add(sign);
  put(plank, new THREE.BoxGeometry(0.14, 2.0, 0.14), wx - 0.08, signY + 0.9, wz + 3.2, 0, 0, 0.1);
  [-3, 3].forEach(dz => deadTree(wx - 1, wz + dz * 1.8, 1.25));

  buckets.forEach((list, mat) => {
    let n = 0; list.forEach(g => { n += g.attributes.position.count; });
    const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3); let o = 0;
    list.forEach(g => { pos.set(g.attributes.position.array, o); nor.set(g.attributes.normal.array, o); o += g.attributes.position.array.length; g.dispose(); });
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); g.computeBoundingSphere();
    const mesh = new THREE.Mesh(g, mat); mesh.castShadow = mesh.receiveShadow = true; group.add(mesh);
  });

  /* ---- mist, wisps, eyes ---- */
  const mistTex = softDot('rgba(200,225,210,0.55)', 'rgba(200,225,210,0)');
  const mist = Array.from({ length: 26 }, () => {
    const a = rng() * TAU, d = Math.sqrt(rng()) * HOLLOW.r, s = new THREE.Sprite(new THREE.SpriteMaterial({ map: mistTex, transparent: true, depthWrite: false, opacity: 0.4 }));
    s.userData = { x: X + Math.cos(a) * d, z: Z + Math.sin(a) * d, p: rng() * TAU }; s.scale.set(9 + rng() * 8, 2 + rng() * 1.5, 1); group.add(s); return s;
  });
  const wispTex = softDot('rgba(190,255,220,1)', 'rgba(60,255,160,0)');
  const wisps = Array.from({ length: 9 }, (_, i) => {
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: wispTex, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
    s.userData = { a: rng() * TAU, r: 4 + rng() * (HOLLOW.r - 10), sp: (rng() - 0.5) * 0.18, p: i * 1.7 }; s.scale.set(0.6, 0.6, 1); group.add(s); return s;
  });
  const eyeMat = new THREE.SpriteMaterial({ map: softDot('rgba(255,70,40,1)', 'rgba(255,20,0,0)'), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
  const eyes = Array.from({ length: 6 }, () => {
    const a = rng() * TAU, d = 16 + rng() * (HOLLOW.r - 18), pair = new THREE.Group();
    [-0.14, 0.14].forEach(dx => { const s = new THREE.Sprite(eyeMat); s.scale.set(0.16, 0.12, 1); s.position.x = dx; pair.add(s); });
    pair.position.set(X + Math.cos(a) * d, 0, Z + Math.sin(a) * d); pair.position.y = H(pair.position.x, pair.position.z) + 0.8 + rng() * 2.2; pair.userData.p = rng() * 9; group.add(pair); return pair;
  });
  const lantern = new THREE.PointLight(0xa9ff6e, 0, 16, 1.6); lantern.position.set(S.x - 2, sy + 1.6, S.z + 4); group.add(lantern);

  /* ---- the screen darkens at the edges as you walk in ---- */
  const veil = document.createElement('div');
  veil.setAttribute('aria-hidden', 'true');
  veil.style.cssText = 'position:fixed;inset:0;pointer-events:none;opacity:0;z-index:1;background:radial-gradient(ellipse at center,rgba(22,38,32,0.46) 25%,rgba(2,7,6,0.9) 100%)';
  document.body.appendChild(veil);

  /* ---- noises: wind moan, owl, creaking wood ---- */
  const tone = (ctx, out, t, { type = 'sine', from, to, dur, vol }) => {
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = type; o.frequency.setValueAtTime(from, t); o.frequency.exponentialRampToValueAtTime(to, t + dur);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + dur * 0.3); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g); g.connect(out); o.start(t); o.stop(t + dur + 0.05); o.onended = () => { o.disconnect(); g.disconnect(); };
  };
  const noises = [
    (ctx, out, b, t) => { tone(ctx, out, t, { from: 92, to: 58, dur: 4, vol: 0.16 }); tone(ctx, out, t, { from: 139, to: 88, dur: 4, vol: 0.07 }); },
    (ctx, out, b, t) => { tone(ctx, out, t, { from: 390, to: 330, dur: 0.45, vol: 0.12 }); tone(ctx, out, t + 0.7, { from: 360, to: 280, dur: 0.8, vol: 0.12 }); },
    (ctx, out, b, t) => { for (let i = 0; i < 7; i++) tone(ctx, out, t + i * 0.11, { type: 'sawtooth', from: 170 + i * 14, to: 120 + i * 9, dur: 0.1, vol: 0.025 }); }
  ];
  let nextNoise = 3, inside = 0, night = 0;

  return {
    group,
    spawn: { x: X + HOLLOW.r + 7, z: Z, yaw: Math.PI / 2, pitch: 0.02 },
    setNight(n) { night = n; },
    amount: () => inside,
    update(dt, t, cam) {
      const d = Math.hypot(cam.x - X, cam.z - Z);
      group.visible = d < 280;
      inside = 1 - smooth(HOLLOW.r - 6, HOLLOW.r + 16, d);
      veil.style.opacity = (inside * (1 - 0.3 * night)).toFixed(2);
      if (!group.visible) { lantern.intensity = 0; return; }
      mist.forEach(s => { const u = s.userData, x = u.x + Math.sin(t * 0.07 + u.p) * 4, z = u.z + Math.cos(t * 0.05 + u.p) * 4; s.position.set(x, H(x, z) + 0.7, z); s.material.opacity = (0.26 + 0.2 * night) * clamp((Math.hypot(cam.x - x, cam.z - z) - 3) / 7, 0, 1); });
      wisps.forEach(s => { const u = s.userData; u.a += u.sp * dt; const x = X + Math.cos(u.a) * u.r, z = Z + Math.sin(u.a) * u.r; s.position.set(x, H(x, z) + 1.4 + Math.sin(t * 1.3 + u.p) * 0.6, z); s.material.opacity = (0.25 + 0.75 * night) * (0.6 + 0.4 * Math.sin(t * 3 + u.p)); });
      eyes.forEach(p => { const near = Math.hypot(cam.x - p.position.x, cam.z - p.position.z) < 9; p.visible = !near && (night > 0.25 || inside > 0.5) && Math.sin(t * 0.37 + p.userData.p) > 0.1 && Math.sin(t * 2.9 + p.userData.p * 3) < 0.96; });
      const flicker = 0.75 + 0.25 * Math.sin(t * 13) * Math.sin(t * 5.3);
      winMat.color.setRGB(0.55 * flicker, 0.95 * flicker, 0.4 * flicker);
      lantern.intensity = (0.4 + 1.3 * night) * flicker * (d < 90 ? 1 : 0);
      glowMat.opacity = 0.14 + 0.3 * night + 0.06 * Math.sin(t * 0.9);
      if (inside > 0.4 && audio && (nextNoise -= dt) <= 0) { nextNoise = 5 + Math.random() * 8; audio.shot(noises[(Math.random() * noises.length) | 0], 'ambience'); }
    }
  };
}
