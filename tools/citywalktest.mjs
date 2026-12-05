#!/usr/bin/env node
/* citywalktest.mjs: KOPALA City in the REAL game (headless Chromium): the player WALKS (keyboard, the game's own collision) between the places the
   2026-12-05 layout promises to connect, and is stopped by every building it walks into.
     node tools/citywalktest.mjs [--shots=<dir>]        exit code 1 on any failure */
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath, pathToFileURL } from 'node:url'; import { createRequire } from 'node:module';
import * as CP from '../public/cityplan.js';
const HERE = path.dirname(fileURLToPath(import.meta.url)), ROOT = path.resolve(HERE, '..', 'public');
const SHOTS = (process.argv.find(a => a.startsWith('--shots=')) || '').slice(8);
let bad = 0; const ok = (c, m, extra = '') => { if (!c) { bad++; console.log('  FAIL', m, extra); } else console.log('  ok  ', m); };
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.glb': 'model/gltf-binary', '.webmanifest': 'application/json' };
const srv = http.createServer((req, res) => { let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html'; const f = path.join(ROOT, path.normalize(p)); if (!f.startsWith(ROOT)) { res.writeHead(403); return res.end(); } fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end('nf'); } res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(d); }); });
await new Promise(r => srv.listen(0, '127.0.0.1', r)); const URL0 = `http://127.0.0.1:${srv.address().port}/`;
async function loadPlaywright() { for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) { if (!base) continue; try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {} } const m = await import('playwright'); return m.chromium ? m : m.default; }
const pw = await loadPlaywright();
const browser = await pw.chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio'] });
const ctx = await browser.newContext({ viewport: { width: 640, height: 400 }, deviceScaleFactor: 1 });
await ctx.route(u => !u.href.startsWith(URL0), r => r.abort()); ctx.setDefaultTimeout(600000);
const errors = []; const page = await ctx.newPage();
page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::ERR/.test(m.text())) errors.push(m.text()); }); page.on('pageerror', e => errors.push('pageerror: ' + e.message));
const M = (fn, arg) => page.evaluate(fn, arg), sleep = ms => new Promise(r => setTimeout(r, ms));
const P = () => M(() => ({ x: window.meadow.player.x, z: window.meadow.player.z, y: window.meadow.player.y }));
/* walk to (tx, tz): face it, hold W, stop within `tol` m or after `max` seconds of game time. Returns { x, z, d, t } */
async function walk(tx, tz, { tol = 1.2, max = 40 } = {}) {
  const t0 = Date.now(); let last = null, still = 0;
  await page.keyboard.down('KeyW');
  for (;;) {
    const p = await P(), dx = tx - p.x, dz = tz - p.z, d = Math.hypot(dx, dz);
    if (d < tol) { await page.keyboard.up('KeyW'); return { x: p.x, z: p.z, d, t: (Date.now() - t0) / 1000, arrived: true }; }
    await M(a => window.meadow.look(Math.atan2(-a[0], -a[1]), 0), [dx, dz]);
    if (last && Math.hypot(p.x - last.x, p.z - last.z) < 0.02) still++; else still = 0; last = p;
    if (still > 12 || (Date.now() - t0) / 1000 > max * 6) { await page.keyboard.up('KeyW'); return { x: p.x, z: p.z, d, t: (Date.now() - t0) / 1000, arrived: false }; }
    await sleep(120);
  }
}
const route = async (pts, opt) => { let r; for (const [x, z] of pts) { r = await walk(x, z, opt); if (!r.arrived) return Object.assign(r, { at: [x, z] }); } return r; };
const go = (x, z) => M(a => window.meadow.teleport(a[0], a[1]), [x, z]);
const shot = async n => { if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await page.screenshot({ path: path.join(SHOTS, n + '.png') }); } };
try {
  await page.goto(URL0 + '?local=1', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  await page.waitForSelector('.acct-sheet.welcome .acct-btn.ghost', { state: 'attached' }); await M(() => document.querySelector('.acct-btn.ghost').click());
  await M(() => { const b = document.querySelector('#charSelect .cs-card[data-char="penguin"]'); if (b) b.click(); window.meadow.debug.controls.setFrozen(false); });
  await page.waitForFunction(() => window.__city && window.__city.stats().loaded && window.__city.stats().fin.loaded, null, { timeout: 300000 });
  await M(() => window.meadow.run(true)); await page.focus('body').catch(() => {});
  const S = CP.SPAWN, J = CP.TOWER, fin = CP.FIN, L = id => CP.PLACED.find(l => l.id === id);
  const front = (id, off = 2.5) => { const l = L(id), s = Math.sin(l.th), c = Math.cos(l.th), cx = (l.rect.x0 + l.rect.x1) / 2, cz = (l.rect.z0 + l.rect.z1) / 2, depth = Math.abs(s) > 0.5 ? (l.rect.x1 - l.rect.x0) / 2 : (l.rect.z1 - l.rect.z0) / 2; return [cx + s * (depth + off), cz + c * (depth + off)]; };

  console.log('go city lands in the court');
  await M(() => window.meadow.town && 0); await M(() => { window.meadow.teleport(20, -128); window.meadow.look(0, 0.05); });
  let p = await P(); ok(Math.abs(p.x - S.x) < 1 && Math.abs(p.z - S.z) < 1, 'spawn is mid-court (' + p.x.toFixed(1) + ', ' + p.z.toFixed(1) + ')');

  console.log('entrances');
  let r = await walk(J.x, J.z + 29.87, { tol: 1.0 }); ok(r.arrived, 'walk from the court to JOKACHI TOWER\'s door trigger', JSON.stringify(r)); await shot('door_jokachi');
  await go(S.x, S.z); r = await walk(fin.x, fin.z - 27, { tol: 1.0 }); ok(r.arrived, 'walk from the court to FIN TOWER\'s entrance', JSON.stringify(r)); await shot('door_fin');

  console.log('round the towers');
  await go(S.x, S.z); r = await route([[-15, -130], [-15, -170], [-15, -206], [-5, -212], [20, -214], [45, -212], [74.5, -212], [74.5, -170], [74.5, -130], [S.x, S.z]], { tol: 2.2 }); ok(r.arrived, 'a full circuit of JOKACHI TOWER (promenade behind the west shops, north rear, east avenue pavement, back to the court)', JSON.stringify(r));
  await go(S.x, S.z); r = await route([[-28, -120], [-32, -100], [-32, -78], [-20, -66], [20, -66], [60, -66], [72, -78], [72, -100], [S.x, -122]], { tol: 2.2 }); ok(r.arrived, 'a full circuit of FIN TOWER (west passage, south road side, east passage)', JSON.stringify(r));

  console.log('every building front, by its own pavement');
  const frontsW = ['skyBlue', 'kitLarge', 'skySand', 'blockTerrace', 'kitSmall'], frontsE = ['skyBronze', 'blockOffice', 'skyTwin', 'kitMedium', 'skyTeal'];
  await go(-40, -126); r = await route([...frontsW.map(id => front(id, 2.4))], { tol: 1.6 }); ok(r.arrived, 'down the west strip: every front reached along the avenue', JSON.stringify(r));
  await go(80, -126); r = await route([...frontsE.map(id => front(id, 2.4))], { tol: 1.6 }); ok(r.arrived, 'down the east strip: every front reached along the avenue', JSON.stringify(r));
  for (const id of ['shopBooks', 'shopCafe', 'shopPharmacy', 'shopMarket', 'shopTailor']) { await go(id.startsWith('shopM') || id === 'shopTailor' ? 80 : -40, -126); const [fx, fz] = front(id, 2.4); r = await route([[id.startsWith('shopM') || id === 'shopTailor' ? 74 : -34, -126], [id.startsWith('shopM') || id === 'shopTailor' ? 74 : -34, fz], [fx, fz]], { tol: 1.6 }); ok(r.arrived, id + ' front reached from the avenue', JSON.stringify(r)); }
  console.log('across the avenues and out to the ring road');
  await go(S.x, S.z); r = await route([[-34, -126], [-47, -126], [-60, -126]], { tol: 1.6 }); ok(r.arrived, 'court -> zebra crossing -> west strip', JSON.stringify(r));
  await go(S.x, S.z); r = await route([[74, -126], [86, -126], [100, -126]], { tol: 1.6 }); ok(r.arrived, 'court -> zebra crossing -> east strip', JSON.stringify(r));
  await go(-40, -66); r = await route([[-40, -140], [-40, -220]], { tol: 1.6, max: 60 }); ok(r.arrived, 'whole of the west avenue, ring road to ring road', JSON.stringify(r));
  await go(80, -66); r = await route([[80, -140], [80, -220]], { tol: 1.6, max: 60 }); ok(r.arrived, 'whole of the east avenue, ring road to ring road', JSON.stringify(r));

  console.log('solid things stop you');
  for (const [name, sx, sz, tx, tz, stopX, stopZ] of [
    ['a skyscraper on the west strip', -40, -203, -70, -203, -47.2, null],
    ['the kit building on the west strip', -40, -172, -70, -172, -47.2, null],
    ['a shop on the west flank', -36, -172, -10, -172, -32.3, null],
    ['an east strip block', 80, -172, 110, -172, 87.2, null]]) {
    await go(sx, sz); r = await walk(tx, tz, { tol: 0.5, max: 12 }); const wall = Math.abs(r.x - stopX) < 0.9; ok(!r.arrived && wall, name + ': you stop at its face (x ' + r.x.toFixed(1) + ', face at ' + stopX + ')', JSON.stringify(r));
  }
  await go(J.x - 15, S.z); r = await walk(J.x - 15, J.z - 5, { tol: 0.5, max: 25 }); ok(!r.arrived && r.z > J.z + 18, 'JOKACHI TOWER\'s glass holds you back away from the door (stopped at z ' + r.z.toFixed(1) + ')', JSON.stringify(r));
  await go(-10, -128); r = await walk(-10, -66, { tol: 0.5, max: 25 }); ok(!r.arrived && r.z < -66, 'FIN TOWER\'s wing stops you from walking through it (z ' + r.z.toFixed(1) + ')', JSON.stringify(r));

  ok(errors.length === 0, 'zero console errors', JSON.stringify(errors.slice(0, 4)));
} catch (e) { bad++; console.log('  FAIL exception', e.message); }
await browser.close(); srv.close();
console.log(bad ? `\nCITYWALKTEST: ${bad} FAILED` : '\nCITYWALKTEST: PASS'); process.exit(bad ? 1 : 0);
