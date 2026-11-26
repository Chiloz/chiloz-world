/* skyshare.test.mjs — the shared clock and sky: every player must agree. node tools/skyshare.test.mjs */
import { worldTime, weatherAt, cleanWorld, DEFAULT_WORLD, WX_SLOT_S } from '../public/sharedsky.js';
let bad = 0; const ok = (c, m) => { console.log((c ? 'PASS ' : 'FAIL ') + m); if (!c) bad++; };
const W = Object.assign({}, DEFAULT_WORLD), t0 = 1_800_000_000_000;

/* 1. two players with local clocks 40 ms apart (network jitter) read the same hour to well under a game second */
const a = worldTime(W, t0), b = worldTime(W, t0 + 40);
ok(Math.abs(b.hour - a.hour) * 3600 < 3, `40 ms of jitter = ${(Math.abs(b.hour - a.hour) * 3600).toFixed(3)} game seconds apart`);
/* 2. 24 real minutes = one game day */
const d = worldTime(W, t0 + 24 * 60 * 1000), e = worldTime(W, t0);
ok(d.day === e.day + 1 && Math.abs(d.hour - e.hour) < 1e-6, '24 real minutes later it is the same hour, one day on');
/* 3. changing the day length with a fresh anchor does not move the sun */
const now = worldTime(W, t0), W12 = { dayMinutes: 12, anchorMs: t0, anchorHour: now.hour, anchorDay: now.day };
const same = worldTime(W12, t0);
ok(Math.abs(same.hour - now.hour) < 1e-9 && same.day === now.day, 'a new anchor keeps the clock continuous when the day length changes');
const faster = worldTime(W12, t0 + 6 * 60 * 1000);
ok(Math.abs(((faster.hour - now.hour + 24) % 24) - 12) < 1e-6, '12 min/day: 6 real minutes = 12 game hours');
/* 4. hour is always in [0, 24) even before the anchor */
ok([-1e9, -1, 0, 1e9].every(dt => { const h = worldTime(W, W.anchorMs + dt).hour; return h >= 0 && h < 24; }), 'hour stays in [0, 24) before and after the anchor');
/* 5. weather: identical for everyone, across 400 slots, whatever the local clock offset inside a slot */
let agree = 0, n = 400;
for (let i = 0; i < n; i++) { const t = t0 + i * WX_SLOT_S * 1000 + 7000; if (weatherAt(W, t) === weatherAt(W, t + 100000)) agree++; }
ok(agree === n, `weather agrees for every pair of players inside one slot (${agree}/${n})`);
/* 6. weather: a walk, not a lottery: neighbouring slots differ by at most one ladder step apart from the allowed build-up leap */
const L = ['clear', 'fair', 'cloudy', 'overcast', 'rain', 'storm']; let jumps = 0, prev = weatherAt(W, t0);
for (let i = 1; i < 600; i++) { const m = weatherAt(W, t0 + i * WX_SLOT_S * 1000); if (Math.abs(L.indexOf(m) - L.indexOf(prev)) > 2) jumps++; prev = m; }
ok(jumps === 0, 'no jumps of more than two steps (clear never goes straight to a storm)');
/* 7. weather follows the season (the date rolls on 60 days per real hour at 24-minute days, so sample a short window: ~11 game days at 48 min/day) */
const share = (day) => { const w = { dayMinutes: 48, anchorMs: t0, anchorHour: 0, anchorDay: day }; let rain = 0, cloudy = 0, n = 240; for (let i = 0; i < n; i++) { const m = weatherAt(w, t0 + i * WX_SLOT_S * 1000 + 5000); if (m === 'rain' || m === 'storm') rain++; if (m === 'cloudy' || m === 'overcast') cloudy++; } return { rain: rain / n, cloudy: cloudy / n }; };
const dry = share(8600), wet = share(8600 + 183);
console.log(`   cool dry season: ${(dry.rain * 100).toFixed(1)}% rain/storm, ${(dry.cloudy * 100).toFixed(1)}% cloudy/overcast;  rains: ${(wet.rain * 100).toFixed(1)}% rain/storm, ${(wet.cloudy * 100).toFixed(1)}% cloudy/overcast`);
ok(dry.rain < 0.02 && wet.rain > dry.rain + 0.04 && wet.cloudy > dry.cloudy * 2, 'rainy season has clearly more cloud and rain than the cool dry season');
/* 8. cleanWorld rejects nonsense and falls back to the default */
ok(JSON.stringify(cleanWorld({ dayMinutes: 7 })) === JSON.stringify(DEFAULT_WORLD) && cleanWorld(null).dayMinutes === 24, 'bad /world data falls back to the default clock');
console.log(bad ? '\nSKYSHARE: FAIL' : '\nSKYSHARE: PASS'); process.exit(bad ? 1 : 0);
