/* ==========================================================================
   interact.js — the Universal Interaction Framework (Gameplay Phase 1).

   One place that knows "what can I do here?". It owns detection, validation, the on-screen prompt and the lifecycle of an interaction.
   It owns NO game content: worlds, shops, NPCs, quests register themselves and the framework drives them.

     const I = createInteractions({ host, controls, getYaw, audio, toast, isBlocked });

   REGISTER (static things, removed with their group):
     const h = I.register({
       id: 'bench-12', group: 'town',          // group = the location / system that owns it: I.dispose('town') removes all of them
       kind: 'chair', name: 'Bench',           // kind only picks the prompt icon; name is shown above the buttons
       pos: { x, y, z } | () => ({ x, y, z }), // y = feet height of the spot; a function makes a moving target (an NPC)
       r: 2.2,                                 // reach in metres (flat distance)       floorTol: 1.2 (max height difference)
       priority: 0, facing: { yaw, cone },     // priority nudges the choice; facing = only usable from the front (cone in radians)
       los: true, ignoreR: 1.3,                // wall check from the player to the target; walls within ignoreR of the target are its own body
       enabled: () => true,                    // false hides it (wrong environment, closed shop, quest not started)
       state: {},                              // free-form: open/closed, stock, who is sitting ...
       actions: [{ id: 'sit', label: 'Sit', key: 'primary',
                   can: ctx => true | 'reason it is refused',
                   run: ctx => { ...; return { hold: true, onCancel() {} } } }]   // hold = it stays "in progress" until ctx.finish() / cancel
     });  h.setState({ open: true }); h.remove();

   PROVIDERS (things that appear and disappear with the player's position: residents, the nearest house door):
     I.provider({ id, group, scan(player) { return [def, def] } })     defs have the same shape; give each a stable id.

   WHAT RUNS: keyboard E or Z = the first action, Shift+E / Shift+Z = the second, every action is also a tappable button (phones).
   While something is in progress the prompt turns into "Stop (E)"; moving away, Escape, teleporting or a refused validation cancels it.

   FUTURE SYSTEMS PLUG IN WITHOUT EDITING THIS FILE:
     I.services.dialogue / .inventory / .money / .quests = whatever they export (every ctx carries `services`)
     I.gate(fn)        fn(ctx) -> true | 'reason'  runs before EVERY action (an item you must hold, a quest step, a closed shop)
     I.on('start' | 'done' | 'cancel' | 'refused' | 'prompt' | 'register' | 'remove', fn)   observers (quest progress, achievements, analytics)
     action.meta / obj.meta are passed through untouched (item ids, prices, quest ids, dialogue ids).
   Every string is placed with textContent only.
   ========================================================================== */
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const COARSE = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;
const ICON = { chair: '🪑', door: '🚪', npc: '💬', computer: '🖥️', tv: '📺', shop: '🛍️', item: '✋', lift: '🛗', inspect: '🔍', bed: '🛏️', water: '💧', food: '🍽️', object: '✦' };

