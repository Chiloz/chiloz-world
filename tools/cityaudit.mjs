/* cityaudit.mjs: audit of the KOPALA City layout, from the REAL game data (cityplan.js, citytowers.js solids, baked city.json, FIN colliders, tower disc).
     node tools/cityaudit.mjs [--svg out.svg]
   1 geometry   no building overlaps another / a road / a tower; building-to-building gaps; pavement depth in front of every front
   2 walking    flood-fill on a 0.5 m grid with every solid in place (+ the player's radius): the spawn, both tower doors, every building front,
                every avenue end and the four ring roads must be ONE connected area; no pocket of free ground is cut off
   3 width      the same with the solids grown by 1, 1.5, 2.5 m: how wide is the narrowest passage the routes need (>= 3 m wanted)
   4 axes       the two landmark doors face each other on one line */
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
const here = dirname(fileURLToPath(import.meta.url)), pub = join(here, '..', 'public');
const req = createRequire(import.meta.url);
globalThis.THREE = req(join(pub, 'vendor', 'three.min.js'));
const noop = new Proxy(function () {}, { get: () => noop, apply: () => noop });
globalThis.document = { createElement: () => ({ width: 0, height: 0, getContext: () => noop, style: {} }) };
globalThis.window = globalThis; globalThis.fetch = () => new Promise(() => {});
const CP = await import('../public/cityplan.js');
const L = await import('../public/layout.js');
const { createTowers } = await import('../public/citytowers.js');
const { FIN_COLS } = await import('../public/fintower.js');
const O = CP.CITY_C;
let pass = 0, fail = 0; const ok = (c, m) => { if (c) pass++; else { fail++; console.log('FAIL  ' + m); } };
const info = m => console.log('      ' + m);

/* ---- every solid in world metres ---- */
const group = new THREE.Group(), tw = createTowers({ group, y: 0, terrainH: () => 0, origin: O });
const code = tw.solids.map(s => ({ x0: O.x + s.x0, x1: O.x + s.x1, z0: O.z + s.z0, z1: O.z + s.z1 }));
const kit = JSON.parse(readFileSync(join(pub, 'assets/models/city/city.json'), 'utf8')).solids.map(s => ({ name: s.name, x0: O.x + s.x0, x1: O.x + s.x1, z0: O.z + s.z0, z1: O.z + s.z1 }));
const T = L.FIN_TOWER, fin = FIN_COLS.map(([, cx, , cz, sx, , sz]) => { const a = [T.x - (cx - sx / 2), T.z - (cz - sz / 2)], b = [T.x - (cx + sx / 2), T.z - (cz + sz / 2)]; return { x0: Math.min(a[0], b[0]), x1: Math.max(a[0], b[0]), z0: Math.min(a[1], b[1]), z1: Math.max(a[1], b[1]) }; });
const finBody = { x0: Math.min(...fin.map(r => r.x0)), x1: Math.max(...fin.map(r => r.x1)), z0: Math.min(...fin.map(r => r.z0)), z1: Math.max(...fin.map(r => r.z1)) };
const lots = CP.PLACED.map(l => ({ id: l.id, kind: l.kind, front: l.front, th: l.th, rect: l.rect }));
const J = CP.TOWER;

