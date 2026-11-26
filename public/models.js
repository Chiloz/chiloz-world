/* models.js: GLB asset loader (Phase 6). Only runs with ?glb=1 (?glb=0 or nothing = code-built world).
   Turns the packs into plain geometry in the layout the game's own tree / sway shaders expect, so no new
   material types are needed. Anything that fails to load is simply left out and the code-built version stays (G-06). */
import { mulberry32 } from './config.js';

export const GLB_ON = new URLSearchParams(location.search).get('glb') === '1';
const BASE = 'assets/models/';
const status = { on: GLB_ON, species: [], cover: [], errors: [] };
export const glbStatus = () => status;

const addScript = src => new Promise((res, rej) => {
  const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = () => rej(new Error('script ' + src)); document.head.appendChild(s);
});
const timed = (p, ms, what) => new Promise((res, rej) => {
  const t = setTimeout(() => rej(new Error('timeout ' + what)), ms);
  p.then(v => { clearTimeout(t); res(v); }, e => { clearTimeout(t); rej(e); });
});
const fail = (what, e) => { status.errors.push(what + ': ' + ((e && e.message) || 'load failed')); console.warn('[glb] ' + what + ' failed, using the code-built version', e); };

/* every primitive of one named node as { mat, image, geo } with positions in model space, node offset removed (G-08) */
function parts(gltf, name) {
  const node = gltf.scene.getObjectByName(name); if (!node) throw new Error('node ' + name + ' missing');
  node.position.set(0, 0, 0); node.updateMatrixWorld(true);
  const out = [];
  node.traverse(m => {
    if (!m.isMesh) return;
    const g = m.geometry.clone(); g.applyMatrix4(m.matrixWorld);
    const mat = m.material;
    out.push({ mat: mat.name, image: mat.map && mat.map.image, geo: g });
  });
  return out;
}

/* plain float arrays; V is flipped because the game's leaf / bark textures are stored bottom-up */
function raw(geo) {
  const read = (a, n) => { const o = new Float32Array(a.count * n); for (let i = 0; i < a.count; i++) { o[i * n] = a.getX(i); o[i * n + 1] = a.getY(i); if (n > 2) o[i * n + 2] = a.getZ(i); } return o; };
  const pos = read(geo.attributes.position, 3), nor = read(geo.attributes.normal, 3), uv = read(geo.attributes.uv, 2);
  for (let i = 1; i < uv.length; i += 2) uv[i] = 1 - uv[i];
  const idx = geo.index ? Array.from(geo.index.array) : Array.from({ length: pos.length / 3 }, (_, i) => i);
  return { pos, nor, uv, idx };
}

/* connected pieces (one leaf card, one twig...) as lists of vertex indices per triangle */
function islands(r) {
  const par = new Int32Array(r.pos.length / 3).map((_, i) => i), find = i => { while (par[i] !== i) i = par[i] = par[par[i]]; return i; };
  for (let i = 0; i < r.idx.length; i += 3) { par[find(r.idx[i + 1])] = find(r.idx[i]); par[find(r.idx[i + 2])] = find(r.idx[i]); }
  const map = new Map();
  for (let i = 0; i < r.idx.length; i += 3) { const k = find(r.idx[i]); (map.get(k) || map.set(k, []).get(k)).push(r.idx[i], r.idx[i + 1], r.idx[i + 2]); }
  return Array.from(map.values());
}

/* build a geometry from the chosen pieces; grow() scales a piece about its own centre to keep the crown full */
function build(r, pieces, grow, shade) {
  const P = [], N = [], U = [], C = [], W = [], I = []; let n = 0;
  pieces.forEach((tri, k) => {
    const remap = new Map(), verts = Array.from(new Set(tri)), c = [0, 0, 0];
    verts.forEach(v => { for (let a = 0; a < 3; a++) c[a] += r.pos[v * 3 + a] / verts.length; });
    verts.forEach(v => {
      const p = [0, 1, 2].map(a => c[a] + (r.pos[v * 3 + a] - c[a]) * grow);
      const s = shade(p, v, k);
      remap.set(v, n++); P.push(p[0], p[1], p[2]); N.push(s.n[0], s.n[1], s.n[2]); U.push(r.uv[v * 2], r.uv[v * 2 + 1]); C.push(s.c, s.c, s.c); W.push(s.w[0], s.w[1], s.w[2]);
    });
    tri.forEach(v => I.push(remap.get(v)));
  });
  const g = new THREE.BufferGeometry();
  [['position', P, 3], ['normal', N, 3], ['uv', U, 2], ['color', C, 3], ['aWind', W, 3]].forEach(([k, a, s]) => g.setAttribute(k, new THREE.Float32BufferAttribute(a, s)));
  g.setIndex(I); g.computeBoundingBox(); g.computeBoundingSphere();
  return g;
}

