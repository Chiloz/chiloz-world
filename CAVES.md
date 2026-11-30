# The caves under the mountain

2026-11-30: the three mouths now sit on ledges of the new mountain (`CAVE_SITES` in `wilds.js`). A fourth, secret room (BEHIND THE FALLS, `secret: true` in `cavemaps.js`) has no visible mouth: swim straight into the waterfall.

Three caves, four rooms each. Walk into a mouth on the mountain, the screen fades, you are underground. A glowing arch (first room and deepest room) brings you back.

| Cave | Rooms |
|---|---|
| 1 The Crystal Throat | Webbed Gate, Glowworm Gallery, Crystal Cathedral, Mirror Pool |
| 2 The Buried City | Broken Gate, Hall of Columns, Library of Dust, Stag King's Hall |
| 3 The Maw | Bone Throat, Forgotten Cells, Rotting Garden, Heart of the Mountain |

## Files
- `public/cavemaps.js`: floor plans (rectangles on a 2 m grid) and each room's colours, fog, line of text, sounds and `dress()` function (what stands in it).
- `public/underworld.js`: builds the rock, props, lights, collisions, entry and exit. Darkness is set by `AMBIENT`, `TORCH`, `LAMPS`, `MIST` at the top.
- `public/cavesounds.js`: synthesised sounds.
- `public/assets/models/caves_v1.{json,bin}`: props from Quaternius' CC0 Modular Dungeon and Ultimate Modular Ruins packs, made with `python3 tools/packcaves.py <Dungeon/OBJ> <Ruins/OBJ>`. If the content changes, rename to `_v2` (these files are cached for a long time).

## Add a room
Add a rectangle and a corridor to the plan, add a room entry with a `dress()`, then run `node tools/wildstest.mjs` (it checks every room is connected).

## Console
`meadow.caves.enter(0..2)`, `meadow.caves.leave()`, `meadow.caves.info()`.

The underworld is its own scene below the ground, so the mountain never has to grow to fit more cave.
