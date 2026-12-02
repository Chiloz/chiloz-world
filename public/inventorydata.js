/* ==========================================================================
   inventorydata.js — Gameplay Phase 3: every item and every shop in one place (pure data, no DOM, no network: tools/inventorytest.mjs runs it in Node).
   Prices are in kwacha. One gold JOKACHI coin is worth K5, so a coffee is about 4 coins and a restaurant meal about 9.
   kind: meal | drink | snack | gift | fish | junk
   use: { pose: 'eat' | 'drink', secs, msg }  (consumables)     gift: affinity points a resident gets (1..4, one gift per resident per day)
   sell: what the market / chef pays you (0 = nobody buys it)
   ========================================================================== */
export const ITEMS = {
  /* meals and drinks */
  nshima_chicken: { name: 'Nshima and chicken', icon: '🍗', kind: 'meal', buy: 45, sell: 0, use: { pose: 'eat', secs: 20, msg: 'Nshima and chicken. Enjoy!' } },
  nshima_bream: { name: 'Nshima and Bangweulu bream', icon: '🐟', kind: 'meal', buy: 55, sell: 0, use: { pose: 'eat', secs: 20, msg: 'Bream from the lake. You can taste the water.' } },
  ifisashi: { name: 'Ifisashi and rice', icon: '🥬', kind: 'meal', buy: 40, sell: 0, use: { pose: 'eat', secs: 20, msg: 'Ifisashi and rice. Groundnut sauce heaven.' } },
  chikanda: { name: 'Chikanda platter', icon: '🍽️', kind: 'meal', buy: 50, sell: 0, use: { pose: 'eat', secs: 20, msg: 'Chikanda, the African polony. Respect.' } },
  burger: { name: 'Burger', icon: '🍔', kind: 'meal', buy: 35, sell: 0, use: { pose: 'eat', secs: 14, msg: 'A burger. Napkins are for the weak.' } },
  chips: { name: 'Chips', icon: '🍟', kind: 'snack', buy: 18, sell: 0, use: { pose: 'eat', secs: 10, msg: 'Hot chips. Salt everywhere.' } },
  samosa: { name: 'Samosa', icon: '🥟', kind: 'snack', buy: 8, sell: 0, use: { pose: 'eat', secs: 8, msg: 'Samosa. Crispy and gone in two bites.' } },
  bread: { name: 'Fresh bread', icon: '🍞', kind: 'snack', buy: 12, sell: 0, use: { pose: 'eat', secs: 8, msg: 'Fresh bread. Still warm.' } },
  mango: { name: 'Mango', icon: '🥭', kind: 'snack', buy: 6, sell: 3, use: { pose: 'eat', secs: 8, msg: 'A sweet mango. Juice on the chin.' } },
  corn: { name: 'Roasted corn', icon: '🌽', kind: 'snack', buy: 8, sell: 4, use: { pose: 'eat', secs: 8, msg: 'Roasted corn on the cob.' } },
  coffee: { name: 'Coffee', icon: '☕', kind: 'drink', buy: 18, sell: 0, use: { pose: 'drink', secs: 14, msg: 'Coffee in hand.' } },
  hot_chocolate: { name: 'Hot chocolate', icon: '🍫', kind: 'drink', buy: 20, sell: 0, use: { pose: 'drink', secs: 14, msg: 'Hot chocolate in hand.' } },
  rooibos: { name: 'Rooibos tea', icon: '🍵', kind: 'drink', buy: 15, sell: 0, use: { pose: 'drink', secs: 14, msg: 'Rooibos tea in hand.' } },
  munkoyo: { name: 'Munkoyo', icon: '🥛', kind: 'drink', buy: 10, sell: 0, use: { pose: 'drink', secs: 14, msg: 'Munkoyo, cold and slightly sour. Perfect.' } },
  maheu: { name: 'Maheu', icon: '🥤', kind: 'drink', buy: 10, sell: 0, use: { pose: 'drink', secs: 14, msg: 'Maheu. The grown-up porridge drink.' } },
  mango_juice: { name: 'Mango juice', icon: '🧃', kind: 'drink', buy: 12, sell: 0, use: { pose: 'drink', secs: 14, msg: 'Mango juice. Chilled.' } },
  cola: { name: 'Cold drink', icon: '🥤', kind: 'drink', buy: 12, sell: 0, use: { pose: 'drink', secs: 12, msg: 'Ice-cold fizz.' } },
  milk: { name: 'Fresh milk', icon: '🥛', kind: 'drink', buy: 15, sell: 0, use: { pose: 'drink', secs: 10, msg: 'Fresh milk. Moo-velous.' } },
  water: { name: 'Bottled water', icon: '💧', kind: 'drink', buy: 5, sell: 0, use: { pose: 'drink', secs: 8, msg: 'Water. Boring, correct.' } },

  /* gifts (a resident gets `gift` affinity points, once per day) */
  flowers: { name: 'Bunch of flowers', icon: '💐', kind: 'gift', buy: 15, sell: 0, gift: 3 },
  chocolate: { name: 'Box of chocolates', icon: '🍬', kind: 'gift', buy: 25, sell: 0, gift: 2 },
  postcard: { name: 'Samfya postcard', icon: '✉️', kind: 'gift', buy: 10, sell: 0, gift: 1 },
  cap: { name: 'JOKACHI cap', icon: '🧢', kind: 'gift', buy: 60, sell: 0, gift: 2 },
  carved_fish: { name: 'Carved fish', icon: '🐠', kind: 'gift', buy: 80, sell: 0, gift: 3 },
  chitenge: { name: 'Chitenge cloth', icon: '🧣', kind: 'gift', buy: 120, sell: 0, gift: 4 },
  novel: { name: 'Novel', icon: '📖', kind: 'gift', buy: 60, sell: 0, gift: 2 },
  comic: { name: 'Comic book', icon: '📚', kind: 'gift', buy: 30, sell: 0, gift: 1 },
  teddy: { name: 'Teddy bear', icon: '🧸', kind: 'gift', buy: 70, sell: 0, gift: 3 },
  toy_car: { name: 'Toy car', icon: '🚗', kind: 'gift', buy: 60, sell: 0, gift: 2 },
  puzzle: { name: 'Jigsaw puzzle', icon: '🧩', kind: 'gift', buy: 90, sell: 0, gift: 3 },
  tshirt: { name: 'T-shirt', icon: '👕', kind: 'gift', buy: 80, sell: 0, gift: 2 },
  dress: { name: 'Dress', icon: '👗', kind: 'gift', buy: 220, sell: 0, gift: 3 },
  jacket: { name: 'Denim jacket', icon: '🧥', kind: 'gift', buy: 260, sell: 0, gift: 3 },
  sneakers: { name: 'Sneakers', icon: '👟', kind: 'gift', buy: 300, sell: 0, gift: 3 },
  headphones: { name: 'Headphones', icon: '🎧', kind: 'gift', buy: 350, sell: 0, gift: 3 },
  football: { name: 'Football', icon: '⚽', kind: 'gift', buy: 90, sell: 0, gift: 2 },
  perfume: { name: 'Perfume', icon: '🧴', kind: 'gift', buy: 150, sell: 0, gift: 4 },
  candle: { name: 'Scented candle', icon: '🕯️', kind: 'gift', buy: 40, sell: 0, gift: 2 },
  vase: { name: 'Ceramic vase', icon: '🏺', kind: 'gift', buy: 90, sell: 0, gift: 2 },
  bracelet: { name: 'Silver bracelet', icon: '📿', kind: 'gift', buy: 150, sell: 0, gift: 3 },
  necklace: { name: 'Gold necklace', icon: '💎', kind: 'gift', buy: 250, sell: 0, gift: 4 },
  ring: { name: 'Ruby ring', icon: '💍', kind: 'gift', buy: 600, sell: 0, gift: 4 },
  watch: { name: 'Wrist watch', icon: '⌚', kind: 'gift', buy: 400, sell: 0, gift: 4 },

  /* what the water gives you (actions.js fish() reports one of these) */
  kapenta: { name: 'Kapenta', icon: '🐟', kind: 'fish', buy: 0, sell: 6, note: 'tiny, but it counts' },
  bream: { name: 'Bangweulu bream', icon: '🐟', kind: 'fish', buy: 0, sell: 18, note: 'a beauty' },
  catfish: { name: 'Catfish', icon: '🐟', kind: 'fish', buy: 0, sell: 15, note: 'serious moustache' },
  tigerfish: { name: 'Tiger fish', icon: '🐯', kind: 'fish', buy: 0, sell: 32, note: 'more teeth than manners' },
  squeaker: { name: 'Squeaker catfish', icon: '🐟', kind: 'fish', buy: 0, sell: 10, note: 'it squeaks' },
  flipflop: { name: 'Old flip-flop', icon: '🩴', kind: 'junk', buy: 0, sell: 1, note: 'not fish' },

  /* Phase 4: rewards for exploring and for quests (not for sale anywhere; residents love them as gifts) */
  crystal: { name: 'Glow crystal', icon: '💠', kind: 'gift', buy: 0, sell: 0, gift: 4 },
  old_map: { name: 'Explorer\'s map', icon: '🗺️', kind: 'gift', buy: 0, sell: 0, gift: 3 },
  summit_pin: { name: 'Summit pin', icon: '📌', kind: 'gift', buy: 0, sell: 0, gift: 3 },
  lucky_coin: { name: 'Lucky coin', icon: '🪙', kind: 'gift', buy: 0, sell: 0, gift: 2 }
};

