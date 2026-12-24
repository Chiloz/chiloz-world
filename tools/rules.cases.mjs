/* ==========================================================================
   rules.cases.mjs — the test table for database.rules.json (Phase 4 exit check: "rules unit tests pass and are shown").

   Run by two runners that must agree:
     node tools/rulescheck.mjs                        offline interpreter (tools/rulesengine.mjs), works anywhere
     node tools/rules.emulator.test.mjs               the REAL Firebase emulator (needs firebase-tools + Java; run it on your machine)

   A case: { id, who, op, path, value?, db?, expect: 'allow' | 'deny' }
     who   : 'anon' (not signed in) | 'guest' (anonymous sign-in) | 'google' (any other Google account) | 'penguin' | 'bunny' (the two owners)
             | 'penguinNoVerify' (owner email but email_verified false) | 'other' (another signed-in guest with a different uid)
     op    : 'read' | 'set' | 'update' | 'remove'
     value : 'TS' anywhere inside = the server timestamp
   The signed-in user's uid is always UID (and OTHER_UID for 'other'); `db` is the data that exists before the case runs.
   ========================================================================== */
export const UID = 'u1', OTHER_UID = 'u2';
export const EMAILS = { penguin: 'josaphatkychiloz@gmail.com', bunny: 'spikesam019@gmail.com' };

export const USERS = {
  anon: null,
  guest: { uid: UID, token: { firebase: { sign_in_provider: 'anonymous' } } },
  google: { uid: UID, token: { email: 'someone.else@gmail.com', email_verified: true, firebase: { sign_in_provider: 'google.com' } } },
  penguin: { uid: UID, token: { email: EMAILS.penguin, email_verified: true, firebase: { sign_in_provider: 'google.com' } } },
  bunny: { uid: UID, token: { email: EMAILS.bunny, email_verified: true, firebase: { sign_in_provider: 'google.com' } } },
  penguinNoVerify: { uid: UID, token: { email: EMAILS.penguin, email_verified: false, firebase: { sign_in_provider: 'google.com' } } },
  other: { uid: OTHER_UID, token: { firebase: { sign_in_provider: 'anonymous' } } }
};

const prof = (o = {}) => Object.assign({ name: 'Kofi', char: 'penguin-m-01', house: 'home-3', lastX: -120.5, lastZ: 14.2, updatedAt: 'TS' }, o);
const pres = (o = {}) => Object.assign({ x: -1200, z: 140, y: 5, yaw: 120, a: 1, t: 'TS' }, o);
const msg = (o = {}) => Object.assign({ uid: UID, name: 'Kofi', text: 'hello from the market', t: 'TS' }, o);
const world = (o = {}) => Object.assign({ dayMinutes: 24, anchorMs: 1790000000000, anchorHour: 6, anchorDay: 9000 }, o);
const OLD = 1790000000000;

const C = [];
const t = (id, who, op, path, value, expect, db) => C.push({ id, who, op, path, value, expect, db });

/* ---------- root ---------- */
t('root: nobody can read the whole database', 'google', 'read', '/', undefined, 'deny');
t('root: unknown top-level path cannot be written', 'penguin', 'set', '/secrets/x', 'hi', 'deny');
t('root: unknown top-level path cannot be read', 'google', 'read', '/secrets', undefined, 'deny');

