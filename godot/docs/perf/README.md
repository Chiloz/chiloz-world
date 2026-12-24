# Speed, 2026-12-24 (Lenovo N23: Intel HD 400, 2 cores, 3.7 GB; 1366x710, Compatibility renderer)
`2026-12-24_before.txt` / `before/` and `2026-12-24_after.txt` / `after/`: same 12 spots, same camera.
**How far to trust it:** triangles, draw calls and video memory are exact. Times are not: the laptop slows itself down as it gets warm (the same spot
went from 93 to 144 ms within one run) and other programs disturb it, so one fps number can be 40% off.

Kept: seabed decor in cells with simpler versions far away, hidden above water; dense world meshes cut into cells with simpler versions; characters with
simpler versions; compressed textures in video memory; plain-coloured garden things merged; far people, cars and ships move once per picture; one shadow
layer over 45 m inside the Oceanarium and the towers (5 and 11 ms of about 187 in the hall, two tries).
Taken out again because it gave nothing sure: occlusion culling (2 to 5 ms of 185), simpler collision shapes, 30 physics steps, merging plain
colours in the world and the characters, coarser LODs.
