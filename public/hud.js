/* ==========================================================================
   hud.js — clock + money card, settings panel hooks (play/pause, time scrubber, speed, graphics tier, sound volumes).
   The settings layout (categories, new options) is settings.js; this file binds the controls by id, so they keep working wherever they sit.
   It only touches the DOM; main.js decides what the callbacks do.
   ========================================================================== */
export function createHud({ phaseName, onScrub, onQuality, audio = null, sky = null }) {
  const $ = id => document.getElementById(id);
  const elClock = $('clock'), elPhase = $('phase'), elSun = $('sunInfo'), elTod = $('tod');
  const elPlay = $('play'), icoPause = $('icoPause'), icoPlay = $('icoPlay');
  const elSpeed = $('speed'), elQuality = $('quality');
  const hud = { paused: false, speed: 1, userPickedQuality: false };
  let scrubbing = false, lastShown = '';

  const fmtClock = t => {
    const total = Math.floor(((t % 24) + 24) % 24 * 60);
    return String(Math.floor(total / 60)).padStart(2, '0') + ':' + String(total % 60).padStart(2, '0');
  };
  hud.update = (simT, elevDeg) => {
    const s = fmtClock(simT) + '|' + Math.round(elevDeg);
    if (s === lastShown) return;
    lastShown = s;
    elClock.textContent = fmtClock(simT);
    elPhase.textContent = phaseName(simT, elevDeg);
    elSun.textContent = 'Sun ' + (elevDeg >= 0 ? '+' : '−') + Math.abs(Math.round(elevDeg)) + '°';
    if (!scrubbing) elTod.value = simT.toFixed(2);
  };
  hud.refresh = () => { lastShown = ''; };
  /* the kwacha next to the time. `balance` is what you hold now; `earned` is everything you have ever earned (shown in the details). */
  const elMoney = $('money'), elAmt = $('moneyAmt'), elEarned = $('earnedInfo');
  const fmtK = n => 'K' + Math.max(0, Math.floor(Number(n) || 0)).toLocaleString('en-US');
  let lastBal = null;
  hud.setMoney = (balance, earned) => {
    if (!elAmt) return;
    const b = Math.max(0, Math.floor(Number(balance) || 0));
    elAmt.textContent = fmtK(b); elAmt.setAttribute('aria-label', fmtK(b) + ' kwacha');
    if (elMoney) elMoney.title = 'You have ' + fmtK(b) + (earned !== undefined ? ' · earned in total ' + fmtK(earned) : '');
    if (elEarned && earned !== undefined) elEarned.textContent = 'Earned in total: ' + fmtK(earned) + ' · in pocket: ' + fmtK(b);
    if (elMoney && lastBal !== null && b > lastBal) { elMoney.classList.remove('pop'); void elMoney.offsetWidth; elMoney.classList.add('pop'); }
    lastBal = b;
  };
  /* tap the card: sun, date, weather, moon, earnings. A tap anywhere else puts it away (unless Settings > Interface keeps it open). */
  const card = $('clockCard'), more = $('clockMore');
  if (card && more) {
    const setMore = open => { more.hidden = !open; card.setAttribute('aria-expanded', String(open)); };
    card.addEventListener('click', e => { e.stopPropagation(); setMore(more.hidden); });
    card.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); e.stopPropagation(); setMore(more.hidden); } });
    document.addEventListener('pointerdown', e => { if (!more.hidden && !e.target.closest('#clockCard') && !e.target.closest('#clockMore')) setMore(false); }, true);
    hud.setClockMore = setMore;
  }
  /* Phase 3: date, season, weather, moon on the clock card; day length / calendar / weather / guides in settings */
  const elDate = $('dateInfo'), elWx = $('wxInfo'), elMoon = $('moonInfo'), elDay = $('dayLen'), elCal = $('calendar'), elSkyWx = $('skyWx'), elGuides = $('guides');
  hud.setSky = i => {
    if (elDate) elDate.textContent = i.date + ' · ' + i.season;
    if (elWx) elWx.textContent = i.weather;
    if (elMoon) elMoon.textContent = (i.moonUp ? '☾ ' : '☾ (below horizon) ') + i.moon;
    if (elSpeed) elSpeed.title = i.speed;
  };
  if (sky) {
    if (elDay) { elDay.value = String(sky.dayMinutes); elDay.addEventListener('change', () => sky.onDayLength(parseInt(elDay.value, 10))); }
    if (elCal) { elCal.value = sky.calendar; elCal.addEventListener('change', () => sky.onCalendar(elCal.value)); }
    if (elSkyWx) elSkyWx.addEventListener('change', () => sky.onWeather(elSkyWx.value));
    if (elGuides) { elGuides.checked = !!sky.guides; elGuides.addEventListener('change', () => sky.onGuides(elGuides.checked)); }
  }
  /* Phase 4: online, the clock, the weather and the date belong to everybody: the controls that would change them are locked (the two owners have their own) */
  hud.setShared = on => {
    ['tod', 'play', 'speed', 'calendar', 'dayLen', 'skyWx'].forEach(id => { const e = $(id); if (e) { e.disabled = !!on; e.title = on ? 'Shared with everyone online' : ''; } });
    if (on && hud.paused) hud.setPaused(false);
    hud.speed = on ? 1 : hud.speed; if (!on && elSpeed) hud.speed = parseFloat(elSpeed.value) || 1;
  };
  hud.setPaused = p => {
    hud.paused = p;
    icoPause.hidden = p; icoPlay.hidden = !p;
    elPlay.setAttribute('aria-label', p ? 'Resume time' : 'Pause time');
  };
  /* pick: -1 Auto, 0..2 a tier. `now` = what is actually running (shown on the Auto line, so you can see the governor at work) */
  hud.setQualityUI = (pick, now) => { elQuality.value = String(pick); const o = elQuality.options[0]; if (o && now) o.textContent = pick < 0 ? 'Auto (now ' + now + ')' : 'Auto (adapts to this device)'; };
  hud.setHint = html => { $('hint').innerHTML = html; };
  hud.ready = () => $('loading').classList.add('done');
  hud.fail = msg => { if (window.ChilozLoader && $('ldMsg')) window.ChilozLoader.fail(msg); else $('loading').textContent = msg; };

  /* gear: the settings panel is hidden until you ask for it, so the controls never cover the view */
  const stage = $('stage'), gear = $('gear');
  const setPanel = open => { stage.classList.toggle('panel-open', open); gear.setAttribute('aria-expanded', String(open)); };
  gear.addEventListener('click', e => { e.stopPropagation(); setPanel(!stage.classList.contains('panel-open')); });
  window.addEventListener('keydown', e => { if (e.code === 'Escape') setPanel(false); });
  new MutationObserver(() => gear.setAttribute('aria-expanded', String(stage.classList.contains('panel-open')))).observe(stage, { attributes: true, attributeFilter: ['class'] });
  hud.setPanel = setPanel;
  const closeBtn = $('setClose'); if (closeBtn) closeBtn.addEventListener('click', e => { e.stopPropagation(); setPanel(false); stage.focus({ preventScroll: true }); });
  /* walk / run toggle button */
  const runBtn = $('runBtn');
  hud.setRun = on => { runBtn.setAttribute('aria-pressed', String(on)); $('icoWalk').hidden = on; $('icoRun').hidden = !on; $('runLabel').textContent = on ? 'Run' : 'Walk'; };
  hud.onRun = null;
  runBtn.addEventListener('click', e => { e.stopPropagation(); if (hud.onRun) hud.onRun(); stage.focus({ preventScroll: true }); });
  /* the controls hint fades after a few seconds */
  setTimeout(() => $('hint').classList.add('gone'), 12000);
  elPlay.addEventListener('click', () => hud.setPaused(!hud.paused));
  elSpeed.addEventListener('change', () => { hud.speed = parseFloat(elSpeed.value); });
  elTod.addEventListener('input', () => { scrubbing = true; hud.refresh(); onScrub(parseFloat(elTod.value)); });
  ['change', 'pointerup', 'blur'].forEach(ev => elTod.addEventListener(ev, () => { scrubbing = false; }));
  elQuality.addEventListener('change', () => { hud.userPickedQuality = true; onQuality(parseInt(elQuality.value, 10)); });
  /* sound: one mute button + four sliders, all mirrored from the AudioManager's saved state */
  if (audio) {
    const ON = 'M3 9v6h4l5 5V4L7 9H3zm13.5 3c0-1.77-1.02-3.29-2.5-4.03v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z';
    const OFF = 'M16.5 12c0-1.77-1.02-3.29-2.5-4.03v2.21l2.45 2.45c.03-.2.05-.41.05-.63zM4.27 3L3 4.27 7.73 9H3v6h4l5 5v-6.73l4.25 4.25c-.67.52-1.42.93-2.25 1.18v2.06c1.38-.31 2.63-.95 3.69-1.81L19.73 21 21 19.73l-9-9L4.27 3zM12 4L9.91 6.09 12 8.18V4z';
    const btn = $('sound'), ico = $('soundIcon'), map = { volMaster: 'master', volAmbience: 'ambience', volSfx: 'sfx', volVoice: 'voice' };
    btn.addEventListener('click', e => { e.stopPropagation(); audio.toggleMute(); });
    Object.keys(map).forEach(id => { const el = $(id); if (el) el.addEventListener('input', () => audio.setVolume(map[id], parseFloat(el.value))); });
    audio.onChange(st => {
      btn.setAttribute('aria-pressed', String(!st.muted)); btn.setAttribute('aria-label', st.muted ? 'Turn sound on' : 'Mute sound'); ico.setAttribute('d', st.muted ? OFF : ON); btn.style.opacity = st.muted ? '0.65' : '1';
      Object.keys(map).forEach(id => { const el = $(id); if (el && document.activeElement !== el) el.value = String(st.volumes[map[id]]); });
      $('soundBox').classList.toggle('muted', st.muted);
    });
  }
  return hud;
}
