# Chiloz World — Godot app (test build 0.1)

The downloadable version of Chiloz World, built with **Godot 4.8** (GDScript, **GL Compatibility** renderer so it runs on
laptops like penguin-Linux, Android phones and the web from one project). The web game in `public/` is untouched and still
the live version; Firebase only deploys `public/`, so nothing in this folder goes online by accident.

![overview](docs/overview.png)

## Open it
1. Pull the repo (`git pull` in `~/Documents/chiloz-world`).
2. Godot → Project Manager → **Import** → pick `~/Documents/chiloz-world/godot/project.godot` → Import & Edit.
3. The first open imports the world (about 130 MB of models and textures). On a slow laptop this takes a few minutes, once.
4. Press **F5** (or ▶ top right).

## Controls
| Keyboard + mouse | Phone (touch) |
|---|---|
| Click the game to look around, **Esc** frees the mouse | Left thumb anywhere on the left half = joystick (push far = run) |
| **WASD** / arrows walk, **Shift** run, **Caps Lock** run toggle | Drag on the right half = look |
| **Space** jump, **mouse wheel** zoom | **JUMP** button |
| Hold **T** = fast time (watch sunset/night), **F1** hides the HUD | |
| Buttons on the right teleport to every district | same |

## What is in this build
- **The whole world from the web game**, same coordinates: KOPALA City (JOKACHI Tower, FIN TOWER, 15 buildings, billboards),
  Mini Town and the lane houses, cabins, Daily Cup, Riverdale Mall, Samfya Grand hotel and beach, the park and lake, the Villa,
  the Mountain and the Hollow, roads, sea, lake, stream and pools.
- **560 trees** at the same spots as the web, drawn with MultiMesh (one draw call per grove, far groves switch off).
- **Walkable everywhere**: every solid mesh got a collision body at import (`tools/world_import.gd`), so floors, stairs and walls work.
- **Water shader** (`shaders/water.gdshader`): waves, ripples, fresnel; sea, lake/stream and pools have their own colours.
- **Player**: third-person, run/jump, camera that never goes through walls, a simple animated resident (arms/legs swing with speed).
- **Day and night**: 24-minute days, sun and moon, sky colours, dusk.
- **HUD**: clock, FPS, district buttons, toasts, touch joystick on phones.

## How the world gets here (keep both versions the same Kopala)
The web world is built mostly in code, so it is **baked**: `node tools/godot/exportworld.mjs` opens the web game headless and
writes `godot/world/world_*.glb` (one per district), `trees.json` and `spots.json`. Re-run it whenever the web map changes,
then open the Godot project once so it re-imports. `ONLY=world_city node tools/godot/exportworld.mjs` re-bakes one part.

| File | What |
|---|---|
| `project.godot` | project settings (Compatibility renderer, landscape on phones, icon) |
| `scenes/main.tscn` | the world chunks + trees + player |
| `scenes/player.tscn`, `scripts/player.gd` | the player and camera |
| `scripts/main.gd` | input map, sky, sun/moon, day cycle, spawn, teleports, test hooks |
| `scripts/hud.gd` | interface and touch controls |
| `scripts/trees.gd` | trees from `world/trees.json` + `world/trees_v1.glb` |
| `tools/world_import.gd` | runs on import: collisions + water material |
| `shaders/water.gdshader` | water |

## Test hooks
`godot --path godot -- --spot=beach --hour=18.5 --shot=/tmp/beach.png` starts at a spot and time, saves a screenshot and quits.
`--eye=x,y,z --at=x,y,z` adds a free camera for overview shots.

## Not done yet (next steps, in a sensible order)
1. Real characters (the web residents/avatar) instead of the stand-in body, with walk/run animations.
2. Interiors that stream in (JOKACHI Tower floors, hotel rooms, mall) and doors, lift, stairs logic.
3. Firebase login + the two-email "meet yourself" multiplayer, using the same database as the web.
4. The gameplay systems: interactions (E), dialogue, inventory and kwacha, quests and the Atlas (port of the JS modules).
5. Street lights at night, sounds from `public/assets/audio`, swimming.
6. Export presets: Linux AppImage, Windows .exe, Android APK, Web; the in-game updater (.pck patches + version.json).
7. Performance pass for weak laptops/phones (settings menu, smaller textures, fewer trees on Low).
