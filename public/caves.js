/* caves.js — the cave system's front door. Three sealed entrances stand on the mountain today (wilds.js CAVE_SITES).
   Adding a real cave later:
     caves.register('cave-1', { group, floorAt(x, z, feetY) -> number | null, colliders: [{x0,x1,z0,z1}] });
     caves.open('cave-1');   // removes the boulders, cuts the hole in the rock face, switches the interior on
   floorAt() is already asked before the terrain, so a tunnel can run UNDER the mountain surface. Build interiors in the
   site's frame: u = along the face, v = into the mountain (caveToWorld). See CAVES.md. */
/* global THREE */
import { CAVE_SITES, CAVE_DEPTH, caveToWorld, caveLocal } from './wilds.js';

/* shared with the terrain shader: one vec4 per site (face x, ledge y, face z, open 0/1) + inward direction */
export const CAVE_UNIFORMS = {
  uCaveA: { value: CAVE_SITES.map(c => { const f = caveToWorld(c, 0, CAVE_DEPTH); return new THREE.Vector4(f.x, c.y, f.z, 0); }) },
  uCaveD: { value: CAVE_SITES.map(c => new THREE.Vector2(c.ix, c.iz)) }
};
export const MOUTH = { halfW: 1.7, height: 3.0 };
/* discard the rock face inside an open mouth */
export const GLSL_CAVE_PARS = `uniform vec4 uCaveA[${CAVE_SITES.length}]; uniform vec2 uCaveD[${CAVE_SITES.length}];`;
export const GLSL_CAVE_CUT = `
for (int i = 0; i < ${CAVE_SITES.length}; i++) {
  if (uCaveA[i].w < 0.5) continue;
  vec2 d_ = vWPos.xz - uCaveA[i].xz;
  float v_ = dot(d_, uCaveD[i]), u_ = dot(d_, vec2(-uCaveD[i].y, uCaveD[i].x)), h_ = vWPos.y - uCaveA[i].y;
  if (abs(u_) < ${MOUTH.halfW.toFixed(2)} && v_ > -0.6 && v_ < 3.0 && h_ > 0.05 && h_ < ${MOUTH.height.toFixed(2)}) discard;
}`;

export function createCaves({ colliders }) {
  const sites = new Map(CAVE_SITES.map((c, i) => [c.id, { site: c, i, interior: null, plug: null, plugColliders: [], open: false }]));
  const get = id => { const s = sites.get(id); if (!s) throw new Error('unknown cave ' + id); return s; };
  return {
    list: () => Array.from(sites.values(), s => ({ id: s.site.id, x: s.site.x, z: s.site.z, y: s.site.y, open: s.open, hasInterior: !!s.interior })),
    /* mountain.js hands over the boulders and the box that block each mouth */
    seal(id, plug, boxes) { const s = get(id); s.plug = plug; s.plugColliders = boxes; colliders.push(...boxes); },
    register(id, interior) { const s = get(id); s.interior = interior; if (interior.group) interior.group.visible = s.open; },
    open(id) {
      const s = get(id); if (s.open) return;
      s.open = true; CAVE_UNIFORMS.uCaveA.value[s.i].w = 1;
      if (s.plug) s.plug.visible = false;
      s.plugColliders.forEach(b => { const k = colliders.indexOf(b); if (k >= 0) colliders.splice(k, 1); });
      if (s.interior) { if (s.interior.group) s.interior.group.visible = true; if (s.interior.colliders) colliders.push(...s.interior.colliders); }
    },
    floorAt(x, z, feetY) {
      for (const s of sites.values()) {
        if (!s.open || !s.interior || !s.interior.floorAt) continue;
        const f = s.interior.floorAt(x, z, feetY); if (f !== null && f !== undefined) return f;
      }
      return null;
    },
    local: (id, x, z) => caveLocal(get(id).site, x, z)
  };
}