/* ---------- players ---------- */
t('players: signed out cannot read profiles', 'anon', 'read', '/players', undefined, 'deny');
t('players: a guest can read profiles', 'guest', 'read', '/players', undefined, 'allow');
t('players: a guest can create their own profile (cast character, ordinary house)', 'guest', 'set', `/players/${UID}`, prof(), 'allow');
t('players: signed out cannot write a profile', 'anon', 'set', `/players/${UID}`, prof(), 'deny');
t("players: cannot write somebody else's profile", 'other', 'set', `/players/${UID}`, prof(), 'deny');
t('players: a guest cannot take the main penguin', 'guest', 'set', `/players/${UID}`, prof({ char: 'main_penguin' }), 'deny');
t('players: a guest cannot take the main bunny', 'guest', 'set', `/players/${UID}`, prof({ char: 'main_bunny' }), 'deny');
t('players: another Google account cannot take the main penguin', 'google', 'set', `/players/${UID}`, prof({ char: 'main_penguin' }), 'deny');
t('players: the penguin owner can take the main penguin', 'penguin', 'set', `/players/${UID}`, prof({ char: 'main_penguin', house: 'main' }), 'allow');
t('players: the penguin owner cannot take the main bunny', 'penguin', 'set', `/players/${UID}`, prof({ char: 'main_bunny' }), 'deny');
t('players: owner email with email_verified=false cannot take the main penguin', 'penguinNoVerify', 'set', `/players/${UID}`, prof({ char: 'main_penguin' }), 'deny');
t('players: the bunny owner can take the main bunny', 'bunny', 'set', `/players/${UID}`, prof({ char: 'main_bunny', house: 'main' }), 'allow');
t('players: the bunny owner cannot take the main penguin', 'bunny', 'set', `/players/${UID}`, prof({ char: 'main_penguin' }), 'deny');
t('players: an owner may still play as a cast character', 'penguin', 'set', `/players/${UID}`, prof({ char: 'bunny-f-15' }), 'allow');
t('players: the Villa (house "main") is refused to a guest', 'guest', 'set', `/players/${UID}`, prof({ house: 'main' }), 'deny');
t('players: the Villa is refused to another Google account', 'google', 'set', `/players/${UID}`, prof({ house: 'main' }), 'deny');
t('players: the Villa is refused when the owner email is not verified', 'penguinNoVerify', 'set', `/players/${UID}`, prof({ house: 'main' }), 'deny');
t('players: the Villa is allowed for the penguin owner', 'penguin', 'set', `/players/${UID}`, prof({ house: 'main' }), 'allow');
t('players: the Villa is allowed for the bunny owner', 'bunny', 'set', `/players/${UID}`, prof({ house: 'main' }), 'allow');
t('players: a cabin is an ordinary house', 'guest', 'set', `/players/${UID}`, prof({ house: 'cabin-11' }), 'allow');
t('players: a three-digit home number is refused', 'guest', 'set', `/players/${UID}`, prof({ house: 'home-123' }), 'deny');
t('players: an invented house name is refused', 'guest', 'set', `/players/${UID}`, prof({ house: 'villa' }), 'deny');
t('players: empty name refused', 'guest', 'set', `/players/${UID}`, prof({ name: '' }), 'deny');
t('players: 20-character name allowed', 'guest', 'set', `/players/${UID}`, prof({ name: 'abcdefghijklmnopqrst' }), 'allow');
t('players: 21-character name refused', 'guest', 'set', `/players/${UID}`, prof({ name: 'abcdefghijklmnopqrstu' }), 'deny');
t('players: a number as a name is refused', 'guest', 'set', `/players/${UID}`, prof({ name: 42 }), 'deny');
t('players: unknown character id refused', 'guest', 'set', `/players/${UID}`, prof({ char: 'dragon' }), 'deny');
t('players: roster number 16 refused', 'guest', 'set', `/players/${UID}`, prof({ char: 'penguin-m-16' }), 'deny');
t('players: roster number 00 refused', 'guest', 'set', `/players/${UID}`, prof({ char: 'bunny-f-00' }), 'deny');
t('players: an extra field is refused', 'guest', 'set', `/players/${UID}`, prof({ admin: true }), 'deny');
t('players: a missing required field is refused', 'guest', 'set', `/players/${UID}`, (() => { const p = prof(); delete p.house; return p; })(), 'deny');
t('players: lastX outside the map refused', 'guest', 'set', `/players/${UID}`, prof({ lastX: 900 }), 'deny');
t('players: an updatedAt far in the future is refused', 'guest', 'set', `/players/${UID}`, prof({ updatedAt: 9999999999999 }), 'deny');
t('players: saving the last position (update) works', 'guest', 'update', `/players/${UID}`, { lastX: 10, lastZ: -20, updatedAt: 'TS' }, 'allow', { players: { [UID]: prof({ updatedAt: OLD }) } });
t('players: a position update cannot smuggle in the Villa', 'guest', 'update', `/players/${UID}`, { house: 'main' }, 'deny', { players: { [UID]: prof({ updatedAt: OLD }) } });
t('players: a guest cannot swap in the main penguin later', 'guest', 'update', `/players/${UID}`, { char: 'main_penguin' }, 'deny', { players: { [UID]: prof({ updatedAt: OLD }) } });
t('players: you may delete your own profile', 'guest', 'remove', `/players/${UID}`, undefined, 'allow', { players: { [UID]: prof({ updatedAt: OLD }) } });
t("players: you may not delete someone else's profile", 'other', 'remove', `/players/${UID}`, undefined, 'deny', { players: { [UID]: prof({ updatedAt: OLD }) } });

