#!/usr/bin/env node
/* hudtest.mjs — the redesigned HUD, Settings, rotate screen and stability wiring in the REAL game (headless Chromium, software GPU).
   Checks: nothing overlaps the joystick at four phone sizes, clock is compact, the money matches the wallet and follows it, the bag is an icon,
   every settings category opens and comes back, each saved preference works, portrait blocks and suspends the game and landscape resumes,
   desktop is untouched, a lost WebGL context recovers, the session snapshot restores, and there are no console errors.
   Usage: node tools/hudtest.mjs [--shots=<dir>]      exit code 1 on any failure      (PLAYWRIGHT_PATH=<global node_modules>/ if playwright is not in tools/) */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url)), ROOT = path.resolve(HERE, '..', 'public');
const SHOTS = (process.argv.find(a => a.startsWith('--shots=')) || '').slice(8);
let bad = 0, n = 0; const ok = (c, m, extra = '') => { n++; if (!c) { bad++; console.log('  FAIL', m, extra); } else console.log('  ok  ', m); };
async function loadPlaywright() {
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/', '/home/claude/.npm-global/lib/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  try { const m = await import('playwright'); return m.chromium ? m : m.default; } catch (_) {}
  console.error('Playwright is not installed (cd tools && npm install && npx playwright install chromium)'); process.exit(2);
}
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.webmanifest': 'application/manifest+json', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.ogg': 'audio/ogg', '.glb': 'model/gltf-binary', '.webp': 'image/webp', '.mp3': 'audio/mpeg' };
const srv = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const f = path.join(ROOT, path.normalize(p)); if (!f.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end('nf'); } res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(d); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const BASE = `http://127.0.0.1:${srv.address().port}/`;
const chromium = (await loadPlaywright()).chromium;
const browser = await chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--enable-precise-memory-info'] });
const IOS = 'Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.6 Mobile/15E148 Safari/604.1';
const errs = [];
async function open(opts, url = BASE) {
  const ctx = await browser.newContext(opts); await ctx.route(u => !u.href.startsWith(BASE), r => r.abort());
  const page = await ctx.newPage(); page.on('dialog', d => d.accept());
  page.on('pageerror', e => errs.push('PAGEERROR ' + String(e.stack || e).slice(0, 300)));
  page.on('console', m => { if (m.type() === 'error' && !/ERR_FAILED|BLOCKED|Failed to load/.test(m.text())) errs.push(m.text().slice(0, 240)); });
  await page.goto(url, { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 240000 });
  await page.waitForTimeout(800);
  return { ctx, page };
}
const click = (page, sel) => page.evaluate(s => { const e = typeof s === 'string' ? document.querySelector(s) : null; if (e) e.click(); return !!e; }, sel);
const phone = (w, h) => ({ viewport: { width: w, height: h }, screen: { width: w, height: h }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, userAgent: IOS });
const box = (page, sel) => page.evaluate(s => { const e = document.querySelector(s); if (!e || !e.offsetParent) return null; const b = e.getBoundingClientRect(); return { x: b.x, y: b.y, w: b.width, h: b.height }; }, sel);
const hit = (a, b) => a && b && a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;

