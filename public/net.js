/* ==========================================================================
   net.js — everything the game says to the network, in one place (PLAN.md section 6).

     const net = createNet({ sdk });          sdk comes from netsdk.js (real Firebase, or localdb.js for same-device tabs)
     await net.init()                         -> the signed-in user or null; keeps listening afterwards (net.onUser)
     net.signIn('google' | 'guest'), net.signOut()
     net.user          { uid, name, email, verified, anon, owner: 'penguin' | 'bunny' | null }
     net.profiles      Map uid -> { name, char, house, lastX, lastZ }       (everybody's, live)      net.saveProfile(p), net.savePosition(x, z)
     net.publish(s)    my position, metres + radians: { x, z, y, yaw, a }  (a: 0 idle, 1 walk, 2 run, 3 wave)
     net.onPresence(cb)   cb(uid, state | null)  other players; null = left
     net.sendChat(text) / net.onChat(cb)      cb({ id, uid, name, text, t })
     net.onWorld(cb) / net.setWorld(w)        the shared clock at /world (only an owner can write it)
     net.serverNow()   milliseconds on the SERVER's clock (Date.now() + .info/serverTimeOffset)

   Data layout and units are fixed by database.rules.json: presence in decimetres, yaw in 1/100 rad (the rules bound them), chat zone 'town'.
   Every network call is wrapped: a failure goes to net.errors and the game carries on (it never throws into the render loop).
   ========================================================================== */
import { FIREBASE_CONFIG, OWNERS } from './firebase-config.js';

const CHAT_ZONE = 'town', CHAT_KEEP_MS = 90000, CHAT_COOLDOWN_MS = 1200;
const clampN = (v, a, b) => Math.min(b, Math.max(a, v));
const wrapPi = a => { a = (a + Math.PI) % (Math.PI * 2); if (a < 0) a += Math.PI * 2; return a - Math.PI; };

export function ownerOf(email, verified) {
  if (!email || !verified) return null;
  const e = String(email).toLowerCase();
  return e === OWNERS.penguin ? 'penguin' : e === OWNERS.bunny ? 'bunny' : null;
}

/* a short, human sentence for the errors people actually hit */
export function describeError(e) {
  const code = (e && (e.code || e.message)) || String(e);
  if (/operation-not-allowed/.test(code)) return 'That sign-in method is switched off in the Firebase console (Authentication > Sign-in method).';
  if (/popup-closed-by-user|cancelled-popup/.test(code)) return 'The sign-in window was closed before it finished.';
  if (/popup-blocked/.test(code)) return 'The browser blocked the sign-in window. Allow pop-ups for this site and try again.';
  if (/unauthorized-domain/.test(code)) return 'This web address is not allowed to sign in yet (Firebase console > Authentication > Settings > Authorized domains).';
  if (/network-request-failed/.test(code)) return 'No connection to Google right now.';
  if (/PERMISSION_DENIED|permission_denied/i.test(code)) return 'The database refused that (its rules said no).';
  if (/local\/no-google/.test(code)) return 'Google sign-in is not set up yet: this is same-device test mode.';
  return String(e && e.message || e || 'Something went wrong.');
}