/* ---------- private/finale: the message at the end of The Broken Crown ---------- */
const note = (o = {}) => Object.assign({ text: 'only for her', t: 'TS' }, o), NOTE_DB = { private: { finale: { text: 'only for her', t: OLD } } };
for (const [who, rd, wr] of [['anon', 'deny', 'deny'], ['guest', 'deny', 'deny'], ['google', 'deny', 'deny'], ['penguinNoVerify', 'deny', 'deny'], ['bunny', 'allow', 'deny'], ['penguin', 'allow', 'allow']]) {
  t(`private: ${who} reads the message`, who, 'read', '/private/finale', undefined, rd, NOTE_DB);
  t(`private: ${who} writes the message`, who, 'set', '/private/finale', note(), wr, NOTE_DB);
}
t('private: the folder itself is closed, even for the owners', 'penguin', 'read', '/private', undefined, 'deny', NOTE_DB);
t('private: an empty message is refused', 'penguin', 'set', '/private/finale', note({ text: '' }), 'deny');
t('private: a message over 2000 letters is refused', 'penguin', 'set', '/private/finale', note({ text: 'x'.repeat(2001) }), 'deny');
t('private: nothing else fits in there', 'penguin', 'set', '/private/finale', note({ extra: 1 }), 'deny');

/* ---------- presence ---------- */
t('presence: signed out cannot read', 'anon', 'read', '/presence', undefined, 'deny');
t('presence: a guest can read', 'guest', 'read', '/presence', undefined, 'allow');
t('presence: a guest can publish their position', 'guest', 'set', `/presence/${UID}`, pres(), 'allow');
t('presence: signed out cannot publish', 'anon', 'set', `/presence/${UID}`, pres(), 'deny');
t("presence: cannot publish as somebody else", 'other', 'set', `/presence/${UID}`, pres(), 'deny');
t('presence: x beyond the map refused', 'guest', 'set', `/presence/${UID}`, pres({ x: 46100 }), 'deny');
t('presence: z beyond the map refused', 'guest', 'set', `/presence/${UID}`, pres({ z: -46100 }), 'deny');
t('presence: sky-high y refused', 'guest', 'set', `/presence/${UID}`, pres({ y: 10100 }), 'deny');
/* JOKACHI TOWER, floor 24 (the owners' floor): feet y 109.33 m = 1093 dm, tower centre (20, -172) m. Bounds are guarded by tools/towertest.mjs against layout.js. */
const OWN24 = { x: 200, z: -1720, y: 1093 };
t('presence: a guest on the owners\' floor is refused', 'guest', 'set', `/presence/${UID}`, pres(OWN24), 'deny');
t('presence: a signed-in stranger on the owners\' floor is refused', 'google', 'set', `/presence/${UID}`, pres(OWN24), 'deny');
t('presence: an owner with an unverified e-mail on the owners\' floor is refused', 'penguinNoVerify', 'set', `/presence/${UID}`, pres(OWN24), 'deny');
t('presence: Josaphat may be on the owners\' floor', 'penguin', 'set', `/presence/${UID}`, pres(OWN24), 'allow');
t('presence: Corin may be on the owners\' floor', 'bunny', 'set', `/presence/${UID}`, pres(OWN24), 'allow');
t('presence: a guest on floor 23 is fine', 'guest', 'set', `/presence/${UID}`, pres({ x: 200, z: -1720, y: 1048 }), 'allow');
t('presence: a guest on the rooftop is fine', 'guest', 'set', `/presence/${UID}`, pres({ x: 200, z: -1720, y: 1138 }), 'allow');
t('presence: a guest riding the lift past floor 24 is fine (shaft)', 'guest', 'set', `/presence/${UID}`, pres({ x: 180, z: -1750, y: 1093 }), 'allow');
t('presence: a guest high on the tower is accepted (y up to 160 m)', 'guest', 'set', `/presence/${UID}`, pres({ x: 200, z: -1720, y: 1500 }), 'allow');
t('presence: yaw out of range refused', 'guest', 'set', `/presence/${UID}`, pres({ yaw: 400 }), 'deny');
t('presence: action code 29 allowed', 'guest', 'set', `/presence/${UID}`, pres({ a: 29 }), 'allow');
t('presence: animation code 32 refused', 'guest', 'set', `/presence/${UID}`, pres({ a: 32 }), 'deny');
t('presence: a string position refused', 'guest', 'set', `/presence/${UID}`, pres({ x: '12' }), 'deny');
t('presence: a missing field refused', 'guest', 'set', `/presence/${UID}`, (() => { const p = pres(); delete p.yaw; return p; })(), 'deny');
t('presence: an extra field refused', 'guest', 'set', `/presence/${UID}`, pres({ name: 'x' }), 'deny');
t('presence: a timestamp from the future refused', 'guest', 'set', `/presence/${UID}`, pres({ t: 9999999999999 }), 'deny');
t('presence: a guest inside the Villa plot is refused', 'guest', 'set', `/presence/${UID}`, pres({ x: 1870, z: 3380 }), 'deny');
t('presence: another Google account inside the Villa plot is refused', 'google', 'set', `/presence/${UID}`, pres({ x: 1870, z: 3380 }), 'deny');
t('presence: a guest on the plot corner edge is refused', 'guest', 'set', `/presence/${UID}`, pres({ x: 2140, z: 3210 }), 'deny');
t('presence: a guest just outside the plot (gate side) is allowed', 'guest', 'set', `/presence/${UID}`, pres({ x: 2040, z: 3200 }), 'allow');
t('presence: a guest just east of the plot is allowed', 'guest', 'set', `/presence/${UID}`, pres({ x: 2141, z: 3380 }), 'allow');
t('presence: a guest just west of the plot is allowed', 'guest', 'set', `/presence/${UID}`, pres({ x: 1599, z: 3380 }), 'allow');
t('presence: the penguin owner may be inside the Villa plot', 'penguin', 'set', `/presence/${UID}`, pres({ x: 1870, z: 3380, y: 33 }), 'allow');
t('presence: the bunny owner may be inside the Villa plot', 'bunny', 'set', `/presence/${UID}`, pres({ x: 1870, z: 3380, y: 33 }), 'allow');
t('presence: owner email that is not verified is refused inside the plot', 'penguinNoVerify', 'set', `/presence/${UID}`, pres({ x: 1870, z: 3380 }), 'deny');
t('presence: you may remove your own presence (disconnect)', 'guest', 'remove', `/presence/${UID}`, undefined, 'allow', { presence: { [UID]: pres({ t: OLD }) } });
t("presence: you may not remove somebody else's", 'other', 'remove', `/presence/${UID}`, undefined, 'deny', { presence: { [UID]: pres({ t: OLD }) } });

