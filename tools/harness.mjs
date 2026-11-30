#!/usr/bin/env node
/* ==========================================================================
   tools/harness.mjs — headless test walk for Chiloz World (Playwright + Chromium).

   What it does
     1. serves ../public on a local port (no network needed: the CDN + web fonts are blocked on purpose,
        so the local vendor/three.min.js fallback is exercised every run),
     2. opens the game in one or more device profiles (desktop, iPhone, mid-range Android with CPU throttling),
     3. walks a scripted route (villa, road, park, lake, coffee shop, mall, cabins, old house), switches the
        time of day and the quality tier, unlocks audio with a click,
     4. logs per stop: draw calls, triangles, GPU objects, JS heap, long frames, plus every console error,
     5. compares against the budgets in PLAN.md and exits non-zero on errors or blown budgets.

   IMPORTANT: headless Chromium renders on a SOFTWARE GPU (SwiftShader). FPS / frame ms from this harness
   mean nothing. Judge draw calls, triangles, memory, long main-thread tasks at load, and errors.
   Real smoothness must be checked on a real phone with ?debug=1.

   Usage (from the project root)
     cd tools && npm install && npx playwright install chromium      # once
     node tools/harness.mjs                       # all profiles, standard route
     node tools/harness.mjs --profile=android     # one profile: desktop | iphone | android
     node tools/harness.mjs --quick               # 4 stops only (smoke test)
     node tools/harness.mjs --minutes=5           # keep looping the route for 5 minutes (soak / leak check)
     node tools/harness.mjs --url=https://chiloz-world.web.app   # test the deployed site instead
     node tools/harness.mjs --shots               # also save a screenshot per stop into tools/reports/
     node tools/harness.mjs --scale=0.4 --frames=2   # shrink the viewport / wait fewer frames (for slow software-GPU machines)
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', 'public');
const OUT = path.join(HERE, 'reports');
const args = Object.fromEntries(process.argv.slice(2).map(a => { const m = /^--([^=]+)(?:=(.*))?$/.exec(a); return m ? [m[1], m[2] === undefined ? true : m[2]] : [a, true]; }));

/* Playwright: local install first, then a global one (CI images / sandboxes often ship it globally) */
async function loadPlaywright() {
  const req = createRequire(import.meta.url);
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  try { const m = await import(pathToFileURL(req.resolve('playwright')).href); return m.chromium ? m : m.default; } catch (_) {}
  console.error('Playwright is not installed. Run:  cd tools && npm install && npx playwright install chromium'); process.exit(2);
}

/* ---------- budgets (keep in sync with PLAN.md §3 and PERF_BUDGET in public/main.js) ---------- */
const BUDGET = {
  Low:    { calls: 350, tris: 450_000, heapMB: 260 },
  Medium: { calls: 500, tris: 900_000, heapMB: 380 },
  High:   { calls: 650, tris: 1_500_000, heapMB: 520 }
};
const LOAD_LONGTASK_MS = 1500;      // no single main-thread task at load may be longer than this on the throttled phone profiles (warn only)

/* ---------- device profiles ---------- */
const PROFILES = {
  desktop: { label: 'Laptop 1366x768', device: null, viewport: { width: 1366, height: 768 }, dpr: 1, cpu: 1 },
  iphone:  { label: 'iPhone 13 (CPU x4)', device: 'iPhone 13', landscape: true, cpu: 4 },
  android: { label: 'Mid-range Android (Pixel 5, CPU x6)', device: 'Pixel 5', landscape: true, cpu: 6 }
};

