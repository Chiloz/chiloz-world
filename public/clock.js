/* ==========================================================================
   clock.js — the world's calendar and day length.

   hour      civil hours since midnight in Lusaka (0..24)
   day       whole days since 2000-01-01 (astro.js dayNumber): the date, hence the season, the moon phase and the star positions
   dayMinutes  real minutes per game day: 5 / 12 / 24 (default) / 48
   calendar  'real' = start on today's real date in Lusaka and roll on at midnight (so the real moon phase and season show);
             'fixed:<mm-dd>' = hold one date (e.g. fixed:10-08 = the hot-dry look the game was first tuned in)

   Saved under chilozworld.sky.v1. For multiplayer (Phase 4) `timeAtEpoch` gives every player the same hour from a shared server
   clock: hour = (serverSeconds / daySeconds * 24) mod 24, day = base + whole days. Nothing here talks to a network.
   ========================================================================== */
import { dayNumber, todayInLusaka, dateOf, MONTHS, WEEKDAYS } from './astro.js';

const KEY = 'chilozworld.sky.v1';
export const DAY_LENGTHS = [5, 12, 24, 48];
export const CALENDARS = { real: "Today's real date", 'fixed:01-15': 'Mid rains (15 Jan)', 'fixed:07-15': 'Cool dry (15 Jul)', 'fixed:10-08': 'Hot dry (8 Oct)' };

/* the same hour and date for everyone from one shared clock (ms since 1970) */
export function timeAtEpoch(ms, dayMinutes, baseDay) {
  const gameHours = ms / 1000 / (dayMinutes * 60) * 24;
  return { day: baseDay + Math.floor(gameHours / 24), hour: ((gameHours % 24) + 24) % 24 };
}

export function createClock({ startHour = 16.5 } = {}) {
  let saved = {}; try { saved = JSON.parse(localStorage.getItem(KEY) || '{}'); } catch (_) {}
  const c = { hour: startHour, day: 0, dayMinutes: DAY_LENGTHS.includes(saved.dayMinutes) ? saved.dayMinutes : 24, calendar: saved.calendar in CALENDARS ? saved.calendar : 'real', guides: !!saved.guides };
  const save = () => { try { localStorage.setItem(KEY, JSON.stringify({ dayMinutes: c.dayMinutes, calendar: c.calendar, guides: c.guides })); } catch (_) {} };
  function startDay() {
    if (c.calendar === 'real') return todayInLusaka().day;
    const [m, d] = c.calendar.slice(6).split('-').map(Number), y = dateOf(todayInLusaka().day).y;
    return dayNumber(y, m, d);
  }
  c.day = startDay();
  return Object.assign(c, {
    get daySeconds() { return c.dayMinutes * 60; },
    /* advance by real dt seconds at a speed multiplier; returns true if the date rolled over */
    tick(dt, speed = 1) {
      c.hour += dt * speed * 24 / c.daySeconds;
      if (c.hour >= 24) { c.hour -= 24; if (c.calendar === 'real') { c.day++; return true; } }
      return false;
    },
    setHour(h) { c.hour = ((h % 24) + 24) % 24; },
    setDayMinutes(m) { if (DAY_LENGTHS.includes(m)) { c.dayMinutes = m; save(); } },
    setCalendar(k) { if (k in CALENDARS) { c.calendar = k; c.day = startDay(); save(); } },
    setGuides(on) { c.guides = !!on; save(); },
    dateText() { const D = dateOf(c.day); return WEEKDAYS[D.dow] + ' ' + D.d + ' ' + MONTHS[D.m - 1]; },
    speedLabel() { return '1× · ' + c.dayMinutes + ' min = 24 h'; }
  });
}