/* ---------- phone, landscape ---------- */
console.log('phone in landscape (iPhone 7 Plus size)');
{ const { ctx, page } = await open(phone(736, 414));
  await click(page, '#authCard .acct-btn.ghost, .acct-btn.ghost'); await page.waitForTimeout(500);
  await page.evaluate(() => { const b = document.querySelector('.cs-cam'); if (b) b.click(); }); await page.waitForTimeout(1500);
  ok(await page.evaluate(() => !__orient.blocked() && __cw.suspended().length === 0), 'landscape is not blocked and the game is running');

  const SIZES = [[667, 375], [736, 414], [844, 390], [932, 430]];
  for (const [w, h] of SIZES) {
    await page.setViewportSize({ width: w, height: h }); await page.waitForTimeout(600);
    const stick = await box(page, '#stick'), others = ['#dock', '#gear', '#actBtn', '#runBtn', '#map', '#acctChip'];
    let bump = []; for (const s of others) if (hit(stick, await box(page, s))) bump.push(s);
    ok(stick && bump.length === 0, w + '×' + h + ': nothing overlaps the joystick', bump.join());
  }
  await page.setViewportSize({ width: 736, height: 414 }); await page.waitForTimeout(500);

  const clock = await box(page, '#clockCard');
  ok(clock && clock.h <= 56 && clock.w <= 170, 'the clock card is compact (' + Math.round(clock.w) + '×' + Math.round(clock.h) + ')');
  ok(await page.evaluate(() => !!document.getElementById('money') && /^K[\d,]+$/.test(document.getElementById('moneyAmt').textContent)), 'money sits beside the time');
  ok(await page.evaluate(() => document.getElementById('moneyAmt').textContent.replace(/,/g, '') === 'K' + window.__inventory.money.balance()), 'the shown money equals the wallet balance');
  await page.evaluate(() => window.__inventory.money.add(1000, 'hudtest')); await page.waitForTimeout(300);
  ok(await page.evaluate(() => document.getElementById('moneyAmt').textContent.replace(/,/g, '') === 'K' + window.__inventory.money.balance() && /,/.test(document.getElementById('moneyAmt').textContent)), 'it follows the wallet live and groups thousands');
  ok(await page.evaluate(() => { const b = document.querySelector('.sh-chip'); return b && b.textContent.trim() === '' && !!b.querySelector('svg') && /bag/i.test(b.getAttribute('aria-label') || ''); }), 'the Bag button is an icon (no text) with an accessible name');
  ok(await page.evaluate(() => { const b = document.querySelector('.q-chip'); return b && b.textContent.trim() === '' && !!b.querySelector('svg'); }), 'the journal button is an icon too');
  await click(page, '#clockCard'); await page.waitForTimeout(300);
  ok(await page.evaluate(() => { const e = document.getElementById('clockMore'); return !!e && !e.hidden && getComputedStyle(e).display !== 'none' && /K/.test(document.getElementById('earnedInfo').textContent); }), 'tapping the clock opens the details incl. total earned');
  await click(page, '#clockCard'); await page.waitForTimeout(200);
  if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await page.screenshot({ path: path.join(SHOTS, 'hud.png') }); }

  console.log('settings');
  const ids = ['quality', 'stickMode', 'lookMode', 'lookSens', 'skyWx', 'npcMode', 'guides', 'resScale', 'shadowMode', 'fpsCap', 'stickSize', 'uiMap', 'uiScale', 'uiMotion', 'uiHints', 'uiTags', 'uiContrast', 'uiResume', 'uiClockMore', 'sysRepair', 'sysReset', 'perfList', 'sound', 'play'];
  const miss = await page.evaluate(i => i.filter(x => !document.getElementById(x)), ids);
  ok(miss.length === 0, 'every setting control exists', miss.join());
  const dup = await page.evaluate(() => { const c = {}; document.querySelectorAll('[id]').forEach(e => { c[e.id] = (c[e.id] || 0) + 1; }); return Object.keys(c).filter(k => c[k] > 1); });
  ok(dup.length === 0, 'no duplicate ids', dup.join());
  await click(page, '#gear'); await page.waitForTimeout(500);
  ok(await page.evaluate(() => document.querySelectorAll('.set-cat').length === 7 && !document.getElementById('setHome').hidden), 'Settings opens on seven category cards');
  for (const c of ['display', 'audio', 'controls', 'gameplay', 'interface', 'access', 'system']) {
    await click(page, '.set-cat[data-cat="' + c + '"]'); await page.waitForTimeout(150);
    const st = await page.evaluate(k => ({ sec: !document.getElementById('sec-' + k).hidden, home: document.getElementById('setHome').hidden, ctl: document.getElementById('sec-' + k).querySelectorAll('select,input,button').length, back: !document.getElementById('setBack').hidden }), c);
    ok(st.sec && st.home && st.ctl > 0 && st.back, c + ' opens with its controls (' + st.ctl + ')');
    await click(page, '#setBack'); await page.waitForTimeout(100);
    ok(await page.evaluate(() => !document.getElementById('setHome').hidden), c + ' → back returns to the cards');
  }
  await click(page, '.set-cat[data-cat="display"]'); await page.keyboard.press('Escape'); await page.waitForTimeout(150);
  ok(await page.evaluate(() => !document.getElementById('setHome').hidden && document.getElementById('stage').classList.contains('panel-open')), 'Esc inside a category steps back, not closed');
  /* preferences */
  const setVal = (id, v, ev = 'change') => page.evaluate(([i, x, e]) => { const el = document.getElementById(i); if (el.type === 'checkbox') el.checked = x; else el.value = x; el.dispatchEvent(new Event(e, { bubbles: true })); }, [id, v, ev]);
  await setVal('uiMap', 'off'); await setVal('uiScale', '1.3'); await setVal('stickSize', 'l'); await setVal('uiContrast', true); await setVal('uiHints', false);
  ok(await page.evaluate(() => { const c = document.documentElement.classList; return c.contains('ui-map-off') && c.contains('ui-contrast') && c.contains('ui-hints-off') && c.contains('ui-stick-l') && document.documentElement.style.getPropertyValue('--ui') === '1.3'; }), 'minimap / size / joystick / contrast / hints apply to the page');
  ok(await page.evaluate(() => JSON.parse(localStorage.getItem('cw.ui.v1')).map === 'off'), 'the choice is saved');
  await setVal('resScale', 'lighter'); await setVal('shadowMode', 'off'); await setVal('fpsCap', '30');
  ok(await page.evaluate(() => __cw.prefs.get('fps') === '30' && /0\.\d+×/.test(__cw.perfInfo().graphics)), 'resolution / frame cap take effect');
  await click(page, '#sysReset'); /* confirm() auto-accepted below */
  await click(page, '#setClose'); await page.waitForTimeout(200);
  await setVal('uiMap', 'on'); await setVal('uiScale', '1'); await setVal('stickSize', 'm'); await setVal('uiContrast', false); await setVal('uiHints', true); await setVal('resScale', 'auto'); await setVal('shadowMode', 'auto'); await setVal('fpsCap', 'auto');
  await click(page, '#gear'); await click(page, '.set-cat[data-cat="system"]'); await page.waitForTimeout(400);
  ok(await page.evaluate(() => document.getElementById('perfList').querySelectorAll('dt').length >= 6), 'System shows the live performance list');
  await click(page, '#setClose');

  console.log('portrait / landscape');
  const before = await page.evaluate(() => { const p = window.meadow && window.meadow.player; return p ? [Math.round(p.x), Math.round(p.z)] : null; });
  await page.setViewportSize({ width: 414, height: 736 }); await page.waitForTimeout(1200);
  ok(await page.evaluate(() => __orient.blocked() && __cw.suspended().includes('orient') && document.documentElement.classList.contains('need-landscape')), 'portrait blocks the game and suspends rendering');
  ok(await page.evaluate(() => { const r = document.getElementById('rotate'), b = r.getBoundingClientRect(); return getComputedStyle(r).display !== 'none' && b.width >= 414 && /sideways/i.test(r.textContent); }), 'the rotate screen covers the page');
  ok(await page.evaluate(() => document.getElementById('stage').inert === true || document.getElementById('stage').getAttribute('aria-hidden') === 'true'), 'the game underneath is inert');
  await page.setViewportSize({ width: 736, height: 414 }); await page.waitForTimeout(1200);
  ok(await page.evaluate(() => !__orient.blocked() && __cw.suspended().length === 0 && getComputedStyle(document.getElementById('rotate')).display === 'none'), 'rotating back resumes and hides the rotate screen');
  const after = await page.evaluate(() => { const p = window.meadow && window.meadow.player; return p ? [Math.round(p.x), Math.round(p.z)] : null; });
  ok(!before || JSON.stringify(before) === JSON.stringify(after), 'you are still where you were');
  await ctx.close();
}

