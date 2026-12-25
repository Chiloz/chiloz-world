# Riverdale Mall, open for business (2026-12-26, cloud Claude)

Josaphat, Christmas night: "i need the mall to be fully functional like a real mall".

## What was wrong
- **The app had an empty hall.** `exportworld.mjs` skips hidden things, and the web mall hides its shop floors while you are far away. The 29 shops were prompts on a bare floor.
- **Walled-in doors, on the web as well.** The concourse is 72 m wide, the corner shops reach 100 m, and a door in the middle of a corner shop opened into the neighbour's wall:
  Penguin Cafe, Book Nook, the restrooms on all three floors, the inner doors of Shoprite and Hungry Lion. Fixed in `public/malldata.js` / `mall.js` (`doorAt`, faces, a 5 m corridor to
  the restrooms; Toy Kingdom and Screen 1 are 5 m shorter). Cinema seats faced away from the screen (`mallstores.js`). **The live web game gets these with the next hosting deploy.**

## Files
| | |
|---|---|
| `tools/godot/exportmall.mjs` | web mall -> `godot/world/mall/level0..2.glb` + `plan.json` (shops, doors, solid boxes, escalators). `THREE_PATH=/folder/node_modules/ node tools/godot/exportmall.mjs`, then `--import` |
| `godot/data/mall.json` | stock of every shop, 37 new things to buy, staff, all the lines. Edit freely |
| `godot/scripts/world/mall.gd` | building, doors, escalators, basket and tills, seats, directory, announcements, routes (`way_all`) |
| `godot/scripts/world/mall_people.gd` | staff, shoppers, Father Christmas (as long as xmas.gd runs) |
| `godot/scripts/world/mall_cinema.gd` | tickets, two screens, three drawn films |
| `godot/scripts/world/mall_arcade.gd` | Kapenta Catch, claw machine |
| `tools/godot/makemallmusic.py` | the music (made from nothing, no licence) |

## How it plays
Shelf: E takes the thing in front of you. Till: E pays. Out without paying: alarm, 8 seconds, then the guard takes the basket back. Order at a counter, sit (E), eat from the bag.
Prizes (arcade, claw, wish) once a day. Settings > Atmosphere: "Shoppers in Riverdale Mall".
The floors load within 105 m and go beyond 170 m. The staff of the floor you are on move; of the others only food court and kiosks are drawn.

## Tests
`godot --headless --fixed-fps 60 --path godot -- --malltest --noupdate --offline` (57 checks). Pictures: `--photos=list.json --mallphotos` (`"here": 1`, `"film": [n, second]`).

## Not done / not checked
- Real fps on a real graphics card, the sound by ear, phones, a second player at the same time (sitting is sent as "sit").
- The street doors of the four front shops stay shut: the shops' back walls and fridges stand behind them.
- You see other players' position on the escalator, not that they are carried.
