extends Node3D
## THE FLEET (2026-12-24, Josaphat: "for now premium work on the boats"). Six ships sail the sea off Kopala by a timetable:
## the liner Kopala Queen, the paddle steamer Mweru Belle, the double-ended ferry Luapula, the ro-pax Zambezi Star, the river
## cruiser Kafue Serenade and the expedition ship Shoebill. Models by vinish.dev (CC BY 4.0), see world/boats/CREDITS.md.
##
## * TIMETABLE: where a ship is depends only on the clock (data/fleet_routes.json, a 20 minute round for everybody). Nothing is sent
##   over the network and still everyone online sees the same ship in the same place. Routes are checked by tools/boats/check_routes.py
##   (no two ships ever come close). scripts/sea/liner.gd is one ship, liner_decks.gd says who they are and what is on board.
## * KOPALA CRUISE TERMINAL: a quay in the sea off Samfya Beach (z 190) with a jetty, the departure board and the ticket desk. A ship
##   that is out at sea is no problem: the harbour launch takes you to her.
## * ABOARD: walk about, swim in the pool, eat, dance, blow the horn, or ask the captain for the wheel. Fall in the sea and you can
##   call the rescue boat.
## * Pirates: scripts/sea/pirates.gd. Not on any map.
## Settings -> Atmosphere -> "Ships' wake and smoke" (ship_fx).

const Liner := preload("res://scripts/sea/liner.gd")
const Decks := preload("res://scripts/sea/liner_decks.gd")
const VillaKit := preload("res://scripts/world/villakit.gd")
const SEA_Y := -0.323
const QUAY := Rect2(416.0, 75.0, 22.0, 230.0)       # x, z
const TOP := 2.3                                    # height of the quay
const JETTY_Z := 190.0
const DESK := Vector3(422.6, TOP, 199.0)
const LAND := Vector3(427.0, TOP, 186.0)            # where you come ashore

var main: Node
var player: CharacterBody3D
var ships := {}                    # id -> liner
var order: Array = []
var period := 1200.0
var routes := {}                   # id -> {pts, cum, len, loop, stops}
var on: Node3D                     # the liner you are on
var last: Node3D                   # ... or were on last
var horns := 0                     # tests
var shift := 0.0                   # tests and pictures: seconds added to the clock
var frozen := -1.0                 # pictures: the clock stands still here
var pirates: Node3D
var _was_still := {}
var _board: Array = []
var _board_t := 0.0
var _lamps: Array = []
var _night := -1.0
var _ride := {}                    # the water slide: {ship, path, t}
var _off := 0.0
var _busy := false


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p
	name = "Fleet"
	process_physics_priority = 10                    # after the player's own step: ship and passenger move together
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/boats/fleet.json"))
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/fleet_routes.json"))
	period = plan.period
	_clock = Net.server_now() / 1000.0
	for id in plan.ships:
		_route(id, plan.ships[id])
		var s: Node3D = Liner.new()
		add_child(s)
		s.setup(self, id, Decks.SHIPS[id], info[id])
		ships[id] = s
		order.append(id)
	main.spots["cruise"] = {"x": 433.4, "y": 0.0, "z": 158.0, "yaw": PI}
	_quay()
	pirates = preload("res://scripts/sea/pirates.gd").new()
	add_child(pirates)
	pirates.setup(self)


# ------------------------------------------------------------------ the timetable
func clock() -> float:
	if frozen >= 0.0:
		return frozen
	return _clock + shift


## The clock runs with the physics steps and only leans toward the real time: on a slow computer several steps share one picture, and
## reading the real time in each of them would move the ships in jerks.
var _clock := 0.0
var free_run := false              # tests: faster than real time
func _run_clock(dt: float) -> void:
	_clock += dt
	if free_run:
		return
	var off := Net.server_now() / 1000.0 - _clock
	_clock += off if absf(off) > 3.0 else off * minf(1.0, dt * 0.5)


## the smooth line through the points of a route (the same as tools/boats/check_routes.py)
func _route(id: String, d: Dictionary) -> void:
	var P: Array = d.route.map(func(q): return Vector2(q[0], q[1]))
	var n := P.size()
	var loop: bool = d.loop
	var pts := PackedVector2Array()
	var marks := []
	for i in (n if loop else n - 1):
		var a: Vector2 = P[i]
		var b: Vector2 = P[(i + 1) % n]
		var pa: Vector2 = P[(i - 1 + n) % n] if loop or i > 0 else a * 2.0 - b
		var nb: Vector2 = P[(i + 2) % n] if loop or i + 2 < n else b * 2.0 - a
		var la := a.distance_to(b)
		var ta := (b - pa).normalized() * la / 3.0
		var tb := (nb - a).normalized() * la / 3.0
		marks.append(pts.size())
		for k in 40:
			pts.append(a.bezier_interpolate(a + ta, b - tb, b, k / 40.0))
	if not loop:
		marks.append(pts.size())
	pts.append(P[0] if loop else P[-1])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[-1] + pts[i].distance_to(pts[i - 1]))
	var stops := []
	for s in d.stops:
		stops.append({"s": cum[marks[int(s[0])]], "from": float(s[1]), "to": float(s[2]), "sea": int(s[0]) != 0})
	routes[id] = {"pts": pts, "cum": cum, "len": cum[-1], "loop": loop, "stops": stops}


