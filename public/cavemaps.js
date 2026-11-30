/* cavemaps.js — the three caves: floor plans and the flavour of every room. Plain data plus one dress() per room.
   A plan is rectangles on a grid of CELL metres: [column, row, width, depth], row grows going deeper (world -z).
   Add a room: push it to rooms[], join it with a corridor rectangle. underworld.js builds walls from the grid. */
export const CELL = 2, CORRIDOR_H = 3.6;

/* the same four-room shape, mirrored for the middle cave so they don't feel alike */
function plan(mirror) {
  const m = ([i, j, w, d]) => mirror ? [20 - i - w, j, w, d] : [i, j, w, d];
  return {
    rooms: [[6, 0, 7, 7], [1, 11, 10, 8], [8, 22, 12, 9], [3, 36, 14, 11]].map(m),
    corridors: [[[8, 7, 2, 4], 0], [[8, 9, 2, 2], 0], [[10, 14, 7, 2], 1], [[15, 16, 2, 6], 1], [[9, 31, 2, 5], 2]].map(([r, room]) => ({ rect: m(r), room }))
  };
}
const withRooms = (p, rooms) => rooms.map((r, i) => Object.assign({ rect: p.rooms[i] }, r));

/* ---------- little builders shared by several rooms ---------- */
const scatter = (k, r, name, n, o = {}) => {
  for (let i = 0; i < n; i++) {
    const side = (k.rng() * 4) | 0, u = k.rng(), m = 0.9 + k.rng() * (o.inset || 0.8);
    const x = side === 0 ? r.x0 + m : side === 1 ? r.x1 - m : r.x0 + 1 + u * (r.x1 - r.x0 - 2);
    const z = side === 2 ? r.z0 + m : side === 3 ? r.z1 - m : r.z0 + 1 + u * (r.z1 - r.z0 - 2);
    if (Math.abs(x - r.cx) < 2.4 && (side === 2 || side === 3)) continue;          // keep the doorways clear
    k.prop(name, x, z, { ry: k.rng() * k.TAU, s: (o.s || 1) * (0.8 + k.rng() * 0.4), y: o.y || 0, solid: o.solid });
  }
};
const webs = (k, r, n) => { for (let i = 0; i < n; i++) { const left = i % 2 === 0; k.prop(i % 3 ? 'Cobweb' : 'Cobweb2', left ? r.x0 + 0.7 : r.x1 - 0.7, r.z0 + 1 + k.rng() * (r.z1 - r.z0 - 2), { y: 1.6 + k.rng() * 1.6, ry: left ? Math.PI / 2 : -Math.PI / 2, s: 1.6 + k.rng() }); } };
const sideTorches = (k, r, color, frac = [0.3, 0.7]) => frac.forEach(f => { const z = r.z0 + (r.z1 - r.z0) * f; k.torch(r.x0 + 0.55, z, Math.PI / 2, color); k.torch(r.x1 - 0.55, z, -Math.PI / 2, color); });
function crystals(k, x, z, color, s) {
  for (let i = 0; i < 5; i++) {
    const h = (0.7 + k.rng() * 1.6) * s, g = new k.THREE.ConeGeometry(h * 0.14, h, 5);
    const m = k.mesh(g, color, { emissive: new k.THREE.Color(color).multiplyScalar(0.6).getHex(), shine: 120, opacity: 0.92 });
    m.position.set(x + (k.rng() - 0.5) * s, h * 0.4, z + (k.rng() - 0.5) * s); m.rotation.set((k.rng() - 0.5) * 0.8, k.rng() * 3, (k.rng() - 0.5) * 0.8);
  }
  k.glow(x, 0.8 * s, z, color, 2.6 * s, 0.4); k.solid(x, z, 0.5 * s);
}
function mushroom(k, x, z, color, s) {
  const stem = k.mesh(new k.THREE.CylinderGeometry(0.09 * s, 0.16 * s, 1.3 * s, 7), 0xb9b39a); stem.position.set(x, 0.65 * s, z);
  const cap = k.mesh(new k.THREE.SphereGeometry(0.62 * s, 10, 6, 0, k.TAU, 0, Math.PI / 2), color, { emissive: new k.THREE.Color(color).multiplyScalar(0.55).getHex() }); cap.position.set(x, 1.2 * s, z); cap.scale.y = 0.65;
  k.glow(x, 1.2 * s, z, color, 2.1 * s, 0.3); k.solid(x, z, 0.2 * s);
  const ph = k.rng() * 6; k.anim.push(t => { const p = 1 + 0.04 * Math.sin(t * 1.6 + ph); cap.scale.set(p, 0.65 * p, p); });
}
function pool(k, x, z, rx, rz, color, opacity, wave) {
  const g = new k.THREE.CircleGeometry(1, 30); g.rotateX(-Math.PI / 2);
  const m = k.mesh(g, color, { shine: 140, opacity }); m.position.set(x, 0.06, z); m.scale.set(rx, 1, rz);
  const rim = k.mesh(new k.THREE.TorusGeometry(1, 0.07, 6, 30), 0x2b2723); rim.rotation.x = -Math.PI / 2; rim.position.set(x, 0.06, z); rim.scale.set(rx, rz, 1.6);
  for (let a = 0; a < k.TAU; a += 0.35) k.solid(x + Math.cos(a) * (rx - 0.25), z + Math.sin(a) * (rz - 0.25), 0.2);
  k.anim.push(t => { m.position.y = 0.06 + Math.sin(t * wave) * 0.015; });
  return m;
}

