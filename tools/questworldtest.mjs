#!/usr/bin/env node
/* questworldtest.mjs — Gameplay Phase 4 in the REAL game (headless Chromium): landmarks and cave rooms fill the Atlas and pay, the summit needs real height,
   a resident offers a favour through Favour… and pays on hand-in, a hotel story runs through its steps, the Quests / Atlas tabs and the tracker draw, progress
   survives a reload, and there are zero console errors.
   Usage: node tools/questworldtest.mjs [--shots=<dir>]      exit code 1 on any failure      (PLAYWRIGHT_PATH=<global node_modules>/ if playwright is not in tools/) */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';
import { LAND, favourFor, ATLAS_TOTAL } from '../public/questdata.js';
import { SUMMIT } from '../public/wilds.js';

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
const go = (x, z, y) => M(a => window.meadow.teleport(a[0], a[1], a[2]), [x, z, y]);
/* teleport to a resident until their body is built and visible (indoor staff are hidden beyond 45 m or on another floor, so ask again if needed) */
async function seeNpc(name) {
  for (let i = 0; i < 6; i++) {
    await M(nm => window.meadow.npcs.tp(nm), name);
    const seen = await page.waitForFunction(nm => { const a = window.meadow.npcs.find(nm); return !!(a && a.mesh && a.mesh.visible); }, name, { timeout: 15000 }).then(() => true, () => false);
    if (seen) return true;
  }
  const d = await M(nm => { const a = window.meadow.npcs.find(nm), p = window.meadow.player; return a ? { state: a.state, job: a.job && a.job.title, x: +a.x.toFixed(1), y: +a.y.toFixed(1), z: +a.z.toFixed(1), mesh: !!a.mesh, vis: a.mesh && a.mesh.visible, px: +p.x.toFixed(1), py: +p.y.toFixed(1), pz: +p.z.toFixed(1) } : null; }, name);
  throw new Error('resident ' + name + ' never became visible ' + JSON.stringify(d));
}
/* stand next to a resident (by name), open the conversation sheet, choose Favour… -> Anything I can help with? and return what the log says afterwards */
async function askFavour(name) {
  await seeNpc(name);
  await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2.2, a.z, a.y); window.meadow.look(Math.atan2(-2.2, 0), 0); }, name);
  await M(nm => window.__talk.open(window.meadow.npcs.find(nm)), name); await waitFor(() => !document.querySelector('.talk').hidden);
  await waitFor(() => [...document.querySelectorAll('.talk-chip')].some(c => /Favour/.test(c.textContent)));
  await M(() => [...document.querySelectorAll('.talk-chip')].find(c => /Favour/.test(c.textContent)).click());
  await waitFor(() => [...document.querySelectorAll('.talk-chip')].some(c => /Anything I can help/.test(c.textContent)));
  await M(() => [...document.querySelectorAll('.talk-chip')].find(c => /Anything I can help/.test(c.textContent)).click());
  await sleep(400);
}
const slug = (name, id) => (String(name || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 32)) || ('npc-' + id);
const closeTalk = () => M(() => window.__talk.close());

