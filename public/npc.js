/* ==========================================================================
   npc.js — the RESIDENTS of Chiloz World: the 30 penguins + 30 rabbits of the Cast file, alive and free to roam.

   BODY    cast.js builds each character (outfit, build, colours) exactly as in Penguin_and_Rabbit_Cast.html; this file adds a
           walking / waddling / hopping gait, a wave, a sip of coffee, a nod while chatting, and a glance at you when you pass.
   MIND    every resident has a personality (sociable, shopper, nature lover, homebody, coffee fan, night owl), a bedtime and a
           wake-up time, and six needs that grow with game time: sleep, hunger, company, fresh air, shopping, caffeine.
           When an errand ends they THINK: each option (mall, coffee shop, park, visiting a friend, home, wandering, sleep) gets a
           utility from the needs x personality x time of day (shops close, the park is for daylight), minus how recently they were
           there and how far it is, plus a little whim. A resident also works out whether the trip and the way back fit before
           bedtime, and heads for home early when they do not (the 5-minute day makes a 200 m walk "hours").
   BODIES  they walk the nav grid (navgrid.js): roads where it helps, bridges over the stream, through the mall's glass doors, round the
           lake. Cabins are their homes: they walk up the steps, go in (hidden), sleep, and come out in the morning.
   LOD     all 60 are simulated every frame (cheap), only the nearest few are given a 3D body (the character is built on first need).
   ========================================================================== */
/* global THREE */
import { Cast } from './cast.js';
import { clamp, mulberry32, DAY_SECONDS } from './config.js';
import { wildNoWalk } from './wilds.js';
import { HOTEL_B } from './config.js';
import { hotelShifts } from './hoteljobs.js';
import { MALL, mallToWorld, COFFEE, coffeeToWorld, ROADS, ROAD_NAMES, ROAD, TERRAIN_HOLES, MALL_Y, VILLA_Y } from './layout.js';
import { VILLA } from './config.js';
import { LC, lakePoint, RING_Q, SPOTS } from './parkfield.js';
import { createNavGrid } from './navgrid.js';
import { plan as townPlan } from './townplan.js';

const SC = 1.3;                                                       // same scale as the player's own character
const PI = Math.PI, TAU = PI * 2;
const angDiff = (a, b) => { let d = (b - a) % TAU; if (d > PI) d -= TAU; if (d < -PI) d += TAU; return d; };
const hash = s => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; };
const rnd = Math.random, pick = arr => arr[(rnd() * arr.length) | 0], range = (a, b) => a + rnd() * (b - a);

/* town streets + dirt lanes as point lists every 3 m (for the nav grid's "roads are cheaper" pass) */
function townLines() {
  const P = townPlan(), out = [], samp = (a, b) => { const n = Math.max(1, Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 3)), l = []; for (let i = 0; i <= n; i++) l.push({ x: a[0] + (b[0] - a[0]) * i / n, z: a[1] + (b[1] - a[1]) * i / n }); return l; };
  P.streets.axis.forEach(s => out.push(samp(s.a, s.b)));
  P.links.forEach(l => { const pts = []; for (let i = 0; i < l.length - 1; i++) pts.push(...samp(l[i], l[i + 1])); out.push(pts); });
  P.lanes.forEach(l => { const pts = []; for (let i = 0; i < l.pts.length - 1; i++) pts.push(...samp(l.pts[i], l.pts[i + 1])); out.push(pts); });
  return out;
}
const ST = { THINK: 0, WAIT: 1, WALK: 2, IDLE: 3, INSIDE: 4, CHAT: 5, TALK: 6, FOLLOW: 7, JOB: 8 };      // TALK = a player is talking to them (Phase 5), FOLLOW = walking with a player
const STATE_NAMES = ['think', 'wait', 'walk', 'idle', 'inside', 'chat', 'talk', 'follow', 'job'];
const KIND = {
  mall:   { icon: '\u{1F6CD}\uFE0F', walk: 'Heading to Riverdale Mall', at: 'Shopping at the mall', stay: 60 },
  coffee: { icon: '\u2615',          walk: 'Off to The Daily Cup',      at: 'Having a coffee',      stay: 30 },
  park:   { icon: '\u{1F333}',       walk: 'Heading to the park',       at: 'Strolling by the lake', stay: 55 },
  friend: { icon: '\u{1F44B}',       walk: 'Going to visit {f}',        at: 'Visiting {f}',         stay: 45 },
  home:   { icon: '\u{1F3E1}',       walk: 'Heading home',              at: 'Relaxing at home',     stay: 30 },
  sleep:  { icon: '\u{1F634}',       walk: 'Heading home to sleep',     at: 'Sleeping',             stay: 0 },
  town:   { icon: '\u{1F3D8}\uFE0F', walk: 'Heading into town',        at: 'Out and about in town', stay: 50 },
  wander: { icon: '\u{1F9ED}',       walk: 'Out for a wander',          at: 'Taking in the view',   stay: 25 }
};
const WHY = {
  mall: ['Fancies some shopping', 'Needs a few things from the shops', 'Hungry - the food court calls'],
  coffee: ['Craving a coffee', 'Fancies a chat over coffee', 'Wants a little snack'],
  park: ['Needs some fresh air', 'Wants to see the lake', 'Feeling restless indoors'],
  friend: ['Feeling lonely', 'Wants some company'],
  home: ['Tired - going home to rest', 'Wants a quiet moment at home'],
  sleep: ['Getting sleepy', 'Time for bed'],
  town: ['Needs to run a few errands in town', 'Fancies the market', 'Wants to see who is about in the square', 'Heading to the football ground'],
  wander: ['Just wandering', 'Curious what is round the corner']
};

