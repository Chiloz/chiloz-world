# Play-test 1: fixes report (2026-12-12)

All ten bugs and both decisions are fixed in the Godot app (`godot/`). Each fix was tested with:
- a headless probe or test;
- before/after screenshots taken in the running game (`--tour`, real renderer).

Nothing was deleted: unneeded files are in `suggested_to_delete/`. No release, no updater feed, no `firebase deploy`.

Screenshots:
- Before: `godot/docs/playtest1/before/` (taken with the fixes stashed).
- After: `godot/docs/playtest1/after/`.

Both were taken on penguin-Linux (Intel HD 400) with the Compatibility renderer, preset High.

## Decisions

### A) Forward+ is the default renderer
`project.godot` changes:
- `renderer/rendering_method="forward_plus"`
- `rendering_device/fallback_to_opengl3=true`

Mobile stays on Compatibility.

**When Godot falls back by itself:** a machine without Vulkan or D3D12 falls back to Compatibility.

**When Godot does not fall back.** This HD 400 test laptop does have Vulkan (Mesa "hasvk"). Godot therefore picks Forward+, and then never finishes loading the world:
- an earlier session hit this;
- a 15-minute Forward+ bench run this time stayed at the Vulkan start-up line.

`fallback_to_opengl3` does not cover a hang, so two guards are in `scripts/settings.gd`:
- **Watchdog (new).** A background thread starts with Forward+. If the world has not started within 90 s, it:
  1. writes `user://renderer.cfg` = Compatibility;
  2. starts the game again;
  3. ends the stuck copy.

  It runs even while the main thread is stuck inside the driver. Tested on this laptop: after 90 s the game came back on Compatibility and loaded normally.
- **Next-start guard (G11).** If a Forward+ start never got as far as playing, the next start uses Compatibility.

Test, bench and tour runs never trigger or change either guard.

So on this laptop the first start after the update waits 90 s, then comes back on Compatibility, and stays there. On mid/high PCs Forward+ is used.

Settings → Atmosphere → Renderer:
- still offers both renderers;
- shows a tooltip when Forward+ was chosen but the machine runs Compatibility.

Forward+-only effects switch on when running on Forward+, each with its own switch: SSAO, volumetric fog, and SSR (new). On Compatibility those switches are greyed out. Low/Medium/High presets set every switch on both renderers.

### B) VRAM compression `.import` changes
Committed as `79228d1`.

## Bugs

### 9. Deep ocean: falling through the seabed (top priority)
**Cause**

`water.surface_at()` only looked 30 m up for the water surface. That caused a chain of failures:
- Below about −30 m the game thought you had left the water, so swim mode turned off.
- You sank and landed on the seabed, walking.
- The camera lost the underwater view, so the floor looked like a bright flat ground.
- You could walk past the end of the seabed mesh at 260 m out and fall to the world floor.
- The "boundary current" only pushed swimmers, so walkers were not stopped.

**Fix**
- The surface lookup now reaches all the way up, so you swim at any depth.
- The seabed and its collision now go out to 440 m, past the boundary.
- The current also pushes walkers on the sea floor.
- A safety net: anyone below the seabed, lake bed or pool floor, or below −70 m, fades out and comes back on the beach at the same latitude. There is also a solid world floor at −72 m. Elsewhere you come back to your last safe spot.
- Deep darkness is capped, so you always see yourself and the nearby seabed. A soft light follows you below 5 m.
- The park lake and the pools get the same net.

**Tests**
- `--oceanprobe`: dive to −47 m still swimming; letting go floats you up.
- Put under the seabed or lake bed: rescued.
- g7atmos "bug 9" checks.

Screenshots `pt_deep_ocean`.

### 2. Stuck in the Villa pool
**Cause**
- The pool walls were thin one-sided trimesh walls with back-face collision, so you could get pinned against them from the inside.
- The old "haul-out" fired while you were still at the bottom.

