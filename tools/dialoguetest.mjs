/* dialoguetest.mjs — Gameplay Phase 2, pure logic (no browser): relationships, daily cap, levels, topics, directions, extension points.  node tools/dialoguetest.mjs */
import { createRelationships, builtinTopics, levelFor, DAILY_CAP } from '../public/dialogue.js';
import { PLACES, directions, compass, metres } from '../public/dialoguedata.js';
let pass = 0, fail = 0; const ok = (c, m, x) => { if (c) { pass++; console.log('  ok   ' + m); } else { fail++; console.log('  FAIL ' + m + (x ? ' ' + x : '')); } };
const mem = () => { const o = {}; return { getItem: k => (k in o ? o[k] : null), setItem: (k, v) => { o[k] = String(v); } }; };

console.log('relationships');
let day = 20261202, user = 'u1'; const st = mem();
const R = createRelationships({ storage: st, uid: () => user, now: () => day });
ok(R.get('ravi').p === 0 && R.level('ravi').name === 'Stranger', 'a new resident is a Stranger with 0 points');
let r = R.add('ravi', 3); ok(r.gained === 3 && R.get('ravi').p === 3, 'points are added');
r = R.add('ravi', 20); ok(r.gained === DAILY_CAP - 3 && R.get('ravi').today === DAILY_CAP, 'the daily cap stops farming (' + r.gained + ' of 20 accepted)');
ok(R.add('ravi', 5).gained === 0, 'nothing more the same day');
day++; r = R.add('ravi', 8); ok(r.gained === 8 && R.get('ravi').p === 16, 'the next day the cap resets');
ok(R.level('ravi').name === 'Acquaintance', 'level follows points (16 = Acquaintance)');
for (let i = 0; i < 3; i++) { day++; R.add('ravi', 8); }
ok(R.level('ravi').name === 'Friend' && R.get('ravi').p === 40, 'points ' + R.get('ravi').p + ' -> ' + R.level('ravi').name);
day++; r = R.add('ravi', 8); day++; r = R.add('ravi', 8); day++; r = R.add('ravi', 8);
ok(levelFor(60).name === 'Close friend' && levelFor(59).name === 'Friend' && levelFor(9).name === 'Stranger' && levelFor(10).name === 'Acquaintance', 'level thresholds 10 / 30 / 60');
ok(R.get('ravi').p <= 100, 'points are capped at 100');
const up = (() => { let d = 1; const R2 = createRelationships({ storage: mem(), uid: () => 'x', now: () => d }); R2.add('a', 8); d = 2; return R2.add('a', 2); })();
ok(up.up === true && up.level.name === 'Acquaintance', 'crossing a threshold reports a level-up');
user = 'u2'; ok(R.get('ravi').p === 0, 'each signed-in player has their own relationships');
user = 'u1'; ok(R.get('ravi').p > 0, 'and switching back finds them again');
R.flag('ravi', 'x', 5); ok(R.get('ravi').f.x === 5, 'flags persist');
ok(R.friends() === 1, 'friends() counts Friend or better (' + R.friends() + ')');
R.forget('ravi'); ok(R.get('ravi').p === 0, 'forget wipes one resident');
const bad = mem(); bad.setItem('chilozworld.rel.v1', '{not json'); ok(createRelationships({ storage: bad }).get('z').p === 0, 'corrupt storage does not crash');

console.log('topics');
const T = builtinTopics(), ids = T.map(t => t.id);
['town', 'news', 'work', 'where', 'shiny', 'compliment', 'joke', 'walk', 'stay', 'gift', 'favour'].forEach(i => ok(ids.includes(i), 'topic ' + i + ' exists'));
const base = { npc: { name: 'Ravi', traits: { social: 0.9 }, friends: ['Kofi'], job: null }, rel: { f: {} }, day: 1, player: { x: 0, z: 0 }, services: {} };
ok(T.find(t => t.id === 'work').when(base) === false && T.find(t => t.id === 'work').when({ npc: { job: 'Receptionist' } }) === true, 'work only for residents with a job');
ok(!T.find(t => t.id === 'gift').when(base) && !T.find(t => t.id === 'favour').when(base) && !T.find(t => t.id === 'shiny').when(base), 'gift / favour / shiny stay hidden until their system exists');
ok(T.find(t => t.id === 'gift').when({ services: { inventory: {} } }) === true && T.find(t => t.id === 'favour').when({ services: { quests: { offerFor() {} } } }) === true, '…and appear when Phase 3 / 4 register their service');
let a = T.find(t => t.id === 'compliment').run(base); ok(a.gain === 3 && a.flag.compDay === 1 && a.say.length > 5, 'a compliment pays 3 and sets the daily flag');
a = T.find(t => t.id === 'compliment').run(Object.assign({}, base, { rel: { f: { compDay: 1 } } })); ok(!a.gain, 'a second compliment the same day pays nothing');
a = T.find(t => t.id === 'joke').run(base); ok(a.gain >= 1 && a.flag.jokeDay === 1 && /\?/.test(a.say), 'a joke has a setup and a reaction, and pays 1-3');
a = T.find(t => t.id === 'walk').run(base); ok(a.action === 'follow_player' && T.find(t => t.id === 'walk').minLevel === 1, '"Walk with me" needs Acquaintance and sends follow_player');
a = T.find(t => t.id === 'shiny').run({ player: { x: 10, z: 10 }, services: { quests: { nearestCoin: () => ({ x: 10, z: -60, place: 'the city' }) } } });
ok(/north/.test(a.say) && /70 m/.test(a.say) && a.gain === 1, 'a friend points to the nearest coin: ' + a.say.slice(0, 80));
a = T.find(t => t.id === 'shiny').run({ player: { x: 0, z: 0 }, services: { quests: { nearestCoin: () => null } } }); ok(/busy/.test(a.say), 'no coins left is handled');
ok(T.every(t => typeof t.run === 'function' && ['ask', 'chat', 'favour'].includes(t.group)), 'every topic has a run() and a known group');

console.log('directions');
ok(compass(0, 0, 0, -50) === 'north' && compass(0, 0, 50, 0) === 'east' && compass(0, 0, 0, 50) === 'south' && compass(0, 0, -50, 0) === 'west' && compass(0, 0, 40, -40) === 'north-east', 'compass: -Z is north, +X is east');
ok(PLACES.length >= 8 && PLACES.every(p => Number.isFinite(p.x) && Number.isFinite(p.z) && p.name && p.how), 'every place has real coordinates and a description (' + PLACES.length + ')');
const city = PLACES.find(p => p.id === 'city'); const s = directions(city, 10, -60);
ok(/north/.test(s) && /about 100 m/.test(s) && /KOPALA/.test(s), 'directions read naturally: ' + s.slice(0, 70));
ok(/practically there/.test(directions(city, 10, -150)), 'standing at the place says so');
ok(PLACES.every(p => directions(p, 0, 0).length > 20), 'directions work from the origin to every place');
ok(Math.abs(metres(0, 0, 3, 4) - 5) < 1e-9, 'metres()');
console.log(fail ? `\nDIALOGUETEST: FAIL (${fail} of ${pass + fail})` : `\nDIALOGUETEST: PASS (${pass} checks)`); process.exit(fail ? 1 : 0);
