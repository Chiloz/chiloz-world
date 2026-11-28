/* cast.js — the Penguin and Rabbit Cast (60 characters: 30 penguins + 30 rabbits, 15 male / 15 female each) as an ES module.
   Extracted from Penguin_and_Rabbit_Cast.html (changed since: the head now hangs off the body, it used to float beside it). Cast.makeRoster(species) -> specs, Cast.buildCharacter(spec) -> THREE.Group (feet at y=0, faces +Z). */
/* global THREE */
const root = window;
const T = root.THREE, PI = Math.PI;

/* ---------- shared geometry and textures ---------- */
/* body detail (quality.js `chars`): 0 = phone, 1 = laptop, 2 = original. It applies to characters built AFTER it is set. */
const SEG = [[16, 12, 16], [24, 16, 24], [32, 22, 40]], GEOS = [];
let DETAIL = 2;
const sphere = d => GEOS[d] || (GEOS[d] = new T.SphereGeometry(1, SEG[d][0], SEG[d][1]));
let geo = sphere(2);
const gcache = {};
function bandGeo(y0, y1, ps, pl) {
  ps = ps || 0; pl = pl || PI * 2;
  const k = [y0, y1, ps, pl, DETAIL].join('|');
  if (!gcache[k]) gcache[k] = new T.SphereGeometry(1, SEG[DETAIL][2], DETAIL ? 14 : 8, ps, pl, Math.acos(y1), Math.acos(y0) - Math.acos(y1));
  return gcache[k];
}
let LOD = 3, ready = false, furBump, shellAlpha, featherBump, eyeMat, shineMat;
function canvasTex(size, draw, rep) {
  const c = document.createElement('canvas'); c.width = c.height = size;
  draw(c.getContext('2d'), size);
  const t = new T.CanvasTexture(c); t.wrapS = t.wrapT = T.RepeatWrapping; t.repeat.set(rep, rep); t.anisotropy = 4; return t;
}
function init() {
  if (ready) return; ready = true;
  let s = 7; const r = () => { s = (s * 16807) % 2147483647; return s / 2147483647; };
  furBump = canvasTex(512, (g, n) => {
    g.fillStyle = '#808080'; g.fillRect(0, 0, n, n);
    for (let i = 0; i < 9000; i++) {
      const x = r() * n, y = r() * n, l = 4 + r() * 8, a = (r() - .5) * .8, v = 100 + r() * 120 | 0;
      g.strokeStyle = `rgb(${v},${v},${v})`; g.lineWidth = 1; g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.sin(a) * l, y + Math.cos(a) * l); g.stroke();
    }
  }, 5);
  shellAlpha = canvasTex(512, (g, n) => {
    g.fillStyle = '#000'; g.fillRect(0, 0, n, n);
    for (let i = 0; i < 7000; i++) { const v = 120 + r() * 135 | 0; g.fillStyle = `rgb(${v},${v},${v})`; g.beginPath(); g.arc(r() * n, r() * n, .8 + r() * 1.2, 0, 6.3); g.fill(); }
  }, 6);
  featherBump = canvasTex(512, (g, n) => {
    g.fillStyle = '#808080'; g.fillRect(0, 0, n, n);
    for (let y = 0; y < n; y += 10) for (let x = (y / 10 % 2) * 8; x < n; x += 16) {
      const gr = g.createRadialGradient(x, y, 1, x, y, 10); gr.addColorStop(0, '#b0b0b0'); gr.addColorStop(1, '#707070');
      g.fillStyle = gr; g.beginPath(); g.ellipse(x, y, 8, 6, 0, 0, 6.3); g.fill();
    }
  }, 4);
  eyeMat = new T.MeshPhysicalMaterial({ color: 0x07080a, roughness: .1, clearcoat: 1, clearcoatRoughness: .05 });
  shineMat = new T.MeshBasicMaterial({ color: 0xffffff });
}
const furMats = {}, shellMats = {};
function furMat(c) { return furMats[c] || (furMats[c] = new T.MeshStandardMaterial({ color: c, roughness: .95, bumpMap: furBump, bumpScale: 1.2 })); }
function shellMat(c, i, n) {
  const k = c + '|' + i + '|' + n;
  if (!shellMats[k]) { const q = i / n; shellMats[k] = new T.MeshStandardMaterial({ color: new T.Color(c).multiplyScalar(.93 + .1 * q), roughness: 1, transparent: true, alphaMap: shellAlpha, alphaTest: .02, opacity: .55 * (1 - q * .8), depthWrite: false }); }
  return shellMats[k];
}
function std(c, o) { return new T.MeshStandardMaterial(Object.assign({ color: c, roughness: .9, metalness: 0 }, o || {})); }
function fur(p, color, x, y, z, sx, sy, sz, shells, rot) {
  const g = new T.Group(); g.position.set(x, y, z); if (rot) g.rotation.set(rot[0], rot[1], rot[2]);
  const core = new T.Mesh(geo, furMat(color)); core.scale.set(sx, sy, sz); core.castShadow = core.receiveShadow = true; g.add(core);
  const n = shells === undefined ? LOD : Math.min(shells, LOD);
  for (let i = 1; i <= n; i++) { const f = 1 + i / n * .045, s = new T.Mesh(geo, shellMat(color, i, n)); s.scale.set(sx * f, sy * f, sz * f); g.add(s); }
  p.add(g); return g;
}
function part(p, mat, x, y, z, sx, sy, sz, rot) {
  const m = new T.Mesh(geo, mat); m.position.set(x, y, z); m.scale.set(sx, sy, sz); if (rot) m.rotation.set(rot[0], rot[1], rot[2]);
  m.castShadow = m.receiveShadow = true; p.add(m); return m;
}
function eye(x, y, z, r, lashes) {
  const g = new T.Group(); g.position.set(x, y, z);
  part(g, eyeMat, 0, 0, 0, r, r * 1.15, r * .8);
  const h = new T.Mesh(geo, shineMat); h.scale.setScalar(r * .28); h.position.set(-r * .3, r * .4, r * .62); g.add(h);
  const h2 = new T.Mesh(geo, shineMat); h2.scale.setScalar(r * .12); h2.position.set(r * .35, -r * .3, r * .66); g.add(h2);
  if (lashes) {
    const s = x < 0 ? -1 : 1, lm = new T.MeshStandardMaterial({ color: 0x0b0b0d, roughness: .6 });
    for (let i = 0; i < 3; i++) {
      const l = new T.Mesh(new T.CylinderGeometry(.0035, .0015, r * 1.1, 4), lm);
      l.position.set(s * r * (.75 + i * .22), r * (.95 - i * .2), r * .5); l.rotation.z = -s * (.6 + i * .35); g.add(l);
    }
  }
  return g;
}

