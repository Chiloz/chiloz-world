/* dialoguedata.js — everything residents can say in the structured dialogue (Gameplay Phase 2). Pure data + tiny pure helpers, no DOM, no network:
   tools/dialoguetest.mjs runs it in Node. Zambian touches are light and few: Muli shani (how are you), Bwino (fine), Natotela (thank you), Kopala (the city). */
import { CITY_PAD, TOWN_PAD, MALL, COFFEE, SPORT_PAD, FIN_TOWER } from './layout.js';
import { MOUNTAIN, VILLA, HOTEL } from './config.js';

export const LEVELS = [
  { id: 0, name: 'Stranger', at: 0, hearts: '' },
  { id: 1, name: 'Acquaintance', at: 10, hearts: '♥' },
  { id: 2, name: 'Friend', at: 30, hearts: '♥♥' },
  { id: 3, name: 'Close friend', at: 60, hearts: '♥♥♥' }
];
export const levelFor = p => { let l = LEVELS[0]; for (const x of LEVELS) if (p >= x.at) l = x; return l; };
export const DAILY_CAP = 8;                      // most affinity one resident can give per real-world day (no farming)

/* places residents can point you to: world centre + how they would describe the way */
export const PLACES = [
  { id: 'city', name: 'KOPALA city', x: 10, z: -160, how: 'Follow the main road north, you cannot miss the towers. JOKACHI TOWER, the round one, is in the middle, right in front of FIN TOWER.' },
  { id: 'tower', name: 'FIN TOWER', x: FIN_TOWER.x, z: FIN_TOWER.z, how: 'It stands at the south edge of the city plaza, the tallest thing around.' },
  { id: 'town', name: 'Mini Town', x: TOWN_PAD.x, z: TOWN_PAD.z, how: 'School, clinic, bank, market: everything is on the grid of streets.' },
  { id: 'mall', name: 'Riverdale Mall', x: MALL.x, z: MALL.z, how: 'Big building with the dome, and a cinema inside.' },
  { id: 'coffee', name: 'the Daily Cup coffee shop', x: COFFEE.x, z: COFFEE.z, how: 'Best coffee in the valley, right by the beach road.' },
  { id: 'hotel', name: 'JOKACHI Grand hotel and Samfya Beach', x: (HOTEL.x0 + HOTEL.x1) / 2, z: (HOTEL.z0 + HOTEL.z1) / 2, how: 'On the east side, where the sea begins.' },
  { id: 'pitch', name: 'the football pitch', x: SPORT_PAD.x, z: SPORT_PAD.z, how: 'West of the city, floodlights and everything.' },
  { id: 'villa', name: 'the Villa', x: VILLA.x, z: VILLA.z, how: 'The big private house with the pool, far in the south-east. Owners only.' },
  { id: 'mountain', name: 'the Mountain', x: MOUNTAIN.x, z: MOUNTAIN.z, how: 'Far north past the woods. Take a jacket, and a torch for the caves.' }
];
const DIRS = ['north', 'north-east', 'east', 'south-east', 'south', 'south-west', 'west', 'north-west'];
export function compass(fromX, fromZ, toX, toZ) { const a = Math.atan2(toX - fromX, -(toZ - fromZ)); return DIRS[((Math.round(a / (Math.PI / 4)) % 8) + 8) % 8]; }
export const metres = (fromX, fromZ, toX, toZ) => Math.hypot(toX - fromX, toZ - fromZ);
export function directions(place, px, pz) {
  const d = metres(px, pz, place.x, place.z);
  if (d < 25) return `You are practically there! ${place.name} is right here.`;
  const r = d < 100 ? Math.round(d / 5) * 5 : Math.round(d / 10) * 10, walk = Math.max(1, Math.round(d / 4.5 / 10) * 10);
  return `${place.name[0].toUpperCase() + place.name.slice(1)} is about ${r} m ${compass(px, pz, place.x, place.z)} of here, roughly ${walk < 60 ? walk + ' seconds' : Math.round(walk / 60) + ' min'} on foot. ${place.how}`;
}

export const TOWN_FACTS = [
  'Kopala is the big city to the north, five skyscrapers and a plaza. FIN TOWER is the newest.',
  'Mini Town has a school, a clinic, a bank, a library and a market. Everyone ends up at the market on a Saturday.',
  'The hotel on Samfya Beach has a spa, a gym, a bar and a rooftop. The staff are lovely.',
  'The river starts up in the north-west woods and runs down to the park lake. Good place for fishing.',
  'There is a mountain in the far north with a waterfall, and people say a secret cave behind it.',
  'Street lights come on at dusk now, so the walk home is much nicer.'
];
export const RUMOURS = [
  'I heard someone found a hidden cave behind the waterfall. Only if you swim straight in, they say.',
  'They say the Villa has an aquarium with a sea bunny in it. Imagine that.',
  'The hotel is looking for people to work the front desk. Shifts and everything.',
  'Someone saw gold coins glinting around the city plaza. Finders keepers, I suppose.',
  'The Daily Cup might start staying open late. I will believe it when I smell it.',
  'Word is the mall is getting a bigger cinema. I have no idea if that is true.'
];
export const JOKES = [
  ['Why did the penguin cross the road?', 'To get to the other tide!'],
  ['What do you call a rabbit with fleas?', 'Bugs Bunny!'],
  ['Why do bunnies make great coders?', 'They are always hopping between bugs.'],
  ['What did the penguin say to the iceberg?', 'You are cool, but I am melting for the coffee.'],
  ['Why was the cassava late for work?', 'It got stuck in a root canal.'],
  ['What is a penguin\'s favourite salad?', 'Iceberg lettuce, obviously.'],
  ['Why did the bank in Mini Town close early?', 'It lost interest.']
];
export const COMPLIMENTS = {
  warm: ['Aw, that is so kind of you, natotela!', 'You really know how to make a day better.', 'Stop it, you will make me blush!'],
  shy: ['Oh! Um. Thank you. That is really nice.', 'Nobody has said that to me in a while. Thank you.'],
  cheeky: ['I know. But it is nice to hear it from someone else.', 'Flattery will get you everywhere. Keep going.']
};
export const SOCIAL_NO = ['We have only just met. Let us chat a bit more first.', 'Ask me again once we know each other better.'];
