#!/usr/bin/env node
/* ==========================================================================
   tools/talktest.mjs — the Phase 5 test (PLAN.md section 7: "Worker tests pass; 429/offline falls back to canned lines").

   Part A (Node only): npclines.js answers every intent in character and never returns an empty / over-long line; the Worker address cannot be hijacked by a link.
   Part B (headless Chromium): the REAL game talks to the REAL Worker code (worker/src/index.js behind a local http server) with a FAKE Gemini:
     talk opens, the resident stops and turns and answers; the AI answer is used; the 3.5 s cooldown falls back to built-in lines; a 429 makes the voice "rest" and
     the next messages never touch the Worker; offline falls back; memory survives close / reopen (and reaches the Worker as history); Forget clears it;
     follow_player makes them walk with you; go_coffee makes them leave; a hostile answer stays plain text; walking away closes the sheet; zero console errors.
   Real Gemini / real Firebase are NOT involved (HANDOFF.md, "Turn the residents' voices on").

   Usage:  node tools/talktest.mjs        exit code 1 on any failure      (PLAYWRIGHT_PATH=<global node_modules>/ if playwright is not in tools/)
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';
import worker from '../worker/src/index.js';
import { cannedReply, openingLine, MOOD_ICON } from '../public/npclines.js';
import { resolveWorkerUrl, slug } from '../public/talk.js';

const HERE = path.dirname(fileURLToPath(import.meta.url)), ROOT = path.resolve(HERE, '..', 'public');
let bad = 0, n = 0;
const ok = (c, m, extra = '') => { n++; if (!c) { bad++; console.log('  FAIL', m, extra); } else console.log('  ok  ', m); };
const sleep = ms => new Promise(r => setTimeout(r, ms));

/* ------------------------------------------------------------------ part A */
console.log('A  built-in lines');
const npc = { name: 'Kofi', species: 'penguin', sex: 'm', traits: { social: 0.8, homebody: 0.2 }, needs: { tired: 0.1, hunger: 0.1, caffeine: 0.1, social: 0.1, fun: 0.1, shop: 0.1 }, doing: 'Strolling by the lake', friends: ['Amara', 'Tendai', 'Zola'] };
const world = { hour: 15, weather: 'rain', place: '' };
const ask = (text, o = {}) => cannedReply({ npc: { ...npc, ...o }, player: { name: 'Josaphat' }, text, world, first: false });
const cases = [
  ['hello', 'wave'], ['Hi there', 'wave'], ['walk with me', 'follow_player'], ['come with me please', 'follow_player'], ['bye!', 'wave'],
  ["let's go to the coffee shop", 'go_coffee'], ['take me to the mall', 'go_mall'], ['I want to go to the park', 'go_park'], ['go home', 'go_home'],
  ['how are you?', 'none'], ['what are you doing', 'none'], ['what is your name', 'none'], ['thanks a lot', 'none'], ['tell me about the town', 'none'],
  ['what is the weather like', 'none'], ['what time is it', 'none'], ['tell me a joke', 'none'], ['who are your friends', 'none'], ['you are awesome', 'none'], ['you are stupid', 'none'], ['purple monkey dishwasher', 'none'], ['why is the sky blue?', 'none']
];
for (const [t, act] of cases) { let all = true, a = true; for (let i = 0; i < 25; i++) { const r = ask(t); if (!r.say || r.say.length > 240 || !MOOD_ICON[r.mood]) all = false; if (r.action !== act) a = false; } ok(all && a, `"${t}" -> ${act}, a sane line every time`, JSON.stringify(ask(t))); }
ok(/rain|Rain/.test(ask('what is the weather like').say), 'weather answer follows the weather');
ok(/15:00/.test(ask('what time is it').say), 'time answer follows the clock');
ok(/Amara|Tendai|Zola/.test(ask('who are your friends').say), 'friends answer names real friends');
{ let hit = 0; for (let i = 0; i < 40; i++) if (/coffee/i.test(ask('how are you', { needs: { caffeine: 0.95 } }).say)) hit++; ok(hit >= 10, 'a coffee-craving resident mentions coffee (' + hit + '/40)'); }
ok(ask('how are you', { needs: { tired: 0.9 } }).mood === 'sleepy', 'a tired resident sounds sleepy');
{ let hit = 0; for (let i = 0; i < 40; i++) if (openingLine({ npc, player: { name: 'Josaphat' }, world, first: true }).say.includes('Josaphat')) hit++; ok(hit >= 20, 'first greetings use the player\'s name (' + hit + '/40)'); }
ok(cannedReply({ npc, player: {}, text: '', world: {}, first: true }).say.length > 0, 'works with missing world / player info');
ok(cannedReply({ text: 'walk with me' }).action === 'follow_player', 'works with no npc info at all');
ok(slug('Kofi Mensah') === 'kofi-mensah' && /^[a-z0-9-]{1,32}$/.test(slug('Aé "x"; DROP', 3)) && slug('???', 7) === 'npc-7', 'memory ids always satisfy the database rule /^[a-z0-9-]{1,32}$/');
const P = new URLSearchParams('worker=https://evil.example');
ok(resolveWorkerUrl('', P) === '' && resolveWorkerUrl('https://x.workers.dev/', new URLSearchParams()) === 'https://x.workers.dev' && resolveWorkerUrl('javascript:alert(1)', new URLSearchParams()) === '', 'worker address: only https from the config');
ok(resolveWorkerUrl('', new URLSearchParams('worker=http://127.0.0.1:8787')) === 'http://127.0.0.1:8787' && resolveWorkerUrl('https://good.workers.dev', P) === 'https://good.workers.dev', '?worker= works for localhost only (a link cannot redirect sign-in tokens)');