func _along(r: Dictionary, s: float) -> Vector2:
	s = fposmod(s, r.len) if r.loop else clampf(s, 0.0, r.len)
	var c: PackedFloat32Array = r.cum
	var i := clampi(c.bsearch(s) - 1, 0, c.size() - 2)
	return (r.pts[i] as Vector2).lerp(r.pts[i + 1], (s - c[i]) / maxf(c[i + 1] - c[i], 0.0001))


## where ship `id` is at time t: {pos, dir, v, stop (index or -1), left (s until she sails), next (index), due (s until she is there)}
func sample(id: String, t: float) -> Dictionary:
	var r: Dictionary = routes[id]
	var T := fposmod(t, period)
	var n: int = r.stops.size()
	var out := {"stop": -1, "v": 0.0, "left": 0.0, "next": 0, "due": 0.0}
	var s := 0.0
	for q in n:
		var a: Dictionary = r.stops[q]
		var b: Dictionary = r.stops[(q + 1) % n]
		var since := fposmod(T - a.from, period)
		if since <= a.to - a.from:
			s = a.s
			out.stop = q
			out.left = a.to - a.from - since
			out.next = (q + 1) % n
			break
		var dur := fposmod(b.from - a.to, period)
		var u := fposmod(T - a.to, period)
		if u < dur:
			var D: float = b.s - a.s
			if r.loop:
				D = fposmod(D, r.len)
				if D < 1.0:
					D = r.len
			var ramp := minf(60.0, dur * 0.25)
			var V := D / (dur - ramp)
			if u < ramp:
				s = a.s + V * u * u / (2.0 * ramp)
			elif u < dur - ramp:
				s = a.s + V * (u - ramp * 0.5)
			else:
				s = a.s + D - V * (dur - u) * (dur - u) / (2.0 * ramp)
			out.v = V * minf(1.0, minf(u, dur - u) / ramp)
			out.next = (q + 1) % n
			out.due = dur - u
			break
	out.pos = _along(r, s)
	var h: float = ships[id].half * 0.6 if ships.has(id) else 20.0
	if r.loop:
		out.dir = (_along(r, s + h) - _along(r, s - h)).normalized()
	else:
		var m := clampf(s, 5.0, float(r.len) - 5.0)
		out.dir = (_along(r, m + 5.0) - _along(r, m - 5.0)).normalized()
	return out


func at_quay(s: Node3D) -> bool:
	return not s.manual and s.follow.is_empty() and int(s.state.get("stop", -1)) == 0


func at_museum(s: Node3D) -> bool:
	return not s.manual and s.follow.is_empty() and int(s.state.get("stop", -1)) == 1


# ------------------------------------------------------------------ every step
const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
func _physics_process(dt: float) -> void:
	if main == null:
		return
	_run_clock(dt)
	var due := _beat.due(dt)
	for id in order:
		var s: Node3D = ships[id]
		if s == on or s.manual or s.aboard(player.global_position):
			s.step(dt)                             # you stand on her: every step
		elif due > 0.0:
			s.step(due)                            # the others once per picture
		if s.manual and player.piloting:
			player.global_position = s.helm_spot()
			player.body.rotation.y = s.heading + PI
			player.velocity = Vector3.ZERO
		var still: bool = int(s.state.get("stop", -1)) >= 0
		if _was_still.get(id, still) and not still and s.horn and not s.manual:       # casting off: three blasts are too many, one is just right
			s.blow()
		_was_still[id] = still
	if not _ride.is_empty():
		_slide(dt)
	# which one are you on?
	if on and (on.manual or on.aboard(player.global_position)):
		_off = 0.0
		return
	_off += dt
	if on and _off < 0.6:
		return
	on = null
	for id in order:
		if ships[id].aboard(player.global_position):
			on = ships[id]
			last = on
			_off = 0.0


func _process(dt: float) -> void:
	if main == null:
		return
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam else player.global_position
	for id in order:
		var s: Node3D = ships[id]
		s.stream(Vector2(at.x - s.global_position.x, at.z - s.global_position.z).length())
		s.tick(dt)
	_board_t -= dt
	if _board_t <= 0.0 and at.distance_to(LAND) < 400.0:
		_board_t = 1.0
		_write_board()
	if absf(float(main.night) - _night) > 0.02:
		_night = main.night
		for o in _lamps:
			o.light_energy = 2.2 * _night
			o.visible = _night > 0.05 and Settings.villa_lights
		if _bulb:
			_bulb.emission_energy_multiplier = lerpf(0.4, 3.0, _night)
			_letters.emission_energy_multiplier = lerpf(0.25, 1.8, _night)
	# a pirate ship of yours in a liner's way is nudged aside, not run over
	for sh in main.sea.ships:
		if not sh.follow.is_empty():
			continue                               # her captain is nudged, not my picture of her
		for id in order:
			var s: Node3D = ships[id]
			var q := _hull_dist(s, sh._pos, 7.0)
			if q.x < 0.0:
				var side := Vector3(cos(s.heading), 0, -sin(s.heading)) * (1.0 if q.y >= 0.0 else -1.0)
				sh._pos += side * minf(-q.x, 6.0 * dt)


