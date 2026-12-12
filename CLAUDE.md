# Chiloz World — rules for every Claude session

Read `HANDOFF.md` (newest entry at the top) and `godot/README.md` before starting.

## Standing rules (from Josaphat)
- **Never delete files.** Move anything unneeded into `suggested_to_delete/` at the repo root and add a line to
  `suggested_to_delete/README.md` saying what the file is, where it came from and why it is suggested for deletion.
- **Only one Claude session works on this repo at a time.**
- **Check for an existing solution first.** Before building something from scratch, look for a good Godot 4 addon or CC0 asset
  (GitHub, Godot Asset Library, Poly Haven, ambientCG) and prefer it if it is better. Record what you chose and why
  (in the report / README / HANDOFF), with licences.
- **Commit and push to `main` after each section works.** But **never** publish a release, update the in-game updater feed,
  or run `firebase deploy` without Josaphat's OK.
- **Graphics target: mid/high PCs on High**, but every new effect needs a toggle in Settings so weaker machines can turn it off.

## Practical notes
- Godot 4.8 project in `godot/`. Headless tests: `--g4test`, `--g5test` (needs `node tools/godot/mockfirebase.mjs 9199`),
  `--g6test`, `--g7atmos` (see `godot/README.md` "Test hooks"). Run them all before pushing.
- `godot --check-only --script X` cannot see autoloads (`Net`, `Settings`, `Updater`...), so "Identifier not found: Net" there is
  not a real error; load the project (`godot --headless --path godot --editor --quit`) to check scripts.
- The web game in `public/` is the live version; Firebase only deploys `public/`.
