/* ==========================================================================
   mesher.js — static geometry batching shared by the Villa modules.
   Everything static is accumulated per material and merged into ONE mesh per material, so a whole villa is a few dozen draw calls.
   UVs are world-aligned (planar, in metres divided by `material.userData.tile`), so stone / plaster / travertine run continuously
   across neighbouring boxes with no visible seams.
   ========================================================================== */
/* global THREE */

export class Mesher {
  constructor() { this.b = new Map(); }
  bucket(m) { let k = this.b.get(m); if (!k) { k = { pos: [], nor: [], uv: [], col: null }; this.b.set(m, k); } return k; }
  tri(k, a, b, c, n, ua, ub, uc) { k.pos.push(...a, ...b, ...c); k.nor.push(...n, ...n, ...n); k.uv.push(...ua, ...ub, ...uc); }
  tile(m) { return (m && m.userData && m.userData.tile) || 1; }

  /* axis-aligned box; m is one material or { px, nx, py, ny, pz, nz, def } (null = skip that face) */
  box(x0, x1, y0, y1, z0, z1, m) {
    if (x1 < x0) [x0, x1] = [x1, x0]; if (y1 < y0) [y0, y1] = [y1, y0]; if (z1 < z0) [z0, z1] = [z1, z0];
    const mm = f => (m instanceof THREE.Material) ? m : (f in m ? m[f] : m.def);
    const faces = [
      ['px', [1, 0, 0], [[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], p => [-p[2], p[1]]],
      ['nx', [-1, 0, 0], [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], p => [p[2], p[1]]],
      ['py', [0, 1, 0], [[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], p => [p[0], -p[2]]],
      ['ny', [0, -1, 0], [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], p => [p[0], p[2]]],
      ['pz', [0, 0, 1], [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], p => [p[0], p[1]]],
      ['nz', [0, 0, -1], [[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], p => [-p[0], p[1]]]
    ];
    for (const [f, n, q, uvf] of faces) {
      const mat = mm(f); if (!mat) continue;
      const tile = this.tile(mat), k = this.bucket(mat);
      const u = q.map(p => uvf(p).map(v => v / tile));
      this.tri(k, q[0], q[1], q[2], n, u[0], u[1], u[2]); this.tri(k, q[0], q[2], q[3], n, u[0], u[2], u[3]);
    }
  }

  /* a flat quad given four corners (counter-clockwise seen from the front); uv in metres / tile (planar along edge 0->1 and 0->3) */
  quad(m, p0, p1, p2, p3, flip = false) {
    const A = new THREE.Vector3(...p0), B = new THREE.Vector3(...p1), C = new THREE.Vector3(...p2), D = new THREE.Vector3(...p3);
    const n = new THREE.Vector3().crossVectors(B.clone().sub(A), D.clone().sub(A)).normalize(); if (flip) n.negate();
    const tile = this.tile(m), k = this.bucket(m), e1 = B.clone().sub(A).normalize(), e2 = new THREE.Vector3().crossVectors(n, e1);
    const uv = [A, B, C, D].map(p => { const d = p.clone().sub(A); return [d.dot(e1) / tile, d.dot(e2) / tile]; });
    const P = [p0, p1, p2, p3], I = flip ? [[0, 2, 1], [0, 3, 2]] : [[0, 1, 2], [0, 2, 3]];
    I.forEach(t => this.tri(k, P[t[0]], P[t[1]], P[t[2]], n.toArray(), uv[t[0]], uv[t[1]], uv[t[2]]));
  }

  /* planar polygon (fan from vertex 0) */
  poly(m, v, flip = false) {
    const A = new THREE.Vector3(...v[0]), B = new THREE.Vector3(...v[1]), C = new THREE.Vector3(...v[2]);
    const n = new THREE.Vector3().crossVectors(B.clone().sub(A), C.clone().sub(A)).normalize(); if (flip) n.negate();
    const e1 = B.clone().sub(A).normalize(), e2 = new THREE.Vector3().crossVectors(n, e1);
    const tile = this.tile(m), k = this.bucket(m);
    const uv = v.map(p => { const d = new THREE.Vector3(...p).sub(A); return [d.dot(e1) / tile, d.dot(e2) / tile]; });
    for (let i = 1; i < v.length - 1; i++) {
      const ok = new THREE.Vector3().crossVectors(new THREE.Vector3(...v[i]).sub(A), new THREE.Vector3(...v[i + 1]).sub(A)).dot(n) > 0;
      if (ok) this.tri(k, v[0], v[i], v[i + 1], n.toArray(), uv[0], uv[i], uv[i + 1]);
      else this.tri(k, v[0], v[i + 1], v[i], n.toArray(), uv[0], uv[i + 1], uv[i]);
    }
  }

  /* bake any three.js geometry through a matrix (spheres, cylinders, rotated trims) */
  geo(g, m, matrix, colour) {
    g = (g.index ? g.toNonIndexed() : g.clone()); if (matrix) g.applyMatrix4(matrix);
    const k = this.bucket(m), n = g.attributes.position.count;
    k.pos.push(...g.attributes.position.array); k.nor.push(...g.attributes.normal.array);
    k.uv.push(...(g.attributes.uv ? g.attributes.uv.array : new Float32Array(n * 2)));
    if (colour || k.col) {
      if (!k.col) k.col = new Array(k.pos.length / 3 - n).fill(0).flatMap(() => [1, 1, 1]);
      const c = colour || [1, 1, 1]; for (let i = 0; i < n; i++) k.col.push(c[0], c[1], c[2]);
    }
  }

  /* a curved wall: the ring sector between radii r0 < r1 and angles a0..a1 around (cx, cz), from y0 to y1.
     Angles are measured in the (x, z) plane: point = (cx + r cos a, cz + r sin a).  mats = { out, in, top, bot, end0, end1 } */
  arcWall(cx, cz, r0, r1, a0, a1, y0, y1, mats, segs = 24) {
    const pt = (r, a) => [cx + r * Math.cos(a), cz + r * Math.sin(a)];
    for (let i = 0; i < segs; i++) {
      const t0 = a0 + (a1 - a0) * i / segs, t1 = a0 + (a1 - a0) * (i + 1) / segs;
      const o0 = pt(r1, t0), o1 = pt(r1, t1), i0 = pt(r0, t0), i1 = pt(r0, t1);
      const arcLenO0 = r1 * (t0 - a0), arcLenO1 = r1 * (t1 - a0), arcLenI0 = r0 * (t0 - a0), arcLenI1 = r0 * (t1 - a0);
      const sgn = a1 > a0 ? 1 : -1;
      const strip = (m, A, B, ua, ub, nrm) => {          // vertical strip between two plan points
        if (!m) return; const tile = this.tile(m), k = this.bucket(m);
        const n0 = nrm(t0), n1 = nrm(t1);
        const v = [[A[0], y0, A[1]], [B[0], y0, B[1]], [B[0], y1, B[1]], [A[0], y1, A[1]]];
        const uv = [[ua / tile, y0 / tile], [ub / tile, y0 / tile], [ub / tile, y1 / tile], [ua / tile, y1 / tile]];
        const N = [n0, n1, n1, n0];
        const idx = ((nrm(t0)[0] * (B[1] - A[1]) - nrm(t0)[2] * (B[0] - A[0])) * sgn) >= 0 ? [[0, 1, 2], [0, 2, 3]] : [[0, 2, 1], [0, 3, 2]];
        // choose winding so the geometric normal agrees with the intended one
        const e1 = [v[1][0] - v[0][0], v[1][1] - v[0][1], v[1][2] - v[0][2]], e2 = [v[3][0] - v[0][0], v[3][1] - v[0][1], v[3][2] - v[0][2]];
        const gx = e1[1] * e2[2] - e1[2] * e2[1], gz = e1[0] * e2[1] - e1[1] * e2[0];
        const ok = gx * n0[0] + gz * n0[2] >= 0, I = ok ? [[0, 1, 2], [0, 2, 3]] : [[0, 2, 1], [0, 3, 2]];
        I.forEach(t => { k.pos.push(...v[t[0]], ...v[t[1]], ...v[t[2]]); k.nor.push(...N[t[0]], ...N[t[1]], ...N[t[2]]); k.uv.push(...uv[t[0]], ...uv[t[1]], ...uv[t[2]]); });
        void idx;
      };
      strip(mats.out, o0, o1, arcLenO0, arcLenO1, a => [Math.cos(a), 0, Math.sin(a)]);
      strip(mats.in, i0, i1, arcLenI0, arcLenI1, a => [-Math.cos(a), 0, -Math.sin(a)]);
      const cap = (m, y, ny) => {                            // top / bottom ring sector
        if (!m) return; const tile = this.tile(m), k = this.bucket(m);
        const P = [[i0[0], y, i0[1]], [o0[0], y, o0[1]], [o1[0], y, o1[1]], [i1[0], y, i1[1]]];
        const uv = P.map(p => [p[0] / tile, -p[2] / tile]);
        const e1 = [P[1][0] - P[0][0], 0, P[1][2] - P[0][2]], e2 = [P[3][0] - P[0][0], 0, P[3][2] - P[0][2]];
        const gy = e1[2] * e2[0] - e1[0] * e2[2];             // y component of e1 x e2
        const I = (gy * ny >= 0) ? [[0, 1, 2], [0, 2, 3]] : [[0, 2, 1], [0, 3, 2]];
        I.forEach(t => { k.pos.push(...P[t[0]], ...P[t[1]], ...P[t[2]]); for (let q = 0; q < 3; q++) k.nor.push(0, ny, 0); k.uv.push(...uv[t[0]], ...uv[t[1]], ...uv[t[2]]); });
      };
      cap(mats.top, y1, 1); cap(mats.bot, y0, -1);
    }
    const endFace = (m, a, flip) => {                        // flat end cap at angle a
      if (!m) return; const A = pt(r0, a), B = pt(r1, a), tile = this.tile(m), k = this.bucket(m);
      const v = [[A[0], y0, A[1]], [B[0], y0, B[1]], [B[0], y1, B[1]], [A[0], y1, A[1]]];
      const dx = B[0] - A[0], dz = B[1] - A[1], L = Math.hypot(dx, dz) || 1;
      let n = [-dz / L, 0, dx / L]; if (flip) n = [-n[0], 0, -n[2]];
      const uv = [[0, y0 / tile], [L / tile, y0 / tile], [L / tile, y1 / tile], [0, y1 / tile]];
      const e1 = [v[1][0] - v[0][0], 0, v[1][2] - v[0][2]], e2 = [0, y1 - y0, 0];
      const gx = e1[1] * e2[2] - e1[2] * e2[1], gz = e1[0] * e2[1] - e1[1] * e2[0];
      const I = (gx * n[0] + gz * n[2] >= 0) ? [[0, 1, 2], [0, 2, 3]] : [[0, 2, 1], [0, 3, 2]];
      I.forEach(t => { k.pos.push(...v[t[0]], ...v[t[1]], ...v[t[2]]); for (let q = 0; q < 3; q++) k.nor.push(...n); k.uv.push(...uv[t[0]], ...uv[t[1]], ...uv[t[2]]); });
    };
    endFace(mats.end0, a0, a1 > a0); endFace(mats.end1, a1, a1 < a0);
  }

  /* extrude a 2D outline (array of [x, z], optional holes) between y0 and y1: top, bottom and side walls.
     mats = { top, bot, side }  (null = skip) */
  prism(outline, holes, y0, y1, mats) {
    const V2 = p => new THREE.Vector2(p[0], p[1]);
    const contour = outline.map(V2), hs = (holes || []).map(h => h.map(V2));
    const all = contour.concat(...hs), tris = THREE.ShapeUtils.triangulateShape(contour, hs);
    const area = THREE.ShapeUtils.area(contour);
    const flat = (m, y, ny) => {
      if (!m) return; const tile = this.tile(m), k = this.bucket(m);
      tris.forEach(t => {
        let [a, b, c] = t; const A = all[a], B = all[b], C = all[c];
        const cr = (B.x - A.x) * (C.y - A.y) - (B.y - A.y) * (C.x - A.x);   // z-component in the (x,z) plane
        // in (x,z) with y up: normal.y = (B-A)x(C-A) .y = (Bz-Az)(Cx-Ax) - (Bx-Ax)(Cz-Az) = -cr
        const up = -cr > 0; if ((ny > 0) !== up) { const tmp = b; b = c; c = tmp; }
        [a, b, c].forEach(i => { const p = all[i]; k.pos.push(p.x, y, p.y); k.nor.push(0, ny, 0); k.uv.push(p.x / tile, ny > 0 ? -p.y / tile : p.y / tile); });
      });
    };
    flat(mats.top, y1, 1); flat(mats.bot, y0, -1);
    if (mats.side) {
      const side = (ring, isHole) => {
        const n = ring.length; let acc = 0;
        for (let i = 0; i < n; i++) { const a = ring[i], b = ring[(i + 1) % n]; acc += a.x * b.y - b.x * a.y; }
        const ccw = acc > 0;
        for (let i = 0; i < n; i++) {
          const A = ring[i], B = ring[(i + 1) % n]; const dx = B.x - A.x, dz = B.y - A.y, L = Math.hypot(dx, dz); if (L < 1e-6) continue;
          // outward normal for a ring that is counter-clockwise in (x,y)=(x,z): (dz, -dx)/L ; flip for clockwise and for holes
          let nx = dz / L, nz = -dx / L; if (!ccw) { nx = -nx; nz = -nz; } if (isHole) { nx = -nx; nz = -nz; }
          this.sideQuad(mats.side, [A.x, y0, A.y], [B.x, y0, B.y], [B.x, y1, B.y], [A.x, y1, A.y], [nx, 0, nz], L);
        }
      };
      side(contour, false); hs.forEach(h => side(h, true));
    }
    void area;
  }
  sideQuad(m, p0, p1, p2, p3, n, L) {
    const tile = this.tile(m), k = this.bucket(m), v = [p0, p1, p2, p3];
    const u0 = (p0[0] + p0[2]) / tile, uv = [[u0, p0[1] / tile], [u0 + L / tile, p1[1] / tile], [u0 + L / tile, p2[1] / tile], [u0, p3[1] / tile]];
    const e1 = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]], e2 = [p3[0] - p0[0], p3[1] - p0[1], p3[2] - p0[2]];
    const gx = e1[1] * e2[2] - e1[2] * e2[1], gz = e1[0] * e2[1] - e1[1] * e2[0];
    const I = (gx * n[0] + gz * n[2] >= 0) ? [[0, 1, 2], [0, 2, 3]] : [[0, 2, 1], [0, 3, 2]];
    I.forEach(t => { k.pos.push(...v[t[0]], ...v[t[1]], ...v[t[2]]); for (let q = 0; q < 3; q++) k.nor.push(...n); k.uv.push(...uv[t[0]], ...uv[t[1]], ...uv[t[2]]); });
  }

  /* build one mesh per material into `parent`. opts.cast(m) / opts.receive(m) decide the shadow flags */
  build(parent, opts = {}) {
    const meshes = [];
    this.b.forEach((k, m) => {
      if (!k.pos.length) return;
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(k.pos, 3));
      g.setAttribute('normal', new THREE.Float32BufferAttribute(k.nor, 3));
      g.setAttribute('uv', new THREE.Float32BufferAttribute(k.uv, 2));
      if (k.col) g.setAttribute('color', new THREE.Float32BufferAttribute(k.col, 3));
      const mesh = new THREE.Mesh(g, m);
      const noShadow = m.transparent || m.userData.noShadow || m.isShaderMaterial;
      mesh.castShadow = opts.cast ? opts.cast(m) : !noShadow;
      mesh.receiveShadow = opts.receive ? opts.receive(m) : !(m.userData.noShadow || m.isShaderMaterial || m.isMeshBasicMaterial);
      if (m.userData.order !== undefined) mesh.renderOrder = m.userData.order;
      mesh.matrixAutoUpdate = false; mesh.updateMatrix();
      parent.add(mesh); meshes.push(mesh);
    });
    return meshes;
  }
}

export const mx = (x, y, z, ry = 0, rz = 0, rx = 0, s = 1) => new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz, 'YXZ')), new THREE.Vector3(s, s, s));
export const mxs = (x, y, z, sx, sy, sz, ry = 0) => new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(0, ry, 0)), new THREE.Vector3(sx, sy, sz));