/* ====================== 1. THE CRYSTAL THROAT: wet stone, living light ====================== */
const A = plan(false);
const crystal = {
  id: 'crystal', name: 'THE CRYSTAL THROAT', y: -44, ox: -50, oz: -334, seed: 111, shine: 40, eye: 0x7fe9ff, noises: ['drip', 'drip', 'chime', 'whisper'], corridors: A.corridors,
  rooms: withRooms(A, [
    { name: 'The Webbed Gate', line: 'Something spun these. Something big.', h: 4.4, wall: 0x59606a, floor: 0x3b3f45, fog: 0x07090c, dense: 0.05, sky: 0x7c8aa0, amb: 0.55,
      dress(k, r) { sideTorches(k, r, 0xffa040, [0.55]); webs(k, r, 14); scatter(k, r, 'Skull', 5, { s: 0.8 }); scatter(k, r, 'Bricks', 4, { s: 0.7 }); scatter(k, r, 'Pot1_Broken', 3); } },
    { name: 'The Glowworm Gallery', line: 'Put your torch down. Look up. Don’t breathe so loud.', h: 5.4, wall: 0x2f4650, floor: 0x233138, fog: 0x031014, dense: 0.04, sky: 0x2f8f8a, amb: 0.5, bats: true,
      dress(k, r) {
        k.motes(r, 0x6effd8, 420, 0.16, r.h - 0.5, r.h - 0.1, 0); k.motes(r, 0x9fffe6, 60, 0.07, 0.4, r.h - 1, 0.07);
        for (let i = 0; i < 38; i++) { const x = r.x0 + 1 + k.rng() * (r.x1 - r.x0 - 2), z = r.z0 + 1 + k.rng() * (r.z1 - r.z0 - 2), len = 0.5 + k.rng() * 2; const th = k.mesh(new k.THREE.CylinderGeometry(0.008, 0.008, len, 3), 0x7fffe0, { basic: true, opacity: 0.5 }); th.position.set(x, r.h - len / 2, z); k.glow(x, r.h - len, z, 0x7fffe0, 0.22); }
        k.light(r.cx - 4, 3.5, r.cz, 0x3fffd0, 0.9, 14); k.light(r.cx + 4, 3.5, r.cz, 0x35c8ff, 0.9, 14);
        scatter(k, r, 'Bricks', 5, { s: 0.8 });
      } },
    { name: 'The Crystal Cathedral', line: 'They hum when you get close.', h: 7.5, wall: 0x453a63, floor: 0x2a2440, fog: 0x0c0618, dense: 0.028, sky: 0x8a6cff, amb: 0.6, sting: 'chime',
      dress(k, r) {
        const colours = [0x58e0ff, 0xb46bff, 0xff6bd0, 0x6bffb0];
        [[0.12, 0.2], [0.85, 0.15], [0.16, 0.55], [0.86, 0.62], [0.2, 0.86], [0.8, 0.88], [0.3, 0.4], [0.7, 0.4]].forEach(([u, v], i) => {
          const x = r.x0 + u * (r.x1 - r.x0), z = r.z0 + v * (r.z1 - r.z0), c = colours[i % 4]; crystals(k, x, z, c, i > 5 ? 1.2 : 2.0); k.light(x, 2, z, c, 0.9, 12, 0.08);
        });
        crystals(k, r.cx, r.cz, 0x8fdcff, 2.8); k.motes(r, 0xd8c8ff, 130, 0.09, 0.3, 6, 0.12);
      } },
    { name: 'The Mirror Pool', line: 'Your reflection is half a second late.', h: 6.8, wall: 0x2c333d, floor: 0x1c2128, fog: 0x04070d, dense: 0.033, sky: 0x4a6a9a, amb: 0.5, sting: 'whisper',
      dress(k, r) {
        pool(k, r.cx, r.cz, 7.5, 5.5, 0x07121f, 0.96, 1.1); k.glow(r.cx, 0.3, r.cz, 0x4f9dff, 9, 0.16);
        [[r.x0 + 2.2, r.cz + 3, Math.PI / 2], [r.x1 - 2.2, r.cz + 3, -Math.PI / 2]].forEach(([x, z, ry]) => k.prop('Statue_Fox', x, z, { ry, s: 1.2, solid: 0.9 }));
        [[r.x0 + 2.2, r.cz - 4, Math.PI / 2], [r.x1 - 2.2, r.cz - 4, -Math.PI / 2]].forEach(([x, z, ry]) => { k.prop('Column_Round', x, z, { s: 1.5, solid: 0.55 }); k.prop('Candles_2', x + Math.sin(ry) * 1.1, z, { s: 1.2 }); k.light(x + Math.sin(ry) * 1.1, 1, z, 0xffb060, 0.7, 7, 0.2); });
        const orb = k.mesh(new k.THREE.IcosahedronGeometry(0.55, 1), 0xbfe0ff, { emissive: 0x5f9fe0 }); const halo = k.glow(r.cx, 3, r.cz, 0x9fd0ff, 3, 0.7);
        k.light(r.cx, 3, r.cz, 0x7fbfff, 1.3, 18);
        k.anim.push(t => { orb.position.set(r.cx, 3 + Math.sin(t * 0.8) * 0.3, r.cz); orb.rotation.y = t * 0.4; halo.position.copy(orb.position); });
        k.motes(r, 0x8fc8ff, 90, 0.08, 0.2, 5, 0.09);
      } }
  ])
};

