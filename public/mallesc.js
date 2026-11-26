/* ==========================================================================
   mallesc.js — the escalators of Riverdale Mall.

   Two banks (lx = -24 and +24). Each bank links ground -> level 1 and level 1 -> level 2 and each link has an UP and a
   DOWN escalator side by side, so every floor has one going up and one going down:
        ground floor : UP only         level 1 : UP + DOWN         level 2 : DOWN only
   Every escalator is 8 moving-step lanes' worth of real geometry: ~30 instanced steps per lane travel along the path
   (flat - incline - flat), the steps sink into the floor at both ends, the handrails scroll with the steps.

   RIDING: laneAt / beltY / drift describe the same surface the steps follow. Stand on a lane and `drift` carries you
   along it (up lane: toward the upper floor, down lane: toward the lower one); `floorCandidates` gives the belt height
   under your feet so the camera rises or sinks with the steps.  All coordinates here are mall-local (lx, lz, y).
   ========================================================================== */
/* global THREE */
import { ESC, Y } from './malldata.js';
import { mergeGeometries } from './merge.js';
import { glowTex } from './malltex.js';
import * as X from './malltex.js';

const A = ESC.ang, SA = Math.sin(A), CA = Math.cos(A), TA = Math.tan(A);
const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };

export function buildEscalators({ S, M, group, addCol, addSign, indoor }) {
  const lanes = [], banks = [];
  for (const side of [-1, 1]) for (let conn = 0; conn < 2; conn++) {
    const bx = side * ESC.bankX, zLow = ESC.zLow[conn], yLow = Y[conn], yHigh = Y[conn + 1];
    banks.push({ side, conn, bx, zLow, zHigh: ESC.zHigh[conn], yLow, yHigh });
    lanes.push({ x: bx - side * ESC.lane, up: true, side, conn, zLow, zHigh: ESC.zHigh[conn], yLow, yHigh });
    lanes.push({ x: bx + side * ESC.lane, up: false, side, conn, zLow, zHigh: ESC.zHigh[conn], yLow, yHigh });
  }
  const T4 = new THREE.Matrix4(), R4 = new THREE.Matrix4();

  /* ---------------- static structure: hull, balustrades, divider, comb plates, signs ---------------- */
  for (const b of banks) {
    const seg = {
      low: { z: b.zLow - ESC.flat / 2, y: b.yLow, len: ESC.flat, rot: 0, n: [0, 1, 0] },
      inc: { z: b.zLow - ESC.flat - ESC.hrun / 2, y: b.yLow + ESC.rise / 2, len: ESC.rise / SA, rot: A, n: [0, CA, SA] },
      high: { z: b.zLow - ESC.flat - ESC.hrun - ESC.flat / 2, y: b.yHigh, len: ESC.flat, rot: 0, n: [0, 1, 0] }
    };
    const part = (mat, cx, w, off, h, which) => {
      const s = seg[which];
      T4.makeTranslation(b.bx + cx, s.y + s.n[1] * off, s.z + s.n[2] * off); if (s.rot) T4.multiply(R4.makeRotationX(s.rot));
      S.geo(new THREE.BoxGeometry(w, h, s.len + 0.05), mat, T4.clone());
    };
    for (const which of ['low', 'inc', 'high']) {
      part(M.dark, 0, 2.7, -0.42, 0.34, which);                   // hull under the steps
      part(M.steel, -1.3, 0.12, 0.0, 0.62, which); part(M.steel, 1.3, 0.12, 0.0, 0.62, which);        // skirts
      part(M.glassIn, -1.3, 0.05, 0.66, 0.72, which); part(M.glassIn, 1.3, 0.05, 0.66, 0.72, which);   // glass balustrades
      part(M.steel, 0, 0.52, 0.2, 1.0, which);                                                          // centre divider
      part(M.black, 0, 0.5, 0.72, 0.05, which);
      part(M.steel, -0.3, 0.02, 0.0, 0.5, which); part(M.steel, 0.3, 0.02, 0.0, 0.5, which);
    }
    /* comb plates + yellow safety edges at both ends */
    for (const [zc, y] of [[b.zLow + 0.2, b.yLow], [b.zHigh - 0.2, b.yHigh]]) { S.box(b.bx - 1.35, b.bx + 1.35, y - 0.03, y + 0.015, zc - 0.2, zc + 0.2, M.steel); S.box(b.bx - 1.35, b.bx + 1.35, y + 0.0, y + 0.02, zc - 0.02, zc + 0.02, M.yellow); }
    /* newel caps closing the balustrades */
    for (const [zc, y] of [[b.zLow + 0.12, b.yLow], [b.zHigh - 0.12, b.yHigh]]) { for (const x of [-1.3, 0]) S.box(b.bx + x - (x ? 0.06 : 0.26), b.bx + x + (x ? 0.06 : 0.26), y, y + 1.05, zc - 0.14, zc + 0.14, M.steel); }
    /* colliders: the walls (y range covers the whole ride) */
    const y0 = b.yLow - 0.2, y1 = b.yHigh + 1.3;
    for (const x of [-1.3, 0, 1.3]) { const hw = x ? 0.1 : 0.3; addCol(b.bx + x - hw, b.bx + x + hw, b.zHigh - 0.3, b.zLow + 0.3, y0, y1); }
    /* the slab openings need a guard across the LOW end (the floor above is solid beyond it) */
    addCol(b.bx - 1.6, b.bx + 1.6, b.zLow + 0.0, b.zLow + 0.25, b.yHigh, b.yHigh + 1.3);
    /* UP / DOWN boards on a post between the lanes at each end (they face the people who step on) */
    for (const [zc, y, dir] of [[b.zLow + 1.2, b.yLow, 1], [b.zHigh - 1.2, b.yHigh, -1]]) {
      S.box(b.bx - 0.04, b.bx + 0.04, y, y + 2.75, zc - 0.04, zc + 0.04, M.steel);
      const upLaneX = b.bx - b.side * ESC.lane, dnLaneX = b.bx + b.side * ESC.lane;
      addSign(dir > 0 ? X.arrowSign(true) : X.arrowSign(false), 0.62, 0.31, dir > 0 ? upLaneX : dnLaneX, y + 2.55, zc, dir > 0 ? 0 : Math.PI);
      addCol(b.bx - 0.08, b.bx + 0.08, zc - 0.08, zc + 0.08, y, y + 2.8);
    }
  }

  /* ---------------- handrails: scrolling ribbons that follow the path ---------------- */
  function railGeo(pts, w, h) {
    const pos = [], uv = [], idx = []; let s = 0;
    pts.forEach((p, i) => {
      if (i) s += Math.hypot(p[0] - pts[i - 1][0], p[1] - pts[i - 1][1], p[2] - pts[i - 1][2]);
      const a = pts[Math.max(0, i - 1)], c = pts[Math.min(pts.length - 1, i + 1)], dx = c[0] - a[0], dy = c[1] - a[1], dz = c[2] - a[2], l = Math.hypot(dx, dy, dz) || 1;
      const ty = dy / l, tz = dz / l, ny = -tz, nz = ty;                  // normal in the y/z plane (up-ish); the rail section is w (x) by h (normal)
      const corners = [[-w / 2, h / 2], [w / 2, h / 2], [w / 2, -h / 2], [-w / 2, -h / 2]];
      corners.forEach(([cx, cn], k) => { pos.push(p[0] + cx, p[1] + ny * cn * (ny > 0 ? 1 : -1), p[2] + nz * cn * (ny > 0 ? 1 : -1)); uv.push(s / 0.6, k / 4); });
    });
    for (let i = 0; i < pts.length - 1; i++) for (let f = 0; f < 4; f++) {
      const a = i * 4 + f, b = i * 4 + (f + 1) % 4, c = (i + 1) * 4 + f, d = (i + 1) * 4 + (f + 1) % 4;
      idx.push(a, c, b, b, c, d);
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals(); return g;
  }
  const railTexUp = X.railTex(), railTexDn = X.railTex();
  const railMat = t => { const m = new THREE.MeshStandardMaterial({ map: t, roughness: 0.5, metalness: 0.1 }); indoor(m, 0.5); return m; };
  const matUp = railMat(railTexUp), matDn = railMat(railTexDn), geosUp = [], geosDn = [];
  for (const l of lanes) {
    const sign = l.x < (l.side * ESC.bankX) ? -1 : 1, bx = l.side * ESC.bankX;
    for (const rx of [bx + (l.x - bx) * 0.23, bx + (l.x - bx) + Math.sign(l.x - bx) * 0.55]) {     // inner (on the divider) and outer (on the glass) rail
      const y0 = l.yLow + 1.02, y1 = l.yHigh + 1.02, h0 = ESC.flat, h1 = ESC.flat + ESC.hrun;
      const pts = [[-0.35, 0], [0, 0], [h0, 0], [h1, ESC.rise], [h1 + ESC.flat, ESC.rise], [h1 + ESC.flat + 0.35, ESC.rise]].map(([h, dy]) => [rx, l.yLow + 1.02 + dy, l.zLow - h]);
      (l.up ? geosUp : geosDn).push(railGeo(pts, 0.085, 0.07));
    }
  }
  const railUp = new THREE.Mesh(mergeGeometries(geosUp), matUp), railDn = new THREE.Mesh(mergeGeometries(geosDn), matDn);
  [railUp, railDn].forEach(m => { m.frustumCulled = false; group.add(m); });

  /* ---------------- instanced steps ---------------- */
  const col = (g, r, gg, b) => { const n = g.attributes.position.count, c = new Float32Array(n * 3); for (let i = 0; i < n; i++) { c[i * 3] = r; c[i * 3 + 1] = gg; c[i * 3 + 2] = b; } g.setAttribute('color', new THREE.BufferAttribute(c, 3)); return g; };
  const bx_ = (w, h, d, x, y, z, c) => { const g = new THREE.BoxGeometry(w, h, d); g.translate(x, y, z); return col(g.toNonIndexed(), c[0], c[1], c[2]); };
  const parts = [bx_(0.98, 0.04, 0.4, 0, -0.02, 0, [0.5, 0.52, 0.56]), bx_(0.98, 0.2, 0.03, 0, -0.14, 0.185, [0.08, 0.08, 0.09]), bx_(0.98, 0.014, 0.04, 0, 0.002, -0.17, [0.95, 0.78, 0.08])];
  for (let i = 0; i < 7; i++) parts.push(bx_(0.024, 0.014, 0.33, -0.42 + i * 0.14, 0.004, 0.0, [0.22, 0.23, 0.26]));
  const stepGeo = mergeGeometries(parts, true);
  const stepMat = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.45, metalness: 0.5 }); indoor(stepMat, 0.6);
  const PER = Math.round(ESC.plen / 0.4), PITCH = ESC.plen / PER;
  const steps = new THREE.InstancedMesh(stepGeo, stepMat, lanes.length * PER); steps.frustumCulled = false; steps.userData.dynamic = true; steps.castShadow = false; steps.receiveShadow = true; group.add(steps);
  const m4 = new THREE.Matrix4();
  function paintSteps(t) {
    let n = 0;
    for (const l of lanes) {
      const dirS = l.up ? 1 : -1;
      for (let i = 0; i < PER; i++) {
        let s = (i * PITCH + dirS * ESC.speed * t) % ESC.plen; if (s < 0) s += ESC.plen;
        let h, y;
        if (s < ESC.flat) { h = s; y = 0; } else if (s < ESC.flat + ESC.rise / SA) { const k = s - ESC.flat; h = ESC.flat + k * CA; y = k * SA; } else { h = ESC.flat + ESC.hrun + (s - ESC.flat - ESC.rise / SA); y = ESC.rise; }
        const sink = 0.3 * (1 - smooth(0, 0.5, s)) + 0.3 * (1 - smooth(0, 0.5, ESC.plen - s));
        m4.makeTranslation(l.x, l.yLow + y - sink, l.zLow - h - 0.0); steps.setMatrixAt(n++, m4);
      }
    }
    steps.instanceMatrix.needsUpdate = true;
  }
  paintSteps(0);

  /* ---------------- ride logic ---------------- */
  function beltY(l, z) {
    const h = l.zLow - z;
    if (h <= ESC.flat) return l.yLow; if (h >= ESC.flat + ESC.hrun) return l.yHigh;
    return l.yLow + (h - ESC.flat) * TA;
  }
  function laneAt(lx, lz, margin = 0) {
    for (const l of lanes) if (Math.abs(lx - l.x) < ESC.laneHalf + margin && lz < l.zLow && lz > l.zHigh) return l;
    return null;
  }
  function floorCandidates(lx, lz, out) {
    const l = laneAt(lx, lz, 0.02); if (l) out.push(beltY(l, lz));
  }
  /* local-frame drift (metres) for this frame; null when you are not on a moving lane */
  function drift(lx, lz, fy, dt) {
    const l = laneAt(lx, lz, 0.0); if (!l) return null;
    const by = beltY(l, lz); if (Math.abs(fy - by) > 0.6) return null;
    const h = l.zLow - lz, onInc = h > ESC.flat && h < ESC.flat + ESC.hrun, v = ESC.speed * (onInc ? CA : 1), dir = l.up ? -1 : 1;
    return { dlx: (l.x - lx) * Math.min(1, dt * 4), dlz: dir * v * dt };
  }
  let phase = 0;
  function update(dt, active) {
    if (!active) return;
    phase += dt; paintSteps(phase);
    const k = phase * ESC.speed / 0.6;
    railTexUp.offset.x = -k; railTexDn.offset.x = k;                    // texture offset moves the pattern the other way round
  }
  return { lanes, banks, laneAt, beltY, floorCandidates, drift, update };
}
