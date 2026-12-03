/* ==========================================================================
   jokachitower.js: JOKACHI TOWER at run time. The building itself comes from incoming/JOKACHI_TOWER_ASSET (baked by tools/towerbake.py into
   assets/models/jokachi-tower/); this file only places it, streams it and drives its doors and lift. It does NOT design any room.

     exterior   three LODs of the supplied exterior (LOD0 < 160 m, LOD1 < 380 m, LOD2 beyond), loaded on demand, one drawn at a time
     levels     26 level models (0 ground lobby, 1..24 floors, 25 rooftop). STREAMED: only the level you are on, the ones above and below it and the
                lift's destination exist; everything else is not in memory. Leave the tower and they are all released.
     collision  towercol.js (pure maths, tested by tools/towertest.mjs); this file feeds it the player's actor, the lift car and the door states.
     lift       a physical car in the shaft with an access-filtered button panel; stairs are walked, their doors open for whoever may use them.
     access     toweraccess.js. The owners' floor (24) has no button, no stairs, no surface and no model for anybody who is not Josaphat or Corin,
                and a refused actor found there anyway (a teleport, a stale position) is put back in the ground lobby.
   Frame: tower-local metres, origin = plan centre at ground level, +Z = the main entrance (faces south, onto the court in front of FIN TOWER).
   World = (T.x + lx, TY + y, T.z + lz); the tower is not rotated, so local x/z are world x/z offsets. */
/* global THREE */
import { JOKACHI_TOWER as T } from './layout.js';
import * as A from './toweraccess.js';
import { createTowerCollision, CAR, DOORWAY } from './towercol.js';

const BASE = 'assets/models/jokachi-tower/';
const script = src => new Promise((res, rej) => { const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = () => rej(new Error(src)); document.head.appendChild(s); });
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const NEAR = 120;              // metres from the tower's axis: inside this the ground lobby is kept ready
const FAR = 900;               // a landmark: drawn from almost anywhere
const LIFT_V = 8;              // top speed of the car, m/s
const COL_R = 28.5;            // the tower's own ground

