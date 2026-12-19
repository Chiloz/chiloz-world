# ASSETS

Every asset in `public/`, where it came from and under what terms. Updated whenever a file is added.

## Audio

**Four recordings are used (table below); every other sound is computed at run time by
`public/audiosynth.js` (project code, no third-party samples).**

| Loop id | What it is | How it is made |
|---|---|---|
| `windLow`, `air`, `room` | wind rumble, calm-air hiss, indoor hush | filtered brown / pink noise |
| `pink`, `white`, `brown` | raw noise for the swept wind layers and the one-shots | noise generators |
| `leaves`, `grass` | foliage and grass in the wind | band-passed noise with a slow swell (no crackle) |
| `fall`, `babble`, `lap` | waterfall, stream, lake / pool lapping | filtered noise, wobbling resonances |
| `bubbles` | aquarium | short rising sine blips |
| `crickets`, `frogs`, `birds`, `doves` | night insects, reed frogs, daytime songbirds, Cape turtle dove | enveloped sine tones |
| footsteps, splashes | one-shots | enveloped noise bursts + sine sweeps (`public/ambience.js`) |

### Dropping in real recordings (recommended for birds, doves, frogs, crickets)

Synthesised wind and water are convincing; synthesised animals are only "fine". Real recordings will sound better.
I could not download from sound libraries inside the build sandbox, so the slot is ready and empty:

1. Put the file in `public/assets/audio/` (mono, 8-20 s, trimmed to loop cleanly; `.m4a` (AAC) plays everywhere, about 64 kbps is plenty).
2. List it in `public/assets/audio/manifest.json` under the loop id it replaces:

       { "version": 1, "beds": { "birds": { "src": "birds_morning.m4a", "gain": 0.8 }, "frogs": { "src": "reed_frogs.m4a" } } }

3. Add a row to the table below. **Only use CC0 / public-domain recordings, or ones whose licence you have read** (CC-BY needs the credit line to be shown somewhere in the game).

Good places to look (check the licence on each individual file): freesound.org (filter by "Creative Commons 0"),
xeno-canto.org (bird calls by species and country; many are CC-BY-NC, which is fine for a private game but needs credit),
the BBC Sound Effects archive (personal / educational use only: fine for friends, not for anything commercial).
Search terms that match the world: "Cape turtle dove", "dark-capped bulbul", "painted reed frog", "African field cricket night", "Zambia dawn chorus".

| File | Replaces | Source | Author | Licence |
|---|---|---|---|---|
| `river.mp3` | stream, lake and beach waves | freesound.org (title tag: "Ambiance at River Waal NL") | klankbeeld | **check on the sound's page** (credit given here) |
| `citywind.mp3` | wind in KOPALA and town | freesound.org #329833 | klankbeeld | **check on the sound's page** (credit given here) |
| `nature.mp3` | daytime birds / nature | supplied by the owner | not recorded | **to be confirmed** |
| `forest.mp3` | wind in the leaves | supplied by the owner | not recorded | **to be confirmed** |

Untouched originals: `incoming/audio/`.

## Images (unchanged from the original project)

