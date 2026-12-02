/* ==========================================================================
   talk.js — Phase 5: talking to the residents.

   Walk up to a resident: a "Talk to <name>" button appears (E on a keyboard). They stop, turn to you and wave; a dialogue sheet opens. Type or tap a
   quick reply. The answer comes from Gemini through the Cloudflare Worker (worker/src/index.js) when it can, and from npclines.js when it cannot,
   so a conversation never hangs and never shows an error:

     answer path    Worker (AI)  ->  on 429 / 503 / timeout / offline: built-in lines, and the AI "rests" (15 s, then 30, 60, 120, 300 s) before it is tried again
     cooldown       at most one AI request every 3.5 s from this player; opening lines are always built-in (they cost no quota)
     memory         the last 8 turns per resident per player: localStorage always, and /npcMemory/$uid/$npc in the database when online (rules already exist)
     actions        the Worker's `action` field: wave, go_mall / go_coffee / go_park / go_home, follow_player (they walk with you for 90 s)

   createTalk({ net, npcs, host, getPlayer, getYaw, getWorld, audio, isBlocked, workerUrl, params }) -> { update(dt), open(name), send(text), close(), state() }
   Every string from the network or from a player goes into the page with textContent, never innerHTML.
   ========================================================================== */
import { cannedReply, openingLine, MOOD_ICON } from './npclines.js';

const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const MEM_KEY = 'chilozworld.npcmem.v1';
const MAX_TURNS = 8, MIN_GAP_MS = 3500, TIMEOUT_MS = 14000, REST_STEPS = [15, 30, 60, 120, 300], CLOSE_DIST = 9.5, MAX_LEN = 200;
const hash = s => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; };
export const slug = (name, id) => (String(name || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 32)) || ('npc-' + id);
const cleanText = (t, n = MAX_LEN) => String(t == null ? '' : t).replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, n);

/* the Worker address: firebase-config.js, or ?worker=http://localhost:PORT for local tests ONLY (a link must never be able to send a sign-in token to another site) */
export function resolveWorkerUrl(configured, params) {
  const q = params && params.get && params.get('worker');
  if (q) { try { const u = new URL(q); if ((u.protocol === 'http:' || u.protocol === 'https:') && (u.hostname === 'localhost' || u.hostname === '127.0.0.1')) return u.origin; } catch (_) { /* ignore */ } }
  const c = String(configured || '').trim().replace(/\/+$/, ''); return /^https:\/\/[a-z0-9.-]+$/i.test(c) ? c : '';
}

