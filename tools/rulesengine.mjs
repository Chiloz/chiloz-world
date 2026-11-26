/* ==========================================================================
   rulesengine.mjs — a small, offline interpreter for Realtime Database security rules (the subset database.rules.json uses).

   WHY IT EXISTS: the real Firebase emulator needs a JAR from storage.googleapis.com, which the sandbox I built Phase 4 in cannot reach. This engine lets
   the same test table (rules.cases.mjs) run anywhere with plain Node. tools/rules.emulator.test.mjs runs the SAME table against the real emulator:
   run both on your machine. If they ever disagree, the real emulator wins.

   What it implements (see Firebase docs "Understanding Realtime Database Security Rules"):
     .read / .write  cascade DOWN: the first location from the root that grants access grants everything below it
     .validate       does NOT cascade; evaluated on every location in the NEW data that is part of the write, and on every ancestor of the write
                     (only where newData exists); a missing .validate passes; `$other: {".validate": false}` rejects unknown children
     variables       auth, now, root, data, newData, and every $wildcard on the path
     snapshots       val, child, parent, exists, hasChild, hasChildren, isString, isNumber, isBoolean, numChildren
     strings         length, contains, beginsWith, endsWith, replace, toLowerCase, toUpperCase, matches(/re/)
   An error anywhere in an expression (a missing auth property, parent() of the root...) = that expression fails (denied), like the real server.
   Unlike the real server, a missing property of `auth.token` throws here (strict) instead of reading as null: if the strict engine passes, the null
   behaviour passes too (the rules only ever compare token fields with ===).
   ========================================================================== */

/* the rules language adds these methods to strings */
const SP = String.prototype;
const def = (n, f) => { if (!SP[n]) Object.defineProperty(SP, n, { value: f, enumerable: false }); };
def('matches', function (re) { return re.test(String(this)); });
def('beginsWith', function (s) { return String(this).startsWith(s); });
def('endsWith', function (s) { return String(this).endsWith(s); });
def('contains', function (s) { return String(this).includes(s); });

const isObj = v => v !== null && typeof v === 'object' && !Array.isArray(v);
const SENTINEL = Symbol('has-children');

/* strict object: reading a missing key throws (so a typo in a rule, or a missing token field, denies instead of passing silently) */
function strict(o) {
  if (!isObj(o)) return o;
  return new Proxy(o, { get(t, k) { if (typeof k === 'symbol' || k in t) return strict(t[k]); throw new Error('no property ' + String(k)); } });
}

class Snap {
  constructor(root, path) { this.root = root; this.path = path; }
  get _v() { let v = this.root; for (const k of this.path) { if (!isObj(v) || !(k in v)) return null; v = v[k]; } return v === undefined ? null : v; }
  val() { const v = this._v; return isObj(v) ? SENTINEL : v; }
  exists() { return this._v !== null; }
  child(p) { return new Snap(this.root, this.path.concat(String(p).split('/').filter(Boolean))); }
  parent() { if (!this.path.length) throw new Error('parent() of root'); return new Snap(this.root, this.path.slice(0, -1)); }
  hasChild(p) { return this.child(p).exists(); }
  hasChildren(list) { const v = this._v; if (!isObj(v)) return false; return list ? list.every(k => this.child(k).exists()) : Object.keys(v).length > 0; }
  numChildren() { const v = this._v; return isObj(v) ? Object.keys(v).length : 0; }
  isString() { return typeof this._v === 'string'; }
  isNumber() { return typeof this._v === 'number'; }
  isBoolean() { return typeof this._v === 'boolean'; }
}

/* ---- tree helpers ---- */
const clone = v => (v === undefined ? null : JSON.parse(JSON.stringify(v)));
function setAt(root, path, value) {                              // returns a NEW root with `value` at `path` (null deletes and prunes empty parents)
  const out = clone(root) || {};
  if (!path.length) return isObj(value) ? clone(value) : value;
  let cur = out; const stack = [];
  for (let i = 0; i < path.length - 1; i++) { const k = path[i]; if (!isObj(cur[k])) { if (value === null) return pruned(out); cur[k] = {}; } stack.push([cur, k]); cur = cur[k]; }
  const last = path[path.length - 1];
  if (value === null) delete cur[last]; else cur[last] = clone(value);
  return pruned(out);
}
function pruned(v) { if (!isObj(v)) return v; for (const k of Object.keys(v)) { v[k] = pruned(v[k]); if (isObj(v[k]) && !Object.keys(v[k]).length) delete v[k]; } return v; }
const getAt = (root, path) => { let v = root; for (const k of path) { if (!isObj(v) || !(k in v)) return null; v = v[k]; } return v === undefined ? null : v; };

