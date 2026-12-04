/* ==========================================================================
   shops.js — Gameplay Phase 3: Inventory and Money, the part you see and touch. Plugs into the earlier phases without editing them:
     - BAG (Tab key or the 🎒 chip): your kwacha and items; eat/drink with a pose, give gifts through the resident dialogue, throw things away.
     - SHOP PANEL: buy and sell. Opened by
         * every mall shop (registered as an interactable at its shop door, from malldata.js),
         * the Mini Town market stalls (also BUYS your fish, mangoes and corn),
         * the hotel gift shop, bar, restaurant and the Daily Cup (the old free menus now cost kwacha; the pose is still played).
     - RESIDENTS (dialogue.js topics, group "shop"): bartender, waiters, chef, gardener and receptionist sell; the chef buys fish at +25 %.
       "Give a gift" (built-in topic of Phase 2) now gives the best gift in your bag: +1..+4 relationship points, once per resident a day.
     - FISHING (actions.js onCatch): what you catch goes into the bag and can be sold or cooked for friends.
     - GATES: I.gate() refuses an action with meta.price you cannot pay or meta.requires an item you do not hold (Phase 4 quests use it).
   Services for later phases: I.services.inventory (bag, buy, sell, gift, on) and I.services.money (balance, add, spend).
   Every string is placed with textContent only.
   ========================================================================== */
import { ITEMS, SHOPS, MALL_SHOP, JOB_SHOP, FISH_ITEM, itemInfo, sellPrice, shopBuys } from './inventorydata.js';
import { POSE } from './pose.js';

const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const KIND_LABEL = { meal: 'Meal', drink: 'Drink', snack: 'Snack', gift: 'Gift', fish: 'Fish', junk: 'Junk' };