/* ====================== 2. THE BURIED CITY: somebody lived down here ====================== */
const B = plan(true);
const buried = {
  id: 'buried', name: 'THE BURIED CITY', y: -62, ox: -8, oz: -334, seed: 222, shine: 6, eye: 0xffd27f, noises: ['whisper', 'stone', 'drum', 'whisper'], corridors: B.corridors,
  rooms: withRooms(B, [
    { name: 'The Broken Gate', line: 'Doors this big were not built to keep people out.', h: 5.4, wall: 0x62513d, floor: 0x3d3328, fog: 0x0e0a06, dense: 0.04, sky: 0xb89a70, amb: 0.5,
      dress(k, r) {
        sideTorches(k, r, 0xff9030, [0.35, 0.75]);
        k.prop('Arch_Gothic', r.cx, r.z0 + 1.1, { s: 1.35 }); k.solid(r.cx - 1.9, r.z0 + 1.1, 0.3); k.solid(r.cx + 1.9, r.z0 + 1.1, 0.3);
        [-3.6, 3.6].forEach(dx => { k.prop('Doors_GothicArch', r.cx + dx, r.z0 + 0.9, { ry: dx > 0 ? -0.5 : 0.5 }); k.prop('Flag_Wall', r.cx + dx * 1.35, r.z0 + 0.65, { y: 2.2 }); });
        scatter(k, r, 'Wall_Broken', 3, { s: 0.7, solid: 0.6 }); scatter(k, r, 'Bricks', 5); k.prop('Cart', r.x1 - 2.3, r.cz, { ry: 0.7, solid: 1.3 });
      } },
    { name: 'The Hall of Columns', line: 'Count the columns. Then count them again.', h: 6.4, wall: 0x544839, floor: 0x322b22, fog: 0x0b0906, dense: 0.034, sky: 0xa08c6a, amb: 0.45, sting: 'drum',
      dress(k, r) {
        for (const x of [r.x0 + 3.5, r.cx, r.x1 - 3.5]) for (const z of [r.z0 + 3, r.z1 - 3]) { k.prop('Column_Square', x, z, { s: 1.6, solid: 0.55 }); }
        for (const x of [r.x0 + 3.5, r.x1 - 3.5]) { k.torch(x, r.z0 + 3.55, 0); k.torch(x, r.z1 - 3.55, Math.PI); }
        for (let i = 0; i < 4; i++) k.prop('Banner', r.x0 + 2.5 + i * 5, r.z0 + 0.6, { y: 2 });
        scatter(k, r, 'Pot1', 6, { solid: 0.35 }); scatter(k, r, 'Pot3_Broken', 6); scatter(k, r, 'Column_Round_Short', 3, { solid: 0.3 });
        k.motes(r, 0xd8bc88, 160, 0.05, 0.2, 5.5, -0.06);
      } },
    { name: 'The Library of Dust', line: 'One book is open. The ink is still wet.', h: 5.2, wall: 0x5c4636, floor: 0x3a2b21, fog: 0x100a05, dense: 0.036, sky: 0xc08a50, amb: 0.45, sting: 'whisper',
      dress(k, r) {
        for (let z = r.z0 + 2; z < r.z1 - 1; z += 2.3) { k.prop(k.rng() < 0.7 ? 'Bookcase_Full' : 'Bookcase_Empty', r.x0 + 0.75, z, { ry: Math.PI / 2, solid: 0.7 }); k.prop(k.rng() < 0.7 ? 'Bookcase_Full' : 'Bookcase_Empty', r.x1 - 0.75, z, { ry: -Math.PI / 2, solid: 0.7 }); }
        [[-5, -2], [5, -2], [-5, 3], [5, 3]].forEach(([dx, dz]) => { k.prop('Table_Small', r.cx + dx, r.cz + dz, { solid: 0.85 }); k.prop('Candles_1', r.cx + dx, r.cz + dz, { y: 0.85 }); k.prop('Chair', r.cx + dx + 1.2, r.cz + dz, { ry: -Math.PI / 2 + k.rng(), solid: 0.3 }); k.light(r.cx + dx, 1.8, r.cz + dz, 0xffb458, 0.85, 9, 0.25); k.glow(r.cx + dx, 1.55, r.cz + dz, 0xffc070, 0.9, 0.7); });
        webs(k, r, 8); k.motes(r, 0xe8d0a0, 150, 0.04, 0.3, 4.5, 0.03);
        /* one book floats and turns by itself */
        const book = k.mesh(new k.THREE.BoxGeometry(0.7, 0.09, 0.5), 0x6b1f1a, { emissive: 0x2a0805 }); const aura = k.glow(r.cx, 1.8, r.cz, 0xffe0a0, 1.7, 0.5);
        k.anim.push(t => { book.position.set(r.cx, 1.7 + Math.sin(t) * 0.18, r.cz); book.rotation.set(0.4, t * 0.5, 0); aura.position.copy(book.position); });
        k.light(r.cx, 2, r.cz, 0xffe0a0, 0.8, 8, 0.4);
      } },
    { name: 'The Stag King’s Hall', line: 'Take nothing. He remembers faces.', h: 8, wall: 0x66522f, floor: 0x2f2314, fog: 0x120c04, dense: 0.026, sky: 0xe0b060, amb: 0.55, sting: 'drum',
      dress(k, r) {
        const back = r.z0 + 5.5;
        k.prop('Pedestal', r.cx, back, { s: 1.4, solid: 1.4 }); k.prop('Statue_Stag', r.cx, back, { y: 3.0, s: 1.15, ry: -Math.PI / 2 });
        k.light(r.cx, 6.5, back + 2.5, 0xffd070, 1.4, 16);
        [-6.5, 6.5].forEach(dx => [3, 8, 13].forEach(dz => { k.prop('Column_Round', r.cx + dx, r.z0 + dz + 2, { s: 1.9, solid: 0.7 }); }));
        for (let i = 0; i < 46; i++) { const x = r.cx + (k.rng() - 0.5) * 9, z = back + 1.4 + k.rng() * 3.5; if (Math.abs(x - r.cx) < 1.4) continue; k.prop(k.rng() < 0.75 ? 'Coin_Pile' : 'Bag_Coins', x, z, { ry: k.rng() * 6, s: 1.5 + k.rng() * 2.5 }); }
        [-4.2, 4.2].forEach(dx => { k.prop('Chest', r.cx + dx, back + 1, { s: 1.2, solid: 0.7 }); k.glow(r.cx + dx, 0.9, back + 1.2, 0xffd060, 1.8, 0.55); k.prop('Woodfire', r.cx + dx * 1.5, back - 2, { s: 1.3, solid: 0.6 }); k.light(r.cx + dx * 1.5, 1.4, back - 2, 0xff7020, 1.3, 13, 0.3); k.glow(r.cx + dx * 1.5, 0.9, back - 2, 0xff8030, 2.2, 0.8); });
        for (let z = back + 6; z < r.z1 - 1; z += 3) { k.prop('Candles_2', r.cx - 2.6, z); k.prop('Candles_2', r.cx + 2.6, z); k.glow(r.cx - 2.6, 0.7, z, 0xffb458, 0.7); k.glow(r.cx + 2.6, 0.7, z, 0xffb458, 0.7); }
      } }
  ])
};

