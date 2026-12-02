# Validation report (actual results)

Method: `source/generation_scripts/validate.py` re-opens every **exported** GLB (not the generator state), parses accessors/nodes/images directly, and cross-checks `metadata/*.json`. The official **Khronos glTF-Validator** (npm `gltf-validator`) was run on every GLB.

**Result: 26 / 26 checks passed.**
Khronos validator: **60 files, 0 errors, 10 warnings** (warning kind: MESH_PRIMITIVE_GENERATED_TANGENT_SPACE - advisory only: the hex-screen normal map has no exported tangents; Three.js computes them in the shader).

| Result | Check | Detail |
|---|---|---|
| PASS | All 60 GLB files parse, are fully self-contained (no external URIs), need no glTF extensions | [] |
| PASS | Khronos glTF-Validator: 60 files, 0 errors | errors=0 warnings=10 |
| PASS | All embedded textures decode and have power-of-two dimensions | [] |
| PASS | Source texture files present in textures/ | JT_Ceiling_Hex_BaseColor.jpg, JT_Glass_Atlas_BaseColor.jpg, JT_Glass_Atlas_Emissive.jpg, JT_Hex_Screen_BaseColor.jpg, JT_Hex_Screen_Emissive.jpg, JT_H |
| PASS | Materials: glass = alphaMode BLEND, nothing else blended; emissive factors <= 1.0 (Three r128-safe) | [] |
| PASS | Floor numbering: exactly 24 occupied floors numbered 1..24 (+ GROUND level 0 + ROOFTOP level 25) | levels=26 |
| PASS | Floor IDs unique and GLB filenames match numbering |  |
| PASS | Floor elevations: ground 0.0, floor 1 = 7.0, then +4.5 m per level (floor 24 = 110.5, roof deck = 115.0) |  |
| PASS | Each level GLB contains its own named nodes (structure, glazing, ceiling lighting except open-air roof, doors, call panel, level sign) |  |
| PASS | Interior plan extents in every level GLB match floor_dimensions.json (32-gon circumradius) and slab underside = -0.4 m | [] |
| PASS | Collision meshes: finite, non-degenerate, walkable surface at y=0, spans the whole floor plate (26 levels) | [] |
| PASS | Exterior collision encloses the whole shell (glass, slabs, terraces) in X/Z/Y | collision [-27.2, 0.0, -27.2]..[27.2, 140.0, 33.9] / shell [-27.1, 0.0, -27.1]..[27.1, 115.0, 27.1] |
| PASS | Elevator car centre (x,z) = shaft centre used by every level | car at [-1.9, 0.0, -3.1] |
| PASS | Elevator car fits inside shaft with clearance (x: -3.40..-0.40, z: -4.60..-1.57) |  |
| PASS | Elevator landing doors and stair door sit at identical X/Z on all 26 levels (door height 2.4 m, width 1.8 m) | [] |
| PASS | Elevator rails/pit span pit (-2.0) to above roof-deck level 115.0 | rails y -2.0..119.5 |
| PASS | Stair storey module rises exactly one floor-to-floor (4.5 m) and fits the stair shaft | y max 4.500 x 0.20..3.60 |
| PASS | Stair ground module rises exactly 7.0 m (lobby to floor 1) | y max 7.000 |
| PASS | Environment manifest: 26 independently loadable level environments + separate exterior asset (no level GLB references another GLB) |  |
| PASS | Exterior glass starts exactly at every level elevation (25 levels) and its radius equals the interior plate radius | [] |
| PASS | Exterior total height = building.json total (140.0 m) | visual top 140.00 |
| PASS | Interior glazing line = exterior plate radius - 0.05 m on floors 1-24 (windows sit flush inside the shell) |  |
| PASS | Doorways on all 26 levels >= 0.9 x 2.0 m (elevator 1.8x2.4, stairs 1.2x2.2, main entrance 4.4x3.4) |  |
| PASS | Editable Blender source included (JOKACHI_TOWER.blend, 2.0 MB) |  |
| PASS | All required deliverables from the brief are present | [] |
| PASS | No placeholder GLBs (every GLB has real geometry) | [] |

## Additional checks done during development
- **Back-face render test** (green = front face, red = back face) of exterior from 9 viewpoints and interior views: no inverted opaque geometry; the only back-facing pixels are double-sided foliage and slab undersides seen through shaft openings. This found one real bug (exterior slabs had no shaft openings, so the elevator car would have passed through slab discs) - fixed before packaging.
- Visual check of exterior and interior renders in `previews/`.

## What was NOT tested (honest limits)
- The GLBs were not loaded in an actual Three.js r128 browser scene in this session (no browser/GPU available). They pass the Khronos validator and use only core glTF 2.0 features, so r128's GLTFLoader should load them, but frame-rate numbers are not measured.
- Collision was validated geometrically (finite, non-degenerate, correct surface heights, spans the plate), not by running a character controller.
- Elevator/stair *behaviour* is intentionally not implemented (integration developer's job); alignment of the physical parts is verified numerically.
