# Day shift: paste this into Claude Code on the laptop

> Read CLAUDE.md, the top of HANDOFF.md and docs/ROADMAP.md. You are on the DAY SHIFT: the work that needs the internet
> to download assets and addons. The night shift (cloud Claude, 2026-12-20) already built N1-N8, story chapters 1-4,
> Old Kopala and the Mweru Queen. Do the D-phases below **in order**, one after another, without waiting between them.
> For every download: find the exact pack/addon, check its **licence** (CC0/MIT preferred) and its **size**, print both,
> then download into `incoming/<name>/` (never commit huge unused files; move rejects to `suggested_to_delete/`).
> After each phase: run every test (`--n1test --n3test --n5test --n6test --n7test --n8test --g4test --g6test --g7atmos
> --seatest --skytest --isletest`, plus `--audit`), commit + push to main, add a HANDOFF entry, tick ROADMAP.
> Josaphat's standing OK (chat, 2026-12-19): finished + tested work is published straight away with the Actions workflow
> "Chiloz World app release" (kind patch, or full when project.godot/addons change). Never delete files.

## D1 Real mountain (#6)
- Addon: **Terrain3D** (TokisanGames, MIT, Godot 4) from GitHub releases. Check the build matches Godot 4.8.
- Rebuild the mountain area (around -40..40, -460..-260, see godot/data/gameplay.json landmarks: foot, cave1-3, halfway,
  lake, falls, summit) as sculpted terrain: rock on steep slopes, grass/snow by height, trails painted into the ground
  (no glued-on road), the tunnel/cave mouths cut into the rock. Keep: the waterfall (scripts/atmos/waterfall.gd), the
  lake (deepwater.gd LAKE), the Crystal Throat mouth at (-80.9, -316.8) (scripts/world/cave.gd + story chapter 4),
  the summit shard spot (-12, -390.8) (story chapter 1). Hide the old baked mountain chunk only where the new terrain
  replaces it (world_import.gd HOLES-style), and re-run `--audit` (no SINK/FLOAT there).
- Settings toggle for the detailed terrain (Low = the old mesh).

## D2 Furniture + mall kits (#7, #10)
- Kenney **Furniture Kit** (CC0) and food/shop packs (Kenney "Food Kit", a market/shop kit). Size check first.
- Use `scripts/world/furniture.gd` style (cached meshes, `place()`), extend Furniture or add a sibling class for GLBs.
- Furnish: the hotel rooms that are still empty, JOKACHI Tower floor 24 (private), the Villa, Mini Town shops.
- THE MALL (#10): rebuild Riverdale Mall as a real mall (atrium + skylight, escalators, 2-3 floors, food court,
  cinema, supermarket, clothing store that changes your outfit, electronics, arcade; guards, cleaners, shoppers with
  bags), loaded only when you go in. Then story CHAPTER 5 "The Vault" (the last shard under the mall) in
  `scripts/game/story.gd` (add CH5, LAST_CHAPTER = 5) and the FINALE chamber (reads `finale_message`, which Josaphat
  writes himself: leave it empty and show a placeholder only to him).

## D3 Sea pack (#12)
- Mermaid(s), rays, turtles, jellyfish, a whale shark/whale, an angler fish (CC0/CC-BY from Quaternius, Poly Pizza,
  Sketchfab CC0). Check licences and sizes.
- scripts/sea/sealife.gd: add them by depth (reef, wreck at -17 m, Old Kopala at -48 m: scripts/sea/sunken.gd).
- A Merfolk town next to Old Kopala (mermaid residents with babble voices: voices.gd kind "pet"/"human" or a new kind).

## D4 Piper voices (#17)
- `pip install piper-tts --break-system-packages`, download 3 voices (print sizes), then
  `python3 tools/godot/makelines.py`: records every story line into godot/audio/lines/<md5>.ogg; voices.gd already
  plays a recording instead of babble when one exists. Commit the .ogg files (small).

## D5 New races (#13)
- Josaphat downloads the race models. Import them like the Kenney mini characters (scripts/sea/isle_life.gd `_model`),
  give each race a home district, a culture (food, music, colours, a greeting), voices (voices.gd BASE pitch), and let
  them join social.gd's life.
