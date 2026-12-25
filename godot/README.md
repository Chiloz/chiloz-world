# Chiloz World — Godot app (0.9: G7 downloads and updates)

The downloadable version of Chiloz World, built with **Godot 4.8** (GDScript, **GL Compatibility** renderer so it runs on
laptops like penguin-Linux, Android phones and the web from one project). The web game in `public/` is untouched and still
the live version; Firebase only deploys `public/`, so nothing in this folder goes online by accident.

![overview](docs/overview.png)

## Open it
1. Pull the repo (`git pull` in `~/Documents/02_Personal_Projects/Chiloz World/chiloz-world`).
2. Godot → Project Manager → **Import** → pick `~/Documents/02_Personal_Projects/Chiloz World/chiloz-world/godot/project.godot` → Import & Edit.
3. The first open imports the world (about 130 MB of models and textures). On a slow laptop this takes a few minutes, once.
4. Press **F5** (or ▶ top right).

## Controls
| Keyboard + mouse | Phone (touch) |
|---|---|
| Click the game to look around, **Esc** frees the mouse | Left thumb anywhere on the left half = joystick (push far = run) |
| **WASD** / arrows walk, **Shift** run, **Caps Lock** run toggle | Drag on the right half = look |
| **Space** jump, **mouse wheel** zoom | **JUMP** button |
| In water: **Space** swim up, **C** / **Ctrl** dive, look down + **W** to swim down | **UP** (hold) and **DIVE** (hold) |
| Hold **T** = fast time (watch sunset/night), **F1** hides the HUD | |
| **M** or the yellow **TRAVEL** button (top right) opens the Travel popup | **TRAVEL** button |
| **Esc** closes any open panel | the round **×** |
| **F2** or the sun-and-cloud button (top bar) = TIME & WEATHER switcher (testing; admins only once live) | the same button |
| At the ship's wheel: **W/S** sails, **A/D** turn, **Space** or **B** brake, **E** let go (she keeps going) | joystick, hold **BRAKE** |
| **V** eye view / follow view (or zoom the wheel all the way in) | the eye button (top bar) |
| **L** torch | the torch button (top bar) |

## What is in this build
- **The whole world from the web game**, same coordinates: KOPALA City (JOKACHI Tower, FIN TOWER, 15 buildings, billboards),
  Mini Town and the lane houses, cabins, Daily Cup, Riverdale Mall, Samfya Grand hotel and beach, the park and lake, the Villa,
  the Mountain and the Hollow, roads, sea, lake, stream and pools.
- **560 trees** at the same spots as the web, drawn with MultiMesh (one draw call per grove, far groves switch off).
- **Walkable everywhere**: every solid mesh got a collision body at import (`tools/world_import.gd`), so floors, stairs and walls work.
- **Water shader** (`shaders/water.gdshader`): see "Atmosphere (G11)" (refraction, depth, foam, storms, deep sea).
- **Player**: third-person, run/jump, camera that never goes through walls, a simple animated resident (arms/legs swing with speed).
- **Day and night**: 24-minute days, sun and moon, sky colours, dusk.
- **HUD**: clock, FPS, a Travel popup for every district, toasts, touch joystick on phones.

## Jumping, eye view, torch, two ships, island social life (2026-12-19 late)
Josaphat's next list: natural jumping (the Cloud Steps were too hard), an umbrella in the way to the ship, the rope signs
always showing, a first-person eye view, a second ship, nights too dark / a torch, and the mini people on every island
dating, playing, fighting (blood on one island he has in mind), kissing, hugging and fishing.
- **Jumping** (`player.gd`): a proper platformer arc: 1.5 m high, 0.4 s up, falls 1.45x faster than it rises, air control
  8 (was 3), coyote time 0.13 s, jump buffer 0.14 s, keyboard tap = small hop / hold = full jump (phones always full),
  terminal speed 52 m/s. Cloud Steps gaps ~10 % shorter and the narrow blocks 0.4 m wider (`isle_life.gd` STEPS).
- **Pier** moved to z -31.5 (`opensea.gd` PIER_Z, `world/spots.json`): the web-baked umbrella + loungers at z -22 stood
  in front of it.
- **Rope signs** show only when you are within ~4 m (`skyisles.gd` `_near_only`, by the player's distance).
- **Eye view** (`player.gd` `set_first_person`): V, the eye button, or zoom all the way in; body still casts its shadow.
- **Two ships**: The Penguin (north side of the pier) and The Bunny (south side, blue-tinted), names on the sterns.
  `opensea.ships`; `opensea.ship` stays The Penguin; `opensea.cur` = the one you're on / nearest (offers, dolphins,
  escort sharks, rope down use it). Ships won't sail into each other.
- **Nights** lighter (`sky.gd`: night ambient 0.5 + moon, was 0.32; colour lighter; moonlight 0.18 + 0.6 x moon) and a
  **torch** (`scripts/life/torch.gd`, L / torch button: a spot beam where you look + a glow at your feet; shadows only
  when Settings shadows are on; a one-time hint when night falls). New icons ic_eye / ic_torch (`makeuikit.py`).
- **Island social life** (`scripts/sea/isle_social.gd`, ticked by `isle_life.gd`): dates (walk to the edge, sit side by
  side, hearts; couples Mwila+Chanda, Bupe+Mutale, Natasha+Zib), hugs, kisses, tag, fights (punches/kicks, knockback,
  the loser falls and gets up), and sky-fishing at the edge (rod + line, fish fly up out of the clouds). Name tags say
  what they're doing; talking to someone pauses them. **Blood**: `"blood": true` on an island in
  `world/floating_islands/islands.json` makes its fights spray blood (dust everywhere else). Every future island gets
  all of this for free.
- Tests: skytest 58/58, seatest 44/44, isletest 42/42, g7atmos 85/85, g6 32/32, g4 35/35, g5 42/42 (mock).

## Sky, clouds, island water, sea life, ship (2026-12-19 night, released as 0.10.5)
Josaphat's list (chat, with Airie's 9 clouds as `cloud_fix_pack.zip`): bring the time switcher back, beautiful clouds, the
island's water is fake, the island must be IN the clouds, sharks and fish in the ocean, the ship keeps going when you let go
of the wheel (only the wind changes that), brakes.
- **TIME & WEATHER** (`scripts/ui/timepanel.gd`, F2 / top-bar button): hour slider, Dawn/Morning/Noon/Golden hour/Sunset/
  Dusk/Night/Midnight, Pause/1x/10x/60x, Auto/Clear/Cloudy/Rain/Storm, "Back to the world clock". Online it only changes
  your own screen (`main.clock_local`, `main.clock_speed`). **Going live:** set `OPEN_TO_ALL := false` in timepanel.gd and
  only the owner accounts (`Net.user.owner`, the verified owner emails) see it.