export function createInteractions({ host, controls, getYaw = () => 0, audio = null, toast = () => {}, isBlocked = () => false, scanEvery = 0.1 }) {
  const items = new Map();                 // id -> object (registered)
  const providers = new Map();             // id -> provider
  const listeners = {};
  const gates = [];
  const services = {};
  let busy = null;                         // () => { label, stop } | null   an external "you are doing something" (actions.js sitting)
  let active = null;                       // { obj, action, ctx, at: {x,z}, t0, hold }
  let cands = [], current = null, shownKey = '', scanT = 0, clock = 0, last = null;

  /* ---------------- events ---------------- */
  const on = (ev, fn) => { (listeners[ev] = listeners[ev] || []).push(fn); return () => off(ev, fn); };
  const off = (ev, fn) => { const l = listeners[ev]; if (l) { const i = l.indexOf(fn); if (i >= 0) l.splice(i, 1); } };
  const emit = (ev, data) => { (listeners[ev] || []).slice().forEach(fn => { try { fn(data); } catch (e) { console.warn('[interact] listener', ev, e); } }); };

  /* ---------------- registration ---------------- */
  function norm(d) {
    const o = Object.assign({ kind: 'object', name: '', r: 2.2, floorTol: 1.2, priority: 0, los: true, ignoreR: 1.3, state: {}, group: 'world', actions: [] }, d);
    if (!o.id) throw new Error('interactable needs an id');
    if (!o.actions.length) throw new Error('interactable ' + o.id + ' has no actions');
    o.actions = o.actions.map((a, i) => Object.assign({ id: 'a' + i, label: 'Use' }, a));
    return o;
  }
  function register(def) {
    const o = norm(def); items.set(o.id, o); emit('register', o);
    return { id: o.id, obj: o, setState(p) { Object.assign(o.state, p); last = null; }, remove() { remove(o.id); } };
  }
  function remove(id) { const o = items.get(id); if (!o) return; if (active && active.obj.id === id) cancel('removed'); items.delete(id); emit('remove', o); last = null; }
  function dispose(group) { [...items.values()].filter(o => o.group === group).forEach(o => remove(o.id)); [...providers.values()].filter(p => p.group === group).forEach(p => providers.delete(p.id)); last = null; }
  function clear() { cancel('cleared'); items.clear(); providers.clear(); last = null; }
  function provider(p) { providers.set(p.id, Object.assign({ group: 'world' }, p)); return () => providers.delete(p.id); }
  const checkGates = ctx => { for (const g of gates) { const r = g(ctx); if (r !== true && r !== undefined) return typeof r === 'string' ? r : 'Not right now.'; } return true; };
  const gate = fn => { gates.push(fn); return () => { const i = gates.indexOf(fn); if (i >= 0) gates.splice(i, 1); }; };

  /* ---------------- validation ---------------- */
  const posOf = o => (typeof o.pos === 'function' ? o.pos() : o.pos);
  /* the straight line from the player to the target must not cross a wall (the target's own wall, within ignoreR, is allowed) */
  function lineClear(px, pz, tx, tz, ignoreR) {
    const dx = tx - px, dz = tz - pz, d = Math.hypot(dx, dz), stop = Math.max(0, d - ignoreR);
    for (let s = 0.5; s < stop; s += 0.4) if (controls.blockedXZ(px + dx / d * s, pz + dz / d * s)) return false;
    return true;
  }
  function valid(o, p, fy, yaw) {
    if (o.enabled && !o.enabled()) return null;
    const t = posOf(o); if (!t) return null;
    if (Math.abs((t.y === undefined ? fy : t.y) - fy) > o.floorTol) return null;
    const dx = t.x - p.x, dz = t.z - p.z, d = Math.hypot(dx, dz); if (d > o.r) return null;
    let face = 1;
    if (d > 0.4) { const fx = -Math.sin(yaw), fz = -Math.cos(yaw); face = (dx * fx + dz * fz) / d; if (o.requireFacing && face < 0.2) return null; }
    if (o.facing) { const a = Math.atan2(p.x - t.x, p.z - t.z); let df = Math.abs(((a - o.facing.yaw + Math.PI * 3) % (Math.PI * 2)) - Math.PI); if (df > (o.facing.cone || 1.6)) return null; }
    if (o.los && d > 0.8 && !lineClear(p.x, p.z, t.x, t.z, o.ignoreR)) return null;
    return { obj: o, d, face, score: d - 0.9 * face - o.priority };
  }
  function ctxFor(o, a) {
    return { obj: o, action: a, state: o.state, player: controls.player, services, toast, interactions: api, meta: Object.assign({}, o.meta, a.meta),
      finish: () => finish(o, a), cancel: why => cancel(why || 'cancelled'), setState: p => Object.assign(o.state, p) };
  }
  function check(o, a) {
    const ctx = ctxFor(o, a);
    if (a.can) { const r = a.can(ctx); if (r !== true && r !== undefined) return typeof r === 'string' ? r : 'Not right now.'; }
    for (const g of gates) { const r = g(ctx); if (r !== true && r !== undefined) return typeof r === 'string' ? r : 'Not right now.'; }
    return true;
  }

  /* ---------------- running ---------------- */
  function run(id, actionId) {
    const o = items.get(id) || (current && current.obj.id === id ? current.obj : null); if (!o) return false;
    const a = o.actions.find(x => x.id === actionId) || o.actions[0];
    return start(o, a);
  }
  function start(o, a) {
    if (isBlocked()) return false;
    if (busy) { const b = busy(); if (b) { b.stop(); return true; } }
    if (active) cancel('replaced');
    const ok = check(o, a);
    if (ok !== true) { toast(ok, 2.6); emit('refused', { obj: o, action: a, reason: ok }); return false; }
    const ctx = ctxFor(o, a); let res;
    try { res = a.run(ctx); } catch (e) { console.warn('[interact] action failed', o.id, a.id, e); toast('That did not work.'); return false; }
    if (audio && audio.click) try { audio.click(); } catch (_) { /* optional feedback */ }
    emit('start', { obj: o, action: a });
    if (res && res.hold) { const p = controls.player; active = { obj: o, action: a, ctx, at: { x: p.x, z: p.z }, t0: clock, hold: res, moveCancel: res.moveCancel === undefined ? 0.6 : res.moveCancel }; last = null; }
    else emit('done', { obj: o, action: a });
    last = null; return true;
  }
  function finish(o, a) { if (!active || active.obj !== o) return; const r = active; active = null; if (r.hold.onDone) try { r.hold.onDone(r.ctx); } catch (e) { console.warn(e); } emit('done', { obj: o, action: a }); last = null; }
  function cancel(why = 'cancelled') {
    if (!active) return; const r = active; active = null;
    if (r.hold.onCancel) try { r.hold.onCancel(r.ctx, why); } catch (e) { console.warn(e); }
    emit('cancel', { obj: r.obj, action: r.action, reason: why }); last = null;
  }

  /* ---------------- the prompt ---------------- */
  const css = el('style'); css.textContent = `
  .ix{position:absolute;left:50%;bottom:calc(146px + env(safe-area-inset-bottom,0px));transform:translateX(-50%);z-index:31;display:flex;flex-direction:column;align-items:center;gap:6px;pointer-events:none}
  .ix-name{font:600 12px var(--font-ui);letter-spacing:.04em;color:#ffe9ae;text-shadow:0 1px 3px #000;opacity:.9}
  .ix-row{display:flex;gap:8px;pointer-events:auto;flex-wrap:wrap;justify-content:center}
  .ix-btn{min-height:44px;padding:8px 16px;border-radius:999px;border:1px solid var(--line);background:rgba(10,14,26,.86);color:var(--ink);font:600 14px var(--font-ui);cursor:pointer;white-space:nowrap;display:flex;gap:8px;align-items:center}
  .ix-btn kbd{font:700 11px var(--font-ui);padding:2px 6px;border-radius:6px;background:rgba(255,255,255,.16)}
  .ix-btn.main{background:rgba(255,179,92,.94);color:#1a1208;border-color:transparent}.ix-btn.main kbd{background:rgba(0,0,0,.18)}
  .ix-btn:hover,.ix-btn:focus-visible{outline:2px solid #ffe9ae}
  .ix-btn.off{opacity:.55}
  [hidden].ix{display:none}`;
  document.head.appendChild(css);
  const box = el('div', 'ix'); box.hidden = true; box.setAttribute('aria-live', 'polite'); host.appendChild(box);
  ['pointerdown', 'click', 'wheel', 'touchstart'].forEach(ev => box.addEventListener(ev, x => x.stopPropagation(), { passive: true }));
  const nameEl = el('div', 'ix-name'), row = el('div', 'ix-row'); box.append(nameEl, row);
  const KEYS = COARSE ? ['', '', ''] : ['E', '⇧E', ''];

  function paint(sel, b) {
    const key = b ? 'busy:' + b.label : active ? 'hold:' + active.obj.id + active.action.id : sel ? sel.obj.id + '|' + sel.obj.actions.map((a, i) => a.label + (a.can ? '?' : '')).join('/') + '|' + JSON.stringify(sel.obj.state) : '';
    if (key === shownKey) return; shownKey = key;
    row.replaceChildren();
    if (!key) { box.hidden = true; emit('prompt', null); return; }
    box.hidden = false;
    if (b) { nameEl.textContent = ''; row.appendChild(button(b.label, 'E', true, () => b.stop())); emit('prompt', { busy: true }); return; }
    if (active) { nameEl.textContent = active.obj.name || ''; row.appendChild(button(active.hold.stopLabel || 'Stop', 'E', true, () => cancel('stopped'))); return; }
    const o = sel.obj; nameEl.textContent = (ICON[o.kind] || ICON.object) + ' ' + (o.name || '');
    o.actions.forEach((a, i) => { if (a.hidden && a.hidden(ctxFor(o, a))) return; const lbl = typeof a.label === 'function' ? a.label(o.state) : a.label; row.appendChild(button(lbl, KEYS[i] || '', i === 0, () => { const c = current; if (c && c.obj.id === o.id) start(c.obj, c.obj.actions[i] || a); }, a.can && check(o, a) !== true)); });
    emit('prompt', { obj: o });
  }
  function button(label, key, main, fn, off) {
    const b = el('button', 'ix-btn' + (main ? ' main' : '') + (off ? ' off' : '')); b.type = 'button';
    if (key) b.appendChild(el('kbd', '', key)); b.appendChild(document.createTextNode(label));
    b.addEventListener('click', () => { fn(); try { host.focus({ preventScroll: true }); } catch (_) { /* optional */ } });
    return b;
  }

  /* ---------------- keys ---------------- */
  window.addEventListener('keydown', e => {
    if (e.code !== 'KeyE' && e.code !== 'KeyZ') return;
    if (e.repeat || e.ctrlKey || e.metaKey || e.altKey || /^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test((document.activeElement || {}).tagName || '')) return;
    const b = busy && busy(); if (b) { e.preventDefault(); b.stop(); return; }
    if (active) { e.preventDefault(); cancel('stopped'); return; }
    if (!current) return;
    const i = e.shiftKey ? 1 : 0, a = current.obj.actions[i]; if (!a) return;
    e.stopImmediatePropagation(); e.preventDefault(); start(current.obj, a);
  }, true);
  window.addEventListener('keydown', e => { if (e.code === 'Escape' && active) cancel('escape'); });

  /* ---------------- per frame ---------------- */
  function update(dt) {
    clock += dt;
    const p = controls.player;
    if (active && Math.hypot(p.x - active.at.x, p.z - active.at.z) > active.moveCancel) cancel('moved');
    if (active && active.hold.until && clock - active.t0 > active.hold.until) finish(active.obj, active.action);
    if ((scanT -= dt) > 0) return; scanT = scanEvery;
    const fy = p.y - 1.7, yaw = getYaw(), found = [];
    if (!isBlocked()) {
      items.forEach(o => { const v = valid(o, p, fy, yaw); if (v) found.push(v); });
      providers.forEach(pr => { let list = []; try { list = pr.scan(p, fy) || []; } catch (e) { console.warn('[interact] provider', pr.id, e); } list.forEach(d => { const o = d._n || (d._n = norm(Object.assign({ group: pr.group }, d))); const v = valid(o, p, fy, yaw); if (v) { v.obj = o; found.push(v); } }); });
    }
    found.sort((a, b) => a.score - b.score); cands = found;
    /* hysteresis: keep the current target unless something is clearly better */
    let pick = found[0] || null;
    if (current && pick && pick.obj.id !== current.obj.id) { const keep = found.find(v => v.obj.id === current.obj.id); if (keep && keep.score - pick.score < 0.45) pick = keep; }
    current = pick;
    paint(current, busy && busy());
  }
  const refresh = () => { shownKey = ''; scanT = 0; };

  const api = {
    register, remove, dispose, clear, provider, gate, checkGates, on, off, services, update, run, cancel, refresh,
    setBusy(fn) { busy = fn; },
    get active() { return active ? { id: active.obj.id, action: active.action.id } : null; },
    get target() { return current ? { id: current.obj.id, name: current.obj.name, kind: current.obj.kind, actions: current.obj.actions.map(a => a.id), distance: current.d } : null; },
    nearby: () => cands.map(c => ({ id: c.obj.id, name: c.obj.name, kind: c.obj.kind, distance: c.d, score: c.score })),
    count: () => items.size, groups: () => [...new Set([...items.values()].map(o => o.group))], get: id => items.get(id) || null
  };
  return api;
}
