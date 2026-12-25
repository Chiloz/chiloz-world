extends RefCounted
## 2026-12-24 WHERE SOMEBODY IS (job 2, "Anywhere I am, anyone can find me when they join me"): turns a position (and the ship somebody
## stands on) into a place: {kind, name, id, private}. Used for the "Online now" list and by friends.gd to load the place before you
## are put down there. Everybody works it out from the position alone, so nothing extra is sent and older versions of the app count too.

const Finale := preload("res://scripts/game/finale.gd")
const Vault := preload("res://scripts/world/crown_vault.gd")
const Below := preload("res://scripts/world/oceanarium_below.gd")

var main: Node


func _init(m: Node) -> void:
	main = m


## the ship called id on the wire: one of the six liners, or sail0 / sail1 = The Penguin / The Bunny
func ship(id: String) -> Node3D:
	if id == "":
		return null
	if id.begins_with("sail"):
		var i := int(id.trim_prefix("sail"))
		return main.sea.ships[i] if main.sea and i < main.sea.ships.size() else null
	return main.fleet.ships.get(id) if main.fleet else null


## which ship p stands on: ["queen", node], or ["", null]
func ship_at(p: Vector3) -> Array:
	if main.fleet:
		var L: Node3D = main.fleet.on
		if L and (L.manual or L.aboard(p)):
			return [L.id, L]
	if main.sea:
		for i in main.sea.ships.size():
			var s: Node3D = main.sea.ships[i]
			if s.piloting or s.has_on_deck(p):
				return ["sail%d" % i, s]
	return ["", null]


func private(p: Vector3) -> bool:
	if in_vault(p) or p.distance_to(Finale.BAL) < 9.0:                    # the end of the story: nobody walks in on it
		return true
	if main._in_villa(p.x, p.z):
		return true
	return _tower_level(p) == main.tower.OWNERS_LEVEL


func in_vault(p: Vector3) -> bool:
	return p.y > Vault.POCKET.y - 60.0 and Vector2(p.x - Vault.POCKET.x, p.z - Vault.POCKET.z).length() < 200.0


func _tower_level(p: Vector3) -> int:
	var t: Node3D = main.tower
	var q: Vector3 = p - t.base
	if Vector2(q.x, q.z).length() > 28.0 or q.y < -1.0 or q.y > 125.0:
		return -1
	var best := 0
	for n in range(0, t.ROOF + 1):
		if q.y > t.elev_of(n) - 0.8:
			best = n
	return best


func of(p: Vector3, ship_id := "") -> Dictionary:
	var o := _of(p, ship_id)
	o.private = private(p)
	if o.private and Net.user.get("owner", "") == "":
		return {"kind": "private", "id": "", "name": "in a private place", "private": true}
	return o


func _of(p: Vector3, ship_id: String) -> Dictionary:
	var S := ship(ship_id)
	if S:
		return {"kind": "sail" if ship_id.begins_with("sail") else "liner", "id": ship_id, "name": "aboard %s" % (("the " if not S.ship_name.begins_with("The ") else "") + S.ship_name), "private": false}
	# rooms that stand high above the world
	if main.homes and p.y > main.homes.POCKET_Y - 25.0 and p.y < main.homes.POCKET_Y + 60.0:
		var best := {}
		var bd := 14.0
		for h in main.homes.homes:
			var d := Vector2(p.x - float(h.box.x), p.z - float(h.box.z)).length()
			if d < bd:
				bd = d
				best = h
		if not best.is_empty():
			return {"kind": "home", "id": best.id, "name": "in a house in Mini Town", "private": false}
	if in_vault(p):
		return {"kind": "vault", "id": "", "name": "in the old vault", "private": true}
	var cave: Node = main.story.cave if main.get("story") and main.story else null
	if cave and p.y > 780.0 and Vector2(p.x - cave.POCKET.x, p.z - cave.POCKET.z).length() < 400.0:
		return {"kind": "cave", "id": "", "name": "in the Crystal Throat, the cave in the mountain", "private": false}
	# the towers
	var lv := _tower_level(p)
	if lv > 0 or (lv == 0 and Vector2(p.x - main.tower.base.x, p.z - main.tower.base.z).length() < 25.0):
		return {"kind": "tower", "id": str(lv), "name": "JOKACHI TOWER, " + String(main.tower.name_of(lv)), "private": false}
	var fin: Node3D = main.fin
	if fin:
		var f := fin.to_local(p)
		if absf(f.x) < 28.5 and f.z > 0.0 and f.z < 36.0 and f.y > -1.0:
			var k := 0
			for i in fin.FLOORS.size():
				if f.y > float(fin.FLOORS[i].y) - 1.0:
					k = i
			return {"kind": "fin", "id": str(k), "name": "CHILOZ TOWER, " + String(fin.FLOORS[k].name), "private": false}
	# Riverdale Mall
	if main.get("mall") and main.mall and main.mall.level_of(p) >= 0:
		return {"kind": "open", "id": "", "name": main.mall.place_name(p), "private": false}
	# the Oceanarium
	var o: Node3D = main.oceanarium
	if o:
		var q := o.to_local(p)
		var low: Vector3 = q - Vector3(0, o.DOWN, 0)
		if Below.holds(low):
			var nm := "Great Dome under the sea"
			for h in Below.HALLS:
				if (low - Below.dir(h.a) * Below.OUT).length() < Below.SMALL + 2.5:
					nm = h.name
			return {"kind": "below", "id": "", "name": "Oceanarium, " + nm, "private": false}
		if Vector2(q.x, q.z).length() < 50.0 and q.y > -3.0 and q.y < 40.0:
			return {"kind": "oceanarium", "id": "", "name": "Kopala Oceanarium", "private": false}
		if absf(q.x) < 20.0 and q.z < 0.0 and q.z > -92.0 and q.y > -3.0 and q.y < 12.0:
			return {"kind": "oceanarium", "id": "", "name": "Kopala Oceanarium, the pier", "private": false}
	# the sky isles
	if main.sea and main.sea.isles and p.y > 150.0:
		for isle in main.sea.isles.isles:
			if Vector2(p.x - isle.pos.x, p.z - isle.pos.z).length() < 330.0:
				return {"kind": "isle", "id": isle.name, "name": "on %s" % isle.name, "private": false}
	return {"kind": "open", "id": "", "name": _outside(p), "private": false}


func _outside(p: Vector3) -> String:
	var out: float = p.x - main.sea.sea_x(p.z) if main.sea else -1.0
	if out > 25.0 or absf(p.z) > 560.0:
		if p.y < -3.0:
			return "diving, %d m under the sea" % int(round(-p.y))
		return "at sea, %s from shore" % ("%d m" % int(round(out / 10.0) * 10.0) if out < 950.0 else "%.1f km" % (out / 1000.0))
	var best := ""
	var bd := 1e9
	for l in GameData.D.get("landmarks", []):
		var d := Vector2(p.x - float(l.x), p.z - float(l.z)).length()
		if d < bd:
			bd = d
			best = String(l.name)
			if d < float(l.r):
				return best
	return "near %s" % best if best != "" and bd < 160.0 else "out in Kopala"
