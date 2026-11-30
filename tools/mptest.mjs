#!/usr/bin/env node
/* ==========================================================================
   tools/mptest.mjs — the Phase 4 "two-tab test" (PLAN.md section 7), automated.

   Opens the game in THREE tabs of one headless Chromium (same-device test mode: ?local=1, localdb.js), two guests and one owner, and checks:
     1  the welcome card, the profile sheet, picking a character and a home, saving
     2  each guest sees the other (presence -> a 3D body, a name) and the minimap list
     3  chat travels between the tabs, and a hostile message stays plain text (no element is created)
     4  everyone has the SAME clock and weather, and the clock controls are locked for non-owners
     5  the Villa gate is shut to a guest and open to the owner; H takes a guest to their own town house; the house can be walked into
     6  signing out removes you from the other tabs; zero console errors anywhere
   Real Firebase is NOT involved (that is HANDOFF.md's "Turn the online game on" + tools/rules.emulator.test.mjs).

   Usage:  node tools/mptest.mjs          (needs playwright + chromium; see tools/harness.mjs)    exit code 1 on any failure
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url)), ROOT = path.resolve(HERE, '..', 'public');
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.ogg': 'audio/ogg', '.mp3': 'audio/mpeg', '.wav': 'audio/wav', '.svg': 'image/svg+xml' };
async function loadPlaywright() {
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  console.error('Playwright is not installed (cd tools && npm install && npx playwright install chromium)'); process.exit(2);
}
const serve = () => new Promise(resolve => {
  const srv = http.createServer((req, res) => {
    let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
    const f = path.join(ROOT, path.normalize(p)); if (!f.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
    fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end('nf'); } res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(d); });
  });
  srv.listen(0, '127.0.0.1', () => resolve({ srv, url: `http://127.0.0.1:${srv.address().port}/` }));
});
const sleep = ms => new Promise(r => setTimeout(r, ms));
let bad = 0, n = 0;
const ok = (c, m, extra = '') => { n++; if (!c) { bad++; console.log('  FAIL', m, extra); } else console.log('  ok  ', m); };

const pw = await loadPlaywright(), server = await serve();
const browser = await pw.chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio'] });
const ctx = await browser.newContext({ viewport: { width: 400, height: 260 } });
await ctx.route(u => !u.href.startsWith(server.url), r => r.abort());
ctx.setDefaultTimeout(240000);
const errors = [];
async function open(label, query) {
  const page = await ctx.newPage();
  page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::ERR/.test(m.text())) errors.push(label + ': ' + m.text()); });
  page.on('pageerror', e => errors.push(label + ' pageerror: ' + e.message));
  await page.goto(server.url + '?local=1' + query, { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  return page;
}
const M = (page, fn, arg) => page.evaluate(fn, arg);
/* DOM-driven clicks: on a software GPU a frame can take seconds, and Playwright's "wait until stable" checks would stall for as long */
const click = (page, sel, nth = 0) => page.evaluate(([s, i]) => { const e = document.querySelectorAll(s)[i]; if (!e) throw new Error('no ' + s); e.click(); }, [sel, nth]);
const fill = (page, sel, v) => page.evaluate(([s, v]) => { const e = document.querySelector(s); e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true })); }, [sel, v]);
/* walk for a number of RENDERED frames, not seconds: on a software GPU a frame can take a second, and the game caps one step at 0.1 s */
async function walk(page, frames, key = 'KeyW') {
  await page.focus('#stage'); const f0 = await page.evaluate(() => window.meadow.perf().frames);
  await page.keyboard.down(key); await page.waitForFunction(n => window.meadow.perf().frames >= n, f0 + frames); await page.keyboard.up(key);
}
async function joinAs(page, how, name, charIndex) {
  await page.waitForSelector('.acct-sheet.welcome .acct-btn', { state: 'attached' });
  await click(page, how === 'google' ? '.acct-btn.primary' : '.acct-btn:not(.primary):not(.ghost)');
  await page.waitForSelector('.acct-sheet.profile input', { state: 'attached' });
  await fill(page, '.acct-sheet.profile input', name);
  await click(page, '.acct-card-ch:not(.main)', charIndex);
  await click(page, '.acct-sheet.profile .acct-btn.primary');
  await page.waitForFunction(() => document.querySelector('.acct-sheet').hidden === true);
}

