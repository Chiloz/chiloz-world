/* billboardplan.js: where every billboard stands (pure data, so trees.js can keep clear without loading the 3D part).
   [x, z, rot, width, ad, backAd]   rot 0 = front faces south (+Z), PI/2 = east, -PI/2 = west, PI = north. Height is width / 2.
   Move or add a board by editing this list; `node tools/boardcheck.mjs` says whether it collides with a road, house or water. */
const S = 0, E = Math.PI / 2, W = -Math.PI / 2, N = Math.PI;
export const BILLBOARDS = [
  /* KOPALA city */
  [-88, -128, E, 12, 'jokachi', 'web'],
  [-88, -200, E, 12, 'kopala', 'jkc'],
  [128, -120, W, 12, 'jkc', 'mall'],
  [128, -196, W, 12, 'coffee', 'jokachi'],
  [20, -245, S, 14, 'jokachi', 'beach'],
  /* Mini Town */
  [-157, 27, S, 9, 'web', 'grill'],
  [-292, 87, E, 9, 'bakery', 'jkc'],
  [-108, 84, E, 9, 'jokachi', 'grocery'],
  [-132, 214, S, 9, 'grocery', 'jkc'],
  /* the smaller neighbourhoods */
  [-332, -14, E, 8, 'jkc', 'kopala'],
  [-332, 258, E, 8, 'web', 'beach'],
  [120, 150, W, 8, 'beach', 'jokachi'],
  [208, 90, E, 8, 'mall', 'web'],
  [86, 372, E, 8, 'jokachi', 'coffee'],
  /* on the way to the coffee shop and the beach */
  [150, 24, W, 9, 'beach', 'jkc'],
  [232, -34, W, 9, 'kopala', 'jokachi']
];
export const nearBillboard = (x, z, m) => BILLBOARDS.some(b => Math.hypot(x - b[0], z - b[1]) < b[3] / 2 + m);
