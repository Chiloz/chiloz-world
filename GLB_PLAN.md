# CHILOZ WORLD — GLB UPGRADE PLAN (Phase 6 onward)

**This file supersedes PLAN.md section 7 from Phase 6 onward.** Phases 1–5 stay as built.
Read order for any new chat or any AI: `HANDOFF.md` → this file → `DECISIONS.md` → `PROGRESS.md`.

## 0. What changed and why
- Old Phase 6 (wildlife built from code) is **cancelled as written**. Animal bodies built in code would be thrown away the moment real animals arrive. The *logic* of old Phase 6 (spawning, behaviour, tier caps, sounds) is kept and moves to Phase 7 with GLB bodies.
- Old Phase 7 (final QA / soak / deploy) moves to the **last** phase (Phase 11). Testing a game that is about to change is wasted work.
- Goal: everything that has a real-world shape (trees, plants, rocks, animals, buildings, props, characters) becomes a GLB. Code keeps doing logic, terrain, sky, weather, water, roads, audio, multiplayer.
- Style target: **stylized-realistic, cozy**. One family of assets. No photoreal assets mixed with cartoon characters.

## 1. Golden rules (apply to every phase from 6 on)
- **G-01 Real assets first.** Never write a new code-built model for something that exists as a GLB category above. Code builds behaviour, GLB builds the body.
- **G-02 Stay on three r128 (D-05).** Use the r128-matching classic-script `GLTFLoader.js` (and `SkeletonUtils.js` for skinned clones), vendored into `public/vendor/`, loaded with a normal `<script>` like the rest. Do not pull loaders from a newer three version. **v1 packs are plain GLB** with JPEG/PNG textures. Draco, meshopt, KTX2 and WebP are allowed only after a test proves the r128 loader and decoder work on the target phones (record the result in DECISIONS.md).
- **G-03 One style.** Reference look = Quaternius Stylized Nature. Recolouring is fine (jacaranda from the cherry tree, etc.). A new pack that does not match the family is rejected.
- **G-04 Budgets** (proposals — tune after the real-phone baseline in G-12; changes go in DECISIONS.md):

| Thing | Limit |
|---|---|
| Tree LOD0 | ≤ 6,500 tris (hero tree ≤ 10,000, max 3 in view); LOD1 ≤ 1,500; beyond that the existing impostor |
| Plant / grass / flower / rock | ≤ 800 tris |
| Animal | ≤ 5,000 tris big, ≤ 2,500 small; ≤ 40 bones; clips: idle, walk, run, eat minimum |
| Building kit piece | ≤ 1,500 tris; whole house ≤ 8,000; mall exterior ≤ 40,000 |
| Character (penguin / bunny) | ≤ 6,000 tris; ≤ 40 bones; shared clips |
| Textures | ≤ 1024 px per atlas; no normal maps except hero pieces; JPEG for opaque, palette PNG for alpha; ≤ 8 textures per pack |
| One pack file | ≤ 4 MB |
| All models loaded at first load | ≤ 12 MB (whole first load ≤ 15 MB; it is ≈ 3.9 MB today) |
| GPU texture memory for models | ≤ 60 MB (a 2048² texture ≈ 22 MB with mipmaps, 1024² ≈ 5.6 MB) |

- **G-05 Instancing.** Static things (trees, plants, rocks, props): one `InstancedMesh` per model × material, fed from the existing trees.js instancing / LOD / impostor system. Never `clone()` per tree. Skinned things (animals, characters) cannot be instanced: clone with `SkeletonUtils.clone`, share geometry/materials, and cap counts per quality tier.
- **G-06 Fallback and kill-switch.** Code-built versions stay in the repo until the GLB version passes the harness. During testing the GLB path is behind `?glb=1`; once accepted it becomes default with `?glb=0` as kill-switch. If a GLB fails to load, the game falls back to the code version — never an empty world.
- **G-07 Licenses.** CC0 preferred. Every asset gets a row in `ASSETS.md` (see `ASSETS_GLB.md` for the format): name, author, source URL, license, date. CC-BY only if the credit shows on an in-game credits screen. No "personal use only", no assets ripped from other games, no Sketchfab downloads without checking the license on the page.
- **G-08 Packaging.** Raw downloads live in `incoming/` and are **never deployed**. Processed packs live in `public/assets/models/<category>_v<N>.glb`. Bump `N` whenever a pack changes (immutable caching). One node per model, node name = model name, listed in `manifest.json`. After cloning a node, always reset its position to 0,0,0.
- **G-09 Hosting.** Firebase Spark gives 10 GB storage and 360 MB/day transfer, then $0.15/GB on Blaze. Therefore: lazy-load by category after the first frame, show a progress bar, use `Cache-Control: public, max-age=31536000, immutable` on `/assets/models/**` in firebase.json, and measure real first-load size every phase. Move models to Cloudflare R2 (free egress) only if the cap actually bites. Players pay for mobile data in Lusaka: size matters.
- **G-10 Do not touch** unless a phase says so: terrain, sky, weather, water, roads, astronomy, audio engine, multiplayer protocol, the Worker.
- **G-11 Tests and honesty.** Every existing test/audit script listed in HANDOFF.md stays green. Every phase adds its GLB checks to `tools/glb/glbaudit.mjs`. Report plainly what was not verified (numbers from a software renderer are not phone numbers).
- **G-12 Real-phone baseline before any Phase 6 code change.** Open `?debug=1` on a real phone (low and mid tier), record fps, draw calls, triangles and heap in PROGRESS.md. All later budget tuning compares against this.
- **G-13 End of every phase:** update HANDOFF.md, PROGRESS.md, DECISIONS.md (new decision numbers), ASSETS.md.