/* ---------- together anywhere (2026-12-24) ---------- */
const ship = (o = {}) => Object.assign({ uid: UID, on: 1, x: 120000, z: -30000, h: 1570, v: 900, w: 0, sl: 80, an: 0, t: 'TS' }, o);
const shipOf = (uid, o = {}) => ({ ships: { sail0: ship(Object.assign({ uid }, o)) } });
const NOW_ = 1800000000000;                                    // the "now" of tools/rulescheck.mjs
t('presence: far out at sea is allowed', 'guest', 'set', `/presence/${UID}`, pres({ x: 43000, z: -30000, y: 0 }), 'allow');
t('presence: on a sky isle is allowed', 'guest', 'set', `/presence/${UID}`, pres({ x: 20000, z: -2500, y: 3400 }), 'allow');
t('presence: 100 m under the sea is allowed', 'guest', 'set', `/presence/${UID}`, pres({ x: 9000, z: 0, y: -1000 }), 'allow');
t('presence: 130 m under the sea is refused', 'guest', 'set', `/presence/${UID}`, pres({ y: -1300 }), 'deny');
t('presence: aboard a ship, with the place on her', 'guest', 'set', `/presence/${UID}`, pres({ s: 'queen', sx: 120, sy: 3780, sz: -2750, j: 1 }), 'allow');
t('presence: aboard without the place on her is refused', 'guest', 'set', `/presence/${UID}`, pres({ s: 'queen' }), 'deny');
t('presence: an unknown ship is refused', 'guest', 'set', `/presence/${UID}`, pres({ s: 'titanic', sx: 0, sy: 0, sz: 0 }), 'deny');
t('presence: friends may not join (j 0) is allowed', 'guest', 'set', `/presence/${UID}`, pres({ j: 0 }), 'allow');
t('presence: j 2 refused', 'guest', 'set', `/presence/${UID}`, pres({ j: 2 }), 'deny');
t('presence: ship fields do not open the Villa', 'guest', 'set', `/presence/${UID}`, pres({ x: 1870, z: 3380, s: 'queen', sx: 0, sy: 0, sz: 0 }), 'deny');
t('presence: ship fields do not open the owners\' floor', 'guest', 'set', `/presence/${UID}`, pres(Object.assign({ s: 'queen', sx: 0, sy: 0, sz: 0 }, OWN24)), 'deny');
t('ships: signed out cannot read', 'anon', 'read', '/ships', undefined, 'deny');
t('ships: a free ship can be taken', 'guest', 'set', '/ships/sail0', ship(), 'allow');
t('ships: signed out cannot take one', 'anon', 'set', '/ships/sail0', ship(), 'deny');
t('ships: not in somebody else\'s name', 'other', 'set', '/ships/sail0', ship(), 'deny');
t('ships: the captain goes on steering', 'guest', 'set', '/ships/sail0', ship({ x: 1 }), 'allow', shipOf(UID, { t: NOW_ - 1000 }));
t('ships: the second one at the wheel is refused', 'other', 'set', '/ships/sail0', ship({ uid: OTHER_UID }), 'deny', shipOf(UID, { t: NOW_ - 1000 }));
t('ships: a wheel that was let go can be taken', 'other', 'set', '/ships/sail0', ship({ uid: OTHER_UID }), 'allow', shipOf(UID, { on: 0, t: NOW_ - 1000 }));
t('ships: a captain silent for 15 s can be relieved', 'other', 'set', '/ships/sail0', ship({ uid: OTHER_UID }), 'allow', shipOf(UID, { t: NOW_ - 16000 }));
t('ships: nobody can remove a ship', 'other', 'remove', '/ships/sail0', undefined, 'deny', shipOf(UID, { on: 0 }));
t('ships: an unknown ship is refused', 'guest', 'set', '/ships/raft', ship(), 'deny');
t('ships: off the chart is refused', 'guest', 'set', '/ships/sail0', ship({ x: 470000 }), 'deny');
t('ships: extra fields refused', 'guest', 'set', '/ships/sail0', ship({ note: 'x' }), 'deny');
t('invites: my own invitation', 'guest', 'set', `/invites/${UID}`, { name: 'Kofi', t: 'TS' }, 'allow');
t('invites: not in somebody else\'s name', 'other', 'set', `/invites/${UID}`, { name: 'Kofi', t: 'TS' }, 'deny');
t('invites: no free text', 'guest', 'set', `/invites/${UID}`, { name: 'Kofi', text: 'hi', t: 'TS' }, 'deny');
t('invites: signed out cannot read', 'anon', 'read', '/invites', undefined, 'deny');

