/* ==========================================================================
   ambience.js — what Chiloz World sounds like, on top of the AudioManager (audio.js).
   Replaces the old windsound.js + watersound.js (two AudioContexts, a crackle layer, 24 parameters rescheduled per frame).

   ZONES  Where you stand is expressed as weights over eight zones, and every bed has a level per zone:
            meadow · woods · shore · street · park        (outdoors, they share out whatever is not "indoors")
            mall · indoors (old house, coffee shop, cabins) · villa
          Weights glide (about 1.5 s) and the bed levels are blended in the POWER domain (equal-power crossfade), so walking
          from the meadow into the woods or through a door never dips or bumps. Indoors the outdoor world is also low-passed.
   BEDS   windLow · windBody · windGust (swept by the real gusts, leans toward upwind) · air · leaves · grass ·
          birds · doves (by day) · crickets (by night) · room (indoor hush)
   POINTS positional sources with their own reach: waterfall 75 m · stream (the nearest point of it, 45 m) · lake lapping
          (nearest shore, 40 m) · two frog choruses in the reeds (night, 60 m) · three birds in the nearest big trees (day, 55 m) ·
          a dove further off (90 m) · the villa's aquarium (11 m) and pool (16 m)
   SHOTS  water splashes (enter / step / exit) and soft footsteps (grass · road · floor · wood)

   update() may be called every frame: it only does real work 15 times a second.
   ========================================================================== */
/* global THREE */
import { houseBox, villaToWorld, clamp, smooth, mulberry32 } from './config.js';
import { LC, lakeQ, lakePoint, streamNearest, streamPointAt, WL, PARK_R, seaX, seaD, SEA_Y } from './parkfield.js';
import { roadNearest, ROAD, inCabin } from './layout.js';
import { POOL, AQ, F as VILLA_F } from './villaplan.js';

const HB = houseBox(0, 0, 9.8, 10.4);
const R = mulberry32(5555), rnd = (a = 0, b = 1) => a + (b - a) * R();
const ZONES = ['meadow', 'woods', 'shore', 'street', 'park', 'mall', 'indoors', 'villa'];
/* level of each bed in each zone (0..1), in ZONES order */
const MIX = {
  //           meadow woods shore street park  mall  indoors villa
  windLow:  [0.70, 0.20, 0.60, 0.15, 0.30, 0.00, 0.00, 0.00],
  windBody: [0.70, 0.25, 0.60, 0.15, 0.30, 0.00, 0.00, 0.00],
  windGust: [0.60, 0.15, 0.55, 0.10, 0.20, 0.00, 0.00, 0.00],
  air:      [0.50, 0.30, 0.50, 0.30, 0.35, 0.00, 0.00, 0.00],
  leaves:   [0.12, 1.00, 0.30, 0.30, 0.60, 0.00, 0.05, 0.04],
  grass:    [1.00, 0.35, 0.50, 0.25, 0.70, 0.00, 0.00, 0.00],
  birds:    [0.45, 0.90, 0.40, 0.35, 0.80, 0.00, 0.12, 0.10],
  doves:    [0.60, 0.80, 0.40, 0.70, 0.70, 0.00, 0.10, 0.10],
  crickets: [1.00, 0.70, 0.60, 0.50, 0.80, 0.00, 0.12, 0.10],
  room:     [0.00, 0.00, 0.00, 0.00, 0.00, 1.00, 0.70, 0.60],
  //           Phase 3: rain outdoors, and the drum of it on a roof indoors
  rain:     [1.00, 0.85, 0.90, 1.00, 1.00, 0.00, 0.10, 0.08],
  roof:     [0.00, 0.00, 0.00, 0.00, 0.00, 0.35, 0.85, 0.65]
};