/* ====================== 3. THE MAW: do not go in there ====================== */
const C = plan(false);
const maw = {
  id: 'maw', name: 'THE MAW', y: -82, ox: 36, oz: -334, seed: 333, shine: 20, eye: 0xff2a10, noises: ['growl', 'whisper', 'chains', 'heart'], corridors: C.corridors,
  rooms: withRooms(C, [
    { name: 'The Bone Throat', line: 'None of these walked back out.', h: 3.9, wall: 0x4f3a34, floor: 0x2e221f, fog: 0x0b0302, dense: 0.062, sky: 0x8a4438, amb: 0.4, sting: 'growl',
      dress(k, r) {
        sideTorches(k, r, 0xff4a20, [0.6]);
        for (let i = 0; i < 40; i++) { const left = i % 2 === 0, x = left ? r.x0 + 0.7 + k.rng() * 1.6 : r.x1 - 0.7 - k.rng() * 1.6; k.prop('Skull', x, r.z0 + 1 + k.rng() * (r.z1 - r.z0 - 2), { ry: k.rng() * 6, s: 0.7 + k.rng() * 0.6 }); }
        [[-4, -3], [4, -1], [-4.4, 2.5], [4.2, 3.5]].forEach(([dx, dz]) => k.prop('Spikes', r.cx + dx, r.cz + dz, { s: 0.9, solid: 0.8 }));
        k.prop('BearTrap_Open', r.cx - 1.8, r.cz - 2, { ry: 1 }); webs(k, r, 5);
      } },
    { name: 'The Forgotten Cells', line: 'One of the doors was opened from the inside.', h: 4.6, wall: 0x3d3f45, floor: 0x222327, fog: 0x040405, dense: 0.055, sky: 0x586070, amb: 0.38, sting: 'chains',
      dress(k, r) {
        for (let x = r.x0 + 2; x < r.x1 - 1.5; x += 2.5) {
          if (Math.abs(x - r.cx) < 2) continue;
          [[r.z0 + 3, 1], [r.z1 - 3, -1]].forEach(([z, s]) => { k.prop('Arch_bars', x, z, { s: 1.05, ry: k.rng() < 0.15 ? 0.9 : 0 }); for (let d = -1; d <= 1; d += 0.5) k.solid(x + d, z, 0.15); k.prop('Skull', x + k.rng() - 0.5, z - s * 1.6, { s: 0.8, ry: k.rng() * 6 }); if (k.rng() < 0.5) k.prop('Pot3_Broken', x, z - s * 2); });
        }
        const l = k.torch(r.x0 + 0.55, r.cz, Math.PI / 2, 0xff7a30); k.torch(r.x1 - 0.55, r.cz, -Math.PI / 2, 0xff7a30);
        k.anim.push(t => { if (t > l.off + 4 && Math.sin(t * 0.9) > 0.985) l.off = t + 0.8; });              // one torch keeps dying
        k.prop('Barrel', r.cx - 3, r.cz, { solid: 0.5 }); k.prop('Crate', r.cx + 3, r.cz + 0.5, { solid: 0.55 }); k.prop('Fence_Straight_Modular', r.cx + 3, r.cz - 1.4, { y: 1 });
      } },
    { name: 'The Rotting Garden', line: 'The spores are glad you came.', h: 6, wall: 0x2f4028, floor: 0x1d2818, fog: 0x071004, dense: 0.043, sky: 0x70c050, amb: 0.45, bats: true,
      dress(k, r) {
        const colours = [0x8cff4a, 0xd4ff40, 0x40ffa0, 0xb050ff];
        for (let i = 0; i < 30; i++) { const x = r.x0 + 1.5 + k.rng() * (r.x1 - r.x0 - 3), z = r.z0 + 1.5 + k.rng() * (r.z1 - r.z0 - 3); if (Math.abs(x - r.cx) < 2.2 || Math.abs(z - r.cz) < 1.4) continue; mushroom(k, x, z, colours[i % 4], 0.5 + k.rng() * k.rng() * 2.4); }
        k.light(r.x0 + 4, 2.4, r.z0 + 4, 0x7cff40, 1.1, 14, 0.1); k.light(r.x1 - 4, 2.4, r.z1 - 4, 0xc050ff, 1.1, 14, 0.1); k.light(r.cx, 3, r.cz, 0x40ff90, 0.8, 14, 0.15);
        scatter(k, r, 'DeadTree_3', 6, { s: 1.1, solid: 0.4 }); k.motes(r, 0xb8ff70, 260, 0.09, 0.1, 5, 0.16);
      } },
    { name: 'The Heart of the Mountain', line: 'It is beating. It has always been beating.', h: 9, wall: 0x3a1c14, floor: 0x1e100c, fog: 0x180400, dense: 0.024, sky: 0xff5a20, amb: 0.45, sting: 'heart',
      dress(k, r) {
        const lavaZ = r.cz - 1;
        [-8.5, 8.5].forEach(dx => {                                    // lava on both sides of the causeway
          const lava = pool(k, r.cx + dx, lavaZ, 5, 8.5, 0xff5a10, 0.97, 2.2); lava.material.emissive.setHex(0xd23a00);
          k.glow(r.cx + dx, 0.5, lavaZ, 0xff6a10, 12, 0.45); k.light(r.cx + dx * 0.8, 1.6, lavaZ + 4, 0xff5a10, 1.5, 17, 0.12); k.light(r.cx + dx * 0.8, 1.6, lavaZ - 4, 0xff3a00, 1.5, 17, 0.12);
          k.motes({ x0: r.cx + dx - 4, x1: r.cx + dx + 4, z0: lavaZ - 7, z1: lavaZ + 7 }, 0xffa040, 90, 0.12, 0.1, 7, 0.9);
        });
        const hz = r.z0 + 6;
        const heart = k.mesh(new k.THREE.IcosahedronGeometry(1.5, 1), 0x8a0f0a, { emissive: 0x5a0400, shine: 90 }); heart.position.set(r.cx, 4.6, hz);
        const halo = k.glow(r.cx, 4.6, hz, 0xff2a10, 7, 0.55); k.light(r.cx, 4.6, hz + 2, 0xff1a08, 1.6, 20);
        for (let i = 0; i < 7; i++) { const a = i / 7 * k.TAU, root = k.mesh(new k.THREE.CylinderGeometry(0.05, 0.22, 6, 5), 0x2a0805, { emissive: 0x1a0200 }); root.position.set(r.cx + Math.cos(a) * 2.4, 5.8, hz + Math.sin(a) * 1.6); root.rotation.set(Math.sin(a) * 0.7, 0, -Math.cos(a) * 0.9); }
        k.anim.push(t => { const beat = Math.pow(Math.max(0, Math.sin(t * 4.2)), 12) + 0.6 * Math.pow(Math.max(0, Math.sin(t * 4.2 - 0.7)), 12); heart.scale.setScalar(1 + beat * 0.16); heart.rotation.y = t * 0.2; halo.scale.setScalar(6.5 + beat * 3); });
        k.prop('Spikes', r.cx - 2.6, hz + 1, { s: 1.2, solid: 1 }); k.prop('Spikes', r.cx + 2.6, hz + 1, { s: 1.2, solid: 1 });
        for (let i = 0; i < 14; i++) k.prop('Skull', r.cx + (k.rng() - 0.5) * 3.6, hz + 0.6 + k.rng() * 1.2, { ry: k.rng() * 6 });
      } }
  ])
};

