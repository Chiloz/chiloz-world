/* ==========================================================================
   dialogue.js — Gameplay Phase 2: NPC dialogue and social interactions.

   Sits ON TOP of talk.js (the free-text AI chat stays exactly as it was) and plugs into the Universal Interaction Framework (interact.js):
     - RELATIONSHIPS: every resident has an affinity with you (Stranger -> Acquaintance -> Friend -> Close friend), saved per signed-in player on this
       device. Talking, greeting, compliments and jokes earn points; at most DAILY_CAP a day per resident, so it cannot be farmed.
     - TOPICS: tappable choices in the conversation sheet, in groups: Ask (town, directions, work, news), Chat (compliment, joke, walk with me), Favour.
       They cost no AI quota, answer instantly in character, and some unlock with friendship (a friend tells you where a coin glints).
     - GREET: the framework's second action on a resident (Shift+E / tap): a wave and a line, no sheet, one affinity point a day.
   FUTURE PHASES REGISTER TOPICS, no edits here:
     dialogue.topics.add({ id, group: 'ask' | 'chat' | 'favour' | 'shop', label, minLevel, when(ctx), run(ctx) -> { say, mood, action, gain, flag } })
       Phase 3 adds 'shop' topics (browse, buy, sell) and a 'gift' topic; Phase 4 adds quest offers / hand-ins under 'favour'. ctx carries services.
     dialogue.on('topic' | 'level' | 'greet' | 'open' | 'close', fn)    quests listen here ("talk to Ravi", "become friends with 3 residents").
   Everything shown is placed with textContent only.
   ========================================================================== */
import { LEVELS, levelFor, DAILY_CAP, PLACES, directions, compass, metres, TOWN_FACTS, RUMOURS, JOKES, COMPLIMENTS, SOCIAL_NO } from './dialoguedata.js';
export { LEVELS, levelFor, DAILY_CAP };

const KEY = 'chilozworld.rel.v1';
const today = () => { const d = new Date(); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); };
const pick = a => a[(Math.random() * a.length) | 0];
const hash = s => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; };

/* ---------------------------------------------------------------- relationships (pure: tools/dialoguetest.mjs) ---------------------------------------------------------------- */
export function createRelationships({ storage = null, uid = () => 'solo', now = today } = {}) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  const all = () => { try { return JSON.parse((store && store.getItem(KEY)) || '{}') || {}; } catch (_) { return {}; } };
  const save = o => { try { store && store.setItem(KEY, JSON.stringify(o)); } catch (_) { /* private mode: still works for this visit */ } };
  const blank = () => ({ p: 0, t: 0, day: 0, today: 0, last: '', f: {} });
  const get = id => { const r = (all()[uid()] || {})[id]; return Object.assign(blank(), r && typeof r === 'object' ? r : {}); };
  const put = (id, r) => { const a = all(), u = uid(); a[u] = a[u] || {}; a[u][id] = r; save(a); };
  /* add `n` points (clamped by the daily cap); returns { gained, level, up } */
  function add(id, n) {
    const r = get(id), d = now(); if (r.day !== d) { r.day = d; r.today = 0; }
    const before = levelFor(r.p), g = Math.max(0, Math.min(n, DAILY_CAP - r.today));
    r.p = Math.min(100, r.p + g); r.today += g; put(id, r);
    const after = levelFor(r.p); return { gained: g, level: after, up: after.id > before.id, points: r.p };
  }
  const level = id => levelFor(get(id).p);
  const flag = (id, k, v = 1) => { const r = get(id); r.f[k] = v; put(id, r); };
  const note = (id, patch) => { const r = get(id); Object.assign(r, patch); put(id, r); };
  const friends = () => Object.entries(all()[uid()] || {}).filter(([, r]) => r && levelFor(r.p).id >= 2).length;
  return { get, add, level, flag, note, friends, forget: id => { const a = all(), u = uid(); if (a[u]) { delete a[u][id]; save(a); } } };
}