/* ---------- one-shot voices (water + footsteps): short-lived nodes, every envelope starts and ends at silence ---------- */
function voices(ctx, dest, bufs, t0) {
  const env = (g, at, rise, peak, dur) => { g.gain.setValueAtTime(0.0001, t0 + at); g.gain.linearRampToValueAtTime(peak, t0 + at + rise); g.gain.exponentialRampToValueAtTime(0.0001, t0 + at + dur); };
  function noise(buf, at, dur, type, f0, f1, q, peak, rise = 0.006) {
    if (!buf) return;
    const src = ctx.createBufferSource(); src.buffer = buf; src.loop = true;
    const f = ctx.createBiquadFilter(); f.type = type; f.Q.value = q;
    f.frequency.setValueAtTime(f0, t0 + at); f.frequency.exponentialRampToValueAtTime(Math.max(40, f1), t0 + at + dur);
    const g = ctx.createGain(); env(g, at, rise, peak, dur);
    src.connect(f); f.connect(g); g.connect(dest);
    src.start(t0 + at, Math.random() * Math.max(0.01, buf.duration - dur - 0.1)); src.stop(t0 + at + dur + 0.05);
    src.onended = () => { try { g.disconnect(); } catch (_) {} };
  }
  function tone(at, f0, f1, dur, peak) {
    const o = ctx.createOscillator(); o.type = 'sine'; o.frequency.setValueAtTime(f0, t0 + at); o.frequency.exponentialRampToValueAtTime(f1, t0 + at + dur * 0.8);
    const g = ctx.createGain(); env(g, at, 0.004, peak, dur);
    o.connect(g); g.connect(dest); o.start(t0 + at); o.stop(t0 + at + dur + 0.05);
    o.onended = () => { try { g.disconnect(); } catch (_) {} };
  }
  return { noise, tone, plop: (at, f, peak, dur = 0.07) => tone(at, f, f * rnd(1.5, 2.3), dur, peak) };
}
/* what a foot hitting water sounds like: crash, thump, bubbles, spray, slosh ('enter' is the plunge, 'step' smaller, 'exit' drips) */
export function splashVoice(ctx, dest, bufs, t0, kind, power, depth = 0.3) {
  const V = voices(ctx, dest, bufs, t0), p = clamp(power, 0.2, 1.4), muffle = 1 - 0.45 * clamp(depth, 0, 1);
  if (kind === 'enter') {
    V.noise(bufs.white, 0, 0.55 + 0.25 * p, 'bandpass', 2600 * muffle, 380, 0.7, 0.42 * p);
    V.noise(bufs.pink, 0, 0.7, 'lowpass', 1400 * muffle, 260, 0.6, 0.4 * p);
    V.tone(0.0, 150 * rnd(0.9, 1.15), 48, 0.26, 0.38 * p); V.tone(0.03, 260, 90, 0.2, 0.14 * p);
    V.noise(bufs.white, 0.04, 0.9, 'highpass', 5200, 3000, 0.5, 0.06 * p, 0.03);
    const n = 4 + Math.round(4 * p); for (let i = 0; i < n; i++) V.plop(0.04 + Math.pow(R(), 1.4) * 0.65, rnd(380, 1700) * muffle, rnd(0.04, 0.1) * p, rnd(0.04, 0.09));
    V.noise(bufs.brown, 0.15, 0.6, 'lowpass', 700, 220, 0.5, 0.2 * p, 0.05);
  } else if (kind === 'step') {
    V.noise(bufs.white, 0, 0.2 + 0.1 * p, 'bandpass', 2100 * muffle, 520, 0.8, 0.22 * p);
    V.noise(bufs.pink, 0, 0.32, 'lowpass', 1100 * muffle, 280, 0.6, 0.24 * p);
    V.tone(0, 190 * rnd(0.9, 1.15), 70, 0.14, 0.2 * p);
    const n = 2 + Math.round(2 * p * R()); for (let i = 0; i < n; i++) V.plop(0.03 + R() * 0.3, rnd(450, 1900) * muffle, rnd(0.03, 0.08) * p, rnd(0.035, 0.07));
    V.noise(bufs.brown, 0.08, 0.34, 'lowpass', 600, 240, 0.5, 0.12 * p, 0.04);
  } else {
    V.noise(bufs.brown, 0, 0.45, 'lowpass', 900, 260, 0.5, 0.16, 0.03);
    V.noise(bufs.white, 0, 0.25, 'bandpass', 1800, 700, 0.9, 0.06);
    for (let i = 0; i < 3; i++) V.plop(0.05 + i * rnd(0.09, 0.2), rnd(900, 2300), rnd(0.03, 0.06), 0.05);
  }
}
/* distant to near thunder. dist in metres (the light has already come: the game delays the sound by dist / 343), power 0..1.4.
   Near strikes start with a crack; all of them are a low rumble that rolls in several swells. muffle 1 = outdoors, ~0.35 = indoors. */
