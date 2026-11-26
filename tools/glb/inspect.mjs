// Per-model report: triangles, leaf-card islands, size and vertex-colour range.  node inspect.mjs <file.glb> [texDir]
import { NodeIO } from '@gltf-transform/core';
import fs from 'fs';
const doc = await new NodeIO().read(process.argv[2]);
for (const n of doc.getRoot().listNodes()) {
  if (!n.getMesh()) continue;
  const out = [];
  for (const p of n.getMesh().listPrimitives()) {
    const pos = p.getAttribute('POSITION'), idx = p.getIndices(), col = p.getAttribute('COLOR_0');
    const N = pos.getCount(), par = Array.from({ length: N }, (_, i) => i), f = i => { while (par[i] !== i) i = par[i] = par[par[i]]; return i; };
    const I = idx ? idx.getArray() : par.slice();
    for (let i = 0; i < I.length; i += 3) { par[f(I[i + 1])] = f(I[i]); par[f(I[i + 2])] = f(I[i]); }
    const isl = new Set(); for (let i = 0; i < I.length; i++) isl.add(f(I[i]));
    const mn = pos.getMin([]), mx = pos.getMax([]), c = [];
    if (col) { const lo = [9, 9, 9, 9], hi = [0, 0, 0, 0], e = []; for (let i = 0; i < col.getCount(); i++) { col.getElement(i, e); e.forEach((v, k) => { lo[k] = Math.min(lo[k], v); hi[k] = Math.max(hi[k], v); }); } c.push(lo.map(v => +v.toFixed(2)), hi.map(v => +v.toFixed(2))); }
    out.push({ mat: p.getMaterial().getName(), tris: I.length / 3, islands: isl.size, min: mn.map(v => +v.toFixed(1)), max: mx.map(v => +v.toFixed(1)), color: JSON.stringify(c) });
  }
  console.log(n.getName(), 'T', n.getTranslation().map(v => +v.toFixed(1)).join(), 'R', n.getRotation().map(v => +v.toFixed(2)).join(), 'S', n.getScale().join(), '\n ', out.map(o => JSON.stringify(o)).join('\n  '));
}
if (process.argv[3]) for (const [i, t] of doc.getRoot().listTextures().entries()) fs.writeFileSync(`${process.argv[3]}/${process.argv[2].split('/').pop()}_${i}.${t.getMimeType() === 'image/png' ? 'png' : 'jpg'}`, t.getImage());
