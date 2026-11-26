/* ==========================================================================
   leaves.js — leaves that fall from the trees, flutter down, drift on the wind and skitter
   along the ground.

   Leaves are shed from the actual crowns published by trees.js, all the time (a trickle even in
   calm air) and in bursts when it is windy. One InstancedMesh holds a pool of leaves; only the
   ones near the camera are simulated, so it stays cheap.

   Each airborne leaf is a tiny physical model:
     - it relaxes towards the local air velocity = the weather's wind (same direction, strength and
       gust formula as grass and trees) + a swirl of turbulence + a weaker wind close to the ground;
     - it sinks at its own terminal speed, but a flutter phase makes it rock side to side, swing
       sideways and surge up and down, the way a leaf really falls (not a straight drop);
     - stronger wind makes it tumble more and spin.
   On landing it lies flat for 30-75 s. In strong gusts ground leaves slide and roll along the wind,
   and a hard gust can pick them up again. Leaves that blow into the house are removed.
   ========================================================================== */
/* global THREE */
import { TAU, HOUSE, houseBox, clamp, mulberry32 } from './config.js';
import { wind } from './environment.js';
import { PAINT, drawLeaf, patchTreeMaterial } from './trees.js';

const HB = houseBox(0, 0, 9.8, 10.4);           // house body in world space
const inHouse = (x, z) => Math.abs(x - HB.x) < HB.hx + 0.35 && Math.abs(z - HB.z) < HB.hz + 0.35;
const lin = hex => { const c = new THREE.Color(hex).convertSRGBToLinear(); return [c.r, c.g, c.b]; };

/* 4 x 2 atlas of grey leaf shapes (tinted per leaf by instance colour):
   0 oak  1 maple  2 ovate  3 narrow  4 jacaranda blossom  5 long glossy  6 needles  7 palm frond piece */
function makeAtlas() {
  const c = document.createElement('canvas'); c.width = 1024; c.height = 512;
  const g = c.getContext('2d'), base = '#b9b9b9';
  const tile = (i, fn) => {
    g.save(); g.translate((i % 4) * 256, (1 - (i >> 2)) * 256); g.beginPath(); g.rect(0, 0, 256, 256); g.clip(); fn(); g.restore();
  };
  tile(0, () => drawLeaf(g, 'oak', 128, 238, 0, 218, 104, base, 1.25, 0.85));
  tile(1, () => drawLeaf(g, 'maple', 128, 240, 0, 224, 118, base, 1.25, 0.85));
  tile(2, () => drawLeaf(g, 'ovate', 128, 240, 0, 224, 92, base, 1.25, 0.85));
  tile(3, () => drawLeaf(g, 'lance', 128, 244, 0, 236, 46, base, 1.25, 0.85));
  tile(4, () => {                                     // a trumpet-shaped blossom, seen from the side
    const gr = g.createLinearGradient(0, 220, 0, 40); gr.addColorStop(0, '#8e8e8e'); gr.addColorStop(0.5, '#d2d2d2'); gr.addColorStop(1, '#f4f4f4');
    g.fillStyle = gr; g.beginPath(); g.moveTo(112, 236); g.bezierCurveTo(70, 190, 58, 90, 96, 40); g.lineTo(160, 40); g.bezierCurveTo(198, 90, 186, 190, 144, 236); g.closePath(); g.fill();
    g.strokeStyle = 'rgba(0,0,0,0.25)'; g.lineWidth = 3; g.stroke();
  });
  tile(5, () => drawLeaf(g, 'lance', 128, 246, 0, 240, 56, base, 1.25, 0.8));
  tile(6, () => { g.lineCap = 'round'; for (let k = 0; k < 11; k++) { const a = -Math.PI / 2 + (k - 5) * 0.11; g.strokeStyle = k % 2 ? '#d8d8d8' : '#a8a8a8'; g.lineWidth = 7; g.beginPath(); g.moveTo(128, 246); g.lineTo(128 + Math.cos(a) * 224, 246 + Math.sin(a) * 224); g.stroke(); } });
  tile(7, () => PAINT.frond(g, { pal: ['#c4c4c4', '#a8a8a8'] }, mulberry32(5)));
  // same transparent-texel colour fill as trees.js, rows flipped so tile row 0 is the bottom
  const w = c.width, h = c.height, src = g.getImageData(0, 0, w, h).data, out = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const s = (y * w + x) * 4, d = ((h - 1 - y) * w + x) * 4, a = src[s + 3];
    if (a < 200) { out[d] = out[d + 1] = out[d + 2] = 190; } else { out[d] = src[s]; out[d + 1] = src[s + 1]; out[d + 2] = src[s + 2]; }
    out[d + 3] = a;
  }
  const t = new THREE.DataTexture(out, w, h, THREE.RGBAFormat);
  t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.magFilter = THREE.LinearFilter; t.anisotropy = 4; t.needsUpdate = true;
  return t;
}

