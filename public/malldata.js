/* ==========================================================================
   malldata.js — everything that describes WHERE things are in Riverdale Mall (pure data, no THREE).

   LOCAL FRAME (same convention as the coffee shop): front (the car park / entrance side) is +lz, +lx is the right
   hand seen from the front. In the world the front door faces WEST (-X). local (lx, lz) -> world:
       x = MALL.x - lz        z = MALL.z + lx
   Building: 100 m (lx) x 70 m (lz), three floors. Shops form a 14 m band round the outside, a ring concourse
   runs inside it and a 28 x 24 m atrium is open from the ground floor to the glass roof.
   ========================================================================== */
export const MALL_NAME = 'RIVERDALE MALL';
export const HW = 50, HD = 35;                     // half width / half depth of the building
export const Y = [0.12, 5.12, 10.12];              // finished floor tops of the three levels (local y)
export const SLAB = 0.35;                          // slab thickness (slab bottom = Y - SLAB)
export const CLEAR = 4.65;                         // floor-to-ceiling clear height
export const ROOF_Y = 15.12, PAR_Y = 16.4;         // roof deck top, parapet top
export const INNER = { x: 36, z: 21 };             // concourse half sizes (shops are outside this rectangle)
export const VOID = { x: 14, z: 12 };              // atrium opening half sizes
export const LEVEL_NAMES = ['Ground floor', 'Level 1', 'Level 2'];

/* escalator geometry (shared by the model and the ride logic) */
export const ESC = {
  bankX: 24,                    // banks sit at lx = -24 and +24
  lane: 0.75,                   // lane centre offset from the bank centre
  laneHalf: 0.5,                // half width of the walkable step
  flat: 1.0,                    // moving flat run at each end
  rise: 5.0, ang: Math.PI / 6,  // floor-to-floor rise, slope
  speed: 1.0,                   // belt speed along the path (m/s)
  // zLow = the z where the lower floor meets the belt, per connection (0->1 and 1->2); the belt runs toward -z
  zLow: [15.0, 2.6]
};
ESC.hrun = ESC.rise / Math.tan(ESC.ang);            // horizontal run of the incline (8.66 m)
ESC.len = ESC.flat * 2 + ESC.hrun;                  // horizontal footprint of a whole escalator (10.66 m)
ESC.plen = ESC.flat * 2 + ESC.rise / Math.sin(ESC.ang);   // length along the path (12 m)
ESC.zHigh = ESC.zLow.map(z => z - ESC.len);          // where the belt meets the upper floor

/* openings in the slabs: the atrium void plus one well per escalator bank, level n slab has the wells of connection n-1 */
export function wellRect(conn, side) {              // slab opening that connection `conn` (0: L0->L1, 1: L1->L2) needs in the slab above it
  const bx = side * ESC.bankX;
  return { x0: bx - 1.55, x1: bx + 1.55, z0: ESC.zHigh[conn], z1: ESC.zLow[conn] };
}

/* ------------------------------ the stores ------------------------------
   rect = [lx0, lx1, lz0, lz1], face = direction (from the shop) toward the concourse: '+x' '-x' '+z' '-z'.
   ext  = also has a shop front on the outside of the building (ground floor, front side only).            */
/* 2026-12-26: the concourse is 72 m wide (INNER.x = 36) and the corner shops reach 50, so a door in the middle of a corner shop opened into
   the neighbour's wall: Penguin Cafe, Book Nook, the restrooms and the inner doors of Shoprite and Hungry Lion could not be reached.
   doorAt moves a door to the part of the front you can walk to; the cafe and the restrooms face the food court / a 5 m corridor (lx -38..-33). */
export const STORES = [];
const add = (level, name, type, rect, face, o = {}) => STORES.push(Object.assign({ id: STORES.length, level, name, type, rect, face }, o));

/* ----- ground floor ----- */
add(0, 'SHOPRITE', 'supermarket', [-50, -26, 21, 35], '-z', { ext: true, logo: 'shoprite', sign: ['#e1251b', '#ffffff', null], doorW: 4.4, doorAt: -31 });
add(0, "McDONALD'S", 'mcd', [-26, -8, 21, 35], '-z', { ext: true, logo: 'mcd', sign: ['#d6001c', '#ffc72c', null] });
add(0, 'STARBUCKS', 'starbucks', [8, 26, 21, 35], '-z', { ext: true, logo: 'starbucks', sign: ['#00704a', '#ffffff', null] });
add(0, 'HUNGRY LION', 'lion', [26, 50, 21, 35], '-z', { ext: true, logo: 'lion', sign: ['#17120c', '#ffc20e', null], doorW: 4.0, doorAt: 31 });
add(0, 'DIAMOND LANE', 'jewelry', [-50, -36, 7, 21], '+x', { sign: ['#14213d', '#f2c14e', 'jewel'] });
add(0, 'URBAN THREADS', 'fashion', [-50, -36, -7, 7], '+x', { sign: ['#1b1b1f', '#ffffff', 'hanger'] });
add(0, 'BELLA MODA', 'fashion', [-50, -36, -21, -7], '+x', { sign: ['#7a1f4b', '#ffe3ef', 'hanger'] });
add(0, 'STYLE HOUSE', 'fashion', [36, 50, 7, 21], '-x', { sign: ['#0f4c5c', '#ffffff', 'hanger'] });
add(0, 'KIDS CORNER', 'kids', [36, 50, -7, 7], '-x', { sign: ['#ff7b00', '#ffffff', 'star'] });
add(0, 'STEP UP SHOES', 'shoes', [36, 50, -21, -7], '-x', { sign: ['#2a2d34', '#ffd166', 'shoe'] });
add(0, 'RESTROOMS', 'wc', [-50, -38, -35, -21], '+x', { sign: ['#2b3a55', '#ffffff', 'wc'], doorW: 2.4 });
add(0, 'PENGUIN CAFE', 'cafe', [38, 50, -35, -21], '-x', { sign: ['#0b2545', '#8de1ff', 'cup'], doorW: 3.0 });
add(0, 'FOOD COURT', 'foodcourt', [-38, 38, -35, -21], '+z', { open: true });

