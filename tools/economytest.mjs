#!/usr/bin/env node
/* economytest.mjs — Gameplay Phase 3 in the REAL game (headless Chromium): the bag chip, a mall shop prompt and purchase, eating from the bag, selling fish at the
   market, hotel/coffee hotspots opening the shop, resident shop topics, gifts, the journal paying into the wallet, and zero console errors.
   Usage: node tools/economytest.mjs [--shots=<dir>]      exit code 1 on any failure      (PLAYWRIGHT_PATH=<global node_modules>/ if playwright is not in tools/) */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';
import { mallShopSites } from '../public/shopsites.js';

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
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.bin': 'application/octet-stream' };
const srv = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const f = path.join(ROOT, path.normalize(p)); if (!f.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end('nf'); } res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(d); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const URL0 = `http://127.0.0.1:${srv.address().port}/`;
const pw = await loadPlaywright();
const browser = await pw.chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio'] });
const ctx = await browser.newContext({ viewport: { width: 420, height: 760 }, deviceScaleFactor: 1 });
await ctx.route(u => !u.href.startsWith(URL0), r => r.abort());
ctx.setDefaultTimeout(300000);
const errors = []; const page = await ctx.newPage();
page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::ERR/.test(m.text())) errors.push(m.text()); });
page.on('pageerror', e => errors.push('pageerror: ' + e.message));
const M = (fn, arg) => page.evaluate(fn, arg);
const waitFor = (fn, arg, timeout = 120000) => page.waitForFunction(fn, arg, { timeout });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const shot = async name => { if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await page.screenshot({ path: path.join(SHOTS, name + '.png') }); } };

