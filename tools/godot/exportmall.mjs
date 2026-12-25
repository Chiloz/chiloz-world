#!/usr/bin/env node
/* ==========================================================================
   tools/godot/exportmall.mjs — the INSIDE of Riverdale Mall for the Godot app (2026-12-26).

   exportworld.mjs skips whatever is hidden when it looks, and the web mall hides its shop floors while you are away. So the app
   had an empty hall with 29 invisible shops. This writes what was missing:
     godot/world/mall/level0.glb, level1.glb, level2.glb   the three floors: shop fronts, fittings, signs, food court, cinema, kiosks
     godot/world/mall/plan.json                            shops, sliding doors, solid boxes, escalator lanes (all in world metres)
   Moving things (door leaves, escalator steps, the cinema picture) are left out: scripts/world/mall.gd makes them move.

     THREE_PATH=/folder/node_modules/ node tools/godot/exportmall.mjs      (a folder with three@0.128.0)
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '..', '..');
const ROOT = path.join(REPO, 'public');
const OUT = path.join(REPO, 'godot', 'world', 'mall');
fs.mkdirSync(OUT, { recursive: true });

function req(name) {
  for (const base of [path.join(HERE, '..'), process.env.PLAYWRIGHT_PATH || '', process.env.THREE_PATH || '', '/opt/npm-tools/node_modules/']) {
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

const report = await page.evaluate(async () => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  try { window.meadow.setQuality(2); } catch (_) {}
  window.meadow.mall(); await sleep(3000);
  const scene = window.meadow.debug.scene, mall = scene.children.find(c => c.name === 'mall');
  mall.updateMatrixWorld(true);
  const D = await import('/malldata.js'), L = await import('/layout.js');
  const isDoor = o => o.isGroup && o.children.length === 2 && o.children.every(c => c.isMesh);
  const exp = new THREE.GLTFExporter(), out = {};
  const toB64 = buf => { let s = ''; const b = new Uint8Array(buf); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000)); return btoa(s); };
  for (let lv = 0; lv < 3; lv++) {
    const src = mall.children.find(c => c.name === 'level' + lv), scn = new THREE.Scene(); let n = 0, tris = 0, doors = 0;
    const mats = new Map();
    const matOf = m => { if (!mats.has(m)) { const c = m.clone(); c.onBeforeCompile = () => {}; c.name = (m.userData.glow ? 'glow' : m.userData.clear ? 'clear' : m.emissiveMap ? 'sign' : 'in') + mats.size; mats.set(m, c); } return mats.get(m); };
    const visit = o => {
      if (isDoor(o)) { doors++; return; }
      if (o.isMesh) {
        const m = Array.isArray(o.material) ? o.material[0] : o.material;
        const plain = !m.map && !m.emissiveMap && !m.transparent && !m.userData.glow;
        if (plain) { bag(m, o); return; }
        const c = new THREE.Mesh(o.geometry, matOf(m)); o.matrixWorld.decompose(c.position, c.quaternion, c.scale); c.name = matOf(m).name + '_' + n++;
        const g = o.geometry; tris += (g.index ? g.index.count : g.attributes.position.count) / 3; scn.add(c);
      }
      o.children.forEach(visit);
    };
    /* every plain colour goes into ONE mesh with vertex colours (two: matt and metal): ~100 draw calls a floor become 2 */
    const bags = {};
    const bag = (m, o) => {
      const B = bags[m.metalness > 0.5 ? 'metal' : 'matt'] ||= { pos: [], nor: [], col: [], idx: [] }, g = o.geometry, P = g.attributes.position, N = g.attributes.normal, base = B.pos.length / 3;
      const v = new THREE.Vector3(), nm = new THREE.Matrix3().getNormalMatrix(o.matrixWorld);
      for (let i = 0; i < P.count; i++) { v.fromBufferAttribute(P, i).applyMatrix4(o.matrixWorld); B.pos.push(v.x, v.y, v.z); v.fromBufferAttribute(N, i).applyMatrix3(nm).normalize(); B.nor.push(v.x, v.y, v.z); B.col.push(Math.min(255, m.color.r * 255), Math.min(255, m.color.g * 255), Math.min(255, m.color.b * 255), 255); }
      if (g.index) for (let i = 0; i < g.index.count; i++) B.idx.push(base + g.index.getX(i)); else for (let i = 0; i < P.count; i++) B.idx.push(base + i);
      tris += (g.index ? g.index.count : P.count) / 3;
    };
    src.children.forEach(visit);
    for (const [k, B] of Object.entries(bags)) {
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(B.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(B.nor, 3));
      g.setAttribute('color', new THREE.BufferAttribute(new Uint8Array(B.col), 4, true)); g.setIndex(B.idx);
      const m = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: k === 'metal' ? 0.3 : 0.65, metalness: k === 'metal' ? 0.8 : 0 }); m.name = k; const c = new THREE.Mesh(g, m); c.name = k; scn.add(c);
    }
    const glb = await new Promise(res => exp.parse(scn, res, { binary: true, maxTextureSize: 512, onlyVisible: false }));
    await window.__save('level' + lv + '.glb', toB64(glb));
    out['level' + lv] = { meshes: n, tris: Math.round(tris), doors, mats: mats.size };
  }
  const api = window.meadow.debug.mall || window.__mall;
  out.api = !!api;
  const r = v => Math.round(v * 1000) / 1000;
  const plan = { y: r(L.MALL_Y), x: L.MALL.x, z: L.MALL.z, floors: D.Y, stores: D.STORES, esc: { lanes: null } };
  if (api) {
    plan.doors = api.doors.map(d => ({ axis: d.axis, c: r(d.c), a: r(d.a), w: d.w, y: r(d.y), lv: d.lv, off: r(d.off) }));
    plan.cols = api.cols.map(c => [r(c.x0), r(c.x1), r(c.z0), r(c.z1), r(Math.max(-50, c.y0)), r(Math.min(60, c.y1))]);
    plan.esc.lanes = api.esc.lanes.map(l => ({ x: l.x, up: l.up, zLow: r(l.zLow), zHigh: r(l.zHigh), yLow: l.yLow, yHigh: l.yHigh }));
  }
  await window.__save('plan.json', btoa(unescape(encodeURIComponent(JSON.stringify(plan)))));
  return out;
});
console.log(JSON.stringify(report, null, 1));
await browser.close(); srv.close();