/* ---------- chat ---------- */
t('chat: signed out cannot read', 'anon', 'read', '/chat/town', undefined, 'deny');
t('chat: a guest can read', 'guest', 'read', '/chat/town', undefined, 'allow');
t('chat: a guest can say something', 'guest', 'set', '/chat/town/m1', msg(), 'allow');
t('chat: signed out cannot say anything', 'anon', 'set', '/chat/town/m1', msg(), 'deny');
t('chat: cannot speak as somebody else (uid field)', 'other', 'set', '/chat/town/m1', msg(), 'deny');
t('chat: empty text refused', 'guest', 'set', '/chat/town/m1', msg({ text: '' }), 'deny');
t('chat: 120 characters allowed', 'guest', 'set', '/chat/town/m1', msg({ text: 'x'.repeat(120) }), 'allow');
t('chat: 121 characters refused', 'guest', 'set', '/chat/town/m1', msg({ text: 'x'.repeat(121) }), 'deny');
t('chat: a non-string text refused', 'guest', 'set', '/chat/town/m1', msg({ text: 12345 }), 'deny');
t('chat: a bad zone name refused', 'guest', 'set', '/chat/Bad Zone/m1', msg(), 'deny');
t('chat: an over-long zone name refused', 'guest', 'set', '/chat/abcdefghijklm/m1', msg(), 'deny');
t('chat: a message dated far in the future refused', 'guest', 'set', '/chat/town/m1', msg({ t: 9999999999999 }), 'deny');
t('chat: an extra field refused', 'guest', 'set', '/chat/town/m1', msg({ admin: 1 }), 'deny');
t('chat: a missing name refused', 'guest', 'set', '/chat/town/m1', (() => { const m = msg(); delete m.name; return m; })(), 'deny');
t('chat: you may delete your own message', 'guest', 'remove', '/chat/town/m1', undefined, 'allow', { chat: { town: { m1: msg({ t: OLD }) } } });
t("chat: you may not delete someone else's message", 'other', 'remove', '/chat/town/m1', undefined, 'deny', { chat: { town: { m1: msg({ t: OLD }) } } });
t("chat: you may not overwrite someone else's message", 'other', 'set', '/chat/town/m1', msg({ uid: OTHER_UID }), 'deny', { chat: { town: { m1: msg({ t: OLD }) } } });

