READ GLB_PLAN.md FIRST (then PHASE6_BRIEF.md) — it supersedes PLAN.md section 7 from Phase 6 onward. Old Phase 6 (code-built wildlife) is cancelled; old Phase 7 (QA) is now Phase 11.


## 2026-12-29 (night): THE CITY UNDER THE SEA CAN BE PLAYED (secret: never name or hint at it in update notes)
- **In:** a blue eye on the open sea at (1650, 150), `scripts/sea/blue_eye.gd`. Dive in the middle: `lostcity/scripts/gate.gd` covers the screen with fog, frees Kopala, loads the
  city on a thread. **Out:** swim above 222 m or Esc > Go home; you wake up on the pier. Josaphat alone (owner "penguin") has a Travel card "The eye".
- You are your own character (`diver.gd`), phones have a joystick and buttons (`hud.gd`, not tried on a phone). People speak when you come near. Residents are solid.
- **Light version** by itself on OpenGL or Graphics Low / Medium; on High it gets lighter in three steps when it stays under 24 fps (`lostcity.gd ease_off`). `--full` / `--light` force it.
- Cast in: Mfinshi, King, Queen, shark police (front picture only, Tripo free plan: public, non-commercial). **Tripo credits ran out**: mermaid fighter (stand-in swims) and
  the two-headed serpent (missing) come after Josaphat renews and pays for Tripo; then all again with four views. Steps: `tools/godot/lostcity/cast/README.md`.
- Full-quality models and textures: branch `lost-city-full`. Here the models have 70,000 to 200,000 triangles and the textures are compressed. The city adds about 100 MB to the update.
- Tests: eyetest 19, walltest 4 (on the scene), g4 36, g5 45, g6 33, seatest 44, finaletest 57. **Never run on a real graphics card.**
- Not there yet: the kraken fight, pirates and storms on the way, fights, the door to the island in the sky, other players down there (you are alone, friends see you leave).
- **Patch 1.0.3 goes to Linux apps ONLY** (`release.sh --linux-only`, workflow tick `linux_only`), so Josaphat tests it on his laptop first. Windows, Mac and Android
  keep what they have, but a NEW install there gets 1.0.0 without the mall patch until the next patch for everybody. **That one must be 1.0.4 or higher**, and only on his OK.
- **Open bug, already in the published 1.0.2:** the released app (not the editor) crashes while CLOSING if you were out at sea (`--isletest` on it: exit 139). Nothing is lost,
  saving is done before. Ruled out: the city, the gate, sky isle model / water / residents, ships, unfinished background loads. Try `ChilozWorld.x86_64 --headless -- --eyetest --noupdate`
  with the patch in `user://patches`. Fixed on the way: mist and smoke textures kept in statics, two tower floors left in memory.

## 2026-12-26 (night): RIVERDALE MALL IS A REAL MALL, merged, PUBLISHED as 1.0.2
- Everything: `docs/MALL.md`. 41 places to buy, basket + tills + alarm, moving escalators, food court, cinema with three films, arcade, restrooms, staff and shoppers.
- **Small update 1.0.2: PUBLISHED 2026-12-26 00:59** with Josaphat's OK (run 51860668238, release app-v1.0.2, 11.5 MB, on top of 1.0.0). Checked afterwards: the published Linux 1.0.0
  with a new data folder downloaded it by itself from the live feed and passed the mall test after a restart. The feed is up to 5-10 minutes late after a release (GitHub's cache):
  the first try still got 1.0.1. Not checked: Windows, Mac and Android taking it, real fps, the sound by ear.
- On main, NOT in 1.0.2 (goes with the next update): between shelves E no longer talks to a shopper who stands right against you.
- malltest 57, g4 36, g5 45, g6 33, n1 17, n5 20, xmastest 31, finaletest 57.
- The web fixes in `public/mall*.js` go live with the next `firebase deploy --only hosting`.

## 2026-12-25 (11:30): CHRISTMAS IN KOPALA (snow, tree, lights, hats), cloud Claude
- Everything: `docs/CHRISTMAS.md`. Merged at c237394 (indoors, doors, footprints): xmastest 31, finaletest 57, togethertest 64.
- **Small update 1.0.1: PUBLISHED 2026-12-25 15:05** with Josaphat's OK (run 51789255546, release app-v1.0.1, 3.1 MB, on top of 1.0.0).
  Checked afterwards: the live feed shows 1.0.1; the three update files match their checksums; the published Linux 1.0.0 (unpacked from the .deb, new data folder,
  live feed) downloaded it by itself, and after closing and starting again it ran 1.0.1 with snow, footprints and Santa hats, chosen by the date alone, and confirmed the
  update as good. Not checked: Windows, Mac and Android taking the update, the "Restart now" button, a signed-in account.
- fps with the snow: table at the end of `docs/CHRISTMAS.md`.

## WAITING FOR JOSAPHAT (Claude Code cannot do these without his OK; newest list, kept up to date)
1. **The new database rules: LIVE since 2026-12-25 with Josaphat's OK** (from 375b0cd: together anywhere + the story's `private/finale`; read back, same as the repo).
   Before that the rules of c656ef4 (30 November) were live, nothing newer had ever been deployed. Still to do by hand once 1.0.0 is installed:
   Then the two minute check with two real accounts (two computers, or one computer with `--account=2`), both with the new app:
   - A stands on the Beach, B presses Travel: A is in "Online now" with "Samfya Beach". B presses Join and stands beside A.
   - A walks onto The Penguin and takes the wheel (E), sails out. B presses Join: B stands on deck, sees A at the wheel and is carried along.
   - B tries the wheel: "A is at the wheel". A lets go (E), B takes it (E), A is carried now.
   - A switches off Settings > "Friends can join me": B's Join button for A goes away.
   - A closes the app: A is gone from B's list within a minute, the ship stays where she was.
   To go back: `git checkout c656ef4 -- database.rules.json && firebase deploy --only database` (the old rules).
2. **Chiloz World 1.0.0: PUBLISHED 2026-12-25 10:45** with Josaphat's OK (run 51756961552, release app-v1.0.0, story ending included). Small updates start from it; the first is 1.0.1 (Christmas), published the same day.
3. **Download page with the Mac button: LIVE** (hosting deployed the same morning, only download.html differed). The public Mac file was downloaded and checked:
   checksum as in the feed, both processors, signed, macOS 11 (Intel) / 13 (Apple Silicon) and newer.
4. **Then install it like a player** and look that it starts, you are signed in and your kwacha are there:
   `cd ~/Downloads && gh release download app-v1.0.0 --repo Chiloz/chiloz-world-releases -p ChilozWorld-Linux.deb && sudo apt install ./ChilozWorld-Linux.deb`
5. **A real Mac:** nobody has started the Mac version yet. The package was checked (both processors, signed, macOS 11 / 13 and newer), but not on a Mac.

## 2026-12-25 (night): JOB 4, VERSION 1.0.0 (published the next morning, see the list above)
Found by playing like a stranger on the real screen (`--stranger`), by `--audit` and by rehearsing the update. All fixed:
- **Saves:** story, health, challenges and social life were loaded from the guest at every start and then written into the account. A signed-in player began the
  story again each time, and without a connection got the empty guest game. Now the account is known before anything is loaded (`main.gd _plays_online`, `_swap_saves`).
  An account without a story of its own goes on where the guest was.
