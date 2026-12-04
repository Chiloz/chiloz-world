/* update.js — "there is a new version" without a hard refresh. tools/stamp.cjs writes version.json on every deploy; the
   game remembers the one it started with and looks again when you come back to the tab / app and every few minutes.
   firebase.json serves html / js / css / json with no-cache. With the service worker (sw.js / pwa.js) Reload swaps the waiting worker in first. */
const read = () => fetch('version.json?t=' + Date.now(), { cache: 'no-store' }).then(r => (r.ok ? r.json() : null)).then(j => (j && typeof j.v === 'string' ? j.v : null)).catch(() => null);

export function watchForUpdates({ every = 180000 } = {}) {
  let mine = null, shown = false, last = 0;
  const show = () => {
    shown = true;
    const bar = document.createElement('div');
    bar.setAttribute('role', 'status');
    bar.style.cssText = 'position:fixed;left:50%;top:max(12px,env(safe-area-inset-top));transform:translateX(-50%);z-index:9999;display:flex;gap:10px;align-items:center;padding:8px 10px 8px 16px;border-radius:999px;background:#14201aee;color:#f6ead0;font:600 14px system-ui,sans-serif;white-space:nowrap;box-shadow:0 6px 24px #0007';
    bar.textContent = 'New update ready';
    const btn = document.createElement('button');
    btn.type = 'button'; btn.textContent = 'Reload';
    btn.style.cssText = 'border:0;border-radius:999px;padding:8px 16px;background:#f2b84b;color:#231a08;font:700 14px system-ui,sans-serif;cursor:pointer';
    btn.addEventListener('click', () => { btn.disabled = true; btn.textContent = 'Updating…'; if (window.__pwa && window.__pwa.applyUpdate) window.__pwa.applyUpdate(); else { try { if (window.__stability) window.__stability.intentionalReload(); } catch (_) { /* optional */ } location.reload(); } });
    ['pointerdown', 'pointerup', 'click', 'touchstart'].forEach(ev => bar.addEventListener(ev, e => e.stopPropagation()));
    bar.appendChild(btn); document.body.appendChild(bar);
  };
  const check = async () => {
    if (shown || document.hidden || Date.now() - last < 60000) return;
    last = Date.now();
    const v = await read();
    if (!v) return;                          // local serving or offline: nothing to compare with
    if (mine === null) mine = v; else if (v !== mine) show();
  };
  window.addEventListener('cw:update-ready', () => { if (!shown) show(); });   // pwa.js: a new service worker finished installing
  check();
  setInterval(check, every);
  document.addEventListener('visibilitychange', check);
  window.addEventListener('pageshow', check);
  window.addEventListener('focus', check);
  return { check: () => { last = 0; return check(); } };
}
