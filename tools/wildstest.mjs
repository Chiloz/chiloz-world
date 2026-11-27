/* node tools/wildstest.mjs : the mountain trail can be walked to the top, the rock cannot be climbed, and the
   cabins stand clear of the mountain and the hollow. Pure data, no browser. */
globalThis.THREE = { Vector4: class {}, Vector2: class {} };
const W = await import('../public/wilds.js'), P = await import('../public/parkfield.js'), L = await import('../public/layout.js');
const H = (x, z) => P.parkHeight(P.baseH(x, z), x, z) + W.mountainRise(x, z);
let fail = 0; const check = (ok, name) => { console.log((ok ? '  ok   ' : '  FAIL ') + name); if (!ok) fail++; };
const walk = (x, z, tx, tz, max) => { for (let k = 0; k < max; k++) { const d = Math.hypot(tx - x, tz - z); if (d < 0.5) break; const sx = (tx - x) / d * 0.12, sz = (tz - z) / d * 0.12; if (!W.tooSteep(H, x, z, x + sx, z)) x += sx; if (!W.tooSteep(H, x, z, x, z + sz)) z += sz; } return { x, z }; };
const T = W.TRAIL; let p = { x: T[0].x, z: T[0].z }, reached = true;
for (let i = 1; i < T.length && reached; i++) { p = walk(p.x, p.z, T[i].x, T[i].z, 400); reached = Math.hypot(p.x - T[i].x, p.z - T[i].z) < 0.6; }
check(reached && H(p.x, p.z) > 100, 'the trail leads to the summit (' + H(p.x, p.z).toFixed(1) + ' m)');
let best = 0;
for (let a = 0; a < 24; a++) { const th = a / 24 * Math.PI * 2, M = W.MOUNTAIN; const e = walk(M.x + Math.cos(th) * M.rx, M.z + Math.sin(th) * M.rz, M.x, M.z, 3000); best = Math.max(best, H(e.x, e.z)); }
check(best < 25, 'walking straight at the peak stops low down (' + best.toFixed(1) + ' m)');
check(L.CABINS.length === 12, 'all 12 cabins exist');
check(L.CABINS.every(c => !W.inWilds(c.x, c.z, 10)), 'no cabin on the mountain or in the hollow');
check(W.CAVE_SITES.length === 3 && W.CAVE_SITES.every(c => Math.abs(H(c.x + c.ix * 5, c.z + c.iz * 5) - H(c.x, c.z)) < 1.2), 'three cave ledges are flat to walk onto');
console.log(fail ? 'WILDSTEST: FAIL' : 'WILDSTEST: PASS'); process.exit(fail ? 1 : 0);
