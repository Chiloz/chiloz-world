# Villa kit parts list

58 parts, 8882 visual + 1104 collision = **9986 triangles**, 12 materials.

Size is the visual bounding box, width (X) x height (Y) x depth (Z), in metres.

| Part | Group | Size (m) | Tris | Col tris | Notes |
|---|---|---|---|---|---|
| `wall_plaster_2m` | Structure | 2.00 x 3.40 x 0.20 | 12 | 12 |  |
| `wall_plaster_4m` | Structure | 4.00 x 3.40 x 0.20 | 12 | 12 |  |
| `wall_plaster_corner` | Structure | 2.00 x 3.40 x 2.00 | 24 | 24 | one-piece L, 2 m legs along +X and +Z |
| `wall_concrete_2m` | Structure | 2.00 x 3.40 x 0.20 | 12 | 12 |  |
| `wall_concrete_4m` | Structure | 4.00 x 3.40 x 0.20 | 12 | 12 |  |
| `wall_concrete_corner` | Structure | 2.00 x 3.40 x 2.00 | 24 | 24 | one-piece L, 2 m legs along +X and +Z |
| `wall_stone_2m` | Structure | 2.00 x 3.40 x 0.20 | 12 | 12 |  |
| `wall_stone_4m` | Structure | 4.00 x 3.40 x 0.20 | 12 | 12 |  |
| `wall_stone_corner` | Structure | 2.00 x 3.40 x 2.00 | 24 | 24 | one-piece L, 2 m legs along +X and +Z |
| `wall_inner_corner` | Structure | 0.20 x 3.40 x 0.20 | 12 | 12 | 0.2 m post that fills the notch on concave corners |
| `wall_doorway_2m` | Structure | 2.00 x 3.40 x 0.20 | 36 | 36 | clear opening 1.5 x 2.6 m |
| `column` | Structure | 0.30 x 3.40 x 0.30 | 12 | 12 | bottom-centre pivot |
| `column_stone` | Structure | 1.00 x 3.60 x 0.50 | 12 | 12 | bottom-centre pivot, full 3.6 m so it stacks |
| `floor_slab_2m` | Structure | 2.00 x 0.20 x 2.00 | 12 | 12 | 2 x 2 m, top at y=0 |
| `floor_slab_4m` | Structure | 4.00 x 0.20 x 4.00 | 12 | 12 | 4 x 4 m, top at y=0 |
| `roof_edge_2m` | Structure | 2.00 x 0.35 x 0.62 | 24 | 12 | 0.6 m overhang toward -Z; meets slab at z=0 |
| `roof_edge_corner` | Structure | 0.62 x 0.35 x 0.62 | 36 | 12 | 0.6 x 0.6 outer corner, fills toward -X/-Z |
| `roof_slope_2x4m` | Structure | 2.00 x 1.29 x 4.00 | 60 | 12 | 15 deg; next one up-slope at z+4, y+1.0718 |
| `roof_gable_glass_4m` | Structure | 4.00 x 1.07 x 0.08 | 44 | 0 | triangle glazing under the 15 deg roof (on top of walls) |
| `chimney` | Structure | 1.20 x 3.00 x 1.00 | 36 | 12 | bottom-centre pivot; sink into the roof |
| `glass_panel_2m` | Glass | 2.00 x 3.40 x 0.08 | 84 | 12 |  |
| `glass_panel_4m` | Glass | 4.00 x 3.40 x 0.08 | 300 | 12 |  |
| `glass_double_height_4m` | Glass | 4.00 x 7.00 x 0.08 | 492 | 12 | 7.0 m tall = two storeys |
| `glass_corner` | Glass | 2.00 x 3.40 x 2.00 | 180 | 24 | L-shaped glazed corner, 2 m legs |
| `glass_door_frame_4m` | Glass | 4.00 x 3.40 x 0.08 | 204 | 36 | clear opening 1.88 x 2.57 m; pair with glass_sliding_door |
| `glass_sliding_door` | Glass | 1.94 x 2.60 x 0.08 | 72 | 12 | closed: offset (1.03, 0, 0) from the frame; slide +X or -X |
| `railing_glass_2m` | Glass | 2.00 x 1.10 x 0.08 | 36 | 12 | 1.1 m high |
| `railing_glass_corner` | Glass | 2.00 x 1.10 x 2.00 | 84 | 24 | 2 m legs |
| `wood_slat_panel_2m` | Details | 2.00 x 3.40 x 0.09 | 132 | 0 | cladding; sits in front of a wall (z -0.09..0) |
| `stair_floating` | Details | 6.00 x 4.65 x 1.66 | 468 | 28 | climbs +X: 6 m run, 3.6 m rise, 1.6 m wide, ramp collision |
| `pergola_4x4m` | Details | 4.00 x 2.80 x 4.00 | 324 | 48 | bottom-centre pivot, 2.8 m high |
| `garage_opening_6m` | Details | 6.00 x 3.40 x 0.26 | 72 | 36 | clear opening 5.2 x 2.8 m |
| `gate_driveway_4m` | Details | 4.00 x 1.95 x 0.09 | 240 | 12 | single sliding leaf, 2.0 m high |
| `gate_pillar` | Details | 0.68 x 2.52 x 0.68 | 36 | 12 | bottom-centre pivot |
| `pool_floor_2m` | Pool | 2.00 x 0.20 x 2.00 | 12 | 12 | fills the middle of pools wider than 4 m |
| `pool_edge_2m` | Pool | 2.00 x 1.70 x 2.00 | 36 | 24 | edge on z=0, water toward +Z |
| `pool_corner` | Pool | 2.00 x 1.70 x 2.00 | 60 | 36 | edges on z=0 and x=0 |
| `pool_steps` | Pool | 2.00 x 1.40 x 2.00 | 72 | 24 | entry from z=0 down toward +Z; 2 m wide |
| `pool_infinity_edge_2m` | Pool | 2.00 x 1.78 x 2.60 | 72 | 48 | water spills over z=0 into a 0.6 m trough (z<0) |
| `spa_2m` | Pool | 2.00 x 0.50 x 2.00 | 108 | 60 | raised 0.5 m above deck |
| `sofa_l` | Interior | 3.60 x 0.95 x 2.60 | 620 | 36 | long back on +Z, chaise on -X side |
| `ottoman` | Interior | 0.90 x 0.45 x 0.90 | 92 | 12 |  |
| `coffee_table_marble` | Interior | 1.50 x 0.42 x 0.90 | 80 | 12 |  |
| `kitchen_island` | Interior | 3.20 x 1.34 x 1.10 | 104 | 12 | stools go on the -Z overhang |
| `bar_stool` | Interior | 0.44 x 1.05 x 0.44 | 332 | 12 | seat 0.75 m |
| `pendant_light` | Interior | 0.34 x 1.40 x 0.34 | 200 | 0 | 1.4 m total incl. cord; place at ceiling_y - 1.4 |
| `chandelier_rings` | Interior | 2.30 x 1.98 x 2.30 | 1302 | 0 | 2.0 m drop; place at ceiling_y - 2.0 |
| `dining_table` | Interior | 2.60 x 0.77 x 1.10 | 92 | 12 | seats 6-8 |
| `dining_chair` | Interior | 0.48 x 0.92 x 0.50 | 146 | 12 | seat 0.47 m, back on +Z |
| `bed_king` | Interior | 2.60 x 1.35 x 2.33 | 260 | 24 | headboard on +Z |
| `bookshelf` | Interior | 1.60 x 2.60 x 0.40 | 426 | 12 | 1.6 x 2.6 m, open front -Z, back-lit shelves |
| `aquarium_wall_4m` | Interior | 4.00 x 3.00 x 0.82 | 490 | 12 | 4 x 3.0 x 0.8 m, viewed from -Z |
| `sun_lounger` | Outdoor | 0.76 x 0.86 x 1.95 | 116 | 12 | head on +Z |
| `umbrella` | Outdoor | 2.90 x 2.60 x 2.90 | 86 | 24 |  |
| `firepit_sunken_4x4m` | Outdoor | 4.00 x 1.00 x 4.00 | 624 | 104 | leave a 4x4 m hole in the deck; open side -Z, floor -0.6 |
| `bollard_light` | Outdoor | 0.15 x 0.80 x 0.14 | 108 | 12 |  |
| `planter_palm` | Outdoor | 1.20 x 1.74 x 1.27 | 200 | 12 |  |
| `boulder` | Outdoor | 1.54 x 0.67 x 1.04 | 80 | 12 |  |
