/* ==========================================================================
   questengine.js — Gameplay Phase 4: the quest log and the Explorer's Atlas (pure logic: no DOM, no network, no three.js).
   tools/questtest.mjs runs it in Node. questworld.js connects it to the world, the residents, the bag and the Kopala Journal.

   WHAT IT KEEPS (one slot per signed-in player, in this browser: localStorage `chilozworld.quest.v1.<uid>`):
     active   quests you accepted. Each keeps a snapshot of its own definition, so a generated favour needs no regeneration.
     done     { questId: lastDayDone }  (stories are one-time; favours are recorded per resident, see favDay)
     favDay   { npcId: dayOfLastFavourDone } so one resident asks at most one favour a real day
     found    { landmarkId: day } the Explorer's Atlas
   Every load rebuilds the data field by field (unknown step types, huge numbers, long text, junk item ids are clamped or dropped).

   STEP TYPES (def.steps[]):
     visit    { id }                   a landmark, or `cave:<caveId>`, was reached
     talk     { n, job?, npc?, unique?, not? }  talked or greeted (job title / resident id; `not` = resident id that does not count)
     friends  { n }                    n residents are Friends or better
     discover { n, kind? }             the Atlas holds n entries ('land' or 'cave')
     count    { ev, n, kind?, item? }  an event happened n times (fish, coin, swim, dance, sit, wave, buy, sell, gift, use)
     have     { item? | kind?, n, consume }  carry n of an item (or of a kind); handing in takes them when consume is true
   ========================================================================== */

const KEY = 'chilozworld.quest.v1';
export const MAX_ACTIVE = 6;
export const STEP_TYPES = ['visit', 'talk', 'friends', 'discover', 'count', 'have'];
const EVENTS = ['fish', 'coin', 'swim', 'dance', 'sit', 'wave', 'buy', 'sell', 'gift', 'use', 'junk'];
const todayNum = () => { const d = new Date(); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); };
const int = (v, lo, hi, d = lo) => { v = Math.floor(Number(v)); return Number.isFinite(v) ? Math.max(lo, Math.min(hi, v)) : d; };
const str = (v, n) => (typeof v === 'string' ? v.slice(0, n) : '');
const own = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

/* rebuilds one step; returns null when it cannot be trusted */
export function cleanStep(s) {
  if (!s || typeof s !== 'object' || !STEP_TYPES.includes(s.t)) return null;
  const o = { t: s.t, n: int(s.n, 1, 99, 1), text: str(s.text, 110) };
  if (s.t === 'visit') { o.id = str(s.id, 40); if (!o.id) return null; o.n = 1; }
  if (s.t === 'talk') { if (s.job) o.job = str(s.job, 30); if (s.npc) o.npc = str(s.npc, 40); if (s.unique) o.unique = 1; if (s.not) o.not = str(s.not, 40); }
  if (s.t === 'discover' && (s.kind === 'land' || s.kind === 'cave')) o.kind = s.kind;
  if (s.t === 'count') { if (!EVENTS.includes(s.ev)) return null; o.ev = s.ev; if (s.kind) o.kind = str(s.kind, 12); if (s.item) o.item = str(s.item, 30); }
  if (s.t === 'have') { if (s.item) o.item = str(s.item, 30); else if (s.kind) o.kind = str(s.kind, 12); else return null; o.consume = s.consume ? 1 : 0; }
  return o;
}

export function cleanDef(d, isItem = () => true) {
  if (!d || typeof d !== 'object') return null;
  const id = str(d.id, 60), title = str(d.title, 60); if (!id || !title) return null;
  const steps = (Array.isArray(d.steps) ? d.steps : []).slice(0, 6).map(cleanStep).filter(Boolean); if (!steps.length) return null;
  const r = d.reward && typeof d.reward === 'object' ? d.reward : {}, items = {};
  if (r.items && typeof r.items === 'object') Object.keys(r.items).slice(0, 6).forEach(k => { if (isItem(k)) items[k] = int(r.items[k], 1, 20); });
  return { id, title, giver: str(d.giver, 40), giverName: str(d.giverName, 40), kind: d.kind === 'favour' ? 'favour' : 'story', offer: str(d.offer, 260), thanks: str(d.thanks, 220),
    steps, reward: { k: int(r.k, 0, 2000, 0), items, rel: int(r.rel, 0, 8, 0) } };
}

