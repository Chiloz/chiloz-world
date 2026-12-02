/* ==========================================================================
   questdata.js — Gameplay Phase 4: everything the quests and the Explorer's Atlas are made of (pure data + small pure helpers; no DOM, no network).
   tools/questtest.mjs runs it in Node. Add a landmark, a story or a favour template here and nothing else needs editing.
     LANDMARKS  places that count as "discovered" when you walk up to them (position test), each with a reward and a line of lore
     CAVE_ROOMS the rooms of the four caves (underworld.js tells us which room you entered)
     RANKS      Explorer rank by number of Atlas entries; reaching one pays a reward
     STORIES    authored quests, offered by a resident with a given job (hoteljobs.js title) once you know them well enough
     favourFor  a small personal favour every other resident can ask, picked from a rotation by resident id
   ========================================================================== */
import { CITY_PAD, TOWN_PAD, SPORT_PAD, MALL, COFFEE, FIN_FOOT, CABINS } from './layout.js';
import { VILLA, HOTEL, FALLS, LAKE_F } from './config.js';
import { HOLLOW, SUMMIT, TRAIL, CAVE_SITES } from './wilds.js';
import { CAVES } from './cavemaps.js';
import { ITEMS } from './inventorydata.js';

const mid = TRAIL[Math.floor(TRAIL.length / 2)];
const cab = CABINS[1];

/* x, z, r = how close counts as "there"; k = kwacha; item = a bag reward; minY (summit only): feet must be this high */
export const LANDMARKS = [
  { id: 'city',    region: 'KOPALA',       name: 'KOPALA city centre',     x: CITY_PAD.x, z: CITY_PAD.z, r: 26, k: 10, lore: 'Fifteen buildings, five skyscrapers, one plaza. Everyone passes through here sooner or later.' },
  { id: 'tower',   region: 'KOPALA',       name: 'FIN TOWER',              x: FIN_FOOT.x, z: FIN_FOOT.z, r: 34, k: 15, lore: 'The newest and tallest landmark in the valley. The entrance faces north, towards the plaza.' },
  { id: 'town',    region: 'Mini Town',    name: 'Mini Town',              x: TOWN_PAD.x, z: TOWN_PAD.z, r: 42, k: 10, lore: 'A school, a clinic, a bank, a library and a market on a grid of quiet streets.' },
  { id: 'mall',    region: 'Riverdale',    name: 'Riverdale Mall',         x: MALL.land.x, z: MALL.land.z, r: 36, k: 10, lore: 'Thirty-odd shops, a cinema and a dome. The car park is the quiet part.' },
  { id: 'pitch',   region: 'Riverdale',    name: 'The football pitch',     x: SPORT_PAD.x, z: SPORT_PAD.z, r: 40, k: 10, lore: 'Floodlit and freshly marked. Somebody always has a ball.' },
  { id: 'coffee',  region: 'Samfya',       name: 'The Daily Cup',          x: COFFEE.x, z: COFFEE.z, r: 22, k: 10, lore: 'Best coffee in the valley, a short walk from the beach road.' },
  { id: 'hotel',   region: 'Samfya',       name: 'JOKACHI Grand hotel',    x: (HOTEL.x0 + HOTEL.x1) / 2, z: (HOTEL.z0 + HOTEL.z1) / 2, r: 44, k: 15, lore: 'Five stars, a spa, a gym, a rooftop and a very polite doorman.' },
  { id: 'oldhouse', region: 'Samfya',      name: 'The old house',          x: 135, z: 5, r: 18, k: 10, lore: 'The first house in the valley. Still has its original front door.' },
  { id: 'villa',   region: 'The Villa',    name: 'The Villa',              x: VILLA.x, z: VILLA.z, r: 36, k: 20, lore: 'Two floors, a pool and an aquarium with a sea bunny. Owners only, but the view from the road is free.' },
  { id: 'park',    region: 'The Park',     name: 'The park and lake',      x: 20, z: 225, r: 46, k: 10, lore: 'Ducks, benches and a lake that is better at being a lake than most.' },
  { id: 'cabins',  region: 'The Woods',    name: 'The woodland cabins',    x: cab.x, z: cab.z, r: 30, k: 15, lore: 'A scatter of cabins in the north-west woods. Smoke, but never anyone home.' },
  { id: 'source',  region: 'The Woods',    name: 'The river source',       x: -175, z: -325, r: 22, k: 20, lore: 'Cold water pushes up between the boulders and starts its long walk to the park lake.' },
  { id: 'hollow',  region: 'The Woods',    name: 'The Hollow',             x: HOLLOW.x, z: HOLLOW.z, r: 30, k: 30, lore: 'A bowl in the woods where the wind goes quiet. Residents do not stay long.' },
  { id: 'foot',    region: 'The Mountain', name: 'Foot of the trail',      x: TRAIL[0].x, z: TRAIL[0].z, r: 14, k: 15, lore: 'The trail starts here and goes round and up. Bring water.' },
  { id: 'cave1',   region: 'The Mountain', name: 'Crystal Throat mouth',   x: CAVE_SITES[0].x, z: CAVE_SITES[0].z, r: 10, k: 20, lore: 'A cold breath comes out of the rock, and something inside hums.' },
  { id: 'cave2',   region: 'The Mountain', name: 'Buried City gate',       x: CAVE_SITES[1].x, z: CAVE_SITES[1].z, r: 10, k: 20, lore: 'Doors this big were not built to keep people out.' },
  { id: 'cave3',   region: 'The Mountain', name: 'The Maw',                x: CAVE_SITES[2].x, z: CAVE_SITES[2].z, r: 10, k: 25, lore: 'You can hear it breathing. It is just the wind. Probably.' },
  { id: 'halfway', region: 'The Mountain', name: 'Halfway up',             x: mid.x, z: mid.z, r: 10, k: 25, lore: 'The city looks like toys from here. Keep going.' },
  { id: 'lake',    region: 'The Mountain', name: 'The mountain lake',      x: LAKE_F.x, z: LAKE_F.z, r: 24, k: 25, lore: 'Deep, clear and cold. Fish live here that have never met a person.' },
  { id: 'falls',   region: 'The Mountain', name: 'The waterfall',          x: FALLS.x, z: FALLS.z + 6, r: 12, k: 40, item: { crystal: 1 }, lore: 'It falls a long way. They say you can swim straight in behind it, if you dare.' },
  { id: 'summit',  region: 'The Mountain', name: 'The summit',             x: SUMMIT.x, z: SUMMIT.z, r: 9, minY: SUMMIT.peak - 12, k: 120, item: { summit_pin: 1 }, lore: 'The whole valley is under your feet. Kopala, the sea, the park. Take a moment.' }
];
export const LAND = Object.fromEntries(LANDMARKS.map(l => [l.id, l]));

