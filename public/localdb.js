/* ==========================================================================
   localdb.js — a tiny stand-in for Firebase Auth + Realtime Database that works with NO server, between browser tabs of the SAME browser
   (BroadcastChannel). It implements exactly the functions net.js calls, with the same names and shapes as the Firebase modular SDK, so the
   game runs ONE online code path: with a real apiKey in firebase-config.js net.js gets the real SDK, without one it gets this.

   What it is for: trying the game with two tabs on one machine (two guests see each other, chat, share the clock) before Firebase is set up,
   and the automated two-tab test (tools/mptest.mjs). What it is NOT: a security boundary. There are no rules here; the real rules are
   database.rules.json on the real server. `?owner=penguin|bunny` makes this tab sign in with an owner's email (local mode only), to try the Villa.

   Semantics kept from the real thing: listeners fire with the current value first, then on change; onChildAdded replays existing children;
   `update` accepts multi-path keys; null deletes; serverTimestamp() is resolved at write time; onDisconnect().remove() runs when the tab closes;
   limitToLast(n) on a query. Not implemented: transactions, priorities, any ordering other than child `t` / key.
   ========================================================================== */
const CH = 'chiloz-localdb-v1';
const isObj = v => v !== null && typeof v === 'object';
const clone = v => (v === undefined ? null : JSON.parse(JSON.stringify(v)));
const segs = p => String(p).split('/').filter(Boolean);
const getAt = (root, parts) => { let v = root; for (const k of parts) { if (!isObj(v) || !(k in v)) return null; v = v[k]; } return v === undefined ? null : v; };
function setAt(root, parts, value) {
  if (!parts.length) return value === null ? {} : clone(value);
  const out = isObj(root) ? root : {}; let cur = out;
  for (let i = 0; i < parts.length - 1; i++) { const k = parts[i]; if (!isObj(cur[k])) { if (value === null) return out; cur[k] = {}; } cur = cur[k]; }
  const last = parts[parts.length - 1]; if (value === null) delete cur[last]; else cur[last] = clone(value);
  prune(out); return out;
}
function prune(v) { if (!isObj(v)) return; for (const k of Object.keys(v)) { prune(v[k]); if (isObj(v[k]) && !Object.keys(v[k]).length) delete v[k]; } }
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const resolveSv = v => (isObj(v) && v['.sv'] === 'timestamp') ? Date.now() : Array.isArray(v) ? v.map(resolveSv) : isObj(v) ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, resolveSv(x)])) : v;
let pushN = 0;
const newKey = () => '-L' + Date.now().toString(36).padStart(9, '0') + (pushN++ % 1296).toString(36).padStart(2, '0') + Math.random().toString(36).slice(2, 6);

