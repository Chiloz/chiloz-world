# PHASE 6 BRIEF — start here (written 2026-11-26)

Read order for any chat: `HANDOFF.md` → `GLB_PLAN.md` → this file → `DECISIONS.md` → `PROGRESS.md`.
This file says what is in the zip, what was checked, what is missing and what Phase 6 must do first. Rules are in `GLB_PLAN.md` (G-01 … G-13); nothing here overrides them.

## 1. Where everything is

| Path | What | Phase |
|---|---|---|
| `public/assets/models/trees_v1.glb`, `ground_v1.glb`, `manifest.json` | first processed packs (8 trees, 10 ground models) | 6 (use now) |
| `incoming/trees_plants/Stylized_Nature_MegaKit_Standard_/glTF/` | raw Quaternius nature kit, 68 models (CC0) | 6 (make more packs with `tools/glb/pack.mjs`) |
| `incoming/animals/quaternius_ultimate_animated_animals_2021/glb/` | 12 rigged animals as GLB (CC0) | 7 |
| `incoming/animals/quaternius_animated_fish_pack/glb/` | 7 fish, converted from FBX (CC0) | 7 |
| `incoming/animals/quaternius_easy_animated_enemy_pack_2019/glb/` | Frog, Rat, Snake, Snake_angry, Spider converted from FBX; Wasp broken, raw FBX in `needs_fix/` (CC0) | 7 |
| `incoming/buildings_props/` | empty. City pack comes as a separate add-on zip | 8 |
| `incoming/characters_reference/` | empty | 9 |
| `tools/glb/` | `pack.mjs`, `glbaudit.mjs` (run `npm install` inside once) | all |

Raw packs in `incoming/` are never deployed (not under `public/`). The loose copies of the nature and animal packs that used to sit in the project root were moved here, so the root is clean again.

## 2. Phase 6 task list (from GLB_PLAN.md, in order)
1. **G-12 real-phone baseline first.** Only the owner can do this: open the game with `?debug=1` on a real low-end and a mid-range phone and send fps, draw calls, triangles, heap. Until it is in PROGRESS.md, all budgets stay "proposals". If the owner has no numbers yet, still build the pipeline, but say so plainly and do not claim budgets are met.
2. Vendor the **r128-matching** classic-script `GLTFLoader.js` and `SkeletonUtils.js` into `public/vendor/` (only `three.min.js` is there now). Never pull a loader from a newer three.
3. Write `models.js`: manifest loader, progress-bar hook, cache, fallback to the code-built version when a GLB fails (G-06). `?glb=1` while testing.
4. Trees into the existing `trees.js` instancing / LOD / impostor system; per-model scale and pivot stored in the manifest. Ground cover (grass, ferns, flowers, rocks) the same way.
5. Jacaranda recolour for Lusaka streets (Common tree as base).
6. Pilot: SILENT GOLDY tortoise statue as a GLB through the same loader (the owner already has the Blender script).
7. `firebase.json`: immutable cache header for `/assets/models/**`.
8. End of phase: update HANDOFF, PROGRESS, DECISIONS, ASSETS; give the owner the new zip.
Do not touch (G-10): terrain, sky, weather, water, roads, astronomy, audio engine, multiplayer protocol, the Worker.

## 3. What was done while arranging this zip (checked, not assumed)
- Nature kit moved into `incoming/trees_plants/` (glTF + textures + license + previews kept; FBX / OBJ / Unity copies dropped to save about 70 MB).
- Animal pack: the 12 glTF files embed their data as base64 text. Each was repacked to a plain GLB (same data, about 25 % smaller). Validator: 0 errors on all 12; clips and skins intact. The FBX / OBJ / Blend / video files were left out; the owner keeps the original download.
- `ASSETS.md` has rows for all three Quaternius packs; `HANDOFF.md` and `PLAN.md` carry the "read GLB_PLAN.md first" line.
- Not done and not tested: nothing was run in a browser and no GLB from the animal pack was loaded into the game (that is Phase 7).

## 4. The animals against the budgets (findings for Phase 7, decide then)
| Check | Budget (G-04) | The 12 animals | Verdict |
|---|---|---|---|
| Triangles | big <= 5,000, small <= 2,500 | 1,848 to 3,670 | OK |
| Bones | <= 40 | 38 to 51 (only Stag is under) | **over** — propose raising the animal limit to 52 or trimming twist / finger bones; measure on a real phone first. Record in DECISIONS.md |
| Materials | one | 4 to 8 flat colours, no textures | merge into one tiny palette texture or vertex colours |
| Size per file | pack <= 4 MB | 0.8 to 2.2 MB each, mostly animation data | drop unused clips (keep Idle, Idle_2, Walk, Gallop, Eating, one flee/react; maybe Death), resample keyframes, then 3 to 4 animals per pack |
| Clips | idle, walk, run, eat | Idle, Idle_2, Idle_Headlow, Walk, Gallop, Eating, Gallop_Jump, Death, Attack*, HitReact1/2 | present. "run" = `Gallop`. Fox / dogs / wolf use `Attack`; hoofed animals `Attack_Headbutt` / `Attack_Kick`; fox, husky, shiba, wolf spell it `Jump_ToIdle`, the others `Jump_toIdle`: map by lowercase |
| Recolouring | | materials are named (`Main`, `Main_Light`, `Main_Dark`, `Hooves`, `Horns`…) | recolour by material name, no texture editing needed |

