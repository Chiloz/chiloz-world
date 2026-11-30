/* underworld.js — what is behind the three cave mouths. It is its own THREE.Scene: walking into a mouth fades to black,
   the surface stops being drawn and you are under the mountain; the glowing arch takes you back. Positions stay normal
   world x / z (under the mountain's footprint) with a negative height, so the minimap and multiplayer keep working.
   Maps and flavour are in cavemaps.js, props come from assets/models/caves_v1 (tools/packcaves.py).
   Built per cave on first entry. ?q / quality tiers need nothing here: one cave is a few dozen draw calls. */
/* global THREE */
import { mulberry32, TAU, EYE, clamp, smooth } from './config.js';
import { CAVE_SITES, CAVE_DEPTH, caveToWorld, caveLocal } from './wilds.js';
import { FALLS, LAKE_F } from './config.js';
import { CAVES, CELL, CORRIDOR_H } from './cavemaps.js';
import { createCaveSounds } from './cavesounds.js';

const LIGHTS = 5, RADIUS = 0.45, KEY = 'chiloz.caveRooms';
/* how dark it is down here: turn AMBIENT / TORCH up if a cave is too hard to see on a dim screen */
const AMBIENT = 0.48, TORCH = 0.72, LAMPS = 0.82, MIST = 1.2;
const hash = (x, y, z) => { const s = Math.sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453; return s - Math.floor(s); };
function noise(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z), s = t => t * t * (3 - 2 * t), fx = s(x - ix), fy = s(y - iy), fz = s(z - iz);
  const m = (a, b, t) => a + (b - a) * t, h = (i, j, k) => hash(ix + i, iy + j, iz + k);
  return m(m(m(h(0, 0, 0), h(1, 0, 0), fx), m(h(0, 1, 0), h(1, 1, 0), fx), fy), m(m(h(0, 0, 1), h(1, 0, 1), fx), m(h(0, 1, 1), h(1, 1, 1), fx), fy), fz);
}
const dot = (() => { let t; return () => { if (t) return t; const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'), r = g.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, 'rgba(255,255,255,1)'); r.addColorStop(0.35, 'rgba(255,255,255,0.55)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, 64, 64); t = new THREE.CanvasTexture(c); return t; }; })();