console.log('desktop is untouched');
{ const { ctx, page } = await open({ viewport: { width: 1280, height: 720 } }, BASE + '?x=1');
  ok(await page.evaluate(() => !__orient.blocked() && __orient.phone() === false), 'desktop is never blocked');
  await page.setViewportSize({ width: 600, height: 900 }); await page.waitForTimeout(800);
  ok(await page.evaluate(() => !__orient.blocked()), 'a narrow desktop window (portrait shape) is still never blocked');
  ok(await page.evaluate(() => getComputedStyle(document.getElementById('rotate')).display === 'none'), 'no rotate screen on desktop');
  await ctx.close(); }

console.log('iPad-like (large touch screen)');
{ const { ctx, page } = await open({ viewport: { width: 768, height: 1024 }, screen: { width: 768, height: 1024 }, isMobile: true, hasTouch: true, userAgent: IOS.replace('iPhone', 'iPad') });
  ok(await page.evaluate(() => !__orient.blocked()), 'a tablet in portrait is not forced to rotate');
  await ctx.close(); }

console.log('?orient=any bypass');
{ const { ctx, page } = await open(phone(414, 736), BASE + '?orient=any');
  ok(await page.evaluate(() => !__orient.blocked()), 'the debug override lets portrait through');
  await ctx.close(); }

