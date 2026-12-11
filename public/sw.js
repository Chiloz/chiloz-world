/* ==========================================================================
   sw.js — Chiloz World service worker (PWA). Scope: this folder. Reads precache.js (written by tools/stamp.cjs at deploy).

   What it keeps, and how:
     SHELL   cw-shell-<hash>   index.html, every .js / .css, vendor/, icons, manifest. Installed with the app, served
                               CACHE-FIRST, so the game starts instantly and offline, and all modules come from ONE version.
                               A new deploy installs a new shell next to the old one and WAITS; the page offers "New update ready",
                               and on Reload the page tells us to skipWaiting. (First install and cold starts take it at once.)
     ASSETS  cw-assets-v1      assets/** (GLB models, audio, textures). Cache-first, filled while you play, or all at once when the
                               player taps "Save world for offline". Each entry is keyed by its content hash (?cwh=), so a changed
                               file is simply a new key and the old one is deleted on activate.
     EXT     cw-ext-v1         Google Fonts + the Firebase SDK modules (gstatic): stale-while-revalidate, so even the sign-in
                               screen can start offline (the game then offers "Just me, offline").
   Never touched (always straight to the network): version.json, sw.js, precache.js, Firebase database/auth traffic, the NPC worker.
   The three.js r128 CDN script is answered from vendor/three.min.js (same file, no extra round trip, works offline).
   Without precache.js (local http.server) everything still works: same-origin files are cached as they are used.
   ========================================================================== */
'use strict';
let P = null;
try { importScripts('precache.js'); P = self.__PRECACHE || null; } catch (_) { P = null; }

const V = P ? P.v : 'dev';
const SHELL = 'cw-shell-' + V, ASSETS = 'cw-assets-v1', EXT = 'cw-ext-v1';
const SCOPE = self.registration.scope;
const THREE_CDN = /^https:\/\/cdnjs\.cloudflare\.com\/ajax\/libs\/three\.js\/r128\/three\.min\.js/;
const EXT_HOSTS = new Set(['fonts.googleapis.com', 'fonts.gstatic.com', 'www.gstatic.com']);
const NETWORK_ONLY = new Set(['version.json', 'sw.js', 'precache.js', 'applogin', 'applogin.html', 'download', 'download.html']);   // applogin + download: the Godot app's sign-in page, never the game shell

const scopeUrl = rel => new URL(rel, SCOPE).href;
const relOf = url => url.pathname.slice(new URL(SCOPE).pathname.length);
const assetKey = (rel, hash) => new Request(scopeUrl(rel) + '?cwh=' + hash);
const assetHash = rel => (P && P.assets[rel]) ? P.assets[rel][0] : null;

/* ---------- install: precache the shell ---------- */
self.addEventListener('install', e => e.waitUntil((async () => {
  if (P) {
    const c = await caches.open(SHELL);
    const queue = P.shell.slice();
    const worker = async () => {
      for (let p; (p = queue.shift());) {
        const r = await fetch(new Request(scopeUrl(p), { cache: 'no-cache' }));   // revalidate, never trust a stale HTTP-cache copy
        if (!r.ok) throw new Error('precache ' + p + ' HTTP ' + r.status);
        await c.put(scopeUrl(p), r);
      }
    };
    await Promise.all([worker(), worker(), worker(), worker(), worker(), worker()]);   // any failure aborts the install: old version keeps running
  }
  const open = await self.clients.matchAll();
  if (!open.length) await self.skipWaiting();                                         // nobody is playing: take over now
})()));

/* ---------- activate: drop old shells and assets that changed ---------- */
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const n of await caches.keys()) if (n.startsWith('cw-') && n !== SHELL && n !== ASSETS && n !== EXT) await caches.delete(n);
  if (P) {
    const live = new Set(Object.keys(P.assets).map(r => assetKey(r, P.assets[r][0]).url));
    const c = await caches.open(ASSETS);
    for (const k of await c.keys()) if (k.url.includes('?cwh=') && !live.has(k.url)) await c.delete(k);
  }
  await self.clients.claim();
})()));

/* ---------- fetch ---------- */
self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (THREE_CDN.test(req.url)) return e.respondWith(threeFromVendor(req));
  if (url.origin === location.origin) {
    const rel = relOf(url);
    if (NETWORK_ONLY.has(rel)) return;
    if (req.mode === 'navigate') return e.respondWith(navigate(req));
    if (rel.startsWith('assets/')) return e.respondWith(assetFetch(req, rel));
    return e.respondWith(shellFetch(req, rel));
  }
  if (EXT_HOSTS.has(url.hostname)) return e.respondWith(staleWhileRevalidate(req));
});

async function threeFromVendor(req) {
  const hit = await (await caches.open(SHELL)).match(scopeUrl('vendor/three.min.js'));
  return hit || fetch(req);
}