/* every room of every cave, as Atlas entries (underworld.js reports `cave id` + `room number`) */
export const CAVE_ROOMS = [];
CAVES.forEach(c => c.rooms.forEach((r, n) => CAVE_ROOMS.push({ id: 'cave:' + c.id + ':' + n, cave: c.id, caveName: c.name, name: r.name, line: r.line || '', k: c.secret ? 40 : 12, item: c.secret ? { crystal: 1 } : null })));
export const CAVE_BONUS = { k: 60, item: { crystal: 1 } };         // finishing all rooms of one cave
export const ATLAS_TOTAL = LANDMARKS.length + CAVE_ROOMS.length;

export const RANKS = [
  { at: 0,  name: 'Newcomer',     k: 0 },
  { at: 4,  name: 'Wanderer',     k: 40 },
  { at: 10, name: 'Local',        k: 100 },
  { at: 18, name: 'Explorer',     k: 200, item: { old_map: 1 } },
  { at: 26, name: 'Pathfinder',   k: 350 },
  { at: 34, name: 'Kopala Legend', k: 600, item: { crystal: 2 } }
];
export const rankFor = n => { let r = 0; RANKS.forEach((x, i) => { if (n >= x.at) r = i; }); return r; };

/* nearest landmark you have not found yet, from where you stand */
export function nearestUnfound(found, x, z) {
  let b = null, bd = 1e12; LANDMARKS.forEach(l => { if (found(l.id)) return; const d = (l.x - x) ** 2 + (l.z - z) ** 2; if (d < bd) { bd = d; b = l; } }); return b;
}

