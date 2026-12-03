/* towertest.mjs: checks JOKACHI TOWER's access rules and collision against the REAL baked data.
     node tools/towertest.mjs
   Walks a simulated body (0.05 m steps, same rule as controls.js: a step is refused when blocked(newpos, feet) is true, then the feet follow floorAt)
   through the lobby, the stair flights, the lift and the entrance, and proves the owners' floor cannot be reached by anybody else. */
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import * as A from '../public/toweraccess.js';
import { createTowerCollision, CAR } from '../public/towercol.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', 'public', 'assets', 'models', 'jokachi-tower');
const col = n => JSON.parse(readFileSync(join(root, 'col', 'lvl' + String(n).padStart(2, '0') + '_v1.json'), 'utf8'));
const meta = JSON.parse(readFileSync(join(root, 'tower_v1.json'), 'utf8'));
let pass = 0, fail = 0;
const ok = (c, msg) => { if (c) pass++; else { fail++; console.log('FAIL  ' + msg); } };
const eq = (a, b, msg) => ok(a === b, msg + '  (got ' + JSON.stringify(a) + ', want ' + JSON.stringify(b) + ')');

/* ---------------- 1. the elevations of the package match the formula the game uses ---------------- */
meta.levels.forEach(l => eq(+A.elevOf(l.n).toFixed(3), l.elev, 'elevation of level ' + l.n));
eq(meta.levels.length, 26, 'level count');
eq(A.levelAt(0.2), 0, 'levelAt ground'); eq(A.levelAt(110.6), 24, 'levelAt floor 24'); eq(A.levelAt(115), 25, 'levelAt roof'); eq(A.levelAt(113), 24, 'levelAt top of the floor 24 stairs');

/* ---------------- 2. access: who sees and who may reach the owners' floor ---------------- */
const penguin = A.playerActor({ uid: 'u1', owner: 'penguin', name: 'Josaphat' }), bunny = A.playerActor({ uid: 'u2', owner: 'bunny', name: 'Corin' });
const guest = A.playerActor({ uid: 'u3', owner: null, name: 'Kofi' }), anon = A.guestActor(), npc = A.npcActor('Mulenga');
eq(A.ownerFromEmail('josaphatkychiloz@gmail.com', true), 'penguin', 'Josaphat email -> owner');
eq(A.ownerFromEmail('SPIKESAM019@gmail.com', true), 'bunny', 'Corin email (any case) -> owner');
eq(A.ownerFromEmail('josaphatkychiloz@gmail.com', false), null, 'an unverified owner email is nobody');
eq(A.ownerFromEmail('someone@gmail.com', true), null, 'another account is nobody');
for (const [who, a] of [['Josaphat', penguin], ['Corin', bunny]]) {
  ok(A.floorsFor(a).some(f => f.level === 24), who + ' sees button 24');
  eq(A.floorsFor(a).length, 26, who + ' sees all 26 buttons');
  ok(A.requestFloor(a, 24, 'lift').ok, who + ' may request 24');
  ok(A.mayBe(a, 24), who + ' mayBe 24');
}
for (const [who, a] of [['a guest', guest], ['a signed-out visitor', anon], ['an NPC', npc]]) {
  ok(!A.floorsFor(a).some(f => f.level === 24), who + ': button 24 is absent from the list');
  ok(!A.floorsFor(a).some(f => f.label === '24' || f.name === "Owners' floor"), who + ': nothing in the list names it');
  eq(A.floorsFor(a).length, 25, who + ' sees 25 buttons');
  const r = A.requestFloor(a, 24, 'lift'); ok(!r.ok && r.denied, who + ': requesting 24 is refused');
  ok(!A.requestFloor(a, '24', 'api').ok, who + ': requesting "24" as a string is refused');
  ok(!A.requestFloor(a, 24.0, 'teleport').ok, who + ': requesting 24 by teleport is refused');
  ok(A.requestFloor(a, 25, 'lift').ok && A.requestFloor(a, 23, 'lift').ok, who + ' may use 23 and the rooftop');
  eq(A.stepFloor(a, 23, 1), 25, who + ': "up" from 23 skips 24'); eq(A.stepFloor(a, 25, -1), 23, who + ': "down" from the roof skips 24');
}
ok(!A.requestFloor(guest, 26).ok && !A.requestFloor(guest, -1).ok && !A.requestFloor(guest, NaN).ok, 'nonsense floors are refused');
ok(!A.isOwner({ kind: 'npc', owner: 'penguin' }), 'an NPC carrying an owner tag is still not an owner');
ok(!A.isOwner(null), 'no actor is not an owner');
/* the character does not matter: an owner stays an owner whichever body they play */
ok(A.isOwner(Object.assign({}, penguin, { char: 'bunny-f-02' })) && A.isOwner(Object.assign({}, bunny, { char: 'penguin-m-01' })), 'owners keep access with any character');