/* ---------- cloth patterns ---------- */
const ptex = {};
function pattern(name, c, rep) {
  const key = name + c + rep; if (ptex[key]) return ptex[key];
  const col = new T.Color(c), lum = .3 * col.r + .59 * col.g + .11 * col.b;
  const alt = lum > .5 ? '#2b2b33' : '#f3e9d6';
  const tex = canvasTex(128, (g, n) => {
    g.fillStyle = c; g.fillRect(0, 0, n, n);
    if (name === 'stripe') { g.fillStyle = alt; for (let i = 0; i < 4; i++) g.fillRect(0, i * 32 + 4, n, 10); }
    else if (name === 'plaid') { g.globalAlpha = .45; g.fillStyle = alt; for (let i = 0; i < 2; i++) { g.fillRect(i * 64 + 8, 0, 14, n); g.fillRect(0, i * 64 + 8, n, 14); } g.globalAlpha = 1; }
    else if (name === 'dots') { g.fillStyle = alt; for (let y = 16; y < n; y += 32) for (let x = (y / 32 % 2) * 16 + 16; x < n + 16; x += 32) { g.beginPath(); g.arc(x, y, 6, 0, 6.3); g.fill(); } }
    else if (name === 'kente') {
      const cols = ['#f2b134', '#2fa36b', '#d94f4f', '#1b1b1f']; const w = n / 8;
      for (let i = 0; i < 8; i++) { g.fillStyle = cols[i % 4]; g.fillRect(i * w, 0, w, n); }
      g.fillStyle = '#f3e9d6'; for (let y = 0; y < n; y += 32) g.fillRect(0, y + 12, n, 5);
    } else if (name === 'tapa') {
      g.fillStyle = '#7a4a2b'; g.fillRect(0, 0, n, n); g.strokeStyle = '#f1e3c8'; g.lineWidth = 6; g.beginPath();
      for (let x = 0; x <= n; x += 16) g.lineTo(x, x / 16 % 2 ? 40 : 24); g.stroke();
      g.strokeStyle = '#1d1511'; g.beginPath(); for (let x = 0; x <= n; x += 16) g.lineTo(x, x / 16 % 2 ? 100 : 84); g.stroke();
      g.fillStyle = '#1d1511'; for (let x = 8; x < n; x += 32) { g.beginPath(); g.moveTo(x, 58); g.lineTo(x + 8, 66); g.lineTo(x, 74); g.lineTo(x - 8, 66); g.fill(); }
    } else if (name === 'floral') {
      for (let y = 20; y < n + 20; y += 64) for (let x = (y / 64 % 2) * 32 + 20; x < n + 32; x += 64) {
        g.fillStyle = alt; for (let k = 0; k < 5; k++) { g.beginPath(); g.arc(x + Math.cos(k * 1.256) * 9, y + Math.sin(k * 1.256) * 9, 7, 0, 6.3); g.fill(); }
        g.fillStyle = '#f2b134'; g.beginPath(); g.arc(x, y, 5, 0, 6.3); g.fill();
      }
    }
  }, rep);
  return (ptex[key] = tex);
}
function cloth(c, p, rep) {
  const o = { roughness: .85, side: T.DoubleSide };
  if (p) { o.map = pattern(p, c, rep || 3); o.color = 0xffffff; } else o.color = c;
  return new T.MeshStandardMaterial(o);
}
function ringAt(rx, rz, y, tube, mat) {
  const pts = []; for (let i = 0; i < 48; i++) { const a = i / 48 * PI * 2; pts.push(new T.Vector3(Math.cos(a) * rx, y, Math.sin(a) * rz)); }
  const m = new T.Mesh(new T.TubeGeometry(new T.CatmullRomCurve3(pts, true), 64, tube, 8, true), mat); m.castShadow = true; return m;
}
function strap(pts, tube, mat) {
  const m = new T.Mesh(new T.TubeGeometry(new T.CatmullRomCurve3(pts), 24, tube, 6, false), mat); m.castShadow = true; return m;
}
const GOLD = std(0xe8b84a, { roughness: .35, metalness: .4 });

