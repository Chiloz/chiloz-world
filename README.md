# Chiloz World

A cozy 3D multiplayer small town (Three.js r128, plain ES modules, no build step). Formerly "Penguin's World".

**Status:** Phase 5 done; the plan from Phase 6 on is `GLB_PLAN.md` + `PHASE6_BRIEF.md` (GLB upgrade). Earlier line: Phase 5 of 7 done (AI residents you can talk to; deploy the Worker to hear the AI voice, see HANDOFF.md). Phase 4 (accounts, multiplayer, characters, houses) is done too. Phase 0 was the audit, plan, debug overlay and test harness. See PROGRESS.md for the checklist, PLAN.md for the design,
DECISIONS.md for every call made without asking, HANDOFF.md for deploy steps.

## Folders

| Path | What |
|---|---|
| `public/` | The game. This folder is what Firebase Hosting serves. |
| `worker/` | Cloudflare Worker that proxies resident chat to Gemini (Phase 5). The Gemini key is a Worker secret, never in this repo. |
| `tools/` | Dev-only: `harness.mjs` (headless test walk + budgets), `audiocheck.mjs` (offline audio check, writes WAVs + spectrograms), `probe.mjs` (run one snippet in the headless game), `survey.mjs` (free-land survey). Not deployed. |
| `docs/` | Reference images. Not deployed. |
| `incoming/` | Raw downloaded 3D packs (nature kit, animals), one folder per pack. Not deployed. |
| `firebase.json`, `.firebaserc` | Hosting config for project `chiloz-world`. |

## Run it locally

    cd public
    python3 -m http.server 8000     # then open http://localhost:8000
    # add ?debug=1 for the performance overlay:  http://localhost:8000/?debug=1

ES modules and textures need http, so opening index.html directly from disk will not work.

## Debug overlay and tests

- `?debug=1` shows FPS, frame ms, worst frame, long frames, draw calls, triangles, GPU objects, JS heap, audio contexts/nodes and the quality tier.
  Numbers turn red when they pass the budget for the current tier (PLAN.md section 3). Console: `chiloz.perf()`, `chiloz.debugOverlay(true)`.
- `node tools/harness.mjs` walks a scripted route in desktop, iPhone and Android profiles and checks budgets and console errors.
  First time: `cd tools && npm install && npx playwright install chromium`. Options are listed at the top of the file.
  Headless runs use a software GPU, so ignore their FPS; they are for draw calls, triangles, memory and errors.
- `node tools/audiocheck.mjs` renders every ambience loop and a 40-second walk through the real mixer offline and fails on clipping, clicks,
  pops, DC offset or a bad loop seam. It writes a WAV and a spectrogram PNG of each into `tools/reports/audio/` so you can listen to exactly what was tested.
- `python3 tools/skyref.py && node tools/skycheck.mjs` checks the sky against astropy (needs `pip install astropy`); sun/moon/planets/stars must stay within 0.05 / 0.3 / 0.35 / 0.05 deg.
- `node tools/probe.mjs "meadow.stats()"` opens the game headless, runs one snippet and prints the result (`--shot=file.jpg` for a screenshot).
- `node tools/survey.mjs` prints the free-land map used to plan the town (`--size=640` previews the grown map).

## Modules (in `public/`)

