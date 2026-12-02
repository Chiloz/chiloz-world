/* ==========================================================================
   interactworld.js — connects the existing world to the Universal Interaction Framework (interact.js). Adapters only: nothing here owns
   game logic, it routes the framework's "run" to what already exists.
     - SEATS / BEDS / BAR / FOUNTAIN / GYM ... : every hotspot of actions.js (hotel + coffee shop), same behaviour as before, but now wall-checked
     - RESIDENTS: Talk (opens the resident chat; Phase 2 replaces `services.dialogue`) and Wave
     - HOUSE DOORS: the nearest town house door: Enter / Leave / Knock (state-aware label)
   ========================================================================== */
import { POSE } from './pose.js';

const KIND = { sit: 'chair', meet: 'chair', warm: 'chair', lounge: 'chair', soak: 'chair', read: 'chair', sleep: 'bed', dine: 'food', shop: 'shop', cook: 'food', wish: 'water', play: 'object' };

export function wireWorldInteractions({ I, actions, talk, npcs, homes, controls, getYaw, underActive = () => false }) {
  actions.setExternal(true); talk.setExternalPrompt(true);
  I.setBusy(() => actions.busy());

  /* seats and hotspots: scanned by distance first (the hotel has a few hundred), so only the few nearby become interactables */
  I.provider({
    id: 'spots', group: 'hotspots',
    scan(p, fy) {
      const out = [];
      actions.spots().forEach((s, i) => {
        if (Math.abs(s.x - p.x) > 4 || Math.abs(s.z - p.z) > 4) return;
        out.push({ id: 'spot:' + i, kind: KIND[s.kind] || 'object', name: s.label.replace(/\s*\(.*$/, ''), pos: { x: s.x, y: s.y, z: s.z }, r: s.r, ignoreR: 2.2, enabled: () => !underActive(), meta: { spot: s.kind },
          actions: [{ id: 'use', label: s.label, run: ctx => { if (ctx.services.shops && ctx.services.shops.useSpot(s)) return; actions.useSpot(s); return { held: true }; } }]   /* Phase 3: paid venues open the shop panel first */ });
      });
      return out;
    }
  });

  /* residents */
  I.provider({
    id: 'residents', group: 'residents',
    scan(p) {
      if (!npcs.ready) return [];
      const a = npcs.nearest(p.x, p.z, getYaw(), 4.2); if (!a) return [];
      return [{ id: 'npc:' + a.id, kind: 'npc', name: a.name, pos: () => ({ x: a.x, y: a.y, z: a.z }), r: 4.2, ignoreR: 1.2, priority: 0.8, enabled: () => !underActive(), meta: { npc: a.id },
        actions: [
          { id: 'talk', label: 'Talk', run: ctx => { const d = ctx.services.dialogue; if (d && d.start) d.start(a, ctx); else talk.open(a); } },
          { id: 'greet', label: 'Greet', run: ctx => { const d = ctx.services.dialogue; if (d && d.greet) d.greet(a); else npcs.act(a, 'wave'); } },
          { id: 'wave', label: 'Wave', run: () => { actions.perform(POSE.wave, { secs: 2.5 }); } }
        ] }];
    }
  });

  /* the door of the town house you are standing at */
  const blink = (ms = 420) => { const d = document.createElement('div'); d.style.cssText = 'position:absolute;inset:0;z-index:43;background:#05070f;opacity:0;pointer-events:none;transition:opacity .18s'; document.body.appendChild(d); requestAnimationFrame(() => { d.style.opacity = '1'; }); setTimeout(() => { d.style.opacity = '0'; setTimeout(() => d.remove(), 260); }, ms); };
  I.provider({
    id: 'house-doors', group: 'doors',
    scan(p) {
      const e = homes.active; if (!e || !e.h || underActive()) return [];
      const out = homes.spawnFor(e.id, false), inn = homes.spawnFor(e.id, true); if (!out || !inn) return [];
      const k = 3.2 / 4.5, dx = out.x + (inn.x - out.x) * k, dz = out.z + (inn.z - out.z) * k;
      const inside = Math.hypot(p.x - inn.x, p.z - inn.z) < Math.hypot(p.x - out.x, p.z - out.z);
      const who = homes.claimName ? homes.claimName(e.id) : null;
      const go = (to) => { blink(); setTimeout(() => { controls.teleport(to.x, to.z); controls.setLook(to.yaw, to.pitch || -0.03); }, 200); };
      return [{ id: 'door:' + e.id, kind: 'door', name: e.label || 'House', pos: { x: dx, z: dz }, floorTol: 3, r: 2.6, ignoreR: 2.6, state: { inside }, meta: { house: e.id },
        actions: [
          { id: 'pass', label: s => (s.inside ? 'Leave' : 'Enter'), run: () => { go(inside ? out : inn); } },
          { id: 'knock', label: 'Knock', hidden: () => inside, run: ctx => { ctx.toast(who ? 'You knock. ' + who + ' is not answering right now.' : 'Knock knock. Nobody answers. Maybe they are out.', 3.2); } }
        ] }];
    }
  });
}