/* actions.js FISH[i] -> item id (null = nothing but vibes) */
export const FISH_ITEM = ['kapenta', 'bream', 'catfish', 'tigerfish', 'squeaker', 'flipflop', null];

/* shops: stock = items for sale; buys = item kinds or ids the shop pays for (at item.sell, `bonus` x for a fishmonger) */
export const SHOPS = {
  giftshop: { name: 'Gift shop · JOKACHI Grand', stock: ['postcard', 'cap', 'carved_fish', 'chitenge', 'chocolate'] },
  coffee: { name: 'The Daily Cup', stock: ['coffee', 'hot_chocolate', 'rooibos', 'bread', 'samosa'] },
  bar: { name: 'Hotel bar', stock: ['munkoyo', 'maheu', 'mango_juice', 'water'] },
  restaurant: { name: 'Hotel restaurant', stock: ['nshima_chicken', 'nshima_bream', 'ifisashi', 'chikanda'] },
  market: { name: 'Mini Town market', stock: ['mango', 'corn', 'bread', 'samosa', 'flowers'], buys: ['fish', 'junk', 'mango', 'corn'] },
  supermarket: { name: 'Shoprite', stock: ['bread', 'milk', 'water', 'cola', 'chocolate', 'mango'] },
  burgers: { name: 'Fast food', stock: ['burger', 'chips', 'cola', 'water'] },
  cafe: { name: 'Café', stock: ['coffee', 'hot_chocolate', 'rooibos', 'samosa'] },
  jewelry: { name: 'Jeweller', stock: ['bracelet', 'necklace', 'ring', 'watch'] },
  fashion: { name: 'Fashion', stock: ['tshirt', 'dress', 'jacket', 'chitenge'] },
  shoes: { name: 'Shoes', stock: ['sneakers'] },
  kids: { name: 'Kids corner', stock: ['teddy', 'toy_car', 'tshirt'] },
  toys: { name: 'Toy shop', stock: ['teddy', 'toy_car', 'puzzle'] },
  tech: { name: 'Tech', stock: ['headphones'] },
  books: { name: 'Book shop', stock: ['novel', 'comic'] },
  sports: { name: 'Sports', stock: ['football', 'tshirt', 'sneakers'] },
  beauty: { name: 'Beauty', stock: ['perfume', 'candle', 'flowers'] },
  home: { name: 'Home and style', stock: ['candle', 'vase'] }
};