## 2. Tools (in `tools/glb/`, run offline, not deployed)
- `node pack.mjs <srcDir> <out.glb> <spacing> Model1 Model2 …` — packs source glTF models into one optimized GLB (drops normal maps, resizes textures to ≤ 1024, clamps vertex colours, shares textures).
- `node glbaudit.mjs` — validates every GLB in `public/assets/models/` and fails on budget breaches.
- Setup once: `cd tools/glb && npm install`.

## 3. Phases

### Phase 6 — Real-asset pipeline + nature
**Already done for you:** `public/assets/models/trees_v1.glb` (8 models, 3.1 MB) and `ground_v1.glb` (10 models, 0.57 MB), both from the Quaternius Stylized Nature MegaKit (CC0), validated with 0 errors.
**Do:**
1. G-12 phone baseline.
2. Vendor the r128 GLTFLoader (+ SkeletonUtils), write `models.js`: manifest loader, progress bar hook, caching, load failure → fallback.
3. Hook trees into the existing trees.js instancing behind `?glb=1`; check pivot and scale of each model against the game's tree heights and store per-model scale in the manifest.
4. Ground cover (grass, ferns, flowers, rocks) the same way.
5. Recolour: jacaranda (purple) for Lusaka streets; keep Common as the base tree.
6. Pilot asset: SILENT GOLDY tortoise statue as a GLB through the same loader.
7. firebase.json cache headers for `/assets/models/**`.
**Stretch (Blender script → GLB, not downloaded):** msasa, mopane, baobab, mango.
**Exit:** `?glb=1` looks better than code trees on a real phone, draw calls and heap within budget, glbaudit green, fallback tested by deleting a GLB.

### Phase 7 — Wildlife with GLB animals (old Phase 6 logic)
Animals come from `incoming/animals/` (see its README for what to download). Keep the old plan's logic: spawn rules, behaviours (graze, flee, wander, rest), day/night activity, tier caps, sounds. Skinned clones per G-05. Fish eagle (Zambia's national bird) at the lake. If a downloaded animal has no clips, use it static with a procedural bob/hop, and mark it in ASSETS.md.
**Exit:** animal counts per tier respected, draw-call and heap budgets hold, animals visible and animated on a real phone.

### Phase 8 — Buildings, houses, mall, street props
Built by us in Blender via scripts (modular kit: wall, window, door, roof, pillar, trim), exported as GLB, assembled in-engine from the existing town plan data. Shared atlas textures (brick, plaster, corrugated iron, concrete — CC0 from Poly Haven / ambientCG, resized). Street props (benches, lamps, bins, signs) can be downloaded; Zambian specifics (blue minibuses, market stalls with chitenge cloth, Lusaka signage) are made. Instance everything.
**Exit:** town looks like the same family as nature; mall and houses within the G-04 limits.

### Phase 9 — Characters
Penguin and bunny stay the identity. One properly rigged GLB per species, shared clips (idle, walk, run, wave, sit, talk), the 60 cast variants made by texture swaps and separate outfit GLBs. Fur baked into textures instead of shells. Target: resident cost from ≈ 25 draw calls to a handful.
**Exit:** all cast members render from the shared rigs, tier caps hold.

### Phase 10 — Villa, interiors, lighting polish
The villa interior was 639k tris on Low — rebuild from kit pieces and furniture GLBs. Baked AO / lighting where it helps. Final art pass.

### Phase 11 — Final QA, soak, deploy (old Phase 7)
Full soak test, real-phone passes on low/mid/high, first-load size check, Firebase quota check, credits screen, deploy.

## 4. Open decisions (answer once, write into DECISIONS.md)
- Style confirmation: stylized-realistic (assumed above) vs photoreal (not recommended: phones and hosting).
- Hosting: stay on Firebase vs R2 for `/assets/models/`.
