# Jobs for Claude Code on Josaphat's laptop (written 2026-12-24 by cloud Claude, from his ideas folder and this chat)

You are the only session changing this repo until job 4 is done. Cloud Claude is making 3D characters on its own disk and pushes nothing
until Josaphat says you are finished; leave the names `tools/deepcast/` and `godot/characters/deep/` free for it.

**How to work.** Do the jobs in order. After each one: run every test it could touch, commit, push to `main`, write a short HANDOFF entry, then go
straight to the next. Always start tests with `--noupdate --offline` (online tests: `--noupdate`). Never delete files (CLAUDE.md). The laptop's
system disk is nearly full: check `df -h` before big builds. Report real numbers, also when they are bad.
**Ask Josaphat first, every time:** publishing an app update or release, `firebase deploy` of anything, any download (name, licence, size).
**Christmas = jobs 1 to 4, ready by Friday 25 December 10:00.** If time runs out: finish what is open, skip to job 4. Job 5 is for afterwards.

---

## Job 1: SPEED (his own screenshots show 3 to 7 fps; Lenovo N23, Intel HD Graphics 400)
Nobody has ever measured the new places on a real graphics card. Measure first, guess never.
1. Extend `SPOTS` in `godot/tools/bench.gd`: city_noon, city_night, beach_noon, mountain_lake_noon (exist) + the southern roundabout, Mini Town,
   Kopala Heights, JOKACHI TOWER lobby and one office floor, aboard the Kopala Queen, the Oceanarium hall, its great dome under the sea.
   For each: fps, worst frame, draw calls, triangles, video memory, script time. Save the table as `godot/docs/perf/2026-12-24_before.txt`.
2. Find out what the limit is at the three worst spots, one change at a time: resolution scale 0.25 (pixels?), shadows off, water simple,
   residents 0 + traffic 0 (scripts?), trees and grass off, each world chunk hidden. Write down what each one gave.
3. Fix the biggest causes first. Likely ones, to be proven: scripts that tick every frame for things far away; hundreds of small meshes that could be
   a MultiMesh or be merged; no occlusion behind the towers (OccluderInstance3D on the big buildings); lamps and shadows; transparent glass and water
   drawn over each other; far things without a visibility range; the full-screen effects; world textures too big for this chip.
4. ~~Goal: at least twice the fps at every spot~~ **Dropped by Josaphat on 2026-12-24 (18:00):** bigger laptops are the target, not the Lenovo. Kept is
   only what measurably helped and leaves High looking the same. Result: HANDOFF, `godot/docs/perf/`. What is left stands under job 5.
5. Every change needs a setting or must be invisible. All tests green, the "after" table beside the "before" one.

## Job 2: BE TOGETHER ANYWHERE (his words: "Anywhere I am, anyone can find me when they join me. That's the whole point of the game.")
Today `net.gd publish()` squeezes everybody into |x|,|z| 499 m and y -9..159, so at sea, in the sky and under water friends stand in the wrong
place. His own sailing ships exist only on the player's own computer.
1. **Positions everywhere.** Wider limits in `net.gd` and `database.rules.json` for the whole world: the open sea (x to 4600, |z| to 4600), the sky isles
   (look up their real height), 100 m down. Keep the two protected areas (the Villa, JOKACHI TOWER floor 24) exactly as they are, and
   `players/lastX, lastZ` too. New fields only if old app versions keep working; the rules go live BEFORE the app update.
2. **On the same ship.** The six liners already sail by the shared clock. Send "aboard which ship" + the position in the ship's OWN frame, and draw the
   friend from that, so nobody slides or hangs behind the stern. Same for walking on deck, in the saloon and in the pool.
3. **His sailing ships** (The Penguin, The Bunny): whoever is at the wheel is the captain and sends position, heading, speed and sails about 5 times a
   second; everyone else sees the ship move smoothly, can walk on its deck and be carried. Captain lets go or leaves: the ship keeps its last state and
   the next one can take the wheel. Two people grabbing it together: the first one in the database wins.
4. **Join a friend.** An "Online now" list in Travel: name, where they are in words ("aboard the Kopala Queen", "Oceanarium, Shark Theatre"), a Join button.
   Join loads the place first (ship deck, sky isle, `oceanarium.travel_to()` and its halls below, tower floor, house), then puts you 1.5 m beside them on
   solid ground. Also "Invite", which shows the others a small card with Join. Setting "Friends can join me", on by default. The private places stay private.
5. They must also SEE each other there: `remote.gd` bodies swimming, on stairs, in the lift, at the wheel, sitting. Chat bubbles everywhere.
6. Free Firebase plan: keep messages small, send less when standing still; write down the expected data per hour for 2 and for 10 players.
7. Tests: the rules (protected places still closed, nobody can write for another person), `--g5test`, and a new `--togethertest` with two clients against
   `tools/godot/mockfirebase.mjs`: same liner, same sailing ship with a change of captain, sky isle, Oceanarium above and below, join and invite.
   Then ask Josaphat for the OK to deploy the rules, and give him a two-minute checklist to try it with two real accounts.