| File | Responsibility |
|---|---|
| index.html | page shell, HUD containers, Three.js r128 (CDN, local fallback in vendor/) |
| styles.css | all styling |
| main.js | renderer, scene, camera, lights (+ sun shadow), texture loading, animation loop, `window.meadow` console API |
| environment.js | terrain height (with flat pads), terrain chunks with 3 levels of detail built on demand, wind, grass, sky shader (Milky Way, moon phase, clouds), day/night palette |
| astro.js | pure maths: where the sun, moon, planets and stars are over Lusaka; seasons and climate by date (tested by `tools/skycheck.mjs`) |
| clock.js | date, hour, day length (5 / 12 / 24 / 48 min), calendar choice; saved |
| skyfx.js | 5,044 stars, planets, optional constellation lines + labels |
| skyweather.js, rain.js | clear to thunderstorm: clouds, rain streaks, wet ground, lightning, thunder |
| quality.js | the Low / Medium / High table (every cost knob in one place) + the adaptive governor (9-level ladder, hysteresis, device class) |
| detail.js | distance culling of small props and small-triangle meshes, instanced culling, far buildings reduced to their shell, the pooled point lights |
| house.js | house geometry, procedural materials, furniture, collisions, night lamps |
| config.js | shared constants + HOUSE placement (x, z, rot) |
| controls.js | look/walk, ground following, wall collision |
| hud.js | clock + settings panel (time, speed, Graphics tier, sound volumes + mute) |
| parkfield.js | shape of the Park & Lake: lake bowl, plateau, stream path + water levels, cascade (JS + GLSL twins) |
| parkstruct.js | stone paths, pergola + sign, benches, arched bridge, docks + boats, gazebo, lamps, bonfire (merged into few draw calls) |
| parknature.js | shore + waterfall boulders, lily pads, reeds, flowering shrubs, ducks |
| water.js | lake / stream / cascade shader (two-phase flow, Fresnel sky reflection, foam), ripples, depth queries |
| splash.js | splash droplets, foam rings, water drops on the camera lens, waterfall spray + mist |
| audio.js | the AudioManager: one AudioContext, buses (ambience / sfx / ui / voice), limiter, looping beds, PannerNode emitters, ducking, volumes, suspend / resume |
| audiosynth.js | every ambience loop computed as numbers (in a Web Worker in the game): wind, leaves, water, crickets, frogs, birds, doves |
| ambience.js | what the world sounds like: 8 zones crossfaded by position, wind + water + wildlife mapping, splashes, footsteps |
| merge.js | geometry merge helpers |
| debug.js | performance probe (`chiloz.perf()`), `?debug=1` overlay (now also governor level + audio manager nodes), audio-node counter. Imported first by main.js. |
| assets/ | the textures that were base64 inside the old single file |

Move the house: edit `HOUSE` in config.js (x, z, rot in multiples of 90 deg). Terrain pad, grass clearing, collisions and spawn follow.
Console: meadow.setTime(21), meadow.wind(90, 1.5), meadow.teleport(x, z), meadow.stats() (quality, terrain, trees, culling, audio, load steps),
meadow.setQuality(-1 | 0 | 1 | 2) (Auto / Low / Medium / High), meadow.governor(false) (pin the tier), meadow.sound(false), meadow.volume('ambience', 0.5), meadow.zones().
Address-bar switches: `?debug=1` overlay, `?q=0|1|2` force a tier, `?gov=0` switch the adaptive governor off.

Controls: drag = look (drag left turns left, drag up looks up), WASD / arrows walk, Shift runs, P = go to the park & lake, H = back to the house.
Wading: shallow water slows you, each step splashes (sound + spray + foam ring + camera dip), the lake is wadeable to ~1 m deep.
Console: meadow.splash('enter'|'step'|'exit', power), meadow.park(), meadow.home().
The house now sits in the middle of the map (HOUSE in config.js; set x: 190, z: 0 to put it back on the east edge).

## Roads, coffee shop, minimap, controls (added)
| File | Responsibility |
|---|---|
| layout.js | road centre lines (house -> fork -> park / coffee shop), coffee shop site + flat terrain pad, grass mask (GLSL twin), tree keep-clear |
| roads.js | tarmac ribbons, two stream bridges (walkable deck, rails), lamp posts, fork signpost |
| coffeeshop.js / coffeetex.js | "The Daily Cup": exterior, patio, pergola, car park, full interior, procedural signs/menus |
| minimap.js | round heading-up minimap (top-right); click or press M for the full north-up map |

Controls: gear button (top-right) opens the settings panel; Walk/Run button or R toggles running, Shift runs while held, on touch push the stick all the way. C = go to the coffee shop. Console: meadow.coffee(), meadow.map(true), meadow.run(true).


## Riverdale Mall (added)
The mall fills the yellow zone in the south-east of the map: 100 x 70 m, three floors, an atrium open to a glass roof with a penguin fountain,
~36 enterable shops with automatic sliding doors, a food court, a two-screen cinema, a car park with ~200 stalls and a loading dock.

| File | Responsibility |
|---|---|
| malldata.js | layout constants + the store directory (names, floors, rectangles) - edit here to rename / move shops, change `MALL_NAME` |
| mall.js | shell, slabs with the atrium + escalator wells, facade, tower sign, shopfronts, sliding doors, cinema, floor/collision/ride queries |
| mallstores.js | the inside of every shop type (supermarket, fast food, cafes, jewellery, fashion, tech, arcade, cinema ...) |
| mallesc.js | escalators: instanced moving steps, scrolling handrails, hull + glass, and the ride logic (carries you up / down) |
| mallsite.js | car park, parked cars, plaza, palms, lamp posts (glow at night), fence, loading dock, totem sign |
| mallmesh.js / malltex.js | geometry batching + indoor-light materials / procedural textures and signs |

