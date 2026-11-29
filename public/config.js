/* Shared constants + tiny math helpers. Units: 1 world unit = 1 metre. +X = east, +Y = up, -Z = north. */
export const DEG = Math.PI / 180, TAU = Math.PI * 2;
/* second mountain ("THE FALLS", name is the owner's to change): model units x these scales, flat ground under it */
export const PEAKS = { name: 'THE FALLS', x: -112, z: -266, sx: 5.6, sy: 6, sz: 4.6, y: 0.8, rx: 60, rz: 49 };
export const peaksQ = (x, z) => Math.hypot((x - PEAKS.x) / PEAKS.rx, (z - PEAKS.z) / PEAKS.rz);
export const SIZE = 640, HALF = SIZE / 2;   // terrain edge length (m) and half-length (grown from 500 m in Phase 2)
export const TILE = 8;                      // one ground texture tile covers 8 m
export const EYE = 1.7;                     // eye height above ground (m)
export const DAY_SECONDS = 300;             // 5 real minutes = 24 virtual hours
export const LAT = -15.4 * DEG;             // Lusaka
export const DECL = -7.0 * DEG;             // solar declination on 8 October

/* House placement: the middle of the 500 m map (see the world map), front door facing WEST, so the facade
   catches the afternoon/sunset light the scene opens on. Terrain is flattened to a pad around it
   (environment.js reads this) and grass is cleared on it. */
export const HOUSE = {
  x: 0, z: -25,           // world position of the house centre (middle of the map, as on the 3D world map)
  rot: -Math.PI / 2,      // rotation about Y (multiples of 90 deg): local +Z (front) -> world -X (west)
  doorX: 0.5,             // front-door offset in the house's local frame (see house.js)
  padHalf: 12,            // flat terrain pad half-size (m)
  padBlend: 14            // distance over which the pad eases back into the hills (m)
};

/* "The Villa": the Expensive House plot at the south-centre of the map (the 2-storey modern villa with the pool and the aquarium).
   Local frame: +Z = FRONT (the pool / garden facade, facing NORTH toward the road), +X = right seen from the front, y = 0 is the flat plot pad.
   rot = PI turns local +Z to world -Z, so local (lx, lz) -> world x = VILLA.x - lx, z = VILLA.z - lz (axis-aligned quarter turn, boxes stay boxes). */
export const VILLA = {
  x: 6, z: 212, rot: Math.PI,
  plot: { x: 3, z: 210, hx: 27, hz: 17 },        // fenced plot (world box): x -24..30, z 193..227
  pad:  { x: 3, z: 210, hx: 31, hz: 21, blend: 12 }   // flat terrain pad (world box)
};
export function villaToWorld(lx, lz, out = {}) { out.x = VILLA.x - lx; out.z = VILLA.z - lz; return out; }
/* world AABB {x,z,hx,hz} of a villa-local box (centre + half sizes) */
export function villaBox(lcx, lcz, lhx, lhz) { const c = villaToWorld(lcx, lcz); return { x: c.x, z: c.z, hx: lhx, hz: lhz }; }

export const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
export const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
export function mulberry32(a) { return function () { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }

/* House-local (lx right of the front door axis, lz toward the front) -> world x,z. */
export function houseToWorld(lx, lz, out = {}) {
  const c = Math.cos(HOUSE.rot), s = Math.sin(HOUSE.rot);
  out.x = HOUSE.x + lx * c + lz * s; out.z = HOUSE.z - lx * s + lz * c; return out;
}
/* Axis-aligned world box {x,z,hx,hz} for a house-local box (centre + half sizes). */
export function houseBox(lcx, lcz, lhx, lhz) {
  const c = houseToWorld(lcx, lcz), swap = Math.abs(Math.sin(HOUSE.rot)) > 0.5;
  return { x: c.x, z: c.z, hx: swap ? lhz : lhx, hz: swap ? lhx : lhz };
}

/* JOKACHI Grand hotel (hotel.js): flat plot between the river and Samfya Beach, where the North-East lane was. World metres.
   HOTEL_B = the building (4 floors; west = front, east = lake view), HOTEL_POOL = the cut in the terrain for the pool. */
export const HOTEL = { x0: 176, x1: 246, z0: -164, z1: -46, y: 0.6, blend: 7, name: 'JOKACHI GRAND SAMFYA' };
export const HOTEL_B = { x0: 194, x1: 218, z0: -140, z1: -80 };
export const HOTEL_POOL = { x0: 228, x1: 240, z0: -126, z1: -96 };
export const inHotel = (x, z, m = 0) => x > HOTEL.x0 - m && x < HOTEL.x1 + m && z > HOTEL.z0 - m && z < HOTEL.z1 + m;
