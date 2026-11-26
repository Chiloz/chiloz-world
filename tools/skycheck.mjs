/* skycheck.mjs — does the game's sky match a real ephemeris?
   Runs public/astro.js (the code the game uses) for the moments in reports/sky/reference.json (made by skyref.py with astropy),
   prints the worst error per kind of object and exits 1 if any is over its limit. Also checks, from the shipped data, that
   the Southern Cross really stands where it should over Lusaka, and that the detector itself would catch a 1 degree mistake.
   Usage: node tools/skycheck.mjs        (after: python3 tools/skyref.py) */
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as A from '../public/astro.js';

const here = dirname(fileURLToPath(import.meta.url));
const ref = JSON.parse(readFileSync(join(here, 'reports', 'sky', 'reference.json'), 'utf8'));
const LIMIT = { sun: 0.05, moon: 0.30, planet: 0.35, star: 0.05 };
const sep = (a1, z1, a2, z2) => {                       // angle between two alt/az directions, degrees
  const r = Math.PI / 180, d = Math.sin(a1 * r) * Math.sin(a2 * r) + Math.cos(a1 * r) * Math.cos(a2 * r) * Math.cos((z1 - z2) * r);
  return Math.acos(Math.max(-1, Math.min(1, d))) / r;
};
function run(bias = 0) {
  const worst = { sun: 0, moon: 0, planet: 0, star: 0 }, rows = [], at = {};
  for (const m of ref.moments) {
    const sky = A.skyAt(A.dayNumber(m.y, m.m, m.d), m.h);
    for (const [name, [alt, az]] of Object.entries(m.bodies)) {
      const mine = name === 'sun' ? sky.sun : name === 'moon' ? sky.moon : sky.planets.find(p => p.name.toLowerCase() === name);
      const e = sep(alt, az, mine.alt + bias, mine.az), kind = name === 'sun' ? 'sun' : name === 'moon' ? 'moon' : 'planet';
      if (e > worst[kind]) { worst[kind] = e; at[kind] = `${name} ${m.y}-${m.m}-${m.d} ${m.h}h`; }
      rows.push({ when: `${m.y}-${String(m.m).padStart(2, '0')}-${String(m.d).padStart(2, '0')} ${m.h}h`, name, ref: [+alt.toFixed(2), +az.toFixed(2)], game: [+mine.alt.toFixed(2), +mine.az.toFixed(2)], err: +e.toFixed(3) });
    }
    for (const [ra, dec, mag, alt, az] of m.stars) {
      const s = A.starAltAz(ra, dec, sky), e = sep(alt, az, s.alt + bias, s.az);
      if (e > worst.star) { worst.star = e; at.star = `ra ${ra.toFixed(2)} dec ${dec.toFixed(2)} ${m.y}-${m.m}-${m.d} ${m.h}h`; }
    }
  }
  return { worst, rows, at };
}
let fail = false;
/* 1. detector self-test: a deliberate 1 degree error must be caught */
const planted = run(1.0);
const caught = Object.keys(LIMIT).every(k => planted.worst[k] > LIMIT[k]);
console.log('detector self-test (1 deg planted error caught on every kind):', caught ? 'ok' : 'FAIL'); if (!caught) fail = true;
/* 2. the real comparison */
const r = run(0);
console.log('\nworst angular error against astropy (degrees), 8 moments, 30 brightest stars + sun + moon + 5 planets:');
for (const k of Object.keys(LIMIT)) { const ok = r.worst[k] <= LIMIT[k]; if (!ok) fail = true; console.log(`  ${k.padEnd(7)} ${r.worst[k].toFixed(3)}  (limit ${LIMIT[k]})  ${ok ? 'ok' : 'FAIL'}   worst: ${r.at[k]}`); }
/* 3. a sanity story anyone can check: the Southern Cross from Lusaka */
const raw = readFileSync(join(here, '..', 'public', 'assets', 'stars.bin')), n = raw.length / 6, dv = new DataView(raw.buffer, raw.byteOffset, raw.byteLength);
const stars = []; for (let i = 0; i < n; i++) stars.push([dv.getUint16(i * 6, true) / 65535 * 360, dv.getUint16(i * 6 + 2, true) / 65535 * 180 - 90, dv.getUint8(i * 6 + 4) / 20 - 2]);
const acrux = stars.reduce((b, s) => (Math.hypot(s[0] - 186.65, s[1] + 63.1) < Math.hypot(b[0] - 186.65, b[1] + 63.1) ? s : b));   // Acrux, RA 12h26m, dec -63.1
const hi = []; for (let h = 0; h < 24; h += 0.25) { const s = A.starAltAz(acrux[0], acrux[1], A.skyAt(A.dayNumber(2026, 11, 20), h)); hi.push(s.alt); }
const maxAlt = Math.max(...hi), minAlt = Math.min(...hi);
const expectMax = 90 - Math.abs(-15.4167 - acrux[1]), circumpolar = Math.abs(acrux[1]) > 90 - 15.4167;
const crossOk = Math.abs(maxAlt - expectMax) < 0.3 && (minAlt < 0) === !circumpolar;
console.log(`\nAcrux (dec ${acrux[1].toFixed(1)}) over Lusaka: highest ${maxAlt.toFixed(1)} deg (geometry says ${expectMax.toFixed(1)}), lowest ${minAlt.toFixed(1)} deg, ${minAlt < 0 ? 'rises and sets' : 'never sets'} (it ${circumpolar ? 'should never set' : 'should rise and set'} at 15.4 S): ${crossOk ? 'ok' : 'FAIL'}`);
if (!crossOk) fail = true;
writeFileSync(join(here, 'reports', 'sky', 'skycheck.json'), JSON.stringify({ worst: r.worst, limits: LIMIT, at: r.at, rows: r.rows }, null, 1));
console.log('\n' + (fail ? 'FAIL' : 'PASS'));
process.exit(fail ? 1 : 0);
