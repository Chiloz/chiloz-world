/* ==========================================================================
   controls.js — first-person look + walk (mouse/touch drag, WASD/arrows, on-screen stick),
   ground-following, collision against the house / park props, and wading in the lake and stream.

   LOOK (trackpad / mouse): by default you CLICK ONCE on the scene to capture the pointer (Pointer Lock), then simply slide
         a finger on the trackpad — no click and hold needed. Esc gives the cursor back (to use the gear / map). The settings
         panel can switch back to the old click-and-drag look. Touch screens always drag. An optional on-screen analog stick
         (left side) is switched on in the settings panel, with the Stick button, or with the J key.

   LOOK (drag): dragging works like turning your head with a joystick —
         drag LEFT  -> the view turns LEFT,   drag RIGHT -> turns RIGHT,
         drag UP    -> the view looks UP,     drag DOWN  -> looks DOWN.
   (three.js: camera.rotation.y grows counter-clockwise seen from above = turning left, and
    rotation.x grows when the nose tips up, so both drags SUBTRACT from the angles.)

   WATER: `water.depthAt(x, z)` says how deep the water is under the feet. Walking in it is slower, the camera
   sinks a little, and it fires onWater({type:'enter'|'step'|'exit', x, z, y, depth, power, run}) so the splash
   effects, ripples and sound can react. The lake is wadeable up to MAX_DEPTH, deeper than that is a soft wall.
   ========================================================================== */
import { HALF, EYE, clamp, smooth, lakeFQ } from './config.js';

export const LOOK_SENS = 0.0032;          // radians per pixel dragged
export const MAX_DEPTH = 1.05;            // deepest water you can wade into (m); the mountain lake is the exception, you swim there
export const SWIM_DEPTH = 0.6, SWIM_SPEED = 2.6, SWIM_FAST = 4.4;     // deeper than this you are swimming (matches actions.js)

export const WALK_SPEED = 3.0, RUN_SPEED = 7.5;   // m/s

/* saved preferences (best effort: storage can be blocked) */
const PREF_KEY = 'penguinsworld.controls.v1';
function loadPrefs() { try { return JSON.parse(localStorage.getItem(PREF_KEY)) || {}; } catch (_) { return {}; } }
function savePrefs(p) { try { localStorage.setItem(PREF_KEY, JSON.stringify(p)); } catch (_) {} }

