/* toweraccess.js: who may go where in JOKACHI TOWER. Pure logic, no THREE, no DOM: the same file runs in the game and in tools/towertest.mjs.

   LEVELS     0 = ground lobby (button G), 1..24 = the 24 occupied floors, 25 = rooftop deck (button R). Elevations come from the package:
              ground 0, floor n = 7 + 4.5 (n - 1), rooftop 115 (floor 24 at 110.5).
   OWNERS_LEVEL  24, the floor immediately below the rooftop: the private owners' floor. Only Josaphat (penguin account) and Corin (bunny account)
              may be on it. "Owner" is a property of the signed-in ACCOUNT (a verified Google e-mail from firebase-config.js OWNERS), never of the
              character being played, so both owners keep access whichever character they are using. Everybody else, players and NPCs, is refused.

   There is NO single place where this is "hidden": every route to a level asks the same function.
     - the lift panel is built from floorsFor(actor), so the button does not exist for anybody else
     - requestFloor(actor, level, via) is asked again whenever a destination is requested (button, keyboard, API, teleport)
     - walkable surfaces of a restricted level do not exist for a refused actor (stairs, doors), see towercol.js `allowed`
     - the entrance of the lift car / stair door / rooftop stair door / teleports ask mayBe(actor, level)
     - database.rules.json refuses a position inside the owners' floor volume from anybody who is not an owner (the server side of the same rule) */
import { OWNERS } from './firebase-config.js';

export const LEVELS = 26;                    // 0..25
export const ROOF = 25;
export const OWNERS_LEVEL = 24;
export const RESTRICTED = [OWNERS_LEVEL];
export const OWNER_NAMES = { penguin: 'Josaphat', bunny: 'Corin' };

export const elevOf = n => (n <= 0 ? 0 : 7 + 4.5 * (n - 1));          // metres above the tower's ground
export const labelOf = n => (n === 0 ? 'G' : n === ROOF ? 'R' : String(n));
export const nameOf = n => (n === 0 ? 'Ground lobby' : n === ROOF ? 'Rooftop' : n === OWNERS_LEVEL ? "Owners' floor" : 'Floor ' + n);
/* the level whose walking surface is nearest to a feet height (rel to the tower's ground); stair flights count towards the level they start from */
export function levelAt(fy) {
  if (fy < 3.5) return 0;
  const n = Math.floor((fy - 7) / 4.5 + 1 + 1e-6);                     // floor n starts at 7 + 4.5 (n - 1)
  if (n < 1) return 0;
  return Math.min(ROOF, n);
}

/* ---- identity ---- */
/* a signed-in account -> penguin | bunny | null, exactly like net.js ownerOf (verified e-mail only) */
export function ownerFromEmail(email, verified) {
  if (!email || !verified) return null;
  const e = String(email).toLowerCase();
  return e === OWNERS.penguin ? 'penguin' : e === OWNERS.bunny ? 'bunny' : null;
}
/* who is asking. `owner` is net.user.owner ('penguin' | 'bunny' | null); characters do not matter */
export const playerActor = user => ({ kind: 'player', uid: (user && user.uid) || null, owner: (user && user.owner) || null, name: (user && user.name) || 'Traveller' });
export const npcActor = name => ({ kind: 'npc', uid: null, owner: null, name: String(name || 'Resident') });
export const guestActor = () => playerActor(null);

export const isOwner = a => !!a && a.kind === 'player' && (a.owner === 'penguin' || a.owner === 'bunny');
export const isRestricted = level => RESTRICTED.indexOf(level) >= 0;
/* may this actor be ON this level at all (walk on it, ride to it, arrive there by any route) */
export const mayBe = (actor, level) => !isRestricted(level) || isOwner(actor);

/* the buttons the lift panel shows for this actor, top of the tower first. Restricted levels are simply not in the list. */
export function floorsFor(actor) {
  const out = [];
  for (let n = ROOF; n >= 0; n--) if (mayBe(actor, n)) out.push({ level: n, label: labelOf(n), name: nameOf(n) });
  return out;
}
/* a destination was requested (lift button, up/down key, API call, teleport...). Always validates; `via` is only for the log. */
export function requestFloor(actor, level, via = 'lift') {
  const n = Number(level);
  if (!Number.isInteger(n) || n < 0 || n >= LEVELS) return { ok: false, reason: 'There is no such floor.', level: n, via };
  if (!mayBe(actor, n)) return { ok: false, reason: nameOf(n) + ' is private.', level: n, via, denied: true };
  return { ok: true, level: n, via };
}
/* the next level up / down that this actor may use, starting from `from` (null = none) */
export function stepFloor(actor, from, dir) {
  for (let n = from + dir; n >= 0 && n < LEVELS; n += dir) if (mayBe(actor, n)) return n;
  return null;
}
/* where a refused actor is put instead (the ground lobby, in front of the lift) */
export const FALLBACK_LEVEL = 0;