export function createEconomy({ I, inv, actions, dialogue, controls, host, toast = () => {}, worldSpots = [], underActive = () => false }) {
  const { money, bag } = inv;
  const css = el('style'); css.textContent = `
  .sh-chip{border:1px solid var(--line);background:rgba(10,14,26,.78);color:#ffe9ae}
  .sh-panel{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);z-index:44;width:min(440px,calc(100% - 24px));max-height:min(80vh,600px);overflow:auto;padding:16px;border-radius:16px;border:1px solid var(--line);background:rgba(10,14,26,.95);color:var(--ink);font:500 14px var(--font-ui)}
  .sh-panel h2{margin:0 0 2px;font-size:18px;padding-right:40px}.sh-panel h3{margin:14px 0 4px;font-size:13px;letter-spacing:.05em;text-transform:uppercase;opacity:.7}
  .sh-sub{opacity:.75;font-size:12.5px;margin-bottom:8px}
  .sh-row{display:flex;gap:10px;align-items:center;margin:6px 0;padding:8px 10px;border-radius:10px;background:rgba(255,255,255,.06)}
  .sh-ic{font-size:22px;width:30px;text-align:center}.sh-nm{flex:1;min-width:0}.sh-nm small{display:block;opacity:.65;font-size:11.5px}
  .sh-btn{min-height:40px;min-width:64px;padding:6px 12px;border-radius:999px;border:1px solid var(--line);background:rgba(255,179,92,.94);color:#1a1208;font:700 13px var(--font-ui);cursor:pointer;white-space:nowrap}
  .sh-btn.ghost{background:rgba(255,255,255,.1);color:var(--ink)}.sh-btn[disabled]{opacity:.45;cursor:not-allowed}
  .sh-x{position:absolute;right:6px;top:6px;min-width:44px;min-height:44px;border:0;background:none;color:var(--ink);font-size:22px;cursor:pointer}
  .sh-foot{display:flex;gap:8px;margin-top:10px}.sh-empty{opacity:.6;padding:6px 2px}
  [hidden].sh-panel,[hidden].sh-chip{display:none}`;
  document.head.appendChild(css);
  const chip = el('button', 'hud dock-btn sh-chip'); chip.type = 'button'; chip.title = 'Bag (Tab)'; chip.setAttribute('aria-label', 'Open your bag');
  chip.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6V5a3 3 0 0 1 6 0v1"/><rect x="4.5" y="6" width="15" height="15" rx="4.5"/><path d="M4.5 11.5h15"/><rect x="8.5" y="14.5" width="7" height="4" rx="1.5"/></svg><span class="dock-badge"></span>';          // an icon, not a label; the badge counts the kinds of item you carry
  const panel = el('div', 'sh-panel'); panel.hidden = true; panel.setAttribute('role', 'dialog');
  ['pointerdown', 'click', 'wheel', 'touchstart'].forEach(ev => panel.addEventListener(ev, x => x.stopPropagation(), { passive: true }));
  (document.getElementById('dock') || host).appendChild(chip); host.appendChild(panel);
  let mode = null;                                                  // { type: 'bag' } | { type: 'shop', shop, title, venue }
  const paintChip = () => {
    const n = bag.kinds(); chip.querySelector('.dock-badge').textContent = n ? String(n) : '';
    chip.setAttribute('aria-label', 'Open your bag: K' + money.balance() + ', ' + n + (n === 1 ? ' kind of item' : ' kinds of item')); chip.title = 'Bag (Tab) · K' + money.balance();
  };
  paintChip(); money.balance();
  const release = () => { try { controls.releaseLock && controls.releaseLock(); } catch (_) { /* optional */ } };
  const close = () => { panel.hidden = true; mode = null; };
  const head = (title, sub) => {
    panel.textContent = '';
    const x = el('button', 'sh-x', '×'); x.type = 'button'; x.setAttribute('aria-label', 'Close'); x.onclick = close; panel.appendChild(x);
    panel.appendChild(el('h2', '', title)); panel.appendChild(el('div', 'sh-sub', sub));
  };
  const btn = (label, fn, ghost, disabled) => { const b = el('button', 'sh-btn' + (ghost ? ' ghost' : ''), label); b.type = 'button'; if (disabled) b.disabled = true; b.onclick = fn; return b; };
  const row = (it, title, sub, ...buttons) => { const r = el('div', 'sh-row'); const nm = el('div', 'sh-nm'); nm.appendChild(el('div', '', title)); if (sub) nm.appendChild(el('small', '', sub)); r.append(el('div', 'sh-ic', it.icon), nm, ...buttons); return r; };

  /* ---------- using what you carry ---------- */
  function useItem(id, where) {
    const r = inv.consume(id); if (!r.ok) { toast(r.reason, 2.6); return false; }
    const code = r.use.pose === 'drink' ? POSE.drink : POSE.eat;
    const a = where && where.seat ? { anchor: Object.assign({}, where.seat, { y: where.seat.y - 0.2 }) } : {};
    actions.perform(code, Object.assign({ secs: r.use.secs || 10, label: r.use.msg }, a)); return true;
  }

  /* ---------- the bag ---------- */
  function paintBag() {
    head('Your bag', 'K' + money.balance() + ' · ' + bag.kinds() + ' of ' + bag.slots + ' slots used. Eat and drink here; gifts go to residents (Talk → Chat… → Give a gift).');
    const list = bag.list();
    if (!list.length) panel.appendChild(el('div', 'sh-empty', 'Empty. Buy something at a shop, or go fishing.'));
    list.forEach(e => {
      const it = e.item, sub = KIND_LABEL[it.kind] + (it.gift ? ' · gift +' + it.gift : '') + (it.sell ? ' · sells for K' + it.sell : '');
      const bs = [];
      if (it.use) bs.push(btn(it.use.pose === 'drink' ? 'Drink' : 'Eat', () => { if (useItem(e.id)) close(); }));
      bs.push(btn('Drop', () => { bag.remove(e.id, 1); paintBag(); paintChip(); }, true));
      panel.appendChild(row(it, it.name + (e.n > 1 ? '  ×' + e.n : ''), sub, ...bs));
    });
    const s = money.stats(); panel.appendChild(el('div', 'sh-sub', 'Earned K' + s.earned + ' · spent K' + s.spent));
  }
  function openBag() { mode = { type: 'bag' }; paintBag(); panel.hidden = false; release(); }

  /* ---------- a shop ---------- */
  function paintShop() {
    const m = mode, shop = m.shop;
    head(m.title || shop.name, 'K' + money.balance() + ' in your pocket · bag ' + bag.kinds() + '/' + bag.slots);
    shop.stock.forEach(id => {
      const it = ITEMS[id]; if (!it) return;
      const can = money.can(it.buy);
      panel.appendChild(row(it, it.name, it.gift ? 'Gift · +' + it.gift + ' with a resident' : KIND_LABEL[it.kind], btn('K' + it.buy, () => buyOne(id), false, !can)));
    });
    const sellable = bag.list().filter(e => shopBuys(shop, e.id));
    if (sellable.length) {
      panel.appendChild(el('h3', '', 'Sell'));
      sellable.forEach(e => panel.appendChild(row(e.item, e.item.name + '  ×' + e.n, 'K' + sellPrice(e.id) + ' each', btn('Sell 1', () => sellOne(e.id), true), e.n > 1 ? btn('Sell all', () => sellOne(e.id, e.n), true) : el('span'))));
    } else if (shop.buys) panel.appendChild(el('div', 'sh-sub', 'They buy fish, mangoes and corn. Go fishing!'));
    if (m.venue && m.venue.seat) { const f = el('div', 'sh-foot'); f.appendChild(btn('Just sit', () => { close(); actions.perform(POSE.sit, { anchor: m.venue.seat }); }, true)); panel.appendChild(f); }
  }
  function buyOne(id) {
    const m = mode; if (!m || m.type !== 'shop') return;
    const r = inv.buy(m.shop, id, 1); if (!r.ok) { toast(r.reason, 2.8); paintShop(); return; }
    if (m.venue && m.venue.eatHere) { close(); if (!useItem(id, m.venue)) toast('You bought ' + ITEMS[id].name + '.', 2.4); return; }
    toast('Bought ' + ITEMS[id].name + ' for K' + r.cost + '. It is in your bag.', 2.8); paintShop();
  }
  function sellOne(id, n = 1) {
    const m = mode; if (!m || m.type !== 'shop') return;
    const r = inv.sell(m.shop, id, n, m.shop.bonus || 1); if (!r.ok) { toast(r.reason, 2.8); paintShop(); return; }
    toast('Sold ' + (r.n > 1 ? r.n + ' × ' : '') + ITEMS[id].name + ' for K' + r.gain + '.', 2.8); paintShop();
  }
  function openShop(shopId, o = {}) {
    const shop = typeof shopId === 'string' ? SHOPS[shopId] : shopId; if (!shop) return false;
    mode = { type: 'shop', shop, title: o.title || shop.name, venue: o.venue || null }; paintShop(); panel.hidden = false; release(); return true;
  }

  /* ---------- hotel and coffee-shop hotspots (actions.js) now cost money ---------- */
  const SPOT_SHOP = { shop: ['giftshop', false], coffee: ['coffee', true], bar: ['bar', true], dine: ['restaurant', true] };
  function useSpot(s) {
    const m = SPOT_SHOP[s.kind]; if (!m) return false;
    return openShop(m[0], { title: s.label ? s.label.replace(/\s*\(.*$/, '') : undefined, venue: { seat: s.seat || null, eatHere: m[1] } });
  }

  /* ---------- shops in the world: mall doors and market stalls ---------- */
  worldSpots.forEach(w => I.register({
    id: 'shop:' + w.id, group: 'shops', kind: 'shop', name: w.name, pos: w.pos, r: w.r || 4.2, ignoreR: w.ignoreR === undefined ? 3.5 : w.ignoreR, los: w.los !== false, floorTol: 1.4,
    enabled: () => !underActive(), meta: { shop: w.shop }, actions: [{ id: 'shop', label: w.verb || 'Shop', run: () => { openShop(w.shop, { title: w.name }); } }]
  }));

  /* ---------- gates: price and required item (every ctx may lack meta: dialogue passes its own ctx) ---------- */
  I.gate(ctx => {
    const m = (ctx && ctx.meta) || {};
    if (m.price && !money.can(m.price)) return 'You need K' + m.price + ' (you have K' + money.balance() + ').';
    if (m.requires && !bag.has(m.requires)) return 'You need: ' + ((itemInfo(m.requires) || {}).name || m.requires) + '.';
    return true;
  });

  /* ---------- residents: sell, buy, gift ---------- */
  const jobShop = c => (c.npc && c.npc.job && JOB_SHOP[c.npc.job]) || null;
  const SHORT = ['That is K%C, friend, and your pocket says K%H. Come back with more.', 'Ha, K%C and you have K%H? Nice try.'];
  const seen = new Set();
  Object.entries(JOB_SHOP).forEach(([, j]) => {
    const shop = SHOPS[j.shop]; if (!shop) return;
    shop.stock.forEach(id => {
      const tid = 'buy:' + j.shop + ':' + id; if (seen.has(tid)) return; seen.add(tid);
      const it = ITEMS[id];
      dialogue.topics.add({ id: tid, group: 'shop', label: it.name + ' (K' + it.buy + ')', when: c => { const js = jobShop(c); return !!js && js.shop === j.shop; },
        run: c => {
          const r = inv.buy(shop, id, 1), js = jobShop(c);
          if (!r.ok) return { say: /need K/.test(r.reason) ? SHORT[0].replace('%C', it.buy).replace('%H', money.balance()) : r.reason, mood: 'neutral' };
          paintChip(); return { say: js.line + ' That is K' + r.cost + ', into your bag it goes.', mood: 'happy' };
        } });
    });
  });
  dialogue.topics.add({ id: 'sellfish', group: 'shop', label: 'Sell my fish', when: c => { const js = jobShop(c); return !!js && !!js.buysFish; },
    run: c => {
      const bonus = jobShop(c).buysFish, fish = bag.list().filter(e => e.item.kind === 'fish');
      if (!fish.length) return { say: 'Fish? Bring me something from the lake and I will pay more than the market does.', mood: 'curious' };
      let total = 0, n = 0; fish.forEach(e => { const r = inv.sell({ name: 'Head chef', buys: ['fish'] }, e.id, e.n, bonus); if (r.ok) { total += r.gain; n += r.n; } });
      paintChip(); return { say: 'Lovely, ' + n + ' fish for the pot. K' + total + ' for you. Fresh is best.', mood: 'excited', gain: 1 };
    } });
  const GIFT_LINES = { 1: 'That is thoughtful. Natotela!', 2: 'You really did not have to. I love it.', 3: 'Oh! This is wonderful. You are too kind.', 4: 'I... wow. I do not know what to say. Thank you!' };
  const giveGift = c => {
    const id = inv.giftChoice();
    if (!id) return { say: 'No gift? Your company is gift enough, honestly.', mood: 'happy' };
    if (c.rel && c.rel.f && c.rel.f.giftDay === c.day) return { say: 'You already spoiled me today. Save something for tomorrow!', mood: 'happy' };
    const r = inv.gift(id); if (!r.ok) return { say: r.reason, mood: 'neutral' };
    paintChip(); return { say: 'A ' + ITEMS[id].name.toLowerCase() + '? ' + GIFT_LINES[r.gift], mood: 'excited', gain: r.gift, flag: { giftDay: c.day } };
  };

  /* ---------- fishing ---------- */
  const caught = i => {
    const id = FISH_ITEM[i]; if (!id) return;
    if (bag.add(id, 1)) toast('You caught ' + ITEMS[id].name + ' (' + ITEMS[id].note + '). In your bag, worth K' + ITEMS[id].sell + '.', 4.5);
    else toast('You caught ' + ITEMS[id].name + ' but your bag is full, so it swam away.', 4.5);
  };

  /* ---------- keys, chip, repaint ---------- */
  chip.onclick = () => { if (mode && mode.type === 'bag') close(); else openBag(); };
  window.addEventListener('keydown', e => {
    if (e.repeat || e.ctrlKey || e.metaKey || e.altKey) return;
    const t = e.target && e.target.tagName; if (t === 'INPUT' || t === 'TEXTAREA' || t === 'SELECT') return;
    if (e.code === 'Tab') { e.preventDefault(); if (mode && mode.type === 'bag') close(); else openBag(); }
    else if (e.code === 'Escape' && !panel.hidden) close();
  });
  const repaint = () => { paintChip(); if (!panel.hidden && mode) { if (mode.type === 'bag') paintBag(); else paintShop(); } };
  money.balance(); inv.on('money', repaint); inv.on('add', repaint); inv.on('remove', repaint); inv.on('slot', repaint);
  I.services.inventory = { bag, buy: inv.buy, sell: inv.sell, gift: inv.gift, on: inv.on, giveGift, state: inv.state };
  I.services.money = money; I.services.shops = { open: openShop, useSpot, close, openBag };
  return { openShop, openBag, close, useSpot, caught, giveGift, repaint, get mode() { return mode && mode.type; }, panel, chip };
}
