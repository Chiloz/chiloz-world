/* ==========================================================================
   inventory.js — Gameplay Phase 3: the wallet (kwacha) and the bag. Pure logic, no DOM, no network (tools/inventorytest.mjs runs it in Node).
   Saved per signed-in player in this browser (localStorage, like quests.js and the relationships): it never touches the database,
   so it cannot break online play. Honest limit: it lives on the device, so it is a single-player economy for now.

     const inv = createInventory({ getSlot: () => uid, takeLegacy: slot => kwachaFromTheOldJournal });
     inv.money.balance() / add(n, why) / spend(n, why) / can(n)
     inv.bag.count(id) / has(id, n) / add(id, n) / remove(id, n) / list() / free(id)
     inv.buy(shop, id, n) / inv.sell(shop, id, n, bonus) / inv.consume(id) / inv.gift(id)        -> { ok, reason, ... }
     inv.on('money' | 'add' | 'remove' | 'buy' | 'sell' | 'use' | 'gift' | 'slot', fn)           quests (Phase 4) count on these
   ========================================================================== */
import { ITEMS, BAG_SLOTS, STACK_MAX, MONEY_MAX, sellPrice, shopBuys } from './inventorydata.js';

const KEY = 'chilozworld.inv.v1';
const blank = () => ({ v: 1, k: 0, bag: {}, earned: 0, spent: 0, sold: 0, bought: 0, migrated: 0 });
const clampInt = (n, lo, hi) => Math.max(lo, Math.min(hi, Math.floor(Number(n) || 0)));

