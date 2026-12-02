# Model specifications

## Coordinate system and units (identical in every file)
- **Units: metres, 1 unit = 1 m. glTF / Three.js convention: +Y up.**
- **+Z is the FRONT of the tower** (main entrance, canopy and sign face +Z). +X is to the right when looking at the front.
- Tower origin `(0,0,0)` = plan centre of the tower at ground level. Every level uses the same X/Z origin.
- Angles in the generator/metadata: theta from +Z toward +X.
- Each floor plate is a regular **32-gon**. Vertex k sits at angle `pi/32 + 2*pi*k/32`, so a flat face is centred exactly on the +Z axis (that face holds the main entrance on the ground level).
- **Level elevations** (Y of the walking surface): ground = 0, floor n = 7 + 4.5 * (n - 1), floor 24 = 110.5, roof deck = 115.0.
- **Interior GLB local space:** origin = tower plan centre, **Y = 0 is the top of that level's walkable slab**, slab underside at Y = -0.4. Place at `(0, elevation_y, 0)` to sit exactly inside the tower, or anywhere else for a stand-alone/teleport environment.

## Exterior
Preserved identity: sapphire glass, titanium + champagne-gold framing, hex screens, diagonal exoskeleton, two cantilevers, crown, podium, JOKACHI branding.
- 25 glass storeys (ground + 24) with titanium mullions, a slab-edge band on every level (gold accents on levels 1, 5, 7, 9, 16, 19, 22, 25), warm/blue neon edge lines.
- **Podium:** 27 m radius double-height lobby, entrance portal with canopy, 6 gold fins, black sign panel with gold "JOKACHI TOWER" (3D text), tagline, hex flank panels; terrace gardens (palms + shrubs).
- **Shaft:** tapering plates (22 m at floor 1 to 15 m at floor 15), set-back terraces at levels 1, 5, 9, 19.
- **Cantilevers:** floors 7-8 (circle centre (-2.5, 1.5), R 19.9) and floors 16-18 (centre (-5, 1), R 20.2) with titanium buttress struts.
- **Exoskeleton:** four swept titanium blades with gold inlay and blue neon edges crossing in an X on front and rear.
- **Hex screens:** textured (albedo + normal + emissive) cylinder-sector panels on the shaft and podium flanks.
- **Crown:** 8 gold petals, two halo rings, front diamond emblem with blue light, 25 m mast with neon tip.
- Opaque materials are single-sided; glass is double-sided alpha-blend. Draw calls: one mesh per logical group (shell, terraces, hex screens, exoskeleton x3, podium, crown, 3 sign meshes).

| File | Size | Triangles | Meshes | Materials |
|---|---|---|---|---|
| `exterior/JOKACHI_TOWER_EXTERIOR.glb` | 2041 KB | 28,632 | 11 | 15 |
| `exterior/JOKACHI_TOWER_LOD1.glb` | 820 KB | 10,206 | 7 | 11 |
| `exterior/JOKACHI_TOWER_LOD2.glb` | 260 KB | 3,160 | 5 | 7 |
| `collision/EXTERIOR_COLLISION.glb` | 135 KB | 1,636 | 1 | 1 |

LOD guidance: show EXTERIOR under ~160 m, LOD1 to ~380 m, LOD2 beyond (also in `environment_manifest.json`). LODs share the same silhouette, heights and plate radii.

## Interiors
All 26 environments are separate GLBs authored from the same constants as the exterior (plate radius, 0.05 m glass inset, identical core footprint).
- Floor slab 0.4 m with openings for the elevator shaft and stair void, ceiling (open-air roof excepted), inner glass wall with plinth, soffit, gold trim line and 32 mullions, ceiling light strips (emissive, lighting-ready), elevator lobby inlay, 3D level sign, elevator and stair doors as separate animatable nodes.
- Core (identical on every level): X [-4, 4], Z [-8, -1]; elevator shaft interior X [-3.6, -0.2] Z [-4.8, -1.4]; stair shaft interior X [0.2, 3.6] Z [-7.6, -1.4].
- Interior triangle counts: 2,460 to 5,162 per level (ground lobby is the largest).
- Five architectural variations keep the corporate identity: `open_classic`, `hex_coffer`, `colonnade`, `executive`, plus special `reception` (ground), `sky_lounge` (floor 24) and `roof`. See FLOOR_GUIDE.md.
- Floors 1-24 are **deliberately empty** (no furniture/NPCs/props). Only the ground lobby is furnished (reception desk, hex logo wall, 12 grand columns).