export function createTalk({ net, npcs, host, getPlayer, getYaw, getWorld, audio = null, isBlocked = () => false, workerUrl = '', params = null, fetchFn = (...a) => fetch(...a) }) {
  const T = { agent: null, info: null, id: null, turns: [], first: true, busy: false, lastCall: 0, restUntil: 0, restStep: 0, authOff: false, calls: 0, aiReplies: 0, canned: 0, notice: '', ownerKey: 'solo', lastReply: null };
  const URL_ = resolveWorkerUrl(workerUrl, params || new URLSearchParams(location.search));
  const hooks = { open: null, close: null, opening: null };           // dialogue.js (Gameplay Phase 2) plugs in here
  let external = false, typer = 0, lastBlip = 0, saveTimer = 0, pendingAct = null, promptT = 0, nearAgent = null;

  /* ---------------------------------------------------------------- the pieces on screen ---------------------------------------------------------------- */
  const btn = el('button', 'hud talk-btn'); btn.type = 'button'; btn.hidden = true;
  const btnIcon = el('span', 'ti', '\u{1F4AC}'), btnText = el('span', 'tt'), btnKey = el('kbd', null, 'E'); btn.append(btnIcon, btnText, btnKey);
  const sheet = el('section', 'talk'); sheet.hidden = true; sheet.setAttribute('role', 'dialog'); sheet.setAttribute('aria-label', 'Conversation');
  const head = el('header', 'talk-head'), who = el('div', 'talk-who'), nm = el('b'), sub = el('span'), mood = el('span', 'talk-mood', MOOD_ICON.neutral);
  who.append(nm, sub); const forget = el('button', 'talk-x ghost', 'Forget'); forget.type = 'button'; forget.title = 'Make them forget everything we talked about';
  const closeB = el('button', 'talk-x', '✕'); closeB.type = 'button'; closeB.setAttribute('aria-label', 'End conversation');
  head.append(mood, who, forget, closeB);
  const log = el('div', 'talk-log'); log.setAttribute('aria-live', 'off');
  const live = el('div', 'sr-only'); live.setAttribute('aria-live', 'polite');
  const status = el('p', 'talk-status');
  const chips = el('div', 'talk-chips');
  const setChips = list => { chips.replaceChildren(); list.forEach(x => { const c = el('button', 'talk-chip' + (x.cls ? ' ' + x.cls : ''), x.label); c.type = 'button'; if (x.title) c.title = x.title; c.addEventListener('click', () => { if (!T.busy) x.fn(); }); chips.appendChild(c); }); };
  const defaultChips = () => setChips(['How are you?', 'What are you up to?', 'Walk with me', 'Tell me about the town', 'Bye!'].map(q => ({ label: q, fn: () => send(q) })));
  defaultChips();
  const form = el('form', 'talk-form'), input = el('input'); input.type = 'text'; input.maxLength = MAX_LEN; input.autocomplete = 'off'; input.placeholder = 'Say something (Enter to send, Esc to leave)'; input.setAttribute('aria-label', 'Your message');
  const sendB = el('button', 'talk-send', 'Send'); sendB.type = 'submit'; form.append(input, sendB);
  sheet.append(head, log, live, status, chips, form); host.append(btn, sheet);
  /* touches and clicks on these must not turn into "look around" or "grab the mouse" on the stage behind them */
  [btn, sheet].forEach(n => ['pointerdown', 'pointermove', 'pointerup', 'pointercancel', 'click', 'wheel', 'touchstart'].forEach(ev => n.addEventListener(ev, e => e.stopPropagation(), { passive: true })));

  /* ---------------------------------------------------------------- memory ---------------------------------------------------------------- */
  const memAll = () => { try { return JSON.parse(localStorage.getItem(MEM_KEY) || '{}') || {}; } catch (_) { return {}; } };
  const memSave = o => { try { localStorage.setItem(MEM_KEY, JSON.stringify(o)); } catch (_) { /* private mode / full: the chat still works */ } };
  const ownerKey = () => (net && net.user && net.user.uid) || 'solo';
  const validTurns = a => Array.isArray(a) ? a.filter(x => typeof x === 'string' && /^[pn]:/.test(x)).map(x => x.slice(0, 300)).slice(-MAX_TURNS) : [];
  function memLoadLocal(id) { const m = memAll(); return validTurns((m[ownerKey()] || {})[id]); }
  function memStore(id, turns) {
    const m = memAll(), k = ownerKey(); m[k] = m[k] || {};
    if (turns.length) m[k][id] = turns; else delete m[k][id];
    memSave(m);
    if (net && net.user && net.mode !== 'failed') { clearTimeout(saveTimer); saveTimer = setTimeout(() => { net.saveNpcMemory && net.saveNpcMemory(id, turns).catch(() => {}); }, 1500); }
  }
  async function memLoad(id) {
    let t = memLoadLocal(id);
    if (!t.length && net && net.user && net.loadNpcMemory) { try { t = validTurns(await net.loadNpcMemory(id)); } catch (_) { /* offline: start fresh */ } }
    return t;
  }

  /* ---------------------------------------------------------------- a soft voice blip while they speak (voice bus, ducks the ambience a little) ---------------------------------------------------------------- */
  function blip(base) {
    if (!audio || !audio.shot) return;
    const f = base * (0.92 + Math.random() * 0.2);
    audio.shot((ctx, dest, _b, t0) => {
      const o = ctx.createOscillator(), g = ctx.createGain(); o.type = 'triangle'; o.frequency.setValueAtTime(f, t0); o.frequency.linearRampToValueAtTime(f * 1.06, t0 + 0.07);
      g.gain.setValueAtTime(0.0001, t0); g.gain.linearRampToValueAtTime(0.07, t0 + 0.012); g.gain.exponentialRampToValueAtTime(0.0001, t0 + 0.085);
      o.connect(g); g.connect(dest); o.start(t0); o.stop(t0 + 0.1);
    }, 'voice');
  }
  const voiceBase = info => { const h = hash(info.name); return (info.species === 'bunny' ? 330 : 250) * (info.sex === 'f' ? 1.35 : 1) * (0.9 + (h % 40) / 200); };

  /* ---------------------------------------------------------------- the log ---------------------------------------------------------------- */
  function addLine(who_, text, instant) {
    const row = el('div', 'talk-line ' + who_), b = el('b', null, who_ === 'me' ? 'You' : T.info.name), s = el('span');
    row.append(b, s); log.appendChild(row); while (log.children.length > 24) log.firstChild.remove();
    clearInterval(typer);
    if (who_ === 'me' || instant) { s.textContent = text; log.scrollTop = log.scrollHeight; live.textContent = (who_ === 'me' ? 'You: ' : T.info.name + ': ') + text; return; }
    let i = 0; const base = voiceBase(T.info);
    typer = setInterval(() => {
      i = Math.min(text.length, i + 2); s.textContent = text.slice(0, i); log.scrollTop = log.scrollHeight;
      const now = performance.now(); if (now - lastBlip > 70 && /\S/.test(text[i - 1] || '')) { lastBlip = now; blip(base); }
      if (i >= text.length) { clearInterval(typer); live.textContent = T.info.name + ': ' + text; }
    }, 34);
    if (audio && audio.duck) audio.duck(-3, Math.min(5, 0.6 + text.length * 0.03));
  }
  function typing(on) { const old = log.querySelector('.talk-line.typing'); if (old) old.remove(); if (!on) return; const row = el('div', 'talk-line them typing'); row.append(el('b', null, T.info.name), el('span', null, '…')); log.appendChild(row); log.scrollTop = log.scrollHeight; }
  function setMood(m) { const k = MOOD_ICON[m] ? m : 'neutral'; mood.textContent = MOOD_ICON[k]; mood.title = k; if (T.agent) npcs.speak(T.agent, '', k); }
  function setStatus() {
    const resting = T.restUntil > Date.now(), mode = !URL_ ? 'chat' : T.authOff ? 'chat' : resting ? 'rest' : 'ai';
    status.textContent = mode === 'ai' ? '✨ Live replies' : mode === 'rest' ? 'Their voice is resting for a moment, so they are using everyday chat.' : (!URL_ ? 'Everyday chat (the AI voice is not switched on yet).' : 'Everyday chat (sign in to hear their live voice).');
    status.dataset.mode = mode;
  }

  /* ---------------------------------------------------------------- asking ---------------------------------------------------------------- */
  const aiReady = () => !!URL_ && !T.authOff && Date.now() >= T.restUntil && Date.now() - T.lastCall >= MIN_GAP_MS;               // (send() already holds T.busy, so one message at a time is guaranteed there)
  const histForWorker = () => T.turns.map(x => ({ role: x[0] === 'p' ? 'player' : 'npc', text: x.slice(2) })).slice(-MAX_TURNS);
  function rest(seconds) { T.restStep = Math.min(REST_STEPS.length, T.restStep + 1); const s = Math.max(Math.min(seconds || 0, 600), REST_STEPS[T.restStep - 1]); T.restUntil = Date.now() + s * 1000; }

  async function askAI(text) {
    const p = getPlayer(), w = getWorld(), prof = (net && net.user && getProfileName()) || 'Traveller';
    const body = {
      message: text, history: histForWorker(),
      npc: { name: T.info.name, species: T.info.species, doing: T.info.doing, traits: T.info.traits, needs: T.info.needs, friends: T.info.friends },
      player: { name: prof, species: (w && w.playerSpecies) || 'penguin' }, world: { hour: w.hour, weather: w.weather, place: w.place }
    };
    const headers = { 'Content-Type': 'application/json' };
    const tok = net && net.getIdToken ? await net.getIdToken() : null; if (tok) headers.Authorization = 'Bearer ' + tok;
    const ctrl = new AbortController(), timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
    try {
      T.calls++; T.lastCall = Date.now();
      const r = await fetchFn(URL_ + '/npc', { method: 'POST', headers, body: JSON.stringify(body), signal: ctrl.signal, cache: 'no-store' });
      if (r.status === 401) { T.authOff = true; return null; }                                      // not signed in (or test mode): built-in lines for this visit
      if (r.status === 429 || r.status === 503 || r.status === 502 || r.status === 504) { let ra = Number(r.headers.get('Retry-After')) || 0; try { const j = await r.json(); ra = j.retryAfter || ra; } catch (_) { /* no body */ } rest(ra); return null; }
      if (!r.ok) { rest(0); return null; }
      const j = await r.json(); const say = cleanText(j && j.say, 240); if (!say) { rest(0); return null; }
      T.restStep = 0;                                                                                 // a good answer clears the back-off
      return { say, mood: typeof j.mood === 'string' ? j.mood : 'neutral', action: typeof j.action === 'string' ? j.action : 'none', ai: true };
    } catch (_) { rest(0); return null; }                                                           // offline, DNS, CORS, abort: same as a 503
    finally { clearTimeout(timer); }
  }
  const getProfileName = () => { try { return (getWorld().playerName) || (net.user && net.user.name) || 'Traveller'; } catch (_) { return 'Traveller'; } };

  function reply(r, ai, structured) {
    typing(false); T.busy = false; if (!T.agent) return;
    T.lastReply = { say: r.say, mood: r.mood, action: r.action, ai };
    if (ai) T.aiReplies++; else if (!structured) T.canned++;
    addLine('them', r.say); setMood(r.mood); npcs.speak(T.agent, r.say, r.mood);
    T.turns.push('n:' + r.say.slice(0, 296)); T.turns = T.turns.slice(-MAX_TURNS); memStore(T.id, T.turns);
    setStatus(); input.disabled = false; sendB.disabled = false; if (!matchMedia('(pointer: coarse)').matches) input.focus();
    const a = r.action;
    if (a === 'wave') npcs.act(T.agent, 'wave');
    else if (a === 'follow_player') npcs.act(T.agent, 'follow_player');
    else if (/^go_/.test(a)) { const ag = T.agent; clearTimeout(pendingAct); pendingAct = setTimeout(() => { pendingAct = null; if (T.agent === ag) { close(); } npcs.act(ag, a); }, 2200); }
  }

  async function send(raw) {
    const text = cleanText(raw); if (!T.agent || !text || T.busy) return false;
    T.busy = true; input.value = ''; input.disabled = true; sendB.disabled = true;
    addLine('me', text); T.turns.push('p:' + text.slice(0, 296)); T.turns = T.turns.slice(-MAX_TURNS); memStore(T.id, T.turns);
    typing(true); T.info = npcs.info(T.agent) || T.info;
    const history = T.turns.slice(0, -1);                                                           // what came before this message
    const keep = T.turns; T.turns = history; let r = null; const useAI = aiReady();
    if (useAI) r = await askAI(text);
    T.turns = keep;
    if (!T.agent) return false;                                                                      // closed while waiting
    if (!r) { await new Promise(res => setTimeout(res, 350 + Math.random() * 450)); if (!T.agent) return false; r = cannedReply({ npc: T.info, player: { name: getProfileName() }, text, world: getWorld(), first: false }); reply(r, false); }
    else reply(r, true);
    return true;
  }

  /* ---------------------------------------------------------------- open / close ---------------------------------------------------------------- */
  async function open(target) {
    if (T.agent || isBlocked()) return false;
    const a = typeof target === 'string' ? npcs.find(target) : target; if (!a || !npcs.startTalk(a, getPlayer())) return false;
    T.agent = a; T.info = npcs.info(a); T.id = slug(T.info.name, T.info.id); T.busy = false; log.replaceChildren(); typing(false);
    try { if (document.pointerLockElement) document.exitPointerLock(); } catch (_) { /* fine */ }
    nm.textContent = T.info.name; sub.textContent = (T.info.species === 'bunny' ? 'Rabbit' : 'Penguin') + (T.info.sex === 'f' ? ' · she' : ' · he'); setMood('neutral');
    sheet.hidden = false; btn.hidden = true; setStatus(); input.disabled = false; sendB.disabled = false; input.value = '';
    T.turns = await memLoad(T.id); if (T.agent !== a) return false;
    T.first = T.turns.length === 0;
    const custom = hooks.opening ? hooks.opening(T.info, T.first) : null;
    const o = custom || (T.info.job ? { say: T.info.hello, mood: 'happy' } : openingLine({ npc: T.info, player: { name: getProfileName() }, world: getWorld(), first: T.first }));
    addLine('them', o.say); setMood(o.mood); npcs.speak(a, o.say, o.mood);
    if (!matchMedia('(pointer: coarse)').matches) input.focus();
    if (hooks.open) hooks.open(a, T.info);
    return true;
  }
  function close() {
    clearInterval(typer); clearTimeout(pendingAct); pendingAct = null; typing(false);
    if (T.agent && hooks.close) hooks.close(T.agent, T.info);
    const a = T.agent; T.agent = null; T.busy = false; sheet.hidden = true; input.blur(); defaultChips();
    if (a) { npcs.endTalk(a); npcs.speak(a, '', null); clearTimeout(saveTimer); if (net && net.user && T.id && net.saveNpcMemory) net.saveNpcMemory(T.id, T.turns).catch(() => {}); }
    const s = document.getElementById('stage'); if (s) s.focus({ preventScroll: true });
  }
  function forgetAll() {
    if (!T.agent) return; T.turns = []; memStore(T.id, []); if (net && net.user && net.saveNpcMemory) net.saveNpcMemory(T.id, []).catch(() => {});
    log.replaceChildren(); addLine('them', 'Sorry, what was your name again? I seem to have forgotten everything!', true); setMood('curious');
  }

  /* ---------------------------------------------------------------- input wiring ---------------------------------------------------------------- */
  form.addEventListener('submit', e => { e.preventDefault(); send(input.value); });
  closeB.addEventListener('click', close); forget.addEventListener('click', forgetAll);
  input.addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); close(); } e.stopPropagation(); });
  sheet.addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); close(); } e.stopPropagation(); });
  btn.addEventListener('click', () => { if (nearAgent) open(nearAgent); });
  window.addEventListener('keydown', e => {
    if (e.code !== 'KeyE' || e.repeat || e.ctrlKey || e.metaKey || e.altKey) return;
    if (/^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test((document.activeElement || {}).tagName || '')) return;
    if (T.agent || external) return; if (nearAgent && !isBlocked()) { e.preventDefault(); open(nearAgent); }
  });
  net && net.onUser && net.onUser(() => { T.authOff = false; });                                      // signing in or out gives the AI another chance

  /* ---------------------------------------------------------------- per frame ---------------------------------------------------------------- */
  function update(dt) {
    if (T.agent) {
      const pl = getPlayer(), a = T.agent, d = Math.hypot(pl.x - a.x, pl.z - a.z);
      if (d > CLOSE_DIST || (a.state !== 6 && a.state !== 7)) close();                               // walked away, or they had to go (bedtime)
      return;
    }
    promptT -= dt; if (promptT > 0) return; promptT = 0.15;
    const blocked = !npcs.ready || isBlocked(), pl = getPlayer();
    nearAgent = blocked ? null : npcs.nearest(pl.x, pl.z, getYaw());
    if (nearAgent && !external) { const t = 'Talk to ' + nearAgent.name; if (btnText.textContent !== t) btnText.textContent = t; btn.hidden = false; } else btn.hidden = true;
  }

  return {
    update, open, send, close, forget: forgetAll, world: () => getWorld(), hooks, setChips, idOf: info => slug(info.name, info.id), setSub: s => { sub.textContent = s; },
    playerSays(text) { if (!T.agent) return; const x = cleanText(text); addLine('me', x); T.turns.push('p:' + x.slice(0, 296)); T.turns = T.turns.slice(-MAX_TURNS); memStore(T.id, T.turns); },
    deliver(r, after) { if (!T.agent || T.busy) return false; T.busy = true; typing(true); const ag = T.agent; setTimeout(() => { if (T.agent !== ag) return; reply({ say: cleanText(r.say, 240), mood: r.mood || 'neutral', action: r.action || 'none' }, false, true); if (after) after(); }, 380 + Math.random() * 420); return true; },
    setStatus(text) { status.textContent = text; status.dataset.mode = 'social'; clearTimeout(this._st); this._st = setTimeout(setStatus, 4500); }, setExternalPrompt(on) { external = !!on; if (external) btn.hidden = true; },
    state: () => ({ open: !!T.agent, npc: T.info && T.agent ? T.info.name : null, workerUrl: URL_, authOff: T.authOff, resting: Math.max(0, Math.round((T.restUntil - Date.now()) / 1000)), restStep: T.restStep, calls: T.calls, lastCall: T.lastCall, aiReplies: T.aiReplies, canned: T.canned, turns: T.turns.slice(), last: T.lastReply, mode: status.dataset.mode }),
    resetRest() { T.restUntil = 0; T.restStep = 0; T.authOff = false; },
    get el() { return sheet; }
  };
}
