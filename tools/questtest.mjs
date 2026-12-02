/* questtest.mjs — Gameplay Phase 4, pure logic (no browser): quest log, steps, rewards, saving, Atlas, content checks.  node tools/questtest.mjs */
import { createQuestLog, cleanDef, MAX_ACTIVE } from '../public/questengine.js';
import { LANDMARKS, LAND, CAVE_ROOMS, ATLAS_TOTAL, RANKS, rankFor, STORIES, storyDefs, favourFor, storyFor, storyLocked, nearestUnfound } from '../public/questdata.js';
import { ITEMS } from '../public/inventorydata.js';
import { createInventory } from '../public/inventory.js';
import { TERRAIN_HOLES } from '../public/layout.js';
let pass = 0, fail = 0; const ok = (c, m, x) => { if (c) { pass++; console.log('  ok   ' + m); } else { fail++; console.log('  FAIL ' + m + (x ? ' ' + x : '')); } };
const mem = () => { const o = {}; return { getItem: k => (k in o ? o[k] : null), setItem: (k, v) => { o[k] = String(v); }, raw: o }; };
const isItem = id => !!ITEMS[id];

console.log('content');
ok(LANDMARKS.length >= 20 && new Set(LANDMARKS.map(l => l.id)).size === LANDMARKS.length, LANDMARKS.length + ' landmarks with unique ids');
ok(LANDMARKS.every(l => Number.isFinite(l.x) && Number.isFinite(l.z) && l.r > 0 && l.k > 0 && l.name && l.lore && l.region), 'every landmark has a position, radius, reward, name, lore and region');
ok(LANDMARKS.every(l => !l.item || Object.keys(l.item).every(isItem)), 'landmark item rewards are real items');
ok(CAVE_ROOMS.length === 13 && CAVE_ROOMS.every(r => r.id.startsWith('cave:') && r.name && r.k > 0), 'cave rooms: ' + CAVE_ROOMS.length + ' (4 + 4 + 4 + the hidden grotto)');
ok(CAVE_ROOMS.every(r => !r.item || Object.keys(r.item).every(isItem)), 'cave item rewards are real items');
ok(ATLAS_TOTAL === LANDMARKS.length + CAVE_ROOMS.length && RANKS[RANKS.length - 1].at <= ATLAS_TOTAL, 'the top rank (' + RANKS[RANKS.length - 1].at + ') can be reached with ' + ATLAS_TOTAL + ' entries');
ok(rankFor(0) === 0 && rankFor(4) === 1 && rankFor(ATLAS_TOTAL) === RANKS.length - 1, 'rankFor follows the thresholds');
ok(RANKS.every((r, i) => i === 0 || r.at > RANKS[i - 1].at), 'ranks ascend');
ok(!LANDMARKS.some(l => TERRAIN_HOLES.some(h => l.x > h.x0 && l.x < h.x1 && l.z > h.z0 && l.z < h.z1)), 'no landmark centre sits over a pool');
ok(LAND.summit.minY > 100 && LAND.summit.k >= 100, 'the summit needs real height and pays the most');
const ids = STORIES.map(s => s.id);
ok(new Set(ids).size === ids.length, STORIES.length + ' stories with unique ids');
ok(STORIES.every(s => cleanDef(storyDefs.find(d => d.id === 'story:' + s.id), isItem)), 'every story passes the same cleaning as a saved quest');
ok(STORIES.every(s => (s.requires || []).every(r => ids.includes(r))), 'story prerequisites exist');
ok(STORIES.every(s => s.steps.every(st => st.t !== 'visit' || LAND[st.id] || st.id.startsWith('cave:'))), 'visit steps point at real landmarks or caves');
ok(STORIES.every(s => s.steps.every(st => st.t !== 'have' || !st.item || ITEMS[st.item])), 'have steps ask for real items');
ok(STORIES.every(s => s.steps.every(st => st.t !== 'discover' || st.n <= (st.kind === 'cave' ? CAVE_ROOMS.length : st.kind === 'land' ? LANDMARKS.length : ATLAS_TOTAL))), 'discover steps can be reached');
const JOBS = ['Receptionist', 'Doorman', 'Bartender', 'Head chef', 'Waiter', 'Spa therapist', 'Gym trainer', 'Housekeeper', 'Butler', 'Lifeguard', 'Pool waiter', 'Gardener'];
ok(STORIES.every(s => JOBS.includes(s.giver)), 'every story giver is a real hotel job title');
ok(STORIES.every(s => s.steps.every(st => st.t !== 'talk' || !st.job || JOBS.includes(st.job))), 'talk steps name real jobs');
let worst = 0; for (let i = 0; i < 60; i++) for (let c = 0; c < 10; c++) { const f = favourFor({ id: 'p-' + i, name: 'N' + i }, c); if (!f || !cleanDef(f, isItem)) worst++; }
ok(worst === 0, 'all 600 generated favours (60 residents x 10 rounds) are valid and pass cleaning');
const kinds = new Set(); for (let i = 0; i < 60; i++) kinds.add(favourFor({ id: 'p-' + i, name: 'N' }, 0).steps[0].t + (favourFor({ id: 'p-' + i, name: 'N' }, 0).steps[0].ev || ''));
ok(kinds.size >= 4, 'favours vary (' + [...kinds].join(', ') + ')');
ok(JSON.stringify(favourFor({ id: 'x', name: 'A' }, 3)) === JSON.stringify(favourFor({ id: 'x', name: 'A' }, 3)), 'the same resident and round always give the same favour');
{ let bad = 0; for (let i = 0; i < 60; i++) { const f = favourFor({ id: 'p-' + i, name: 'N' }, 0); if (f.steps[0].t === 'have' && f.steps[0].item && !(ITEMS[f.steps[0].item].buy > 0)) bad++; } ok(bad === 0, 'favour items can be bought somewhere'); }
ok(storyFor('Receptionist', 0, () => false, () => false).id === 'story:welcome', 'the Receptionist starts with Welcome to Samfya');
ok(storyFor('Receptionist', 1, id => id === 'story:welcome', () => false).id === 'story:tour', 'then the Kopala Tour (needs Acquaintance and Welcome)');
ok(storyFor('Receptionist', 0, id => id === 'story:welcome', () => false) === null && storyLocked('Receptionist', 0, id => id === 'story:welcome').id === 'tour', 'the Tour waits for friendship, and the locked line knows it');
ok(storyFor(null, 3, () => false, () => false) === null && storyFor('Waiter', 3, () => false, () => false) === null, 'no job or no story: no offer');
ok(nearestUnfound(() => false, LAND.city.x, LAND.city.z).id === 'city' && nearestUnfound(id => id === 'city', LAND.city.x, LAND.city.z).id !== 'city', 'nearestUnfound skips what you have found');
ok(nearestUnfound(() => true, 0, 0) === null, 'nothing left to find returns null');

