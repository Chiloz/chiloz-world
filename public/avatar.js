/* ==========================================================================
   avatar.js — playable characters + camera modes.

   CHARACTER  'bunny' | 'penguin' (the two main characters) | a cast id like 'penguin-m-03' (bodies.js) | 'camera' (the original invisible first-person camera)
   CAMERA     'follow' (third person, behind and above, mouse / touch orbits it, wheel zooms, it never pokes through walls)
              'eye'    (first person from the character's eyes; the body is hidden)
              'side'   (a profile view: the camera rides on the character's right and looks across at it, like a side-scroller)
   Keys: 1 follow · 2 eye · 3 side · X choose character.   The choice is remembered (localStorage, best effort).

   The existing controls keep doing the walking, collisions, water and stairs; this module places the character at the player's
   feet, turns it to face where it walks, runs the walk / waddle cycle, and then moves the camera for the chosen view.
   ========================================================================== */
/* global THREE */
import { EYE, clamp } from './config.js';
import { createBody, disposeBody, isCastId, describe as describeChar } from './bodies.js';
import { applyPose, POSE } from './pose.js';
import { createCharacter } from './characters.js';                  // Phase 5 fix: the character-picker previews used this without importing it ("Just me, offline" threw ReferenceError)

const KEY = 'penguinsworld.avatar.v1';
const SC = 1.3;                                                     // characters are drawn ~1.4 – 1.9 m tall at scale 1; this puts their eyes near a person's
const CAMS = ['follow', 'eye', 'side'];
const BLURB = { bunny: 'Soft, bouncy and curious. Hops everywhere.', penguin: 'Waddles with great confidence. Loves the pool.', camera: 'No body at all: just your own eyes, as before.' };
const angDiff = (a, b) => { let d = (b - a) % (Math.PI * 2); if (d > Math.PI) d -= Math.PI * 2; if (d < -Math.PI) d += Math.PI * 2; return d; };

/* opts: deferSelect  = do not open the "who are you" dialog on first run (accounts.js decides: online play picks the character with the profile)
         onMore      = called when the player asks for the 60 town characters (accounts.js opens the picker) */
