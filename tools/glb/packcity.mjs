/* City kit pieces from the Downtown City MegaKit: three buildings + bollards and planters, merged into one mesh per
   material, base-colour textures only at 512 px, simplified.  node packcity.mjs
   2026-12-05: positions and turns come from public/cityplan.js (the reorganised KOPALA layout); output city_v3.glb (a new name, the files are cached immutable). */
import { NodeIO, Document, getBounds } from '@gltf-transform/core';
import { weld, simplify, prune } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
import fs from 'fs';
const SRC = '../../incoming/buildings_props/Downtown_City_MegaKit_Standard_/glTF/', OUT = '../../public/assets/models/city/';
const io = new NodeIO(), mats = new Map(), solids = [];

import * as CP from '../../public/cityplan.js';
/* Placement: every item is put at (tx, tz) relative to CITY (cityplan.js CITY_C) with its bounds centre as the pivot, turned th about Y (front +Z -> (sin th, cos th)),
   exactly like citytowers.js `at()`. Kit buildings are not edited, only moved and turned. */
async function add(name, wx, wz, th, collide) {
  const doc = await io.read(SRC + name + '.gltf'), b = getBounds(doc.getRoot().listScenes()[0]);
  const cx = (b.min[0] + b.max[0]) / 2, cz = (b.min[2] + b.max[2]) / 2, tx = wx - CP.CITY_C.x, tz = wz - CP.CITY_C.z, c = Math.cos(th), s = Math.sin(th);
  const mapP = (x, z) => [(x - cx) * c + (z - cz) * s + tx, -(x - cx) * s + (z - cz) * c + tz];
  for (const node of doc.getRoot().listNodes()) {
    if (!node.getMesh()) continue;
    const m = node.getWorldMatrix();
    for (const p of node.getMesh().listPrimitives()) {
      const mat = p.getMaterial(), key = mat.getName();
      if (!mats.has(key)) mats.set(key, { P: [], N: [], U: [], I: [], tex: mat.getBaseColorTexture() && mat.getBaseColorTexture().getImage(), factor: mat.getBaseColorFactor(), alpha: mat.getAlphaMode() });
      const g = mats.get(key), pos = p.getAttribute('POSITION'), nor = p.getAttribute('NORMAL'), uv = p.getAttribute('TEXCOORD_0'), base = g.P.length / 3, e = [];
      for (let i = 0; i < pos.getCount(); i++) {
        const [a, q, d] = pos.getElement(i, e);
        const X = m[0] * a + m[4] * q + m[8] * d + m[12], Y = m[1] * a + m[5] * q + m[9] * d + m[13], Z = m[2] * a + m[6] * q + m[10] * d + m[14];
        const [px, pz] = mapP(X, Z); g.P.push(px, Y, pz);
        const [u, v, w] = nor.getElement(i, e), nx = m[0] * u + m[4] * v + m[8] * w, ny = m[1] * u + m[5] * v + m[9] * w, nz = m[2] * u + m[6] * v + m[10] * w, l = Math.hypot(nx, ny, nz) || 1;
        g.N.push((nx * c + nz * s) / l, ny / l, (-nx * s + nz * c) / l);
        g.U.push(...(uv ? uv.getElement(i, []) : [0, 0]));
      }
      const ix = p.getIndices(); for (let i = 0; i < (ix ? ix.getCount() : pos.getCount()); i++) g.I.push(base + (ix ? ix.getScalar(i) : i));
    }
  }
  if (collide) {
    const q = Math.abs(s) > 0.5, hx = (q ? b.max[2] - b.min[2] : b.max[0] - b.min[0]) / 2, hz = (q ? b.max[0] - b.min[0] : b.max[2] - b.min[2]) / 2;
    solids.push({ name, x0: tx - hx, x1: tx + hx, z0: tz - hz, z1: tz + hz, h: b.max[1] });
  }
}

/* the three kit buildings stand on their lots from cityplan.js */
for (const l of CP.PLACED.filter(l => l.kind.indexOf('Building_') === 0)) await add(l.kind, l.x, l.z, l.th, true);
/* a planter in front of each, on the pavement */
for (const l of CP.PLACED.filter(l => l.kind.indexOf('Building_') === 0)) {
  const d = CP.SIZE[l.kind].d / 2 + 2.4; await add('Sidewalk_Planter', l.x + d * Math.sin(l.th), l.z + d * Math.cos(l.th), l.th, false);
}
/* bollards along the kerbs of both avenues (not across the zebra crossings or the minibus rank), planters at the main crossing */
for (const av of CP.AVENUES) for (const side of [-1, 1]) {
  const kx = av.x + side * (CP.AVE.halfW + 0.6);
  for (let z = CP.RING_INNER.z0 + 9; z <= CP.RING_INNER.z1 - 9; z += 9) {
    if (CP.CROSSINGS.some(c => Math.abs(z - c) < 5.5)) continue;
    if (av.id === 'B' && side === -1 && Math.abs(z - CP.BUS_BAY.z) < 17) continue;
    await add('Prop_Bollard', kx, z, 0, false);
  }
}
for (const av of CP.AVENUES) for (const side of [-1, 1]) for (const dz of [-3.6, 3.6]) await add('Prop_Planter_Single', av.x + side * (CP.AVE.halfW + 1.5), CP.CROSSINGS[0] + dz, side > 0 ? Math.PI / 2 : -Math.PI / 2, false);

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
await io.write(OUT + 'city_v3.glb', doc);
fs.writeFileSync(OUT + 'city.json', JSON.stringify({ solids }, null, 1));
console.log('city_v3.glb', Math.round(fs.statSync(OUT + 'city_v3.glb').size / 1024), 'KB  tris', before, '->', count(), ' draw calls', mesh.listPrimitives().length);
solids.forEach(s => console.log(s.name, s.x0.toFixed(1), s.x1.toFixed(1), s.z0.toFixed(1), s.z1.toFixed(1)));
