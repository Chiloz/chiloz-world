/* ==========================================================================
   pwa.js — the app side of Chiloz World as an installable, offline-capable app. Loaded on its own (index.html), so if anything
   here fails the game itself is untouched. Talks to sw.js; read docs/PWA.md for the whole picture.

     service worker   registers sw.js once the world has loaded, checks for a new version when you come back to the app
     install          Android / desktop: the real install prompt (beforeinstallprompt). iPhone / iPad: a short "Add to Home Screen"
                      guide. A polite one-off nudge after a couple of minutes of play, and an "Install app" button in the settings.
     offline          "Save world for offline" downloads every model, sound and texture with a progress bar; "Clear" frees it again.
                      A pill says when you are offline and when you are back.
     updates          update.js shows "New update ready"; Reload here swaps the waiting service worker in, then reloads.
     app feel         keeps the screen awake while you play, full-screen button, asks the browser not to evict the saved world,
                      the title bar colour follows the time of day, home-screen shortcuts (?go=city|beach|town|mountain|...) teleport you.
   window.__pwa is the test / debug handle.
   ========================================================================== */
const LS = {
  get(k, d) { try { const v = localStorage.getItem(k); return v === null ? d : v; } catch (_) { return d; } },
  set(k, v) { try { localStorage.setItem(k, v); } catch (_) { /* private tab */ } }
};
const params = new URLSearchParams(location.search);
const $ = s => document.querySelector(s);
const mb = n => (n / 1048576 >= 10 ? Math.round(n / 1048576) : (n / 1048576).toFixed(1)) + ' MB';
const standalone = () => ['standalone', 'fullscreen', 'minimal-ui', 'window-controls-overlay'].some(m => matchMedia('(display-mode: ' + m + ')').matches) || navigator.standalone === true;
const isIOS = /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const secure = location.protocol === 'https:' || location.hostname === 'localhost' || location.hostname === '127.0.0.1';

let reg = null, deferred = null, waiting = false, last = null, dl = { running: false };
/* a reload the player asked for (the Update button): tell stability.js first so it is never counted as the phone killing the page */
const reloadNow = () => { try { if (window.__stability) window.__stability.intentionalReload(); } catch (_) { /* optional */ } location.reload(); };
const listeners = new Set();
const emit = () => listeners.forEach(f => { try { f(); } catch (_) { /* a UI listener must never break the others */ } });

/* ---------- tiny pill / toast (same look as update.js) ---------- */
function pill(text, buttons = [], { ms = 0, id = '' } = {}) {
  if (id) { const old = document.getElementById(id); if (old) old.remove(); }
  const bar = document.createElement('div');
  if (id) bar.id = id;
  bar.setAttribute('role', 'status');
  bar.style.cssText = 'position:fixed;left:50%;top:calc(58px + env(safe-area-inset-top,0px));transform:translateX(-50%);z-index:9998;display:flex;gap:8px;align-items:center;max-width:calc(100vw - 24px);padding:8px 10px 8px 16px;border-radius:999px;background:#14201aee;color:#f6ead0;font:600 13px/1.25 system-ui,sans-serif;box-shadow:0 6px 24px #0007;border:1px solid #ffffff1f';
  const t = document.createElement('span'); t.textContent = text; bar.appendChild(t);
  buttons.forEach(([label, fn, primary]) => {
    const b = document.createElement('button'); b.type = 'button'; b.textContent = label;
    b.style.cssText = 'border:0;border-radius:999px;padding:7px 13px;font:700 13px system-ui,sans-serif;cursor:pointer;white-space:nowrap;' + (primary ? 'background:#f2b84b;color:#231a08' : 'background:#ffffff1c;color:#f6ead0');
    b.addEventListener('click', () => { bar.remove(); fn && fn(); });
    bar.appendChild(b);
  });
  ['pointerdown', 'pointerup', 'touchstart', 'click'].forEach(ev => bar.addEventListener(ev, e => e.stopPropagation()));
  document.body.appendChild(bar);
  if (ms) setTimeout(() => bar.remove(), ms);
  return bar;
}

/* ---------- service worker ---------- */
const post = msg => { const w = (reg && (reg.active || reg.waiting)) || navigator.serviceWorker.controller; if (w) w.postMessage(msg); };

