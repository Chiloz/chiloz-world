# Inventory and Money (Gameplay Phase 3)

Files: `public/inventory.js` (wallet + bag, pure logic), `public/inventorydata.js` (every item and shop), `public/shops.js` (bag panel, shop panel, gates, resident topics, fishing),
`public/shopsites.js` (where the shops are), tests `tools/inventorytest.mjs` (60 checks, Node) and `tools/economytest.mjs` (36 checks, real game in headless Chromium).

## What the player gets
* **Wallet** in kwacha. Coins (K5), errands (Kopala Journal), fishing and selling pay in; shops pay out. The journal chip and the bag chip show the same balance.
* **Bag** (Tab, or the 🎒 chip, which also works on phones): 24 kinds of item, 99 per stack. Eat / Drink plays the pose, Drop throws one away. Gifts are given through a resident.
* **Shops**: every mall shop with a counter (29 of 37; cinema, food court, arcade and restrooms are left out) opens its shop panel from a prompt at the shop door. The Mini Town market stalls sell produce and **buy your fish, mangoes and corn**.
  The hotel gift shop, bar, restaurant and the Daily Cup used to hand out free drinks; they now cost kwacha and still play the eating/drinking pose on the spot ("Just sit" is kept at tables).
* **Residents** (Talk → Shop…): the bartender and pool waiter sell drinks, the waiter and head chef sell meals, the gardener sells flowers, the receptionist sells souvenirs.
  The head chef also buys fish at +25 %. **Give a gift** (built-in Phase 2 topic) hands over the best gift in your bag: +1 to +4 relationship points, once per resident per day (the Phase 2 daily cap of 8 still applies).
* **Fishing**: what you catch goes into the bag (kapenta K6, catfish K15, bream K18, tiger fish K32, squeaker K10, an old flip-flop K1).
* Economy: a coffee is K18 (4 coins), a restaurant meal K40-55, gifts K10-600. A full day of coins is about K360.

## How it works
`createInventory({ getSlot, takeLegacy })` keeps `{ k, bag }` per signed-in player in `localStorage` (`chilozworld.inv.v1.<uid>`). Every load rebuilds the data field by field: unknown items, negative or huge numbers, and more than 24 kinds are dropped or clamped.
The old Kopala Journal kept its own kwacha; it now pays into `inventory.money`, and the first load moves any old journal kwacha over exactly once (`quests.takeLegacy`, retried if the journal is not ready yet).
`createEconomy` (shops.js) registers the shop interactables, the paid-hotspot routing (`services.shops.useSpot`, called by `interactworld.js` before `actions.useSpot`), the `I.gate`, the dialogue topics and the fishing hook (`actions.setOnCatch`).

## How Phase 4 (Quests and Exploration) plugs in
```js
I.services.money.add(50, 'quest:ravi')            // reward;  .spend(n) / .can(n) / .balance()
I.services.inventory.bag.add('flowers', 2)        // reward items; .has(id, n) / .count(id) / .remove(id, n)
I.services.inventory.on('buy' | 'sell' | 'add' | 'remove' | 'use' | 'gift' | 'money', e => ...)   // "buy 3 coffees", "sell 5 fish", "give a gift to a friend", "earn K500"
action.meta = { price: 20 }                       // I.gate refuses an action you cannot pay for (shown as a toast)
action.meta = { requires: 'ring' }                // ...or one that needs an item you do not hold
dialogue.topics.add({ group: 'favour', ... })     // a quest hand-in can call inventory.bag.remove / money.add inside run()
```
New items and shops are data only: add them to `ITEMS` / `SHOPS` in `inventorydata.js` (a new shop id also needs a place: `shopsites.js` for a world spot, `JOB_SHOP` for a resident).
Coins are still the Phase 7 mesh in `quests.js`; they pay `COIN_K` straight into the wallet. Turning them (or world pickups) into `Pick up` interactables is a Phase 4 choice.

## Not done / honest limits
* The wallet and bag live on the device, like the journal and relationships. They are not synced between devices and a determined player can edit their own browser storage. Syncing needs a database rule and a server-checked ledger; that is a separate step and it must come before any player-to-player trading.
* No player-to-player trading, no selling items back except fish/produce, no prices that change with the day, no shop opening hours.
* Reception (room booking) is still free; the arcade, cinema and food court are not shoppable yet.
* Items are icons in lists only: nothing is carried in the avatar's hands and there are no world pickups yet.
* Tested in a headless browser, not on a real phone. The bag chip sits above the journal chip at the bottom left; check it does not collide with the Actions button on small phones.
