/* ==========================================================================
   actions.js — things to DO.

   - "Use" button (key Z) on whatever is next to you: chairs, sofas, beds, loungers, bar, reception, gym, spa, braai, coffee, fountain, water...
   - Actions menu (key L): emotes, sit / lie / push-ups anywhere, fish, throw a stone, take a photo, friends online (go to them), my room.
   - Near a friend: high five, hug, wave.     - Space jumps.     - Deep water: you swim.
   Moving ends whatever you are doing. The pose number is published with your position (pose.js), so friends see it.
   While you sit or lie, only your BODY moves onto the seat; you (the walker) stay where you were, so furniture can never trap you.
   Anything that came from another player is put on screen with textContent only.
   ========================================================================== */
import { POSE } from './pose.js';
import { EYE } from './config.js';

const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const pick = a => a[(Math.random() * a.length) | 0];
const FISH = ['a kapenta (tiny, but it counts)', 'a Bangweulu bream, a beauty', 'a catfish with a serious moustache', 'a tiger fish with more teeth than manners', 'a squeaker catfish, and it is squeaking at you', 'one old flip-flop', 'nothing but vibes'];
const BOOKING_KEY = 'chilozworld.room.v1';

export function createActions({ stage, controls, avatar, water, hotel, coffeeAt, net, remote, acct, audio, onSplash, renderPhoto, setClock, isShared, whereIs, openChat, onCatch: onCatchInit = null }) {
  let onCatch = onCatchInit;                       // Phase 3: shops.js sets it (setOnCatch) once the bag exists
  let cur = null;                                   // { code, label, anchor: {x,y,z,yaw} | null, at: {x,z}, until, cool }
  let swimming = false, near = null, nearFriend = null, scan = 0, t = 0, roomsCache = {}, offRooms = null;

  /* ---------- styles + elements ---------- */
  const css = el('style'); css.textContent = `
  .act-use,.act-friend{position:absolute;left:50%;transform:translateX(-50%);z-index:31;display:flex;gap:8px;justify-content:center}
  .act-use{bottom:calc(146px + env(safe-area-inset-bottom,0px))}.act-friend{bottom:calc(198px + env(safe-area-inset-bottom,0px))}
  .act-pill{min-height:44px;padding:8px 16px;border-radius:999px;border:1px solid var(--line);background:rgba(10,14,26,.84);color:var(--ink);font:600 14px var(--font-ui);cursor:pointer;white-space:nowrap}
  .act-pill:hover,.act-pill:focus-visible{background:rgba(255,179,92,.92);color:#1a1208;outline:none}
  #actBtn{position:absolute;right:calc(16px + env(safe-area-inset-right,0px));bottom:calc(88px + env(safe-area-inset-bottom,0px));z-index:6}
  .act-panel{position:absolute;right:12px;bottom:calc(142px + env(safe-area-inset-bottom,0px));z-index:40;width:min(330px,calc(100% - 24px));max-height:min(62vh,460px);overflow:auto;padding:12px;border-radius:16px;background:rgba(10,14,26,.93);border:1px solid var(--line);color:var(--ink);font:500 13px var(--font-ui)}
  .act-panel h3{margin:10px 0 6px;font-size:12px;letter-spacing:.08em;text-transform:uppercase;opacity:.65}.act-panel h3:first-child{margin-top:0}
  .act-grid{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}
  .act-panel button{min-height:40px;border-radius:10px;border:1px solid var(--line);background:rgba(255,255,255,.07);color:var(--ink);font:600 12.5px var(--font-ui);cursor:pointer}
  .act-panel button:hover,.act-panel button:focus-visible{background:rgba(255,179,92,.3);outline:none}
  .act-row{display:flex;justify-content:space-between;align-items:center;gap:8px;margin:4px 0}.act-row button{min-width:74px}
  .act-toast{position:absolute;left:50%;top:64px;transform:translateX(-50%);z-index:45;max-width:min(440px,calc(100% - 24px));padding:10px 16px;border-radius:14px;background:rgba(10,14,26,.9);border:1px solid var(--line);color:var(--ink);font:600 14px var(--font-ui);text-align:center;pointer-events:none}
  .act-fade{position:absolute;inset:0;z-index:44;background:#05070f;opacity:0;pointer-events:none;transition:opacity 1.1s;display:flex;align-items:center;justify-content:center;color:#ffe9ae;font:700 28px var(--font-ui)}
  [hidden].act-use,[hidden].act-friend,[hidden].act-panel,[hidden].act-toast{display:none}`;
  document.head.appendChild(css);
  const useBox = el('div', 'act-use'), friendBox = el('div', 'act-friend'), toastEl = el('div', 'act-toast'), fade = el('div', 'act-fade');
  const panel = el('div', 'act-panel'); panel.setAttribute('role', 'dialog'); panel.setAttribute('aria-label', 'Actions');
  const btn = el('button', 'act-pill hud', '★ Actions'); btn.id = 'actBtn'; btn.type = 'button'; btn.title = 'Actions (L)';
  [useBox, friendBox, panel, toastEl].forEach(e => { e.hidden = true; });
  stage.append(useBox, friendBox, panel, toastEl, fade, btn);
  [useBox, friendBox, panel, btn].forEach(e => ['pointerdown', 'click', 'wheel'].forEach(ev => e.addEventListener(ev, x => x.stopPropagation(), { passive: true })));

  let toastTimer = 0;
  function toast(text, secs = 3.2) { toastEl.textContent = text; toastEl.hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { toastEl.hidden = true; }, secs * 1000); }
  const pill = (label, fn) => { const b = el('button', 'act-pill', label); b.type = 'button'; b.addEventListener('click', () => { fn(); stage.focus({ preventScroll: true }); }); return b; };

  /* ---------- doing something ---------- */
  const feet = () => controls.player.y - EYE;
  function stop() { cur = null; useShown = ''; }
  /* the follow camera sits at anchor + (sin yaw, cos yaw) * distance: take the first three-quarter angle with room for it,
     otherwise whichever angle has the most, so a wall or umbrella pole never squashes the view into the back of your head */
  function clearestView(a) {
    let best = a.yaw + 0.55, room = -1;
    for (const off of [0.55, -0.55, 1.2, -1.2, 0, 2.0, -2.0, Math.PI]) {
      const y = a.yaw + off, sx = Math.sin(y), cz = Math.cos(y);
      let d = 1.9; while (d < 3.6 && !controls.blockedXZ(a.x + sx * d, a.z + cz * d)) d += 0.25;
      if (d >= 3.6) return y;
      if (d > room) { room = d; best = y; }
    }
    return best;
  }
  /* code: pose number. o: { anchor, secs, label, then } */
  function perform(code, o = {}) {
    const p = controls.player;
    cur = { code, anchor: o.anchor || null, at: { x: p.x, z: p.z }, until: o.secs ? t + o.secs : 0, then: o.then || null, started: t };
    if (o.label) toast(o.label);
    /* moved onto a seat, bed or lounger: swing the view round to a three-quarter look at yourself (eye view: look where you face) */
    const a = o.anchor;
    if (a && Math.hypot(a.x - p.x, a.z - p.z) > 0.3) {
      if (avatar.cam === 'eye') controls.setLook(a.yaw + Math.PI, code === POSE.lie ? 0.15 : -0.1);
      else controls.setLook(clearestView(a), code === POSE.lie ? -0.42 : -0.1);          // seated: look level, under umbrellas and canopies
    }
    closePanel(); useShown = '';
  }
  function jump() { if (!swimming && (!cur || !cur.anchor)) perform(POSE.jump, { secs: 0.6 }); }

  /* a small chooser (drinks, food, rooms) in the same panel */
  function choose(title, options) {
    panel.replaceChildren(el('h3', null, title));
    options.forEach(([label, fn]) => { const b = el('button', null, label); b.type = 'button'; b.style.cssText = 'display:block;width:100%;margin:4px 0'; b.addEventListener('click', () => { closePanel(); fn(); stage.focus({ preventScroll: true }); }); panel.appendChild(b); });
    const c = el('button', null, 'Never mind'); c.type = 'button'; c.style.cssText = 'display:block;width:100%;margin-top:8px;opacity:.7'; c.addEventListener('click', closePanel); panel.appendChild(c);
    panel.hidden = false; controls.releaseLock();
  }
  const closePanel = () => { panel.hidden = true; };

  /* ---------- sleep ---------- */
  function sleepIn(anchor) {
    perform(POSE.lie, { anchor });
    choose('Comfy. Now what?', [
      [isShared() ? 'Take a nap (online time keeps running)' : 'Sleep until morning', () => {
        fade.textContent = 'Zzz…'; fade.style.opacity = '1';
        setTimeout(() => { if (!isShared()) setClock(6.5); fade.textContent = isShared() ? 'That was a good nap.' : 'Good morning!'; setTimeout(() => { fade.style.opacity = '0'; setTimeout(() => { fade.textContent = ''; }, 1200); }, 900); }, 2600);
      }],
      ['Just lie here', () => {}]
    ]);
  }

  /* ---------- hotel rooms ---------- */
  const myName = () => (acct && acct.online && acct.profile && acct.profile.name) || 'You';
  const myUid = () => (acct && acct.online && net.user && net.user.uid) || 'solo';
  const localRoom = () => { try { return localStorage.getItem(BOOKING_KEY) || null; } catch (_) { return null; } };
  const keepLocal = id => { try { if (id) localStorage.setItem(BOOKING_KEY, id); else localStorage.removeItem(BOOKING_KEY); } catch (_) {} };
  function myRoom() {
    if (acct && acct.online) { const mine = Object.keys(roomsCache).find(k => roomsCache[k] && roomsCache[k].uid === myUid()); return mine || null; }
    return localRoom();
  }
  function watchRooms() {
    if (offRooms || !acct || !acct.online || !net.onRooms) return;
    offRooms = net.onRooms(v => { roomsCache = v || {}; hotel.setGuests(roomsCache); });
  }
  async function book(room) {
    const old = myRoom();
    if (acct && acct.online) {
      try {
        if (old && old !== room.id) await net.leaveRoom(old);
        await net.bookRoom(room.id, myName());
      } catch (e) { console.warn('[rooms]', e); toast('The booking was refused. Someone else may have it, or the new database rules are not deployed yet.', 5); return; }
    } else { keepLocal(room.id); hotel.setGuests({ [room.id]: { name: myName(), uid: 'solo' } }); }
    toast('Room ' + room.name + ' is yours, ' + myName() + '. Find it from the Actions menu.', 5);
  }
  async function checkOut() {
    const old = myRoom(); if (!old) return;
    try { if (acct && acct.online) await net.leaveRoom(old); else { keepLocal(null); hotel.setGuests({}); } toast('Checked out. Come again!'); } catch (e) { console.warn('[rooms]', e); toast('Could not check out just now.'); }
  }
  function goToRoom() {
    const r = hotel.rooms.find(x => x.id === myRoom()); if (!r) return;
    stop(); controls.teleport(r.x, r.z, r.y); controls.setLook(r.yaw, -0.08); closePanel();
  }
  function reception() {
    const mine = myRoom();
    const free = hotel.rooms.filter(r => !roomsCache[r.id] || roomsCache[r.id].uid === myUid());
    const some = free.filter(r => r.id.startsWith('r1') || r.id.startsWith('r2')).filter(r => /0[1-9]|10/.test(r.id.slice(2))).filter((_, i) => i % 2 === 0).slice(0, 8).concat(free.filter(r => r.id === 'pres'));
    const opts = some.map(r => ['Book ' + r.name, () => book(r)]);
    if (mine) opts.unshift(['Go to my room', goToRoom], ['Check out', checkOut]);
    opts.push(['Ring the bell', () => { audio && audio.click && audio.click(); toast('DING! "Welcome to the JOKACHI Grand!"'); }]);
    choose('Reception', opts);
  }

  /* ---------- fishing, stones, photos ---------- */
  function waterAhead() {
    const p = controls.player, fx = -Math.sin(controls.yaw), fz = -Math.cos(controls.yaw);
    for (let d = 1.2; d <= 5; d += 0.6) { const x = p.x + fx * d, z = p.z + fz * d; if (water.depthAt(x, z) > 0.25) return { x, z, yaw: Math.atan2(fx, fz) }; }
    return null;
  }
  function fish() {
    const w = waterAhead(); if (!w) { toast('Face some water first. Fish don\'t live in the grass.'); return; }
    const p = controls.player;
    perform(POSE.fish, { anchor: { x: p.x, y: feet(), z: p.z, yaw: w.yaw }, secs: 6 + Math.random() * 6, label: 'Line in. Patience…', then: () => { const i = (Math.random() * FISH.length) | 0; toast('You caught ' + FISH[i] + '!', 4.5); if (onCatch) try { onCatch(i, FISH[i]); } catch (e) { console.warn('[catch]', e); } } });
  }
  function stone() {
    const w = waterAhead(); if (!w) { toast('Face some water to throw a stone.'); return; }
    const p = controls.player, dx = Math.sin(w.yaw), dz = Math.cos(w.yaw);
    perform(POSE.throw, { anchor: { x: p.x, y: feet(), z: p.z, yaw: w.yaw }, secs: 0.95 });
    let n = 0; const skips = 2 + ((Math.random() * 5) | 0);
    for (let i = 0; i < skips; i++) { const d = 3 + i * 1.5 - i * i * 0.07, x = p.x + dx * d, z = p.z + dz * d; if (water.depthAt(x, z) > 0.05) { n++; setTimeout(() => onSplash({ type: 'step', x, z, y: water.surfaceY(x, z), depth: 0.3, power: 0.8 - i * 0.08, run: false, speed: 2 }), 650 + i * 230); } }
    setTimeout(() => toast(n ? n + (n === 1 ? ' skip. Weak.' : ' skips!') : 'It sank like your last excuse.'), 700 + skips * 240);
  }
  function photo() {
    const p = controls.player;
    perform(POSE.photo, { anchor: { x: p.x, y: feet(), z: p.z, yaw: avatar.heading }, secs: 2 });
    setTimeout(() => {
      try {
        const a = document.createElement('a'); a.href = renderPhoto(); a.download = 'chiloz-world-' + new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-') + '.png';
        document.body.appendChild(a); a.click(); a.remove(); toast('Photo saved to your downloads.');
      } catch (e) { console.warn('[photo]', e); toast('The photo could not be saved on this device.'); }
    }, 350);
  }

  /* ---------- what a hotspot does ---------- */
  const here = yaw => ({ x: controls.player.x, y: feet(), z: controls.player.z, yaw: yaw !== undefined ? yaw : avatar.heading });
  const DO = {
    sit: s => perform(POSE.sit, { anchor: s.seat }),
    dine: s => choose('Menu', ['Nshima and chicken', 'Nshima and Bangweulu bream', 'Ifisashi and rice', 'Chikanda platter', 'Just sit'].map(f => [f, () => { if (f === 'Just sit') perform(POSE.sit, { anchor: s.seat }); else perform(POSE.eat, { anchor: { ...s.seat, y: s.seat.y - 0.2 }, secs: 20, label: f + '. Enjoy!', then: () => perform(POSE.sit, { anchor: s.seat }) }); }])),
    sleep: s => sleepIn(s.seat),
    lounge: s => perform(POSE.lie, { anchor: s.seat, label: 'Sunbathing. Very busy, do not disturb.' }),
    reception,
    bar: s => choose('Bar', ['Munkoyo', 'Maheu', 'Mango juice', 'Ice water'].map(d => [d, () => perform(POSE.drink, { anchor: s.seat ? { ...s.seat, y: s.seat.y - 0.2 } : here(), secs: 14, label: 'One ' + d.toLowerCase() + ', coming up.' })])),
    coffee: () => choose('The Daily Cup', ['Coffee', 'Hot chocolate', 'Rooibos tea'].map(d => [d, () => perform(POSE.drink, { anchor: here(), secs: 14, label: d + ' in hand.' })])),
    run: s => perform(POSE.jog, { anchor: s.seat, label: 'Treadmill. Going nowhere, fast.' }),
    lift: s => perform(POSE.weights, { anchor: s.seat, label: 'Lifting. Grunt responsibly.' }),
    massage: s => perform(POSE.lie, { anchor: s.seat, label: 'Spa massage. Your shoulders just filed a thank-you letter.' }),
    soak: s => perform(POSE.soak, { anchor: s.seat, label: 'Soaking. Aaah.' }),
    read: s => perform(POSE.read, { anchor: s.seat || here(), label: 'Reading. Look at you, all educated.' }),
    cook: s => perform(POSE.eat, { anchor: here(s.face), secs: 10, label: 'Turning the meat…', then: () => toast('Braai is ready. Smells illegal.') }),
    warm: s => perform(POSE.sit, { anchor: s.seat, label: 'Warming up by the fire.' }),
    wish: s => perform(POSE.throw, { anchor: here(Math.atan2(s.x - controls.player.x, s.z - controls.player.z)), secs: 0.95, label: pick(['Wish made: pass final year.', 'Wish made: more money, fewer bugs.', 'Wish made. The fountain says "we will see".']) }),
    shop: () => choose('Gift shop', ['Samfya postcard', 'JOKACHI cap', 'Carved fish', 'Chitenge'].map(g => [g, () => perform(POSE.cheer, { secs: 2.5, label: 'One ' + g + ' for you. No receipt, no problem.' })])),
    play: () => perform(POSE.throw, { anchor: here(), secs: 4, label: 'Serving like a champion. Allegedly.' }),
    meet: s => perform(POSE.sit, { anchor: s.seat, label: 'In a meeting that could have been a WhatsApp message.' })
  };
  let ext = false;                                  // interact.js (the Universal Interaction Framework) draws the prompt and picks the target
  const interact = () => { if (cur && cur.anchor) { stop(); return; } if (!ext && near) DO[near.kind](near); };
  const useSpot = s => { if (DO[s.kind]) DO[s.kind](s); };
  const spots = () => hotel.spots.concat(coffeeAt);

  /* ---------- friends ---------- */
  function toFriend(uid) {
    const f = remote.list().find(r => r.uid === uid); if (!f) { toast('They just left.'); return; }
    stop(); const x = f.x + 1.2, z = f.z + 0.4; controls.teleport(x, z, f.y); controls.setLook(Math.atan2(x - f.x, z - f.z), -0.05); closePanel(); toast('You found ' + (f.name || 'your friend') + '.');
  }
  function withFriend(code, f, words) {
    const p = controls.player;
    perform(code, { anchor: { x: p.x, y: feet(), z: p.z, yaw: Math.atan2(f.x - p.x, f.z - p.z) }, secs: 3, label: words });
  }

  /* ---------- the menu ---------- */
  const EMOTES = [['Wave', POSE.wave, 3], ['Dance', POSE.dance, 0], ['Jump', POSE.jump, 2], ['Clap', POSE.clap, 4], ['Cheer', POSE.cheer, 4], ['Bow', POSE.bow, 2.6], ['Point', POSE.point, 4], ['Laugh', POSE.laugh, 4], ['Yes', POSE.nod, 2], ['No', POSE.shake, 2], ['Sit down', POSE.sitground, 0], ['Lie down', POSE.lie, 0], ['Meditate', POSE.meditate, 0], ['Push-ups', POSE.pushup, 0], ['Read', POSE.read, 0]];
  function openPanel() {
    panel.replaceChildren(el('h3', null, 'Do something'));
    const grid = el('div', 'act-grid');
    const add = (label, fn) => { const b = el('button', null, label); b.type = 'button'; b.addEventListener('click', () => { fn(); stage.focus({ preventScroll: true }); }); grid.appendChild(b); };
    EMOTES.forEach(([n, code, secs]) => add(n, () => perform(code, { secs })));
    add('Fish', fish); add('Throw stone', stone); add('Take photo', photo);
    panel.appendChild(grid);
    panel.appendChild(el('h3', null, 'Friends online'));
    const friends = acct && acct.online ? remote.list() : [];
    if (!acct || !acct.online) panel.appendChild(el('div', null, 'Sign in (or play as a guest) to meet people.'));
    else if (!friends.length) panel.appendChild(el('div', null, 'Nobody else is here yet.'));
    friends.slice(0, 12).forEach(f => {
      const row = el('div', 'act-row'); row.appendChild(el('span', null, (f.name || 'Someone') + ' · ' + Math.round(Math.hypot(f.x - controls.player.x, f.z - controls.player.z)) + ' m'));
      const go = el('button', null, 'Go to'); go.type = 'button'; go.addEventListener('click', () => toFriend(f.uid)); row.appendChild(go); panel.appendChild(row);
    });
    if (acct && acct.online) { const b = el('button', null, 'Say something (Enter)'); b.type = 'button'; b.style.width = '100%'; b.addEventListener('click', () => { closePanel(); openChat(); }); panel.appendChild(b); }
    if (myRoom()) { panel.appendChild(el('h3', null, 'My hotel room')); const row = el('div', 'act-row'); const g = el('button', null, 'Go to room'); g.type = 'button'; g.addEventListener('click', goToRoom); const c = el('button', null, 'Check out'); c.type = 'button'; c.addEventListener('click', () => { checkOut(); closePanel(); }); row.append(g, c); panel.appendChild(row); }
    panel.hidden = false; controls.releaseLock();
  }
  btn.addEventListener('click', () => { if (panel.hidden) openPanel(); else closePanel(); });

  window.addEventListener('keydown', e => {
    if (e.repeat || e.ctrlKey || e.metaKey || e.altKey || /^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) return;
    if (e.code === 'KeyZ') interact();
    else if (e.code === 'KeyL') { if (panel.hidden) openPanel(); else closePanel(); }
    else if (e.code === 'Space' && (document.activeElement === stage || document.activeElement === document.body)) { e.preventDefault(); jump(); }
    else if (e.code === 'Escape') closePanel();
  });

  /* ---------- per frame ---------- */
  let useShown = '', friendShown = '';
  function update(dt) {
    t += dt;
    const p = controls.player, fy = feet();
    if (cur) {
      if (Math.hypot(p.x - cur.at.x, p.z - cur.at.z) > 0.25) stop();                                  // walked off (or teleported): done
      else if (cur.until && t >= cur.until) { const then = cur.then; stop(); if (then) then(); }
    }
    /* deep water: swim */
    const depth = water.depthAt(p.x, p.z), surf = depth > 0 ? water.surfaceY(p.x, p.z) : 0;
    swimming = depth > (swimming ? 0.45 : 0.6) && fy < surf + 0.2;
    scan -= dt;
    if (scan <= 0) {
      scan = 0.2; watchRooms();
      if (!(acct && acct.online) && offRooms) { offRooms(); offRooms = null; roomsCache = {}; }
      near = null; let best = 1e9;
      const consider = s => { if (Math.abs(s.y - fy) > 1.2) return; const d = Math.hypot(s.x - p.x, s.z - p.z); if (d < s.r && d < best) { best = d; near = s; } };
      hotel.spots.forEach(consider); coffeeAt.forEach(consider);
      nearFriend = null;
      if (acct && acct.online) for (const f of remote.list()) if (Math.hypot(f.x - p.x, f.z - p.z) < 2.8 && Math.abs(f.y - fy) < 1.5) { nearFriend = f; break; }
      /* the buttons */
      const key = cur && cur.anchor ? 'stop' : near ? near.label : '';
      if (ext) { useBox.hidden = true; useShown = key; } else if (key !== useShown) { useShown = key; useBox.replaceChildren(); if (key === 'stop') useBox.appendChild(pill('Get up (Z)', stop)); else if (key) useBox.appendChild(pill(key + ' (Z)', interact)); useBox.hidden = !key; }
      const fk = nearFriend && !cur ? nearFriend.uid : '';
      if (fk !== friendShown) {
        friendShown = fk; friendBox.replaceChildren(); friendBox.hidden = !fk;
        if (fk) { const f = nearFriend, n = f.name || 'friend'; friendBox.append(pill('High five ' + n, () => withFriend(POSE.highfive, f, 'High five!')), pill('Hug', () => withFriend(POSE.hug, f, 'Big hug.')), pill('Wave', () => perform(POSE.wave, { secs: 3 }))); }
      }
    }
  }

  /* what the body should show right now: null = ordinary walking */
  function pose() {
    if (cur) return { code: cur.code, anchor: cur.anchor };
    if (swimming) { const p = controls.player; return { code: POSE.swim, anchor: { x: p.x, y: water.surfaceY(p.x, p.z), z: p.z, yaw: avatar.heading, free: true, move: Math.min(1, p.speed / 1.6) } }; }
    return null;
  }

  return {
    update, pose, perform, stop, jump, interact, toast, openPanel, closePanel, useSpot, spots, setOnCatch: fn => { onCatch = fn; }, setExternal: on => { ext = !!on; useBox.hidden = true; },
    busy: () => (cur && cur.anchor ? { label: 'Get up', stop } : null), feetY: feet,
    get near() { return near; }, get swimming() { return swimming; }, get current() { return cur ? cur.code : swimming ? POSE.swim : 0; },
    rooms: () => roomsCache, myRoom, book, checkOut, goToRoom, goToFriend: toFriend
  };
}