export function createLocalSdk({ ownerEmail = null, storageKey = 'chilozworld.localdb.v1' } = {}) {
  let tree = {};
  try { const saved = JSON.parse(localStorage.getItem(storageKey) || '{}'); if (isObj(saved.players)) tree.players = saved.players; if (isObj(saved.world)) tree.world = saved.world; } catch (_) {}
  const persist = () => { try { localStorage.setItem(storageKey, JSON.stringify({ players: tree.players || {}, world: tree.world || {} })); } catch (_) {} };
  const bc = typeof BroadcastChannel === 'function' ? new BroadcastChannel(CH) : null;
  const listeners = new Set(), disconnects = [];
  const me = { id: Math.random().toString(36).slice(2) };

  /* ---------- applying + notifying ---------- */
  function applyWrite(parts, value, remote) {
    const before = clone(tree); tree = setAt(tree, parts, value);
    notify(before, tree);
    if (parts[0] === 'players' || parts[0] === 'world') persist();
    if (!remote && bc) bc.postMessage({ t: 'w', from: me.id, parts, value });
  }
  function notify(before, after) { for (const l of [...listeners]) l.fire(before, after); }
  if (bc) {
    bc.onmessage = ev => {
      const m = ev.data; if (!m || m.from === me.id) return;
      if (m.t === 'w') applyWrite(m.parts, m.value, true);
      else if (m.t === 'hello') bc.postMessage({ t: 'snap', from: me.id, to: m.from, tree });
      else if (m.t === 'snap' && m.to === me.id) { const before = clone(tree); tree = mergeRemote(tree, m.tree); notify(before, tree); }
    };
    bc.postMessage({ t: 'hello', from: me.id });
  }
  function mergeRemote(mine, theirs) {                        // keep everything either side has; their data wins ties (presence is rewritten every few seconds anyway)
    const out = clone(mine) || {};
    (function m(a, b) { for (const k of Object.keys(b || {})) { if (isObj(b[k]) && isObj(a[k])) m(a[k], b[k]); else a[k] = clone(b[k]); } })(out, theirs || {});
    return out;
  }
  const runDisconnect = () => { disconnects.splice(0).forEach(d => { try { d(); } catch (_) {} }); };
  if (typeof window !== 'undefined') { window.addEventListener('pagehide', runDisconnect); window.addEventListener('beforeunload', runDisconnect); }

  /* ---------- the app / auth ---------- */
  const initializeApp = cfg => ({ cfg, local: true });
  const authState = { user: null, cbs: [] };
  const mkUser = anon => {
    let uid = null; try { uid = sessionStorage.getItem('chilozworld.localuid'); if (!uid) { uid = 'local-' + Math.random().toString(36).slice(2, 10); sessionStorage.setItem('chilozworld.localuid', uid); } } catch (_) { uid = 'local-' + Math.random().toString(36).slice(2, 10); }
    return { uid, isAnonymous: anon, email: anon ? null : ownerEmail, emailVerified: !anon, displayName: anon ? null : (ownerEmail ? ownerEmail.split('@')[0] : null) };
  };
  const getAuth = () => ({ get currentUser() { return authState.user; } });
  const onAuthStateChanged = (auth, cb) => { authState.cbs.push(cb); setTimeout(() => cb(authState.user), 0); return () => { authState.cbs = authState.cbs.filter(c => c !== cb); }; };
  const setUser = u => { authState.user = u; authState.cbs.forEach(cb => cb(u)); };
  const signInAnonymously = async () => { const u = ownerEmail ? mkUser(false) : mkUser(true); setUser(u); return { user: u }; };
  class GoogleAuthProvider {}
  const signInWithPopup = async () => { if (!ownerEmail) throw Object.assign(new Error('Google sign-in needs the real Firebase setup (see HANDOFF.md). Same-device test mode only has guests.'), { code: 'local/no-google' }); const u = mkUser(false); setUser(u); return { user: u }; };
  const signInWithRedirect = signInWithPopup, getRedirectResult = async () => null;
  const signOut = async () => { setUser(null); };

  /* ---------- the database ---------- */
  const getDatabase = () => ({ local: true });
  const mkRef = (path, db) => { const parts = segs(path); return { _parts: parts, key: parts.length ? parts[parts.length - 1] : null, path: parts.join('/'), db }; };
  const ref = (db, path = '') => mkRef(path, db);
  const child = (r, p) => mkRef(r._parts.concat(segs(p)).join('/'), r.db);
  const snap = (key, value) => ({ key, val: () => clone(value), exists: () => value !== null, child: p => snap(segs(p).pop() || null, getAt(value, segs(p))), forEach: fn => { if (isObj(value)) for (const k of Object.keys(value)) if (fn(snap(k, value[k])) === true) break; return false; } });
  const serverTimestamp = () => ({ '.sv': 'timestamp' });
  const set = async (r, value) => { applyWrite(r._parts, resolveSv(value === undefined ? null : clone(value)), false); };
  const remove = async r => set(r, null);
  const update = async (r, obj) => { for (const [k, v] of Object.entries(obj || {})) applyWrite(r._parts.concat(segs(k)), resolveSv(v === undefined ? null : clone(v)), false); };
  const push = (r, value) => { const nr = child(r, newKey()); if (value !== undefined) set(nr, value); return nr; };
  const get = async r => snap(r.key, getAt(tree, r._parts));
  const onDisconnect = r => ({ remove: async () => { disconnects.push(() => applyWrite(r._parts, null, false)); }, set: async v => { disconnects.push(() => applyWrite(r._parts, resolveSv(v), false)); }, cancel: async () => {} });

  /* queries: only what net.js uses: orderByChild('t') + limitToLast(n) */
  const orderByChild = k => ({ kind: 'order', k }), limitToLast = n => ({ kind: 'limit', n });
  const query = (r, ...cs) => ({ _parts: r._parts, key: r.key, db: r.db, _order: (cs.find(c => c.kind === 'order') || {}).k, _limit: (cs.find(c => c.kind === 'limit') || {}).n });
  const window_ = (q) => {                                    // the children a query currently shows: [key, value][] in order
    const v = getAt(tree, q._parts); if (!isObj(v)) return [];
    let e = Object.entries(v);
    e.sort((a, b) => { if (q._order) { const x = isObj(a[1]) ? a[1][q._order] : 0, y = isObj(b[1]) ? b[1][q._order] : 0; return (x - y) || (a[0] < b[0] ? -1 : 1); } return a[0] < b[0] ? -1 : 1; });
    return q._limit ? e.slice(-q._limit) : e;
  };

  function onValue(r, cb) {
    if (r.path === '.info/serverTimeOffset') { setTimeout(() => cb(snap('serverTimeOffset', 0)), 0); return () => {}; }
    if (r.path === '.info/connected') { setTimeout(() => cb(snap('connected', true)), 0); return () => {}; }
    let last = undefined, dead = false;
    const l = { fire: (b, a) => { if (dead) return; const v = getAt(a, r._parts); if (last === undefined || !same(v, last)) { last = clone(v); cb(snap(r.key, v)); } } };
    listeners.add(l); setTimeout(() => { if (!dead) l.fire(null, tree); }, 0);
    return () => { dead = true; listeners.delete(l); };
  }
  function childListener(kind, r, cb) {
    let seen = new Map(), dead = false;
    const sync = (fireNew) => {
      const cur = new Map(window_(r)); const out = [];
      for (const [k, v] of cur) { if (!seen.has(k)) { if (kind === 'added') out.push([k, v]); } else if (kind === 'changed' && !same(seen.get(k), v)) out.push([k, v]); }
      if (kind === 'removed') for (const [k, v] of seen) if (!cur.has(k)) out.push([k, v]);
      seen = new Map([...cur].map(([k, v]) => [k, clone(v)]));
      out.forEach(([k, v]) => { if (!dead) cb(snap(k, v)); });
    };
    const l = { fire: () => sync(true) };
    if (kind !== 'added') seen = new Map(window_(r).map(([k, v]) => [k, clone(v)]));
    listeners.add(l); if (kind === 'added') setTimeout(() => { if (!dead) sync(false); }, 0);
    return () => { dead = true; listeners.delete(l); };
  }
  const onChildAdded = (r, cb) => childListener('added', r, cb), onChildChanged = (r, cb) => childListener('changed', r, cb), onChildRemoved = (r, cb) => childListener('removed', r, cb);

  return { mode: 'local', initializeApp, getAuth, onAuthStateChanged, signInAnonymously, GoogleAuthProvider, signInWithPopup, signInWithRedirect, getRedirectResult, signOut,
    getDatabase, ref, child, set, update, remove, push, get, onValue, onChildAdded, onChildChanged, onChildRemoved, onDisconnect, serverTimestamp, query, orderByChild, limitToLast, _tree: () => tree };
}