/* ---------------------------------------------------------------- topics ---------------------------------------------------------------- */
const personality = t => (t && t.social > 0.7 ? 'cheeky' : t && t.social < 0.4 ? 'shy' : 'warm');
const ago = c => ({ say: c });

export function builtinTopics() {
  const T = [];
  T.push({ id: 'town', group: 'ask', label: 'Tell me about the town', run: () => ({ say: pick(TOWN_FACTS), mood: 'happy' }) });
  T.push({ id: 'news', group: 'ask', label: 'Heard any news?', run: c => {
    const f = c.npc.friends && c.npc.friends.length ? c.npc.friends : null;
    const pool = RUMOURS.slice(); if (f) pool.push(`${pick(f)} and I were chatting by the water yesterday. Gossip, mostly, but nice gossip.`);
    return { say: pick(pool), mood: 'curious' };
  } });
  T.push({ id: 'work', group: 'ask', label: 'How is work?', when: c => !!c.npc.job, run: c => ({ say: `I am working as the ${c.npc.job} today. ${c.npc.hello || 'Come say hello any time.'}`, mood: 'happy' }) });
  T.push({ id: 'where', group: 'ask', label: 'Where is…?', sub: 'where', run: () => null });
  T.push({ id: 'shiny', group: 'ask', label: 'Seen anything shiny?', minLevel: 2, hint: 'Friends only', when: c => !!(c.services.quests && c.services.quests.nearestCoin), run: c => {
    const k = c.services.quests.nearestCoin(c.player.x, c.player.z);
    if (!k) return { say: 'Not a thing left! You have been busy collecting, have you not?', mood: 'happy' };
    const d = Math.round(metres(c.player.x, c.player.z, k.x, k.z) / 10) * 10;
    return { say: `Between you and me, something gold glinted ${compass(c.player.x, c.player.z, k.x, k.z)} of here, maybe ${Math.max(10, d)} m away${k.place ? ', near ' + k.place : ''}. Do not tell anyone!`, mood: 'excited', gain: 1 };
  } });
  T.push({ id: 'compliment', group: 'chat', label: 'Pay a compliment', run: c => {
    if (c.rel.f.compDay === c.day) return { say: 'You already made my day today. Do not wear it out!', mood: 'happy' };
    return { say: pick(COMPLIMENTS[personality(c.npc.traits)]), mood: 'happy', gain: 3, flag: { compDay: c.day } };
  } });
  T.push({ id: 'joke', group: 'chat', label: 'Tell a joke', run: c => {
    if (c.rel.f.jokeDay === c.day) return { say: 'Ha, save some for tomorrow, I am out of laughs.', mood: 'neutral' };
    const j = JOKES[hash(c.npc.name + c.day) % JOKES.length], funny = (c.npc.traits && c.npc.traits.social || 0.5) + Math.random() * 0.5 > 0.7;
    return { say: `${j[0]} ${j[1]} ${funny ? '…Ha! That is terrible. I love it.' : '…Hm. I will pretend I did not hear that.'}`, mood: funny ? 'excited' : 'annoyed', gain: funny ? 3 : 1, flag: { jokeDay: c.day } };
  } });
  T.push({ id: 'walk', group: 'chat', label: 'Walk with me', minLevel: 1, hint: 'Get to know them first', run: c => ({ say: pick(['Sure, lead the way!', 'Why not? I could use the company.', 'Go on then, I will keep up.']), mood: 'happy', action: 'follow_player', gain: 1 }) });
  T.push({ id: 'stay', group: 'chat', label: 'See you around', run: () => ({ say: pick(['Tukamonana! Come by again.', 'Take care out there!', 'See you around, friend.']), mood: 'happy', action: 'wave', close: true }) });
  T.push({ id: 'gift', group: 'chat', label: 'Give a gift', when: c => !!c.services.inventory, run: c => (c.services.inventory.giveGift ? c.services.inventory.giveGift(c) : { say: 'How thoughtful!', mood: 'happy' }) });
  T.push({ id: 'favour', group: 'favour', label: 'Anything I can help with?', minLevel: 1, hint: 'Get to know them first', when: c => !!c.services.quests && !!c.services.quests.offerFor, run: c => c.services.quests.offerFor(c) || { say: 'Nothing right now, but thank you for asking.', mood: 'happy' } });
  return T;
}