/* ---------- world (shared clock) ---------- */
t('world: a guest can read the shared clock', 'guest', 'read', '/world', undefined, 'allow');
t('world: signed out cannot read it', 'anon', 'read', '/world', undefined, 'deny');
t('world: a guest cannot change the day length', 'guest', 'set', '/world', world({ anchorMs: 'TS' }), 'deny');
t('world: another Google account cannot', 'google', 'set', '/world', world({ anchorMs: 'TS' }), 'deny');
t('world: owner email that is not verified cannot', 'penguinNoVerify', 'set', '/world', world({ anchorMs: 'TS' }), 'deny');
t('world: the penguin owner can set the clock', 'penguin', 'set', '/world', world({ anchorMs: 'TS', dayMinutes: 12 }), 'allow');
t('world: the bunny owner can set the clock', 'bunny', 'set', '/world', world({ anchorMs: 'TS', dayMinutes: 48 }), 'allow');
t('world: a day length of 7 minutes is refused', 'penguin', 'set', '/world', world({ anchorMs: 'TS', dayMinutes: 7 }), 'deny');
t('world: anchor hour 24 is refused', 'penguin', 'set', '/world', world({ anchorMs: 'TS', anchorHour: 24 }), 'deny');
t('world: a missing field is refused', 'penguin', 'set', '/world', (() => { const w = world({ anchorMs: 'TS' }); delete w.anchorDay; return w; })(), 'deny');
t('world: an extra field is refused', 'penguin', 'set', '/world', world({ anchorMs: 'TS', note: 'x' }), 'deny');

/* ---------- npcMemory (Phase 5 uses it; the rules are part of the Phase 4 data model) ---------- */
const mem = (o = {}) => Object.assign({ turns: { 0: 'hello', 1: 'hi there' }, t: 'TS' }, o);
t('npcMemory: you can read your own', 'guest', 'read', `/npcMemory/${UID}`, undefined, 'allow');
t("npcMemory: you cannot read someone else's", 'other', 'read', `/npcMemory/${UID}`, undefined, 'deny');
t('npcMemory: you can write your own', 'guest', 'set', `/npcMemory/${UID}/kofi`, mem(), 'allow');
t("npcMemory: you cannot write someone else's", 'other', 'set', `/npcMemory/${UID}/kofi`, mem(), 'deny');
t('npcMemory: nine turns are refused', 'guest', 'set', `/npcMemory/${UID}/kofi`, mem({ turns: { 0: 'a', 1: 'b', 2: 'c', 3: 'd', 4: 'e', 5: 'f', 6: 'g', 7: 'h', 8: 'i' } }), 'deny');
t('npcMemory: a turn over 300 characters is refused', 'guest', 'set', `/npcMemory/${UID}/kofi`, mem({ turns: { 0: 'x'.repeat(301) } }), 'deny');
t('npcMemory: a bad resident id is refused', 'guest', 'set', `/npcMemory/${UID}/Kofi!`, mem(), 'deny');

export const CASES = C;
