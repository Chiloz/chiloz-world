# CHILOZ WORLD — PLAN (Phase 0)

> Phase 1 note: where the build differs from this plan (terrain chunks instead of rings, culling by triangle size instead of per-building interior flags,
> 8 / 11 / 12 positional audio sources, resident caps 5 / 10 / 18) the reason is in DECISIONS.md D-15 to D-29. Budgets in section 3 are unchanged.

Written after reading the code and measuring it. Numbers marked **measured** come from `tools/harness.mjs`,
`tools/survey.mjs` or a CPU profile of the unchanged game; everything else is a design decision
(the reasons are in DECISIONS.md).

---

## 1. What the audit found

The brief's description of the zip is accurate (one difference: the folder is `Chiloz World/`, not `Penguin-World/`).
~12k lines, 50 ES modules, Three.js r128, no build step. Nothing online exists yet.

### 1.1 Why it lags on phones (measured, unchanged game)

| Stop (noon) | Tier | Draw calls | Triangles / frame |
|---|---|---:|---:|
| Villa garden | Medium | 241 | 1.81 M |
| Villa inside | Medium | 920 | 2.61 M |
| Trunk road | Medium | 637 | 2.24 M |
| Park entrance | Low | 809 | 2.29 M |
| Lake shore | Low | 477 | 1.81 M |
| Coffee shop | Low | 759 | 2.05 M |
| Mall entrance | Low | 1297 | 2.12 M |
| Mall entrance, dusk | Low | **1539** | 2.41 M |
| Cabin #0 | Low | 1357 | **2.68 M** |

A mid-range phone is comfortable at roughly 300 draw calls and 300–400k triangles. The game is 4–6x over that
**even on the Low tier**, because the "quality" setting today only changes grass density and pixel ratio.

Where the triangles are (whole scene, before culling: 3.0 M in 2,420 meshes, 14 real lights):

| Owner | Triangles | Note |
|---|---:|---|
| Trees | 1.89 M (0.64 M visible at once) | 1,080 meshes, 810 of them cast shadows. No distance LOD. |
| Terrain + grass | ~1.0 M | Terrain alone is 500k triangles (a flat 500x500 grid, fully drawn every frame, and again in the shadow pass). |
| Villa | 371k | |
| NPC bodies | 222k for 48 residents | ~4.6k each, no LOD, ~4 draw calls each |
| Park nature | 204k | |
| Player avatar | 192k | One character costs as much as the whole mall shell |
| Mall | 110k + 200k in shop interiors | Many small meshes: this is the draw-call spike |

Other measured facts:

- **Load**: ~10 s of pure JavaScript on a 2-core desktop CPU before the first frame, in a few uninterrupted tasks
  (worst single task 10.2 s). Biggest costs: geometry merging inside three.js (2.6 s), `avatar.js` (1.7 s),
  `villatex.js` canvas textures (1.0 s), `streamNearest` called per-vertex (0.65 s). On a phone that is a 30–60 s freeze.
- **GPU objects climb as you walk**: 228 geometries / 48 textures at spawn, 1,394 / 376 after one tour. Nothing is ever freed.
- **JS heap**: ~300 MB. Too high for 3–4 GB Android phones (tabs get killed around there).
- **Every frame**: `setTime()` runs the whole lighting chain (`house/park/roads/coffee/cabins/villa/mall.setNight`) 60 times a second
  even though the sun moves a fraction of a degree.

### 1.2 Why the audio is harsh (your five suspects, checked)

