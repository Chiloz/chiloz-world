/* inventorytest.mjs — Gameplay Phase 3, pure logic (no browser): wallet, bag, buying, selling, gifts, saving, migration, shop sites.  node tools/inventorytest.mjs */
import { createInventory } from '../public/inventory.js';
import { ITEMS, SHOPS, MALL_SHOP, JOB_SHOP, FISH_ITEM, BAG_SLOTS, STACK_MAX, MONEY_MAX, sellPrice, shopBuys } from '../public/inventorydata.js';
import { mallShopSites } from '../public/shopsites.js';
import { STORES, HW, HD } from '../public/malldata.js';
let pass = 0, fail = 0; const ok = (c, m, x) => { if (c) { pass++; console.log('  ok   ' + m); } else { fail++; console.log('  FAIL ' + m + (x ? ' ' + x : '')); } };
const mem = () => { const o = {}; return { getItem: k => (k in o ? o[k] : null), setItem: (k, v) => { o[k] = String(v); }, raw: o }; };
let slot = 'u1'; const st = mem();
const mk = (extra = {}) => createInventory(Object.assign({ storage: st, getSlot: () => slot }, extra));

console.log('catalogue');
ok(Object.keys(ITEMS).every(id => ITEMS[id].name && ITEMS[id].icon && ITEMS[id].kind), 'every item has a name, icon and kind');
ok(Object.values(SHOPS).every(s => s.stock.every(id => ITEMS[id] && ITEMS[id].buy > 0)), 'every shop sells only real, priced items');
ok(Object.values(MALL_SHOP).every(id => SHOPS[id]) && Object.values(JOB_SHOP).every(j => SHOPS[j.shop]), 'mall types and resident jobs point at real shops');
ok(FISH_ITEM.length === 7 && FISH_ITEM.every(id => id === null || ITEMS[id]), 'actions.js FISH (7 entries) maps to items or nothing');
ok(Object.values(ITEMS).filter(i => i.kind === 'fish').every(i => i.sell > 0), 'every fish can be sold');
ok(Object.values(ITEMS).filter(i => i.use).every(i => i.use.pose === 'eat' || i.use.pose === 'drink'), 'consumables play a known pose');

console.log('money');
let inv = mk();
ok(inv.money.balance() === 0, 'a new player starts with K0');
inv.money.add(100, 'test'); ok(inv.money.balance() === 100, 'add');
ok(inv.money.spend(30) && inv.money.balance() === 70, 'spend');
ok(inv.money.spend(71) === false && inv.money.balance() === 70, 'cannot overspend; balance unchanged');
inv.money.add(-50); inv.money.add(NaN); inv.money.add('abc'); ok(inv.money.balance() === 70, 'negative, NaN and text amounts add nothing');
inv.money.add(MONEY_MAX * 2); ok(inv.money.balance() === MONEY_MAX, 'balance is capped at ' + MONEY_MAX);
ok(inv.money.can(1) && !inv.money.can(NaN) && !inv.money.can(-1), 'can() rejects junk');
let ev = []; inv.on('money', e => ev.push(e.delta)); inv.money.spend(10); ok(ev.length === 1 && ev[0] === -10, 'money events carry the delta');

console.log('bag');
inv = mk(); inv.money.spend(inv.money.balance()); inv.money.add(1000);
ok(inv.bag.add('mango', 3) === 3 && inv.bag.count('mango') === 3, 'add a stack');
ok(inv.bag.add('mango', 500) === STACK_MAX - 3 && inv.bag.count('mango') === STACK_MAX, 'a stack stops at ' + STACK_MAX);
ok(inv.bag.add('nothing_real', 1) === 0, 'unknown items are refused');
ok(inv.bag.remove('mango', 4) && inv.bag.count('mango') === STACK_MAX - 4, 'remove');
ok(inv.bag.remove('mango', 1000) === false, 'cannot remove more than you have');
inv.bag.remove('mango', inv.bag.count('mango')); ok(inv.bag.kinds() === 0, 'an empty stack frees its slot');
const ids = Object.keys(ITEMS); let filled = 0; for (const id of ids) { if (inv.bag.add(id, 1)) filled++; }
ok(inv.bag.kinds() === BAG_SLOTS && filled === BAG_SLOTS, 'the bag holds ' + BAG_SLOTS + ' kinds, then says no');
ok(inv.bag.add(ids[BAG_SLOTS] === undefined ? 'mango' : ids[BAG_SLOTS], 1) === 0, 'a full bag refuses a new kind');
ok(inv.bag.add(ids[0], 1) === 1, 'but still stacks onto a kind you hold');

