/* shopsites.js — where the shops are in the world (Gameplay Phase 3). Pure maths over malldata.js, layout.js and townplan.js, no THREE, no DOM,
   so tools/inventorytest.mjs can check every mall shop gets a door spot inside the building. Returns the list shops.js registers. */
import { STORES, Y as MALL_LEVELS } from './malldata.js';
import { MALL_Y, mallToWorld } from './layout.js';
import { plan } from './townplan.js';
import { MALL_SHOP, SHOPS } from './inventorydata.js';

const nice = n => (n === "McDONALD'S" ? "McDonald's" : n.toLowerCase().replace(/(^|[\s&-])([a-z])/g, (m, a, b) => a + b.toUpperCase()).replace(/'S\b/, "'s"));

/* a point 3 m inside each shop from its concourse door: face is the direction (from the shop) toward the concourse */
export function mallShopSites() {
  const out = [];
  STORES.forEach(s => {
    const shopId = MALL_SHOP[s.type]; if (!shopId || s.open) return;
    const [x0, x1, z0, z1] = s.rect, cx = (x0 + x1) / 2, cz = (z0 + z1) / 2, IN = 3;
    let lx = cx, lz = cz;
    if (s.face === '-z') { lz = z0 + IN; } else if (s.face === '+z') { lz = z1 - IN; } else if (s.face === '+x') { lx = x1 - IN; } else if (s.face === '-x') { lx = x0 + IN; } else return;
    const w = mallToWorld(lx, lz);
    out.push({ id: 'mall:' + s.id, name: nice(s.name), shop: shopId, level: s.level, pos: { x: w.x, y: MALL_Y + MALL_LEVELS[s.level], z: w.z }, r: 4.4, ignoreR: 3.8 });
  });
  return out;
}

/* the Mini Town market: centre of the market plaza (townplan shifts the plazas with the town) */
export function marketSites(heightAt) {
  const q = plan().plazas.find(p => p.tex === 'market'); if (!q) return [];
  return [{ id: 'market', name: SHOPS.market.name, shop: 'market', pos: { x: q.x, y: heightAt(q.x, q.z), z: q.z }, r: Math.max(q.hx, q.hz) * 0.7, los: false, verb: 'Browse stalls' }];
}

export const allShopSites = heightAt => mallShopSites().concat(marketSites(heightAt));
