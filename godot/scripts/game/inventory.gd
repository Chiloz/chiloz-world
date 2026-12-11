class_name Inventory
extends RefCounted
## The wallet (kwacha) and the bag. Port of public/inventory.js with the same rules:
## 24 kinds of item, 99 per stack, K999,999 cap, every load rebuilt field by field (never trust a save file).
## Emits `changed(ev, data)` for ev in money | add | remove | buy | sell | use | gift; quests count on these.

signal changed(ev: String, data: Dictionary)

const FILE := "inventory"

var k := 0
var bag := {}
var stats := {"earned": 0, "spent": 0, "sold": 0, "bought": 0}


func _init() -> void:
	load_slot()


func load_slot() -> void:
	k = 0
	bag = {}
	stats = {"earned": 0, "spent": 0, "sold": 0, "bought": 0}
	var j = GameData.load_save(FILE)
	if typeof(j) != TYPE_DICTIONARY or int(j.get("v", 0)) != 1:
		return
	k = GameData.clampi_safe(j.get("k"), 0, int(GameData.D.money_max))
	for f in stats:
		stats[f] = GameData.clampi_safe(j.get(f), 0, 1000000000)
	var b = j.get("bag")
	if typeof(b) == TYPE_DICTIONARY:
		for id in b:
			if GameData.items.has(id) and bag.size() < int(GameData.D.bag_slots):
				var n := GameData.clampi_safe(b[id], 0, int(GameData.D.stack_max))
				if n > 0:
					bag[id] = n


func save() -> void:
	var o := {"v": 1, "k": k, "bag": bag, "migrated": 1}
	o.merge(stats)
	GameData.write_save(FILE, o)


func _emit(ev: String, d: Dictionary) -> void:
	changed.emit(ev, d)


# ------------------------------------------------------------------ money
func balance() -> int:
	return k


func can(n: int) -> bool:
	return n >= 0 and k >= n


func add_money(n: int, why := "") -> int:
	n = clampi(n, 0, int(GameData.D.money_max))
	if n == 0:
		return k
	var before := k
	k = mini(int(GameData.D.money_max), k + n)
	stats.earned += k - before
	save()
	_emit("money", {"balance": k, "delta": k - before, "why": why})
	return k


func spend(n: int, why := "") -> bool:
	n = clampi(n, 0, int(GameData.D.money_max))
	if n > k:
		return false
	if n == 0:
		return true
	k -= n
	stats.spent += n
	save()
	_emit("money", {"balance": k, "delta": -n, "why": why})
	return true


# ------------------------------------------------------------------ bag
func count(id: String) -> int:
	return int(bag.get(id, 0))


func has(id: String, n := 1) -> bool:
	return count(id) >= n


func kinds() -> int:
	return bag.size()


## how many more of `id` fit (a new kind needs a free slot; a stack stops at 99)
func room(id: String, n := 1) -> int:
	if not GameData.items.has(id):
		return 0
	var have := count(id)
	if have == 0 and bag.size() >= int(GameData.D.bag_slots):
		return 0
	return maxi(0, mini(n, int(GameData.D.stack_max) - have))


func add(id: String, n := 1) -> int:
	n = clampi(n, 0, int(GameData.D.stack_max))
	var fit := room(id, n)
	if fit <= 0:
		return 0
	bag[id] = count(id) + fit
	save()
	_emit("add", {"id": id, "n": fit, "total": bag[id]})
	return fit


func remove(id: String, n := 1) -> bool:
	if n <= 0 or count(id) < n:
		return false
	bag[id] = count(id) - n
	if bag[id] <= 0:
		bag.erase(id)
	save()
	_emit("remove", {"id": id, "n": n, "total": count(id)})
	return true


## [{id, n, item}] sorted by kind, then name (like the web bag)
func list() -> Array:
	var out := []
	for id in bag:
		out.append({"id": id, "n": bag[id], "item": GameData.item(id)})
	out.sort_custom(func(a, b):
		if a.item.kind != b.item.kind:
			return String(a.item.kind) < String(b.item.kind)
		return String(a.item.name) < String(b.item.name))
	return out


func count_kind(kind: String) -> int:
	var n := 0
	for id in bag:
		if String(GameData.item(id).get("kind", "")) == kind:
			n += int(bag[id])
	return n


# ------------------------------------------------------------------ trading
func buy(shop: Dictionary, id: String, n := 1) -> Dictionary:
	var it := GameData.item(id)
	n = clampi(n, 1, int(GameData.D.stack_max))
	if it.is_empty() or int(it.get("buy", 0)) <= 0 or not (shop.get("stock", []) as Array).has(id):
		return {"ok": false, "reason": "They do not sell that."}
	var cost := int(it.buy) * n
	if not can(cost):
		return {"ok": false, "reason": "You need K%d (you have K%d)." % [cost, k]}
	if room(id, n) < n:
		return {"ok": false, "reason": ("You cannot carry more than %d of those." % int(GameData.D.stack_max)) if has(id) else "Your bag is full."}
	spend(cost, "buy:" + id)
	add(id, n)
	stats.bought += n
	save()
	_emit("buy", {"id": id, "n": n, "cost": cost, "shop": shop.get("name", "")})
	return {"ok": true, "id": id, "n": n, "cost": cost}


static func sell_price(id: String, bonus := 1.0) -> int:
	return maxi(0, int(floor(float(GameData.item(id).get("sell", 0)) * bonus)))


static func shop_buys(shop: Dictionary, id: String) -> bool:
	var it := GameData.item(id)
	if it.is_empty() or int(it.get("sell", 0)) <= 0 or not shop.has("buys"):
		return false
	return (shop.buys as Array).has(it.kind) or (shop.buys as Array).has(id)


func sell(shop: Dictionary, id: String, n := 1, bonus := 1.0) -> Dictionary:
	n = clampi(n, 1, int(GameData.D.stack_max))
	if not shop_buys(shop, id):
		return {"ok": false, "reason": "They are not buying that."}
	if not has(id, n):
		return {"ok": false, "reason": "You do not have that many."}
	var gain := sell_price(id, bonus) * n
	remove(id, n)
	add_money(gain, "sell:" + id)
	stats.sold += n
	save()
	_emit("sell", {"id": id, "n": n, "gain": gain})
	return {"ok": true, "id": id, "n": n, "gain": gain}


## eat / drink: takes one and returns its `use` ({pose, secs, msg})
func consume(id: String) -> Dictionary:
	var it := GameData.item(id)
	if not it.has("use"):
		return {"ok": false, "reason": "You cannot use that. Maybe give it to a friend?"}
	if not remove(id, 1):
		return {"ok": false, "reason": "You do not have one."}
	_emit("use", {"id": id, "n": 1})
	return {"ok": true, "id": id, "use": it.use}


## the gift a resident would like most: best gift value first, then the cheapest (keep the good stuff)
func gift_choice() -> String:
	var best := ""
	var bg := -1
	var bb := 0
	for e in list():
		var g := int(e.item.get("gift", 0))
		var b := int(e.item.get("buy", 0))
		if g > 0 and (g > bg or (g == bg and b < bb)):
			best = e.id
			bg = g
			bb = b
	return best


func gift(id: String) -> Dictionary:
	var it := GameData.item(id)
	if int(it.get("gift", 0)) <= 0:
		return {"ok": false, "reason": "That is not a gift."}
	if not remove(id, 1):
		return {"ok": false, "reason": "You do not have one."}
	_emit("gift", {"id": id, "gift": int(it.gift), "n": 1})
	return {"ok": true, "id": id, "gift": int(it.gift)}
