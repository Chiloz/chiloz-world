# Suggested to delete

Nothing in the repo is ever deleted by Claude. Files that look unneeded are moved here instead, with the reason.
Delete them yourself when you agree (or move them back).

| File | Moved from | Why it is suggested for deletion |
|---|---|---|
| `sets"q` | repo root | 99 KB of coloured `git diff --stat` output (the `incoming/Downtown City MegaKit` FBX list) saved by accident from a pager (`s` + typed filename). Not used by anything. Moved 2026-12-12. |
| `godot_audio_sfx_generated/step_grass_1..3.wav`, `step_sand_1..3.wav`, `step_puddle_1..3.wav`, `swim_stroke_1..2.wav` (+ their `.import`) | `godot/audio/sfx/` | The G9 *generated* (synthesised) grass, sand, puddle and swim-stroke sounds. Play-test 1 (bugs 5, 7, 8, 10) replaced them with real CC0 recordings under the same names (plus more takes), cut by `tools/godot/cut_sfx_playtest.py` - sources and licences in `REPORT_PLAYTEST1.md`. Nothing loads these copies any more. Moved 2026-12-12. |
- `roads_extra.json` (from `godot/data/`): the old Kopala Heights road and ring, 2026-12-20. The villas moved next to the main Villa on 2026-12-22 and every road now comes from `godot/data/plan.json` (`tools/godot/makeplan.py`), so nothing reads it.
- `villas_box_2026-12-20.gd.txt` (was `godot/scripts/world/villas.gd`): the code of the five box villas with pocket rooms. Since 2026-12-22 all six villas on Kopala Heights are built from the villa kit (`villa_base.gd` and the designs next to it), so nothing uses it.
- `road_2026-12-20.gdshader.txt`, `roadnet_2026-12-22.gd.txt` (from `godot/shaders/` and `godot/scripts/world/`): the old road look and builder, replaced by the road kit roads on 2026-12-22 (evening).
- `oceankit_first_try/`: first version of the Oceanarium kit (2026-12-24, two files, flat materials). Replaced the same night by `godot/world/oceankit/ocean_kit.glb`; the builder is tools/oceankit.
- `occlusion.gd` (was `godot/scripts/world/occlusion.gd`, 2026-12-24, never released): not drawing what stands behind buildings (Godot's occlusion culling). Measured on the Lenovo N23: 2-5 ms of 185, inside the noise, so it was taken out again. Its generated `occlusion.gd.uid` was deleted by mistake instead of moved; Godot makes a new one if the script ever comes back.