async function navigate(req) {
  const c = await caches.open(SHELL), key = scopeUrl('index.html');
  const hit = await c.match(key);
  if (hit && P) return hit;                                       // installed app: instant, offline-safe
  try {
    const r = await fetch(req);
    if (r.ok) c.put(key, r.clone());
    return r;
  } catch (_) {
    return hit || new Response('<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Chiloz World</title><body style="margin:0;display:grid;place-items:center;height:100vh;background:#04060c;color:#eaf0ff;font:16px system-ui;text-align:center"><p>Chiloz World needs a connection the first time.<br>Connect once and it will work offline after that.</p>',
      { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
  }
}

async function shellFetch(req, rel) {
  const c = await caches.open(SHELL), key = scopeUrl(rel);
  const hit = await c.match(key);                                 // ?v= style query strings on module imports are ignored
  if (hit) return hit;
  const r = await fetch(req);
  if (r.ok && r.type === 'basic') c.put(key, r.clone());           // dev mode / a file the manifest did not list
  return r;
}

async function assetFetch(req, rel) {
  const hash = assetHash(rel);
  const c = await caches.open(ASSETS);
  const key = hash ? assetKey(rel, hash) : scopeUrl(rel);
  const range = req.headers.get('range');
  let hit = await c.match(key);
  if (!hit) {
    const r = await fetch(range ? new Request(req.url) : req);   // always cache the WHOLE file, even if a Range was asked for
    if (!r.ok || r.status !== 200) return r;
    c.put(key, r.clone());
    hit = r;
  }
  return range ? rangeOf(range, hit) : hit;
}

async function rangeOf(range, res) {                              // Safari asks audio for byte ranges; answer from the cached whole file
  const m = /bytes=(\d*)-(\d*)/.exec(range);
  if (!m) return res;
  const buf = await res.clone().arrayBuffer(), n = buf.byteLength;
  let a = m[1] === '' ? n - parseInt(m[2], 10) : parseInt(m[1], 10);
  let b = m[1] === '' || m[2] === '' ? n - 1 : Math.min(parseInt(m[2], 10), n - 1);
  if (isNaN(a) || a > b) return new Response(null, { status: 416, headers: { 'Content-Range': 'bytes */' + n } });
  return new Response(buf.slice(a, b + 1), { status: 206, headers: { 'Content-Type': res.headers.get('Content-Type') || 'application/octet-stream', 'Content-Length': String(b - a + 1), 'Content-Range': 'bytes ' + a + '-' + b + '/' + n, 'Accept-Ranges': 'bytes' } });
}

async function staleWhileRevalidate(req) {
  const c = await caches.open(EXT);
  const hit = await c.match(req);
  const net = fetch(req).then(r => { if (r.ok || r.type === 'opaque') c.put(req, r.clone()); return r; }, () => null);
  if (hit) { net.catch(() => {}); return hit; }
  return (await net) || Response.error();
}

/* ---------- messages from the page (pwa.js) ---------- */
const tell = async msg => { for (const cl of await self.clients.matchAll({ includeUncontrolled: true })) cl.postMessage(msg); };
let downloading = false;

self.addEventListener('message', e => {
  const d = e.data || {};
  if (d.type === 'SKIP_WAITING') self.skipWaiting();
  else if (d.type === 'GET_STATUS') e.waitUntil(status().then(s => tell(Object.assign({ type: 'STATUS' }, s))));
  else if (d.type === 'DOWNLOAD_ASSETS') e.waitUntil(downloadAll());
  else if (d.type === 'CLEAR_ASSETS') e.waitUntil(caches.delete(ASSETS).then(() => tell({ type: 'CLEARED' })));
});

async function status() {
  const c = await caches.open(ASSETS), keys = await c.keys();
  let bytes = 0, files = 0;
  if (P) {
    const live = new Map(Object.keys(P.assets).map(r => [assetKey(r, P.assets[r][0]).url, P.assets[r][1]]));
    for (const k of keys) if (live.has(k.url)) { files++; bytes += live.get(k.url); }
  } else files = keys.length;
  return { version: V, built: P ? P.t : null, precached: !!P, files, bytes, totalFiles: P ? Object.keys(P.assets).length : 0, totalBytes: P ? P.assetBytes : 0 };
}

async function downloadAll() {
  if (downloading) return;
  if (!P) return tell({ type: 'DL_ERROR', reason: 'This copy was not built for offline use (no precache list). A deployed copy is.' });
  downloading = true;
  try {
    const c = await caches.open(ASSETS);
    const list = Object.keys(P.assets).map(rel => ({ rel, key: assetKey(rel, P.assets[rel][0]), size: P.assets[rel][1] }));
    const total = list.length, bytesTotal = P.assetBytes;
    let done = 0, bytes = 0, failed = 0, last = 0;
    const queue = list.slice();
    const step = async () => {
      for (let it; (it = queue.shift());) {
        try {
          if (!(await c.match(it.key))) {
            const r = await fetch(scopeUrl(it.rel), { cache: 'no-cache' });
            if (!r.ok || r.status !== 200) throw new Error('HTTP ' + r.status);
            await c.put(it.key, r);
          }
        } catch (_) { failed++; }
        done++; bytes += it.size;
        if (Date.now() - last > 150 || done === total) { last = Date.now(); await tell({ type: 'DL_PROGRESS', done, total, bytes, bytesTotal, failed }); }
      }
    };
    await Promise.all([step(), step(), step(), step()]);
    await tell({ type: failed ? 'DL_ERROR' : 'DL_DONE', reason: failed ? failed + ' of ' + total + ' files could not be saved (connection dropped?). Tap again to finish.' : undefined, failed });
  } finally { downloading = false; }
}