export function createInventory({ storage = null, getSlot = () => 'guest', takeLegacy = null } = {}) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  let slot = getSlot() || 'guest', S = blank(); const listeners = {};
  const on = (ev, fn) => { (listeners[ev] = listeners[ev] || []).push(fn); return () => { const l = listeners[ev]; const i = l ? l.indexOf(fn) : -1; if (i >= 0) l.splice(i, 1); }; };
  const emit = (ev, d) => (listeners[ev] || []).slice().forEach(fn => { try { fn(d); } catch (e) { console.warn('[inventory]', ev, e); } });
  const key = () => KEY + '.' + slot;
  const clean = j => {                                                              // never trust stored data: rebuild it field by field
    const o = blank(); if (!j || typeof j !== 'object' || j.v !== 1) return o;
    o.k = clampInt(j.k, 0, MONEY_MAX); ['earned', 'spent', 'sold', 'bought', 'migrated'].forEach(f => { o[f] = clampInt(j[f], 0, 1e9); });
    if (j.bag && typeof j.bag === 'object') Object.keys(j.bag).forEach(id => { if (ITEMS[id] && Object.keys(o.bag).length < BAG_SLOTS) { const n = clampInt(j.bag[id], 0, STACK_MAX); if (n > 0) o.bag[id] = n; } });
    return o;
  };
  const load = () => { try { S = clean(JSON.parse((store && store.getItem(key())) || 'null')); } catch (_) { S = blank(); } migrate(); };
  const save = () => { try { store && store.setItem(key(), JSON.stringify(S)); } catch (_) { /* private mode: it still works for this visit */ } };
  /* the Kopala Journal used to keep the kwacha itself: take that over once per player */
  function migrate() {
    if (S.migrated || !takeLegacy) return;
    let n = 0; try { n = clampInt(takeLegacy(slot), 0, MONEY_MAX); } catch (_) { n = -1; }
    if (n < 0) return;                                                               // the journal was not ready for this player yet: try again later
    S.migrated = 1; if (n > 0) { S.k = Math.min(MONEY_MAX, S.k + n); S.earned += n; } save(); if (n > 0) emit('money', { balance: S.k, delta: n, why: 'journal' });
  }
  load();

  /* ---------- money ---------- */
  const money = {
    balance: () => S.k,
    can: n => Number.isFinite(n) && n >= 0 && S.k >= n,
    add(n, why = '') { n = clampInt(n, 0, MONEY_MAX); if (!n) return S.k; const before = S.k; S.k = Math.min(MONEY_MAX, S.k + n); S.earned += S.k - before; save(); emit('money', { balance: S.k, delta: S.k - before, why }); return S.k; },
    spend(n, why = '') { n = clampInt(n, 0, MONEY_MAX); if (n > S.k) return false; if (!n) return true; S.k -= n; S.spent += n; save(); emit('money', { balance: S.k, delta: -n, why }); return true; },
    stats: () => ({ earned: S.earned, spent: S.spent, sold: S.sold, bought: S.bought })
  };

  /* ---------- bag ---------- */
  const kinds = () => Object.keys(S.bag).length;
  const bag = {
    count: id => S.bag[id] || 0,
    has: (id, n = 1) => (S.bag[id] || 0) >= n,
    /* room for n more of id? (a new kind needs a free slot; a stack stops at STACK_MAX) */
    room: (id, n = 1) => { if (!ITEMS[id]) return 0; const have = S.bag[id] || 0; if (!have && kinds() >= BAG_SLOTS) return 0; return Math.max(0, Math.min(n, STACK_MAX - have)); },
    add(id, n = 1) { n = clampInt(n, 0, STACK_MAX); const fit = bag.room(id, n); if (fit <= 0) return 0; S.bag[id] = (S.bag[id] || 0) + fit; save(); emit('add', { id, n: fit, total: S.bag[id] }); return fit; },
    remove(id, n = 1) { n = clampInt(n, 0, STACK_MAX); if (n <= 0 || (S.bag[id] || 0) < n) return false; S.bag[id] -= n; if (S.bag[id] <= 0) delete S.bag[id]; save(); emit('remove', { id, n, total: S.bag[id] || 0 }); return true; },
    list: () => Object.keys(S.bag).map(id => ({ id, n: S.bag[id], item: ITEMS[id] })).sort((a, b) => (a.item.kind > b.item.kind ? 1 : a.item.kind < b.item.kind ? -1 : a.item.name.localeCompare(b.item.name))),
    kinds, slots: BAG_SLOTS
  };

  /* ---------- trading ---------- */
  function buy(shop, id, n = 1) {
    const it = ITEMS[id]; n = clampInt(n, 1, STACK_MAX);
    if (!it || !it.buy || !shop || !shop.stock || !shop.stock.includes(id)) return { ok: false, reason: 'They do not sell that.' };
    const cost = it.buy * n;
    if (!money.can(cost)) return { ok: false, reason: 'You need K' + cost + ' (you have K' + S.k + ').' };
    if (bag.room(id, n) < n) return { ok: false, reason: bag.has(id) ? 'You cannot carry more than ' + STACK_MAX + ' of those.' : 'Your bag is full.' };
    money.spend(cost, 'buy:' + id); bag.add(id, n); S.bought += n; save(); emit('buy', { id, n, cost, shop: shop.name });
    return { ok: true, id, n, cost };
  }
  function sell(shop, id, n = 1, bonus = 1) {
    const it = ITEMS[id]; n = clampInt(n, 1, STACK_MAX);
    if (!it || !shopBuys(shop, id)) return { ok: false, reason: 'They are not buying that.' };
    if (!bag.has(id, n)) return { ok: false, reason: 'You do not have that many.' };
    const gain = sellPrice(id, bonus) * n; bag.remove(id, n); money.add(gain, 'sell:' + id); S.sold += n; save(); emit('sell', { id, n, gain, shop: shop && shop.name });
    return { ok: true, id, n, gain };
  }
  /* eat / drink: removes one and tells the caller which pose to play */
  function consume(id) {
    const it = ITEMS[id]; if (!it || !it.use) return { ok: false, reason: 'You cannot use that. Maybe give it to a friend?' };
    if (!bag.remove(id, 1)) return { ok: false, reason: 'You do not have one.' };
    emit('use', { id }); return { ok: true, id, use: it.use };
  }
  /* the item a resident would most like: best gift value first, then the cheapest (keep the good stuff) */
  function giftChoice() {
    const g = bag.list().filter(e => e.item.gift > 0).sort((a, b) => b.item.gift - a.item.gift || a.item.buy - b.item.buy);
    return g.length ? g[0].id : null;
  }
  function gift(id) {
    const it = ITEMS[id]; if (!it || !it.gift) return { ok: false, reason: 'That is not a gift.' };
    if (!bag.remove(id, 1)) return { ok: false, reason: 'You do not have one.' };
    emit('gift', { id, gift: it.gift }); return { ok: true, id, gift: it.gift };
  }

  /* ---------- per frame: follow the signed-in player, finish a pending migration ---------- */
  let t = 0;
  function update(dt) {
    if ((t -= dt) > 0) return; t = 2;
    const n = getSlot() || 'guest'; if (n !== slot) { save(); slot = n; load(); emit('slot', { slot }); emit('money', { balance: S.k, delta: 0, why: 'slot' }); return; }
    if (!S.migrated) migrate();
  }
  return { money, bag, buy, sell, consume, gift, giftChoice, on, update, save, state: () => JSON.parse(JSON.stringify(S)), slot: () => slot, reload: load };
}
