# The cast, cut out and ready for Tripo (start here in a new chat)

Each character has `_front`, `_right`, `_back`, `_left` and `_three` (three quarter), 1024 x 1024 webp, cut from Airie's sheets in
`~/Documents/ideas` by `../crop_sheets.py`. "right" and "left" are the sheet's own labels. `fighter_front`, `fighter_right` and `sala_right`
have a sliver of the neighbouring tail in them: wipe it before use. Not cut yet: Lullaby the whale and the door guards.

For each character, one at a time (the free plan runs one job at once):
1. `tripo_create_image_upload_grant` (image/webp, exact size), then PUT the file with the headers it returns. Four times: front, left, back, right.
2. `tripo_multiview_to_model`: family hd, model_version `v2.5-20250123` (the only one the free plan can export), texture and pbr true.
3. Wait with `tripo_get_model_task`, `tripo_export_model` as glb, `tripo_get_model_export`, download with curl.
4. Unpack for Godot (`gltf-transform copy`, then `dequantize`), look at it from four sides, put it in `godot/lostcity/kit/`.
5. The models look along +X and are 1 unit big. Swimmers use `creature.gdshader`; the ones with legs need `tripo_rig_model` (20 credits).

Hosts that must be allowed: `tripo-data.s3.us-west-2.amazonaws.com` (up) and `tripo-data.rg1.data.tripo3d.com` (down).
Credits: 200 a month free, about 30 used on 2026-12-29 at the listed 15 a model; the balance cannot be read from the tools.
Check the first multi-view job before starting the rest.

Suggested order: mfinshi (the Kraken), king, queen, fins, fighter, then bwelo, pincho, thug, brute, fista, voltoka.
Open question for Josaphat: which door guards Ask and Answer (two-headed serpent, seahorses or koi)? Suggested: the serpent.
