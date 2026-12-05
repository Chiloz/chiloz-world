/* lampfill.js: extra street lamps for the stretches that went black at night. Pure data: fills every road where no lamp is
   near, then adds a few by hand (beach, cabins, the foot of both mountains). The Hollow is left dark on purpose. */
import { ROADS, roadNearestBase } from './layout.js';
import { CABINS, cabinToWorld } from './layout.js';
import { MOUNTAIN, LAKE_F, HALF, inHotel } from './config.js';
import { streamNearest, lakeQ, lakePoint, seaD, seaX } from './parkfield.js';
import { inHollow } from './wilds.js';
import { AVENUES, AVE, CROSSINGS, RING_INNER, TOWER, COURT, PLACED } from './cityplan.js';

export function extraLamps(existing) {
  const out = [], near = (x, z, r) => existing.some(l => Math.hypot(l.x - x, l.z - z) < r) || out.some(l => Math.hypot(l.x - x, l.z - z) < r);
  const add = (x, z, r = 20) => {
    if (Math.abs(x) > HALF - 6 || Math.abs(z) > HALF - 6 || streamNearest(x, z).d < 4 || lakeQ(x, z) < 1.12 || seaD(x, z) > -3 || inHollow(x, z, 8) || near(x, z, r)) return;
    if (roadNearestBase(x, z) < 3.3 || inHotel(x, z, 2) || (Math.abs(x - 19.8) < 11 && z > -342 && z < -290) || Math.hypot(x - 184.2, z + 47) < 12 || Math.hypot(x - 204, z - 321) < 7) return;   // never on tarmac or across a gate
    out.push({ x, z, h: 5.4, k: 'lane' });
  };
  Object.values(ROADS).forEach(P => {
    for (let i = 4; i < P.length - 1; i += 3) {
      const a = P[i], b = P[i + 1], dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1, side = (i / 3) % 2 ? 1 : -1;
      add(a.x - dz / l * 3.6 * side, a.z + dx / l * 3.6 * side, 22);
    }
  });
  /* KOPALA City (cityplan.js): lamps on both pavements of the two avenues (staggered, 24 m apart, never in front of a zebra crossing),
     round the foot of JOKACHI TOWER (not across its door), and either side of the walk between FIN's canopy and the tower */
  AVENUES.forEach((av, k) => { for (let z = RING_INNER.z0 + 14, i = 0; z <= RING_INNER.z1 - 12; z += 12, i++) { if (CROSSINGS.some(c => Math.abs(z - c) < 4.5)) continue; const side = (i + k) % 2 ? 1 : -1; const lx = av.x + side * (AVE.halfW + 1.6); if (PLACED.some(l => lx > l.rect.x0 - 3.8 && lx < l.rect.x1 + 3.8 && z > l.rect.z0 - 3.8 && z < l.rect.z1 + 3.8)) continue; add(lx, z, 10); } });   // never under a lobby canopy
  for (let i = 0; i < 14; i++) { const a = i / 14 * Math.PI * 2; if (Math.sin(a) > 0.8) continue; add(TOWER.x + Math.cos(a) * (TOWER.ground + 6), TOWER.z + Math.sin(a) * (TOWER.ground + 6), 8); }
  add(TOWER.x - 10, COURT.z1 - 3, 6); add(TOWER.x + 10, COURT.z1 - 3, 6); add(TOWER.x - 10, (COURT.z0 + COURT.z1) / 2, 6); add(TOWER.x + 10, (COURT.z0 + COURT.z1) / 2, 6);
  CABINS.forEach(c => { const w = cabinToWorld(c, 3.4, 9.5); add(w.x, w.z, 9); });                          // one by every cabin's steps
  for (let z = -300; z <= -30; z += 27) add(seaX(z) - 24, z, 18);                                            // along Samfya Beach
  for (let x = MOUNTAIN.x - 90; x <= MOUNTAIN.x + 90; x += 30) add(x, MOUNTAIN.z + MOUNTAIN.rz + 6, 14);     // along the foot of the mountain
  for (let i = 0; i < 14; i++) { const w = lakePoint(i / 14 * Math.PI * 2 + 0.2, 1.55); add(w.x, w.z, 13); }          // round the park lake
  for (const dx of [-22, 0, 22]) add(LAKE_F.x + dx, LAKE_F.z + LAKE_F.b + 6, 9);                             // the shore of the mountain lake
  return out;
}
