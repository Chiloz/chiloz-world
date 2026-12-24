extends Node
## 2026-12-24 ONE SHIP FOR EVERYBODY (job 2). The Penguin and The Bunny used to sail only on your own computer, and a liner with you at
## the wheel left her timetable only for you. Now there is one record per ship in the database, /ships/<id>:
##   {uid, on: 1 somebody is at the wheel, x, z (cm), h heading (1/1000 rad), v speed (cm/s), w turning (1/1000 rad/s), sl sails %, an anchor, t}
## * Whoever takes the wheel is the captain and writes it about 5 times a second (once in 2 s when nobody is near to see it).
##   Two people grab it together: database.rules.json lets only the first one write; the other is told and lets go.
## * Letting go writes on: 0. A sailing ship keeps going as she was, still reckoned by her last captain, until the next one takes over.
##   A captain who is silent for 15 s has lost the wheel; the ship then lies where she was last seen.
## * Everybody else's ship follows the record: a little ahead of the last message by speed and turn, gently corrected (ship.gd / liner.gd `follow`).
## * Ten minutes after the last word she is back at her pier. Offline nothing of this runs: your ships are yours alone.

const SILENT := 15000.0
const FORGET := 600000.0

var main: Node
var rec := {}                    # id -> the newest record from the database
var _sent := {}                  # id -> seconds since I last wrote it
var _want := {}                  # id -> true while my first write as captain is on its way
var _wrote := {}                 # ids I wrote since I signed in
var writes := 0                  # tests


func setup(m: Node) -> void:
	main = m
	name = "ShipSync"
	Net.ship_changed.connect(_on_ship)
	Net.user_changed.connect(_on_user)
	Net.closing.connect(farewell)


func ids() -> Array:
	return main.fleet.order + ["sail0", "sail1"]


func node(id: String) -> Node3D:
	return main.friends.places.ship(id)


func id_of(s: Node3D) -> String:
	var i: int = main.sea.ships.find(s)
	return "sail%d" % i if i >= 0 else String(s.id)


func live() -> bool:
	return Net.online and not Net.profile.is_empty() and Net.profile_valid(Net.profile)


func me() -> String:
	return String(Net.user.get("uid", ""))


func age(r: Dictionary) -> float:
	return Net.server_now() - float(r.get("t", 0))


## who else has the wheel right now ("" = nobody)
func captain(id: String) -> String:
	var r: Dictionary = rec.get(id, {})
	return String(r.uid) if live() and int(r.get("on", 0)) == 1 and String(r.get("uid", "")) != me() and age(r) < SILENT else ""


func captain_name(id: String) -> String:
	return String(Net.profiles.get(captain(id), {}).get("name", "Somebody"))


## may I take this wheel? Says why not.
func may_take(s: Node3D) -> bool:
	var id := id_of(s)
	if captain(id) == "":
		return true
	main.hud.toast("%s is at the wheel of %s." % [captain_name(id), s.ship_name], 3.0)
	return false


## I took the wheel (the ship is already in my hands; the database has the last word)
func took(s: Node3D) -> void:
	s.follow = {}
	if live():
		var id := id_of(s)
		_want[id] = true
		_write(id, s, 1)


## I let go, or did something else to her on deck (anchor)
func let_go(s: Node3D) -> void:
	if live() and captain(id_of(s)) == "":
		s.follow = {}
		_write(id_of(s), s, 0)


## closing the app: she stays where she is
func farewell() -> void:
	if not live():
		return
	for id in ids():
		if String(rec.get(id, {}).get("uid", "")) == me() and (int(rec[id].on) == 1 or absf(float(rec[id].v)) > 5.0):
			var s := node(id)
			s.speed = 0.0
			_write(id, s, 0)


func _write(id: String, s: Node3D, on: int) -> void:
	var sail := id.begins_with("sail")
	var p: Vector2 = Vector2(s._pos.x, s._pos.z) if sail else s._pos
	var v := {"uid": me(), "on": on, "x": int(round(clampf(p.x, -4600, 4600) * 100)), "z": int(round(clampf(p.y, -4600, 4600) * 100)),
		"h": int(round(wrapf(s.heading, -PI, PI) * 1000)), "v": int(round(clampf(s.speed, -10, 30) * 100)), "w": int(round(clampf(s.turning, -1, 1) * 1000)),
		"sl": int(round(s.sails * 100)) if sail else 0, "an": int(s.anchored) if sail else 0, "t": {".sv": "timestamp"}}
	_sent[id] = 0.0
	_wrote[id] = true
	writes += 1
	Net.send_ship(id, v, _written.bind(id, on))


