# incoming/ — raw downloads (never deployed)
Drop original packs here, one folder per category. Keep each pack's license file with it.
Processed output goes to `public/assets/models/` via `tools/glb/pack.mjs`.
Folders: `animals/`, `trees_plants/`, `buildings_props/`, `characters_reference/`.
Never put anything in here that has no clear license. Log every pack in ASSETS.md.

## What is in here now (2026-11-26)
| Folder | Pack | State |
|---|---|---|
| `trees_plants/Stylized_Nature_MegaKit_Standard_/` | Quaternius Stylized Nature MegaKit (Standard), `glTF/` has 68 models + textures | `trees_v1.glb` and `ground_v1.glb` already made from it (Phase 6 makes more) |
| `animals/quaternius_ultimate_animated_animals_2021/` | Quaternius Ultimate Animated Animals, `glb/` has 12 rigged animals | Phase 7. Not processed yet |
| `animals/quaternius_animated_fish_pack/` | 7 fish as GLB (converted from FBX) | Phase 7 |
| `animals/quaternius_easy_animated_enemy_pack_2019/` | Frog, Rat, Snake, Snake_angry, Spider as GLB; Wasp needs fixing | Phase 7 |
| `buildings_props/` | empty here on purpose. The Downtown City MegaKit comes as a separate add-on zip (91 MB) | Phase 8. Do not upload it to the Phase 6 or 7 chat |
| `characters_reference/` | empty | Phase 9 |

## Added 2026-12-19 (the open sea)
| Folder | What | State |
|---|---|---|
| `floating-islands/` | Josaphat's floating islands (made with Gemini). `floating_island_godot48_v4.glb` = the first | In the game as `godot/world/floating_islands/sky_isle_01.glb`. New islands: drop them in both folders |
| `sea/` | his `pirate-ship.glb`, `underwater-reef-base.glb` and 5 seabed tiles (`flat_sand_tile`, `turtle_grass_tile`, `mud_bank_tile`, `coral_rubble_bank`, `sea_arch`; originals were KHR_mesh_quantization, the copies in `godot/world/sea/` are dequantized) | In the game (`scripts/sea/`) |