| # | Suspect | Verdict |
|---|---|---|
| 1 | "Crackle" noise layer | **Confirmed.** `windsound.js` builds a `crackle` buffer: white noise multiplied by a random envelope that jumps every 700 samples (63 Hz steps), high-passed at 1.5 kHz, gain up to 0.34. It is literally a crackle generator, and it gets louder near trees. |
| 2 | Noise generated on the main thread at first click | **Confirmed.** 39 s of stereo noise (24 s wind + 15 s water) is synthesised in one synchronous block inside the click handler. Measured 167 ms on a desktop CPU, so roughly 0.7–1 s frozen on a mid-range phone, exactly when sound starts. |
| 3 | Two AudioContexts | **Confirmed** (measured: 2 contexts, 58 nodes). Each has its own compressor, so the two mixes pump against each other. |
| 4 | `setTargetAtTime` every frame | **Confirmed.** 13 params (wind) + 11 (water) rescheduled 60x a second = ~1,440 automation events/s. Chrome handles it; Safari/iOS audibly zippers. |
| 5 | Non-spatial flat mix | **Confirmed.** Only two `StereoPannerNode`s. "Indoors" is detected for the old house only, so the villa, mall, cabins and coffee shop all sound like an open field. |

Two more causes I found that were not on your list:

6. The pink-noise filter state is never warmed up and the loop cross-fade is a **linear** fade of uncorrelated noise, which dips
   ~3 dB at the seam every 5–7 s (a soft "breathing" pulse). Needs an equal-power fade.
7. The waterfall is audible from 170 m and the compressors (ratio 3–3.5, threshold −16/−18 dB) are always working, which is the
   "everything mixed everywhere" feeling.

---

## 2. Free-land survey (measured: `node tools/survey.mjs`)

Current 500 m map: **14.7 ha of 25 ha is free and buildable.** Occupied: cabins/woods 2.9 ha, mall 2.1, park 1.8, stream corridor 1.6,
roads 0.7, lake 0.4, coffee 0.3, Villa 0.3, old house 0.1.

Largest free blocks (x west→east, z north→south, metres):

| # | x | z | Size | Area |
|---|---|---|---|---:|
| 1 | −250 … −38 | −164 … 64 | 212 x 228 | 4.83 ha |
| 2 | −38 … 112 | −164 … −42 | 150 x 122 | 1.83 ha |
| 3 | 174 … 250 | −164 … −26 | 76 x 138 | 1.05 ha |
| 4 | 36 … 92 | 124 … 250 | 56 x 126 | 0.71 ha |
| 5 | 154 … 250 | 32 … 104 | 96 x 72 | 0.69 ha |
| 6 | 18 … 108 | −42 … 30 | 90 x 72 | 0.65 ha |

A full town fits in 500 m only by using every block, which leaves no open meadow for the wildlife phase and puts houses against the map edge.

**Decision: grow the map from 500 m to 640 m (±320).** That adds 16 ha as a ring of new land; nothing that exists moves.
640 rather than 800 because every extra metre costs terrain triangles, nav-grid memory and walking time. Terrain goes from one
500x500 grid to camera-centred LOD rings (section 3), so the bigger map costs *fewer* triangles than today's.

### 2.1 New coordinate map (640 m)

Fixed, unchanged: **Villa (6, 212)**, old house (0, −25), lake (−140, 150), coffee shop (207, 0), mall (175, 175), 12 cabins (z −222 … −176), existing roads.

| District | Box (x, z) | What goes there |
|---|---|---|
| **Town centre** | −235 … −45, −150 … 55 | Street grid: avenues at x = −60, −110, −160, −210; streets at z = −130, −85, −40, 5, 50. Main Street is z = −40 and meets the existing trunk road beside the old house. |
| Civic square | around (−110, −40) | Town hall, post office, bank + ATM, library, police post, clinic, clock, benches |
| Market + rank | around (−85, 25) | Market stalls, bus/taxi rank, grocery, bakery, restaurant, barbershop/salon, small shops |
| School | −230 … −170, −140 … −80 | Primary school, playground, small pitch |
| Worship | (−60, −110) and (−160, 30) | Church, mosque |
| Services | (−45, 5) and (−60, 50) | Fuel station at the trunk-road junction, fire station |
| **Sports ground** | −20 … 110, −160 … −50 | Football ground (100 x 64 m pitch, small stand), water tower on the rise at (95, −150) |
| Riverside homes | 18 … 108, −42 … 30 | 8 houses |
| North-east homes | 174 … 250, −164 … −26 | 10 houses |
| East-bank homes | 154 … 250, 32 … 104 | 8 houses |
| Villa Lane | 36 … 92, 124 … 250 | 8 houses (outside the Villa plot; the plot and its pad are untouched) |
| West End (new land) | −320 … −240, −160 … 250 | 16 houses, corner shop |
| North woods (new) | whole width, −320 … −240 | Deeper forest behind the cabins: hornbills, owl, squirrels |
| East dambo (new) | 250 … 320, whole height | Seasonal wetland + tall grass: herons, lapwings, frogs, fireflies |
| South fields (new) | whole width, 250 … 320 | Maize/vegetable plots, open savanna meadow, soaring kites |

