/* ==========================================================================
   cityplan.js: THE PLAN of KOPALA City (2026-12-05 reorganisation). Pure data and maths: no THREE, no DOM, so the game, the model bake
   (tools/glb/packcity.mjs) and the audit (tools/cityaudit.mjs) all read the same numbers.  Units: metres, +X east, -Z north.

   The district is the square inside the ring road (layout.js cityN / cityE / cityS / cityW), centred on CITY_C.
                                 N
        ring road  +-----------------------------------------+
                   |  west   |  A  |   civic block   |  B  | east   |
                   |  strip  |ave. |  west   TOWER   east|ave.| strip  |
                   |         |     |  flank  (court) flank|    |        |
                   |         |     |         FIN         |    |        |
        ring road  +-----------------------------------------+
   * Two avenues (A west, B east) run from the north ring road to the south ring road and meet each ring in a T with rounded corners.
   * The civic block between them holds the two landmarks on ONE axis (x = CITY_C.x): JOKACHI TOWER in the north, FIN TOWER in the south,
     their entrances facing each other across a 28 m paved court. Nothing crosses the court but people.
   * Every other building stands in a row along an avenue with its front on the avenue, on a common building line, on a common pitch of 31 m.
   * A 4 to 4.5 m pavement lies between every front and the tarmac; the passages beside FIN and round JOKACHI are 8 m or wider.
   Buildings are NOT resized or edited: the three kit buildings are re-baked at their new spots and rotated, the code-built ones are placed
   with the same geometry as before (citytowers.js `place`). */

export const CITY_C = { x: 20, z: -144 };                              // centre of the ring road and of the district
export const RING = { x0: -72, x1: 112, z0: -228, z1: -60, halfW: 2.6 };    // centre lines of layout.js cityW / cityE / cityN / cityS
export const AVE = { halfW: 3.2, xs: [-40, 80], names: ['WEST AVENUE', 'EAST AVENUE'] };   // 6.4 m tarmac, centre lines
export const KERB = 4.5;                                              // pavement between a front and the tarmac (flank rows)
export const KERB_STRIP = 4.0;                                        // ... and on the two outer strips
export const SLOT_Z = [-203, -172, -141, -110, -79];                   // the rows' common pitch (31 m)

/* the landmarks. JOKACHI's centre is the middle of its round slab; FIN's origin is the middle of its podium (see fintower.js) */
export const TOWER = { x: CITY_C.x, z: -172, radius: 27.2, ground: 28.5 };
export const FIN = { x: CITY_C.x, z: -92, rot: Math.PI };
/* FIN's extent in its own frame (fintower.js COLS): x -44..42, z -18..24.8 (canopy); turned half a circle onto world axes */
export const FIN_FOOT = { x: FIN.x + 1, z: FIN.z - 2.75, hx: 45.5, hz: 25.25 };
/* the court between the two entrances: JOKACHI's door line to FIN's canopy line */
export const COURT = { x: CITY_C.x, z0: TOWER.z + TOWER.radius, z1: FIN.z - 24.8, hx: 40 };
export const SPAWN = { x: CITY_C.x, z: -128 };                         // where "Go city" lands: mid-court, facing the tower door

