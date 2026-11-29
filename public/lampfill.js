/* lampfill.js: extra street lamps for the stretches that went black at night. Pure data: fills every road where no lamp is
   near, then adds a few by hand (beach, cabins, the foot of both mountains). The Hollow is left dark on purpose. */
import { ROADS } from './layout.js';
import { CABINS, cabinToWorld } from './layout.js';
import { PEAKS, HALF } from './config.js';
import { streamNearest, lakeQ, lakePoint, seaD, seaX } from './parkfield.js';
import { inHollow } from './wilds.js';

export function extraLamps(existing) {
  const out = [], near = (x, z, r) => existing.some(l => Math.hypot(l.x - x, l.z - z) < r) || out.some(l => Math.hypot(l.x - x, l.z - z) < r);
  const add = (x, z, r = 20) => {
    if (Math.abs(x) > HALF - 6 || Math.abs(z) > HALF - 6 || streamNearest(x, z).d < 4 || lakeQ(x, z) < 1.12 || seaD(x, z) > -3 || inHollow(x, z, 8) || near(x, z, r)) return;
    out.push({ x, z, h: 5.4, k: 'lane' });
  };
  Object.values(ROADS).forEach(P => {
    for (let i = 4; i < P.length - 1; i += 3) {
      const a = P[i], b = P[i + 1], dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1, side = (i / 3) % 2 ? 1 : -1;
      add(a.x - dz / l * 3.6 * side, a.z + dx / l * 3.6 * side, 22);
    }
  });
  CABINS.forEach(c => { const w = cabinToWorld(c, 3.4, 9.5); add(w.x, w.z, 9); });                          // one by every cabin's steps
  for (let z = -300; z <= -30; z += 27) add(seaX(z) - 24, z, 18);                                            // along Samfya Beach
  for (let x = PEAKS.x - 54; x <= PEAKS.x + 54; x += 27) add(x, PEAKS.z + PEAKS.rz + 7, 14);                 // in front of the falls
  for (let x = -24; x <= 156; x += 30) add(x, -148, 20);                                                     // foot of the old mountain
  for (let i = 0; i < 14; i++) { const w = lakePoint(i / 14 * Math.PI * 2 + 0.2, 1.55); add(w.x, w.z, 13); }          // round the park lake
  add(PEAKS.x + 3, PEAKS.z + 41, 8); add(PEAKS.x + 27, PEAKS.z + 41, 8);                                             // the shore of the falls lake
  return out;
}