export function createNpcs({ scene, camera, stage, terrainH, world, water, cabins, townPlaces = [], mall, villa, controls, quality = 16 }) {
  const nav = createNavGrid();
  const group = new THREE.Group(); group.name = 'npcs'; scene.add(group);
  Cast.setLOD(0);                                                     // fur shells double a resident's draw calls: only the High tier turns one on (setQuality)
  const roster = (() => { const p = Cast.makeRoster('penguin'), b = Cast.makeRoster('bunny'), out = []; for (let i = 0; i < 30; i++) { out.push(p[i], b[i]); } return out; })();

  let ready = false, building = null, places = null; const counts = {};
  let agents = [], byName = {};
  let visCap = quality, visT = 0, buildQ = [], pathQ = [], enabled = true;
  let VIS_R2 = 105 * 105, SHADOW_R2 = 40 * 40;                         // how far a resident still gets a body / a shadow (quality.js)
  const clock = { h: 16.5, sph: DAY_SECONDS / 24, t: 0 };

  /* ===================================================================== places */
  function buildPlaces() {
    const P = { mallInside: [], coffee: [], ring: [], spots: [], lawn: [], road: [], cabin: [], town: [] };
    const reachable = (x, z) => nav.reachable(x, z);
    /* mall concourse (ground floor, inside the shops' ring) */
    for (let lz = -19; lz <= 19; lz += 3) for (let lx = -34; lx <= 34; lx += 3) { const w = mallToWorld(lx, lz); if (reachable(w.x, w.z) && nav.costAt(w.x, w.z) >= 10) P.mallInside.push({ x: w.x, z: w.z }); }
    P.mallDoors = [mallToWorld(-4, 46), mallToWorld(4, 46)];
    P.mallOut = [mallToWorld(-12, 52), mallToWorld(0, 56), mallToWorld(12, 52), mallToWorld(-30, 56), mallToWorld(30, 56)].filter(p => reachable(p.x, p.z));
    /* coffee shop: patio + the front of the building */
    for (let lz = COFFEE.hd - 4.5; lz <= 12; lz += 1.5) for (let lx = -13; lx <= 13; lx += 1.5) { const w = coffeeToWorld(lx, lz); if (reachable(w.x, w.z) && nav.costAt(w.x, w.z) >= 10) P.coffee.push({ x: w.x, z: w.z }); }
    /* park: the stone ring round the lake, the gazebo, bonfire, entrance and docks */
    for (let i = 0; i < 48; i++) { const p = lakePoint(i / 48 * TAU, RING_Q), c = nav.nearestFree(p.x, p.z, 4, true); if (c) P.ring.push({ x: c.x, z: c.z }); }
    Object.values(SPOTS).forEach(s => { const c = nav.nearestFree(s.x, s.z, 5, true); if (c) P.spots.push({ x: c.x, z: c.z }); });
    for (let k = 0; k < 40; k++) { const a = rnd() * TAU, r = 35 + rnd() * 40, c = nav.nearestFree(LC.x + Math.cos(a) * r, LC.z + Math.sin(a) * r, 4, true); if (c && Math.hypot(c.x - LC.x, c.z - LC.z) > 30) P.lawn.push({ x: c.x, z: c.z }); }
    /* road points for wandering */
    ROAD_NAMES.forEach(n => ROADS[n].forEach((p, i) => { if (i % 4 === 0) { const c = nav.nearestFree(p.x, p.z, 2, true); if (c) P.road.push({ x: c.x, z: c.z }); } }));
    /* the town (Phase 2): square, market, church, shops, mosque, school, football ground */
    townPlaces.forEach(t => { const c = nav.nearestFree(t.x, t.z, 6, true); if (c) P.town.push({ x: c.x, z: c.z, tag: t.tag }); });
    /* cabins + town houses: where the homes are. door = just outside the doorway on the porch (they vanish inside), spawn = in front of the steps */
    cabins.list.forEach(c => {
      const co = Math.round(Math.cos(c.rot)), si = Math.round(Math.sin(c.rot)), lz = 3.5;                    // same local frame as layout.cabinToWorld
      P.cabin.push({ id: c.id, spawn: { x: c.spawn.x, z: c.spawn.z }, door: { x: c.x + lz * si, z: c.z + lz * co } });
    });
    return P;
  }

  /* ===================================================================== agents */
  function makeAgent(spec, idx) {
    const r = mulberry32(hash(spec.id)), bunny = spec.species === 'bunny';
    const a = {
      id: idx, spec, species: spec.species, name: spec.name, sex: spec.sex, home: idx % Math.max(1, cabins.list.length),
      traits: { social: 0.25 + r() * 0.75, shopper: 0.2 + r() * 0.8, nature: Math.min(1, 0.25 + r() * 0.75 + (bunny ? 0.2 : 0)), homebody: r() * 0.9, coffee: Math.min(1, 0.25 + r() * 0.75 + (bunny ? 0 : 0.15)), night: r() },
      needs: { tired: rnd() * 0.5, hunger: rnd() * 0.7, social: rnd() * 0.7, fun: rnd() * 0.7, shop: rnd() * 0.7, caffeine: rnd() * 0.7 },
      friends: [], recent: {}, x: 0, z: 0, y: 0, hd: rnd() * TAU, spd: 0, cruise: 3.4, mv: 0, state: ST.THINK, timer: 0,
      script: null, si: 0, kind: null, path: null, pi: 0, direct: false, inside: null, pose: 'stand', face: null,
      doing: '', icon: '', say: null, wave: 0, greetCool: rnd() * 10, chatCool: rnd() * 15, chat: null, stuckT: 0, sx: 0, sz: 0, stucks: 0, pathFails: 0, lookAmt: 0, lookYaw: 0,
      mesh: null, shadowOn: true, label: null, bedCheck: rnd() * 2, talkT: 0, speak: 0, mood: 'neutral', fwait: false, repath: 0
    };
    a.bed = 21.2 + a.traits.night * 2.4; a.wake = 5.4 + r() * 2.0;
    a.speedMul = (bunny ? 1.08 : 1.0) * (0.92 + 0.16 * r());
    return a;
  }
  const kindText = (a, key) => (KIND[a.kind] ? KIND[a.kind][key] : '').replace('{f}', a.friendName || 'a friend');

  /* ===================================================================== time + planning */
  const awakeNow = (a, h) => h >= a.wake && h < a.bed;
  const secondsUntilBed = (a, h) => awakeNow(a, h) ? (a.bed - h) * clock.sph : 0;
  const open = (h, lo, hi) => h >= lo && h < hi;
  const anchorOf = (a, kind) => kind === 'town' ? (places.town.length ? places.town[0] : { x: a.x, z: a.z }) : kind === 'mall' ? mallToWorld(0, 46) : kind === 'coffee' ? coffeeToWorld(0, 9) : kind === 'park' ? LC
    : kind === 'friend' ? places.cabin[agents[a.friendId].home % places.cabin.length].spawn : (kind === 'home' || kind === 'sleep') ? places.cabin[a.home % places.cabin.length].spawn : { x: a.x, z: a.z };
  const homeSpawn = a => places.cabin[a.home % places.cabin.length].spawn;
  const tripSec = (x0, z0, x1, z1) => Math.hypot(x1 - x0, z1 - z0) * 1.25 / 5.0;      // residents jog long trips: the whole day is only 5 minutes

  function think(a) {
    const h = clock.h, n = a.needs, t = a.traits;
    a.say = null;
    if (!awakeNow(a, h) || secondsUntilBed(a, h) + 2.5 * clock.sph < tripSec(a.x, a.z, homeSpawn(a).x, homeSpawn(a).z) + 4) return startKind(a, 'sleep');
    const U = {};
    const lunch = (open(h, 11.5, 14.5) || open(h, 17.5, 20)) ? 1 : 0.35;
    U.mall = open(h, 9, 20) ? 1.15 * n.shop * (0.4 + t.shopper) + 0.6 * n.hunger * lunch + 0.1 * n.social : -9;
    U.coffee = open(h, 6, 21.5) ? 0.8 * n.caffeine * t.coffee * (open(h, 6, 11) ? 1.3 : 1) + 0.3 * n.hunger + 0.4 * n.social * t.social : -9;
    U.park = (open(h, 7, 19.5) ? 1 : 0.3) * (1.2 * n.fun * (0.4 + t.nature) + 0.3 * n.social * t.social);
    U.friend = (open(h, 8, 20.5) ? 1 : 0.3) * 1.0 * n.social * t.social;
    U.home = 0.5 * n.tired + 0.2 * t.homebody + (h >= 18 ? 0.25 * t.homebody : 0);
    U.town = places.town.length ? (open(h, 7, 20) ? 1 : 0.2) * (0.5 * n.fun + 0.45 * n.social * t.social + 0.5 * n.shop * (0.3 + t.shopper)) : -9;
    U.wander = 0.08 + 0.2 * n.fun * (1 - t.homebody);
    const now = clock.t, left = secondsUntilBed(a, h) + 2.5 * clock.sph;                 // nights are long: a late walk home after bedtime is fine
    let best = null, bs = -1e9;
    a.friendId = null;
    for (const kind of Object.keys(U)) {
      let s = U[kind]; if (s < -5) continue;
      if (kind === 'friend') { a.friendId = pick(a.friends); const f = agents[a.friendId]; if (!f) continue; if (f.home === a.home) s *= 0.4; }
      const A = anchorOf(a, kind), go = tripSec(a.x, a.z, A.x, A.z), back = tripSec(A.x, A.z, homeSpawn(a).x, homeSpawn(a).z);
      if (kind !== 'home' && go + KIND[kind].stay + back > left) continue;                                     // would not make it home before bedtime
      if (kind === 'mall' && !open(h + (go + 30) / clock.sph, 9, 20.4)) continue;                                // shut by the time they arrive
      s -= 0.7 * Math.max(0, 1 - (now - (a.recent[kind] || -999)) / 150);                                          // been there lately: boring
      s -= Math.min(0.2, go / 1500);                                                                              // far away costs a little
      s += rnd() * 0.14;
      if (s > bs) { bs = s; best = kind; }
    }
    startKind(a, best || 'home');
  }

  function startKind(a, kind, instant) {
    a.kind = kind; a.recent[kind] = clock.t; a.pathFails = 0; counts[kind] = (counts[kind] || 0) + 1;
    if (kind === 'friend') { if (a.friendId == null) a.friendId = pick(a.friends); a.friendName = agents[a.friendId].name; }
    a.script = scriptFor(a, kind); a.si = 0; a.arrived = false;
    a.why = pick(WHY[kind]); a.doing = kindText(a, 'walk'); a.icon = KIND[kind].icon;
    if (instant) return instantStart(a);
    beginStep(a);
  }

  /* what a resident does for one errand, as a list of steps */
  function scriptFor(a, kind) {
    const S = [], P = places, hc = P.cabin[a.home % P.cabin.length];
    const cabinTrip = (c, stay, sleep, knock) => {
      S.push({ t: 'go', x: c.spawn.x, z: c.spawn.z });
      if (knock) S.push({ t: 'idle', s: 2.2, pose: 'knock', face: c.door });
      S.push({ t: 'direct', x: c.door.x, z: c.door.z, speed: 2.0 }, { t: 'inside', s: stay, sleep, at: true }, { t: 'out' }, { t: 'direct', x: c.spawn.x, z: c.spawn.z, speed: 2.0 });
    };
    switch (kind) {
      case 'sleep': cabinTrip(hc, 20, true); break;
      case 'home': cabinTrip(hc, range(14, 30), false); break;
      case 'friend': cabinTrip(P.cabin[agents[a.friendId].home % P.cabin.length], range(16, 34), false, true); break;
      case 'mall': {
        if (P.mallInside.length) {
          const n = 2 + ((rnd() * 3) | 0);
          for (let i = 0; i < n; i++) S.push({ t: 'go', ...pick(P.mallInside), at: true }, { t: 'idle', s: range(3, 8), pose: rnd() < 0.55 ? 'look' : 'stand' });
          if (P.mallOut.length) S.push({ t: 'go', ...pick(P.mallOut) });
        } else { const d = pick(P.mallDoors); S.push({ t: 'go', x: d.x, z: d.z }, { t: 'inside', s: range(20, 40), in: 'mall', at: true }, { t: 'out' }); }
        break;
      }
      case 'coffee': {
        const n = rnd() < 0.35 ? 2 : 1;
        for (let i = 0; i < n; i++) S.push({ t: 'go', ...pick(P.coffee), at: true }, { t: 'idle', s: range(10, 20), pose: 'drink' });
        break;
      }
      case 'park': {
        const R = P.ring, dir = rnd() < 0.5 ? 1 : -1; let i = (rnd() * R.length) | 0; const n = 3 + ((rnd() * 3) | 0);
        S.push({ t: 'go', ...R[i], at: true }, { t: 'idle', s: range(3, 6), pose: 'look' });
        for (let k = 1; k < n; k++) { i = (i + dir * (3 + ((rnd() * 4) | 0)) + R.length) % R.length; S.push({ t: 'go', ...R[i] }, { t: 'idle', s: range(3, 8), pose: rnd() < 0.5 ? 'look' : 'stand' }); }
        if (P.spots.length && rnd() < 0.6) S.push({ t: 'go', ...pick(P.spots) }, { t: 'idle', s: range(8, 16), pose: 'look' });
        break;
      }
      case 'town': {
        const n = 2 + ((rnd() * 3) | 0); let last = null;
        for (let i = 0; i < n; i++) { let p = pick(P.town); for (let k = 0; k < 5 && last && p.tag === last.tag && P.town.length > 8; k++) p = pick(P.town); last = p; S.push({ t: 'go', x: p.x, z: p.z, at: true }, { t: 'idle', s: range(5, 14), pose: p.tag === 'shops' || p.tag === 'market' ? 'look' : rnd() < 0.5 ? 'look' : 'stand' }); }
        break;
      }
      default: { /* wander */
        const n = 1 + ((rnd() * 3) | 0);
        for (let i = 0; i < n; i++) { const pool = rnd() < 0.7 ? P.road : P.lawn.length ? P.lawn : P.road; let p = pick(pool); for (let k = 0; k < 6 && Math.hypot(p.x - a.x, p.z - a.z) < 25; k++) p = pick(pool); S.push({ t: 'go', x: p.x, z: p.z, at: true }, { t: 'idle', s: range(2, 5), pose: 'look' }); }
      }
    }
    return S;
  }

  /* put a resident in the middle of an errand when the game starts, so the world is already busy */
  function instantStart(a) {
    const S = a.script, goIdx = []; S.forEach((s, i) => { if (s.t === 'go' && s.at) goIdx.push(i); });
    const inIdx = S.findIndex(s => s.t === 'inside');
    if (inIdx >= 0 && (a.kind === 'sleep' || a.kind === 'home' || a.kind === 'friend')) {
      const c = a.kind === 'friend' ? places.cabin[agents[a.friendId].home % places.cabin.length] : places.cabin[a.home % places.cabin.length];
      a.x = c.door.x; a.z = c.door.z; a.si = inIdx; return beginStep(a);
    }
    if (!goIdx.length) { const p = places.road[(rnd() * places.road.length) | 0]; a.x = p.x; a.z = p.z; a.si = 0; return beginStep(a); }
    const k = pick(goIdx); a.x = S[k].x; a.z = S[k].z; a.si = k + 1; beginStep(a);
  }

  /* ===================================================================== step machine */
  function beginStep(a) {
    const st = a.script && a.script[a.si];
    if (!st) { if (a.script) finishScript(a); a.script = null; a.state = ST.THINK; a.timer = range(0.5, 2.5); a.pose = 'stand'; return; }
    a.stuckT = 0; a.sx = a.x; a.sz = a.z; a.stucks = 0;
    switch (st.t) {
      case 'go': a.state = ST.WAIT; a.direct = false; pathQ.push(a); break;
      case 'direct': a.path = [[st.x, st.z]]; a.pi = 0; a.direct = true; a.cruise = (st.speed || 2.0) * a.speedMul; a.state = ST.WALK; break;
      case 'idle': a.state = ST.IDLE; a.timer = st.s; a.pose = st.pose || 'stand'; a.face = st.face || null; a.spd = 0; if (a.script[a.si - 1] && a.script[a.si - 1].at) a.arrived = true; if (a.arrived) a.doing = kindText(a, 'at'); break;
      case 'inside': {
        a.state = ST.INSIDE; a.inside = { t: 0, stay: st.s, sleep: !!st.sleep, sawNight: false, in: st.in || 'cabin' }; a.spd = 0;
        a.doing = a.kind === 'sleep' ? 'Sleeping' : a.kind === 'friend' ? 'Visiting ' + (a.friendName || 'a friend') : a.kind === 'mall' ? 'Shopping' : 'Relaxing at home'; hideMesh(a); break;
      }
      case 'out': a.inside = null; a.state = ST.IDLE; a.timer = 0.05; a.pose = 'stand'; break;
    }
  }
  function nextStep(a) { a.si++; beginStep(a); }

  function assignPath(a, pts) {
    const st = a.script && a.script[a.si];
    if (!pts) {                                                                                   // nowhere to go: give up on this step
      a.pathFails++; if (a.pathFails >= 3 || !st) { a.recent[a.kind] = clock.t + 120; a.script = null; a.state = ST.THINK; a.timer = 1; return; }
      return nextStep(a);
    }
    a.path = pts; a.pi = 0; a.direct = false;
    let len = 0, px = a.x, pz = a.z; pts.forEach(q => { len += Math.hypot(q[0] - px, q[1] - pz); px = q[0]; pz = q[1]; });
    a.cruise = clamp(len / 30, 2.2, 6.5) * a.speedMul;                                          // long trips are done at a jog
    a.state = ST.WALK; a.doing = a.arrived ? kindText(a, 'at') : kindText(a, 'walk'); a.stuckT = 0; a.sx = a.x; a.sz = a.z;
  }

  /* a path ended: an errand moves to its next step, a walk-along simply waits for the next plan */
  function pathDone(a) { if (a.state === ST.FOLLOW) { a.path = null; a.spd = 0; return; } nextStep(a); }
  function follow(a, dt, player) {
    let wp = a.path[a.pi];
    if (!wp) return pathDone(a);
    let dx = wp[0] - a.x, dz = wp[1] - a.z, d = Math.hypot(dx, dz);
    const last = a.pi === a.path.length - 1, tol = last ? 0.4 : 1.0;
    if (d < tol) { a.pi++; if (a.pi >= a.path.length) { a.spd = 0; a.direct = false; return pathDone(a); } wp = a.path[a.pi]; dx = wp[0] - a.x; dz = wp[1] - a.z; d = Math.hypot(dx, dz) || 1; }
    const des = Math.atan2(dx, dz), turn = angDiff(a.hd, des);
    a.hd += turn * Math.min(1, dt * 7);
    let sp = a.cruise * (1 - Math.min(0.55, Math.abs(turn) * 0.45));
    if (last && d < 3) sp *= 0.45 + d / 5.5;
    a.spd += (sp - a.spd) * Math.min(1, dt * 5);
    let mx = dx / d * a.spd * dt, mz = dz / d * a.spd * dt;
    if (!a.direct) {                                                                             // personal space: other residents and you
      for (let i = 0; i < agents.length; i++) {
        const o = agents[i]; if (o === a || o.state === ST.INSIDE) continue;
        const ox = a.x - o.x, oz = a.z - o.z, dd = ox * ox + oz * oz; if (dd > 1.7 || dd < 1e-6) continue;
        const dist = Math.sqrt(dd), k = (1.3 - dist) * 1.6 * dt / dist; mx += ox * k; mz += oz * k;
      }
      const px = a.x - player.x, pz = a.z - player.z, pd = px * px + pz * pz;
      if (pd < 2.2 && pd > 1e-6) { const dist = Math.sqrt(pd), k = (1.5 - dist) * 2.0 * dt / dist; mx += px * k; mz += pz * k; }
    }
    const nx = a.x + mx, nz = a.z + mz;
    if (a.direct || nav.free(nx, nz)) { a.x = nx; a.z = nz; }
    else if (nav.free(nx, a.z)) a.x = nx; else if (nav.free(a.x, nz)) a.z = nz;
    /* stuck? (a wall, a tree, a crowd) -> re-plan, then nudge, then give up on the step */
    a.stuckT += dt;
    if (a.stuckT > 2.2) {
      if (a.state === ST.FOLLOW) { a.path = null; a.stuckT = 0; a.sx = a.x; a.sz = a.z; return; }                 // walking with the player: just plan a new way
      if (Math.hypot(a.x - a.sx, a.z - a.sz) < 0.35 && !a.direct) {
        a.stucks++;
        if (a.stucks >= 4) { a.recent[a.kind] = clock.t + 60; return nextStep(a); }
        if (a.stucks >= 2) { const c = nav.nearestFree(a.x, a.z, 4, true); if (c) { a.x = c.x; a.z = c.z; } }
        const st = a.script && a.script[a.si]; if (st && st.t === 'go') { a.state = ST.WAIT; pathQ.push(a); }
      } else a.stucks = Math.max(0, a.stucks - 1);
      a.stuckT = 0; a.sx = a.x; a.sz = a.z;
    }
  }

  /* ===================================================================== per-resident tick */
  function tick(a, dt, ctx) {
    const h = ctx.hours;
    a.greetCool -= dt; a.chatCool -= dt; if (a.wave > 0) a.wave -= dt; if (a.say && (a.say.t -= dt) <= 0) a.say = null;
    /* needs (grow with GAME time) */
    const dH = ctx.paused ? 0 : dt / clock.sph, n = a.needs, sleeping = a.state === ST.INSIDE && a.inside && a.inside.sleep && a.inside.sawNight;
    n.tired = clamp(n.tired + (sleeping ? -0.2 : 0.055) * dH, 0, 1); n.hunger = clamp(n.hunger + 0.19 * dH, 0, 1);
    n.social = clamp(n.social + 0.22 * dH, 0, 1); n.fun = clamp(n.fun + 0.17 * dH, 0, 1); n.shop = clamp(n.shop + 0.09 * dH, 0, 1); n.caffeine = clamp(n.caffeine + 0.2 * dH, 0, 1);

    switch (a.state) {
      case ST.THINK: a.timer -= dt; if (a.timer <= 0) think(a); break;
      case ST.WALK: follow(a, dt, ctx.player); break;
      case ST.IDLE: a.spd *= Math.max(0, 1 - dt * 8); a.timer -= dt; if (a.timer <= 0) nextStep(a); break;
      case ST.CHAT: a.spd *= Math.max(0, 1 - dt * 8); a.timer -= dt;
        if (a.chat) { const d = angDiff(a.hd, Math.atan2(a.chat.x - a.x, a.chat.z - a.z)); a.hd += d * Math.min(1, dt * 5); }
        if (a.timer <= 0) { a.chat = null; a.state = a.prev === ST.WALK && a.path ? ST.WALK : ST.IDLE; if (a.state === ST.IDLE) a.timer = 0.3; a.doing = a.prevDoing || a.doing; } break;
      case ST.TALK: {                                                                              // a player is talking to them: stop, turn, listen
        a.spd *= Math.max(0, 1 - dt * 8); a.talkT += dt; if (a.speak > 0) a.speak -= dt;
        a.hd += angDiff(a.hd, Math.atan2(ctx.player.x - a.x, ctx.player.z - a.z)) * Math.min(1, dt * 5);
        if (a.talkT > 240) endTalk(a);                                                             // safety: a closed laptop must not freeze a resident forever
        break;
      }
      case ST.FOLLOW: {                                                                            // walking with the player
        a.timer -= dt; const pl = ctx.player, d = Math.hypot(pl.x - a.x, pl.z - a.z);
        if (a.timer <= 0 || d > 70) { endFollow(a, d > 70 ? 'Lost you! See you around.' : 'Right, I will get on with my day.'); break; }
        if (d < 3.4 && !a.path) { a.spd *= Math.max(0, 1 - dt * 6); a.hd += angDiff(a.hd, Math.atan2(pl.x - a.x, pl.z - a.z)) * Math.min(1, dt * 4); }
        else if (!a.fwait && (!a.path || (a.repath -= dt) <= 0)) { a.repath = 1.5; a.fwait = true; pathQ.push(a); }
        if (a.path) follow(a, dt, pl);
        break;
      }
      case ST.JOB: {                                                                                // on shift: stand at the post, or walk the round
        const J = a.job, pl = ctx.player, near = Math.hypot(pl.x - a.x, pl.z - a.z) < 3.5 && Math.abs(pl.y - 1.7 - a.y) < 1.5;
        let want = J.face;
        if (J.pts.length > 1 && !near) {
          if (J.wait > 0) { J.wait -= dt; a.spd *= Math.max(0, 1 - dt * 8); }
          else {
            const p = J.pts[J.i], dx = p.x - a.x, dz = p.z - a.z, d = Math.hypot(dx, dz);
            if (d < 0.15) { J.i = (J.i + 1) % J.pts.length; J.wait = range(0.4, 3.5); }
            else { a.spd = 1.15; const step = Math.min(d, a.spd * dt); a.x += dx / d * step; a.z += dz / d * step; want = Math.atan2(dx, dz); }
          }
        } else { a.spd *= Math.max(0, 1 - dt * 8); if (near) want = Math.atan2(pl.x - a.x, pl.z - a.z); }
        a.hd += angDiff(a.hd, want) * Math.min(1, dt * 6);
        break;
      }
      case ST.INSIDE: {
        const I = a.inside; I.t += dt;
        if (I.sleep) { if (!awakeNow(a, h)) I.sawNight = true; if ((I.sawNight && awakeNow(a, h)) || I.t > 160) leaveInside(a); }
        else if (I.t > I.stay) leaveInside(a);
        break;
      }
      default: break;
    }
    /* bedtime catches a resident far from home: cut the errand short and head back */
    if ((a.bedCheck -= dt) <= 0) {
      a.bedCheck = 1.5;
      if (!a.job && a.kind !== 'sleep' && a.state !== ST.INSIDE && a.state !== ST.WAIT && a.state !== ST.TALK && (!awakeNow(a, h) || secondsUntilBed(a, h) + 2.5 * clock.sph < tripSec(a.x, a.z, homeSpawn(a).x, homeSpawn(a).z) + 4)) { a.chat = null; startKind(a, 'sleep'); }
    }
  }
  function leaveInside(a) { a.inside = null; a.state = ST.IDLE; a.timer = 0.05; showMeshSoon(a); nextStep(a); }
  /* an errand's payoff lowers the matching needs (applied when its script has run to the end) */
  function finishScript(a) {
    const n = a.needs, dn = (k, v) => { n[k] = Math.max(0, n[k] - v); };
    switch (a.kind) {
      case 'mall': n.shop = 0.04; dn('hunger', 0.5); dn('fun', 0.15); break;
      case 'coffee': n.caffeine = 0; dn('hunger', 0.3); dn('social', 0.2); break;
      case 'park': n.fun = 0.03; dn('social', 0.15); break;
      case 'wander': dn('fun', 0.35); break;
      case 'friend': n.social = 0; break;
      case 'home': dn('tired', 0.35); break;
      case 'sleep': n.tired = 0; break;
      default: break;
    }
  }

  /* residents who bump into each other stop for a chat */
  function chatPass() {
    for (let i = 0; i < agents.length; i++) {
      const a = agents[i]; if (a.chatCool > 0 || (a.state !== ST.WALK && a.state !== ST.IDLE) || a.direct) continue;
      for (let j = i + 1; j < agents.length; j++) {
        const b = agents[j]; if (b.chatCool > 0 || (b.state !== ST.WALK && b.state !== ST.IDLE) || b.direct) continue;
        const dx = a.x - b.x, dz = a.z - b.z; if (dx * dx + dz * dz > 6) continue;
        if (rnd() > 0.2 + 0.4 * a.traits.social * b.traits.social) { a.chatCool = b.chatCool = 12; continue; }
        const T = range(5, 9);
        [[a, b], [b, a]].forEach(([p, q]) => { p.prev = p.state; p.prevDoing = p.doing; p.state = ST.CHAT; p.timer = T; p.chat = q; p.chatCool = 40; p.needs.social = Math.max(0, p.needs.social - 0.45); p.doing = 'Chatting with ' + q.name; p.pose = 'chat'; });
        break;
      }
    }
  }

  /* ===================================================================== bodies */
  function hideMesh(a) { if (a.mesh) a.mesh.visible = false; }
  function showMeshSoon(a) { /* picked up by the next visibility pass */ visT = 0; }
  function buildMesh(a) {
    const g = Cast.buildCharacter(a.spec), holder = new THREE.Group(); holder.scale.setScalar(SC); holder.add(g); holder.visible = false; group.add(holder);
    const u = g.userData; u.feetBase = u.feet.map(f => f.position.clone()); u.armsBase = u.arms.map(r => r.position.clone());
    a.mesh = holder; a.char = g; a.gait = rnd() * 6; a.h = a.spec.h;
    holder.userData.height = (a.species === 'bunny' ? 1.9 : 1.4) * a.spec.h * SC;
  }
  function setShadow(a, on) { if (a.shadowOn === on || !a.mesh) return; a.shadowOn = on; a.mesh.traverse(o => { if (o.isMesh) o.castShadow = on; }); }

  function refreshVisible(ctx) {
    const cam = camera.position, cand = [];
    for (const a of agents) {
      if (!enabled || a.state === ST.INSIDE) { hideMesh(a); continue; }
      if (a.job && a.job.indoor && (Math.hypot(a.x - cam.x, a.z - cam.z) > 45 || Math.abs(a.y + 1.5 - cam.y) > 5.5)) { hideMesh(a); continue; }
      const dx = a.x - cam.x, dz = a.z - cam.z, d2 = dx * dx + dz * dz;
      if (d2 < VIS_R2) cand.push([d2, a]); else hideMesh(a);
    }
    cand.sort((p, q) => p[0] - q[0]);
    cand.forEach(([d2, a], i) => {
      if (i >= visCap) { hideMesh(a); return; }
      if (!a.mesh) { if (!buildQ.includes(a)) buildQ.push(a); return; }
      if (!a.mesh.visible) { a.y = groundY(a); a.mesh.visible = true; }
      setShadow(a, d2 < SHADOW_R2);
    });
  }
  function groundY(a) { const f = world.floorAt(a.x, a.z, a.y); return f !== null && f !== undefined ? f : terrainH(a.x, a.z); }

  /* gait + gestures on top of the Cast's idle animation (breathing, blinking, head sway) */
  function pose(a, dt, t, ctx) {
    const g = a.char, u = g.userData, bunny = a.species === 'bunny', sp = a.spd;
    Cast.animate(g, t);
    const goal = clamp(sp / 2.4, 0, 1.45); a.mv += (goal - a.mv) * Math.min(1, dt * 9);
    const m = a.mv, ms = Math.min(1, m);
    a.gait += dt * sp * (bunny ? 3.0 : 3.5) / Math.max(0.7, a.h);
    const w = a.gait;
    for (let i = 0; i < 2; i++) {
      const sw = Math.sin(w + i * PI), fb = u.feetBase[i];
      u.feet[i].position.z = fb.z + sw * (bunny ? 0.17 : 0.11) * m;
      u.feet[i].position.y = fb.y + Math.max(0, Math.cos(w + i * PI)) * 0.09 * m;
      u.arms[i].rotation.x = -sw * (bunny ? 0.75 : 0.4) * m;
    }
    if (bunny) {
      u.body.position.y = Math.abs(Math.sin(w * 0.5)) * 0.11 * m; u.body.rotation.x = 0.07 * m + (sp > 3.6 ? 0.1 : 0);
      if (u.ears) { u.ears[0].rotation.x = -(0.2 * m) - Math.abs(Math.sin(w * 0.5)) * 0.15 * m; u.ears[1].rotation.x = u.ears[0].rotation.x; }
    } else { u.body.rotation.z = Math.sin(w * 0.5) * 0.14 * m; u.body.position.y = Math.abs(Math.sin(w * 0.5)) * 0.035 * m; u.body.rotation.x = 0.06 * m + (sp > 3.6 ? 0.12 : 0); }
    /* gestures */
    const ps = (a.state === ST.CHAT || (a.state === ST.TALK && a.speak > 0)) ? 'chat' : (a.state === ST.IDLE ? a.pose : 'stand');
    const tt = t + u.ph;
    u.head.rotation.x = 0;                                                           // or a nod / sip stays stuck on the neck afterwards
    if (a.wave > 0) { u.arms[1].rotation.z = 2.25 + Math.sin(tt * 9) * 0.3; u.arms[1].rotation.x = 0; }
    else if (ps === 'drink') { const s = 0.5 + 0.5 * Math.sin(tt * 0.9); u.arms[1].rotation.x = -1.35 * s; u.arms[1].rotation.z = u.armBase * 0.5; u.head.rotation.x = -0.18 * s; }
    else if (ps === 'knock') { u.arms[1].rotation.x = -1.2 + Math.sin(tt * 11) * 0.35; }
    else if (ps === 'chat') { u.arms[0].rotation.x = Math.sin(tt * 3.1) * 0.45 - 0.35; u.arms[1].rotation.x = Math.sin(tt * 2.3 + 1) * 0.5 - 0.35; u.head.rotation.x = Math.sin(tt * 4) * 0.07; }
    /* glance at whoever is near: the player (a friendly look), or the thing they are facing */
    const px = ctx.player.x - a.x, pz = ctx.player.z - a.z, pd = Math.hypot(px, pz);
    const want = (pd < 7 && a.state !== ST.INSIDE) ? 1 : (ps === 'look' ? 0.6 : 0);
    a.lookAmt += (want - a.lookAmt) * Math.min(1, dt * 4);
    /* a neck only turns so far: never look behind, turn less while walking, and ease there so the head cannot snap from side to side */
    const rel = pd < 7 ? angDiff(a.hd, Math.atan2(px, pz)) : Math.sin(tt * 0.5) * 0.7;
    const tgt = Math.abs(rel) > 1.9 ? 0 : clamp(rel, -0.7, 0.7) * (sp > 0.3 ? 0.5 : 1);
    a.lookYaw += (tgt - a.lookYaw) * Math.min(1, dt * 4);
    u.head.rotation.y += (a.lookYaw - u.head.rotation.y) * a.lookAmt;
  }

  /* ===================================================================== labels (name + what they are up to) */
  const tagsEl = document.createElement('div'); tagsEl.id = 'npcTags'; tagsEl.setAttribute('aria-hidden', 'true'); stage.appendChild(tagsEl);
  const TAGS = []; for (let i = 0; i < 6; i++) { const el = document.createElement('div'); el.className = 'npcTag'; el.innerHTML = '<b></b><i></i>'; el.hidden = true; tagsEl.appendChild(el); TAGS.push({ el, b: el.firstChild, i: el.lastChild, last: '' }); }
  const _v = new THREE.Vector3();
  function updateTags() {
    const W = stage.clientWidth, H = stage.clientHeight, cam = camera.position, cand = [];
    if (enabled) for (const a of agents) {
      if (!a.mesh || !a.mesh.visible) continue;
      const dx = a.x - cam.x, dz = a.z - cam.z, d2 = dx * dx + dz * dz; if (d2 < 19 * 19 && !(a.job && Math.abs(a.y + 1.5 - cam.y) > 3)) cand.push([d2, a]);
    }
    cand.sort((p, q) => p[0] - q[0]);
    let used = 0;
    for (const [d2, a] of cand) {
      if (used >= TAGS.length) break;
      _v.set(a.x, a.y + a.mesh.userData.height + 0.35, a.z).project(camera);
      if (_v.z > 1 || Math.abs(_v.x) > 1.05 || Math.abs(_v.y) > 1.05) continue;
      const T = TAGS[used++], text = a.say ? a.say.text : (a.icon + ' ' + a.doing);
      const head = (a.sex === 'm' ? '\u2642 ' : '\u2640 ') + a.name;
      if (T.last !== head + text) { T.b.textContent = head; T.i.textContent = text; T.last = head + text; }
      T.el.hidden = false; T.el.style.opacity = String(clamp(1.25 - Math.sqrt(d2) / 17, 0.25, 1));
      T.el.style.transform = `translate(${((_v.x * 0.5 + 0.5) * W) | 0}px,${((-_v.y * 0.5 + 0.5) * H) | 0}px) translate(-50%,-100%)`;
    }
    for (let k = used; k < TAGS.length; k++) TAGS[k].el.hidden = true;
  }

  /* ===================================================================== init + frame */
  function initAgents() {
    places = buildPlaces();
    agents = roster.map((spec, i) => makeAgent(spec, i));
    agents.forEach(a => { byName[a.name] = a; });
    const R = mulberry32(4242);
    agents.forEach(a => { const set = new Set(); while (set.size < 3) { const j = (R() * agents.length) | 0; if (j !== a.id) set.add(j); } a.friends = [...set]; });
    agents.forEach(a => { a.x = places.road[0].x; a.z = places.road[0].z; });
    const h = clock.h;
    agents.forEach(a => {
      /* the sleepy are in bed, everyone else is somewhere in the middle of something */
      if (!awakeNow(a, h)) { startKind(a, 'sleep', true); return; }
      const w = { mall: open(h, 9, 20) ? 1.2 : 0, coffee: 1.0, park: 1.4, friend: 0.6, home: 0.5, wander: 0.8, town: places.town.length ? 1.6 : 0 }; let tot = 0; Object.values(w).forEach(v => { tot += v; });
      let r = rnd() * tot, kind = 'wander'; for (const k of Object.keys(w)) { r -= w[k]; if (r <= 0) { kind = k; break; } }
      startKind(a, kind, true);
    });
    hotelShifts().forEach(s => {
      const a = agents[s.who]; if (!a) return;
      a.job = { title: s.title, hello: s.hello, pts: s.pts, face: s.face, indoor: s.indoor, i: 0, wait: 1 };
      a.x = s.pts[0].x; a.z = s.pts[0].z; a.y = s.y; a.hd = s.face; a.state = ST.JOB; a.script = null; a.kind = null; a.inside = null; a.chat = null; a.spd = 0;
      a.doing = s.title + ' at the JOKACHI Grand'; a.icon = '\u{1F6CE}\uFE0F';
    });
    ready = true;
  }
  const PUMP_MS = 7;
  function pumpPaths() {
    const t0 = performance.now();
    while (pathQ.length && performance.now() - t0 < PUMP_MS) {
      const a = pathQ.shift();
      if (a.state === ST.FOLLOW && a.fwait) { followPlan(a); continue; }
      if (a.state !== ST.WAIT) continue;
      const st = a.script && a.script[a.si]; if (!st || st.t !== 'go') continue;
      assignPath(a, nav.find(a.x, a.z, st.x, st.z));
    }
  }
  /* walk-along: head for a spot 2.5 m short of the player, on ground the residents can actually stand on */
  function followPlan(a) {
    a.fwait = false; const pl = followTarget; if (!pl) return;
    const dx = a.x - pl.x, dz = a.z - pl.z, d = Math.hypot(dx, dz) || 1, k = Math.min(1, 2.5 / d);
    const c = nav.nearestFree(pl.x + dx * k, pl.z + dz * k, 3, true) || nav.nearestFree(pl.x, pl.z, 4, true);
    if (!c) return;
    const pts = nav.find(a.x, a.z, c.x, c.z);
    if (pts) { a.path = pts; a.pi = 0; a.direct = false; a.cruise = clamp(d / 5, 2.2, 5.6) * a.speedMul; a.stuckT = 0; a.sx = a.x; a.sz = a.z; }
  }
  let followTarget = null;
  function pumpBuild() {
    if (!buildQ.length) return; const a = buildQ.shift();
    if (a.mesh || a.state === ST.INSIDE) return;
    buildMesh(a); a.y = groundY(a); a.mesh.visible = true; a.shadowOn = true;
  }

  function update(dt, ctx) {
    clock.h = ctx.hours; clock.sph = ctx.sph; clock.t += dt;
    if (!ready) {
      if (!building) {
        building = nav.build({ colliders: world.colliders, mallCols: mall.cols, mallY: MALL_Y + 0.12, villa: Object.assign({}, villa, { plot: VILLA.plot }), villaY: VILLA_Y, holes: TERRAIN_HOLES.concat([HOTEL_B, { x0: 24 - 29, x1: 24 + 29, z0: -155 - 29, z1: -155 + 36 }]), noWalk: wildNoWalk, water,
          deckAt: world.deckAt, roads: ROAD_NAMES.map(n => ROADS[n]).concat(townLines()), roadHalfW: ROAD.halfW, seed: { x: -4, z: 58 } });
      }
      const t0 = performance.now(); let r;
      while (performance.now() - t0 < 10) { r = building.next(); if (r.done) { initAgents(); break; } }
      return;
    }
    followTarget = ctx.player;
    for (let i = 0; i < agents.length; i++) tick(agents[i], dt, ctx);
    chatAcc += dt; if (chatAcc > 0.5) { chatAcc = 0; chatPass(); }
    pumpPaths();
    visT -= dt; if (visT <= 0) { visT = 0.3; refreshVisible(ctx); }
    pumpBuild();
    /* greet the player */
    const pl = ctx.player;
    for (const a of agents) {
      if (a.state === ST.INSIDE || !a.mesh || !a.mesh.visible) continue;
      const dx = pl.x - a.x, dz = pl.z - a.z, d2 = dx * dx + dz * dz;
      if (d2 < 30 && Math.abs(pl.y - 1.7 - a.y) < 2 && a.greetCool <= 0 && a.state !== ST.CHAT && a.state !== ST.TALK && a.state !== ST.FOLLOW) { a.wave = 2.4; a.greetCool = 45 + rnd() * 30; a.say = { text: a.job ? '\u{1F44B} Welcome to the JOKACHI Grand!' : pick(['\u{1F44B} Hi there!', '\u{1F44B} Hello!', '\u{1F44B} Nice day!', '\u{1F44B} Hey you!']), t: 3 }; }
      /* body */
      a.y += (groundY(a) - a.y) * Math.min(1, dt * 10);
      a.mesh.position.set(a.x, a.y, a.z); a.mesh.rotation.y = a.hd;
      pose(a, dt, clock.t, ctx);
    }
    updateTags();
  }
  let chatAcc = 0;

  /* ===================================================================== Phase 5: talking to a resident (talk.js drives this) */
  function resume(a) {                                                                             // go back to whatever they were doing before the player stopped them
    const prev = a.prev, st = a.script && a.script[a.si];
    a.doing = a.prevDoing || a.doing; a.speak = 0;
    if (prev === ST.JOB) { a.state = ST.JOB; return; }
    if (prev === ST.FOLLOW) { a.state = ST.FOLLOW; return; }
    if (prev === ST.WALK && a.path) { a.state = ST.WALK; return; }
    if (prev === ST.WAIT && st && st.t === 'go') { a.state = ST.WAIT; pathQ.push(a); return; }
    if (prev === ST.THINK) { a.state = ST.THINK; a.timer = range(0.5, 2); return; }
    a.state = ST.IDLE; a.timer = 0.3;
  }
  function startTalk(a, pl) {
    if (!a || a.state === ST.INSIDE || a.state === ST.TALK) return !!a && a.state === ST.TALK;
    a.prev = a.state === ST.CHAT ? (a.prev === ST.WALK && a.path ? ST.WALK : ST.IDLE) : a.state; a.prevDoing = a.doing; a.chat = null;
    a.state = ST.TALK; a.talkT = 0; a.speak = 0; a.wave = 1.6; a.spd = 0;
    a.hd = Math.atan2(pl.x - a.x, pl.z - a.z);                                                    // turn to face them at once: it reads as "they noticed me"
    return true;
  }
  function endTalk(a) { if (a && a.state === ST.TALK) resume(a); }
  function startFollow(a, secs) {
    if (!a || a.state === ST.INSIDE) return false;
    if (a.job) { a.say = { text: 'I am on shift, sorry!', t: 3 }; return false; }
    a.chat = null; a.script = null; a.kind = 'follow'; a.state = ST.FOLLOW; a.timer = secs; a.path = null; a.fwait = false; a.repath = 0;
    a.doing = 'Walking with you'; a.icon = '\u{1F6B6}'; return true;
  }
  function endFollow(a, line) {
    if (a.state !== ST.FOLLOW) return;
    a.path = null; a.fwait = false; a.spd = 0; a.state = ST.THINK; a.timer = 1.2; a.script = null; a.kind = null; a.doing = 'Thinking'; a.icon = '';
    if (line) a.say = { text: line, t: 4 };
  }
  const GO = { go_mall: 'mall', go_coffee: 'coffee', go_park: 'park', go_home: 'home' };

  /* ===================================================================== public API */
  return {
    update, get ready() { return ready; }, get agents() { return agents; }, nav, group,
    list: () => agents.map(a => ({ x: a.x, z: a.z, species: a.species })),
    setCap(n) { visCap = n; enabled = n > 0; visT = 0; if (!enabled) agents.forEach(hideMesh); },
    /* quality tier: draw distance, shadow distance, fur shells and body detail for residents built from now on */
    setQuality(q) { VIS_R2 = q.npcDist * q.npcDist; SHADOW_R2 = q.tier === 0 ? 0 : Math.pow(Math.min(20, q.shadowBox * 0.6), 2); Cast.setLOD(q.chars >= 2 ? 1 : 0); Cast.setDetail(q.chars); visT = 0; },
    get cap() { return visCap; },
    reach: (x, z, r = 3) => nav.nearestFree(x, z, r, true),                 // debug/audit: nearest cell the residents can actually walk to (reachable from the main road), or null
    find: name => byName[name] || agents.find(a => a.name.toLowerCase() === String(name).toLowerCase()),
    /* console: meadow.npcs.send('Kofi', 'mall') makes someone go somewhere right now; meadow.npcs.where() prints everyone */
    send(name, kind) { const a = this.find(name); if (!a || a.job || !KIND[kind]) return null; a.chat = null; if (kind === 'friend') a.friendId = a.friends[0]; startKind(a, kind); return a.doing; },
    where() { return agents.map(a => `${a.name} (${a.species}) ${a.icon} ${a.doing} @${a.x | 0},${a.z | 0} ${STATE_NAMES[a.state]}`); },
    /* ---- Phase 5 ---- */
    /* the resident you are looking at / standing next to, or null: visible, outside, within maxD metres, not behind you */
    nearest(px, pz, yaw, maxD = 4.2) {
      const fx = -Math.sin(yaw), fz = -Math.cos(yaw); let best = null, bs = 1e9;
      for (const a of agents) {
        if (!a.mesh || !a.mesh.visible || a.state === ST.INSIDE) continue;
        const dx = a.x - px, dz = a.z - pz, d = Math.hypot(dx, dz); if (d > maxD || Math.abs(a.y - (controls.player.y - 1.7)) > 2) continue;
        const dot = d > 0.01 ? (dx * fx + dz * fz) / d : 1; if (dot < -0.15 && d > 1.6) continue;
        const s = d * (1.6 - 0.6 * dot); if (s < bs) { bs = s; best = a; }
      }
      return best;
    },
    startTalk, endTalk, startFollow, endFollow,
    isTalking: a => !!a && a.state === ST.TALK,
    /* what a resident does after a reply: the Worker's `action` field */
    act(a, action) {
      if (!a || !action || action === 'none') return false;
      if (action === 'wave') { a.wave = 2.4; return true; }
      if (action === 'follow_player') return startFollow(a, 90);
      if (GO[action] && a.job) { a.say = { text: 'After my shift!', t: 3 }; return false; }
      if (GO[action]) { if (a.state === ST.TALK) a.prev = ST.THINK; a.say = { text: pick(['On my way!', 'Good idea!', 'Right, off I go!']), t: 3 }; if (a.state === ST.TALK) { endTalk(a); } a.chat = null; startKind(a, GO[action]); return true; }
      return false;
    },
    speak(a, text, mood) { if (!a) return; if (text) { a.say = { text: String(text).slice(0, 80), t: 5 }; a.speak = Math.min(8, 1.5 + String(text).length * 0.055); } else if (text === '' && mood === null) { a.say = null; a.speak = 0; } if (mood) a.mood = mood; },
    info: a => a ? { job: a.job ? a.job.title : null, hello: a.job ? a.job.hello : null, id: a.id, name: a.name, species: a.species, sex: a.sex, traits: a.traits, needs: a.needs, doing: a.doing, kind: a.kind, friends: a.friends.map(i => agents[i].name), x: a.x, z: a.z, mood: a.mood, state: STATE_NAMES[a.state] } : null,
    counts, stats() { const c = [0, 0, 0, 0, 0, 0, 0, 0, 0]; agents.forEach(a => c[a.state]++); return { think: c[0], wait: c[1], walk: c[2], idle: c[3], inside: c[4], chat: c[5], talk: c[6], follow: c[7], job: c[8], built: agents.filter(a => a.mesh).length, shown: agents.filter(a => a.mesh && a.mesh.visible).length }; },
    tp(name) { const a = this.find(name); if (!a) return null; controls.teleport(a.x + 2, a.z + 2); return [a.x, a.z]; }
  };
}
