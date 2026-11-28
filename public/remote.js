/* ==========================================================================
   remote.js — the other people in the world.

   createRemote({ scene, net, getPlayer }) feeds on net.onPresence (position / heading / animation of everyone online) and net.profiles (name, character).
     - every player is a data record (cheap); a 3D body exists only for the nearest `cap` players within BODY_R metres (quality tier), the rest are minimap dots
     - bodies are the same ones the player and the residents use (bodies.js), smoothed between the ~10 updates a second the network brings
     - a name tag above each head, and a speech bubble for the 7 seconds after they chat (net.onChat -> say())
     - someone silent for 40 s (closed laptop, lost connection) fades from the world; a closed tab is removed at once by onDisconnect on the server
   Positions arrive in metres; y is the FEET height.
   ========================================================================== */
/* global THREE */
import { createBody, disposeBody, isValidWire } from './bodies.js';
import { applyPose } from './pose.js';

const BODY_R = 140, STALE_MS = 90000, BUBBLE_S = 7, SC = 1.3;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const angDiff = (a, b) => { let d = (b - a) % (Math.PI * 2); if (d > Math.PI) d -= Math.PI * 2; if (d < -Math.PI) d += Math.PI * 2; return d; };

/* a text sprite on a canvas: name tags (small, dark pill) and speech bubbles (bigger, light) */
function makeLabel(text, bubble) {
  const c = document.createElement('canvas'), g = c.getContext('2d'), fs = bubble ? 30 : 28;
  g.font = `600 ${fs}px "Bricolage Grotesque", system-ui, sans-serif`;
  const words = String(text).split(' '), lines = []; let cur = '';
  const maxW = bubble ? 520 : 600;
  for (const w of words) { const t = cur ? cur + ' ' + w : w; if (g.measureText(t).width > maxW && cur) { lines.push(cur); cur = w; } else cur = t; }
  if (cur) lines.push(cur);
  const L = lines.slice(0, 4), w = Math.ceil(Math.max(...L.map(l => g.measureText(l).width))) + 36, lh = fs * 1.25, h = Math.ceil(L.length * lh) + 22;
  c.width = Math.min(1024, w); c.height = h; g.font = `600 ${fs}px "Bricolage Grotesque", system-ui, sans-serif`;
  g.fillStyle = bubble ? 'rgba(255,255,255,0.95)' : 'rgba(12,16,26,0.66)';
  const r = bubble ? 20 : h / 2;
  g.beginPath(); g.moveTo(r, 0); g.arcTo(c.width, 0, c.width, h, r); g.arcTo(c.width, h, 0, h, r); g.arcTo(0, h, 0, 0, r); g.arcTo(0, 0, c.width, 0, r); g.fill();
  g.fillStyle = bubble ? '#14181f' : '#ffffff'; g.textAlign = 'center'; g.textBaseline = 'middle';
  L.forEach((l, i) => g.fillText(l, c.width / 2, 11 + lh * (i + 0.5)));
  const tex = new THREE.CanvasTexture(c); tex.minFilter = THREE.LinearFilter; tex.generateMipmaps = false;
  const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, transparent: true, depthWrite: false, depthTest: true, fog: false }));
  const k = (bubble ? 0.0042 : 0.0034); sp.scale.set(c.width * k, c.height * k, 1); sp.renderOrder = 20;
  return sp;
}
function disposeSprite(sp) { if (!sp) return; if (sp.parent) sp.parent.remove(sp); if (sp.material.map) sp.material.map.dispose(); sp.material.dispose(); }

