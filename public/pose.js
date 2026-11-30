/* ==========================================================================
   pose.js — every action a character can be seen doing. Used by YOUR body (avatar.js) and by every friend's body (remote.js),
   so what you do is exactly what they see.

   The number is what travels over the network (presence field "a", database.rules.json allows 0..31). 0..3 keep their old meaning.
   Call body.update() first (walk cycle + idle), then applyPose(body, code, t). Anything a pose changes is undone on the next call.
   The "anchor" (the position the body is placed at) is: the floor, the seat top, the mattress top or the water surface.
   ========================================================================== */
/* global THREE */
export const POSE = { idle: 0, walk: 1, run: 2, wave: 3, sit: 4, lie: 5, swim: 6, dance: 7, jump: 8, clap: 9, cheer: 10, bow: 11, point: 12, laugh: 13, nod: 14, shake: 15,
  sitground: 16, meditate: 17, pushup: 18, drink: 19, eat: 20, fish: 21, read: 22, jog: 23, weights: 24, highfive: 25, hug: 26, throw: 27, soak: 28, photo: 29 };

const SC = 1.3, PI = Math.PI;
const mats = {};
const mat = c => mats[c] || (mats[c] = Object.assign(new THREE.MeshLambertMaterial({ color: c }), { userData: { shared: true } }));
const box = (w, h, d, c, x = 0, y = 0, z = 0) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat(c)); m.position.set(x, y, z); return m; };
const rod = (r, len, c) => new THREE.Mesh(new THREE.CylinderGeometry(r, r, len, 8), mat(c));

/* things held while doing something; they live inside the body, so their sizes are in the body's own units */
const PROPS = {
  [POSE.drink]: () => { const g = new THREE.Group(); const c = rod(0.055, 0.13, 0xf4f1ea); g.add(c); g.position.set(0.17, 0.82, 0.38); return g; },
  [POSE.eat]: () => { const g = new THREE.Group(); const p = rod(0.17, 0.02, 0xfbfaf6); g.add(p, box(0.1, 0.07, 0.1, 0xf6f0dc, -0.05, 0.04, 0), box(0.09, 0.05, 0.08, 0x9a5a28, 0.07, 0.03, 0.02)); g.position.set(0, 0.64, 0.46); return g; },
  [POSE.fish]: () => { const g = new THREE.Group(); const r = rod(0.015, 1.7, 0x6b4a2a); r.position.set(0, 0.5, 0.65); r.rotation.x = 0.95; const line = rod(0.004, 1.1, 0xe8e8e8); line.position.set(0, 0.44, 1.35); g.add(r, line, box(0.07, 0.07, 0.07, 0xd9362b, 0, -0.11, 1.35)); g.position.set(0.12, 0.62, 0.15); return g; },
  [POSE.read]: () => { const g = new THREE.Group(); const a = box(0.17, 0.23, 0.025, 0x7c2438, -0.085, 0, 0), b = box(0.17, 0.23, 0.025, 0x7c2438, 0.085, 0, 0); a.rotation.y = 0.35; b.rotation.y = -0.35; g.add(a, b); g.position.set(0, 0.78, 0.46); g.rotation.x = -0.45; return g; },
  [POSE.weights]: () => { const g = new THREE.Group(); const bar = rod(0.025, 1.15, 0x9aa1ab); bar.rotation.z = PI / 2; g.add(bar); [-0.55, 0.55].forEach(x => { const d = rod(0.16, 0.09, 0x1c1d22); d.rotation.z = PI / 2; d.position.x = x; g.add(d); }); g.position.set(0, 0.8, 0.4); return g; },
  [POSE.photo]: () => { const g = new THREE.Group(); const lens = rod(0.045, 0.05, 0x111111); lens.rotation.x = PI / 2; lens.position.z = 0.06; g.add(box(0.2, 0.12, 0.07, 0x2a2f3a), lens); g.position.set(0, 1.02, 0.42); return g; }
};
function setProp(body, code) {
  if (body.propCode === code) return;
  if (body.prop) { body.group.remove(body.prop); body.prop.traverse(o => { if (o.isMesh) o.geometry.dispose(); }); body.prop = null; }
  body.propCode = code;
  if (PROPS[code]) { body.prop = PROPS[code](); body.group.add(body.prop); }
}

