# incoming/animals/ — what to download

**Requirements (G-04, G-07):** glTF/GLB format · rigged with animation clips (at minimum idle, walk, run, eat — clip names as shipped are fine, we map them) · ≤ 5,000 tris big animals, ≤ 2,500 small · one material · texture ≤ 1024 · **CC0 preferred** · same stylized family as the Quaternius nature pack.
If a pack is FBX/OBJ/Blend only, drop it anyway; conversion to GLB is part of Phase 7.
Where to look first: Quaternius animal packs, Kenney, Poly Pizza (filter CC0), Sketchfab (filter CC0 / check the license on each page). Check what is really inside a pack before downloading all of it.

**Priority species**
1. Around town and compounds: chickens, goats, dogs, cats, cattle, doves / pigeons.
2. Birds: African fish eagle (national bird, for the lake), hornbill, guinea fowl, bulbul-type small birds.
3. Wildlife for parks and the lake: impala, puku, zebra, warthog, baboon / vervet monkey, hippo, crocodile, elephant, buffalo, lion (and giraffe if you want the Luangwa feel).
4. Small things: frogs, butterflies, fish.

Keep the license file next to every pack. One folder per pack, e.g. `incoming/animals/quaternius_animals_pack_1/`.

## What is in here now (2026-11-26)
`quaternius_ultimate_animated_animals_2021/glb/` — 12 rigged, animated, CC0 animals (Alpaca, Bull, Cow, Deer, Donkey, Fox, Horse, Horse_White, Husky, ShibaInu, Stag, Wolf). Measured, not assumed:
- Triangles 1,848 to 3,670 (inside the 2,500 small / 5,000 big limits except Stag 3,670 which is a big animal anyway).
- Bones 38 to 51. **G-04 says <= 40: 11 of 12 are over.** Decide in Phase 7 (see PHASE6_BRIEF.md section 4).
- 12 to 13 clips each: Idle, Idle_2, Idle_Headlow, Eating, Walk, Gallop (= our "run"), Gallop_Jump, Jump_toIdle, Death, Attack*, HitReact1/2. Idle / walk / run / eat are all there.
- 4 to 8 flat-colour materials each, no textures (G-04 wants one material: merge in Phase 7).
- 0.8 to 2.2 MB per animal (mostly animation data). Trim unused clips and resample before packing (pack limit 4 MB, first load 12 MB).
- No African wildlife, no birds, no goats, no chickens, no cats. See PHASE6_BRIEF.md section 5.
The Blend / FBX / OBJ files were left out of this zip to keep it small; they are in the original download, keep that zip (the .blend files are the starting point if we reshape and recolour animals in Blender).

## Added 2026-11-26: fish pack and "enemy" pack (both Quaternius, CC0, converted from FBX to GLB)
Measured after conversion (validator 0 errors unless noted). Clip names come with an `Armature|` or `FrogArmature|` prefix: strip it in the manifest.
| Model | Tris | Bones | Clips | Note |
|---|---|---|---|---|
| Fish1, Fish2, Fish3 | 502 to 686 | 6 to 8 | Swim | cheap, good for the lake and the aquarium |
| Dolphin, Manta ray, Shark, Whale | 440 to 696 | 8 to 13 | Swim | sea animals, not for a Zambian lake; only if the aquarium or mall wants them |
| Frog | 4,920 | 28 | Idle, Jump, Attack, Death | **over the 2,500 small-animal limit**: decimate in Phase 7 |
| Snake, Snake_angry | 1,618 / 1,714 | 15 | Idle, Walk, Jump, Attack | optional, 7 materials |
| Rat | 4,004 | 31 | Idle, Walk, Run, Jump, Attack, Death | over the small limit; optional |
| Spider | 2,712 | 39 | Idle, Walk, Jump, Attack, Death | probably skip |
| Wasp | 3,734 | 29 | Flying, Attack, Death | **broken conversion** (NaN + duplicate joints). Raw FBX in `needs_fix/`. Rebuild from the original `.blend` (the owner has it) if a bee / wasp is wanted |