console.log('log: accepting');
let day = 20261202, slot = 'u1', st = mem();
const mk = () => createQuestLog({ storage: st, getSlot: () => slot, now: () => day, isItem });
let L = mk();
const fav = (n, extra) => Object.assign({ id: 'fav:r:' + n, kind: 'favour', giver: 'r', giverName: 'Ravi', title: 'Test ' + n, steps: [{ t: 'count', ev: 'coin', n: 3, text: 'coins' }], reward: { k: 30, rel: 3 } }, extra);
ok(L.accept(fav(0)).ok && L.active().length === 1 && L.tracked().def.id === 'fav:r:0', 'accepting adds the quest and tracks the first one');
ok(!L.accept(fav(0)).ok, 'the same quest cannot be taken twice');
for (let i = 1; i < MAX_ACTIVE; i++) L.accept(fav(i));
ok(L.active().length === MAX_ACTIVE && !L.accept(fav(99)).ok, 'the log holds at most ' + MAX_ACTIVE);
ok(L.abandon('fav:r:3') && L.active().length === MAX_ACTIVE - 1 && !L.abandon('fav:r:3'), 'dropping frees a place (and only once)');
ok(!L.accept({ id: 'x', title: 'No steps', steps: [] }).ok && !L.accept(null).ok && !L.accept({ id: 'y', title: 'Bad', steps: [{ t: 'rm -rf' }] }).ok, 'quests without usable steps are refused');
L.abandon('fav:r:0'); ok(L.tracked() && L.active().some(q => q.tracked) && L.active().filter(q => q.tracked).length === 1, 'dropping the tracked quest tracks another');
L.track('fav:r:4'); ok(L.tracked().def.id === 'fav:r:4', 'track switches the tracked quest');

