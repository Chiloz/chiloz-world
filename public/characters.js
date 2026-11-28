/* ==========================================================================
   characters.js — the Bunny and the Penguin from "Bunny & Penguin" (same fur-shell bunny, feathered penguin), made playable.
   createCharacter('bunny' | 'penguin', { shells, detail })  ->  { group, kind, eyeY, height, update(t, dt, mv) }
     group : faces +Z, feet at y = 0, about 1.4 (penguin) / 1.9 (bunny, ears) metres tall at scale 1
     mv    : { speed (m/s along the ground), run (0..1) }  — drives the walk / waddle / hop cycle on top of the idle animation
   ========================================================================== */
/* global THREE */

let seed = 7; const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
function canvasTex(size, draw, rep) {
  const c = document.createElement('canvas'); c.width = c.height = size; const g = c.getContext('2d'); draw(g, size);
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rep, rep); t.anisotropy = 4; return t;
}
let TEX = null;
function textures() {
  if (TEX) return TEX;
  TEX = {
    furBump: canvasTex(512, (g, s) => { g.filter = 'blur(1px)'; g.fillStyle = '#808080'; g.fillRect(0, 0, s, s);
      for (let i = 0; i < 2500; i++) { const x = rnd() * s, y = rnd() * s, l = 10 + rnd() * 16, a = (rnd() - 0.5) * 0.8, v = 100 + rnd() * 120 | 0;
        g.strokeStyle = `rgb(${v},${v},${v})`; g.lineWidth = 2; g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.sin(a) * l, y + Math.cos(a) * l); g.stroke(); } }, 2),
    shellAlpha: canvasTex(512, (g, s) => { g.fillStyle = '#000'; g.fillRect(0, 0, s, s);
      g.filter = 'blur(2px)'; for (let i = 0; i < 1800; i++) { const v = 150 + rnd() * 105 | 0; g.fillStyle = `rgb(${v},${v},${v})`; g.beginPath(); g.arc(rnd() * s, rnd() * s, 2.5 + rnd() * 3, 0, 6.3); g.fill(); } }, 2),
    featherBump: canvasTex(512, (g, s) => { g.filter = 'blur(1.5px)'; g.fillStyle = '#808080'; g.fillRect(0, 0, s, s);
      for (let y = 0; y < s; y += 10) for (let x = (y / 10 % 2) * 8; x < s; x += 16) { const grd = g.createRadialGradient(x, y, 1, x, y, 10); grd.addColorStop(0, '#b0b0b0'); grd.addColorStop(1, '#707070'); g.fillStyle = grd; g.beginPath(); g.ellipse(x, y, 8, 6, 0, 0, 6.3); g.fill(); } }, 2)
  };
  return TEX;
}
/* one unit sphere per detail level: every body part is a scaled copy of it, so its segment count IS the character's triangle count */
const SEG = [[20, 14], [28, 20], [40, 28]];
const GEOS = [];
const GEO = d => GEOS[d] || (GEOS[d] = new THREE.SphereGeometry(1, SEG[d][0], SEG[d][1]));
const std = (color, o = {}) => new THREE.MeshStandardMaterial(Object.assign({ color, roughness: 0.9, metalness: 0 }, o));

/* detail 0 = phone (plain bump-mapped body, ~18k triangles, no see-through fur shells: those are pure overdraw),
   detail 1 = two light fur shells on a medium sphere, detail 2 = the original look (pass shells to tune it). */