/* ---------------- 3. collision against the baked data ---------------- */
function world(actor, levels) {
  const tc = createTowerCollision(); tc.setExterior(JSON.parse(readFileSync(join(root, 'col', 'ext_v1.json'), 'utf8')));
  levels.forEach(n => tc.setLevel(n, col(n)));
  tc.setState({ actor, liftOpen: () => false, stairOpen: () => false, entOpen: false, car: { y: 0, present: false } });
  return tc;
}
function walker(tc, x, z, fy) {
  const w = { x, z, fy, moved: 0 };
  w.go = (tx, tz, step = 0.05) => {                                  // walk in a straight line; false if something stopped it
    const d = Math.hypot(tx - w.x, tz - w.z), n = Math.max(1, Math.ceil(d / step));
    for (let i = 0; i < n; i++) {
      const nx = w.x + (tx - w.x) / (n - i), nz = w.z + (tz - w.z) / (n - i);
      if (tc.blocked(nx, nz, w.fy)) return false;
      const f = tc.floorAt(nx, nz, w.fy); w.x = nx; w.z = nz; if (f !== undefined) w.fy = f; w.moved += step;
    }
    return true;
  };
  return w;
}
const E5 = A.elevOf(5);

{ /* outside the tower the world's own rules apply */
  const tc = world(guest, [0]);
  eq(tc.blocked(60, 60, 0), undefined, 'outside the domain: no opinion (blocked)'); eq(tc.floorAt(60, 60, 0), undefined, 'outside the domain: no opinion (floor)');
}
{ /* the entrance: glass line closed, open when the door is open */
  const tc = world(guest, [0, 1]); const w = walker(tc, 0, 31, 0);
  ok(!w.go(0, 20), 'closed entrance door stops you at the glass line');
  ok(w.z > 27.2, 'you are still outside (z=' + w.z.toFixed(2) + ')');
  tc.setState({ entOpen: true });
  ok(w.go(0, 15), 'open entrance door lets you into the lobby'); eq(+w.fy.toFixed(2), 0, 'lobby feet height');
  ok(w.go(0, 28), 'and out again');
  const side = walker(tc, 12, 31, 0); ok(!side.go(12, 20), 'the glass wall beside the door is solid');
  const ring = walker(tc, 0, 10, 0); ok(!ring.go(0, -40), 'you cannot walk out through the back of the building'); ok(Math.hypot(ring.x, ring.z) < 27, 'stopped inside the shell');
  tc.setState({ entOpen: false }); const inside = walker(tc, 0, 10, 0); ok(!inside.go(0, 32), 'a closed door also holds you in');
}
{ /* an ordinary floor: lobby, core, shaft, stair door */
  const tc = world(guest, [4, 5, 6]);
  const w = walker(tc, 0, 10, E5); ok(w.go(-8, 12) && w.go(10, 5), 'walk about the lobby'); eq(+w.fy.toFixed(2), E5, 'stay on the floor');
  ok(!w.go(0, 30), 'the plate edge (glass wall) stops you'); ok(Math.hypot(w.x, w.z) < 27, 'inside the glass');
  const s = walker(tc, 1.9, 1.5, E5); ok(!s.go(1.9, -2.0), 'closed stair door blocks'); tc.setState({ stairOpen: () => true });
  const s2 = walker(tc, 1.9, 1.5, E5); ok(s2.go(1.9, -2.1), 'open stair door lets you into the shaft');
  const l = walker(tc, -1.9, 1.5, E5); tc.setState({ stairOpen: () => false }); ok(!l.go(-1.9, -2.5), 'closed lift door blocks; the shaft is a pit');
  tc.setState({ car: { y: E5 + 10, present: true } }); const l2 = walker(tc, -1.9, 1.5, E5); tc.setState({ liftOpen: () => true }); ok(!l2.go(-1.9, -2.5), 'door open but the car is on another level: you cannot step in');
  tc.setState({ car: { y: E5, present: true }, liftOpen: () => true }); const l3 = walker(tc, -1.9, 1.5, E5); ok(l3.go(-1.9, -3.1), 'car here and door open: walk into the car'); ok(Math.abs(l3.fy - E5) < 1e-6, 'standing on the car floor');
  ok(!l3.go(-1.9, -4.9) , 'the car back wall stops you'); ok(!l3.go(-3.9, l3.z), 'the car side wall stops you');
  tc.setState({ car: { y: E5 + 20, present: true } }); const rid = walker(tc, -1.9, -3.1, E5 + 20); ok(rid.go(-2.5, -3.5), 'moving about inside a car that is 20 m up'); eq(+rid.fy.toFixed(2), E5 + 20, 'floor follows the car');
  ok(!rid.go(-1.9, -0.2), 'a moving car with doors shut does not let you out into the shaft wall');
}
{ /* stairs: climb the four flights from floor 5 to floor 6 */
  const tc = world(guest, [5, 6]); tc.setState({ stairOpen: () => true });
  const w = walker(tc, 1.9, 1.5, E5);
  const path = [[1.9, -2.1], [1.0, -2.3], [1.0, -5.3], [1.0, -6.8], [2.8, -6.8], [2.8, -5.4], [2.8, -2.4], [1.0, -2.1], [1.0, -5.3], [1.0, -6.8], [2.8, -6.8], [2.8, -5.4], [2.8, -2.4]];
  let good = true, why = '';
  path.forEach(p => { if (good && !w.go(p[0], p[1])) { good = false; why = 'stopped going to ' + p + ' at ' + w.x.toFixed(2) + ',' + w.z.toFixed(2) + ' fy=' + w.fy.toFixed(2); } });
  ok(good, 'the stair flights are climbable: ' + why); ok(Math.abs(w.fy - A.elevOf(6)) < 0.05, 'top of the flights is floor 6 (fy=' + w.fy.toFixed(3) + ' want ' + A.elevOf(6) + ')');
  ok(w.go(2.8, -2.0) && w.go(1.9, -2.0) && w.go(1.9, 1.0), 'step off the top of the stairs onto floor 6 and into its lobby'); eq(+w.fy.toFixed(2), A.elevOf(6), 'now standing on floor 6');
  /* and back down */
  const back = [[1.9, -2.0], [2.8, -2.4], [2.8, -5.4], [2.8, -6.8], [1.0, -6.8], [1.0, -5.3], [1.0, -2.1], [2.8, -2.4], [2.8, -5.4], [2.8, -6.8], [1.0, -6.8], [1.0, -5.3], [1.0, -2.3], [1.9, -2.1], [1.9, 1.5]];
  let g2 = true, y2 = ''; const d = walker(tc, 1.9, -0.3, A.elevOf(6)); d.go(1.9, -2.0);
  back.forEach(p => { if (g2 && !d.go(p[0], p[1])) { g2 = false; y2 = 'stopped going to ' + p + ' at ' + d.x.toFixed(2) + ',' + d.z.toFixed(2) + ' fy=' + d.fy.toFixed(2); } });
  ok(g2, 'walking down works (the way back needs floor 6 flight 4 first): ' + y2);
}
/* ---------------- 4. the owners' floor ---------------- */
function climbTo24(actor, levels) {
  const tc = world(actor, levels); tc.setState({ stairOpen: () => true, liftOpen: () => true });
  const w = walker(tc, 1.9, 1.5, A.elevOf(23));
  const path = [[1.9, -2.1], [1.0, -2.3], [1.0, -5.3], [1.0, -6.8], [2.8, -6.8], [2.8, -5.4], [2.8, -2.4], [1.0, -2.1], [1.0, -5.3], [1.0, -6.8], [2.8, -6.8], [2.8, -5.4], [2.8, -2.4], [2.8, -2.0], [1.9, -2.0], [1.9, 1.0], [0, 8]];
  for (const p of path) if (!w.go(p[0], p[1])) break;
  return w;
}
{
  for (const [who, a] of [['Josaphat', penguin], ['Corin', bunny]]) { const w = climbTo24(a, [22, 23, 24, 25]); ok(w.fy > A.elevOf(24) - 0.05 && Math.hypot(w.x, w.z) < 12 && w.z > 0, who + ' climbs the stairs onto floor 24 (fy=' + w.fy.toFixed(2) + ' at ' + w.x.toFixed(1) + ',' + w.z.toFixed(1) + ')'); }
  for (const [who, a] of [['a guest', guest], ['an NPC', npc], ['a signed-out visitor', anon]]) {
    const w = climbTo24(a, [22, 23, 24, 25]);
    ok(w.fy < A.elevOf(24) + 0.01 && w.z < 0, who + ' is stopped at the top of the stairs on the way to floor 24 (fy=' + w.fy.toFixed(2) + ', z=' + w.z.toFixed(2) + ')');
    const tc = world(a, [23, 24, 25]); const e = tc.blocked(0, 8, A.elevOf(24)); ok(e === true, who + ': standing anywhere on floor 24 is not allowed (blocked)');
    tc.setState({ car: { y: A.elevOf(24), present: true }, liftOpen: () => true });
    ok(tc.surfaceAt(0, 8, A.elevOf(24)) === null, who + ': floor 24 has no surface at all');
  }
  /* the rooftop stair door leads down into floor 24's stair flights: a refused actor cannot take them either */
  const tcR = world(guest, [24, 25]); tcR.setState({ stairOpen: () => true }); const rw = walker(tcR, 1.9, 1.5, 115);
  ok(rw.go(1.9, -2.1) && !rw.go(2.8, -2.6) || rw.fy > 114.9, 'from the rooftop the way down is blocked for a guest'); ok(rw.fy > 114.9, 'the guest stays on the roof (fy=' + rw.fy.toFixed(2) + ')');
  const tcO = world(penguin, [24, 25]); tcO.setState({ stairOpen: () => true }); const ro = walker(tcO, 1.9, 1.5, 115);
  ok(ro.go(2.8, 1.5) && ro.go(2.8, -0.5) && ro.go(1.9, -0.5) && ro.go(1.9, -2.1) && ro.go(2.8, -2.4), 'an owner can step onto the roof stair top');
}