export function createAvatar({ scene, camera, stage, controls, hud, detail: detail0 = 1, deferSelect = false, onMore = null }) {
  let posed = null;                                                  // { code, anchor } from actions.js, or null
  let bank = 0;
  const $ = id => document.getElementById(id);
  const saved = (() => { try { return JSON.parse(localStorage.getItem(KEY)) || {}; } catch (_) { return {}; } })();
  const save = () => { if (!rules.persist) return; try { localStorage.setItem(KEY, JSON.stringify({ char: S.char, cam: S.cam, dist: S.dist })); } catch (_) {} };
  const S = { char: (saved.char === 'camera' || saved.char === 'bunny' || saved.char === 'penguin' || isCastId(saved.char)) ? saved.char : null, cam: CAMS.includes(saved.cam) ? saved.cam : 'follow', dist: clamp(saved.dist || 3.6, 1.8, 8) };
  const world = new THREE.Group(); world.name = 'avatar'; world.visible = false; scene.add(world);
  const chars = {};                                                  // built lazily, one per kind
  let detail = detail0;                                              // 0 plain · 1 light fur · 2 full fur (quality.js `chars`)
  const rules = { main: ['penguin', 'bunny'], camera: true, persist: true };   // what this player may pick (accounts.js narrows it online)
  let waving = 0;
  let cur = null, heading = Math.PI, px = controls.player.x, pz = controls.player.z, moving = 0;
  const v3 = new THREE.Vector3(), pivot = new THREE.Vector3(), dir = new THREE.Vector3();

  /* ---------------- selection / HUD ---------------- */
  const bar = document.createElement('div'); bar.id = 'camBar'; bar.className = 'hud';
  bar.innerHTML = '<button type="button" id="charBtn" title="Change character (X)"><span id="charIco">&#9679;</span><span id="charName">Character</span></button>' +
    '<button type="button" id="camToggle" aria-expanded="false" aria-controls="camSeg" title="Camera view (1 / 2 / 3)" aria-label="Camera view"><svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg></button>' +
    '<div class="seg" id="camSeg" role="group" aria-label="Camera view"><button type="button" data-cam="follow" title="Follow camera (1)">Follow</button><button type="button" data-cam="eye" title="Eye view (2)">Eye</button><button type="button" data-cam="side" title="Side view (3)">Side</button></div>';
  bar.style.order = '4'; (document.getElementById('dock') || stage).appendChild(bar);
  const sel = document.createElement('div'); sel.id = 'charSelect'; sel.className = 'hud'; sel.hidden = true;
  sel.setAttribute('role', 'dialog'); sel.setAttribute('aria-label', 'Choose your character');
  sel.innerHTML = '<div class="cs-in"><h2>Who are you today?</h2><p>Pick a character to walk around as, or keep the plain camera. You can change any time with <kbd>X</kbd>.</p>' +
    '<div class="cs-cards">' + ['bunny', 'penguin'].map(k => `<button type="button" class="cs-card" data-char="${k}"><canvas width="300" height="340"></canvas><b>${k === 'bunny' ? 'Bunny' : 'Penguin'}</b><span>${BLURB[k]}</span></button>`).join('') +
    `<button type="button" class="cs-card cs-cam" data-char="camera"><div class="cs-lens"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 3 7.2 5H4a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2h-3.200L15 3H9zm3 14a4.500 4.500 0 1 1 0-9 4.500 4.500 0 0 1 0 9z"/></svg></div><b>Just the camera</b><span>${BLURB.camera}</span></button></div>` +
    '<button type="button" class="cs-more" id="csMore">More looks: the 60 residents of the town&hellip;</button>' +
    '<div class="cs-views">Camera views: <b>1</b> Follow &middot; <b>2</b> Eye &middot; <b>3</b> Side</div></div>';
  stage.appendChild(sel);

  /* ---------------- previews: one shared WebGL context, copied into each card ---------------- */
  let pr = null, previews = null, prRaf = 0;
  function startPreviews() {
    if (!pr) {
      try { pr = new THREE.WebGLRenderer({ antialias: true, alpha: true }); } catch (_) { pr = false; return; }
      pr.setSize(300, 340, false); pr.outputEncoding = THREE.sRGBEncoding; pr.toneMapping = THREE.ACESFilmicToneMapping; pr.toneMappingExposure = 1.1; pr.setPixelRatio(1);
      previews = ['bunny', 'penguin'].map(k => {
        const sc = new THREE.Scene(), cam = new THREE.PerspectiveCamera(30, 300 / 340, 0.1, 40), ch = createCharacter(k, { detail: Math.max(1, detail) });
        sc.add(new THREE.HemisphereLight(0xfff3ea, 0x7a6a8a, 1.0)); const key = new THREE.DirectionalLight(0xfff0e0, 2.2); key.position.set(-3, 5, 4.5); sc.add(key);
        const rim = new THREE.DirectionalLight(0xbcd4ff, 1.2); rim.position.set(3, 3, -4); sc.add(rim);
        sc.add(ch.group); cam.position.set(0, ch.height * 0.5, ch.height * 3.1); cam.lookAt(0, ch.height * 0.47, 0);
        const cv = sel.querySelector(`[data-char="${k}"] canvas`);
        return { sc, cam, ch, ctx: cv.getContext('2d') };
      });
    }
    if (!pr || prRaf) return;
    const t0 = performance.now(); let last = t0;
    const tick = now => {
      if (sel.hidden) { prRaf = 0; return; }
      const dt = Math.min(0.1, (now - last) / 1000); last = now; const t = (now - t0) / 1000;
      previews.forEach((p, i) => { p.ch.group.rotation.y = Math.sin(t * 0.8 + i) * 0.7 + 0.25; p.ch.update(t, dt, { speed: 0, run: 0 }); pr.render(p.sc, p.cam); p.ctx.clearRect(0, 0, 300, 340); p.ctx.drawImage(pr.domElement, 0, 0, 300, 340); });
      prRaf = requestAnimationFrame(tick);
    };
    prRaf = requestAnimationFrame(tick);
  }
  function openSelect() {
    sel.hidden = false; controls.setFrozen(true); controls.releaseLock(); stage.classList.add('choosing'); startPreviews();
    const first = sel.querySelector('.cs-card'); if (first) first.focus({ preventScroll: true });
  }
  function closeSelect() { sel.hidden = true; stage.classList.remove('choosing'); controls.setFrozen(false); stage.focus({ preventScroll: true }); }
  sel.addEventListener('click', e => { if (e.target.closest('#csMore')) { closeSelect(); if (onMore) onMore(); return; } const b = e.target.closest('.cs-card'); if (b) { setCharacter(b.dataset.char); closeSelect(); } });
  sel.addEventListener('keydown', e => {
    const cards = [...sel.querySelectorAll('.cs-card')], i = cards.indexOf(document.activeElement);
    if (e.code === 'ArrowRight') { cards[(i + 1) % cards.length].focus(); e.preventDefault(); } else if (e.code === 'ArrowLeft') { cards[(i + cards.length - 1) % cards.length].focus(); e.preventDefault(); }
    else if (e.code === 'Escape' && S.char) closeSelect(); e.stopPropagation();
  });
  $('charBtn').addEventListener('click', e => { e.stopPropagation(); openSelect(); });
  const camToggle = $('camToggle'), setCamOpen = o => { bar.classList.toggle('open', o); camToggle.setAttribute('aria-expanded', String(o)); };
  camToggle.addEventListener('click', e => { e.stopPropagation(); setCamOpen(!bar.classList.contains('open')); });
  document.addEventListener('pointerdown', e => { if (bar.classList.contains('open') && !e.target.closest('#camBar')) setCamOpen(false); }, true);
  bar.querySelectorAll('[data-cam]').forEach(b => b.addEventListener('click', e => { e.stopPropagation(); setCam(b.dataset.cam); setCamOpen(false); stage.focus({ preventScroll: true }); }));

  function syncUi() {
    const has = S.char && S.char !== 'camera';
    const dsc = has ? describeChar(S.char) : null;
    $('charName').textContent = has ? dsc.name : 'Camera';
    $('charIco').textContent = !has ? '\u{1F441}' : dsc.species === 'bunny' ? '\u{1F430}' : '\u{1F427}';
    sel.querySelectorAll('.cs-card[data-char]').forEach(b => { const k = b.dataset.char; b.hidden = k === 'camera' ? !rules.camera : !rules.main.includes(k); });
    $('camSeg').hidden = !has; camToggle.hidden = !has; if (!has) setCamOpen(false);
    bar.querySelectorAll('[data-cam]').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.cam === S.cam)));
    stage.dataset.cam = has ? S.cam : 'camera';
  }
  function setCharacter(k, o = {}) {
    if (!(['bunny', 'penguin', 'camera'].includes(k) || isCastId(k))) return false;
    if (k === 'camera' ? !rules.camera : (k === 'bunny' || k === 'penguin') && !rules.main.includes(k)) return false;
    S.char = k; world.visible = false;
    if (k !== 'camera') {
      cur = chars[k] || (chars[k] = (() => { const c = createBody(k, { detail }); c.group.scale.setScalar(SC); world.add(c.group); return c; })());
      Object.keys(chars).forEach(n => { chars[n].group.visible = n === k; });
      heading = controls.yaw + Math.PI;
    } else cur = null;
    syncUi(); if (o.save !== false) save();
    return true;
  }
  /* accounts.js: who may be what. Online: no plain camera (others must see you) and only the main character that matches the owner's account. */
  function setRules(r) {
    Object.assign(rules, r);
    syncUi();
  }
  /* quality tier changed: rebuild the body at the new detail (the old meshes' materials are freed; the sphere is shared) */
  function setDetail(d) {
    d = clamp(d | 0, 0, 2); if (d === detail) return; detail = d;
    Object.keys(chars).forEach(n => { disposeBody(chars[n]); delete chars[n]; });
    if (S.char && S.char !== 'camera') setCharacter(S.char, { save: false });
  }
  function setCam(m) { if (!CAMS.includes(m)) return; S.cam = m; syncUi(); save(); }
  window.addEventListener('keydown', e => {
    if (e.repeat || /^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '') || !sel.hidden) return;
    if (e.code === 'KeyX') openSelect();
    else if (S.char && S.char !== 'camera') { if (e.code === 'Digit1') setCam('follow'); else if (e.code === 'Digit2') setCam('eye'); else if (e.code === 'Digit3') setCam('side'); }
  });
  stage.addEventListener('wheel', e => { if (cur && S.cam !== 'eye' && sel.hidden) { S.dist = clamp(S.dist * (1 + Math.sign(e.deltaY) * 0.1), 1.8, 8); save(); e.preventDefault(); } }, { passive: false });

  /* ---------------- per-frame ---------------- */
  function update(dt, t) {
    if (!cur) { world.visible = false; controls.viewOffset = 0;
      if (posed && posed.anchor) { const a = posed.anchor; camera.position.set(a.x, a.y + (posed.code === POSE.lie ? 0.55 : 0.95), a.z); }
      return; }
    const p = controls.player, ground = controls.groundAtPlayer();
    const dx = p.x - px, dz = p.z - pz; px = p.x; pz = p.z;
    const sp = Math.hypot(dx, dz) / Math.max(dt, 1e-4);
    moving += ((sp > 0.25 ? 1 : 0) - moving) * Math.min(1, dt * 10);
    const at = posed && posed.anchor, free = !!(at && at.free);                                  // free = swimming: you steer, the pose does not pin you
    let turn = 0;
    if (S.cam === 'eye') heading = controls.yaw + Math.PI;                                       // looks where you look
    else if (sp > 0.35) { turn = angDiff(heading, Math.atan2(dx, dz)); heading += turn * Math.min(1, dt * (free ? 6 : 11)); }  // turns to face the way it goes
    if (at && !free) heading = at.yaw;
    bank += ((free ? clamp(-turn * 0.45, -0.4, 0.4) : 0) - bank) * Math.min(1, dt * 5);          // lean into swimming turns
    const bx = at ? at.x : p.x, bz = at ? at.z : p.z, by = at ? at.y : ground - 0.1 * p.wade;
    world.position.set(bx, by, bz); world.rotation.order = 'YXZ'; world.rotation.set(0, heading, bank);
    if (waving > 0) waving -= dt;
    cur.update(t, dt, { speed: posed ? 0 : Math.min(p.speed, 9), run: p.running && !posed ? 1 : 0, wave: 0 });
    applyPose(cur, posed ? posed.code : waving > 0 && sp < 0.5 ? POSE.wave : 0, t, free ? at.move : 1);
    world.visible = S.cam !== 'eye';
    controls.viewOffset = S.cam === 'side' ? Math.PI / 2 : 0;                                    // Side camera looks 90 deg across you: stick up = into the screen, right = screen right

    if (S.cam === 'eye') {                                                                      // first person, from the character's own eyes
      if (at) { camera.position.set(at.x, at.y + (posed.code === POSE.lie ? 0.55 : posed.code === POSE.swim ? 0.3 : cur.eyeY * SC - 0.25), at.z); return; }
      camera.position.y = Math.max(ground + 0.5, camera.position.y - (EYE - cur.eyeY * SC)); return;
    }
    const pitch = controls.pitch, yaw = controls.yaw;
    pivot.set(bx, at ? at.y + (posed.code === POSE.swim ? 0.7 : 1.1) : ground + cur.height * SC * 0.72 - 0.1 * p.wade, bz);
    if (S.cam === 'follow') {
      camera.rotation.y = yaw; camera.rotation.x = clamp(pitch, -1.2, 1.0) * 0.9 - 0.12; camera.rotation.z = 0;
      pivot.y += 0.12;
    } else {                                                                                    // side: ride on the character's right, look across
      camera.rotation.y = yaw + Math.PI / 2; camera.rotation.x = clamp(pitch, -0.5, 0.5) * 0.4 - 0.04; camera.rotation.z = 0;
    }
    camera.updateMatrixWorld(); camera.getWorldDirection(dir);
    let d = S.dist * (S.cam === 'side' ? 1.1 : 1);
    for (let s = at ? 1.9 : 0.9; s <= d; s += 0.25) { v3.copy(pivot).addScaledVector(dir, -s); if (controls.blockedXZ(v3.x, v3.z)) { d = Math.max(1.4, s - 0.4); break; } }
    camera.position.copy(pivot).addScaledVector(dir, -d);
    const gy = controls.groundAt(camera.position.x, camera.position.z, ground) + 0.3; if (camera.position.y < gy) camera.position.y = gy;
  }

  /* first run: ask who you are; otherwise restore the last choice */
  if (S.char) setCharacter(S.char); else { syncUi(); if (!deferSelect) openSelect(); }
  syncUi();
  return { update, setPose: v => { posed = v; }, get body() { return cur; }, setCharacter, setCam, setDetail, setRules, openSelect, closeSelect, wave: (sec = 2.6) => { waving = sec; }, get waving() { return waving > 0; }, get character() { return S.char; }, get cam() { return S.cam; }, get state() { return S; }, get object() { return world; }, get heading() { return heading; }, get moving() { return moving; } };
}