export function createRemote({ scene, net, getPlayer, detail = 1 }) {
  const root = new THREE.Group(); root.name = 'remotePlayers'; scene.add(root);
  const P = new Map();                                              // uid -> record
  let cap = 6, det = detail, t = 0, scan = 0, offPresence = null;

  function rec(uid) {
    let r = P.get(uid);
    if (!r) { r = { uid, x: 0, z: 0, y: 0, yaw: 0, a: 0, tx: 0, tz: 0, ty: 0, tyaw: 0, seen: 0, fresh: false, body: null, tag: null, bubble: null, bubbleT: 0, name: '', char: '', speed: 0, visible: false, holder: null, tagName: '' }; P.set(uid, r); }
    return r;
  }
  function apply(uid, s) {
    if (!s) { drop(uid); return; }
    const r = rec(uid);
    r.tx = s.x; r.tz = s.z; r.ty = s.y; r.tyaw = s.yaw; r.a = s.a; r.seen = performance.now();
    if (!r.fresh) { r.x = s.x; r.z = s.z; r.y = s.y; r.yaw = s.yaw; r.fresh = true; }
  }
  function drop(uid) { const r = P.get(uid); if (!r) return; freeBody(r); P.delete(uid); }
  function freeBody(r) {
    if (r.body) { disposeBody(r.body); r.body = null; }
    if (r.holder) { root.remove(r.holder); r.holder = null; }
    disposeSprite(r.tag); r.tag = null; disposeSprite(r.bubble); r.bubble = null; r.tagName = '';
  }
  function profileOf(uid) { return net.profiles.get(uid) || null; }
  function makeBody(r) {
    const p = profileOf(r.uid); if (!p || !isValidWire(p.char)) return false;         // no profile yet (still choosing): no body yet
    r.char = p.char; r.name = p.name || 'Friend';
    r.body = createBody(p.char, { detail: det }); r.body.group.scale.setScalar(SC);
    r.holder = new THREE.Group(); r.holder.add(r.body.group); root.add(r.holder);
    r.tag = makeLabel(r.name, false); r.tagName = r.name; r.holder.add(r.tag); r.tag.position.y = r.body.height * SC + 0.32;
    return true;
  }

  net.onProfiles && net.onProfiles(() => {                           // somebody changed name or character: rebuild that body
    for (const r of P.values()) {
      const p = profileOf(r.uid); if (!r.body || !p) continue;
      if (p.char !== r.char || (p.name || 'Friend') !== r.name) freeBody(r);
    }
  });
  offPresence = net.onPresence((uid, s) => apply(uid, s));

  function update(dt, elapsed) {
    t = elapsed; const me = getPlayer(), now = performance.now(), k = 1 - Math.exp(-dt * 11);
    scan -= dt;
    if (scan <= 0) {                                                  // 4x a second: who is near enough to deserve a body
      scan = 0.25;
      const arr = [];
      for (const r of P.values()) {
        r.stale = now - r.seen > STALE_MS;
        const d = Math.hypot(r.x - me.x, r.z - me.z); r.dist = d;
        if (!r.stale && d < BODY_R && profileOf(r.uid)) arr.push(r);
      }
      arr.sort((a, b) => a.dist - b.dist); const want = new Set(arr.slice(0, cap));
      for (const r of P.values()) { if (!want.has(r) && r.body) freeBody(r); }
      for (const r of arr) if (want.has(r) && !r.body) makeBody(r);
    }
    for (const r of P.values()) {
      const px = r.x, pz = r.z;
      r.x += (r.tx - r.x) * k; r.z += (r.tz - r.z) * k; r.y += (r.ty - r.y) * k; r.yaw += angDiff(r.yaw, r.tyaw) * k;
      if (Math.hypot(r.tx - r.x, r.tz - r.z) > 30) { r.x = r.tx; r.z = r.tz; r.y = r.ty; }         // teleported: don't glide across the map
      r.speed += (Math.hypot(r.x - px, r.z - pz) / Math.max(dt, 1e-4) - r.speed) * Math.min(1, dt * 8);
      if (!r.body) continue;
      const h = r.holder; h.position.set(r.x, r.y, r.z); h.rotation.y = r.yaw;
      const run = r.a === 2 ? 1 : 0, sp = r.a === 0 || r.a >= 3 ? 0 : clamp(Math.max(r.speed, r.a === 2 ? 5.5 : 2.4) * (r.speed < 0.05 ? 0 : 1), 0, 9);
      r.body.update(elapsed, dt, { speed: sp, run, wave: 0 });
      applyPose(r.body, r.a, elapsed);
      if (r.bubble) { r.bubbleT -= dt; if (r.bubbleT <= 0) { disposeSprite(r.bubble); r.bubble = null; } }
      const d = r.dist || 0; if (r.tag) { r.tag.visible = d < 45; r.tag.material.opacity = clamp(1.3 - d / 45, 0, 1); }
    }
  }

  /* a chat line from uid: bubble over their head (if they have a body near us) */
  function say(uid, text) {
    const r = P.get(uid); if (!r || !r.body) return;
    disposeSprite(r.bubble); r.bubble = makeLabel(text, true); r.bubbleT = BUBBLE_S;
    r.bubble.position.y = r.body.height * SC + 0.32 + 0.55; r.holder.add(r.bubble);
  }

  return {
    update, say, drop,
    setCap(n) { cap = Math.max(0, n | 0); },
    setDetail(d) { if (d === det) return; det = d; for (const r of P.values()) freeBody(r); },
    clear() { for (const u of [...P.keys()]) drop(u); },
    /* minimap + tests: everyone who is not stale */
    list() { const now = performance.now(), out = []; for (const r of P.values()) if (now - r.seen <= STALE_MS) { const p = profileOf(r.uid); out.push({ uid: r.uid, x: r.x, y: r.y, z: r.z, a: r.a, name: p ? p.name : '', species: p && /bunny/.test(p.char) ? 'bunny' : 'penguin' }); } return out; },
    stats() { let bodies = 0; for (const r of P.values()) if (r.body) bodies++; return { known: P.size, bodies, cap }; },
    get group() { return root; },
    dispose() { if (offPresence) offPresence(); this.clear(); scene.remove(root); }
  };
}