export function createControls({ stage, camera, terrainH, house, water = null, onWater = null, onRunChange = null }) {
  const keys = new Set();
  const stick = { x: 0, y: 0, id: null };
  let yaw = house.spawn.yaw, pitch = house.spawn.pitch, look = null;
  const player = { x: house.spawn.x, z: house.spawn.z, y: terrainH(house.spawn.x, house.spawn.z) + EYE, bob: 0, speed: 0, depth: 0, inWater: false, wade: 0, running: false };
  let viewOffset = 0;                                    // extra yaw between where you LOOK and where the SCREEN looks (Side camera = +90 deg); keeps stick / WASD screen-relative
  let frozen = false;                                    // true while a menu (character select) is open: no walking or looking
  let runLock = false, curSpeed = WALK_SPEED, runAmt = 0;   // run toggle (button / R key), eased speed, 0..1 'how much running' for the FOV push
  const RADIUS = 0.28;                                   // body radius for wall collisions

  window.addEventListener('keydown', e => {
    keys.add(e.code);
    if (e.code === 'KeyR' && !e.repeat && !/^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) toggleRun();
    if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'].includes(e.code) && document.activeElement === stage) e.preventDefault();
  });
  window.addEventListener('keyup', e => keys.delete(e.code));
  window.addEventListener('blur', () => keys.clear());

  /* ---- preferences ---- */
  const coarse = !!(window.matchMedia && window.matchMedia('(pointer: coarse)').matches);
  const prefs = Object.assign({ look: 'move', sens: 1, stick: null }, loadPrefs());           // look: 'move' = trackpad moves the view | 'drag' = click and drag
  const stickWanted = () => (prefs.stick === null || prefs.stick === undefined) ? coarse : !!prefs.stick;
  const $ = id => document.getElementById(id);

  /* ---- look: trackpad / mouse by pointer lock (no click-and-hold) ---- */
  const canLock = typeof stage.requestPointerLock === 'function';
  let locked = false, lockFailed = 0;
  const wantsLock = () => prefs.look === 'move' && canLock && lockFailed < 3;
  function requestLock() {
    if (!canLock || locked) return;
    try { const r = stage.requestPointerLock(); if (r && r.catch) r.catch(() => { lockFailed++; syncUi(); }); } catch (_) { lockFailed++; syncUi(); }
  }
  function releaseLock() { try { if (document.pointerLockElement === stage) document.exitPointerLock(); } catch (_) {} }
  document.addEventListener('pointerlockchange', () => { locked = document.pointerLockElement === stage; if (locked) lockFailed = 0; syncUi(); });
  document.addEventListener('pointerlockerror', () => { lockFailed++; syncUi(); });
  document.addEventListener('mousemove', e => {                                    // only fires with movement while the pointer is locked
    if (!locked || frozen) return;
    const k = LOOK_SENS * prefs.sens, mx = clamp(e.movementX || 0, -250, 250), my = clamp(e.movementY || 0, -250, 250);
    yaw -= mx * k;                                                                 // finger right -> turn right
    pitch = clamp(pitch - my * k, -1.35, 1.35);                                    // finger up    -> look up
  });

  /* ---- look: drag (touch, pen, or the mouse in 'drag' mode) ---- */
  stage.addEventListener('pointerdown', e => {
    if (e.target.closest('.hud') || e.target.closest('#stick')) return;
    if (e.pointerType === 'touch') stage.classList.add('touched');
    if (stage.classList.contains('panel-open')) stage.classList.remove('panel-open');
    stage.focus({ preventScroll: true });
    if (e.pointerType === 'mouse' && wantsLock()) { requestLock(); return; }       // a click only captures the trackpad; moving it looks around
    look = { id: e.pointerId, x: e.clientX, y: e.clientY };
    try { stage.setPointerCapture(e.pointerId); } catch (_) {}
  });
  stage.addEventListener('pointermove', e => {
    if (e.pointerType === 'mouse' && stage.classList.contains('touched')) stage.classList.remove('touched');
    if (!look || e.pointerId !== look.id || frozen) return;
    const k = LOOK_SENS * prefs.sens;
    yaw -= (e.clientX - look.x) * k;                                               // drag left  -> turn left
    pitch = clamp(pitch - (e.clientY - look.y) * k, -1.35, 1.35);                  // drag up    -> look up
    look.x = e.clientX; look.y = e.clientY;
  });
  const endLook = e => { if (look && e.pointerId === look.id) look = null; };
  stage.addEventListener('pointerup', endLook);
  stage.addEventListener('pointercancel', endLook);

  /* ---- on-screen analog stick (left side; always on for touch devices, optional elsewhere) ---- */
  const stickEl = $('stick'), knob = stickEl.firstElementChild;
  function moveStick(e) {
    const r = stickEl.getBoundingClientRect(), R = r.width / 2;
    let dx = (e.clientX - (r.left + R)) / R, dy = (e.clientY - (r.top + r.height / 2)) / R;
    const m = Math.hypot(dx, dy); if (m > 1) { dx /= m; dy /= m; }
    stick.x = dx; stick.y = dy;
    const travel = R - knob.offsetWidth / 2 - 4;
    knob.style.transform = 'translate(' + (dx * travel) + 'px,' + (dy * travel) + 'px)';
  }
  stickEl.addEventListener('pointerdown', e => { e.preventDefault(); stick.id = e.pointerId; try { stickEl.setPointerCapture(e.pointerId); } catch (_) {} moveStick(e); });
  stickEl.addEventListener('pointermove', e => { if (e.pointerId === stick.id) moveStick(e); });
  const endStick = e => { if (e.pointerId === stick.id) { stick.id = null; stick.x = stick.y = 0; knob.style.transform = ''; } };
  stickEl.addEventListener('pointerup', endStick);
  stickEl.addEventListener('pointercancel', endStick);
  stickEl.addEventListener('lostpointercapture', endStick);
  window.addEventListener('pointerup', endStick, true);                              // safety net: a release anywhere (or a cancelled touch) always stops the walk
  window.addEventListener('pointercancel', endStick, true);
  const stopStick = () => { stick.id = null; stick.x = stick.y = 0; knob.style.transform = ''; };
  window.addEventListener('blur', stopStick);
  document.addEventListener('visibilitychange', () => { if (document.hidden) stopStick(); });

  /* ---- settings UI (panel rows + the Stick button), kept in sync ---- */
  const elLook = $('lookMode'), elSens = $('lookSens'), elStickSel = $('stickMode'), elStickBtn = $('stickBtn');
  function syncUi() {
    stage.classList.toggle('lookmove', wantsLock());
    stage.classList.toggle('looking', locked);
    stage.classList.toggle('nolock', prefs.look === 'move' && !canLock);
    const on = stickWanted();
    stickEl.hidden = !on;
    if (!on) { stick.x = stick.y = 0; stick.id = null; knob.style.transform = ''; }
    if (elLook) elLook.value = prefs.look;
    if (elSens) elSens.value = String(prefs.sens);
    if (elStickSel) elStickSel.value = on ? '1' : '0';
    if (elStickBtn) elStickBtn.setAttribute('aria-pressed', String(on));
  }
  function setStick(on) { prefs.stick = !!on; savePrefs(prefs); syncUi(); }
  function setLookMode(m) { prefs.look = m === 'drag' ? 'drag' : 'move'; lockFailed = 0; if (prefs.look === 'drag') releaseLock(); savePrefs(prefs); syncUi(); }
  if (elLook) elLook.addEventListener('change', () => setLookMode(elLook.value));
  if (elSens) elSens.addEventListener('input', () => { prefs.sens = parseFloat(elSens.value) || 1; savePrefs(prefs); });
  if (elStickSel) elStickSel.addEventListener('change', () => setStick(elStickSel.value === '1'));
  if (elStickBtn) elStickBtn.addEventListener('click', e => { e.stopPropagation(); setStick(!stickWanted()); stage.focus({ preventScroll: true }); });
  window.addEventListener('keydown', e => {
    if (/^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) return;
    if (e.code === 'KeyJ' && !e.repeat) setStick(!stickWanted());
  });
  syncUi();

  /* ---- world queries ---- */
  const wetDepth = (x, z) => (!water || (house.layer && house.layer.active) || (house.deckAt && house.deckAt(x, z))) ? 0 : water.depthAt(x, z);   // decks / the bridge keep your feet dry
  /* walls, furniture, tree trunks, park props: axis-aligned boxes, tested per axis so you slide along them; very deep water is a soft wall */
  const blocked = (x, z) => (house.layer && house.layer.active) ? house.layer.blocked(x, z) :      // under the mountain only the cave counts
    house.colliders.some(c => x > c.x0 - RADIUS && x < c.x1 + RADIUS && z > c.z0 - RADIUS && z < c.z1 + RADIUS) || (wetDepth(x, z) > MAX_DEPTH && lakeFQ(x, z) >= 1)
    || (house.tooSteep ? house.tooSteep(player.x, player.z, x, z) : false)           // the mountain: use the trail
    || (house.blockedAt ? house.blockedAt(x, z, player.y - EYE) : false);          // multi-storey buildings: boxes with a height range
  const groundAt = (x, z, hint) => { const f = house.floorAt(x, z, hint !== undefined ? hint : player.y - EYE); return f !== null ? f : terrainH(x, z); };   // `hint` = where the feet are (the mall has three floors)

  /* ---- camera kicks (a short dip + roll when a foot hits the water) ---- */
  const kicks = [];
  function kick(power, side = 1) { kicks.push({ a: clamp(power, 0, 1.6), t: 0, side }); if (kicks.length > 4) kicks.shift(); }

  const swimV = { x: 0, z: 0 };                                          // swimming has momentum: you glide into turns and stops
  let lastStep = 0, quiet = 0.35, px = player.x, pz = player.z, stepSide = 1;
  function emit(type, power, fx, fz) {
    if (!onWater || quiet > 0) return;
    const y = water ? water.surfaceY(fx, fz) : 0;
    onWater({ type, x: fx, z: fz, y, depth: player.depth, power, run: player.running, speed: player.speed });
  }

  function update(dt) {
    const sm = Math.hypot(stick.x, stick.y), sk = sm < 0.1 ? 0 : (sm - 0.1) / 0.9 / sm;      // small dead zone, then a smooth analog ramp
    const sx = stick.x * sk, sy = stick.y * sk;
    const fwd = frozen ? 0 : (keys.has('KeyW') || keys.has('ArrowUp') ? 1 : 0) - (keys.has('KeyS') || keys.has('ArrowDown') ? 1 : 0) - sy;
    const str = frozen ? 0 : (keys.has('KeyD') || keys.has('ArrowRight') ? 1 : 0) - (keys.has('KeyA') || keys.has('ArrowLeft') ? 1 : 0) + sx;
    const mag = Math.hypot(fwd, str);
    const run = runLock || keys.has('ShiftLeft') || keys.has('ShiftRight') || sm > 0.9;   // toggle, Shift, or push the stick all the way
    quiet = Math.max(0, quiet - dt);

    const depth = wetDepth(player.x, player.z), wade = smooth(0.03, 0.9, depth);
    const goal = (run ? RUN_SPEED : WALK_SPEED) * (1 - 0.45 * wade);               // water drags at your legs
    curSpeed += (goal - curSpeed) * Math.min(1, dt * 6);                          // ease between walking and running
    const swimming = depth > SWIM_DEPTH, speed = swimming ? (run ? SWIM_FAST : SWIM_SPEED) : curSpeed;
    const n = mag > 1 ? 1 / mag : 1, f = fwd * n, s = str * n;
    const my = yaw + viewOffset;                                                     // movement is relative to what the camera shows: any direction
    let vx = mag > 0.001 ? (-Math.sin(my) * f + Math.cos(my) * s) * speed : 0;
    let vz = mag > 0.001 ? (-Math.cos(my) * f - Math.sin(my) * s) * speed : 0;
    if (swimming && !frozen) {
      const k = Math.min(1, dt * (mag > 0.001 ? 4.5 : 2.2));
      swimV.x += (vx - swimV.x) * k; swimV.z += (vz - swimV.z) * k; vx = swimV.x; vz = swimV.z;
    } else { swimV.x = vx; swimV.z = vz; }
    if (Math.hypot(vx, vz) > 0.02) {
      const ox = player.x, oz = player.z;
      if (!blocked(player.x + vx * dt, player.z)) player.x += vx * dt; else swimV.x = 0;
      if (!blocked(player.x, player.z + vz * dt)) player.z += vz * dt; else swimV.z = 0;
      if (Math.hypot(player.x - ox, player.z - oz) > 1e-4) player.bob += dt * speed * (swimming ? 1.5 : 2.4);       // steps / strokes only count while you actually move
    }
    /* escalators (and anything else that carries you): the world says how far you are moved this frame */
    if (house.drift) { const d = house.drift(player.x, player.z, player.y - EYE, dt); if (d) { if (!blocked(player.x + d.dx, player.z)) player.x += d.dx; if (!blocked(player.x, player.z + d.dz)) player.z += d.dz; } }
    player.x = clamp(player.x, -HALF + 14, HALF - 14);
    player.z = clamp(player.z, -HALF + 14, HALF - 14);

    /* actual speed over ground (smoothed) and facing */
    const moved = Math.hypot(player.x - px, player.z - pz) / Math.max(dt, 1e-4); px = player.x; pz = player.z;
    player.speed += (Math.min(moved, 12) - player.speed) * Math.min(1, dt * 10);
    player.running = run && mag > 0.001;
    runAmt += ((player.running ? 1 : 0) - runAmt) * Math.min(1, dt * 5);
    { const base = camera.userData.baseFov || camera.fov, t = base + 5 * runAmt; if (Math.abs(camera.fov - t) > 0.05) { camera.fov = t; camera.updateProjectionMatrix(); } }

    /* ---- water events ---- */
    const d2 = wetDepth(player.x, player.z), nowIn = d2 > 0.05;
    player.depth = d2; player.wade = smooth(0.03, 0.9, d2);
    const fxF = -Math.sin(yaw), fzF = -Math.cos(yaw), fxR = Math.cos(yaw), fzR = -Math.sin(yaw);
    const ahead = 0.42 + 0.25 * Math.min(1, player.speed / 6);                    // the foot lands a little in front of you
    const footX = player.x + fxF * ahead, footZ = player.z + fzF * ahead;
    const stepIdx = Math.floor(player.bob / Math.PI);
    if (nowIn && !player.inWater) {
      const p = clamp(0.55 + 0.6 * (player.speed / 7.5), 0.5, 1.25);
      emit('enter', p, footX, footZ); if (quiet <= 0) kick(p * 0.9, stepSide);
    } else if (!nowIn && player.inWater) {
      emit('exit', 0.45, player.x, player.z);
    } else if (nowIn && stepIdx !== lastStep) {
      stepSide = -stepSide;
      const p = clamp(0.32 + 0.5 * (player.speed / 7.5) + 0.2 * player.wade, 0.3, 1.0);
      emit('step', p, footX + fxR * 0.16 * stepSide, footZ + fzR * 0.16 * stepSide);
      if (quiet <= 0) kick(p * 0.38, stepSide);
    }
    lastStep = stepIdx; player.inWater = nowIn;

    /* ---- camera ---- */
    const bob = Math.sin(player.bob) * (0.035 - 0.012 * player.wade) * Math.min(1, mag);
    const targetY = groundAt(player.x, player.z) + EYE + bob - 0.11 * player.wade;
    player.y += (targetY - player.y) * Math.min(1, dt * 12);
    let dip = 0, roll = 0;
    for (let i = kicks.length - 1; i >= 0; i--) {
      const k = kicks[i]; k.t += dt;
      const e = 7 * Math.E * k.t * Math.exp(-7 * k.t) * k.a;                       // 0 -> 1 -> 0 hump peaking at ~0.14 s
      dip += e; roll += e * k.side;
      if (k.t > 1.2) kicks.splice(i, 1);
    }
    camera.position.set(player.x, player.y - 0.07 * dip, player.z);
    camera.rotation.y = yaw;
    camera.rotation.x = pitch - 0.035 * dip;
    camera.rotation.z = 0.018 * roll;
  }

  function toggleRun(force) { runLock = force === undefined ? !runLock : !!force; if (onRunChange) onRunChange(runLock); return runLock; }
  return {
    player, coarse, update, kick, toggleRun,
    get viewOffset() { return viewOffset; }, set viewOffset(v) { viewOffset = v || 0; }, get runLock() { return runLock; },
    prefs, setStick, setLookMode, requestLock, releaseLock, get locked() { return locked; }, get stickOn() { return stickWanted(); },
    setFrozen(f) { frozen = !!f; if (f) { keys.clear(); stick.x = stick.y = 0; } },
    blockedXZ: (x, z) => blocked(x, z), groundAt: (x, z, hint) => groundAt(x, z, hint), groundAtPlayer: () => groundAt(player.x, player.z),
    setLook(y, p) { yaw = y; pitch = p; camera.rotation.y = yaw; camera.rotation.x = pitch; },
    teleport(x, z, feetY) { player.x = x; player.z = z; px = x; pz = z; player.inWater = wetDepth(x, z) > 0.05; quiet = 0.4; player.y = groundAt(x, z, feetY !== undefined ? feetY : terrainH(x, z)) + EYE; },
    get yaw() { return yaw; }, get pitch() { return pitch; }
  };
}
