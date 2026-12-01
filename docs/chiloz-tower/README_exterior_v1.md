# CHILOZ TOWER - exterior_v1 (handoff note)

Built by JOKACHI Labs as a **standalone, not-yet-connected asset**. Nothing in the repo was edited. Drop-in only; the integrating Claude wires it up.

## Files
| File | Purpose |
|---|---|
| `exterior_v1.glb` | The tower exterior (303 KB, 2,576 tris, 29 draw primitives, 14 materials, 7 embedded textures) |
| `exterior_v1.meta.json` | Measured dimensions, floor Y-levels, node names, tuning hints |
| `tools/chiloz-tower/build_exterior_v1.py` | Source generator (re-run to change sizes, colours, floor counts). Not for `public/` |

## Coordinate system
- Metres, **+Y up, front/main entrance faces +Z**, origin = centre of the podium footprint at ground level.
- Footprint incl. wings and canopy: x -44.0 to 42.0, z -19.97 to 25.5; height 81.7 m (to antenna tip).
- Rotate the root node to orient the entrance toward the street. Scale 1.0 = real metres.

## Floors (matches `TOWER_CONFIG`: floorHeight 3.6, occupiedFloors 18, rooftop 19)
Floor `n` spans y = n x 3.6 to (n+1) x 3.6. Full table in `meta.json -> levels`.
- Floors 0-1: podium (56 x 36 m) with wings. Floor 2: recessed transfer level with angled buttresses.
- Floors 3-16: tapered shaft (14 floors), **widens upward** like Findeco House, 10 bays per face.
- Floors 17-18: overhanging ribbon-window crown. Roof deck at **y = 68.4** (floor 19), billboard panels to y = 75.6.
- Occupied floors are 1-18; interiors are NOT in this file (loaded separately per the brief).

## Node names (all findable with `getObjectByName`)
- Meshes: `Podium`, `Entrance`, `Transfer`, `Shaft`, `Crown`, `RoofDeck`, `ExteriorLights`, `BillboardFrame`
- Brand displays (each its own mesh + material, texture swappable): `BRAND_CHILOZ` (+Z front), `BRAND_JOKACHI` (+X), `BRAND_SILENT` (-Z), `BRAND_BUNNY` (-X)
- `Anchors` group (empty nodes, details in `userData`): `ANCHOR_ENTRANCE_MAIN` (door, `triggerRadius` 2.5), `ANCHOR_EXIT_SPAWN_MAIN`, `ANCHOR_ROOFTOP_DECK_CENTER`, `ANCHOR_ROOFTOP_LOUNGE_DOOR`, `ANCHOR_BRAND_*`, `ANCHOR_BEACON_1/2`
- `Colliders` group (empty nodes): `COL_PODIUM`, `COL_WING_L/R`, `COL_CORE`, `COL_SHAFT`, `COL_CROWN`, `COL_CANOPY_COLUMN_L/R`. Each has `userData.type='box'` and `userData.size=[x,y,z]` (centred on the node). They are data, not meshes.
- Entrance is a flat threshold (no steps) with a canopy; the glass door is visual only. The door gap is open in the collider set, so the entry trigger is what the player walks into.

## r128 usage
```js
loader.load('assets/models/buildings/chiloz-tower/exterior_v1.glb', gltf => {
  const tower = gltf.scene;                       // root: CHILOZ_TOWER
  const cols = tower.getObjectByName('Colliders'); // read userData.size, then cols.visible = false or remove
  scene.add(tower);
});

// Day/night (materials share instances, so this is cheap)
function setTowerNight(tower, night) {
  tower.traverse(o => { if (!o.isMesh) return;
    const m = o.material, n = m.name;
    if (n === 'M_TOWER_GLASS') m.emissiveIntensity = night ? 1.6 : 0.0;
    else if (n.startsWith('M_BRAND_') || n === 'M_SIGN') m.emissiveIntensity = night ? 1.0 : 0.3;
    else if (n === 'M_LIGHT_EMISSIVE') m.emissiveIntensity = night ? 1.0 : 0.0;
    else if (n === 'M_GLASS_PODIUM' || n === 'M_GLASS_DOOR') m.emissiveIntensity = night ? 1.0 : 0.15; });
}

// Swap a brand panel texture later (keep 4:1 ratio, e.g. 1024x256)
const mat = tower.getObjectByName('BRAND_JOKACHI').material;
mat.map = mat.emissiveMap = newTexture; mat.needsUpdate = true;
```
The window lit-pattern is shifted differently on each face, so the four sides don't look copy-pasted.

## Decisions I made (so the next Claude doesn't have to guess)
- Built procedurally in Python, not Blender (no Blender in my environment). Open the GLB in Blender to refine; re-run the script to regenerate.
- r128-safe: no extensions, one UV set, no Draco/meshopt, embedded JPEG/PNG textures, repeat wrap + mipmaps.
- Materials are PBR with moderate metalness so they don't go black without an env map; an env map will make the glass and bronze look better.
- Four-brand artwork is **placeholder art** (fictional in-world brands). The JKC emblem on the JOKACHI panel is a stand-in until the real logo file is supplied.
- Podium wings are asymmetric (1 and 2 storeys) for a believable street silhouette; delete or restyle in the script if the world layout needs less width.

## Still needed from the integrating Claude (needs repo access)
Phase A audit (cave transition, `mall.js`, collision/nav, auth), register in `GLB_PLAN.md`/loader with lazy load + cache + fallback, place in world, hook colliders and entrance trigger to the interior loader, hook day/night, then update HANDOFF.md / PROGRESS.md / DECISIONS.md / ASSETS.md. Test on a real mid-range Android before deploying.

## ASSETS.md entry (paste)
`exterior_v1.glb` - CHILOZ TOWER exterior. Original work by JOKACHI Labs, generated procedurally (`tools/chiloz-tower/build_exterior_v1.py`). No third-party models or textures. Silhouette inspired by Findeco House, Lusaka (shape only). Billboard/sign text rendered with DejaVu Sans Bold (free licence). Placeholder JKC emblem pending real logo.