/* sizes (w along the street, d deep) of every building, measured from the real geometry */
export const SIZE = {
  blue: { w: 16, d: 16 }, teal: { w: 19, d: 19 }, sand: { w: 17.6, d: 17.6 }, bronze: { w: 17.5, d: 17.5 }, twin: { w: 17.1, d: 14 },
  terrace: { w: 19, d: 16 }, office: { w: 19, d: 16 }, shop: { w: 15.5, d: 11.4 },
  Building_Large_2: { w: 20.64, d: 16.64 }, Building_Medium_2_001: { w: 15.06, d: 13.06 }, Building_Small_1: { w: 12.46, d: 14.54 }
};
const E = Math.PI / 2, W = -Math.PI / 2;
/* row: which side of which avenue; the front looks at the avenue.  th = yaw of the building (front +Z -> east for PI/2, west for -PI/2) */
const ROWS = {
  WS: { th: E, line: AVE.xs[0] - AVE.halfW - KERB_STRIP, dir: -1, label: 'west strip' },      // west of avenue A, front looks east
  WF: { th: W, line: AVE.xs[0] + AVE.halfW + KERB, dir: 1, label: 'west flank' },             // east of avenue A, front looks west
  EF: { th: E, line: AVE.xs[1] - AVE.halfW - KERB, dir: -1, label: 'east flank' },            // west of avenue B, front looks east
  ES: { th: W, line: AVE.xs[1] + AVE.halfW + KERB_STRIP, dir: 1, label: 'east strip' }        // east of avenue B, front looks west
};
/* [id, kind, row, slot, extra].  Tall and low alternate down each strip, shops stand next to the court. */
export const LOTS = [
  ['skyBlue', 'blue', 'WS', 0], ['kitLarge', 'Building_Large_2', 'WS', 1], ['skySand', 'sand', 'WS', 2], ['blockTerrace', 'terrace', 'WS', 3], ['kitSmall', 'Building_Small_1', 'WS', 4],
  ['skyBronze', 'bronze', 'ES', 0], ['blockOffice', 'office', 'ES', 1], ['skyTwin', 'twin', 'ES', 2], ['kitMedium', 'Building_Medium_2_001', 'ES', 3], ['skyTeal', 'teal', 'ES', 4],
  ['shopBooks', 'shop', 'WF', 0, { name: 'BOOKS', style: 'cream', accent: '#2f7d5b', floors: 4 }],
  ['shopCafe', 'shop', 'WF', 1, { name: 'CAFE', style: 'brick', accent: '#d9483b', floors: 3 }],
  ['shopPharmacy', 'shop', 'WF', 2, { name: 'PHARMACY', style: 'white', accent: '#2573c2', floors: 3 }],
  ['shopMarket', 'shop', 'EF', 0, { name: 'MARKET', style: 'sand', accent: '#e0922f', floors: 2 }],
  ['shopTailor', 'shop', 'EF', 1, { name: 'TAILOR', style: 'brick', accent: '#7a4a9e', floors: 4 }]
];
/* one east-flank slot is left open: the minibus rank (BUS_BAY) */
export const BUS_BAY = { x0: TOWER.x + TOWER.ground + 2, x1: AVE.xs[1] - AVE.halfW - KERB, z: SLOT_Z[2] };

/* world centre, yaw and rectangle of a lot */
export function lotPlace(lot) {
  const [id, kind, row, slot, extra] = lot, R = ROWS[row], s = SIZE[kind], z = SLOT_Z[slot];
  const x = R.line + R.dir * s.d / 2;
  const q = Math.abs(Math.sin(R.th)) > 0.5;                              // a quarter turn swaps width and depth on the map
  const hx = (q ? s.d : s.w) / 2, hz = (q ? s.w : s.d) / 2;
  return { id, kind, row, slot, extra: extra || null, x, z, th: R.th, hx, hz, rect: { x0: x - hx, x1: x + hx, z0: z - hz, z1: z + hz }, front: R.line };
}
export const PLACED = LOTS.map(lotPlace);

/* crossings: where the pavements of the court meet the strips (zebra across each avenue), z of their centre line */
export const CROSSINGS = [-126, -188, -94];
/* streets as world rectangles (tarmac): the two avenues, ring road to ring road */
export const AVENUES = AVE.xs.map((x, i) => ({ id: i ? 'B' : 'A', name: AVE.names[i], x, x0: x - AVE.halfW, x1: x + AVE.halfW, z0: RING.z0, z1: RING.z1 }));
/* the ring road's inner edges (the tarmac is drawn by roads.js) */
export const RING_INNER = { x0: RING.x0 + RING.halfW, x1: RING.x1 - RING.halfW, z0: RING.z0 + RING.halfW, z1: RING.z1 - RING.halfW };
/* flat terrain pad and paved plaza (layout.js / townplan.js take them from here) */
export const PAD = { x: CITY_C.x, z: CITY_C.z, hx: 90, hz: 83, blend: 12 };
export const PLAZA = { x: CITY_C.x, z: CITY_C.z, hx: 89.6, hz: 81.6 };

/* ---------- audit helpers (used by tools/cityaudit.mjs, handy in the console) ---------- */
export const gap = (a, b) => Math.max(a.x0 - b.x1, b.x0 - a.x1, a.z0 - b.z1, b.z0 - a.z1);   // >0 clear space between two rects; <0 overlap
export const discRect = (c, r) => ({ x0: c.x - r, x1: c.x + r, z0: c.z - r, z1: c.z + r });
export function rectDiscGap(rc, c, r) {                                                    // distance from a rect to a disc's rim (<0 = overlap)
  const dx = Math.max(rc.x0 - c.x, 0, c.x - rc.x1), dz = Math.max(rc.z0 - c.z, 0, c.z - rc.z1);
  return Math.hypot(dx, dz) - r;
}
