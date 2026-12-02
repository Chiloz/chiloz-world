# JOKACHI TOWER - Asset Package v1.0

African-futuristic technology headquarters, **24 occupied floors** + double-height ground lobby + open-air rooftop.
Built procedurally in **Blender 5.0.1** (Python), exported as GLB for Three.js (targeted at **r128**, no glTF extensions required).

**Nothing in the Chiloz World repository was touched.** This package is "off-grid": exterior, interiors, components, collision and metadata only.

## What is in the box
| Folder | Contents |
|---|---|
| `exterior/` | `JOKACHI_TOWER_EXTERIOR.glb` (28,632 tris), `LOD1` (10,206), `LOD2` (3,160) |
| `interiors/` | `GROUND_FLOOR.glb`, `FLOOR_01.glb` ... `FLOOR_24.glb`, `ROOFTOP.glb` - 26 independently loadable environments |
| `components/` | `ELEVATOR.glb` (car + rails + pit), `STAIRWELL.glb`, `DOORS.glb`, `INTERIOR_COMPONENTS.glb` (kit) |
| `collision/` | `EXTERIOR_COLLISION.glb`, `INTERIOR_COLLISION/*_COLLISION.glb` (one per level) |
| `metadata/` | `building.json`, `floors.json`, `environment_manifest.json`, `floor_dimensions.json`, `interaction_points.json` |
| `textures/` | source textures (also embedded in each GLB so every GLB is self-contained) |
| `source/` | `JOKACHI_TOWER.blend` (editable, textures packed) + `generation_scripts/` (re-generates everything in ~6 s) |
| `previews/` | front, rear, left, right, top, perspective + `interior_previews/` (all 26 levels) |
| `documentation/`, `validation/` | this guide, specs, floor guide, integration hand-off, validation report |

Start with **`INTEGRATION_HANDOFF.md`**.

## Headline numbers
- Total height **140 m** (roof deck 115 m, spire tip 140 m); ground lobby radius 27 m.
- 24 floors x 4.5 m floor-to-floor (4.1 m clear), ground lobby 7.0 m.
- Package size 13.0 MB of GLB; any one floor environment is 165-419 KB.
- Validation: **26/26** checks pass, Khronos glTF-Validator **0 errors** on all 60 GLBs.