try {
  await page.goto(URL0 + '?local=1', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  await page.waitForSelector('.acct-sheet.welcome .acct-btn.ghost', { state: 'attached' });
  await M(() => document.querySelector('.acct-btn.ghost').click());
  await M(() => { const c = document.getElementById('charSelect'); if (c) c.hidden = true; window.meadow.avatar.setCharacter('penguin'); window.meadow.pause(true); });
  await waitFor(() => window.meadow.npcs.ready);
  await M(() => { window.__inventory.money.spend(window.__inventory.money.balance()); window.__atl = []; window.__inventory.on('money', e => { if (/^(atlas|rank):/.test(e.why || '')) window.__atl.push([e.why, e.delta]); }); });   // coins pay in while we teleport about, so Atlas pay-outs are read from their own events

  console.log('wiring');
  ok(await M(() => !!window.__questlog && !!window.__questlog.log && typeof window.__quests.offerFor === 'function' && window.__interact.services.quests === window.__quests), 'quest world is created and registers services.quests.offerFor');
  ok(await M(() => window.__dialogue.topics.list().some(t => t.id === 'explore')), 'the "Anything worth seeing?" topic is registered');
  await M(() => window.__quests.open('quests')); ok(await M(() => !document.querySelector('.q-panel').hidden && [...document.querySelectorAll('.q-tab')].map(t => t.textContent.split(' ·')[0]).join() === 'Errands,Quests,Atlas'), 'the journal has Errands, Quests and Atlas tabs');
  ok(await M(() => /No quests yet/.test(document.querySelector('.q-panel').textContent)), 'the empty Quests tab explains how to get one');
  await M(() => window.__quests.close());
  ok(await M(() => document.querySelector('.qw-trk').hidden), 'the tracker is hidden with no quest');

  console.log('the Atlas: landmarks');
  const atl = id => M(i => window.__atl.filter(e => e[0] === 'atlas:' + i).map(e => e[1]), id);
  await go(LAND.city.x, LAND.city.z); await waitFor(() => window.__questlog.found('city'));
  ok(JSON.stringify(await atl('city')) === '[' + LAND.city.k + ']', 'walking into KOPALA city centre discovers it and pays K' + LAND.city.k + ' once');
  ok(await M(() => { const a = window.__questlog.atlas(); return a.total === 34 && a.land === window.__questlog.log.foundIds().filter(i => !i.startsWith('cave:') && !i.startsWith('bonus:')).length; }), 'the Atlas counts places, not bonus markers');
  await go(LAND.tower.x, LAND.tower.z + 2); await sleep(1200); await go(LAND.city.x, LAND.city.z); await sleep(1200); await go(LAND.tower.x, LAND.tower.z + 2); await sleep(1200);
  ok(await M(() => window.__questlog.found('tower')) && JSON.stringify(await atl('tower')) === '[' + LAND.tower.k + ']' && JSON.stringify(await atl('city')) === '[' + LAND.city.k + ']', 'FIN TOWER pays once; walking back into a place pays nothing again');
  await go(SUMMIT.x + 60, SUMMIT.z + 60); await sleep(1500);
  ok(!(await M(() => window.__questlog.found('summit'))), 'a point 85 m from the summit on the mountainside does not count');
  await go(SUMMIT.x, SUMMIT.z); await waitFor(() => window.__questlog.found('summit')).catch(() => {});
  ok(await M(() => window.__questlog.found('summit')) && await M(() => window.__inventory.bag.count('summit_pin')) === 1 && JSON.stringify(await atl('summit')) === '[120]', 'standing on the summit counts, pays K120 and gives the Summit pin');
  ok(await M(() => window.__questlog.log.state().ranks >= 1) && (await M(() => window.__atl.map(e => e[0]))).some(w => /^rank:Wanderer/.test(w)), 'reaching 4 Atlas entries raises the Explorer rank to Wanderer and pays it');

  console.log('the Atlas: the caves');
  await go(LAND.cave1.x, LAND.cave1.z); await sleep(600);                                      // enter from the mountain, as a player would (entering from the hotel lets hotel staff pick up the cave floor as their ground)
  await M(() => window.meadow.caves.enter(0)); await waitFor(() => window.meadow.caves.active);
  await waitFor(() => window.__questlog.found('cave:crystal:0')).catch(() => {});
  ok(await M(() => window.__questlog.found('cave:crystal:0')), 'entering the first cave room discovers it');
  ok(JSON.stringify(await atl('cave:crystal:0')) === '[12]', 'the cave room pays K12 once');
  await M(() => window.meadow.caves.leave()); await waitFor(() => !window.meadow.caves.active);
  ok(await M(() => window.__questlog.atlas().cave) === 1, 'the Atlas counts 1 cave room (' + await M(() => JSON.stringify(window.__questlog.atlas())) + ' of ' + ATLAS_TOTAL + ')');
  await M(() => window.__quests.open('atlas'));
  ok(await M(() => { const t = document.querySelector('.q-panel').textContent; return /✓ KOPALA city centre/.test(t) && /\? \?\?\?/.test(t) && /✓ .*THE CRYSTAL THROAT|✓ .*Crystal Throat/i.test(t) || /Webbed Gate/.test(t); }), 'the Atlas tab shows found places with lore and hides the rest as ???');
  await shot('atlas'); await M(() => window.__quests.close());

  console.log('a favour from a resident');
  const cand = await M(() => window.meadow.npcs.agents.filter(a => !a.job).map(a => ({ id: a.id, name: a.name }))).then(l => l.map(a => ({ id: slug(a.name, a.id), name: a.name })));
  const pick = cand.find(a => { const f = favourFor(a, 0); return f && f.steps[0].t === 'have' && f.steps[0].item; });
  ok(!!pick, 'a resident whose first favour is "bring me <item>" exists (' + (pick && pick.name) + ')');
  const fv = favourFor(pick, 0), item = fv.steps[0].item;
  await M(a => window.__dialogue.rels.note(a.id, { p: 12 }), pick);
  await askFavour(pick.name);
  ok(await M(id => !!window.__questlog.log.rec('fav:' + id + ':0'), pick.id), 'asking "Anything I can help with?" accepts the resident\'s favour');
  ok(await M(() => !document.querySelector('.qw-trk').hidden && /favour/i.test(document.querySelector('.qw-trk').textContent)), 'the tracker shows the new quest');
  await shot('favour-offer'); await closeTalk();
  await M(() => window.__quests.open('quests'));
  ok(await M(n2 => /A favour for/.test(document.querySelector('.q-panel').textContent) && new RegExp('Reward: K' + n2).test(document.querySelector('.q-panel').textContent), fv.reward.k), 'the Quests tab lists it with its reward (K' + fv.reward.k + ')');
  await shot('quests-tab'); await M(() => window.__quests.close());
  await askFavour(pick.name);
  ok(await M(id => !!window.__questlog.log.rec('fav:' + id + ':0') && !window.__questlog.log.ready(window.__questlog.log.rec('fav:' + id + ':0')), pick.id), 'asking again before you have the item just reminds you (quest still open, not paid)');
  await closeTalk();
  await M(it => window.__inventory.bag.add(it, 1), item);
  ok(await M(id => window.__questlog.log.ready(window.__questlog.log.rec('fav:' + id + ':0')), pick.id), 'carrying the item makes the quest ready');
  await sleep(900);
  ok(await M(() => document.querySelector('.qw-trk').classList.contains('ready')), 'the tracker turns green when it is ready to hand in');
  const kf = await M(() => window.__inventory.money.balance()), rel0 = await M(id => window.__dialogue.rels.get(id).p, pick.id);
  await askFavour(pick.name);
  ok(await M(id => window.__questlog.log.isDone('fav:' + id + ':0'), pick.id) && await M(() => window.__inventory.money.balance()) === kf + fv.reward.k, 'handing in pays K' + fv.reward.k);
  ok(await M(it => window.__inventory.bag.count(it), item) === 0, 'the item left the bag');
  ok(await M(id => window.__dialogue.rels.get(id).p, pick.id) > rel0, 'the resident likes you more');
  await closeTalk();
  await askFavour(pick.name);
  ok(await M(id => !window.__questlog.log.rec('fav:' + id + ':1'), pick.id), 'the same resident gives only one favour a day');
  await closeTalk();

  console.log('a hotel story');
  const staff = (await M(() => ['Receptionist', 'Lifeguard', 'Bartender'].map(j => { const a = window.meadow.npcs.agents.find(x => x.job && x.job.title === j); return a ? { job: j, id: a.id, name: a.name } : null; }))).map(a => a && Object.assign(a, { id: slug(a.name, a.id) }));
  ok(staff.every(Boolean), 'the Receptionist, Lifeguard and Bartender exist');
  const [rec, lg, bt] = staff;
  await M(a => window.__dialogue.rels.note(a.id, { p: 12 }), rec);
  await askFavour(rec.name);
  ok(await M(() => !!window.__questlog.log.rec('story:welcome')), 'the Receptionist offers the story "Welcome to Samfya"');
  ok(await M(() => window.__questlog.log.rec('story:welcome').p.join()) === '0,0,0', 'it starts with no steps done'); await closeTalk();
  for (const s of [lg, bt]) { await seeNpc(s.name); await M(nm => window.__talk.open(window.meadow.npcs.find(nm)), s.name); await waitFor(() => !document.querySelector('.talk').hidden); await closeTalk(); }
  ok(await M(() => window.__questlog.log.rec('story:welcome').p.join()) === '1,1,0', 'talking to the Lifeguard and the Bartender ticks two steps');
  await M(async () => { const { SHOPS } = await import('./inventorydata.js'); window.__inventory.money.add(50, 'test'); window.__inventory.buy(SHOPS.coffee, 'coffee', 1); });
  ok(await M(() => window.__questlog.log.ready(window.__questlog.log.rec('story:welcome'))), 'buying something completes the last step');
  const kw = await M(() => window.__inventory.money.balance());
  await askFavour(rec.name);
  ok(await M(() => window.__questlog.log.isDone('story:welcome')) && await M(() => window.__inventory.money.balance()) === kw + 60 && await M(() => window.__inventory.bag.count('lucky_coin')) === 1, 'handing in pays K60 and gives the Lucky coin');
  await closeTalk();
  await M(id => window.__dialogue.rels.note(id, { p: 12 }), rec.id);
  await askFavour(rec.name);
  ok(await M(() => !!window.__questlog.log.rec('story:tour')), 'with Acquaintance the Receptionist offers the next story, the Kopala Tour'); await closeTalk();

  console.log('the tracker and the tabs');
  await M(() => window.__questlog.log.track('story:tour')); await sleep(700);
  ok(await M(() => /Kopala Tour/.test(document.querySelector('.qw-trk').textContent) && /Discover 10/.test(document.querySelector('.qw-trk').textContent)), 'the tracker names the tracked quest and its step');
  await M(() => { window.__questlog.log.abandon('story:tour'); }); await sleep(700);
  ok(await M(() => document.querySelector('.qw-trk').hidden), 'dropping the last quest hides the tracker');
  await M(() => window.__questlog.log.accept({ id: 'fav:t:0', kind: 'favour', title: 'Visit test', steps: [{ t: 'visit', id: 'park', text: 'Visit the park' }], reward: { k: 10, rel: 0 } })); await sleep(900);
  ok(await M(() => /Visit the park/.test(document.querySelector('.qw-trk').textContent) && /(north|south|east|west)/.test(document.querySelector('.qw-trk').textContent)), 'a visit step shows direction and distance', await M(() => document.querySelector('.qw-trk').textContent));
  await go(LAND.park.x, LAND.park.z); await waitFor(() => window.__questlog.log.ready(window.__questlog.log.rec('fav:t:0')));
  ok(true, 'walking to the park completes a visit step');
  await shot('tracker');

  console.log('persistence');
  const snap = await M(() => ({ found: window.__questlog.log.foundIds().length, done: window.__questlog.log.isDone('story:welcome'), active: window.__questlog.log.active().length }));
  await page.reload({ waitUntil: 'domcontentloaded' }); await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  const snap2 = await M(() => ({ found: window.__questlog.log.foundIds().length, done: window.__questlog.log.isDone('story:welcome'), active: window.__questlog.log.active().length }));
  ok(JSON.stringify(snap) === JSON.stringify(snap2) && snap.found >= 5, 'after a reload the Atlas, finished stories and open quests are still there', JSON.stringify(snap) + ' vs ' + JSON.stringify(snap2));

  ok(errors.length === 0, 'zero console errors', errors.slice(0, 3).join(' | '));
} catch (e) { bad++; console.log('  FAIL test crashed:', e.message.split('\n')[0]); }
await browser.close(); srv.close();
console.log(`\n${n - bad} passed, ${bad} failed`); process.exit(bad ? 1 : 0);