/* ---------------------------------------------------------------- stories ---------------------------------------------------------------- */
const T = (job, n, text, extra) => Object.assign({ t: 'talk', job, n, text }, extra);
export const STORIES = [
  { id: 'welcome', giver: 'Receptionist', minLevel: 0, title: 'Welcome to Samfya', offer: 'New here? Let me give you the grand tour. Say hello to the Lifeguard and the Bartender, and buy something, anything, so I know the tills work.',
    thanks: 'Now you know the place! Here, a lucky coin. It is not worth anything, but people like them.',
    steps: [T('Lifeguard', 1, 'Say hello to the Lifeguard'), T('Bartender', 1, 'Say hello to the Bartender'), { t: 'count', ev: 'buy', n: 1, text: 'Buy anything from a shop or a resident' }], reward: { k: 60, items: { lucky_coin: 1 }, rel: 3 } },
  { id: 'tour', giver: 'Receptionist', minLevel: 1, requires: ['welcome'], title: 'The Kopala Tour', offer: 'Guests keep asking what there is to see. Go and find ten places, and fill in your Explorer\'s Atlas. Then tell me what you think.',
    thanks: 'Ten places! You should be giving the tours. Take this map, there are plenty of corners left.',
    steps: [{ t: 'discover', n: 10, kind: 'land', text: 'Discover 10 places on the Atlas' }], reward: { k: 150, items: { old_map: 1 }, rel: 3 } },
  { id: 'friends', giver: 'Doorman', minLevel: 1, title: 'People Person', offer: 'A good doorman knows everyone. Be friendly: become Friends with two residents, and I will know you are the real thing.',
    thanks: 'Two friends already! You belong here. Take these flowers to somebody lucky.',
    steps: [{ t: 'friends', n: 2, text: 'Become Friends with 2 residents' }], reward: { k: 120, items: { flowers: 2 }, rel: 3 } },
  { id: 'grandtour', giver: 'Doorman', minLevel: 2, requires: ['friends'], title: 'The Grand Tour', offer: 'You have seen a bit of the valley. I want you to see all of it: twenty places on the Atlas, mountain and all.',
    thanks: 'Twenty places! I need a minute. Here, take my best map, I stopped using it years ago.',
    steps: [{ t: 'discover', n: 20, text: 'Discover 20 Atlas entries (places or cave rooms)' }], reward: { k: 400, items: { old_map: 1, crystal: 1 }, rel: 4 } },
  { id: 'catch', giver: 'Head chef', minLevel: 1, title: 'Chef\'s Catch', offer: 'My menu says fresh fish and my fridge says otherwise. Bring me three fish, any kind, and I will make it worth your while.',
    thanks: 'Beautiful! These will be on tonight\'s menu. Have a plate on me.',
    steps: [{ t: 'have', kind: 'fish', n: 3, consume: 1, text: 'Bring the Head chef 3 fish' }], reward: { k: 90, items: { chikanda: 1 }, rel: 3 } },
  { id: 'mangoes', giver: 'Gardener', minLevel: 1, title: 'Mangoes for the Mulch', offer: 'The birds ate my mangoes, so I am bribing them with more. Three mangoes from the Mini Town market, please.',
    thanks: 'Three juicy mangoes! The birds will love me. And you have earned some flowers of your own.',
    steps: [{ t: 'have', item: 'mango', n: 3, consume: 1, text: 'Bring the Gardener 3 mangoes' }], reward: { k: 70, items: { flowers: 3 }, rel: 3 } },
  { id: 'tea', giver: 'Spa therapist', minLevel: 1, title: 'Tea for the Tired', offer: 'My guests need something warm after a massage. Two cups of rooibos tea would be perfect. Try the cafés.',
    thanks: 'Ahh, rooibos. Perfect. A candle for you, for your own quiet evening.',
    steps: [{ t: 'have', item: 'rooibos', n: 2, consume: 1, text: 'Bring the Spa therapist 2 rooibos teas' }], reward: { k: 70, items: { candle: 1 }, rel: 3 } },
  { id: 'laps', giver: 'Lifeguard', minLevel: 1, title: 'Deep Water Check', offer: 'Anyone who wants to use my pool should be able to swim. Prove it: twenty seconds in deep water, then come tell me.',
    thanks: 'Strong swimmer! You are clear for the deep end. Do not tell the others I let you off the safety talk.',
    steps: [{ t: 'count', ev: 'swim', n: 20, text: 'Swim for 20 seconds in deep water' }], reward: { k: 100, rel: 3 } },
  { id: 'peak', giver: 'Gym trainer', minLevel: 1, title: 'Peak Performance', offer: 'Treadmills are for beginners. The real gym is the mountain: follow the trail all the way to the summit, and come back to tell me about it.',
    thanks: 'You actually did it! Respect. Wear this pin, it says you earned it.',
    steps: [{ t: 'visit', id: 'summit', text: 'Reach the summit of the mountain' }], reward: { k: 300, items: { summit_pin: 1 }, rel: 4 } },
  { id: 'dark', giver: 'Butler', minLevel: 2, title: 'Light in the Dark', offer: 'The guests whisper about caves in the mountain. I cannot leave my post, so go and look: find four rooms in the caves and tell me what is in them.',
    thanks: 'Four rooms! The guests will be speechless. Take this crystal, from the one place I have never been brave enough to go.',
    steps: [{ t: 'discover', n: 4, kind: 'cave', text: 'Find 4 cave rooms' }], reward: { k: 250, items: { crystal: 1 }, rel: 4 } },
  { id: 'behind', giver: 'Pool waiter', minLevel: 2, title: 'Behind the Falls', offer: 'Everybody says there is a hidden cave behind the waterfall. Everybody says it, nobody does it. Swim in straight, and tell me what is there.',
    thanks: 'The hidden grotto! I knew it. I owe everyone a drink. Take these.',
    steps: [{ t: 'visit', id: 'cave:falls', text: 'Find the hidden cave behind the waterfall' }], reward: { k: 400, items: { crystal: 2 }, rel: 5 } }
];
export const STORY_BY_ID = Object.fromEntries(STORIES.map(s => [s.id, s]));
const storyDef = s => ({ id: 'story:' + s.id, kind: 'story', giver: s.giver, title: s.title, offer: s.offer, thanks: s.thanks, steps: s.steps, reward: s.reward });
export const storyDefs = STORIES.map(storyDef);