# ------------------------------------------------------------------ keeping clear
## how far p is outside ship s (x, negative = in her) and on which side (y)
func _hull_dist(s: Node3D, p: Vector3, room: float) -> Vector2:
	var d := Vector2(p.x - s._pos.x, p.z - s._pos.y)
	var f := Vector2(sin(s._dir), cos(s._dir))
	var z := d.dot(f)
	var x := d.dot(Vector2(f.y, -f.x))
	return Vector2(maxf(absf(x) - s.beam - room, absf(z) - s.half - room), x)


## no current here (water.gd): you are aboard, or in the water near a liner, the terminal or the pirates
func free_to_swim(p: Vector3) -> bool:
	if on or pirates.near(Vector2(p.x, p.z), 90.0) or QUAY.grow(60.0).has_point(Vector2(p.x, p.z)):
		return true
	return last != null and _hull_dist(last, p, 0.0).x < 260.0


## for the pirate ships (ship.gd): why they can't go to p
func blocks(p: Vector3) -> String:
	if QUAY.grow(8.0).has_point(Vector2(p.x, p.z)) or (p.x < QUAY.position.x and absf(p.z - JETTY_Z) < 9.0):
		return "Careful, the cruise terminal!"
	for id in order:
		if _hull_dist(ships[id], p, 6.0).x < 0.0:
			return "Careful, %s! She is a lot bigger than you." % ships[id].ship_name
	return ""


## for a liner at your hands: why she can't go there
func blocked(s: Node3D, to: Vector2, dir: float) -> String:
	var f := Vector2(sin(dir), cos(dir))
	var r := Vector2(f.y, -f.x)
	for z in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for x in [-0.85, 0.85]:
			var p: Vector2 = to + f * s.half * z + r * s.beam * x * (0.4 if absf(z) > 0.9 else 1.0)
			var d: float = p.x - main.sea.sea_x(p.y)
			if d < 75.0 and absf(p.y) < 640.0:
				return "Too shallow for %s. Turn away from the beach!" % s.ship_name
			if d < 440.0 and absf(p.y) > 600.0:
				return "Rocks off the land's end. Back out to sea!"
			if p.x > 4300.0 or absf(p.y) > 3000.0:
				return "That's the edge of the chart, captain."
			if QUAY.has_point(p) or (p.x < QUAY.position.x and absf(p.y - JETTY_Z) < 5.0):
				return "Mind the terminal!"
			if main.get("oceanarium") and main.oceanarium.blocks(Vector3(p.x, 0, p.y), 1.0):
				return "Not into the Oceanarium!"
			if pirates.near(p, 26.0):
				return "Ram a pirate? Bold, but no."
			for id in order:
				var o: Node3D = ships[id]
				if o != s and _hull_dist(o, Vector3(p.x, 0, p.y), 2.0).x < 0.0:
					return "Collision course with %s!" % o.ship_name
	return ""


# ------------------------------------------------------------------ getting on and off
func _go(f: Callable) -> void:
	if _busy:
		return
	_busy = true
	if DisplayServer.get_name() == "headless":
		await f.call()
	else:
		await main.hud.fade(f)
	_busy = false


func board(s: Node3D) -> void:
	main.hud.close_panel()
	await _go(func():
		_leave_wheels()
		s.now()
		await get_tree().physics_frame
		await get_tree().physics_frame
		player.teleport(s.to_global(s.def.spawn), s.heading + float(s.def.face) + PI, true)
		on = s
		last = s
		_off = 0.0
		var how := "" if int(s.state.get("stop", -1)) >= 0 else "The harbour launch brought you alongside. "
		main.hud.toast("%sWelcome aboard %s!" % [how, s.ship_name], 3.5))


func _leave_wheels() -> void:
	main.sea.leave_helm()
	for id in order:
		if ships[id].manual:
			drop_wheel(ships[id])
			if main.get("friends"):
				main.friends.ships.let_go(ships[id])


func drop_wheel(s: Node3D) -> void:
	s.manual = false
	player.piloting = false
	player.spring.spring_length = s._spring
	player.spring.remove_excluded_object(s.get_rid())
	player.global_position = s.helm_spot() + Vector3(0, 0.15, 0)


func ashore() -> void:
	await _go(func():
		_leave_wheels()
		on = null
		_off = 1.0
		player.teleport(LAND + Vector3(0, 0.3, 0), PI * 0.5, true)
		main.hud.toast("Kopala Cruise Terminal", 2.5))