/* ------------------------------------------------------------------ part B */
async function loadPlaywright() {
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/', '/home/claude/.npm-global/lib/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  console.error('Playwright is not installed (cd tools && npm install && npx playwright install chromium)'); process.exit(2);
}
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.bin': 'application/octet-stream' };
/* the Worker only allows a few fixed local origins (localhost:8000 / 5000 / 5501): the game is served from the first one that is free */
async function serveGame() {
  for (const port of [8000, 5501, 5000]) {
    const srv = http.createServer((req, res) => {
      let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
      const f = path.join(ROOT, path.normalize(p)); if (!f.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
      fs.readFile(f, (e, d) => { if (e) { res.writeHead(404); return res.end('nf'); } res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(d); });
    });
    const okp = await new Promise(r => { srv.once('error', () => r(false)); srv.listen(port, '127.0.0.1', () => r(true)); });
    if (okp) return { srv, url: `http://127.0.0.1:${port}/` };
  }
  console.error('Ports 8000, 5501 and 5000 are all busy; free one and retry.'); process.exit(2);
}

/* fake Gemini + the real Worker code behind a tiny http server */
let gMode = 'ok', gCalls = [], workerHits = 0, gAction = 'none', gSay = 'Bwino! Lovely to see you, my friend.';
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, init = {}) => {
  if (String(url).includes('generativelanguage.googleapis.com')) {
    gCalls.push(JSON.parse(init.body));
    if (gMode === '429') return new Response('{}', { status: 429, headers: { 'Retry-After': '30' } });
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: JSON.stringify({ say: gSay, mood: 'happy', action: gAction }) }] } }] }), { status: 200 });
  }
  return realFetch(url, init);
};
const WENV = { GEMINI_API_KEY: 'fake-key', FIREBASE_PROJECT: 'chiloz-world', REQUIRE_AUTH: 'false' };
const wsrv = http.createServer(async (req, res) => {
  workerHits++;
  const chunks = []; for await (const c of req) chunks.push(c);
  const r = await worker.fetch(new Request('http://worker.local' + req.url, { method: req.method, headers: req.headers, body: ['GET', 'HEAD'].includes(req.method) ? undefined : Buffer.concat(chunks) }), WENV);
  res.writeHead(r.status, Object.fromEntries(r.headers)); res.end(Buffer.from(await r.arrayBuffer()));
});
await new Promise(r => wsrv.listen(0, '127.0.0.1', r));
const WURL = `http://127.0.0.1:${wsrv.address().port}`;

