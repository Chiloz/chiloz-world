# Adding caves to the mountain

Three cave sites are ready (`CAVE_SITES` in `public/wilds.js`): a flat ledge beside the trail, a rock face, a boulder seal and a sign. They are sealed in the live game.

Site frame: `u` = along the face, `v` = into the mountain (0 at the trail, face at `CAVE_DEPTH` = 7 m), ledge height `c.y`. Convert with `caveToWorld(c, u, v)` / `caveLocal(c, x, z)`.
Mouth size: `MOUTH` in `public/caves.js` (3.4 m wide, 3 m high).

To open one:

1. Build the interior as a `THREE.Group` in world coordinates (walls, ceiling, floor). It must line the whole tunnel: the ground is only a surface, so without walls you see out through the back faces.
2. `caves.register('cave-1', { group, floorAt(x, z, feetY), colliders })`. `floorAt` returns the floor height inside the cave, or `null` outside it (and when `feetY` is far above it, so someone walking over the top is not pulled down).
3. `caves.open('cave-1')`. This removes the boulders and their collider, cuts the hole in the rock face (terrain shader) and shows the interior. Try it now from the console: `meadow.caves.open('cave-1')`.
4. Change the sign text in `mountain.js`.

Notes: `floorAt` is asked before the terrain, so a tunnel can run under the mountain. The steep-slope block is skipped inside a cave floor. Wall colliders are 2D boxes, so keep tunnels from passing under the walkable trail, or give them height ranges the way the mall does (`blockedAt`). A new site needs one more entry in the `CAVE_SITES` array; the shader sizes itself from it.
