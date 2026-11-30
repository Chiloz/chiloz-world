/* node tools/wildstest.mjs : the mountain trail can be walked to the top, the rock cannot be climbed, and the
   cabins stand clear of the mountain and the hollow. Pure data, no browser. */
const W = await import('../public/wilds.js'), P = await import('../public/parkfield.js'), L = await import('../public/layout.js');
const H = (x, z) => W.walkHeight(P.parkHeight(P.baseH(x, z), x, z) + W.mountainRise(x, z), x, z);
let fail = 0; const check = (ok, name) => { console.log((ok ? '  ok   ' : '  FAIL ') + name); if (!ok) fail++; };
const walk = (x, z, tx, tz, max) => { for (let k = 0; k < max; k++) { const d = Math.hypot(tx - x, tz - z); if (d < 0.5) break; const sx = (tx - x) / d * 0.12, sz = (tz - z) / d * 0.12; if (!W.tooSteep(H, x, z, x + sx, z)) x += sx; if (!W.tooSteep(H, x, z, x, z + sz)) z += sz; } return { x, z }; };
const T = W.TRAIL; let p = { x: T[0].x, z: T[0].z }, reached = true;
for (let i = 1; i < T.length && reached; i++) { p = walk(p.x, p.z, T[i].x, T[i].z, 400); reached = Math.hypot(p.x - T[i].x, p.z - T[i].z) < 0.6; }
check(reached && H(p.x, p.z) > 140, 'the trail leads to the summit (' + H(p.x, p.z).toFixed(1) + ' m)');
let best = 0;
for (let a = 0; a < 24; a++) { const th = a / 24 * Math.PI * 2, M = W.MOUNTAIN; const e = walk(M.x + Math.cos(th) * M.rx, M.z + Math.sin(th) * M.rz, M.x, M.z, 3000); best = Math.max(best, H(e.x, e.z)); }
check(best < 45, 'walking straight at the peak stops low down (' + best.toFixed(1) + ' m)');
check(L.CABINS.length === 12, 'all 12 cabins exist');
check(L.CABINS.every(c => !W.inWilds(c.x, c.z, 10)), 'no cabin on the mountain or in the hollow');
check(W.CAVE_SITES.length === 3 && W.CAVE_SITES.every(c => Math.abs(H(c.x + c.ix * 5, c.z + c.iz * 5) - H(c.x, c.z)) < 1.2), 'three cave ledges are flat to walk onto');
const C = await import('../public/config.js');
{ let q = { x: C.LAKE_F.x, z: C.LAKE_F.z + C.LAKE_F.b + 5 }; q = walk(q.x, q.z, C.FALLS.x, C.FALLS.z + 1.5, 600); check(Math.hypot(q.x - C.FALLS.x, q.z - C.FALLS.z - 1.5) < 0.6, 'you can swim from the shore to the foot of the falls');
  const o = walk(C.LAKE_F.x, C.LAKE_F.z, C.LAKE_F.x, C.LAKE_F.z + C.LAKE_F.b + 6, 600); check(o.z > C.LAKE_F.z + C.LAKE_F.b + 5, 'and swim back out onto dry land');
  check(H(C.LAKE_F.x, C.LAKE_F.z) < 0 && P.parkHeight(P.baseH(C.LAKE_F.x, C.LAKE_F.z), C.LAKE_F.x, C.LAKE_F.z) + W.mountainRise(C.LAKE_F.x, C.LAKE_F.z) < -8, 'the middle of the lake is deep, and you float over it'); }
const M = await import('../public/cavemaps.js');
for (const c of M.CAVES) {                                              // every room can be reached from the way in
  const cells = new Set();
  [...c.rooms, ...c.corridors].forEach(({ rect: [i, j, w, d] }) => { for (let a = i; a < i + w; a++) for (let b = j; b < j + d; b++) cells.add(a + ',' + b); });
  const e = c.rooms[0].rect, seen = new Set([(e[0] + 3) + ',' + (e[1] + 1)]), todo = [...seen];
  while (todo.length) { const [a, b] = todo.pop().split(',').map(Number); for (const k of [(a + 1) + ',' + b, (a - 1) + ',' + b, a + ',' + (b + 1), a + ',' + (b - 1)]) if (cells.has(k) && !seen.has(k)) { seen.add(k); todo.push(k); } }
  check(seen.size === cells.size && c.y >= -95, c.name + ': ' + c.rooms.length + ' rooms, all connected');
}
console.log(fail ? 'WILDSTEST: FAIL' : 'WILDSTEST: PASS'); process.exit(fail ? 1 : 0);