/* ---------------------------------------------------------------- the engine (UI side) ---------------------------------------------------------------- */
export function createDialogue({ talk, npcs, I = null, getWorld = () => ({}), getPlayer, getPlayerName = () => 'Traveller', uid = () => 'solo', services = {}, toast = () => {} }) {
  const rels = createRelationships({ uid });
  const topics = builtinTopics(); const listeners = {};
  const on = (ev, fn) => { (listeners[ev] = listeners[ev] || []).push(fn); };
  const emit = (ev, d) => (listeners[ev] || []).forEach(fn => { try { fn(d); } catch (e) { console.warn('[dialogue]', ev, e); } });
  const idOf = info => talk.idOf(info);
  let cur = null;                                           // { agent, info, id, view }
  const ctxFor = () => { const info = cur.info, r = rels.get(cur.id); return { npc: info, agent: cur.agent, rel: r, level: levelFor(r.p), day: today(), world: getWorld(), player: Object.assign({ name: getPlayerName() }, getPlayer()), places: PLACES, services, dialogue: api }; };
  const avail = (group, c) => topics.filter(t => t.group === group && (!t.when || t.when(c)));

  function headLine() { const l = levelFor(rels.get(cur.id).p); talk.setSub((cur.info.species === 'bunny' ? 'Rabbit' : 'Penguin') + (cur.info.sex === 'f' ? ' · she' : ' · he') + (l.hearts ? ' · ' + l.hearts + ' ' + l.name : ' · New face')); }

  function chipsFor(view) {
    const c = ctxFor(), back = { label: '‹ Back', fn: () => show(view === 'where' ? 'ask' : 'top'), cls: 'back' };
    if (view === 'top') {
      const l = [{ label: 'Ask…', fn: () => show('ask') }, { label: 'Chat…', fn: () => show('chat') }];
      if (avail('favour', c).length) l.push({ label: 'Favour…', fn: () => show('favour') });
      if (avail('shop', c).length) l.push({ label: 'Shop…', fn: () => show('shop') });
      l.push({ label: 'Bye!', fn: () => runTopic(topics.find(t => t.id === 'stay')) });
      return l;
    }
    if (view === 'where') return [back].concat(PLACES.map(p => ({ label: p.name.replace(/^the /, ''), fn: () => say('Where is ' + p.name + '?', { say: directions(p, c.player.x, c.player.z), mood: 'happy' }, null) })));
    return [back].concat(avail(view, c).map(t => {
      const locked = (t.minLevel || 0) > c.level.id;
      return { label: (locked ? '🔒 ' : '') + t.label, title: locked ? (t.hint || 'Not yet') : '', disabled: false, fn: () => runTopic(t) };
    }));
  }
  function show(view) { cur.view = view; talk.setChips(chipsFor(view)); }

  /* a player line, then the resident's structured answer (a short natural pause, like the AI path) */
  function say(playerText, r, topic) {
    if (!cur) return; talk.playerSays(playerText);
    const gain = r.gain || 0; let res = null;
    if (gain) res = rels.add(cur.id, gain);
    if (r.flag) { const rr = rels.get(cur.id); Object.assign(rr.f, r.flag); rels.note(cur.id, { f: rr.f }); }
    if (topic) rels.note(cur.id, { last: topic.id, t: rels.get(cur.id).t });
    talk.deliver({ say: r.say, mood: r.mood || 'neutral', action: r.action || 'none' }, () => {
      if (!cur) return;
      headLine(); if (gain) talk.setStatus(res.gained ? '♥ +' + res.gained + ' with ' + cur.info.name : 'They have given you all the warmth they have for today. Come back tomorrow.');
      if (res && res.up) { talk.setStatus('You and ' + cur.info.name + ' are now ' + (res.level.id >= 3 ? 'close friends' : res.level.id === 2 ? 'friends' : 'acquaintances') + '! ♥'); emit('level', { npc: cur.info, level: res.level }); }
      if (r.close) setTimeout(() => talk.close(), 1500);
      if (topic) emit('topic', { npc: cur.info, topic: topic.id, level: levelFor(rels.get(cur.id).p).id });
    });
  }
  function runTopic(t) {
    if (!t || !cur) return; const c = ctxFor();
    if (t.sub) { show(t.sub); return; }
    if ((t.minLevel || 0) > c.level.id) { say(t.label, { say: pick(SOCIAL_NO), mood: 'neutral' }, null); return; }
    const gate = I && I.checkGates ? I.checkGates(c) : true; if (gate !== true) { say(t.label, { say: String(gate), mood: 'neutral' }, null); return; }
    let r; try { r = t.run(c); } catch (e) { console.warn('[dialogue] topic', t.id, e); r = null; }
    if (!r) r = { say: 'Hm, I lost my train of thought. Ask me again?', mood: 'curious' };
    say(t.label, r, t);
  }

  /* ---- hooks into talk.js ---- */
  talk.hooks.open = (agent, info) => {
    cur = { agent, info, id: idOf(info), view: 'top' };
    const r = rels.add(cur.id, 1); rels.note(cur.id, { t: rels.get(cur.id).t + 1 });
    show('top'); headLine(); if (r.up) emit('level', { npc: info, level: r.level }); emit('open', { npc: info });
  };
  talk.hooks.close = () => { if (cur) emit('close', { npc: cur.info }); cur = null; };
  talk.hooks.opening = (info, first) => {                                                // a friend remembers you
    const r = rels.get(idOf(info)), l = levelFor(r.p); if (info.job || r.t < 1) return null;
    const topic = topics.find(t => t.id === r.last), name = getPlayerName();
    const line = l.id >= 3 ? `${name}! My favourite person in the valley. How have you been?` : l.id === 2 ? `Muli shani, ${name}! Good to see you again.` : `Oh, hello again, ${name}.`;
    return { say: line + (topic && topic.group !== 'chat' && Math.random() < 0.4 ? ' Last time we talked about ' + topic.label.toLowerCase().replace(/[?…]/g, '') + '.' : ''), mood: 'happy' };
  };

  /* ---- the framework's quick "Greet" ---- */
  const greetSeen = {};
  function greet(agent) {
    const info = npcs.info(agent); if (!info) return; const id = idOf(info), r = rels.get(id), l = levelFor(r.p), name = getPlayerName();
    const line = l.id >= 3 ? `${name}! Always a pleasure.` : l.id === 2 ? `Muli shani, ${name}!` : l.id === 1 ? `Hello again, ${name}.` : pick(['Hello there!', 'Muli shani!', 'Good to see a new face.']);
    npcs.act(agent, 'wave'); npcs.speak(agent, line, 'happy');
    const first = r.day !== today() || greetSeen[id] !== today(); greetSeen[id] = today();
    const res = first ? rels.add(id, 1) : { gained: 0, up: false };
    toast(res.gained ? 'You greeted ' + info.name + '  ♥ +1' : 'You greeted ' + info.name, 2.2);
    if (res.up) { toast('You and ' + info.name + ' are now ' + res.level.name.toLowerCase() + 's! ♥', 3.5); emit('level', { npc: info, level: res.level }); }
    emit('greet', { npc: info });
  }

  const api = { topics: { add: t => { topics.push(t); return t; }, remove: id => { const i = topics.findIndex(t => t.id === id); if (i >= 0) topics.splice(i, 1); }, list: () => topics.map(t => ({ id: t.id, group: t.group, minLevel: t.minLevel || 0 })) },
    rels, on, greet, start: (npc) => talk.open(npc), level: id => rels.level(id), friends: () => rels.friends(), state: () => cur && { id: cur.id, view: cur.view, level: levelFor(rels.get(cur.id).p).name },
    run: id => runTopic(topics.find(t => t.id === id)), show, PLACES };
  return api;
}
