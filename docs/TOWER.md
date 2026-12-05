# JOKACHI TOWER (integration, 2026-12-03)

Package: `incoming/JOKACHI_TOWER_ASSET/` (kept as supplied). Baked for the game by `python3 tools/towerbake.py` into `public/assets/models/jokachi-tower/` (immutable `_v1` names).

**Where (moved 2026-12-05, see docs/CITY.md): world (20, -172); originally (24, -155).**   entrance faces south onto the court in front of FIN TOWER (FIN's entrance faces north: the two doors face each other). City pad grown to x -64..104, z -222..-66 (`layout.js` CITY_PAD, JOKACHI_TOWER), paved by townplan. Moved to make room (citytowers.js `moved()`): teal tower, blue office block, twin slabs, pharmacy, tailor. The KOPALA CITY gantry now stands south of FIN on the south road. Teleport (N / Go city) lands on the court at (24, -113.5) facing the door, clear of FIN's footprint.

**Code:** `jokachitower.js` (runtime), `towercol.js` (pure collision), `toweraccess.js` (pure access rules), `tools/towertest.mjs` (128 checks), rules in `database.rules.json` (+ cases in `tools/rules.cases.mjs`).

**Streaming:** exterior LOD0 <160 m, LOD1 <380 m, LOD2 beyond (loaded on demand, one drawn). Levels: only the one you are on, +-1 and the lift's destination (+-1); ground+1 when within 120 m; all released after 2.5 s once not wanted. Level 24's model is never loaded for a refused actor.

**Collision:** baked per level: wall segments with height ranges + standable triangles; exact, a few KB per level; missing level = solid.

**Lift/stairs:** physical car (8 m/s max), panel built per actor (`floorsFor`), call button on every landing, E/Q or panel while riding. Stairs are walked; doors open automatically. Roof stair door is locked for anyone who may not use floor 24.

**Owners' floor (24):** only the penguin (Josaphat) and bunny (Corin) ACCOUNTS (verified e-mail, `OWNERS` in firebase-config.js), whichever character they play. For everyone else: no button, `requestFloor` refuses, no surfaces/stairs/model, eviction to the lobby if found there, presence writes refused by the database rules. NPCs are never owners.

**Not done on purpose:** no rooms designed or furnished, supplied models untouched.
**Known limits:** the lift car is client-local (other players see you ride via your published y); signed-out/solo play has no owner, so floor 24 is closed there; NPCs do not visit the tower yet (navgrid treats the footprint as solid).
**Deploy:** `git pull && firebase deploy --only hosting,database` (the rules changed).
