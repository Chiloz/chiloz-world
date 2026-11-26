// Pack several source .gltf/.glb models into ONE optimized GLB with shared textures.
// Usage: node pack.mjs <srcDir> <outFile.glb> <spacing> Model1 Model2 ...
//   e.g. node pack.mjs ../../incoming/trees_plants/glTF ../../public/assets/models/trees_v2.glb 10 CommonTree_1 Pine_1
// What it does (v1 rules, see GLB_PLAN.md G-02/G-04):
//  - drops normal maps, resizes textures to <=1024, JPEG for opaque, palette PNG for alpha
//  - clamps vertex colours to 0..1 (source packs ship out-of-range values that fail validation)
//  - merges models into one scene, one node per model (node name = model name), spaced along X
//  - dedups identical textures so a pack shares them
// No Draco / meshopt / KTX2 / WebP on purpose: r128 loader support is unverified (G-02).
import { NodeIO, Document } from '@gltf-transform/core';
import { dedup, prune, mergeDocuments } from '@gltf-transform/functions';
import sharp from 'sharp';
import fs from 'fs';
import path from 'path';

const [srcDir, outFile, spacingArg, ...models] = process.argv.slice(2);
if (!srcDir || !outFile || !models.length) { console.error('usage: node pack.mjs <srcDir> <out.glb> <spacing> Model1 Model2 ...'); process.exit(2); }
const spacing = Number(spacingArg) || 10;
const MAX_TEX = 1024;
const io = new NodeIO();

async function shrinkTextures(doc, log) {
  const root = doc.getRoot();
  for (const mat of root.listMaterials()) if (mat.getNormalTexture()) mat.setNormalTexture(null);
  for (const tex of root.listTextures()) {
    const buf = Buffer.from(tex.getImage());
    const meta = await sharp(buf).metadata();
    const stats = meta.hasAlpha ? await sharp(buf).stats() : null;
    const alpha = !!(stats && stats.channels[3] && stats.channels[3].min < 250);
    const size = Math.min(meta.width, MAX_TEX);
    const h = Math.round(meta.height * size / meta.width);
    let out, mime;
    if (alpha) { out = await sharp(buf).resize(size, h).png({ palette: true, quality: 85, compressionLevel: 9 }).toBuffer(); mime = 'image/png'; }
    else { out = await sharp(buf).removeAlpha().resize(size, h).jpeg({ quality: 82, mozjpeg: true }).toBuffer(); mime = 'image/jpeg'; }
    tex.setImage(new Uint8Array(out)).setMimeType(mime);
    log.push(`${tex.getName() || 'tex'}: ${meta.width}px ${(buf.length / 1024) | 0}KB -> ${size}px ${(out.length / 1024) | 0}KB ${mime.split('/')[1]}${alpha ? ' (alpha)' : ''}`);
    if (!alpha) for (const mat of root.listMaterials()) if (mat.getBaseColorTexture() === tex) mat.setAlphaMode('OPAQUE');
  }
}
const triCount = (node) => { let t = 0; node.traverse(n => { const m = n.getMesh(); if (m) for (const p of m.listPrimitives()) { const i = p.getIndices(); t += i ? i.getCount() / 3 : p.getAttribute('POSITION').getCount() / 3; } }); return Math.round(t); };

const out = new Document();
out.createBuffer();
const scene = out.createScene(path.basename(outFile, '.glb'));
const log = [];
for (const m of models) {
  const file = [m + '.gltf', m + '.glb'].map(f => path.join(srcDir, f)).find(fs.existsSync);
  if (!file) { console.error('missing model', m); process.exit(1); }
  const d = await io.read(file);
  await shrinkTextures(d, log);
  mergeDocuments(out, d);
}
let x = 0; const nodes = [];
for (const s of out.getRoot().listScenes().filter(s => s !== scene)) {
  for (const child of s.listChildren()) { s.removeChild(child); child.setTranslation([x, 0, 0]); scene.addChild(child); nodes.push({ node: child.getName(), tris: triCount(child), packX: x }); x += spacing; }
  s.dispose();
}
for (const mesh of out.getRoot().listMeshes()) for (const p of mesh.listPrimitives()) {
  const c = p.getAttribute('COLOR_0'); if (!c) continue;
  const a = c.getArray(); for (let i = 0; i < a.length; i++) a[i] = Math.min(1, Math.max(0, a[i])); c.setArray(a);
}
await out.transform(dedup(), prune());
const bufs = out.getRoot().listBuffers();
for (const a of out.getRoot().listAccessors()) a.setBuffer(bufs[0]);
bufs.slice(1).forEach(b => b.dispose());
fs.mkdirSync(path.dirname(outFile), { recursive: true });
await io.write(outFile, out);
const bytes = fs.statSync(outFile).size;
console.log(JSON.stringify({ file: outFile, bytes, textures: out.getRoot().listTextures().length, nodes }, null, 1));
console.error(log.join('\n'));
