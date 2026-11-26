/* ==========================================================================
   villafurn.js — a tiny furniture kit on top of the Mesher.
   `kit(ctx)` returns builders that bake rotated / rounded primitives (UVs in metres / material tile, so textures keep their scale)
   and finished pieces (sofa, armchair, beds, tables, chairs, lamps, shelving, kitchen modules, art).
   Placement is always  (x, z) = centre on the floor, y = floor level, ry = rotation about Y (0 = front faces +Z).
   ========================================================================== */
/* global THREE */
import { mx } from './mesher.js';

/* rounded box: segments 4/axis so one ring sits r inside the face -> a smooth bevel of radius r */
function roundedBox(w, h, d, r) {
  r = Math.min(r, w / 2 - 1e-3, h / 2 - 1e-3, d / 2 - 1e-3);
  const g = new THREE.BoxGeometry(1, 1, 1, 4, 4, 4), p = g.attributes.position, n = g.attributes.normal, hw = w / 2, hh = h / 2, hd = d / 2;
  const map = (t, hs) => (t <= -0.5 + 1e-6) ? -hs : (t >= 0.5 - 1e-6) ? hs : (Math.abs(t + 0.25) < 1e-6 ? -hs + r : Math.abs(t - 0.25) < 1e-6 ? hs - r : 0);
  for (let i = 0; i < p.count; i++) {
    const x = map(p.getX(i), hw), y = map(p.getY(i), hh), z = map(p.getZ(i), hd);
    const cx = Math.max(-hw + r, Math.min(hw - r, x)), cy = Math.max(-hh + r, Math.min(hh - r, y)), cz = Math.max(-hd + r, Math.min(hd - r, z));
    let dx = x - cx, dy = y - cy, dz = z - cz; const L = Math.hypot(dx, dy, dz);
    if (L > 1e-6) { dx /= L; dy /= L; dz /= L; p.setXYZ(i, cx + dx * r, cy + dy * r, cz + dz * r); n.setXYZ(i, dx, dy, dz); }
    else p.setXYZ(i, x, y, z);
  }
  return g;
}
function metreUV(g, tile) {                          // planar UV from the dominant normal axis, in metres / tile
  const p = g.attributes.position, n = g.attributes.normal, uv = g.attributes.uv;
  for (let i = 0; i < p.count; i++) {
    const ax = Math.abs(n.getX(i)), ay = Math.abs(n.getY(i)), az = Math.abs(n.getZ(i));
    if (ax >= ay && ax >= az) uv.setXY(i, p.getZ(i) / tile, p.getY(i) / tile);
    else if (ay >= az) uv.setXY(i, p.getX(i) / tile, p.getZ(i) / tile);
    else uv.setXY(i, p.getX(i) / tile, p.getY(i) / tile);
  }
}