## 5. Animals: what we can use and what is missing
**Scope decision (owner, 2026-11-26): Phase 7 works with the animals already in `incoming/`. The rest are added later as updates, nobody covers everything in one go.** Do not stop the project to hunt for more models.
Added the same day: **Fish1–3** (lake and aquarium fish, about 500–700 triangles each, 1 clip `Swim`), **Frog** (reed frogs; 4,920 triangles, over the small limit, decimate), Snake / Rat / Spider are optional. Dolphin, Whale, Shark and Manta ray are sea animals: not for the lake. Wasp conversion is broken (see `incoming/animals/README.md`).

Usable roles from the 12 (with honest caveats):
- **Cow, Bull** → village / compound cattle (recolour for Angoni-type brown and white).
- **Donkey** → donkeys and carts.
- **ShibaInu** (recoloured tan) → the everyday Lusaka dog. **Husky** → recolour or skip.
- **Deer** (it has no antler material, so it looks like a doe-type; check in a viewer) recoloured reddish-tan → stand-in for impala / puku. From a distance it reads as an antelope. Replace with a real one if a good CC0 model is found.
- **Fox** recoloured → stand-in for a jackal. **Wolf** → optional stand-in for wild dog / hyena.
- **Horse, Horse_White, Alpaca, Stag** → no Zambian role. Leave unused unless a ranch is wanted.

**Missing for now (later updates, not blockers):** chickens, goats, cats, doves / pigeons, African fish eagle, hornbill, guinea fowl, zebra, warthog, baboon / vervet monkey, hippo, crocodile, elephant, buffalo, lion, giraffe, butterflies.
Where to look (verify the license on each page and check what is really inside before downloading): Quaternius's other free animal packs (listed on OpenGameArt as CC0: "LowPoly Animated Farm Animal Pack", "Animal Pack Vol.2", "5 low poly animals"), Poly Pizza (filter CC0), Kenney. A web search for complete savanna packs (lion, elephant, zebra, hippo…) only turned up **paid** packs: do not buy anything without the owner's say. Fallback that fits G-01: reshape and recolour the existing rigs in Blender (Horse → zebra, Cow → buffalo) with a script, or model simple ones by script in the same style.

## 6. The Downtown City MegaKit (separate add-on zip, Phase 8)
Verdict: **do not use it to build the town**. It is a red-brick and slate American downtown: wrong look for Lusaka, and Phase 8 decided houses, shops and the mall are made by us in Blender. Measured: 153 glTF models, 2048 px textures with normal and ORM maps (G-04 wants <= 1024, no normal maps, <= 8 textures per pack), three whole buildings at up to 45,000 triangles (over budget), everything else 12 to 1,137 triangles.
What is worth taking in Phase 8 (resize through `pack.mjs`):
- Road decals: crosswalks, arrows, `SLOW` / `STOP` text (check the text still reads right; Zambia drives on the left, so arrows may need mirroring).
- Props: bollard, manhole cover, drain, planter, AC unit; sidewalk and curb pieces (compare with `roads.js` first).
- The `Metal_*` and concrete pieces (columns, windows, plain walls) as a base for the mall / office blocks, re-textured to concrete, glass and plaster.
- Ignore: all `Brick_*`, `Cornice_*`, slate roofs and the three ready-made buildings.

## 7. Missing parts overall (who does what)
| Missing | Phase | Who | Note |
|---|---|---|---|
| Real-phone baseline: first reading received 2026-11-26 (welcome screen only, see PROGRESS.md). Still needed: walking readings in town / park / mall | 6 | **owner** | blocks tuning of every budget |
| r128 GLTFLoader + SkeletonUtils in `public/vendor/` | 6 | Claude | |
| African trees: msasa, mopane, baobab, mango, umbrella-thorn acacia | 6 stretch | Claude (Blender script) | none exist in the Quaternius kit |
| Real recordings: birds, doves, frogs, crickets, plus animal sounds (cattle, dogs, donkey, fish eagle) | 7 | **owner** downloads, Claude wires | `public/assets/audio/` is ready and empty; CC0 only; freesound.org |
| African wildlife, birds, chickens, goats, cats, small animals | 7 | owner downloads / Claude scripts | section 5 |
| CC0 PBR textures: brick, plaster, corrugated iron, concrete (1K) | 8 | **owner** downloads (Poly Haven / ambientCG) | the build sandbox cannot reach those sites |
| Street props and vehicles: benches, bins, signs, blue minibuses, market stalls | 8 | owner downloads some / Claude makes Zambian ones | |
| Rigged penguin and bunny GLB, outfits, reference images | 9 | Claude + owner's sketches in `characters_reference/` | stay penguins and bunnies, no human models |
| Villa interior rebuilt from kit pieces (639k triangles today) | 10 | Claude | |
| Credits screen, full soak, Firebase quota check, deploy | 11 | Claude + owner | |
| Origin and license of `ground_*.jpg`, `tuft*`, `clouds.png` | any | **owner** | ASSETS.md still has "origin not recorded" |
| Firebase web-app keys; Worker deploy and Gemini key (Phase 4 / 5 go-live) | any | **owner only** | steps in HANDOFF.md; never paste the key into a chat |

## 8. Open decisions for the owner (answer once; Claude writes them into DECISIONS.md)
1. Style: stylized-realistic (assumed) vs photoreal (not recommended: phones and hosting cost).
2. Hosting for `/assets/models/`: stay on Firebase vs Cloudflare R2 (decide only if the 360 MB/day Spark cap bites).
3. Animal bone limit: raise G-04 to 52 or trim bones (section 4).
4. ~~Which wildlife is a must for the first release~~ Answered: use what is in `incoming/` first (cattle, donkeys, dogs, antelope stand-in, fox, fish, frogs); the rest later.

A note on "real-phone baseline": it means performance numbers from a phone (fps, draw calls, heap from the `?debug=1` overlay), not a phone number.
