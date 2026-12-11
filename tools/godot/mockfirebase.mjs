/* tools/godot/mockfirebase.mjs — a small local stand-in for the Firebase REST APIs the Godot app uses (G5), so the online code
   can be tested without touching the real chiloz-world project:
     POST /v1/accounts:signUp      anonymous guest            POST /v1/token           refresh token -> ID token
     POST /v1/accounts:lookup      who am I                   GET|PUT|PATCH|POST|DELETE /<path>.json?auth=<idToken>
     GET  /<path>.json with Accept: text/event-stream        live put / patch events (the Realtime Database streaming protocol)
   A few database.rules.json checks are enforced (only your own players/presence/chat, the presence shape, the owners' Villa plot).
   Test helpers: GET /__db (the whole database), POST /__as/<uid>/<path> (write as another player: the "second account").

     node tools/godot/mockfirebase.mjs 9199
     godot --path godot -- --netbase=http://127.0.0.1:9199 --g5test
   Seeded accounts (sign in with code CW1.<refresh>): rt-josaphat (owner Penguin, verified), rt-second (Josaphat's second Google account). */
import http from 'node:http';

const PORT = Number(process.argv[2] || 9199);
const OWNERS = ['josaphatkychiloz@gmail.com', 'spikesam019@gmail.com'];
const users = new Map([
  ['rt-josaphat', { uid: 'uidJosaphat', email: 'josaphatkychiloz@gmail.com', verified: true, name: 'Josaphat Chilokoto' }],
  ['rt-second', { uid: 'uidSecond', email: 'josaphat.second@gmail.com', verified: true, name: 'Josaphat Two' }]
]);
const tokens = new Map();                                   // idToken -> user
let db = {}, n = 0;
const streams = new Set();                                  // { path, res }

const now = () => Date.now();
const json = (res, code, o) => { const b = JSON.stringify(o); res.writeHead(code, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(b), Connection: 'keep-alive' }); res.end(b); };
const parts = p => p.split('/').filter(Boolean);
const get = p => parts(p).reduce((o, k) => (o && typeof o === 'object' ? o[k] : undefined), db);
const sv = v => (v && typeof v === 'object' ? (v['.sv'] === 'timestamp' ? now() : Object.fromEntries(Object.entries(v).map(([k, x]) => [k, sv(x)]))) : v);
function set(p, v) {
  const ks = parts(p); if (!ks.length) { db = v ?? {}; return; }
  let o = db; for (const k of ks.slice(0, -1)) { if (!o[k] || typeof o[k] !== 'object') o[k] = {}; o = o[k]; }
  if (v === null || v === undefined) delete o[ks.at(-1)]; else o[ks.at(-1)] = v;
}
function idToken(u) { const t = 'id-' + u.uid + '-' + (++n); tokens.set(t, u); return t; }
const pushId = () => (now().toString(36) + (++n).toString(36)).padStart(16, '-');

function notify(path) {                                     // tell every listener whose subtree changed
  for (const s of streams) {
    const sp = '/' + parts(s.path).join('/'), wp = '/' + parts(path).join('/');
    if (wp === sp || wp.startsWith(sp === '/' ? '/' : sp + '/')) s.res.write('event: put\ndata: ' + JSON.stringify({ path: wp.slice(sp === '/' ? 0 : sp.length) || '/', data: get(wp) ?? null }) + '\n\n');
    else if (sp.startsWith(wp + '/')) s.res.write('event: put\ndata: ' + JSON.stringify({ path: '/', data: get(sp) ?? null }) + '\n\n');
  }
}