async function register() {
  if (!('serviceWorker' in navigator)) return null;
  if (params.get('nosw') === '1') {                                        // escape hatch: ?nosw=1 removes the worker and its caches
    await Promise.all((await navigator.serviceWorker.getRegistrations()).map(r => r.unregister()));
    if (window.caches) await Promise.all((await caches.keys()).filter(k => k.startsWith('cw-')).map(k => caches.delete(k)));
    return null;
  }
  if (!secure) return null;
  try { reg = await navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' }); } catch (e) { console.warn('[pwa] service worker failed', e); return null; }
  const watch = w => w && w.addEventListener('statechange', () => { if (w.state === 'installed' && navigator.serviceWorker.controller) updateReady(); });
  reg.addEventListener('updatefound', () => watch(reg.installing));
  if (reg.waiting && navigator.serviceWorker.controller) updateReady();
  watch(reg.installing);
  navigator.serviceWorker.addEventListener('message', onMessage);
  navigator.serviceWorker.ready.then(() => { post({ type: 'GET_STATUS' }); persist(); });
  /* reg.update() can pull a whole new ~130-file shell: on a small phone that is a memory spike at exactly the moment the app has just
     been woken up. So: not on every resume, only when the last check is 20+ minutes old, plus the 30-minute timer. */
  let lastCheck = Date.now();
  const again = (force) => { if (document.hidden) return; if (force !== true && Date.now() - lastCheck < 20 * 60 * 1000) return; lastCheck = Date.now(); reg.update().catch(() => {}); };
  document.addEventListener('visibilitychange', () => again());
  setInterval(() => again(true), 30 * 60 * 1000);
  return reg;
}

function updateReady() { waiting = true; emit(); window.dispatchEvent(new CustomEvent('cw:update-ready')); }

async function applyUpdate() {
  if (!reg) return reloadNow();
  try { await reg.update(); } catch (_) { /* offline: use whatever is waiting */ }
  let w = reg.waiting;
  if (!w && reg.installing) {
    const i = reg.installing;
    w = await new Promise(res => { i.addEventListener('statechange', () => { if (i.state === 'installed') res(reg.waiting); else if (i.state === 'redundant') res(null); }); setTimeout(() => res(reg.waiting), 12000); });
  }
  if (!w) return reloadNow();
  let went = false;
  navigator.serviceWorker.addEventListener('controllerchange', () => { if (!went) { went = true; reloadNow(); } });
  w.postMessage({ type: 'SKIP_WAITING' });
  setTimeout(() => { if (!went) reloadNow(); }, 4000);
}

function onMessage(e) {
  const d = e.data || {};
  if (d.type === 'STATUS') last = d;
  else if (d.type === 'DL_PROGRESS') dl = { running: true, ...d };
  else if (d.type === 'DL_DONE') { dl = { running: false, done: true }; post({ type: 'GET_STATUS' }); pill('Saved. The whole world now works offline.', [], { ms: 4000, id: 'pwaToast' }); }
  else if (d.type === 'DL_ERROR') { dl = { running: false, error: d.reason }; post({ type: 'GET_STATUS' }); }
  else if (d.type === 'CLEARED') { dl = { running: false }; post({ type: 'GET_STATUS' }); }
  emit();
}

async function persist() {
  try { if (navigator.storage && navigator.storage.persist && !(await navigator.storage.persisted())) await navigator.storage.persist(); } catch (_) { /* optional */ }
}
async function quota() {
  try { const e = await navigator.storage.estimate(); return e && e.quota ? { used: e.usage, quota: e.quota } : null; } catch (_) { return null; }
}

/* ---------- install ---------- */
window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); deferred = e; emit(); });
window.addEventListener('appinstalled', () => { deferred = null; LS.set('cw.installed', '1'); emit(); pill('Installed. Chiloz World is on your home screen now.', [], { ms: 5000, id: 'pwaToast' }); });

async function install() {
  if (deferred) {
    const d = deferred; deferred = null; emit();
    d.prompt();
    try { await d.userChoice; } catch (_) { /* dismissed */ }
    return;
  }
  if (isIOS) return iosGuide();
  pill('Use your browser menu: "Install app" or "Add to Home screen".', [], { ms: 6000, id: 'pwaToast' });
}
const canInstall = () => !standalone() && (!!deferred || isIOS);