- **3D clouds** (`scripts/atmos/cloudbanks.gd`, `shaders/cloudmesh.gdshader`, models `world/clouds/*.glb` from the fix pack,
  imported without generated LODs/shadow meshes because they carry their own 3 LODs): sky clouds on a 600 m grid that moves
  with the wind (count follows the weather), and a cloud bank around every sky isle (16 towering clouds around it, 14 flat
  ones below it, 7 wisps at its height, slowly turning). Lit by the real sun/moon/weather (atmos globals), own haze, fluffy
  dithered edges, fades when the camera flies into one. Switch: Settings > Atmosphere > "3D clouds" (`cloud_banks`, off on Low).
  The pack's own Cloud.gd/CloudField.gd/cloud.gdshader and the fixer are kept in `incoming/clouds/` (fixer also in
  `tools/godot/fix_clouds.py`).
- **Sky isles raised 120 m** (SLOTS now 300-400 m up) so each hangs inside its bank.
- **Island water** (`scripts/sea/isle_water.gd`, `shaders/isle_stream.gdshader`): streams get a flow map (downhill + toward
  the falls, in UV2), refraction, depth colour, sky reflections, bank foam, rapids, rain rings; falls use the world's
  waterfall shader and fray into mist in mid-air (`waterfall.gdshader` new `end_y`/`end_fade`, default off). Works for any
  island whose meshes are named *water*/*stream*/*fall*.
- **Sea life** (`sealife.gd`): open-sea fish schools 1.6-4 m down on a 150 m grid, fish leaping near you, 6 shark patrols
  with fins out, 2 sharks under every sky-isle buoy, 2 that circle your ship 450 m+ out.
- **Ship** (`ship.gd`): letting go keeps sails, speed and course; wind adds/removes way and drifts her (head wind pushes
  back, cross wind sideways); Space/B (phone BRAKE) brakes without dropping sails; "Drop anchor" on deck; leaving the ship
  (ashore / diving off) anchors her so she doesn't sail off without you.
- Test: `--skytest` (36 checks). Screenshots: `--skydemo=sky|approach|bank|top|stream|fall|sharks|time [--hour=h]
  [--weather=clear|cloudy|rain|storm] --shot=x.png --shotframes=999999`; pass `--noupdate` so a staged patch isn't mounted.

## Sky isle life + new interface (2026-12-19, released as 0.10.4)
Josaphat's Kenney packs (all **CC0**, credits in `kenney/LICENSE.md`) put to work. Test `--isletest` (42/42), screenshots
`docs/ui/`.