export function thunderVoice(ctx, dest, bufs, t0, dist, power = 1, muffle = 1) {
  const V = voices(ctx, dest, bufs, t0), near = 1 - smooth(300, 2800, dist), p = clamp(power, 0.2, 1.4), far = smooth(600, 5000, dist);
  const dur = 3.2 + 3.5 * far + 1.4 * p, lo = (300 - 140 * far) * muffle, peak = (0.5 + 0.35 * near) * p * (1 - 0.45 * far);
  if (near > 0.15) { V.noise(bufs.white, 0, 0.16 + 0.1 * near, 'bandpass', 3400 * muffle, 900 * muffle, 0.6, 0.32 * near * p, 0.002); V.noise(bufs.pink, 0, 0.5, 'lowpass', 1800 * muffle, 260 * muffle, 0.6, 0.38 * near * p, 0.004); }
  const swells = 3 + Math.round(2.5 * far * R());
  for (let i = 0; i < swells; i++) {
    const at = i === 0 ? 0.02 : (0.25 + 0.75 * R()) * dur * 0.8, d = dur * rnd(0.35, 0.75) * (i === 0 ? 1 : 0.8), a = peak * (i === 0 ? 1 : rnd(0.35, 0.8));
    V.noise(bufs.brown, at, d, 'lowpass', lo * rnd(0.9, 1.4), 50 * muffle + 20, 0.7, a, 0.12 + 0.5 * far * R());
  }
  V.tone(0.03, 62 * rnd(0.9, 1.1), 28, dur * 0.55, 0.22 * p * (1 - 0.5 * far));
}
/* a soft footstep. surface: 'grass' | 'tar' | 'floor' | 'wood'. Quiet on purpose: it should be felt more than noticed. */
export function stepVoice(ctx, dest, bufs, t0, surface, power = 1) {
  const V = voices(ctx, dest, bufs, t0), p = clamp(power, 0.4, 1.3), j = rnd(0.88, 1.14);
  if (surface === 'grass') { V.noise(bufs.pink, 0, 0.11, 'bandpass', 950 * j, 420, 0.7, 0.05 * p, 0.012); V.noise(bufs.white, 0.01, 0.07, 'highpass', 3600 * j, 2600, 0.5, 0.010 * p, 0.015); }
  else if (surface === 'tar') { V.noise(bufs.pink, 0, 0.06, 'bandpass', 1500 * j, 700, 0.9, 0.05 * p, 0.004); V.tone(0, 120 * j, 62, 0.06, 0.05 * p); }
  else if (surface === 'wood') { V.tone(0, 165 * j, 82, 0.09, 0.09 * p); V.noise(bufs.pink, 0, 0.05, 'bandpass', 900 * j, 420, 1.1, 0.04 * p, 0.004); }
  else { V.noise(bufs.pink, 0, 0.045, 'bandpass', 2000 * j, 1100, 1.0, 0.04 * p, 0.003); V.tone(0, 135 * j, 70, 0.055, 0.055 * p); }
}