/* ---------- the route: [name, action] — actions run inside the page through the meadow console API ---------- */
const ROUTE = [
  { name: 'villa garden',   go: m => m.villa(false), walk: 1.5 },
  { name: 'villa inside',   go: m => m.villa(true), walk: 1.0 },
  { name: 'trunk road',     go: m => { m.teleport(-57, 20); m.look(Math.PI, -0.05); }, walk: 2.0 },
  { name: 'park entrance',  go: m => m.park(), walk: 2.0 },
  { name: 'lake shore',     go: m => { m.teleport(-140, 108); m.look(Math.PI, -0.1); }, walk: 1.5 },
  { name: 'coffee shop',    go: m => m.coffee(), walk: 1.5 },
  { name: 'mall entrance',  go: m => m.mall(), walk: 2.0 },
  { name: 'mall level 1',   go: m => m.mallAt(1, 0, 10), walk: 1.5 },
  { name: 'town square',   go: m => m.town(), walk: 1.5 },
  { name: 'football ground', go: m => m.teleport(45, -60), walk: 1.0 },
  { name: 'west end lane',  go: m => m.teleport(-282, -20), walk: 1.0 },
  { name: 'cabin #0',       go: m => m.cabin(0), walk: 1.0 },
  { name: 'old house',      go: m => m.oldHouse(), walk: 1.0 },
  { name: 'meadow NE (far corner)', go: m => { m.teleport(200, -150); m.look(2.3, -0.02); }, walk: 1.0 }
];
const QUICK = ['villa garden', 'park entrance', 'town square', 'cabin #0'];