export function createCharacter(kind, { shells, detail = 2 } = {}) {
  detail = Math.max(0, Math.min(2, detail | 0));
  if (shells === undefined) shells = [0, 0.3, 0.6][detail];
  const T = textures(), geo = GEO(detail), shellGeo = GEO(Math.max(0, detail - 1));
  const furMat = color => std(color, { roughness: 0.95, bumpMap: T.furBump, bumpScale: 0.01 });
  const parts = [];                                              // everything that should cast a shadow
  /* every shadow caster is one more draw call in the shadow pass: on phones only the big shapes (body, head, ears, arms) cast */
  const casts = (sx, sy, sz) => detail > 0 || sx * sy * sz > 0.0012;
  function fur(g, color, x, y, z, sx, sy, sz, sh = 7, rot) {
    const grp = new THREE.Group(); grp.position.set(x, y, z); if (rot) grp.rotation.set(...rot);
    const core = new THREE.Mesh(geo, furMat(color)); core.scale.set(sx, sy, sz); grp.add(core); if (casts(sx, sy, sz)) parts.push(core);
    const n = shells > 0 ? Math.max(2, Math.round(sh * shells)) : 0;
    for (let i = 1; i <= n; i++) {
      const k = i / n;
      const m = new THREE.MeshStandardMaterial({ color: new THREE.Color(color).multiplyScalar(0.93 + 0.1 * k), roughness: 1, transparent: true, alphaMap: T.shellAlpha, alphaTest: 0.02, opacity: 0.4 * (1 - k * 0.8), depthWrite: false });
      const s = new THREE.Mesh(shellGeo, m); const f = 1 + k * 0.045; s.scale.set(sx * f, sy * f, sz * f); grp.add(s);
    }
    g.add(grp); return grp;
  }
  function part(g, mat, x, y, z, sx, sy, sz, rot) { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.scale.set(sx, sy, sz); if (rot) m.rotation.set(...rot); if (casts(sx, sy, sz)) parts.push(m); g.add(m); return m; }
  const eyeMat = new THREE.MeshPhysicalMaterial({ color: 0x07080a, roughness: 0.1, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.05 });
  const shine = new THREE.MeshBasicMaterial({ color: 0xffffff });
  function eye(x, y, z, r) {
    const g = new THREE.Group(); g.position.set(x, y, z); part(g, eyeMat, 0, 0, 0, r, r * 1.15, r * 0.8);
    const h = new THREE.Mesh(geo, shine); h.scale.setScalar(r * 0.28); h.position.set(-r * 0.3, r * 0.4, r * 0.62); g.add(h);
    const h2 = new THREE.Mesh(geo, shine); h2.scale.setScalar(r * 0.12); h2.position.set(r * 0.35, -r * 0.3, r * 0.66); g.add(h2); return g;
  }

  const root = new THREE.Group(), body = new THREE.Group(); root.add(body);
  const u = { body, arms: [], feet: [], eyes: [], ears: null, head: null };
  let eyeY, height;

  if (kind === 'bunny') {
    const cream = 0xf0e0cf, belly = 0xfbf1e6, pink = 0xe3a3b4;
    fur(body, cream, 0, 0.55, 0, 0.34, 0.44, 0.3); fur(body, belly, 0, 0.52, 0.14, 0.24, 0.34, 0.2, 4);
    fur(body, cream, -0.2, 0.3, -0.06, 0.2, 0.2, 0.24); fur(body, cream, 0.2, 0.3, -0.06, 0.2, 0.2, 0.24); fur(body, belly, 0, 0.32, -0.3, 0.11, 0.11, 0.11, 6);
    const head = new THREE.Group(); head.position.set(0, 1.04, 0.02); body.add(head); u.head = head;
    fur(head, cream, 0, 0, 0, 0.31, 0.28, 0.28); fur(head, cream, -0.16, -0.1, 0.12, 0.15, 0.12, 0.14, 5); fur(head, cream, 0.16, -0.1, 0.12, 0.15, 0.12, 0.14, 5); fur(head, belly, 0, -0.1, 0.2, 0.1, 0.07, 0.08, 4);
    const earL = new THREE.Group(), earR = new THREE.Group();
    [[earL, -1], [earR, 1]].forEach(([e, s]) => { e.position.set(0.13 * s, 0.2, -0.02); head.add(e); fur(e, cream, 0, 0.3, 0, 0.085, 0.34, 0.07, 6); part(e, std(pink, { roughness: 0.7 }), 0, 0.3, 0.04, 0.05, 0.27, 0.03); e.rotation.z = -0.14 * s; });
    u.ears = [earL, earR];
    part(head, std(pink, { roughness: 0.45 }), 0, -0.03, 0.28, 0.04, 0.03, 0.025);
    u.eyes = [eye(-0.115, 0.03, 0.245, 0.036), eye(0.115, 0.03, 0.245, 0.036)]; u.eyes.forEach(e => head.add(e));
    const wm = new THREE.MeshStandardMaterial({ color: 0xfff8f0, roughness: 0.5 });
    [-1, 1].forEach(s => [-0.03, 0.02, 0.07].forEach((dy, i) => { const w = new THREE.Mesh(new THREE.CylinderGeometry(0.003, 0.001, 0.3, 5), wm); w.position.set(0.2 * s, -0.08 - dy + 0.06, 0.26); w.rotation.z = Math.PI / 2 + s * (0.12 - i * 0.12); w.rotation.y = -s * 0.35; head.add(w); }));
    const bowM = std(0xd9728f, { roughness: 0.5 });
    part(head, bowM, 0.2, 0.2, 0.1, 0.07, 0.05, 0.04, [0, 0, 0.5]); part(head, bowM, 0.3, 0.18, 0.1, 0.07, 0.05, 0.04, [0, 0, -0.5]); part(head, std(0xc25a78, { roughness: 0.5 }), 0.25, 0.19, 0.11, 0.03, 0.03, 0.03);
    const armL = new THREE.Group(), armR = new THREE.Group();
    [[armL, -1], [armR, 1]].forEach(([a, s]) => { a.position.set(0.3 * s, 0.78, 0.12); body.add(a); fur(a, cream, 0, -0.2, 0.02, 0.085, 0.24, 0.09, 5); fur(a, belly, 0, -0.43, 0.04, 0.08, 0.06, 0.09, 3); });
    u.arms = [armL, armR];
    u.feet = [new THREE.Group(), new THREE.Group()];
    u.feet.forEach((f, i) => { const s = i ? 1 : -1; f.position.set(0.2 * s, 0.1, 0.14); root.add(f); fur(f, cream, 0, 0, 0.1, 0.12, 0.08, 0.24, 5); fur(f, belly, 0, -0.02, 0.2, 0.08, 0.05, 0.1, 3); });
    eyeY = 1.07; height = 1.9;
  } else {
    const slate = 0x2b3a4a, cream = 0xf5ead9, gold = 0xf0a43a, orange = 0xe88a2a;
    const feather = (c, o) => std(c, Object.assign({ roughness: 0.5, bumpMap: T.featherBump, bumpScale: 0.01 }, o));
    part(body, feather(slate), 0, 0.58, 0, 0.37, 0.5, 0.31); part(body, feather(cream, { roughness: 0.6 }), 0, 0.56, 0.15, 0.28, 0.4, 0.2); part(body, feather(slate), 0, 0.18, -0.22, 0.12, 0.07, 0.2, [0.5, 0, 0]);
    const head = new THREE.Group(); head.position.set(0, 1.12, 0.02); body.add(head); u.head = head;
    part(head, feather(slate), 0, 0, 0, 0.29, 0.27, 0.27);
    part(head, feather(cream, { roughness: 0.6 }), -0.12, -0.05, 0.16, 0.12, 0.12, 0.09); part(head, feather(cream, { roughness: 0.6 }), 0.12, -0.05, 0.16, 0.12, 0.12, 0.09);
    part(head, std(gold, { roughness: 0.35 }), 0, -0.04, 0.27, 0.09, 0.04, 0.14, [0.12, 0, 0]); part(head, std(orange, { roughness: 0.35 }), 0, -0.09, 0.25, 0.07, 0.025, 0.1);
    u.eyes = [eye(-0.11, 0.05, 0.22, 0.036), eye(0.11, 0.05, 0.22, 0.036)]; u.eyes.forEach(e => head.add(e));
    const armL = new THREE.Group(), armR = new THREE.Group();
    [[armL, -1], [armR, 1]].forEach(([a, s]) => { a.position.set(0.37 * s, 0.88, 0); body.add(a); part(a, feather(slate), 0.05 * s, -0.24, 0, 0.05, 0.3, 0.15, [0, 0, 0.18 * s]); });
    u.arms = [armL, armR];
    u.feet = [new THREE.Group(), new THREE.Group()];
    const fm = std(orange, { roughness: 0.45 });
    u.feet.forEach((f, i) => { const s = i ? 1 : -1; f.position.set(0.16 * s, 0.05, 0.14); root.add(f); part(f, fm, 0, 0, 0.08, 0.12, 0.035, 0.19); [-0.07, 0, 0.07].forEach(dx => part(f, fm, dx, 0, 0.24, 0.035, 0.03, 0.06)); });
    eyeY = 1.17; height = 1.4;
  }

  /* ---- animation: the original idle (breathing, head sway, blinks, ear / arm wiggles) + a walk / waddle / hop cycle ---- */
  const ph = kind === 'bunny' ? 0 : 1.7;
  let gait = 0, mvAmt = 0, lean = 0, tm = 0;
  function update(t, dt, mv = { speed: 0, run: 0 }) {
    tm = t + ph; const tt = tm;
    const goal = Math.min(1, mv.speed / 2.2); mvAmt += (goal - mvAmt) * Math.min(1, dt * 9); lean += ((mv.run || 0) * mvAmt - lean) * Math.min(1, dt * 6);
    gait += dt * mv.speed * (kind === 'bunny' ? 3.1 : 3.6);
    const g = gait, m = mvAmt;
    u.body.scale.y = 1 + Math.sin(tt * 2) * 0.012;
    u.head.rotation.y = Math.sin(tt * 0.7) * 0.12 * (1 - m * 0.7); u.head.rotation.z = Math.sin(tt * 0.9) * 0.03;
    const bl = (Math.sin(tt * 1.3 + ph) > 0.985 || (tt % 4.2) > 4.08) ? 0.1 : 1; u.eyes.forEach(e => { e.scale.y = bl; });
    for (let i = 0; i < 2; i++) {
      const s = i ? 1 : -1, sw = Math.sin(g + i * Math.PI);
      u.feet[i].position.z = 0.14 + sw * (kind === 'bunny' ? 0.17 : 0.1) * m;
      u.feet[i].position.y = (kind === 'bunny' ? 0.1 : 0.05) + Math.max(0, Math.cos(g + i * Math.PI)) * 0.09 * m;
      u.arms[i].rotation.x = -sw * (kind === 'bunny' ? 0.75 : 0.35) * m;
      u.arms[i].rotation.z = s * (kind === 'bunny' ? 0.08 : 0.08 + 0.35 * m * (0.5 + 0.5 * Math.sin(g * 2 + i)) + 0.25 * lean) + (i ? -1 : 1) * Math.sin(tt * 1.6) * 0.05 * (1 - m);
    }
    if (kind === 'bunny') {
      u.body.position.y = Math.abs(Math.sin(g * 0.5 + 0.0)) * 0.1 * m;
      u.ears[0].rotation.z = 0.14 + Math.sin(tt * 1.7) * 0.05 + Math.sin(g) * 0.07 * m; u.ears[1].rotation.z = -0.14 - Math.sin(tt * 1.7 + 1) * 0.05 - Math.sin(g) * 0.07 * m;
      u.ears[0].rotation.x = Math.sin(tt * 1.1) * 0.04 - (0.2 * m + 0.35 * lean) - Math.abs(Math.sin(g * 0.5)) * 0.15 * m; u.ears[1].rotation.x = -(0.2 * m + 0.35 * lean) - Math.abs(Math.sin(g * 0.5)) * 0.15 * m;
      u.body.rotation.x = 0.08 * m + 0.14 * lean;
    } else {
      u.body.rotation.z = Math.sin(g * 0.5) * 0.14 * m; u.body.position.y = Math.abs(Math.sin(g * 0.5)) * 0.035 * m; u.body.rotation.x = 0.06 * m + 0.2 * lean;
    }
  }
  root.traverse(o => { if (o.isMesh && parts.indexOf(o) >= 0) o.castShadow = true; });
  return { group: root, kind, eyeY, height, update, castMeshes: parts, parts: u };
}
