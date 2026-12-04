/* ==========================================================================
   stability.js — remembers how the last visit ended, so a phone that keeps getting its page killed (iOS WebKit "jetsam", a tab
   discarded under memory pressure) settles on graphics it can survive, and so a restart puts you back where you were.

   Pure logic: no DOM, no three.js. main.js wires it up; tools/stabilitytest.mjs runs it in Node with a fake storage.

   HOW A KILL IS RECOGNISED
     alive = true  while the page is visible,   alive = false  the moment it is hidden / unloaded in a normal way.
     At the next start:
       alive still true        -> the page died in the foreground (killed, crashed, out of memory)            => crash
       alive false, but this is a 'reload' on a touch device that was hidden a moment ago and nobody asked for the reload
                               -> the system threw the page away in the background and reloaded it           => eviction (counts too)
     Deliberate reloads (the "Reload" button after an update) call intentionalReload() first and never count.

   WHAT HAPPENS AFTER ONE
     cap = (graphics level at the last heartbeat) - 1, kept until the phone proves itself: every 4 minutes of stable play lifts the cap one
     step again (so a good phone that had one bad moment recovers fully; a weak one stays where it is safe). lowMemory() is true while a
     cap is active: main.js then skips anti-aliasing (its multisampled buffers are the biggest single allocation) and the quality
     governor never climbs above the cap.

   SESSION SNAPSHOT
     saveSession({...}) / loadSession(maxAgeMs): where the player stood, the camera, the hour. A restart restores it, so a page that was
     thrown away looks like nothing happened. Stored apart from the heartbeat so a bad snapshot can never block a start.
   ========================================================================== */
const KEY = 'cw.stab.v1', SESSION_KEY = 'cw.session.v1';
export const STABLE_AFTER_S = 240;                // foreground seconds without a kill before the cap is lifted one step
export const POTATO = -1, TOP = 8;               // the quality ladder (quality.js)
const MAX_AGE_MS = 12 * 3600e3;

const blank = () => ({ v: 1, alive: false, beat: 0, hiddenAt: 0, level: null, cap: null, crashes: 0, evictions: 0, last: 0, intentional: 0 });
const num = (n, d = null) => (Number.isFinite(Number(n)) && n !== null && n !== '' ? Number(n) : d);