function iosGuide() {
  if (document.getElementById('iosGuide')) return;
  const o = document.createElement('div');
  o.id = 'iosGuide'; o.setAttribute('role', 'dialog'); o.setAttribute('aria-label', 'Add Chiloz World to your Home Screen');
  o.style.cssText = 'position:fixed;inset:0;z-index:10000;display:grid;align-items:end;background:#000a;padding:16px;padding-bottom:calc(16px + env(safe-area-inset-bottom,0px))';
  const share = '<svg viewBox="0 0 24 24" width="20" height="20" style="vertical-align:-4px" fill="none" stroke="#6fb4ff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-label="Share"><path d="M12 3v12M8 7l4-4 4 4M6 11H5a1 1 0 0 0-1 1v8a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-8a1 1 0 0 0-1-1h-1"/></svg>';
  const card = document.createElement('div');
  card.style.cssText = 'max-width:420px;margin:0 auto;background:#14201a;color:#f6ead0;border:1px solid #ffffff22;border-radius:18px;padding:18px 18px 14px;font:500 15px/1.45 system-ui,sans-serif;box-shadow:0 12px 40px #000a';
  card.innerHTML = '<div style="display:flex;gap:12px;align-items:center;margin-bottom:10px"><img src="icons/icon-192.png" width="52" height="52" alt="" style="border-radius:12px"><div><b style="font-size:17px">Add Chiloz World to your Home Screen</b><div style="opacity:.7;font-size:13px">Full screen, its own icon, and it works offline.</div></div></div>' +
    '<ol style="margin:8px 0 12px;padding-left:20px"><li>Tap the Share button ' + share + ' in Safari\'s toolbar.</li><li>Scroll down and tap <b>Add to Home Screen</b>.</li><li>Tap <b>Add</b>, then open Chiloz World from your Home Screen.</li></ol>' +
    '<div style="opacity:.65;font-size:12.5px;margin-bottom:10px">Needs Safari. In another browser, open this page in Safari first.</div>';
  const ok = document.createElement('button');
  ok.type = 'button'; ok.textContent = 'Got it';
  ok.style.cssText = 'width:100%;border:0;border-radius:12px;padding:12px;background:#f2b84b;color:#231a08;font:700 15px system-ui,sans-serif;cursor:pointer';
  ok.addEventListener('click', () => o.remove());
  o.addEventListener('click', e => { if (e.target === o) o.remove(); });
  ['pointerdown', 'pointerup', 'touchstart'].forEach(ev => o.addEventListener(ev, e => e.stopPropagation()));
  card.appendChild(ok); o.appendChild(card); document.body.appendChild(o);
}

function nudge() {                                                           // one polite reminder, at most once a week, never inside the installed app
  if (standalone() || LS.get('cw.installed', '') === '1') return;
  if (Date.now() - Number(LS.get('cw.nudge', '0')) < 7 * 864e5) return;
  if (!canInstall()) return;
  LS.set('cw.nudge', String(Date.now()));
  pill('Install Chiloz World: full screen, offline.', [['Install', install, true], ['Not now', null, false]], { id: 'pwaNudge', ms: 20000 });
}

/* ---------- offline pill ---------- */
function netPill() {
  const el = document.createElement('div');
  el.id = 'netPill'; el.setAttribute('role', 'status'); el.hidden = true;
  el.style.cssText = 'position:fixed;left:50%;bottom:calc(10px + env(safe-area-inset-bottom,0px));transform:translateX(-50%);z-index:9997;padding:6px 14px;border-radius:999px;font:600 12px/1 system-ui,sans-serif;letter-spacing:.02em;pointer-events:none;box-shadow:0 4px 16px #0006';
  document.body.appendChild(el);
  let t = 0;
  const set = on => {
    clearTimeout(t);
    if (!on) { el.textContent = 'Offline: playing solo'; el.style.background = '#3a2a12f0'; el.style.color = '#ffd9a0'; el.hidden = false; return; }
    if (el.hidden) return;
    el.textContent = 'Back online'; el.style.background = '#123a22f0'; el.style.color = '#b5f5c8';
    t = setTimeout(() => { el.hidden = true; }, 2500);
  };
  window.addEventListener('offline', () => set(false));
  window.addEventListener('online', () => set(true));
  if (!navigator.onLine) set(false);
}