## Components
| File | Size | Triangles | Meshes | Materials |
|---|---|---|---|---|
| `components/ELEVATOR.glb` | 127 KB | 670 | 4 | 10 |
| `components/STAIRWELL.glb` | 103 KB | 1,032 | 2 | 5 |
| `components/DOORS.glb` | 32 KB | 336 | 8 | 4 |
| `components/INTERIOR_COMPONENTS.glb` | 98 KB | 230 | 8 | 9 |

- `ELEVATOR.glb`: `ELEVATOR_CAR` (cabin, 26-button panel, indicator) with child nodes `ELEVATOR_CAR_DOOR_L/R` (slide on X), `ELEVATOR_RAILS_PIT` (rails from pit to above the roof). Car origin = centre of the car floor, authored at (-1.9, 0, -3.1) so it is already aligned with every level.
- `STAIRWELL.glb`: `STAIRWELL_STOREY` (one 4.5 m U-stair) and `STAIRWELL_GROUND` (7.0 m, four flights) - the ground module is offset +16 m in X for display.
- `DOORS.glb`: `DOOR_ELEVATOR_LANDING`, `DOOR_STAIR`, `DOOR_ENTRANCE_MAIN` groups laid out 6 m apart (frame + leaf nodes; stair and entrance leaves have their origin on the hinge edge).
- `INTERIOR_COMPONENTS.glb`: column, bollard, hex panel, light strip, call panel, reception desk, balustrade, exit sign.

## Materials (shared names across all GLBs)
`JT_Black_Panel`, `JT_Ceiling_Hex`, `JT_Ceiling_White`, `JT_Collision`, `JT_Concrete`, `JT_Core_Wall`, `JT_Foliage`, `JT_Foliage_Dark`, `JT_Glass_Interior`, `JT_Glass_Sapphire`, `JT_Gold_Champagne`, `JT_Hex_Screen`, `JT_Light_Blue`, `JT_Light_Cyan`, `JT_Light_Warm`, `JT_Light_White`, `JT_Neon_Blue`, `JT_Neon_Warm`, `JT_Stone_Graphite`, `JT_Stone_Ivory`, `JT_Titanium`, `JT_Titanium_Dark`, `JT_Trunk`, `JT_Wall_Pearl`.
PBR metallic/roughness with baseColor + normal (+ emissive on the hex screens/glass). Roughness/metalness are material factors (no ORM maps, keeps files small).

## Textures
All sizes are powers of two. Source files in `textures/`; embedded copies inside each GLB (a level GLB only carries the textures it uses).

| File | Resolution | Size |
|---|---|---|
| `JT_Ceiling_Hex_BaseColor.jpg` | 512x512 | 10 KB |
| `JT_Glass_Atlas_BaseColor.jpg` | 512x256 | 7 KB |
| `JT_Glass_Atlas_Emissive.jpg` | 512x256 | 4 KB |
| `JT_Hex_Screen_BaseColor.jpg` | 512x512 | 13 KB |
| `JT_Hex_Screen_Emissive.jpg` | 512x512 | 8 KB |
| `JT_Hex_Screen_Normal.png` | 512x512 | 29 KB |
| `JT_Stone_Graphite_BaseColor.jpg` | 512x512 | 17 KB |
| `JT_Stone_Ivory_BaseColor.jpg` | 512x512 | 18 KB |

UV mapping: world-scaled planar/box projection (floor stone 2.4 m per repeat; hex tile 1.35 m x 0.78 m; glass atlas picks 1 of 4 pane variants per window).

## Collision
- `EXTERIOR_COLLISION.glb` - 1,636 tris: 25 stacked 16-gon prisms (circumscribed so they always contain the visual shell), canopy, sign, fins, mast, penthouse.
- Per level `*_COLLISION.glb` (772-1,360 tris): `<LEVEL>_COLLISION` mesh (walkable floor at Y=0 with elevator/stair openings, ceiling, 32 perimeter wall blocks, core walls, stair ramps/landings, door blockers, reception/logo-wall blocks on ground, mast/penthouse on roof) and, for colonnade levels + ground, `<LEVEL>_COLLISION_Columns`.
- **Door blockers**: two thin boxes at the elevator and stair door planes (Z = -1.2). Disable them when the doors open. They are part of the same mesh, so split by triangle position or simply swap to the collision GLB variant you prefer.
- Collision uses the `JT_Collision` material; do not render it.