export function createLeaves({ scene, trees, terrainH, coarse = false }) {
  const N = coarse ? 380 : 900;
  let cap = N;
  const rng = mulberry32(424242), rnd = rng;

  /* geometry: a slightly cupped leaf lying flat in XZ (normal +Y) */
  const geo = new THREE.PlaneGeometry(1, 1, 2, 2); geo.rotateX(-Math.PI / 2);
  const gp = geo.attributes.position;
  for (let i = 0; i < gp.count; i++) { const x = gp.getX(i), z = gp.getZ(i); gp.setY(i, Math.abs(x) * 0.28 + z * z * 0.12); }
  geo.computeVertexNormals();
  const aType = new THREE.InstancedBufferAttribute(new Float32Array(N), 1);
  geo.setAttribute('aType', aType);
  const mat = patchTreeMaterial(new THREE.MeshLambertMaterial({ map: makeAtlas(), side: THREE.DoubleSide, alphaTest: 0.45 }), { atlas: true, trans: 0.3 });
  const mesh = new THREE.InstancedMesh(geo, mat, N);
  mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(N * 3), 3);
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  mesh.frustumCulled = false; mesh.name = 'fallingLeaves';
  scene.add(mesh);

  /* per-leaf state (struct of arrays) */
  const st = new Uint8Array(N);                                 // 0 free, 1 airborne, 2 on the ground
  const X = new Float32Array(N), Y = new Float32Array(N), Z = new Float32Array(N);
  const VX = new Float32Array(N), VY = new Float32Array(N), VZ = new Float32Array(N);
  const YAW = new Float32Array(N), TILT = new Float32Array(N), ROLL = new Float32Array(N), SPIN = new Float32Array(N), ROLLR = new Float32Array(N);
  const PH = new Float32Array(N), FQ = new Float32Array(N), FA = new Float32Array(N), SZ = new Float32Array(N), VT = new Float32Array(N);
  const TM = new Float32Array(N), THR = new Float32Array(N), REST = new Float32Array(N), AGE = new Float32Array(N);
  const dirty = new Uint8Array(N);
  const free = []; for (let i = N - 1; i >= 0; i--) free.push(i);

  const m4 = new THREE.Matrix4(), q4 = new THREE.Quaternion(), eul = new THREE.Euler(0, 0, 0, 'YXZ'), p3 = new THREE.Vector3(), s3 = new THREE.Vector3(), zero = new THREE.Matrix4().makeScale(0, 0, 0);
  for (let i = 0; i < N; i++) mesh.setMatrixAt(i, zero);

  /* ---- who sheds: trees near the camera, weighted by species and crown size ---- */
  let cand = [], cum = [], candT = 0;
  function refresh(cam) {
    cand = []; cum = []; let tot = 0;
    for (const t of trees.list) {
      if (!t.fall) continue;
      const d = Math.hypot(t.x - cam.x, t.z - cam.z); if (d > 70) continue;
      tot += t.fall.shed * Math.sqrt(t.crown.rx * t.crown.rz) * (d < 40 ? 1 : 0.5); cand.push(t); cum.push(tot);
    }
  }
  const palPick = (pal) => { let tot = 0; pal.forEach(p => tot += p[1]); let r = rnd() * tot; for (const p of pal) { r -= p[1]; if (r <= 0) return p[0]; } return pal[0][0]; };

  function alloc() {
    if (free.length) { const i = free.pop(); return i; }
    let best = -1, bt = 1e9;                                   // recycle the ground leaf that will expire first
    for (let i = 0; i < N; i++) if (st[i] === 2 && TM[i] < bt) { bt = TM[i]; best = i; }
    return best;
  }
  let active = 0;
  function spawn(s) {
    if (active >= cap) return;
    const r = rnd() * cum[cum.length - 1]; let ti = 0; while (ti < cum.length - 1 && cum[ti] < r) ti++;
    const t = cand[ti]; if (!t) return;
    const c = t.crown;
    let dx = rnd() * 2 - 1, dy = rnd() * 2 - 1, dz = rnd() * 2 - 1; const l = Math.hypot(dx, dy, dz) || 1; dx /= l; dz /= l; dy = -Math.abs(dy / l) * 0.6 + 0.05;
    const f = 0.55 + 0.45 * rnd(), sx = c.x + dx * c.rx * f, sz = c.z + dz * c.rz * f;
    if (inHouse(sx, sz)) return;
    const i = alloc(); if (i < 0) return;
    const recycled = st[i] !== 0;
    X[i] = sx; Y[i] = Math.max(terrainH(c.x, c.z) + 0.8, c.y + dy * c.ry * f); Z[i] = sz;
    const fl = t.fall, g = fl.vt || [0.5, 1.0];
    VX[i] = dx * 0.25; VY[i] = 0; VZ[i] = dz * 0.25;
    YAW[i] = rnd() * TAU; TILT[i] = 0; ROLL[i] = 0; SPIN[i] = (rnd() - 0.5) * 3.2; ROLLR[i] = (rnd() < 0.5 ? -1 : 1) * (1.5 + rnd() * 3);
    PH[i] = rnd() * TAU; FQ[i] = 2.4 + rnd() * 2.2; FA[i] = 0.25 + rnd() * 0.3; VT[i] = g[0] + rnd() * (g[1] - g[0]);
    SZ[i] = fl.size[0] + rnd() * (fl.size[1] - fl.size[0]); THR[i] = 2.0 + rnd() * 3.2; REST[i] = (rnd() - 0.5) * 0.35; AGE[i] = 0;
    st[i] = 1; TM[i] = 0; dirty[i] = 1; if (!recycled) active++;
    const green = rnd() < fl.greenP * (0.6 + 0.7 * s / 2), hex = green ? fl.green : palPick(fl.pal), col = lin(hex), br = (0.8 + rnd() * 0.35) * 1.7;
    mesh.instanceColor.setXYZ(i, col[0] * br, col[1] * br, col[2] * br); mesh.instanceColor.needsUpdate = true;
    aType.setX(i, fl.tile); aType.needsUpdate = true;
  }
  function kill(i) { st[i] = 0; dirty[i] = 1; free.push(i); active--; }

  /* ---- per frame ---- */
  let acc = 0;
  function update(dt, elapsed, cam) {
    if (dt <= 0) return;
    candT -= dt; if (candT <= 0) { refresh(cam); candT = 0.8; }
    const s = wind.strength, ang = wind.angle, ca = Math.cos(ang), sa = Math.sin(ang), n = cand.length;
    /* trickle in calm air, bursts in wind */
    if (n) { acc += dt * (Math.min(1.3, 0.05 * n) + Math.pow(s, 1.9) * Math.min(8, 0.22 * n)); while (acc >= 1) { acc -= 1; spawn(s); } }

    for (let i = 0; i < N; i++) {
      if (st[i] === 0) { if (dirty[i]) { mesh.setMatrixAt(i, zero); dirty[i] = 0; } continue; }
      const dxc = X[i] - cam.x, dzc = Z[i] - cam.z;
      if (dxc * dxc + dzc * dzc > 7000) { kill(i); continue; }
      AGE[i] += dt;
      const gust = wind.gustAt(X[i], Z[i], elapsed), gy = terrainH(X[i], Z[i]);
      let scale = SZ[i];
      if (st[i] === 1) {
        const h = Y[i] - gy, sp = s * (1.2 + 3.8 * gust), lay = clamp(0.35 + h / 3.5, 0.35, 1);
        const sw = Math.sin(X[i] * 0.37 + elapsed * 1.3 + PH[i]) * Math.cos(Z[i] * 0.29 - elapsed * 0.9), sw2 = Math.cos(X[i] * 0.31 - elapsed * 1.1) * Math.sin(Z[i] * 0.41 + elapsed * 0.7 + PH[i]);
        const turb = 0.3 + 0.3 * sp;
        PH[i] += dt * FQ[i] * (1 + 0.12 * sp);
        const c = Math.cos(PH[i]), sn = Math.sin(PH[i]);
        const swing = FA[i] * (0.8 + 0.22 * sp);                            // sideways flutter swing
        const tx = ca * sp * lay + sw * turb + Math.cos(YAW[i]) * c * swing;
        const tz = sa * sp * lay + sw2 * turb + Math.sin(YAW[i]) * c * swing;
        const lift = Math.max(0, gust - 0.6) * s * 1.1 * (h < 5 ? 1 : 0.4) + Math.max(0, sw * sw2) * 0.25 * s;
        const ty = -VT[i] * (1 + 0.5 * Math.sin(2 * PH[i] + 0.7)) + lift;
        const k = 1 - Math.exp(-(1.8 + 0.25 * sp) * dt), ky = 1 - Math.exp(-3 * dt);
        VX[i] += (tx - VX[i]) * k; VZ[i] += (tz - VZ[i]) * k; VY[i] += (ty - VY[i]) * ky;
        X[i] += VX[i] * dt; Y[i] += VY[i] * dt; Z[i] += VZ[i] * dt;
        YAW[i] += SPIN[i] * dt * (0.5 + 0.3 * sp);
        TILT[i] = clamp(sn * (0.45 + 0.17 * sp), -1.25, 1.25);
        ROLL[i] = sp > 2.4 ? ROLL[i] + ROLLR[i] * dt * (0.25 + 0.2 * sp) : ROLL[i] * (1 - Math.min(1, dt * 2)) + 0.22 * Math.cos(PH[i] * 0.7) * Math.min(1, dt * 2);
        if (Y[i] <= terrainH(X[i], Z[i]) + 0.04) {                          // touch down
          st[i] = 2; Y[i] = terrainH(X[i], Z[i]) + 0.05; VX[i] = VY[i] = VZ[i] = 0; TM[i] = 20 + rnd() * 30; ROLL[i] = ROLL[i] % TAU;
          if (inHouse(X[i], Z[i])) { kill(i); continue; }
        } else if (inHouse(X[i], Z[i]) && h < 9) { kill(i); continue; }
      } else {
        TM[i] -= dt;
        if (TM[i] < 2.5) scale *= Math.max(0, TM[i] / 2.5);
        if (TM[i] <= 0) { kill(i); continue; }
        const sg = s * (1.2 + 3.8 * gust) * 0.42;
        if (sg > THR[i]) {                                                  // gust strong enough to push it along the ground
          const spd = (sg - THR[i]) * 0.6, nx = X[i] + (ca * spd + Math.cos(PH[i]) * spd * 0.25) * dt, nz = Z[i] + (sa * spd + Math.sin(PH[i]) * spd * 0.25) * dt;
          if (inHouse(nx, nz)) { kill(i); continue; }
          X[i] = nx; Z[i] = nz; YAW[i] += spd * dt * 1.4; PH[i] += dt * (3 + spd * 4);
          TILT[i] = 0.5 * Math.sin(PH[i]) * Math.min(1, spd); ROLL[i] += spd * dt * 2.5;
          Y[i] = terrainH(X[i], Z[i]) + 0.05 + Math.max(0, Math.sin(PH[i] * 1.3)) * 0.04 * Math.min(1, spd);
          if (sg > THR[i] * 1.4 && rnd() < dt * 1.1) { st[i] = 1; VX[i] = ca * spd; VZ[i] = sa * spd; VY[i] = 0.9 + rnd() * 1.6; PH[i] = rnd() * TAU; }   // lifted again
        } else {
          const r = Math.min(1, dt * 5);
          TILT[i] += (REST[i] - TILT[i]) * r; ROLL[i] += (0 - ROLL[i]) * r;
          Y[i] = terrainH(X[i], Z[i]) + 0.05;
        }
      }
      eul.set(TILT[i], YAW[i], ROLL[i]); q4.setFromEuler(eul);
      p3.set(X[i], Y[i], Z[i]); s3.set(scale, scale, scale);
      m4.compose(p3, q4, s3); mesh.setMatrixAt(i, m4);
    }
    mesh.instanceMatrix.needsUpdate = true;
  }

  function setQuality(q) { cap = [Math.min(N, 260), Math.min(N, 560), N][clamp(q, 0, 2)]; }
  return { mesh, update, setQuality, stats: () => { let a = 0, g = 0; for (let i = 0; i < N; i++) { if (st[i] === 1) a++; else if (st[i] === 2) g++; } return { airborne: a, ground: g }; } };
}