Escalators: on every floor link (ground-L1, L1-L2) there is an UP and a DOWN escalator in each of two banks. Step on one and it carries you.
Controls: K or the Mall chip = go to the mall. Console: meadow.mall(), meadow.mallAt(level 0..2, lx, lz).
The big RIVERDALE MALL sign, the shop-front boards and the car-park lamps light up at dusk (use the time slider to test).

## Log cabins in the northern woods (added)
| File | Responsibility |
|---|---|
| cabins.js | one log-cabin design (stone base, timber porch + steps, truss gable, shingle roof, stone chimney, furnished interior, lanterns) built 12 times, merged into a few draw calls; colliders, floors/steps, door that opens as you approach, night glow |
| layout.js | `CABINS` (12 sites scattered along "THE WOODS AND SOME CABINS" strip, gentle ground only), grass + tree keep-clear, extra woodland around them |

Cabins: press B or the "Cabins" chip to jump to the next one; they show as brown squares on the map.
Look: click once on the scene, then just slide a finger on the trackpad (no click-and-hold). Esc frees the cursor. Settings has "Look" (move / click-and-drag) and "Look speed".
Touch: Stick button (J key, or settings) shows an analog joystick on the left; drag anywhere else to look.


## Residents (NPCs), your house, joystick fix (added)
| File | Responsibility |
|---|---|
| cast.js | the Cast file's character builder as an ES module: 30 penguins + 30 rabbits (outfits, builds, colours) |
| navgrid.js | 1 m walk grid of the whole map (colliders, water, bridges, mall + villa ground floor, roads) + weighted A* |
| npc.js | the 60 residents: personality, needs, daily planning, walking, gestures, name/thought tags, minimap dots |

Each resident owns a cabin in the woods (5 per cabin). They sleep there (hidden inside), wake in the morning, then THINK: mall, coffee shop, park, visiting a friend, home or wandering,
chosen from needs (sleep, hunger, company, fresh air, shopping, caffeine) x personality x time of day, minus recent visits and distance, and they leave early enough to be home by bedtime.
They walk through the mall's glass doors into the ground-floor concourse, sit on the coffee patio, stroll the lake path, stop to chat when they meet, and wave when you come close.
Settings: "Residents (NPCs) shown nearby" Off / Few / Normal / Many (all 60 are always simulated; this sets how many get a 3D body at once).
Console: meadow.npcs.where(), .send('Kofi','mall'), .tp('Kofi'), .stats().

Your house is now the Expensive House (the Villa): you start in its front garden, H goes there, Shift+H inside the hall, G visits the big house in the middle of the map.
The minimap marks it (gold pin, plot, pool) and shows every resident (blue penguins, pink rabbits).
Joystick / WASD are now relative to what the camera shows; before, Side view was rotated 90 degrees, so up/right moved you the wrong way. The stick also always stops when released anywhere.


## Phase 2 files

- `public/townplan.js` the plan (streets, lanes, buildings, houses, lamps, trees, places) + keep-clear rules + GLSL grass mask
- `public/townbuild.js` draws the town (batched)
- `public/streetlights.js` instanced street lamps
- `public/parkplay.js` park playground, picnic shelters, flower beds, kiosk
- `tools/townaudit.mjs` geometry audit: `node tools/townaudit.mjs`


## Phase 5: talking to the residents
| File | Responsibility |
|---|---|
| talk.js | the "Talk to ..." button (E), the dialogue sheet, the Worker request (cooldown, rest back-off, 401), memory (localStorage + `/npcMemory`), actions, voice blips |
| npclines.js | built-in replies when the AI is not available: ~25 intents, needs / time / weather aware, same `{ say, mood, action }` shape as the Worker |
| npc.js | new states TALK (stands, turns, listens) and FOLLOW (walks with the player), `nearest()`, `startTalk / endTalk / startFollow / act / speak / info` |
| net.js | `getIdToken()`, `loadNpcMemory()`, `saveNpcMemory()` |
| worker/src/index.js | `/npc`: sign-in token check, origin allow-list, rate limits, Gemini call (model from `GEMINI_MODEL`), JSON reply |

Controls: walk up to a resident and press E (or tap Talk). Esc / the cross / walking away ends it. Console: `meadow.talk.state()`, `meadow.talk.open('Kofi')`, `meadow.talk.send('hello')`, `meadow.npcs.startFollow(meadow.npcs.find('Kofi'), 60)`.
Tests: `node tools/workertest.mjs` (Worker, no network), `node tools/talktest.mjs` (the game + the Worker + a fake Gemini; needs playwright, uses port 8000 / 5501 / 5000).