/* ---------- tiny static server ---------- */
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml', '.ogg': 'audio/ogg', '.mp3': 'audio/mpeg', '.m4a': 'audio/mp4', '.wav': 'audio/wav', '.ico': 'image/x-icon', '.bin': 'application/octet-stream' };
function serve() {
  return new Promise(resolve => {
    const srv = http.createServer((req, res) => {
      let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
      const file = path.join(ROOT, path.normalize(p));
      if (!file.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
      fs.readFile(file, (err, data) => {
        if (err) { res.writeHead(404); return res.end('not found'); }
        res.writeHead(200, { 'Content-Type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(data);
      });
    });
    srv.listen(0, '127.0.0.1', () => resolve({ srv, url: `http://127.0.0.1:${srv.address().port}/` }));
  });
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

async function runProfile(pw, key, baseUrl) {
  const P = PROFILES[key], dev = P.device ? pw.devices[P.device] : null;
  const launchOpts = { headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--enable-precise-memory-info', '--autoplay-policy=user-gesture-required', '--mute-audio'] };
  let browser;
  try { browser = await pw.chromium.launch(launchOpts); }
  catch (_) { browser = await pw.chromium.launch({ ...launchOpts, channel: 'chrome' }); }      // fall back to an installed Google Chrome
  let ctxOpts = dev ? { ...dev } : { viewport: P.viewport, deviceScaleFactor: P.dpr };
  if (dev && P.landscape) ctxOpts.viewport = { width: Math.max(dev.viewport.width, dev.viewport.height), height: Math.min(dev.viewport.width, dev.viewport.height) };
  if (dev) delete ctxOpts.defaultBrowserType;
  if (args.scale) { const k = Number(args.scale); ctxOpts.viewport = { width: Math.round(ctxOpts.viewport.width * k), height: Math.round(ctxOpts.viewport.height * k) }; if (ctxOpts.screen) delete ctxOpts.screen; }
  const context = await browser.newContext(ctxOpts);
  /* keep the run offline + deterministic: CDN three.js and web fonts are refused, so the local fallbacks are what gets tested */
  if (!args.url) await context.route(u => !u.href.startsWith(baseUrl), r => r.abort());
  await context.addInitScript(() => {
    window.__long = [];
    try { new PerformanceObserver(l => { for (const e of l.getEntries()) window.__long.push(Math.round(e.duration)); }).observe({ entryTypes: ['longtask'] }); } catch (_) {}
  });
  const page = await context.newPage();
  const errors = [], warnings = [];
  page.on('console', m => {
    const t = m.text();
    if (m.type() === 'error') { if (!/net::ERR_FAILED|ERR_BLOCKED_BY_CLIENT|Failed to load resource/.test(t)) errors.push(t.slice(0, 300)); }
    else if (m.type() === 'warning' && !/GPU stall|software|SwiftShader|GL Driver Message|Automatic fallback/i.test(t)) warnings.push(t.slice(0, 200));
  });
  page.on('pageerror', e => errors.push('PAGEERROR ' + String(e && e.stack || e).slice(0, 400)));
  const cdp = await context.newCDPSession(page);
  if (P.cpu > 1) await cdp.send('Emulation.setCPUThrottlingRate', { rate: P.cpu });

  const report = { profile: key, label: P.label, url: baseUrl, when: new Date().toISOString(), stops: [], errors, warnings };
  const t0 = Date.now();
  await page.goto(baseUrl + (baseUrl.includes('?') ? '&' : '?') + 'debug=1', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 240_000 });
  report.loadMs = Date.now() - t0;
  report.loadLongTasks = await page.evaluate(() => { const a = window.__long.slice(); window.__long.length = 0; return a; });
  report.loadWorstTaskMs = Math.max(0, ...report.loadLongTasks);
  report.startTier = await page.evaluate(() => window.meadow.perf().tier);

  const SETTLE = Number(args.frames || 3);
  const settle = async (frames = SETTLE, timeout = 180_000) => {
    const start = await page.evaluate(() => window.meadow.perf().frames);
    await page.waitForFunction(n => window.meadow.perf().frames >= n, start + frames, { timeout, polling: 100 });
  };
  /* a real user gesture unlocks audio; measure the main-thread cost of that first click (the brief's suspect #2) */
  const vp = page.viewportSize();
  /* exact synchronous cost of the audio unlock: fire the same event the game listens for and time the handlers.
     (Long-task lists are useless for this under a software GPU, where every rendered frame is itself a long task.) */
  report.audioUnlockSyncMs = await page.evaluate(() => { const t = performance.now(); window.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); return Math.round(performance.now() - t); });
  await page.evaluate(() => { window.__long.length = 0; });
  if (dev && dev.hasTouch) await page.touchscreen.tap(vp.width * 0.6, vp.height * 0.5); else await page.mouse.click(vp.width * 0.6, vp.height * 0.5);
  await sleep(1500); await settle(2);
  report.firstClickLongTasks = await page.evaluate(() => { const a = window.__long.slice(); window.__long.length = 0; return a; });
  report.audioAfterClick = await page.evaluate(() => { const p = window.meadow.perf(); return { contexts: p.audioCtx, nodes: p.audioNodes }; });
  await page.keyboard.press('Escape').catch(() => {});

  async function visit(stop, tag = '') {
    await page.evaluate(src => { const m = window.meadow; (0, eval)('(' + src + ')')(m); m.perfReset(); }, stop.go.toString());
    await settle();
    if (stop.walk && !(dev && dev.hasTouch)) { await page.keyboard.down('KeyW'); await sleep(stop.walk * 1000); await page.keyboard.up('KeyW'); }
    else await sleep((stop.walk || 0.5) * 600);
    await settle();
    const s = await page.evaluate(() => { const m = window.meadow, p = m.perf(); return { ...p, pos: [Math.round(m.player.x), Math.round(m.player.z)], npc: m.npcs && m.npcs.stats ? m.npcs.stats().built : null, long: window.__long.splice(0) }; });
    const row = { stop: stop.name + tag, tier: s.tier, calls: s.maxCalls, tris: s.maxTris, geo: s.geo, tex: s.tex, prg: s.prg, heapMB: s.heapMB, audioNodes: s.audioNodes, npcBodies: s.npc, pos: s.pos, longTasks: s.long.length, worstTaskMs: Math.max(0, ...s.long) };
    report.stops.push(row);
    if (args.shots) { fs.mkdirSync(OUT, { recursive: true }); try { await page.screenshot({ path: path.join(OUT, `${key}-${String(report.stops.length).padStart(2, '0')}-${(stop.name + tag).replace(/[^a-z0-9]+/gi, '_')}.jpg`), type: 'jpeg', quality: 70, timeout: 120_000, animations: 'disabled' }); } catch (e) { report.warnings.push('screenshot failed at ' + stop.name); } }
    return row;
  }

  /* inventory: which objects own the triangles (whole scene, before culling) - this is what PLAN.md's budget table is built from */
  report.inventory = await page.evaluate(() => {
    const rows = [], scene = window.meadow.debug.scene; let total = 0, meshes = 0, lights = 0;
    scene.traverse(o => {
      if (o.isLight) lights++;
      if (!(o.isMesh || o.isPoints || o.isLine) || !o.geometry) return;
      let vis = true; for (let p = o; p; p = p.parent) if (!p.visible) { vis = false; break; }
      const g = o.geometry, n = g.index ? g.index.count : (g.attributes.position ? g.attributes.position.count : 0);
      const inst = o.isInstancedMesh ? o.count : 1, tris = Math.round(n / 3 * inst); meshes++; if (vis) total += tris;
      let name = o.name; for (let p = o.parent; !name && p; p = p.parent) name = p.name ? p.name + '/*' : '';
      rows.push({ name: name || o.type, tris, inst, vis, shadow: !!o.castShadow, mat: o.material && (o.material.type || 'multi') });
    });
    const by = {}; rows.forEach(r => { const k = r.name + (r.vis ? '' : ' (hidden)'); (by[k] = by[k] || { name: k, tris: 0, meshes: 0, shadowCasters: 0 }); by[k].tris += r.tris; by[k].meshes++; if (r.shadow) by[k].shadowCasters++; });
    return { totalVisibleTris: total, meshes, lights, top: Object.values(by).sort((a, b) => b.tris - a.tris).slice(0, 25) };
  });

  const route = args.quick ? ROUTE.filter(s => QUICK.includes(s.name)) : ROUTE;
  /* the governor would walk the ladder down on this software GPU: switch it off and pin the tier under test.
     The whole route runs on LOW (the phone tier, the tightest budget); the tier loop further down covers Medium and High. */
  await page.evaluate(() => { const m = window.meadow; m.pause(true); m.setTime(13); m.governor(false); m.setQuality(0); });
  report.device = await page.evaluate(() => window.meadow.qualityInfo().device);
  for (const stop of route) await visit(stop);

  /* time of day: dusk and night at two busy places (lights on, different shaders paths) */
  for (const [h, label] of [[18.3, ' @dusk'], [22, ' @night']]) {
    await page.evaluate(t => window.meadow.setTime(t), h);
    for (const stop of route.filter(s => ['villa garden', 'mall entrance', 'park entrance'].includes(s.name))) await visit(stop, label);
  }
  /* every quality tier at the heaviest outdoor stop */
  await page.evaluate(() => window.meadow.setTime(13));
  for (const q of [1, 2]) {
    await page.evaluate(i => window.meadow.setQuality(i), q);
    for (const stop of route.filter(s => QUICK.includes(s.name))) await visit(stop, ` [tier ${q}]`);
  }
  report.systems = await page.evaluate(() => { const s = window.meadow.stats(); return { terrain: s.terrain, trees: s.trees, detail: s.detail, audio: s.audio, load: s.load }; });
  /* optional soak: loop the route with the clock running, watch the heap */
  if (args.minutes) {
    const until = Date.now() + Number(args.minutes) * 60_000; let lap = 0;
    await page.evaluate(() => { window.meadow.setQuality(0); window.meadow.pause(false); });
    while (Date.now() < until) { lap++; for (const stop of route) { if (Date.now() > until) break; await visit(stop, ` (lap ${lap})`); } }
    const heaps = report.stops.filter(s => / \(lap /.test(s.stop)).map(s => s.heapMB).filter(Boolean);
    report.soak = { minutes: Number(args.minutes), laps: lap, heapStartMB: heaps[0], heapEndMB: heaps[heaps.length - 1], heapMaxMB: Math.max(...heaps) };
  }
  report.final = await page.evaluate(() => window.meadow.perf());
  await browser.close();

  /* ---------- verdicts ---------- */
  const fails = [], notes = [];
  if (errors.length) fails.push(`${errors.length} console error(s)`);
  for (const s of report.stops) {
    const B = BUDGET[s.tier]; if (!B) continue;
    if (s.calls > B.calls) fails.push(`${s.stop}: ${s.calls} draw calls > ${B.calls} (${s.tier})`);
    if (s.tris > B.tris) fails.push(`${s.stop}: ${s.tris} triangles > ${B.tris} (${s.tier})`);
    if (s.heapMB && s.heapMB > B.heapMB) fails.push(`${s.stop}: heap ${s.heapMB} MB > ${B.heapMB} MB`);
  }
  if (P.cpu > 1 && report.loadWorstTaskMs > LOAD_LONGTASK_MS) notes.push(`longest main-thread task at load: ${report.loadWorstTaskMs} ms (target < ${LOAD_LONGTASK_MS} ms on throttled CPU)`);
  if (report.audioAfterClick.contexts > 1) notes.push(`${report.audioAfterClick.contexts} AudioContexts after the first click (target: exactly 1)`);
  if (report.audioUnlockSyncMs > 100 * P.cpu) notes.push(`audio unlock blocked the main thread for ${report.audioUnlockSyncMs} ms at CPU x${P.cpu} (the hitch on the first tap; target < ${100 * P.cpu} ms)`);
  report.fails = fails; report.notes = notes;
  return report;
}

function printReport(r) {
  const pad = (s, n) => String(s).padEnd(n), num = (s, n) => String(s).padStart(n);
  console.log(`\n=== ${r.label} ===  load ${(r.loadMs / 1000).toFixed(1)} s (software GPU), start tier ${r.startTier}, worst load task ${r.loadWorstTaskMs} ms, ${r.loadLongTasks.length} long tasks at load`);
  console.log(`audio after first click: ${r.audioAfterClick.contexts} context(s), ${r.audioAfterClick.nodes} nodes; the unlock handler blocked the main thread for ${r.audioUnlockSyncMs} ms`);
  if (r.inventory) { console.log(`scene inventory: ${r.inventory.meshes} meshes, ${r.inventory.lights} lights, ${r.inventory.totalVisibleTris} triangles if nothing were culled. Biggest:`); r.inventory.top.slice(0, 12).forEach(t => console.log('   ' + pad(t.name.slice(0, 40), 42) + num(t.tris, 9) + ' tris ' + num(t.meshes, 4) + ' meshes ' + num(t.shadowCasters, 4) + ' cast shadow')); }
  console.log(pad('stop', 34) + pad('tier', 8) + num('calls', 7) + num('tris', 10) + num('geo', 6) + num('tex', 5) + num('prg', 5) + num('heapMB', 8) + num('npc', 5) + num('audio', 7));
  for (const s of r.stops) console.log(pad(s.stop, 34) + pad(s.tier, 8) + num(s.calls, 7) + num(s.tris, 10) + num(s.geo, 6) + num(s.tex, 5) + num(s.prg, 5) + num(s.heapMB ?? '-', 8) + num(s.npcBodies ?? '-', 5) + num(s.audioNodes, 7));
  if (r.soak) console.log(`soak: ${r.soak.minutes} min, ${r.soak.laps} laps, heap ${r.soak.heapStartMB} -> ${r.soak.heapEndMB} MB (max ${r.soak.heapMaxMB})`);
  if (r.errors.length) { console.log('CONSOLE ERRORS:'); [...new Set(r.errors)].slice(0, 15).forEach(e => console.log('  ✗ ' + e)); }
  if (r.warnings.length) { console.log(`warnings (${r.warnings.length}):`); [...new Set(r.warnings)].slice(0, 6).forEach(e => console.log('  ! ' + e)); }
  if (r.systems) { const y = r.systems; console.log(`audio manager: ${y.audio.nodes}/${y.audio.budget} persistent nodes, ${y.audio.emitters} positional sources live, loops ${y.audio.loops}; light pool ${y.detail.lit}/${y.detail.pool} lit of ${y.detail.virtualLights} lamps; ${y.detail.hidden}/${y.detail.tracked} small props hidden`);
    console.log('load steps (ms, includes waiting for the progress bar to paint): ' + y.load.map(l => l[0] + ' ' + l[1]).join(' · ')); }
  r.notes.forEach(n => console.log('  note: ' + n));
  console.log(r.fails.length ? 'RESULT: FAIL\n  - ' + r.fails.slice(0, 20).join('\n  - ') : 'RESULT: PASS (budgets + no console errors)');
}

(async () => {
  const pw = await loadPlaywright();
  const server = args.url ? null : await serve();
  const baseUrl = args.url ? String(args.url) : server.url;
  const keys = args.profile ? String(args.profile).split(',') : Object.keys(PROFILES);
  fs.mkdirSync(OUT, { recursive: true });
  let failed = false;
  for (const k of keys) {
    if (!PROFILES[k]) { console.error('unknown profile ' + k); continue; }
    let r;
    try { r = await runProfile(pw, k, baseUrl); }
    catch (e) { console.error(`\n=== ${k} === CRASHED: ${e.message}`); failed = true; continue; }
    printReport(r);
    fs.writeFileSync(path.join(OUT, `${k}.json`), JSON.stringify(r, null, 1));
    if (r.fails.length) failed = true;
  }
  if (server) server.srv.close();
  console.log('\nReports: tools/reports/*.json   (reminder: FPS from headless runs is meaningless, test on a real phone with ?debug=1)');
  process.exit(failed ? 1 : 0);
})();
