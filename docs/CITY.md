# KOPALA City layout (2026-12-05 reorganisation)

One plan, one file: **`public/cityplan.js`**. Everything that stands in the city (game, model bake, audit, lamps, spawn, rules) reads it. Change a number there, run the bake and the audit, done.

## The plan
```
            N   ring road z -228
   +----------------------------------------------+
   | west |  A  | west   JOKACHI TOWER   east |  B  | east  |
   | strip|     | flank   (20,-172)     flank |     | strip |
   |  5   | ave |  3        court         2   | ave |   5   |
   |      |     |   (28 m, paved, people only)|     |       |
   |      |     |        FIN TOWER (20,-92)   |     |       |
   +----------------------------------------------+
            S   ring road z -60
```
* District = the square inside the ring road, centre **(20, -144)** (`CITY_C`); terrain pad x -70..110, z -227..-61; paved plaza to the ring road's inner edge.
* **Avenues A and B** at x = -40 and x = 80 (6.4 m tarmac) run ring road to ring road with rounded T corners (3.2 m), dashed centre lines and **zebra crossings at z -188, -126, -94**.
* **JOKACHI TOWER** (20, -172) and **FIN TOWER** (20, -92) are on one axis; their doors face each other across a 28 m court (no road crosses it: a paved promenade and a stone ring round the tower foot mark the walk). FIN is 11 m off the south road; a 12-14 m passage runs beside each of its wings.
* **15 buildings**, on a common 31 m pitch (z -203, -172, -141, -110, -79) and a common building line, fronts on the avenues, 4 / 4.5 m pavement in front, >= 8 m between neighbours:
  * west strip (faces east): skyBlue, kitLarge, skySand, blockTerrace, kitSmall
  * east strip (faces west): skyBronze, blockOffice, skyTwin, kitMedium, skyTeal
  * west flank (faces west): BOOKS, CAFE, PHARMACY; east flank (faces east): MARKET, TAILOR
  * the third east-flank slot is the minibus rank (`BUS_BAY`): 2 minibuses + 3 cars
  * tall and low alternate down each strip; the shops stand beside the court
* Spawn ("Go city" / N): mid-court (20, -128) facing JOKACHI's door. KOPALA CITY gantry: (20, -56.5) on the same axis.

## What moved, what did not
* Not touched: every GLB, texture, dimension, interior, interaction. FIN TOWER and JOKACHI TOWER are the same models, just stood on the axis (FIN +10 x, -6 z; JOKACHI -4 x, -17 z).
* The three kit buildings are **re-baked** (`tools/glb/packcity.mjs` -> `city_v3.glb` + `city.json`): moved and turned only. `city_v2.glb` is gone (new name because .glb files are cached immutable).
* The 12 code-built buildings use the same boxes/drums/details, authored in a local frame (`at()` in `citytowers.js`) so any lot can turn them to face its street. One fix on the way: the sandstone tower's upper balconies floated 1.7 m off the wall; they now sit on it. The round teal tower's collider is now its real 19 m podium (it was 14 m).
* Old internal streets, the drive ring round the tower and the old bollard line are replaced (flat tarmac: no kerb step against the ring road).
* JOKACHI's database-rules box moved with it: **`firebase deploy --only hosting,database`**. `MAP_MOVED` is 2026-12-05: everyone's saved spot from before is ignored once, so nobody wakes up inside a new building.
* FIN TOWER plaza quest box was on FIN's south side; it is now the court in front of the entrance.

## Tests
* `node tools/cityaudit.mjs [--svg map.svg]`: geometry (no overlaps, gaps, clearances), a flood-fill walkability check on a 0.5 m grid (every front, door, avenue end and ring road reachable, no cut-off pockets, narrowest passage >= 3 m), walk-round of JOKACHI.
* `node tools/citywalktest.mjs [--shots=dir]` (needs Playwright, ~12 min on software GL): the player WALKS with the keyboard through the game's own collision: court -> both doors, circuits of both towers, all 15 fronts, both zebras, both avenues end to end, and is stopped by walls.
* Also updated: `towertest`, `rulescheck` (new tower box).

## Ideas not done (ask first)
* Real kerbs/trees along the avenues (environment phase); NPCs and vehicles on the avenues (the corridors are sized for them: 6.4 m tarmac + 4 m pavements); a pedestrian underpass or bridge is not needed, the zebras do it.
* Building doors on the 12 code-built buildings are visual only (no interiors yet): the lobbies are ready for interior work.
