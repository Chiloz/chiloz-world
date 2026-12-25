# Riverdale Mall and the shopkeepers (2026-12-25)

Asked by Josaphat: "is the mall fully furnished… we need attendants / shop keepers… fill up buildings which have no things inside". The mall had four bare floors. A scan of
every enterable building (`--mallscan`) found no other empty one, but the market square had no stalls either.

- `scripts/world/mall.gd`: 29 shops, food court (4 kitchens), cinema, arcade, car showroom, information desk, seats, plants, rails, boards; market stalls.
  Built one place a frame within 38 m, freed beyond 90 m. A shop is up to five MultiMeshes (box, tube, ball, glow, glass). Only five real lamps, lent to the nearest shops.
- `scripts/life/keepers.gd`: everybody behind a counter. They exist within 34 m, greet once per 75 s, thank you when you buy (`gameui.gd _buy` -> `sold()`).
  Also The Daily Cup (Chileshe), the hotel gift shop (Mutale), five market sellers. The hotel bar and restaurant already had staff.
- You buy at the counter, not at the door: `shop_sites` positions are moved at start-up. Job deliveries and social.gd read the same list.
- Escalators: each has a lane up (south side, +z) and a lane down. `player.carry` adds the lane's speed to your walk.
- Inside, four shops have our own names: Kopala Fresh, Burger Bwalya, Copper Cup Coffee, The Golden Wing. The brand pictures painted on the OUTSIDE of the mall are unchanged.
- No downloaded assets: goods are drawn from boxes/tubes/balls, furniture is the existing villa kit, cars are the traffic pack, people are the 62 characters.
- Test: `--malltest` (21 checks: overlaps, every counter reachable on foot, a keeper everywhere, buying, escalators, unloading). Pictures: `--photos=list.json` (`"lift": -1` keeps the player on the floor of the shot, so keepers appear).
- Not for sale / not playable: the cars, the arcade machines and the film are to look at.
