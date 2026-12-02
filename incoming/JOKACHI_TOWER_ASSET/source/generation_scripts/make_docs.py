"""Generates documentation/*.md and validation/VALIDATION_REPORT.md from the real exported data."""
import json, os, glob
PKG = '/home/claude/JOKACHI_TOWER_ASSET'
S = json.load(open('/home/claude/stats.json'))
B = json.load(open(PKG + '/metadata/building.json'))
F = json.load(open(PKG + '/metadata/floors.json'))
V = json.load(open(PKG + '/validation/validation_results.json'))
H = B['heights']
kb = lambda k: '%d KB' % round(S[k]['bytes'] / 1024)
def row(k): return '| `%s` | %s | %s | %d | %d |' % (S[k]['file'], kb(k), format(S[k]['tris'], ','), S[k]['meshes'], S[k]['materials'])

floor_keys = [f['glb'].split('/')[-1][:-4] for f in F]
tot_bytes = sum(v['bytes'] for v in S.values() if isinstance(v, dict) and 'bytes' in v)
int_tris = [S[k]['tris'] for k in floor_keys]
col_tris = [S[k + '_COLLISION']['tris'] for k in floor_keys]
tex = sorted(os.listdir(PKG + '/textures'))
tex_rows = '\n'.join('| `%s` | %s | %d KB |' % (t, ' / '.join('%dx%d' % tuple(s) for s in V['texture_sizes'].get(t.rsplit('.', 1)[0], [])) or '512x512', os.path.getsize(PKG + '/textures/' + t) // 1024) for t in tex)

def w(path, txt): open(PKG + '/' + path, 'w').write(txt.strip() + '\n')

# ------------------------------------------------------------------ README
w('documentation/README.md', f'''
# JOKACHI TOWER - Asset Package v1.0

African-futuristic technology headquarters, **24 occupied floors** + double-height ground lobby + open-air rooftop.
Built procedurally in **Blender {B['generator'].split()[1]}** (Python), exported as GLB for Three.js (targeted at **r128**, no glTF extensions required).

**Nothing in the Chiloz World repository was touched.** This package is "off-grid": exterior, interiors, components, collision and metadata only.

## What is in the box
| Folder | Contents |
|---|---|
| `exterior/` | `JOKACHI_TOWER_EXTERIOR.glb` ({S['JOKACHI_TOWER_EXTERIOR']['tris']:,} tris), `LOD1` ({S['JOKACHI_TOWER_LOD1']['tris']:,}), `LOD2` ({S['JOKACHI_TOWER_LOD2']['tris']:,}) |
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
- Total height **{H['total_height_m']:.0f} m** (roof deck {H['roof_deck_elevation']:.0f} m, spire tip {H['spire_tip']:.0f} m); ground lobby radius {B['footprint']['ground_lobby_circumradius']:.0f} m.
- 24 floors x {H['typical_floor_to_floor']} m floor-to-floor ({H['clear_height_typical']} m clear), ground lobby {H['ground_floor_to_floor']} m.
- Package size {tot_bytes/1e6:.1f} MB of GLB; any one floor environment is {min(S[k]['bytes'] for k in floor_keys)//1024}-{max(S[k]['bytes'] for k in floor_keys)//1024} KB.
- Validation: **{V['summary']['passed']}/{V['summary']['total']}** checks pass, Khronos glTF-Validator **0 errors** on all {V['khronos']['files']} GLBs.
''')

# ------------------------------------------------------------------ MODEL_SPECIFICATIONS
ext_rows = '\n'.join(row(k) for k in ('JOKACHI_TOWER_EXTERIOR', 'JOKACHI_TOWER_LOD1', 'JOKACHI_TOWER_LOD2', 'EXTERIOR_COLLISION'))
comp_rows = '\n'.join(row(k) for k in ('ELEVATOR', 'STAIRWELL', 'DOORS', 'INTERIOR_COMPONENTS'))
w('documentation/MODEL_SPECIFICATIONS.md', f'''
# Model specifications

## Coordinate system and units (identical in every file)
- **Units: metres, 1 unit = 1 m. glTF / Three.js convention: +Y up.**
- **+Z is the FRONT of the tower** (main entrance, canopy and sign face +Z). +X is to the right when looking at the front.
- Tower origin `(0,0,0)` = plan centre of the tower at ground level. Every level uses the same X/Z origin.
- Angles in the generator/metadata: theta from +Z toward +X.
- Each floor plate is a regular **32-gon**. Vertex k sits at angle `pi/32 + 2*pi*k/32`, so a flat face is centred exactly on the +Z axis (that face holds the main entrance on the ground level).
- **Level elevations** (Y of the walking surface): ground = 0, floor n = 7 + 4.5 * (n - 1), floor 24 = {H['floor_24_elevation']}, roof deck = {H['roof_deck_elevation']}.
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
{ext_rows}

LOD guidance: show EXTERIOR under ~160 m, LOD1 to ~380 m, LOD2 beyond (also in `environment_manifest.json`). LODs share the same silhouette, heights and plate radii.

## Interiors
All 26 environments are separate GLBs authored from the same constants as the exterior (plate radius, 0.05 m glass inset, identical core footprint).
- Floor slab 0.4 m with openings for the elevator shaft and stair void, ceiling (open-air roof excepted), inner glass wall with plinth, soffit, gold trim line and 32 mullions, ceiling light strips (emissive, lighting-ready), elevator lobby inlay, 3D level sign, elevator and stair doors as separate animatable nodes.
- Core (identical on every level): X [-4, 4], Z [-8, -1]; elevator shaft interior X [-3.6, -0.2] Z [-4.8, -1.4]; stair shaft interior X [0.2, 3.6] Z [-7.6, -1.4].
- Interior triangle counts: {min(int_tris):,} to {max(int_tris):,} per level (ground lobby is the largest).
- Five architectural variations keep the corporate identity: `open_classic`, `hex_coffer`, `colonnade`, `executive`, plus special `reception` (ground), `sky_lounge` (floor 24) and `roof`. See FLOOR_GUIDE.md.
- Floors 1-24 are **deliberately empty** (no furniture/NPCs/props). Only the ground lobby is furnished (reception desk, hex logo wall, 12 grand columns).

## Components
| File | Size | Triangles | Meshes | Materials |
|---|---|---|---|---|
{comp_rows}

- `ELEVATOR.glb`: `ELEVATOR_CAR` (cabin, 26-button panel, indicator) with child nodes `ELEVATOR_CAR_DOOR_L/R` (slide on X), `ELEVATOR_RAILS_PIT` (rails from pit to above the roof). Car origin = centre of the car floor, authored at (-1.9, 0, -3.1) so it is already aligned with every level.
- `STAIRWELL.glb`: `STAIRWELL_STOREY` (one 4.5 m U-stair) and `STAIRWELL_GROUND` (7.0 m, four flights) - the ground module is offset +16 m in X for display.
- `DOORS.glb`: `DOOR_ELEVATOR_LANDING`, `DOOR_STAIR`, `DOOR_ENTRANCE_MAIN` groups laid out 6 m apart (frame + leaf nodes; stair and entrance leaves have their origin on the hinge edge).
- `INTERIOR_COMPONENTS.glb`: column, bollard, hex panel, light strip, call panel, reception desk, balustrade, exit sign.

## Materials (shared names across all GLBs)
{', '.join('`%s`' % m for m in V['materials'])}.
PBR metallic/roughness with baseColor + normal (+ emissive on the hex screens/glass). Roughness/metalness are material factors (no ORM maps, keeps files small).

## Textures
All sizes are powers of two. Source files in `textures/`; embedded copies inside each GLB (a level GLB only carries the textures it uses).

| File | Resolution | Size |
|---|---|---|
{tex_rows}

UV mapping: world-scaled planar/box projection (floor stone 2.4 m per repeat; hex tile 1.35 m x 0.78 m; glass atlas picks 1 of 4 pane variants per window).

## Collision
- `EXTERIOR_COLLISION.glb` - {S['EXTERIOR_COLLISION']['tris']:,} tris: 25 stacked 16-gon prisms (circumscribed so they always contain the visual shell), canopy, sign, fins, mast, penthouse.
- Per level `*_COLLISION.glb` ({min(col_tris):,}-{max(col_tris):,} tris): `<LEVEL>_COLLISION` mesh (walkable floor at Y=0 with elevator/stair openings, ceiling, 32 perimeter wall blocks, core walls, stair ramps/landings, door blockers, reception/logo-wall blocks on ground, mast/penthouse on roof) and, for colonnade levels + ground, `<LEVEL>_COLLISION_Columns`.
- **Door blockers**: two thin boxes at the elevator and stair door planes (Z = -1.2). Disable them when the doors open. They are part of the same mesh, so split by triangle position or simply swap to the collision GLB variant you prefer.
- Collision uses the `JT_Collision` material; do not render it.
''')

# ------------------------------------------------------------------ FLOOR_GUIDE
SL = {}
for f in F: SL.setdefault(f['style'], []).append(str(f['number']))
SL = {k: ', '.join(v) for k, v in SL.items()}
lines = ['| ID | GLB | Elevation Y | Clear H | Plate R | Gross m2 | Style | Tris | Size |', '|---|---|---|---|---|---|---|---|---|']
for f in F:
    lines.append('| %s | `%s` | %.1f | %.1f | %.2f | %.0f | %s | %s | %d KB |' % (f['id'], f['glb'].split('/')[-1], f['elevation_y'], f['clear_height'], f['plate']['circumradius'], f['gross_area_m2'], f['style'], format(f['tris'], ','), f['bytes'] // 1024))
w('documentation/FLOOR_GUIDE.md', f'''
# Floor guide

Numbering: **GROUND (level 0)** + **FLOOR_01 ... FLOOR_24** (the 24 occupied floors) + **ROOFTOP (level 25)**. The brief said "Floor 24 loads its rooftop environment" while also asking for `FLOOR_24.glb` *and* `ROOFTOP.glb`; I resolved this as: FLOOR_24 is the top occupied floor (sky lounge under the crown) and ROOFTOP is the open-air deck one storey above it, reached by the same elevator/stairs (call it floor "R").

{chr(10).join(lines)}

## Variations
- **reception** (ground): graphite stone, hex ceiling, emissive rings, 12 grand columns, reception desk, hex logo wall, main entrance (4.4 x 3.4 m double glass doors), 6.6 m clear height.
- **open_classic** (floors {SL['open_classic']}): concentric blue cove rings.
- **hex_coffer** (floors {SL['hex_coffer']}): hex ceiling panels, radial warm light strips, hex screens on the core face.
- **colonnade** (floors {SL['colonnade']}): 12 slender titanium-and-gold columns, cyan light rings and radial strips.
- **executive** (floors {SL['executive']}): graphite diamond medallion with gold border, warm perimeter cove.
- **sky_lounge** (24) and **roof**: blue light rings / open deck with glass balustrade, gold rings, 8 bollards, penthouse head-house over the core.
The exact assignment per level is in `floors.json -> style`.

## Every level also has
Walkable slab (opening for the elevator shaft and stair void), finished ceiling, glazing with plinth/soffit/mullions, gold trim, elevator lobby inlay (8.8 x 4.2 m) in front of the core, elevator doors (L/R leaf nodes), stair door (hinged leaf), call panel, 3D "FLOOR nn" sign, "ELEVATOR" and "STAIRS" signs, clear navigation space of **{min(f['open_area_m2'] for f in F):.0f}-{max(f['open_area_m2'] for f in F):.0f} m2**.

## Node names inside each level GLB (prefix = GLB name, e.g. `FLOOR_08_`)
`_Structure`, `_Glazing`, `_Lighting`, `_ELEV_LANDING_DOOR_L`, `_ELEV_LANDING_DOOR_R`, `_STAIR_DOOR`, `_ELEV_CALL_PANEL`, `_Sign_Level`, `_Sign_Elevator`, `_Sign_Stairs`, plus `_Column`/`_Column.nn` (shared mesh) on colonnade levels, `_Bollard` on the roof. ROOFTOP has no `_Lighting` (open air).
''')

# ------------------------------------------------------------------ INTEGRATION_HANDOFF
w('documentation/INTEGRATION_HANDOFF.md', f'''
# Integration hand-off (for the Claude/developer who wires this into Chiloz World)

Nothing here modifies the city. You decide the tower's position/rotation/scale in the world.

## 1. Scale - decide this first
The tower is authored at 1 unit = 1 m and stands **{H['total_height_m']:.0f} m tall, {B['footprint']['ground_lobby_circumradius']*2:.0f} m wide**. If Chiloz World buildings are smaller than real-world scale, scale the *whole* `tower_root` group uniformly (e.g. 0.5). Scale the exterior, interiors, components and collision by the **same** factor and multiply every metadata coordinate by it; scaling the player instead (or camera height) is also fine. Never scale parts independently.

## 2. Loading model (cave-style)
- Outside: load `exterior/JOKACHI_TOWER_EXTERIOR.glb` (+ LOD1/LOD2 by distance) and `collision/EXTERIOR_COLLISION.glb`.
- Door trigger: `interaction_points.json -> exterior.main_entrance_trigger_world` (~3 m in front of the main door at Z = 26.9). Entering it should load `interiors/GROUND_FLOOR.glb` and its collision, then unload the exterior (or just hide it).
- Floors: each `FLOOR_nn.glb` is a complete environment on its own (it embeds its textures, needs no other GLB). Load one at a time. IDs are in `environment_manifest.json` (`environment_id`, e.g. `JT_ENV_F08`).
- In-situ vs. teleport: place the GLB at `(0, elevation_y, 0)` relative to the tower to sit inside the shell, or place at any empty origin as a separate scene. Local space is identical either way.

## 3. Elevator (physical asset provided, logic is yours)
- Load `components/ELEVATOR.glb` once; move `ELEVATOR_CAR` along **Y** to each level's `elevator_car_stop_y` (= `elevation_y`). Its X/Z already match the shaft on every level. Car doors `ELEVATOR_CAR_DOOR_L/R` are children; slide them +/-0.45 m on local X to open.
- Landing doors live in each level GLB: nodes `<LEVEL>_ELEV_LANDING_DOOR_L/R` (origin at leaf centre, slide +/-0.45 m on X). Door opening 1.8 x 2.4 m at `door_centre` (X -1.9, Z -1.2).
- Call button: `<LEVEL>_ELEV_CALL_PANEL` at local (-0.65, 1.1, -0.985).
- Spawn when leaving the elevator: `elevator_exit.position` = local (-1.9, 0, 0.4), facing +Z.
- The shaft opening in each slab is real; while the car is elsewhere the shaft is an open pit (put the collision door blocker back on, or keep doors closed).
- The elevator car is 3.0 x 2.6 x 3.0 m (outer), 26 buttons (G, 1-24, R), shaft interior X [-3.6,-0.2] Z [-4.8,-1.4].

## 4. Stairs
Stair door node `<LEVEL>_STAIR_DOOR` (origin on the hinge edge -> rotate about Y). Doorway 1.2 x 2.2 m at local X 1.9. Each level GLB contains the flights from that level up to the next (U-stair; the ground lobby has the 7 m four-flight version). Walk-on ramps are in the collision GLB (`COL` stair wedges + landings). Arrival from below: `stair_exit.arrival_inside_shaft` (1.9, 0, -2.1); exit spawn outside the door: (1.9, 0, 0.4). The next level's slab is the top landing of the flight below, so stairs work between consecutively loaded floors.

## 5. Lighting and rendering (Three.js r128)
- **No lights are baked into the GLBs.** Add your own. `floors.json -> suggested_light_positions` gives ~24 ceiling positions per level (PointLight, distance ~14 m). Emissive strips/signs are already in the materials (emissive factor <= 1).
- **Metals need an environment map.** Gold/titanium are metalness 0.6-0.8; without `scene.environment` (PMREM) they look dark in r128. Either add an env map or lower `metalness` to ~0.3 on `JT_Gold_Champagne`, `JT_Titanium*`.
- **Glass** (`JT_Glass_Sapphire`, `JT_Glass_Interior`) uses `alphaMode BLEND` and is double-sided, `depthWrite` should stay off (the GLTFLoader does this). Render order: it lives in separate meshes (`*_Glazing`, `EXT_Shell` primitive) so normal transparent sorting works.
- Opaque materials are **single-sided** (back-face culling on) - verified with a back-face render; don't set `side: DoubleSide` globally.
- Textures are sRGB for colour, linear for the hex normal map; the GLTFLoader handles this. `renderer.outputEncoding = THREE.sRGBEncoding` recommended.
- Colliders: nodes carry material `JT_Collision` - set `visible = false` after you've built your collision structure (e.g. three-mesh-bvh / your own raycast).

## 6. Repeated geometry
Three r128 has no `EXT_mesh_gpu_instancing`, so the exterior **merges repeated parts per material** (mullions, trees, panels) - far fewer draw calls than instancing individual nodes. Interior repeats (columns, bollards) are shared-mesh nodes (`*_Column.nn`) and can be turned into an `InstancedMesh` if desired.

## 7. File index for code
`metadata/floors.json` (one object per level: ids, GLB + collision paths, elevation, dimensions, plate polygon, doorways, spawns, light slots), `environment_manifest.json` (load graph), `interaction_points.json` (call buttons, doors, triggers, node names), `floor_dimensions.json`, `building.json` (global constants, stats).

## 8. Known behaviours to be aware of
- Standalone floor GLBs show the elevator/stair openings as dark voids (the levels above/below aren't loaded).
- FLOOR_24's ceiling closes the building; the open-air ROOFTOP GLB has no ceiling and expects a sky.
- Palm fronds / shrubs on exterior terraces are low-poly stylised stand-ins; swap for your Quaternius trees if preferred (they are in `EXT_Terraces_Greenery`).
''')

# ------------------------------------------------------------------ VALIDATION_REPORT
rows = '\n'.join('| %s | %s | %s |' % ('PASS' if c['passed'] else '**FAIL**', c['name'], (c['detail'] or '')[:150].replace('|', '/')) for c in V['checks'])
kh = V['khronos']
w('validation/VALIDATION_REPORT.md', f'''
# Validation report (actual results)

Method: `source/generation_scripts/validate.py` re-opens every **exported** GLB (not the generator state), parses accessors/nodes/images directly, and cross-checks `metadata/*.json`. The official **Khronos glTF-Validator** (npm `gltf-validator`) was run on every GLB.

**Result: {V['summary']['passed']} / {V['summary']['total']} checks passed.**
Khronos validator: **{kh['files']} files, {kh['errors']} errors, {kh['warnings']} warnings** (warning kind: {', '.join(kh['warning_kinds'])} - advisory only: the hex-screen normal map has no exported tangents; Three.js computes them in the shader).

| Result | Check | Detail |
|---|---|---|
{rows}

## Additional checks done during development
- **Back-face render test** (green = front face, red = back face) of exterior from 9 viewpoints and interior views: no inverted opaque geometry; the only back-facing pixels are double-sided foliage and slab undersides seen through shaft openings. This found one real bug (exterior slabs had no shaft openings, so the elevator car would have passed through slab discs) - fixed before packaging.
- Visual check of exterior and interior renders in `previews/`.

## What was NOT tested (honest limits)
- The GLBs were not loaded in an actual Three.js r128 browser scene in this session (no browser/GPU available). They pass the Khronos validator and use only core glTF 2.0 features, so r128's GLTFLoader should load them, but frame-rate numbers are not measured.
- Collision was validated geometrically (finite, non-degenerate, correct surface heights, spans the plate), not by running a character controller.
- Elevator/stair *behaviour* is intentionally not implemented (integration developer's job); alignment of the physical parts is verified numerically.
''')
print('docs written')