function allowed(u, method, path, v) {                     // the parts of database.rules.json the app touches
  const [top, id] = parts(path);
  if (method === 'GET') return !!u;
  if (!u) return false;
  if (top === 'players' || top === 'presence') {
    if (id !== u.uid) return false;
    if (top === 'presence' && v) {
      const keys = Object.keys(v).sort().join(',');
      if (method === 'PUT' && keys !== 'a,t,x,y,yaw,z') return false;
      const owner = u.verified && OWNERS.includes(u.email);
      if (!owner && v.x >= 1600 && v.x <= 2140 && v.z >= 3210 && v.z <= 3550) return false;
    }
    if (top === 'players' && v && method === 'PUT') {
      if (!['name', 'char', 'house', 'updatedAt'].every(k => k in v)) return false;
      if (v.char === 'main_penguin' && !(u.verified && u.email === OWNERS[0])) return false;
      if (v.char === 'main_bunny' && !(u.verified && u.email === OWNERS[1])) return false;
    }
    return true;
  }
  if (top === 'chat') return method === 'DELETE' || (v && v.uid === u.uid);
  if (top === 'world') return u.verified && OWNERS.includes(u.email);
  return false;
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  let body = ''; req.on('data', c => { body += c; });
  req.on('end', () => { try { handle(); } catch (e) { json(res, 400, { error: String(e.message || e) }); } });
  function handle() {
    const p = url.pathname;
    if (p === '/v1/accounts:signUp') { const u = { uid: 'anon' + (++n), email: '', verified: false, name: '' }; const rt = 'rt-anon-' + n; users.set(rt, u); return json(res, 200, { idToken: idToken(u), refreshToken: rt, localId: u.uid, expiresIn: '3600' }); }
    if (p === '/v1/token') { const rt = new URLSearchParams(body).get('refresh_token'); const u = users.get(rt); if (!u) return json(res, 400, { error: { message: 'INVALID_REFRESH_TOKEN' } }); return json(res, 200, { id_token: idToken(u), refresh_token: rt, user_id: u.uid, expires_in: '3600' }); }
    if (p === '/v1/accounts:lookup') { const u = tokens.get(JSON.parse(body || '{}').idToken); if (!u) return json(res, 400, { error: { message: 'INVALID_ID_TOKEN' } }); return json(res, 200, { users: [{ localId: u.uid, email: u.email || undefined, emailVerified: u.verified, displayName: u.name || undefined }] }); }
    if (p === '/__db') return json(res, 200, db);
    if (p.startsWith('/__as/')) {                        // a second player, as if from the web game
      const [, , uid, ...rest] = p.split('/'); const path = '/' + rest.join('/').replace(/\.json$/, ''); const v = body ? sv(JSON.parse(body)) : null;
      if (req.method === 'POST' && path.startsWith('/chat/')) { const id = pushId(); set(path + '/' + id, v); notify(path + '/' + id); return json(res, 200, { name: id }); }
      set(path, v); notify(path); return json(res, 200, v);
    }
    if (!p.endsWith('.json')) return json(res, 404, { error: 'not found' });
    const path = p.slice(0, -5), u = tokens.get(url.searchParams.get('auth'));
    if (req.method === 'GET' && /text\/event-stream/.test(req.headers.accept || '')) {
      if (!u) return json(res, 401, { error: 'Permission denied' });
      res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-cache', Connection: 'keep-alive' });
      res.write('event: put\ndata: ' + JSON.stringify({ path: '/', data: get(path) ?? null }) + '\n\n');
      const s = { path, res }; streams.add(s);
      const ka = setInterval(() => res.write('event: keep-alive\ndata: null\n\n'), 25000);
      res.on('close', () => { clearInterval(ka); streams.delete(s); });
      return;
    }
    const v = body ? sv(JSON.parse(body)) : null;
    if (!allowed(u, req.method, path, v)) return json(res, 401, { error: 'Permission denied' });
    if (req.method === 'GET') return json(res, 200, get(path) ?? null);
    if (req.method === 'PUT') { set(path, v); notify(path); return json(res, 200, v); }
    if (req.method === 'PATCH') { for (const [k, x] of Object.entries(v || {})) set(path + '/' + k, x); notify(path); return json(res, 200, v); }
    if (req.method === 'POST') { const id = pushId(); set(path + '/' + id, v); notify(path + '/' + id); return json(res, 200, { name: id }); }
    if (req.method === 'DELETE') { set(path, null); notify(path); return json(res, 200, null); }
    json(res, 405, { error: 'method' });
  }
});
server.keepAliveTimeout = 60000;
server.listen(PORT, '127.0.0.1', () => console.log('mock firebase on http://127.0.0.1:' + PORT));