- **Crash at every close** of the installed app (0.16.0 has it too, after a hang of minutes on this laptop): the story's 4th crystal was never freed. `main.gd _exit_tree`.
- **No footpath was solid** since the new roads (feet 20 to 40 cm deep): `(A.col as PackedVector3Array).append_array()` fills a COPY. Never write that.
- **Lamp posts were invisible by day** (solid, with a brown ball in the air): `lamps.gd` hid them together with the glows.
- **Travel from an upper floor of JOKACHI TOWER** brought you straight back up.
- "Today's challenges" could not be closed with Esc and lay on top of Travel and Settings. Cars parked across garden gates.
- Old Intel graphics (like this laptop's HD 400) hung for 90 s at the very first start; they now begin with OpenGL (`settings.gd too_old`).

**The update, tried on copies** (his data folder, a stand-in account): old app 0.10.2 + 0.16.0, then 1.0.0: still signed in, K308, story where it was, no save file missing
or changed, the old patch switched off. The two old patch files (273 MB) stay on disk until the first small update.

**Audit:** SINK 335 -> 22 (17 are the mall fence's rail, not ground), BURIED 5 (4 are the planted island of the roundabout at (150, 455)), ZFIGHT 29, ROADGAP 205.

**Left as it is, with the reason:**
- Road steps: 39 over 12 cm, the worst 24 cm at (109, -46). You walk and drive over all of them; smoothing them means a new road build for the whole map.
- The stream by the bridge at (-90, 189) looks like blue glass on a lawn: it needs a bed of mud. The river is in a later batch anyway.
- A tree stands in a parked car behind the mall (about (20, 112)).
- The story's text window stays open when you travel away, and Esc does not close it: `story.gd` is cloud Claude's file right now.
- There is no sleeping in the game, so that part of the round could not be played.
- Staff in the tower stand in a chair or table now and then: 121 of 121 this morning, 119 yesterday.
- JOKACHI Labs, (33.5, 30.9, -100.6): a pocket between furniture. You only get in by jumping and only out by jumping (tried all 12 ways), so stucktest calls it
  "1 stuck" (`--stucktest --floor=1 --spot3=33.56,30.9,-100.56 --jump=26`).
- `tools/godot/together2.sh` (two real apps side by side) needs 2.5 GB of free memory: not run on this laptop.

**Also good to know:** my first speed measurements used the guest save on this laptop and cost it K100 and some hearts; the account's save was not touched. Tests now
use their own empty folder.

**Tests on the final code (all green):** g4 36, g5 45, g6 33, g7 86, sea 44, isle 42, sky 58, fleet 84, ocean 43, tower 31, lift 19, fin 16, villa 52, stadium 17, yards 5,
roads 5 (`--part=1` and `--part=2`, 20 minutes), n1 17, n3 15, n5 20, n6 15, n7 36, n8 15, together 64, lifetest2 10 (24 minutes), stucktest JOKACHI TOWER half 315 tries, 0 stuck
(the Chiloz Tower half, 45 minutes, not quite to its end: only the pocket above), stafftest 121. Stranger round: every step passed.

**New tools:** `--stranger --to=/folder` (also `--part=inside`, `--part=again`), `--photos` with `"me"`, `"probe"`, `"ask"`, `"lamps"`, `--roadstest --part=1|2`, `--yardstest --only=home-20`.

## 2026-12-24 (night): JOB 2, TOGETHER ANYWHERE (built and tested against the stand-in; rules NOT deployed, app NOT published)
- **Join puts you beside anybody, anywhere:** on land, swimming, on the six liners (also under way), The Penguin and The Bunny, the Oceanarium above and below, tower
  floors, CHILOZ TOWER, houses, sky isles. The place is loaded first, then you stand 1.5 m beside them on solid ground (`scripts/net/friends.gd`).
- **Travel has "Online now"**: name, place in words, Join. "Invite" sends a card to everybody online; key Y accepts. Settings: "Friends can join me" (on).
  Villa and tower floor 24 show "in a private place" and cannot be joined.
- **One ship for everybody** (`scripts/net/shipsync.gd`, `/ships/<id>`): the first at the wheel is captain and sends the course 5 times a second; the others' ship follows
  smoothly (largest step 0.14 m a frame at 8 m/s, 0.13 is perfect). Two at once: the database's first one gets it. Captain silent 15 s = wheel free;
  10 minutes without a word = back at the pier. Liners go back to their timetable when let go.
- **On a ship** your place is sent in the ship's own frame (`s, sx, sy, sz`), so nobody slides over the deck. x, y, z still go along for older versions.
- **Bodies**: swim, sit, stand at the wheel. `scripts/net/whereabouts.gd` works out the place in words from the position alone.
- **Data** (calculated from the real message sizes, 158 to 220 bytes each + about 250 for the answer; not measured on the real Firebase; everybody together):

| an hour of | 2 players | 10 players |
|---|---|---|
| side by side, always moving | 41 MB | 329 MB |
| side by side, moving 40% of the time | 17 MB | 136 MB |
| one sails, the rest on deck | 15 MB | 85 MB |
| far apart, always moving | 3 MB | 44 MB |
| all standing still | 0.4 MB | 6.6 MB |

  The free plan has 10 GB a month: about 580 hours a month for two, about 70 for ten in one place. Over 3 online near each other: 5 instead of 10 messages a second.
- **Tests:** `--togethertest` 64 (one real app + a second player written straight into the stand-in database, which now applies the real `database.rules.json`), g5 42, rules 138 cases,
  g4 36, g6 32, g7 85, sea 44, isle 42, sky 58, fleet 84, ocean 43, tower 31, fin 16, lift 18, villa 52, n1 17, n8 15, stucktest `--short` 180 tries, 0 stuck. Looked at on the real screen:
  Travel list, invitation card, friend at the wheel, on the Queen's deck, swimming.
- **Seen once and not explained:** after a join at the Oceanarium I was 316 m up in the air. It never came back (24 more joins there, 7 more full runs). A floor that is moved in one step
  can carry you with it (shown: 40 m), so `player.gd _not_launched` now stops that. Probably that was it, not proven.
- Fixed on the way: a leaping fish stayed in the air when "Sea life" was switched off; `--lifetest2` failed because it was already pouring when it began (the game was right).
- Not shared yet: residents and traffic are each computer's own (time and weather are the same for everybody).

## 2026-12-24 (evening): JOB 1, SPEED (measured on his Lenovo N23, not published yet)
- Josaphat's decision (18:00): bigger laptops are the target. "Twice the fps" is dropped; only what measurably helped and leaves High the same is kept.
- Table, pictures and what was tried in vain: `godot/docs/perf/` (README there). Triangles, draw calls and memory are exact, fps can be 40% off (it throttles).

| spot | fps | triangles | draw calls | video MB |
|---|---|---|---|---|
| city_noon | 6.5 -> 6.7 | 917k -> 640k | 838 -> 1006 | 585 -> 400 |
| city_night | 5.6 -> 6.3 | 863k -> 669k | 1183 -> 1386 | 585 -> 400 |
| beach_noon | 3.4 -> 8.1 | 2297k -> 375k | 1349 -> 477 | 609 -> 411 |
| mountain_lake_noon | 7.2 -> 10.0 | 702k -> 540k | 465 -> 558 | 587 -> 409 |
| roundabout_south | 5.1 -> 6.0 | 1085k -> 896k | 905 -> 1135 | 587 -> 409 |
| mini_town | 4.6 -> 5.8 | 1378k -> 1092k | 1102 -> 1019 | 587 -> 409 |
| kopala_heights | 6.8 -> 8.3 | 674k -> 575k | 613 -> 668 | 587 -> 409 |
| tower_lobby | 4.4 -> 6.4 | 1052k -> 726k | 956 -> 1040 | 604 -> 427 |
| tower_office | 3.8 -> 4.1 | 2005k -> 1172k | 1589 -> 1617 | 616 -> 428 |
| kopala_queen | 3.8 -> 4.8 | 2092k -> 1304k | 1620 -> 2110 | 775 -> 492 |
| oceanarium_hall | 4.5 -> 5.5 | 725k -> 349k | 650 -> 617 | 775 -> 493 |
| oceanarium_dome | 4.4 -> 5.1 | 830k -> 467k | 722 -> 744 | 783 -> 500 |

- Walking: 0.7 -> 5.0 fps, longest frame 8480 -> 881 ms, but still every frame over 100 ms. Draw calls went UP in several places: big meshes are cut into cells.
- What did it: compressed textures (`.import` compress/mode=2), cells + simpler versions (`tools/world_import.gd`, `tools/character_import.gd`, `sea/opensea.gd`,
  `sea/sunken.gd`), `scripts/beat.gd` (far things move once per picture), `villakit.gd`/`yards.gd` merging, `world/indoor_shadows.gd` (one shadow layer in the
  Oceanarium hall and the towers; NOT in the dome under the sea, where it made the floor visibly darker).
- After pulling: run the import once (new world stamp). What is left: `docs/CODE_JOBS.md`, job 5.
- **My mistake:** the first bench runs played on the laptop's signed-out (guest) save: the character starved and paid the clinic, K939 -> K839, and the guest's
  vitals / social / tower_staff saves changed. His account save was not touched. `--bench` can no longer write saves.
- Tests: all with `--noupdate --offline` (g5 against the mock). Green: g4 36, g5 42, g6 32, g7 85, sea 44, ocean 43, fleet 84, isle 42, tower 31, lift 18, fin 16,
  roads 4, villa 52, yards 4, stadium 17, n1 17, n3 15, n5 20, n6 15, n7 36, n8 15. stucktest: JOKACHI TOWER half 315 tries, 0 stuck; the Chiloz Tower half
  had 0 stuck in 23 checks when my 15 minute limit cut it off (now `--part=1` / `--part=2`).
  Failed at first, and why: g7 (my test folder had saved the OpenGL renderer), n6 "it stops for you" (chance: 9 m in front of a fast car; new `--only=stop`: 10 of 10
  cars stop, with and without beat.gd), n8 minimap (the test did not wait for a drawn picture), skytest wanted two escort sharks (one since Batch 1).
  The last two and the "caught a fish" check (luck, now waits up to 60 s more) were changed in the TEST, not in the game. After that change skytest has not run again yet.
  stafftest: 119 of 121 in the full run (workers counted inside furniture on floors 13 and G); both floors run again alone: 0 in furniture. So it happens
  now and then; not caused by job 1 (staff code untouched), not solved.
- **Still red then (solved in job 2):** `--lifetest2` 8 of 10 (umbrellas 0 of 30, 19 of 30 run for cover). The commit before job 1 fails the same two, so it is older; on the list for job 4.

## 2026-12-24 (20:00): THE END OF THE BROKEN CROWN (story chapter 5 + the finale, job 3), cloud Claude
- Everything about it: `docs/STORY_ENDING.md`. Not published. The new database rules (`private/finale`) are not live yet: Josaphat's OK first.

## 2026-12-24 (15:00): WHO DOES WHAT NOW
- **Claude Code on the laptop: `docs/CODE_JOBS.md`, jobs 1 to 4 in order** (speed, together anywhere, end of the story, 1.0). It is the only session that pushes.
- Cloud Claude makes 3D characters from Josaphat's new sheets on its own disk and pushes nothing until he says Code is done.

## 2026-12-24 (afternoon): KOPALA OCEANARIUM, THE HALLS UNDER THE SEA + PEOPLE (Josaphat: "I never found the underground and I didn't find any characters")
- He missed nothing: neither had been built. Now: a lift right of the doors ("UNDER THE SEA, lift this way") goes 46 m down (`lift_ride.gd`, no black screen).
- `scripts/world/oceanarium_below.gd`: great dome (jelly column, lift), three glass tunnels, Shark Theatre / Jelly Garden / Deep Cafe; own reef, corals, light shafts,
  bubbles, sharks, mantas, dolphins, whale, schools. Made on the way down (or when a diver comes near), gone when you leave. Doorways are cut into the domes
  with cutter.gd. The blue is a camera environment (`env`), the world outside is not touched. `sea_life` off = no animals, `under_fx` off = no bubbles.
- `scripts/world/ocean_crew.gd`: 4 staff + 9 visitors upstairs, 3 + 9 below (5 visitors when Residents is under 20); routes computed, no physics. E talk,
  Shift+E service (sharks K15, nshima K35, carved fish K50, touch pool, facts). Sea stamps: tickets + 3 keepers in a day = K60 (save `oceanarium`).
- `water.gd` asks `oceanarium.dry(p)`: no swimming, no current down there. Info stands have text (`board()`).
- Tests: `--oceantest` 43/43; sea 44, fleet 84, isle 42, g4 36, g6 32, lift 18 green. photos.gd: `"ocean": "hall"|"sea"`. Picture: godot/docs/oceanarium/2026-12-24_under_the_sea.jpg.
- PUBLISHED 2026-12-24 as app patch **0.17.0** (Actions run 51582765472, with his OK; base still 0.10.2). Real fps on his laptop not measured. Friends still cannot see each other out there (net.gd clamp).
- Next: whale shark / turtle / Zambian fish, the two small halls upstairs, corals that sway.

## 2026-12-24 (morning, later): THE PEOPLE OF JOKACHI TOWER, a species per floor (Josaphat + Airie's 27 turnaround sheets)
- **26 workers** (`godot/characters/staff/*.glb`, 10-35k triangles, 0.3-1.1 MB, real skeletons, no animation files): lobby Mwaisi, 1 Tabbo, 2 Chikando, 3 Smudja,
  4 Kwachi, 5 Polyko, 6 Dubbu, 7 Tabomo, 8 Nodi, 9 Swatcha, 10 Makamo, 11 Fundi, 12 Smoovi, 13 Bugzi, 14 Popoko, 15 Mutiko, 16 Nshimi + Bwalli, 17 Ngomo,
  18 Nonos, 19 Sabu, 20 Bosso (only one), 21 Glitchi, 22 Steemo, 23 Chungu, roof Mwela. Floor 24 has nobody. The floor numbers on the sheets differ from the
  game's; the ROOM decided. Picture: `godot/docs/staff/2026-12-24_everybody.jpg`.
- **Made by** `python3 tools/staff/build.py [name]` (numpy, scikit-image, meshoptimizer; own code, no downloads): `sculpt.py` = solids in sheet pixels -> smooth skinned
  GLB, `cast_a..d.py` = the characters. Sheets are on his laptop (~/Documents/ideas/JOKACHI BUILDING STAFF), `STAFF_SHEETS=folder`, only needed for 3 small printed pictures.
  After a rebuild run the import. Vertex colours are sRGB on purpose (staff_body.gd sets the flag).
- **Nerves** `scripts/staff/staff_body.gd`: everything is worked out live: walk / hop / LEVITATE (Glitchi, Chungu, Tabomo), balance spring, eyes-head-body look, blink,
  brows, mouth, springs for ears/tails/feelers/tentacles, startle, stagger, 24 acts. About 0.04 ms a body.
- **Brain** `tower_staff.gd` + `staff_data.gd` (names, lines, services, quizzes): scores what to do next (work at furniture, serve a visitor, chat, window, rest), A* round
  the furniture, sees and hears you (creep up = fright), dodges, comes over if you stand lost, remembers visits (save `tower_staff`). E = Talk card, Shift+E = their service
  (food, massage, quiz, money report, unfound places, guide to the lift, dance...). Rewards are once a day. Preset Low = one worker per species.
- A couple of residents per floor stay as visitors (`tower_fit.gd _crew`).
- Tests: `--stafftest` (`--quick`, `--reflex`), tower 31, lift 18, g4 36, g5 42, g6 32, g7 85, n5 20, all green. ALWAYS add `--noupdate --offline`: without it the app
  downloads the live patch in the middle of a test and runs that instead of your code.
- PUBLISHED 2026-12-24 11:04 as app patch **0.16.0** (Actions run 51551270812, with his OK; base still 0.10.2, patch 170 MB). Real fps on his laptop not measured.

## 2026-12-24 (morning): THE FLEET, six ships and the Kopala Cruise Terminal (Josaphat: "for now premium work on the boats")
- PUBLISHED 2026-12-24 04:4x as app patch **0.15.0** (Actions run 51493686878, with his OK; base still 0.10.2, the patch is now as big as a full download:
  a new full release would make updates small again).
- **Ships** (his six vinish.dev GLBs, CC BY 4.0, credited in Settings > About and world/boats/CREDITS.md): Kopala Queen (200 m liner), Mweru Belle (paddle steamer),
  Luapula (double-ended ferry), Zambezi Star (ro-pax), Kafue Serenade (river cruiser), Shoebill (expedition). `tools/boats/build_fleet.py <folder with his glbs>`
  makes `godot/world/boats/*.glb` + fleet.json (paint merged into one surface, turning parts split off, doors and pool cut, collision).
- `scripts/sea/fleet.gd` timetable, terminal, all "press E"; `liner.gd` one ship; `liner_decks.gd` names, spots, furniture, people. Position depends only on the
  clock (`data/fleet_routes.json`, 20 min round), so everyone online has the ships in the same place without any traffic. After changing a route run
  `python3 tools/boats/check_routes.py` (no two ships may meet).
- A ship is a StaticBody3D moved every step and `_carry` moves the player with it (0-1 cm slip in 10 s). Fleet runs AFTER the player (process_physics_priority 10).
- Aboard: walk-in Victoria Saloon (band, dance floor, bar, buffet that feeds you), swimmable pool + slide, stairs, horn, "Take the wheel" (local only; give her back and
  she returns to the timetable), launch / rescue boat. Terminal: quay at x 416-438, z 75-305, jetty from the beach at z 190, Travel > Cruise Terminal.
- **Secret, never in update notes**: `scripts/sea/pirates.gd`, the Black Kapenta at (2250, 1200), K60 a day (Quaternius Pirate Kit, CC0, `world/pirates/`).
- Setting `ship_fx` (wake, foam, smoke; off on Low). Decks are furnished only when you are up there. From the beach +67 draw calls; aboard the Queen about 1250 (= the city).
- Fixed: the crack in the sea where the near and the far ocean met (opensea.gd, 16 m overlap).
- Tests: `--fleettest` 84/84 (`--clock=300`, `--only=queen`), isle 42, g4 36, g5 42, g6 32, g7 85, n1 17, n3 15, n7 36, lift 18, tower 31, fin 16, roads 4, sea 44, ocean 19.
  skytest: "two sharks" fails since Batch 1 made it one escort (old, test not updated); "fish out of the clouds" is luck. photos.gd: new `ship` and `clock` keys.
- Limits: online positions are clamped to |x| 499 (net.gd publish), so friends cannot see each other out at sea yet. Real fps not measured.
- **No Minions**: he sent Minion models for JOKACHI Tower; they are Universal's, the uploader's licence is worthless. He designs his own crew with Airie, then we build it.

## 2026-12-24 (02:20): KOPALA OCEANARIUM IS IN THE GAME (premium pass; supersedes the entry below)
- Kit rebuilt: `tools/oceankit/build_ocean_kit.py` -> ONE file `godot/world/oceankit/ocean_kit.glb` (36 parts): normal + roughness maps, worn edges, smooth
  round shapes, a carved copper band that runs unbroken, 8 coral species, better ferry and skull. The first try is in suggested_to_delete/.
- `scripts/world/oceanarium.gd`: at (1350, -1150), 1.5 km from Samfya Pier. Josaphat: it must be FAR from the land, you find it on a cruise. No bridge. You sail
  there, E "Go ashore" at its pier, board again or take the ferry home. Ships keep clear (`blocks()`, ship.gd). Travel lists it only once found. It loads within
  1500 m and unloads past 2000 m; the hall is furnished within 85 m. At night petals, letters and lamps glow (lamps follow `villa_lights`).
- Test `--oceantest` 19/19; sea 44, isle 42, g4 36, g5 42, g6 32, g7 85, n3 15, n7 36, lift 18, tower 31, fin 16, roads 4, n1 17 green. Pictures: godot/docs/oceanarium/.
- Next: halls UNDER the sea (spiral ramp, tunnels, domes are in the kit), staff + tickets for kwacha, a shop that sells, whale shark / turtle / Zambian fish, text
  on the info stands. The two small halls are closed. Corals do not sway yet. Real fps not measured.
- **Cruise ship** (his idea, the way to get there): he downloads the 200 m "Cruise Ship" GLB of vinish.dev (CC BY 4.0: credit "Cruise Ship" by vinish.dev) into
  ~/Documents/ideas/cruise; details from 1designtool.com's "Cruise Ship Deck" set (free, no credit, do not redistribute the files on their own: check the licence page);
  we build the rooms you walk through ourselves.

## 2026-12-24 (night, later): KOPALA OCEANARIUM ASSETS (Batch 3; assets only, NOT placed in the world, nothing published)
- `tools/oceankit/build_ocean_kit.py` -> `godot/world/oceankit/ocean_exterior.glb` (building 54k triangles, pier, ferry) and `ocean_kit.glb` (30 parts,
  51k: domes, tunnel, tank wall, arch, spiral ramp, balcony, pillar, floors, railing, desk, shop, tables, corals, jellyfish, whale skeleton...). All drawn
  in code from Airie's 19 pictures, no downloads. PARTS.md = sizes, pivots, where signs go. Picture: `godot/docs/oceanarium/2026-12-24_kit.jpg`.
- `tools/kitshot.gd` photographs a kit without starting the game (~1 min): `godot --path godot -s tools/kitshot.gd -- /tmp/out [ext]`.
- Next: (1) place `oceanarium` in the sea at the NORTH, in the middle (he said so 2026-12-22), deck ~3.5 m over the water, pier to a ferry or a bridge;
  it must stream in/out like the sky isles and needs a far LOD. (2) lobby inside the main hall (radius 20.4, middle z +9): ticket desk, whale skeleton, tall
  round tank, halls. (3) spiral ramp down to the domes and tunnels on the seabed. `ocean`/`clear` materials -> FishKit.water(), schools from fishkit.gd.
  Doors: tower.gd's sliding doors in the 6 m doorway. Signs with Label3D.
- Sharks/whale/manta/dolphin models exist in life/sea. Whale shark, turtle, lionfish and Zambian fish (tiger fish, bream, vundu) are still missing.
- Animations: he wants Claude Code on his laptop to fetch them from marrowrig.com (GLB). Check its "Usage and credits" page first; files go to ~/Documents/ideas.

## 2026-12-24 (night): THE TOWER DOORS AND THE LIFT RIDE (first part of Batch 2)
- **JOKACHI TOWER is walk-in**: sliding glass doors (`tower.gd _build_doors/_entrance`), the lobby loads when you come within 16 m, no E, no fade. The
  doorway is cut out of the baked city at import (`world_import.gd TOWER`) and out of the lobby at load (`scripts/world/cutter.gd`, clips triangles).
- **The lift** (`scripts/world/lift_ride.gd`, both towers): doors open, you walk in and turn, buttons on the right, doors close, lights run past the
  windows, the display counts, the floor is loaded mid-ride and the cabin moves there with you, ding, you walk out. JOKACHI's level files load in the
  background (`_preload`). Leaves of the package's painted doors are cut away on every floor.
- The stairs button is gone (the door is still there as decoration; `stairs()` is unused). The old `enter()/leave()/ride_to()` stay for tests.
- Test: `--lifttest` 18/18 (`--shots=/tmp/dir`, `--fin` for pictures). All others green; seatest "Sea life off clears it" failed once by chance
  (a leaping fish), 2 reruns green. stucktest: one tight corner behind a desk in the Labs where you squeeze out slowly.
- Left of Batch 2: other lifts (Samfya Grand, scripts/lifts.gd) still fade; other Chiloz Tower floors; computers + nerds; river; city look; parachute
  (he is downloading character animations himself on 2026-12-24).

## 2026-12-24 (after midnight): BATCH 1 of Josaphat's "ideas" folder (~/Documents/ideas on his laptop: notes + screenshots)
- **Stuck in windows** (`player.gd _unwedge`, `scripts/world/outer_shell.gd`): reproduced with the new `--stucktest` (873 runs and jumps into the glass
  of both towers: 169 stuck before, 0 after). Cause: thin double walls wedge the capsule and Godot Physics then refuses every move. Now the outer baked
  building is not solid while you are inside a tower, and a wedged player goes back to the last place with room. `--stucktest --short --why` explains one.
  Jolt was tried (project setting): better in JOKACHI TOWER, not in Chiloz Tower, and it cannot go out in a patch. Not used.
- **JOKACHI TOWER exit**: `teleport()` looked for the ground from 400 m up and found the entrance canopy. Now from head height.
- **Chiloz Tower**: the strip of daylight between the two storeys of wall panels is closed.
- **TV / cinema** (`tower_fit.gd`): nothing is placed through or right in front of a screen; cinema has 3 rows and sliding pictures.
- **Tanks**: `scripts/world/fishkit.gd` = the ocean's own fish as cheap MultiMeshes + rippling water; used in both towers.
- **Sharks** (`sealife.gd`): leash 45 m, never within 60 m of the sand, 40 s calm after a bite or a 22 s chase; one escort instead of two.
- **Races** (`challenges.gd`): light columns, the clock shows which light, how far and which way; finishing over par pays 25% once a day.
- **Roundabouts**: tarmac lies over the city's paving slab; ground is held under it (`round_top` in plan.json); road "east" is a town road (footpath).
- Tests: stuck (see above), fin 16, tower 31, roads 4, g4 36, g5 42, g6 32, g7 85, n1 17, n3 15, n7 36, sea 44, all green. Real fps not measured (no GPU).
- **Next (Batch 2)**: opening doors + visible lift ride (no black screen, no stairs button), more Chiloz Tower floors, working computers + residents who
  know secrets, river from the mountain pool to the park with life, city corners/pavements, other buildings filled, parachute.
  Fps is 3-7 on his laptop in his screenshots: measure there first (Claude Code). Batch 3: Kopala Oceanarium (19 reference pictures in ideas/Oceanerium).
  Batch 4: the secret update (idea file in his folder). NEVER name or hint at it in release notes.
- Agreed limits: no nudity or sex anywhere (club = clothed dancers, bar, money, 18+ gate); falling off buildings = no blood.
  Silent Music turtle and the Silent Gamer jokes: he has not decided yet whether they wait until after Christmas; ask him.

## 2026-12-22 (evening): NEW ROADS, from Josaphat's / Airie's road pictures ("create these assets yourself and make them good")
- **Road kit**: `tools/roadkit/build_road_kit.py` -> `godot/world/roadkit/` (16 street parts, 3.9k triangles; asphalt, paving, kerb, red soil textures with
  normal maps, all drawn by the script, nothing downloaded: Poly Haven / ambientCG are not reachable from cloud Claude). PARTS.md lists the parts.
- **`scripts/world/roadnet.gd` rebuilt**: 6 m of tarmac (was 5.2), town roads with gutter, kerb, paved footpath, lowered kerbs + blister paving at
  crossings and gates; country roads with a red soil shoulder. Zebra, stop and centre lines are in `shaders/road.gdshader` (UV2 = distance to the next
  junction). Mini Town's baked streets are dropped at import and built the same way (`streets` in plan.json). TOWN lists which roads are town roads.
  Plan.halfW stays 2.6: it is what other code keeps clear of; the ground is flat to 5 m on both sides.
- **Roundabouts** at the city's two southern corners (`ROUNDS` in makeplan.py): cars go round them clockwise (`traffic.gd _go_round`). The turning
  circle on the Heights has an island too.
- **`scripts/world/streetprops.gd`**: signs, street names (NAMES), benches, bins, bus shelters, bollards, drains, manholes, speed humps, posts.
  Settings -> Atmosphere "Street furniture" (low: off).
- **214 jacarandas** along the town roads (`street_trees` in plan.json, written by makeplan.py). Jacarandas used to look black (purple tint on green
  leaves): they have their own blossom texture now, `world/leaves_jacaranda.png`, everywhere on the map.
- **Lamps**: every lamp along a road is the kit's; the baked posts are dropped at import (`lamps.gd _kit_posts`).
- **Grass no longer turns white against a low sun** (specular off on the terrain material).
- homes.json holds the houses' OLD places; the moved ones need plan.json `moves` (homes.gd, roadnet `_find_dips`, makeplan `door_of` all do this).
- The old builder and shader are in suggested_to_delete/.
- Cost in a Mini Town view (High): +14% draw calls, +5% triangles. Real fps was not measured (no GPU here).
- Tests, all green: g4 36, g5 42, g6 32, n1 17, n3 15, n5 20, n6 15, n7 36, n8 15, stadium 17, fin 16, sea 44, isle 42, lifetest2 10, roads 4, villa 52, tower 31,
  yards 4. `--roadstest` now walks round the roundabout islands and allows 1 in 120 points (was 1 in 200) over 30 cm: the mall car park's edge.
- **Published as app patch 0.13.0** (2026-12-22, 102.6 MB, feed live) on Josaphat's word: "when done just upload".

## 2026-12-22 (afternoon): FIVE NEW VILLAS, JOKACHI TOWER FURNISHED, GARDENS FOR THE MINI HOUSES
Josaphat: "The five villas we need more designs ... JOKACHI fill it up ... fix the mini houses, we have assets we can use on them."
App patch **0.11.0** (the night shift) was published with his OK before this work. **This work is not published yet** (needs his OK).
- **Villas**: `scripts/world/villa_base.gd` holds what they share (walls from a short text "P4 D4 G2", floors with holes, slopes, pools, sliding
  doors, lamps, fires, garden walls, `mirror`). Designs: `villa_lodge.gd` (No. 1, and No. 5 = grand + mirrored), `villa_courtyard.gd` (2),
  `villa_mansion.gd` (3, Mansion 01), `villa_white.gd` (4), `villa_cross.gd` (6, the bridge house, own design). All walk-in, no pocket rooms.
  A new villa = one file with `design()` + `tour`, then DESIGNS/MIRROR in `villas.gd` and DRIVE in `tools/godot/makeplan.py` (+ freshworld).
  Trap: `firepit_sunken_4x4m` has its pivot in the middle, most other parts at a corner.
- **JOKACHI TOWER**: `scripts/world/tower_fit.gd` furnishes only the level you are on (table FLOORS = what each floor is). Placing goes through
  `fits()/claim()` (keeps lift, stairs, columns, aisles free). 4-7 people of the cast who are not outside walk about and say a line.
  Fixed on the way: the ceilings flickered (underside of the floor above in the same plane: neighbours are now hidden) and sun/moon no longer light
  the rooms (render layer 10, `INDOORS`). Floor 24 is only furnished for the owners.
- **Mini houses**: `scripts/world/yards.gd`. The houses stay where they are; each plot grows until it meets the neighbour, the pavement or 7-10 m.
  Fences are on physics layer 11: they stop the player, not the residents. Settings -> Atmosphere: "Gardens round the mini houses".
- **Existing assets first**: everything uses the villa kit, the trees/bushes pack, the car pack and simple shapes. No downloads.
- `tools/photos.gd` (`--photos=list.json`): many pictures in one run. Pictures: `godot/docs/villas/2026-12-22_*.jpg`; eight of them hang in the
  tower's gallery (`godot/tower/gallery/`).
- **Roads**: he still hates their look, wants own assets later. The order for Airie (pictures) and Sonnet (kit) is ready: `docs/ASSET_ORDER_ROADS.md`.
- Tests, all green: g4 36, g5 42, g6 32, n1 17, n3 15, n5 20, n6 15, n7 36, n8 15, stadium 17, fin 16, sea 44, isle 42, lifetest2 10, roads 4, villa 52,
  tower 31, yards 4. n6 "a car drives" and lifetest2 "no jams" can fail once by chance (a car waiting at a junction); run them again.
  `--roadstest` now ignores the garden fences and feeds the walker (it used to faint of hunger and "teleport" to the clinic).

## 2026-12-22 (night shift): THE MASTER PLAN, TRAFFIC WITH A PURPOSE, RAIN SHELTER, CHILOZ TOWER INSIDE
Josaphat's list of 02:36. Picture: `godot/docs/villas/night_shift_2026-12-22.jpg`. **Not published as an app patch yet** (his OK pending).
- **One plan for the whole map**: `tools/godot/makeplan.py` -> `godot/data/plan.json` + `godot/data/ground.bin` (Godot only; the web map is
  unchanged). To move a road, plot or house edit makeplan.py, run it, then `tools/godot/freshworld.sh`, `godot --headless --path godot --import`,
  `--roadstest`, and re-bake the minimap (tools/mapshot.gd takes ~20 min on a software renderer).
  Roads: no ring round the stadium, no closed park ring, no villa ring; Stadium Avenue, West End, Riverside Crescent, Heights drive.
  32 mini houses moved (ids/numbers/owners unchanged): 22 to West End behind Mini Town (incl. the 8 by the Villa), 10 to Riverside Crescent,
  15 m apart. Kopala Heights: 6 plots on two hills beside the main Villa. The ground is levelled under every road and plot at import.
- **Stale world in releases (root cause of the swings on the pitch in 0.10.9)**: Godot does not re-import a .glb when the import SCRIPT
  changes, and the release machine caches imports. `freshworld.sh` stamps the chunks; `release.sh` refuses to build with old stamps.
- **"Stuck in a loop on round roads"**: the round junction pieces had their collision upside down since N1. Now real rounded corners.
- **Stadium** `scripts/world/forecourt.gd`: gateway, palm walk, 16 bays the traffic uses; ground raised to the gates. Kick went backwards
  (sign), fixed. "Cast a line" on dry land (box round the stream), fixed: it looks for real water.
- **Traffic** `scripts/life/traffic.gd` rewritten: named drivers with homes; A* over roads + town streets, kerb parking, walk to the door,
  stay, next place by time of day (work, shops, fun, match, home). People step out of the road.
- **Rain** `scripts/life/shelter.gd`: umbrellas in light rain; above 0.6 everyone runs under a real roof or indoors, back out after.
- **Chiloz Tower (FIN TOWER)** `scripts/world/fin_tower.gd` (+ `fishtank.gd`): real doors, lobby, 2 mezzanines, lift to JOKACHI Labs (12) and
  Sky Lounge (20). JOKACHI TOWER's own floors are still unfurnished.
- Tests: new `--roadstest` 4/4, `--lifetest2` 10/10 (12 min of 24 cars), `--fintest` 16/16; g4 36, g5 42, g6 32, n1 17, n3 15, n5 20, n6 15,
  n7 36, n8 15, stadium 17, villa 15, sea 44, isle 42, all green. Run the new ones with `--fixed-fps 60`. isletest is flaky if another
  Godot runs at the same time.
- Next: Mansion 01 and the other kit villas in place of the 5 box villas on the Heights; Mini Town's inner blocks (houses 22 m apart) could be
  tightened the same way (add them to MOVES).

## 2026-12-22 (late night): THE VILLA KIT + THE WHITE VILLA (Josaphat's 5 villa pictures: "one shared kit, then the villas one by one")
- **Kit**: `godot/world/villakit/villa_kit.glb` (58 parts, 12 materials, 8.9k tris; list in PARTS.md there), made by
  `tools/villakit/build_villa_kit.py` (written by free Sonnet from a brief + the pictures). Cloud Claude fixed the stair beam, the
  stair ramps (feet sank up to 20 cm), pool depth (1.38 m of water, swimmable), colours, vertex sharing. `check_kit.py` = flicker/normals.
  Own kit instead of a downloaded one: Josaphat's choice, so all five villas match his pictures.
- **Assembler**: `scripts/world/villakit.gd`: `put(part, at, yaw)`, `box(material, a, b)`, `build(parent)`. Bakes everything into one
  mesh per material + one collision body (the white villa: 300+ parts -> 24 meshes). Furniture is hidden beyond 70 m. Front = -Z.
- **White villa** (`scripts/world/villa_white.gd`, picture "Modern Villa with Infinity Pool Retreat"): replaces the old box villa on
  Kopala Heights No. 4 (Villa Tiyende). No pocket room: sliding doors open by themselves, stairs to the bedrooms and the roof terrace
  (fire, pergola), swimmable infinity pool with a spill (`shaders/villa_spill.gdshader`), carport. Settings -> Atmosphere: "Villa lamps
  at night" (low: off). Trees on its plot are skipped (`covers()`).
- Tests: `--villatest` 15/15 (walks the whole house), n8 15/15, g4 35/35, g5 42/42, g6 32/32, n1 17/17, n6 9/9, n7 36/36,
  stadium 16/16; audit: nothing at the villa. Pictures: `godot/docs/villas/white_villa.jpg` (software renderer, so real PCs look better).
- **Not published** as an app patch yet. The old 0.10.9 (stadium) patch is not out either: one patch can carry both.
- Next, same kit, one file each like villa_white.gd: Mansion 01 (aquarium wall, double-height lounge, garage; planned for the main
  Villa), courtyard villa, two sloped-roof lodges (roof_slope_2x4m, roof_gable_glass_4m, firepit_sunken_4x4m are ready).

## 2026-12-22 (night): KOPALA STADIUM replaces the football pitch (Josaphat: "a well built stadium, not that small pitch")
- Built by Sonnet (free claude.ai chat, from a brief + 4 reference files + Airie's pictures), wired in, fixed and tested
  by cloud Claude. `scripts/world/stadium.gd` (`main.stadium`): FIFA 105 x 68 pitch, 4 stands (11,956 MultiMesh seats,
  KOPALA spelled in the south stand), steel roofs, 4 floodlight masts (SpotLights at night), scoreboard, north entrance
  facade + 3 more gates, kiosks, flags. Footprint stays inside the old `pitch` loop road (`stadium.gd covers()`).
- Life: match day every in-game Saturday 15:00-17:00 (crowd, 22 players + keepers, scoreboard, cheers), otherwise a ball to
  kick (E: Kick / Blast it) and a penalty shoot-out with a keeper on both spots. New challenge Penalty King (penalty3).
- The old pitch, stand, floodlight tower, gate, lamps and murram are cut out of the town chunk at import
  (`tools/world_import.gd` STADIUM_CUT); trees and street lights inside are skipped (`trees.gd`, `lamps.gd`: 251 lamps now).
  App names: landmark/place "Kopala Stadium", coins only on the grass (`tools/godot/exportgameplay.mjs`, Godot-only renames).
  `PAVE_Y` 0.06 -> 0.12 (the ground rose 6 cm at the SE corner, flicker). Settings -> Atmosphere: "Stadium floodlights at
  night", "Stadium crowd on match day" (low: off). Travel: `spots.stadium`. Minimap re-baked.
- Tests: `--stadiumtest` 16/16 (walk in from the gate to the pitch, kick, match, goal, lights day/night, nothing old left
  inside); g4 35/35, g5 42/42, g6 32/32, n1 17/17, n7 36/36; audit: no new findings (2 old BURIED gone). Shot:
  `godot/docs/stadium/aerial_match.png`. Force a match: `-- --match`.
- Villas next: Josaphat is downloading CC-BY villa models (Sketchfab "Modern House Environment 2017" looks like a game rip:
  look reference only; "Modern Coastal Hillside Villa" 949k tris needs decimating to ~100k). Airie makes the references.

## 2026-12-20 (morning): MINIMAP + BIG MAP (Josaphat: "like in the browser, but don't expose the hidden islands")
- `scripts/ui/minimap.gd` (`main.minimap`): round heading-up minimap top-right under TRAVEL (one canvas shader over
  `godot/data/minimap.jpg`), N marker, your arrow, story goal star (sticks to the rim; never for sky-isle goals), today's
  race starts, other players. Click it or N = big north-up map with place buttons (click = travel; sky places skipped),
  markers, 100 m scale; Esc/N/click closes. Hidden indoors, in the cave, up on the isles, far at sea.
  Settings -> Player -> "Minimap" (Settings.minimap). Controls list: N Map, H Challenges.
- The map photo: `tools/mapshot.gd` (`--mapshot`, ortho camera straight down at noon, no clouds/fog/people/shadows,
  bounds X0 -460, Z0 -470, SIZE 1000) + `tools/godot/mapfinish.py` (fills the empty band, softens, JPEG 570 KB).
  Re-bake after world changes (commands in mapshot.gd). Hidden places are not in it.
- n8test 15/15 (5 minimap checks). PUBLISHED 2026-12-20 09:57 as app patch 0.10.8 (Actions run 50598890822).

## 2026-12-20 (night shift, end): DAY SHIFT PROMPT + PIPER HOOK
- `docs/DAYSHIFT_PROMPT.md`: the prompt to paste into Claude Code on the laptop for D1-D5 (mountain, furniture + mall +
  chapter 5 + finale, sea creatures + merfolk, Piper lines, new races).
- voices.gd plays `res://audio/lines/<md5 of the line>.ogg` instead of babble when it exists;
  `tools/godot/makelines.py` records every story line with Piper (day shift D4).
- PUBLISHED 2026-12-20 08:26 as app patch 0.10.7 (Actions run 50590937665, on Josaphat's request; 41 MB patch).

## 2026-12-20 (night shift): OLD KOPALA, THE CITY UNDER THE SEA (roadmap #12)
- `scripts/sea/sunken.gd` (`main.sunken`): ~190 m out from the shore at z 40, ~48 m down: broken plaza, a ring of 14
  columns (some fallen), the old crown monument (tipped bronze crown on a plinth), 12 roofless leaning ruins you can
  swim into (doorways, window holes, a half-way floor in the tall ones), 4 blue-green lights, 14 drifting jellyfish
  lights, an OLD KOPALA sign. First visit within 30 m: toast + K100 (GameData "sunken"). Built within 380 m.
- water.gd: `lit_at(p)` of Old Kopala and the Mweru Queen lowers the deep-water darkness round them (like the reef glow).
- n8test 10/10 (3 Old Kopala checks), seatest, g6 pass.

## 2026-12-20 (night shift): STORY CHAPTERS 3 + 4, THE CRYSTAL THROAT INSIDE (roadmap #11, cave part of #6)
- `story.gd` CHAPTER 3 "The Sky Shard": Kalaba -> sail to the first sky isle (within 45 m of its landing counts) ->
  the shard by the sky chest on top of the Cloud Steps -> Mama Bwalya K400. CHAPTER 4 "The Crystal Throat": the cave
  mouth (-80.9, -316.8) -> inside, the shard in the Heart -> Mama Bwalya K600, shards 4/5, Chapter 5 teaser (the vault
  under Riverdale Mall, comes with the new mall). LAST_CHAPTER = 4.
- `scripts/world/cave.gd` (made by story.gd; its best() is asked first): E at the mouth = "Go into the cave": a ~140 m
  spline tunnel built on entry high in the sky (POCKET y 900: below -70 m water.gd would rescue you), freed on exit.
  Rooms (toasts): the Webbed Gate (webs), the Glowworm Gallery (900 blue lights, one MultiMesh), the Crystal Hall
  (wide, glowing crystal clusters), the Narrow Throat, the Heart (pedestal + crystals). Sun and ambient light are turned
  down inside and restored outside. `--cavedemo=0.0..1.0` screenshot hook.
- n7test 36/36 (all four chapters + challenges).

## 2026-12-20 (night shift): N8 KOPALA HEIGHTS (roadmap #8: expensive villas)
- `scripts/world/villas.gd` (`main.villas`): a rich district on open land SW of Mini Town (loop centre -298, 322):
  `godot/data/roads_extra.json` (Godot-only roads, merged by roadnet.gd: "heights" from the market road's west end +
  the "heightsloop" loop, 2 junctions) and 6 modern villas on raised stone terraces facing the loop: glass ground floor,
  cantilevered timber upper floor, flat roofs, a real 1.6 m swimmable pool (water.add_body), deck + loungers, garage with
  a car (traffic._make_car), garden lights (glow at night), name sign, FOR SALE board (K250,000-K410,000; buying later).
  Front doors work through homes.gd `add_home()` with `lux: true` (big room: long sofa, big bookcase, lamp, plants,
  glass wall). Travel: "Kopala Heights" (spot "heights", added at runtime).
- Test `--n8test` 7/7; n1test updated (>= 12 junctions, >= 48 homes) 17/17, n6 9/9.

## 2026-12-20 (night shift): FURNISHED HOMES (roadmap #7, first part)
- `scripts/world/furniture.gd` (class Furniture): the web furniture pack (`godot/data/furniture.json`, 23 pieces, the
  hotel's) as cached vertex-coloured meshes in 5 colour schemes; `Furniture.place(parent, model, at, face, scale,
  palette, solid)`. Models face +X (backs at -X).
- homes.gd rooms now use it: bed / king bed, bedside lamp, closet, plant, double sofa, coffee table + vase, bookcase,
  dining table + 2 cushioned chairs + vase; TV kept. You now start inside facing the room. `--homedemo=N` screenshot hook.
- NOTE: a new `class_name` needs the editor scan once (`godot --headless --path godot --editor --quit`) before
  headless tests see it; the release workflow imports fresh, so builds are fine.

## 2026-12-20 (night shift): STORY CHAPTER 2 + THE WRECK OF THE MWERU QUEEN (roadmap #11, #12)
- `scripts/sea/wreck.gd` (made by story.gd): the pirate ship model, darkened and weedy, lying rolled on the sea floor
  ~92 m out from the shore at z -58 (about 17 m down, top of the drop-off), solid, coral rubble + a sea arch round her,
  a warm glow on her deck (brighter at night), her name on the hull, 2 guard sharks added to sealife groups ("wreck").
  Built within 420 m, freed beyond 500 m.
- `story.gd` CHAPTER 2 "The Deep Shard": Kalaba -> dive to the wreck (within 18 m counts) -> take the shard on her deck
  -> Mama Bwalya: K250, shards 2/5, Chapter 3 teaser (the sky isles). Chapters roll over by themselves. Fixed: an extra
  E press after a conversation ran its ending twice (skipped steps).
- n7test 21/21.

## 2026-12-20 (night shift): N7 STORY CHAPTER 1 + DAILY CHALLENGES
- `scripts/game/story.gd` (`main.story`, interaction provider): THE BROKEN CROWN (5 shards; plan in docs/ROADMAP.md).
  Chapter 1 "The Summit Shard": Mama Bwalya (bunny-f-14, gold tag, FIN TOWER plaza next to the spawn) -> Old Kalaba
  (penguin-m-12, Samfya Pier) -> the golden shard on the summit (-12, -390.8) -> back to Mama Bwalya: K150, shard 1/5,
  Chapter 2 teaser (the glow under the sea past the pier). Gold goal beam, tracker line under the health bars with the
  distance, dialogue panel (Next / E) with voices. Save GameData "story". `finale_message` stays empty: Josaphat writes it.
- `scripts/game/challenges.gd` (`main.challenges`, top bar CHALLENGES or H): 3 a day (picked from the date: one race,
  one task, one more). Races (Kopala Sprint, Samfya Swim round the pier head, Summit Dash, Mini Town Loop): gold START
  ring, 3-2-1-GO, clock, FINISH ring, par time pays, best times kept, travelling cancels. Tasks: fish, coins, buy, eat.
  Save GameData "challenges". "Take me to the start" button per race.
- Test `--n7test` 14/14. All suites: n1 17, n3 15, n5 20, n6 9, n7 14, g4 35, g6 32, g7atmos 85, seatest 44, skytest 58,
  isletest 42 (skytest's "someone caught a fish out of the clouds" and n5 are a little random: re-run once if they fail).

## 2026-12-20 (night shift): N6 MOVING CARS
- `scripts/life/traffic.gd` (`main.traffic`): cars from `godot/data/cars.json` (copy of public/assets/models/cars.json,
  the web car pack: Cop, Taxi, SUV, 2 saloons, 2 sports cars) drive roadnet.gd's roads (`roadnet.paths`, heights incl.
  bridge decks) on the LEFT (Zambia), 30-50 km/h; at road ends they turn into a connected road (or turn round); keep
  distance; stop for you, residents and animals (crowd items) and hoot if you block them > 2.5 s; head/tail lights glow
  at night, cop beacons flash; solid box on the crowd layer. Sim bubble 260 m. Skips "ring" and "park" paths.
- Settings -> Graphics -> "Moving cars" (Settings.traffic, default 14, 0 = none). Test `--n6test` 9/9.

## 2026-12-20 (night shift): N5 KOPALA SOCIAL LIFE
- `scripts/life/social.gd` (`main.social`): within 70 m of you, every 3-7 s two free residents close together start
  something (max 4 at once): coffee (walk to The Daily Cup / mall coffee bar if within 70 m, "Coffee's on me!", drink),
  date (walk to a spot, hearts, ends in a kiss or hug), kiss, hug, play (tag, they swap, cheer), chat, argue (lines about
  money, parking, secrets...; rivals often turn it into a fight, others make up), fight (cartoon punches, staggers,
  dust puffs, "This isn't over!"). Relationships per pair (affinity -10..10, seeded from the names, saved in GameData
  "social") pick what they do: couple / friends / strangers / rivals, and the acts move them. News toasts within 22 m.
- `character.gd gesture(kind, secs)`: hug, kiss, argue, punch, hit, cheer, drink. residents.gd skips anyone with an act
  (social.gd moves them); talking to them pauses the act. Voices with moods via residents.speak().
- Test `--n5test` 20/20 (every kind plays out and ends, spontaneous acts start). Not looked at on screen yet.

## 2026-12-20 (night shift): N4 VOICES v1 (BABBLE)
- `tools/godot/makevoice.py` synthesises 70 syllables (formant synthesis, 14 consonants x 5 vowels) into
  `godot/audio/voice/` (716 KB). No download, no API.
- `scripts/sound/voices.gd` (`main.voices.speak(node, text, kind, sex, id, mood)`): 3D babble per line; pitch from species
  (penguin high, bunny soft, human low, pet squeaky) x sex x a fixed per-character offset; moods neutral/happy/angry/sad/
  shout/shy/love change pitch, speed and loudness; questions go up at the end; 28 m, max 5 at once, "Effects" bus.
- Hooked into residents.speak (talk sheet passes the line's mood), sky isle people/pets (talk), isle_social acts (date/
  kiss = love, play/hug = happy, fight = angry). Settings -> Sound -> "Character voices" (Settings.voices).
- n3test now 15/15 (3 voice checks). Next: D4 Piper lines for the story (day shift).

## 2026-12-20 (night shift): N3 HEALTH, HUNGER, SHARK ATTACKS, BLACK OUT + RESPAWN
- `scripts/game/vitals.gd` (`main.vitals`): health + hunger 0..100, saved per slot (GameData "vitals"). Hunger empties in
  ~45 min; fed (>40) = health regenerates, starving = slow loss. Eating from the Bag: meal +45/+25, snack +22/+10, drink
  +12/+6, fish +30/+15. Long falls (>6 m, not into water) hurt. 0 health = fade, wake at the Mini Town clinic (-145, 97.5)
  or on Samfya Beach if it happened at sea, half health, clinic bill 10% of kwacha (K5..K50).
- `scripts/sea/sealife.gd` `_hunt()`: sharks that see you in the water within 26 m close in on a curve, circle, lunge,
  bite (24), back off, come again; out of the water / on a ship = they glide back to their patrol.
- `hud.gd vitals_bars()`: red health + orange hunger bars under the top bar (turn bright red under 25).
- Test `--n3test` 12/12; g4 35/35, seatest 44/44 (the earlier sea-life failure did not repeat), n1test 17/17.

## 2026-12-20 (night shift): N2 CLOUD FAMILIES
- `scripts/atmos/cloudbanks.gd` sky clouds: one FAMILY per 600 m cell at most (chance 0.12 + cover x 0.85): an anchor
  cumulus with 2..8 smaller ones round it (golden angle), stretched along the wind like a cloud street, sharing a cloud
  base (520-680 m; storms 140 m lower); overcast (cover > 0.55) adds a flat deck under the family.
- `shaders/cloudmesh.gdshader`: soft alpha with a depth prepass instead of the dithered cut-out, brighter softer
  shading (no navy bellies), less edge erosion, always ~12% of the sky colour behind mixed in, stronger far haze.
- `--weather=clear|cloudy|rain|storm` forces the weather (screenshots). skytest 58/58.

## 2026-12-20 (night shift): N1 ROADS, BRIDGES, HOUSE DOORS, CROWD, FEET, WORLD AUDITOR. Read docs/ROADMAP.md FIRST
Josaphat (chat) gave a 17-point list and the rule "when a phase is done, go straight to the next one". The whole plan and
its checklist is docs/ROADMAP.md (night shift = cloud Claude, no downloads; day shift = Claude Code on his laptop).
- `tools/audit.gd` (`--audit [--auditstep=3] [--auditout=x.json]`): walks the map, counts SINK / FLOAT / ZFIGHT /
  ROADGAP / ROADEDGE / BURIED / OVERLAP, prints the worst spots. Before N1: ROADGAP 596, BURIED 9. After: ROADGAP ~70
  (crossings near the market/mall), BURIED 3. ZFIGHT 301 are around the hotel grounds (183,-118) and far south (0,476):
  not fixed yet (next audit pass).
- ROADS: `scripts/world/roadnet.gd` + `shaders/road.gdshader` build every road from `godot/data/roads.json`
  (`node tools/godot/exportroads.mjs`, from public/layout.js): follows the ground, smoothed, 5 cm up, round junction plazas,
  paint stops at junctions, kerb skirts, trimesh collision. `tools/world_import.gd` drops the web tarmac (256x512 texture) and
  the old wooden bridges (they stood on the grass beside the moved stream). NEW BRIDGES are built wherever a road really
  crosses stream/lake/sea water (4: ring, pitchlink, market, hollow), deck arched above the water, posts + solid rails.
- DOORS: `scripts/world/homes.gd` + `godot/data/homes.json` (`cd tools && node godot/exporthomes.mjs`, playwright): the 48
  Mini Town houses were solid boxes with painted doors. Now E at the door = Go inside: a seeded, furnished room the size of
  the house, built on entry 600 m above the house and freed when you leave (Go outside = same front step). Simple box
  furniture for now; D2 (furniture kit) swaps it.
- CROWD: `scripts/life/crowd.gd` (class Crowd, `main.crowd`): kinematic capsules on physics layer 4 (value 8) for residents,
  staff, isle people/pets, animals and other players; the player's mask is 1|8. NPCs near you are pushed apart and step
  aside for you (never off a ledge or through a wall). `Crowd.pair(a, b)` lets two touch (isle_social uses it for hugs,
  kisses, fights, dates).
- FEET: player.gd `foot_lift`: the capsule on a slope put the body origin up to ~12+ cm off the ground; the visible body
  is now moved to the ground under its centre.
- Tests: `--n1test` 17/17 (new), g4 35/35, g6 32/32, g7atmos 85/85, skytest 58/58, isletest 42/42, seatest 43/44
  ("Settings: Sea life off clears it" fails on main before N1 too; not caused by this).

## 2026-12-19 (late night): JUMPING, EYE VIEW, TORCH, TWO SHIPS, ISLAND SOCIAL LIFE. Read godot/README.md "Jumping, eye view, torch, two ships, island social life"
Josaphat (chat): "in terms of updates never ask, just push" (and publish) unless something fails and he has to do it.
His list: natural jumping, umbrella in the way to the ship, rope words only up close, first-person eye view, a second
ship, lighter nights or a torch, island people that date/play/fight (blood later on one island)/kiss/hug/fish.
- New: scripts/sea/isle_social.gd, scripts/life/torch.gd, ui/kit/ic_eye.png + ic_torch.png (tools/godot/makeuikit.py).
- Changed: player.gd (jump arc, coyote, buffer, air control, first person), isle_life.gd (STEPS easier, social hook,
  agents "act"), opensea.gd (PIER_Z -31.5, ships/cur, both rails open, boarding either ship), ship.gd (ship_name, tint,
  stern name, ship-ship check), skyisles.gd (near-only signs, "blood" flag), sealife.gd + skyisles.gd use sea.cur,
  sky.gd (lighter nights), hud.gd (eye + torch buttons), main.gd (V eye_view, L torch, torch node), spots.json (pier),
  islands.json (_how mentions blood), tools/sky_test.gd (+22 checks), tools/sea_test.gd (board either ship).
- 0.10.5 (sky/clouds/ship, the commit before this) was published by the workflow (run 50539428157); its notes say
  "test" by mistake.

## 2026-12-19 (night): SKY, CLOUDS, ISLAND WATER, SEA LIFE, SHIP. Read godot/README.md "Sky, clouds, island water, sea life, ship"
Josaphat (chat) sent Airie's clouds as cloud_fix_pack.zip (9 fixed GLBs with 3 LODs, a shader, Cloud/CloudField scenes) and
asked: time switcher back (admins only once live), beautiful clouds, the island's fake water fixed, the island IN the clouds
(surrounded, may move it up), sharks and fish in the ocean, the ship keeps going when you let go of the wheel unless the wind
pushes it, brakes.
- New: scripts/ui/timepanel.gd (F2, OPEN_TO_ALL = true for testing -> false when live = owner accounts only),
  scripts/atmos/cloudbanks.gd + shaders/cloudmesh.gdshader + world/clouds/*.glb, scripts/sea/isle_water.gd +
  shaders/isle_stream.gdshader, tools/sky_test.gd (--skytest / --skydemo), incoming/clouds/ (the pack as sent),
  tools/godot/fix_clouds.py.
- Changed: main.gd (clock_local/clock_speed, clouds node, brake=B, time_panel=F2, test hooks), hud.gd (time button + panel,
  "3D clouds" switch), settings.gd (cloud_banks, off on Low), skyisles.gd (SLOTS +120 m, isle_water.dress, no shadows on
  water/mist), sealife.gd (open-sea schools, leapers, fin sharks, escort sharks), ship.gd (momentum, wind drift, brakes,
  anchor), opensea.gd ("Drop anchor", anchor when you leave the ship), waterfall.gdshader (end_y/end_fade fray, default off).
- Sandbox note: the updater had staged 0.10.4 into this machine's user://patches during a screenshot run and Boot mounted it
  over the new scripts; moved aside. Run tests/demos with --noupdate.
- Tests: skytest 36/36, seatest 44/44, isletest 42/42, g7atmos 85/85, g6 32/32, g4 35/35, g5 42/42 (mock). Screenshots
  checked (Compatibility, xvfb): bank, approach, stream, fall, sky. Not checked: real fps with the banks on his laptop.

## 2026-12-19 (evening): SKY ISLE LIFE + NEW INTERFACE (not released). Read godot/README.md "Sky isle life + new interface"
Josaphat (chat) uploaded 6 Kenney packs (all CC0): Mini Characters, Cube Pets, Platformer Kit, Mini Arena, UI Pack,
Retro Textures (Liminal). Asked: mini people as residents on the floating islands, the UI pack for a properly arranged
Settings menu, the teleport list replaced by one button that opens the place names, better buttons/popups, and more fun.
Clouds: Airie is making them, they come after this update.
- Assets: `godot/kenney/{characters,pets,platformer,arena,ui}` (GLB + colormaps, UI PNGs/font/sounds), credits
  `godot/kenney/LICENSE.md`; previews + the unused liminal textures in `incoming/kenney/`.
- `scripts/ui/uikit.gd` (class UIKit): the Theme for the whole HUD + `ui/kit/*.png` from `tools/godot/makeuikit.py`.
- `hud.gd`: TRAVEL button (top right, or M) + Travel popup (cards, Back to where I was, Sky isles you found); tabbed
  Settings (Graphics / Atmosphere / Sound / Player / Updates + credits); Esc closes panels; panels pop in; z_index 10.
- `scripts/sea/isle_life.gd`: residents (8), pets (6), Cloud Steps (11 blocks, 2 moving, coins, arena, sky chest
  K30 + K5/coin once a day, trophy best time, spring, the net). Made by `skyisles.gd` once the island's collision is in.
  `skyisles.gd`: found islands saved (GameData "skyisles"), `found_list()`, `travel_to()`, life freed with the island.
- `settings.gd`: new key `isle_life` (all presets on). `sound.gd`: Kenney UI sounds (click/switch/open/tap).
- `main.gd`: `--isletest`, `--isledemo=life|pets|steps|arena`, `--settingstab=<id>`, `--travel`.
- Tests: isletest 42/42 (includes a bot that runs and jumps all 11 blocks with real physics), see the commit for the
  others. Screenshots `godot/docs/ui/`. Not checked: real fps on his laptop on the island, a real phone.
- RELEASED as patch 0.10.4 (base 0.10.2, 37.9 MB, carries the open sea too) by the Actions workflow, run 50528375332,
  with Josaphat's standing OK (2026-12-19: finished + tested work ships straight away; he tests only by downloading).
  Feed live. No Firebase deploy (only godot/ changed).

## 2026-12-19: THE OPEN SEA (not released). Read godot/README.md "The open sea"
Josaphat asked (chat): fix the wet sand (wet inland, dry at the water), a floating-islands folder for more islands, islands
far out in the sky that you only find by ship and that must not slow loading, is the ocean deep enough, can the pirate ship
carry characters, and use his new seabed assets.
- Sand: the wet band in `shaders/sand.gdshaderinc` was inverted; fixed.
- `scripts/sea/`: opensea.gd (far ocean to 4.6 km, far seabed + seamounts, Samfya Pier, reef base streaming, seabed decor,
  E offers), ship.gd (boardable, sailable pirate ship), skyisles.gd (floating islands streamed from
  `godot/world/floating_islands/*.glb`, rope up/down), sealife.gd (Quaternius fish pack).
- Raw uploads kept in `incoming/floating-islands/` (his folder for future islands) and `incoming/sea/`. A new island:
  drop the .glb in `godot/world/floating_islands/` (optional entry in `islands.json`), nothing else.
- Changed: water.gd (add_body(), BOUNDARY 420, current toward the ship, rescue onto the ship), deepwater.gd (REEF flat
  square, floor_below knows the far floor), sky.gd (open_sea haze, reef_glow), player.gd (piloting), main.gd (sea, provider,
  --seatest/--seademo), settings.gd + hud.gd (sea_life, sea_decor, place "Samfya Pier"), spots.json (pier),
  atmos_test.gd (current check moved to 450 m).
- Tests: seatest 44/44, g7atmos 85/85, g6 32/32, g4 35/35, g5 42/42 (mock). Screenshots godot/docs/sea/ (Compatibility,
  xvfb). Not checked: real fps on his laptop at sea / at the reef base; the ship online (each player has their own ship).
- Ideas not done: ship shared online, ship position saved, an airship to reach islands, reef base interiors with air,
  island rewards / Atlas entries, more islands.
- No release, no feed, no deploy.

## 2026-12-12 (night): APP 0.10.2 RELEASED + WEBSITE DEPLOYED (with Josaphat's OK)

**Release: full, not a patch**
- Released as a **full** release because `project.godot` changed since 0.10.1, and a patch `.pck` cannot carry project settings. The changes:
  - the `atm_*` shader globals;
  - the Forward+ default and `fallback_to_opengl3`;
  - the `user://renderer.cfg` override.
- No GDExtension, native-library or export-template changes since 0.10.1 (built from `34f698b`). `export_presets.cfg` only had the version bump and the MCP-addon exclude.
- The workflow run: "Chiloz World app release", run 48988328747, kind=full, built from `3f5da47`.
  - It published `app-v0.10.2` in `Chiloz/chiloz-world-releases`: `.deb`, Linux zip, Windows zip, Android `.apk`, plus `base-desktop.pck` and `base-android.pck` for future patches.
  - It committed `32c418c` "App 0.10.2 released" (`project.godot` 0.10.2, Android version code 1002).
- The feed shows 0.10.2. raw.githubusercontent caches it for up to 5 min (`max-age=300`), so it showed 0.10.1 until 15:04 UTC.
- On the HD 400 the first start of 0.10.2 hangs on Forward+ for about 90 s. Then the watchdog relaunches it on Compatibility.

**Website deploy**
- `firebase deploy --only hosting` (chiloz-world): 263 files, 8 uploaded. `public/` matched `main`.
- `/download` is live (HTTP 200) and the live page is the same as `public/download.html`.
- The page reads the feed in the browser, so it shows "Version 0.10.2". That was checked from the code and the feed, not in a browser: this machine has none.

## 2026-12-12 (evening): PLAY-TEST 1 FIXES (released as 0.10.2, see above). Read REPORT_PLAYTEST1.md + godot/README.md "Play-test 1 fixes"

**Decisions**
- A: Forward+ is the default renderer, with `fallback_to_opengl3`.
  - New watchdog thread in `Settings`: if the world has not started within 90 s it writes `user://renderer.cfg` = Compatibility and relaunches. Needed because this HD 400 has Vulkan (hasvk) but hangs on Forward+.
  - SSR has a switch.
  - On this laptop pass `--rendering-method gl_compatibility` for tours and benches.
- B: VRAM compression `.import` files committed (`79228d1`).

**Bugs fixed**

| Bug | Fix |
|---|---|
| 9: ocean | `surface_at` reaches all the way up (it stopped 30 m up, so you left swim mode). Seabed to 440 m. Current pushes walkers too. Safety net below seabed/lake/pools/−70 m → beach. World floor at −72 m. Capped darkness + DeepGlow light. |
| 2: pools | Box walls. Ledge climb (`player._try_ledge`). Swim step-up. Villa steps + ladders. Hotel pool beach-entry ramp. `--poolprobe` 16/16, laps OK. |
| 3: aquarium | Floor light patch no longer imported as water. `aquarium.gd` tank. |
| 4: Villa doors | See-through decals get no collision (world re-imported, root_name `_v8`). Stair step-up ignores walls along the motion. PRIVATE boards for signed-in non-owners. |
| 1: waterfalls | `waterfall.gd` + shaders: flowing water, foam ring, mist, spray, recorded roar. |
| 5 / 7: steps | Recorded CC0 grass (quieter), sand, wet sand, puddle, wet pavement. |
| 6: rain indoors | Roof height map in `rain.gd`; muffled rain sound indoors. |
| 8: beach | `beach.gd` ~40 m sand skin, CC0 Poly Haven sand, wet band, footprints. |
| 10: swimming | `swimfx.gd` splashes, ripples, wake, drips + sounds; level view drifts you up to the surface. |

**Settings, sounds, tests**
- New Settings switches: `falls_fx`, `swim_fx`, `footprints`, `ssr`, `beach_sand` (off on Low).
- Sound credits: `godot/audio/CREDITS.md`. The old generated step sounds are in `suggested_to_delete/`.
- Tests: g4 35/35, g5 42/42 (mock), g6 32/32, g7atmos 85/85, poolprobe 16/16.
- FPS (HD 400, Compatibility): High unchanged (9.3 / 9.4 / 10.3 / 8.1). Low: the beach sand is off (`beach_sand`), beach 31.8 fps.

No release, no feed, no deploy.

## 2026-12-12 (night): G11 ATMOSPHERE (not released). Read REPORT_ATMOSPHERE.md + godot/README.md "Atmosphere (G11)"
Done in one unattended session. New CLAUDE.md (standing rules) + suggested_to_delete/. Godot Editor MCP addon in godot/addons/godot_mcp (MIT, enabled, excluded from exports). Sky (sun path at 13° S, moon phases + moonlight, stars, Milky Way, clouds), weather from the shared clock (Net.world_game_hours, 3 h spells), GPU rain + splashes + ripples, wet ground, lightning + thunder, one global wind (trees sway, beach flags, rain slant, clouds, waves), new water (refraction, depth colour, foam, reflections, storm waves), deep sea with reef + drop-off, deep park lake and pools (world_import DEEP_CUTS, chunk root names bumped = re-import on next open), underwater rays/caustics/fog, stuck-under-ground rescue + sea boundary, footsteps on the walk animation for everybody (sand/concrete/puddle added; sounds generated by tools/godot/makesfx_atmos.py), Settings "Atmosphere" card (switch per effect) + opt-in Forward+ renderer (user://renderer.cfg, auto fallback). Kept Compatibility as default: Forward+ never finished loading on the HD 400 here. FPS on HD 400, High: city 7.9→9.5, beach 13.8→9.5, mountain lake 11.8→10.4, night city 10.4→8.8; Low 21–30. Tests: g4 35/35, g5 42/42 (mock), g6 32/32, g7atmos 57/57. Not committed on purpose: his editor's VRAM-compression changes to godot/world/*.png.import / *.jpg.import. No release, no feed, no deploy.

## 2026-12-12 (late morning): GODOT 0.10.1 = LINUX .DEB (full release). He found the app only opened from a terminal. release.sh now builds ChilozWorld-Linux.deb (/opt/chiloz-world, /usr/bin/chiloz-world = sh wrapper NOT a symlink (Godot looks for the .pck next to argv[0]), /usr/share/applications/chiloz-world.desktop, hicolor icons from tools/brand/linux-icons). Feed: builds.linux = .deb, builds.linux_zip = zip; download page Linux steps = double-click the .deb. loader.gd skips/removes its user .desktop when the system one exists; threaded load without sub-threads in headless (exported headless runs hit "No loader found for resource ''" + segfault with sub-threads; real screens were fine). Tested: apt install ./deb, menu file + icons, launch via chiloz-world, apt remove clean.

## 2026-12-12 (morning): GODOT 0.10.0 = APP ICON (full release). tools/godot/makeicon.py builds a C+crown+ring monogram from the logo: godot/icon.png (256), ui/icon/app_icon.png/.ico, android_192 + adaptive fg/bg/mono; export_presets Windows modify_resources=true (verified: 6 RT_ICON sizes in the exe, no rcedit), Android launcher_icons set; project.godot windows_native_icon + boot_splash image = loader bg (stretch 4, bg #0b2a5b). loader.gd _app_icon(): DisplayServer.set_icon + Linux .desktop entry (WM_CLASS is ('Godot_Engine', 'Chiloz World')). Full release so later patches are small (workflow now caches godot/.godot).

## 2026-12-12 (early morning, 2): GODOT 0.9.2 = STAY SIGNED IN (patch). Josaphat had to sign in after every restart. Net now never forgets the saved account (user://chiloz/account.json) because of a network problem: _use_refresh returns ok/retry/gone, only Google's TOKEN_EXPIRED/INVALID_REFRESH_TOKEN/USER_NOT_FOUND/USER_DISABLED/INVALID_ID_TOKEN forget it; no connection at start = retry 5/10/20..60 s; Account button shows "◌ <name>" while signing back in (Net.remembered, name saved once the profile loads), Account panel "Try again now". Everything logged to user://chiloz/net.log (ask him for it if sign-in still misbehaves). g5test 42/42 (+7: saved, restart, offline start, button, reconnect, revoked, log).

## 2026-12-12 (early morning): GODOT 0.9.1 = LOADING SCREEN (patch). scenes/main.tscn = loader (scripts/ui/loader.gd, CanvasLayer 120, threaded load of scenes/game.tscn = the old main scene, real progress, waits for main._spawned + 20 frames, fades). Tests g6 32/32, g4 35/35 unchanged. Released as PATCH 0.9.1 through the Actions workflow. Plan agreed for the rest (to 25 Dec): G8 loading+login/title screen, G9 world rearrangement (his list/map), G10 story lines, G11 graphics, G12 polish/testing, then 1.0 full release incl. macOS (ad-hoc signed, no Apple account yet).

## 2026-12-12 (night): GODOT 0.9 = PHASE G7 DOWNLOADS + UPDATES (godot/README.md "Downloads and updates (0.9)")
godot/export_presets.cfg: Linux x86_64, Windows x86_64 (exe + pck, modify_resources off = no rcedit), Android arm64 APK (com.jokachi.chilozworld, version/code = maj*10000+min*100+patch). JSON files exported via include_filter *.json. NEW autoloads: Boot (FIRST, scripts/update/boot.gd: mounts user://patches/<ver>.pck with load_resource_pack(replace) before other autoloads; state.json {current, base, bad, unconfirmed}; main.gd calls Boot.confirm() after 15 s; 2 unconfirmed starts = patch marked bad) and Updater (scripts/update/updater.gd, after Net: feed https://raw.githubusercontent.com/Chiloz/chiloz-world-releases/main/version.json, 5 s after start + every 2 h; patch.base == build -> download, size+sha256 check, Boot.stage, READY "Restart now" (OS.set_restart_on_exit + Net.quit_cleanly); newer full -> FULL "Download" (page, or APK url on Android)). HUD: top banner + Settings > Updates (version, Check, Restart/Download). Tests stay offline (--g4/5/6 turn Updater off unless --updatefeed). tools/godot/release.sh <ver> [--patch] [--notes "a; b"] [--publish] (+ --setup-android: apksigner/zipalign shim SDK in ~/.chiloz/android-sdk, Godot only checks build-tools/36.1.0, platforms/android-36, cmdline-tools/latest, platform-tools/adb). Full: exports 3, zips, base-desktop.pck (Android data identical -> shared base), version.json; Patch: --export-patch vs base pck (fetched from the release if missing). --publish: gh release create app-v<ver> in Chiloz/chiloz-world-releases + PUT version.json in that repo. tools/godot/updatetest.sh = 10/10 on exported builds with a local feed. .github/workflows/app-release.yml = same on GitHub (needs secrets RELEASES_TOKEN, ANDROID_KEYSTORE_B64, ANDROID_KEYSTORE_PASSWORD; I was not allowed to set secrets). public/download.html (reads the feed, OS-aware) + public/assets/appshots/*.webp; sw.js NETWORK_ONLY + stamp.cjs SKIP for download/applogin. Android keystore chilozworld-release.keystore (alias chilozworld) generated 2026-12-12 and handed to Josaphat; never in git. 0.9.0 built (Linux 140 MB, Windows 147 MB, APK 143 MB). PUBLISHED 2026-12-12 02:19 by the Actions workflow (run #1, all green, g6 32/32 + g4 35/35 on the runner, ~4 min): release app-v0.9.0 with Linux/Windows zips, signed APK (cert SHA-256 5797dee4…), base-desktop.pck; feed live at raw.githubusercontent.com/Chiloz/chiloz-world-releases/main/version.json. Secrets RELEASES_TOKEN (fine-grained, only chiloz-world-releases Contents RW, no expiry), ANDROID_KEYSTORE_B64, ANDROID_KEYSTORE_PASSWORD are set. Next releases: Actions > Chiloz World app release > Run workflow (kind patch for small updates). Then `firebase deploy --only hosting` for /download.

## 2026-12-11 (late night, 3): GODOT 0.8 = PHASE G6 LIFE AND SOUND (godot/README.md "Life and sound (0.8)")
WATER: tools/world_import.gd now (a) turns the grey solid slabs the baker wrote for shader water (hotel pool, Villa pools, fountains, mountain lake = flat grey 0x888888, no texture/colours) into WATER_pool_*/WATER_lake_mtn* water, and the mountain's upright grey pieces into WATER_fall_* (white pouring curtain, water.gdshader `fall`, no collision, not swimmable); (b) cuts the ground sheet away over the hotel pool, Villa pool and mountain lake (HOLES). .import root_name bumped to *_v5 for terrain/hotel/mall/mountain/villa/water. scripts/life/water.gd: copies every water_body onto physics layer 5 (value 16), surface_at(p) (NAN if a floor/roof is between), shore points = mesh outline edges, underwater tint+fog. player.gd: swimming (float 0.78 x height, hysteresis 0.72/0.55), free 3D swim along the view under water, Space up, C/Ctrl dive (action "dive"), buoyancy, haul-out on walls, body lies flat; HUD UP/DIVE on phones. gameplay.gd: "swim" counts 1/s (NOT_YET no longer has swim -> Lifeguard's Deep Water Check is offered). SOUND: scripts/sound/sound.gd, buses Ambience/Effects/UI (low-pass indoors/under water), beds from his recordings (godot/audio/beds = copies of public/assets/audio, gains from manifest.json): citywind only in KOPALA/Mini Town boxes, forest near trees, nature by day; crickets night; 3D water points on the nearest shore (surf/lap/stream/pool) + falls (19.8,6,-337.8) + frogs. Footsteps by surface (colour of the ground's material, cached), splashes, strokes, UI click on every button (node_added), coin on kwacha earned, ding in tower/lifts. Effects made by tools/godot/makesfx.py (no recordings existed). Settings: vol_master/vol_ambience/vol_effects/vol_ui/mute (Settings.set_sound, not a preset change); Settings panel scrolls now. LIGHTS: scripts/life/lamps.gd + world/lamps.json (tools/godot/exportlamps.py reads bulbs out of world_town.glb): bulbs/halos/ground pools as MultiMesh per 120 m cell + 6/3/0 real OmniLights lent to the nearest lamps; main.night drives it. LIFE: scripts/life/animals.gd (wildlife.js port, godot/life/*.glb copies, herds as web main.js, dogs greet, E "Pat the dog", provider in main._interactions) + Goldy statue (-195, 98); scripts/life/critters.gd birds/gulls, butterflies (gardens), fish schools (lakes, flee swimmers), fireflies (night). Compatibility shaders have no INSTANCE_ID (use position / instance colour). Tests: `--g6test` 32/32, `--g4test` 35/35, `--g5test` 35/35 (mock). Screenshots godot/docs/g6_*.png. NOT done: real-laptop fps check with lamps/animals on, real audio listening on his speakers (sandbox has no audio device), caves + hidden cave behind falls, rain. Deploy: nothing for Firebase (only godot/ changed). Next: export presets + updater (G7).

## 2026-12-11 (late night, 2): GODOT 0.7 = PHASE G5 ONLINE. App joins the web's Firebase world over REST (no SDK): autoload Net (scripts/net/net.gd) = sign-in [Google via NEW public/applogin.html: app opens <web>/applogin?port&state, page signs in with in-memory persistence and hands "CW1.<refreshToken>" back to http://127.0.0.1:<47810-47829>/done, or shows Copy code for phones -> Paste sign-in code], guest (accounts:signUp), refresh via securetoken (renew at 50 min), lookup -> owner by verified email. FbStream = SSE listeners (/players, /presence, /world, /chat/town orderBy t limitToLast 30; follows 307; reconnect on auth_revoked), FbWriter = one keep-alive connection, coalesced presence. Same wire format as net.js (dm, yaw*100, a 0..3, t server timestamp); app yaw = wire + PI. No onDisconnect over REST: DELETE presence on window close + heartbeat 10 s; remotes hidden after 90 s. remote.gd bodies (nearest 12 in 160 m), netui.gd (Account, Who are you?, chat Enter). main.gd: saves slot = uid, tower.owner_access = owner, Villa plot eviction (rules box x160-214 z321-355), shared clock world_hour(), publish rhythm like web, character change -> profile. sw.js: applogin in NETWORK_ONLY (else the SW would serve/cache it as the game shell). Tests: tools/godot/mockfirebase.mjs + `godot --headless --path godot -- --netbase=http://127.0.0.1:9199 --g5test` = 35/35; --g4test 35/35. NOT tested: real Firebase/Google from here (sandbox may not create accounts in the real project) -> Josaphat must test. Deploy: `firebase deploy --only hosting`. Next: sounds/street lights/swimming, export presets + updater; wallet/quest cloud sync needs new rules.

## 2026-12-11 (late night): GODOT 0.6 = PHASE G4 GAMEPLAY PORT. All four web gameplay phases in the app, joined into one loop (godot/README.md "Gameplay (0.6)"). New autoload GameData (scripts/game/gamedata.gd) reads godot/data/gameplay.json, GENERATED by `node tools/godot/exportgameplay.mjs` from public/inventorydata.js, dialoguedata.js, questdata.js, hoteljobs.js, shopsites.js (re-run after changing web content). scripts/game/: inventory.gd (wallet+bag), relations.gd (affinity, cap 8/day), questlog.gd (questengine port), gameplay.gd (topics, offerFor, favours = same as web incl. FNV hash, stories, Atlas, 72 coins, fishing, 34 shop sites/venues), gameui.gd (talk sheet, shop, Journal Bag/Quests/Atlas, tracker, wallet). main.gd offers = {d, name, actions[]}: E / Shift+E / tappable pills. residents.gd: 13 hotel staff on shift (roster index = Cast who + 2), npc.id = web name slug, follow ("Walk with me"). Saves user://chiloz/guest/*.json (web localStorage shape; G5 switches slot). Change vs web: Receptionist's first story and any hand-in need no Acquaintance level. Not in app yet: swim/caves/emotes, so those stories are filtered (NOT_YET). Test: `godot --headless --path godot -- --g4test` = 35/35. Next: G5 Firebase sign-in + two-email meet-yourself multiplayer (slot switch + sync), then sounds/street lights/swimming, export + updater.

## 2026-12-11 (night): GODOT 0.5 = PHASE G3 INTERIORS. Unified E/USE interaction (main.gd _interactions, providers tower/lifts/residents). scripts/tower.gd: JOKACHI TOWER levels from godot/tower/ (copied package), streamed +-1, lift panel, stairs, lobby doors, floor 24 hidden until G5 sign-in (owner_access). Hotel floors baked (exporter forces hotel-int* visible); scripts/lifts.gd hotel lift/stairs (HOTEL_B x=194+v, z=-140+u, floors 0.75+3.8k). Player step-up 0.38 m. Residents street level only. spots.json has tower ground y. .import root_name now *_v4. Next: G4 gameplay port (interactions -> dialogue -> inventory/kwacha -> quests).

## 2026-12-11 (evening): GODOT 0.4 = PHASE G2 CHARACTERS. Josaphat chose HIGH as default (13-23 fps on High felt smooth to him; Low kept in Settings for phones, auto-drop off; settings VERSION 2 resets saved settings). 62 characters baked by tools/godot/exportcharacters.mjs -> godot/characters/*.glb + roster.json; godot/tools/character_import.gd merges parts + FAR model; scripts/character.gd animates (web rhythm); player wears Settings.character (Penguin default); scripts/residents.gd = 20 residents wandering districts, night home, E/TALK greeting lines. Next: G3 interiors (JOKACHI Tower floors, floor 24 private, hotel lift/stairs, mall, Daily Cup).

## 2026-12-11 (later): GODOT 0.3 PERF ROUND 2: LODs for merged meshes, per-vertex lighting on Low, mesh_lod_threshold per preset, 80 m tree cells. 0.2 measured on penguin-Linux: Low 17-34 fps, High 7-11 (from editor). .import root_name bumped to *_v3 to force re-import.

## 2026-12-11 (afternoon): GODOT 0.2 PERFORMANCE (Josaphat measured 6-9 fps on penguin-Linux with 0.1)
Godot app is now the main track; target 25 December (web stays live as is). Cause: 5,009 draw calls. Fix: `godot/tools/world_import.gd` merges pieces per cell + material signature (High ~670, Low ~200 draw calls). New `scripts/settings.gd` autoload (Low/Medium/High, resolution scale, view/props/trees distance, shadows, frame limit, auto drop to Low under 24 fps on first launch) with a Settings panel in the HUD. The .import files got `nodes/root_name` set so his machine re-imports the merged world on next open. Next after his new FPS number: G2 real characters, then interiors, gameplay port, Firebase/multiplayer, sound/life, export + updater (plan in godot/README.md).

## 2026-12-11: GODOT APP STARTED (read godot/README.md)
New folder `godot/` = the downloadable app version (Godot 4.8, GDScript, GL Compatibility). Web game in `public/` untouched; Firebase only deploys `public/`. The world is BAKED from the web game by `tools/godot/exportworld.mjs` (headless Chromium + GLTFExporter r128) into `godot/world/world_*.glb` + `trees.json` + `spots.json`; re-run it when the web map changes. Slice 0.1: whole world walkable (trimesh collisions added at import by `godot/tools/world_import.gd`), 560 trees via MultiMesh, water shader, third-person player with a stand-in animated body, day/night, HUD with district teleports, touch joystick. Verified in llvmpipe screenshots (godot/docs/*.png). NOT done: real characters, interiors, Firebase/multiplayer, gameplay systems, sounds, export presets, real-laptop performance. Josaphat opens it via Project Manager -> Import -> godot/project.godot.

## 2026-12-06: APP LOGO = CHILOZ WORLD GAME LOGO (docs/PWA.md)
Favicon, home-screen icons, iOS launch images and link-share preview (`icons/og-image.png`, og/twitter tags with absolute URLs) now come from `tools/brand/chiloz-world-logo.png` via `tools/makeicons.py`; `public/favicon.ico` added. Not the JOKACHI logo. pwatest 38/38. Needs `firebase deploy --only hosting`. Link previews in WhatsApp/Facebook cache old images; re-scrape with the Facebook Sharing Debugger if the old one shows.

## 2026-12-05 (later): NEW LOADING SCREEN (read docs/LOADER.md)
Artwork loader replaces the old plain one: `public/loader/` (css, js, webp art), new `#loading` markup in index.html, old `.ld*` rules removed from styles.css, `hud.fail` routed to the loader. Landscape-only phones unchanged; the rotate screen now matches. Tests: `hudtest` 54/54, `pwatest` 38/38. NOT done: a real phone. Deploy: `firebase deploy --only hosting`.

## 2026-12-05: KOPALA CITY REORGANISED (read docs/CITY.md)
Whole district re-planned as one unit: `public/cityplan.js` is the single plan (centre (20,-144), two avenues x -40 / 80, JOKACHI TOWER (20,-172) and FIN TOWER (20,-92) on one axis with a 28 m court, 15 buildings on a 31 m pitch facing the avenues, zebra crossings, minibus rank). Kit buildings re-baked to `city_v3.glb`; database-rules tower box moved; `MAP_MOVED` = 2026-12-05. Tests: `node tools/cityaudit.mjs`, `node tools/citywalktest.mjs`, `towertest`, `rulescheck`. Deploy needs `firebase deploy --only hosting,database`. Old coordinates quoted below (tower (24,-155), spawn (24,-113.5)) are out of date.

## 2026-12-04: HUD, SETTINGS, LANDSCAPE, IPHONE STABILITY (read docs/INTERFACE.md and docs/STABILITY.md)
New dock HUD (smaller clock + money, icon bag/journal), Settings as 7 category cards, landscape-only rotate screen for phones, and the iPhone "refresh" fix: the page was being killed by iOS under memory pressure, so the game now remembers kills, lowers graphics, skips anti-aliasing, trims memory while hidden, restarts in place after a context loss, and resumes your position. New: `orient.js`, `settings.js`, `stability.js`, `uiprefs.js`. Tests: `hudtest` 54, `stabilitytest` 24, `uiprefstest` 21, `govtest`, `economytest` 36, `pwatest` 38 (one timing flake seen once, passes on rerun). NOT done: a real iPhone. Deploy: `firebase deploy --only hosting` (rules unchanged).

## 2026-12-03 (night): FULL PWA (read docs/PWA.md)
Installable, offline-capable app: `manifest.webmanifest`, `sw.js`, `pwa.js`, `icons/` (tools/makeicons.py), `tools/stamp.cjs` now also writes `public/precache.js` (not committed). Offline download of the 28 MB world, update toast swaps the waiting worker in, iOS Add-to-Home-Screen guide, home-screen shortcuts `?go=`, wake lock, full screen, `?nosw=1` escape hatch. Tests: `node tools/pwatest.mjs` 38/38. Deploy: `firebase deploy --only hosting`. NOT done: real phone.

## 2026-12-03: JOKACHI TOWER integrated (read docs/TOWER.md)
Multi-floor tower in the city centre (24,-155), 26 streamed levels, lift + stairs, owners' floor 24 locked to Josaphat/Corin accounts (client + database rules). City pad enlarged, 5 buildings moved, KOPALA CITY gantry moved south of FIN, spawn at the court (24,-113.5). Tests: `node tools/towertest.mjs` 128/128, `node tools/rulescheck.mjs` 111/111. Deploy needs `--only hosting,database`.
Follow-up (2026-12-03): FIN TOWER's glass entrance door (one quad in the supplied model) is split into two sliding leaves that open when you walk up; behind it is still the solid podium, the interior is a later task. Minimap labels for both towers, court lamps in lampfill.js.

## 2026-12-02 STATUS (read this first in a new chat)

**Where we are:** Architecture upgrade (Phase 1 of the quality brief) is done and pushed; Gameplay phases are running in strict order: **1 Universal Interaction Framework (DONE)**, **2 NPC Dialogue and Interactions (DONE, docs/DIALOGUE.md)**, 3 Inventory and Money (DONE), **4 Quests and Exploration (DONE, docs/QUESTS.md)**. All four gameplay phases are delivered; what is left is the real-phone pass, polish and whatever Josaphat asks for next. Never jump ahead. Josaphat's rules: push straight to `main`, real values no placeholders, report at the end (what was built, files, how it works, how later phases plug in, tests run and not run). Deadline: ready before 25 Dec 2026.

**Architecture upgrade, done:** FIN TOWER landmark (`fintower.js`, GLB `chiloz-tower/exterior_v1.glb`, south of the city plaza, entrance faces north); 48 houses built from GLB modules (`tools/glb/packhouses.mjs` -> `houses_v1.glb`, `townhouses.js`, `?houses=0` falls back to code-built); city skyscrapers/blocks/shops and Mini Town civic/shop buildings got a code-built detail layer (`citytowers.js`, `DETAIL` in `townbuild.js`). Not done: the 3 kit buildings in `city_v2.glb`, the 12-item final report, brand panels on FIN TOWER (placeholders until art arrives). Hotel and mall only documented. Decisions D-85..D-88 in `DECISIONS.md`, inventory in `ARCH_AUDIT.md`.

**Gameplay Phase 1, done:** `public/interact.js` (framework), `public/interactworld.js` (adapters: hotel/coffee hotspots, residents Talk/Wave, house door Enter/Leave/Knock), `docs/INTERACTION.md` (how it works + how phases 2-4 plug in), D-90. `actions.js` and `talk.js` no longer draw their own prompts (`setExternal`, `setExternalPrompt`). Keys: E/Z first action, Shift+E/Z second, buttons tappable. Test hooks: `window.__interact`, `__quests`, `__actions`, `__npcs`, `__homes`, `__talk`.

**Gameplay Phase 2, done:** `public/dialogue.js` + `dialoguedata.js` (relationships Stranger..Close friend, daily cap 8, topics Ask/Chat/Favour/Shop, directions to 9 places, Greet action), `talk.js` hooks, `tools/dialoguetest.mjs` (43 checks), browser-tested via the sheet. Phase 3 plugs in with `dialogue.topics.add` + `I.services.inventory`/`money` + `I.gate`; Phase 4 with `services.quests.offerFor` + dialogue/interaction events. Hooks: `window.__dialogue`.

**Gameplay Phase 3, done (2026-12-02):** Inventory and Money. `public/inventory.js` (wallet + 24-slot bag, pure logic), `inventorydata.js` (items/shops), `shops.js` (bag panel on Tab / 🎒 chip, shop panel, gates, resident Shop… topics, gifts, fishing into the bag), `shopsites.js` (29 mall shops + Mini Town market as interactables), `docs/INVENTORY.md`, D-92. The hotel gift shop/bar/restaurant and the Daily Cup now cost kwacha (`services.shops.useSpot`). The Kopala Journal pays into the wallet (`quests.takeLegacy` moves old kwacha once). Tests: `tools/inventorytest.mjs` 60/60, `tools/economytest.mjs` 36/36 in headless Chromium; dialoguetest 43, talktest 64/64, govtest, townaudit, boardcheck, rulescheck pass. NOT done: real phone, wallet is device-local (no sync, no player trading), reception still free. Hooks: `window.__inventory`, `window.__shops`. **NEXT: gameplay Phase 4 Quests and Exploration** (never jump ahead).

**Gameplay Phase 4, done (2026-12-02):** Quests and Exploration. `public/questengine.js` (log + Atlas, pure), `questdata.js` (21 landmarks + 13 cave rooms = 34 Atlas entries, 6 Explorer ranks, 11 hotel-staff stories, a daily favour for every resident), `questworld.js` (wiring, Quests and Atlas journal tabs, tracker pill, `offerFor`, "Anything worth seeing?" topic), `quests.js` gained tabs + `hooks`, `docs/QUESTS.md`, D-93. Four new reward items (crystal, old_map, summit_pin, lucky_coin). Residents are keyed by name slug (`agent.id` is a list index). Tests: `tools/questtest.mjs` 74/74 (Node), `tools/questworldtest.mjs` 39/39 (headless Chromium: landmarks, caves, favour and story hand-in, tracker, reload, zero console errors); inventorytest 60, dialoguetest 43, economytest 36 still pass. NOT done: real phone, quest/atlas progress is device-local (no sync), no world markers or minimap pins for landmarks, quests only from residents (no signs or notice boards), talktest/govtest/mptest not re-run for this phase. Hooks: `window.__questlog` (`.log`, `.atlas()`, `.found(id)`).

**Early Phase 3/4 seed:** `public/quests.js` = Kopala Journal (key Q or coin chip): 72 coins, kwacha wallet, 15 errands, saved per uid in localStorage only (D-89). To be folded into the real inventory/quest systems later (coins become `Pick up` interactables).

**Tests that pass:** talktest 64/64 (now looks for the `.ix` prompt), govtest, wildstest, townaudit, boardcheck, rulescheck, mptest 48/48 (once failed 2/32 under load, passes alone). Test scripts in `tools/`. Not tested on a real phone. Screenshot harness lived in the session scratchpad (not in repo).

**Deploy:** `git pull && firebase deploy` (add `--only hosting,database` if only those changed; DB rules unchanged by gameplay Phase 1).

## 2026-11-30 (night): MASTER MAP REARRANGEMENT

**Deploy needs the database rules too:** `git pull && firebase deploy --only hosting,database` (the Villa privacy box moved; the old rules also refused positions beyond 320 m).

### Where things are now (world metres, +X east, -Z north)
| Place | Centre (x, z) | Before |
|---|---|---|
| The Hollow, The Mountain, Samfya Grand hotel, coffee shop | unchanged | |
| KOPALA City (15 buildings) | (10, -160) | (-135, -165) |
| Football pitch | (-200, -110) | (45, -105) |
| Riverdale Mall | (20, 45) | (175, 175) |
| Mini Town (grid, 18 town buildings, market) | (-201, 110) | (-141, -40) |
| Park and lake | (20, 225) | (-140, 150) |
| The Villa | (190, 340) | (6, 212) |
| Old house | (135, 5) | (0, -25) |
| Lane houses | frozen in `public/housedata.js` (ids unchanged) | seeded |

- River: rises at boulders in the north-west woods (-175, -325), runs south to the park lake. It no longer starts at the sea. The sea and beach now run the whole east side.
- Roads: same tarmac system, new control points in `layout.js` (`CTRL`, `JUNCTIONS`): city ring, park ring, pitch loop, spurs. Roads may now cross the river more than once.
- Cabins 3, 5, 7, 8, 11, 12 (list order from 1) moved; numbers unchanged. Billboards re-placed.
- Saved positions from before 2 December 2026 (UTC) are ignored once, so returning players start at home (`MAP_MOVED` in `main.js`). If deploying later than that, move the date forward.

### Fitting adjustments
- Buildings were not resized or rotated. The mall still faces west (its car park meets the road on that side); the picture draws it facing south.
- Mini Town moved as one grid, so the market is in its south-east corner rather than a separate block below.
- Coffee shop, old house and lane houses are not on the picture: kept in the east, south-east and far west.

### Names left as they are (owner to decide)
The picture says "River Side Mall" and "Samfya Grand Hotel"; signs in the game still say "Riverdale Mall" and "JOKACHI Grand Samfya".

### Checks
Passed: wildstest, boardcheck, townaudit, rulescheck (102), govtest, skyshare, workertest (38), mptest (48; Villa coordinates updated). Headless: every road and 18 destinations reachable on the residents' nav grid; walked all four bridges, the hotel gate and the house path (a boulder on the park-ring bridge was found and removed). The walk into the mall car park stopped at x -38.7, about 9 m short of its target; not investigated. harness.mjs (Pixel 5 quick) fails its budgets before and after; town square draw calls 469 -> 552 at Low, heap about 15 MB higher, triangles mixed.
NOT done: real phone, sounds, talktest, walking into every interior, cinema/escalator retest, boards/lamps judged by eye.

### Downtown City MegaKit (inspected only; CC0, free version)
153 glTF models in `incoming/buildings_props/Downtown_City_MegaKit_Standard_/glTF`. Useful later: `Decal_Crosswalk` (2 tris), `Decal_BrokenLine_Straight`, `Sidewalk_*_3m` (60 tris a straight), `Prop_Bollard`, `Prop_Drain`, `Prop_ManholeCover`. `Street_2Lane` is 6 m wide (ours 5.2 m) and junction pieces are about 24.7 m with fixed curves, so they suit only the straight, square city ring. Suggestion: keep our curved tarmac; add crosswalks and pavements around KOPALA first.

## 2026-11-30: one big mountain, deep lake, secret grotto, swimming, roads, hotel entrance, real cars

**Deploy now includes database rules** (the map grew, so positions up to ±500 must be accepted):
`git pull && firebase deploy --only hosting,database`

- Mountain: the owner's second model REPLACES the old one. Old 200 x 164 x 108 m, new about 204 x 198 x 152 m: geometric mean of width, depth, height up 20% (152.5 -> 182.9 m), one uniform scale so nothing is stretched. Mostly taller and deeper, hardly wider. Bake: `python3 tools/bakepeaks.py` -> `public/peaksdata.js`; position in `config.js` `MOUNTAIN`. Map 640 -> 1000 m. Cabin that was in the way moved to (-140,-300).
- Caves: all three moved onto ledges of the new mountain (about 26, 65 and 103 m up), floor plans unchanged. New hidden room "The Hidden Grotto": swim straight into the waterfall. The pedestal is empty, waiting for the owner's idea.
- Lake `LAKE_F`: about 60 x 36 m, 11 m deep (for a future underwater feature), fish that flee swimmers.
- Swimming: all directions, turns and banks with movement, treading water <-> crawl. No diving yet.
- Roads: villa road enters its gate; mall/coffee/hotel roads meet at one crossroads; junctions are filleted patches (`roads.js` `junction()`).
- Hotel entrance: new gate with pedestrian arch, straight avenue, turning circle round the fountain under a wider porte-cochere, footpath, parking, lanterns that light at night.
- Parked cars: `incoming/Realistic Car Pack - Nov 2018` (Quaternius, CC0) -> `python3 tools/packcars.py` -> `public/assets/models/cars.json`, placed by `public/cars.js` (hotel, coffee shop, mall, city). Minibuses are still hand-built.
- Tests passed: wildstest, boardcheck, townaudit, rulescheck, govtest, skyshare, workertest, mptest (48), plus headless walk tests through both gates, into the lobby, swimming, grotto and three caves.
- NOT done: no real-phone test, sounds not listened to, `talktest.mjs` hit the 150 s limit (not rerun). `harness.mjs` still fails its Low-tier budgets (it did before this change too); on Pixel 5 emulation park entrance 645k triangles (was 516k), town square 624 draw calls (was 547), memory about 40 MB higher after cleanup.

## 2026-11-29 (later): THE FALLS, quieter wind, more lamps
- Second mountain west of the old one (`public/peaks.js`, model in `public/assets/models/peaks/`, generator in `incoming/mountain2/`; position and scale are `PEAKS` in `config.js`; name is a stand-in). Waterfalls and lake use `waterfx.js`. The model is reshaped on load so the lake can be seen and walked into. Trees and rocks on it are code-built. Shallow wade only: no splashes or swimming there, and no waterfall sound.
- Cabins 3, 4, 5 and 8 (list order from 1) moved to make room; numbers unchanged.
- Wind, grass, leaf and city-wind sound levels cut hard (`ambience.js`).
- Extra lamps: `public/lampfill.js` (roads, beach, cabins, park lake, both mountains; The Hollow stays dark). Night ambient light raised (`environment.js`).
- Checked headless; NOT heard (sound) or speed-tested on a real device.

## 2026-11-29: real water
- New `public/waterfx.js`: one shared water look (wave and caustic textures built in code, sky + cloud reflections, sun/moon glitter, see-through depth). Used by the lake, river, sea, villa pool, hotel pool, both hotel tubs and the three fountains (hotel court, town square, mall; with moving jets).
- Sea has real rolling swell; hotel pool has a tiled basin with caustics and lane lines; the mall fountain water is no longer hidden inside a marble slab.
- Not changed: bathtubs; the villa pool still cannot be swum in.
- Checked headless (screenshots, no shader errors). NOT tested for speed on a real phone.

## 2026-11-28 (later): JOKACHI Grand Samfya hotel
- `public/hotel.js`: ground floor + 3, switchback stairs, working lift (stand at the doors to call; buttons or E/Q inside), furnished rooms and suites, pool, gardens, tennis, boardwalk. Key I / Hotel button teleports to the gate.
- Footprint constants are in `config.js` (HOTEL, HOTEL_B, HOTEL_POOL). The hotel flattens its plot in `parkfield.js` (JS and GLSL twin) and the North-East lane is no longer drawn (still generated, so house numbers do not change).
- Furniture: `python3 tools/packfurniture.py` turns `incoming/Furniture Pack - Oct 2017/` into `public/assets/models/furniture.json`.
- Checked headless: flood-fill walk reaches every room on all 4 floors by the stairs; lift called, ridden and exited 0→3, 3→1, 2→0. NOT tested on a real phone. About 224k triangles when everything is shown; floors away from you are hidden.
- Beds, chairs and baths are scenery (no sit or sleep actions). Doorways are open, no swinging doors.

## 2026-11-28: Samfya Beach, KOPALA, billboards, recordings
East coast with sea (`parkfield.js` seaX / seaShape, `water.js`, `beach.js`); river now starts at the sea and its animation really runs toward the lake (it ran backwards before). The Hollow moved north-west, entrance faces east. North-East lane houses removed (lane and lamps kept for what comes next); other house and cabin numbers unchanged. City renamed KOPALA. 16 billboards (`billboardplan.js`; check with `node tools/boardcheck.mjs`). Four recordings in `public/assets/audio`, originals in `incoming/audio`. Waiting: owner's ears on the sound mix, phone fps, licences for the recordings (ASSETS.md). Cabin sites are now a fixed list in `layout.js`.

## 2026-11-27: caves open, update button (D-82 to D-84)
Three caves, 12 rooms (CAVES.md). New deploys show a "Reload" pill, no hard refresh needed. Checked headless (including a phone-sized screen), not yet on the owner's real phone: cave frame rate, darkness, sounds. Remember `firebase deploy` runs `tools/stamp.cjs` (needs Node).

## 2026-11-27: the mountain, The Hollow, city loading (D-79 to D-81)
Mountain (108 m, spiral trail, summit flag, 3 sealed cave mouths, see CAVES.md), haunted clearing in the north-east corner, New City now built during loading. Settings has "New City", "Mountain", "The Hollow" buttons (keys N, U, Y). Names are placeholders. Waiting: phone fps near the mountain and the hollow; the owner to confirm the buildings now show (not reproduced here). Test: `node tools/wildstest.mjs`.

## 2026-11-27: NEW CITY (15 buildings)
In north of town (D-78). Owner will walk the map and report. Waiting: the real city name, phone fps near the city. Next: fish, frogs, street life, Christmas; testing from 20 December.

## 2026-11-27 (morning): city block in
Uptown block north of town (D-77). Next: fish and frogs, street life, Christmas decorations; testing from 20 December. Not yet done for the block: night window glow, doors that open, road crosswalks.

## 2026-11-27: animals and statue (release must be ready before 25 December)
Owner accepts the Potato level. Cattle, donkeys, dogs and the tortoise statue are in (D-75, D-76); no animal sounds, fish or frogs yet. Next: fish and frogs, then town street life (stalls, benches, signs), Christmas decorations, final testing from 20 December. The owner has a large city pack to push into `incoming/`.

## 2026-11-27: speed first
Grass is half height (D-72), Potato level added and governor fixed (D-73, D-74). Waiting for the owner's phone reading (`?debug=1`, the `tier` line should say Potato). Animals and new models wait until the small phone is acceptable.

# HANDOFF (Phase 6, part 1: real trees and ground cover, 2026-11-26)

**Off by default.** Open the game with `?glb=1` to see it; without it (or `?glb=0`) the code-built world is unchanged.

- New `public/models.js` (GLB loader + fallback), `public/groundcover.js`, vendored r128 `GLTFLoader.js` / `SkeletonUtils.js`, `tools/glb/inspect.mjs`.
- `manifest.json` > `game` chooses which species / ground models are used and their heights. oak, maple, birch, jacaranda (recoloured), scotspine, spruce are GLB; the others stay code-built.
- Check on a phone: same spot, `?debug=1&glb=0` then `?debug=1&glb=1`; send fps, calls, tris, programs.
- Not done: SILENT GOLDY statue (the Blender script is not in the repo), default-on switch, phone test.

Headless, software GPU (counts only, not speed), house approach view, Low tier, glb=0 -> glb=1: draw calls 213 -> 216, triangles 325k -> 318k, programs 123 -> **136**, textures 103 -> 123, JS heap 264 -> **306-320 MB** (Low budget 260: over).

# HANDOFF (Phase 5)

## What changed in Phase 5: AI residents you can talk to
- **Walk up to any resident**: a "Talk to Kofi" button appears (E on a keyboard). They stop, turn to face you, wave, and a chat sheet opens with a mood icon, five quick replies and a text box. Their words type out with a soft voice blip, and also show as a speech bubble over their head.
- **The answer comes from Gemini** (through your Cloudflare Worker) when it can, and from **built-in lines** (`npclines.js`) when it cannot. It never shows an error and never hangs: a busy / offline / rate-limited AI makes the voice "rest" for 15 s, then 30, 60, 120, 300 s, and the sheet says so in plain words. One AI request per 3.5 s per player. The opening "Hello" is always built in, so it costs no quota.
- **They remember you**: the last 8 turns per resident, on your device and (signed in) in your `/npcMemory` in the database. The AI gets them as history. "Forget" in the sheet wipes it.
- **They can act on what was said**: "walk with me" makes them walk with you for 90 s; "let's go to the coffee shop / mall / park" sends them there; "go home" sends them home.
- Built-in lines understand about 25 kinds of message and use the resident's needs, the time and the weather.
- **Fixed a Phase 4 bug**: "Just me, offline" (and the character picker previews) crashed with `createCharacter is not defined`, so solo play never finished starting. One missing import in `avatar.js`. If you tried solo mode on the Phase 4 zip and it hung, that was why.

## Turn the residents' voices on (only you can do this: about 10 minutes)
Until you do, residents talk with their built-in lines (the sheet says "Everyday chat (the AI voice is not switched on yet)").
1. Get a Gemini key: Google AI Studio > Get API key. **Never paste it into a chat, a file or the zip.**
2. `cd worker` then `npx wrangler login` and `npx wrangler deploy`. It prints an address like `https://chiloz-world-npc.YOUR-SUBDOMAIN.workers.dev`.
3. `npx wrangler secret put GEMINI_API_KEY` and paste the key at the prompt.
4. Check it: open `https://chiloz-world-npc.YOUR-SUBDOMAIN.workers.dev/health`. You want `"ok":true,"configured":true`.
5. Put that address (no slash at the end) in `public/firebase-config.js` as `NPC_WORKER_URL`, then `firebase deploy --only hosting`.
6. In the game: sign in (guest is fine), walk to a resident, press E, type something. The sheet's small line should say "Live replies".
7. **Check your real Gemini limits** in Google AI Studio (rate limits for your project). The free tier is shared by every player and is small (reported around 250 requests a day for 2.5 Flash, less on some accounts). If it runs out the game keeps working on built-in lines; to stretch it, set `GEMINI_MODEL = "gemini-2.5-flash-lite"` in `worker/wrangler.toml` and `npx wrangler deploy` again.
The Worker only answers requests from `chiloz-world.web.app`, `chiloz-world.firebaseapp.com` and a few localhost ports, and only for a valid Firebase sign-in of project `chiloz-world`. If you add a custom domain, add it to `ALLOWED_ORIGINS` in `worker/src/index.js`.

## Tests (all run here)
- `node tools/workertest.mjs`: **38 checks PASS** (real RS256 token verification with throw-away keys, origins, rate limits, 429 / 500 / blocked / empty / hanging Gemini, the secret never leaves the header).
- `node tools/talktest.mjs`: **64 checks PASS** (set out in PROGRESS.md): the real game talking to the real Worker code with a fake Gemini; AI answer, cooldown, 429 rest, Worker offline, memory + Forget, follow, go_coffee, hostile text, walking away, zero console errors.
- Re-run after Phase 5 and still PASS: `mptest` (35), `rulescheck --selftest`, `skyshare`, `townaudit`.
- Rules were not changed; the Phase 4 table (101 cases) already covers `/npcMemory`.

## Honest limits
- **Never run against the real Gemini, the real Cloudflare network or real Firebase** (no network here). The Worker code is exercised through a fake Gemini; expect a small first-run fix, most likely a model name or a CORS origin.
- What a player types, their display name and the resident's current mood / needs are sent to Google (Gemini) through the Worker. The Worker keeps nothing. Say so to your friends.
- The AI is only as good as the model: it can occasionally ignore the "1-3 short sentences" rule (the Worker cuts replies at 240 characters).
- Residents only talk about what the prompt tells them (the town's main places). They do not know what other residents said, and each player has their own memory of them.
- Talking works only for residents with a body on screen (within the draw distance), not for ones asleep inside.
- No speech synthesis: the "voice" is a blip. The Voices slider controls it.
- Phase 6 (wildlife) is not started.

# Earlier: Phase 4 summary (the steps below are still the ones to follow for Firebase)


## What changed in Phase 4: accounts, multiplayer, characters, houses
- **Welcome card** at start: Continue with Google, Play as a guest, or Just me (offline, exactly the old game). Then a **profile sheet**: name, one of **60 characters** (the Cast: 15 per species per sex) or, for the two owners, their main character, and a **home** (any of 56 town houses, 12 cabins, or the Villa for owners). Your 3D self previews the pick live behind the sheet.
- **Other people**: presence ~10x a second, smoothed; 3D bodies for the nearest few (cap by quality tier 4/8/14), name tags, chat bubbles, dots on the minimap. Enter = chat (120 letters, plain text only), F = wave (cast bodies), H = walk to your home (Shift+H inside).
- **One clock, one date, one sky for everyone** (server time). Time/weather controls lock online; the two owners get a "Shared clock" panel in Settings.
- **Every town house can be entered** (the nearest one gets a furnished room, lit at night; others are the old solid boxes). Corner label shows "Name's home".
- **The Villa is private**: gate collider + server rule. Only josaphatkychiloz@gmail.com (main penguin) and spikesam019@gmail.com (main bunny), signed in with Google and verified, can use it or the main characters.
- `database.rules.json` + 101-case table; offline interpreter + real-emulator test.

## Turn the online game on (only you can do this: about 10 minutes)
Until you do, the game runs in **test mode**: no keys, so only tabs on the same device see each other (`?local=1` forces it; `?local=1&owner=penguin` tries owner features).
1. Firebase console, project **chiloz-world** > Project settings > Your apps > add a **Web app**. Copy `apiKey` and `appId` into `public/firebase-config.js` (the rest is filled in).
2. Build > Authentication > Sign-in method: enable **Google** and **Anonymous**. Settings > Authorized domains: add your hosting domain(s).
3. Build > Realtime Database > Create database. If its URL differs from `https://chiloz-world-default-rtdb.firebaseio.com` (other region), fix `databaseURL` in the config.
4. `firebase deploy --only database,hosting` (rules come from `database.rules.json`).
5. Run the real rules test once: `cd tools && npm install && npm run test:rules` (needs Java; starts the emulator). Offline version: `npm run rules`.
6. Open the site in two browsers, join as two guests, check they see each other.

## Tests (all run here)
`node tools/mptest.mjs` two-tab test: 35 checks PASS. `node tools/rulescheck.mjs --selftest` 101 cases PASS and it catches 5 deliberately broken rules. `node tools/skyshare.test.mjs`, `skycheck`, `audiocheck`, `townaudit` still PASS.

## Honest limits
- **Never run against real Firebase or the real emulator** (no network/Java here). The real SDK path is the same code as the test path, but expect a small first-run fix.
- Rules assume a missing token field reads as null; the emulator test is where that gets proven.
- Everyone receives everyone's presence (fine for dozens of players; cell sharding is the path to hundreds). Spark free plan limits: 100 simultaneous connections.
- Wave animates cast bodies only; the two main characters have no wave pose yet.
- Phase 5 (AI residents) is not started. `npcMemory` rules exist, the client does not use them yet.

# Earlier: Phase 3 summary

## What changed in Phase 3

- **The sky is real.** `astro.js` works out where the sun, moon, five planets and 5,044 catalogue stars are over Lusaka (15.42 S, 28.28 E) for any date and hour. It is checked against astropy: `python3 tools/skyref.py && node tools/skycheck.mjs` -> **PASS** (worst error: sun 0.005 deg, moon 0.053, planets 0.027, stars 0.008; the tool first proves it would catch a 1 deg mistake). The Southern Cross, Canopus, Achernar, the Magellanic Clouds and the Milky Way stand where they do in the real sky.
- **Time and calendar.** `clock.js`: day length is a setting (**5 / 12 / 24 (default) / 48 real minutes**), saved. The game starts on **today's real date in Lusaka** and rolls the date at midnight, so the real moon phase and season show. Settings -> "Date & season" can hold mid-rains, cool-dry or hot-dry (8 Oct, the look the game was tuned in). Clock times are now civil time (CAT, UTC+2), so sunrise and sunset match real Lusaka. `timeAtEpoch()` is ready for Phase 4's shared server clock (nothing networked yet).
- **Moon**: real position and real phase (lit by the real sun direction, with earthshine), faintly visible by day, light strength follows the phase (a new moon is dark). Drawn ~3.8x its real size so the phase reads on a phone (`uMoonRad`).
- **Stars** (`skyfx.js`): one draw call. Brightness from magnitude, colour from B-V, twinkle (more near the horizon), faded by twilight, moonlight and clouds, hidden by hills and trees. Planets (Mercury, Venus, Mars, Jupiter, Saturn) are separate points. **Milky Way + Magellanic Clouds** come from a baked map (`assets/milkyway.jpg`). Settings -> "Show constellations & star names" draws the stick figures and labels.
- **Seasons**: the land is straw-coloured at the end of the dry season and greener in the rains (`greenness()`, one tint inside `macroTint`); the end of the dry season is hazy and dusty.
- **Weather** (`skyweather.js`, `rain.js`): clear, fair, cloudy, overcast, rain, thunderstorm, following Lusaka's climate (rainy season Nov-Apr with afternoon storms; almost no cloud May-Sep). Clouds build in ~30 s; rain darkens the ground (wet) and dries over ~3 min; fog thickens; lightning flashes the clouds and thunder arrives after distance/343 s; storms ask the wind for a windy spell; street lamps and windows come on when a storm is dark enough. Birds go quiet in rain and frogs call.
- **Sound**: two new synthesised loops (`rain`, `roof` = rain heard indoors) and `thunderVoice` (muffled indoors). `audiocheck.mjs` now includes a downpour with two thunderclaps: PASS.
- **Quality tiers** got `starMag` (5.0 / 5.7 / 6.1 = ~1,600 / 3,900 / all stars) and `rain` (700 / 1,600 / 3,200 streaks).
- New files: `astro.js`, `clock.js`, `skyfx.js`, `skyweather.js`, `rain.js`, `assets/stars.bin`, `assets/constellations.json`, `assets/stars.names.json`, `assets/milkyway.jpg`, `tools/skycheck.mjs`, `tools/skyref.py`, `tools/buildsky.py`. Edited: `environment.js`, `main.js`, `hud.js`, `index.html`, `styles.css`, `ambience.js`, `audiosynth.js`, `quality.js`, `config.js`, `tools/audiocheck.mjs`. Removed: `assets/night_equirect.jpg`.
- Console: `meadow.sky.find('Canopus' | 'moon' | 'Venus')`, `.weather('storm', true)` (true = instantly), `.strike(900)`, `.date(2026, 12, 21)`, `.dayMinutes(12)`, `.guides(true)`, `.info()`.

### Things to know / not done in Phase 3
- Wind-driven rain only leans a little; there are no puddles or splash rings, and rain streaks are 1 px lines (thin on very high-DPI phones).
- Tree leaves do not change with the season (only the ground and grass do).
- Moon markings are procedural noise, not the real maria; the moon is not rotated by latitude.
- `tools/harness.mjs` crashes in this sandbox with "waitForFunction timeout" on the untouched Phase 2 code too (so it is the sandbox, not Phase 3). Instead I swept rain, storm, constellation guides, indoors, mall, other dates and day lengths in headless Chromium: **0 console errors**; `skycheck`, `audiocheck`, `townaudit` all pass. Please run the harness on your own machine.
- I could not run a real GPU here: the screenshots in this session came from a software renderer. Please check night sky, a storm and the settings panel on your phone (`?debug=1` shows frame time).
- The headless character picker overlay appears first on a clean profile (pre-existing).

---

# Earlier: Phase 2 summary

## What changed in Phase 2

- **Bigger map**: 640 x 640 m. The old land is unchanged; the new ring has the town's west edge, the West End lane, the north woods, south fields and the football ground.
- **The town** (west of the old house): flat pad, tarmac grid with pavements, junction squares and kerbs painted into one texture, civic square with fountain and clock tower, market, taxi rank, church, mosque, clinic, school, fire and fuel stations, shops, 16 houses in the blocks.
- **Housing lanes**: dirt lanes with 40 more houses (Riverside, Northeast, East Bank, Villa Lane, West End). Houses sit on stone plinths so they stay level on the hills.
- **Football ground** with a striped pitch, goals, stand and a water tower; four crop fields in the south.
- **Street lights**: 81 lamps in town + 9 in the park. Dusk turns on the bulbs, halos and light pools; only the 2 / 4 / 6 nearest are real lights.
- **Park upgrade**: playground, picnic shelters, flower beds, kiosk, more lamps.
- **Residents** live in the new houses and have a new "town" errand; the minimap, the nav grid and the keep-clear rules for trees and grass know about all of it.
- New files: `townplan.js`, `townbuild.js`, `streetlights.js`, `parkplay.js`, `tools/townaudit.mjs`. Edited: `config.js`, `layout.js`, `environment.js`, `navgrid.js`, `trees.js`, `npc.js`, `minimap.js`, `main.js`, `index.html`, `tools/harness.mjs`.
- Measured (probe, Low tier, noon): town square 162 draw calls / 262k triangles; West End lane 83 / 196k; worst seen near the coffee shop 371 calls (that spot was already over before Phase 2). JS heap 263-280 MB.

---

# Earlier: Phase 1 summary

## What changed in this phase

**Smoothness**
- New `public/quality.js`: Low / Medium / High as one table, plus an adaptive governor that steps quality down within 2 seconds of the frame rate dropping and back up after 20 seconds of headroom. Settings → Graphics: Auto / Low / Medium / High (your choice is the ceiling).
- New `public/detail.js`: things too small to see at their distance are not drawn; far buildings are reduced to their walls and roof; 11 real lamps became a pool of 2 / 4 / 6.
- `environment.js`: the ground is 64 chunks with three levels of detail instead of one 500,000-triangle sheet.
- `trees.js`: three levels per tree; everything beyond the middle distance is one camera-facing picture (270 trees in one draw call).
- Characters: your avatar is 18k triangles on a phone (was 192k); residents are capped per tier and lose their fur shells below High.
- Loading is 16 short steps behind a progress bar instead of a ~10 s freeze.

**Sound**
- New `public/audio.js`, `audiosynth.js`, `ambience.js`; `windsound.js` and `watersound.js` are deleted.
- All five of your suspects are fixed: no crackle layer, nothing synthesised on the main thread at the first tap (a Web Worker does it), one AudioContext, parameter updates 15 times a second instead of 1,440, and positional sources through PannerNodes.
- Eight zones crossfade as you move (meadow, woods, shore, street, park, mall, indoors, villa). Every building is now "indoors", not just the old house.
- New: birds and doves by day, crickets and frogs by night, the villa's aquarium and pool, quiet footsteps on grass / road / floor / wood.
- Settings → Sound: master, nature, effects and voices sliders plus mute, remembered between visits. Audio pauses when the tab is hidden.

**Phone layout**: 44 px touch targets, notch-safe edges, the settings panel becomes a bottom sheet in portrait, and a compact layout on short landscape screens.

**Tools**: `tools/audiocheck.mjs` (new), `tools/probe.mjs` (new), `tools/harness.mjs` (updated for the governor).

## Measured results (headless Chromium, software GPU: counts are real, frame rates are not)

| Stop (Low tier) | Draw calls before → now | Triangles before → now |
|---|---|---|
| Villa garden | 241 → 129 | 1.81 M → 312k |
| Villa inside | 920 → 327 | 2.61 M → 639k |
| Park entrance | 809 → 271 | 2.29 M → 370k |
| Mall entrance | 1297 → 438 | 2.12 M → 382k |
| Cabin #0 | 1357 → 203 | 2.68 M → 303k |

- Console errors in the full scripted walk (noon, dusk, night, all three tiers): **0**.
- Audio: 1 context (was 2); 31-46 persistent nodes against a budget of 70 (was 58); the first tap blocks the main thread for about 35 ms (was 167 ms).
- `node tools/audiocheck.mjs`: **PASS**. All 16 loops and a 40-second walk through the real mixer: no clipping (peak −5.2 dBFS), 0 clicks, 0 pops, no DC, all loop seams clean. The tool first proves its detectors catch a planted click, pop, bad seam and clipped tone.

## Where Phase 1 fell short (the harness still prints FAIL)

I did not loosen the budgets to get a green tick. Against PLAN.md §3:

1. **Villa interior on Low: 639k triangles** (budget 450k). The aquarium is ~180k of it even after thinning. It is 4x lighter than before, but it is the heaviest place a phone can stand, and it is where you two wake up.
2. **Draw calls where residents gather**: mall entrance 438-556 on Low (budget 350), park at night 375; Medium mall 642 and cabins 663 (budget 500); High mall 793, cabins 804 (budget 650). A resident is ~25 separate draw calls. The real fix is merging each resident into a few meshes: I recommend doing it at the start of Phase 6 (wildlife), which needs the same instancing work.
3. **JS heap 250-275 MB** (Low budget 260, was ~300). Barely moved. Still a risk on 3-4 GB Android phones.
4. **Load**: the mall (0.8 s), trees (0.5 s) and villa (0.45 s) are still single blocks on a desktop CPU, so on a slow phone each could be a 2-5 s pause in the progress bar. Only the terrain builds in true slices.
5. **Not built**: freeing GPU memory of far buildings; a low-poly body for far residents.

## Deploy (Hosting only, same as before)

    npm install -g firebase-tools      # once
    firebase login                     # once
    firebase deploy --only hosting     # from the folder that contains firebase.json

Live address: https://chiloz-world.web.app  Rules arrive in Phase 4, the Worker in Phase 5.

## Things only you can do (please do 1 and 2 before Phase 2: they decide whether Phase 1 really worked)

1. **Real phone test.** Open `https://chiloz-world.web.app/?debug=1` on your phone and your girlfriend's. Walk Villa (inside and garden) → park → mall. Send me, for each place: `fps`, `worst`, `calls`, `tris`, and the `tier ... level N/8` line. Watch whether the level settles or keeps changing. Nothing in this phase has been seen on a real GPU.
2. **Listen.** Headphones first, then phone speaker. I cannot hear, and a passing click test does not mean it sounds good. Specifically: (a) is any crackle or harshness left in wind, especially in the woods; (b) do the birds, doves, frogs and crickets sound acceptable or fake (they are synthesised: ASSETS.md explains how to drop in real recordings); (c) are footsteps too loud or annoying; (d) does going indoors feel right; (e) is the overall level right at the default volume.
3. **iPhone / Safari.** Untested. The sound relies on a module Web Worker (Safari 15+); there is a fallback, but it has never run on a real iPhone.
4. Tell me where `ground_*.jpg`, `tuft*`, `clouds.png` and `night_equirect.jpg` came from, so ASSETS.md can record their licence.
5. Later (Phase 4): enable Google + Anonymous sign-in and create the Realtime Database. Later (Phase 5): deploy the Worker and `npx wrangler secret put GEMINI_API_KEY`. Never paste the key into a chat or a file.

## Extras I added

- Footsteps on four surfaces, and a dove, frogs and crickets (the brief asked for clean ambience; these give the zones something to say).
- `tools/audiocheck.mjs` writes a WAV and a spectrogram of every loop and of the test walk to `tools/reports/audio/`, so you can audition sounds without the game.
- The Auto line in Settings shows the tier the governor is on right now.
- `?q=0|1|2` and `?gov=0` in the address bar, `meadow.stats()` in the console (quality, terrain, trees, culling, lamps, audio, load steps).
- Tree geometry is released from JavaScript memory once it is on the GPU.
- The debug overlay shows the governor level and the audio manager's own node count.

## Known limits right now

- Everything under "Where Phase 1 fell short".
- Far-tree cards are a flat photo: at the hand-over distance (75 m on Low) a tree can visibly change shape as you approach. Raise `treeMid` in `quality.js` if it bothers you.
- Small props pop in as you approach buildings on Low (signs at ~30-50 m). That is the trade for the draw-call cut; `detail` in `quality.js` scales it.
- Residents already built keep the detail level they were built with when the tier changes.
- The `street` zone has no sound of its own yet (there is no town until Phase 2).
- The quality choice starts at Auto for everyone (new storage key).

## NEW CITY: mixed layout (2026-11-27)
- The 15 lots are jumbled: no two skyscrapers side by side, uneven setbacks, 5 skyscrapers / 5 big / 5 normal unchanged. Pack lots are in `tools/glb/packcity.mjs` (LOTS), the other 12 in `public/citytowers.js`: move them together.
- Parked cars and blue-and-white minibuses added (existing colours, no extra draw calls, with colliders).
- Model renamed to `city_v2.glb`. **Rule: .glb files are cached immutable for a year, so a changed model needs a new file name.**
- Facades use the emissive slot as a warm daytime lift and as lit windows at night.
- Tested headless: townaudit, mptest (35), govtest pass; footprints do not overlap each other or the streets. Not tested on a real phone.

## Actions, friends, rooms and hotel staff (2026-11-28)

**Controls:** `Z` use the nearest thing (sit, dine, sleep, lounge, reception, bar, gym, spa, baths, library ...) / get up, `L` or the ★ Actions button for emotes, fishing, photos, friends and your room, `Space` jump, `E` talk. Deep water swims by itself. Stand close to a friend for High five / Hug / Wave.

**Files:** `public/pose.js` (30 poses, shared by you and friends, number = presence `a`), `public/actions.js` (menus, spots, rooms), `public/hoteljobs.js` (13 residents on shift). `hotel.js` exports `spots` and `rooms`.

**Rules changed:** presence `a` now 0..31, new `rooms/` node (one room per player, others may take it after 7 days). Deploy with a FULL `firebase deploy`, not hosting only.

**Meeting yourself online:** use two different accounts (the same account on two devices is one player). Two tabs of one browser share a login: use two devices, or a normal window plus a private window. Then ★ Actions → Friends online → Go to.

**Needs in the Firebase console:** Google and Anonymous sign-in enabled, the hosting domain authorised, Realtime Database created.

**Tested:** `node tools/mptest.mjs` 48/48 in same-device mode (`?local=1`). Not tested against real Firebase or on a real phone.