/* ---------- screen awake, full screen, title bar colour ---------- */
let lock = null;
const wantAwake = () => LS.get('cw.awake', '1') === '1';
async function keepAwake() {
  if (!wantAwake() || document.hidden || !('wakeLock' in navigator) || lock) return;
  try { lock = await navigator.wakeLock.request('screen'); lock.addEventListener('release', () => { lock = null; }); } catch (_) { lock = null; }
}
function releaseAwake() { if (lock) { lock.release().catch(() => {}); lock = null; } }
document.addEventListener('visibilitychange', () => { if (!document.hidden) keepAwake(); });

const canFullscreen = () => !!(document.documentElement.requestFullscreen) && !standalone();
const toggleFullscreen = () => { if (document.fullscreenElement) document.exitFullscreen(); else document.documentElement.requestFullscreen({ navigationUI: 'hide' }).catch(() => {}); };

const PHASE_COLOR = { Daylight: '#3d7fc0', Morning: '#5b9bd0', 'Late afternoon': '#c4894b', 'Golden hour': '#d98b3a', Sunset: '#b5543f', Sunrise: '#d9784a', 'Early light': '#8a7fb0', Dusk: '#3b2f5c', Dawn: '#2f3a63', Night: '#0b1020' };
function followSky() {
  const ph = $('#phase'), meta = document.querySelector('meta[name="theme-color"]');
  if (!ph || !meta) return;
  const apply = () => { const c = PHASE_COLOR[ph.textContent.trim()]; if (c && meta.content !== c) meta.content = c; };
  new MutationObserver(apply).observe(ph, { childList: true, characterData: true, subtree: true });
  apply();
}

/* ---------- home-screen shortcuts: ?go=city ---------- */
const GO = { city: 'goCity', beach: 'goBeach', town: 'goTown', mountain: 'goMountain', hotel: 'goHotel', mall: 'goMall', home: 'goHouse', house: 'goHouse', park: 'goPark', coffee: 'goCoffee', hollow: 'goHollow', cabins: 'goCabin' };
function handleShortcut() {
  const to = params.get('go');
  if (to) window.__cwShortcut = to;                                       // main.js: an explicit shortcut wins over the saved spot
  if (!to && !params.get('source')) return;
  const clean = new URL(location.href); clean.searchParams.delete('go'); clean.searchParams.delete('source');
  try { history.replaceState(null, '', clean.pathname + (clean.search || '') + clean.hash); } catch (_) { /* cosmetic */ }
  const id = GO[String(to || '').toLowerCase()];
  if (!id) return;
  const t0 = Date.now(), tick = setInterval(() => {
    const ld = $('#loading'), btn = document.getElementById(id);
    if (Date.now() - t0 > 180000) return clearInterval(tick);
    if (ld && ld.classList.contains('done') && btn) { clearInterval(tick); setTimeout(() => btn.click(), 900); }
  }, 500);
}

