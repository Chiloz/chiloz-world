# Floor guide

Numbering: **GROUND (level 0)** + **FLOOR_01 ... FLOOR_24** (the 24 occupied floors) + **ROOFTOP (level 25)**. The brief said "Floor 24 loads its rooftop environment" while also asking for `FLOOR_24.glb` *and* `ROOFTOP.glb`; I resolved this as: FLOOR_24 is the top occupied floor (sky lounge under the crown) and ROOFTOP is the open-air deck one storey above it, reached by the same elevator/stairs (call it floor "R").

| ID | GLB | Elevation Y | Clear H | Plate R | Gross m2 | Style | Tris | Size |
|---|---|---|---|---|---|---|---|---|
| JT-G | `GROUND_FLOOR.glb` | 0.0 | 6.6 | 27.00 | 2276 | reception | 5,162 | 419 KB |
| JT-F01 | `FLOOR_01.glb` | 7.0 | 4.1 | 22.00 | 1511 | open_classic | 3,654 | 267 KB |
| JT-F02 | `FLOOR_02.glb` | 11.5 | 4.1 | 21.30 | 1416 | hex_coffer | 3,564 | 322 KB |
| JT-F03 | `FLOOR_03.glb` | 16.0 | 4.1 | 20.60 | 1325 | colonnade | 3,858 | 259 KB |
| JT-F04 | `FLOOR_04.glb` | 20.5 | 4.1 | 19.90 | 1236 | executive | 3,656 | 268 KB |
| JT-F05 | `FLOOR_05.glb` | 25.0 | 4.1 | 17.00 | 902 | open_classic | 3,634 | 263 KB |
| JT-F06 | `FLOOR_06.glb` | 29.5 | 4.1 | 16.80 | 881 | hex_coffer | 3,640 | 325 KB |
| JT-F07 | `FLOOR_07.glb` | 34.0 | 4.1 | 19.90 | 1236 | colonnade | 3,610 | 247 KB |
| JT-F08 | `FLOOR_08.glb` | 38.5 | 4.1 | 19.90 | 1236 | executive | 3,860 | 275 KB |
| JT-F09 | `FLOOR_09.glb` | 43.0 | 4.1 | 16.20 | 819 | open_classic | 3,682 | 265 KB |
| JT-F10 | `FLOOR_10.glb` | 47.5 | 4.1 | 16.00 | 799 | hex_coffer | 3,420 | 315 KB |
| JT-F11 | `FLOOR_11.glb` | 52.0 | 4.1 | 15.80 | 779 | colonnade | 3,474 | 240 KB |
| JT-F12 | `FLOOR_12.glb` | 56.5 | 4.1 | 15.60 | 760 | executive | 3,568 | 262 KB |
| JT-F13 | `FLOOR_13.glb` | 61.0 | 4.1 | 15.40 | 740 | open_classic | 3,542 | 258 KB |
| JT-F14 | `FLOOR_14.glb` | 65.5 | 4.1 | 15.20 | 721 | hex_coffer | 3,348 | 313 KB |
| JT-F15 | `FLOOR_15.glb` | 70.0 | 4.1 | 15.00 | 702 | colonnade | 3,582 | 244 KB |
| JT-F16 | `FLOOR_16.glb` | 74.5 | 4.1 | 20.20 | 1274 | colonnade | 3,630 | 246 KB |
| JT-F17 | `FLOOR_17.glb` | 79.0 | 4.1 | 20.20 | 1274 | colonnade | 3,458 | 239 KB |
| JT-F18 | `FLOOR_18.glb` | 83.5 | 4.1 | 20.20 | 1274 | colonnade | 3,694 | 248 KB |
| JT-F19 | `FLOOR_19.glb` | 88.0 | 4.1 | 13.20 | 544 | colonnade | 3,550 | 240 KB |
| JT-F20 | `FLOOR_20.glb` | 92.5 | 4.1 | 12.94 | 523 | executive | 3,592 | 261 KB |
| JT-F21 | `FLOOR_21.glb` | 97.0 | 4.1 | 12.68 | 502 | open_classic | 3,390 | 249 KB |
| JT-F22 | `FLOOR_22.glb` | 101.5 | 4.1 | 12.42 | 482 | hex_coffer | 3,476 | 316 KB |
| JT-F23 | `FLOOR_23.glb` | 106.0 | 4.1 | 12.16 | 462 | colonnade | 3,642 | 244 KB |
| JT-F24 | `FLOOR_24.glb` | 110.5 | 4.1 | 11.90 | 442 | sky_lounge | 3,406 | 231 KB |
| JT-ROOF | `ROOFTOP.glb` | 115.0 | 4.1 | 11.90 | 442 | roof | 2,460 | 165 KB |

## Variations
- **reception** (ground): graphite stone, hex ceiling, emissive rings, 12 grand columns, reception desk, hex logo wall, main entrance (4.4 x 3.4 m double glass doors), 6.6 m clear height.
- **open_classic** (floors 1, 5, 9, 13, 21): concentric blue cove rings.
- **hex_coffer** (floors 2, 6, 10, 14, 22): hex ceiling panels, radial warm light strips, hex screens on the core face.
- **colonnade** (floors 3, 7, 11, 15, 16, 17, 18, 19, 23): 12 slender titanium-and-gold columns, cyan light rings and radial strips.
- **executive** (floors 4, 8, 12, 20): graphite diamond medallion with gold border, warm perimeter cove.
- **sky_lounge** (24) and **roof**: blue light rings / open deck with glass balustrade, gold rings, 8 bollards, penthouse head-house over the core.
The exact assignment per level is in `floors.json -> style`.

## Every level also has
Walkable slab (opening for the elevator shaft and stair void), finished ceiling, glazing with plinth/soffit/mullions, gold trim, elevator lobby inlay (8.8 x 4.2 m) in front of the core, elevator doors (L/R leaf nodes), stair door (hinged leaf), call panel, 3D "FLOOR nn" sign, "ELEVATOR" and "STAIRS" signs, clear navigation space of **386-2220 m2**.

## Node names inside each level GLB (prefix = GLB name, e.g. `FLOOR_08_`)
`_Structure`, `_Glazing`, `_Lighting`, `_ELEV_LANDING_DOOR_L`, `_ELEV_LANDING_DOOR_R`, `_STAIR_DOOR`, `_ELEV_CALL_PANEL`, `_Sign_Level`, `_Sign_Elevator`, `_Sign_Stairs`, plus `_Column`/`_Column.nn` (shared mesh) on colonnade levels, `_Bollard` on the roof. ROOFTOP has no `_Lighting` (open air).