| What | Where | Notes |
|---|---|---|
| Interface look | `scripts/ui/uikit.gd` | One Theme on the HUD root: navy glass panels with a gold edge, buttons that sink when pressed, Kenney yellow keys for main actions (`theme_type_variation = "PrimaryButton"`), Kenney check boxes, Kenney Future font for titles, our own toggle switches / slider knob / icons in `ui/kit/` (drawn by `tools/godot/makeuikit.py`, cairo). Variations: `PrimaryButton`, `TabButton`, `SegButton`, `IconButton`. |
| Travel | `hud.gd _build_travel` | The column of 11 place buttons is gone. Yellow **TRAVEL** button top right (or **M**) opens a popup: one card per place with a colour per group and one line about it, "Back to where I was" after a trip, and **Sky isles you found** (puts you at the island's rope buoy). Fades instead of a hard cut. |
| Settings | `hud.gd _build_settings` | Tabbed: Graphics, Atmosphere, Sound, Player (character, residents, a controls list), Updates. Quality Low/Medium/High always in the title row. Every on/off is a switch, every row a card with a short help line. Same `_rows` keys as before. **Esc** closes Settings, Travel and the lift panel. Panels pop in and play the Kenney UI sounds (`sound.gd KENNEY_UI`: click, switch, open). |
| Island residents | `scripts/sea/isle_life.gd` | 8 Kenney Mini Characters with names (Sky Keeper Bwalya, Mwila, Chanda, Bupe, Mutale, Natasha, Bolt the robot, Zib the alien), name tags, idle/walk animations, stroll between open spots on the island (sampled by rays, never off the edge). E "Talk to ..." (they face you, nod, a line each time). |
| Pets | same | Kenney Cube Pets: Bunny (Penguin always follows her), Bingo the dog (follows you for 25 s after a pat), Shushu the cat, Kasuku the parrot, Nkoko the chick. E "Pet ..." = happy animation + hearts. |
| Cloud Steps | same | 11 Kenney Platformer blocks off the island's edge (two move: one side to side, one up and down), a coin on each, up to a Kenney Mini Arena platform (columns, banners, statue, trophy with your best time, **sky chest**: K30 + K5 per coin, once a day, saved in `user://chiloz/<slot>/skyisles.json`, a spring home). The clock starts on the first block; fall and the Sky Keeper's net puts you back. Any new island gets all this by itself. |
| Loading | `skyisles.gd` | The ~30 small Kenney files are asked for in the background together with the first island; nothing is loaded at the start. Settings > Atmosphere "People and pets on sky isles" (`isle_life`) turns residents and pets off; the course stays. |

Not used yet (kept for later): `kenney/characters` aids/wheelchairs/weapons, most Platformer and Arena pieces, and the
Retro Textures (Liminal) pack (`incoming/kenney/retro-textures-liminal`, textures for a future indoor/backrooms area).

## The open sea (2026-12-19, not released yet)
Everything past Samfya Beach you reach by ship or by diving. Code in `scripts/sea/`, test `--seatest` (44/44),
screenshots `docs/sea/`.

| What | Where | Notes |
|---|---|---|
| Wet sand fix | `shaders/sand.gdshaderinc` | The wet band was upside down (`1.0 - smoothstep`): wet far inland, dry at the water. Now soaked where waves wash up, damp a few metres above, dry beyond. |
| Far ocean | `scripts/sea/opensea.gd` | The sea now reaches 4.6 km out and 4.6 km north/south (3 planes with the sea's own material, swimmable via `water.gd add_body`). Seabed continues from 55 m down to ~64 m; a seamount (top ~20 m) under every sky slot. Far floor is only drawn under water (`deepwater.deep_meshes`). |
| Samfya Pier | `opensea.gd _pier` | 78 m wooden pier at z = -22 (`shaders/planks.gdshader`, no texture), ramp, posts, rails, two lanterns lit at night, sign. Spot `pier` + HUD place "Samfya Pier". |
| The ship | `scripts/sea/ship.gd` | Josaphat's `pirate-ship.glb` at x12 (hull ~17 m, deck 2.4 m above the sea, draft ~2.4 m). AnimatableBody3D, so you ride the deck. E "Board the ship" at the pier end / "Climb aboard" from the water; "Take the helm" at the wheel (added, the model has none): W/S sails, A/D turn, E let go (anchors), Shift+E "Sail home". 16 m/s max. Can't go into < 38 m from shore, past the land's end (|z| > 600 inside 440 m), or past x 4300 / |z| 3000. Not shared online yet. |
| Floating islands | `scripts/sea/skyisles.gd`, `world/floating_islands/` | **Every .glb in that folder is an island** (next free of 12 SLOTS, 1.8-3.8 km out, 180-280 m up; `islands.json` names/places one). Streamed: read in the background only within 1350 m of the camera, faded in, freed past 1800 m. A buoy + rope under each: "Climb the sky rope" / "Slide down the rope" (back onto the ship if near). If an island's own collision is missing (Gemini's `Island-colonly` came through empty) the rock + ground meshes get a trimesh. |
| Reef base | `opensea.gd _reef_*`, `world/sea/reef_base.glb` | Josaphat's underwater-reef-base.glb (domes, tubes, kelp, corals) on a flat 200 m square of seabed at (572, -54, 200) (`deepwater.REEF`). Loaded in the background within 420 m when under water / on the ship, freed past 650 m. Its own flat "Ground" and static manta/shark are hidden; corals, rocks and kelp are snapped to the seabed; 6 lamps get lights; near it the water is lit (`reef_glow`, `sky.gd`, `water.gd`). Domes and tubes have collision. |
| Seabed detail | `opensea.gd _seabed_decor`, `world/sea/*_tile.glb`, `sea_arch.glb` | His 5 seabed tiles (were KHR_mesh_quantization, which Godot can't import: dequantized with gltf-transform). Baked to one mesh per tile, 420 instances in 4 MultiMeshes + 8 sea arches with collision. Setting `sea_decor`. |
| Sea life | `scripts/sea/sealife.gd`, `life/sea/*.fbx` | Quaternius Animated Fish Pack (CC0): reef fish schools, mantas over the reef base, sharks in the deep, a whale on the open sea that surfaces, dolphins racing the ship's bow. Only made near you. Setting `sea_life`. |
| Swimmers' edge | `scripts/life/water.gd` | `BOUNDARY` 210 -> 420 m (divers can reach the reef base). Out on the open sea, next to your ship there is no current; far from it the current takes you back to the ship, and rescues put you on deck. |
| View at sea | `opensea.gd _process`, `sky.gd open_sea` | Past ~300 m out the camera sees at least 1.75 km and the haze thins (even on Low), so islands can be spotted. |

## Play-test 1 fixes (after 0.10.1, not released yet)
Josaphat's first play-test of the G11 build: ten bugs and two decisions. Full report with causes, sound sources and
licences, FPS and screenshots: `REPORT_PLAYTEST1.md` at the repo root.

| What | Where | How it works |
|---|---|---|
| Renderer | `project.godot`, `scripts/settings.gd` | **Forward+ by default** with `rendering_device/fallback_to_opengl3` (no Vulkan/D3D12 → Compatibility). A watchdog thread restarts on Compatibility if the world has not started in 90 s (old GPUs such as the HD 400 here have Vulkan but hang on Forward+). SSAO, volumetric fog and SSR (new switch) on Forward+. |
| Deep ocean | `scripts/life/water.gd`, `scripts/atmos/deepwater.gd` | Swim mode at any depth (`surface_at` reaches all the way up). Seabed to 440 m. Current pushes walkers too. Safety net: below the seabed, lake bed, pool floor or −70 m → fade, back on the beach. World floor at −72 m. Capped darkness + a soft light around you. |
| Pools | `deepwater.gd` `_pool_walls`/`_pool_extras`, `scripts/player.gd` `_try_ledge` | Solid box walls. Push into any edge (or jump) to climb out. Swim up onto underwater steps. Villa corner steps and a ladder at each deep end. The hotel pool keeps its beach-entry ramp. |
| Villa | `tools/world_import.gd` `_is_decal`, `scripts/life/aquarium.gd`, `main.gd` `_villa_sign` | See-through light decals get no collision (the back door's invisible wall). The aquarium's floor light patch is no longer water. The tank has water, bubbles and fish. Stair step-up ignores the glass rail. "🔒 PRIVATE" boards for signed-in non-owners. |
| Waterfalls | `scripts/atmos/waterfall.gd`, `shaders/waterfall.gdshader`, `shaders/fall_foam.gdshader` | Flowing water with foam streaks and a white churn, a foam ring on the lake, mist and spray. A recorded roar, loud up close. Switch: `falls_fx`. |
| Rain under roofs | `scripts/atmos/rain.gd` `_roofs`, `shaders/rain.gdshader` | A 64 × 64 height map of the first surface seen from the sky around the camera. Drops below it are hidden. Rain is quieter and muffled indoors. |
| Samfya Beach | `scripts/atmos/beach.gd`, `shaders/sand.gdshader`, `textures/sand/` | A ~40 m sand skin over the ground along the whole coast (holes over paving and paths). CC0 PBR sand, a wet band that moves with the waves, footprints that fade in 60 s. Switches: `beach_sand` (off on Low), `footprints`. |
| Swimming | `scripts/atmos/swimfx.gd`, `shaders/swim_ring.gdshader` | Jump-in splash and crown ring, spray and ripples on each stroke, a foam wake, drips when you climb out. Swimming on with a level view drifts you up to the surface. Switch: `swim_fx`. |
| Sounds | `audio/sfx`, `audio/CREDITS.md`, `tools/godot/cut_sfx_playtest.py`, `tools/audio_decode.gd` | Recorded CC0 grass (quieter, crunchier), sand, wet sand, puddle, wet pavement, strokes, drips, big splash, waterfall roar. |

Probes: `--oceanprobe`, `--villaprobe`, `--poolprobe` (headless, print `[ocean]` / `[villa]` / `[pool]` lines). New tour
shots: `pt_*` in `tools/bench.gd` (e.g. `--tour=dir --tourshots=pt_waterfall,pt_beach`). On this laptop pass
`--rendering-method gl_compatibility` to `godot` for tours and benches (Forward+ hangs on the HD 400).

## Atmosphere (G11, after 0.10.1, not released yet)
Real sky, weather, wind, deep water and footsteps. Report with screenshots and FPS: `REPORT_ATMOSPHERE.md` at the repo root.

| What | Where | How it works |
|---|---|---|
| Sky | `scripts/atmos/sky.gd`, `shaders/sky.gdshader`, `shaders/atmos.gdshaderinc` | The sun follows Kopala's real path (latitude 13° S) and drives the main light and shadows. The moon has phases (29.5-day cycle from the shared clock) and soft blue moonlight that casts shadows when the sun is down. Stars, Milky Way, sunrise/sunset colours and wind-blown clouds. AgX tonemapping, glow, haze at dawn/dusk and in storms. |
| Shared clock | `Net.world_game_hours()`, `main.game_hours()` | Unbounded game hours from the server clock (offline: day × 24 + hour). Sky, moon and weather all read it, so everyone online sees the same thing. |
| Weather | `scripts/atmos/weather.gd` | Clear / cloudy / rain / storm. Each 3-game-hour spell is picked by a hash of the clock (42/28/18/12 %, a storm is always preceded by cloud) and blended over 45 minutes. One global wind (direction, strength, gusts) that is stronger in storms. Wet ground (darker, shinier materials), lightning with a bolt and delayed thunder, rain sounds, a quiet storm gust bed (outdoors only, ≤ 12 % volume). |
| Rain | `scripts/atmos/rain.gd`, `shaders/rain.gdshader`, `shaders/splash.gdshader` | 7000 GPU streaks around the camera, slanted by the wind; 260 splashes and ripples placed by raycasts on the ground and water. |
| Global shader values | `project.godot` `[shader_globals]` | `atm_sun_dir`, `atm_moon_dir`, `atm_sun_col`, `atm_cloud`, `atm_storm`, `atm_flash`, `atm_wind`, `atm_wind_off`, `atm_rain`, `atm_wet`, `atm_moon_phase`, `atm_player`. Any shader can include `atmos.gdshaderinc`. |
| Water | `shaders/water.gdshader` (Best/Good), `shaders/water_simple.gdshader` (Simple), `scripts/life/water.gd` | Gerstner waves that grow with wind and storms (calm near the beach), refraction, depth colour (absorption per sea/lake/stream/pool), shore foam and whitecaps, sky reflections from the same sky, sun/moon glints, rain rings, Snell's window from below. `wave_at()` keeps swimming on the moving surface. |
| Deep water | `scripts/atmos/deepwater.gd`, `shaders/seabed.gdshader`, `tools/world_import.gd` DEEP_CUTS | Sea: sand slope → reef (~6–9 m, 700 rocks) → drop-off to ~42 m at 118 m out → ~55 m. The deep seabed is only drawn while you are under the sea. Park lake ~7.7 m bowl, hotel pool 1.2 → 3.2 m, Villa pool 1.3 → 2.7 m. Caustics in the shallows. |
| Under water | `shaders/underwater.gdshader` | Darker, bluer and foggier with depth, light rays near the surface, a slight wobble. |
| Safety | `water.gd` `_safety()` | Under the ground (ground above, nothing below for 1.2 s) → back to the nearest shore (`rescues`). 210 m past the beach a current pushes you back (`pushes`). |
| Wind on trees and flags | `shaders/foliage.gdshader` (via `scripts/trees.gd`), `scripts/atmos/flags.gd`, `shaders/flag.gdshader` | All 560 trees bend and flutter with the wind. Two lifeguard flags on Samfya Beach stream downwind. |
| Footsteps | `scripts/character.gd` `stepped`, `scripts/sound/sound.gd` | A step plays when a foot lands in the walk animation, for you, the residents and other players (3D, within 20 m). Surfaces: grass, sand (Samfya Beach), tar, concrete, indoor floor, wood, shallow water, puddles on wet hard ground. |
| Settings | `scripts/settings.gd`, `scripts/hud.gd` "Atmosphere" card | A switch for every effect (clouds, water quality, rain drops, weather, lightning, splashes, wet ground, tree sway, stars, sky reflections, glow, haze, moon shadows, underwater rays/caustics, SSAO, volumetric fog), with per-preset defaults. **Renderer**: Forward+ (default since play-test 1: adds SSAO, volumetric fog, SSR) or Compatibility. It is written to `user://renderer.cfg` (`application/config/project_settings_override`) and applies after a restart. If a Forward+ start never reaches 20 s of play, the next start goes back to Compatibility by itself. |

Test: `godot --headless --path godot -- --g7atmos` (57 checks, plus 28 for play-test 1 = 85). Tools: `--bench [--quality=high] [--benchout=file]` (FPS at
4 spots), `--tour=dir [--tourshots=a,b]` (screenshots), `--waterprobe` (water depths), `--moonphase=0..1`, and
`godot --headless --path godot res://tools/parse_check.tscn` (loads every script with the autoloads, unlike `--check-only`).
Test and bench runs never write the player's settings file (`Settings.keep`).
`--bench` never writes a save either (since 2026-12-24), but other tests do: give them their own data folder (`XDG_DATA_HOME=/some/folder godot ...`).
Bench options: `--benchquick` (3 s a spot), `--benchspots=a,b`, `--benchshots=/dir` (a picture of every spot, same camera), `--benchtry=a,b` (one change
at a time against its own "as it is", measured before and after it), `--benchwalk`. It ends itself hard, so exit code 137 is normal.
Run from source, the game no longer lays an installed update over your code; `--withpatch` does it on purpose (`scripts/update/boot.gd`).
`scripts/beat.gd`: work once per picture instead of in every physics step, for things far away. After changing `tools/world_import.gd` or
`tools/character_import.gd` run `bash tools/godot/freshworld.sh` and the import (it stamps the world and the characters).

## App icon (0.10.0)
![app icon](../tools/brand/chiloz-world-app-icon-1024.png)
The word logo can't be read at taskbar size, so the app icon is a monogram made from the logo itself
(`tools/godot/makeicon.py`): the big blue **C** wearing the gold crown, with the gold orbit ring, on a deep-blue rounded tile
with a thin gold rim. It is the window/taskbar icon (`icon.png`, also set at start by the loader), embedded in the Windows
`.exe` (`ui/icon/app_icon.ico`, `modify_resources` on: Godot 4.8 writes the icon itself, no rcedit needed), the Android
launcher icon (legacy 192 + adaptive foreground/background/monochrome layers), and on Linux the game adds itself to the
applications menu on first start (`~/.local/share/applications/chiloz-world.desktop` + the icon, `StartupWMClass=Chiloz World`).
**Since 0.10.1 Linux gets a `.deb`** (`ChilozWorld-Linux.deb`, built by `release.sh` with `dpkg-deb`): double-click → Install
Package → Chiloz World is in the applications menu with its icon (installs to `/opt/chiloz-world`, `chiloz-world` command,
hicolor icons 16-512). The zip stays for other Linux systems; a zip copy removes its own menu entry once the .deb is installed.
The Godot boot splash is gone: the first thing on screen is the loading-screen artwork (`ui/boot_splash.png`).

## Loading screen (0.9.1, start of G8)
`scenes/main.tscn` is now the loading screen (`scripts/ui/loader.gd`, art in `ui/loader/` copied from `public/loader/`); the
game itself moved to `scenes/game.tscn`. The loader paints the artwork at once, loads the game on a background thread with
REAL progress (load 0-75 %, building the world 75-85 %, the game setting up water/lamps/animals/sound 85-100 %), keeps
covering it until the first real picture is ready, then fades into KOPALA. Same look as the web loader: drifting scenery,
sun glow, sparkling sea, seagulls, the airship with its thruster, floating motes, the logo dropping in with a shine sweep,
"Play • Explore • Connect", the glowing bar, tips every 5 s, version in the corner. It shipped as patch 0.9.1 (a patch can
replace main.tscn; it could not change the main-scene setting). `--loadershot=/tmp/x.png --loaderat=64` saves a picture.
![loading screen](docs/g8_loader.png)

## Downloads and updates (0.9, phase G7)
People get the app from **https://chiloz-world.web.app/download** (`public/download.html`): it picks the right button for the
device (Windows, Linux, Android; iPhone/Mac go to the browser game), shows sizes and what's new, and needs no redeploy for a
new release because it reads the update feed. The files themselves live on **GitHub Releases of the public repo
`Chiloz/chiloz-world-releases`** (free, no download limit; the code stays private here). Firebase Spark would allow only
~360 MB of downloads a day, about two players.

| | |
|---|---|
| `export_presets.cfg` | Linux x86_64, Windows x86_64 (zip: exe + pck), Android arm64 APK (`com.jokachi.chilozworld`, landscape, internet) |
| `tools/godot/release.sh` | build everything + the feed; `--patch` for a small update; `--publish` uploads with `gh` |
| `scripts/update/boot.gd` | FIRST autoload: mounts the newest downloaded patch before anything else loads; drops a patch that crashes twice |
| `scripts/update/updater.gd` | autoload `Updater`: reads the feed 5 s after start and every 2 h; downloads + checks patches; offers full builds |
| `.github/workflows/app-release.yml` | the same release built on GitHub's machines (Actions → Run workflow) |
| `tools/godot/updatetest.sh` | end-to-end test on real exported builds with a local feed (10 checks) |

**Two kinds of release**
- **Full** (`tools/godot/release.sh 0.10.0 --notes "a; b" --publish`): new zips and APK. Everyone on an older build sees
  *"Chiloz World 0.10.0 is out · Download"* (top banner + Settings → Updates); on Android the button opens the APK.
- **Patch** (`tools/godot/release.sh 0.9.1 --patch --notes "..." --publish`): only the files that changed since the last full
  build, as one `.pck` (a script fix is a few KB, new models a few MB). The game downloads it by itself, checks size and
  sha256, and shows *"Update 0.9.1 ready · Restart now"* (desktop restarts itself; phones: close and reopen). Settings →
  Updates shows e.g. *"Chiloz World 0.9.1 (update on 0.9.0)"*. Patches cannot change project settings, the autoload list,
  the icon or `boot.gd`: those need a full release.
- Safety: a start counts as good after 15 s; if a patch makes the game stop twice in a row before that, it is switched off,
  never offered again, and the game runs the full build it came with. `--nopatch` starts without any patch.

**Android signing**: the APK is signed with `chilozworld-release.keystore` (alias `chilozworld`, made 2026-12-12, valid
27 years). Phones only accept an update signed by the same key, so **keep that file and its password forever** (not in git).
`tools/godot/release.sh --setup-android` installs the small signing kit (apksigner + zipalign; no 1 GB Android SDK), and
`~/.chiloz/android.env` holds the three `GODOT_ANDROID_KEYSTORE_RELEASE_*` lines.

Sizes (0.9.0): Linux zip 140 MB, Windows zip 147 MB, APK 143 MB. The world data is the same on all three, so one base and one
patch serve them all. Tested: exported Linux build passes `--g6test` 32/32 and `--g4test` 35/35; `updatetest.sh` 10/10.
![update banner](docs/g7_banner.png)

## Life and sound (0.8, phase G6)
![swimming](docs/g6_swim.png)

**Water you can swim in, everywhere.** The sea, the park lake, the stream, the mountain lake, the hotel and Villa pools and the
fountains are all real water now (`scripts/life/water.gd`). Two baking problems were fixed at import (`tools/world_import.gd`):
the web draws pools, the mountain lake and its falls with its own shaders, which arrived as **grey solid slabs** (you walked on
the hotel pool), and the flat ground sheet lay **over** the hotel pool, the Villa pool and the mountain lake. Grey slabs are now
recognised and turned into water (the falls into a white pouring curtain you can swim through), and the ground is cut away over
those three (`HOLES`).
- **Swimming** (`player.gd`): you float with head and shoulders out; WASD swims, **Shift** faster; under water you swim where you
  look (look down + W = dive), **Space** rises, **C / Ctrl** dives; let go and you float back up. Push into a pool wall or a bank
  to haul yourself out; shallow ends you just walk out of. Phones get **UP** and **DIVE** buttons while swimming.
- **Under water** the screen turns green-blue, fog closes in (darker the deeper you go), and every sound is muffled.
![diving](docs/g6_dive.png)

**Sound** (`scripts/sound/sound.gd`), on three buses (Ambience, Effects, UI) with volumes in **Settings → Sound**:
- Your recordings carry the world: **citywind** only between the buildings of KOPALA and Mini Town (no more wind everywhere),
  **forest** only near trees, **nature** birds by day (fullest at dawn and dusk), **river** for the sea surf, lake lapping,
  the stream, the pools and the great waterfall. The water sounds sit on the nearest bit of shore and move with you.
- Night: **crickets** outdoors, **frogs** by the lakes. Inside buildings the outside is muffled (a roof + walls check).
- **Footsteps** by surface (grass, road, floor, wood, wading), splashes in and out, swim strokes, button clicks, a coin
  when you earn kwacha, the lift **ding**. These short sounds are made by `tools/godot/makesfx.py` (you had no recordings
  for them); drop real recordings with the same names into `audio/sfx/` to replace them.

**Street lights** (`scripts/life/lamps.gd`): all 256 lamps of the web (`world/lamps.json`, read out of the baked town by
`tools/godot/exportlamps.py`) glow at dusk: glowing bulbs, soft halos, warm pools of light on the ground (3 draw calls for
all of them), plus real lights lent to the lamps nearest you (High 6, Medium 3, Low 0).
![night](docs/g6_night.png)

**Life**:
- **Animals** (`scripts/life/animals.gd`, port of `wildlife.js`): 6 cows and a bull at the cabins and the old house, 4 donkeys,
  5 dogs. They graze and wander; cattle step away from you; dogs trot up to say hello (**E: Pat the dog**). Nearest 14 / 8 / 4 shown.
- **SILENT GOLDY**, the golden tortoise statue, on Mini Town's civic square.
- **Birds** (`scripts/life/critters.gd`): flocks over the woods, park, Mini Town, the mountain; gulls over Samfya Beach.
- **Fish** schools in the park lake and the mountain lake that dart away from a swimmer; **butterflies** in the park and gardens
  by day; **fireflies** at night (not in the city).
![animals](docs/g6_animals.png)

Test: `godot --headless --path godot -- --g6test` (32 checks: water bodies, no grey slab, swim/dive/float/walk out, the mountain
lake and the view under water, fish, lamps at noon and at night, animals + Goldy, a dog greeting, buses, city by day vs park at
night, footsteps, muffled indoors, the volume slider). Screenshots: `--g6demo=swim|dive|falls|city_night|animals|goldy|park`.

## Online (0.7, phase G5): sign in, see everybody, meet yourself
![meet yourself](docs/g5_meet.png)

The app joins **the same online world as the web game**: same Firebase project, same database, same rules. Web players and app
players see each other, chat, and share one clock.

- **Sign in** (top bar **Sign in** → Account):
  - **Continue with Google**: your browser opens `chiloz-world.web.app/applogin`; pick the Google account; the page sends you straight
    back to the app (desktop). On a phone the page has **Copy sign-in code**; back in the app tap **Paste sign-in code**.
  - **Play as guest**: an anonymous account, no Google needed.
  - The app keeps you signed in (a refresh token in `user://chiloz/account.json`, renewed by itself). **Sign out** in the Account panel.
- **Owners** (verified `josaphatkychiloz@gmail.com` = Penguin, `spikesam019@gmail.com` = Bunny, the same rule as `database.rules.json`):
  main character online, the Villa, JOKACHI TOWER floor 24. Everybody else wears one of the 60 residents and is shown out of the Villa.
- **First time online:** "Who are you?" (name; your character is the one you play, if the account may wear it). The profile is the
  web's `/players/<uid>` record, so it is the same on both. Changing Settings → Character while online changes it for everybody.
- **Everybody online** (`net/remote.gd`): the nearest 12 players get a body, name tag (blue), speech bubble; smoothed movement,
  walk/run/wave; silent for 90 s = gone. You come back where you left off (saved every 20 s).
- **Chat:** **Enter** or the **Chat** button (top centre, away from the joystick). Lines stay at the left for 15 s and vanish from the
  database after 90 s, like the web.
- **One clock** for everybody online (`/world`, only owners can set it on the web); T fast-time is off while online.
- **Your wallet, bag, quests and friendships follow the account** (`user://chiloz/<uid>/`), so two accounts on one device do not share kwacha.
  They stay on the device (the database rules have no place for them yet).
- **Meet yourself:** sign in with Google account A in the app and account B on the web (phone or another browser), or run a second copy
  of the app with `-- --account=2` and sign in there with account B.
  ![account](docs/g5_account.png)

How it talks to Firebase (Godot has no Firebase SDK): `net/net.gd` (autoload `Net`) uses the REST APIs. Live listeners are
`net/fbstream.gd` (Server-Sent Events on `/players`, `/presence`, `/world`, `/chat/town`), writes go through `net/fbwriter.gd` (one
kept-alive connection; only the newest position is sent). REST has no `onDisconnect`, so the app deletes its presence when it closes and
sends "still here" every 10 s. Config: `data/firebase.json`, generated from `public/firebase-config.js` by `tools/godot/exportgameplay.mjs`.

**Needs once:** `firebase deploy --only hosting` (the new `public/applogin.html` and the service-worker rule that keeps it out of the
game's offline cache). No database rule changes.

## Gameplay (0.6, phase G4): the web game's four gameplay phases, ported and joined up
![talk](docs/g4_talk.png)

One loop, the same rules and numbers as the web: **interact → talk → earn and spend kwacha → quests that count all of it.**

- **Press E for everything** (`main.gd _interactions`): an offer is a name plus actions. **E** = the first action, **Shift+E** = the second,
  and every action is a tappable pill (phones show no key letters). Residents: **Talk** / **Greet**. Shops: **Shop**. Water: **Cast a line**.
  ![prompt](docs/g4_prompt.png)
- **Dialogue and relationships** (`game/gameplay.gd`, `game/relations.gd`): Ask… (the town, news, work, **Where is…?** with real
  compass/metres/walking time, **Anything worth seeing?**, **Seen anything shiny?** for friends), Chat… (compliment, joke, **Walk with me**:
  they follow you, give a gift, see you around), Favour…, Shop…. Stranger → Acquaintance (10) → Friend (30) → Close friend (60),
  at most 8 points per resident a day. Friends remember you.
- **The 13 hotel staff are on shift** at their posts (Receptionist, Doorman, Bartender, Head chef, Waiter, Spa therapist, Gym trainer,
  2 Housekeepers, Butler, Lifeguard, Pool waiter, Gardener), walking their rounds, on every floor of the Samfya Grand.
- **Kwacha and the bag** (`game/inventory.gd`): 24 kinds, 99 per stack. **72 gold coins** (K5) around the city, FIN plaza, Mini Town, mall,
  Daily Cup, hotel, sports ground and Villa, back every day. **Fishing**: face the sea, lake or river and press E; stay still; walking off
  loses the fish. **30 mall shops + the Mini Town market** (it buys your fish, mangoes, corn), the hotel **gift shop, bar, restaurant** and
  **Daily Cup** (bar/restaurant/café: you eat or drink it on the spot), residents with jobs sell through Shop… (the Head chef buys fish +25 %).
- **Quests and the Atlas** (`game/questlog.gd`): favours from every resident (5 kinds, the same favour for the same resident as on the web),
  **hotel stories** (Welcome to Samfya → The Kopala Tour, People Person → The Grand Tour, Chef's Catch, Mangoes for the Mulch, Tea for the
  Tired, Peak Performance), up to 6 active, Track / Drop, a **tracker** (top left: next step, direction, distance), hand-in pays kwacha,
  items and friendship. **Explorer's Atlas**: 21 landmarks found by walking up to them (the summit needs real height), Explorer ranks with rewards.
- **Kopala Journal** (the **Journal** button or **Q**; the **K** wallet button or **Tab** for the bag): Bag (eat, drink, drop), Quests, Atlas.
  ![quests](docs/g4_quests.png)
- One change from the web: a newcomer can ask the Receptionist for "Welcome to Samfya" straight away (the web needs Acquaintance first,
  which the daily cap turned into a two-day wait for the very first quest). Handing in a quest is never blocked by the friendship level.
- **Content comes from the web**: `node tools/godot/exportgameplay.mjs` writes `data/gameplay.json` from `public/inventorydata.js`,
  `dialoguedata.js`, `questdata.js`, `hoteljobs.js`, `shopsites.js`. Change a price or a line on the web, re-run it, both versions agree.
- **Saves**: `user://chiloz/guest/` (`inventory.json`, `relations.json`, `quests.json`, `coins.json`), same shape as the web's
  localStorage records. Sign-in (G5) switches the slot to the account and can sync them.
- **Not yet in the app** (so their stories are not offered, nothing gets stuck): swimming (the Lifeguard's "Deep Water Check"), the caves
  (13 cave rooms of the Atlas, the Butler's and Pool waiter's stories), emotes (sit, dance, wave counters), eat/drink poses (a line is shown).

## Interiors (0.5, phase G3)
![tower lobby](docs/tower_lobby.png)

- **One "press E" system** (`main.gd _interactions`): the tower, building lifts and residents each offer their nearest
  thing; the closest offer shows as the prompt (E on keyboard, **USE** button on phones).
- **JOKACHI TOWER** (`scripts/tower.gd`, models in `tower/` = the same package the web streams): E at the main doors ->
  ground lobby; **lift** panel (G, 1..23, R) with ride time by distance; **stairs** one floor up/down; only the current floor
  and its neighbours are loaded; warm ceiling lights per floor; leave through the lobby doors.
  **Floor 24 (owners' floor)** has no button and the stairs skip it for everybody until sign-in exists (G5); then only
  Josaphat's and Corin's accounts get it, the same rule as the web (`toweraccess.js`).
- **Samfya Grand hotel**: its floors (ground + 3, room doors with numbers, staircase) are now baked (the web hides them while
  you are outside, the exporter forces them in). `scripts/lifts.gd`: E at the lift (any floor) -> floor panel; E at the stairs ->
  up/down. Data-driven, so more buildings can be added to `BUILDINGS`.
- **Steps**: the player climbs stairs and kerbs up to 38 cm (`player.gd _step_up`).
- Residents only pick spots at street level now (no more strolling on canopy roofs).
- Tested here: tower lobby, floor 4, hotel ground floor and floor 2 (screenshots in docs/). Not yet tested here: walking in
  through the hotel door, the mall, Daily Cup, cabins and Villa insides (they are in the baked world; tell me what is missing).

## Characters (0.4, phase G2)
![residents](docs/residents.png)

- **All 62 web characters baked** by `tools/godot/exportcharacters.mjs` into `characters/*.glb` + `characters/roster.json`:
  the main **Penguin** and **Bunny** and the 60 Cast residents (same bodies, colours and outfits as the web game).
- `tools/character_import.gd` merges each moving part (body, head, arms, feet, ears, eyes) into one mesh per material
  and builds a merged **FAR** model; residents swap to it beyond 26 m and vanish beyond 110 m, so 20 residents cost ~100 draw calls.
- `scripts/character.gd` (`ChilozCharacter`) animates them with the web's rhythm: breathing, head sway, blinking, ear
  wiggles, penguin waddle, bunny hop, leaning into a run, waving.
- **You play your character**: Settings → Character (Penguin by default, Bunny, or any resident). The collision capsule and
  camera fit their height.
- **Residents** (`scripts/residents.gd`): 20 on High (6 Low / 12 Medium, slider in Settings) living around the city, Mini Town,
  park, beach, mall, Daily Cup, hotel and Villa. They stroll, stop, look around, avoid walls and water, mostly go home
  21:30–05:30. Walk up and press **E** (or **TALK** on a phone): they turn to you, wave and say something (Muli shani, Bwino,
  Natotela, Tukamonana, local tips). Full conversations come with the dialogue port (G4).
- Settings now default to **High** (settings version 2 resets old saved settings once). Low/Medium stay for weak phones.

## Performance (0.2)
The web world arrives as thousands of small pieces. `tools/world_import.gd` now merges pieces that share a material
(identical-looking materials count as one) inside 64 m cells for small props and 192 m cells for buildings/terrain/roads,
so the GPU gets a few hundred big meshes instead of thousands of tiny ones.

| Draw calls per frame (city spawn) | before | after |
|---|---|---|
| High | 5,009 | ~670 |
| Low | – | ~200 |

**Settings** (button top left, saved per device in `user://settings.cfg`, autoload `scripts/settings.gd`):
Low / Medium / High presets plus Resolution (render scale, the HUD stays sharp), View distance, Small details distance,
Trees distance, Shadows (off / soft near / sharp far), Frame limit (30/60/unlimited), Show FPS.
**0.3:** merged meshes get automatic LOD models at import (`ImporterMesh.generate_lods`), the preset sets how early they
switch (`mesh_lod_threshold` 6 / 2.5 / 1), Low uses per-vertex lighting (much cheaper on weak GPUs), and trees are grouped
in 80 m cells so far groves simplify and switch off sooner. Low in the city: 344k -> 162k triangles, ~195 draw calls.
Josaphat's penguin-Linux with 0.2: Low 17-34 fps, High 7-11 fps (run from the editor, debug). Run from the Project
Manager (editor closed) for the real number.

**Auto quality:** the first launch starts on Medium, measures 6 seconds of play and drops to Low by itself under 24 fps.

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
| `scripts/hud.gd` | interface, settings panel and touch controls |
| `scripts/settings.gd` | quality presets, saving, auto quality (autoload `Settings`) |
| `scripts/character.gd` | ChilozCharacter: loads a baked character and animates it |
| `scripts/tower.gd` | JOKACHI TOWER: enter/leave, lift, stairs, floor streaming, owners' floor rule |
| `scripts/lifts.gd` | lifts and stairs of baked buildings (Samfya Grand) |
| `scripts/residents.gd` | residents: wandering, day/night, talk on E |
| `tools/character_import.gd` | runs on import: merges character parts, builds the FAR model |
| `scripts/game/gamedata.gd` | autoload `GameData`: data/gameplay.json, shared helpers (compass, directions, slug, saves) |
| `scripts/game/gameplay.gd` | G4 hub: dialogue topics, favours/stories, Atlas, coins, fishing, shops and venues (interaction provider) |
| `scripts/game/gameui.gd` | G4 screens: conversation sheet, shop, Journal (Bag/Quests/Atlas), tracker, wallet, discovery card |
| `scripts/game/inventory.gd`, `relations.gd`, `questlog.gd` | wallet + bag, relationships, quest log + Atlas (pure logic, saved per player) |
| `data/gameplay.json` | generated by `tools/godot/exportgameplay.mjs` from the web modules |
| `tools/gameplay_test.gd` | `--g4test`: 35 checks in the real world, its own save slot |
| `scripts/net/net.gd` | autoload `Net`: sign-in (Google page / guest / code), tokens, profile, presence, chat, shared clock |
| `scripts/net/fbstream.gd`, `fbwriter.gd` | Realtime Database live listener (SSE) and kept-alive writer |
| `scripts/net/remote.gd`, `netui.gd` | other players in the world; Account panel, Who are you?, chat |
| `tools/net_test.gd` + `../tools/godot/mockfirebase.mjs` | `--g5test`: 35 online checks against a local stand-in for Firebase |
| `scripts/life/water.gd` | G6: water surfaces (physics layer 5), shore points, the view under water |
| `scripts/life/lamps.gd`, `animals.gd`, `critters.gd` | G6: street lights; animals + Goldy; birds, fish, butterflies, fireflies |
| `scripts/sound/sound.gd` | G6: buses, ambience beds, water sounds, footsteps, splashes, interface sounds |
| `audio/beds/*.mp3`, `audio/sfx/*.wav` | his recordings (copied from `public/assets/audio`); made effects (`tools/godot/makesfx.py`) |
| `life/*.glb` | the web's animals and Goldy (copied from `public/assets/models/life`) |
| `world/lamps.json` | lamp bulbs, from `tools/godot/exportlamps.py` |
| `tools/life_test.gd` | `--g6test` |
| `tools/stranger_test.gd` | `--stranger --to=/folder`: plays with real keys and mouse on the real screen, a picture per step; `--part=inside` (account, shop, lift, house), `--part=again` (the next start) |
| `scripts/update/*.gd`, `tools/update_test.gd` | G7 patches + update checks; `--g7test` stages used by `tools/godot/updatetest.sh` |
| `export_presets.cfg` | the three app builds (see "Downloads and updates") |
| `scripts/trees.gd` | trees from `world/trees.json` + `world/trees_v1.glb` |
| `tools/world_import.gd` | runs on import: merges pieces, collisions, water material |
| `shaders/water.gdshader` | water (see Atmosphere) |
| `scripts/atmos/*.gd`, `shaders/{sky,rain,splash,seabed,underwater,foliage,flag,water_simple}.gdshader`, `shaders/atmos.gdshaderinc` | G11 atmosphere |
| `tools/atmos_test.gd`, `tools/bench.gd`, `tools/water_probe.gd`, `tools/parse_check.gd` | G11 test, FPS bench + screenshot tour, water depths, parse check |
| `addons/godot_mcp/` | Godot Editor MCP addon (editor only, not exported) |

## Test hooks
- `--fleettest` (the six ships and the cruise terminal, 84 checks; use `--headless --fixed-fps 60`, `--clock=300`, `--only=queen`).
- `--seatest` (open sea, 44 checks), `--seademo=pier|helm|sailing|isle|ontop|reef|sand --shot=x.png --shotframes=999999` (screenshots).
`godot --path godot -- --spot=beach --hour=18.5 --shot=/tmp/beach.png` starts at a spot and time, saves a screenshot and quits.
`--eye=x,y,z --at=x,y,z` adds a free camera for overview shots, `--quality=low` forces a preset, `--stats` prints draw calls, `--settings` opens the panel, `--talktest` has a resident walk up and talk, `--tower=N` starts on tower level N, `--at=x,y,z --yaw=r` starts indoors at a point.
**G4:** `godot --headless --path godot -- --g4test` runs the gameplay test (35 checks: parity of favours with the web, wallet and bag,
daily cap, the Receptionist's quest end to end with the real staff, favours, coins, the Atlas, fishing at Samfya Beach; exit code 0 = all
passed). **G5:** `node tools/godot/mockfirebase.mjs 9199 &` then `godot --headless --path godot -- --netbase=http://127.0.0.1:9199 --g5test`
(35 checks; never touches the real database). **Together anywhere:** the same with `--togethertest --clock=300` (64 checks; `=ocean` twelve joins, `=look --to=/folder` pictures; `tools/godot/together2.sh` = two real apps, about 2.5 GB). Start a fresh mock for each.
`--offline` starts without signing in; `--account=2` = a second signed-in copy.
**Villas:** `--villatest` (walks through all six villas of Kopala Heights and swims in every pool; each design brings its own walk, `tour` in scripts/world/villa_*.gd).
**JOKACHI TOWER:** `--towertest` (all 26 furnished levels: lift and stairs free, everywhere reachable on foot, people walk).
**Workers of the tower:** `--stafftest` (every floor's species, their services, reflexes, walking with you; `--quick`, `--reflex`; add `--noupdate --offline`).
**Mini houses:** `--yardstest` (48 gardens: from the street through the gate to every front door).
**Many pictures in one run:** `--photos=/tmp/list.json` (tools/photos.gd: camera places in the world, in a villa's own frame or on a tower floor).
**Map, traffic, rain, tower (add `--fixed-fps 60`):** `--roadstest`, `--lifetest2`, `--fintest` (also `--towertest`, `--villatest`, `--yardstest`).
`--g4demo=talk|shop|prompt|bag|quests|atlas|counter` sets up a screen for a screenshot; `--shotframes=N` takes it sooner.
**G6:** `--g6test` (32 checks). **G11:** `--g7atmos` (85 checks: sky, moon, weather, rain, wind, water, deep water, rescue, footsteps, settings, and the play-test 1 fixes).
**Play-test 1 probes:** `--oceanprobe`, `--villaprobe`, `--poolprobe`.
Before pushing run g4, g5 (with the mock), g6 and g7atmos.

## Not done yet (next steps, in a sensible order)
3. ~~Firebase login + meet-yourself multiplayer~~ done in 0.7 (G5). Not yet: syncing wallet/quests to the database (needs new rules), Android sign-in tested on a phone.
4. ~~The gameplay systems~~ done in 0.6 (G4). Left for later: swimming, caves, emotes and poses (their counters and stories are ready).
5. ~~Street lights at night, sounds from `public/assets/audio`, swimming~~ done in 0.8 (G6), plus animals, birds, fish, fireflies.
   Left: caves (with their cave sounds), the hidden cave behind the falls, residents' voices. (Rain/thunder: done in G11.)
6. ~~Export presets + the in-game updater~~ done in 0.9 (G7). Later: Windows code signing (removes the SmartScreen warning),
   an icon inside the .exe (needs rcedit/wine), Android App Bundle if it ever goes to the Play Store, macOS/iOS (Apple account).
7. More performance if needed: smaller textures on Low, tree LOD models, occlusion for the city.


## N1: roads, bridges, house doors, crowd, feet, World Auditor (2026-12-20)
See HANDOFF.md 2026-12-20 and docs/ROADMAP.md. Files: scripts/world/roadnet.gd, scripts/world/homes.gd,
scripts/life/crowd.gd, shaders/road.gdshader, data/roads.json (tools/godot/exportroads.mjs), data/homes.json
(tools/godot/exporthomes.mjs), tools/audit.gd (`--audit`), tools/n1_test.gd (`--n1test`).


## Kopala Stadium (2026-12-22)
`scripts/world/stadium.gd` replaces the town football pitch at (-200, -110), inside the `pitch` loop road. Pitch 105 x 68,
four stands (~12k seats as MultiMesh), roofs, floodlights, scoreboard, gates and kiosks; built in code, no outside assets.
Match day every in-game Saturday 15:00-17:00; any other time kick the ball (E) or take penalties (Penalty King challenge).
Old baked pitch pieces are cut at import (`tools/world_import.gd` STADIUM_CUT). Test `--stadiumtest`; force a match `--match`.
Settings: `stadium_lights`, `stadium_crowd`.