~50 new houses + 12 cabins = 62 homes for 60 residents and the players. Exact plots are generated in Phase 2 by a script that
re-runs the survey and refuses anything overlapping the stream, park, Villa pad or a road.

---

## 3. Performance budget (enforced by the harness and shown red in the `?debug=1` overlay)

| Tier | Target device | Pixel ratio cap | Draw calls | Triangles / frame | JS heap | Real lights |
|---|---|---:|---:|---:|---:|---:|
| Low | Phones, old laptops | 1.0 | 350 | 450k | 260 MB | 3 + sun |
| Medium | Good phones, normal laptops | 1.5 | 500 | 900k | 380 MB | 5 + sun |
| High | Gaming laptops / desktops | 2.0 | 650 | 1.5 M | 520 MB | 6 + sun/moon |

Frame targets (real devices only; the headless harness cannot judge them): laptop 60 fps, mid-range phone 30–60 fps with no frame over 50 ms after load.
Load target: no main-thread task over 1.5 s on a 6x-throttled CPU; loading bar keeps moving.

How the baseline gets down to budget (Phase 1, in this order, each one measured before and after):

1. **Terrain LOD.** Camera-centred rings (1 m cells near, 4 m mid, 16 m far) instead of a fixed 500x500 grid: 500k → ~60k triangles. Terrain stops casting shadows (it only receives).
2. **Trees.** Per-species LOD: full mesh < 60 m, simplified < 160 m, a crossed-card impostor beyond. All instanced per species. Shadows only for trees within 45 m (Low: blob shadow decals instead). Expected 640k → ~120k.
3. **Shadow pass.** One 1024 (Low) / 2048 (Medium, High) map over a 50 m box, casters limited by distance. Today most of the scene is drawn twice.
4. **Characters.** NPC LOD: full < 25 m, low-poly body < 70 m, hidden beyond; player avatar rebuilt to ~15k triangles. NPC cap by tier 6 / 12 / 20.
5. **Interiors only when you are there.** Mall shop fit-outs, villa furniture, cabin and coffee interiors become invisible (one flag per building) unless the player is inside or within 25 m of a door. This is the draw-call fix: 1,300–1,500 → under 350.
6. **Grass.** Low tier 6k tufts per type inside 45 m; fade ring to hide the edge.
7. **Stop the per-frame lighting chain**: `setNight` and palette only when the sun has moved > 0.05°.
8. **Free what is far**: dispose GPU buffers of district interiors after 60 s out of range (heap and texture count stop climbing).
9. **Load without freezing**: builders become generators run in ≤ 12 ms slices behind a real progress bar; canvas textures built lazily on first sight; `streamNearest` gets a grid lookup.
10. **Adaptive governor** (`quality.js`): starts from device class (touch, `deviceMemory`, `hardwareConcurrency`, GPU string), watches a 2 s rolling
    frame time, steps one knob at a time (pixel ratio → shadow size → grass → draw distance → NPC/wildlife caps) with hysteresis (down after 2 s under target,
    up only after 20 s comfortably over), never above the manual ceiling the player picks. Pixel ratio on touch devices is hard-capped at 1.5.

Lights: r128 forward rendering recompiles and slows with every real light, so a **pool** of 3–6 `PointLight`s is assigned each ~0.25 s to the nearest
lamps/windows; every other lamp is an emissive bulb + additive glow sprite + a ground light-pool decal (all instanced, zero lighting cost).
The 14 light objects in the scene today (sun, moon and sky light included) shrink to sun/moon/sky + the pool.

