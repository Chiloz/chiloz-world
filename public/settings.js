/* ==========================================================================
   settings.js — the Settings menu as seven categories instead of one long panel.

   The markup is in index.html (#panel): a home page (quick buttons, account strip, seven category cards) and one <section> per category.
   Every control from the old panel is still there under the same id, so hud.js / controls.js / main.js keep binding to them; this file only
     - shows the home page or one category at a time (cards, back arrow, Esc steps back before it closes),
     - gives each card a live one-line summary ("Auto · Low", "Minimap normal" ...),
     - wires the options this redesign adds (resolution, shadows, frame cap, minimap, hints, names, interface size, contrast, motion,
       joystick size, resume) to quality.js / uiprefs.js,
     - fills the System page: live performance readout, repair, reset.
   Everything is placed with textContent; nothing here builds HTML from data.
   ========================================================================== */
export const CATS = ['display', 'audio', 'controls', 'gameplay', 'interface', 'access', 'system'];
const TITLES = { display: 'Display & Graphics', audio: 'Audio', controls: 'Controls', gameplay: 'Gameplay', interface: 'Interface', access: 'Accessibility', system: 'System' };

export function createSettings({ stage, hud, quality, prefs, stability = null, audio = null, getInfo = () => ({}), toast = () => {} }) {
  const $ = id => document.getElementById(id);
  const panel = $('panel'), home = $('setHome'), title = $('setTitle'), back = $('setBack'), body = $('setBody');
  const secs = Object.fromEntries(CATS.map(c => [c, $('sec-' + c)]));
  const cards = Object.fromEntries(CATS.map(c => [c, panel.querySelector('.set-cat[data-cat="' + c + '"]')]));
  let cur = null;                                                              // null = home page

  /* ---------------- navigation ---------------- */
  function show(cat) {
    if (cat && !secs[cat]) cat = null;
    cur = cat || null;
    home.hidden = !!cur;
    CATS.forEach(c => { secs[c].hidden = c !== cur; });
    title.textContent = cur ? TITLES[cur] : 'Settings';
    back.hidden = !cur;
    body.scrollTop = 0;
    if (cur === 'system') perfStart(); else perfStop();
    if (cur) { const first = secs[cur].querySelector('select, input, button'); if (first && !panel.matches(':hover')) { try { first.focus({ preventScroll: true }); } catch (_) { /* optional */ } } }
    else if (cards[cur]) cards[cur].focus({ preventScroll: true });
    summaries();
  }
  CATS.forEach(c => cards[c].addEventListener('click', e => { e.stopPropagation(); show(c); }));
  back.addEventListener('click', e => { e.stopPropagation(); const was = cur; show(null); if (was && cards[was]) cards[was].focus({ preventScroll: true }); });
  /* Esc inside a category goes back first; hud.js closes the panel on the next Esc */
  window.addEventListener('keydown', e => {
    if (e.code === 'Escape' && cur && stage.classList.contains('panel-open')) { e.stopImmediatePropagation(); e.preventDefault(); show(null); }
  }, true);
  /* opening the panel always starts at the home page */
  let wasOpen = false;
  new MutationObserver(() => { const open = stage.classList.contains('panel-open'); if (open && !wasOpen) show(null); if (!open && wasOpen) perfStop(); wasOpen = open; }).observe(stage, { attributes: true, attributeFilter: ['class'] });

  /* ---------------- small binders ---------------- */
  const sel = (id, get, set) => { const e = $(id); if (!e) return () => {}; const sync = () => { const v = String(get()); if (e.value !== v) e.value = v; }; e.addEventListener('change', () => { set(e.value); summaries(); }); sync(); return sync; };
  const chk = (id, get, set) => { const e = $(id); if (!e) return () => {}; const sync = () => { e.checked = !!get(); }; e.addEventListener('change', () => { set(e.checked); summaries(); }); sync(); return sync; };
  const syncs = [
    sel('resScale', () => quality.scale, v => quality.setScale(v)),
    sel('shadowMode', () => quality.shadows, v => quality.setShadows(v)),
    sel('fpsCap', () => prefs.get('fps'), v => prefs.set('fps', v)),
    sel('stickSize', () => prefs.get('stickSize'), v => prefs.set('stickSize', v)),
    sel('uiMap', () => prefs.get('map'), v => prefs.set('map', v)),
    sel('uiScale', () => prefs.get('ui'), v => prefs.set('ui', v)),
    sel('uiMotion', () => prefs.get('motion'), v => prefs.set('motion', v)),
    chk('uiClockMore', () => prefs.get('clockMore'), v => { prefs.set('clockMore', v); if (hud.setClockMore) hud.setClockMore(v); }),
    chk('uiHints', () => prefs.get('hints'), v => prefs.set('hints', v)),
    chk('uiTags', () => prefs.get('tags'), v => prefs.set('tags', v)),
    chk('uiContrast', () => prefs.get('contrast'), v => prefs.set('contrast', v)),
    chk('uiResume', () => prefs.get('resume'), v => prefs.set('resume', v))
  ];
  prefs.on(() => { syncs.forEach(f => f()); summaries(); });

  /* ---------------- quick buttons ---------------- */
  const qStick = $('qStick'), stickBtn = $('stickBtn'), qHide = $('qHide');
  if (qStick && stickBtn) {
    const mirror = () => { const on = stickBtn.getAttribute('aria-pressed') === 'true'; qStick.setAttribute('aria-pressed', String(on)); };
    qStick.addEventListener('click', e => { e.stopPropagation(); stickBtn.click(); mirror(); summaries(); });
    new MutationObserver(() => { mirror(); summaries(); }).observe(stickBtn, { attributes: true, attributeFilter: ['aria-pressed'] });
    mirror();
  }
  const setHidden = on => {
    stage.classList.toggle('ui-hidden', on); qHide.setAttribute('aria-pressed', String(on));
    if (on) { hud.setPanel(false); toast('Clean view. Tap the gear, then Clean view, to bring the interface back.', 4); }
  };
  if (qHide) qHide.addEventListener('click', e => { e.stopPropagation(); setHidden(!stage.classList.contains('ui-hidden')); });
  /* the gear stays visible in the clean view: opening it shows the buttons again */
  $('gear').addEventListener('click', () => { if (stage.classList.contains('ui-hidden') && stage.classList.contains('panel-open')) qHide.setAttribute('aria-pressed', 'true'); });

  /* ---------------- card summaries ---------------- */
  const selText = id => { const e = $(id); return e && e.selectedOptions && e.selectedOptions[0] ? e.selectedOptions[0].textContent : ''; };
  function summaries() {
    const set = (c, t) => { const e = $('sum-' + c); if (e && e.textContent !== t) e.textContent = t; };
    let q = ''; try { const d = quality.describe(); q = (d.pick < 0 ? 'Auto' : ['Low', 'Medium', 'High'][d.pick]) + (d.tier ? ' · ' + d.tier : ''); } catch (_) { q = selText('quality').replace(/ \(.*/, ''); }
    set('display', q);
    let a = ''; try { const st = audio && audio.state(); a = st ? (st.muted ? 'Muted' : 'Volume ' + Math.round((st.volumes.master || 0) * 100) + '%') : ''; } catch (_) { /* optional */ }
    set('audio', a);
    set('controls', 'Joystick ' + ($('stickMode') && $('stickMode').value === '1' ? 'on' : 'off') + ' · ' + ($('lookMode') && $('lookMode').value === 'drag' ? 'drag look' : 'trackpad look'));
    set('gameplay', (hud.paused ? 'Time paused' : 'Time ' + (hud.speed || 1) + '×') + ' · ' + selText('skyWx').replace(/ \(.*/, ''));
    set('interface', 'Minimap ' + ({ on: 'normal', small: 'small', off: 'off' }[prefs.get('map')]));
    set('access', 'Size ' + selText('uiScale').toLowerCase() + (prefs.get('contrast') ? ' · contrast' : ''));
    const i = getInfo(); set('system', (i.fps ? i.fps + ' fps' : 'Performance') + (i.capped ? ' · capped' : ''));
  }
  panel.addEventListener('change', summaries); panel.addEventListener('input', summaries);

  /* ---------------- System: live performance ---------------- */
  const perf = $('perfList'); let perfT = 0;
  const dd = (dt, dv, warn) => { const a = document.createElement('dt'), b = document.createElement('dd'); a.textContent = dt; b.textContent = dv; if (warn) b.className = 'warn'; perf.append(a, b); };
  function perfPaint() {
    const i = getInfo(); perf.textContent = '';
    dd('Device', i.device || '—');
    dd('Graphics', i.graphics || '—');
    dd('Speed', i.fps ? i.fps + ' fps' + (i.fpsCap ? ' (capped at 30)' : '') : 'measuring…', i.fps && i.fps < 27);
    dd('Scene', i.calls !== undefined ? i.calls + ' draws · ' + Math.round((i.tris || 0) / 1000) + 'k triangles' : '—');
    dd('GPU objects', i.textures !== undefined ? i.textures + ' textures · ' + i.geometries + ' meshes' : '—');
    dd('Memory', i.heapMB ? i.heapMB + ' MB script memory' : 'not shown by this browser');
    const s = i.stability || {};
    dd('Restarts', s.crashes || s.evictions ? (s.crashes + s.evictions) + ' unexpected' + (s.cap !== null && s.cap !== undefined ? ' · graphics held at level ' + s.cap + ', easing back as it stays stable' : '') : 'none: the app has been stable', !!(s.crashes || s.evictions));
    dd('App', (i.standalone ? 'installed' : 'in the browser') + ' · ' + (navigator.onLine ? 'online' : 'offline'));
  }
  const perfStart = () => { perfPaint(); if (!perfT) perfT = setInterval(() => { if (!document.hidden) perfPaint(); }, 1000); };
  const perfStop = () => { clearInterval(perfT); perfT = 0; };

  /* ---------------- System: repair + reset ---------------- */
  const msg = $('sysMsg'), say = t => { if (msg) msg.textContent = t; };
  const repair = $('sysRepair');
  if (repair) repair.addEventListener('click', async () => {
    if (!confirm('Remove the saved app files and reload? Your progress, kwacha and settings stay.')) return;
    say('Repairing…');
    try {
      if (navigator.serviceWorker) await Promise.all((await navigator.serviceWorker.getRegistrations()).map(r => r.unregister()));
      if (window.caches) await Promise.all((await caches.keys()).filter(k => k.startsWith('cw-')).map(k => caches.delete(k)));
    } catch (_) { /* reload anyway */ }
    if (stability) stability.intentionalReload();
    location.reload();
  });
  const reset = $('sysReset');
  if (reset) reset.addEventListener('click', () => {
    if (!confirm('Put graphics, controls, interface and accessibility settings back to their defaults? Sound, time and your progress are not changed.')) return;
    prefs.reset();
    quality.setScale('auto'); quality.setShadows('auto'); quality.choose(-1);
    const fire = (id, v, ev = 'change') => { const e = $(id); if (e) { e.value = String(v); e.dispatchEvent(new Event(ev, { bubbles: true })); } };
    fire('lookMode', 'move'); fire('lookSens', 1, 'input'); fire('stickMode', matchMedia('(pointer: coarse)').matches ? '1' : '0'); fire('npcMode', 99);
    const g = $('guides'); if (g && g.checked) { g.checked = false; g.dispatchEvent(new Event('change', { bubbles: true })); }
    stage.classList.remove('ui-hidden'); if (qHide) qHide.setAttribute('aria-pressed', 'false');
    syncs.forEach(f => f()); summaries(); say('Done. Graphics, controls, interface and accessibility are back to their defaults.');
  });

  summaries();
  return { show, home: () => show(null), current: () => cur, summaries, perfPaint, cats: CATS };
}
