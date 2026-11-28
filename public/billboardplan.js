/* billboardplan.js: where every billboard stands (pure data, so trees.js can keep clear without loading the 3D part).
   [x, z, rot, width, ad, backAd]   rot 0 = front faces south (+Z), PI/2 = east, -PI/2 = west, PI = north. Height is width / 2.
   Move or add a board by editing this list; `node tools/boardcheck.mjs` says whether it collides with a road, house or water. */
const S = 0, E = Math.PI / 2, W = -Math.PI / 2, N = Math.PI;
export const BILLBOARDS = [
  /* KOPALA city */
  [-62, -150, E, 12, 'jokachi', 'web'],
  [-62, -214, E, 12, 'kopala', 'jkc'],
  [-208, -150, E, 12, 'jkc', 'mall'],
  [-208, -208, E, 12, 'coffee', 'jokachi'],
  [-135, -221, S, 14, 'jokachi', 'beach'],
  /* town centre */
  [-97, -123, S, 9, 'web', 'grill'],
  [-228, -63, E, 9, 'bakery', 'jkc'],
  [-48, -66, E, 9, 'jokachi', 'grocery'],
  [-72, 62, S, 9, 'grocery', 'jkc'],
  /* the smaller towns */
  [-272, -158, E, 8, 'jkc', 'kopala'],
  [-272, 105, E, 8, 'web', 'beach'],
  [52, 56, E, 8, 'beach', 'jokachi'],
  [208, 70, E, 8, 'mall', 'web'],
  [84, 112, E, 8, 'jokachi', 'coffee'],
  /* on the way to the coffee shop and the beach */
  [150, 52, W, 9, 'beach', 'jkc'],
  [232, -34, W, 9, 'kopala', 'jokachi']
];
export const nearBillboard = (x, z, m) => BILLBOARDS.some(b => Math.hypot(x - b[0], z - b[1]) < b[3] / 2 + m);