## Job 3: THE END OF THE BROKEN CROWN (story chapter 5 + the finale)
This is what the present leads to. Chapters 1 to 4 are playable; the fifth shard and the finale chamber are missing (`godot/scripts/game/story.gd`,
docs/ROADMAP.md). The big new mall comes later: this must work with the mall as it is.
1. **Chapter 5 "The Vault".** Mama Bwalya knows a way in: a service door behind the mall, stairs down, an old vault from before the city. Three rooms that
   each ask for something learnt in chapters 1 to 4 (light, water, wind/height, the song of the Crystal Throat), no fighting, 10 to 15 minutes, impossible
   to get stuck in. The fifth shard, reward like the other chapters.
2. **The finale chamber.** The crown comes together piece by piece over the plinth, the music swells, the sky over Kopala answers (every firework, every lamp, the
   sky isles light up), then the message opens and stays as long as the player wants. Afterwards: the crown can be worn, and the chamber can be visited again.
3. **The message is private.** It must NOT be in the app, the repo or a log: the download is public. Keep it in the database under `private/finale`, readable and
   writable only by the two owner accounts (same check as the Villa rule), and give Josaphat's own account a small editor in the chamber.
   Everybody else gets a beautiful general ending. If it is still empty, only Josaphat sees "your message is missing".
4. Tests: chapter 5 from start to end without cheating, the chamber for his account, hers and a stranger's. Old saves continue where they were.

## Job 4: VERSION 1.0
1. `--audit` over the whole map, fix what it finds. All tests of godot/README.md, one after another.
2. Play it like a stranger on the real screen for a good while: new account, tutorial, walk, shop, eat, swim, drive past, lift, ship, Oceanarium, story, sleep, restart,
   offline, back online. Screenshots of everything ugly; fix, or list with a reason.
3. Prepare a FULL release 1.0.0 (the updates have grown to 170 MB because the last full build is 0.10.2; a new base makes them small again).
   Update from an old installed version must keep account and saves: try that before anything goes out.
4. Show him the release notes and the sizes, wait for his OK, publish, install it on the laptop like a player would, check that it starts.
   Release notes never mention secrets (see HANDOFF).
5. **1.0.0 also needs a macOS build for ALL Macs** (added by Josaphat, 2026-12-24 evening). Cloud Claude already exported one from Linux with Godot 4.8.
   - "macOS" preset: architecture universal, bundle id `com.jokachi.chilozworld`, `codesign/codesign=1` (built-in, ad-hoc), notarization off, high_res on,
     s3tc_bptc and etc2_astc both on, `min_macos_version_arm64="13.00"`, `min_macos_version_x86_64="11.00"`, same filters as Linux.
   - `tools/godot/release.sh` makes `ChilozWorld-Mac.zip`, and `version.json` gets "macos" in builds and patch files (`updater.gd` already knows it).
   - Download page: button "Mac (Apple Silicon and Intel)" with the macOS versions and the "Open Anyway" steps.
   - Build it on GitHub Actions, not on this laptop. Ask Josaphat before publishing or deploying.

---

## Job 5, after Christmas: his fix list (~/Documents/ideas/NOTES has the pictures)
- **Speed, left over from job 1** (measured on the Lenovo N23, details in `godot/docs/perf/README.md`): draw calls (still 900 to 1600 a picture, the largest
  cost outdoors); the lamps lighting every pixel in the Oceanarium (without them 64 ms less); MSAA (17 ms in the city, 42 ms in the Oceanarium) and
  shadows (27 ms in the city); memory: the app needs about 1.9 to 2.4 GB and this laptop swaps, which is what the long frames while walking are (collision
  shapes 220 MB, engine objects about 600 MB). Tried without result: simpler collision shapes, 30 physics steps, merging plain colours, occlusion culling.
- **Water:** the river flows from the mountain pool to the park in one clean run with real water; frogs, snakes and insects at its banks, fish in the park.
- **City:** it still looks like one concrete slab: rounded and angled corners, real pavements, street lights; both southern roundabouts closed all the way round,
  grass patches off the tarmac.
- **Towers:** more floors in Chiloz Tower (it has three), JOKACHI TOWER computers that do small real things, IT people who know the secrets of the world and hint at them,
  the other buildings filled, the last lifts with the visible ride (`scripts/lifts.gd`).
- **High places:** falling with an animation, and a parachute from the mall that lets you land. Agreed: no blood.
- **His downloads** (~/Documents/ideas/3D ASSETS: 22 people packs of about 18 MB each, dances, animations): licence check first, then shrink them hard, then use them.
- The turtle at the beach: wait for his word.
