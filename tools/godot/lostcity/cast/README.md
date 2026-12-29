# The cast, cut out and ready for Tripo (start here in a new chat)

Each character has `_front`, `_right`, `_back`, `_left` and `_three` (three quarter), 1024 x 1024 webp, cut from Airie's sheets in
`~/Documents/ideas` by `../crop_sheets.py`. "right" and "left" are the sheet's own labels. The slivers in
`fighter_front`, `fighter_right` and `sala_right` are gone (2026-12-29). `guard_*` is the two-headed serpent, cut by `../crop_guard.py`.
Not cut yet: Lullaby the whale.

For each character, one at a time (the free plan runs one job at once):
1. `tripo_create_image_upload_grant` (image/webp, exact size), then PUT the file with the headers it returns. Four times: front, left, back, right
   (`python3 ../tripo_put.py FILE` with the grant's JSON on stdin does the PUT). Fighter: leave `left` out, that drawing forgot her shield.
2. `tripo_multiview_to_model`: family hd, model_version `v2.5-20250123` (the only one the free plan can export), texture and pbr true.
3. Wait with `tripo_get_model_task`, `tripo_export_model` as glb, `tripo_get_model_export`, download with curl.
4. Unpack for Godot (`gltf-transform copy`, then `dequantize`), look at it from four sides, put it in `godot/lostcity/kit/`.
5. The models look along +X and are 1 unit big. Swimmers use `creature.gdshader`; the ones with legs need `tripo_rig_model` (20 credits).

Hosts that must be allowed: `tripo-data.s3.us-west-2.amazonaws.com` (up) and `tripo-data.rg1.data.tripo3d.com` (down).
Credits: 200 a month free, about 30 used on 2026-12-29 at the listed 15 a model; the balance cannot be read from the tools.
Check the first multi-view job before starting the rest.

Suggested order: mfinshi (the Kraken), king, queen, fins, fighter, then bwelo, pincho, thug, brute, fista, voltoka.
Door guards Ask and Answer: Josaphat chose the two-headed serpent (2026-12-29).

**The free plan refuses the multi-view tool** (`multiview_modeling`, tried 2026-12-29). Josaphat chose the free way: `tripo_image_to_model` with the front
picture only (same settings), so steps 1 and 2 above need one upload. The sides and back are Tripo's guess. Both hosts are allowed since that evening.
Done: mfinshi (task 01a2c2e6-3132-726e-b323-139cd74b3b2b, 3.5 minutes). After step 4 run `../unwhite.py in.glb out.glb`: it paints out the white paper
Tripo leaves on the edges. He moves with shader kind 3. Also done: king, queen, fins. **Then the credits were gone** (`insufficient_balance`), so a textured model costs about 30, not 15. Left: fighter, guard, all others.
For the game: `gltf-transform weld`, `simplify --ratio 0.14 to 0.4`; full-quality ones are on `lost-city-full`.
`lostcity.gd` is ready: put `king.glb`, `queen.glb`, `fins.glb`, `guard.glb`, `fighter.glb`, `mfinshi.glb` in `godot/lostcity/kit/`, import, and they stand
in the city by themselves (table `CAST`; fighter and mfinshi take over from the stand-ins). Tried with copies of the stand-in: walls 4/4.
Pictures: `--only=terrace,stair,police,nest,mermaids`.
Cost: listed 15 credits for an H2.5 model; whether the texture is extra is not certain, so ask Josaphat for his balance (2 stand-ins + mfinshi made so far).