**Fix**
- **Walls:** solid 0.6 m box walls.
- **Climbing out:** push into any edge, with or without jump, and you climb out with a short climb animation.
- **Villa corner steps** (from the web) are back. Swimming into a step floats you up onto it.
- **Ladders:** a stainless ladder at the deep end of each pool; you climb out at it.
- **Hotel pool:** its beach-entry ramp, from the web, is now in the pool floor as well. Its −z edge and lap used to get you stuck.

**Tests** (`--poolprobe`, every pool)
- 16/16 edge exits, with and without jump.
- All 8 walk-in/back-out runs from the deck work.
- Both laps along the walls finish without sticking.

The hot tubs (hotel, rooftop) are shallow; you wade out of them.

### 3. Villa aquarium water on the living-room floor
**Cause:** the web draws the aquarium's light patch on the floor as a flat shader slab. The world importer turned every flat grey slab into water, so the patch became `WATER_pool_3`, a 10 × 8 m water plane on the floor.

**Fix:** the importer drops that slab. The water goes into the tank instead (`scripts/life/aquarium.gd`):
- tinted water with caustics;
- a rippling surface;
- two bubble streams;
- seven fish swimming loops.

**Other buildings checked:** these water planes are all real and correct:
- the hotel entrance fountain;
- the hotel hot tub;
- the rooftop hot tub;
- the park fountain;
- the mall atrium fountain.

Screenshots `pt_villa_aquarium`.

### 4. Villa doors
**Cause:** not the owner rule, which only applies online. Two real collision bugs:
- **Back door:** a near-invisible "wall wash" light decal (alpha 0.007) stood across the back doorway and had collision. The importer now gives no collision to see-through decals anywhere in the world.
- **Bedroom:** the narrow stair's step-up was stopped when the capsule brushed the glass rail. Step-up now ignores walls running along the direction you move.

**Owner rule:** owners (Josaphat's and Corin's accounts) pass as before. For signed-in non-owners the privacy is kept, now with:
- two red "🔒 PRIVATE — Owners only" boards at the gates;
- the toast "🔒 Private — owner only. The Villa belongs to its two owners."

**Tests:** `--villaprobe`: back door both ways, stairs up and down, every upstairs door, both bedrooms. Screenshots `pt_villa_backdoor`.

### 1. Waterfalls looked like flat lines
`shaders/waterfall.gdshader`. The falls get their own shader and stop using the old striped sheet:
- a glassy body that thins into gaps;
- fast white foam streaks in three noise layers;
- a white churn in the last metres;
- a ripple wobble of the sheet;
- day, storm and lightning light.

It runs in world space because the imported fall meshes keep no usable UVs.

`scripts/atmos/waterfall.gd` adds, where the fall lands on the lake:
- a churning foam ring (`shaders/fall_foam.gdshader`);
- rising mist;
- spray droplets (CPU particles, which work on both renderers).

Sound: a recorded waterfall roar (CC0), loud up close and a far rumble out to 170 m.

Toggle: Settings → Atmosphere → "Waterfall mist, spray and foam".

Screenshots `pt_waterfall`, `pt_waterfall_base`, `pt_waterfall_near`.

### 5. Grass footsteps too loud
- New recorded grass steps (6 takes) with a light 2–6 kHz crunch.
- About 25 % quieter than the old ones at the same setting.
- The grass volume went from 0.5 to 0.44.
- Together that is about 3 dB quieter.

### 6. Rain inside buildings
**Cause:** the rain shader only hid drops within about 9 m of you once the indoor check fired. In a big lobby, drops further inside still showed.

**Fix:** `rain.gd` keeps a height map of the first surface seen from the sky:
- a 48 × 48 m grid of 64 × 64 rays straight down around the camera;
- rebuilt a slice per frame;
- the rain shader hides every drop below it.

So no rain under any roof — hotel, Villa, houses, mall, tower, Daily Cup, awnings, bridges — and none below the ground. Rain sound indoors drops to 28 % and goes through the low-pass filter of the Ambience bus.