try {
  await page.goto(URL0 + '?local=1', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  await page.waitForSelector('.acct-sheet.welcome .acct-btn.ghost', { state: 'attached' });
  await M(() => document.querySelector('.acct-btn.ghost').click());
  await M(() => { const c = document.getElementById('charSelect'); if (c) c.hidden = true; window.meadow.avatar.setCharacter('penguin'); window.meadow.pause(true); });
  await waitFor(() => window.meadow.npcs.ready);
  await M(() => { window.__ev = []; ['buy', 'sell'].forEach(k => window.__inventory.on(k, e => window.__ev.push([k, e.id, e.cost || e.gain]))); });     // coins can pay in while we teleport about, so trades are checked by their own events
  const lastEv = () => M(() => window.__ev[window.__ev.length - 1] || null);

  console.log('wiring');
  ok(await M(() => !!window.__inventory && !!window.__shops && !!window.__interact.services.money && !!window.__interact.services.inventory && !!window.__interact.services.shops), 'inventory, money and shops services are registered');
  ok(await M(() => !!document.querySelector('.sh-chip') && !document.querySelector('.sh-chip').hidden && /K\d/.test(document.querySelector('.sh-chip').getAttribute('aria-label') || '')), 'the bag icon announces your kwacha');
  ok(await M(() => window.__interact.count() >= 28 && window.__interact.groups().includes('shops')), 'mall shops and the market are registered interactables (' + await M(() => window.__interact.count()) + ')');
  const startK = await M(() => window.__inventory.money.balance());
  await M(() => window.__quests.bump('wave')); const afterErrand = await M(() => window.__inventory.money.balance());
  ok(afterErrand === startK + 15, 'a journal errand pays into the new wallet (K' + startK + ' -> K' + afterErrand + ')');
  ok(await M(() => document.getElementById('moneyAmt').textContent.replace(/,/g, '') === 'K' + window.__inventory.money.balance() && document.querySelector('.sh-chip').getAttribute('aria-label').replace(/,/g, '').includes('K' + window.__inventory.money.balance())), 'the clock-card money and the bag icon agree on the balance');
  await M(() => window.__inventory.money.add(200, 'test'));

  console.log('a mall shop');
  const sites = mallShopSites(), shoprite = sites.find(s => s.name === 'Shoprite');
  await M(s => window.meadow.teleport(s.pos.x, s.pos.z, s.pos.y), shoprite);
  await waitFor(id => { const t = window.__interact.target; return t && t.id === id; }, 'shop:' + shoprite.id).catch(async () => { console.log('   target is', JSON.stringify(await M(() => window.__interact.target)), 'nearby', JSON.stringify(await M(() => window.__interact.nearby()))); });
  ok(await M(id => { const t = window.__interact.target; return !!t && t.id === id; }, 'shop:' + shoprite.id), 'standing in Shoprite, the prompt offers its shop');
  ok(await M(() => /Shoprite/.test(document.querySelector('.ix').textContent) && /Shop/.test(document.querySelector('.ix').textContent)), 'the prompt says Shoprite · Shop');
  await M(() => document.querySelector('.ix-btn').click());
  await waitFor(() => !document.querySelector('.sh-panel').hidden);
  ok(await M(() => /Shoprite/.test(document.querySelector('.sh-panel h2').textContent) && document.querySelectorAll('.sh-row').length === 6), 'the shop panel opens with its 6 products');
  await shot('shop-shoprite');
  const k0 = await M(() => window.__inventory.money.balance());
  await M(() => [...document.querySelectorAll('.sh-row')].find(r => /Fresh bread/.test(r.textContent)).querySelector('.sh-btn').click());
  ok(await M(() => window.__inventory.bag.count('bread') === 1) && JSON.stringify(await lastEv()) === '["buy","bread",12]', 'buying bread costs K12 and puts it in the bag');
  await M(() => window.__inventory.money.spend(window.__inventory.money.balance() - 5));
  await M(() => [...document.querySelectorAll('.sh-row')].find(r => /Box of chocolates/.test(r.textContent)).querySelector('.sh-btn').click());
  ok(await M(() => window.__inventory.bag.count('chocolate') === 0 && window.__inventory.money.balance() < 25), 'with K5 you cannot buy K25 chocolates (nothing taken)');
  ok(await M(() => [...document.querySelectorAll('.sh-row .sh-btn')].some(b => b.disabled)), 'unaffordable items are greyed out');
  await M(() => window.__shops.close()); ok(await M(() => document.querySelector('.sh-panel').hidden), 'closing the shop hides the panel');
  await M(() => window.__inventory.money.add(300, 'test'));

  console.log('the bag');
  await page.keyboard.press('Tab'); await waitFor(() => !document.querySelector('.sh-panel').hidden);
  ok(await M(() => /Your bag/.test(document.querySelector('.sh-panel h2').textContent) && /Fresh bread/.test(document.querySelector('.sh-panel').textContent)), 'Tab opens the bag and lists the bread');
  await shot('bag');
  await M(() => [...document.querySelectorAll('.sh-row')].find(r => /Fresh bread/.test(r.textContent)).querySelector('.sh-btn').click());
  ok(await M(() => window.__inventory.bag.count('bread') === 0 && document.querySelector('.sh-panel').hidden), 'Eat uses the bread up and closes the bag');
  ok(await M(() => window.__actions.current === 20), 'the avatar plays the eat pose');
  await M(() => window.__actions.stop());
  await page.keyboard.press('Tab'); await page.keyboard.press('Escape'); ok(await M(() => document.querySelector('.sh-panel').hidden), 'Escape closes the bag');

  console.log('fishing and the market');
  await M(() => { window.__shops.caught(1); window.__shops.caught(3); window.__shops.caught(6); });
  ok(await M(() => window.__inventory.bag.count('bream') === 1 && window.__inventory.bag.count('tigerfish') === 1), 'caught fish go into the bag (a "nothing" catch adds nothing)');
  const mk = await M(() => { const s = window.__interact.get('shop:market'); return s ? s.pos : null; });
  ok(!!mk, 'the Mini Town market is registered');
  await M(p => window.meadow.teleport(p.x, p.z), mk);
  await waitFor(() => { const t = window.__interact.target; return t && t.id === 'shop:market'; }).catch(() => {});
  ok(await M(() => { const t = window.__interact.target; return !!t && t.id === 'shop:market'; }), 'standing at the market stalls, the prompt offers the market');
  await M(() => window.__interact.run('shop:market')); await waitFor(() => !document.querySelector('.sh-panel').hidden);
  ok(await M(() => /Sell/.test(document.querySelector('.sh-panel').textContent) && /Bangweulu bream/.test(document.querySelector('.sh-panel').textContent) && !/Bread/.test([...document.querySelectorAll('.sh-panel h3 + .sh-row')].map(r => r.textContent).join(''))), 'the market lists your fish under Sell');
  await shot('market');
  const k1 = await M(() => window.__inventory.money.balance());
  await M(() => [...document.querySelectorAll('.sh-row')].find(r => /Bangweulu bream/.test(r.textContent) && /Sell 1/.test(r.textContent)).querySelector('.sh-btn').click());
  ok(await M(() => window.__inventory.bag.count('bream') === 0) && JSON.stringify(await lastEv()) === '["sell","bream",18]', 'selling the bream pays K18');
  await M(() => window.__shops.close());

  console.log('hotel and coffee hotspots');
  const spotKinds = await M(() => window.__actions.spots().map(s => s.kind));
  ok(['shop', 'coffee'].every(k => spotKinds.includes(k)), 'hotel gift shop and coffee hotspots exist (' + [...new Set(spotKinds)].join(', ') + ')');
  const sp = await M(() => { const s = window.__actions.spots().find(x => x.kind === 'coffee'); return { x: s.x, z: s.z, y: s.y }; });
  await M(s => window.meadow.teleport(s.x, s.z), sp);
  await waitFor(() => { const t = window.__interact.target; return t && /coffee/i.test(t.name); }).catch(() => {});
  const kc = await M(() => window.__inventory.money.balance());
  ok(await M(() => window.__shops.useSpot(window.__actions.spots().find(x => x.kind === 'coffee'))) && await M(() => !document.querySelector('.sh-panel').hidden), 'the coffee hotspot opens the Daily Cup menu instead of a free drink');
  await M(() => [...document.querySelectorAll('.sh-row')].find(r => /^.*Coffee/.test(r.textContent)).querySelector('.sh-btn').click());
  const after = await M(() => ({ k: window.__inventory.money.balance(), cur: window.__actions.current, bag: window.__inventory.bag.list().map(e => e.id + e.n), panel: !document.querySelector('.sh-panel').hidden }));
  ok(JSON.stringify(await lastEv()) === '["buy","coffee",18]' && after.cur === 19, 'ordering a coffee costs K18 and plays the drink pose right away', JSON.stringify(after) + ' kc=' + kc);
  await M(() => window.__actions.stop());
  ok(await M(() => { const d = window.__actions.spots().filter(x => x.kind === 'dine' || x.kind === 'bar'); return d.length === 0 || window.__shops.useSpot(d[0]); }), 'restaurant / bar hotspots open their menus too');
  await M(() => window.__shops.close());

  console.log('residents');
  ok(await M(() => { const t = window.__dialogue.topics.list().map(x => x.id); return ['buy:bar:munkoyo', 'buy:restaurant:nshima_chicken', 'buy:gardener:flowers', 'buy:giftshop:cap', 'sellfish', 'gift'].every(i => t.includes(i)); }), 'shop, sell-fish and gift topics are registered with the dialogue');
  const job = await M(() => { const a = window.meadow.npcs.agents.find(x => x.job && x.job.title === 'Bartender'); return a ? a.name : null; });
  ok(!!job, 'a Bartender resident exists (' + job + ')');
  if (job) {
    await M(nm => window.meadow.npcs.tp(nm), job);
    await waitFor(nm => { const a = window.meadow.npcs.find(nm); return a && a.mesh && a.mesh.visible; }, job);
    await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2.2, a.z, a.y); window.meadow.look(Math.atan2(-2.2, 0), 0); }, job);
    await M(nm => window.__talk.open(window.meadow.npcs.find(nm)), job); await waitFor(() => !document.querySelector('.talk').hidden);
    ok(await M(() => [...document.querySelectorAll('.talk-chip')].some(c => /Shop/.test(c.textContent))), 'the bartender conversation has a Shop… choice');
    await M(() => [...document.querySelectorAll('.talk-chip')].find(c => /Shop/.test(c.textContent)).click());
    await waitFor(() => [...document.querySelectorAll('.talk-chip')].some(c => /Munkoyo/.test(c.textContent)));
    const km = await M(() => window.__inventory.money.balance());
    await M(() => [...document.querySelectorAll('.talk-chip')].find(c => /Munkoyo/.test(c.textContent)).click());
    await waitFor(() => window.__inventory.bag.count('munkoyo') === 1);
    ok(JSON.stringify(await lastEv()) === '["buy","munkoyo",10]', 'buying a munkoyo from the bartender: K10 paid, one in the bag');
    await M(() => window.__talk.close());
  }
  await M(() => window.__inventory.bag.add('flowers', 1));
  const gv = await M(() => window.__shops.giveGift({ rel: { f: {} }, day: 20261202 }));
  ok(gv && gv.gain >= 1 && gv.flag && gv.flag.giftDay === 20261202, 'giving a gift pays affinity and sets the daily flag (+' + (gv && gv.gain) + ')');
  ok((await M(() => window.__shops.giveGift({ rel: { f: { giftDay: 20261202 } }, day: 20261202 }))).gain === undefined, 'a second gift the same day is politely declined');
  await M(() => window.__inventory.bag.list().forEach(e => window.__inventory.bag.remove(e.id, e.n)));
  ok(/gift enough/.test((await M(() => window.__shops.giveGift({ rel: { f: {} }, day: 1 }))).say), 'with an empty bag the resident is kind about it');

  console.log('gates');
  ok(await M(() => window.__interact.checkGates({ meta: { price: 10 ** 7 } })) !== true && await M(() => window.__interact.checkGates({ meta: { requires: 'ring' } })) !== true, 'I.gate refuses a price you cannot pay and an item you lack');
  ok(await M(() => window.__interact.checkGates({ npc: {} })) === true && await M(() => window.__interact.checkGates({ meta: { price: 1 } })) === true, 'contexts without meta (dialogue) pass, and a K1 action is fine');

  console.log('persistence');
  await M(() => { window.__inventory.money.add(123, 'test'); window.__inventory.bag.add('mango', 2); });
  await page.reload({ waitUntil: 'domcontentloaded' }); await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  ok(await M(() => window.__inventory.bag.count('mango') === 2 && window.__inventory.money.balance() >= 123), 'after a reload the wallet and bag are still there');

  ok(errors.length === 0, 'zero console errors', errors.slice(0, 3).join(' | '));
} catch (e) { bad++; console.log('  FAIL test crashed:', e.message.split('\n')[0]); }
await browser.close(); srv.close();
console.log(`\n${n - bad} passed, ${bad} failed`); process.exit(bad ? 1 : 0);
