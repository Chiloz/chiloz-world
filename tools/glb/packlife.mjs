/* Packs animals + the statue for the game.  node packlife.mjs
   Animals: keeps 4 clips, merges the flat-colour materials into one mesh with vertex colours, recolours.
   Statue: welds, simplifies (212k -> ~15k triangles) and merges by material. */
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, simplify, prune, dedup, resample, join, flatten } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import fs from 'fs';
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS), SRC = '../../incoming/', OUT = '../../public/assets/models/';
const CLIPS = ['idle', 'walk', 'eating', 'gallop'];
const lin = h => [1, 3, 5].map(i => Math.pow(parseInt(h.slice(i, i + 2), 16) / 255, 2.2));

async function animal(file, out, recolour = {}) {
  const doc = await io.read(SRC + 'animals/quaternius_ultimate_animated_animals_2021/glb/' + file), root = doc.getRoot(), buf = root.listBuffers()[0];
  root.listAnimations().forEach(a => { if (!CLIPS.includes(a.getName().split('|').pop().toLowerCase())) { a.listChannels().forEach(c => c.dispose()); a.listSamplers().forEach(s => s.dispose()); a.dispose(); } else a.setName(a.getName().split('|').pop().toLowerCase()); });
  const mat = doc.createMaterial('animal').setRoughnessFactor(1).setMetallicFactor(0);
  for (const mesh of root.listMeshes()) {
    const prims = mesh.listPrimitives(), data = { POSITION: [], NORMAL: [], JOINTS_0: [], WEIGHTS_0: [], COLOR_0: [] }, idx = [];
    let base = 0;
    for (const p of prims) {
      const m = p.getMaterial(), c = recolour[m.getName()] ? lin(recolour[m.getName()]) : m.getBaseColorFactor().slice(0, 3);
      const n = p.getAttribute('POSITION').getCount();
      for (const k of ['POSITION', 'NORMAL', 'JOINTS_0', 'WEIGHTS_0']) { const a = p.getAttribute(k), e = []; for (let i = 0; i < n; i++) { a.getElement(i, e); data[k].push(...e); } }
      for (let i = 0; i < n; i++) data.COLOR_0.push(...c);
      const ix = p.getIndices(); for (let i = 0; i < (ix ? ix.getCount() : n); i++) idx.push(base + (ix ? ix.getScalar(i) : i));
      base += n;
    }
    const acc = (arr, type, T) => doc.createAccessor().setArray(new T(arr)).setType(type).setBuffer(buf);
    const q = doc.createPrimitive().setMaterial(mat).setIndices(acc(idx, 'SCALAR', Uint16Array))
      .setAttribute('POSITION', acc(data.POSITION, 'VEC3', Float32Array)).setAttribute('NORMAL', acc(data.NORMAL, 'VEC3', Float32Array))
      .setAttribute('JOINTS_0', acc(data.JOINTS_0, 'VEC4', Uint8Array)).setAttribute('WEIGHTS_0', acc(data.WEIGHTS_0, 'VEC4', Float32Array))
      .setAttribute('COLOR_0', acc(data.COLOR_0, 'VEC3', Float32Array));
    prims.forEach(p => p.dispose()); mesh.addPrimitive(q);
  }
  await doc.transform(resample(), prune(), dedup());
  await io.write(OUT + out, doc);
  console.log(out, Math.round(fs.statSync(OUT + out).size / 1024), 'KB', root.listAnimations().map(a => a.getName()).join());
}

fs.mkdirSync(OUT + 'life', { recursive: true });
await animal('Cow.glb', 'life/cow.glb', { Main: '#7a4a28', Main_Light: '#e8ddcc', Main_Dark: '#4a2c18' });
await animal('Bull.glb', 'life/bull.glb', { Main: '#3a2416', Main_Light: '#d8cbb6', Main_Dark: '#1e130c' });
await animal('Donkey.glb', 'life/donkey.glb');
await animal('ShibaInu.glb', 'life/dog.glb', { Main: '#b98a52', Main_Light: '#e6d3b0', Main_Dark: '#7a5732' });

await MeshoptSimplifier.ready;
const doc = await io.read(SRC + 'statue/silent_goldy.glb');
await doc.transform(dedup(), flatten(), join(), weld(), simplify({ simplifier: MeshoptSimplifier, ratio: 0.07, error: 0.02 }), prune());
await io.write(OUT + 'life/goldy.glb', doc);
let t = 0, n = 0; for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) { n++; t += p.getIndices().getCount() / 3; }
console.log('goldy', Math.round(fs.statSync(OUT + 'life/goldy.glb').size / 1024), 'KB', t, 'tris', n, 'parts', doc.getRoot().listMaterials().map(m => m.getName() + ':' + m.getBaseColorFactor().slice(0, 3).map(v => v.toFixed(2)).join('/')).join(' '));
