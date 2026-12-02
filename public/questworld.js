/* ==========================================================================
   questworld.js — Gameplay Phase 4: Quests and Exploration, connected to the world.
   questengine.js keeps the log (pure); questdata.js holds the content (pure). This file listens to everything the earlier phases already announce and
   turns it into progress, and draws the Quests tab, the Atlas tab and the little tracker.

     LISTENS TO   inventory  add / buy / sell / gift / use / slot      -> fish caught, things bought, sold, given, used; "have" steps follow the bag
                  dialogue   open / greet / level                      -> talked to someone, made friends
                  journal    coin / swim / dance / sit / wave          -> from quests.js (Phase 7 errands)
                  position   (every 0.4 s)                             -> landmarks; the summit needs real height
                  underworld info() (every 0.4 s)                      -> which cave room you are standing in
     OFFERS       services.quests.offerFor(ctx)   -> the "Anything I can help with?" topic of the Favour… menu: hand in, remind, or offer the next quest
     ADDS         dialogue topic "Anything worth seeing?" (hint to the nearest undiscovered place, sharper the better you know them)
                  journal tabs "Quests" and "Atlas"; a tracker pill with direction and distance
     PAYS         inventory.money / inventory.bag (the same wallet and bag as the shops)
   Everything shown is placed with textContent only. Test hook: window.__questlog.
   ========================================================================== */
import { createQuestLog, MAX_ACTIVE } from './questengine.js';
import { LANDMARKS, LAND, CAVE_ROOMS, CAVE_BONUS, ATLAS_TOTAL, RANKS, rankFor, nearestUnfound, favourFor, storyFor, storyLocked } from './questdata.js';
import { ITEMS } from './inventorydata.js';
import { compass, metres } from './dialoguedata.js';
import { CAVE_SITES } from './wilds.js';
import { FALLS, HOTEL } from './config.js';
import { slug } from './talk.js';

const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const CAVE_AT = { crystal: CAVE_SITES[0], buried: CAVE_SITES[1], maw: CAVE_SITES[2], falls: { x: FALLS.x, z: FALLS.z + 6 } };
const HOTEL_AT = { x: (HOTEL.x0 + HOTEL.x1) / 2, z: (HOTEL.z0 + HOTEL.z1) / 2 };
const itemText = items => Object.keys(items || {}).map(id => (ITEMS[id] ? ITEMS[id].icon + ' ' + ITEMS[id].name : id) + (items[id] > 1 ? ' x' + items[id] : '')).join(', ');
const rewardText = r => [r.k ? 'K' + r.k : '', itemText(r.items)].filter(Boolean).join(' + ') || 'Thanks';
const where = (px, pz, t) => { const d = metres(px, pz, t.x, t.z); return (d < 12 ? 'right here' : compass(px, pz, t.x, t.z) + ' · ' + (d < 100 ? Math.round(d / 5) * 5 : Math.round(d / 10) * 10) + ' m'); };