func _written(code: int, _body: String, id: String, on: int) -> void:
	var first: bool = _want.get(id, false)
	_want.erase(id)
	if code != 401 and code != 403:
		return
	var s := node(id)                                         # the rules said no: somebody was first
	if on == 1 and _mine(s):
		_lose(id, s, first)


func _mine(s: Node3D) -> bool:
	return s.get("piloting") == true or s.get("manual") == true      # ships and liners each have one of the two


func _lose(id: String, s: Node3D, first := false) -> void:
	if s.get("manual"):
		main.fleet.drop_wheel(s)
	else:
		s.leave_helm(true)
	_take_record(id, s)
	main.hud.toast(("%s was a moment faster and has the wheel." if first else "%s has the wheel now.") % captain_name(id), 3.5)


func _on_ship(id: String, r) -> void:
	if r == null:
		rec.erase(id)
		return
	rec[id] = r
	if main.sea == null or main.fleet == null or not ids().has(id):
		return
	var s := node(id)
	if String(r.uid) == me():
		if not _wrote.has(id) and id.begins_with("sail") and age(r) < FORGET and not _mine(s):      # I sailed her before a restart
			s.adopt(r)
		return
	if _mine(s):
		if int(r.on) == 1 and age(r) < SILENT:
			_lose(id, s)
		return
	_take_record(id, s)


## a record that is not mine: the ship follows it, or goes back to her own ways
func _take_record(id: String, s: Node3D) -> void:
	var r: Dictionary = rec.get(id, {})
	if r.is_empty() or String(r.uid) == me() or not live():
		s.follow = {}
		return
	var a := age(r)
	if id.begins_with("sail"):
		s.follow = r if a < FORGET else {}
	else:
		s.follow = r if int(r.on) == 1 and a < SILENT else {}


func _on_user() -> void:
	rec = {}
	_want = {}
	_wrote = {}
	if main.sea and main.fleet:
		for id in ids():
			node(id).follow = {}


## is anybody else near enough to see her?
func _watched(s: Node3D) -> bool:
	for o in main.remote.names_online():
		if (o.pos as Vector3).distance_to(s.global_position) < 900.0:
			return true
	return false


var _t := 0.0
func _process(dt: float) -> void:
	if main.sea == null or main.fleet == null or not live():
		return
	_t -= dt
	for id in ids():
		_sent[id] = float(_sent.get(id, 99.0)) + dt
		var s := node(id)
		var r: Dictionary = rec.get(id, {})
		if _mine(s):
			var wait := (0.2 if _watched(s) else 2.0) if absf(s.speed) > 0.05 or absf(s.turning) > 0.01 else 4.0
			if _sent[id] > wait:
				_write(id, s, 1)
		elif id.begins_with("sail") and String(r.get("uid", "")) == me() and s.follow.is_empty() and int(r.get("on", 0)) == 0:
			# nobody at the wheel, I was the last captain: I still reckon where she goes
			var going: bool = absf(s.speed) > 0.05 or s.drift.length() > 0.05
			if _sent[id] > ((0.5 if _watched(s) else 3.0) if going else 1e9) or (not going and absf(float(r.v)) > 5.0 and _sent[id] > 0.5):
				_write(id, s, 0)
	if _t > 0.0:
		return
	_t = 1.0
	for id in ids():                                              # the clock moves on although nobody writes
		var s := node(id)
		if _mine(s):
			continue
		if not s.follow.is_empty():
			_take_record(id, s)
		if id.begins_with("sail") and rec.has(id):
			var a := age(rec[id])
			if s.player_aboard():
				if a > 60000.0 and captain(id) == "":              # somebody lives aboard: she stays
					let_go(s)
			elif a > FORGET and not s.at_home():
				s.go_home()