/* ---------------- 5. the database rules say the same thing ---------------- */
const rules = readFileSync(join(dirname(fileURLToPath(import.meta.url)), '..', 'database.rules.json'), 'utf8');
ok(/josaphatkychiloz@gmail\.com/.test(rules) && /spikesam019@gmail\.com/.test(rules), 'rules know both owner e-mails');

/* the volume in the rules is derived from layout.js: if the tower moves, this fails until database.rules.json follows */
{
  const L = await import('../public/layout.js'); const { JOKACHI_TOWER: T, CITY_Y } = L, TY = CITY_Y + 0.04, dm = v => Math.round(v * 10);
  const f24 = TY + A.elevOf(24);
  ok(dm(T.x - 13.5) === 105 && dm(T.x + 13.5) === 375 && dm(T.z - 13.5) === -1685 && dm(T.z + 13.5) === -1415, 'rules: x/z box is the tower centre +-13.5 m');
  ok(1085 <= dm(f24 - 0.2) && 1135 < dm(TY + A.elevOf(25)) && 1135 > dm(f24 + 4), 'rules: y band covers floor 24 feet (' + f24.toFixed(2) + ' m) up to just under the roof');
  for (const n of ['105', '375', '-1685', '-1415', '1085', '1135']) ok(rules.includes(' ' + n + ' ') || rules.includes(' ' + n + ')') || rules.includes('< ' + n) || rules.includes('> ' + n), 'rules contain ' + n);
}
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