console.log('log: events and steps');
L = createQuestLog({ storage: mem(), getSlot: () => 'a', now: () => day, isItem });
L.accept({ id: 'story:t', kind: 'story', title: 'T', giver: 'Waiter', steps: [{ t: 'visit', id: 'summit' }, { t: 'count', ev: 'fish', n: 2, kind: 'fish' }, { t: 'talk', n: 2, unique: 1, not: 'giver', text: 'hello' }, { t: 'friends', n: 2 }, { t: 'discover', n: 3, kind: 'cave' }], reward: { k: 100, items: { crystal: 1 }, rel: 3 } });
const q = () => L.active()[0];
L.event('visit', { id: 'city' }); ok(q().p[0] === 0, 'visiting the wrong place does nothing');
L.event('visit', { id: 'summit' }); ok(q().p[0] === 1 && L.stepDone(q(), 0), 'visiting the right place completes the step');
L.event('count', { ev: 'coin', n: 1 }); ok(q().p[1] === 0, 'a different counter does nothing');
L.event('count', { ev: 'fish', n: 1, kind: 'fish' }); L.event('count', { ev: 'fish', n: 1, kind: 'junk' }); ok(q().p[1] === 1, 'kind filter: junk is not fish');
L.event('count', { ev: 'fish', n: 5, kind: 'fish' }); ok(q().p[1] === 2, 'progress never goes past n');
L.event('talk', { id: 'giver', job: 'Waiter' }); ok(q().p[2] === 0, 'the giver does not count as a new person');
L.event('talk', { id: 'a', job: '' }); L.event('talk', { id: 'a', job: '' }); ok(q().p[2] === 1, 'the same person twice counts once (unique)');
L.event('talk', { id: 'b', job: '' }); ok(q().p[2] === 2, 'a second person counts');
L.event('friends', { count: 1 }); ok(q().p[3] === 1, 'friends count follows the number');
L.event('friends', { count: 0 }); ok(q().p[3] === 1, 'progress does not go backwards if a friend count drops');
L.event('friends', { count: 5 }); ok(q().p[3] === 2, 'friends clamp at n');
L.event('discover', { count: 9, counts: { land: 9, cave: 2 } }); ok(q().p[4] === 2, 'discover(kind) reads the matching counter');
ok(!L.ready(q()) && L.firstOpen(q()) === 4, 'not ready while a step is open (first open step: ' + L.firstOpen(q()) + ')');
let readyFired = 0; L.on('ready', () => readyFired++); L.event('discover', { count: 10, counts: { land: 9, cave: 3 } });
ok(L.ready(q()) && readyFired === 1, 'ready fires once when the last step completes');
L.event('visit', { id: 'summit' }); ok(readyFired === 1, 'further events do not re-fire');

console.log('log: have steps and rewards (with the real bag)');
const inv = createInventory({ storage: mem(), getSlot: () => 'a' }); const { bag, money } = inv;
L = createQuestLog({ storage: mem(), getSlot: () => 'a', now: () => day, isItem });
const hv = { id: 'story:h', kind: 'story', title: 'H', giver: 'Gardener', steps: [{ t: 'have', item: 'mango', n: 3, consume: 1 }, { t: 'have', kind: 'fish', n: 2, consume: 1 }], reward: { k: 70, items: { flowers: 3 }, rel: 3 } };
L.accept(hv);
const cnt = s => (s.item ? bag.count(s.item) : bag.list().reduce((n, e) => n + (e.item.kind === s.kind ? e.n : 0), 0));
const done = id => L.complete(id, { money, bag, countFor: cnt });
bag.add('mango', 2); L.syncBag(cnt); ok(L.rec('story:h').p[0] === 2 && !L.ready(L.rec('story:h')), 'the bag feeds the step (2 of 3 mangoes)');
ok(!done('story:h').ok && money.balance() === 0, 'cannot hand in early; no money paid');
bag.add('mango', 1); bag.add('bream', 1); bag.add('catfish', 1); L.syncBag(cnt); ok(L.ready(L.rec('story:h')), 'mangoes and any two fish make it ready');
bag.remove('mango', 1); L.syncBag(cnt); ok(!L.ready(L.rec('story:h')), 'dropping an item un-readies the step');
bag.add('mango', 1); L.syncBag(cnt);
const r = done('story:h');
ok(r.ok && money.balance() === 70 && bag.count('flowers') === 3 && bag.count('mango') === 0 && bag.count('bream') === 0 && bag.count('catfish') === 0, 'hand-in takes the items, pays K70 and gives 3 flowers');
ok(r.reward.rel === 3 && L.active().length === 0 && L.isDone('story:h'), 'the reward reports relationship points; the quest is finished');
ok(!L.accept(hv).ok, 'a finished story cannot be taken again');
ok(!done('story:h').ok, 'cannot complete twice');
{ // a full bag stops the hand-in without taking anything
  const i2 = createInventory({ storage: mem(), getSlot: () => 'b' }), L2 = createQuestLog({ storage: mem(), getSlot: () => 'b', now: () => day, isItem });
  L2.accept({ id: 'story:f', kind: 'story', title: 'F', steps: [{ t: 'count', ev: 'coin', n: 1 }], reward: { k: 10, items: { crystal: 1 }, rel: 0 } }); L2.event('count', { ev: 'coin' });
  Object.keys(ITEMS).filter(id => ITEMS[id].buy > 0).slice(0, 24).forEach(id => i2.bag.add(id, 1));
  const res = L2.complete('story:f', { money: i2.money, bag: i2.bag, countFor: () => 0 });
  ok(!res.ok && /bag/i.test(res.reason) && i2.money.balance() === 0 && L2.active().length === 1, 'with a full bag the hand-in is refused, nothing is paid or lost');
}
{ // consuming frees room for the reward
  const i3 = createInventory({ storage: mem(), getSlot: () => 'c' }), L3 = createQuestLog({ storage: mem(), getSlot: () => 'c', now: () => day, isItem });
  Object.keys(ITEMS).filter(id => ITEMS[id].buy > 0 && id !== 'mango').slice(0, 23).forEach(id => i3.bag.add(id, 1)); i3.bag.add('mango', 1);
  L3.accept({ id: 'story:g', kind: 'story', title: 'G', steps: [{ t: 'have', item: 'mango', n: 1, consume: 1 }], reward: { k: 0, items: { mango: 1 }, rel: 0 } }); L3.syncBag(s => i3.bag.count(s.item));
  ok(L3.complete('story:g', { money: i3.money, bag: i3.bag, countFor: s => i3.bag.count(s.item) }).ok && i3.bag.count('mango') === 1, 'handing in the item frees its own slot for a reward of the same kind');
}