/* ---------------------------------------------------------------- favours ---------------------------------------------------------------- */
const hash = s => { let h = 2166136261; for (let i = 0; i < String(s).length; i++) { h ^= String(s).charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; };
const WANT = ['coffee', 'samosa', 'bread', 'mango', 'corn', 'munkoyo', 'maheu', 'mango_juice', 'chips', 'flowers', 'postcard', 'rooibos', 'hot_chocolate', 'burger'];
const SIGHTS = ['tower', 'town', 'mall', 'pitch', 'park', 'coffee', 'hotel', 'oldhouse', 'cabins', 'source'];
const ASK = ['Could you do me a small favour?', 'I could use a hand, if you have a minute.', 'Since you ask, there is one thing.', 'Funny you should ask!'];
const THANKS = ['Natotela! That is a weight off.', 'You are a star. Thank you!', 'Perfect. I owe you one.', 'Bwino! Just what I needed.'];

/* the favour a resident asks for, the `count`-th time (a rotation, so it varies but is the same for the same resident and count) */
export function favourFor(npc, count = 0) {
  if (!npc || !npc.id) return null;
  const h = hash(npc.id), id = 'fav:' + npc.id + ':' + count, kind = (h + count) % 5, pick = (a, o = 0) => a[(h + count * 7 + o) % a.length];
  const base = { id, kind: 'favour', giver: npc.id, giverName: String(npc.name || '').slice(0, 40), title: 'A favour for ' + String(npc.name || 'a resident').slice(0, 24), thanks: pick(THANKS) };
  if (kind === 0) {
    const w = pick(WANT), it = ITEMS[w]; if (!it) return null;
    return Object.assign(base, { offer: pick(ASK) + ' I would love ' + it.name.toLowerCase() + '. Could you bring me one?', steps: [{ t: 'have', item: w, n: 1, consume: 1, text: 'Bring ' + npc.name + ' ' + it.name.toLowerCase() }], reward: { k: Math.round((it.buy || 10) * 1.5) + 10, rel: 3 } });
  }
  if (kind === 1) {
    const s = LAND[pick(SIGHTS)];
    return Object.assign(base, { offer: pick(ASK) + ' I never get to see ' + s.name + '. Go there for me, and I will want to hear about it.', steps: [{ t: 'visit', id: s.id, text: 'Visit ' + s.name }], reward: { k: 30, rel: 3 } });
  }
  if (kind === 2) {
    const n = 2 + (h % 2);
    return Object.assign(base, { offer: pick(ASK) + ' Fresh fish, ' + n + ' of them, from any water. I will pay you well.', steps: [{ t: 'have', kind: 'fish', n, consume: 1, text: 'Bring ' + npc.name + ' ' + n + ' fish' }], reward: { k: 20 * n, rel: 3 } });
  }
  if (kind === 3) {
    const n = 4 + (h % 3);
    return Object.assign(base, { offer: pick(ASK) + ' There are gold coins lying around the valley. Collect ' + n + ' of them, and I will swap them for notes.', steps: [{ t: 'count', ev: 'coin', n, text: 'Collect ' + n + ' gold coins' }], reward: { k: 8 * n, rel: 3 } });
  }
  return Object.assign(base, { offer: pick(ASK) + ' I have been meaning to say hello to some new faces. Greet two other residents for me.', steps: [{ t: 'talk', n: 2, unique: 1, not: npc.id, text: 'Say hello to 2 other residents' }], reward: { k: 25, rel: 3 } });
}

/* the story this resident can offer next (job title match), given what the player has done and how well they know them. Returns a def or null. */
export function storyFor(job, level, isDone, isActive) {
  if (!job) return null;
  const s = STORIES.find(x => x.giver === job && (x.minLevel || 0) <= level && !isDone('story:' + x.id) && !isActive('story:' + x.id) && (x.requires || []).every(r => isDone('story:' + r)));
  return s ? storyDef(s) : null;
}
/* a story this resident gives, even if you do not know them well enough yet (for the "get to know them first" line) */
export const storyLocked = (job, level, isDone) => STORIES.find(x => x.giver === job && !isDone('story:' + x.id) && (x.minLevel || 0) > level && (x.requires || []).every(r => isDone('story:' + r))) || null;
