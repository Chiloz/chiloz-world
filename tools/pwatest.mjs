#!/usr/bin/env node
/* pwatest.mjs — the PWA layer in the REAL game (headless Chromium, localhost counts as a secure context).
   Works on a throw-away COPY of public/ (stamped like a deploy), so nothing in the repo is touched. Checks: manifest + icons, the service worker installs and
   takes control, the game cold-starts OFFLINE and finishes loading, "Save world for offline" caches every asset, byte-range requests are answered from the cache,
   a new deploy is offered as "New update ready" and Reload swaps it in, the install button + iOS guide, the ?go= home-screen shortcut, ?nosw=1 escape hatch.
   Usage: node tools/pwatest.mjs [--shots=<dir>]     exit code 1 on any failure      (PLAYWRIGHT_PATH=<global node_modules>/ if playwright is not in tools/) */
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url)), REPO = path.resolve(HERE, '..');
const SHOTS = (process.argv.find(a => a.startsWith('--shots=')) || '').slice(8);
let bad = 0, n = 0; const ok = (c, m, extra = '') => { n++; if (!c) { bad++; console.log('  FAIL', m, extra); } else console.log('  ok  ', m); };
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function loadPlaywright() {
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/', '/home/claude/.npm-global/lib/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  try { const m = await import('playwright'); return m.chromium ? m : m.default; } catch (_) {}
  console.error('Playwright is not installed (cd tools && npm install && npx playwright install chromium)'); process.exit(2);
}

/* ---- a stamped copy of the site ---- */
const TMP = fs.mkdtempSync(path.join(os.tmpdir(), 'cw-pwa-'));
fs.cpSync(path.join(REPO, 'public'), path.join(TMP, 'public'), { recursive: true });
fs.mkdirSync(path.join(TMP, 'tools')); fs.copyFileSync(path.join(REPO, 'tools', 'stamp.cjs'), path.join(TMP, 'tools', 'stamp.cjs'));
const stamp = () => execFileSync('node', [path.join(TMP, 'tools', 'stamp.cjs')], { encoding: 'utf8' }).trim().split('\n').pop();
console.log(stamp());
const ROOT = path.join(TMP, 'public');
const pre = () => JSON.parse(fs.readFileSync(path.join(ROOT, 'precache.js'), 'utf8').replace(/^[^=]*=\s*/m, '').replace(/;\s*$/, '').split('\n').filter(l => !l.startsWith('/*')).join(''));

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.webmanifest': 'application/manifest+json', '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.glb': 'model/gltf-binary', '.mp3': 'audio/mpeg', '.bin': 'application/octet-stream' };
const srv = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const f = path.join(ROOT, path.normalize(p)); if (!f.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end('nf'); } res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-cache' }); res.end(d); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const URL0 = `http://127.0.0.1:${srv.address().port}/`;
const pw = await loadPlaywright();
const browser = await pw.chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio'] });
const ctx = await browser.newContext({ viewport: { width: 420, height: 760 }, deviceScaleFactor: 1 });
await ctx.route(u => !u.href.startsWith(URL0), r => r.abort());      // nothing leaves localhost (three.js comes from vendor/, via the worker or the fallback)
ctx.setDefaultTimeout(240000);
const errors = [];
const watch = pg => { pg.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::ERR/.test(m.text())) errors.push(m.text()); }); pg.on('pageerror', e => errors.push('pageerror: ' + e.message)); };
const loaded = pg => pg.waitForFunction(() => document.querySelector('#loading')?.classList.contains('done'), null, { timeout: 240000 });