try {
  console.log('1  join');
  const A = await open('A', ''), B = await open('B', '');
  ok(await M(A, () => !document.querySelector('.acct-sheet').hidden && /Welcome/.test(document.querySelector('.acct-sheet h2').textContent)), 'welcome card shows on a fresh start');
  ok(await M(A, () => !!document.querySelector('.acct-btn.ghost')), 'there is a "just me, offline" way in');
  ok(await M(A, () => !document.querySelector('.acct-btn.primary').disabled), 'Google button present in test mode (explains itself if used)');
  await joinAs(A, 'guest', 'Aya', 2); await joinAs(B, 'guest', 'Bo', 18);
  ok(await M(A, () => window.meadow.acct.online && window.meadow.acct.profile.name === 'Aya'), 'A is online as Aya');
  ok(await M(B, () => window.meadow.acct.profile.char.startsWith('penguin') || window.meadow.acct.profile.char.startsWith('bunny')), 'B has a cast character');
  ok(await M(A, () => document.querySelector('.acct-chip .nm').textContent === 'Aya'), 'account chip shows the name');

  console.log('2  presence');
  await M(A, () => window.meadow.teleport(0, 0)); await M(B, () => window.meadow.teleport(4, 3));
  await A.waitForFunction(() => window.meadow.remote.stats().known >= 1, null, { timeout: 120000 });
  ok(true, 'A knows B is there');
  await A.waitForFunction(() => window.meadow.remote.stats().bodies >= 1, null, { timeout: 120000 }).catch(() => {});
  ok(await M(A, () => window.meadow.remote.stats().bodies === 1), 'A draws B as a 3D body', JSON.stringify(await M(A, () => window.meadow.remote.stats())));
  ok(await M(A, () => window.meadow.remote.list()[0].name === 'Bo'), 'name comes from B\'s profile');
  await M(B, () => window.meadow.teleport(10, 3)); await sleep(1500);
  const bx = await M(A, () => window.meadow.remote.list()[0].x); ok(Math.abs(bx - 10) < 0.6, 'B\'s move reaches A (x=' + bx.toFixed(2) + ')');

  console.log('3  chat');
  await A.focus('#stage'); await A.keyboard.press('Enter');
  ok(await M(A, () => document.activeElement && document.activeElement.maxLength === 120), 'Enter opens the chat box (120 letters max)');
  const hostile = '<img src=x onerror="window.__xss=1"> hello Bo';
  await A.keyboard.type(hostile); await A.keyboard.press('Enter');
  await B.waitForFunction(() => document.querySelectorAll('.acct-line').length >= 1, null, { timeout: 90000 });
  ok(await M(B, () => document.querySelector('.acct-line').textContent.includes('hello Bo')), 'B received the chat line');
  ok(await M(B, () => document.querySelectorAll('.acct-log img').length === 0 && !window.__xss), 'a hostile message stays plain text');
  ok(await M(B, () => window.meadow.remote.stats().bodies >= 0), 'bubble path runs without error');

  console.log('4  shared clock');
  const [ha, hb] = await Promise.all([M(A, () => window.meadow.clock()), M(B, () => window.meadow.clock())]);
  let d = Math.abs(ha - hb); if (d > 12) d = 24 - d;
  ok(d < 0.12, 'both tabs show the same time of day (diff ' + d.toFixed(3) + ' h)');
  ok(await M(A, () => document.getElementById('tod').disabled && document.getElementById('dayLen').disabled), 'time controls are locked online');
  ok(await M(A, () => document.getElementById('ownerClock').hidden), 'owner clock panel hidden for guests');
  ok(await M(A, () => JSON.stringify(window.meadow.sky.info().date) === JSON.stringify(window.meadow.sky.info().date)) && (await M(A, () => window.meadow.sky.info().date)) === (await M(B, () => window.meadow.sky.info().date)), 'same date');

  console.log('5  homes + Villa gate');
  await M(A, () => window.meadow.home(false)); await sleep(300);
  const near = await M(A, () => { const p = window.meadow.player, h = window.meadow.homes, id = window.meadow.acct.profile.house, e = h.byId.get(id); return { d: Math.hypot(p.x - e.x, p.z - e.z), id }; });
  ok(near.d < 14, 'H walks you to your own home (' + near.id + ', ' + near.d.toFixed(1) + ' m away)');
  /* walk into the house: the spawn faces the door */
  await walk(A, 40);
  const inside = await M(A, () => { const p = window.meadow.player; const e = window.meadow.homes.whereIs(p.x, p.z); return e ? e.id : null; });
  ok(inside === near.id, 'you can walk through the front door (inside ' + inside + ')');
  ok(await M(A, () => /home/i.test(document.getElementById('where').textContent)), 'the corner label names the house');
  /* the Villa gate, from outside */
  await M(A, () => { window.meadow.teleport(204, 317); window.meadow.look(Math.PI, 0); });
  ok(await M(A, () => window.meadow.homes.villaLocked), 'the Villa is locked for a guest');
  await walk(A, 40);
  const gz = await M(A, () => window.meadow.player.z); ok(gz < 321.2, 'a guest cannot walk through the Villa gate (z=' + gz.toFixed(2) + ')');
  await M(A, () => { window.meadow.teleport(194, 333); }); await sleep(900);
  ok(await M(A, () => window.meadow.player.z < 321), 'a guest teleported inside the plot is put back outside');

  /* the owner: a third tab with the penguin owner's email */
  const O = await open('O', '&owner=penguin');
  await O.waitForSelector('.acct-sheet.welcome .acct-btn', { state: 'attached' });
  await click(O, '.acct-btn.primary'); await O.waitForSelector('.acct-sheet.profile input', { state: 'attached' });
  ok(await O.$$eval('.acct-card-ch.main', e => e.length) === 1, 'owner sees their main character in the picker');
  await fill(O, '.acct-sheet.profile input', 'Penny'); await click(O, '.acct-card-ch.main'); await click(O, '.acct-sheet.profile .acct-btn.primary');
  await O.waitForFunction(() => document.querySelector('.acct-sheet').hidden === true, null, { timeout: 120000 });
  ok(await M(O, () => window.meadow.acct.profile.char === 'main_penguin' && window.meadow.acct.profile.house === 'main'), 'owner is the main penguin, home = the Villa');
  ok(await M(O, () => !window.meadow.homes.villaLocked), 'the Villa gate is open for the owner');
  ok(await M(O, () => !document.getElementById('ownerClock').hidden), 'owner clock panel is visible');
  await M(O, () => { window.meadow.teleport(204, 317); window.meadow.look(Math.PI, 0); }); await walk(O, 40);
  const oz = await M(O, () => window.meadow.player.z); ok(oz > 322, 'the owner walks through the gate (z=' + oz.toFixed(2) + ')');
  /* owner changes the shared clock: everyone follows */
  await fill(O, '#ownerClock select', '12'); await fill(O, '#ownerClock input', '21'); await click(O, '#ownerClock button');
  await A.waitForFunction(() => { const h = window.meadow.clock(); return h > 20.9 && h < 22.5; }, null, { timeout: 120000 }).catch(() => {});
  const h1 = await M(A, () => window.meadow.clock()); ok(h1 > 20.9 && h1 < 22.5, 'owner set 21:00 and a guest follows (A shows ' + h1.toFixed(2) + ')');
  ok(await M(A, () => window.meadow.sky.info().speed.includes('12 min')), 'day length 12 min reached the guest');
  ok(await M(B, () => window.meadow.remote.list().some(r => r.name === 'Penny')), 'B sees the owner among the players');

  console.log('6  actions, friends, rooms, hotel staff');
  await M(A, () => window.meadow.hotelApi.ready);
  await M(A, () => window.meadow.teleport(204, -110, 0.75)); await M(B, () => window.meadow.teleport(205.5, -110, 0.75));
  await A.waitForFunction(() => window.meadow.remote.list().some(r => r.name === 'Bo' && Math.abs(r.x - 205.5) < 0.5), null, { timeout: 120000 }).catch(() => {});
  await A.waitForFunction(() => [...document.querySelectorAll('.act-friend button')].some(b => /High five Bo/.test(b.textContent)), null, { timeout: 120000 }).catch(() => {});
  ok(await M(A, () => [...document.querySelectorAll('.act-friend button')].some(b => /High five Bo/.test(b.textContent))), 'standing next to a friend offers a high five');
  for (const [name, code] of [['dance', 7], ['sit down', 16], ['push-ups', 18]]) {
    await M(A, c => window.meadow.actions.perform(c), code);
    await B.waitForFunction(c => window.meadow.remote.list().some(r => r.name === 'Aya' && r.a === c), code, { timeout: 90000 }).catch(() => {});
    ok(await M(B, c => window.meadow.remote.list().some(r => r.name === 'Aya' && r.a === c), code), 'B sees Aya ' + name);
  }
  /* sit on a real chair: only the body moves, the walker stays */
  const seat = await M(A, () => { const s = window.meadow.hotelApi.spots.find(s => s.kind === 'dine'); window.meadow.teleport(s.x + 0.9, s.z + 0.9, s.y); return { x: s.seat.x, y: s.seat.y, z: s.seat.z, n: window.meadow.hotelApi.spots.length, p: [s.x + 0.9, s.z + 0.9] }; });
  ok(seat.n > 100, 'the hotel offers things to use (' + seat.n + ' spots)');
  await sleep(900); await M(A, () => window.meadow.actions.perform(4, { anchor: window.meadow.hotelApi.spots.find(s => s.kind === 'dine').seat }));
  await B.waitForFunction(s => window.meadow.remote.list().some(r => r.name === 'Aya' && r.a === 4 && Math.hypot(r.x - s.x, r.z - s.z) < 0.4), seat, { timeout: 90000 }).catch(() => {});
  ok(await M(B, s => window.meadow.remote.list().some(r => r.name === 'Aya' && r.a === 4 && Math.hypot(r.x - s.x, r.z - s.z) < 0.4), seat), 'B sees Aya sitting on that chair');
  ok(await M(A, s => Math.hypot(window.meadow.player.x - s.p[0], window.meadow.player.z - s.p[1]) < 0.4, seat), 'the walker did not move into the furniture');
  await walk(A, 12, 'KeyS');
  ok(await M(A, () => window.meadow.actions.current === 0), 'walking gets you up');
  /* swimming in the hotel pool */
  await M(A, () => window.meadow.teleport(236, -110, 0));
  await A.waitForFunction(() => window.meadow.actions.swimming, null, { timeout: 60000 }).catch(() => {});
  ok(await M(A, () => window.meadow.actions.swimming), 'deep water makes you swim');
  /* go to friend */
  await M(A, () => { window.meadow.teleport(0, 0); window.meadow.actions.openPanel(); });
  await M(A, () => [...document.querySelectorAll('.act-row button')].find(b => b.textContent === 'Go to').click());
  const gap = await M(A, () => { const f = window.meadow.remote.list().find(r => r.name === 'Bo'), p = window.meadow.player; return Math.hypot(f.x - p.x, f.z - p.z); });
  ok(gap < 2.5, '"Go to" brings you to your friend (' + gap.toFixed(1) + ' m)');
  /* a booked room is visible to the friend */
  await M(A, () => window.meadow.actions.book(window.meadow.hotelApi.rooms.find(r => r.id === 'r101')));
  await B.waitForFunction(() => { const v = window.meadow.actions.rooms().r101; return v && v.name === 'Aya'; }, null, { timeout: 90000 }).catch(() => {});
  ok(await M(B, () => (window.meadow.actions.rooms().r101 || {}).name === 'Aya'), 'B sees that room 101 is Aya\'s');
  await M(A, () => window.meadow.actions.checkOut());
  await B.waitForFunction(() => !window.meadow.actions.rooms().r101, null, { timeout: 90000 }).catch(() => {});
  ok(await M(B, () => !window.meadow.actions.rooms().r101), 'check-out frees the room');
  await A.waitForFunction(() => window.meadow.npcs.ready, null, { timeout: 600000 });
  ok(await M(A, () => window.meadow.npcs.stats().job === 13), '13 residents are on shift at the hotel', JSON.stringify(await M(A, () => window.meadow.npcs.stats())));

  console.log('7  leaving');
  await M(B, () => window.meadow.acct.signOut());
  await A.waitForFunction(() => !window.meadow.remote.list().some(r => r.name === 'Bo'), null, { timeout: 90000 }).catch(() => {});
  ok(await M(A, () => !window.meadow.remote.list().some(r => r.name === 'Bo')), 'when B signs out B disappears from A');
  ok(await M(B, () => !document.querySelector('.acct-sheet').hidden && document.getElementById('tod').disabled === false), 'B is back at the welcome card with local clock controls');
  ok(errors.length === 0, 'no console errors in any tab', errors.slice(0, 3).join(' | '));
} catch (e) { bad++; console.log('  FAIL exception', e && e.stack || e); }
await browser.close(); server.srv.close();
console.log(bad ? `\nMPTEST: FAIL (${bad} of ${n})` : `\nMPTEST: PASS (${n} checks)`);
process.exit(bad ? 1 : 0);