export function createUnderworld({ surface, camera, controls, audio, movers, onChange }) {
  const scene = new THREE.Scene(); scene.name = 'underworld';
  scene.background = new THREE.Color(0x030304); scene.fog = new THREE.FogExp2(0x030304, 0.045);
  const hemi = new THREE.HemisphereLight(0x556070, 0x1a1410, 0.5); scene.add(hemi);
  const torch = new THREE.PointLight(0xffc27a, 1.1, 20, 1.5); scene.add(torch);
  const pool = Array.from({ length: LIGHTS }, () => { const l = new THREE.PointLight(0xffffff, 0, 12, 1.6); scene.add(l); return l; });
  const sounds = createCaveSounds(audio);
  const realTeleport = controls.teleport.bind(controls);

  /* ---------- black fade + room title ---------- */
  const el = (css, parent = document.body) => { const d = document.createElement('div'); d.style.cssText = css; parent.appendChild(d); return d; };
  const fade = el('position:fixed;inset:0;background:#000;opacity:0;pointer-events:none;z-index:40;transition:opacity .45s');
  const title = el('position:fixed;left:50%;top:max(10px,9vh);transform:translateX(-50%);width:min(62vw,560px);text-align:center;pointer-events:none;z-index:41;opacity:0;transition:opacity 1s;color:#efe6d2;text-shadow:0 2px 12px #000;font-family:Georgia,serif');
  title.setAttribute('role', 'status');
  const tName = el('font-size:clamp(20px,min(5.4vw,7.5vh),34px);letter-spacing:.04em', title), tLine = el('font-size:clamp(13px,min(3.4vw,4.4vh),17px);font-style:italic;opacity:.85;margin-top:6px', title), tCount = el('font-size:13px;opacity:.6;margin-top:6px;font-family:system-ui,sans-serif', title);
  let titleTimer = 0;
  const say = (name, line, count = '') => { tName.textContent = name; tLine.textContent = line; tCount.textContent = count; title.style.opacity = '1'; titleTimer = 4.5; };

  let found; try { found = new Set(JSON.parse(localStorage.getItem(KEY)) || []); } catch (_) { found = new Set(); }
  const totalRooms = CAVES.reduce((n, c) => n + c.rooms.length, 0);

  /* ---------- the prop models ---------- */
  let models = null;
  async function loadModels() {
    const [info, buf] = await Promise.all([
      fetch('assets/models/caves_v1.json').then(r => { if (!r.ok) throw new Error('caves_v1.json ' + r.status); return r.json(); }),
      fetch('assets/models/caves_v1.bin').then(r => { if (!r.ok) throw new Error('caves_v1.bin ' + r.status); return r.arrayBuffer(); })
    ]);
    const out = {};
    Object.entries(info.pieces).forEach(([name, m]) => {
      const n = m.n * 3, p = new Int16Array(buf, m.off, n), nr = new Int8Array(buf, m.off + n * 2, n), c = new Uint8Array(buf, m.off + n * 3, n);
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.BufferAttribute(Float32Array.from(p, v => v / 1000), 3));
      g.setAttribute('normal', new THREE.BufferAttribute(new Int8Array(nr), 3, true));
      g.setAttribute('color', new THREE.BufferAttribute(new Uint8Array(c), 3, true));
      g.computeBoundingSphere(); out[name] = g;
    });
    return out;
  }

  /* ---------- grid helpers ---------- */
  const caves = CAVES.map(def => {
    const cells = new Map();                                         // "i,j" -> { h, room }
    const fill = (r, room, h) => { for (let i = r[0]; i < r[0] + r[2]; i++) for (let j = r[1]; j < r[1] + r[3]; j++) { const k = i + ',' + j, old = cells.get(k); if (!old || old.h < h) cells.set(k, { h, room }); } };
    def.rooms.forEach((room, n) => fill(room.rect, n, room.h));
    def.corridors.forEach(c => fill(c.rect, c.room, CORRIDOR_H));
    const toWorld = (i, j) => ({ x: def.ox + i * CELL, z: def.oz - j * CELL });       // grid north (j up) = world -z
    const cellAt = (x, z) => cells.get(Math.floor((x - def.ox) / CELL) + ',' + Math.floor((def.oz - z) / CELL));
    const e = def.rooms[0].rect, exit = toWorld(e[0] + e[2] / 2, e[1]);
    return { def, cells, toWorld, cellAt, exit, built: null };
  });

  /* ---------- building one cave ---------- */
  function build(cave) {
    const { def, cells, toWorld } = cave, rng = mulberry32(def.seed);
    const root = new THREE.Group(); scene.add(root);
    const solids = [], lights = [], anim = [];
    const rockMat = new THREE.MeshPhongMaterial({ vertexColors: true, flatShading: true, shininess: def.shine, specular: 0x222222, side: THREE.DoubleSide });
    const propMat = new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide, emissive: 0x050403 });

    /* ---- rock shell: floor, ceiling, walls, all pushed around by the same noise so the seams stay closed ---- */
    const P = [], C = [], col = new THREE.Color();
    const push = (x, y, z, base, shade) => {
      const dx = (noise(x * 0.7, y * 0.7, z * 0.7) - 0.5) * 0.8, dz = (noise(z * 0.7 + 9, y * 0.7, x * 0.7) - 0.5) * 0.8;
      P.push(x + dx, y, z + dz);
      col.set(base).multiplyScalar(shade * (0.7 + noise(x * 1.3, y * 1.9, z * 1.3) * 0.6)); C.push(col.r, col.g, col.b);
    };
    const quad = (a, b, c, d, base, shade = 1) => [a, b, c, a, c, d].forEach(v => push(v[0], v[1], v[2], base, shade));
    const ceilY = (x, z, h) => h + (noise(x * 0.45, 3, z * 0.45) - 0.35) * 1.3;
    cells.forEach((cell, key) => {
      const [i, j] = key.split(',').map(Number), a = toWorld(i, j), x0 = a.x, x1 = a.x + CELL, z0 = a.z - CELL, z1 = a.z;
      const room = def.rooms[cell.room], floor = room.floor, wall = room.wall, S = 2;
      for (let u = 0; u < S; u++) for (let v = 0; v < S; v++) {
        const xa = x0 + (x1 - x0) * u / S, xb = x0 + (x1 - x0) * (u + 1) / S, za = z0 + (z1 - z0) * v / S, zb = z0 + (z1 - z0) * (v + 1) / S;
        quad([xa, 0, za], [xa, 0, zb], [xb, 0, zb], [xb, 0, za], floor);
        quad([xa, ceilY(xa, za, cell.h), za], [xb, ceilY(xb, za, cell.h), za], [xb, ceilY(xb, zb, cell.h), zb], [xa, ceilY(xa, zb, cell.h), zb], wall, 0.65);
      }
      /* [neighbour offset, edge start, edge end] */
      [[1, 0, [x1, z1], [x1, z0]], [-1, 0, [x0, z0], [x0, z1]], [0, 1, [x1, z0], [x0, z0]], [0, -1, [x0, z1], [x1, z1]]].forEach(([di, dj, s, t]) => {
        const nb = cells.get((i + di) + ',' + (j + dj));
        if (nb && nb.h >= cell.h) return;
        const from = nb ? nb.h - 0.9 : 0, rows = Math.max(2, Math.ceil((cell.h - from) / 1.1));
        for (let c = 0; c < 2; c++) for (let r = 0; r < rows; r++) {
          const f = k => [s[0] + (t[0] - s[0]) * k, s[1] + (t[1] - s[1]) * k], p = f(c / 2), q = f((c + 1) / 2);
          const y = (pt, k) => k === rows ? ceilY(pt[0], pt[1], cell.h) : from + (cell.h - from) * k / rows;
          quad([p[0], y(p, r), p[1]], [q[0], y(q, r), q[1]], [q[0], y(q, r + 1), q[1]], [p[0], y(p, r + 1), p[1]], wall, 0.75 + 0.35 * (r / rows));
        }
      });
    });
    const shell = new THREE.BufferGeometry();
    shell.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); shell.setAttribute('color', new THREE.Float32BufferAttribute(C, 3)); shell.computeVertexNormals();
    const shellMesh = new THREE.Mesh(shell, rockMat); shellMesh.frustumCulled = false; root.add(shellMesh);

    /* ---- helpers handed to the room decorators in cavemaps.js ---- */
    const places = new Map(), dummy = new THREE.Object3D();
    const glowSprite = (x, y, z, color, size, opacity = 1) => {
      const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: dot(), color, transparent: true, opacity, depthWrite: false, blending: THREE.AdditiveBlending }));
      s.position.set(x, y, z); s.scale.set(size, size, 1); root.add(s); return s;
    };
    const kit = {
      THREE, rng, root, noise, TAU, anim,
      prop(name, x, z, o = {}) {
        const s = o.s || 1;
        (places.get(name) || places.set(name, []).get(name)).push({ x, y: o.y || 0, z, ry: o.ry || 0, rx: o.rx || 0, rz: o.rz || 0, s });
        if (o.solid) solids.push({ x, z, r: o.solid });
      },
      solid(x, z, r) { solids.push({ x, z, r }); },
      light(x, y, z, color, intensity, dist, flicker = 0) { lights.push({ x, y, z, color, intensity, dist, flicker, off: 0 }); },
      glow: glowSprite,
      /* a burning torch on a wall: model, flame, light */
      torch(x, z, ry, color = 0xff8a30, y = 1.6) {
        kit.prop('Torch', x, z, { y, ry, s: 1.1 });
        const fx = x + Math.sin(ry) * 0.18, fz = z + Math.cos(ry) * 0.18, f = glowSprite(fx, y + 1.35, fz, color, 0.7), ph = rng() * 9;
        const l = { x: fx, y: y + 1.5, z: fz, color, intensity: 1.2, dist: 11, flicker: 0.25, off: 0 }; lights.push(l);
        anim.push(t => { const k = l.off > t ? 0 : 1; f.scale.setScalar((0.6 + 0.18 * Math.sin(t * 17 + ph) * Math.sin(t * 7.3 + ph)) * k + 0.001); });
        return l;
      },
      mesh(geo, color, o = {}) {
        const m = new THREE.Mesh(geo, o.basic ? new THREE.MeshBasicMaterial({ color, transparent: !!o.opacity, opacity: o.opacity || 1 })
          : new THREE.MeshPhongMaterial({ color, emissive: o.emissive || 0x000000, flatShading: true, shininess: o.shine || 30, transparent: !!o.opacity, opacity: o.opacity || 1 }));
        root.add(m); return m;
      },
      motes(r, color, count, size, y0, y1, speed) {                  // dust, spores, embers
        const g = new THREE.BufferGeometry(), base = [];
        for (let n = 0; n < count; n++) base.push(r.x0 + rng() * (r.x1 - r.x0), y0 + rng() * (y1 - y0), r.z0 + rng() * (r.z1 - r.z0));
        g.setAttribute('position', new THREE.Float32BufferAttribute(base, 3));
        const pts = new THREE.Points(g, new THREE.PointsMaterial({ map: dot(), color, size, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
        pts.frustumCulled = false; root.add(pts);
        anim.push(t => {
          const a = g.attributes.position;
          for (let n = 0; n < count; n++) { let y = base[n * 3 + 1] + t * speed * (0.5 + (n % 7) / 7); y = y0 + (((y - y0) % (y1 - y0)) + (y1 - y0)) % (y1 - y0); a.setXYZ(n, base[n * 3] + Math.sin(t * 0.4 + n) * 0.4, y, base[n * 3 + 2] + Math.cos(t * 0.3 + n * 2) * 0.4); }
          a.needsUpdate = true;
        });
      }
    };

    /* ---- decorate every room ---- */
    const rooms = def.rooms.map(room => {
      const [i, j, w, d] = room.rect, a = toWorld(i, j);
      const r = { x0: a.x, x1: a.x + w * CELL, z0: a.z - d * CELL, z1: a.z, h: room.h, def: room };
      r.cx = (r.x0 + r.x1) / 2; r.cz = (r.z0 + r.z1) / 2;
      room.dress(kit, r);
      return r;
    });

    /* ---- the way out: a glowing arch in the first room, and one more at the deepest point ---- */
    const portal = (x, z, ry) => {
      kit.prop('Arch_Gothic', x, z, { ry, s: 0.95 });
      const veil = kit.mesh(new THREE.PlaneGeometry(2.1, 3.0), 0xbfe6ff, { basic: true, opacity: 0.55 }); veil.position.set(x, 1.55, z); veil.rotation.y = ry;
      veil.material.side = THREE.DoubleSide; veil.material.depthWrite = false;
      kit.light(x, 2, z, 0x9fd4ff, 1.1, 10);
      anim.push(t => { veil.material.opacity = 0.42 + 0.16 * Math.sin(t * 2.2 + x); });
      return { x, z };
    };
    const last = rooms[rooms.length - 1];
    const portals = [portal(cave.exit.x, cave.exit.z - 0.7, 0)];
    if (rooms.length > 1) portals.push(portal(last.cx, last.z0 + 0.8, 0));

    /* ---- instanced props ---- */
    places.forEach((list, name) => {
      const geo = models[name]; if (!geo) { console.warn('[caves] no model ' + name); return; }
      const m = new THREE.InstancedMesh(geo, propMat, list.length);
      list.forEach((q, n) => { dummy.position.set(q.x, q.y, q.z); dummy.rotation.set(q.rx, q.ry, q.rz); dummy.scale.setScalar(q.s); dummy.updateMatrix(); m.setMatrixAt(n, dummy.matrix); });
      m.frustumCulled = false; root.add(m);
    });

    /* ---- the watcher: a tall shadow at the far side of a room. Walk up and it is gone ---- */
    const watcher = new THREE.Group(); root.add(watcher);
    const black = new THREE.MeshBasicMaterial({ color: 0x000000 });
    const body = new THREE.Mesh(new THREE.ConeGeometry(0.42, 2.1, 7), black); body.position.y = 1.05; watcher.add(body);
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.23, 8, 6), black); head.position.y = 2.2; watcher.add(head);
    [-0.08, 0.08].forEach(dx => { const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: dot(), color: def.eye, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending })); s.position.set(dx, 2.24, 0.26); s.scale.set(0.12, 0.08, 1); watcher.add(s); });
    watcher.visible = false;

    /* ---- bats that burst out when a room is entered ---- */
    const batGeo = new THREE.BufferGeometry();
    batGeo.setAttribute('position', new THREE.Float32BufferAttribute([0, 0, 0.1, -0.32, 0.04, -0.05, 0, 0, -0.08, 0, 0, 0.1, 0, 0, -0.08, 0.32, 0.04, -0.05], 3));
    const bats = Array.from({ length: 14 }, () => { const m = new THREE.Mesh(batGeo, new THREE.MeshBasicMaterial({ color: 0x050405, side: THREE.DoubleSide })); m.visible = false; root.add(m); return { m, v: new THREE.Vector3(), life: 0 }; });
    root.visible = false;
    return { root, rooms, solids, lights, anim, portals, watcher, bats, watcherWait: 6 };
  }

  /* ---------- state ---------- */
  let current = null, busy = false, roomNow = -1, stepAcc = 0, lastX = 0, lastZ = 0, nextWhisper = 6, cooldown = 0, duckT = 0;
  const walkable = (x, z) => !!current.cellAt(x, z);
  const layer = {
    get active() { return !!current; },
    blocked(x, z) {
      if (!walkable(x - RADIUS, z) || !walkable(x + RADIUS, z) || !walkable(x, z - RADIUS) || !walkable(x, z + RADIUS)) return true;
      return current.built.solids.some(s => (x - s.x) * (x - s.x) + (z - s.z) * (z - s.z) < (s.r + 0.3) * (s.r + 0.3));
    },
    floorAt: () => current.def.y
  };

  /* run fn while the screen is black */
  function curtain(fn) {
    if (busy) return; busy = true; fade.style.opacity = '1';
    setTimeout(async () => {
      try { await fn(); } catch (e) { console.error('[caves]', e); say('The way is blocked', 'The cave would not load. Check your connection and try again.'); }
      setTimeout(() => { fade.style.opacity = '0'; busy = false; cooldown = 1.5; }, 120);
    }, 480);
  }
  async function enterNow(n) {
    if (!models) models = await loadModels();
    const cave = caves[n];
    if (!cave.built) {
      cave.built = build(cave);
      cave.built.root.position.y = cave.def.y;
      cave.built.lights.forEach(l => { l.y += cave.def.y; });
    }
    if (!current) movers.forEach(m => m && scene.add(m));
    caves.forEach(c => { if (c.built) c.built.root.visible = c === cave; });
    current = cave; roomNow = -1; nextWhisper = 5;
    realTeleport(cave.exit.x, cave.exit.z - 3.6, cave.def.y);
    controls.setLook(0, 0.02); lastX = cave.exit.x; lastZ = cave.exit.z - 3.6;
    document.body.dataset.under = cave.def.id;
    if (onChange) onChange(true, cave.def);
  }
  function leaveNow() {
    if (!current) return;
    current.built.root.visible = false; current = null; roomNow = -1;
    movers.forEach(m => m && surface.add(m));
    delete document.body.dataset.under; title.style.opacity = '0';
    if (onChange) onChange(false, null);
  }
  function exitNow() {
    const n = caves.indexOf(current), c = CAVE_SITES[n], secret = current && current.def.secret; leaveNow();
    if (secret) { realTeleport(FALLS.x, FALLS.z + 6); controls.setLook(Math.PI, 0); return; }     // back in the lake, the falls behind you
    const p = caveToWorld(c, 0, 1.2);
    realTeleport(p.x, p.z, c.y); controls.setLook(Math.atan2(c.ix, c.iz), 0);
  }
  /* B / T / H and the settings buttons jump to the surface: step out of the cave first */
  controls.teleport = (x, z, feetY) => { if (current) leaveNow(); realTeleport(x, z, feetY); };

  const burst = (b, x, y, z) => b.bats.forEach(bat => { bat.life = 2.5 + Math.random(); bat.m.visible = true; bat.m.position.set(x + (Math.random() - 0.5) * 3, y + Math.random(), z + (Math.random() - 0.5) * 3); bat.v.set((Math.random() - 0.5) * 6, 0.3 + Math.random(), 4 + Math.random() * 4); });

  function enterRoom(n) {
    roomNow = n;
    const r = current.built.rooms[n], id = current.def.id + ':' + n, fresh = !found.has(id);
    if (fresh) { found.add(id); try { localStorage.setItem(KEY, JSON.stringify([...found])); } catch (_) {} }
    say(r.def.name, r.def.line, current.def.name + ' · ' + (fresh ? 'new place found, ' : '') + found.size + ' of ' + totalRooms);
    if (r.def.bats) { burst(current.built, r.cx, 2.4, r.z0 + 3); sounds.bats(); }
    if (r.def.sting) sounds[r.def.sting]();
  }

  const tmp = new THREE.Color();
  function update(dt, t) {
    if (titleTimer > 0 && (titleTimer -= dt) <= 0) title.style.opacity = '0';
    cooldown = Math.max(0, cooldown - dt);
    const pl = controls.player;
    if (!current) {                                                   // on the surface: has the player walked into a mouth?
      if (busy || cooldown > 0) return;
      /* the secret way: SWIMMING straight into the waterfall (facing it) */
      if (Math.abs(pl.x - FALLS.x) < 2.4 && pl.z < FALLS.z + 1.8 && pl.z > FALLS.z - 4 && pl.y - EYE < LAKE_F.y - 0.4 && Math.cos(controls.yaw) > 0.6) { sounds.enter(); curtain(() => enterNow(CAVES.findIndex(c => c.secret))); return; }
      CAVE_SITES.forEach((c, n) => {
        if (Math.abs(pl.x - c.x) > 12 || Math.abs(pl.z - c.z) > 12 || Math.abs(pl.y - EYE - c.y) > 2.5) return;
        const L = caveLocal(c, pl.x, pl.z);
        if (Math.abs(L.u) < 1.8 && L.v > CAVE_DEPTH - 2.4 && L.v < CAVE_DEPTH + 1) { sounds.enter(); curtain(() => enterNow(n)); }
      });
      return;
    }
    const b = current.built, y = current.def.y;
    if (!busy && cooldown <= 0) {
      if (b.portals.some(p => Math.hypot(pl.x - p.x, pl.z - p.z) < 1.25)) curtain(exitNow);
    }
    /* which room */
    const cell = current.cellAt(pl.x, pl.z);
    if (cell) {
      const r = b.rooms[cell.room], inside = pl.x > r.x0 && pl.x < r.x1 && pl.z > r.z0 && pl.z < r.z1;
      if (inside && cell.room !== roomNow) enterRoom(cell.room);
    }
    /* mood follows the room */
    const room = b.rooms[Math.max(0, roomNow)].def, k = Math.min(1, dt * 1.6);
    scene.fog.color.lerp(tmp.set(room.fog), k); scene.background.copy(scene.fog.color);
    scene.fog.density += (room.dense * MIST - scene.fog.density) * k;
    hemi.color.lerp(tmp.set(room.sky), k); hemi.intensity += (room.amb * AMBIENT - hemi.intensity) * k;
    /* keep the follow camera under the rock and inside the walls */
    const here = current.cellAt(camera.position.x, camera.position.z);
    if (!here) camera.position.set(pl.x, camera.position.y, pl.z);
    const top = y + (here ? here.h : CORRIDOR_H) - 0.7;
    if (camera.position.y > top) camera.position.y = top;
    torch.position.set(pl.x, pl.y + 0.5, pl.z); torch.intensity = TORCH + 0.08 * Math.sin(t * 11) * Math.sin(t * 6.1);
    /* the nearest light sources get the real lights */
    const near = b.lights.map(l => ({ l, d: (l.x - pl.x) ** 2 + (l.z - pl.z) ** 2 })).sort((a, z) => a.d - z.d);
    pool.forEach((p, i) => {
      const s = near[i] && near[i].l;
      if (!s) { p.intensity = 0; return; }
      p.position.set(s.x, s.y, s.z); p.color.set(s.color); p.distance = s.dist;
      p.intensity = s.off > t ? 0 : s.intensity * LAMPS * (1 + s.flicker * Math.sin(t * 13 + s.x) * Math.sin(t * 5.7 + s.z));
    });
    b.anim.forEach(f => f(t, dt, pl));
    /* the watcher */
    const w = b.watcher;
    if (w.visible) {
      const d = Math.hypot(pl.x - w.position.x, pl.z - w.position.z);
      w.rotation.y = Math.atan2(pl.x - w.position.x, pl.z - w.position.z);
      if (d < 8 || (b.watcherLife -= dt) <= 0) { w.visible = false; b.watcherWait = 25 + Math.random() * 30; if (d < 8) { sounds.gasp(); const near2 = near[0] && near[0].l; if (near2) near2.off = t + 1.4; } }
    } else if (roomNow > 0 && (b.watcherWait -= dt) <= 0) {
      const r = b.rooms[roomNow], fz = Math.abs(pl.z - r.z0) > Math.abs(pl.z - r.z1) ? r.z0 + 1.4 : r.z1 - 1.4, fx = r.cx + (Math.random() - 0.5) * (r.x1 - r.x0 - 4);
      if (Math.hypot(pl.x - fx, pl.z - fz) > 11 && current.cellAt(fx, fz)) { w.position.set(fx, 0, fz); w.visible = true; b.watcherLife = 12; }
      else b.watcherWait = 3;
    }
    b.bats.forEach((bat, i) => {
      if (bat.life <= 0) return;
      bat.life -= dt; if (bat.life <= 0) { bat.m.visible = false; return; }
      bat.m.position.x += bat.v.x * dt; bat.m.position.z += bat.v.z * dt; bat.m.position.y += (bat.v.y * 0.4 + Math.sin(t * 9 + i) * 1.4) * dt;
      bat.m.position.y = Math.min(bat.m.position.y, 3.6);                // positions are local to the cave group
      bat.m.rotation.set(0, Math.atan2(bat.v.x, bat.v.z), Math.sin(t * 30 + i) * 0.6);
    });
    /* sound: footsteps on stone, the odd noise, and no birdsong down here */
    const moved = Math.hypot(pl.x - lastX, pl.z - lastZ); lastX = pl.x; lastZ = pl.z;
    if (moved < 2 && (stepAcc += moved) > 1.5) { stepAcc = 0; sounds.step(); }
    if ((nextWhisper -= dt) <= 0) { nextWhisper = 6 + Math.random() * 10; sounds[current.def.noises[(Math.random() * current.def.noises.length) | 0]](); }
    if ((duckT -= dt) <= 0 && audio) { duckT = 0.4; audio.duck(-60, 0.8); }
  }

  return {
    scene, layer, update,
    get active() { return !!current; },
    /* where this player counts as standing on the surface (for saving the position) */
    surfaceSpot() { if (!current) return null; if (current.def.secret) return { x: FALLS.x, z: FALLS.z + 6 }; const p = caveToWorld(CAVE_SITES[caves.indexOf(current)], 0, 1); return { x: p.x, z: p.z }; },
    enter: n => curtain(() => enterNow(n)), leave: () => { if (current) curtain(exitNow); },
    info: () => ({ in: current ? current.def.id : null, room: roomNow, found: found.size, rooms: totalRooms }),
    _caves: caves
  };
}