export function createQuestLog({ storage = null, getSlot = () => 'guest', now = todayNum, isItem = () => true } = {}) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  let slot = getSlot() || 'guest';
  const blank = () => ({ v: 1, active: [], done: {}, favDay: {}, found: {}, ranks: 0, stats: { done: 0, favours: 0 } });
  let S = blank(); const listeners = {};
  const on = (ev, fn) => { (listeners[ev] = listeners[ev] || []).push(fn); };
  const emit = (ev, d) => (listeners[ev] || []).slice().forEach(fn => { try { fn(d); } catch (e) { console.warn('[quests]', ev, e); } });
  const key = () => KEY + '.' + slot;

  const clean = j => {
    const o = blank(); if (!j || typeof j !== 'object') return o;
    (Array.isArray(j.active) ? j.active : []).slice(0, MAX_ACTIVE).forEach(a => {
      const def = a && cleanDef(a.def, isItem); if (!def || o.active.some(q => q.def.id === def.id)) return;
      const p = def.steps.map((s, i) => int(a.p && a.p[i], 0, s.n, 0)), seen = {};
      if (a.seen && typeof a.seen === 'object') Object.keys(a.seen).slice(0, 8).forEach(k => { if (Array.isArray(a.seen[k])) seen[k] = a.seen[k].slice(0, 40).map(x => str(x, 40)); });
      o.active.push({ def, p, seen, day: int(a.day, 0, 99999999, 0), tracked: a.tracked ? 1 : 0 });
    });
    ['done', 'favDay', 'found'].forEach(k => { if (j[k] && typeof j[k] === 'object') Object.keys(j[k]).slice(0, 400).forEach(id => { o[k][str(id, 60)] = int(j[k][id], 0, 99999999, 0); }); });
    o.ranks = int(j.ranks, 0, 20, 0); o.stats.done = int(j.stats && j.stats.done, 0, 99999, 0); o.stats.favours = int(j.stats && j.stats.favours, 0, 99999, 0);
    return o;
  };
  const load = () => { try { S = clean(JSON.parse((store && store.getItem(key())) || 'null')); } catch (_) { S = blank(); } };
  const save = () => { try { store && store.setItem(key(), JSON.stringify(S)); } catch (_) { /* private mode: it still works for this visit */ } };
  load();

  const rec = id => S.active.find(q => q.def.id === id) || null;
  const stepDone = (q, i) => q.p[i] >= q.def.steps[i].n;
  const ready = q => q.def.steps.every((s, i) => stepDone(q, i));
  const firstOpen = q => q.def.steps.findIndex((s, i) => !stepDone(q, i));

  /* ---------- accepting ---------- */
  function canAccept(def) {
    if (!def) return { ok: false, reason: 'No such quest.' };
    if (rec(def.id)) return { ok: false, reason: 'You already have that one.' };
    if (def.kind === 'story' && own(S.done, def.id)) return { ok: false, reason: 'You already finished that one.' };
    if (S.active.length >= MAX_ACTIVE) return { ok: false, reason: 'Your log is full (' + MAX_ACTIVE + '). Finish or drop one first.' };
    return { ok: true };
  }
  function accept(rawDef) {
    const def = cleanDef(rawDef, isItem), c = canAccept(def); if (!c.ok) return c;
    const q = { def, p: def.steps.map(() => 0), seen: {}, day: now(), tracked: S.active.some(x => x.tracked) ? 0 : 1 };
    S.active.push(q); save(); emit('accept', { q }); return { ok: true, q };
  }
  function abandon(id) {
    const i = S.active.findIndex(q => q.def.id === id); if (i < 0) return false;
    const q = S.active.splice(i, 1)[0]; if (q.tracked && S.active[0]) S.active[0].tracked = 1; save(); emit('abandon', { q }); return true;
  }
  function track(id) { const q = rec(id); if (!q) return false; S.active.forEach(x => { x.tracked = x === q ? 1 : 0; }); save(); emit('track', { q }); return true; }
  const tracked = () => S.active.find(q => q.tracked) || S.active[0] || null;

  /* ---------- events ---------- */
  function setP(q, i, v) { const s = q.def.steps[i], before = q.p[i]; q.p[i] = Math.max(before, Math.min(s.n, v)); return q.p[i] !== before; }
  /* type: 'visit' | 'talk' | 'friends' | 'discover' | 'count'  (+ data). Returns the quests whose steps moved. */
  function event(type, data = {}) {
    const moved = [];
    S.active.forEach(q => q.def.steps.forEach((s, i) => {
      if (stepDone(q, i)) return; let ch = false;
      if (s.t === 'visit' && type === 'visit' && data.id === s.id) ch = setP(q, i, 1);
      else if (s.t === 'talk' && type === 'talk') {
        if ((s.job && data.job !== s.job) || (s.npc && data.id !== s.npc) || (s.not && data.id === s.not)) return;
        if (s.unique) { const k = 's' + i, seen = q.seen[k] = q.seen[k] || []; if (seen.includes(data.id)) return; seen.push(str(data.id, 40)); }
        ch = setP(q, i, q.p[i] + 1);
      }
      else if (s.t === 'friends' && type === 'friends') ch = setP(q, i, int(data.count, 0, 99, 0));
      else if (s.t === 'discover' && type === 'discover') ch = setP(q, i, int(s.kind ? data.counts && data.counts[s.kind] : data.count, 0, 999, 0));
      else if (s.t === 'count' && type === 'count' && data.ev === s.ev) {
        if (s.kind && data.kind !== s.kind) return; if (s.item && data.id !== s.item) return;
        ch = setP(q, i, q.p[i] + int(data.n, 1, 99, 1));
      }
      if (ch) { if (!moved.includes(q)) moved.push(q); emit('step', { q, i, step: s, done: stepDone(q, i) }); }
    }));
    if (moved.length) { save(); moved.forEach(q => emit(ready(q) ? 'ready' : 'progress', { q })); }
    return moved;
  }
  /* "have" steps follow the bag: call whenever the bag changes. `count(step)` returns how many the player carries. */
  function syncBag(count) {
    let changed = false;
    S.active.forEach(q => q.def.steps.forEach((s, i) => {
      if (s.t !== 'have') return; const have = Math.max(0, Math.min(s.n, int(count(s), 0, 9999, 0)));
      if (have !== q.p[i]) { q.p[i] = have; changed = true; }
    }));
    if (changed) { save(); emit('bag', {}); }
    return changed;
  }

  /* ---------- finishing ---------- */
  /* services: { money:{add}, bag:{add,remove,room,count}, takeStep(step)->bool }  Returns { ok, reward } or { ok:false, reason }. Nothing is taken when it cannot all be given. */
  function complete(id, { money, bag, countFor }) {
    const q = rec(id); if (!q) return { ok: false, reason: 'You are not on that quest.' };
    if (!ready(q)) return { ok: false, reason: 'You are not finished yet.' };
    const need = q.def.steps.filter(s => s.t === 'have' && s.consume);
    for (const s of need) if (countFor(s) < s.n) return { ok: false, reason: 'You no longer have what they asked for.' };
    const items = Object.keys(q.def.reward.items);
    /* the reward must fit: handing in frees room first, so check after counting what leaves the bag */
    const freed = {}; need.forEach(s => { if (s.item) freed[s.item] = (freed[s.item] || 0) + s.n; });
    for (const it of items) { const want = q.def.reward.items[it]; if (bag.room(it, want) < want && !(freed[it] >= want)) return { ok: false, reason: 'Your bag is too full to carry the reward. Make some room first.' }; }
    need.forEach(s => takeStep(bag, s));
    if (q.def.reward.k) money.add(q.def.reward.k, 'quest:' + q.def.id);
    const given = {}; items.forEach(it => { const n = bag.add(it, q.def.reward.items[it]); if (n) given[it] = n; });
    S.active.splice(S.active.indexOf(q), 1); if (!S.active.some(x => x.tracked) && S.active[0]) S.active[0].tracked = 1;
    S.done[q.def.id] = now(); S.stats.done++; if (q.def.kind === 'favour') { S.stats.favours++; if (q.def.giver) S.favDay[q.def.giver] = now(); }
    save(); emit('complete', { q });
    return { ok: true, reward: { k: q.def.reward.k, items: given, rel: q.def.reward.rel }, q };
  }
  function takeStep(bag, s) {
    if (s.item) { bag.remove(s.item, s.n); return; }
    let left = s.n; (bag.list ? bag.list() : []).forEach(e => { if (left > 0 && e.item && e.item.kind === s.kind) { const t = Math.min(left, e.n); bag.remove(e.id, t); left -= t; } });
  }

  /* ---------- the Atlas ---------- */
  const entry = id => !id.startsWith('bonus:');                   // 'bonus:<cave>' marks a paid cave bonus; it is not an Atlas entry
  const foundCount = kind => Object.keys(S.found).filter(id => entry(id) && (!kind || (kind === 'cave') === id.startsWith('cave:'))).length;
  const discover = id => { id = str(id, 60); if (!id || own(S.found, id)) return false; S.found[id] = now(); save(); return true; };
  const hasFound = id => own(S.found, id);
  const counts = () => ({ land: foundCount('land'), cave: foundCount('cave') });

  /* the player changed (sign-in / sign-out): save the old log and load the new one */
  function update() { const n = getSlot() || 'guest'; if (n === slot) return false; save(); slot = n; load(); emit('slot', { slot }); return true; }
  const favouriteDoneToday = npcId => S.favDay[npcId] === now();
  const doneCountFor = npcId => Object.keys(S.done).filter(id => id.startsWith('fav:' + npcId + ':')).length;

  return { on, accept, abandon, track, tracked, canAccept, event, syncBag, complete, ready, stepDone, firstOpen, rec, update, save, discover, hasFound, counts,
    favouriteDoneToday, doneCountFor, active: () => S.active, state: () => JSON.parse(JSON.stringify(S)), isDone: id => own(S.done, id), foundIds: () => Object.keys(S.found),
    rank: () => S.ranks, setRank: n => { S.ranks = int(n, 0, 20, 0); save(); }, slot: () => slot, reload: load };
}
