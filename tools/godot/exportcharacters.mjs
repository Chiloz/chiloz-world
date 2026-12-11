#!/usr/bin/env node
/* ==========================================================================
   tools/godot/exportcharacters.mjs — bakes every character of the web game into GLB for the Godot app.

   The 2 main characters (Penguin, Bunny) and the 60 residents of the Cast are built in code by
   characters.js / cast.js. This opens a blank page with three.js, builds each body with bodies.js
   (the same code the web game uses), names the moving parts so Godot can animate them
   (BODY, HEAD, ARM_L, ARM_R, FOOT_L, FOOT_R, EAR_L, EAR_R, EYE_L, EYE_R), drops the see-through fur
   shells (pure overdraw) and writes:
     godot/characters/<id>.glb        one per character (penguin, bunny, penguin-m-01 … bunny-f-15)
     godot/characters/roster.json     id, name, species, sex, height, eye height, rest angles

   Run:  cd tools && npm install && npm install --no-save three@0.128.0 && cd .. && node tools/godot/exportcharacters.mjs
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '..', '..');
const ROOT = path.join(REPO, 'public');
const OUT = path.join(REPO, 'godot', 'characters');
fs.mkdirSync(OUT, { recursive: true });

function req(name) {
  for (const base of [path.join(HERE, '..'), process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) {
    if (!base) continue;
    try { return createRequire(path.join(base, 'x.js')).resolve(name); } catch (_) {}
  }
  return null;
}
const pwPath = req('playwright'), exporterPath = req('three/examples/js/exporters/GLTFExporter.js');
if (!pwPath || !exporterPath) { console.error('Needs playwright and three r128:  cd tools && npm install && npm install --no-save three@0.128.0'); process.exit(2); }
const pwMod = await import(pathToFileURL(pwPath).href); const pw = pwMod.chromium ? pwMod : pwMod.default;

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg' };
const srv = http.createServer((rq, res) => {
  let p = decodeURIComponent(new URL(rq.url, 'http://x').pathname);
  if (p === '/__blank.html') { res.writeHead(200, { 'Content-Type': MIME['.html'] }); return res.end('<!doctype html><html><body><script src="/vendor/three.min.js"></script></body></html>'); }
  const file = path.join(ROOT, path.normalize(p));
  if (!file.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, data) => { if (err) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'Content-Type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream' }); res.end(data); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${srv.address().port}/`;
const launch = { headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] };
let browser; try { browser = await pw.chromium.launch(launch); } catch (_) { browser = await pw.chromium.launch({ ...launch, channel: 'chrome' }); }
const page = await (await browser.newContext()).newPage();
page.on('pageerror', e => console.error('PAGEERROR', String(e).slice(0, 300)));
await page.exposeFunction('__save', (name, b64) => { fs.writeFileSync(path.join(OUT, name), Buffer.from(b64, 'base64')); });
await page.goto(base + '__blank.html');
await page.addScriptTag({ path: exporterPath });

const roster = await page.evaluate(async () => {
  const B = await import('/bodies.js');
  const ids = ['penguin', 'bunny', ...B.castRoster().map(s => s.id)];
  const exp = new THREE.GLTFExporter();
  const toB64 = buf => { let s = ''; const b = new Uint8Array(buf); for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000)); return btoa(s); };
  const r2 = v => Math.round(v * 1000) / 1000;
  const out = [];
  for (const id of ids) {
    const b = B.createBody(id, { detail: 1 }), u = b.parts;
    const nm = (o, n) => { if (o) o.name = n; };
    nm(u.body, 'BODY'); nm(u.head, 'HEAD');
    if (u.arms) { nm(u.arms[0], 'ARM_L'); nm(u.arms[1], 'ARM_R'); }
    if (u.feet) { nm(u.feet[0], 'FOOT_L'); nm(u.feet[1], 'FOOT_R'); }
    if (u.ears) { nm(u.ears[0], 'EAR_L'); nm(u.ears[1], 'EAR_R'); }
    if (u.eyes) { nm(u.eyes[0], 'EYE_L'); nm(u.eyes[1], 'EYE_R'); }
    /* fur shells are transparent copies around every blob: lots of overdraw for a small effect, drop them */
    const drop = [];
    b.group.traverse(o => { if (o.isMesh && o.material && o.material.transparent && o.material.alphaMap) drop.push(o); });
    drop.forEach(o => o.parent.remove(o));
    b.group.traverse(o => { if (o.isMesh && o.material) { const m = o.material; if (m.bumpMap) m.bumpMap = null; } });
    b.group.name = id;
    const glb = await new Promise(res => exp.parse(b.group, res, { binary: true, maxTextureSize: 512 }));
    await window.__save(id + '.glb', toB64(glb));
    const d = B.describe(id), spec = id.includes('-') ? B.castSpec(id) : null;
    out.push({ id, name: d.name, species: d.species, sex: spec ? spec.sex : (id === 'bunny' ? 'f' : 'm'), line: d.line,
      height: r2(b.height), eyeY: r2(b.eyeY), main: !spec,
      armBase: spec ? r2(u.armBase || 0) : 0.08, earBase: spec && u.earBase ? u.earBase.map(r2) : [0.14, -0.14] });
  }
  return out;
});
fs.writeFileSync(path.join(OUT, 'roster.json'), JSON.stringify(roster, null, 1));
console.log(`exported ${roster.length} characters to godot/characters/`);
await browser.close(); srv.close();