/* ---------- builder ---------- */
function buildCharacter(spec) {
  init();
  const isB = spec.species === 'bunny', fem = spec.sex === 'f', col = spec.colors;
  /* Up = what walking and posing move (body AND head together); Tg = the body's width/depth shape inside it, so a wide build never squashes the head */
  const G = new T.Group(), Up = new T.Group(), Tg = new T.Group(); G.add(Up); Up.add(Tg);
  const D = isB ? { cy: .55, rx: .34, ry: .44, rz: .3 } : { cy: .58, rx: .37, ry: .5, rz: .31 };
  const Hc = isB ? { y: 1.04, rx: .31, ry: .28, rz: .28 } : { y: 1.12, rx: .29, ry: .27, rz: .27 };
  const E = isB ? { x: .115, y: .03, z: .245 } : { x: .11, y: .05, z: .22 };
  const H = new T.Group(); H.position.set(0, Hc.y + Math.min(.4, Math.max(0, spec.gx - 1)) * .22, .02);   // wide builds sit the head a little higher, or the chin sinks into the collar
  H.scale.setScalar(spec.head); Up.add(H);
  const eyes = [eye(-E.x, E.y, E.z, .036 * (fem ? 1.08 : 1), fem), eye(E.x, E.y, E.z, .036 * (fem ? 1.08 : 1), fem)];
  eyes.forEach(e => H.add(e));
  const arms = [new T.Group(), new T.Group()], feet = [new T.Group(), new T.Group()];
  const mus = spec.m, fs = spec.feet;
  let ears = null, earBase = null;

  if (isB) {
    const coat = col.main, belly = col.belly, pink = col.inner;
    fur(Tg, coat, 0, .55, 0, .34, .44, .3);
    fur(Tg, belly, 0, .52, .14, .24, .34, .2, 2);
    fur(Tg, coat, -.2, .3, -.06, .2, .2, .24); fur(Tg, coat, .2, .3, -.06, .2, .2, .24);
    fur(Tg, belly, 0, .32, -.3 * spec.gz ** .3, .11 * spec.tail, .11 * spec.tail, .11 * spec.tail, 3);
    if (spec.spots) {
      const pm = furMat(col.patch);
      [[.2, .66, .2, .1], [-.12, .4, .26, .08], [-.26, .55, -.12, .1], [.14, .3, -.2, .09]].forEach(a => part(Tg, pm, a[0], a[1], a[2], a[3], a[3], a[3] * .5));
      part(H, pm, .12, .04, .2, .07, .06, .05);
    }
    if (mus > 1.2) { fur(Tg, coat, 0, .74, .08, .3, .16, .2, 2); }
    fur(H, coat, 0, 0, 0, .31, .28, .28);
    fur(H, coat, -.16, -.1, .12, .15, .12, .14, 2); fur(H, coat, .16, -.1, .12, .15, .12, .14, 2);
    fur(H, belly, 0, -.1, .2, .1, .07, .08, 2);
    part(H, std(col.nose, { roughness: .45 }), 0, -.03, .28, .04, .03, .025);
    const earL = new T.Group(), earR = new T.Group(); ears = [earL, earR]; earBase = [];
    [[earL, -1], [earR, 1]].forEach(([e, s], i) => {
      e.position.set(.13 * s, .2, -.02); H.add(e);
      fur(e, coat, 0, .3, 0, .085, .34, .07, 2); part(e, std(pink, { roughness: .7 }), 0, .3, .04, .05, .27, .03);
      const lop = spec.ears === 'lop' || (spec.ears === 'half' && i === 0);
      e.scale.set(1, spec.earLen, 1);
      earBase.push(lop ? -1.25 * s : -.14 * s); e.rotation.z = earBase[i]; if (lop) e.rotation.x = .15;
    });
    const wm = new T.MeshStandardMaterial({ color: 0xfff8f0, roughness: .5 });
    [-1, 1].forEach(s => [-.03, .02, .07].forEach((dy, i) => {
      const w = new T.Mesh(new T.CylinderGeometry(.003, .001, .3, 5), wm);
      w.position.set(.2 * s, -.08 - dy + .06, .26); w.rotation.z = PI / 2 + s * (.12 - i * .12); w.rotation.y = -s * .35; H.add(w);
    }));
    [[arms[0], -1], [arms[1], 1]].forEach(([a, s]) => {
      a.position.set(.3 * s, .78, .12); Tg.add(a); a.scale.set(mus, 1, mus);
      fur(a, coat, 0, -.2, .02, .085, .24, .09, 2); fur(a, belly, 0, -.43, .04, .08, .06, .09, 2);
    });
    feet.forEach((f, i) => {
      const s = i ? 1 : -1; f.position.set(.2 * s * spec.gx ** .8, .1, .14); G.add(f); f.scale.set(fs, fs ** .5, fs);
      fur(f, coat, 0, 0, .1, .12, .08, .24, 2); fur(f, belly, 0, -.02, .2, .08, .05, .1, 2);
    });
  } else {
    const back = col.main, cream = col.belly;
    const fm = (c, o) => std(c, Object.assign({ roughness: .5, bumpMap: featherBump, bumpScale: .8 }, o));
    part(Tg, fm(back), 0, .58, 0, .37, .5, .31);
    part(Tg, fm(cream, { roughness: .6 }), 0, .56, .15, .28, .4, .2);
    part(Tg, fm(back), 0, .18, -.22, .12, .07, .2, [.5, 0, 0]);
    if (mus > 1.2) part(Tg, fm(back), 0, .86, .06, .4, .14, .26);
    part(H, fm(back), 0, 0, 0, .29, .27, .27);
    const pm = fm(col.patch, { roughness: .6 });
    part(H, pm, -.12, -.05, .16, .12, .12, .09); part(H, pm, .12, -.05, .16, .12, .12, .09);
    part(H, std(col.beak, { roughness: .35 }), 0, -.04, .27, .09, .04, .14, [.12, 0, 0]);
    part(H, std(col.beakLow, { roughness: .35 }), 0, -.09, .25, .07, .025, .1);
    if (spec.crest) {
      const cm = std(spec.crest, { roughness: .6 });
      [-1, 1].forEach(s => [0, 1, 2].forEach(i => {
        const c = new T.Mesh(new T.ConeGeometry(.012, .13 + i * .02, 4), cm);
        c.position.set(s * (.09 + i * .035), .17 - i * .015, .16 - i * .04); c.rotation.z = -s * (.7 + i * .25); H.add(c);
      }));
    }
    [[arms[0], -1], [arms[1], 1]].forEach(([a, s]) => {
      a.position.set(.37 * s, .88, 0); Tg.add(a); a.scale.set(1, 1, mus ** .7);
      part(a, fm(back), .05 * s, -.24, 0, .05 * mus ** .5, .3, .15, [0, 0, .18 * s]);
    });
    const fo = std(col.feet, { roughness: .45 });
    feet.forEach((f, i) => {
      const s = i ? 1 : -1; f.position.set(.16 * s * spec.gx ** .8, .05, .14); G.add(f); f.scale.set(fs, fs ** .4, fs);
      part(f, fo, 0, 0, .08, .12, .035, .19); [-.07, 0, .07].forEach(dx => part(f, fo, dx, 0, .24, .035, .03, .06));
    });
  }
  if (fem) {
    const bm = new T.MeshBasicMaterial({ color: 0xf29aae, transparent: true, opacity: .55 });
    [-1, 1].forEach(s => { const b = new T.Mesh(geo, bm); b.scale.set(.032, .02, .01); b.position.set(s * (isB ? .17 : .16), isB ? -.02 : -.02, isB ? .215 : .2); b.rotation.y = s * .5; H.add(b); });
  }

  /* ----- clothing ----- */
  const nY = n => D.cy + D.ry * n, nF = n => Math.sqrt(1 - n * n);
  const zs = (n, xn, g) => D.rz * g * Math.sqrt(Math.max(0, 1 - n * n - (xn || 0) * (xn || 0)));
  const band = (y0, y1, g, mat, ps, pl) => { const m = new T.Mesh(bandGeo(y0, y1, ps, pl), mat); m.position.set(0, D.cy, 0); m.scale.set(D.rx * g, D.ry * g, D.rz * g); m.castShadow = m.receiveShadow = true; Tg.add(m); return m; };
  const tring = (n, g, tube, mat) => { const r = ringAt(D.rx * nF(n) * g, D.rz * nF(n) * g, nY(n), tube, mat); Tg.add(r); return r; };
  const flare = (nT, nB, bs, mat) => {
    const yT = nY(nT), yB = nY(nB), rt = nF(nT) * 1.05, m = new T.Mesh(new T.CylinderGeometry(1, bs, 1, 36, 1, true), mat);
    m.scale.set(D.rx * rt, yT - yB, D.rz * rt); m.position.set(0, (yT + yB) / 2, 0); m.castShadow = true; Tg.add(m); return m;
  };
  const dots = (n, g, dip, colors, size, y0) => {
    const f = nF(n);
    for (let i = 0; i < 18; i++) {
      const a = i / 18 * PI * 2, m = new T.Mesh(geo, std(colors[i % colors.length], { roughness: .6 }));
      m.scale.setScalar(size); m.position.set(Math.cos(a) * D.rx * f * g, y0 - dip * (1 + Math.sin(a)) / 2, Math.sin(a) * D.rz * f * g); m.castShadow = true; Tg.add(m);
    }
  };
  const O = spec.outfit, tone = c => new T.Color(c).multiplyScalar(.7).getStyle();

  const TOP = {
    tee(c, p) { band(-.35, .74, 1.045, cloth(c, p, 3)); },
    sweater(c, p) { band(-.4, .8, 1.06, cloth(c, p, 4)); tring(-.4, 1.06, .024, std(tone(c))); tring(.74, 1.06, .045, std(tone(c))); },
    vest(c) { band(-.3, .68, 1.05, cloth(c)); [.5, .25, 0].forEach(n => part(Tg, GOLD, 0, nY(n), zs(n, 0, 1.06), .016, .016, .016)); },
    jacket(c) {
      band(-.5, .76, 1.06, cloth(c)); tring(.72, 1.06, .04, cloth(c));
      const sm = std(0x1d1d22); const seam = new T.Mesh(new T.BoxGeometry(.012, .5, .01), sm); seam.position.set(0, nY(.15), zs(.15, 0, 1.065)); Tg.add(seam);
      [.55, .3, .05, -.2].forEach(n => part(Tg, GOLD, .035, nY(n), zs(n, .1, 1.07), .017, .017, .017));
    },
    sash(c, p) {
      const pts = []; for (let i = 0; i < 40; i++) { const a = i / 40 * PI * 2, n = .1 + .55 * Math.cos(a + .6), f = nF(n) * 1.07; pts.push(new T.Vector3(Math.cos(a) * D.rx * f, nY(n), Math.sin(a) * D.rz * f)); }
      const m = new T.Mesh(new T.TubeGeometry(new T.CatmullRomCurve3(pts, true), 80, .045, 8, true), cloth(c, p, 6)); m.castShadow = true; Tg.add(m);
      part(Tg, GOLD, D.rx * .78, nY(-.45), D.rz * .55, .03, .03, .03);
    },
    apron(c, p) { band(-.75, .45, 1.05, cloth(c, p, 2), PI / 2 - .75, 1.5); tring(-.2, 1.05, .016, cloth(c)); },
  };
  const BOTTOM = {
    shorts(c, p) {
      band(-.97, -.22, 1.06, cloth(c, p, 3));
      if (isB) [-.2, .2].forEach(x => part(Tg, cloth(c, p, 2), x, .3, -.06, .2 * 1.07, .2 * 1.07, .24 * 1.07));
    },
    skirt(c, p) { flare(-.2, -.8, 1.35, cloth(c, p, 4)); tring(-.2, 1.07, .018, std(tone(c))); },
    lavalava(c, p) { flare(-.2, -.97, 1.12, cloth(c, p || 'tapa', 3)); tring(-.2, 1.07, .028, std(0xe8d8b4)); },
    overalls(c) {
      band(-.97, -.05, 1.06, cloth(c)); band(-.05, .38, 1.065, cloth(c), PI / 2 - .5, 1);
      [-1, 1].forEach(s => { const pts = []; for (let k = 0; k <= 6; k++) { const n = .38 + k / 6 * .27; pts.push(new T.Vector3(D.rx * .36 * s, nY(n), zs(n, .36, 1.07))); } Tg.add(strap(pts, .022, cloth(c))); part(Tg, GOLD, D.rx * .33 * s, nY(.38), zs(.38, .33, 1.075), .02, .02, .02); });
    },
  };
  const NECK = {
    scarf(c, p) {
      const m = cloth(c, p, 8); tring(.58, 1.1, .052, m);
      const t = new T.Mesh(new T.BoxGeometry(.08, .28, .022), m); t.position.set(-.1, nY(.58) - .16, zs(.55, -.2, 1.12)); t.rotation.set(-.2, 0, .1); Tg.add(t);
    },
    tie(c, p) {
      const m = cloth(c, p, 2); part(Tg, m, 0, nY(.56), zs(.56, 0, 1.04), .035, .03, .03);
      const b = new T.Mesh(new T.BoxGeometry(.07, .24, .018), m); b.position.set(0, nY(.56) - .15, zs(.4, 0, 1.06)); b.rotation.x = -.2; b.castShadow = true; Tg.add(b);
    },
    bowtie(c) {
      const m = std(c, { roughness: .6 }), y = nY(.6), z = zs(.6, 0, 1.03);
      [-1, 1].forEach(s => { const k = new T.Mesh(new T.ConeGeometry(.05, .08, 5), m); k.position.set(s * .05, y, z); k.rotation.z = s * PI / 2; k.castShadow = true; Tg.add(k); });
      part(Tg, m, 0, y, z, .022, .022, .022);
    },
    bandana(c, p) {
      const m = cloth(c, p, 6); tring(.56, 1.09, .04, m);
      const k = new T.Mesh(new T.ConeGeometry(.09, .15, 3), m); k.rotation.z = PI; k.scale.z = .2; k.position.set(0, nY(.56) - .08, zs(.5, 0, 1.1)); k.castShadow = true; Tg.add(k);
    },
    lei(c) { dots(.5, 1.09, .1, ['#f06a9b', '#f6c744', '#ff8d3a', '#ffffff'], .033, nY(.5)); },
    pearls(c) { dots(.56, 1.08, .05, ['#f6f1ea'], .026, nY(.56)); },
    collar(c) { const r = tring(.64, 1.08, .055, cloth(c)); r.scale.y = .45; r.position.y -= .02; },
  };
  const hr = Hc;
  const dome = (sx, sy, sz, y, mat) => { const m = new T.Mesh(new T.SphereGeometry(1, 28, 14, 0, PI * 2, 0, PI / 2), mat); m.scale.set(hr.rx * sx, hr.ry * sy, hr.rz * sz); m.position.y = y; m.castShadow = true; H.add(m); return m; };
  const disc = (r, h, y, mat, z) => { const m = new T.Mesh(new T.CylinderGeometry(r, r, h, 36), mat); m.position.set(0, y, z || 0); m.castShadow = true; H.add(m); return m; };
  const hring = (n, g, tube, mat) => { const f = nF(n), r = ringAt(hr.rx * f * g, hr.rz * f * g, hr.ry * n, tube, mat); H.add(r); return r; };
  const HEAD = {
    cap(c) {
      dome(1.07, .92, 1.07, hr.ry * .18, cloth(c));
      const b = new T.Mesh(new T.CylinderGeometry(.2, .2, .012, 24, 1, false, -PI / 2, PI), cloth(c)); b.position.set(0, hr.ry * .2, hr.rz * .85); b.scale.z = 1.1; H.add(b);
    },
    beanie(c, p) {
      dome(1.08, 1.02, 1.08, hr.ry * .05, cloth(c, p, 4)); hring(.05, 1.09, .028, std(tone(c)));
      part(H, std(0xf4efe6, { roughness: 1 }), 0, hr.ry * 1.1 + .02, 0, .045, .045, .045);
    },
    tophat(c) {
      disc(.15, .2, hr.ry + .08, std(c, { roughness: .5 })); disc(.23, .014, hr.ry * .88, std(c, { roughness: .5 }));
      disc(.152, .035, hr.ry * .88 + .035, std(0xb3333a, { roughness: .6 }));
    },
    sunhat(c) {
      dome(1.04, .6, 1.04, hr.ry * .3, std(0xe2c27a, { roughness: .95 })); disc(hr.rx * 1.95, .012, hr.ry * .3, std(0xe2c27a, { roughness: .95 }));
      hring(.3, 1.07, .02, cloth(c));
    },
    beret(c) { const m = part(H, cloth(c), hr.rx * .12, hr.ry * .78, 0, hr.rx * 1.12, hr.ry * .38, hr.rz * 1.1, [0, 0, .18]); part(H, cloth(c), hr.rx * .14, hr.ry * 1.08, 0, .015, .03, .015); },
    headband(c, p) { hring(.5, 1.04, .03, cloth(c, p, 6)); },
    headphones(c) {
      const pts = []; for (let i = 0; i <= 16; i++) { const a = i / 16 * PI; pts.push(new T.Vector3(Math.cos(a) * hr.rx * 1.12, Math.sin(a) * hr.ry * 1.18, 0)); }
      H.add(strap(pts, .014, std(0x222228)));
      [-1, 1].forEach(s => part(H, std(c, { roughness: .4 }), s * hr.rx * 1.1, 0, 0, .035, .075, .075));
    },
    glasses() {
      const m = std(0x1d1d22, { roughness: .3 });
      [-1, 1].forEach(s => { const t = new T.Mesh(new T.TorusGeometry(.058, .008, 8, 24), m); t.position.set(s * E.x, E.y, E.z + .03); t.rotation.y = s * .15; H.add(t); });
      const br = new T.Mesh(new T.CylinderGeometry(.006, .006, .06, 6), m); br.position.set(0, E.y + .01, E.z + .04); br.rotation.z = PI / 2; H.add(br);
    },
    flower(c) {
      const g = new T.Group(); g.position.set(-hr.rx * .62, hr.ry * .55, hr.rz * .6); g.rotation.y = -.7; H.add(g);
      const pm = std(c, { roughness: .6 }); for (let k = 0; k < 5; k++) { const a = k * 1.2566; part(g, pm, Math.cos(a) * .045, Math.sin(a) * .045, 0, .04, .04, .02); }
      part(g, std(0xf6c744, { roughness: .5 }), 0, 0, .012, .025, .025, .02);
    },
    bow(c) {
      const m = std(c, { roughness: .5 }), s = hr.rx / .31;
      part(H, m, .2 * s, .22 * s, .1, .07, .05, .04, [0, 0, .5]); part(H, m, .3 * s, .2 * s, .1, .07, .05, .04, [0, 0, -.5]); part(H, std(tone(c), { roughness: .5 }), .25 * s, .21 * s, .11, .03, .03, .03);
    },
    bandana(c, p) {
      const m = cloth(c, p, 6); hring(.45, 1.05, .035, m);
      [-1, 1].forEach(s => part(H, m, s * .07, hr.ry * .45, -hr.rz * .9, .04, .06, .02, [0, 0, s * .6]));
    },
  };
  const EXTRA = {
    cape(c) {
      const yT = nY(.66), yB = nY(-.7), m = new T.Mesh(new T.CylinderGeometry(.92, 1.2, 1, 28, 1, true, PI - 1.2, 2.4), cloth(c));
      m.scale.set(D.rx * 1.1, yT - yB, D.rz * 1.15); m.position.set(0, (yT + yB) / 2, 0); m.castShadow = true; Tg.add(m);
      tring(.64, 1.09, .028, GOLD);
    },
  };
  const put = (tbl, it) => { if (it && tbl[it.t]) tbl[it.t](it.c, it.p); };
  put(TOP, O.top); put(BOTTOM, O.bottom); put(NECK, O.neck); put(HEAD, O.head); put(EXTRA, O.extra);

  Tg.scale.set(spec.gx, 1, spec.gz);
  G.scale.setScalar(spec.h);
  G.userData = { spec, body: Up, shape: Tg, head: H, eyes, arms, feet, ears, earBase, ph: spec.phase,
    armBase: .08 + (mus - 1) * .12, gx: spec.gx, gz: spec.gz };
  return G;
}

