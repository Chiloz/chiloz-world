/* ==========================================================================
   quests.js — things to earn. "Kopala Journal" (key Q or the coin chip):
   - a wallet in kwacha;
   - 72 gold JOKACHI coins spread over the city, FIN TOWER plaza, Mini Town, mall, coffee shop, Samfya hotel, sports ground and the villa
     (one instanced mesh = one draw call; they spin and bob; walk through one to take it; they come back every real-world day);
   - errands that tick off by themselves while you play: visit the places, fish, take a photo, swim, sit, dance, wave, ...
   Progress lives in this browser (localStorage, one slot per signed-in uid or guest). It never touches the network, so it cannot break
   online play and costs nothing to run. Every string from anywhere else goes in with textContent only.
   createQuests({ scene, terrainH, controls, host, colliders, getPose, getName, toast }) -> { update(dt, t), open(), close(), state }
   ========================================================================== */
/* global THREE */
import { CITY_PAD, TOWN_PAD, SPORT_PAD, MALL, COFFEE, FIN_TOWER, TERRAIN_HOLES } from './layout.js';
import { VILLA, HOTEL } from './config.js';
import { POSE } from './pose.js';

const KEY = 'chilozworld.quests.v1';
const COIN_K = 5, R = 1.5;
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const today = () => { const d = new Date(); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); };
const rng = seed => () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296;

/* named places: centre + half size of the area that counts as "being there" */
const PLACES = [
  { id: 'city',   name: 'KOPALA city centre',  x: CITY_PAD.x, z: CITY_PAD.z, hx: CITY_PAD.hx, hz: CITY_PAD.hz, coins: 12 },
  { id: 'tower',  name: 'FIN TOWER plaza',     x: FIN_TOWER.x, z: FIN_TOWER.z - 24, hx: 40, hz: 18, coins: 6 },   // the court in front of FIN's entrance (it faces north)
  { id: 'town',   name: 'Mini Town',           x: TOWN_PAD.x, z: TOWN_PAD.z, hx: TOWN_PAD.hx, hz: TOWN_PAD.hz, coins: 14 },
  { id: 'mall',   name: 'the Mall',            x: MALL.land.x, z: MALL.land.z, hx: MALL.land.hx, hz: MALL.land.hz, coins: 8 },
  { id: 'coffee', name: 'the Coffee Shop',     x: COFFEE.site.x, z: COFFEE.site.z, hx: COFFEE.site.hx, hz: COFFEE.site.hz, coins: 5 },
  { id: 'hotel',  name: 'Samfya hotel & beach', x: (HOTEL.x0 + HOTEL.x1) / 2, z: (HOTEL.z0 + HOTEL.z1) / 2, hx: (HOTEL.x1 - HOTEL.x0) / 2 + 10, hz: (HOTEL.z1 - HOTEL.z0) / 2, coins: 14 },
  { id: 'sport',  name: 'the sports ground',   x: SPORT_PAD.x, z: SPORT_PAD.z, hx: SPORT_PAD.hx, hz: SPORT_PAD.hz, coins: 8 },
  { id: 'villa',  name: 'the Villa',           x: VILLA.x, z: VILLA.z, hx: 30, hz: 30, coins: 5 }
];
const where = (x, z) => PLACES.filter(p => Math.abs(x - p.x) < p.hx && Math.abs(z - p.z) < p.hz).map(p => p.id);

/* errands: `ev` is the counter they watch, `n` how many, `k` kwacha reward */
const ERRANDS = [
  { id: 'v_city',   t: 'Tourist: stand in the KOPALA city centre', ev: 'at:city', n: 1, k: 20 },
  { id: 'v_tower',  t: 'Look up at FIN TOWER from its plaza', ev: 'at:tower', n: 1, k: 20 },
  { id: 'v_town',   t: 'Take a walk through Mini Town', ev: 'at:town', n: 1, k: 20 },
  { id: 'v_mall',   t: 'Window-shop at the Mall', ev: 'at:mall', n: 1, k: 20 },
  { id: 'v_coffee', t: 'Visit the Coffee Shop', ev: 'at:coffee', n: 1, k: 20 },
  { id: 'v_hotel',  t: 'Reach the beach at the JOKACHI Grand', ev: 'at:hotel', n: 1, k: 30 },
  { id: 'v_sport',  t: 'Jog onto the sports ground', ev: 'at:sport', n: 1, k: 20 },
  { id: 'v_villa',  t: 'Peek at the Villa', ev: 'at:villa', n: 1, k: 30 },
  { id: 'fish3',    t: 'Catch 3 fish', ev: 'fish', n: 3, k: 60 },
  { id: 'swim',     t: 'Go for a swim (10 seconds in deep water)', ev: 'swim', n: 10, k: 40 },
  { id: 'sit',      t: 'Sit down and rest 3 times', ev: 'sit', n: 3, k: 30 },
  { id: 'dance',    t: 'Dance for 20 seconds', ev: 'dance', n: 20, k: 40 },
  { id: 'friends',  t: 'Wave at someone (or at nobody, we will not judge)', ev: 'wave', n: 1, k: 15 },
  { id: 'coins20',  t: 'Collect 20 coins', ev: 'coin', n: 20, k: 100 },
  { id: 'coins60',  t: 'Collect 60 coins in total', ev: 'coin', n: 60, k: 300 }
];

