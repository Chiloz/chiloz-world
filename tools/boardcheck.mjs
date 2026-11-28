/* node tools/boardcheck.mjs : is any billboard standing on a road, in a building or in water? */
const P = new URL('../public/', import.meta.url).href;
const [{ BILLBOARDS }, L, T, F] = await Promise.all(['billboardplan.js', 'layout.js', 'townplan.js', 'parkfield.js'].map(f => import(P + f)));
const rects = T.townBuildingRects().map(o => o.r);
const CITY = { x0: -199, x1: -71, z0: -214, z1: -126 };
let bad = 0;
BILLBOARDS.forEach(([x, z, rot, w], i) => {
  const c = Math.cos(rot), s = Math.sin(rot), why = new Set();
  for (let lx = -w / 2; lx <= w / 2; lx += 0.5) {
    const px = x + lx * c, pz = z - lx * s;
    if (L.roadNearest(px, pz) < 3.4) why.add('road');
    if (rects.some(r => Math.abs(px - r.x) < r.hx + 1 && Math.abs(pz - r.z) < r.hz + 1)) why.add('building');
    if (L.inSite(px, pz, 0) && !T.inTownLand(px, pz, 0)) why.add('site');
    if (L.inCabin(px, pz, 1)) why.add('cabin');
    if (px > CITY.x0 && px < CITY.x1 && pz > CITY.z0 && pz < CITY.z1) why.add('city plaza');
    if (F.streamNearest(px, pz).d < 5 || F.lakeQ(px, pz) < 1.5 || F.seaD(px, pz) > -4) why.add('water');
    if (Math.abs(px) > 312 || Math.abs(pz) > 312) why.add('edge');
  }
  if (why.size) { bad++; console.log(i, x, z, [...why].join(',')); }
});
console.log(bad ? bad + ' board(s) to move' : 'all ' + BILLBOARDS.length + ' boards clear');