/* ---- 1 geometry ---- */
console.log('1. geometry');
const bl = lots.map(l => ({ id: l.id, r: l.rect }));
for (let i = 0; i < bl.length; i++) for (let j = i + 1; j < bl.length; j++) { const g = CP.gap(bl[i].r, bl[j].r); ok(g >= 8 || g < -1e9, `${bl[i].id} / ${bl[j].id} gap ${g.toFixed(1)} m (want >= 8)`); }
bl.forEach(b => {
  const g = CP.gap(b.r, finBody); ok(g >= 10, `${b.id} clear of FIN by ${g.toFixed(1)} m (want >= 10)`);
  const d = CP.rectDiscGap(b.r, J, J.ground); ok(d >= 8, `${b.id} clear of JOKACHI's ground by ${d.toFixed(1)} m (want >= 8)`);
  CP.AVENUES.forEach(av => { const g2 = CP.gap(b.r, { x0: av.x0, x1: av.x1, z0: av.z0, z1: av.z1 }); ok(g2 >= 3.9, `${b.id} to avenue ${av.id} tarmac ${g2.toFixed(1)} m (want >= 3.9)`); });
  const R = CP.RING_INNER; ok(b.r.x0 - R.x0 >= 2.5 && R.x1 - b.r.x1 >= 2.5 && b.r.z0 - R.z0 >= 2.5 && R.z1 - b.r.z1 >= 2.5, `${b.id} keeps 2.5 m from the ring road`);
});
{ const g = CP.rectDiscGap(finBody, J, J.ground); ok(g >= 20, `FIN to JOKACHI ground ${g.toFixed(1)} m (court, want >= 20)`); info('court between the entrances: ' + (CP.COURT.z1 - CP.COURT.z0).toFixed(1) + ' m deep'); }
ok(finBody.z1 <= CP.RING_INNER.z1 - 8, `FIN's back is ${(CP.RING_INNER.z1 - finBody.z1).toFixed(1)} m from the south ring road (want >= 8)`);
ok(Math.abs(J.x - T.x) < 0.01, 'JOKACHI and FIN on one axis (x ' + J.x + ' / ' + T.x + ')');
/* the code-built and kit solids line up with the plan */
CP.PLACED.filter(l => l.kind.indexOf('Building_') === 0).forEach(l => { const k = kit.find(s => s.name === l.kind); ok(k && Math.abs(k.x0 - l.rect.x0) < 0.05 && Math.abs(k.z0 - l.rect.z0) < 0.05, 'baked ' + l.kind + ' stands on its planned lot'); });
ok(kit.length === 3 && code.length >= 12, `solids: ${code.length} code-built + ${kit.length} kit`);
/* ---- 2 + 3 walking ---- */
console.log('2. walking');
const X0 = -90, X1 = 130, Z0 = -240, Z1 = -44, S = 0.5, NX = Math.round((X1 - X0) / S), NZ = Math.round((Z1 - Z0) / S);
const gx = x => Math.floor((x - X0) / S), gz = z => Math.floor((z - Z0) / S);
const solid = new Uint8Array(NX * NZ);
const stamp = r => { for (let i = Math.max(0, gx(r.x0)); i <= Math.min(NX - 1, gx(r.x1)); i++) for (let j = Math.max(0, gz(r.z0)); j <= Math.min(NZ - 1, gz(r.z1)); j++) solid[i + j * NX] = 1; };
[...code, ...kit, ...fin].forEach(stamp);
for (let i = 0; i < NX; i++) for (let j = 0; j < NZ; j++) { const x = X0 + (i + 0.5) * S, z = Z0 + (j + 0.5) * S; if (Math.hypot(x - J.x, z - J.z) < J.ground) solid[i + j * NX] = 1; }
/* chamfer distance (metres) from every cell to the nearest solid */
const D = new Float32Array(NX * NZ).fill(1e9); for (let k = 0; k < D.length; k++) if (solid[k]) D[k] = 0;
for (let j = 0; j < NZ; j++) for (let i = 0; i < NX; i++) { const k = i + j * NX; let v = D[k]; if (i > 0) v = Math.min(v, D[k - 1] + S); if (j > 0) v = Math.min(v, D[k - NX] + S); if (i > 0 && j > 0) v = Math.min(v, D[k - NX - 1] + S * 1.414); if (i < NX - 1 && j > 0) v = Math.min(v, D[k - NX + 1] + S * 1.414); D[k] = v; }
for (let j = NZ - 1; j >= 0; j--) for (let i = NX - 1; i >= 0; i--) { const k = i + j * NX; let v = D[k]; if (i < NX - 1) v = Math.min(v, D[k + 1] + S); if (j < NZ - 1) v = Math.min(v, D[k + NX] + S); if (i < NX - 1 && j < NZ - 1) v = Math.min(v, D[k + NX + 1] + S * 1.414); if (i > 0 && j < NZ - 1) v = Math.min(v, D[k + NX - 1] + S * 1.414); D[k] = v; }
function fill(seed, minD) {
  const seen = new Uint8Array(NX * NZ), q = [gx(seed[0]) + gz(seed[1]) * NX]; if (D[q[0]] < minD) return seen; seen[q[0]] = 1;
  for (let h = 0; h < q.length; h++) { const k = q[h], i = k % NX, j = (k - i) / NX; for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const a = i + di, b = j + dj; if (a < 0 || b < 0 || a >= NX || b >= NZ) continue; const n = a + b * NX; if (!seen[n] && D[n] >= minD) { seen[n] = 1; q.push(n); } } }
  return seen;
}
/* the places that must all be reachable, and the ones that must be reachable on a wide path */
const key = [];
key.push(['spawn (court)', CP.SPAWN.x, CP.SPAWN.z], ['JOKACHI door (trigger)', J.x, J.z + 29.87], ['FIN entrance', T.x, T.z - 26.5]);
lots.forEach(l => { const s = Math.sin(l.th), c = Math.cos(l.th), dd = (l.th > 0 ? l.rect.x1 - l.rect.x0 : l.rect.x1 - l.rect.x0) / 2; const cx = (l.rect.x0 + l.rect.x1) / 2, cz = (l.rect.z0 + l.rect.z1) / 2, depth = Math.abs(s) > 0.5 ? dd : (l.rect.z1 - l.rect.z0) / 2; key.push([l.id + ' front', cx + s * (depth + 2.2), cz + c * (depth + 2.2)]); });
CP.AVENUES.forEach(av => { key.push(['avenue ' + av.id + ' north end', av.x, CP.RING_INNER.z0 + 1.5], ['avenue ' + av.id + ' south end', av.x, CP.RING_INNER.z1 - 1.5]); });
key.push(['north ring road', O.x, CP.RING.z0], ['south ring road', O.x, CP.RING.z1], ['west ring road', CP.RING.x0, O.z], ['east ring road', CP.RING.x1, O.z]);
for (const r of [0.3, 0.5]) { const m = fill([CP.SPAWN.x, CP.SPAWN.z], r); key.forEach(([n, x, z]) => ok(m[gx(x) + gz(z) * NX] === 1, `reach (radius ${r}): ${n}  (${x.toFixed(1)}, ${z.toFixed(1)})`)); }
/* pockets: free ground inside the district that the main area cannot reach */
{ const m = fill([CP.SPAWN.x, CP.SPAWN.z], 0.5); let lost = 0; const R = CP.RING_INNER;
  for (let i = 0; i < NX; i++) for (let j = 0; j < NZ; j++) { const x = X0 + (i + 0.5) * S, z = Z0 + (j + 0.5) * S; if (x > R.x0 && x < R.x1 && z > R.z0 && z < R.z1 && D[i + j * NX] >= 0.5 && !m[i + j * NX]) lost++; }
  ok(lost === 0, `no cut-off pockets of free ground inside the ring (${(lost * S * S).toFixed(0)} m2 cut off)`); }