func museum() -> void:
	await _go(func():
		_leave_wheels()
		on = null
		_off = 1.0
		await main.oceanarium.travel_to()
		on = null)


func stairs(s: Node3D, to: Vector3) -> void:
	await _go(func(): player.teleport(s.to_global(to), player.yaw, true))


## the ticket desk: every ship, where she is, and a way onto her
func open_desk() -> void:
	var items := []
	for id in order:
		var s: Node3D = ships[id]
		items.append({"label": "%s\n%s\n%s" % [s.ship_name, s.def.kind, _when(s)], "tip": "Goes to " + s.def.goes if id in ["queen"] else String(s.def.goes).capitalize(), "action": board.bind(s)})
	main.hud.open_panel("KOPALA CRUISE TERMINAL · tickets are on JOKACHI today", items, 3)


static func mmss(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _when(s: Node3D) -> String:
	var st: Dictionary = s.state
	if s.manual or not s.follow.is_empty():
		return "%s has the wheel" % ("you" if s.manual else main.friends.ships.captain_name(s.id))
	if int(st.get("stop", -1)) == 0:
		return "BOARDING · sails in " + mmss(st.left)
	if int(st.get("stop", -1)) == 1:
		return "at the Oceanarium · launch"
	return "at sea · launch"


func _write_board() -> void:
	var rows := []
	for id in order:
		var s: Node3D = ships[id]
		var st: Dictionary = s.state
		var t := 0.0
		var what := "at sea"
		if at_quay(s):
			what = "BOARDING  " + mmss(st.left)
			t = -1.0
		else:
			var T := fposmod(clock(), period)
			t = fposmod(float(routes[id].stops[0].from) - T, period)
			what = "here in " + mmss(t)
		rows.append([t, "%-16s %-22s %s" % [s.ship_name, s.def.goes, what]])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	var txt := "\n".join(rows.map(func(r): return r[1]))
	for l in _board:
		(l as Label3D).text = txt


## "press E" at sea and on the quay (main.gd)
func best(p: Vector3) -> Dictionary:
	if _busy or not _ride.is_empty():
		return {}
	var o: Dictionary = pirates.best(p)
	if not o.is_empty():
		return o
	if on:
		return _aboard(on, p)
	# on the quay
	if QUAY.grow(1.0).has_point(Vector2(p.x, p.z)) and p.y > TOP - 0.6:
		var d := p.distance_to(DESK)
		for id in order:
			if at_quay(ships[id]) and id != "ferry" and absf(p.z - JETTY_Z) < 60.0 and p.x > 428.0:
				return {"d": 1.0, "name": ships[id].ship_name + " · sails in " + mmss(ships[id].state.left), "actions": [{"label": "Go aboard", "run": board.bind(ships[id])}, {"label": "All ships", "run": open_desk}]}
			if at_quay(ships[id]) and id == "ferry" and p.z > QUAY.end.y - 22.0:
				return {"d": 1.0, "name": ships[id].ship_name + " · sails in " + mmss(ships[id].state.left), "actions": [{"label": "Go aboard", "run": board.bind(ships[id])}]}
		if d < 5.0:
			return {"d": minf(d, 1.5), "name": "Ticket desk", "actions": [{"label": "Ships and tickets", "run": open_desk}]}
		return {}
	# at the Oceanarium's pier
	if main.oceanarium.ready_ and p.distance_to(main.oceanarium.to_global(main.oceanarium.PIER)) < 9.0:
		for id in order:
			if at_museum(ships[id]):
				return {"d": 0.5, "name": ships[id].ship_name + " · sails in " + mmss(ships[id].state.left), "actions": [{"label": "Go aboard", "run": board.bind(ships[id])}, {"label": "Take the ferry to Samfya Pier", "run": main.oceanarium._home}]}
	# in the water
	if player.swimming and p.x > 300.0 and p.y > -4.0:
		for id in order:
			var q := _hull_dist(ships[id], p, 0.0)
			if q.x < 14.0 and ships[id]._st == 2:
				return {"d": 0.8, "name": ships[id].ship_name, "actions": [{"label": "Climb aboard", "run": board.bind(ships[id])}]}
		if last and Vector2(p.x - last._pos.x, p.z - last._pos.y).length() < 2500.0 and p.x - main.sea.sea_x(p.z) > 60.0:
			return {"d": 2.0, "name": "Man overboard!", "actions": [{"label": "Call %s's rescue boat" % last.ship_name, "run": board.bind(last)}, {"label": "To the terminal", "run": ashore}]}
	return {}


func _aboard(s: Node3D, p: Vector3) -> Dictionary:
	if s.manual:
		return {"d": 0.0, "name": s.ship_name + " · the wheel", "actions": [{"label": "Give her back to the captain", "run": s.give_back}, {"label": "Blow the horn", "run": s.blow}]}
	var q := s.to_local(p)
	var way := []
	if at_quay(s):
		way.append({"label": "Go ashore", "run": ashore})
	elif at_museum(s):
		way.append({"label": "Go ashore at the Oceanarium", "run": museum})
	else:
		way.append({"label": "Launch to the terminal", "run": ashore})
	if q.distance_to(s.def.helm) < 2.6:
		return {"d": 0.3, "name": s.ship_name + " · the bridge", "actions": ([] if main.get("friends") and main.friends.ships.captain(s.id) != "" else [{"label": "Take the wheel", "run": s.take_wheel}]) + [{"label": "Blow the horn", "run": s.blow}] + way}
	for l in s.def.links:
		if q.distance_to(l[0]) < 2.4:
			return {"d": 0.4, "name": s.ship_name, "actions": [{"label": l[1], "run": stairs.bind(s, l[2])}]}
		if q.distance_to(l[2]) < 2.8:
			return {"d": 0.4, "name": s.ship_name, "actions": [{"label": l[3], "run": stairs.bind(s, l[0])}]}
	if s.id == "queen":
		if q.distance_to(SLIDE_FOOT) < 2.4:
			return {"d": 0.4, "name": "The Golden Slide", "actions": [{"label": "Up and down you go", "run": _slide_go.bind(s)}]}
		if q.y > 37.0 and q.x > 3.6 and q.z > -31.5 and q.z < -16.5:
			return {"d": 0.4, "name": "Buffet", "actions": [{"label": "Fill a plate", "run": _eat.bind("Nshima, ifisashi and fresh bream. You feel like a chief.", 55.0, 25.0)}]}
		if q.y > 37.0 and q.x < -4.0 and q.x > -6.6 and q.z > -30.0 and q.z < -19.0:
			return {"d": 0.4, "name": "The bar", "actions": [{"label": "Munkoyo on ice", "run": _eat.bind("Cold munkoyo with a sea view. Ahh.", 15.0, 15.0)}]}
		if q.y > 37.0 and absf(q.x) < 3.2 and absf(q.z + 6.0) < 3.2:
			return {"d": 0.4, "name": "Dance floor", "actions": [{"label": "Dance!", "run": _dance}]}
	if s.id == "river" and q.y > 11.0 and q.z > 0.0 and q.z < 23.0:
		return {"d": 0.9, "name": "Dinner on the Kafue Serenade", "actions": [{"label": "Order the bream", "run": _eat.bind("Bream from this morning, lemon, and that view.", 45.0, 20.0)}] + way}
	if q.distance_to(s.def.spawn) < 5.0 or at_quay(s) or at_museum(s):
		return {"d": 2.0, "name": s.ship_name, "actions": way}
	return {}


func _eat(what: String, fill: float, heal: float) -> void:
	if main.get("vitals") and main.vitals:
		main.vitals.eat(fill, heal)
	if player.character:
		player.character.gesture("drink", 2.4)
	main.hud.toast(what, 3.0)


func _dance() -> void:
	if player.character:
		player.character.gesture("cheer", 6.0)
	if on:
		for d in on.people:
			if d.act == "cheer":
				(d.char as ChilozCharacter).gesture("cheer", 6.0)
	main.hud.toast(["The whole floor goes wild!", "Who taught you that?!", "Chi... that's how we do it in Kopala!"].pick_random(), 2.5)


# ------------------------------------------------------------------ the slide by the pool
const SLIDE_MID := Vector3(7.95, 0, -49.46)
const SLIDE_FOOT := Vector3(6.6, 37.8, -45.0)
func _slide_go(s: Node3D) -> void:
	var path := []
	for i in 61:                                     # one and a half turns down, then off the end into the pool
		var f := i / 60.0
		var a := lerpf(SLIDE_FROM, SLIDE_TO, f)
		path.append(SLIDE_MID + Vector3(cos(a) * SLIDE_R, lerpf(40.1, 37.95, f), sin(a) * SLIDE_R))
	path.append(Vector3(2.6, 38.3, path[-1].z))
	path.append(Vector3(1.0, 37.4, path[-2].z))
	_ride = {"ship": s, "path": path, "t": 0.0}
	player.piloting = true
	main.hud.toast("Wheeeee!", 2.0)


const SLIDE_R := 3.1
const SLIDE_FROM := -7.16
const SLIDE_TO := 2.71
func _slide(dt: float) -> void:
	_ride.t += dt * (8.0 + float(_ride.t) * 0.22)
	var path: Array = _ride.path
	var i := int(_ride.t)
	if i >= path.size() - 1:
		player.piloting = false
		player.global_position = _ride.ship.to_global(path[-1])
		player.velocity = Vector3(0, -3.0, 0)
		if main.sound:
			main.sound.shot("splash_big_1", 0.9)
		_ride = {}
		return
	var a: Vector3 = path[i]
	var b: Vector3 = path[i + 1]
	player.global_position = _ride.ship.to_global(a.lerp(b, float(_ride.t) - i))
	var d: Vector3 = _ride.ship.global_basis * (b - a)
	player.body.rotation.y = atan2(-d.x, -d.z)
	player.velocity = Vector3.ZERO


# ------------------------------------------------------------------ KOPALA CRUISE TERMINAL
var _bulb: StandardMaterial3D
var _letters: StandardMaterial3D
func _quay() -> void:
	var kit := VillaKit.new()
	var M := {}
	var mat := func(k: String, c: Color, rough: float, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
		m.resource_name = k
		M[k] = m
		return m
	var pave: StandardMaterial3D = mat.call("pave", Color(0.93, 0.88, 0.80), 0.85)
	pave.albedo_texture = load("res://world/roadkit/paving_a.jpg")
	pave.normal_enabled = true
	pave.normal_texture = load("res://world/roadkit/paving_n.png")
	mat.call("concrete", Color(0.52, 0.52, 0.50), 0.9)
	mat.call("navy", Color("16324f"), 0.5)
	mat.call("copper", Color("b4602f"), 0.35, 0.7)
	mat.call("rubber", Color("1c1f22"), 0.95)
	mat.call("steel", Color("aeb4ba"), 0.3, 0.9)
	mat.call("yellow", Color("e0a81c"), 0.6)
	mat.call("screen", Color("0c1a26"), 0.3)
	mat.call("cloth1", Color("d9a13a"), 0.9)
	mat.call("cloth2", Color("1c6b45"), 0.9)
	mat.call("cloth3", Color("b3402a"), 0.9)
	_bulb = mat.call("bulb", Color("ffd89a"), 0.4, 0.0, 1.0)
	_letters = mat.call("letters", Color("f2c462"), 0.35, 0.4, 1.0)
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://shaders/planks.gdshader")
	M["planks"] = wood
	var x0 := QUAY.position.x
	var x1 := QUAY.end.x
	var z0 := QUAY.position.y
	var z1 := QUAY.end.y
	kit.box("concrete", Vector3(x0, -1.6, z0), Vector3(x1, TOP - 0.12, z1))
	kit.box("pave", Vector3(x0 + 0.8, TOP - 0.12, z0 + 0.8), Vector3(x1 - 0.8, TOP, z1 - 0.8))
	for q in [[Vector3(x0, TOP - 0.12, z0), Vector3(x0 + 0.8, TOP + 0.14, z1)], [Vector3(x1 - 0.8, TOP - 0.12, z0), Vector3(x1, TOP + 0.02, z1)], [Vector3(x0 + 0.8, TOP - 0.12, z0), Vector3(x1 - 0.8, TOP + 0.14, z0 + 0.8)],
			[Vector3(x0 + 0.8, TOP - 0.12, z1 - 0.8), Vector3(x1 - 0.8, TOP + 0.02, z1)]]:
		kit.box("concrete", q[0], q[1])
	kit.box("yellow", Vector3(x1 - 1.5, TOP, z0 + 2.0), Vector3(x1 - 1.25, TOP + 0.012, z1 - 2.0), false)
	# the jetty from the beach
	var sx: float = main.sea.sea_x(JETTY_Z)
	var g: float = main.sea._ground_y(sx - 24.0, JETTY_Z)
	kit.box("planks", Vector3(sx - 14.0, TOP - 0.3, JETTY_Z - 3.0), Vector3(x0 + 0.1, TOP, JETTY_Z + 3.0))
	var ramp := BoxMesh.new()
	var drop := TOP - g
	ramp.size = Vector3(sqrt(100.0 + drop * drop) + 0.3, 0.3, 6.0)
	kit.shape("planks", ramp, Transform3D(Basis(Vector3.BACK, atan2(drop, 10.0)), Vector3(sx - 19.0, g + drop * 0.5 - 0.15, JETTY_Z)), false, true)
	for s in [-1.0, 1.0]:
		kit.box("planks", Vector3(sx - 14.0, TOP + 0.95, JETTY_Z + s * 2.9 - 0.06), Vector3(x0, TOP + 1.07, JETTY_Z + s * 2.9 + 0.06))
		kit.box("steel", Vector3(sx - 14.0, TOP + 0.50, JETTY_Z + s * 2.9 - 0.02), Vector3(x0, TOP + 0.54, JETTY_Z + s * 2.9 + 0.02), false)
		# rail along the beach side of the quay, open where the jetty comes in
		var za := z0 if s < 0.0 else JETTY_Z + 3.0
		var zb := JETTY_Z - 3.0 if s < 0.0 else z1
		kit.box("steel", Vector3(x0 + 0.3, TOP + 1.0, za), Vector3(x0 + 0.36, TOP + 1.06, zb))
		kit.box("steel", Vector3(x0 + 0.32, TOP + 0.55, za), Vector3(x0 + 0.34, TOP + 0.58, zb))
		var z := za
		while z <= zb:
			kit.box("steel", Vector3(x0 + 0.29, TOP, z - 0.04), Vector3(x0 + 0.37, TOP + 1.0, z + 0.04), false)
			z += 2.5
	# legs down to the seabed
	var leg := func(x: float, z: float, r: float, m: String, top: float):
		var fy: float = main.sea._bottom_y(x, z)
		var c := CylinderMesh.new()
		c.top_radius = r
		c.bottom_radius = r
		c.height = top - fy + 0.5
		c.radial_segments = 10
		c.rings = 1
		kit.shape(m, c, Transform3D(Basis(), Vector3(x, (top + fy - 0.5) * 0.5, z)))
	var x := sx - 10.0
	while x < x0 - 2.0:
		for s in [-1.0, 1.0]:
			leg.call(x, JETTY_Z + s * 2.7, 0.22, "planks", TOP + 1.0)
		x += 7.0
	var zz := z0 + 3.0
	while zz < z1:
		for xx in [x0 + 2.5, x1 - 2.5]:
			leg.call(xx, zz, 0.75, "concrete", -1.4)
		zz += 14.0
	# fenders, mooring bollards, lamp posts
	zz = z0 + 6.0
	while zz < z1 - 4.0:
		kit.box("rubber", Vector3(x1, -0.4, zz - 0.5), Vector3(x1 + 0.45, TOP - 0.3, zz + 0.5))
		zz += 9.0
	for i in 12:
		var bz := z0 + 10.0 + i * 19.0
		for q in [[0.0, 0.24, 0.5], [0.5, 0.36, 0.14]]:
			var c := CylinderMesh.new()
			c.top_radius = q[1]
			c.bottom_radius = q[1]
			c.height = q[2]
			c.radial_segments = 14
			kit.shape("rubber", c, Transform3D(Basis(), Vector3(x1 - 0.8, TOP + float(q[0]) + float(q[2]) * 0.5, bz)), false, true)
	for i in 10:
		_street_lamp(kit, Vector3(x0 + 1.6, TOP, z0 + 12.0 + i * 23.0), i % 3 == 1)
	x = sx + 6.0
	while x < x0 - 6.0:
		_street_lamp(kit, Vector3(x, TOP, JETTY_Z + 2.6), false)
		x += 26.0
	_terminal(kit)
	kit.build(self, M, 260.0)
	kit.led.emission_energy_multiplier = 1.2
	_props()


func _street_lamp(kit, at: Vector3, light: bool) -> void:
	kit.block("steel", at, Vector3(0.12, 4.0, 0.12))
	kit.block("copper", at + Vector3(0, 4.0, 0), Vector3(0.46, 0.08, 0.46), 0.0, false, false)
	kit.block("bulb", at + Vector3(0, 3.62, 0), Vector3(0.3, 0.38, 0.3), 0.0, false, false)
	if light:
		_light(at + Vector3(0.6, 3.6, 0), 17.0)


func _light(at: Vector3, reach: float) -> void:
	var o := OmniLight3D.new()
	o.position = at
	o.omni_range = reach
	o.light_color = Color(1.0, 0.8, 0.55)
	o.visible = false
	o.distance_fade_enabled = true
	o.distance_fade_begin = 120.0
	o.distance_fade_length = 40.0
	add_child(o)
	_lamps.append(o)


## the open hall in the middle of the quay: a roof like three sails, the ticket desk, the departure board
func _terminal(kit) -> void:
	var y := TOP
	for i in 3:
		var zc := JETTY_Z - 16.0 + 16.0 * i
		for s in [-1.0, 1.0]:
			var slab := BoxMesh.new()
			slab.size = Vector3(13.0, 0.22, 7.6)
			kit.shape("white_plaster", slab, Transform3D(Basis(Vector3.RIGHT, s * 0.24), Vector3(424.6, y + 4.75, zc + s * 3.6)), false, true)
			var under := BoxMesh.new()
			under.size = Vector3(12.6, 0.05, 7.2)
			kit.shape("wood_ceiling", under, Transform3D(Basis(Vector3.RIGHT, s * 0.24), Vector3(424.6, y + 4.60, zc + s * 3.6)))
			for x in [419.2, 430.0]:
				kit.block("copper", Vector3(x, y, zc + s * 7.0), Vector3(0.24, 4.0, 0.24))
		kit.box("led_warm", Vector3(418.6, y + 5.32, zc - 0.05), Vector3(430.6, y + 5.38, zc + 0.05), false)
		_light(Vector3(424.6, y + 4.0, zc), 15.0)
	# the desk
	kit.box("wood_slat", Vector3(DESK.x - 0.5, y, DESK.z - 2.6), Vector3(DESK.x + 0.5, y + 1.05, DESK.z + 2.6))
	kit.box("marble", Vector3(DESK.x - 0.65, y + 1.05, DESK.z - 2.75), Vector3(DESK.x + 0.65, y + 1.12, DESK.z + 2.75), false)
	for s in [-1.0, 1.0]:
		kit.block("navy", DESK + Vector3(0, 1.12, s * 1.2), Vector3(0.06, 0.42, 0.62), 0.0, false, false)
	var tk := _label("TICKETS", DESK + Vector3(0, 2.0, 0), PI * 0.5, 0.006)
	tk.double_sided = true
	# the departure board, both sides
	var B := Vector3(427.6, y, 181.0)
	kit.block("navy", B + Vector3(0, 1.0, 0), Vector3(0.28, 3.0, 9.4))
	for s in [-1.0, 1.0]:
		kit.block("steel", B + Vector3(0, 0, s * 4.2), Vector3(0.2, 1.0, 0.2))
		var f: Label3D = _label("DEPARTURES", B + Vector3(s * 0.16, 3.62, 0), s * PI * 0.5, 0.0068)
		f.modulate = Color("ffffff")
		var l := _label("", B + Vector3(s * 0.16, 2.2, 0), s * PI * 0.5, 0.0052)
		l.font = SystemFont.new()
		(l.font as SystemFont).font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "Consolas", "Menlo", "monospace"])
		l.font_size = 44
		l.line_spacing = 10.0
		_board.append(l)
	# seats, palms, bunting
	for z in [170.0, 175.5, 205.0]:
		for q in [0.0, 180.0]:
			var b := Basis(Vector3.UP, deg_to_rad(q))
			kit.block("wood_slat", Vector3(422.0, y + 0.42, z) + b * Vector3(0, 0, 0.36), Vector3(4.0, 0.08, 0.6), q)
			kit.block("wood_slat", Vector3(422.0, y + 0.5, z) + b * Vector3(0, 0, 0.05), Vector3(4.0, 0.55, 0.07), q)
			kit.block("steel", Vector3(422.0, y, z) + b * Vector3(1.6, 0, 0.3), Vector3(0.08, 0.42, 0.5), q, false, false)
			kit.block("steel", Vector3(422.0, y, z) + b * Vector3(-1.6, 0, 0.3), Vector3(0.08, 0.42, 0.5), q, false, false)
	for z in [84.0, 104.0, 124.0, 144.0, 158.0, 222.0, 236.0, 256.0, 276.0, 296.0]:
		kit.put("planter_palm", Vector3(419.6, y, z), z * 7.0, Vector3.ONE * 1.5)
	for s in [-1.0, 1.0]:
		for i in 9:
			var a := Vector3(417.6, y + 4.0, JETTY_Z + s * (26.0 + i * 8.5))
			for k in 8:
				var f := (k + 0.5) / 8.0
				var p := a + Vector3(0, -1.6 * f * (1.0 - f) * 2.0, s * 8.5 * f)
				var tri := PrismMesh.new()
				tri.size = Vector3(0.62, 0.62, 0.02)
				kit.shape(["cloth1", "cloth2", "cloth3", "navy"][(i * 8 + k) % 4], tri, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI), p - Vector3(0, 0.31, 0)))
	# the big name on the roof, for the beach and for the sea
	for s in [-1.0, 1.0]:
		var tm := TextMesh.new()
		tm.text = "KOPALA CRUISE TERMINAL"
		tm.font_size = 110
		tm.pixel_size = 0.0205
		tm.depth = 0.2
		tm.curve_step = 5.0
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = _letters
		mi.position = Vector3(424.6 + s * 6.3, y + 6.5, JETTY_Z)
		mi.rotation.y = s * PI * 0.5
		add_child(mi)
	kit.box("copper", Vector3(424.4, y + 5.5, JETTY_Z - 15.5), Vector3(424.8, y + 5.62, JETTY_Z + 15.5), false)