/* ====================== 4. BEHIND THE FALLS: the secret one. No mouth anywhere; you swim into the waterfall ====================== */
const falls = {
  id: 'falls', name: 'BEHIND THE FALLS', secret: true, y: -26, ox: 6, oz: -344, seed: 444, shine: 60, eye: 0x9fffe6, noises: ['drip', 'drip', 'drip', 'chime'], corridors: [],
  rooms: [{ rect: [3, 0, 10, 10], name: 'The Hidden Grotto', line: 'The roar fades. Something belongs here, but not yet.', h: 6, wall: 0x31505a, floor: 0x22383d, fog: 0x031013, dense: 0.03, sky: 0x58c8d8, amb: 0.6, sting: 'chime',
    dress(k, r) {
      pool(k, r.cx - 5.2, r.cz, 3, 6, 0x0a4a58, 0.82, 0.7); pool(k, r.cx + 5.2, r.cz, 3, 6, 0x0a4a58, 0.82, 0.7);
      [[0.1, 0.12], [0.9, 0.12], [0.08, 0.88], [0.92, 0.88], [0.5, 0.06]].forEach(([u, v], i) => { const x = r.x0 + u * (r.x1 - r.x0), z = r.z0 + v * (r.z1 - r.z0), c = i % 2 ? 0x58e0ff : 0x6bffb0; crystals(k, x, z, c, 1.3); k.light(x, 1.8, z, c, 0.8, 11, 0.06); });
      k.prop('Pedestal', r.cx, r.z0 + 4, { s: 1.1, solid: 1.1 }); k.glow(r.cx, 2.2, r.z0 + 4, 0xbfffee, 2.6, 0.45); k.light(r.cx, 3, r.z0 + 4.5, 0xbfffee, 0.9, 10, 0.05);
      k.motes(r, 0xaef6ff, 160, 0.07, 0.2, 5.5, -0.25);
    } }]
};

export const CAVES = [crystal, buried, maw, falls];
