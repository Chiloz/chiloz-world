/* City block from the Downtown City MegaKit: three buildings + bollards and planters, merged into one mesh per
   material, base-colour textures only at 512 px, simplified.  node packcity.mjs */
import { NodeIO, Document, getBounds } from '@gltf-transform/core';
import { weld, simplify, prune } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
import fs from 'fs';
const SRC = '../../incoming/buildings_props/Downtown_City_MegaKit_Standard_/glTF/', OUT = '../../public/assets/models/city/';
const io = new NodeIO(), mats = new Map(), solids = [];

async function add(name, x, z, collide) {
  const doc = await io.read(SRC + name + '.gltf'), b = getBounds(doc.getRoot().listScenes()[0]);
  const dx = x - (b.min[0] + b.max[0]) / 2, dz = z - b.max[2];                 // x = centre, z = front face
  for (const node of doc.getRoot().listNodes()) {
    if (!node.getMesh()) continue;
    const m = node.getWorldMatrix();
    for (const p of node.getMesh().listPrimitives()) {
      const mat = p.getMaterial(), key = mat.getName();
      if (!mats.has(key)) mats.set(key, { P: [], N: [], U: [], I: [], tex: mat.getBaseColorTexture() && mat.getBaseColorTexture().getImage(), factor: mat.getBaseColorFactor(), alpha: mat.getAlphaMode() });
      const g = mats.get(key), pos = p.getAttribute('POSITION'), nor = p.getAttribute('NORMAL'), uv = p.getAttribute('TEXCOORD_0'), base = g.P.length / 3, e = [];
      for (let i = 0; i < pos.getCount(); i++) {
        const [a, c, d] = pos.getElement(i, e);
        g.P.push(m[0] * a + m[4] * c + m[8] * d + m[12] + dx, m[1] * a + m[5] * c + m[9] * d + m[13], m[2] * a + m[6] * c + m[10] * d + m[14] + dz);
        const [u, v, w] = nor.getElement(i, e), nx = m[0] * u + m[4] * v + m[8] * w, ny = m[1] * u + m[5] * v + m[9] * w, nz = m[2] * u + m[6] * v + m[10] * w, l = Math.hypot(nx, ny, nz) || 1;
        g.N.push(nx / l, ny / l, nz / l);
        g.U.push(...(uv ? uv.getElement(i, []) : [0, 0]));
      }
      const ix = p.getIndices(); for (let i = 0; i < (ix ? ix.getCount() : pos.getCount()); i++) g.I.push(base + (ix ? ix.getScalar(i) : i));
    }
  }
  if (collide) solids.push({ name, x0: b.min[0] + dx, x1: b.max[0] + dx, z0: b.min[2] + dz, z1: dz + b.max[2], h: b.max[1] });
}

/* the three city-pack buildings, one per street row (x = centre, z = front face, facing +Z towards town); lots match citytowers.js */
const LOTS = [['Building_Large_2', -49, 1], ['Building_Medium_2_001', 0, -29], ['Building_Small_1', 48, 26]];
for (const [name, x, z] of LOTS) await add(name, x, z, true);
for (let x = -58; x <= 58; x += 4.5) if (Math.abs(x) > 9) await add('Prop_Bollard', x, 37, false);
for (const x of [-60, 60]) await add('Prop_Planter_Single', x, 12.5, false);
for (const [, x, z] of LOTS) await add('Sidewalk_Planter', x, z + 2.4, false);
for (const x of [-20, 17]) await add('Prop_ManholeCover', x, 33, false);

const doc = new Document(), buf = doc.createBuffer(), scene = doc.createScene(), mesh = doc.createMesh('city');
const acc = (a, t, T) => doc.createAccessor().setArray(new T(a)).setType(t).setBuffer(buf);
for (const [name, g] of mats) {
  const mat = doc.createMaterial(name).setBaseColorFactor(g.factor).setAlphaMode(g.alpha).setMetallicFactor(0).setRoughnessFactor(1);
  if (g.tex) {
    const img = sharp(g.tex).resize(512, 512, { fit: 'inside', withoutEnlargement: true }), meta = await sharp(g.tex).stats();
    const clear = !meta.isOpaque;
    mat.setBaseColorTexture(doc.createTexture(name).setImage(clear ? await img.png({ palette: true }).toBuffer() : await img.jpeg({ quality: 78 }).toBuffer()).setMimeType(clear ? 'image/png' : 'image/jpeg'));
  }
  mesh.addPrimitive(doc.createPrimitive().setMaterial(mat).setIndices(acc(g.I, 'SCALAR', Uint32Array))
    .setAttribute('POSITION', acc(g.P, 'VEC3', Float32Array)).setAttribute('NORMAL', acc(g.N, 'VEC3', Float32Array)).setAttribute('TEXCOORD_0', acc(g.U, 'VEC2', Float32Array)));
}
scene.addChild(doc.createNode('city').setMesh(mesh));
const count = () => mesh.listPrimitives().reduce((s, p) => s + p.getIndices().getCount() / 3, 0), before = count();
await MeshoptSimplifier.ready;
await doc.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio: 0.4, error: 0.004 }), prune());
fs.mkdirSync(OUT, { recursive: true });
await io.write(OUT + 'city_v2.glb', doc);
fs.writeFileSync(OUT + 'city.json', JSON.stringify({ solids }, null, 1));
console.log('city_v2.glb', Math.round(fs.statSync(OUT + 'city_v2.glb').size / 1024), 'KB  tris', before, '->', count(), ' draw calls', mesh.listPrimitives().length);
solids.forEach(s => console.log(s.name, s.x0.toFixed(1), s.x1.toFixed(1), s.z0.toFixed(1), s.z1.toFixed(1)));