Staying on **three.js r128**: nothing in the plan needs a newer version, and upgrading would touch every custom shader in the project.

---

## 4. Audio architecture (Phase 1)

One module, `audio.js`, owning **one** `AudioContext`:

```
sources ─► zone/emitters ─► bus: ambience ─┐
one-shots (steps, splashes) ─► bus: sfx ───┤
UI clicks ─────────────────► bus: ui ──────┼─► master gain ─► limiter (−1 dB, fast) ─► destination
NPC blips / voice ─────────► bus: voice ───┘        ▲ ducking: voice dips ambience by 4 dB
```

- **Zones** (crossfaded by where you stand, equal-power, ~1.5 s): open meadow, woods, lake shore, town street, park, mall, indoors (generic), villa.
  A zone is a set of looping beds with target gains; position gives zone weights from the same analytic fields the world uses
  (`lakeQ`, `streamNearest`, tree density, building boxes). Indoors = low-pass + level drop driven by a real "inside which building" test for every building.
- **Point sources** use `PannerNode` (equal-power panning on Low, HRTF on High): waterfall, fountain, stream babble points, birds, frogs, shop radios, fire.
  Max audible distance is per-source (waterfall 70 m, not 170 m). A source budget keeps only the nearest N alive: 8 / 14 / 20 by tier.
- **Updates at 15 Hz**, not per frame, with `setTargetAtTime` time constants ≥ 0.1 s, so automation queues stay short.
- **Node budget**: ≤ 70 live nodes; the overlay shows the live count.
- **No stall on first tap**: beds are short files decoded with `decodeAudioData` (off the main thread) and streamed in after unlock, quietest first.
  The synth fallback renders its noise in an `OfflineAudioContext`, also off the main thread.
- **Loops**: prefer short, clean, CC0 recordings (wind, birdsong, crickets, frogs, water, footsteps), Opus in WebM with an AAC/M4A twin for Safari,
  mono, ~64 kbps, 8–20 s, loop points cut at zero crossings with an equal-power crossfade. Every file's source and licence goes in ASSETS.md.
  **Honest caveat:** this sandbox cannot download from sound libraries, so in Phase 1 I ship a clean synthesised set (no crackle layer, warmed filters, equal-power seams)
  behind the same interface, plus a ready `assets/audio/manifest.json` slot and a short list of specific CC0 recordings for you to drop in.
- **Verification**: `tools/audiocheck.mjs` renders each bed and one-shot in an `OfflineAudioContext` and fails on clipping (> −0.3 dBFS), DC offset,
  a seam discontinuity over 3x the local RMS (clicks), or energy spikes shorter than 5 ms (pops). It also writes a spectrogram PNG per bed. I cannot listen, so anything only an ear can judge is listed for you in HANDOFF.md.
- **UI**: master volume slider, mute, and per-bus sliders (ambience / effects / voices) in settings; state saved; suspend on tab hide, resume on return.

---

## 5. Time model (Phase 3, used by multiplayer in Phase 4)

- `DAY_SECONDS` becomes a setting: 5 / 12 / **24 (default)** / 48 real minutes per game day.
- Game time = `(serverNow + offsetFix) / dayLength` where `serverNow = Date.now() + .info/serverTimeOffset`. Every player computes the same hour to within
  network jitter (~50 ms real = under a game second). Offline = local clock. The scrub slider and pause become "solo/photo mode" and switch off when other players are present.
- Day length in multiplayer is one shared value at `/world/dayMinutes` (only the two owner accounts may write it).
- NPC schedules already work in game hours (`sph` = seconds per hour is passed in), so they retune automatically; only the "does this trip fit before bedtime" maths needs re-checking.

---

## 6. Data model and rules (Phase 4)

**Realtime Database only** (no Firestore): presence needs RTDB anyway, RTDB has no per-read charge, and one database means one rules file to test.