/* mall store `type` (malldata.js) -> shop id. Cinema, food court, arcade and restrooms stay un-shoppable for now. */
export const MALL_SHOP = { supermarket: 'supermarket', mcd: 'burgers', lion: 'burgers', starbucks: 'cafe', cafe: 'cafe', jewelry: 'jewelry', fashion: 'fashion', shoes: 'shoes', kids: 'kids', toys: 'toys', tech: 'tech', books: 'books', sports: 'sports', beauty: 'beauty', home: 'home' };

/* residents who sell or buy through the dialogue sheet (npc.job from hoteljobs.js) */
export const JOB_SHOP = {
  Bartender: { shop: 'bar', line: 'The munkoyo is cold. Pay up, then enjoy.' },
  'Pool waiter': { shop: 'bar', line: 'A cold one by the pool. Coming from the cooler.' },
  Waiter: { shop: 'restaurant', line: 'Straight from the kitchen to your bag.' },
  'Head chef': { shop: 'restaurant', line: 'Hot, fresh and wrapped for the road.', buysFish: 1.25 },
  Gardener: { shop: 'gardener', line: 'Picked this morning. Treat them well.' },
  Receptionist: { shop: 'giftshop', line: 'We keep a few souvenirs at the desk.' }
};
SHOPS.gardener = { name: 'Gardener', stock: ['flowers'] };

export const BAG_SLOTS = 24;          // distinct kinds of item the bag can hold
export const STACK_MAX = 99;
export const MONEY_MAX = 999999;
export const STARTER_KWACHA = 0;      // you earn it: coins, errands, fishing, selling
export const itemInfo = id => ITEMS[id] || null;
export const sellPrice = (id, bonus = 1) => { const i = ITEMS[id]; return i ? Math.max(0, Math.floor((i.sell || 0) * bonus)) : 0; };
export const shopBuys = (shop, id) => { const i = ITEMS[id]; if (!shop || !shop.buys || !i || !(i.sell > 0)) return false; return shop.buys.includes(i.kind) || shop.buys.includes(id); };