export function createQuests({ scene, terrainH, controls, host, colliders = [], getPose = () => 0, getName = () => '', toast = () => {}, getSlot = () => 'guest', money = null }) {
  /* Phase 3: when `money` (inventory.js) is given it owns the kwacha; the journal only pays into it */
  const addK = n => { if (money) money.add(n, 'journal'); else S.kwacha += n; };
  const bal = () => (money ? money.balance() : S.kwacha);
  let S = { v: 1, kwacha: 0, lifetimeCoins: 0, done: {}, prog: {}, day: today(), taken: {} };
  let slot = getSlot() || 'guest'; const storeKey = () => KEY + '.' + slot;
  const fresh = () => ({ v: 1, kwacha: 0, lifetimeCoins: 0, done: {}, prog: {}, day: today(), taken: {} });
  const load = () => { try { const j = JSON.parse(localStorage.getItem(storeKey()) || 'null'); if (j && j.v === 1) S = Object.assign(S, j); } catch (e) { /* private mode: play without saving */ } if (S.day !== today()) { S.day = today(); S.taken = {}; } };
  const save = () => { try { localStorage.setItem(storeKey(), JSON.stringify(S)); } catch (e) { /* ignore */ } };
  load();

  /* ---------- coins ---------- */
  const spots = [], why = {};
  PLACES.forEach((p, pi) => {
    const r = rng(7919 * (pi + 3)); let tries = 0, got = 0;
    while (got < p.coins && tries++ < 400) {
      const x = p.x + (r() * 2 - 1) * p.hx * 0.85, z = p.z + (r() * 2 - 1) * p.hz * 0.85, y = terrainH(x, z);
      if (y < -2.5) { why[p.id + ':water'] = (why[p.id + ':water'] || 0) + 1; continue; }                                                                    // never in the water
      if (TERRAIN_HOLES.some(h => x > h.x0 - 2 && x < h.x1 + 2 && z > h.z0 - 2 && z < h.z1 + 2)) continue;                // never over a pool
      if (colliders.some(c => x > c.x0 - 1.1 && x < c.x1 + 1.1 && z > c.z0 - 1.1 && z < c.z1 + 1.1)) { why[p.id + ':wall'] = (why[p.id + ':wall'] || 0) + 1; continue; }   // never inside a wall
      if (spots.some(s => (s.x - x) ** 2 + (s.z - z) ** 2 < 36)) continue;                       // spread out
      spots.push({ x, z, y: y + 0.9, id: p.id + got }); got++;
    }
  });
  const geo = new THREE.CylinderGeometry(0.55, 0.55, 0.1, 24); geo.rotateX(Math.PI / 2);
  const mat = new THREE.MeshLambertMaterial({ color: 0xf2b72a, emissive: 0x8a5a00, emissiveIntensity: 0.55 });
  const mesh = new THREE.InstancedMesh(geo, mat, spots.length); mesh.frustumCulled = false; mesh.name = 'JOKACHI_COINS'; scene.add(mesh);
  const M = new THREE.Object3D();
  const draw = t => {
    spots.forEach((s, i) => {
      if (S.taken[s.id]) { M.position.set(0, -500, 0); M.scale.set(0.001, 0.001, 0.001); }
      else { M.position.set(s.x, s.y + Math.sin(t * 2 + i) * 0.12, s.z); M.rotation.set(0, t * 2.2 + i, 0); M.scale.set(1, 1, 1); }
      M.updateMatrix(); mesh.setMatrixAt(i, M.matrix);
    });
    mesh.instanceMatrix.needsUpdate = true;
  };

  /* ---------- errands ---------- */
  const hooks = [];                                                   // Phase 4: questworld.js listens to coin / swim / dance / sit / wave through here
  const bump = (ev, by = 1) => {
    hooks.forEach(f => { try { f(ev, by); } catch (e) { console.warn('[journal] hook', e); } });
    let changed = false;
    ERRANDS.forEach(e => {
      if (e.ev !== ev || S.done[e.id]) return;
      const p = e.ev === 'coin' ? S.lifetimeCoins : (S.prog[e.id] = Math.min(e.n, (S.prog[e.id] || 0) + by));
      if (p >= e.n) { S.done[e.id] = 1; addK(e.k); toast('Errand done: ' + e.t + '  +K' + e.k, 4.5); changed = true; }
    });
    return changed;
  };

  /* ---------- the panel ---------- */
  const css = el('style'); css.textContent = `
  .q-chip{border:1px solid var(--line);background:rgba(10,14,26,.78);color:#ffe9ae}
  .q-panel{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);z-index:42;width:min(420px,calc(100% - 24px));max-height:min(78vh,560px);overflow:auto;padding:16px;border-radius:16px;border:1px solid var(--line);background:rgba(10,14,26,.94);color:var(--ink);font:500 14px var(--font-ui)}
  .q-panel h2{margin:0 0 4px;font-size:18px}.q-panel .q-sub{opacity:.7;margin-bottom:10px;font-size:12.5px}
  .q-row{display:flex;gap:10px;align-items:center;margin:7px 0;padding:8px 10px;border-radius:10px;background:rgba(255,255,255,.06)}.q-row.done{opacity:.55}
  .q-row b{margin-left:auto;color:#ffe9ae;white-space:nowrap}.q-bar{height:4px;border-radius:2px;background:rgba(255,255,255,.15);margin-top:4px}.q-bar i{display:block;height:100%;border-radius:2px;background:#f2b72a}
  .q-x{position:absolute;right:10px;top:8px;min-width:44px;min-height:44px;border:0;background:none;color:var(--ink);font-size:20px;cursor:pointer}
  .q-tabs{display:flex;gap:6px;margin:0 0 10px;flex-wrap:wrap}.q-tab{padding:6px 12px;border-radius:999px;border:1px solid var(--line);background:rgba(255,255,255,.06);color:var(--ink);font:700 12.5px var(--font-ui);cursor:pointer;min-height:34px}
  .q-tab[aria-selected=true]{background:#f2b72a;color:#1a1200;border-color:#f2b72a}
  [hidden].q-panel,[hidden].q-chip{display:none}`;
  document.head.appendChild(css);
  const chip = el('button', 'hud dock-btn q-chip'); chip.type = 'button'; chip.title = 'Kopala Journal (Q)'; chip.setAttribute('aria-label', 'Open the Kopala Journal');
  chip.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M6.5 3.5H18a1 1 0 0 1 1 1V20H7.5a2.5 2.5 0 0 1-2.5-2.5V5a1.5 1.5 0 0 1 1.5-1.5z"/><path d="M5 17.5A2.5 2.5 0 0 1 7.5 15H19"/><path d="M9.5 8h6M9.5 11h4"/></svg>';
  const panel = el('div', 'q-panel'); panel.hidden = true; panel.setAttribute('role', 'dialog'); panel.setAttribute('aria-label', 'Kopala Journal');
  (document.getElementById('dock') || host).appendChild(chip); host.appendChild(panel);
  const coinsToday = () => spots.filter(s => S.taken[s.id]).length;
  const paintChip = () => { const t = 'Kopala Journal (Q) · K' + bal() + ' · coins today ' + coinsToday() + '/' + spots.length; chip.title = t; chip.setAttribute('aria-label', 'Open the ' + t); };
  function paint() {
    panel.textContent = '';
    const x = el('button', 'q-x', '×'); x.type = 'button'; x.setAttribute('aria-label', 'Close'); x.onclick = close; panel.appendChild(x);
    panel.appendChild(el('h2', '', 'Kopala Journal' + (getName() ? ' · ' + getName() : '')));
    panel.appendChild(el('div', 'q-sub', 'K' + bal() + ' in your pocket · coins today ' + coinsToday() + '/' + spots.length + ' (they grow back tomorrow) · ' + S.lifetimeCoins + ' collected ever. Saved on this device.'));
    if (tabs.length) {                                              // Phase 4: Quests and Atlas tabs sit next to the errands
      const bar = el('div', 'q-tabs'); bar.setAttribute('role', 'tablist');
      [{ id: 'errands', label: 'Errands' }].concat(tabs).forEach(t => { const b = el('button', 'q-tab', t.label + (t.badge && t.badge() ? ' · ' + t.badge() : '')); b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', String(t.id === curTab)); b.onclick = () => { curTab = t.id; paint(); }; bar.appendChild(b); });
      panel.appendChild(bar);
      const ext = tabs.find(t => t.id === curTab);
      if (ext) { const box = el('div'); panel.appendChild(box); try { ext.paint(box); } catch (e) { box.textContent = 'This page could not be drawn.'; console.warn('[journal] tab', e); } return; }
    }
    ERRANDS.forEach(e => {
      const p = e.ev === 'coin' ? Math.min(e.n, S.lifetimeCoins) : (S.prog[e.id] || 0), row = el('div', 'q-row' + (S.done[e.id] ? ' done' : ''));
      const left = el('div'); left.appendChild(el('div', '', (S.done[e.id] ? '✓ ' : '') + e.t));
      if (e.n > 1) { const bar = el('div', 'q-bar'), i = el('i'); i.style.width = Math.round(p / e.n * 100) + '%'; bar.appendChild(i); left.append(bar, el('small', '', Math.floor(p) + ' / ' + e.n)); }
      row.append(left, el('b', '', 'K' + e.k)); panel.appendChild(row);
    });
  }
  const tabs = []; let curTab = 'errands';
  function open(tab) { if (tab && (tab === 'errands' || tabs.some(t => t.id === tab))) curTab = tab; paint(); panel.hidden = false; } function close() { panel.hidden = true; }
  chip.onclick = () => (panel.hidden ? open() : close());
  window.addEventListener('keydown', e => { if (e.repeat || e.ctrlKey || e.metaKey || e.altKey) return; const t = e.target && e.target.tagName; if (t === 'INPUT' || t === 'TEXTAREA') return; if (e.code === 'KeyQ') (panel.hidden ? open() : close()); else if (e.code === 'Escape' && !panel.hidden) close(); });
  paintChip(); chip.hidden = false;

  /* ---------- per-frame ---------- */
  let slotT = 0, clock = 0, fishT = 0, lastPose = -1, danceT = 0, swimT = 0, atT = 0, saveT = 0, dirty = false;
  function update(dt, t) {
    if ((slotT -= dt) <= 0) { slotT = 2; const n = getSlot() || 'guest'; if (n !== slot) { save(); slot = n; S = fresh(); load(); paintChip(); if (!panel.hidden) paint(); } }
    clock += dt; const p = controls.player, px = p.x, pz = p.z;
    for (let i = 0; i < spots.length; i++) {                                                      // pick up coins: cheap 2D + height test
      const s = spots[i]; if (S.taken[s.id]) continue;
      const dx = s.x - px, dz = s.z - pz;
      if (dx * dx + dz * dz < R * R && Math.abs((p.y !== undefined ? p.y : s.y) - s.y) < 3) {
        S.taken[s.id] = 1; addK(COIN_K); S.lifetimeCoins++; bump('coin'); dirty = true; paintChip(); toast('+K' + COIN_K + '  (' + coinsToday() + '/' + spots.length + ' coins today)', 1.6);
        if (!panel.hidden) paint();
      }
    }
    draw(t);
    const pose = getPose();
    if (pose !== lastPose) {
      if (pose === POSE.sit || pose === POSE.lie) dirty = bump('sit') || dirty;
      if (pose === POSE.wave) dirty = bump('wave') || dirty;
      if (lastPose === POSE.fish && fishT >= 4) dirty = bump('fish') || dirty;
      fishT = 0; lastPose = pose;
    }
    if (pose === POSE.fish) fishT += dt;
    if (pose === POSE.dance) { danceT += dt; if (danceT >= 1) { danceT -= 1; dirty = bump('dance') || dirty; } } else danceT = 0;
    if (pose === POSE.swim) { swimT += dt; if (swimT >= 1) { swimT -= 1; dirty = bump('swim') || dirty; } } else swimT = 0;
    if ((atT -= dt) <= 0) { atT = 1; where(px, pz).forEach(id => { dirty = bump('at:' + id) || dirty; }); }
    if (dirty && (saveT -= dt) <= 0) { saveT = 3; dirty = false; save(); paintChip(); if (!panel.hidden) paint(); }
  }
  return { update, open, close, hooks, addTab: t => { tabs.push(t); }, isOpen: () => !panel.hidden, tab: () => curTab, state: () => JSON.parse(JSON.stringify(S)), coins: () => spots.length, bump: (ev, n) => { if (bump(ev, n)) { save(); paintChip(); } }, flush: save, spots, why, repaint: () => { paintChip(); if (!panel.hidden) paint(); },
    /* hands the old journal kwacha to inventory.js exactly once, only when this is the same player's slot */
    takeLegacy(forSlot) { if (forSlot !== slot) throw new Error('journal slot differs'); const n = S.kwacha || 0; if (n) { S.kwacha = 0; save(); } return n; },
    nearestCoin(x, z) { let b = null, bd = 1e9; spots.forEach(s => { if (S.taken[s.id]) return; const d = (s.x - x) ** 2 + (s.z - z) ** 2; if (d < bd) { bd = d; b = s; } }); if (!b) return null; const pl = PLACES.filter(p => Math.abs(b.x - p.x) < p.hx && Math.abs(b.z - p.z) < p.hz)[0]; return { x: b.x, z: b.z, place: pl ? pl.name : '' }; } };
}
