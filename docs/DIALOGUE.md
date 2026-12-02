# NPC Dialogue and Interactions (Gameplay Phase 2)

Files: `public/dialogue.js` (engine, relationships, topics), `public/dialoguedata.js` (content: places, facts, rumours, jokes, compliments),
`public/talk.js` (conversation sheet, extended with hooks), `public/interactworld.js` (resident actions), test `tools/dialoguetest.mjs`.
The free-text AI chat from Phase 5 is untouched: typing in the box still goes to the Worker, or to the built-in lines when it cannot.

## What the player gets
* **Talk** (E) opens the sheet with choices: **Ask…** (the town, news, how is work, where is…?, seen anything shiny?), **Chat…** (compliment, joke, walk with me, see you around) and, when a later phase registers them, **Favour…** and **Shop…**. Choices answer instantly, in character, and cost no AI quota.
* **Where is…?** gives real directions from where you stand: compass direction, metres, walking time and a hint, for 9 places (KOPALA, FIN TOWER, Mini Town, mall, coffee shop, hotel and beach, football pitch, Villa, mountain).
* **Greet** (Shift+E, or tap) is a quick wave and a line without opening the sheet. Wave is still there as a third, tap-only action.
* **Relationships**: Stranger (0) -> Acquaintance (10) -> Friend (30) -> Close friend (60). Opening a chat and greeting give +1 a day, a compliment +3, a joke +1 to +3 (once a day each). Cap: 8 points per resident per real day, so it cannot be farmed. The header shows hearts and the level. Friends remember you ("Muli shani, Josaphat!") and mention the last topic. "Walk with me" needs Acquaintance; "Seen anything shiny?" needs Friend and tells you where the nearest uncollected Kopala Journal coin glints.
* Saved per signed-in player in this browser (`chilozworld.rel.v1`). Not synced between devices yet.

## How later phases plug in (no edits to dialogue.js)
```js
dialogue.topics.add({ id: 'buy-bread', group: 'shop', label: 'Buy bread (K8)', minLevel: 0,
  when: ctx => ctx.npc.job === 'Barista',           // ctx: npc info, rel, level, player, world, services, day
  run: ctx => ({ say: 'Fresh this morning!', mood: 'happy', gain: 1 }) });   // also: action ('follow_player', 'wave', 'go_mall'), flag, close
dialogue.on('topic' | 'level' | 'greet' | 'open' | 'close', e => ...);       // quests count "talked to X", "3 friends"
dialogue.friends(); dialogue.level(npcId); dialogue.rels.get(npcId)          // read affinity (rewards, quest gates)
```
* Phase 3: register `services.inventory` (the built-in **Give a gift** topic appears; implement `giveGift(ctx)`) and add `shop` topics. Use `I.gate()` for "not enough kwacha".
* Phase 4: register `services.quests.offerFor(ctx)` (the **Favour…** group appears) and listen to `topic` / `level` events for progress. `services.quests.nearestCoin` already feeds "Seen anything shiny?".

## Not done / honest limits
* Content is a first pass: 6 town facts, 6 rumours, 7 jokes, 9 places, 3 personality styles of compliment. More lines can be added to `dialoguedata.js` without touching code.
* Relationships are local to the device (no database rule was changed); NPC memory of the chat itself still syncs as before.
* No per-NPC scripted story arcs yet; those belong to Phase 4 quests.
