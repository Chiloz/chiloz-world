/* ==========================================================================
   villaplan.js — the key dimensions of the Villa, shared by villa.js, pool.js, aquarium.js, layout.js (terrain hole) and the minimap.
   Local frame: +Z = front (pool / garden facade, faces NORTH), +X = right seen from the front, y = 0 = plot pad level. Units: metres.
   ========================================================================== */
export const F = 0.30;                 // ground-floor finished floor above the pad
export const H1 = 3.5;                 // ground-floor clear height
export const TOP1 = F + H1;            // 3.80  underside of the first-floor slab
export const F2 = 4.15;                // first-floor finished floor
export const H2 = 3.2;                 // first-floor clear height
export const TOP2 = F2 + H2;           // 7.35  underside of the roof slab
export const ROOF = TOP2 + 0.30;       // 7.65  top of the roof slab
export const WT = 0.30;                // exterior wall thickness
export const PT = 0.12;                // partition thickness

/* main body (centre lines): x -10.5..11, z -7.5..0 (ground floor), study box x -10.5..-3.5 up to z 5.5, terrace under the cantilever up to z 5.0 */
export const BODY = { x0: -10.5, x1: 11.0, zb: -7.5, zf: 0.0, boxX1: -3.5, boxZf: 5.5, terrZf: 5.0 };
/* upper floor: same footprint, front-left corner rounded (R = 6, centre CX,CZ) */
export const UF = { x0: -10.65, x1: 11.0, zb: -7.65, zf: 5.0, R: 6.15, cx: -4.5, cz: -1.15, glassR: 4.8, slatR: 5.85 };

/* the pool: inner water rectangle (local) and its depth */
export const POOL = { x0: -2.6, x1: 10.2, z0: 6.6, z1: 10.8, floor: -1.25, water: F - 0.07, wall: 0.25 };
/* the deck around the pool + terrace (finished level F) */
export const DECK = { x0: -4.4, x1: 11.9, z0: 0.0, z1: 12.7 };

/* the aquarium: centre and inner radii of the oval tank (local) */
export const AQ = { x: 2.2, z: -4.2, rx: 1.40, rz: 0.86, plinthH: 0.95, glassBottom: F + 0.95, glassTop: TOP1 };

/* the plot (local): front boundary z = +19, back z = -15, sides x = -24 / +30; the gate is in the front wall at x = -14 */
export const PLOT = { x0: -24, x1: 30, z0: -15, z1: 19, gateX: -14 };