export function createStability({ storage = null, now = () => Date.now(), touch = false, navType = 'navigate' } = {}) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  let S = blank(), fg = 0, lifted = false, crashedNow = false, evictedNow = false, started = false;

  const read = () => {
    try {
      const j = JSON.parse((store && store.getItem(KEY)) || 'null');
      if (!j || j.v !== 1) return blank();
      const o = blank();
      o.alive = !!j.alive; o.beat = num(j.beat, 0); o.hiddenAt = num(j.hiddenAt, 0); o.last = num(j.last, 0); o.intentional = j.intentional ? 1 : 0;
      o.level = j.level === null ? null : Math.max(POTATO, Math.min(TOP, Math.floor(num(j.level, TOP))));
      o.cap = j.cap === null || j.cap === undefined ? null : Math.max(POTATO, Math.min(TOP, Math.floor(num(j.cap, TOP))));
      o.crashes = Math.max(0, Math.min(99, Math.floor(num(j.crashes, 0)))); o.evictions = Math.max(0, Math.min(99, Math.floor(num(j.evictions, 0))));
      return o;
    } catch (_) { return blank(); }
  };
  const write = () => { try { store && store.setItem(KEY, JSON.stringify(S)); } catch (_) { /* private mode: it still works for this visit */ } };
  const lower = (to) => { const c = Math.max(POTATO, Math.min(TOP, to)); S.cap = S.cap === null ? c : Math.min(S.cap, c); };

  /* call once, as early as possible (before the renderer exists) */
  function begin() {
    if (started) return describe();
    started = true; S = read();
    const t = now(), fresh = S.beat && t - S.beat < MAX_AGE_MS;
    const wasIntentional = S.intentional === 1;
    if (S.alive && fresh && !wasIntentional) {                                     // died in the foreground
      crashedNow = true; S.crashes++; S.last = t; lower((S.level === null ? 4 : S.level) - 1);
    } else if (!S.alive && touch && navType === 'reload' && !wasIntentional && S.hiddenAt && t - S.hiddenAt < 6 * 3600e3) {
      evictedNow = true; S.evictions++; S.last = t; lower((S.level === null ? 4 : S.level) - 1);   // thrown away in the background, reloaded when you came back
    }
    S.intentional = 0; S.alive = true; S.beat = t; S.hiddenAt = 0; write();
    return describe();
  }

  /* every few seconds while visible; `level` = the quality ladder level that is running now */
  function beat(level, dt = 0) {
    if (!started) return;
    if (Number.isFinite(level)) S.level = Math.max(POTATO, Math.min(TOP, Math.floor(level)));
    S.beat = now(); S.alive = true;
    {
      fg += dt;
      if (S.cap !== null && fg >= STABLE_AFTER_S) {                                // this phone has been fine for a while: give a step back
        fg = 0; S.cap += 1; if (S.cap >= TOP) { S.cap = null; S.crashes = 0; S.evictions = 0; } lifted = true;
      }
    }
    write();
  }
  /* the graphics context was taken away while the page was visible (iOS does this under memory or GPU pressure): same evidence as a kill, one step lower */
  function noteLoss(level) {
    if (!started) return describe();
    const l = Number.isFinite(level) ? level : (S.level === null ? 4 : S.level);
    S.evictions++; S.last = now(); lower(l - 1); fg = 0; write(); return describe();
  }
  const hidden = () => { if (!started) return; S.alive = false; S.hiddenAt = now(); write(); };
  const visible = () => { if (!started) return; S.alive = true; S.beat = now(); S.hiddenAt = 0; write(); };
  const intentionalReload = () => { S.alive = false; S.intentional = 1; write(); };

  function describe() {
    return { crashedNow, evictedNow, crashes: S.crashes, evictions: S.evictions, cap: S.cap, level: S.level, lowMemory: S.cap !== null, liftedThisVisit: lifted, last: S.last };
  }
  return {
    begin, beat, noteLoss, hidden, visible, intentionalReload, describe,
    get cap() { return S.cap; }, get lowMemory() { return S.cap !== null; }, get crashedNow() { return crashedNow || evictedNow; },
    reset() { S = Object.assign(blank(), { alive: true, beat: now() }); fg = 0; lifted = false; crashedNow = evictedNow = false; write(); }
  };
}

/* ---------- where you were ---------- */
const clampN = (n, lo, hi, d) => { n = Number(n); return Number.isFinite(n) ? Math.max(lo, Math.min(hi, n)) : d; };
export function saveSession(snap, storage = null, now = () => Date.now()) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  try { store && store.setItem(SESSION_KEY, JSON.stringify(Object.assign({ v: 1, t: now() }, snap))); } catch (_) { /* optional */ }
}
/* returns a cleaned snapshot, or null when there is none, it is too old, or it holds nonsense (never trust stored data) */
export function loadSession(maxAgeMs = MAX_AGE_MS, storage = null, now = () => Date.now()) {
  const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
  try {
    const j = JSON.parse((store && store.getItem(SESSION_KEY)) || 'null');
    if (!j || j.v !== 1 || !Number.isFinite(j.t) || now() - j.t > maxAgeMs || now() - j.t < 0) return null;
    const x = Number(j.x), z = Number(j.z);
    if (!Number.isFinite(x) || !Number.isFinite(z) || Math.abs(x) > 499 || Math.abs(z) > 499) return null;
    return {
      t: j.t, x, z, yaw: clampN(j.yaw, -1e3, 1e3, 0), pitch: clampN(j.pitch, -1.4, 1.4, 0), hour: clampN(j.hour, 0, 24, null),
      char: typeof j.char === 'string' ? j.char.slice(0, 40) : null, cam: ['follow', 'eye', 'side'].includes(j.cam) ? j.cam : null,
      run: !!j.run, uid: typeof j.uid === 'string' ? j.uid.slice(0, 80) : 'guest'
    };
  } catch (_) { return null; }
}
export function clearSession(storage = null) { const store = storage || (typeof localStorage !== 'undefined' ? localStorage : null); try { store && store.removeItem(SESSION_KEY); } catch (_) { /* optional */ } }