/* ----- level 1 ----- */
add(1, 'FASHION AVENUE', 'fashion', [-50, -8, 21, 35], '-z', { sign: ['#111827', '#f9a8d4', 'hanger'], doorW: 4.4 });
add(1, 'TECH HUB', 'tech', [8, 50, 21, 35], '-z', { sign: ['#0b132b', '#5bc0be', 'bolt'], doorW: 4.4 });
add(1, 'GOLD & GEMS', 'jewelry', [-50, -36, 7, 21], '+x', { sign: ['#2b1a0f', '#f5c542', 'jewel'] });
add(1, 'SILVER LINING', 'jewelry', [-50, -36, -7, 7], '+x', { sign: ['#1c2331', '#d9e2ec', 'jewel'] });
add(1, 'THE WATCH SHOP', 'jewelry', [-50, -36, -21, -7], '+x', { sign: ['#0d1b2a', '#e0b84c', 'watch'] });
add(1, 'DENIM CO', 'fashion', [36, 50, 7, 21], '-x', { sign: ['#1d3557', '#f1faee', 'hanger'] });
add(1, 'LADIES FIRST', 'fashion', [36, 50, -7, 7], '-x', { sign: ['#9d174d', '#ffffff', 'hanger'] });
add(1, "MEN'S WORLD", 'fashion', [36, 50, -21, -7], '-x', { sign: ['#1f2937', '#fbbf24', 'hanger'] });
add(1, 'RESTROOMS', 'wc', [-50, -38, -35, -21], '+x', { sign: ['#2b3a55', '#ffffff', 'wc'], doorW: 2.4 });
add(1, 'TOY KINGDOM', 'toys', [-33, -14, -35, -21], '+z', { sign: ['#e63946', '#ffffff', 'star'], doorW: 4.4 });
add(1, 'SPORTS ZONE', 'sports', [-14, 26, -35, -21], '+z', { sign: ['#073b4c', '#ffd166', 'bolt'], doorW: 5.0 });
add(1, 'BOOK NOOK', 'books', [26, 50, -35, -21], '+z', { doorAt: 31, sign: ['#3d2c1e', '#f4e3c1', 'book'], doorW: 3.6 });

/* ----- level 2 ----- */
add(2, 'HOME & STYLE', 'home', [-50, -8, 21, 35], '-z', { sign: ['#2f3e46', '#cad2c5', 'home'], doorW: 4.4 });
add(2, 'FUN ZONE', 'arcade', [8, 50, 21, 35], '-z', { sign: ['#240046', '#ff5dc8', 'bolt'], doorW: 4.4 });
add(2, 'BRIDAL & GEMS', 'jewelry', [-50, -36, 7, 21], '+x', { sign: ['#2a1b2e', '#f8c8dc', 'jewel'] });
add(2, 'GLOW BEAUTY', 'beauty', [-50, -36, -7, 7], '+x', { sign: ['#f4acb7', '#3d1a28', 'star'] });
add(2, 'ROYAL JEWELLERS', 'jewelry', [-50, -36, -21, -7], '+x', { sign: ['#10002b', '#e0aaff', 'jewel'] });
add(2, 'CLASSY CUTS', 'fashion', [36, 50, 7, 21], '-x', { sign: ['#264653', '#e9c46a', 'hanger'] });
add(2, 'SUNDAY BEST', 'fashion', [36, 50, -7, 7], '-x', { sign: ['#6a040f', '#ffd6a5', 'hanger'] });
add(2, 'STREET STYLE', 'fashion', [36, 50, -21, -7], '-x', { sign: ['#212529', '#80ed99', 'hanger'] });
add(2, 'RESTROOMS', 'wc', [-50, -38, -35, -21], '+x', { sign: ['#2b3a55', '#ffffff', 'wc'], doorW: 2.4 });
add(2, 'CINEMA', 'cinema', [-33, 50, -35, -21], '+z', { open: true });

/* the face direction -> unit vector pointing from the shop to the concourse */
export const FACE = { '+x': [1, 0], '-x': [-1, 0], '+z': [0, 1], '-z': [0, -1] };

/* the cinema's two halls and the lobby between them (level 2, back band) */
export const CINEMA = {
  lobby: [-14, 14, -35, -21],
  hallA: [-33, -14, -35, -21],           // screen on the left (west) wall of the hall, seats rise toward the lobby
  hallB: [14, 50, -35, -21],
  rise: 1.3                              // floor of the halls rises this much from the screen to the lobby door
};
export function cinemaRampY(lx, hall) {   // floor height above level 2: 0 at the lobby door, up to `rise` at the back rows, then down to 0 at the screen
  const A = hall === 'A', D = A ? 19 : 36, v = A ? -14 - lx : lx - 14;
  if (v <= 0) return 0;
  return CINEMA.rise * (v <= 3.5 ? v / 3.5 : Math.max(0, (D - 3 - v) / (D - 6.5)));
}
