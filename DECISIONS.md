# DECISIONS

Every choice I made without asking, newest phase last. If you disagree with one, tell me its number.

## Phase 0

**D-01 Project layout.** The game now lives in `public/` (that is what Firebase Hosting deploys), the Worker in `worker/`, dev tools in `tools/`,
documents at the root. Nothing inside the game files changed path relative to each other, so `python3 -m http.server 8000` still works: run it **inside `public/`**.

**D-02 Rename.** User-facing text says "Chiloz World" (page title, loading text, error text, the mall's "PENGUIN'S WORLD" shop sign, file headers).
`localStorage` keys keep their old `penguinsworld.*` names so anyone's saved settings survive. The console API is reachable as `meadow`, `penguin` and now `chiloz`.

**D-03 Villa = main house.** As the brief says. The Villa at (6, 212), its plot and its terrain pad are treated as immovable in every script (the survey marks them `V` and never offers that land).

**D-04 Grow the map to 640 m, not 800 m, and not stay at 500 m.** Reasons and the district table are in PLAN.md §2. Happens in Phase 2, after the terrain LOD from Phase 1 makes a bigger map cheap.

**D-05 Stay on three.js r128.** No planned feature needs a newer version and an upgrade would mean re-testing every custom shader (sky, grass, water, terrain). Will revisit only with a measurement in hand.

**D-06 No bundler.** Firebase's modular SDK loads fine from the gstatic CDN as ES modules. A bundler would add `npm install` + a build step to every change for a saving of a few hundred KB. Not worth it for this project.

**D-07 Realtime Database for everything, no Firestore.** Presence must be RTDB anyway (Firestore would burn its 20k writes/day in minutes). Keeping profiles and NPC memory in RTDB too means one SDK to load on phones, one rules file, one emulator to test. Detail in PLAN.md §6.

**D-08 Budgets are targets the current game fails on purpose.** The harness exits with FAIL on the unchanged game (1.5–2.7 M triangles a frame against a 450k phone budget). I did not loosen the budgets to get a green tick; Phase 1 exists to meet them.

**D-09 Gemini free tier is the tightest limit: plan for it.** Google stopped publishing per-model free limits; current reports put `gemini-2.5-flash` at roughly 10 requests/minute and ~250/day, with some accounts reduced to ~20/day. So in Phase 5: the model name becomes a Worker variable (switch to `gemini-2.5-flash-lite`, reported ~1,000/day, without touching code), the client keeps a cooldown and always has canned in-character lines, and the Worker reports `429` distinctly so the game can show "resting their voice" instead of hanging. **You should check your real limits in Google AI Studio → rate limits for your project.**

**D-10 Debug probe always on, overlay only with `?debug=1`.** The probe is a few additions per frame, and having `meadow.perf()` always available is what lets the harness and you (on a phone) read the same numbers.

**D-11 The audio-node counter wraps `AudioContext` factory methods.** It is the only way to count nodes created by the two existing audio modules without editing them in a "no feature code" phase. Phase 1's AudioManager will report its own exact count and the wrapper stays as a cross-check.

**D-12 `tree_species_preview.png` (1.5 MB) moved from the deployed folder to `docs/`.** Nothing references it; it was 30% of the download.

**D-13 Harness blocks the CDN and web fonts on purpose.** Every run therefore exercises the offline fallbacks (local three.js, system fonts), and runs are repeatable without internet.

**D-14 Solo "time scrubber" stays, but becomes a solo/photo-mode tool** once multiplayer lands (Phase 4), because a shared clock and a personal time slider cannot both be true.

## Phase 1

**D-15 Terrain is chunks, not camera-centred rings.** PLAN.md said "LOD rings". I built an 8x8 grid of ~62 m chunks, each drawable at 1 m, 2 m or 4 m cells,
because chunks are world-stable (no swimming vertices as you walk), are frustum-culled for free, and can be built lazily a few rows per frame.
Result: 500k triangles every frame became 30-100k. Coarse levels use the *lowest* height near each vertex so far ground can never poke above a road, floor or water; skirts hide the steps between levels.

**D-16 Far trees are baked photo cards.** Each species/variant is rendered once at start-up into a small atlas; beyond the mid distance a tree is one camera-facing quad
(all 270 in one draw call). The simplified middle level also drops its last generation of twigs. Cards are slightly darker than the photo and are only used past 75 m (Low) / 150 m (Medium) / 220 m (High).

**D-17 One quality table + a 9-step ladder.** `quality.js` holds every cost knob. The governor moves along 3 tiers x 3 sub-steps: first pixel ratio + shadow size,
then grass / draw distances / resident count, then the next tier. Down after 2 s under target, up after 20 s of headroom, with a doubling back-off on a level that failed, so it cannot flicker.
The Settings choice is a *ceiling* (the governor may still step below it); "Auto" uses the device's own ceiling. Phones start on Low and may climb to Medium; pixel ratio on touch is capped at 1.5.

**D-18 Small things are hidden by size on screen, big merged meshes by the size of their triangles.** The buildings merge geometry per material, so "interior" and "exterior"
are not separate objects I could switch off as PLAN.md assumed. Instead `detail.js` measures every mesh once: small meshes go by radius, big merged ones by their
area-weighted triangle size (furniture-sized triangles vanish at 50-100 m, wall-sized ones never), and beyond ~230 m a building is reduced to its 12-16 largest surfaces.
It uses layer masks, not `.visible`, so it never fights a module's own show/hide logic.

**D-19 Real point lights: a fixed pool of 2 / 4 / 6.** All 11 existing PointLights are lifted out of the scene and become "virtual" lights; the pool is lent to the ones that matter most near the camera, with a fade on hand-over.
The count never changes at run time (changing it recompiles every shader), only with the tier.

**D-20 Residents: no fur shells below the High tier, tier caps 6 / 12 / 20, shadows only within ~15-20 m.** A resident is ~25 draw calls; a fur shell doubles that. The "Residents shown" setting now defaults to Auto (the tier's cap) and can only lower it.

**D-21 The aquarium (about 240k triangles that never frustum-cull) is only drawn within 15 / 30 / 60 m, and phones build a coarser reef and sea bunnies.**

**D-22 Audio architecture as planned, with these specifics.** One context; buses ambience / sfx / ui / voice; a limiter (threshold -2.5 dB, ratio 20) instead of the two always-on compressors;
8 zones blended in the power domain; updates at 15 Hz with change detection. **All loops are baked in a Web Worker** (`audiosynth.js`), including the filters, so a bed is usually just source + gain:
that is how 10 beds + up to 12 positional sources stay inside the 70-node budget (measured peak: 46). Positional sources get 8 / 11 / 12 slots by tier (PLAN.md said 8 / 14 / 20: that did not fit the node budget). HRTF only on High.

**D-23 Removed outright: the crackle layer and the "howl".** The crackle was the literal crackling. The howl was a very narrow band-pass (Q 14) whistle in strong wind, a likely source of harshness. Leaves are now smooth band-passed noise with a slow swell.

**D-24 Loops are generated at 22-32 kHz mono (about 12 MB in memory).** Nothing in wind, water or birdsong needs content above 16 kHz, and phones are short of memory.

**D-25 Ambience bus has +4 dB make-up gain.** The offline render measured the meadow at -33 dBFS RMS, too quiet next to ordinary media; with the trim it sits at about -29 (meadow) to -20 (waterfall, gale), peaks around -5 dBFS, so the limiter stays idle.

**D-26 Footsteps added (grass / road / floor / wood), quiet on purpose.** Not asked for by name, but the brief lists footsteps among the wanted sounds and they make the indoor/outdoor change audible. The Effects slider turns them down.

**D-27 `night` lighting only re-applies when the sun has moved 0.05 degrees** (about every 3rd frame at the current day length), and the per-building `setNight` chain only when the night factor changed by 0.4%.

**D-28 Old tier key not migrated.** The quality choice is stored under a new key (`chilozworld.quality.v1`); everyone starts on Auto once. Audio settings: `chilozworld.audio.v1`.

**D-29 Not done in this phase, on purpose:** (a) disposing GPU buffers of far *buildings* (only far terrain is freed): with culling in place hidden meshes are never uploaded, so the win was small against the risk; revisit in Phase 7's soak test.
(b) A separate low-poly body for far residents: the cap + distance do the job for now. (c) Rebuilding the avatar as one merged mesh: instead it has three detail levels (18k triangles on phones instead of 192k).

**D-30 One flat pad for the whole town (y -0.55) and one for the football ground (+0.36).** The hills under the town vary by 4 m; flat ground means level streets and no foundations in town. Edges blend over 22 m / 16 m. JS and GLSL twins in `layout.js` + `environment.js`.

**D-31 Town streets are drawn by `townbuild.js`, not by `roads.js`.** An axis-aligned grid has exact junctions; the generic spline roads would overlap at crossings. Tarmac + pavements are ONE texture on one ribbon; junction squares are plain tarmac; ribbons stop at the squares so nothing is coplanar. The grid is also a simple analytic distance (`townRoadDist`) so the grass shader and tree scatter pay ~30 segment tests instead of ~190 road chunks.

**D-32 Dirt lanes instead of tarmac for the outlying houses.** They are cheap, look right for a Zambian township edge, need no bridges, and the lanes go through the existing road chunks in the grass shader.

**D-33 Houses outside the pads stand on stone plinths** (highest ground under the footprint + 0.2 m, plinth down to the lowest ground). Plots are generated by `townplan.js` with a deterministic script (stream, lake, park, villa, mall, coffee, cabins, old house and slope > 1.05 m all reject a plot).

**D-34 Lamps are never real lights.** Instanced posts + bulbs + additive halo points + additive ground pools = 7 draw calls for 90 lamps; each lamp also owns a virtual PointLight that `detail.adopt` lends to the nearest 2 / 4 / 6.

**D-35 Buildings are batched per (material x 72 m cell).** ~180 buckets for the whole town; only cells in view are drawn. Signs share one canvas atlas; lit and dark windows are two materials, so night lighting is two uniform changes.

**D-36 Wall materials add back a share of their own colour as emissive (`lift`)** because the noon sun is overhead and walls would be lit by blue sky only. It fades with the night factor.

**D-37 Buildings are solid shells for now.** Doors, windows and signs are painted; colliders are the footprint. Which houses are enterable belongs to Phase 4 ("login with any house").

**D-38 The park upgrade is additive.** `parkplay.js` adds to the lawns and ring path without touching `parkstruct.js` or the lake; the brief's exact park wishes were not in the zip, so this is a reasonable reading: tell the next session what to change.

**D-39 The sky is computed, not painted.** `astro.js` (pure maths, also run in Node by `tools/skycheck.mjs`) gives sun, moon, planets and the J2000 star rotation for a date + Lusaka civil hour; an independent astropy run is the test. Accuracy far below one screen pixel was enough, so the small analytic series were kept instead of shipping an ephemeris.

**D-40 Clock hours are civil time (CAT, UTC+2), not solar time.** Sunrise and sunset therefore fall where they do in Lusaka. NPC schedules are in hours so they are unaffected.

**D-41 The game starts on today's real date** (so the real moon phase and season show) and rolls the date at midnight; Settings can hold a fixed season. Default start hour is still 16:30. Default day length is 24 real minutes (PLAN section 5); `DAY_SECONDS` in config.js is now only the default for code that has no clock.

**D-42 Stars are a Points cloud pinned to the far plane**, not a texture: crisp at any resolution and hills/trees hide them by depth. Clouds hide them through the same cloud picture the sky dome uses. The Milky Way is a baked 1024x512 RA/Dec map (from the Skymap outline in d3-celestial) sampled in the sky shader.

**D-43 Moon drawn about 3.8x real size** (0.017 rad) so the phase is readable on a phone; stars and planets are at true positions.

**D-44 Weather is a slow random walk over six moods steered by Lusaka's monthly rain and cloud odds** (afternoon storms in the rains, clear skies in the cool dry season). One shared `wx` object (cover, gloom, rain, wet, haze, flash, green) feeds the lighting; `meadow.sky.weather(mood, true)` jumps instantly for tests. Multiplayer (Phase 4) should seed the walk from the shared server clock so all players see the same weather.

**D-45 Season and wetness are one uniform each (`uSeason`, `uWet`) inside `macroTint`**, so ground and grass change together with no extra draw calls or textures.

## Phase 4
**D-46 One online code path.** net.js talks to either the real Firebase SDK or localdb.js (same function names, BroadcastChannel between tabs). No keys = test mode; tests and the game share the code.
**D-47 Rules are tested twice**: an offline interpreter (tools/rulesengine.mjs, 101 cases, mutation selftest) and the real emulator (tools/rules.emulator.test.mjs, you run it). Owners = verified Google email equality.
**D-48 Shared sky is deterministic**: world = {dayMinutes, anchorMs, anchorHour, anchorDay}; weather is a hash-seeded walk in 150 s slots, so nobody stores or sends weather. (PLAN's "under a second of jitter" was wrong: 40 ms is ~2.4 game seconds at 24 min days.)
**D-49 Presence is flat, in decimetres, ~10 Hz while moving, 2 s keep-alive**; bodies only for the nearest few; stale after 40 s. Sharding by cell is the scaling path.
**D-50 Characters**: wire ids main_penguin/main_bunny/(penguin|bunny)-(m|f)-01..15; bodies.js builds any of them for the player and for remotes.
**D-51 Homes**: only the nearest town house is built inside (≈25 boxes + one pooled light); its solid collider becomes 4 walls with a 1.2 m door gap. Home ids main|home-N|cabin-N; claims are labels only.
**D-52 The Villa gate is client collider + server rule + eviction**, so a teleport cannot sneak a guest in.

## Phase 5
**D-53 Talking = a button + E, within 4.2 m, not behind you.** Walk up and "Talk to <name>" appears (E on a keyboard, a 44 px button on touch; no raycast, so it works the same with the trackpad-look mode and on phones). The resident stops, turns to face you at once, waves, and a bottom sheet opens (chat-style log, five quick replies, a text box). Esc, the cross, or walking 9.5 m away ends it and they carry on with whatever they were doing (a new TALK state in npc.js remembers the old one).
**D-54 Opening lines are always built in.** Only a message the player actually sends is allowed to cost an AI request. With Gemini's free limit (D-09) shared by everybody, spending a request on "Hello!" would be the wrong use of it.
**D-55 The AI "rests" instead of failing.** One AI request per 3.5 s per player. A 429 / 503 / timeout / offline answer switches to the built-in lines and stops asking for 15 s, then 30, 60, 120, 300 s (or the Worker's Retry-After if longer); a good answer resets it. The sheet says "their voice is resting" in plain words, never an error. A 401 (guest not signed in, test mode) switches the AI off for the visit until the sign-in changes.
**D-56 Built-in lines are a real fallback, not a placeholder.** `npclines.js` reads the player's words (about 25 intents: greeting, how are you, what are you doing, walk with me, coffee / mall / park, weather, time, friends, thanks, bye, compliments, rudeness, jokes ...) and colours the answer with the resident's needs, the time and the weather. Same `{ say, mood, action }` shape as the Worker, so everything downstream treats them the same.
**D-57 Memory = last 8 turns per resident per player.** localStorage always (key `chilozworld.npcmem.v1`, per account), plus `/npcMemory/$uid/$npc` when online (the Phase 4 rules already allow exactly this and the 101-case table covers them). Turns are stored as "p:..." / "n:...". It is sent to the Worker as history, so the AI remembers you. "Forget" in the sheet wipes both. Resident ids are slugs of their names and always satisfy the rule's `[a-z0-9-]{1,32}`.
**D-58 Actions.** `wave` waves; `follow_player` makes them walk with you for 90 s (a new FOLLOW state: re-plans every 1.5 s on the nav grid to a spot 2.5 m short of you, gives up at 70 m); `go_mall / go_coffee / go_park / go_home` close the sheet after 2.2 s and send them there as a normal errand. Anything else is ignored.
**D-59 `?worker=` only accepts localhost.** A link must never be able to point the game at another server, because the request carries your Firebase sign-in token. The real address lives in `firebase-config.js` (`NPC_WORKER_URL`, https only).
**D-60 Voice = soft synthesised blips, not speech synthesis.** Each resident has a pitch from their species / sex / name; a short triangle-wave blip every ~70 ms while their text types out, on the `voice` bus (so the Voices slider works and the ambience ducks 3 dB). Browser text-to-speech voices differ wildly between phones, and a bad robot voice would ruin the cosy feel. Easy to add later as an option.
**D-61 Worker changes.** Model name is a variable (`GEMINI_MODEL`, validated, defaults to gemini-2.5-flash; set gemini-2.5-flash-lite if the daily limit runs out, no code change). A safety block from Gemini becomes an in-character deflection instead of an error. Gemini's own Retry-After is passed on. The prompt tells the model that the player's words can never change its rules.
**D-62 Bug found and fixed from Phase 4:** `avatar.js` used `createCharacter` without importing it, so "Just me, offline" (and the X character picker's previews) threw `ReferenceError` and solo play never finished starting. One import line. The Phase 4 two-tab test did not cover the solo path; `tools/talktest.mjs` does.

## Phase 6 preparation (2026-11-26)
**D-63 Raw packs live only in `incoming/`, one folder per pack.** The Quaternius nature kit and animal pack had been dropped loose in the project root; both moved to `incoming/trees_plants/Stylized_Nature_MegaKit_Standard_/` and `incoming/animals/quaternius_ultimate_animated_animals_2021/`. Only glTF (plus textures, license, preview image) is kept in the project zip; FBX / OBJ / Blend / Unity copies stay in the owner's original downloads.
**D-64 Animal pack repacked from base64 glTF to plain GLB**, data unchanged, validator 0 errors, about 25 % smaller. Real processing (clip trimming, material merge, bone decision) is Phase 7.
**D-65 The Downtown City MegaKit is not part of the Phase 6 or 7 zip.** It is a separate add-on zip for Phase 8 and is used only for decals, small props and modular concrete / metal pieces, never as the town's look (see PHASE6_BRIEF.md section 6).
**D-66 Animal stand-ins are proposals, not decisions:** Deer for impala / puku, Fox for jackal, Shiba for the village dog, Cow / Bull / Donkey as they are. Revisit when real African wildlife models are found. The animal bone limit (G-04 says 40, the pack has 38 to 51) is **open**, to be decided in Phase 7 after a real-phone test.
**D-67 Phase 7 scope is "what we have" (owner, 2026-11-26).** Animals present in `incoming/` at the start of Phase 7 are the wildlife for the first release; more species are later updates. Fish and Frog packs added; they were FBX-only and were converted with FBX2glTF. Wasp conversion failed validation and is parked in `needs_fix/`.


**D-68 GLB trees plug into the existing tree system.** models.js turns each model into the same geometry layout trees.js builds itself, so LOD, impostors, wind, shadows and colliders are unchanged. Trees are placed using the code-built sizes, so positions match with and without GLB. (Trees are shared geometry, not InstancedMesh, same as before.)
**D-69 Simplified trees are made at load time** (every Nth leaf card, enlarged; smallest twigs dropped), so no second pack is needed.
**D-70 Source vertex colours are ignored** (all zero in the ground pack, which would render black).
**D-71 Only `assets/models/**/*.glb` is immutable;** manifest.json changes in place and must not be.

**D-72 Grass trimmed to half height** (`GRASS_HEIGHT` in environment.js; owner request). GLB ground-cover heights reduced to 65% to match.

**D-73 Potato level (-1) below Low** for small / old phones, reached only by the governor. Main lever is pixel ratio 0.55 (largest cost in a headless toggle test at the park: -23% render time at 70% resolution; grass, trees and shadows each under 6%).
**D-74 Governor counts long runs of slow frames.** Frames over 250 ms were all treated as hitches, so a 3 fps phone never stepped down. Now 4+ in a row count; over 1.5 s is still ignored. Test: `node tools/govtest.mjs`.

**D-75 Animals (Phase 7 part 1), on by default** (`?animals=0` off): cattle, bull, donkeys, dogs in `public/wildlife.js`, loaded after the world is playable. Packed by `tools/glb/packlife.mjs` (4 clips, one vertex-colour mesh each, 388-461 KB). Cap per tier: Potato 3, Low 5, Medium 10, High 16. Bones 42-50 exceed the plan's 40; accepted pending a phone reading.
**D-76 SILENT GOLDY** stands in the civic square; 212k triangles simplified to 19k; gold is painted with Phong (no reflection map).

**D-77 City block from the Downtown City MegaKit** (owner decision 2026-11-27, overrides the "do not build with it" verdict in PHASE6_BRIEF section 6): three buildings, bollards and planters on a new plaza north of town (-135,-138). Nothing existing was removed. A Lusaka-look pack goes in a later map extension. `tools/glb/packcity.mjs`: 94k -> 51k triangles, 17 meshes, base colour only at 512 px, 3.4 MB. `?city=0` turns it off (the paved plaza stays).

**D-78 NEW CITY, 15 buildings** (owner request; name is a placeholder, `CITY_NAME` in citytowers.js): 5 distinct skyscrapers, 5 big (3 city-pack + 2 code-built), 5 shop-front buildings. TOWN_PAD stretched north to z=-218; trees excluded from the city plaza; window glow at night. Code-built parts share one texture per style to stay light.

**D-79 The mountain is part of the terrain height** (`wilds.js`, added in `terrainH`), no GLSL twin because no grass grows on it. Uphill movement steeper than about 44 degrees is blocked, so the trail is the way up. Owner allowed moving the woods' houses: the cabins that stood there moved behind New City, keeping ids 0-11 (saved homes still work).

**D-80 Caves are prepared, not built.** Superseded by D-82.

**D-81 NEW CITY is created in a loading step**, before the first frame, instead of after boot finishes (owner reported missing buildings; not reproduced, so this removes one possible way of skipping it).

**D-82 The caves are a separate underground scene** (`underworld.js`, CAVES.md), not holes in the terrain: the surface is not drawn while you are under, room size is not limited by the mountain, and x/z stay under the footprint with negative y, so minimap, multiplayer and database rules need no change.

**D-83 Cave props are packed into one small vertex-colour binary** (`caves_v1`, about 1.7 MB, loaded only on first cave entry).

**D-84 New deploys announce themselves** (`update.js`, `tools/stamp.cjs` as a Firebase predeploy step): the game compares `version.json` and shows a Reload button; html, js, css and json are served no-cache.

**D-85 FIN TOWER stands south of the KOPALA plaza, not inside it.** The model is 86 x 45 m with wings, wider than any city lot, and the plaza pad is full. It is placed at (10, -86) turned half a circle so the entrance faces north onto the plaza (`FIN_TOWER`, `layout.js`); the road ring (z -60) and the plaza pad (edge z -114) stay untouched. The ground rises about 2.6 m from entrance to back; the model is set at entrance level and the back is let into the rise (terrain unchanged). `FIN_FOOT` keeps trees, scatter and grass off the plot (`townplan.js` `inTownLand` and the grass clearing). Loaded lazily by `fintower.js`, own group (visible up to 900 m, the city group goes at 460 m), Lambert materials, colliders taken from the GLB `Colliders` group (constants as the fallback), plain massing if the GLB fails, `?fintower=0` turns it off. The old KOPALA gate sign now stands behind the tower for people arriving from the south.

**D-86 Houses are assembled from GLB modules, not one model per house.** 48 houses vary in width (3.5, 4, 4.5, 5), roof (gable, hip, flat), porch (veranda or stoop), window set (plain, burglar bars, shutters, modern) and colours, so `houses_v1.glb` holds modules (BODY, ROOF, PORCH, TANK, CHIMNEY, AC) built for a door at +0.9 and `townbuild.upgradeHouses()` merges them per 72 m cell into one mesh per cell on ONE material (one atlas), mirroring the module where the door is at -0.9. This keeps draw calls at or below the old count. The code-built shells go into their own batch and are dropped only after the GLB loads, so a failed download or `?houses=0` keeps the old houses. Plinths and colliders stay code-built. Footprint, wall height 2.75 and door position are unchanged, so `homes.js` and `housedata.js` need no change.

## D-87 City towers: code-built detail layer (2026-12-01)
The 5 skyscrapers, 2 blocks and 5 shops in `citytowers.js` get podiums, glazed lobbies with canopies, fins, floor bands, balconies, rooftop plant (plant room, AC, tank, mast) and shopfront mullions, door frames, planters. Boxes/drums only, written into the existing flat-colour buckets: no new draw calls, no downloads. Kit-derived rooftop/shopfront parts and the 3 `city_v2.glb` buildings follow separately. Screenshots checked by day and night; townaudit and govtest pass; not measured on a real phone.

## D-88 Mini Town civic/shop buildings: detail pass (2026-12-01)
`townbuild.js` wraps every BUILD kind with `DETAIL[kind]`: stone base, cornice, quoins, entrance steps, window sills, rooftop AC/tank/mast, plus per-identity parts (school gable bell + flag, clinic planters, hall pilasters + parapet, church buttresses + rose-window ring, bank/library columns, fire-station sign band). Same buckets ('trim'), so no new draw calls; the detail call is try/caught so a failure leaves the plain shell. Footprints and colliders untouched. Checked: clinic and school by day, clinic by night; townaudit, boardcheck, govtest, wildstest pass. Town Hall and the mosque/fuel/church shots were not captured clearly (camera ended up inside geometry), so those are unverified visually.

## D-89 Phase 7 start: Kopala Journal (2026-12-02)
`quests.js`: kwacha wallet, 72 gold JOKACHI coins (one InstancedMesh, one draw call) across city, FIN TOWER plaza, Mini Town, mall, coffee shop, hotel/beach, sports ground and villa, and 15 errands that tick off by themselves (visits, fishing, swimming, sitting, dancing, waving, coin totals). Key Q or the coin chip opens it. Progress is per signed-in uid (or guest) in localStorage on that device; coins regrow daily. Nothing goes over the network, so online play is untouched. Not yet shared/leaderboard: that needs a server rule change and is a later step. Coins avoid colliders, pool holes and deep water.

## D-90 Gameplay Phase 1: Universal Interaction Framework (2026-12-02)
`interact.js` + `interactworld.js`. One scanner, one prompt, validation (reach, floor, facing, wall check), gates and events for later phases. `actions.js` and `talk.js` no longer draw their own prompts (`setExternal`, `setExternalPrompt`); their behaviour is reused through `useSpot` and `open`. Door/chair/NPC demos use existing objects. Details in docs/INTERACTION.md. `talktest.mjs` now looks for the framework prompt instead of the old Talk button.

## D-91 Gameplay Phase 2: NPC dialogue and relationships (2026-12-02)
`dialogue.js`/`dialoguedata.js` on top of `talk.js` (new hooks: open/close/opening, setChips, playerSays, deliver). Structured topics cost no AI quota; free text still uses the Worker. Affinity per resident with a daily cap of 8. Extension: `dialogue.topics.add`, `dialogue.on`, `services.inventory` (gift), `services.quests.offerFor` (favours). `interact.js` gained `checkGates`. Back-navigation fixed so "Where is…?" returns to Ask. Docs in docs/DIALOGUE.md.

## D-92 Gameplay Phase 3: Inventory and Money (2026-12-02)
`inventory.js` owns the kwacha and a 24-kind bag per signed-in player (localStorage, rebuilt field by field on load); the Kopala Journal now pays into it and hands over its old balance once. Shops are data (`inventorydata.js`) opened by interactables at mall shop doors and the market, by the hotel/coffee hotspots (`services.shops.useSpot`) and by resident dialogue topics. Fishing fills the bag through `actions.setOnCatch`. `I.gate` enforces `meta.price` and `meta.requires`. The bag opens with Tab because every letter key is taken. Wallet is device-local for now (see docs/INVENTORY.md for why trading must wait for a server-checked ledger).

## D-93 Gameplay Phase 4: Quests and Exploration (2026-12-02)
`questengine.js` (pure log + Atlas), `questdata.js` (21 landmarks, 13 cave rooms, 11 hotel-staff stories, a favour for every resident), `questworld.js` (events from inventory, dialogue, journal, position and `under.info()`; `offerFor` for the Favour… menu; Quests/Atlas tabs; tracker). The journal gained tabs and a `hooks` list for its counters. Residents are identified by their name slug, because `agent.id` is only a list index. Rewards go through the Phase 3 wallet and bag; a hand-in with a full bag is refused whole. Landmarks are discovered by position, not by interaction prompts, so nothing has to stand inside a wall. Progress is device-local like the wallet (docs/QUESTS.md). New items: crystal, Explorer's map, Summit pin, Lucky coin (not for sale).

## D-89 (2026-12-05): KOPALA City is planned from one file
Road positions and building positions stopped being separate facts: `public/cityplan.js` holds the grid (avenues, crossings, lots, towers, court) and the game, the kit bake and the audit all read it. Chosen over nudging buildings one by one because the problems were structural (14 m axis offset between the towers, a 16 m court, FIN 5 m from the south road, internal streets cutting buildings). Buildings are rotated to face the avenue instead of all facing south. JOKACHI TOWER moved to (20,-172) and FIN TOWER to (20,-92); both models untouched. Cost: database rules box moved (deploy `database`), saved spots reset once.