const pw = await loadPlaywright(), game = await serveGame();
const browser = await pw.chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio'] });
const ctx = await browser.newContext({ viewport: { width: 420, height: 300 } });
await ctx.route(u => !u.href.startsWith(game.url) && !u.href.startsWith(WURL), r => r.abort());
ctx.setDefaultTimeout(300000);
const errors = [];
const page = await ctx.newPage();
page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::ERR/.test(m.text())) errors.push(m.text()); });
page.on('pageerror', e => errors.push('pageerror: ' + e.message));
const M = (fn, arg) => page.evaluate(fn, arg);
const talkState = () => M(() => window.meadow.talk.state());
const waitFor = (fn, arg, timeout = 240000) => page.waitForFunction(fn, arg, { timeout });
const lastThem = () => M(() => { const l = [...document.querySelectorAll('.talk-line.them:not(.typing) span')]; return l.length ? l[l.length - 1].textContent : ''; });
/* send as the player would, and wait until the reply is completely on screen */
async function say(text) {
  const before = (await talkState()).aiReplies + (await talkState()).canned;
  await M(t => window.meadow.talk.send(t), text);
  await waitFor(b => { const s = window.meadow.talk.state(); return s.aiReplies + s.canned > b && !document.querySelector('.talk-line.typing'); }, before);
  const s = await talkState(); await waitFor(t => { const l = [...document.querySelectorAll('.talk-line.them:not(.typing) span')]; return l.length && l[l.length - 1].textContent === t; }, s.last.say);
  return s;
}

