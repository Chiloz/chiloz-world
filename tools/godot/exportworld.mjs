#!/usr/bin/env node
/* ==========================================================================
   tools/godot/exportworld.mjs — bakes the live web world (Three.js) into GLB chunks for the Godot app.

   Opens the game headless, waits for every lazy GLB (city, towers, houses), then exports each
   area group with THREE.GLTFExporter into godot/world/*.glb. Instanced meshes are expanded
   (geometry shared), LODs keep only their best level, water meshes keep their geometry
   (their shader is rebuilt in Godot) and are tagged WATER_*. Trees are written as
   godot/world/trees.json (species + spot of all 560); Godot grows them from trees_v1.glb with
   MultiMesh. spots.json holds the landing spot of every "go to" shortcut.
   ONLY=world_city (or trees / spots) re-exports just that part.

   Re-run whenever the web map changes so both versions stay the same world:
     cd tools && npm install && npm install --no-save three@0.128.0 && cd .. && node tools/godot/exportworld.mjs
   Then open godot/ in the editor once (or run godot --headless --import) so the new chunks are re-imported.
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '..', '..');
const ROOT = path.join(REPO, 'public');
const OUT = path.join(REPO, 'godot', 'world');
fs.mkdirSync(OUT, { recursive: true });

function req(name) {
  for (const base of [path.join(HERE, '..'), process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) {
    if (!base) continue;
    try { return createRequire(path.join(base, 'x.js')).resolve(name); } catch (_) {}
  }
  return null;
}
const pwPath = req('playwright');
const exporterPath = req('three/examples/js/exporters/GLTFExporter.js');
if (!pwPath || !exporterPath) { console.error('Needs playwright and three r128:  cd tools && npm install && npm install --no-save three@0.128.0'); process.exit(2); }
const pwMod = await import(pathToFileURL(pwPath).href); const pw = pwMod.chromium ? pwMod : pwMod.default;

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp' };
const srv = http.createServer((rq, res) => {
  let p = decodeURIComponent(new URL(rq.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const file = path.join(ROOT, path.normalize(p));
  if (!file.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, data) => { if (err) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'Content-Type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(data); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${srv.address().port}/`;

const launch = { headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio'] };
let browser; try { browser = await pw.chromium.launch(launch); } catch (_) { browser = await pw.chromium.launch({ ...launch, channel: 'chrome' }); }
const context = await browser.newContext({ viewport: { width: 640, height: 360 } });
await context.route(u => !u.href.startsWith(base), r => r.abort());
const page = await context.newPage();
page.on('pageerror', e => console.error('PAGEERROR', String(e).slice(0, 300)));
await page.exposeFunction('__save', (name, b64) => { const buf = Buffer.from(b64, 'base64'); fs.writeFileSync(path.join(OUT, name), buf); console.log(`  wrote ${name}  ${(buf.length / 1048576).toFixed(2)} MB`); });
await page.goto(base + '?debug=1&nosw=1', { waitUntil: 'domcontentloaded' });
await page.waitForFunction(() => window.__meadowReady === true, null, { timeout: 300_000 });
await page.addScriptTag({ path: exporterPath });
console.log('world loaded, exporting…');

const report = await page.evaluate(async (only) => {
  window.__only = only;
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  try { window.meadow.setQuality(2); } catch (_) {}
  if (window.__city) await window.__city.ready;
  /* walk the camera past every district so distance-streamed parts load */
  const spots = ['city', 'town', 'mall', 'park', 'beach', 'mountain', 'hollow', 'villa'];
  for (const s of spots) { try { const f = window.meadow[s]; if (typeof f === 'function') { f(); await sleep(2500); } } catch (_) {} }
  await sleep(4000);
  const scene = window.meadow.debug.scene;
  const byName = n => scene.children.filter(c => c.name === n);

  const CHUNKS = {
    world_terrain: ['terrain', 'roads'],
    world_city: ['city', 'FIN_TOWER', 'JOKACHI_TOWER', 'billboards'],
    world_town: ['town', 'cabins', 'coffeeshop', 'streetlights'],
    world_mall: ['mall'],
    world_park: ['park', 'parkNature', 'parkPlay'],
    world_hotel: ['hotel', 'beach'],
    world_villa: ['villa'],
    world_mountain: ['mountain', 'peaks', 'hollow'],
    world_water: ['water', 'lake', 'stream', 'sea']
  };
  const WATER = new Set(['water', 'lake', 'stream', 'sea']);

  /* a clean, exportable copy of a group: world transforms baked in, instances expanded, LODs reduced, non-mesh stuff dropped */
  function copyOf(src, water) {
    const root = new THREE.Group(); root.name = src.name;
    const m = new THREE.Matrix4(), im = new THREE.Matrix4();
    src.updateMatrixWorld(true);
    let n = 0;
    /* interiors the web hides while you are outside (hotel floors 'int0'.., their labels, the lift car and doors) are baked too */
    const hiddenInterior = o => /^(hotel-)?int\d+$/.test(o.name) || (o.userData && o.userData.k !== undefined) || /^(car|liftCar|liftDoor)/i.test(o.name);
    const visit = (o, forced) => {
      if (!forced && !o.visible && !hiddenInterior(o)) return;
      if (o.isLOD) { if (o.levels.length) visit(o.levels[0].object, true); return; }
      if (o.isPoints || o.isLine || o.isSprite || o.isSkinnedMesh || o.isLight || o.isCamera) return;
      if (o.isMesh && o.geometry && o.geometry.attributes.position) {
        const mats = Array.isArray(o.material) ? o.material : [o.material];
        const shader = mats.some(x => x && x.isShaderMaterial);
        let mat = o.material;
        if (shader && !water) mat = new THREE.MeshStandardMaterial({ color: (mats[0].uniforms && mats[0].uniforms.color && mats[0].uniforms.color.value) || 0x888888, vertexColors: !!o.geometry.attributes.color });
        if (shader && water) mat = new THREE.MeshBasicMaterial({ color: 0x2a6f8f });
        const base = (o.name || src.name || 'mesh').replace(/[^A-Za-z0-9_]/g, '_');
        const nm = (water ? 'WATER_' + src.name + '_' : '') + base;
        if (o.isInstancedMesh) {
          for (let i = 0; i < o.count; i++) {
            o.getMatrixAt(i, im); m.multiplyMatrices(o.matrixWorld, im);
            const c = new THREE.Mesh(o.geometry, mat); c.name = nm + '_' + i; m.decompose(c.position, c.quaternion, c.scale);
            if (o.instanceColor) { const col = new THREE.Color(); o.getColorAt(i, col); c.material = mat.clone(); if (c.material.color) c.material.color.multiply(col); }
            root.add(c); n++;
          }
        } else {
          const c = new THREE.Mesh(o.geometry, mat); c.name = nm; o.matrixWorld.decompose(c.position, c.quaternion, c.scale); root.add(c); n++;
        }
      }
      for (const k of o.children) visit(k, false);
    };
    visit(src, true);
    return { root, n };
  }
  const exp = new THREE.GLTFExporter();
  const toB64 = buf => { let s = ''; const b = new Uint8Array(buf); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000)); return btoa(s); };
  const out = {};
  for (const [file, names] of Object.entries(CHUNKS)) {
    if (window.__only && window.__only !== file) continue;
    const scn = new THREE.Scene(); let count = 0;
    for (const nm of names) for (const g of byName(nm)) { const { root, n } = copyOf(g, WATER.has(nm)); scn.add(root); count += n; }
    const glb = await new Promise(res => exp.parse(scn, res, { binary: true, maxTextureSize: 2048, onlyVisible: false }));
    await window.__save(file + '.glb', toB64(glb));
    out[file] = count;
  }

  /* trees: species + spot for every tree (the browser frees tree geometry after upload, so Godot builds them from trees_v1.glb) */
  if (!window.__only || window.__only === 'trees') {
    const T = window.meadow.debug.trees, list = (T && T.list) || [];
    const hOf = id => { const S = T.species && T.species[id]; return S ? +(S.H || 0).toFixed(2) : 0; };
    const trees = list.map(t => ({ id: t.id, v: t.v, x: +t.x.toFixed(2), y: +t.y.toFixed(2), z: +t.z.toFixed(2), yaw: +t.yaw.toFixed(3), sc: +t.sc.toFixed(3), h: hOf(t.id) }));
    await window.__save('trees.json', btoa(JSON.stringify(trees)));
    out.trees = trees.length;
  }

  /* where things are: use the game's own "go to" shortcuts and read where the player lands (Godot teleport buttons use the same spots) */
  const sp = {}, M = window.meadow, ctl = M.debug.controls;
  for (const k of ['city', 'beach', 'mountain', 'hollow', 'mall', 'town', 'park', 'villa', 'coffee', 'oldHouse']) {
    try { if (typeof M[k] !== 'function') continue; M[k](); await sleep(300); const p = M.player; sp[k] = { x: +p.x.toFixed(2), y: +(p.y || 0).toFixed(2), z: +p.z.toFixed(2), yaw: +(ctl.yaw || 0).toFixed(3) }; } catch (e) { sp[k] = String(e); }
  }
  sp.city = { x: 20, y: 0, z: -128, yaw: 0 };          // KOPALA court, in front of JOKACHI Tower (meadow.city is not a teleport)
  sp.hotel = { x: 174, y: 0, z: -108, yaw: -1.5708 };  // Samfya Grand forecourt
  try { sp.tower = { x: 20, z: -172, y: +(window.__terrainH(20, -172) + 0.04).toFixed(3) }; } catch (_) {}
  await window.__save('spots.json', btoa(JSON.stringify(sp)));
  return out;
}, process.env.ONLY || '');
console.log(JSON.stringify(report, null, 1));
await browser.close(); srv.close();