console.log('buying and selling');
inv = mk(); inv.bag.list().forEach(e => inv.bag.remove(e.id, e.n)); inv.money.spend(inv.money.balance()); inv.money.add(100);
let r = inv.buy(SHOPS.coffee, 'coffee', 1); ok(r.ok && r.cost === 18 && inv.money.balance() === 82 && inv.bag.count('coffee') === 1, 'buy a coffee: K18 out, one in the bag');
r = inv.buy(SHOPS.coffee, 'ring', 1); ok(!r.ok && inv.money.balance() === 82, 'a shop will not sell what it does not stock');
r = inv.buy(SHOPS.jewelry, 'ring', 1); ok(!r.ok && /need K600/.test(r.reason) && inv.bag.count('ring') === 0, 'too poor: refused with the price, nothing taken');
r = inv.buy(SHOPS.coffee, 'coffee', 0); ok(r.ok && r.n === 1, 'quantity is at least 1');
r = inv.buy(SHOPS.coffee, 'coffee', 9999); ok(!r.ok, 'absurd quantities are refused (' + r.reason + ')');
inv.bag.add('bream', 3); inv.bag.add('flipflop', 1); inv.bag.add('coffee', 0);
r = inv.sell(SHOPS.market, 'bream', 2); ok(r.ok && r.gain === 36 && inv.bag.count('bream') === 1, 'market buys 2 bream at K18');
r = inv.sell(SHOPS.market, 'coffee', 1); ok(!r.ok, 'market does not buy coffee');
r = inv.sell(SHOPS.market, 'bream', 5); ok(!r.ok, 'cannot sell more than you hold');
r = inv.sell({ name: 'chef', buys: ['fish'] }, 'bream', 1, 1.25); ok(r.ok && r.gain === sellPrice('bream', 1.25) && r.gain === 22, 'the chef pays +25 % (K22 for a K18 bream)');
ok(shopBuys(SHOPS.market, 'flipflop') && !shopBuys(SHOPS.coffee, 'bream'), 'shopBuys follows kind lists');
let full = mk(); full.money.add(500); for (const id of ids.slice(0, BAG_SLOTS)) full.bag.add(id, 1); full.bag.remove('coffee', full.bag.count('coffee'));
r = full.buy(SHOPS.coffee, 'coffee', 1); ok(r.ok, 'a free slot lets you buy'); const before = full.money.balance(); r = full.buy(SHOPS.fashion, 'dress', 1); ok(!r.ok && /full/.test(r.reason) && full.money.balance() === before, 'a full bag refuses the purchase and keeps your money');

console.log('eating and gifts');
inv = mk(); inv.bag.list().forEach(e => inv.bag.remove(e.id, e.n)); inv.bag.add('coffee', 1); inv.bag.add('flowers', 1); inv.bag.add('ring', 1); inv.bag.add('postcard', 2);
let c = inv.consume('coffee'); ok(c.ok && c.use.pose === 'drink' && inv.bag.count('coffee') === 0, 'a coffee is drunk and removed');
ok(inv.consume('coffee').ok === false, 'cannot drink what you do not have');
ok(inv.consume('ring').ok === false, 'a ring is not food');
ok(inv.giftChoice() === 'ring', 'the best gift goes first');
let g = inv.gift('ring'); ok(g.ok && g.gift === 4 && inv.bag.count('ring') === 0, 'a ring is worth 4 points and leaves the bag');
ok(inv.giftChoice() === 'flowers', 'then the next best (flowers, 3)');
ok(inv.gift('coffee').ok === false && inv.gift('mango').ok === false, 'food is not a gift');
inv.bag.list().forEach(e => inv.bag.remove(e.id, e.n)); ok(inv.giftChoice() === null, 'nothing to give -> null');

