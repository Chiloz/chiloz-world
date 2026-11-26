# PROGRESS

If the chat dies: start a new one, upload the latest zip, paste this file and say "continue from PROGRESS.md".
Read PLAN.md (design + budgets) and DECISIONS.md (choices already made) before touching code.

## Where we are

**Phase 6 part 1 is in (behind `?glb=1`, see HANDOFF.md). Phase 5 (AI residents) is finished. GLB upgrade: Phase 6 (real-asset pipeline + nature) is started; read PHASE6_BRIEF.md.** (The old code-built "Phase 6 wildlife" is cancelled.) Raw packs were arranged in `incoming/` on 2026-11-26 (D-63 to D-66). (Phase 4 is done too: it needs your Firebase keys to go live, see HANDOFF.md.)
The game runs with no console errors in probe walks of the town, the football ground, the West End lane and the night street, and is deployable to Firebase Hosting as-is (`firebase deploy --only hosting`).
Phase 1 did NOT reach every budget (see "Still over budget" below); Phase 2 stays inside the Low-tier draw-call and triangle budgets but the JS heap is still ~265-280 MB against 260.

## Checklist

### Phase 0: audit and plan ✅
- [x] Read config, layout, environment, main, navgrid, npc, both audio modules, the Worker
- [x] Project layout: `public/` (deployed), `worker/`, `tools/`, docs at root
- [x] Renamed user-facing text to "Chiloz World"
- [x] `public/debug.js`: probe + `?debug=1` overlay (FPS, ms, draw calls, triangles, GPU objects, heap, audio nodes, tier)
- [x] `tools/harness.mjs`: Playwright walk, 3 device profiles, budgets, console errors, scene triangle inventory, optional soak + screenshots
- [x] `tools/survey.mjs`: free-land survey (500 m and `--size=640`)
- [x] Baseline measured (desktop profile, full route). Numbers in PLAN.md §1
- [x] PLAN.md, DECISIONS.md, HANDOFF.md, README.md
- [x] `firebase.json` + `.firebaserc` (Hosting only, cache headers)
- [ ] Phone-profile baseline at full route (only the quick route was run: the sandbox's software GPU needs ~3 s per frame with CPU throttling)

### Phase 1: smoothness + audio ✅ (with the open items marked)
- [x] `quality.js`: one tier table + adaptive governor (9-level ladder, hysteresis, back-off, device class, manual ceiling, touch DPR cap 1.5)
- [x] Terrain: 8x8 chunks x 3 levels of detail, built on demand in slices, far fine chunks freed (500k -> 30-105k triangles)
- [x] Trees: simplified level without twigs + baked camera-facing cards for far trees (1 draw call), shadow casters by distance
- [x] Shadow pass: map size + box per tier, off on the last ladder step, casters limited (trees, residents, small avatar parts)
- [x] Small props / shop fit-outs / far buildings culled by size on screen (`detail.js`); mall floors limited on Low/Medium; aquarium by distance
- [x] Residents: tier caps 5 / 10 / 18, no fur shells below High, lighter spheres on Low/Medium; avatar 18k triangles on phones (was 192k)
- [x] `setNight` / palette only when the sun moved
- [x] Sliced loading with a real progress bar (16 steps)
- [x] Light pool (2 / 4 / 6 real lights for 11 lamps) with faded hand-over
- [x] `audio.js` AudioManager: one context, buses, limiter, zones, PannerNode sources, 15 Hz updates, node budget, ducking, suspend/resume
- [x] Wind + water rewritten on top (`ambience.js`); crackle layer and howl deleted; equal-power loop seams; loops baked in a Web Worker
- [x] New sounds: birds, doves, crickets, frogs, aquarium, pool, footsteps (4 surfaces)
- [x] Volume / mute / per-bus sliders, saved
- [x] `tools/audiocheck.mjs`: PASS (clipping, clicks, pops, DC, seams; detector self-test; spectrogram PNGs + WAVs)
- [x] `ASSETS.md`, `public/assets/audio/manifest.json` (empty slot for recordings)
- [x] Phone-first HUD pass (44 px targets, safe areas, portrait bottom sheet, short-landscape layout)
- [ ] **Still over budget** (harness, Low tier): villa interior 639k triangles (budget 450k); mall entrance 438-556 draw calls and park at night 375 (budget 350); JS heap 250-275 MB (budget 260). Medium: mall 642, cabins 663 calls (budget 500). High: mall 793, cabins 804 (budget 650).
- [ ] Load: no builder was turned into a generator except the terrain. Biggest single steps on a desktop CPU: mall 0.77 s, trees 0.5 s, villa 0.45 s, so the "no task over 1.5 s at CPU x6" target is NOT met for those three.
- [ ] Far-building GPU buffers are not disposed (only far terrain is). GPU object counts still grow as you tour (178 -> ~900 geometries on Low).
- [ ] Phone-profile harness runs (iPhone / Android emulation) were not run: too slow on this sandbox's software GPU.
- [ ] Never tested on a real phone, on iOS Safari, or by ear. See HANDOFF.md "Things only you can do".

### Phase 2: town, park, roads, street lights ✅
- [x] Map grown 500 -> 640 m (`config.js` SIZE; nav grid 640 x 640; terrain/minimap/controls/trees follow SIZE; north woods on the new land)
- [x] Flat terrain pads for the town (y -0.55) and the football ground (y +0.36), JS + GLSL twins
- [x] Town street grid (4 avenues x 5 streets, 7.2 m tarmac + 1.8 m pavements, junction squares, 3 links to the old trunk road), 8 dirt lanes
- [x] 18 hand-placed town buildings (town hall + clock tower, library, police post, clinic, bank, post office, grocery, bakery, barber, shop, restaurant, church, mosque, fire station, fuel station, primary school x2 blocks, corner shop) + civic square fountain, market (12 stalls), taxi rank, school playground, football ground (pitch, goals, stand, water tower), 4 maize/vegetable fields
- [x] 56 new houses (16 in the town blocks, 40 on 5 lanes: Riverside, Northeast, East Bank, Villa Lane, West End), 3 styles, colours, porches, JoJo tanks; residents live in them (68 homes for 60 residents)
- [x] Residents visit the town (new "town" errand: square, market, church, shops, mosque, school, pitch); every home spawn and town place verified reachable
- [x] 81 street lamps (posts + bulbs + halo + light pool = 7 draw calls; each lamp a virtual light for detail.js) + 9 more in the park
- [x] Park upgrade (`parkplay.js`): playground, 3 picnic shelters, drinking tap, 14 flower beds, kiosk
- [x] Minimap shows streets, lanes, plazas, buildings, pitch, fields + 5 new labels; HUD "Town" button + T key
- [x] `tools/townaudit.mjs` (overlaps, streets, stream/lake/villa/mall/cabin clashes, slopes, spawns, lamps, trees): all clear
- Open: buildings are solid outside shells (doors are painted, no interiors: Phase 4 "any house" work decides what is enterable); street-zone audio has no town-specific sounds yet; dambo/wetland on the new east land not built (Phase 6 wildlife); the harness full route was NOT run this phase (the sandbox's software GPU timed out), so the Phase 2 numbers come from probe.mjs.
### Phase 3: sky, time, nature, graphics ✅
- [x] `astro.js` real sun / moon / planets / stars for Lusaka; `tools/skycheck.mjs` vs astropy: PASS (sun 0.005, moon 0.053, planets 0.027, stars 0.008 deg worst)
- [x] 5,044 real stars (one draw call), planets, Milky Way + Magellanic Clouds, optional constellation lines + name labels (`skyfx.js`)
- [x] Real moon phase and position, faint by day, moonlight follows the phase
- [x] Day length setting 5 / 12 / **24** / 48 min (`clock.js`), real calendar date (or fixed season), date + season + moon + weather on the clock card
- [x] Seasons: greenness of ground and grass, dry-season haze
- [x] Weather: clear to thunderstorm, rain streaks, wet ground, fog, lightning, thunder (delayed by distance), wind link (`skyweather.js`, `rain.js`)
- [x] Rain and roof-rain loops + thunder (`audiocheck.mjs`: PASS); birds quiet in rain, frogs call
- [x] Quality tiers: `starMag`, `rain`
- Open: puddles/splashes, season colour on tree leaves, real lunar maria, a real-GPU check (see HANDOFF.md)
### Phase 4: accounts, multiplayer, characters, houses ✅ (keys pasted by you; still never run against real Firebase)
- [x] rules + tests (101 cases, selftest), shared clock/weather, local test SDK, net.js, remote players, 60-character picker, profile/home, chat, enterable town houses, private Villa gate, owner clock panel
- [x] two-tab test (tools/mptest.mjs) 35/35
- [ ] you: paste apiKey/appId, enable providers, create RTDB, deploy (HANDOFF.md)
### Phase 5: AI residents ✅ (needs the Worker deployed to hear the AI voice; the built-in lines work without it)
- [x] Talk button / E key, resident stops + turns + waves, dialogue sheet (log, 5 quick replies, text box, Forget, status line)
- [x] Worker `/npc` client with cooldown (3.5 s), rest back-off after 429/503/offline (15 / 30 / 60 / 120 / 300 s), 401 handling, 14 s timeout
- [x] `npclines.js` built-in replies (about 25 intents, needs / time / weather aware, same shape as the Worker)
- [x] Memory: last 8 turns per resident, localStorage + `/npcMemory` online, sent as history, Forget
- [x] Actions: wave, follow_player (90 s walk-along), go_mall / go_coffee / go_park / go_home
- [x] Voice blips on the voice bus, mood icon, speech bubble above the head
- [x] Worker: model variable, safety-block deflection, Retry-After passed on; `tools/workertest.mjs` 38 checks PASS (fake Gemini, real RS256 token check)
- [x] `tools/talktest.mjs` 64 checks (the real game + the real Worker code + a fake Gemini; offline lines; 429; memory; follow; hostile text)
- [x] Fixed a Phase 4 bug: solo play threw `createCharacter is not defined` (D-62)
- [ ] you: deploy the Worker, set the secret, paste the Worker address into `firebase-config.js` (HANDOFF.md)
### Phase 6: real-asset pipeline + nature (in progress)
- [x] r128 loaders, `models.js`, fallback (tested with one and both packs removed), immutable cache header for `*.glb`
- [x] 6 species from GLB with two detail levels (full / simplified triangles: 6265/1380, 3505/1500, 3182/1334, 6265/1380, 3947/1295, 4964/1148), jacaranda recolour, ground cover, all behind `?glb=1`
- [x] townaudit, rulescheck selftest, glbaudit, mptest (35): pass; no console errors in headless runs
- [ ] phone comparison; shader programs and heap are higher with GLB (HANDOFF.md); tortoise statue; GLB on by default

## Numbers (harness, desktop profile, noon unless said; "before" = Phase 0 baseline)

| Stop | Tier | Draw calls before -> now | Triangles before -> now |
|---|---|---|---|
| Villa garden | Low | 241 -> 129 | 1.81 M -> 312k |
| Villa inside | Low | 920 -> 327 | 2.61 M -> 639k (over) |
| Park entrance | Low | 809 -> 271 | 2.29 M -> 370k |
| Mall entrance | Low | 1297 -> 438 (over) | 2.12 M -> 382k |
| Mall entrance, dusk | Low | 1539 -> 556 (over) | 2.41 M -> 416k |
| Cabin #0 | Low | 1357 -> 203 | 2.68 M -> 303k |
| Villa garden / park / mall / cabin | Medium | 231 / 446 / 642 / 663 | 717k / 751k / 664k / 755k |
| Villa garden / park / mall / cabin | High | 245 / 459 / 793 / 804 | 1.04 M / 1.25 M / 1.04 M / 1.28 M |

Draw calls move by +-100 between runs because residents wander (each is ~25 calls).
Budgets (unchanged): Low 350 calls / 450k tris / 260 MB, Medium 500 / 900k / 380 MB, High 650 / 1.5 M / 520 MB.
Load: ~3.3 s of builder JavaScript in 16 steps (was ~10 s in a few blocks). Heap 250-275 MB (was ~300).
Audio: 1 context, 31-46 persistent nodes of a 70 budget (was 2 contexts, 58 nodes); first tap blocks the main thread ~35 ms (was 167 ms).

## Gotchas (things that will bite the next session)

- **Never print `public/vendor/three.min.js`** (600 KB). Use grep / `sed -n 'a,bp'`.
- Serve from **inside `public/`**. The harness starts its own server, so it does not need one running.
- Headless Chromium here renders on SwiftShader at ~2.5 s per frame. Run the harness with `--scale=0.35 --frames=2`, in the background, one profile at a time
  (`node tools/harness.mjs --profile=desktop --scale=0.35 --frames=2 > /tmp/h.log &`). A full desktop route takes ~15 minutes. FPS from it is meaningless.
- The harness auto-drops to tier Low mid-run because the game's own fps check sees the slow software GPU. Use the `[tier 0/1/2]` rows to compare tiers.
- `debug.js` must stay the **first import** in `main.js` (it wraps the AudioContext factories before the audio modules load). Its node count only ever grows for one-shots (it cannot see gain nodes being freed); the true persistent count is `meadow.audio.state().nodes`.
- In the sandbox: `export PLAYWRIGHT_PATH=<global node_modules>/` before `node tools/harness.mjs` / `probe.mjs` / `audiocheck.mjs`. A full desktop harness run takes ~17 minutes and prints only at the end; run it in the background.
- The harness now switches the governor off (`meadow.governor(false)`) and pins the tier; without that the software GPU drags everything to the lowest ladder level.
- **Everything new must take its numbers from `quality.js`** (add a field to TIERS, read it in `applyQuality` in main.js). Do not hard-code distances or counts in Phase 2+ modules.
- New buildings: call `detail.register(group)` after building (small-prop culling) and `detail.adopt(group)` for PointLights (they join the pool; never add real lights directly). Street lamps in Phase 2 = virtual lights + glow sprites.
- Positional sounds: `audio.emitter(id, { buf, gain, ref, max, size })` + `audio.place(...)`; zone levels are the MIX table in `ambience.js` (the `street` and `park` zones exist but are thin until Phase 2 gives them content).
- `detail.js` hides meshes through `layers.mask`, not `.visible`. If something "disappears" at distance, look there first (`meadow.stats().detail`).
- Tree geometry arrays are released from JS memory after upload (`trees.js` Mesher). Do not read tree vertex data after the first frame.
- Character select opens on first run and covers screenshots: in probes use `document.getElementById('charSelect').hidden = true; meadow.avatar.setCharacter('penguin')`.
- Size-dependent code when the map grows to 640 m: `config.js` SIZE, `navgrid.js` (NAV_N 480 / NAV_ORG −240 are hard-coded), `environment.js` (terrain grid, `uHalf`, fog), `minimap.js`,
  `controls.js` (edge clamp), `trees.js` (scatter limit), `layout.js` CABIN_BAND and `cabinTreeExtras` (hard-coded ±226 / −230).
- Everything has a JS **and a GLSL twin** (terrain pads in `layout.js glslLayoutDefs`, park in `parkfield.js glslPark`, road grass mask in `glslLayout`). Change both or the grass and the ground disagree.
- The Worker's `ALLOWED_ORIGINS` already lists `chiloz-world.web.app`, `chiloz-world.firebaseapp.com` and localhost 5501 / 8000 / 5000.
- The Gemini key must never be written anywhere in this project. It is set by hand with `npx wrangler secret put GEMINI_API_KEY`.
- NPC homes: `main.js` passes `cabins: { list: cabins.list.concat(town.homes) }` to `createNpcs`; a home needs `{ id, x, z, rot, spawn:{x,z} }` in the cabin frame (door spot = 3.5 m in front of the centre). Town houses are 6.4 m deep so that spot lies on the porch.
- **Town data lives in `townplan.js`** (pure, lazy `plan()`); `townbuild.js` only draws it. layout.js <-> townplan.js import each other: nothing may call `plan()` at module-evaluation time (use `roadNearestBase`, not `roadNearest`, inside layout.js top-level code).
- Walls/roofs use `lift` emissive (a share of their own colour) because the noon sun is almost overhead and vertical surfaces would otherwise be lit only by the blue sky light (same trick as cabins.js). New building materials need it too.
- Town geometry is batched per (material, 72 m cell). Add new shapes through `box / cyl / cone / dome / face / quad` in `townbuild.js`; never create one mesh per object.
- `tools/townaudit.mjs` must pass after any change to `townplan.js`.

## Real-phone baseline (G-12), 2026-11-26 — device: iPhone 7 Plus (owner-stated, 2016, a worst-case phone)
Reading 2 (in the world, dusk, camera close to dense foliage, landscape): fps 5 (217.8 ms, worst 232 ms; owner saw spikes of 500+ ms), 1,077 frames over 50 ms, 319 draw calls, 340.6k triangles, geometries 816, textures 141, shader programs 147, heap n/a (iOS), tier Low, dpr 0.7, ladder level 0/8 (the very bottom: nothing left to cut automatically). Audio manager 38/70 nodes (the 1,240 shown is the debug counter that only grows, see HANDOFF gotchas). Reading: the scene is inside the Low budget on paper (319 / 450k) yet unplayable on this phone, so the limit here is the GPU / fill rate (screen full of alpha-tested leaves) and the 147 shader programs, not triangle count. Phase 6 must reduce, not add: fewer programs, instanced trees, cheaper leaf overdraw. Newer phones still to be tested by the owner.

### Reading 1 (welcome card, preliminary)
Source: owner's screenshot of the `?debug=1` overlay on the live site (chiloz-world.web.app), phone on Airtel Zambia mobile network; browser looks like iOS Safari (exact phone model not recorded). Taken **on the welcome card, before entering the world**, so it is not a walking baseline.

| Reading | Value |
|---|---|
| fps | 22 (45.6 ms per frame, worst 78 ms), 17 frames over 50 ms |
| draw calls | 138 |
| triangles | 329.2k |
| GPU objects | geometries 199, textures 63, shader programs 91 |
| heap | n/a (iOS Safari does not expose JS heap, so heap budgets cannot be checked on iPhone; use an Android phone or Safari's Web Inspector from a Mac) |
| tier | Low, dpr 0.85, ladder level 1/8 (auto): the governor had already stepped the game down |

Reading: draw calls and triangles are inside the Low budget (350 / 450k) but 22 fps is not smooth, and the governor is already near the bottom of its ladder. 91 shader programs is a lot for a phone (compile cost, long frames at start-up). Phase 6 must not add draw calls or programs: instanced GLB trees only, shared materials.
Still needed: a second reading **while walking** in the town centre, the park and the mall (screenshot of the overlay after about 60 s in each), plus the phone model and whether battery saver was on.
