#!/usr/bin/env node
/* ==========================================================================
   tools/survey.mjs — FREE-LAND SURVEY for Chiloz World.

   Imports the game's own analytic layout (public/config.js, layout.js, parkfield.js: no browser needed) and
   rasterises every occupied footprint on a 2 m grid:
       P park plateau + lawns     L lake            S stream corridor      R roads (+ verge)
       M mall plot                C coffee site     B cabins + their woods V Villa plot (MAIN HOUSE, never moves)
       H old house pad            ^ too steep to build on without terracing
   then prints an ASCII map (1 char = 10 m), how much land is free, and the largest free rectangles —
   the candidate districts for the town in PLAN.md.

   --size=800   also survey a grown map of that edge length (everything that exists stays where it is; the new
                land is the ring outside the old 500 m square). Slope is evaluated with the same baseH hills.
   --json       write tools/reports/survey.json
   ========================================================================== */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url)), PUB = path.resolve(HERE, '..', 'public');
const imp = f => import(pathToFileURL(path.join(PUB, f)).href);
const args = Object.fromEntries(process.argv.slice(2).map(a => { const m = /^--([^=]+)(?:=(.*))?$/.exec(a); return m ? [m[1], m[2] === undefined ? true : m[2]] : [a, true]; }));

const cfg = await imp('config.js'), lay = await imp('layout.js'), pf = await imp('parkfield.js');
const { HOUSE, VILLA } = cfg;
const OLD = cfg.SIZE, SIZE = Number(args.size || OLD), HALF = SIZE / 2, CELL = 2, N = Math.round(SIZE / CELL);
const gH = (x, z) => pf.parkHeight(pf.baseH(x, z), x, z);

function classify(x, z) {
  if (lay.inVillaPlot(x, z, 6)) return 'V';
  const q = pf.lakeQ(x, z);
  if (q < 1.0) return 'L';
  const sd = pf.streamNearest(x, z).d;
  if (sd < pf.STREAM.infl) return 'S';
  if (Math.hypot(x - pf.LC.x, z - pf.LC.z) < pf.PARK_R + 8 || pf.parkKeepClear(x, z, 4)) return 'P';
  if (lay.inMallLand(x, z, 4)) return 'M';
  const S = lay.COFFEE.pad; if (Math.abs(x - S.x) < S.hx + 2 && Math.abs(z - S.z) < S.hz + 2) return 'C';
  if (lay.roadNearest(x, z) < lay.ROAD.halfW + 3) return 'R';
  const B = lay.CABIN_BAND; if (x > B.x0 - 14 && x < B.x1 + 14 && z > B.z0 - 12 && z < B.z1 + 12) return 'B';
  if (Math.abs(x - HOUSE.x) < HOUSE.padHalf + 6 && Math.abs(z - HOUSE.z) < HOUSE.padHalf + 6) return 'H';
  /* slope over 6 m: more than ~9% needs terracing, so it is not counted as easy building land */
  const s = Math.max(Math.abs(gH(x + 3, z) - gH(x - 3, z)), Math.abs(gH(x, z + 3) - gH(x, z - 3))) / 6;
  if (s > 0.09) return '^';
  if (Math.abs(x) > OLD / 2 || Math.abs(z) > OLD / 2) return '+';         // new land (only when --size grows the map)
  return '.';
}

const grid = new Array(N * N), count = {};
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
  const c = classify(-HALF + (i + 0.5) * CELL, -HALF + (j + 0.5) * CELL); grid[j * N + i] = c; count[c] = (count[c] || 0) + 1;
}
const free = c => c === '.' || c === '+';