console.log('saving');
slot = 'p1'; inv = mk(); inv.money.add(77); inv.bag.add('mango', 4);
const back = mk(); ok(back.money.balance() === 77 && back.bag.count('mango') === 4, 'a new session finds the saved money and bag');
slot = 'p2'; inv.update(5); ok(inv.money.balance() === 0 && inv.bag.count('mango') === 0, 'switching player switches wallet and bag');
slot = 'p1'; inv.update(5); ok(inv.money.balance() === 77 && inv.bag.count('mango') === 4, 'and back again finds everything');
st.setItem('chilozworld.inv.v1.bad', '{not json'); slot = 'bad'; ok(mk().money.balance() === 0, 'corrupt storage does not crash');
st.setItem('chilozworld.inv.v1.evil', JSON.stringify({ v: 1, k: 1e15, bag: { mango: 9999, fake: 5, ring: -3, coffee: 'x' } })); slot = 'evil'; inv = mk();
ok(inv.money.balance() === MONEY_MAX && inv.bag.count('mango') === STACK_MAX && inv.bag.count('fake') === 0 && inv.bag.count('ring') === 0 && inv.bag.count('coffee') === 0, 'tampered saves are clamped and unknown items dropped');
st.setItem('chilozworld.inv.v1.huge', JSON.stringify({ v: 1, k: 5, bag: Object.fromEntries(ids.map(i => [i, 1])) })); slot = 'huge'; ok(mk().bag.kinds() <= BAG_SLOTS, 'a save with too many kinds is cut to ' + BAG_SLOTS);

console.log('journal migration');
slot = 'mig'; let owed = 240, calls = 0;
inv = mk({ takeLegacy: s => { calls++; if (s !== 'mig') throw new Error('x'); const n = owed; owed = 0; return n; } });
ok(inv.money.balance() === 240 && calls === 1, 'the old journal kwacha moves over once (K240)');
inv.update(5); inv.update(5); ok(calls === 1 && inv.money.balance() === 240, 'and is never taken twice');
const again = mk({ takeLegacy: () => { calls++; return 999; } }); ok(again.money.balance() === 240 && calls === 1, 'a later session does not ask again');
slot = 'late'; let ready = false; inv = mk({ takeLegacy: () => { if (!ready) throw new Error('journal not ready'); return 55; } });
ok(inv.money.balance() === 0, 'if the journal is not ready yet nothing is lost...'); ready = true; inv.update(5); ok(inv.money.balance() === 55, '...it is collected on the next tick (K55)');

console.log('shop sites');
const sites = mallShopSites();
ok(sites.length === STORES.filter(s => MALL_SHOP[s.type] && !s.open).length && sites.length >= 25, sites.length + ' mall shops get a spot');
ok(sites.every(s => s.pos.x > 20 - HD - 2 && s.pos.x < 20 + HD + 2 && s.pos.z > 45 - HW - 2 && s.pos.z < 45 + HW + 2), 'every spot is inside the mall building');
ok(new Set(sites.map(s => s.id)).size === sites.length, 'spot ids are unique');
ok([0, 1, 2].every(l => sites.some(s => s.level === l)), 'all three floors have shops');
ok(sites.every(s => s.name && /[a-z]/.test(s.name)), 'names are readable ("' + sites[1].name + '")');
const dist = (a, b) => Math.hypot(a.pos.x - b.pos.x, a.pos.z - b.pos.z);
let minGap = 1e9; sites.filter(s => s.level === 0).forEach((a, i, arr) => arr.slice(i + 1).forEach(b => { minGap = Math.min(minGap, dist(a, b)); }));
ok(minGap > 8.8, 'ground-floor shop spots are at least 8.8 m apart, so the right one is picked (' + minGap.toFixed(1) + ' m)');

console.log(`\n${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