```
/players/$uid            profile, persistent        { name, char, tint, house, lastX, lastZ, updatedAt }
/presence/$uid           live, removed onDisconnect { x, z, y, yaw, anim, emote, t }   (ints: decimetres, yaw in 1/100 rad)
/chat/$zone/$pushId      short-lived text bubbles   { uid, text ≤ 120, t }   (client prunes > 60 s; rules cap length)
/npcMemory/$uid/$npcId   last 8 turns per resident  { turns: [...], t }
/world                   { dayMinutes }             owners only
```

Rules (shape per Appendix B of the brief, extended):

- `/players/$uid`: read if signed in; write only by that uid. `house: "main"`, `char: "main_penguin"` and `char: "main_bunny"` are accepted only when
  `auth.token.email_verified === true` and the email matches (penguin → josaphatkychiloz@gmail.com, bunny → spikesam019@gmail.com). Anonymous users have no email claim, so they are excluded automatically.
- `/presence/$uid`: write only by that uid, numeric fields bounded to the map, and a position inside the Villa plot is rejected unless the token carries one of the two emails
  (this makes the private house hold at the database level for what other players *see*).
- Everything validated for type and size; no wildcard writes; no data readable while signed out.
- Tested with `@firebase/rules-unit-testing` against the local emulator (`tools/rules.test.mjs`); the output goes in HANDOFF.md.

Network budget (Spark plan numbers checked on 14 Nov 2026):

| Limit | Value | What it means here |
|---|---|---|
| RTDB simultaneous connections | 100 | Hard ceiling of 100 players online at once. Fine for friends. |
| RTDB download | 10 GB / month | Presence at 6 Hz, ~40 bytes, only while moving, only for players within 120 m: 10 players together ≈ 60–90 MB per hour of play. Budget ≈ 110+ player-hours a month of *busy* play. I add an 8-visible-player cap on Low and drop to 3 Hz when more than 12 are near. |
| RTDB storage | 1 GB | Profiles + NPC memory are a few KB per player. |
| Hosting transfer | 360 MB / day | The game is 3.5 MB today; with caching ≈ 100 first-time loads per day. Audio and wildlife must stay small. |
| Hosting storage | 10 GB | Not a concern. |
| Cloudflare Workers | 100,000 requests / day, 10 ms CPU each | Not a concern. |
| **Gemini 2.5 Flash free tier** | Google no longer publishes it per model; reported at about 10 requests/min and ~250/day, with some accounts cut to ~20/day | **This is the tightest limit in the project.** See DECISIONS.md D-09: client cooldown, canned fallback, and a one-line model switch to Flash-Lite (reported ~1,000/day). |

Honest limit, as you asked: with no server, a modified client can still *move its own camera* anywhere, including into the Villa. The rules stop it from
saving that house, using the two reserved characters, or being *seen* inside by others. That is the right trade for a friends' game.

---

## 7. Phase order and exit checks

> READ GLB_PLAN.md FIRST (then PHASE6_BRIEF.md) — it supersedes PLAN.md section 7 from Phase 6 onward. Old Phase 6 (code-built wildlife) is cancelled; old Phase 7 (QA) is now Phase 11.

| Phase | Ends when |
|---|---|
| 0 Audit + plan | ✅ this file, debug overlay, harness, survey |
| 1 Smoothness + audio | Harness passes all three tier budgets on all three profiles; one AudioContext; `audiocheck` passes |
| 2 Town, park, roads, lights | Survey shows no overlaps; NPCs path to every new place; night lights within the light pool |
| 3 Sky, time, nature | Star positions checked against computed alt/az for Lusaka; day length setting; budgets still pass |
| 4 Accounts, multiplayer, houses | Two-tab test; rules unit tests pass and are shown |
| 5 AI residents | Worker tests pass; 429/offline falls back to canned lines |
| 6 Wildlife | WILDLIFE.md table; caps per tier enforced in the harness |
| 7 Final QA | 5-minute soak (`--minutes=5`) with flat heap; all Definition-of-done lines answered honestly |