/* rules node for the next path segment: a literal key wins, else the single $wildcard key */
function step(node, seg, vars) {
  if (!isObj(node)) return null;
  if (seg in node && !seg.startsWith('.') && isObj(node[seg])) return node[seg];
  const w = Object.keys(node).find(k => k.startsWith('$') && isObj(node[k]));
  if (w) { vars[w] = seg; return node[w]; }
  return null;
}

export function createEngine(rulesJson) {
  const R = rulesJson.rules || rulesJson;

  function evalExpr(expr, ctx) {
    if (expr === true || expr === false) return expr;
    if (typeof expr !== 'string') return false;
    try {
      const names = Object.keys(ctx.vars);
      const f = new Function('auth', 'now', 'root', 'data', 'newData', ...names, '"use strict"; return (' + expr + ');');
      const r = f(ctx.auth, ctx.now, ctx.rootSnap, ctx.dataSnap, ctx.newSnap, ...names.map(n => ctx.vars[n]));
      return r === true;
    } catch (_) { return false; }
  }

  /* walk the rules along `path`, returning, for every prefix, the rule node + the wildcard variables so far */
  function chain(path) {
    const out = []; let node = R; const vars = {};
    out.push({ node, vars: Object.assign({}, vars), path: [] });
    for (let i = 0; i < path.length; i++) {
      node = step(node, path[i], vars);
      out.push({ node, vars: Object.assign({}, vars), path: path.slice(0, i + 1) });
      if (!node) { for (let j = i + 1; j < path.length; j++) out.push({ node: null, vars: Object.assign({}, vars), path: path.slice(0, j + 1) }); break; }
    }
    return out;
  }

  function ctxFor(db, newDb, auth, now, link) {
    return { auth: auth ? strict({ uid: auth.uid, token: Object.assign({}, auth.token) }) : null, now,
      rootSnap: new Snap(db, []), dataSnap: new Snap(db, link.path), newSnap: new Snap(newDb, link.path), vars: link.vars };
  }

  function canRead(db, path, auth, now) {
    for (const link of chain(path)) {
      if (link.node && link.node['.read'] !== undefined) {
        const ctx = ctxFor(db, db, auth, now, link);
        ctx.newSnap = ctx.dataSnap;
        if (evalExpr(link.node['.read'], ctx)) return true;
      }
    }
    return false;
  }

  /* write `value` at `path` (null deletes). Returns { ok, reason, db } */
  function write(db, path, value, auth, now) {
    const newDb = setAt(db, path, value);
    const links = chain(path);
    let granted = false;
    for (const link of links) {
      if (link.node && link.node['.write'] !== undefined && evalExpr(link.node['.write'], ctxFor(db, newDb, auth, now, link))) { granted = true; break; }
    }
    if (!granted) return { ok: false, reason: 'write denied', db };
    /* .validate on the ancestors, the written location, and every node beneath it in the new data */
    const targets = [];
    for (let i = 0; i <= path.length; i++) targets.push(path.slice(0, i));
    (function walk(v, p) { if (isObj(v)) for (const k of Object.keys(v)) { const q = p.concat(k); targets.push(q); walk(v[k], q); } })(getAt(newDb, path), path);
    for (const q of targets) {
      if (getAt(newDb, q) === null) continue;                     // validate only runs on data that exists after the write
      const lk = chain(q).pop();
      if (!lk.node) continue;                                      // no rule at all: nothing to validate
      if (lk.node['.validate'] !== undefined && !evalExpr(lk.node['.validate'], ctxFor(db, newDb, auth, now, lk))) return { ok: false, reason: 'validate failed at /' + q.join('/'), db };
    }
    return { ok: true, db: newDb };
  }

  return { canRead, write };
}

export { setAt, getAt, clone };