/* one tree model -> [full, simplified] in the same shape trees.js builds itself: { trunk, foliage, crown } */
function treeLods(gltf, cfg) {
  const ps = parts(gltf, cfg.node), bark = ps.find(p => !/leaves/i.test(p.mat)), leaf = ps.find(p => /leaves/i.test(p.mat));
  if (!bark || !leaf || !bark.image || !leaf.image) throw new Error(cfg.node + ' needs bark + leaves with textures');
  let top = 0; ps.forEach(p => { p.geo.computeBoundingBox(); top = Math.max(top, p.geo.boundingBox.max.y); });
  const H = cfg.height, sc = H / top;
  ps.forEach(p => p.geo.scale(sc, sc, sc));
  const T = raw(bark.geo), F = raw(leaf.geo);
  leaf.geo.computeBoundingBox();
  const bb = leaf.geo.boundingBox, cx = (bb.min.x + bb.max.x) / 2, cy = (bb.min.y + bb.max.y) / 2, cz = (bb.min.z + bb.max.z) / 2;
  const crown = { x: cx, y: cy, z: cz, rx: (bb.max.x - bb.min.x) / 2, ry: (bb.max.y - bb.min.y) / 2, rz: (bb.max.z - bb.min.z) / 2 };
  const bend = y => H * 0.022 * Math.pow(Math.min(1.3, Math.max(0, y / H)), 2);
  const rng = mulberry32(4242), phase = []; const ph = k => phase[k] === undefined ? (phase[k] = rng() * 6.283) : phase[k];
  const trunkShade = (p, v) => ({ n: [T.nor[v * 3], T.nor[v * 3 + 1], T.nor[v * 3 + 2]], c: 1, w: [bend(p[1]), 0, 0] });
  /* leaves are lit as one round crown (not as flat cards), darker low and inside */
  const leafShade = (p, v, k) => {
    const dx = (p[0] - crown.x) / crown.rx, dy = (p[1] - crown.y) / crown.ry, dz = (p[2] - crown.z) / crown.rz, d = Math.hypot(dx, dy, dz) || 1;
    const ny = dy / d * 0.6 + 0.4, l = Math.hypot(dx / d, ny, dz / d) || 1;
    return { n: [dx / d / l, ny / l, dz / d / l], c: 0.62 + 0.38 * Math.min(1, Math.max(0, 0.35 * d + 0.45 * (dy + 0.7))), w: [bend(p[1]), 0.05, ph(k)] };
  };
  const wood = islands(T).sort((a, b) => b.length - a.length), cards = islands(F);
  const keep = []; let tris = 0;
  for (const w of wood) { if (tris && tris + w.length / 3 > 900) continue; keep.push(w); tris += w.length / 3; }
  const perCard = F.idx.length / 3 / cards.length, step = Math.max(2, Math.ceil(cards.length * perCard / 600));
  const thin = cards.filter((_, i) => i % step === 0);
  return {
    height: H, crown,
    barkImage: bark.image, leafImage: leaf.image,
    lods: [
      { trunk: build(T, wood, 1, trunkShade), foliage: build(F, cards, 1, leafShade), crown },
      { trunk: build(T, keep, 1, trunkShade), foliage: build(F, thin, Math.sqrt(step) * 0.92, leafShade), crown }
    ]
  };
}

/* one ground-cover model -> parts with white vertex colour (the source packs' vertex colours are all zero = black) */
function coverModel(gltf, cfg) {
  const ps = parts(gltf, cfg.node);
  let top = 0; ps.forEach(p => { p.geo.computeBoundingBox(); top = Math.max(top, p.geo.boundingBox.max.y); });
  const sc = cfg.height / top;
  return ps.map(p => {
    p.geo.scale(sc, sc, sc);
    const r = raw(p.geo), rock = /rock/i.test(p.mat);
    const geo = build(r, [r.idx], 1, (q, v) => {
      const h = Math.min(1, Math.max(0, q[1] / cfg.height));
      return { n: rock ? [r.nor[v * 3], r.nor[v * 3 + 1], r.nor[v * 3 + 2]] : [0, 1, 0], c: rock ? 1 : 0.7 + 0.3 * h, w: [rock ? 0 : 0.05 * h * h, 0, 0] };
    });
    return { key: cfg.node + '|' + p.mat, mat: p.mat, rock, image: p.image, geo };
  });
}

/* Loads what the manifest lists under "game". Resolves to null when GLB is off or nothing loaded. */
export async function loadModels(onProgress = () => {}) {
  if (!GLB_ON) return null;
  try {
    if (!THREE.GLTFLoader) await timed(addScript('vendor/GLTFLoader.js'), 15000, 'GLTFLoader');
    const res = await timed(fetch(BASE + 'manifest.json', { cache: 'no-cache' }), 10000, 'manifest');
    if (!res.ok) throw new Error('manifest HTTP ' + res.status);
    const game = (await res.json()).game, loader = new THREE.GLTFLoader(), cache = new Map();
    const files = Array.from(new Set([game.trees.pack, game.ground.pack]));
    let done = 0;
    await Promise.all(files.map(f => timed(new Promise((ok, no) => loader.load(BASE + f, ok, undefined, no)), 30000, f)
      .then(g => cache.set(f, g), e => fail(f, e)).then(() => onProgress(++done / files.length))));
    const out = { trees: {}, cover: [] };
    const tg = cache.get(game.trees.pack), gg = cache.get(game.ground.pack);
    if (tg) Object.entries(game.trees.species).forEach(([id, cfg]) => {
      try { out.trees[id] = Object.assign(treeLods(tg, cfg), { tint: cfg.leafTint || null }); status.species.push(id); } catch (e) { fail(id, e); }
    });
    if (gg) game.ground.models.forEach(cfg => {
      try { out.cover.push({ cfg, parts: coverModel(gg, cfg) }); status.cover.push(cfg.node); } catch (e) { fail(cfg.node, e); }
    });
    return out;
  } catch (e) { fail('models', e); return null; }
}