export function kit(ctx) {
  const { S, M, T, col } = ctx;
  const tile = m => (m && m.userData && m.userData.tile) || 1;
  let base = new THREE.Matrix4();
  const mxLocal = (x, y, z, ry = 0, rz = 0, rx = 0) => base.clone().multiply(mx(x, y, z, ry, rz, rx));

  /* ---- frame: everything between begin(x,y,z,ry) and end() is expressed in the piece's own frame ---- */
  const stack = [];
  const begin = (x, y, z, ry = 0) => { stack.push(base); base = base.clone().multiply(mx(x, y, z, ry)); };
  const end = () => { base = stack.pop(); };

  /* ---- primitives (centre-based: cx, cy, cz are the centre; w, h, d the size) ---- */
  const b = (cx, cy, cz, w, h, d, m, r = 0, ry = 0) => {
    const g = r > 0 ? roundedBox(w, h, d, r) : new THREE.BoxGeometry(w, h, d);
    metreUV(g, tile(m)); S.geo(g, m, mxLocal(cx, cy, cz, ry));
  };
  const bb = (x0, x1, y0, y1, z0, z1, m, r = 0) => b((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, Math.abs(x1 - x0), Math.abs(y1 - y0), Math.abs(z1 - z0), m, r);
  const cyl = (cx, cy, cz, rt, rb, h, m, seg = 20, rz = 0, rx = 0) => { const g = new THREE.CylinderGeometry(rt, rb, h, seg); metreUV(g, tile(m)); S.geo(g, m, mxLocal(cx, cy, cz, 0, rz, rx)); };
  const sph = (cx, cy, cz, rr, m, sx = 1, sy = 1, sz = 1, seg = 20) => { const g = new THREE.SphereGeometry(rr, seg, Math.max(8, seg >> 1)); g.scale(sx, sy, sz); S.geo(g, m, mxLocal(cx, cy, cz)); };
  const tor = (cx, cy, cz, R, rr, m, rx = Math.PI / 2, seg = 36) => { const g = new THREE.TorusGeometry(R, rr, 10, seg); S.geo(g, m, mxLocal(cx, cy, cz, 0, 0, rx)); };
  const plane = (cx, cy, cz, w, h, m, ry = 0, rx = 0) => { const g = new THREE.PlaneGeometry(w, h); S.geo(g, m, mxLocal(cx, cy, cz, ry, 0, rx)); };
  const world = (lx, lz) => { const v = new THREE.Vector3(lx, 0, lz).applyMatrix4(base); return [v.x, v.z]; };
  /* collider of a local rectangle (rotated pieces use their world bounds) */
  const block = (lx0, lx1, lz0, lz1, y0, y1) => {
    const pts = [world(lx0, lz0), world(lx1, lz0), world(lx1, lz1), world(lx0, lz1)];
    col(Math.min(...pts.map(p => p[0])), Math.max(...pts.map(p => p[0])), Math.min(...pts.map(p => p[1])), Math.max(...pts.map(p => p[1])), y0, y1);
  };
  const worldY = () => new THREE.Vector3(0, 0, 0).applyMatrix4(base).y;

  /* ======================= finished pieces ======================= */
  const K = { begin, end, b, bb, cyl, sph, tor, plane, block, world };

  /* sofa: w wide (x), d deep (z), the seat faces +Z. fab = upholstery material */
  K.sofa = (x, y, z, ry, w, d, fab, o = {}) => {
    begin(x, y, z, ry);
    const seatH = 0.42, arm = o.arm === undefined ? 0.2 : o.arm, backT = 0.22, legM = o.leg || M.brass, hw = w / 2;
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) cyl(sx * (hw - 0.14), 0.07, sz * (d / 2 - 0.14), 0.022, 0.016, 0.14, legM, 8);
    b(0, 0.22, 0, w - 0.02, 0.16, d - 0.02, fab, 0.04);                                   // base
    const n = o.seats || Math.max(2, Math.round((w - arm * 2) / 0.78)), sw = (w - arm * 2) / n;
    for (let i = 0; i < n; i++) {                                                         // seat cushions
      const cx = -hw + arm + sw * (i + 0.5);
      b(cx, seatH - 0.03, 0.08, sw - 0.02, 0.17, d - backT - 0.1, fab, 0.07);
      b(cx, seatH + 0.28, -d / 2 + backT / 2 + 0.07, sw - 0.03, 0.46, backT - 0.04, fab, 0.09, 0);   // back cushion
    }
    b(0, 0.5, -d / 2 + 0.06, w, 0.58, 0.14, fab, 0.05);                                     // back frame
    b(-hw + arm / 2, 0.36 + 0.14, 0, arm, 0.52, d, fab, 0.07); b(hw - arm / 2, 0.36 + 0.14, 0, arm, 0.52, d, fab, 0.07);       // arms
    if (o.pillows) o.pillows.forEach((p, i) => { const px = -hw + arm + sw * (0.5 + p[0]); b(px, seatH + 0.3, -d / 2 + backT + 0.12, 0.42, 0.38, 0.12, p[1], 0.05, p[2] || 0); });
    block(-hw, hw, -d / 2, d / 2, worldY(), worldY() + 1.0);
    end();
  };
  K.chair = (x, y, z, ry, fab, o = {}) => {                                               // lounge armchair, seat faces +Z
    begin(x, y, z, ry); const w = o.w || 0.85, d = o.d || 0.85, hw = w / 2;
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) cyl(sx * (hw - 0.1), 0.1, sz * (d / 2 - 0.1), 0.02, 0.014, 0.2, o.leg || M.brass, 8);
    b(0, 0.27, 0, w, 0.16, d, fab, 0.05); b(0, 0.43, 0.06, w - 0.3, 0.16, d - 0.28, fab, 0.07);
    b(0, 0.68, -d / 2 + 0.1, w - 0.04, 0.62, 0.2, fab, 0.09);
    b(-hw + 0.08, 0.5, 0, 0.16, 0.28, d - 0.06, fab, 0.06); b(hw - 0.08, 0.5, 0, 0.16, 0.28, d - 0.06, fab, 0.06);
    block(-hw, hw, -d / 2, d / 2, worldY(), worldY() + 0.9); end();
  };
  K.dchair = (x, y, z, ry, fab, wood = M.walnut) => {                                      // dining chair, seat faces +Z
    begin(x, y, z, ry);
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) cyl(sx * 0.2, 0.22, sz * 0.2, 0.014, 0.011, 0.44, M.steel, 8);
    b(0, 0.46, 0, 0.5, 0.06, 0.48, fab, 0.025);
    b(0, 0.72, -0.22, 0.46, 0.4, 0.05, fab, 0.02); b(0, 0.55, -0.22, 0.4, 0.07, 0.04, wood, 0.012);
    block(-0.25, 0.25, -0.25, 0.25, worldY(), worldY() + 0.9); end();
  };
  K.stool = (x, y, z, h = 0.68) => {
    begin(x, y, z, 0);
    cyl(0, h * 0.5, 0, 0.018, 0.018, h, M.steel, 8); cyl(0, 0.02, 0, 0.17, 0.17, 0.03, M.steel, 20); tor(0, h * 0.32, 0, 0.14, 0.008, M.steel);
    cyl(0, h + 0.03, 0, 0.19, 0.19, 0.07, M.leather, 24); block(-0.2, 0.2, -0.2, 0.2, worldY(), worldY() + h + 0.1); end();
  };
  K.table = (x, y, z, ry, w, d, h, topM, o = {}) => {                                       // rectangular table with slim legs
    begin(x, y, z, ry);
    b(0, h - 0.025, 0, w, 0.05, d, topM, o.r === undefined ? 0.01 : o.r);
    const lm = o.leg || M.steel; for (const sx of [-1, 1]) for (const sz of [-1, 1]) b(sx * (w / 2 - 0.07), (h - 0.05) / 2, sz * (d / 2 - 0.07), 0.04, h - 0.05, 0.04, lm);
    if (!o.noCol) block(-w / 2, w / 2, -d / 2, d / 2, worldY(), worldY() + h); end();
  };
  K.roundTable = (x, y, z, rr, h, topM, baseM = M.brass) => {
    begin(x, y, z, 0);
    cyl(0, h - 0.025, 0, rr, rr, 0.05, topM, 40); cyl(0, h / 2, 0, 0.09, 0.14, h - 0.05, baseM, 16); cyl(0, 0.02, 0, rr * 0.42, rr * 0.42, 0.04, baseM, 28);
    block(-rr, rr, -rr, rr, worldY(), worldY() + h); end();
  };
  K.lamp = (x, y, z, h, o = {}) => {                                                        // floor / table lamp with a glowing shade
    begin(x, y, z, 0);
    cyl(0, 0.015, 0, 0.12, 0.13, 0.03, M.black, 16); cyl(0, h * 0.5, 0, 0.012, 0.012, h, o.pole || M.brass, 8);
    cyl(0, h + 0.1, 0, o.r || 0.17, (o.r || 0.17) * 1.2, 0.3, M.lamp, 20);
    const p = world(0, 0); end(); ctx.glowP('m', p[0], worldYAt(y) + h + 0.12, p[1], 0xffc884, 0.9);
    void p;
  };
  const worldYAt = y => y;                                                               // lamps pass their floor y absolutely

  K.bed = (x, y, z, ry, w, l, o = {}) => {                                                  // head at -Z, foot at +Z
    begin(x, y, z, ry); const hw = w / 2;
    b(0, 0.17, 0, w + 0.14, 0.26, l + 0.1, o.frame || M.walnutD, 0.03);                      // plinth
    b(0, 0.38, 0.04, w, 0.2, l - 0.04, M.linen, 0.07);                                          // mattress
    b(0, 0.5, 0.2, w - 0.02, 0.07, l * 0.72, o.cover || M.fabricB, 0.04);                       // duvet
    b(0, 0.52, l * 0.34, w + 0.02, 0.1, 0.5, o.throwM || M.fabricD, 0.04);                      // folded throw at the foot
    for (const sx of [-1, 1]) { b(sx * hw * 0.5, 0.56, -l / 2 + 0.32, hw * 0.88, 0.14, 0.4, M.whiteMatte, 0.06, sx * 0.04); b(sx * hw * 0.5, 0.62, -l / 2 + 0.2, hw * 0.7, 0.34, 0.16, o.cushion || M.fabricW, 0.06, 0); }
    b(0, 0.7, -l / 2 - 0.05, w + 0.3, 1.1, 0.1, o.head || M.fabricD, 0.05);                      // upholstered headboard
    for (const sx of [-1, 1]) { b(sx * (hw + 0.35), 0.28, -l / 2 + 0.1, 0.42, 0.5, 0.4, M.walnut, 0.015); b(sx * (hw + 0.35), 0.56, -l / 2 + 0.1, 0.44, 0.03, 0.42, M.marble); }
    block(-hw - 0.14, hw + 0.14, -l / 2 - 0.1, l / 2 + 0.05, worldY(), worldY() + 0.8); end();
    const lp = [ -(hw + 0.35), hw + 0.35 ]; void lp;
  };
  K.shelf = (x, y, z, ry, w, h, d, rows, o = {}) => {                                         // bookcase against a wall (back at -Z, open to +Z)
    begin(x, y, z, ry); const t = 0.03, hw = w / 2, mat = o.m || M.walnut;
    b(0, h / 2, -d / 2 + 0.01, w, h, 0.02, M.dark);                                              // back panel
    b(-hw + t / 2, h / 2, 0, t, h, d, mat); b(hw - t / 2, h / 2, 0, t, h, d, mat); b(0, h - t / 2, 0, w, t, d, mat); b(0, 0.06, 0, w, 0.12, d, mat);
    const vm = (o.vMid || 0);
    for (let r = 0; r <= rows; r++) {
      const sy = 0.12 + (h - 0.12 - t) * r / rows; if (r > 0 && r < rows) b(0, sy, 0, w - t * 2, t, d, mat);
      if (r < rows) {                                                                           // a row of books (textured blocks of varying heights) + an object now and then
        const y0 = sy + (r === 0 ? 0 : t / 2), rowH = (h - 0.12 - t) / rows - t, x0 = -hw + t + 0.02, x1 = hw - t - 0.02;
        const gap = o.gap && ((r + (o.gapSeed || 0)) % 3 === 1) ? 0.3 : 0;
        const run0 = x0, run1 = x1 - gap * 2;
        b((run0 + run1) / 2, y0 + rowH * 0.46, -d / 2 + (d - 0.06) / 2 + 0.03, run1 - run0, rowH * 0.88, d - 0.1, M.books);
        if (gap) { const gx = x1 - gap; sph(gx, y0 + 0.12, 0, 0.1, M.ceramic); cyl(gx - 0.12, y0 + 0.1, 0.02, 0.05, 0.05, 0.2, M.brass, 14); }
      }
    }
    if (o.led) { b(0, h - 0.07, d / 2 - 0.04, w - 0.1, 0.012, 0.012, M.ledWarm); }
    block(-hw, hw, -d / 2, d / 2, worldY(), worldY() + h); end();
  };
  /* framed art on a wall: (x, y, z) = centre; wall faces along ry (0 = faces +Z). */
  K.art = (x, y, z, ry, w, h, pm, o = {}) => {
    begin(x, y, z, ry); b(0, 0, 0.012, w + 0.08, h + 0.08, 0.03, o.frame || M.black); plane(0, 0, 0.03, w, h, pm); if (o.light) { b(0, h / 2 + 0.07, 0.07, w * 0.7, 0.025, 0.05, M.ledWarm); } end();
  };
  K.plant = (x, y, z, h, potM = M.potD, hedgeM = M.hedgeD) => {                              // big indoor plant: trunk + leaf clusters
    begin(x, y, z, 0); cyl(0, 0.24, 0, 0.26, 0.2, 0.48, potM, 20); cyl(0, 0.46, 0, 0.23, 0.23, 0.04, M.soil, 16); cyl(0, 0.48 + h * 0.3, 0, 0.025, 0.04, h * 0.6, M.trunk, 8);
    for (let i = 0; i < 6; i++) { const a = i * 1.1; sph(Math.cos(a) * 0.22, 0.7 + h * 0.5 + (i % 3) * h * 0.11, Math.sin(a) * 0.22, 0.24 + (i % 2) * 0.06, hedgeM, 1, 0.8, 1, 12); }
    sph(0, 0.5 + h * 0.8, 0, 0.3, hedgeM, 1, 0.8, 1, 12); block(-0.28, 0.28, -0.28, 0.28, worldY(), worldY() + 1.2); end();
  };
  K.rug = (x, y, z, w, d, ry = 0, m = M.rug) => { begin(x, y, z, ry); b(0, 0.012, 0, w, 0.024, d, m); end(); };
  K.downlight = (x, y, z, floorY, hex = 0xfff0dc, pool = 0.22, r = 1.3) => {
    S.geo(new THREE.CylinderGeometry(0.075, 0.075, 0.012, 14), M.ledWhite, mx(x, y - 0.006, z));
    S.geo(new THREE.TorusGeometry(0.08, 0.008, 6, 16), M.steel, mx(x, y - 0.004, z, 0, 0, Math.PI / 2));
    if (pool > 0) ctx.lightPool(x, floorY, z, r, hex, pool);
  };
  return K;
}
export { roundedBox, metreUV };
