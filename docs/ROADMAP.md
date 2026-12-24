# Chiloz World — the big plan to 1.0 (25 Dec 2026) and beyond

Agreed with Josaphat in chat on 2026-12-20. **Rule: when a phase is done (tested, pushed, published as a patch), go
straight to the next one. Don't wait.** Tick phases here as they land, with the commit hash.

Two kinds of shift:
- **Night shift = Claude in the cloud (chat).** Can't download from asset sites (Kenney, Quaternius, itch, Sketchfab),
  but can reach GitHub and the npm/pip registries. Does code, tools, tests, and anything built from assets already in the repo.
- **Day shift = Claude Code on Josaphat's laptop.** Needs his data. Downloads assets and addons, then wires them in.

Performance rule for every phase: the game runs at 7–12 fps on his laptop. Everything new stays inside a
"sim bubble" (full life within ~60 m, frozen or faked further out) and big new areas load only when you are near
(like the floating islands). Every new effect gets a Settings toggle.

## His 17-point list (2026-12-20)
1 roads not aligned · 2 doors mismatched · 3 feet sink into the land · 4 characters walk through each other ·
5 clouds look thrown in the sky (make them blend with the sky clouds, cloud families when cloudy) ·
6 mountain not impressive (road and tunnel detached; real mountain, no fixed road) · 7 buildings need furniture ·
8 more expensive villas and houses · 9 city people date, kiss, play, buy coffee for a friend, argue, fight ·
10 a real mall (assets may be downloaded) · 11 a story · 12 hidden underwater cities, lost buildings, ship, caves,
mermaids, sea creatures · 13 more races (penguins, bunnies, mini humans + more he downloads) ·
14 sharks attack and hurt; eat to heal; killed = respawn somewhere · 15 moving cars · 16 real challenges ·
17 voices (cheap, no big Gemini bill)

## NIGHT SHIFT (cloud Claude, no downloads)
- [x] **N1 World Auditor + fixes** (done 2026-12-20, see HANDOFF; ZFIGHT around the hotel grounds left for the 24 Dec audit pass) (#1–4): `--audit` walks the map and reports ground/collision mismatches
      (feet sinking), road problems, door problems, floating/buried things, with screenshots; then fix them.
      Character capsules so nobody walks through anybody.
- [x] **N2 Cloud families** (done 2026-12-20, v1) (#5): Airie's 3D clouds grouped in families, coloured from the sky every frame,
      count driven by the weather (few on clear days, a ceiling when cloudy, low and dark in rain).
- [x] **N3 Health, hunger, shark bites, respawn** (done 2026-12-20) (#14): health + hunger bars, eating heals, sharks circle then bite,
      death = wake at the hospital/nearest beach minus a small kwacha fee.
- [x] **N4 Voices v1** (done 2026-12-20) (#17): "babble" voices synthesised in code, a pitch/timbre per race, angry/happy/sad moods.
- [x] **N5 Kopala social life** (done 2026-12-20) (#9): city/town residents pair up: coffee treats (real kwacha at the coffee shop),
      dates, cartoon kiss, play, arguments, cartoon scuffles; relationships remembered (isle_social.gd is the model).
- [x] **N6 Moving cars** (done 2026-12-20) (#15): cars drive the road network, stop at junctions/for the player; cheap far away.
- [x] **N7 Challenges v1 + Story Chapter 1 "The Broken Crown"** (done 2026-12-20) (#16, #11).

## DAY SHIFT (Claude Code on the laptop, needs internet) — ready-to-paste prompt: docs/DAYSHIFT_PROMPT.md
- [ ] **D1 Real mountain** (#6): Terrain3D addon (TokisanGames, MIT), sculpted mountain, trails in the ground texture,
      tunnel cut into the rock; caves/waterfall/lake re-seated.
- [ ] **D2 Furniture + mall kits** (#7, #10): Kenney Furniture Kit, food/shop packs (CC0). Confirm size before download.
- [ ] **D3 Sea pack** (#12): mermaid, sea creatures (rays, turtles, jellyfish, whale, angler), shipwreck, ruins.
- [ ] **D4 Piper TTS** (#17): offline voice engine, pre-record story + shopkeeper lines to .ogg.
- [x] **D5 New races** (#13): 26 own species, the workers of JOKACHI TOWER (2026-12-24, scripts/staff).

## EXTRA NIGHT-SHIFT WORK (no downloads needed)
- [x] Story Chapter 2 "The Deep Shard" + the wreck of the Mweru Queen (2026-12-20)
- [x] House interiors with the web furniture pack (2026-12-20; more rooms/buildings next)
- [x] N8 Kopala Heights: 6 modern villas with pools, working doors, a road + loop (2026-12-20)
- [x] Kopala Stadium replaces the football pitch (Sonnet + cloud Claude, 2026-12-22, `--stadiumtest`)
- [x] Villa kit (58 parts) + the white villa on Kopala Heights No. 4 (Sonnet + cloud Claude, 2026-12-22, `--villatest`)
- [x] Master plan: new roads, Heights on hills by the Villa, West End, stadium forecourt (2026-12-22, `--roadstest`)
- [x] Traffic with a purpose, rain shelter (`--lifetest2`), Chiloz Tower interior (`--fintest`)
- [x] All six villas of Kopala Heights from the kit: 2 lodges, courtyard house, Mansion 01, bridge house (2026-12-22, `--villatest`)
- [x] JOKACHI TOWER furnished: 26 levels, each with its own job, people at work (2026-12-22, `--towertest`)
- [x] Mini houses: 48 gardens with fences, gates, paths, washing lines, vegetables, carports (2026-12-22, `--yardstest`)
- [x] Own road assets: road kit, new roads and streets, 2 roundabouts, street furniture, 214 jacarandas (2026-12-22, `--roadstest`)
- [ ] Villas that deserve the name: downloaded villa models + Airie references (in progress)
- [x] Story chapters 3 (sky isle) + 4 (inside the Crystal Throat, a real cave to walk) (2026-12-20). Chapter 5 = the
      mall vault (comes with the new mall, D2); then the finale (Josaphat writes the message to Corin).
- [x] Old Kopala, the sunken city you can swim into (2026-12-20). Mermaids + more sea creatures still need D3 models.

## THEN (cloud Claude, using what the day shift downloaded)
- 21–22 Dec: interiors/furniture (#7), rich district villas (#8), mall build (#10)
- 22–23 Dec: underwater city + sea caves (#12), race cultures/districts (#13), story chapters 2–3
- 24 Dec: full `--audit` + polish -> **release 1.0**
- January: the rest as patches (more chapters, mall floors, more races, Merfolk town, events)

## Story: "The Broken Crown" (the gold crown of the CHILOZ WORLD logo)
The crown that kept Kopala's sky and sea in balance shattered; pieces fell into the Crystal Throat (cave 1), the
sunken city, a floating isle, the mountain summit and the mall vault. One chapter per piece. The finale chamber opens
a personal message from Josaphat to Corin (he writes it; we build the chamber).
