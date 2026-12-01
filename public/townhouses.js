/* townhouses.js: loads the residential kit (assets/models/houses_v1.glb, built by tools/glb/packhouses.mjs) and hands townbuild.js its modules
   as plain arrays: mods[name] = { wall, roof, fix } each { P, N, U, I }, plus the shared atlas and glow textures.
   Lazy: it is fetched after the world is playable. If it fails, the code-built houses simply stay. ?houses=0 skips it. */
/* global THREE */
const URL = 'assets/models/houses_v1.glb';
const script = src => new Promise((res, rej) => { const s = document.createElement('script'); s.src = src; s.onload = res; s.onerror = () => rej(new Error(src)); document.head.appendChild(s); });

export async function loadHouseKit() {
  if (new URLSearchParams(location.search).get('houses') === '0') throw new Error('houses=0');
  if (!THREE.GLTFLoader) await script('vendor/GLTFLoader.js');
  const gltf = await new Promise((res, rej) => { const t = setTimeout(() => rej(new Error('timeout')), 30000); new THREE.GLTFLoader().load(URL, g => { clearTimeout(t); res(g); }, undefined, e => { clearTimeout(t); rej(e); }); });
  const mods = {}; let map = null, emissiveMap = null;
  gltf.scene.traverse(o => {
    if (!o.isMesh) return;
    let top = o; while (top.parent && top.parent !== gltf.scene) top = top.parent;
    const part = o.material.name === 'M_HWALL' ? 'wall' : o.material.name === 'M_HROOF' ? 'roof' : 'fix';
    if (o.material.map) map = o.material.map; if (o.material.emissiveMap) emissiveMap = o.material.emissiveMap;
    const g = o.geometry, m = mods[top.name] || (mods[top.name] = {});
    const flat = (a, n) => { const out = new Float32Array(a.count * n); for (let i = 0; i < a.count; i++) { out[i * n] = a.getX(i); out[i * n + 1] = a.getY(i); if (n > 2) out[i * n + 2] = a.getZ(i); } return out; };   // getX etc. because the attributes may be interleaved
    m[part] = { P: flat(g.attributes.position, 3), N: flat(g.attributes.normal, 3), U: flat(g.attributes.uv, 2), I: g.index.array };
  });
  if (!map || !emissiveMap || !mods.BODY_40_0) throw new Error('houses_v1.glb is missing parts');
  return { mods, map, emissiveMap };
}
