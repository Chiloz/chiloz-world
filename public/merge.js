/* ==========================================================================
   merge.js — tiny geometry-merging helpers (r128 has no BufferGeometryUtils in the minified build).

     mergeGeometries(geos)          one non-indexed BufferGeometry from many (position, normal, uv, color)
     mergeStaticMeshes(root, opts)  bakes every plain Mesh under `root` into ONE mesh per material, so the park's
                                    hundreds of planks / rails / posts cost a handful of draw calls instead of ~1500.
                                    Skips instanced meshes, multi-material meshes, anything with userData.keep, and
                                    anything inside a group flagged userData.dynamic (boats, flames).
   ========================================================================== */
/* global THREE */

function prep(g, needColor) {
  g = g.index ? g.toNonIndexed() : g.clone();
  if (!g.attributes.normal) g.computeVertexNormals();
  const n = g.attributes.position.count;
  if (!g.attributes.uv) g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(n * 2), 2));
  if (needColor && !g.attributes.color) { const c = new Float32Array(n * 3).fill(1); g.setAttribute('color', new THREE.BufferAttribute(c, 3)); }
  return g;
}

export function mergeGeometries(geos, useColor = false) {
  const list = geos.map(g => prep(g, useColor));
  let total = 0; list.forEach(g => { total += g.attributes.position.count; });
  const pos = new Float32Array(total * 3), nor = new Float32Array(total * 3), uv = new Float32Array(total * 2), col = useColor ? new Float32Array(total * 3) : null;
  let o = 0;
  list.forEach(g => {
    const n = g.attributes.position.count;
    pos.set(g.attributes.position.array, o * 3); nor.set(g.attributes.normal.array, o * 3); uv.set(g.attributes.uv.array, o * 2);
    if (col) col.set(g.attributes.color.array, o * 3);
    o += n;
  });
  const out = new THREE.BufferGeometry();
  out.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  out.setAttribute('normal', new THREE.BufferAttribute(nor, 3));
  out.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  if (col) out.setAttribute('color', new THREE.BufferAttribute(col, 3));
  out.computeBoundingSphere(); out.computeBoundingBox();
  return out;
}

export function mergeStaticMeshes(root, { castShadow = true, receiveShadow = true } = {}) {
  root.updateMatrixWorld(true);
  const buckets = new Map(), dead = [];
  root.traverse(o => {
    if (!o.isMesh || o.isInstancedMesh || Array.isArray(o.material) || o.userData.keep || !o.geometry || !o.geometry.attributes.position) return;
    for (let p = o; p && p !== root.parent; p = p.parent) if (p.userData && p.userData.dynamic) return;
    const mat = o.material, useColor = !!mat.vertexColors;
    let b = buckets.get(mat); if (!b) buckets.set(mat, b = { geos: [], useColor, rs: o.receiveShadow });
    const g = prep(o.geometry, useColor); g.applyMatrix4(o.matrixWorld);
    b.geos.push(g); b.rs = b.rs || o.receiveShadow; dead.push(o);
  });
  dead.forEach(o => o.parent && o.parent.remove(o));
  const meshes = [];
  buckets.forEach((b, mat) => {
    const m = new THREE.Mesh(mergeGeometries(b.geos, b.useColor), mat);
    m.castShadow = castShadow; m.receiveShadow = receiveShadow || b.rs; m.matrixAutoUpdate = false; m.userData.merged = true;
    root.add(m); meshes.push(m);
  });
  return meshes;
}
