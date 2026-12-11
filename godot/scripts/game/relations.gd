class_name Relations
extends RefCounted
## Relationships with residents (port of createRelationships in public/dialogue.js):
## Stranger (0) -> Acquaintance (10) -> Friend (30) -> Close friend (60), at most DAILY_CAP points a day per resident.
## Record per resident id: {p: points, t: times talked, day, today: points today, last: last topic, f: flags}

const FILE := "relations"

var all := {}


func _init() -> void:
	load_slot()


func load_slot() -> void:
	all = {}
	var j = GameData.load_save(FILE)
	if typeof(j) != TYPE_DICTIONARY:
		return
	for id in j:
		var r = j[id]
		if typeof(r) == TYPE_DICTIONARY and all.size() < 400:
			all[String(id).left(40)] = {
				"p": GameData.clampi_safe(r.get("p"), 0, 100), "t": GameData.clampi_safe(r.get("t"), 0, 99999),
				"day": GameData.clampi_safe(r.get("day"), 0, 99999999), "today": GameData.clampi_safe(r.get("today"), 0, 100),
				"last": String(r.get("last", "")).left(40), "f": r.get("f", {}) if typeof(r.get("f")) == TYPE_DICTIONARY else {},
			}


func save() -> void:
	GameData.write_save(FILE, all)


func get_rel(id: String) -> Dictionary:
	if not all.has(id):
		return {"p": 0, "t": 0, "day": 0, "today": 0, "last": "", "f": {}}
	return all[id]


func _put(id: String, r: Dictionary) -> void:
	all[id] = r
	save()


## add n points (clamped by the daily cap); returns {gained, level, up, points}
func add(id: String, n: int) -> Dictionary:
	var r := get_rel(id).duplicate(true)
	var d := GameData.today()
	if int(r.day) != d:
		r.day = d
		r.today = 0
	var before: Dictionary = GameData.level_for(int(r.p))
	var g := maxi(0, mini(n, int(GameData.D.daily_cap) - int(r.today)))
	r.p = mini(100, int(r.p) + g)
	r.today = int(r.today) + g
	_put(id, r)
	var after: Dictionary = GameData.level_for(int(r.p))
	return {"gained": g, "level": after, "up": int(after.id) > int(before.id), "points": r.p}


func level(id: String) -> Dictionary:
	return GameData.level_for(int(get_rel(id).p))


func note(id: String, patch: Dictionary) -> void:
	var r := get_rel(id).duplicate(true)
	r.merge(patch, true)
	_put(id, r)


func flag(id: String, k: String, v) -> void:
	var r := get_rel(id).duplicate(true)
	(r.f as Dictionary)[k] = v
	_put(id, r)


## how many residents are Friends or better
func friends() -> int:
	var n := 0
	for id in all:
		if int(GameData.level_for(int(all[id].p)).id) >= 2:
			n += 1
	return n
