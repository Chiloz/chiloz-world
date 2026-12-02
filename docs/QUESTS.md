# Quests and Exploration (Gameplay Phase 4)

Files: `public/questengine.js` (quest log + Atlas, pure logic), `public/questdata.js` (all content), `public/questworld.js` (connects it to the world, draws the tabs and tracker),
`public/quests.js` (Kopala Journal, now with tabs and an event hook), tests `tools/questtest.mjs` (74 checks, Node) and `tools/questworldtest.mjs` (39 checks, real game in headless Chromium).

## What the player gets
* **Explorer's Atlas** (journal tab **Atlas**): 34 entries. 21 landmarks are discovered by walking up to them (KOPALA, FIN TOWER, Mini Town, mall, pitch, coffee shop, hotel, old house, Villa, park, cabins, river source, the Hollow, the foot of the trail, the three cave mouths, halfway up, the mountain lake, the waterfall, the summit), plus 13 cave rooms found by entering them (4 + 4 + 4 + the hidden grotto behind the falls). Each pays kwacha once (K10-K120; some also an item), shows a line of lore, and the Atlas hides what you have not found as "???". All rooms of one cave pay a bonus.
* **Explorer rank**: Newcomer, Wanderer (4 entries), Local (10), Explorer (18), Pathfinder (26), Kopala Legend (34). Each rank pays kwacha, some also an item.
* **Favours**: every resident has one personal favour a day. Talk, then **Favour… → Anything I can help with?** (needs Acquaintance). The favour rotates through five kinds by resident and round: bring an item (K = price x 1.5 + 10), visit a place (K30), bring fish (K20 each), collect gold coins (K8 each), greet two other residents (K25).
* **Stories**: 11 authored quests from the hotel staff, offered through the same menu once you know them well enough (Doorman, Receptionist, Head chef, Gardener, Spa therapist, Lifeguard, Gym trainer, Butler, Pool waiter). They chain: Welcome to Samfya -> The Kopala Tour; People Person -> The Grand Tour. Rewards are kwacha plus items (crystal, Explorer's map, Summit pin, Lucky coin, flowers, a chikanda platter, a candle).
* **Quest log** (journal tab **Quests**, key Q or the coin chip): up to 6 active quests with steps, progress, reward, Track and Drop (two taps). A **tracker** pill (bottom left, tap to open the log) shows the tracked quest, its next step and, for visit steps, direction and distance. It turns green when the quest is ready to hand in.
* **Hand-in**: go back to the giver, Favour… -> Anything I can help with?. The items leave the bag, the kwacha and reward items arrive, relationship points are added. A full bag refuses the hand-in without taking anything.
* **Hints**: Ask… -> **Anything worth seeing?** points to the nearest undiscovered landmark: only the region for a Stranger, the compass direction for an Acquaintance, direction and distance for a Friend.

## How it works
Events come in, steps tick, `ready` fires, the giver pays.
| Source | Becomes |
|---|---|
| `inventory.on('add')` of a fish | `count fish` (and `have` steps follow the bag through `syncBag`) |
| `inventory.on('buy' / 'sell' / 'gift' / 'use')` | `count` of that name |
| `quests.hooks` (journal) | `count coin / swim / dance / sit / wave` |
| `dialogue.on('open' / 'greet')` | `talk` with the resident's slug id and job |
| `dialogue.friends()` | `friends` |
| position every 0.4 s, `under.info()` | `visit` and `discover` (Atlas) |

Step types: `visit`, `talk` (job / resident, unique, not), `friends`, `discover` (kind land / cave), `count`, `have` (item or kind, consume). A quest keeps a snapshot of its own definition, so generated favours need no regeneration. Resident ids are the name slug (`talk.idOf`), not `agent.id` (just a list index).
Saved per signed-in player in this browser: `chilozworld.quest.v1.<uid>`; every load rebuilds the data field by field (unknown step types, huge numbers, long text, junk item ids are clamped or dropped).

## How to add content (data only)
* A landmark: one line in `LANDMARKS` (`id, region, name, x, z, r, k, lore`, optional `item`, `minY`).
* A story: one entry in `STORIES` (`giver` = hotel job title, `minLevel`, `requires`, `steps`, `reward`). The test checks the giver, steps, items and prerequisites exist.
* A new favour kind: a branch in `favourFor`. A new item: `ITEMS` in `inventorydata.js`.
* A new event source: call `questWorld.log.event('count', { ev, n })` (add the event name to `EVENTS` in `questengine.js`).

## How later phases plug in
`questWorld.log.on('complete' | 'step' | 'ready' | 'accept' | ...)` for achievements; `questWorld.log.event(...)` from any new system (houses, jobs, trading); `questWorld.log.accept(def)` for quests from a sign, a letter or a billboard (not only residents).

## Not done / honest limits
* Quest and Atlas progress, like the wallet, is device-local: no sync, no leaderboard, and a determined player can edit their own browser storage. Do not attach anything with real value to it until there is a server-checked ledger.
* Quests come from residents only. No signs, notice boards, timed quests or group quests yet. Landmarks have no world marker (no minimap pin, no beam): the tracker's direction and distance is the only guide.
* Staff who are "on shift" give their story at their post; if a quest giver is not on the nav grid the tracker still shows direction to the resident's current position, not a route.
* Only a few resident reactions to finishing quests exist (thanks line, affinity); no per-resident story arcs yet.
* Tested in a headless browser, not on a real phone. The tracker sits above the bag chip at the bottom left; check it does not collide with other UI on small phones.
