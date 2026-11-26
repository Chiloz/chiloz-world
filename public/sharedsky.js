/* ==========================================================================
   sharedsky.js — ONE clock and ONE sky for everybody online (PLAN.md section 5). Pure functions: no DOM, no network, runs in Node too
   (tools/skyshare.test.mjs checks that two players with different local clocks agree).

   world   { dayMinutes, anchorMs, anchorHour, anchorDay }   at /world in the database (only the two owners may write it).
           At server time `anchorMs` it was `anchorHour` o'clock on day `anchorDay` (astro.js day number). Because the anchor moves whenever the
           day length changes, the clock is continuous: changing 24 -> 12 minutes does not jump the sun.
   worldTime(world, serverMs) -> { day, hour }     the date and civil hour in Lusaka for that server time
   weatherAt(world, serverMs)  -> mood             clear | fair | cloudy | overcast | rain | storm, the SAME for every player:
        the sky is a random walk with one step every WX_SLOT_S real seconds; each step is seeded by its slot number, and the walk always starts
        WX_WARM slots earlier from 'fair', so everybody who asks about slot k replays the same 40 steps and ends on the same mood.
   ========================================================================== */
import { dayNumber, climate } from './astro.js';
import { chooseNext } from './skyweather.js';

export const WX_SLOT_S = 150, WX_WARM = 40;
/* used until an owner has written /world (everyone gets the same default; first owner to change anything writes a real one) */
export const DEFAULT_WORLD = { dayMinutes: 24, anchorMs: Date.UTC(2026, 10, 22, 0, 0, 0), anchorHour: 6, anchorDay: dayNumber(2026, 11, 22) };

export function cleanWorld(w) {
  const ok = w && [5, 12, 24, 48].includes(w.dayMinutes) && Number.isFinite(w.anchorMs) && w.anchorMs > 0 && Number.isFinite(w.anchorHour) && w.anchorHour >= 0 && w.anchorHour < 24 && Number.isFinite(w.anchorDay);
  return ok ? { dayMinutes: w.dayMinutes, anchorMs: w.anchorMs, anchorHour: w.anchorHour, anchorDay: w.anchorDay } : Object.assign({}, DEFAULT_WORLD);
}

export function worldTime(world, serverMs) {
  const gh = world.anchorHour + (serverMs - world.anchorMs) / 1000 / (world.dayMinutes * 60) * 24;
  const d = Math.floor(gh / 24);
  return { day: world.anchorDay + d, hour: gh - d * 24 };
}

/* a small hash so each slot gets its own well-spread seed */
function slotRandom(k) { let a = (Math.imul(k | 0, 0x9E3779B1) ^ 0x85EBCA6B) >>> 0; a = Math.imul(a ^ (a >>> 15), 0x2C1B3C6D) >>> 0; a = Math.imul(a ^ (a >>> 12), 0x297A2D39) >>> 0; return ((a ^ (a >>> 15)) >>> 0) / 4294967296; }

export function weatherAt(world, serverMs) {
  const k = Math.floor(serverMs / 1000 / WX_SLOT_S);
  let mood = 'fair';
  for (let j = k - WX_WARM; j <= k; j++) {
    const t = worldTime(world, (j + 0.5) * WX_SLOT_S * 1000);            // the sky at the middle of that slot
    mood = chooseNext(mood, climate(t.day), t.hour, slotRandom(j));
  }
  return mood;
}