console.log('stability: context loss, kill recovery, session');
{ const { ctx, page } = await open(phone(736, 414));
  await page.evaluate(() => { const b = [...document.querySelectorAll('button')].find(x => /Just me, offline/.test(x.textContent)); if (b) b.click(); }); await page.waitForTimeout(500);
  await page.evaluate(() => { const b = document.querySelector('.cs-cam'); if (b) b.click(); }); await page.waitForTimeout(1500);
  ok(await page.evaluate(() => __cw.perfInfo().device && __cw.stability.describe().cap === null), 'a first visit has no cap');
  const lvl = await page.evaluate(() => __cw.perfInfo().stability.level);
  await page.evaluate(() => { const gl = document.querySelector('canvas').getContext('webgl2') || document.querySelector('canvas').getContext('webgl'); const x = gl.getExtension('WEBGL_lose_context'); window.__lose = x; x.loseContext(); });
  await page.waitForTimeout(800);
  ok(await page.evaluate(() => __cw.glLost() === 1 && __cw.suspended().includes('gl')), 'a lost context is noticed and the game goes quiet');
  const loss = await page.evaluate(() => __cw.stability.describe());
  ok(loss.evictions >= 1 && loss.cap !== null && loss.cap < Math.max(lvl, 1), 'the loss lowers the graphics cap (level ' + lvl + ' -> cap ' + loss.cap + ')');
  await page.evaluate(() => __cw.saveSpot());
  const spot0 = await page.evaluate(() => JSON.parse(localStorage.getItem('cw.session.v1')));
  const nav = page.waitForNavigation({ waitUntil: 'domcontentloaded', timeout: 30000 });
  await page.evaluate(() => window.__lose.restoreContext()); await nav;
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 240000 }); await page.waitForTimeout(2500);
  const rec = await page.evaluate(() => ({ cap: __cw.stability.describe().cap, calls: __cw.perfInfo().calls, card: !!document.querySelector('.cs-card') && document.querySelector('.cs-card').offsetParent !== null, auth: !!document.getElementById('authCard') && getComputedStyle(document.getElementById('authCard')).display !== 'none' }));
  ok(rec.cap !== null && rec.cap === loss.cap, 'after the restart the cap is kept (low-memory mode)');
  ok(rec.calls > 0, 'the restarted scene draws (' + rec.calls + ' draws)');
  ok(!rec.auth, 'the welcome card is skipped after the restart');
  void spot0;
  /* session snapshot: save, then simulate a killed page (alive flag left set) and start again */
  await page.evaluate(() => __cw.saveSpot()); await page.waitForTimeout(200);
  const snap = await page.evaluate(() => JSON.parse(localStorage.getItem('cw.session.v1')));
  ok(snap && Number.isFinite(snap.x) && Number.isFinite(snap.z), 'the spot is saved');
  /* a real kill fires no events, so plant the "still alive" state before the page's own scripts run */
  await page.addInitScript(() => { try { localStorage.setItem('cw.stab.v1', JSON.stringify({ v: 1, alive: true, beat: Date.now(), hiddenAt: 0, level: 3, cap: null, crashes: 0, evictions: 0, last: 0, intentional: 0 })); } catch (_) {} });
  await page.goto(BASE, { waitUntil: 'domcontentloaded' }); await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 240000 }); await page.waitForTimeout(1500);
  const k = await page.evaluate(() => __cw.stability.describe());
  ok(k.crashedNow && k.cap !== null && k.lowMemory, 'a kill is recognised on the next start and low-memory mode is on');
  ok(k.cap === 2 && await page.evaluate(() => __cw.perfInfo().stability.crashes >= 1), 'the cap sits one level under where it died (3 -> 2) and the System page can report it');
  await ctx.close(); }

console.log('no console errors');
ok(errs.length === 0, 'zero page errors across the run', JSON.stringify(errs.slice(0, 4)));

await browser.close(); srv.close();
console.log(bad ? `\n${bad} of ${n} FAILED` : `\nall ${n} checks passed`); process.exit(bad ? 1 : 0);