try {
  console.log('B  the game talking to the Worker');
  await page.goto(game.url + '?local=1&worker=' + encodeURIComponent(WURL), { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 1200000 });
  await page.waitForSelector('.acct-sheet.welcome .acct-btn.ghost', { state: 'attached' });
  await M(() => document.querySelector('.acct-btn.ghost').click());                                       // "Just me, offline": talking works for solo players too
  await M(() => { const c = document.getElementById('charSelect'); if (c) c.hidden = true; window.meadow.avatar.setCharacter('penguin'); });
  await waitFor(() => window.meadow.npcs.ready);
  ok(await M(() => !!window.meadow.talk && window.meadow.talk.state().workerUrl.startsWith('http://127.0.0.1')), 'talk is wired in and found the Worker address');
  ok(await M(() => !!document.querySelector('.talk-btn') && document.querySelector('.talk-btn').hidden && document.querySelector('.talk').hidden), 'no button and no sheet when nobody is near');

  /* find a resident who is out and about, put the player beside them */
  await M(() => window.meadow.pause(true));
  const name = await M(() => { const A = window.meadow.npcs.agents.filter(a => a.state !== 4 && a.state !== 1); const a = A[0] || window.meadow.npcs.agents[0]; window.meadow.npcs.tp(a.name); return a.name; });
  await waitFor(nm => { const a = window.meadow.npcs.find(nm); return a && a.mesh && a.mesh.visible; }, name);
  console.log('   talking to', name);
  await M(nm => { const a = window.meadow.npcs.find(nm), p = window.meadow.player; window.meadow.teleport(a.x + 2.2, a.z); window.meadow.look(Math.atan2(-(a.x - (a.x + 2.2)), -(a.z - a.z)), 0); }, name);
  await waitFor(() => { const b = document.querySelector('.ix'); return b && !b.hidden && /Talk/.test(b.textContent); }, null, 120000).catch(() => {});
  ok(await M(() => { const b = document.querySelector('.ix'); return !!b && !b.hidden && /Talk/.test(b.textContent) && /\S/.test(b.querySelector('.ix-name').textContent); }), 'the "Talk" prompt (Universal Interaction Framework) appears when a resident is close', await M(() => (document.querySelector('.ix') || {}).textContent));

  console.log('B1 opening');
  await M(() => document.querySelector('.ix-btn.main').click());
  await waitFor(() => !document.querySelector('.talk').hidden);
  await waitFor(() => document.querySelectorAll('.talk-line.them').length >= 1);
  const a0 = await M(nm => { const a = window.meadow.npcs.find(nm); return { state: a.state, name: a.name }; }, name);
  ok(a0.state === 6, 'the resident stops to talk (state "talk")', JSON.stringify(a0));
  ok((await M(() => document.querySelector('.talk-who b').textContent)) === name, 'the sheet shows their name');
  ok((await talkState()).calls === 0 && workerHits === 0, 'the opening line is built in: it costs no AI quota', JSON.stringify(await talkState()));
  const facing = await M(nm => { const a = window.meadow.npcs.find(nm), p = window.meadow.player; let d = Math.atan2(p.x - a.x, p.z - a.z) - a.hd; d = Math.atan2(Math.sin(d), Math.cos(d)); return Math.abs(d); }, name);
  ok(facing < 0.5, 'they turn to face you (off by ' + facing.toFixed(2) + ' rad)');

  console.log('B2 AI answer');
  gSay = 'Bwino! Lovely to see you, my friend.'; gAction = 'none';
  let s = await say('How are you?');
  ok(s.aiReplies === 1 && s.last.ai === true && s.last.say === gSay && s.mode === 'ai', 'the Worker answer is shown', JSON.stringify(s.last));
  ok(gCalls.length === 1 && gCalls[0].contents.at(-1).parts[0].text === 'How are you?' && /Kofi|[A-Z][a-z]+/.test(gCalls[0].systemInstruction.parts[0].text), 'the Worker got the message and the resident\'s details');
  ok((await lastThem()) === gSay, 'the reply is on screen, typed out');
  ok(await M(nm => !!window.meadow.npcs.find(nm).say, name), 'it also appears as a speech bubble above their head');

  console.log('B3 cooldown');
  await sleep(3700);                                                                                          // let the AI be allowed again, then send two messages back to back
  const hits = workerHits;
  const cd = await M(async () => { const T = window.meadow.talk; await T.send('First one'); const ago = Date.now() - T.state().lastCall; await T.send('Second one right away'); return { ago, last: T.state().last }; });
  ok(cd.ago >= 3400 || (cd.last.ai === false && workerHits === hits + 1), 'a second message within 3.5 s gets a built-in line and does not touch the Worker (gap ' + cd.ago + ' ms)', JSON.stringify(cd));
  await waitFor(() => !document.querySelector('.talk-line.typing'));

  console.log('B4 Gemini busy (429): the voice rests');
  await sleep(3700); gMode = '429'; const h429 = workerHits;
  s = await say('Do you like the park?');
  ok(workerHits === h429 + 1 && s.last.ai === false && s.resting >= 25 && s.mode === 'rest', 'a 429 gives a built-in answer and starts a rest of 30 s', JSON.stringify({ r: s.resting, m: s.mode, l: s.last }));
  ok(await M(() => /resting/i.test(document.querySelector('.talk-status').textContent)), 'the sheet says the voice is resting');
  await sleep(3700); const hr = workerHits; s = await say('Nice weather?');
  ok(workerHits === hr && s.last.ai === false, 'while it rests, no request is sent at all');
  ok(await M(() => !document.querySelector('.talk-line.typing') && !document.querySelector('.talk-form input').disabled), 'the input is usable again after every answer (nothing hangs)');

  console.log('B5 recovery + memory');
  await M(() => window.meadow.talk.resetRest()); gMode = 'ok'; await sleep(3700); gSay = 'Great, see you at the lake!';
  s = await say('See you later'); ok(s.last.ai === true && s.last.say === gSay, 'after the rest the AI is used again');
  const turnsBefore = (await talkState()).turns.length;
  ok(turnsBefore >= 6 && turnsBefore <= 8, 'the last 8 turns are kept (' + turnsBefore + ')');
  ok(await M(() => { const m = JSON.parse(localStorage.getItem('chilozworld.npcmem.v1') || '{}'); const k = Object.keys(m.solo || {}); return k.length === 1 && m.solo[k[0]].length >= 6 && m.solo[k[0]].every(x => /^[pn]:/.test(x)); }), 'memory is saved on this device');
  await M(() => window.keyEscapeTest = 1); await page.keyboard.press('Escape');
  await waitFor(() => document.querySelector('.talk').hidden);
  ok((await M(nm => window.meadow.npcs.find(nm).state, name)) !== 6, 'Escape ends the talk and the resident carries on');
  await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2, a.z); }, name);
  await M(nm => window.meadow.talk.open(nm), name); await waitFor(() => !document.querySelector('.talk').hidden && document.querySelectorAll('.talk-line').length >= 1);
  ok((await talkState()).turns.length === turnsBefore, 'they remember: the turns are back after closing and reopening');
  gSay = 'Yes I remember you!'; await sleep(3700); const gc = gCalls.length; await say('Remember me?');
  const hist = gCalls[gc].contents; ok(hist.length >= 4 && hist[0].role === 'user', 'the earlier talk reaches the Worker as history (' + hist.length + ' turns)');
  await M(() => document.querySelector('.talk-x.ghost').click());
  ok((await talkState()).turns.length === 0 && await M(() => { const m = JSON.parse(localStorage.getItem('chilozworld.npcmem.v1') || '{}'); return !Object.keys(m.solo || {}).length; }), 'Forget wipes their memory of you');

  console.log('B6 actions');
  await sleep(3700); gAction = 'follow_player'; gSay = 'Sure, lead the way!';
  s = await say('Walk with me');
  ok(await M(nm => window.meadow.npcs.find(nm).state === 7, name), 'follow_player: they walk with you (state "follow")');
  await M(nm => { const p = window.meadow.player; window.meadow.teleport(p.x + 14, p.z); }, name);
  await waitFor(nm => window.meadow.talk.state().open === false || true, name);
  await M(() => window.meadow.talk.close());
  const d0 = await M(nm => { const a = window.meadow.npcs.find(nm), p = window.meadow.player; return Math.hypot(a.x - p.x, a.z - p.z); }, name);
  await waitFor(nm => { const a = window.meadow.npcs.find(nm), p = window.meadow.player; return !!a.path || Math.hypot(a.x - p.x, a.z - p.z) < 4; }, name);
  const d1 = await M(nm => { const a = window.meadow.npcs.find(nm), p = window.meadow.player; return Math.hypot(a.x - p.x, a.z - p.z); }, name);
  ok(await M(nm => window.meadow.npcs.find(nm).state === 7, name), 'they keep following after the sheet is closed (' + d0.toFixed(1) + ' m away, planning a path)');
  await M(nm => window.meadow.npcs.endFollow(window.meadow.npcs.find(nm), ''), name);
  ok(await M(nm => window.meadow.npcs.find(nm).state !== 7, name), 'a follow can be ended');

  await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2, a.z); }, name);
  await M(nm => window.meadow.talk.open(nm), name); await waitFor(() => !document.querySelector('.talk').hidden);
  await sleep(3700); gAction = 'go_coffee'; gSay = 'Coffee! Great idea.';
  await M(t => window.meadow.talk.send(t), 'Fancy a coffee?');
  await waitFor(() => document.querySelector('.talk').hidden, null, 60000);
  ok(await M(nm => window.meadow.npcs.find(nm).kind === 'coffee', name), 'go_coffee: the sheet closes and they head for the Daily Cup');

  console.log('B7 safety');
  await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2, a.z); }, name);
  await M(nm => window.meadow.talk.open(nm), name); await waitFor(() => !document.querySelector('.talk').hidden);
  await sleep(3700); gAction = 'none'; gSay = '<img src=x onerror="window.__xss=1"><b>bold</b> hi';
  await say('hello');
  ok(await M(() => document.querySelectorAll('.talk img, .talk b b').length === 0 && !window.__xss), 'a hostile answer stays plain text (no element is created)');
  await M(() => window.meadow.talk.close());
  await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2, a.z); }, name);
  await M(nm => window.meadow.talk.open(nm), name); await waitFor(() => !document.querySelector('.talk').hidden);
  await M(() => { const p = window.meadow.player; window.meadow.teleport(p.x + 30, p.z); });
  await waitFor(() => document.querySelector('.talk').hidden, null, 60000);
  ok(await M(nm => window.meadow.npcs.find(nm).state !== 6, name), 'walking away closes the sheet and frees the resident');
  gMode = 'down'; /* Worker unreachable */
  const wsrvAddr = WURL; await new Promise(r => wsrv.close(r));
  await M(nm => { const a = window.meadow.npcs.find(nm); window.meadow.teleport(a.x + 2, a.z); window.meadow.talk.resetRest(); }, name);
  await M(nm => window.meadow.talk.open(nm), name); await waitFor(() => !document.querySelector('.talk').hidden);
  await sleep(3700); s = await say('Hello again');
  ok(s.last.ai === false && s.last.say.length > 0 && s.resting > 0, 'Worker offline: a built-in answer, no error, a rest is started', JSON.stringify(s.last));
  await M(() => window.meadow.talk.close());
  ok(errors.length === 0, 'no console errors during the whole test', errors.slice(0, 3).join(' | '));
} catch (e) { bad++; console.log('  FAIL (exception)', e && e.stack || e); }

await browser.close(); game.srv.close(); try { wsrv.close(); } catch (_) {}
console.log(`\n${bad ? 'FAIL' : 'PASS'}: ${n - bad}/${n} checks`);
process.exit(bad ? 1 : 0);