function animate(ch, t) {
  const u = ch.userData, tt = t + u.ph;
  u.shape.scale.set(u.gx, 1 + Math.sin(tt * 2) * .012, u.gz);
  u.head.rotation.y = Math.sin(tt * .7) * .12; u.head.rotation.z = Math.sin(tt * .9) * .03;
  const bl = ((tt % 4.2) > 4.08) ? .1 : 1; u.eyes.forEach(e => e.scale.y = bl);
  u.arms[0].rotation.z = -u.armBase + Math.sin(tt * 1.6) * .05; u.arms[1].rotation.z = u.armBase - Math.sin(tt * 1.6) * .05;
  if (u.ears) {
    u.ears[0].rotation.z = u.earBase[0] + Math.sin(tt * 1.7) * .05; u.ears[1].rotation.z = u.earBase[1] - Math.sin(tt * 1.7 + 1) * .05;
  }
  u.feet[0].position.z = .14 + Math.sin(tt * 1.4) * .008;
}

/* ---------- roster ---------- */
function mulberry(a) { return function () { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const BODY = [
  ['Fat', .92, 1.38, 1.32, 1, 1, 1.02], ['Chubby', .98, 1.2, 1.15, 1, 1, 1.05], ['Thin', 1.04, .76, .8, .9, 1, .98],
  ['Slim', 1, .88, .88, 1, 1, 1], ['Muscular', 1.08, 1.12, 1.05, 1.7, 1, .96], ['Tall', 1.26, .95, .95, 1, 1.05, .95],
  ['Short', .78, 1, 1, 1, 1, 1.08], ['Big feet', 1, 1, 1, 1, 1.75, 1], ['Small feet', 1, 1, 1, 1, .55, 1],
  ['Average', 1, 1, 1, 1, 1, 1], ['Pear-shaped', .97, 1.1, 1.12, .9, 1.15, 1], ['Tiny', .66, .9, .9, .9, .9, 1.2],
  ['Giant', 1.34, 1.18, 1.12, 1.25, 1.3, .9], ['Lanky', 1.3, .74, .78, 1, 1.4, .95], ['Stocky', .84, 1.2, 1.12, 1.5, 1.1, 1],
];
const NAMES = {
  penguin: { m: ['Kofi', 'Arjun', 'Wei', 'Manu', 'Tane', 'Mateo', 'Liam', 'Omar', 'Hiro', 'Sione', 'Raj', 'Jabari', 'Finn', 'Diego', 'Kai'],
             f: ['Amara', 'Priya', 'Mei', 'Leilani', 'Aroha', 'Sofia', 'Nia', 'Fatima', 'Yuki', 'Talia', 'Anika', 'Zola', 'Freya', 'Luz', 'Ming'] },
  bunny:   { m: ['Tau', 'Ravi', 'Jun', 'Malik', 'Ezra', 'Pita', 'Ivan', 'Sam', 'Kenji', 'Dev', 'Tomas', 'Ade', 'Luca', 'Mose', 'Hassan'],
             f: ['Salote', 'Meera', 'Lin', 'Imani', 'Ruby', 'Mele', 'Elena', 'Zainab', 'Sakura', 'Divya', 'Chloe', 'Nala', 'Ingrid', 'Tui', 'Rosa'] },
};
// [top, bottom, neck, head, extra]
const TM = [
  [0, 0, 'scarf', 0, 0], [0, 'shorts', 0, 0, 0], ['tee', 'shorts', 0, 'cap', 0], ['vest', 0, 'tie', 0, 0], ['jacket', 0, 0, 0, 0],
  [0, 'lavalava', 'lei', 0, 0], ['sweater', 0, 0, 'beanie', 0], [0, 'overalls', 0, 'cap', 0], [0, 0, 'bowtie', 'tophat', 0],
  ['tee', 0, 'bandana', 'sunhat', 0], [0, 0, 'scarf', 0, 'cape'], [0, 'shorts', 'lei', 'glasses', 0], ['vest', 0, 0, 'beret', 0],
  ['tee', 0, 0, 'headphones', 0], ['jacket', 0, 0, 'glasses', 0],
];
const TF = [
  [0, 0, 'pearls', 'bow', 0], [0, 'skirt', 0, 'flower', 0], [0, 'lavalava', 'lei', 'flower', 0], ['tee', 'skirt', 0, 0, 0], ['sash', 0, 'pearls', 0, 0],
  ['jacket', 0, 0, 'headband', 0], ['sweater', 0, 'scarf', 'beanie', 0], [0, 'overalls', 0, 'bandana', 0], [0, 0, 'scarf', 'bow', 0],
  ['vest', 'shorts', 0, 'sunhat', 0], ['tee', 0, 'collar', 'beret', 0], ['apron', 0, 0, 'headband', 0], [0, 0, 0, 'flower', 'cape'],
  [0, 'skirt', 'bandana', 'glasses', 0], ['tee', 'shorts', 0, 'headphones', 0],
];
const CL = ['#d94f4f', '#2f7fd1', '#2fa36b', '#f2b134', '#7a4fc4', '#e8714a', '#17a2a2', '#d65f9a', '#34495e', '#f4efe6', '#a8452e', '#6fae3d'];
const PATTERNS = { scarf: ['kente', 'plaid', 'stripe', null], skirt: ['floral', 'plaid', 'dots', null], sash: ['stripe'], sweater: ['stripe', null], bandana: ['dots', null], headband: ['kente', null], beanie: ['stripe', null], tee: [null, 'stripe'], tie: ['stripe', null], shorts: [null, 'plaid'], apron: ['plaid', 'dots'], lavalava: ['tapa'] };
const LABEL = { tee: 'T-shirt', sweater: 'Sweater', vest: 'Vest', jacket: 'Mandarin-collar jacket', sash: 'Sari-style sash', apron: 'Apron', shorts: 'Shorts', skirt: 'Skirt', lavalava: 'Lavalava wrap', overalls: 'Overalls', scarf: 'Scarf', tie: 'Necktie', bowtie: 'Bow tie', bandana: 'Neckerchief', lei: 'Flower lei', pearls: 'Pearl necklace', collar: 'Round collar', cap: 'Cap', beanie: 'Beanie', tophat: 'Top hat', sunhat: 'Straw hat', beret: 'Beret', headband: 'Headband', headphones: 'Headphones', glasses: 'Round glasses', flower: 'Flower', bow: 'Bow', cape: 'Cape' };
const PENGUIN_BACK = [['Black', '#232b34'], ['Charcoal', '#3a4048'], ['Slate', '#354859'], ['Navy', '#1f3354'], ['Brown', '#4a3426'], ['Chocolate', '#3a2a22'], ['Grey', '#6a717a'], ['Snow white', '#e9edf2'], ['Tan', '#8a6b4c'], ['Midnight', '#16202c']];
const PENGUIN_PATCH = ['#f5ead9', '#fbf6ee', '#f4c24d', '#f2a14a', '#e8e0d2'];
const BEAKS = [['#f0a43a', '#e88a2a'], ['#e8762a', '#d0601f'], ['#f2c53d', '#e0a92c'], ['#d9482f', '#b8361f']];
const FEET = ['#e88a2a', '#f0a43a', '#d9622b', '#e8b53a', '#cf7a4a'];
const COATS = [['White', '#f4f1ec', '#fffdf9', '#f2b7c4', '#d9c9b6'], ['Black', '#26262a', '#4a4a50', '#c98a98', '#f1ede6'], ['Chocolate', '#6b4631', '#d8bfa6', '#d9a4a8', '#f1ede6'],
  ['Tan', '#c79a68', '#ecd7b6', '#e8b2a6', '#f5ead7'], ['Grey', '#8b8f96', '#d6d9dd', '#e2aab5', '#f3f3f3'], ['Caramel', '#b7773f', '#f0d5aa', '#e4a58f', '#fbf0dc'],
  ['Cream', '#efddc2', '#fbf2e3', '#f1b9b0', '#c79a68'], ['Golden', '#d9a441', '#f6e1a6', '#eeb49b', '#fff3cf'], ['Fawn', '#a98467', '#e6d3bf', '#dba7a0', '#f3e8da'],
  ['Slate blue', '#6f7f94', '#c9d1db', '#d9a9b7', '#f2f4f7'], ['Ginger', '#c9642b', '#f4d2ae', '#eaa58d', '#fff1de']];

function makeRoster(species) {
  const isB = species === 'bunny', out = [];
  ['m', 'f'].forEach((sex, si) => {
    for (let i = 0; i < 15; i++) {
      const r = mulberry((isB ? 900 : 100) + si * 50 + i * 7 + 3);
      const b = BODY[(i * (isB ? 4 : 1) + si * 5 + (isB ? 3 : 0)) % 15];
      const j = () => 1 + (r() - .5) * .08;
      const tpl = (sex === 'm' ? TM : TF)[(i * (isB ? 2 : 1) + (isB ? 5 : 0)) % 15].slice();
      if (isB && tpl[3] === 'tophat') tpl[3] = 'beret';
      const used = []; const pick = () => { let c; do { c = CL[Math.floor(r() * CL.length)]; } while (used.includes(c) && used.length < CL.length); used.push(c); return c; };
      const mk = (t, c) => { if (!t) return null; const pl = PATTERNS[t]; return { t, c: pick(), p: pl ? pl[Math.floor(r() * pl.length)] : null }; };
      const outfit = { top: mk(tpl[0]), bottom: mk(tpl[1]), neck: mk(tpl[2]), head: mk(tpl[3]), extra: mk(tpl[4]) };
      const spec = { id: `${species}-${sex}-${String(i + 1).padStart(2, '0')}`, species, sex, name: NAMES[species][sex][i], build: b[0],
        h: b[1] * j(), gx: b[2] * j(), gz: b[3] * j(), m: b[4], feet: b[5] * j(), head: b[6], outfit, phase: r() * 20, notes: [] };
      if (isB) {
        const c = COATS[(i * 2 + si * 5 + 3) % COATS.length];
        spec.colors = { main: c[1], belly: c[2], inner: c[3], patch: c[4], nose: i % 3 ? '#e3a3b4' : '#5a3a3a' }; spec.coat = c[0];
        spec.ears = i % 5 === 2 ? 'lop' : (i % 7 === 3 ? 'half' : 'up'); spec.earLen = .9 + r() * .4; spec.tail = .9 + r() * .3; spec.spots = i % 4 === 1;
        spec.notes.push(c[0] + ' coat'); if (spec.ears === 'lop') spec.notes.push('lop ears'); if (spec.ears === 'half') spec.notes.push('one floppy ear'); if (spec.spots) spec.notes.push('spotted');
      } else {
        const bk = PENGUIN_BACK[(i * 3 + si * 4) % PENGUIN_BACK.length], bc = BEAKS[(i + si) % BEAKS.length];
        const snow = bk[0] === 'Snow white';
        spec.colors = { main: bk[1], belly: snow ? '#ffffff' : (i % 2 ? '#f5ead9' : '#fbf6ee'), patch: PENGUIN_PATCH[(i + si * 2) % PENGUIN_PATCH.length], beak: bc[0], beakLow: bc[1], feet: FEET[(i * 2 + si) % FEET.length] };
        spec.coat = bk[0]; if (i % 6 === 2) spec.crest = '#f2c53d';
        spec.notes.push(bk[0] + ' back'); if (spec.crest) spec.notes.push('yellow crest');
      }
      spec.outfitLabel = ['top', 'bottom', 'neck', 'head', 'extra'].map(k => outfit[k] && LABEL[outfit[k].t]).filter(Boolean);
      out.push(spec);
    }
  });
  return out;
}

export const Cast = { buildCharacter, makeRoster, animate, setLOD: n => { LOD = n; }, setDetail: d => { DETAIL = Math.max(0, Math.min(2, d | 0)); geo = sphere(DETAIL); } };