export function createAmbience({ audio, wind, camera, trees = null, getElev = () => 30, getRain = () => 0, mall = null, villa = null, coffee = null, hotel = null, eye = 1.7 }) {
  /* ---------- beds ---------- */
  audio.bed('windLow', { buf: 'windLow' });
  audio.bed('air', { buf: 'air' });
  audio.bed('windBody', { buf: 'pink', filter: ['bandpass', 300, 0.55] });
  audio.bed('windGust', { buf: 'pink', filter: ['bandpass', 600, 1.0], pan: true, rate: 0.93 });
  audio.bed('grass', { buf: 'grass' });
  audio.bed('leaves', { buf: 'leaves' });
  audio.bed('crickets', { buf: 'crickets' });
  audio.bed('birds', { buf: 'birds', rate: 0.97 });
  audio.bed('doves', { buf: 'doves' });
  audio.bed('room', { buf: 'room', indoor: true });
  audio.bed('rain', { buf: 'rain' });
  audio.bed('city', { buf: 'city' });                                // recording only (assets/audio/manifest.json): wind between the buildings
  audio.emitter('surf', { buf: 'lap', gain: 0.75, ref: 8, max: 95, size: 18, rate: 0.82 });   // waves on Samfya Beach
  audio.bed('roof', { buf: 'roof', indoor: true });

  /* ---------- positional sources ---------- */
  const falls = streamPointAt(2.2), frogSpots = [lakePoint(0.9, 1.06), lakePoint(3.7, 1.08)];
  audio.emitter('fall', { buf: 'fall', gain: 0.5, ref: 4, max: 75, size: 6 }, falls.x, WL + 1.2, falls.z);
  audio.emitter('stream', { buf: 'babble', gain: 0.36, ref: 2, max: 45, size: 3 });
  audio.emitter('lap', { buf: 'lap', gain: 0.4, ref: 3, max: 40, size: 8 });
  frogSpots.forEach((p, i) => audio.emitter('frogs' + i, { buf: 'frogs', gain: 0.5, ref: 5, max: 60, size: 4, rate: i ? 1.06 : 0.96 }, p.x, WL + 0.2, p.z));
  for (let i = 0; i < 3; i++) audio.emitter('bird' + i, { buf: 'birds', gain: 0.5, ref: 6, max: 55, size: 3, rate: [1.0, 1.08, 0.92][i] });
  audio.emitter('dove', { buf: 'doves', gain: 0.5, ref: 10, max: 90, size: 4, rate: 1.03 });
  if (villa) {
    const a = villaToWorld(AQ.x, AQ.z), p = villaToWorld((POOL.x0 + POOL.x1) / 2, (POOL.z0 + POOL.z1) / 2), vy = villa.group.position.y + VILLA_F;
    audio.emitter('aquarium', { buf: 'bubbles', gain: 0.35, ref: 1.2, max: 11, size: 1.5, indoor: true }, a.x, vy + 1.6, a.z);
    audio.emitter('pool', { buf: 'lap', gain: 0.22, ref: 2, max: 16, size: 5, rate: 1.3 }, p.x, vy, p.z);
  }

  /* ---------- state ---------- */
  const w = {}; ZONES.forEach(z => { w[z] = z === 'meadow' ? 1 : 0; });
  const tgt = {};
  let nBirds = 0, hasDove = false;
  let acc = 1, prox = 0, proxT = 0, birdT = 0, indoor = 0, strideAcc = 0, foot = 1, lastX = null, lastZ = null, kindIn = null;
  const fwd = new THREE.Vector3();

  function whereIs(p) {                                               // which building are we inside, if any
    const fy = p.y - eye;
    if (mall && mall.where(p.x, p.z, fy)) return 'mall';
    if (villa && villa.where(p.x, p.z, fy)) return 'villa';
    if (Math.abs(p.x - HB.x) < HB.hx - 0.3 && Math.abs(p.z - HB.z) < HB.hz - 0.3) return 'house';
    if (hotel && hotel.where(p.x, p.z, fy)) return 'hotel';
    if (coffee && coffee.inside && coffee.inside(p.x, p.z)) return 'coffee';
    if (inCabin(p.x, p.z, -0.4)) return 'cabin';
    return null;
  }

  function tick(dt, t, p) {
    const elev = getElev(), s = wind.strength, gust = wind.gustAt(p.x, p.z, t), e = s * (0.55 + 0.75 * gust), ep = Math.pow(e, 1.25);
    proxT -= dt; if (proxT <= 0 && trees) { prox = clamp(trees.countNear(p.x, p.z, 38) / 3.5, 0, 1); proxT = 0.6; }
    kindIn = whereIs(p);

    /* zone targets */
    const q = lakeQ(p.x, p.z), dLake = Math.hypot(p.x - LC.x, p.z - LC.z);
    const inMall = kindIn === 'mall' ? 1 : 0, inVilla = kindIn === 'villa' ? 1 : 0, inOther = kindIn && !inMall && !inVilla ? 1 : 0, out = 1 - (inMall || inVilla || inOther);
    const shore = Math.max(1 - smooth(1.05, 1.7, q), smooth(-45, -10, seaD(p.x, p.z))), street = (1 - smooth(4, 14, roadNearest(p.x, p.z))) * 0.7, park = (1 - smooth(PARK_R * 0.8, PARK_R + 25, dLake)) * (1 - shore);
    let a = { shore, woods: prox * (1 - 0.5 * shore), park: park * (1 - 0.5 * prox), street: street * (1 - shore) * (1 - 0.6 * prox) };
    let sum = a.shore + a.woods + a.park + a.street; if (sum > 1) { a.shore /= sum; a.woods /= sum; a.park /= sum; a.street /= sum; sum = 1; }
    tgt.meadow = out * (1 - sum); tgt.woods = out * a.woods; tgt.shore = out * a.shore; tgt.street = out * a.street; tgt.park = out * a.park;
    tgt.mall = inMall; tgt.indoors = inOther; tgt.villa = inVilla;
    const k = 1 - Math.exp(-dt / 1.1), kd = 1 - Math.exp(-dt / 0.45);       // doors are quicker than landscapes
    ZONES.forEach((z, i) => { w[z] += (tgt[z] - w[z]) * (i >= 5 || (!out && i < 5) ? kd : k); });
    indoor = w.mall + w.indoors + w.villa;
    audio.setIndoor(indoor);

    /* equal-power blend of a bed's per-zone levels */
    const lvl = id => { const m = MIX[id]; let pw = 0; for (let i = 0; i < ZONES.length; i++) pw += w[ZONES[i]] * m[i] * m[i]; return Math.sqrt(pw); };
    const night = 1 - smooth(-6, 3, elev), day = smooth(-5, 5, elev), calm = 1 - 0.6 * smooth(1.1, 2.1, s);
    const rain = clamp(getRain(), 0, 1), dry = 1 - 0.92 * rain;
    const chorus = day * (0.55 + 0.45 * (1 - smooth(8, 40, elev))) * calm * dry;       // fullest in the low morning / evening sun; birds shelter in the rain
    const doveAmt = smooth(2, 9, elev) * (1 - smooth(34, 55, elev)) * calm * dry;

    audio.bedGain('windLow', (0.002 + 0.035 * ep) * lvl('windLow'), 0.25);
    audio.bedGain('windBody', (0.001 + 0.028 * ep) * lvl('windBody'), 0.2); audio.bedFreq('windBody', 260 + 420 * Math.min(e, 2), 0.3);
    audio.bedGain('windGust', 0.025 * Math.pow(Math.max(0, e - 0.5), 1.4) * (0.4 + gust) * lvl('windGust'), 0.25); audio.bedFreq('windGust', 380 + 700 * gust * Math.min(1.5, e + 0.2), 0.35);
    audio.bedGain('air', (0.004 + 0.008 * (1 - Math.min(1, e / 1.2))) * lvl('air'), 0.3);
    audio.bedGain('leaves', (0.003 + 0.035 * Math.pow(e, 1.3)) * Math.max(lvl('leaves'), 0.9 * prox * (1 - indoor)), 0.3);
    audio.bedGain('grass', (0.001 + 0.012 * Math.pow(e, 1.2)) * lvl('grass'), 0.3);
    audio.bedGain('birds', 0.085 * chorus * lvl('birds'), 0.6);
    audio.bedGain('doves', 0.07 * doveAmt * lvl('doves'), 0.8);
    audio.bedGain('crickets', 0.075 * night * (1 - 0.6 * rain) * lvl('crickets'), 0.8);
    audio.bedGain('room', 0.05 * lvl('room'), 0.3);
    audio.bedGain('rain', 0.24 * Math.pow(rain, 1.15) * lvl('rain'), 0.7);
    audio.bedGain('roof', 0.11 * Math.pow(rain, 1.1) * lvl('roof'), 0.7);

    const box = (x0, x1, z0, z1) => Math.hypot(Math.max(x0 - p.x, 0, p.x - x1), Math.max(z0 - p.z, 0, p.z - z1));
    const dTown = Math.min(box(-56, 76, -206, -114), box(-282, -120, 10, 210));      // KOPALA City or Mini Town
    audio.bedGain('city', (0.006 + 0.012 * Math.min(e, 1.6)) * (1 - smooth(5, 55, dTown)) * (1 - indoor), 0.8);
    const sz = clamp(p.z, -318, 440);
    audio.place('surf', seaX(sz) + 2, SEA_Y + 0.4, sz); audio.setLevel('surf', (0.65 + 0.35 * Math.min(1, s)) * (1 - 0.8 * indoor));

    /* the gusts arrive from upwind: lean that way */
    camera.getWorldDirection(fwd); const fl = Math.hypot(fwd.x, fwd.z) || 1, fx = fwd.x / fl, fz = fwd.z / fl;
    const ux = -Math.cos(wind.angle), uz = -Math.sin(wind.angle);
    audio.bedPan('windGust', clamp((ux * -fz + uz * fx) * 0.5, -0.55, 0.55));

    /* positional sources */
    audio.listener(camera.position.x, camera.position.y, camera.position.z, fx, fz);
    const sn = streamNearest(p.x, p.z), sp = streamPointAt(sn.L), dFall = Math.hypot(falls.x - p.x, falls.z - p.z);
    audio.place('stream', sp.x, WL + 0.3, sp.z); audio.setLevel('stream', 1 - 0.55 * (1 - smooth(4, 40, dFall)));        // the cascade masks the babble next to it
    const lp = lakePoint(Math.atan2(p.z - LC.z, p.x - LC.x), 1.0);
    audio.place('lap', lp.x, WL, lp.z); audio.setLevel('lap', 0.6 + 0.4 * Math.min(1, s));
    const frog = Math.min(1, night * 0.9 + 0.1 * (1 - smooth(0, 14, Math.abs(elev))) + 0.75 * rain * (1 - day));   // frogs love rain
    audio.setLevel('frogs0', frog); audio.setLevel('frogs1', frog * 0.8);
    birdT -= dt;
    if (birdT <= 0 && trees) {                                         // perch the three birds (and the dove) in real trees near the listener
      birdT = 3;
      const near = trees.list.map(tr => ({ tr, d: Math.hypot(tr.x - p.x, tr.z - p.z) })).filter(o => o.d > 6 && o.d < 70 && o.tr.hgt > 5).sort((u, v) => u.d - v.d);
      for (let i = 0; i < 3; i++) { const o = near[i * 2]; if (o) audio.place('bird' + i, o.tr.crown.x, o.tr.crown.y + o.tr.crown.ry * 0.4, o.tr.crown.z); }
      const far = near[Math.min(near.length - 1, 7)]; if (far) audio.place('dove', far.tr.crown.x, far.tr.crown.y, far.tr.crown.z);
      nBirds = Math.min(3, Math.ceil(near.length / 2)); hasDove = !!far;
    }
    for (let i = 0; i < 3; i++) audio.setLevel('bird' + i, i < nBirds ? chorus * (1 - 0.85 * indoor) : 0);
    audio.setLevel('dove', hasDove ? doveAmt : 0);
    audio.setLevel('aquarium', 1); audio.setLevel('pool', 1 - 0.7 * w.villa);
    audio.updateEmitters(dt);
  }

  /* per frame: footsteps need the real frame step; everything else runs at 15 Hz */
  function update(dt, t, p) {
    if (lastX !== null && audio.enabled) {
      const moved = Math.hypot(p.x - lastX, p.z - lastZ);
      if (moved < 3 && p.speed > 0.5 && !(p.wade > 0.05)) {             // a teleport is not a stride; in water the splashes do the talking
        strideAcc += moved;
        const stride = p.running ? 1.3 : 0.74;
        if (strideAcc >= stride) {
          strideAcc = 0; foot = -foot;
          const surf = kindIn === 'cabin' ? 'wood' : kindIn ? 'floor' : roadNearest(p.x, p.z) < ROAD.halfW ? 'tar' : 'grass';
          audio.shot((ctx, dest, bufs, t0) => stepVoice(ctx, dest, bufs, t0, surf, p.running ? 1.2 : 0.85));
        }
      } else if (p.speed < 0.2) strideAcc = Math.min(strideAcc, 0.4);
    }
    lastX = p.x; lastZ = p.z;
    acc += dt; if (acc < 1 / 15) return;
    const step = Math.min(acc, 0.25); acc = 0;
    if (audio.enabled) tick(step, t, p);
  }
  function splash(ev) { audio.shot((ctx, dest, bufs, t0) => splashVoice(ctx, dest, bufs, t0, ev.type, ev.power * (ev.run ? 1.12 : 1), ev.depth || 0.3)); }

  /* thunder(dist, power): called when the sound arrives (the light came first) */
  function thunder(dist, power = 1) { audio.shot((ctx, dest, bufs, t0) => thunderVoice(ctx, dest, bufs, t0, dist, power * 0.55, 1 - 0.65 * indoor), 'ambience'); }

  return { update, splash, thunder, indoorAmount: () => indoor, tick, zones: () => Object.assign({ indoor: +indoor.toFixed(2), inside: kindIn }, Object.fromEntries(ZONES.map(z => [z, +w[z].toFixed(2)]))), ZONES, MIX };
}
