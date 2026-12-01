# ARCH_AUDIT: architectural quality upgrade, Phase 1 (2026-12-01)

Status key: DONE = replaced and tested, KEEP = left alone on purpose, TODO = next pass.

## Inventory (what exists, what it is built from, what happens to it)

| Group | Count | Built in | Today | Plan | Status |
|---|---|---|---|---|---|
| FIN TOWER | 1 | `fintower.js`, `exterior_v1.glb` (JOKACHI Labs) | Landmark south of the plaza, entrance north | Interior is a separate task; four brand panels wait for approved art | DONE |
| Residential houses | 48 (16 Mini Town, 32 lane houses: riverside 6, east bank 4, villa lane 8, west end 14) | `townbuild.js house()`, frozen data in `housedata.js` | Code boxes: box + roof + flat windows | Kit modules in `houses_v1.glb`, assembled per house | DONE |
| Skyscrapers | 5 | `citytowers.js` (code) | Boxes with window textures | Re-skin and add depth with kit trims, crowns, entrances | TODO |
| Large blocks | 2 | `citytowers.js` (code) | Boxes | As above | TODO |
| City shops | 5 | `citytowers.js` (code) | Boxes with awnings | Kit shopfronts | TODO |
| City kit buildings | 3 | `city_v2.glb` (Downtown kit, merged) | Red brick, simplified | Re-tint away from red brick where it clashes | TODO |
| Civic and shop buildings in Mini Town | 18 (church, clinic, hall, library, police, bank, post, grocery, 4 shops, restaurant, mosque, fire, fuel, 2 schools) | `townbuild.js` (code) | Boxes with signs, recognisable by silhouette and sign | Keep identity, add kit windows, doors, trims, roofs | TODO |
| Hotel | 1 | `hotel.js` | Working interior | Do not touch; visual notes below | KEEP |
| Mall | 1 | mall modules | Working interior | Do not touch; visual notes below | KEEP |
| Old house | 1 | `house.js` | The original bungalow | Not a lane house; separate | KEEP |

## Kit pieces that fit and that do not

Used for houses: Door_1, Door_2, Door_3 (simplified), Trim_Column_Center, Metal_Column_Small_Center, Prop_ACUnit, all re-skinned onto one atlas (flat colours, no red brick, no slate).
Not usable at house scale: the kit windows (Metal_Window, Trim_Window, Brick_Window_*) are full 2 x 3 m wall panels with 300 to 1,100 triangles and baked "fake interior" materials, which also drag in extra textures. Window openings, frames, bars and shutters are generated instead.
Good for the city pass: Cornice_*, Metal_FullWindow, Metal_Window, Entrance_Concrete_*, Stairs_*, Roof_2x2/4x4 (asphalt flat roofs), Prop_Planter_Single, Metal_Column_*.
Avoid: Roof_Slate_*, Roof_SlateCornice_*, all Brick_* red-brick pieces except as tinted trim.

## Brief versus repo (differences found)

- Mini Town has 16 houses and 18 civic buildings, not 18 houses. The 48 houses are ids 0 to 21 and 30 to 55 (22 to 29 were removed earlier).
- The brief calls the new tower both FIN TOWER and CHILOZ TOWER. FIN TOWER is the display name; node names are as supplied.
- The tower is 86 x 45 m with wings, wider than any city lot, so it cannot sit in the plaza rows.

## Coupling that the upgrade has to respect

- `housedata.js` ids, order and ownership are frozen. The new houses read width, style, wall, roof, veranda, tank and seed from it and change nothing in it.
- `homes.js` builds the furnished room inside the exact footprint (hw x hd 3.2, wall height 2.75) and paints the open door at door x = +-0.9 on the front plane. The new models keep all of that.
- Colliders: `collide(h)` is unchanged; the tower adds eight boxes.
- Night: houses glow through an emissive map driven by `town.setNight`; the tower through `fin.setNight` from `city.setNight`.
- Detail culling: the GLB houses register with the same parameters as the town group.

## Out of scope, recorded for the environment phase

Code-built flowers, bushes and landscaping around the hotel (`hotel.js`) and the lane gardens; street trees in `townbuild.js` (treeSpots).

## Hotel and mall: visual notes for later

Not touched. Both would gain from kit cornices and window frames on the exterior, the same palette as the new houses, and real glass on the hotel entrance. No interior changes proposed here.

## Update 2026-12-01: city code-built buildings
Detail layer added (see D-87). Still to do: city_v2.glb kit buildings, Mini Town civic/shop buildings.
