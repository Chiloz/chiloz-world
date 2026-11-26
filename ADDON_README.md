> Already merged into this zip on 2026-11-26 (steps 1 to 5 done). Kept for reference.

# GLB add-on — how to merge into the Phase 5 zip

1. Unzip `chiloz_world_glb_addon.zip`. It contains a `chiloz-world/` folder with the same layout as your Phase 5 project.
2. Copy its contents **into** your `chiloz-world/` folder (merge, don't replace). It only adds new files; it does not overwrite anything:
   - `GLB_PLAN.md`, `ASSETS_GLB.md`, `NEXT_CHAT_PROMPT.md`, `ADDON_README.md`
   - `tools/glb/` (pack + audit tools; run `npm install` inside once)
   - `public/assets/models/` (`trees_v1.glb`, `ground_v1.glb`, `manifest.json`)
   - `incoming/` (empty drop folders with READMEs)
3. Paste this line at the very top of `HANDOFF.md` and at the top of `PLAN.md` section 7:
   `READ GLB_PLAN.md FIRST — it supersedes PLAN.md section 7 from Phase 6 onward. Old Phase 6 (code-built wildlife) is cancelled; old Phase 7 (QA) is now Phase 11.`
4. Copy the table row from `ASSETS_GLB.md` into `ASSETS.md`.
5. Zip it all again as the new project zip and give it to the next chat together with `NEXT_CHAT_PROMPT.md`.
6. Keep `incoming/` out of your Firebase deploy (it is not under `public/`, so it already is).
