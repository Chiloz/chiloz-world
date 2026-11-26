#!/usr/bin/env node
/* tools/townaudit.mjs — Phase 2 geometry audit (no browser): imports the town plan and checks it against the rest of the map.
   Usage: node tools/townaudit.mjs     (exit code 1 when any check fails) */
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
const PUB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', 'public');
const imp = f => import(pathToFileURL(path.join(PUB, f)).href);
const cfg = await imp('config.js'), L = await imp('layout.js'), pf = await imp('parkfield.js'), T = await imp('townplan.js');
const P = T.plan();
let bad = 0; const fail = m => { bad++; console.log('FAIL', m); };
const R = b => { const q = Math.abs(Math.sin(b.rot || 0)) > 0.5; return { x: b.x, z: b.z, hx: q ? b.hd : b.hw, hz: q ? b.hw : b.hd }; };
const hit = (a, b, m = 0) => Math.abs(a.x - b.x) < a.hx + b.hx + m && Math.abs(a.z - b.z) < a.hz + b.hz + m;
const all = P.town.map(b => ({ n: b.kind + ':' + (b.name || b.x), r: R(b) })).concat(P.houses.map(h => ({ n: 'house' + h.id, r: R(h), h })));
/* 1 overlaps */
for (let i = 0; i < all.length; i++) for (let j = i + 1; j < all.length; j++) if (hit(all[i].r, all[j].r, 0.5)) fail(`overlap ${all[i].n} / ${all[j].n}`);
/* 2 buildings on tarmac (town streets + pavements) */
const hw = T.STREET.halfW + T.STREET.walk;
all.forEach(a => { const d = T.townRoadDist(a.r.x, a.r.z); void d; P.streets.axis.forEach(s => { const lo = [Math.min(s.a[0], s.b[0]), Math.min(s.a[1], s.b[1])], hi = [Math.max(s.a[0], s.b[0]), Math.max(s.a[1], s.b[1])]; const bx = { x: (lo[0] + hi[0]) / 2, z: (lo[1] + hi[1]) / 2, hx: (hi[0] - lo[0]) / 2 + (s.o === 'z' ? hw : 0), hz: (hi[1] - lo[1]) / 2 + (s.o === 'x' ? hw : 0) }; if (hit(a.r, bx, -0.2)) fail(`${a.n} sits on street ${s.o}${s.c}`); }); });
/* 3 houses vs the old map */
P.houses.forEach(h => { const w = `house${h.id}${h.lane ? '(' + h.lane + ')' : ''}`;
  if (pf.streamNearest(h.x, h.z).d < 12) fail(w + ' too close to the stream'); if (pf.lakeQ(h.x, h.z) < 2) fail(w + ' in the lake'); if (L.inMallLand(h.x, h.z, 6)) fail(w + ' on mall land'); if (L.inVillaPlot(h.x, h.z, 8)) fail(w + ' on villa plot'); if (L.inCabin(h.x, h.z, 8)) fail(w + ' on a cabin');
  if (L.roadNearestBase(h.x, h.z) < 6) fail(w + ' on an old road'); });
/* 4 slopes (outside the flat pads) */
P.houses.filter(h => !h.inTown).forEach(h => { let mn = 1e9, mx = -1e9; for (let a = -4; a <= 4; a += 2) for (let c = -4; c <= 4; c += 2) { const g = P.hApprox(h.x + a, h.z + c); mn = Math.min(mn, g); mx = Math.max(mx, g); } if (mx - mn > 1.3) fail(`house${h.id} slope ${(mx - mn).toFixed(2)} m`); });
/* 5 homes: spawn outside every building */
P.homes.forEach(hm => { all.forEach(a => { if (a.h && a.h.id === hm.house.id) return; if (hit({ x: hm.spawn.x, z: hm.spawn.z, hx: 0.3, hz: 0.3 }, a.r, 0)) fail(`spawn of home ${hm.id} inside ${a.n}`); }); if (hit({ x: hm.spawn.x, z: hm.spawn.z, hx: 0.3, hz: 0.3 }, R(hm.house), 0)) fail(`spawn of home ${hm.id} inside its own house`); });
/* 6 lamps / street trees inside buildings */
P.lamps.forEach((l, i) => all.forEach(a => { if (hit({ x: l.x, z: l.z, hx: 0.2, hz: 0.2 }, a.r, 0)) fail(`lamp ${i} (${l.x.toFixed(0)},${l.z.toFixed(0)}) inside ${a.n}`); }));
P.treeSpots.forEach((t, i) => all.forEach(a => { if (hit({ x: t[1], z: t[2], hx: 0.5, hz: 0.5 }, a.r, 0)) fail(`tree ${i} (${t[0]} ${t[1].toFixed(0)},${t[2].toFixed(0)}) inside ${a.n}`); }));
/* 7 inside the map */
all.forEach(a => { if (Math.abs(a.r.x) + a.r.hx > cfg.HALF - 8 || Math.abs(a.r.z) + a.r.hz > cfg.HALF - 8) fail(a.n + ' too near the map edge'); });
console.log(`town buildings ${P.town.length} · houses ${P.houses.length} · lamps ${P.lamps.length} · street trees ${P.treeSpots.length} · places ${P.places.length} · fields ${P.fields.length}`);
console.log(bad ? `${bad} problem(s)` : 'town audit: all clear');
process.exit(bad ? 1 : 0);