/* ---------- settings section ---------- */
function buildPanel() {
  const panel = $('#appHost') || $('#panel');                              // Settings > System has a slot for it
  if (!panel || $('#appBox')) return;
  const box = document.createElement('fieldset');
  box.className = 'snd'; box.id = 'appBox';
  box.innerHTML =
    '<legend>App &amp; offline</legend>' +
    '<p id="appStatus" class="appline" role="status"></p>' +
    '<div class="approw">' +
      '<button type="button" class="chip" id="appInstall" hidden>Install app</button>' +
      '<button type="button" class="chip" id="appUpdate" hidden>Update ready: reload</button>' +
      '<button type="button" class="chip" id="appFull" hidden>Full screen</button>' +
    '</div>' +
    '<div class="dlbox"><button type="button" class="chip" id="appSave">Save world for offline</button>' +
      '<div class="dlbar" id="appBar" hidden><i id="appBarFill"></i></div>' +
      '<p class="appline small" id="appSaveInfo"></p>' +
      '<button type="button" class="chip quiet" id="appClear" hidden>Clear saved world</button></div>' +
    '<label class="row appawake"><input type="checkbox" id="appAwake"> Keep the screen awake while playing</label>';
  panel.appendChild(box);
  const q = s => box.querySelector(s);
  q('#appInstall').addEventListener('click', install);
  q('#appUpdate').addEventListener('click', applyUpdate);
  q('#appFull').addEventListener('click', toggleFullscreen);
  q('#appSave').addEventListener('click', () => { dl = { running: true, done: 0, total: 1, bytes: 0, bytesTotal: 1 }; emit(); post({ type: 'DOWNLOAD_ASSETS' }); });
  q('#appClear').addEventListener('click', () => { if (confirm('Remove the saved models and sounds from this device? The game still works online and re-saves what you visit.')) post({ type: 'CLEAR_ASSETS' }); });
  const aw = q('#appAwake'); aw.checked = wantAwake();
  aw.addEventListener('change', () => { LS.set('cw.awake', aw.checked ? '1' : '0'); aw.checked ? keepAwake() : releaseAwake(); });
  document.addEventListener('fullscreenchange', emit);

  const render = async () => {
    q('#appInstall').hidden = !canInstall();
    q('#appUpdate').hidden = !waiting;
    q('#appFull').hidden = !canFullscreen(); q('#appFull').textContent = document.fullscreenElement ? 'Exit full screen' : 'Full screen';
    const sw = reg && reg.active, s = last;
    let line;
    if (!('serviceWorker' in navigator) || !secure) line = 'Offline mode needs https (it works on the deployed site).';
    else if (!sw) line = 'Setting up offline mode…';
    else line = (standalone() ? 'Running as an installed app. ' : '') + 'The game itself works offline' + (s && s.version !== 'dev' ? ' (build ' + s.version + ')' : '') + '. ' + (navigator.onLine ? 'Online.' : 'You are offline.');
    q('#appStatus').textContent = line;
    const save = q('#appSave'), bar = q('#appBar'), info = q('#appSaveInfo'), clr = q('#appClear');
    if (dl.running) {
      const frac = dl.total ? dl.done / dl.total : 0;
      save.disabled = true; save.textContent = 'Saving… ' + Math.round(frac * 100) + '%'; bar.hidden = false; q('#appBarFill').style.width = (frac * 100) + '%';
      info.textContent = dl.bytesTotal > 1 ? mb(dl.bytes) + ' of ' + mb(dl.bytesTotal) : 'Starting…';
    } else {
      save.disabled = !sw; bar.hidden = true;
      const full = s && s.totalFiles && s.files >= s.totalFiles;
      save.textContent = full ? 'Saved: check for new files' : 'Save world for offline' + (s && s.totalBytes ? ' (' + mb(s.totalBytes) + ')' : '');
      const qt = await quota();
      info.textContent = dl.error ? dl.error : (s && s.files ? (full ? 'Everything is on this device' : mb(s.bytes) + ' saved so far; the rest is saved as you explore') : 'Models and sounds are saved as you explore. Tap to save them all now (best on Wi-Fi).') + (qt ? ' · storage ' + mb(qt.used) + ' of ' + mb(qt.quota) : '');
    }
    clr.hidden = !(s && s.files) || dl.running;
  };
  listeners.add(render); render();
  navigator.onLine !== undefined && ['online', 'offline'].forEach(ev => window.addEventListener(ev, emit));
}

/* ---------- boot ---------- */
function boot() {
  buildPanel(); netPill(); followSky(); handleShortcut(); keepAwake();
  const go = () => register().then(() => emit());
  const loaded = () => { const ld = $('#loading'); return !ld || ld.classList.contains('done'); };
  const waitLoaded = () => { if (loaded()) return setTimeout(go, 1500); const t = setInterval(() => { if (loaded()) { clearInterval(t); setTimeout(go, 1500); } }, 700); setTimeout(() => { clearInterval(t); go(); }, 60000); };
  if (document.readyState === 'complete') waitLoaded(); else window.addEventListener('load', waitLoaded, { once: true });
  setTimeout(nudge, 150000);
}
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot, { once: true }); else boot();

window.__pwa = {
  applyUpdate, install, status: () => ({ ...last, standalone: standalone(), canInstall: canInstall(), waiting, dl }),
  registration: () => reg, download: () => post({ type: 'DOWNLOAD_ASSETS' }), clear: () => post({ type: 'CLEAR_ASSETS' }), refresh: () => post({ type: 'GET_STATUS' })
};
