# Job 3: the end of THE BROKEN CROWN (built by cloud Claude on 2026-12-24, merged onto 1.0.0 on 2026-12-25, main 8db3288)
**For Claude Code:** take this over instead of building job 3. Merge the branch or `git am story_ending.patch`, import, run the tests, look at it on the real screen, then go on.

New: `scripts/world/crown_vault.gd` (chapter 5: bronze door in the loading yard behind Riverdale Mall, rooms of light, water, wind, song, the vault, the Crown Chamber),
`scripts/game/finale.gd` (crown scene, balcony at (150, 90, -60), fireworks, message, editor), `scripts/game/crown.gd` (GoldCrown), `audio/story/` (2.8 MB, made by
`tools/story/make_sounds.py`, nothing downloaded), `tools/finale_test.gd`.
Changed: `story.gd` (chapters 5 + 6, crown on the head), `main.gd` (test hook), `settings.gd` + `hud.gd` (switch `story_fx`), `rain.gd` (it rained inside the cave of chapter 4),
`database.rules.json` + `rules.cases.mjs` + `mockfirebase.mjs` (`private/finale`). If job 2 changed the last three as well: keep both sides.

- **Bug fixed on the way:** story.gd read the guest's save before sign-in and never again: signed-in players were back at chapter 1 after every restart. Claude Code
  found it too; the two fixes are one now: `main.gd _swap_saves` calls `story.take_over()`.
- **The message** is only in the database (`private/finale` {text, t}); both owners read, only Josaphat writes. Never put it, or a copy of it, in the repo, a log or a test.
  THE RULES MUST BE LIVE BEFORE HE CAN SAVE IT: put them in the same `firebase deploy --only database` as job 2 and ask him once.
- He writes it at the bronze door (Travel > Riverdale Mall, walk round to the back): Shift+E "Write the message"; "Preview the ending" is the button next to it. No need to play the story first.
- Job 2: done: `whereabouts.gd` shows people as "in the old vault" / "in a private place"; nobody can Join in the vault or on the balcony.
- Release notes: "The Broken Crown: the last chapter and the ending". Not a word about the message.

Tests: `--finaletest --noupdate --offline` (57), `--finaletest=net --noupdate --netbase=http://127.0.0.1:9199` (73, with the mock server), rules 127. Older tests green here: g4 36, g5 42, g6 32,
g7atmos 85, n7 36, ocean 43. `--skytest`: "two sharks..." fails without this work too; "someone caught a fish out of the clouds" failed in 2 of 3 runs here and passed in the only run without it: look at it.
Pictures: `--finaledemo=door|stairs|light|water|wind|song|vault|chamber|assemble|balcony|message|crown --shot=a.png --shotframes=60`.
**Not checked:** the real screen, the real fps (balcony!), how the music sounds, Forward+, phones, real accounts.
