#!/usr/bin/env node
/* ==========================================================================
   tools/probe.mjs — open the game headless, run one snippet inside the page, print what it returns.
   A quick companion to harness.mjs for measuring one thing (a triangle count, a load timing, a screenshot).

   Usage (from the project root)
     node tools/probe.mjs "meadow.perf()"
     node tools/probe.mjs --file=snippet.js              # the file's last expression / returned value is printed
     node tools/probe.mjs "meadow.park()" --shot=park.jpg --w=640 --h=360 --frames=3
     node tools/probe.mjs "..." --cpu=6 --touch          # CPU throttling / phone-like (coarse pointer) context
     node tools/probe.mjs "..." --query="q=0"            # extra query string
   The snippet may be async (it is wrapped in an async function; use `return`, or give a single expression).
   Headless Chromium renders on a software GPU: timings of rendered frames mean nothing here.
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', 'public');
const pos = [], args = {};
for (const a of process.argv.slice(2)) { const m = /^--([^=]+)(?:=(.*))?$/.exec(a); if (m) args[m[1]] = m[2] === undefined ? true : m[2]; else pos.push(a); }

async function loadPlaywright() {
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  console.error('Playwright is not installed. Run:  cd tools && npm install && npx playwright install chromium'); process.exit(2);
}
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg' };
const srv = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const file = path.join(ROOT, path.normalize(p));
  if (!file.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, data) => { if (err) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'Content-Type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(data); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${srv.address().port}/`;

const pw = await loadPlaywright();
const launch = { headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--enable-precise-memory-info', '--mute-audio', '--autoplay-policy=no-user-gesture-required'] };
let browser; try { browser = await pw.chromium.launch(launch); } catch (_) { browser = await pw.chromium.launch({ ...launch, channel: 'chrome' }); }
const context = await browser.newContext({ viewport: { width: Number(args.w || 480), height: Number(args.h || 270) }, deviceScaleFactor: 1, hasTouch: !!args.touch, isMobile: !!args.touch });
await context.route(u => !u.href.startsWith(base), r => r.abort());
await context.addInitScript(() => { window.__long = []; try { new PerformanceObserver(l => { for (const e of l.getEntries()) window.__long.push(Math.round(e.duration)); }).observe({ entryTypes: ['longtask'] }); } catch (_) {} });
const page = await context.newPage();
const errors = [];
page.on('console', m => { if (m.type() === 'error' && !/ERR_FAILED|ERR_BLOCKED|Failed to load resource/.test(m.text())) errors.push(m.text().slice(0, 400)); else if (args.log && m.type() === 'log') console.log('[page]', m.text().slice(0, 400)); });
page.on('pageerror', e => errors.push('PAGEERROR ' + String(e && e.stack || e).slice(0, 600)));
if (args.cpu) { const cdp = await context.newCDPSession(page); await cdp.send('Emulation.setCPUThrottlingRate', { rate: Number(args.cpu) }); }
const t0 = Date.now();
await page.goto(base + '?debug=1' + (args.query ? '&' + args.query : ''), { waitUntil: 'domcontentloaded' });
let out = {};
try {
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 300_000 });
  out.loadMs = Date.now() - t0;
  out.loadLong = await page.evaluate(() => window.__long.splice(0));
  const src = args.file ? fs.readFileSync(String(args.file), 'utf8') : (pos[0] || 'meadow.perf()');
  const body = /\breturn\b/.test(src) ? src : 'return (' + src.replace(/;\s*$/, '') + ')';
  out.result = await page.evaluate(async b => { const f = new (Object.getPrototypeOf(async function () {}).constructor)('meadow', b); return await f(window.meadow); }, body);
  const frames = Number(args.frames || 0);
  if (frames) { const s = await page.evaluate(() => window.meadow.perf().frames); await page.waitForFunction(n => window.meadow.perf().frames >= n, s + frames, { timeout: 240_000, polling: 100 }); out.perf = await page.evaluate(() => window.meadow.perf()); }
  if (args.shot) await page.screenshot({ path: String(args.shot), type: 'jpeg', quality: 80, timeout: 120_000, animations: 'disabled' });
} catch (e) { out.crash = String(e.message).slice(0, 500); }
out.errors = errors;
console.log(JSON.stringify(out, null, 1));
await browser.close(); srv.close();
process.exit(errors.length || out.crash ? 1 : 0);