export function applyPose(body, code, t, move = 1) {
  const u = body.parts, g = body.group;
  /* undo the last frame's pose */
  g.position.set(0, 0, 0); g.rotation.set(0, 0, 0);
  if (u) { u.head.rotation.x = 0; u.body.rotation.y = 0; if (body.kind === 'bunny') u.body.rotation.z = 0; u.arms[0].rotation.y = u.arms[1].rotation.y = 0; }
  setProp(body, code);
  if (!u || code < 3) return;
  const [L, R] = u.arms, [fl, fr] = u.feet, head = u.head, torso = u.body, s = Math.sin, H = body.height * SC;
  const arms = (xl, zl, xr = xl, zr = -zl) => { L.rotation.x = xl; L.rotation.z = zl; R.rotation.x = xr; R.rotation.z = zr; };
  const legsOut = (z, y) => { fl.position.z = fr.position.z = z; fl.position.y = fr.position.y = y; };
  switch (code) {
    case POSE.wave: R.rotation.x = 0; R.rotation.z = 2.25 + s(t * 9) * 0.3; break;
    case POSE.sit: g.position.y = -0.2; legsOut(0.46, 0.06); arms(-0.35, -0.1); torso.rotation.x = -0.04; break;
    case POSE.lie: g.rotation.x = -PI / 2; g.position.set(0, 0.34, H / 2); arms(0, -0.12); head.rotation.x = 0.12; break;       // on the back, head away from the facing direction
    case POSE.swim: {                                    // move 0 = treading water (upright, sculling), 1 = front crawl
      const k = move < 0 ? 0 : move > 1 ? 1 : move, mix = (a, b) => a + (b - a) * k;
      g.rotation.x = mix(0.18, 1.3); g.position.set(0, mix(-H * 0.62 + s(t * 2.2) * 0.04, -0.28), mix(0, -H * 0.42)); head.rotation.x = mix(-0.1, -0.9);
      if (k > 0.35) { L.rotation.x = -((t * 4.2) % (PI * 2)); R.rotation.x = -((t * 4.2 + PI) % (PI * 2)); }
      else arms(-0.6 + s(t * 3) * 0.25, -1.1 - s(t * 3) * 0.3);
      const kick = mix(6, 11), amp = mix(0.07, 0.12);
      fl.position.z = 0.14 + s(t * kick) * amp; fr.position.z = 0.14 - s(t * kick) * amp; break; }
    case POSE.dance: g.rotation.y = s(t * 2.2) * 0.8; torso.position.y = Math.abs(s(t * 6.5)) * 0.12; torso.rotation.z = s(t * 3.25) * 0.18;
      arms(-0.4, -1.2 - s(t * 6.5) * 0.9, -0.4, 1.2 - s(t * 6.5) * 0.9); fl.position.y += Math.max(0, s(t * 6.5)) * 0.1; fr.position.y += Math.max(0, -s(t * 6.5)) * 0.1; head.rotation.z = s(t * 3.25) * 0.2; break;
    case POSE.jump: g.position.y = Math.abs(s(t * 5.2)) * 0.55; arms(0, -2.1); legsOut(0.1, 0.12); break;
    case POSE.clap: arms(-1.25, 0.18 + Math.abs(s(t * 11)) * 0.45); break;
    case POSE.cheer: arms(0, -2.45 - s(t * 8) * 0.25, 0, 2.45 + s(t * 8) * 0.25); g.position.y = Math.abs(s(t * 8)) * 0.12; head.rotation.x = -0.25; break;
    case POSE.bow: { const k = 0.5 - 0.5 * Math.cos(t * 2.4); torso.rotation.x = k * 0.75; head.rotation.x = k * 0.35; arms(k * 0.4, -0.1); break; }
    case POSE.point: R.rotation.x = -1.55; R.rotation.z = 0.05; break;
    case POSE.laugh: torso.rotation.x = -0.12 + s(t * 14) * 0.035; head.rotation.x = -0.3 + s(t * 14) * 0.08; arms(-0.9, 0.35); break;
    case POSE.nod: head.rotation.x = s(t * 7) * 0.28; break;
    case POSE.shake: head.rotation.y = s(t * 8) * 0.55; break;
    case POSE.sitground: g.position.y = -0.1; legsOut(0.5, 0.07); arms(0.45, -0.25); break;
    case POSE.meditate: g.position.y = 0.05 + s(t * 1.2) * 0.07; legsOut(0.28, 0.1); fl.position.x *= 1; arms(-0.9, -0.55); head.rotation.x = 0.1; break;
    case POSE.pushup: { const k = Math.abs(s(t * 2.6)); g.rotation.x = 1.42 - k * 0.18; g.position.set(0, 0.1, -H * 0.45); head.rotation.x = -0.7; arms(-1.45, -0.15); break; }
    case POSE.drink: { const k = 0.5 + 0.5 * s(t * 1.6); R.rotation.x = -1.0 - k * 0.5; R.rotation.z = 0.15; head.rotation.x = -k * 0.2; if (body.prop) body.prop.position.y = 0.78 + k * 0.2; break; }
    case POSE.eat: { L.rotation.x = -0.9; L.rotation.z = 0.05; R.rotation.x = -1.0 - Math.max(0, s(t * 3.4)) * 0.6; head.rotation.x = 0.12 + s(t * 9) * 0.05; break; }
    case POSE.fish: arms(-1.05, 0.2); torso.rotation.x = -0.05 + s(t * 0.8) * 0.02; break;
    case POSE.read: arms(-1.05, 0.2); head.rotation.x = 0.3; head.rotation.y = s(t * 0.6) * 0.12; break;
    case POSE.jog: { const w = t * 9.5; for (let i = 0; i < 2; i++) { u.feet[i].position.y += Math.max(0, s(w + i * PI)) * 0.2; u.arms[i].rotation.x = s(w + i * PI) * 0.9; } torso.position.y = Math.abs(s(w)) * 0.07; torso.rotation.x = 0.14; break; }
    case POSE.weights: { const k = 0.5 - 0.5 * Math.cos(t * 3); arms(-1.0 - k * 1.9, -0.1); if (body.prop) { body.prop.position.set(0, 0.72 + k * (body.kind === 'bunny' ? 0.85 : 0.8), 0.42 - k * 0.38); } break; }
    case POSE.highfive: R.rotation.x = -2.35 - Math.max(0, s(t * 5)) * 0.25; R.rotation.z = 0.1; g.position.y = Math.max(0, s(t * 5)) * 0.1; break;
    case POSE.hug: arms(-1.45, -0.7 + s(t * 2) * 0.2); torso.rotation.x = 0.14; head.rotation.z = 0.2; break;
    case POSE.throw: { const k = (t * 1.1) % 1; R.rotation.x = k < 0.6 ? 1.2 * (k / 0.6) : 1.2 - 3.4 * ((k - 0.6) / 0.4); torso.rotation.x = k > 0.6 ? 0.2 : -0.08; break; }
    case POSE.soak: g.position.y = -0.55; arms(0, -1.35); head.rotation.x = -0.28; break;
    case POSE.photo: arms(-1.75, 0.3); break;
    default: break;
  }
}
