> **Done on 2026-12-22**: Airie drew the pictures and cloud Claude built the kit itself (`tools/roadkit/`), so section 2 does not have to go to Sonnet any more.
> Section 3 (extra villa parts) is still open.

# Asset order: Kopala road kit (and extra villa parts)

Same pipeline as the villa kit: **Airie draws, Sonnet builds a generator script, cloud Claude checks it and puts it in the game.**
Nobody has to wait for this: the game works without it. Written 2026-12-22.

## 1. For Airie (ChatGPT): paste this, one picture per numbered line

> Make a set of reference pictures for a stylised-realistic game town in Zambia, late afternoon light, clean and slightly polished like a
> premium architecture render, no people, no text, no logos. Same street in every picture, 16:9. Show how the pieces meet: kerb, gutter,
> pavement, grass edge.
> 1. A straight two-lane town street seen from 3 m high: dark asphalt with soft wear and patched repairs, white edge lines, broken yellow
>    centre line, concrete kerb with a gutter, paved footpath in warm grey blocks, jacaranda trees in square tree pits.
> 2. The same street from straight above, to scale, with the widths readable: lanes 3 m, gutter 0.3 m, kerb 0.15 m, pavement 2 m.
> 3. A T-junction and a four-way crossing from above: rounded kerbs, zebra crossings, stop lines, dropped kerbs.
> 4. A small roundabout with a planted island and a low stone ring.
> 5. A country road without pavement: asphalt with a red soil shoulder, gravel edge, grass growing over it, a wooden guard rail on a bend.
> 6. Street furniture on a plain background: street lamp, bus shelter, bench, bin, bollard, road signs with blank faces, storm drain grate,
>    manhole cover, speed hump.

## 2. For Sonnet: attach Airie's pictures and `tools/villakit/build_villa_kit.py`, then paste this

> Write `build_road_kit.py`, one Python script (numpy + Pillow only) in the same style as the attached `build_villa_kit.py`: it writes
> `road_kit.glb` and `PARTS_ROADS.md`. Match the attached pictures.
> Rules: metres, Y up. The road surface is at y = 0, kerb top at y = 0.15. A cross-section runs along X with its centre at x = 0, the road runs
> along Z. Every straight part starts at z = 0 and is 4 m long, so parts repeat without gaps.
> **The roads bend and climb in the game, so I also need the CROSS-SECTIONS as data, not only parts**: a JSON `road_profiles.json` with, for
> `town` (lanes, gutter, kerb, pavement) and `country` (lanes, red soil shoulder, grass edge), a list of points (x, y), the material and the
> u coordinate at each point. The game sweeps them along its own road lines.
> Materials (max 8, textures tile, 1024 px, albedo + normal + roughness): asphalt, asphalt_patched, line_paint, kerb_concrete, paving, red_soil,
> gravel, metal_dark. Lines are separate thin meshes 1 cm above the asphalt, never painted into the asphalt texture.
> Parts: tree_pit, zebra_6m, stop_line, dropped_kerb_2m, roundabout_island (radius 4 m), guard_rail_4m, street_lamp (empty named LIGHT at the
> lamp), bus_shelter, bench, bin, bollard, sign_round, sign_triangle, storm_drain, manhole, speed_hump_6m.
> Under 12,000 triangles together, one material per surface, normals outwards, no two faces in the same plane, a collision mesh named
> `<part>_col-colonly` for everything taller than 0.3 m. Do not build a town, only the kit. Finish with a self-check that prints triangle counts,
> bounds and any open edges.

## 3. Extra villa parts, only if there are messages left

wall art 2 m, wardrobe 2 m, bathroom set (bath, washbasin, toilet, shower screen), TV wall 3 m, grand piano, outdoor kitchen 3 m, hedge 2 m,
flower bed 2 m, garden path slab, swing seat. Same rules as `godot/world/villakit/PARTS.md` (pivot at the bottom, front = -Z).

## 4. Then

Josaphat sends the files here; cloud Claude checks them (`check_kit.py`), sweeps the profiles along the roads of `godot/data/plan.json` in
`godot/scripts/world/roadnet.gd` and keeps the old look behind a Settings switch until he has compared the two.