/* ---------- ASCII map, 10 m per character (a cell shows its most common class; anything occupied wins over free) ---------- */
const K = 5, W = Math.floor(N / K);
console.log(`\nCHILOZ WORLD land survey: map ${SIZE} x ${SIZE} m (x and z from ${-HALF} to ${HALF}), 1 character = ${K * CELL} m, north (-Z) is up\n`);
console.log('      ' + Array.from({ length: W }, (_, i) => { const x = -HALF + i * K * CELL; return x % 100 === 0 ? '|' : ' '; }).join(''));
for (let J = 0; J < W; J++) {
  let row = '';
  for (let I = 0; I < W; I++) {
    const tally = {}; for (let b = 0; b < K; b++) for (let a = 0; a < K; a++) { const c = grid[(J * K + b) * N + I * K + a]; tally[c] = (tally[c] || 0) + 1; }
    const occ = Object.entries(tally).filter(([c]) => !free(c)).sort((p, q) => q[1] - p[1])[0];
    row += occ && occ[1] >= 5 ? occ[0] : (tally['+'] ? '+' : '.');
  }
  const z = -HALF + J * K * CELL;
  console.log(String(z).padStart(5) + ' ' + row);
}
console.log('\nlegend: . free   + new land   V Villa (main house, fixed)   L lake   S stream   P park   R road   M mall   C coffee   B cabins/woods   H old house   ^ steep');

const m2 = c => (count[c] || 0) * CELL * CELL, ha = v => (v / 10000).toFixed(2) + ' ha';
console.log('\narea by class:');
Object.keys(count).sort((a, b) => count[b] - count[a]).forEach(c => console.log(`   ${c}  ${ha(m2(c)).padStart(9)}  ${(100 * count[c] / (N * N)).toFixed(1).padStart(5)} %`));
console.log(`   free, buildable now: ${ha(m2('.') + m2('+'))} of ${ha(SIZE * SIZE)}`);

/* ---------- largest free rectangles (greedy: find the biggest, block it out, repeat) ---------- */
function largestRect(mask) {
  const h = new Int32Array(N); let best = { area: 0 };
  for (let j = 0; j < N; j++) {
    for (let i = 0; i < N; i++) h[i] = mask[j * N + i] ? h[i] + 1 : 0;
    const st = [];
    for (let i = 0; i <= N; i++) {
      const cur = i < N ? h[i] : 0; let start = i;
      while (st.length && st[st.length - 1][1] >= cur) {
        const [si, sh] = st.pop(), w = i - si, area = sh * w;
        /* favour usable blocks: at least 30 m on the short side */
        if (area > best.area && Math.min(sh, w) * CELL >= 30) best = { area, i0: si, i1: i - 1, j0: j - sh + 1, j1: j };
        start = si;
      }
      st.push([start, cur]);
    }
  }
  return best;
}
const mask = grid.map(c => free(c) ? 1 : 0), rects = [];
for (let k = 0; k < 12; k++) {
  const r = largestRect(mask); if (!r.area) break;
  for (let j = r.j0; j <= r.j1; j++) for (let i = r.i0; i <= r.i1; i++) mask[j * N + i] = 0;
  const x0 = -HALF + r.i0 * CELL, x1 = -HALF + (r.i1 + 1) * CELL, z0 = -HALF + r.j0 * CELL, z1 = -HALF + (r.j1 + 1) * CELL;
  rects.push({ x0, x1, z0, z1, w: x1 - x0, d: z1 - z0, ha: +((x1 - x0) * (z1 - z0) / 10000).toFixed(2) });
}
console.log('\nlargest free rectangles (short side >= 30 m):');
rects.forEach((r, i) => console.log(`   #${String(i + 1).padStart(2)}  x ${String(r.x0).padStart(5)} .. ${String(r.x1).padStart(5)}   z ${String(r.z0).padStart(5)} .. ${String(r.z1).padStart(5)}   ${String(r.w).padStart(4)} x ${String(r.d).padStart(4)} m   ${r.ha.toFixed(2)} ha`));
console.log(`\nfixed anchors: Villa (${VILLA.x}, ${VILLA.z})  old house (${HOUSE.x}, ${HOUSE.z})  lake centre (${pf.LC.x}, ${pf.LC.z})  coffee (${lay.COFFEE.x}, ${lay.COFFEE.z})  mall (${lay.MALL.x}, ${lay.MALL.z})  cabins: ${lay.CABINS.length}`);

if (args.json) {
  const out = path.join(HERE, 'reports'); fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, `survey-${SIZE}.json`), JSON.stringify({ size: SIZE, cell: CELL, areaM2: Object.fromEntries(Object.keys(count).map(c => [c, m2(c)])), rects, cabins: lay.CABINS.map(c => ({ x: +c.x.toFixed(1), z: +c.z.toFixed(1), rot: c.rot })) }, null, 1));
  console.log(`wrote tools/reports/survey-${SIZE}.json`);
}
