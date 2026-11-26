// Audit GLBs against the budgets in GLB_PLAN.md (G-04). Exit code 1 if any hard limit fails.
// Usage: node glbaudit.mjs [dir=../../public/assets/models]
import { NodeIO } from '@gltf-transform/core';
import validator from 'gltf-validator';
import fs from 'fs';
import path from 'path';

const dir = process.argv[2] || new URL('../../public/assets/models/', import.meta.url).pathname;
const B = { packBytes: 4 * 1024 * 1024, totalBytes: 12 * 1024 * 1024, maxTexture: 1024, maxTextures: 8,
  trisPerNode: { default: 6500, hero: 10000 }, heroSuffix: /(Twisted|Hero)/i };
const io = new NodeIO();
let fail = 0, total = 0;
const bad = (m) => { fail++; console.log('  FAIL', m); };
for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.glb')).sort()) {
  const p = path.join(dir, f); const bytes = fs.statSync(p).size; total += bytes;
  console.log(`${f}  ${(bytes / 1024) | 0} KB`);
  if (bytes > B.packBytes) bad(`pack over ${B.packBytes / 1048576} MB`);
  const v = await validator.validateBytes(new Uint8Array(fs.readFileSync(p)));
  if (v.issues.numErrors) bad(`${v.issues.numErrors} glTF validation errors (first: ${v.issues.messages[0]?.code})`);
  const doc = await io.read(p); const root = doc.getRoot();
  const texs = root.listTextures();
  if (texs.length > B.maxTextures) bad(`${texs.length} textures (max ${B.maxTextures})`);
  for (const t of texs) { const s = t.getSize(); if (s && Math.max(s[0], s[1]) > B.maxTexture) bad(`texture ${t.getName()} is ${s[0]}x${s[1]}`); }
  for (const n of root.listScenes()[0].listChildren()) {
    let tris = 0; n.traverse(c => { const m = c.getMesh(); if (m) for (const pr of m.listPrimitives()) { const i = pr.getIndices(); tris += i ? i.getCount() / 3 : pr.getAttribute('POSITION').getCount() / 3; } });
    const lim = B.heroSuffix.test(n.getName()) ? B.trisPerNode.hero : B.trisPerNode.default;
    console.log(`    ${n.getName().padEnd(22)} ${String(Math.round(tris)).padStart(6)} tris${tris > lim ? '  <-- over ' + lim : ''}`);
    if (tris > lim) bad(`${n.getName()} ${Math.round(tris)} tris > ${lim}`);
  }
}
console.log(`total ${(total / 1048576).toFixed(2)} MB of ${(B.totalBytes / 1048576)} MB initial-load model budget`);
if (total > B.totalBytes) bad('total model bytes over budget');
process.exit(fail ? 1 : 0);