console.log('3. width');
const wide = key.filter(k => !/door|entrance/.test(k[0]));   // a door is AT a wall by definition
let widest = 0; for (const r of [1, 1.5, 2, 2.5, 3, 3.5, 4]) { const m = fill([CP.SPAWN.x, CP.SPAWN.z], r); const all = wide.every(([, x, z]) => m[gx(x) + gz(z) * NX] === 1); if (all) widest = r; else break; }
ok(widest >= 1.5, `every place is reachable along a path at least ${(widest * 2).toFixed(0)} m wide (want >= 3 m)`);
info('narrowest passage the routes need: ' + (widest * 2).toFixed(1) + ' m wide' + (widest >= 4 ? ' (or more)' : ''));
/* which key places drop out first as the passage widens */
{ const r = Math.min(4, widest + 0.5), m = fill([CP.SPAWN.x, CP.SPAWN.z], r); const out = wide.filter(([, x, z]) => !m[gx(x) + gz(z) * NX]).map(k => k[0]); if (out.length) info('needs a narrower path than ' + (r * 2) + ' m: ' + out.join(', ')); }
/* walking around JOKACHI: a ring of free cells at radius ground+1.5 .. ground+4 round the whole tower (except the door line is open anyway) */
{ let blocked = 0, n = 0; for (let a = 0; a < 360; a += 3) { const x = J.x + Math.cos(a * Math.PI / 180) * (J.ground + 2.5), z = J.z + Math.sin(a * Math.PI / 180) * (J.ground + 2.5); n++; if (D[gx(x) + gz(z) * NX] < 1) blocked++; } ok(blocked === 0, `JOKACHI can be walked all the way round (${blocked}/${n} blocked on the circuit 2.5 m off its ground)`); }
/* 4 axes */
console.log('4. axes');
ok(Math.abs((J.z + J.radius) - (T.z - 24.8)) > 20 && CP.COURT.z1 > CP.COURT.z0, 'the court is a real space between the two doors');
if (process.argv.includes('--svg')) {
  const f = process.argv[process.argv.indexOf('--svg') + 1], sc = 4, px = x => (x - X0) * sc, pz = z => (z - Z0) * sc; let s = `<svg xmlns="http://www.w3.org/2000/svg" width="${(X1 - X0) * sc}" height="${(Z1 - Z0) * sc}" style="background:#cfd8c0">`;
  const R = CP.RING; s += `<rect x="${px(R.x0)}" y="${pz(R.z0)}" width="${(R.x1 - R.x0) * sc}" height="${(R.z1 - R.z0) * sc}" fill="#e6e0d2" stroke="#555" stroke-width="${R.halfW * 2 * sc}"/>`;
  CP.AVENUES.forEach(a => { s += `<rect x="${px(a.x0)}" y="${pz(R.z0)}" width="${(a.x1 - a.x0) * sc}" height="${(R.z1 - R.z0) * sc}" fill="#555"/>`; });
  CP.CROSSINGS.forEach(c => CP.AVENUES.forEach(a => { s += `<rect x="${px(a.x0)}" y="${pz(c - 1.8)}" width="${(a.x1 - a.x0) * sc}" height="${3.6 * sc}" fill="#fff" fill-opacity=".7"/>`; }));
  [...code, ...kit].forEach(r => { s += `<rect x="${px(r.x0)}" y="${pz(r.z0)}" width="${(r.x1 - r.x0) * sc}" height="${(r.z1 - r.z0) * sc}" fill="${r.name ? '#2980b9' : '#c0392b'}" fill-opacity=".65" stroke="#000"/>`; });
  fin.forEach(r => { s += `<rect x="${px(r.x0)}" y="${pz(r.z0)}" width="${(r.x1 - r.x0) * sc}" height="${(r.z1 - r.z0) * sc}" fill="#8e44ad" fill-opacity=".45" stroke="#000"/>`; });
  s += `<circle cx="${px(J.x)}" cy="${pz(J.z)}" r="${J.radius * sc}" fill="#f1c40f" fill-opacity=".55" stroke="#000"/><text x="${px(J.x)}" y="${pz(J.z)}" font-size="14" text-anchor="middle">JOKACHI</text><text x="${px(T.x)}" y="${pz(T.z)}" font-size="14" text-anchor="middle">FIN</text>`;
  lots.forEach(l => { const r = l.rect; s += `<text x="${px((r.x0 + r.x1) / 2)}" y="${pz((r.z0 + r.z1) / 2)}" font-size="9" text-anchor="middle">${l.id}</text>`; });
  key.forEach(([n, x, z]) => { s += `<circle cx="${px(x)}" cy="${pz(z)}" r="3" fill="#0a0"/>`; });
  writeFileSync(f, s + '</svg>'); info('wrote ' + f);
}
console.log(`\n${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