export function createNet({ sdk, cfg = FIREBASE_CONFIG }) {
  const net = { mode: sdk.mode, error: sdk.error || null, user: null, connected: false, errors: [], profiles: new Map(), world: null, hasProfile: false, offsetMs: 0, chatReady: false };
  const note = (where, e) => { const s = where + ': ' + describeError(e); net.errors.push({ t: Date.now(), msg: s }); if (net.errors.length > 20) net.errors.shift(); console.warn('[net] ' + s, e); };
  net.serverNow = () => Date.now() + net.offsetMs;
  if (sdk.mode === 'failed') {                                         // the CDN was unreachable: expose the same surface, do nothing
    const nop = () => () => {}; Object.assign(net, { init: async () => null, signIn: async () => { throw new Error(sdk.error); }, signOut: async () => {}, onUser: nop, onProfiles: nop, onPresence: nop, onChat: nop, onWorld: nop,
      saveProfile: async () => {}, heartbeat: () => {}, onRooms: () => () => {}, bookRoom: async () => {}, leaveRoom: async () => {}, getIdToken: async () => null, loadNpcMemory: async () => null, saveNpcMemory: async () => false, savePosition: () => {}, publish: () => {}, startPresence: () => {}, stopPresence: () => {}, sendChat: async () => false, setWorld: async () => {} }); return net;
  }

  let app, auth, db; const S = sdk;
  const R = p => S.ref(db, p);
  const userCbs = new Set(), profileCbs = new Set(), worldCbs = new Set(), presenceCbs = new Set(), chatCbs = new Set();
  let offs = [], presenceOffs = [], chatOffs = [], lastPresence = null, presenceOn = false, sentChat = 0, lastSave = 0;
  const myRefs = [];                                                  // chat messages I wrote this session (removed after CHAT_KEEP_MS)

  function userFrom(u) {
    if (!u) return null;
    const first = (u.displayName || '').trim().split(/\s+/)[0] || '';
    return { uid: u.uid, name: first.slice(0, 20), email: u.email || null, verified: !!u.emailVerified, anon: !!u.isAnonymous, owner: ownerOf(u.email, u.emailVerified) };
  }

  /* ---------------- listeners that live as long as someone is signed in ---------------- */
  function startListeners() {
    stopListeners();
    try {
      offs.push(S.onValue(R('.info/serverTimeOffset'), s => { const v = s.val(); net.offsetMs = typeof v === 'number' ? v : 0; }));
      offs.push(S.onValue(R('.info/connected'), s => {
        const was = net.connected; net.connected = s.val() === true; userCbs.forEach(cb => cb(net.user));
        if (net.connected && !was && presenceOn) armPresence();     // after a reconnect the server forgot my onDisconnect: set it again
      }));
      offs.push(S.onValue(R('players'), s => {
        const v = s.val() || {}; net.profiles = new Map(Object.entries(v));
        net.hasProfile = !!(net.user && v[net.user.uid]); profileCbs.forEach(cb => cb(net.profiles));
      }, e => note('profiles', e)));
      offs.push(S.onValue(R('world'), s => { net.world = s.val() || null; worldCbs.forEach(cb => cb(net.world)); }, e => note('world', e)));
    } catch (e) { note('listeners', e); }
    listenPresence();
  }
  function stopListeners() { offs.forEach(f => { try { f(); } catch (_) {} }); offs = []; stopPresence(); stopChat(); net.connected = false; net.profiles = new Map(); net.hasProfile = false; }

  /* ---------------- sign in ---------------- */
  net.init = async function () {
    try {
      app = S.initializeApp(cfg); auth = S.getAuth(app); db = S.getDatabase(app);
      try { await S.getRedirectResult(auth); } catch (e) { note('redirect', e); }
    } catch (e) { note('init', e); net.mode = 'failed'; net.error = describeError(e); return null; }
    return new Promise(resolve => {
      let first = true;
      S.onAuthStateChanged(auth, u => {
        net.user = userFrom(u);
        if (u) startListeners(); else stopListeners();
        userCbs.forEach(cb => cb(net.user));
        if (first) { first = false; resolve(net.user); }
      }, e => { note('auth', e); if (first) { first = false; resolve(null); } });
    });
  };
  net.signIn = async function (kind) {
    if (kind === 'guest') { await S.signInAnonymously(auth); return; }
    const provider = new S.GoogleAuthProvider();
    try { await S.signInWithPopup(auth, provider); }
    catch (e) {
      if (/popup-blocked|operation-not-supported|cancelled-popup/.test(e && e.code || '') && S.signInWithRedirect) { await S.signInWithRedirect(auth, provider); return; }
      throw e;
    }
  };
  net.signOut = async function () { try { await removePresence(); await S.signOut(auth); } catch (e) { note('signOut', e); } };
  net.onUser = cb => { userCbs.add(cb); return () => userCbs.delete(cb); };
  net.onProfiles = cb => { profileCbs.add(cb); return () => profileCbs.delete(cb); };
  net.onWorld = cb => { worldCbs.add(cb); return () => worldCbs.delete(cb); };

  /* ---------------- profile ---------------- */
  net.saveProfile = async function (p) {
    if (!net.user) throw new Error('not signed in');
    const v = { name: String(p.name || 'Friend').trim().slice(0, 20) || 'Friend', char: p.char, house: p.house, lastX: clampN(+p.lastX || 0, -500, 500), lastZ: clampN(+p.lastZ || 0, -500, 500), updatedAt: S.serverTimestamp() };
    await S.set(R('players/' + net.user.uid), v); net.hasProfile = true;
  };
  net.loadProfile = async function () { if (!net.user) return null; const s = await S.get(R('players/' + net.user.uid)); return s.exists() ? s.val() : null; };
  /* remember where I stood (every 20 s at most; the rules need the profile to exist) */
  net.savePosition = function (x, z, force) {
    if (!net.user || !net.hasProfile || net.connected === false) return;
    const now = Date.now(); if (!force && now - lastSave < 20000) return; lastSave = now;
    S.update(R('players/' + net.user.uid), { lastX: Math.round(clampN(x, -500, 500) * 10) / 10, lastZ: Math.round(clampN(z, -500, 500) * 10) / 10, updatedAt: S.serverTimestamp() }).catch(e => note('savePosition', e));
  };

  /* ---------------- presence ---------------- */
  function armPresence() {
    if (!net.user) return;
    const r = R('presence/' + net.user.uid);
    try { S.onDisconnect(r).remove().catch(e => note('onDisconnect', e)); } catch (e) { note('onDisconnect', e); }
    if (lastPresence) S.set(r, Object.assign({}, lastPresence, { t: S.serverTimestamp() })).catch(e => note('presence', e));
  }
  net.startPresence = function () { presenceOn = true; armPresence(); };
  async function removePresence() { if (net.user && db) { try { await S.remove(R('presence/' + net.user.uid)); } catch (_) {} } }
  function stopPresence() { presenceOn = false; lastPresence = null; presenceOffs.forEach(f => { try { f(); } catch (_) {} }); presenceOffs = []; }
  net.stopPresence = async function () { await removePresence(); stopPresence(); };
  net.publish = function (s) {
    if (!net.user || !presenceOn) return;
    const v = { x: Math.round(clampN(s.x, -499, 499) * 10), z: Math.round(clampN(s.z, -499, 499) * 10), y: Math.round(clampN(s.y, -9, 159) * 10), yaw: Math.round(clampN(wrapPi(s.yaw), -3.2, 3.2) * 100), a: clampN(s.a | 0, 0, 31), t: null };
    lastPresence = v;
    S.set(R('presence/' + net.user.uid), Object.assign({}, v, { t: S.serverTimestamp() })).catch(e => {
      note('presence', e);
      /* database still on the old rules (actions 0..7 only): keep my position visible, drop the pose */
      if (v.a > 3) S.set(R('presence/' + net.user.uid), Object.assign({}, v, { a: 0, t: S.serverTimestamp() })).catch(() => {});
    });
  };
  /* a hidden tab stops drawing frames, so it stops publishing: say "still here" every 10 s */
  net.heartbeat = function () { if (net.user && presenceOn && lastPresence) S.set(R('presence/' + net.user.uid), Object.assign({}, lastPresence, { t: S.serverTimestamp() })).catch(e => note('heartbeat', e)); };

  /* ---------------- hotel rooms (rules: /rooms/$room = { uid, name, t }) ---------------- */
  net.onRooms = function (cb) { try { return S.onValue(R('rooms'), s => cb(s.val() || {}), e => note('rooms', e)); } catch (e) { note('rooms', e); return () => {}; } };
  net.bookRoom = async function (id, name) { if (!net.user) throw new Error('not signed in'); await S.set(R('rooms/' + id), { uid: net.user.uid, name: String(name || 'Friend').trim().slice(0, 20) || 'Friend', t: S.serverTimestamp() }); };
  net.leaveRoom = async function (id) { if (!net.user) throw new Error('not signed in'); await S.remove(R('rooms/' + id)); };
  /* the listeners need a signed-in user and a database, so they are (re)started from startListeners() as well as from onPresence() */
  function listenPresence() {
    if (presenceOffs.length || !net.user || !db || !presenceCbs.size) return;
    const toState = v => v && typeof v === 'object' ? { x: v.x / 10, z: v.z / 10, y: v.y / 10, yaw: v.yaw / 100, a: v.a | 0, t: v.t || 0 } : null;
    const fire = (s, gone) => { if (!net.user || s.key === net.user.uid) return; const st = gone ? null : toState(s.val()); presenceCbs.forEach(f => f(s.key, st)); };
    const err = e => note('presence listen', e);
    try {
      const base = R('presence');
      presenceOffs.push(S.onChildAdded(base, s => fire(s, false), err), S.onChildChanged(base, s => fire(s, false), err), S.onChildRemoved(base, s => fire(s, true), err));
    } catch (e) { note('presence listen', e); }
  }
  net.onPresence = function (cb) {
    presenceCbs.add(cb); listenPresence();
    return () => { presenceCbs.delete(cb); if (!presenceCbs.size) { presenceOffs.forEach(f => { try { f(); } catch (_) {} }); presenceOffs = []; } };
  };

  /* ---------------- chat ---------------- */
  function startChat() {
    if (chatOffs.length || !net.user) return;
    try {
      const q = S.query(R('chat/' + CHAT_ZONE), S.orderByChild('t'), S.limitToLast(30));
      chatOffs.push(S.onChildAdded(q, s => {
        const m = s.val(); if (!m || typeof m.text !== 'string') return;
        const age = net.serverNow() - (m.t || 0);
        if (net.user && m.uid === net.user.uid && age > CHAT_KEEP_MS + 30000) { S.remove(S.ref(db, 'chat/' + CHAT_ZONE + '/' + s.key)).catch(() => {}); return; }   // tidy up my own old messages from earlier visits
        if (age > 60000) return;                                         // history from before I arrived: not shown
        chatCbs.forEach(cb => cb({ id: s.key, uid: m.uid, name: m.name, text: m.text, t: m.t }));
      }, e => note('chat listen', e)));
      net.chatReady = true;
    } catch (e) { note('chat listen', e); }
  }
  function stopChat() { chatOffs.forEach(f => { try { f(); } catch (_) {} }); chatOffs = []; net.chatReady = false; myRefs.splice(0).forEach(r => { try { S.remove(r); } catch (_) {} }); }
  net.onChat = function (cb) { chatCbs.add(cb); startChat(); return () => chatCbs.delete(cb); };
  net.sendChat = async function (text, name) {
    if (!net.user) return false;
    const clean = String(text || '').replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 120);
    if (!clean) return false;
    const now = Date.now(); if (now - sentChat < CHAT_COOLDOWN_MS) return false; sentChat = now;
    try {
      const r = S.push(R('chat/' + CHAT_ZONE));
      await S.set(r, { uid: net.user.uid, name: String(name || net.user.name || 'Friend').slice(0, 20) || 'Friend', text: clean, t: S.serverTimestamp() });
      myRefs.push(r); setTimeout(() => { const i = myRefs.indexOf(r); if (i >= 0) myRefs.splice(i, 1); S.remove(r).catch(() => {}); }, CHAT_KEEP_MS);
      return true;
    } catch (e) { note('chat', e); return false; }
  };

  /* ---------------- Phase 5: what the residents remember about me (rules: /npcMemory/$uid/$npc = { turns: [<= 8 strings], t }) ---------------- */
  net.getIdToken = async function () { try { const u = auth && auth.currentUser; return u && typeof u.getIdToken === 'function' ? await u.getIdToken() : null; } catch (e) { note('token', e); return null; } };
  net.loadNpcMemory = async function (npcId) {
    if (!net.user || !db) return null;
    try { const s = await S.get(R('npcMemory/' + net.user.uid + '/' + npcId)); const v = s.exists() ? s.val() : null; const t = v && v.turns; return Array.isArray(t) ? t.filter(x => typeof x === 'string').slice(-8) : (t && typeof t === 'object' ? Object.values(t).filter(x => typeof x === 'string').slice(-8) : null); }
    catch (e) { note('npcMemory load', e); return null; }
  };
  net.saveNpcMemory = async function (npcId, turns) {
    if (!net.user || !db) return false;
    const clean = (turns || []).slice(-8).map(x => String(x).replace(/[\u0000-\u001f\u007f]/g, ' ').slice(0, 300));
    try { await S.set(R('npcMemory/' + net.user.uid + '/' + npcId), clean.length ? { turns: clean, t: S.serverTimestamp() } : null); return true; }
    catch (e) { note('npcMemory save', e); return false; }
  };

  /* ---------------- shared clock ---------------- */
  net.setWorld = async function (w) {
    if (!net.user || !net.user.owner) throw new Error('Only the two owner accounts can change the shared clock.');
    await S.set(R('world'), { dayMinutes: w.dayMinutes, anchorMs: net.serverNow(), anchorHour: w.anchorHour, anchorDay: w.anchorDay });
  };

  return net;
}