export function createQuestWorld({ I, journal, dialogue, inventory, controls, under = null, npcs = null, host, toast = () => {}, getSlot = () => 'guest', storage = null }) {
  const bag = inventory.bag, money = inventory.money;
  const log = createQuestLog({ storage, getSlot, isItem: id => !!ITEMS[id] });
  const say = (t, s = 4.5) => toast(t, s);
  const countFor = s => (s.item ? bag.count(s.item) : bag.list().reduce((n, e) => n + (e.item && e.item.kind === s.kind ? e.n : 0), 0));
  const syncBag = () => log.syncBag(countFor);
  const underActive = () => !!(under && under.active);

  /* ---------- progress from the earlier phases ---------- */
  inventory.on('add', e => { const it = ITEMS[e.id]; if (it && it.kind === 'fish') log.event('count', { ev: 'fish', n: e.n, kind: 'fish', id: e.id }); syncBag(); });
  inventory.on('remove', syncBag); inventory.on('slot', () => { log.update(); syncBag(); friendsNow(); });
  ['buy', 'sell', 'gift', 'use'].forEach(ev => inventory.on(ev, e => log.event('count', { ev, n: e.n || 1, id: e.id })));
  journal.hooks.push((ev, by) => { if (['coin', 'swim', 'dance', 'sit', 'wave'].includes(ev)) log.event('count', { ev, n: Math.max(1, Math.floor(by || 1)) }); });
  const friendsNow = () => log.event('friends', { count: dialogue.friends() });
  const pid = n => slug(n.name, n.id);                              // a resident's stable id: their name slug (agent.id is only a list index)
  const talked = e => { if (e && e.npc) log.event('talk', { id: pid(e.npc), job: e.npc.job || '' }); };
  dialogue.on('open', e => { talked(e); friendsNow(); }); dialogue.on('greet', e => { talked(e); friendsNow(); }); dialogue.on('level', friendsNow);

  log.on('accept', e => { say('New quest: ' + e.q.def.title, 4); repaint(); });
  log.on('step', e => { if (e.done) say('Done: ' + (e.step.text || 'a step of ' + e.q.def.title), 3.2); });
  log.on('ready', e => say('Quest ready: ' + e.q.def.title + '. Return to ' + (e.q.def.giverName || ('the ' + e.q.def.giver)) + '.', 5));
  ['progress', 'ready', 'abandon', 'complete', 'bag', 'track', 'slot'].forEach(ev => log.on(ev, () => repaint()));

  /* ---------- the Atlas: landmarks by walking, cave rooms through the underworld ---------- */
  const inside = new Set(); let lastCave = '', t4 = 0;
  const reward = (k, item, why) => {
    if (k) money.add(k, why);
    const got = []; Object.keys(item || {}).forEach(id => { if (bag.add(id, item[id])) got.push(ITEMS[id].name); else say('Your bag is full, so the ' + ITEMS[id].name + ' was left behind.', 4); });
    return got;
  };
  function found(id, label, k, item, extra) {
    if (!log.discover(id)) return false;
    const got = reward(k, item, 'atlas:' + id), n = log.counts(), total = n.land + n.cave;
    say('Discovered: ' + label + '  +K' + k + (got.length ? ' + ' + got.join(', ') : '') + '  (' + total + '/' + ATLAS_TOTAL + ')' + (extra ? '\n' + extra : ''), 5.5);
    rankCheck(total); log.event('discover', { count: total, counts: n }); repaint(); return true;
  }
  function rankCheck(total) {
    const r = rankFor(total);
    while (log.rank() < r) { const next = log.rank() + 1, rk = RANKS[next]; log.setRank(next); const got = reward(rk.k, rk.item, 'rank:' + rk.name); say('New Explorer rank: ' + rk.name + '!  +K' + rk.k + (got.length ? ' + ' + got.join(', ') : ''), 6); }
  }
  function caveBonus(caveId) {
    const rooms = CAVE_ROOMS.filter(r => r.cave === caveId); if (rooms.length < 2 || !rooms.every(r => log.hasFound(r.id))) return;
    if (!log.discover('bonus:' + caveId)) return; const got = reward(CAVE_BONUS.k, CAVE_BONUS.item, 'cavebonus:' + caveId);
    say('Every room of ' + rooms[0].caveName + ' found!  +K' + CAVE_BONUS.k + (got.length ? ' + ' + got.join(', ') : ''), 6);
  }
  function scan(dt) {
    if ((t4 -= dt) > 0) return; t4 = 0.4;
    const p = controls.player;
    if (underActive()) {
      inside.clear(); const u = under.info();
      if (u && u.in && u.room >= 0) {
        const cave = u.in, room = CAVE_ROOMS.find(r => r.cave === cave && r.id === 'cave:' + cave + ':' + u.room);
        if (lastCave !== cave) { lastCave = cave; log.event('visit', { id: 'cave:' + cave }); }
        if (room) { found(room.id, room.name + ' (' + room.caveName + ')', room.k, room.item, room.line); caveBonus(cave); }
      }
      return;
    }
    lastCave = '';
    for (const l of LANDMARKS) {
      const near = Math.hypot(p.x - l.x, p.z - l.z) < l.r && (l.minY === undefined || p.y > l.minY);
      if (near && !inside.has(l.id)) { inside.add(l.id); log.event('visit', { id: l.id }); found(l.id, l.name, l.k, l.item, l.lore); }
      else if (!near && inside.has(l.id) && Math.hypot(p.x - l.x, p.z - l.z) > l.r + 4) inside.delete(l.id);
    }
  }

  /* ---------- residents: favours, stories, hints ---------- */
  const goal = q => { const i = log.firstOpen(q); return i < 0 ? null : q.def.steps[i]; };
  const stepLine = (q, s) => (s.text || 'Keep going') + (s.n > 1 ? ' (' + q.p[q.def.steps.indexOf(s)] + '/' + s.n + ')' : '');
  const doneId = id => log.isDone(id), activeId = id => !!log.rec(id);
  function offerFor(ctx) {
    const npc = Object.assign({}, ctx.npc, { id: pid(ctx.npc) }), lvl = ctx.level.id; syncBag();
    const mine = log.active().find(q => q.def.giver === npc.id || (npc.job && q.def.giver === npc.job));
    if (mine) {
      if (log.ready(mine)) {
        const r = log.complete(mine.def.id, { money, bag, countFor });
        if (!r.ok) return { say: r.reason, mood: 'neutral' };
        friendsNow(); const bits = rewardText({ k: r.reward.k, items: r.reward.items });
        say('Quest complete: ' + mine.def.title + '  +' + bits, 6);
        return { say: (mine.def.thanks || 'Thank you!') + ' (' + bits + ')', mood: 'excited', gain: r.reward.rel };
      }
      const g = goal(mine); return { say: 'Still on it? ' + (g ? stepLine(mine, g) + '.' : 'Almost there.') + ' Take your time.', mood: 'happy' };
    }
    const story = storyFor(npc.job, lvl, doneId, activeId);
    if (story) { const a = log.accept(Object.assign({ giverName: npc.name }, story)); return a.ok ? { say: story.offer, mood: 'happy', gain: 1 } : { say: a.reason, mood: 'neutral' }; }
    const lock = storyLocked(npc.job, lvl, doneId);
    if (lock) return { say: 'I might have something for you, but I would rather know you a little better first.', mood: 'curious' };
    if (log.favouriteDoneToday(npc.id)) return { say: 'You have done more than enough for me today. Come back tomorrow, I will find something.', mood: 'happy' };
    const fav = favourFor(npc, log.doneCountFor(npc.id)); if (!fav) return { say: 'Nothing right now, but thank you for asking.', mood: 'happy' };
    const a = log.accept(fav); return a.ok ? { say: fav.offer, mood: 'happy', gain: 1 } : { say: a.reason, mood: 'neutral' };
  }
  journal.offerFor = offerFor;
  dialogue.topics.add({ id: 'explore', group: 'ask', label: 'Anything worth seeing?', minLevel: 0, run: c => {
    const n = nearestUnfound(log.hasFound, c.player.x, c.player.z), lv = c.level.id;
    if (!n) return { say: 'You have seen every corner of the valley that I know about. Impressive. Have you tried the caves?', mood: 'excited', gain: 1 };
    const where2 = lv >= 2 ? ' It is ' + where(c.player.x, c.player.z, n) + ' from here.' : lv === 1 ? ' Somewhere ' + compass(c.player.x, c.player.z, n.x, n.z) + ' of here, I think.' : '';
    return { say: 'Have you been to ' + (lv >= 1 ? n.name : 'the ' + n.region + ' side of the valley') + '? ' + n.lore.split('. ')[0] + '.' + where2, mood: 'happy', gain: 1 };
  } });

  /* ---------- the Quests and Atlas tabs ---------- */
  const css = el('style'); css.textContent = `
  .qw-sec{margin:12px 0 4px;font-weight:800;font-size:13px;opacity:.85}.qw-card{margin:7px 0;padding:10px 12px;border-radius:12px;background:rgba(255,255,255,.07);border:1px solid transparent}
  .qw-card.ready{border-color:#6ce08a;background:rgba(108,224,138,.1)}.qw-card.trk{border-color:#f2b72a}.qw-t{font-weight:800}.qw-from{font-size:12px;opacity:.7}
  .qw-step{font-size:13px;margin:3px 0;opacity:.95}.qw-step.ok{opacity:.55;text-decoration:line-through}.qw-rw{font-size:12.5px;color:#ffe9ae;margin-top:4px}
  .qw-btns{display:flex;gap:6px;margin-top:6px}.qw-b{padding:5px 10px;border-radius:8px;border:1px solid var(--line);background:rgba(255,255,255,.08);color:var(--ink);font:700 12px var(--font-ui);cursor:pointer;min-height:32px}
  .qw-bar{height:6px;border-radius:3px;background:rgba(255,255,255,.15);margin:4px 0 8px}.qw-bar i{display:block;height:100%;border-radius:3px;background:#f2b72a}
  .qw-lore{font-size:12px;opacity:.7}.qw-row.dim{opacity:.5}
  .qw-trk{position:absolute;left:12px;bottom:calc(242px + env(safe-area-inset-bottom,0px));z-index:6;max-width:min(260px,calc(100% - 100px));padding:7px 12px;border-radius:12px;border:1px solid var(--line);background:rgba(10,14,26,.78);color:#fff;font:600 12px var(--font-ui);cursor:pointer;text-align:left}
  .qw-trk b{display:block;color:#ffe9ae;font-size:12.5px}.qw-trk small{opacity:.85;font-size:11.5px}.qw-trk.ready b{color:#7df0a0}
  [hidden].qw-trk{display:none}`;
  document.head.appendChild(css);
  const giverText = d => (d.giverName ? 'from ' + d.giverName : d.giver ? 'from the ' + d.giver : '');
  const p0 = () => controls.player;
  function paintQuests(box) {
    syncBag(); const act = log.active(), n = log.counts(), total = n.land + n.cave, rk = RANKS[log.rank()];
    box.appendChild(el('div', 'q-sub', 'Explorer rank: ' + rk.name + ' · ' + total + '/' + ATLAS_TOTAL + ' places found · ' + log.state().stats.done + ' quests done · ' + act.length + '/' + MAX_ACTIVE + ' active'));
    if (!act.length) box.appendChild(el('div', 'qw-card', 'No quests yet. Talk to a resident, choose Favour… and ask "Anything I can help with?". Hotel staff have longer stories once you know them better.'));
    act.forEach(q => {
      const ready = log.ready(q), card = el('div', 'qw-card' + (ready ? ' ready' : '') + (q.tracked ? ' trk' : ''));
      card.appendChild(el('div', 'qw-t', q.def.title)); card.appendChild(el('div', 'qw-from', giverText(q.def)));
      q.def.steps.forEach((s, i) => card.appendChild(el('div', 'qw-step' + (log.stepDone(q, i) ? ' ok' : ''), (log.stepDone(q, i) ? '✓ ' : '• ') + (s.text || s.t) + (s.n > 1 ? ' (' + q.p[i] + '/' + s.n + ')' : ''))));
      if (ready) card.appendChild(el('div', 'qw-from', '✔ Return to ' + (q.def.giverName || 'the ' + q.def.giver) + ' and choose Favour… → Anything I can help with?'));
      card.appendChild(el('div', 'qw-rw', 'Reward: ' + rewardText(q.def.reward)));
      const row = el('div', 'qw-btns'), tr = el('button', 'qw-b', q.tracked ? 'Tracking' : 'Track'); tr.type = 'button'; tr.onclick = () => log.track(q.def.id);
      const dr = el('button', 'qw-b', 'Drop'); dr.type = 'button'; dr.onclick = () => { if (dr.dataset.sure) log.abandon(q.def.id); else { dr.dataset.sure = '1'; dr.textContent = 'Really drop?'; } };
      row.append(tr, dr); card.appendChild(row); box.appendChild(card);
    });
  }
  function paintAtlas(box) {
    const n = log.counts(), total = n.land + n.cave, rk = rankFor(total), next = RANKS[rk + 1];
    box.appendChild(el('div', 'q-sub', 'Explorer rank: ' + RANKS[rk].name + ' · ' + total + '/' + ATLAS_TOTAL + (next ? ' · next rank "' + next.name + '" at ' + next.at : ' · every rank earned')));
    const bar = el('div', 'qw-bar'), fill = el('i'); fill.style.width = Math.round(total / ATLAS_TOTAL * 100) + '%'; bar.appendChild(fill); box.appendChild(bar);
    const regions = []; LANDMARKS.forEach(l => { if (!regions.includes(l.region)) regions.push(l.region); });
    regions.forEach(rg => {
      box.appendChild(el('div', 'qw-sec', rg));
      LANDMARKS.filter(l => l.region === rg).forEach(l => {
        const f = log.hasFound(l.id), row = el('div', 'q-row qw-row' + (f ? '' : ' dim')), left = el('div');
        left.appendChild(el('div', '', (f ? '✓ ' : '? ') + (f ? l.name : '???'))); left.appendChild(el('div', 'qw-lore', f ? l.lore : 'Not found yet. Ask residents: "Anything worth seeing?"'));
        row.append(left, el('b', '', f ? '' : 'K' + l.k)); box.appendChild(row);
      });
    });
    const caves = []; CAVE_ROOMS.forEach(r => { if (!caves.includes(r.cave)) caves.push(r.cave); });
    box.appendChild(el('div', 'qw-sec', 'The caves (' + n.cave + '/' + CAVE_ROOMS.length + ')'));
    CAVE_ROOMS.forEach(r => {
      const f = log.hasFound(r.id), row = el('div', 'q-row qw-row' + (f ? '' : ' dim')), left = el('div');
      left.appendChild(el('div', '', (f ? '✓ ' : '? ') + (f ? r.name : '???') + '  ·  ' + r.caveName)); left.appendChild(el('div', 'qw-lore', f ? r.line : 'A room nobody has told you about.'));
      row.append(left, el('b', '', f ? '' : 'K' + r.k)); box.appendChild(row);
    });
  }
  journal.addTab({ id: 'quests', label: 'Quests', paint: paintQuests, badge: () => (log.active().length ? String(log.active().length) : '') });
  journal.addTab({ id: 'atlas', label: 'Atlas', paint: paintAtlas, badge: () => { const n = log.counts(); return n.land + n.cave + '/' + ATLAS_TOTAL; } });

  /* ---------- the tracker ---------- */
  const trk = el('button', 'hud qw-trk'); trk.type = 'button'; trk.hidden = true; trk.setAttribute('aria-label', 'Open the quest log');
  const trkT = el('b'), trkS = el('small'); trk.append(trkT, trkS); host.appendChild(trk); trk.onclick = () => journal.open('quests');
  let tt = 0;
  function target(q, s) {
    if (log.ready(q)) return q.def.giver && !q.def.giverName ? HOTEL_AT : (npcs && q.def.giverName && npcs.find ? (npcs.find(q.def.giverName) || null) : null);
    if (s && s.t === 'visit') { if (s.id.startsWith('cave:')) return CAVE_AT[s.id.slice(5)] || null; return LAND[s.id] || null; }
    return null;
  }
  function paintTracker(dt) {
    if ((tt -= dt) > 0) return; tt = 0.5; const q = log.tracked(); if (!q) { trk.hidden = true; return; }
    trk.hidden = false; const ready = log.ready(q), s = goal(q); trk.classList.toggle('ready', ready);
    trkT.textContent = (ready ? '✔ ' : '📜 ') + q.def.title;
    const t = target(q, s), p = p0(), dir = t && !underActive() ? ' · ' + where(p.x, p.z, t) : '';
    trkS.textContent = (ready ? 'Return to ' + (q.def.giverName || (q.def.giver ? 'the ' + q.def.giver : 'whoever asked')) : (s ? stepLine(q, s) : '')) + dir;
  }
  let paintT = 0; function repaint() { if (journal.isOpen && journal.isOpen() && (journal.tab() === 'quests' || journal.tab() === 'atlas')) { clearTimeout(paintT); paintT = setTimeout(() => journal.open(journal.tab()), 30); } tt = 0; }

  function update(dt) { log.update(); scan(dt); paintTracker(dt); }
  friendsNow(); syncBag();
  return { log, update, offerFor, repaint, countFor, found: id => log.hasFound(id), atlas: () => ({ total: ATLAS_TOTAL, ...log.counts() }), tracker: trk };
}
