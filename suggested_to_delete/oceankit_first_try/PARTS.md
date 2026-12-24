# Kopala Oceanarium kit

Made by tools/oceankit/build_ocean_kit.py from Airie's pictures. Front = -Z, pivot bottom middle. `ocean` = tank water (swap for FishKit.water()).

## Modules and furniture: `ocean_kit.glb`

| Part | Group | Size (m) | Tris | Col tris | Notes |
|---|---|---|---|---|---|
| `dome_main_12m` | Module | 25.1 x 12.9 x 25.1 | 7308 | 520 | radius 12 m, open floor; a tunnel or an arch goes through the base: scale or cut with cutter.gd |
| `dome_small_7m` | Module | 15.1 x 8.9 x 15.1 | 5244 | 424 | radius 7 m, open floor; a tunnel or an arch goes through the base: scale or cut with cutter.gd |
| `tunnel_6m` | Module | 6.2 x 3.9 x 6.2 | 968 | 132 | glass tunnel along Z (0..6), 5 m wide inside; floor included. Copy after copy joins up |
| `aquarium_wall_6m` | Module | 6.2 x 4.3 x 2.1 | 30586 | 12 | tank 4.2 x 2.8 m seen from -Z, 1.6 m deep; put fishkit.gd schools in it |
| `entrance_arch` | Module | 6.6 x 5.5 x 1.2 | 1048 | 24 | opening 4 m wide, 4.6 m high; glass doors are separate (tower.gd has sliding ones) |
| `spiral_ramp_180` | Module | 8.7 x 4.5 x 17.3 | 1760 | 252 | half a turn, rises 3 m, walkway 5.5..8.5 m from the axis; next one: up 3 m, turned 180 degrees |
| `balcony_8m` | Module | 8.6 x 3.0 x 4.8 | 1062 | 104 | sticks out to -Z from a wall at z 0 |
| `pillar_5m` | Module | 1.6 x 5.0 x 1.6 | 976 | 12 |  |
| `floor_4m` | Module | 4.0 x 0.1 x 4.0 | 10 | 12 | 4 x 4 m dark tile |
| `floor_band_90` | Module | 6.4 x 0.0 x 6.4 | 396 | 0 | a quarter ring of inlay (radius 5.2..6.4) lying on the floor; 4 make a circle |
| `railing_4m` | Module | 4.0 x 1.2 x 0.3 | 126 | 18 |  |
| `ticket_desk` | Interior | 5.3 x 3.5 x 2.3 | 1180 | 148 | TICKET sign goes on the band (Label3D at y 3.2, z -1.75) |
| `bench_lit` | Interior | 3.1 x 0.9 x 1.0 | 496 | 24 |  |
| `lamp_post` | Interior | 0.7 x 3.6 x 0.7 | 1076 | 12 | light at y 3.25 |
| `tank_round` | Interior | 3.6 x 3.9 x 3.6 | 30488 | 52 | swim fish in it with fishkit.gd |
| `jelly_column` | Interior | 2.8 x 4.3 x 2.8 | 4110 | 52 | 5 jellyfish; the light belongs to purple |
| `touch_pool` | Interior | 4.4 x 1.1 x 4.4 | 1938 | 256 | water at y 0.72 (use the game's own water) |
| `gift_stand` | Interior | 3.8 x 3.4 x 1.4 | 1702 | 24 |  |
| `info_stand` | Interior | 1.0 x 1.5 x 0.8 | 214 | 12 | screen: Label3D at y 1.25, tilted 35 degrees |
| `restaurant_table` | Interior | 2.9 x 1.0 x 2.9 | 1056 | 60 | 4 chairs |
| `coral_planter` | Interior | 2.8 x 2.1 x 3.0 | 23176 | 44 |  |
| `fountain` | Outside | 5.9 x 3.0 x 5.9 | 1304 | 256 | spray: particles from y 1.5 |
| `planter_box` | Outside | 4.0 x 1.4 x 2.8 | 920 | 12 |  |
| `coral_branch_pink` | Sea | 0.7 x 0.8 x 0.7 | 7644 | 0 | 1 m high; scale freely |
| `coral_branch_orange` | Sea | 0.6 x 0.8 x 0.7 | 7644 | 0 | 1 m high; scale freely |
| `coral_branch_purple` | Sea | 0.8 x 0.8 x 0.7 | 7644 | 0 | 1 m high; scale freely |
| `coral_tubes` | Sea | 0.8 x 0.9 x 0.6 | 1248 | 0 | 1 m high; scale freely |
| `coral_fan` | Sea | 0.9 x 1.1 x 0.7 | 6228 | 0 | 1 m high; scale freely |
| `coral_brain` | Sea | 1.0 x 0.6 x 1.0 | 2184 | 0 | 1 m high; scale freely |
| `coral_table` | Sea | 1.2 x 1.1 x 1.2 | 1932 | 0 | 1 m high; scale freely |
| `coral_anemone` | Sea | 0.8 x 0.7 x 0.8 | 1444 | 0 | 1 m high; scale freely |
| `jellyfish` | Sea | 1.0 x 1.7 x 1.0 | 582 | 0 | pivot in the bell; pulse it by scaling |
| `whale_skeleton` | Interior | 13.2 x 2.8 x 5.4 | 3346 | 0 | 12 m, hangs from cables; pivot at the spine, head at -X |

## The building: `ocean_exterior.glb`

| Part | Group | Size (m) | Tris | Col tris | Notes |
|---|---|---|---|---|---|
| `oceanarium` | Exterior | 97.6 x 50.3 x 97.6 | 56952 | 3520 | y 0 = the plaza deck; the sea is about 3.5 m under it. Main hall radius 20.4 m, middle at z +9; doorway 6 m wide at z -11.6 |
| `pier_20m` | Exterior | 8.5 x 16.1 x 20.1 | 2178 | 44 | along -Z from 0 to -20; joins the platform's front at z -47.6, deck at y 0 |
| `ferry` | Exterior | 7.5 x 10.3 x 23.5 | 3030 | 44 | 24 m catamaran, waterline at y 0, bow at -Z |
