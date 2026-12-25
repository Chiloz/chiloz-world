extends Node
## GameData (autoload): the gameplay content of Chiloz World plus the small shared helpers of the G4 systems.
## The content is data/gameplay.json, generated from the web modules by tools/godot/exportgameplay.mjs, so the app
## and the web game sell the same coffee for the same kwacha and residents tell the same jokes.
## Saves live in user://chiloz/<slot>/ (slot "guest" until sign-in arrives in G5), one JSON file per system,
## in the same shape as the web game's localStorage records so G5 can sync them.

const DIRS := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]

var D := {}             # the whole gameplay.json
var items := {}
var shops := {}
var slot := "guest"


func _ready() -> void:
	var f := FileAccess.open("res://data/gameplay.json", FileAccess.READ)
	if f == null:
		push_error("[GameData] data/gameplay.json missing: run node tools/godot/exportgameplay.mjs")
		return
	D = JSON.parse_string(f.get_as_text())
	items = D.items
	shops = D.shops


func item(id: String) -> Dictionary:
	return items.get(id, {})


func level_for(points: int) -> Dictionary:
	var l: Dictionary = D.levels[0]
	for x in D.levels:
		if points >= int(x.at):
			l = x
	return l


## Same 32-bit FNV-1a as the web (dialogue.js / questdata.js), so the same resident asks for the same favour on both.
static func fnv(s: String) -> int:
	var h := 2166136261
	for i in s.length():
		h = h ^ s.unicode_at(i)
		h = (h * 16777619) & 0xFFFFFFFF
	return h


## talk.js slug(): a resident's stable id is their name in lower case with dashes.
static func slug(name: String, id := 0) -> String:
	var out := ""
	var dash := false
	for ch in name.to_lower():
		var c := ch.unicode_at(0)
		if (c >= 97 and c <= 122) or (c >= 48 and c <= 57):
			out += ch
			dash = false
		elif not dash and out != "":
			out += "-"
			dash = true
	out = out.trim_suffix("-").left(32)
	return out if out != "" else "npc-%d" % id


static func today() -> int:
	var d := Time.get_date_dict_from_system()
	return int(d.year) * 10000 + int(d.month) * 100 + int(d.day)


static func pick(a: Array):
	return a[randi() % a.size()] if a.size() > 0 else null


static func compass(fx: float, fz: float, tx: float, tz: float) -> String:
	var a := atan2(tx - fx, -(tz - fz))
	return DIRS[posmod(int(round(a / (PI / 4.0))), 8)]


static func metres(fx: float, fz: float, tx: float, tz: float) -> float:
	return Vector2(tx - fx, tz - fz).length()


## "right here" or "north-east · 120 m"
static func where(px: float, pz: float, tx: float, tz: float) -> String:
	var d := metres(px, pz, tx, tz)
	if d < 12.0:
		return "right here"
	var r := int(round(d / 5.0) * 5.0) if d < 100.0 else int(round(d / 10.0) * 10.0)
	return "%s · %d m" % [compass(px, pz, tx, tz), r]


## Where is…? answer with compass, metres, walking time and the place's own hint (dialoguedata.js directions()).
static func directions(place: Dictionary, px: float, pz: float) -> String:
	var name: String = place.name
	var d := metres(px, pz, float(place.x), float(place.z))
	if d < 25.0:
		return "You are practically there! %s is right here." % name
	var r := int(round(d / 5.0) * 5.0) if d < 100.0 else int(round(d / 10.0) * 10.0)
	var walk := maxi(1, int(round(d / 4.5 / 10.0) * 10.0))
	var t := ("%d seconds" % walk) if walk < 60 else ("%d min" % int(round(walk / 60.0)))
	return "%s is about %d m %s of here, roughly %s on foot. %s" % [name.left(1).to_upper() + name.substr(1), r, compass(px, pz, float(place.x), float(place.z)), t, place.how]


func icon(id: String) -> String:
	return String(item(id).get("icon", "•"))


func item_text(items_d: Dictionary) -> String:
	var parts := []
	for id in items_d:
		var it := item(id)
		parts.append((String(it.icon) + " " + String(it.name)) if not it.is_empty() else String(id))
		if int(items_d[id]) > 1:
			parts[-1] += " x%d" % int(items_d[id])
	return ", ".join(parts)


func reward_text(r: Dictionary) -> String:
	var bits := []
	if int(r.get("k", 0)) > 0:
		bits.append("K%d" % int(r.k))
	var it := item_text(r.get("items", {}))
	if it != "":
		bits.append(it)
	return " + ".join(bits) if bits.size() else "Thanks"


# ------------------------------------------------------------------ saves (one JSON per system, per player slot)
func _path(name: String) -> String:
	return "user://chiloz/%s/%s.json" % [slot, name]


func load_save(name: String):
	var f := FileAccess.open(_path(name), FileAccess.READ)
	if f == null and name == "story" and slot != "guest":        # until 2026-12-25 an account's story was read from the guest: go on from there
		f = FileAccess.open("user://chiloz/guest/story.json", FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


var _bench := "--bench" in OS.get_cmdline_user_args()      # 2026-12-24: measuring must not cost the player health or money
func write_save(name: String, data) -> void:
	if _bench:
		return
	DirAccess.make_dir_recursive_absolute("user://chiloz/" + slot)
	var tmp := _path(name) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, _path(name))    # write then rename: a crash mid-save never leaves half a file


static func clampi_safe(v, lo: int, hi: int, d := 0) -> int:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return d
	var f := float(v)
	if is_nan(f) or is_inf(f):
		return d
	return clampi(int(floor(f)), lo, hi)
