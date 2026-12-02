# Integration hand-off (for the Claude/developer who wires this into Chiloz World)

Nothing here modifies the city. You decide the tower's position/rotation/scale in the world.

## 1. Scale - decide this first
The tower is authored at 1 unit = 1 m and stands **140 m tall, 54 m wide**. If Chiloz World buildings are smaller than real-world scale, scale the *whole* `tower_root` group uniformly (e.g. 0.5). Scale the exterior, interiors, components and collision by the **same** factor and multiply every metadata coordinate by it; scaling the player instead (or camera height) is also fine. Never scale parts independently.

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