| File | Use | Source / licence |
|---|---|---|
| `assets/ground_albedo.jpg`, `ground_normal.jpg`, `ground_rough.jpg` | terrain material | came with the original zip; origin not recorded there. **Please tell me where these came from** so the licence can be written down |
| `assets/tuft1..3_c.jpg`, `tuft1..3_a.png` | grass tufts (colour + alpha) | same: from the original zip, origin not recorded |
| `assets/clouds.png` | cloud layer | same |
| `assets/stars.bin`, `stars.names.json`, `constellations.json`, `milkyway.jpg` | Phase 3 night sky: 5,044 stars (V <= 6.0, Hipparcos/Tycho via d3-celestial), star and constellation names and stick figures, Milky Way outline (Skymap project) rasterised to a map, plus two Magellanic Cloud blobs | made by `tools/buildsky.py` from the d3-celestial data files (https://github.com/ofrohn/d3-celestial, BSD-3-Clause; star data from ESA Hipparcos / Tycho-2, public). Keep this attribution. |
| ~~`assets/night_equirect.jpg`~~ | removed in Phase 3 (replaced by the computed star field) | |

Every other texture (bark, leaves, walls, signs, fur) is painted on a canvas by the game's own code at start-up.

## 3D models (GLB upgrade, Phase 6 onward)

Raw downloads live in `incoming/` (never deployed). Processed packs live in `public/assets/models/`. Format and rules: `ASSETS_GLB.md`, `GLB_PLAN.md` G-07 / G-08.

| Pack / model | Author | Source URL | License | Downloaded | Used in | Changes made |
|---|---|---|---|---|---|---|
| Stylized Nature MegaKit (Standard), 68 models | Quaternius | https://quaternius.com/packs/stylizednaturemegakit.html (also itch.io) | CC0 (`incoming/trees_plants/Stylized_Nature_MegaKit_Standard_/License_Standard.txt`) | 2026-11-25 | `trees_v1.glb`, `ground_v1.glb` | Normal maps dropped, textures resized to <=1024, vertex colours clamped, models merged into packs. Raw glTF kept in `incoming/trees_plants/`; FBX / OBJ / Unity copies removed from this project zip (still in the original download) |
| Ultimate Animated Animals (July 2021), 12 animals: Alpaca, Bull, Cow, Deer, Donkey, Fox, Horse, Horse_White, Husky, ShibaInu, Stag, Wolf | Quaternius | https://quaternius.com (Ultimate Animated Animals) | CC0 (`incoming/animals/quaternius_ultimate_animated_animals_2021/License.txt`) | 2026-11-26 | nothing yet (Phase 7) | Only change so far: each glTF (embedded base64) repacked into a plain GLB, no data touched (validator: 0 errors). FBX / OBJ / Blend / preview video removed from this zip, still in the original download |
| Animated Fish Pack, 7 fish: Fish1, Fish2, Fish3, Dolphin, Manta ray, Shark, Whale | Quaternius | https://quaternius.com (Animated Fish Pack) | CC0 (`License.txt` in its folder) | 2026-11-26 | Godot app sea life (2026-12-19): `godot/life/sea/*.fbx` (the original FBX, Godot imports them), `scripts/sea/sealife.gd` | Delivered as FBX / OBJ / Blend only. FBX converted to GLB with FBX2glTF (validator 0 errors). Blend / OBJ left out of this zip |
| Pirate ship, underwater reef base, 5 seabed tiles (flat sand, turtle grass, mud bank, coral rubble bank, sea arch), floating island v4 | Josaphat (his own, AI-assisted: Gemini and others) | his uploads, 2026-12-19 | his own | 2026-12-19 | `godot/world/sea/`, `godot/world/floating_islands/` (Godot open sea) | Seabed tiles dequantized (KHR_mesh_quantization -> float) with gltf-transform 4 so Godot can import them; nothing else changed. Originals in `incoming/sea/`, `incoming/floating-islands/` |
| Easy Animated Enemy Pack (Jan 2019), 6 models: Frog, Rat, Snake, Snake_angry, Spider, Wasp | Quaternius | https://quaternius.com (Easy Animated Enemy Pack) | CC0 (`License.txt` in its folder) | 2026-11-26 | nothing yet (Phase 7) | FBX converted to GLB with FBX2glTF. **Wasp.glb failed validation** (42 errors: NaN values, duplicate joint indices), so only its raw `Wasp.fbx` is kept, in `needs_fix/`. Blend / OBJ left out |
| Downtown City MegaKit (Standard), 153 glTF models | Quaternius | https://quaternius.com (Downtown City MegaKit) | CC0 (`License_Standard.txt` in the pack) | 2026-11-26 | nothing yet (Phase 8; delivered as a separate add-on zip, see `incoming/buildings_props/README.md`) | none |

## Code

| File | Source | Licence |
|---|---|---|
| `vendor/three.min.js` | three.js r128 | MIT |
| Google Fonts loaded from the CDN (Bricolage Grotesque, DM Mono, Great Vibes, Caveat, Playfair Display) | fonts.google.com | SIL Open Font Licence |

- `public/vendor/GLTFLoader.js`, `SkeletonUtils.js`: three.js r128 (npm `three@0.128.0`, examples/js), MIT licence.

- `public/assets/models/life/`: cow, bull, donkey, dog from Quaternius Ultimate Animated Animals (CC0, recoloured); `goldy.glb` from the owner's SILENT GOLDY Blender project (`incoming/statue/`).

- `public/assets/models/city/`: Quaternius Downtown City MegaKit (CC0), repacked.

## Hotel furniture

| File | Source | Licence |
|---|---|---|
| `public/assets/models/furniture.json` | Project owner's upload, `incoming/Furniture Pack - Oct 2017/` (packed by `tools/packfurniture.py`, recoloured in `public/hotel.js`) | **Not stated in the upload.** It looks like a Quaternius pack (those are CC0), but check the download page before relying on that. |

## Architecture upgrade (2026-12-01)

- `public/assets/models/buildings/chiloz-tower/exterior_v1.glb` (303 KB, 2,576 tris, 14 materials, 7 embedded textures): FIN TOWER exterior. Original work by JOKACHI Labs, generated procedurally by `tools/chiloz-tower/build_exterior_v1.py`. No third-party models or textures. Silhouette inspired by Findeco House, Lusaka (shape only). Brand and sign text rendered with DejaVu Sans Bold (free licence). The four brand panels and the JKC emblem are placeholder art until approved artwork is supplied. Supplied handoff notes: `docs/chiloz-tower/`.
- `public/assets/models/houses_v1.glb` (1.9 MB, about 225 KB gzip, 47 modules, 26,056 triangles in all, a typical assembled house is 1.5 to 2.4k): residential kit generated by `tools/glb/packhouses.mjs`. Geometry is original; kit parts Door_1, Door_2, Door_3, Trim_Column_Center, Metal_Column_Small_Center, Prop_ACUnit from the Downtown City MegaKit (Quaternius, CC0) are simplified and re-skinned. One generated 512 px atlas (plaster, trim, concrete, door wood, corrugated sheet, metal, glass, stone, concrete tile) plus a window-glow map. Walls and roofs are tinted per house in `townbuild.js` from the existing palettes.