export function createJokachiTower({ scene, terrainH, getActor = () => A.guestActor(), toast = () => {}, eye = 1.6 }) {
  const TY = terrainH(T.x, T.z) + 0.04;
  const group = new THREE.Group(); group.name = 'JOKACHI_TOWER'; group.position.set(T.x, TY, T.z); scene.add(group);
  const status = { meta: false, error: '', exterior: -1, levels: [], tris: 0, loads: 0, unloads: 0, ride: false };
  const col = createTowerCollision();
  let meta = null, loader = null, night = 0, actor = getActor(), actorKey = '';
  const mats = [];                                             // { m, kind, base } for night tuning
  const lv = new Array(A.LEVELS).fill(null);                   // level -> { n, root, doors, state, lastWanted }
  const ext = [null, null, null];                              // LOD groups
  const extState = ['', '', ''];
  const colCache = new Map();
  const lift = { y: 0, at: 0, to: 0, open: 0, vel: 0, hold: 0, car: null, doorL: null, doorR: null, baseL: 0, baseR: 0, riding: false, moving: false };
  const door = { ent: 0, stair: {} };                          // smoothed door openings 0..1

  /* ---------------- access ---------------- */
  const who = () => { actor = getActor() || A.guestActor(); return actor; };
  /* any destination, from any source, passes through here */
  function request(level, via = 'lift') {
    const r = A.requestFloor(who(), level, via);
    if (!r.ok) { if (r.denied) toast('JOKACHI TOWER', r.reason); return r; }
    lift.to = r.level; lift.hold = 0; if (Math.abs(lift.y - A.elevOf(r.level)) < 0.01) lift.open = Math.max(lift.open, 0.001);
    return r;
  }

  /* ---------------- loading ---------------- */
  async function glb(name) {
    if (!loader) { if (!THREE.GLTFLoader) await script('vendor/GLTFLoader.js'); loader = new THREE.GLTFLoader(); }
    return new Promise((res, rej) => { const t = setTimeout(() => rej(new Error('timeout ' + name)), 30000); loader.load(BASE + name, g => { clearTimeout(t); res(g); }, undefined, e => { clearTimeout(t); rej(e); }); });
  }
  const json = async p => { if (colCache.has(p)) return colCache.get(p); const r = await fetch(BASE + p); if (!r.ok) throw new Error(p + ' ' + r.status); const d = await r.json(); colCache.set(p, d); return d; };

  /* Lambert like the rest of the city: cheaper than glTF PBR on a phone, with an emissive lift because the interiors have no lights of their own */
  function convert(root, tag) {
    const done = new Map(); let tris = 0;
    root.traverse(o => {
      if (!o.isMesh) return;
      const m = o.material; tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3;
      let n = done.get(m);
      if (!n) {
        const glass = /Glass/.test(m.name), neon = /Neon|Light_|Hex_Screen/.test(m.name), gold = /Gold/.test(m.name);
        n = new THREE.MeshLambertMaterial({ name: m.name, map: m.map, color: m.color, transparent: m.transparent || glass, opacity: glass ? Math.min(m.opacity, 0.55) : m.opacity, side: m.side });
        const kind = neon ? 'neon' : glass ? 'glass' : gold ? 'gold' : 'wall';
        n.emissive = kind === 'neon' ? (m.emissive && m.emissive.getHex() ? m.emissive.clone() : m.color.clone()) : m.color.clone().multiplyScalar(kind === 'glass' ? 0.25 : 1);
        n.emissiveIntensity = kind === 'neon' ? 1 : 0.3; n.userData.kind = kind;
        mats.push({ m: n, kind, tag }); done.set(m, n);
        m.dispose();
      }
      o.material = n; o.castShadow = false; o.receiveShadow = false;                           // interiors take no shadows: the sun's shadow box is for the outdoors
      o.frustumCulled = true;
    });
    status.tris += tris; return tris;
  }
  function tune() {
    mats.forEach(({ m, kind }) => { m.emissiveIntensity = kind === 'neon' ? 1 : kind === 'glass' ? 0.4 + night * 0.9 : 0.3 + night * 0.35; });
  }
  function release(root, tag) {
    root.traverse(o => { if (o.isMesh) { o.geometry.dispose(); if (o.material && o.material.map) o.material.map.dispose(); } });
    for (let i = mats.length - 1; i >= 0; i--) if (mats[i].tag === tag) { mats[i].m.dispose(); mats.splice(i, 1); }
    if (root.parent) root.parent.remove(root);
  }

  /* ---- exterior LODs ---- */
  async function loadExterior(i) {
    if (extState[i]) return; extState[i] = 'loading';
    try {
      const g = await glb(meta.files[['exterior', 'lod1', 'lod2'][i]]); const root = g.scene; root.name = 'JOKACHI_EXT_LOD' + i;
      convert(root, 'ext' + i); root.visible = false; group.add(root); ext[i] = root; extState[i] = 'ready'; status.exterior = i;
    } catch (e) { extState[i] = ''; console.warn('[jokachi] exterior', i, e); status.error = String(e && e.message || e); }
  }
  function dropExterior(i) { if (!ext[i]) return; release(ext[i], 'ext' + i); ext[i] = null; extState[i] = ''; }

  /* ---- levels ---- */
  const find = (root, suffix) => { let hit = null; root.traverse(o => { if (!hit && o.name.endsWith(suffix)) hit = o; }); return hit; };
  async function loadLevel(n) {
    if (lv[n]) return; const info = meta.levels.find(l => l.n === n); if (!info) return;
    const rec = lv[n] = { n, root: null, doors: null, state: 'loading', wanted: 0 };
    try {
      const [g, data] = await Promise.all([glb(info.glb), json(info.col)]);
      if (lv[n] !== rec) { release(g.scene, 'lv' + n); return; }                      // dropped while loading
      const root = g.scene; root.name = 'JT_LEVEL_' + n; root.position.y = info.elev;
      convert(root, 'lv' + n); group.add(root); tune();
      rec.root = root; rec.state = 'ready';
      rec.doors = { L: find(root, '_ELEV_LANDING_DOOR_L'), R: find(root, '_ELEV_LANDING_DOOR_R'), S: find(root, '_STAIR_DOOR'), EL: find(root, '_ENTRANCE_DOOR_L'), ER: find(root, '_ENTRANCE_DOOR_R') };
      ['L', 'R', 'S', 'EL', 'ER'].forEach(k => { const d = rec.doors[k]; if (d) d.userData.base = d.position.clone(); });
      col.setLevel(n, data); status.loads++;
    } catch (e) { lv[n] = null; console.warn('[jokachi] level', n, e); status.error = String(e && e.message || e); }
  }
  function dropLevel(n) { const rec = lv[n]; if (!rec) return; lv[n] = null; col.dropLevel(n); if (rec.root) release(rec.root, 'lv' + n); status.unloads++; }

  /* ---- lift car ---- */
  async function loadCar() {
    try {
      const g = await glb(meta.files.elevator); const root = g.scene; convert(root, 'car'); group.add(root);
      lift.car = find(root, 'ELEVATOR_CAR') || root; lift.root = root;
      lift.doorL = find(root, 'ELEVATOR_CAR_DOOR_L'); lift.doorR = find(root, 'ELEVATOR_CAR_DOOR_R');
      [lift.doorL, lift.doorR].forEach(d => { if (d) d.userData.base = d.position.clone(); });
      tune();
    } catch (e) { console.warn('[jokachi] lift car', e); }
  }

  /* what levels should exist right now */
  function wanted(p, fy) {
    const set = new Set(), d = Math.hypot(p.x - T.x, p.z - T.z);
    if (d > NEAR) return set;
    const inside = d < COL_R, L = inside ? A.levelAt(fy - TY) : 0, add = n => { if (n >= 0 && n < A.LEVELS && A.mayBe(actor, n)) set.add(n); };
    add(0); add(1);
    if (inside) for (let n = L - 1; n <= L + 1; n++) add(n);
    if (lift.riding || lift.moving || Math.abs(lift.y - A.elevOf(lift.to)) > 0.01) { const c = A.levelAt(lift.y + 0.1); for (let n = c - 1; n <= c + 1; n++) add(n); for (let n = lift.to - 1; n <= lift.to + 1; n++) add(n); }
    return set;
  }
  let tick = 0;
  function stream(p, fy, dt) {
    tick -= dt; if (tick > 0) return; tick = 0.15;
    const want = wanted(p, fy), now = performance.now();
    want.forEach(n => { const r = lv[n]; if (!r) loadLevel(n); else r.wanted = now; });
    lv.forEach((r, n) => { if (r && r.state === 'ready' && !want.has(n) && now - r.wanted > 2500) dropLevel(n); });
    if (!A.mayBe(actor, A.OWNERS_LEVEL) && lv[A.OWNERS_LEVEL]) dropLevel(A.OWNERS_LEVEL);         // the model of the owners' floor is not kept for anybody else
  }

  /* ---------------- per frame ---------------- */
  const sm = (v, to, dt, rate) => v + clamp(to - v, -dt * rate, dt * rate);
  const open01 = k => clamp(k, 0, 1);
  function update(dt, elapsed, player, camPos) {
    if (!meta) return;
    const px = player.x - T.x, pz = player.z - T.z, fyW = player.y - eye, fy = fyW - TY;
    who();
    /* LODs */
    const dc = Math.max(0, Math.hypot(camPos.x - T.x, camPos.z - T.z) - T.radius);
    group.visible = dc < FAR;
    if (group.visible) {
      const want = dc < 160 ? 0 : dc < 380 ? 1 : 2;
      if (dc < 220) loadExterior(0); else if (dc > 300) dropExterior(0);
      if (dc < 520) loadExterior(1); else if (dc > 650) dropExterior(1);
      loadExterior(2);
      const use = ext[want] ? want : ext[want + 1] ? want + 1 : ext[want - 1] ? want - 1 : -1;
      ext.forEach((r, i) => { if (r) r.visible = i === use; });
    }
    /* the car */
    const car = col.st.car, cartX = CAR.cx - px, cartZ = CAR.cz - pz;
    const inCar = px >= CAR.x0 && px <= CAR.x1 && pz >= CAR.z0 && pz <= CAR.z1 && Math.abs(fy - lift.y) < 1.2;
    const nearCar = Math.hypot(cartX, cartZ) < 5.5 && Math.abs(fy - lift.y) < 1.5;
    const tgtY = A.elevOf(lift.to), dist = tgtY - lift.y;
    lift.riding = inCar; lift.moving = Math.abs(dist) > 0.001;
    if (lift.moving) {
      if (lift.open > 0) { lift.open = open01(lift.open - dt * 1.7); lift.vel = 0; }
      else {
        const want = Math.sign(dist) * clamp(Math.sqrt(2 * 3.2 * Math.abs(dist)), 0.7, LIFT_V);
        lift.vel = sm(lift.vel, want, dt, 2.6); const step = lift.vel * dt;
        lift.y = Math.abs(step) >= Math.abs(dist) ? tgtY : lift.y + step;
      }
    } else {
      lift.y = tgtY; lift.at = lift.to; lift.vel = 0;
      lift.hold = (inCar || nearCar) ? 0 : lift.hold + dt;
      const wantOpen = lift.hold < 7;
      lift.open = open01(lift.open + (wantOpen ? dt : -dt) * 1.5);
    }
    const here = A.levelAt(lift.y + 0.1);
    col.setState({ actor, car: { y: lift.y, present: true }, liftOpen: n => !lift.moving && lift.open > 0.7 && n === here,
      stairOpen: n => stairWanted(n, px, pz, fy), entOpen: entWanted(px, pz, fy) });
    if (lift.car) lift.car.position.y = lift.y;
    if (lift.doorL) { lift.doorL.position.x = lift.doorL.userData.base.x - lift.open * 0.9; lift.doorR.position.x = lift.doorR.userData.base.x + lift.open * 0.9; }
    if (inCar) { player.y = TY + lift.y + eye; }                       // the car carries you, however fast it goes
    status.ride = inCar;

    /* doors: smoothed so they swing / slide, not pop */
    door.ent = sm(door.ent, entWanted(px, pz, fy) ? 1 : 0, dt, 1.6);
    lv.forEach(r => {
      if (!r || !r.doors) return; const d = r.doors, n = r.n;
      const o = (!lift.moving && n === here) ? lift.open : 0;
      if (d.L) { d.L.position.x = d.L.userData.base.x - o * 0.9; d.R.position.x = d.R.userData.base.x + o * 0.9; }
      const sw = door.stair[n] = sm(door.stair[n] || 0, stairWanted(n, px, pz, fy) ? 1 : 0, dt, 2.2);
      if (d.S) d.S.rotation.y = -sw * Math.PI * 0.5;                    // swings into the lobby, away from the flights
      if (d.EL) { d.EL.position.x = d.EL.userData.base.x - door.ent * 2.0; d.ER.position.x = d.ER.userData.base.x + door.ent * 2.0; }
    });
    /* nobody is ever left on the owners' floor unless they own it */
    if (!A.mayBe(actor, A.OWNERS_LEVEL) && Math.hypot(px, pz) < COL_R && A.levelAt(fy + 0.3) === A.OWNERS_LEVEL && fy > A.elevOf(A.OWNERS_LEVEL) - 0.6 && !inCar) evict(player, 'floor');
    stream(player, fyW, dt);
    updatePanel(inCar);
  }
  function stairWanted(n, px, pz, fy) {
    const r = lv[n]; if (!r || !r.root) return false;
    const rel = fy - A.elevOf(n); if (Math.abs(rel) > 1.2) return false;
    if (!A.mayBe(actor, n)) return false;
    if (n === A.ROOF && !A.mayBe(actor, A.ROOF - 1)) return false;       // the roof stair door leads down into the owners' floor: locked for everybody else
    return Math.hypot(px - 1.9, pz + 1.2) < 2.3;
  }
  const entWanted = (px, pz, fy) => fy > -0.5 && fy < 3 && Math.abs(px) < 6 && pz > 20 && pz < 33.5;
  /* put a refused actor in front of the lift in the ground lobby */
  function evict(player, why) {
    const ex = meta.elevator.exit_spawn_local;
    player.x = T.x + ex[0]; player.z = T.z + ex[2]; player.y = TY + eye;
    if (api.onEvict) api.onEvict(why);
    toast('JOKACHI TOWER', "The owners' floor is private. Back to the lobby.");
  }

  /* ---------------- the lift panel (a DOM list built for THIS actor: no entry exists for a floor they may not use) ---------------- */
  const panel = document.createElement('div');
  panel.setAttribute('role', 'group'); panel.setAttribute('aria-label', 'Lift buttons'); panel.id = 'jtLiftPanel';
  panel.style.cssText = 'position:fixed;right:max(14px,env(safe-area-inset-right));top:50%;transform:translateY(-50%);z-index:30;display:none;flex-direction:column;gap:6px;align-items:center;padding:10px 8px;border-radius:18px;background:#0b1626ee;border:1px solid #d9b25a;color:#ffe9ae;font:700 12px system-ui,sans-serif;max-height:86vh;overflow:auto';
  ['pointerdown', 'pointerup', 'click', 'touchstart', 'touchend', 'wheel'].forEach(ev => panel.addEventListener(ev, e => e.stopPropagation()));
  document.body.appendChild(panel);
  let panelFor = '', buttons = new Map();
  function buildPanel() {
    const a = who(), key = A.floorsFor(a).map(f => f.level).join(',');
    if (key === panelFor) return; panelFor = key; buttons = new Map(); panel.textContent = '';
    const head = document.createElement('div'); head.textContent = 'JOKACHI LIFT'; head.style.cssText = 'font-size:10px;letter-spacing:.12em;opacity:.8;margin-bottom:2px'; panel.appendChild(head);
    A.floorsFor(a).forEach(f => {                                           // top of the tower first; a refused floor is simply never created
      const b = document.createElement('button'); b.type = 'button'; b.textContent = f.label; b.title = f.name; b.setAttribute('aria-label', f.name);
      b.style.cssText = 'width:42px;height:34px;border-radius:10px;border:2px solid #d9b25a;background:transparent;color:#ffe9ae;font:800 15px system-ui,sans-serif;cursor:pointer';
      b.addEventListener('click', e => { e.stopPropagation(); request(f.level, 'panel'); });
      panel.appendChild(b); buttons.set(f.level, b);
    });
  }
  function updatePanel(inCar) {
    if (!inCar) { if (panel.style.display !== 'none') panel.style.display = 'none'; return; }
    buildPanel(); if (panel.style.display !== 'flex') panel.style.display = 'flex';
    buttons.forEach((b, n) => { const on = n === lift.to; b.style.background = on ? '#d9b25a' : 'transparent'; b.style.color = on ? '#10234a' : '#ffe9ae'; });
  }
  window.addEventListener('keydown', e => {
    if (!lift.riding || e.repeat || /^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) return;
    if (e.code === 'KeyE' && !e.shiftKey) { const n = A.stepFloor(who(), lift.to, 1); if (n !== null) request(n, 'key'); }
    else if (e.code === 'KeyQ') { const n = A.stepFloor(who(), lift.to, -1); if (n !== null) request(n, 'key'); }
  });

  /* ---------------- interactions (the framework in interact.js) ---------------- */
  function attach(I) {
    const defs = new Map(), def = (id, make) => defs.get(id) || (defs.set(id, make()), defs.get(id));
    I.provider({
      id: 'jokachi-tower', group: 'jokachi',
      scan(p) {
        const px = p.x - T.x, pz = p.z - T.z; if (Math.hypot(px, pz) > COL_R) return [];
        const fy = p.y - eye - TY, L = A.levelAt(fy), out = [];
        if (Math.abs(fy - A.elevOf(L)) < 1.3 && A.mayBe(actor, L) && lv[L]) {
          out.push(def('call' + L, () => ({
            id: 'jt-call-' + L, kind: 'lift', name: 'Lift · ' + A.nameOf(L), pos: { x: T.x - 0.65, y: TY + A.elevOf(L), z: T.z - 1.0 }, r: 1.9, floorTol: 1.6, los: false,
            actions: [{ id: 'call', label: 'Call lift', key: 'primary', can: () => (A.requestFloor(who(), L, 'call').ok ? true : 'Not available.'), run: () => { request(L, 'call'); } }]
          })));
        }
        if (lift.riding) {
          out.push(def('ride', () => ({
            id: 'jt-ride', kind: 'lift', name: 'JOKACHI lift', pos: () => ({ x: T.x + CAR.cx, y: TY + lift.y, z: T.z + CAR.cz }), r: 3, floorTol: 2, los: false,
            actions: [
              { id: 'up', label: 'Up', key: 'primary', can: () => (A.stepFloor(who(), lift.to, 1) !== null ? true : 'Top floor.'), run: () => { const n = A.stepFloor(who(), lift.to, 1); if (n !== null) request(n, 'key'); } },
              { id: 'down', label: 'Down', key: 'secondary', can: () => (A.stepFloor(who(), lift.to, -1) !== null ? true : 'Ground floor.'), run: () => { const n = A.stepFloor(who(), lift.to, -1); if (n !== null) request(n, 'key'); } }
            ]
          })));
        }
        return out;
      }
    });
  }

  /* ---------------- boot ---------------- */
  const ready = (async () => {
    meta = await json('tower_v1.json'); status.meta = true;
    col.setExterior(await json(meta.files.ext_col));
    await loadCar();
  })().catch(e => { status.error = String(e && e.message || e); console.warn('[jokachi] off', e); meta = null; });

  const api = {
    group, ready, col, lift, attach, request, TY, T, onEvict: null,
    setNight(n) { night = n; tune(); },
    blockedAt: (x, z, fy) => meta ? col.blocked(x - T.x, z - T.z, fy - TY) === true : false,
    floorAt: (x, z, fy) => { if (!meta) return null; const f = col.floorAt(x - T.x, z - T.z, fy - TY); return f === undefined ? null : f + TY; },
    where(x, z, fy) {
      if (!meta) return ''; const lx = x - T.x, lz = z - T.z, f = fy - TY;
      if (lx * lx + lz * lz > 26.5 * 26.5 || f < -0.5) return '';
      return A.nameOf(A.levelAt(f + 0.2)).toUpperCase().replace('GROUND LOBBY', 'GROUND LOBBY');
    },
    inside: (x, z) => meta && (x - T.x) ** 2 + (z - T.z) ** 2 < 26.5 * 26.5,
    footprint: () => ({ x: T.x, z: T.z, r: 29 }),
    stats: () => Object.assign({}, status, { loaded: col.loaded(), tris: Math.round(status.tris), lift: { y: lift.y, to: lift.to, open: lift.open } }),
    update, name: 'JOKACHI TOWER'
  };
  return api;
}