console.log('log: favours, days and the Atlas');
L = createQuestLog({ storage: mem(), getSlot: () => 'a', now: () => day, isItem });
L.accept(fav(0)); L.event('count', { ev: 'coin', n: 3 });
const inv2 = createInventory({ storage: mem(), getSlot: () => 'z' });
L.complete('fav:r:0', { money: inv2.money, bag: inv2.bag, countFor: () => 0 });
ok(L.favouriteDoneToday('r') && L.doneCountFor('r') === 1, 'a favour marks the resident as done for today and counts the round');
day++; ok(!L.favouriteDoneToday('r'), 'the next day they ask again');
ok(L.accept(fav(1)).ok, 'a new favour round can be accepted (favours are not one-time)');
ok(L.discover('summit') && !L.discover('summit') && L.hasFound('summit') && L.counts().land === 1, 'discover returns true once; counts land entries');
L.discover('cave:crystal:0'); L.discover('cave:crystal:1'); ok(L.counts().cave === 2 && L.counts().land === 1, 'cave entries count separately');
L.setRank(2); ok(L.rank() === 2, 'rank is stored');

console.log('saving');
st = mem(); slot = 'u1'; L = mk(); L.accept(fav(0)); L.accept(Object.assign(fav(1), { steps: [{ t: 'talk', n: 3, unique: 1, not: 'r' }] }));
L.event('count', { ev: 'coin', n: 2 }); L.event('talk', { id: 'a' }); L.discover('city'); L.setRank(1); L.track('fav:r:1');
let L2 = mk(); ok(L2.active().length === 2 && L2.rec('fav:r:0').p[0] === 2 && L2.rec('fav:r:1').p[0] === 1, 'progress survives a reload');
L2.event('talk', { id: 'a' }); ok(L2.rec('fav:r:1').p[0] === 1, 'the "already met" list survives a reload too');
ok(L2.hasFound('city') && L2.rank() === 1 && L2.tracked().def.id === 'fav:r:1', 'Atlas, rank and tracked quest survive');
slot = 'u2'; ok(L2.update() === true && L2.active().length === 0 && !L2.hasFound('city'), 'each signed-in player has their own log');
slot = 'u1'; L2.update(); ok(L2.active().length === 2 && L2.hasFound('city'), 'and switching back finds it again');
const bad = mem(); bad.setItem('chilozworld.quest.v1.u1', '{nope'); ok(createQuestLog({ storage: bad, getSlot: () => 'u1', isItem }).active().length === 0, 'corrupt storage does not crash');
const evil = mem(); evil.setItem('chilozworld.quest.v1.u1', JSON.stringify({ v: 1, active: [{ def: { id: 'e', title: '<img src=x onerror=alert(1)>'.repeat(30), kind: 'story', steps: [{ t: 'count', ev: 'coin', n: 99999999 }, { t: 'zzz' }, { t: 'have', item: 'nope', n: -5, consume: 1 }], reward: { k: 9e12, items: { fake: 5, crystal: 999 }, rel: 99 } }, p: [1e9, 'x'] }], done: { a: 'x' }, found: { city: 20261202, ['k'.repeat(500)]: 1 }, ranks: 99 }));
const E = createQuestLog({ storage: evil, getSlot: () => 'u1', isItem }), eq = E.active()[0];
ok(eq && eq.def.title.length <= 60 && eq.def.steps.length === 2 && eq.def.steps[0].n === 99 && eq.def.reward.k === 2000 && !('fake' in eq.def.reward.items) && eq.def.reward.items.crystal === 20 && eq.def.reward.rel === 8 && eq.p[0] <= 99, 'hostile saved data is clamped field by field');
ok(E.rank() === 20 && Object.keys(E.state().found).every(k => k.length <= 60), 'ranks and Atlas keys are clamped');

console.log('\n' + pass + ' passed, ' + fail + ' failed');
process.exit(fail ? 1 : 0);
