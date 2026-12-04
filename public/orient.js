/* ==========================================================================
   orient.js — Chiloz World is a landscape game on phones.

     - Asks the device to lock landscape wherever that is possible (installed Android app: the manifest does it; Android Chrome: after full
       screen). iOS Safari and the iPhone Home Screen app cannot be locked from a web page at all, so this never relies on it:
     - in portrait on a PHONE it shows the rotate screen (#rotate), makes the game inert and tells main.js to pause (event "cw:orient");
       when the phone is turned back the event fires again and main.js carries on exactly where it stopped.
     - desktops, laptops and tablets (short side >= 600 CSS px, or a mouse) are never touched.

   Loaded on its own, before main.js, so the screen works even if the game itself fails to start. window.__orient is the test handle.
   Testing without a phone: ?orient=any switches it off for that visit.
   ========================================================================== */
const root = document.documentElement, params = new URLSearchParams(location.search);
const $ = id => document.getElementById(id);
const iOS = /iPhone|iPad|iPod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && (navigator.maxTouchPoints || 0) > 1);
const standalone = () => ['standalone', 'fullscreen'].some(m => matchMedia('(display-mode: ' + m + ')').matches) || navigator.standalone === true;
let forced = params.get('orient') === 'any' ? false : null;            // null = decide from the device, true / false = a test says so
let blocked = false, tries = 0;

const isPhone = () => {
  const coarse = matchMedia('(pointer: coarse)').matches || ((navigator.maxTouchPoints || 0) > 1 && /iPhone|iPad|Android|Mobile/i.test(navigator.userAgent));
  const short = Math.min(screen.width || 9999, screen.height || 9999);        // the physical screen, so an iPad in split view is never mistaken for a phone
  return coarse && short < 600;
};
/* three sources, in order of trust: iOS's window.orientation (not fooled by the keyboard), the Screen Orientation API, then the media query */
const isPortrait = () => {
  if (typeof window.orientation === 'number') return Math.abs(window.orientation) !== 90;
  const t = screen.orientation && screen.orientation.type;
  if (t) return t.startsWith('portrait');
  return matchMedia('(orientation: portrait)').matches;
};

async function tryLock() {                                              // best effort; every failure is fine
  tries++;
  try { if (screen.orientation && screen.orientation.lock) { await screen.orientation.lock('landscape'); return true; } } catch (_) { /* needs full screen or an installed app */ }
  return false;
}
const canGoFull = () => !!(document.documentElement.requestFullscreen) && !!(screen.orientation && screen.orientation.lock) && !standalone() && !iOS;

function evaluate() {
  const want = forced !== null ? forced : (isPhone() && isPortrait());
  const stage = $('stage'), card = $('rotate');
  if (want === blocked) { return; }
  blocked = want;
  root.classList.toggle('need-landscape', blocked);
  if (card) {
    card.hidden = !blocked;
    $('rotTip').hidden = !iOS;                                           // the lock switch only matters on iPhone
    $('rotLock').hidden = !canGoFull();
  }
  if (stage) { stage.inert = blocked; if (blocked) stage.setAttribute('aria-hidden', 'true'); else stage.removeAttribute('aria-hidden'); }
  if (blocked && document.activeElement && document.activeElement !== document.body) { try { document.activeElement.blur(); } catch (_) { /* optional */ } }
  window.dispatchEvent(new CustomEvent('cw:orient', { detail: { blocked } }));
  if (!blocked) tryLock();
}
/* iOS reports the new size a moment after the event: look again shortly after every change */
const soon = () => { evaluate(); setTimeout(evaluate, 120); setTimeout(evaluate, 420); };
window.addEventListener('resize', soon);
window.addEventListener('orientationchange', soon);
window.addEventListener('pageshow', soon);
document.addEventListener('visibilitychange', () => { if (!document.hidden) soon(); });
if (screen.orientation && screen.orientation.addEventListener) screen.orientation.addEventListener('change', soon);
matchMedia('(orientation: portrait)').addEventListener && matchMedia('(orientation: portrait)').addEventListener('change', soon);
setInterval(() => { if (forced === null && isPhone()) evaluate(); }, 1500);   // safety net for a missed event

/* the first touch is a user gesture: some browsers allow the lock then; an installed app allows it at once */
const first = () => { window.removeEventListener('pointerdown', first, true); tryLock(); };
window.addEventListener('pointerdown', first, true);
document.addEventListener('fullscreenchange', () => { if (document.fullscreenElement) tryLock(); });
if (standalone()) tryLock();

const lockBtn = $('rotLock');
if (lockBtn) lockBtn.addEventListener('click', async () => {
  try { await document.documentElement.requestFullscreen({ navigationUI: 'hide' }); } catch (_) { /* denied */ }
  await tryLock(); soon();
});

if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', evaluate, { once: true }); else evaluate();
window.__orient = {
  blocked: () => blocked, phone: isPhone, portrait: isPortrait, tryLock, evaluate, tries: () => tries,
  force: v => { forced = v === null || v === undefined ? null : !!v; evaluate(); }          // tests: true = pretend portrait phone, false = never block, null = decide for real
};