GPU-particle heightfield collision was not used: the drops are a MultiMesh shader, not GPU particles, and that collision is not available on Compatibility.

Screenshots `pt_hotel_rain` (storm: before, streaks in the lobby; after, none inside, rain outside the windows).

### 7. Wet footsteps
On wet streets:
- mostly recorded wet-pavement steps, plus puddle splashes now and then;
- wet sand at the waterline.

Sources below.

### 8. Samfya Beach
**Before:** the imported terrain had only a thin pale line at the water. The web's 22 m sand belt lived in a web-only shader.

**`scripts/atmos/beach.gd`** lays a sand skin about 40 m wide along the whole coast, from 4 m under the water to 40 m inland:
- it follows the ground, built from rays;
- it leaves holes where there is paving, a path or a deck;
- it is built one 60 m chunk per frame, nearest first.

**`shaders/sand.gdshader`:**
- CC0 PBR sand (Poly Haven "Aerial Beach 01", Rob Tuytel): colour, normal and roughness, sampled twice to hide tiling, warmed in tint;
- a darker, shinier wet band whose edge moves with the waves, with a foam lace;
- darker sand in the rain;
- a patchy edge into the grass;
- footprints: your last 48 steps on sand leave webbed penguin prints that fade over 60 s.

**Sound and settings:**
- Step sounds: recorded sand, and wet sand near the water.
- Toggle: "Footprints in the sand".

Screenshots `pt_beach`.

### 10. Swimming splashes
`scripts/atmos/swimfx.gd` + `shaders/swim_ring.gdshader`:
- **Jumping in:** a droplet burst and a bright crown ring, plus a recorded splash.
- **Every stroke:** spray at your hands, a ripple ring, and recorded stroke sounds.
- **Swimming at the surface:** a foam wake that spreads and fades.
- **Climbing out:** drips falling off you, plus drip sounds.

Toggle: "Swimming splashes, ripples and wake".

## Sound sources and licences
All new recordings are **CC0 1.0** (public domain, commercial use OK). Each licence was checked on the sound's own page. Full table with links: `godot/audio/CREDITS.md`.

| Use | Source | Author |
|---|---|---|
| Grass steps | Freesound 685286, 682128 | emilgasi, HenKonen |
| Sand steps | OpenGameArt "Fantozzi's Footsteps", Freesound 383490 | Fantozzi, Daphne_in_Wonderland |
| Wet-sand steps | Freesound 539175 | bruno.auzet |
| Puddle steps | Freesound 531566, 787465 | patchytherat, pascalcolors |
| Wet-pavement steps | Freesound 215990, 454023 | bushi3593, kyles |
| Swim strokes | Freesound 438845 | craigsmith |
| Drips | Freesound 155457, 683343 | Zwecker, eqavox |
| Big splash | OpenGameArt "Water splash and sand footsteps" | Peludo (asks for credit) |
| Waterfall roar | Freesound 215711 | VKProduktion |
| Beach sand texture | Poly Haven "Aerial Beach 01" | Rob Tuytel (CC0) |

**What I used.** The Freesound files come from the public high-quality previews; the original WAVs need a Freesound login. If you want the full-quality originals, sign in and download these IDs; the cut script re-cuts them unchanged: 685286, 682128, 531566, 787465, 215990, 454023, 383490, 539175, 438845, 155457, 683343, 215711.

**Other candidates:** Freesound CC0 sounds that are good, not used:
- 189227 / 189229 "Wet Footsteps";
- 376809 "Muddy and wet footsteps";
- 236293 "Stepping in puddles w ambient rain".

**Not used:**
- OpenGameArt "footsteps on different surfaces": CC-BY 3.0.
- qubodup "9 wet snow steps": flac at 96 kHz, which Godot cannot import.

**Decoding.** There is no ffmpeg on this machine, so `godot/tools/audio_decode.gd` decodes ogg/mp3 by playing them through a recording bus. `tools/godot/cut_sfx_playtest.py` (numpy only) cuts single steps.