/* ---- 1. manifest + icons ---- */
console.log('manifest');
const mf = JSON.parse(fs.readFileSync(path.join(ROOT, 'manifest.webmanifest'), 'utf8'));
ok(mf.name && mf.short_name && mf.start_url && mf.display && mf.scope, 'manifest has name, short_name, start_url, display, scope');
ok(mf.icons.some(i => i.sizes === '192x192') && mf.icons.some(i => i.sizes === '512x512' && i.purpose === 'maskable'), 'manifest has 192 + 512 and a maskable icon');
ok([...mf.icons, ...mf.shortcuts.flatMap(s => s.icons)].every(i => fs.existsSync(path.join(ROOT, i.src))), 'every icon in the manifest exists on disk');
ok(mf.shortcuts.length >= 3, 'home-screen shortcuts: ' + mf.shortcuts.map(s => s.short_name).join(', '));
const html = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8');
ok(/rel="manifest"/.test(html) && /apple-touch-icon/.test(html) && /apple-mobile-web-app-capable/.test(html) && /viewport-fit=cover/.test(html), 'index.html links manifest, touch icon, iOS web-app meta, viewport-fit=cover');
const splash = [...html.matchAll(/apple-touch-startup-image"[^>]*href="([^"]+)"/g)].map(m => m[1]);
ok(splash.length >= 10 && splash.every(s => fs.existsSync(path.join(ROOT, s))), 'iOS launch images exist (' + splash.length + ')');
const P0 = pre();
ok(P0.shell.includes('index.html') && P0.shell.includes('main.js') && P0.shell.includes('pwa.js') && P0.shell.includes('vendor/three.min.js') && !P0.shell.includes('sw.js'), 'precache shell lists the app files, not sw.js', 'files ' + P0.shell.length);
ok(Object.keys(P0.assets).length > 50 && P0.shell.every(f => fs.existsSync(path.join(ROOT, f))), 'precache lists ' + Object.keys(P0.assets).length + ' assets (' + (P0.assetBytes / 1048576).toFixed(1) + ' MB)');

/* ---- 2. first visit: worker installs, takes control ---- */
console.log('install');
const page = await ctx.newPage(); watch(page);
await page.goto(URL0 + '?local=1');
await loaded(page);
await page.waitForFunction(() => navigator.serviceWorker.controller || window.__pwa?.registration()?.active, null, { timeout: 60000 });
await page.waitForFunction(() => window.__pwa && window.__pwa.registration() && window.__pwa.registration().active, null, { timeout: 60000 });
ok(true, 'service worker registered and active after the world loaded');
await page.reload(); await loaded(page);
ok(await page.evaluate(() => !!navigator.serviceWorker.controller), 'page is controlled by the worker after a reload');
const names = await page.evaluate(() => caches.keys());
ok(names.some(k => k === 'cw-shell-' + P0.v) || names.some(k => k.startsWith('cw-shell-')), 'shell cache exists', names.join(','));
const shellN = await page.evaluate(async () => { const k = (await caches.keys()).find(x => x.startsWith('cw-shell-')); return (await (await caches.open(k)).keys()).length; });
ok(shellN >= P0.shell.length, 'shell cache holds every precache file', shellN + ' of ' + P0.shell.length);
ok(await page.evaluate(() => !!document.querySelector('#appBox')), 'settings has the App & offline box');
ok(await page.evaluate(async () => { const r = await fetch('https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js'); return r.ok && (await r.text()).length > 500000; }), 'three.js CDN request is answered by the worker from vendor/');
if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await page.evaluate(() => document.querySelector('#gear').click()); await sleep(600); await page.screenshot({ path: path.join(SHOTS, 'pwa-settings.png') }); await page.evaluate(() => document.querySelector('#gear').click()); }

/* ---- 3. save world for offline ---- */
console.log('offline download');
await page.evaluate(() => window.__pwa.download());
await page.waitForFunction(() => { const s = window.__pwa.status(); return s.dl && s.dl.done === true; }, null, { timeout: 240000 });
await page.evaluate(() => window.__pwa.refresh()); await sleep(800);
const st = await page.evaluate(() => window.__pwa.status());
ok(st.files === Object.keys(P0.assets).length && st.totalFiles === st.files, 'every asset is cached', st.files + ' of ' + st.totalFiles);
ok(Math.abs(st.bytes - P0.assetBytes) < 1024, 'cached bytes match the build', st.bytes + ' vs ' + P0.assetBytes);
const txt = await page.evaluate(() => document.querySelector('#appSaveInfo').textContent + ' | ' + document.querySelector('#appSave').textContent);
ok(/Everything is on this device/.test(txt), 'settings says everything is saved', txt);

/* ---- 4. cold start offline ---- */
console.log('offline start');
await ctx.setOffline(true);
const off = await ctx.newPage(); watch(off);
await off.goto(URL0 + '?local=1');
await loaded(off);
ok(true, 'game cold-starts and finishes loading with no network');
ok(await off.evaluate(() => !document.querySelector('#netPill').hidden && /Offline/.test(document.querySelector('#netPill').textContent)), 'offline pill is shown');
const rng = await off.evaluate(async (a) => { const r = await fetch(a, { headers: { Range: 'bytes=10-19' } }); return { s: r.status, n: (await r.arrayBuffer()).byteLength, cr: r.headers.get('Content-Range') }; }, Object.keys(P0.assets).find(a => a.endsWith('.mp3')));
ok(rng.s === 206 && rng.n === 10 && /^bytes 10-19\//.test(rng.cr), 'byte-range request answered from the cache (Safari audio)', JSON.stringify(rng));
const glb = await off.evaluate(async a => { const r = await fetch(a); return r.ok ? (await r.arrayBuffer()).byteLength : -1; }, Object.keys(P0.assets).find(a => a.endsWith('.glb')));
ok(glb > 1000, 'a GLB model loads offline', String(glb));
await off.close();
await ctx.setOffline(false);

/* ---- 5. shortcuts, install button, iOS guide (fresh page) ---- */
console.log('app feel');
const sc = await ctx.newPage(); watch(sc);
await sc.addInitScript(() => { window.__clicked = []; document.addEventListener('click', e => { const b = e.target.closest && e.target.closest('button'); if (b && b.id) window.__clicked.push(b.id); }, true); });
await sc.goto(URL0 + '?local=1&go=city&source=shortcut');
await loaded(sc);
await sc.waitForFunction(() => window.__clicked.includes('goCity'), null, { timeout: 30000 });
ok(true, '?go=city teleports through the real KOPALA City button');
ok(!/go=|source=/.test(await sc.evaluate(() => location.search)) && /local=1/.test(await sc.evaluate(() => location.search)), 'shortcut params are removed from the address, others kept');
await sc.evaluate(() => { const e = new Event('beforeinstallprompt', { cancelable: true }); e.prompt = () => { window.__prompted = true; }; e.userChoice = Promise.resolve({ outcome: 'accepted' }); window.dispatchEvent(e); });
await sleep(300);
ok(await sc.evaluate(() => !document.querySelector('#appInstall').hidden), 'Install app button appears when the browser offers install');
await sc.evaluate(() => { document.querySelector('#gear').click(); });
await sc.evaluate(() => document.querySelector('#appInstall').click());
ok(await sc.evaluate(() => window.__prompted === true), 'Install app button fires the real install prompt');
await sleep(300);
ok(await sc.evaluate(() => document.querySelector('#appInstall').hidden), 'button hides once the prompt was used');
ok(await sc.evaluate(() => { const m = document.querySelector('meta[name=theme-color]'); return /^#[0-9a-f]{6}$/i.test(m.content); }), 'theme-color meta present and valid');
await sc.close();
const ios = await browser.newContext({ viewport: { width: 390, height: 844 }, userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1', hasTouch: true });
await ios.route(u => !u.href.startsWith(URL0), r => r.abort());
const ip = await ios.newPage(); watch(ip);
await ip.goto(URL0 + '?local=1&nosw=1'); await loaded(ip);
ok(await ip.evaluate(() => !document.querySelector('#appInstall').hidden), 'iPhone: Install app button shows (iOS has no install event)');
await ip.evaluate(() => { document.querySelector('#gear').click(); document.querySelector('#appInstall').click(); });
ok(await ip.evaluate(() => !!document.querySelector('#iosGuide') && /Add to Home Screen/.test(document.querySelector('#iosGuide').textContent)), 'iPhone: Add to Home Screen guide opens');
if (SHOTS) await ip.screenshot({ path: path.join(SHOTS, 'pwa-ios-guide.png') });
await ios.close();

/* ---- 6. a new deploy: offered, then swapped in by Reload ---- */
console.log('update');
fs.appendFileSync(path.join(ROOT, 'update.js'), '\n// changed in the test: a new deploy\n');
const stampLine = stamp(); console.log('  (' + stampLine + ')');
const P1 = pre();
ok(P1.v !== P0.v, 'precache version changes when a file changes', P0.v + ' -> ' + P1.v);
await page.evaluate(() => window.__pwa.registration().update());
await page.waitForFunction(() => window.__pwa.status().waiting === true, null, { timeout: 60000 });
ok(true, 'new version installs next to the old one and waits');
await page.waitForFunction(() => !!document.querySelector('[role=status]') && [...document.querySelectorAll('[role=status]')].some(e => /New update ready/.test(e.textContent)), null, { timeout: 30000 });
ok(true, '"New update ready" toast is shown (update.js, driven by the worker)');
const namesMid = await page.evaluate(() => caches.keys());
ok(namesMid.filter(k => k.startsWith('cw-shell-')).length === 2, 'old and new shell caches coexist while waiting', namesMid.join(','));
await Promise.all([page.waitForNavigation({ timeout: 60000 }), page.evaluate(() => window.__pwa.applyUpdate())]);
await loaded(page);
const namesAfter = await page.evaluate(() => caches.keys());
ok(namesAfter.filter(k => k.startsWith('cw-shell-')).length === 1 && namesAfter.includes('cw-shell-' + P1.v), 'after Reload only the new shell cache remains', namesAfter.join(','));
ok((await (await page.request.get(URL0 + 'update.js')).text()).includes('changed in the test'), 'network serves the new file');
const served = await page.evaluate(async () => (await (await fetch('update.js')).text()).includes('changed in the test'));
ok(served, 'the page now gets the NEW update.js from the new shell');

/* ---- 7. escape hatch ---- */
console.log('escape hatch');
await page.goto(URL0 + '?local=1&nosw=1'); await loaded(page); await sleep(4000);
ok(await page.evaluate(async () => (await navigator.serviceWorker.getRegistrations()).length === 0 && !(await caches.keys()).some(k => k.startsWith('cw-'))), '?nosw=1 removes the worker and its caches');

ok(errors.length === 0, 'zero console errors', errors.slice(0, 3).join(' | '));
await browser.close(); srv.close();
fs.rmSync(TMP, { recursive: true, force: true });
console.log(bad ? `\n${bad} of ${n} FAILED` : `\nall ${n} passed`);
process.exit(bad ? 1 : 0);