func _label(t: String, at: Vector3, yaw: float, px: float) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = 72
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = Color("ffd27a")
	l.position = at
	l.rotation.y = yaw
	l.double_sided = false
	l.visibility_range_end = 90.0
	add_child(l)
	return l


## barrels, nets of fish, an old cannon, rowing boats (Quaternius' Pirate Kit, CC0)
func _props() -> void:
	for q in [["prop_barrel", Vector3(420.5, TOP, 292.0), 0.3, 1.3], ["prop_barrel", Vector3(421.5, TOP, 292.6), 1.3, 1.3], ["prop_barrel", Vector3(420.8, TOP, 293.4), 2.0, 1.2], ["prop_bucket_fishes", Vector3(423.0, TOP, 290.6), 0.0, 1.0],
			["prop_anchor", Vector3(424.0, TOP + 0.05, 87.0), 0.6, 3.2], ["prop_cannon", Vector3(431.0, TOP + 0.62, 80.0), 1.57, 1.3], ["prop_barrel", Vector3(421.0, TOP, 90.0), 0.0, 1.3], ["prop_bucket_fishes", Vector3(420.4, TOP, 140.0), 2.0, 1.0],
			["ship_small", Vector3(300.0, SEA_Y - 0.55, JETTY_Z + 7.0), 0.1, 1.35], ["ship_small", Vector3(309.0, SEA_Y - 0.55, JETTY_Z - 6.6), 2.9, 1.35]]:
		var n := (load("res://world/pirates/%s.gltf" % q[0]) as PackedScene).instantiate() as Node3D
		add_child(n)
		n.position = q[1]
		n.rotation.y = q[2]
		n.scale = Vector3.ONE * float(q[3])
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visibility_range_end = 160.0
			(mi as MeshInstance3D).create_trimesh_collision()