**Old sounds.** The old generated grass, sand, puddle and stroke sounds are in `suggested_to_delete/godot_audio_sfx_generated/`.

## FPS before / after
Measured on penguin-Linux (Intel HD 400), Compatibility renderer: Forward+ hangs on this GPU, see decision A. Same 4 spots and method as `REPORT_ATMOSPHERE.md` (3 s settle, 6 s measure). "Before" is the G11 result.

Files:
- `godot/docs/atmos/fps_after.txt` and `fps_after_low.txt` (before);
- `godot/docs/playtest1/fps_after_high.txt` and `fps_after_low.txt` (after).

| Spot | Before High | After High | Before Low | After Low |
|---|---|---|---|---|
| City, noon | 9.5 | 9.3 | 23.6 | 24.3 |
| Samfya Beach, noon | 9.5 | 9.4 | 29.5 | **22.8** |
| Mountain lake, noon | 10.4 | 10.3 | 28.1 | 27.8 |
| City, night | 8.8 | 8.1 | 21.5 | 23.1 |

**High:** the same within run-to-run noise (about ±0.5 fps). The new effects only run near where they are: falls within 160 m, aquarium within 35 m, swim effects while swimming.

**Low, at the beach:**
- 6.7 fps slower than before.
- The sand layer costs about 2 fps of that: a run with the beach turned off gave 24.7.
- On Low the sand already uses a cheaper shader (`sand_low.gdshader`): one texture sample and no alpha test.
- Most of the rest is the deeper sea and world floor from part 1, plus run-to-run variance (city Low moves by ±1 fps between runs).
- If Low on the beach matters for weak phones, the next step would be a Settings switch "Beach sand" (on Low: off).

## Tests
All headless, run before pushing:
- `--g4test` 35/35
- `--g5test` (mock) 42/42
- `--g6test` 32/32
- `--g7atmos` 83/83 (57 old + 26 new play-test 1 checks)

Probes:
- `--poolprobe`: 16/16 exits, all walk-ins, both laps OK.
- `--oceanprobe` and `--villaprobe`: OK (part 1).

The game was also run through the godot MCP (`mcp__godot__run_project`). The console showed no errors, only the old warnings.

The swimming wake is subtle in the screenshot against the pale hotel pool tiles. It is confirmed by the test counters: 11 wake patches and 2 stroke splashes in 4 s.

## New and changed files
- **Scripts:**
  - new: `scripts/atmos/waterfall.gd`, `beach.gd`, `swimfx.gd`, `scripts/life/aquarium.gd`;
  - changed: `water.gd` (deep swimming, safety net, deep light), `deepwater.gd` (far seabed, world floor, pool walls, steps and ladders, hotel ramp), `player.gd` (ledge climb, swim step-up, stair step-up), `rain.gd` (roof map), `weather.gd`, `sound.gd`, `settings.gd` (Forward+ default, watchdog, new switches), `hud.gd`, `sky.gd` (SSR), `main.gd`.
- **Shaders:**
  - new: `waterfall`, `fall_foam`, `swim_ring`, `sand` + `sand_low` (shared `sand.gdshaderinc`);
  - changed: `rain` (roof map), `underwater` (capped darkness).
- **Importer:** `tools/world_import.gd`:
  - no collision for see-through decals;
  - the aquarium floor patch is dropped;
  - the world was re-imported (`_v8`).
- **Tools:**
  - `godot/tools/ocean_probe.gd`, `villa_probe.gd`, `pool_probe.gd` (`--oceanprobe`, `--villaprobe`, `--poolprobe`);
  - `godot/tools/audio_decode.gd`;
  - `tools/godot/cut_sfx_playtest.py`;
  - new tour shots in `godot/tools/bench.gd`;
  - a g7atmos section "play-test 1".
- **Assets:**
  - `godot/textures/sand/` (CC0);
  - new sounds in `godot/audio/sfx/`;
  - `godot/audio/CREDITS.md`.
