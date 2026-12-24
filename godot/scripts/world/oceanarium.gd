extends Node3D
## KOPALA OCEANARIUM (2026-12-24, Josaphat: "a really big, extraordinary aquarium museum standing in the ocean at the north").
## Far out at sea, out of sight of the land (Josaphat: "it needs to be far away from the land, that's the whole point of going on a cruise
## and finding yourself on that thing"): about a minute and a half under full sails, north-east of Samfya Pier. You come by ship and go
## ashore at its pier; the ferry brings you home if your ship is gone. Travel only lists it once you have been there.
## The building of world/oceankit/ocean_kit.glb loads in the background when you sail near and goes when you leave; the hall is furnished
## only while you are close. Local frame: the front looks to -Z, the plaza is y 0.
## Under the sea (2026-12-24, second round: "I never found the underground and I didn't find any characters"): the lift right of the doors
## goes 46 m down to oceanarium_below.gd (a great dome, three tunnels, three small domes). People: ocean_crew.gd.

const FILE := "res://world/oceankit/ocean_kit.glb"
const FishKit := preload("res://scripts/world/fishkit.gd")
const SPOT := Vector2(1350.0, -1150.0)
const SEEN := 1500.0                   # loads from this far
const PIER := Vector3(0, 0, -84.0)     # where you step ashore
const DECK := 4.2                      # height of the plaza (the sea is at -0.32)
const FLOOR := 1.6                     # the hall's floor over the plaza
const HALL := Vector3(0, FLOOR, 9)
const NEAR := 85.0
const Below := preload("res://scripts/world/oceanarium_below.gd")
const Crew := preload("res://scripts/world/ocean_crew.gd")
const Lift := preload("res://scripts/world/lift_ride.gd")
const DOWN := -50.2                    # the halls' floor from the plaza: 46 m under the sea
const LIFT_A := 22.0                   # the lift stands right of the doors as you come in
const LIFT_R := 16.4
const STOPS := [{"n": 0, "label": "G", "tip": "Main hall", "y": 0.0}, {"n": 1, "label": "-1", "tip": "Halls under the sea", "y": -46.0}]

var main: Node
var player: Node3D
var ready_ := false
var inside: Node3D                     # the furniture, while you are near
var found := false
var _asked := false
var _coming := false                   # Travel is bringing you here: do not unload it before you arrive
var _parts := {}
var _mats := {}                        # name -> material shared by every part
var _water: ShaderMaterial
var _schools: Array = []               # [node, speed] big tank
var _walls: Array = []                 # [[3 schools], phase]
var _doors: Array = []
var _open := 0.0
var _lamps: Array = []
var _night := -1.0
var _sign_mat: StandardMaterial3D
var _t := 0.0
var lift: Lift                         # made once, stays (its buttons live in the HUD)
var at := 0                            # 0 the hall, 1 under the sea
var below: Below = null
var crew: Crew = null                  # upstairs; the ones below are below.crew
var crew_down: Crew = null


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Oceanarium"
	position = Vector3(SPOT.x, DECK, SPOT.y)
	var to: Vector3 = main.sea.pier_end - position                 # the front looks to Samfya Pier: that is where you come from
	rotation.y = atan2(-to.x, -to.z)
	var sv = GameData.load_save("oceanarium")
	found = sv is Dictionary and bool(sv.get("found", false))


## the ships stay clear of the platform and its pier (ship.gd)
func blocks(p: Vector3, room := 9.0) -> bool:
	if Vector2(p.x - SPOT.x, p.z - SPOT.y).length() > 120.0:
		return false
	var q := to_local(p)
	return Vector2(q.x, q.z).length() < 49.0 + room or (absf(q.x) < 4.5 + room and q.z < 0.0 and q.z > -88.0 - room) or (absf(q.x + 12.5) < 5.0 + room and absf(q.z + 72.0) < 13.0 + room)


func _ship_near() -> Node3D:
	for sh in main.sea.ships:
		var q := to_local((sh as Node3D).global_position)
		if Vector2(q.x - PIER.x, q.z - PIER.z).length() < 75.0:
			return sh
	return null


func arrive() -> void:
	player.teleport(to_global(PIER + Vector3(0, 0.3, 0)), rotation.y + PI, true)
	if not found:
		found = true
		var sv = GameData.load_save("oceanarium")
		var o: Dictionary = sv if sv is Dictionary else {}
		o.found = true
		GameData.write_save("oceanarium", o)
		main.hud.toast("You found the KOPALA OCEANARIUM! Inside, the lift right of the doors goes under the sea.", 7.0)
	else:
		main.hud.toast("Kopala Oceanarium", 3.0)


## from the Travel popup: the building may have to be loaded first
func travel_to() -> void:
	await open_up()
	arrive()


## the building there this very moment
func open_up() -> void:
	_coming = true
	if not ready_:
		if not _asked:
			_asked = true
			ResourceLoader.load_threaded_request(FILE)
		_load()
		await get_tree().physics_frame                            # its floor has to be there before you are put on it
		await get_tree().physics_frame
	_coming = false


func _ashore() -> void:
	var sh: Node3D = main.sea.cur
	if sh.piloting:
		sh.leave_helm()
	sh.left_behind()
	main.sea._fade(arrive)


func _home() -> void:
	main.sea._fade(func():
		player.teleport(main.sea.pier_end + Vector3(-2.0, 0.4, 0.0), -PI * 0.5, true)
		main.hud.toast("The ferry brought you back to Samfya Pier.", 3.0))


## Interaction provider (main.gd)
func best(p: Vector3) -> Dictionary:
	if not ready_ or lift.busy:
		return {}
	if inside or at == 1:
		var dl := p.distance_to(lift.to_global(Vector3(0, 0, 1.2)))
		var people: Crew = crew_down if at == 1 else crew
		var o: Dictionary = people.best(p) if people else {}
		if dl < 1.9 or (dl < 2.6 and o.is_empty()):
			return {"d": minf(dl, 0.2), "name": "Lift", "actions": [{"label": "Down to the halls under the sea" if at == 0 else "Up to the main hall", "run": lift.board.bind(1 - at)}]}
		if not o.is_empty() or at == 1:
			return o
	var sh := _ship_near()
	if sh and (sh.piloting or sh.has_on_deck(p)):
		var acts := [{"label": "Go ashore", "run": _ashore}]
		acts.append({"label": "Let go of the wheel", "run": sh.leave_helm} if sh.piloting else {"label": "Take the helm", "run": sh.take_helm})
		return {"d": -1.0, "name": "Kopala Oceanarium · pier", "actions": acts}
	var d := p.distance_to(to_global(PIER))
	if d < 9.0:
		var acts := []
		if sh:
			acts.append({"label": "Board %s" % sh.ship_name, "run": main.sea._board.bind(sh)})
		acts.append({"label": "Take the ferry to Samfya Pier", "run": _home})
		return {"d": d, "name": "Kopala Oceanarium · pier", "actions": acts}
	return {}


func _load() -> void:
	ready_ = true
	var root: Node = (ResourceLoader.load_threaded_get(FILE) as PackedScene).instantiate()
	for n in root.get_children():
		root.remove_child(n)
		(n as Node3D).position = Vector3.ZERO
		_parts[String(n.name)] = n
		var mesh := (n as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var mt := mesh.surface_get_material(s)
			_mats[mt.resource_name] = mt if not _mats.has(mt.resource_name) else _mats[mt.resource_name]
	root.free()
	_water = FishKit.water()
	_put(self, "oceanarium", Vector3.ZERO)
	var x := -47.6
	for i in 2:
		_put(self, "pier_20m", Vector3(0, 0, x - 20.0 * i))
	var stop := StaticBody3D.new()                                  # a rail at the end of the pier
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(7.6, 1.1, 0.15)
	cs.shape = sh
	cs.position = Vector3(0, 0.55, x - 40.0)
	stop.add_child(cs)
	add_child(stop)
	for sx in [-1.9, 1.9]:
		_put(self, "railing_4m", Vector3(sx, -0.22, x - 39.9))
	_put(self, "ferry", Vector3(-12.5, -DECK - 0.32, -72), PI)
	_name_sign()
	_build_doors()
	for s in [-1.0, 1.0]:                                          # the plaza
		_put(self, "fountain", Vector3(s * 19, 0, -27))
		for q in [Vector3(12, 0, -39), Vector3(29, 0, -30), Vector3(35, 0, -17)]:
			_put(self, "planter_box", Vector3(s * q.x, 0, q.z), -s * q.x * 0.03)
		for q in [Vector3(9.5, 0, -22), Vector3(12, 0, -34), Vector3(25, 0, -36), Vector3(28, 0, -23)]:
			_put(self, "lamp_post", Vector3(s * q.x, 0, q.z))
		_put(self, "bench_lit", Vector3(s * 24.5, 0, -30.5), PI * 0.5 * s + PI)
		_put(self, "jelly_column", Vector3(s * 36, 0.5, -1), 0.0, 1.45)
	_build_lift()
	for q in [[Vector3(0, 6, -26), 26.0, Color(1.0, 0.8, 0.52)], [Vector3(-24, 5, -12), 24.0, Color(1.0, 0.74, 0.44)], [Vector3(24, 5, -12), 24.0, Color(1.0, 0.74, 0.44)]]:
		_lamp(self, q[0], q[1], q[2], 1.6)


func _put(parent: Node3D, part: String, at: Vector3, yaw := 0.0, k := 1.0) -> Node3D:
	var n := (_parts[part] as Node3D).duplicate() as MeshInstance3D
	for s in n.mesh.get_surface_count():
		var nm := n.mesh.surface_get_material(s).resource_name
		n.set_surface_override_material(s, _water if nm == "ocean" else _mats[nm])
	parent.add_child(n)
	n.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * k), at)
	return n


func _lamp(parent: Node3D, at: Vector3, reach: float, c: Color, e: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = at
	o.omni_range = reach
	o.light_color = c
	o.light_energy = e
	o.set_meta("e", e)
	o.distance_fade_enabled = true
	o.distance_fade_begin = 130.0
	o.distance_fade_length = 40.0
	parent.add_child(o)
	if parent == self:
		_lamps.append(o)
	return o


func _unload() -> void:
	ready_ = false
	_asked = false
	inside = null
	crew = null
	_go_down(false)
	at = 0
	_eyes(null)
	for c in get_children():
		if c != lift:
			c.queue_free()
	lift.visible = false
	for n in _parts.values():
		(n as Node).queue_free()
	for a in [_parts, _mats, _schools, _walls, _doors, _lamps]:
		a.clear()
	_night = -1.0
	_open = 0.0


# ------------------------------------------------------------------ the lift and what is under the sea
func _build_lift() -> void:
	if lift == null:
		lift = Lift.new()
		add_child(lift)
		lift.setup(main, player, "KOPALA OCEANARIUM")
		lift.stops = func(): return [STOPS[0], STOPS[1]]
		lift.here = func(): return at
		lift.arrive = _arrive
	lift.visible = true
	_place_lift()
	_housing(self, _at(LIFT_R, LIFT_A), -deg_to_rad(LIFT_A))


func _place_lift() -> void:
	if at == 1:
		lift.place(to_global(Vector3(0, DOWN, 0) + Below.LIFT_AT), PI)
	else:
		lift.place(to_global(_at(LIFT_R, LIFT_A)), -deg_to_rad(LIFT_A))
	lift.label_out("▲ MAIN HALL" if at == 1 else "▼ UNDER THE SEA")


func _arrive(n: int) -> void:
	if n == 1:
		_go_down(true)
	at = n
	_place_lift()
	_eyes(below.env if at == 1 else null)
	if inside:
		inside.visible = at == 0
	if crew:
		crew.process_mode = Node.PROCESS_MODE_INHERIT if at == 0 else Node.PROCESS_MODE_DISABLED


func _eyes(e: Environment) -> void:
	player.camera.environment = e
	lift._cam.environment = e


## makes or drops the halls
func _go_down(on: bool) -> void:
	if on and below == null:
		below = Below.new()
		add_child(below)
		below.position.y = DOWN
		below.setup(self)
		_housing(below, Below.LIFT_AT, PI)
		crew_down = Crew.new()
		below.add_child(crew_down)
		crew_down.setup(self, "sea")
	elif not on and below:
		below.queue_free()
		below = null
		crew_down = null


## the sea asks (water.gd): is this point inside the halls, or in the lift?
func dry(p: Vector3) -> bool:
	return below != null and p.y < -20.0 and Below.holds(below.to_local(p))


func down() -> bool:
	return at == 1


## stone and copper round the cabin; at = its doorway, +Z of `yaw` = the room
func _housing(parent: Node3D, where: Vector3, yaw: float) -> void:
	var b := StaticBody3D.new()
	parent.add_child(b)
	b.transform = Transform3D(Basis(Vector3.UP, yaw), where)
	for q in [["stone_dark", -1.62, -1.34, 0.0, 3.2, -3.0, 0.1, true], ["stone_dark", 1.34, 1.62, 0.0, 3.2, -3.0, 0.1, true], ["stone_dark", -1.62, 1.62, 0.0, 3.2, -3.2, -2.95, true],
			["stone_dark", -1.34, -0.95, 0.0, 2.45, -0.05, 0.1, true], ["stone_dark", 0.95, 1.34, 0.0, 2.45, -0.05, 0.1, true], ["stone_dark", -1.34, 1.34, 2.45, 3.2, -0.05, 0.1, true],
			["stone_dark", -1.62, 1.62, 3.2, 3.3, -3.2, 0.1, true], ["copper", -1.72, 1.72, 3.3, 3.42, -3.3, 0.2, false], ["copper", -1.0, -0.93, 0.0, 2.5, 0.08, 0.14, false],
			["copper", 0.93, 1.0, 0.0, 2.5, 0.08, 0.14, false], ["copper", -1.0, 1.0, 2.44, 2.5, 0.08, 0.14, false], ["led_warm", -1.5, 1.5, 3.12, 3.2, 0.1, 0.14, false]]:
		var lo := Vector3(q[1], q[3], q[5])
		var hi := Vector3(q[2], q[4], q[6])
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = hi - lo
		mi.mesh = bm
		mi.material_override = _mats[q[0]]
		mi.position = (lo + hi) * 0.5
		b.add_child(mi)
		if q[7]:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = bm.size
			cs.shape = sh
			cs.position = mi.position
			b.add_child(cs)


## words on the slanted screen of an info stand (part info_stand at `where`, front to its -Z)
func board(parent: Node3D, where: Vector3, yaw: float, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 44
	l.pixel_size = 0.00092
	l.outline_size = 5
	l.outline_modulate = Color("04141d")
	l.modulate = Color("04141d")
	l.double_sided = false
	l.visibility_range_end = 9.0
	parent.add_child(l)
	l.transform = Transform3D(Basis(Vector3.UP, yaw + PI) * Basis(Vector3.RIGHT, deg_to_rad(-58.7)), where + Basis(Vector3.UP, yaw) * Vector3(0, 1.325, -0.066))


## gold letters standing on the curved name band, one by one
func _name_sign() -> void:
	_sign_mat = StandardMaterial3D.new()
	_sign_mat.albedo_color = Color("f2c462")
	_sign_mat.metallic = 0.6
	_sign_mat.roughness = 0.3
	_sign_mat.emission_enabled = true
	_sign_mat.emission = Color("ffb84a")
	var wide := 0.0
	var row := []
	for ch in "KOPALA OCEANARIUM":
		var tm := TextMesh.new()
		tm.text = ch
		tm.font_size = 128
		tm.pixel_size = 0.0145
		tm.depth = 0.22
		tm.curve_step = 4.0
		var w: float = 0.75 if ch == " " else tm.get_aabb().size.x + 0.2
		row.append([ch, tm, w])
		wide += w
	var x := wide * 0.5
	for p in row:
		x -= float(p[2]) * 0.5
		if p[0] != " ":
			var mi := MeshInstance3D.new()
			mi.mesh = p[1]
			mi.material_override = _sign_mat
			mi.position = Vector3(x, 13.1 - pow(x / 11.5, 2) * 2.6, -15.3)
			mi.rotation = Vector3(0, PI, atan(2.0 * x / (11.5 * 11.5) * 2.6))
			add_child(mi)
		x -= float(p[2]) * 0.5


## glass doors in the 6 m doorway of the hall; the glass above them is fixed
func _build_doors() -> void:
	var bx := func(par: Node3D, a: Vector3, b: Vector3, m: Material):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b - a
		mi.mesh = bm
		mi.material_override = m
		mi.position = (a + b) * 0.5
		par.add_child(mi)
	var z := -11.9
	bx.call(self, Vector3(-3.0, 5.3, z - 0.02), Vector3(3.0, 7.4, z + 0.02), _mats["clear"])
	bx.call(self, Vector3(-3.0, 5.1, z - 0.1), Vector3(3.0, 5.3, z + 0.1), _mats["copper"])
	for s in [-1.0, 1.0]:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		add_child(b)
		bx.call(b, Vector3(-1.45, 0.05, -0.015), Vector3(1.45, 3.45, 0.015), _mats["clear"])
		for q in [[-1.5, -1.4, 0.0, 3.5], [1.4, 1.5, 0.0, 3.5], [-1.5, 1.5, 0.0, 0.16], [-1.5, 1.5, 3.38, 3.5]]:
			bx.call(b, Vector3(q[0], q[2], -0.035), Vector3(q[1], q[3], 0.035), _mats["copper"])
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(3.0, 3.5, 0.08)
		cs.shape = sh
		cs.position.y = 1.75
		b.add_child(cs)
		b.position = Vector3(s * 1.5, FLOOR, z)
		_doors.append([b, s])


func _at(r: float, deg: float, y := 0.0) -> Vector3:           # round the middle of the hall; 0 = the door side, 90 = +X
	var a := deg_to_rad(deg)
	return HALL + Vector3(sin(a) * r, y, -cos(a) * r)


const TEXTS := ["CLOWNFISH\nLives in a house that stings everyone\nbut him. The landlord dream.", "REEF FISH\nThey sleep with their eyes open.\nLike a night guard, but reliable.",
	"CORAL\nLooks like a plant, is an animal,\nbuilds like a contractor. On time, too.", "SCHOOLS\nNobody leads. Everybody turns at once.\nNo meeting was held.", "THE SEA\nZambia has no coast.\nKopala did not let that stop it."]


## Everything in the hall
func _furnish() -> void:
	inside = Node3D.new()
	add_child(inside)
	# the great round tank in the middle, a whale over it
	_put(inside, "tank_round", HALL, 0.0, 2.7)
	for i in 4:
		_put(inside, "floor_band_90", HALL + Vector3(0, 0.005, 0), PI * 0.5 * i, 1.15)
	for k in 3:
		var sc: MultiMeshInstance3D = FishKit.school(k, 12)
		for i in 12:
			var a := i * 0.52 + k * 0.21
			var r := 1.6 + 2.0 * fmod(i * 0.61 + k * 0.3, 1.0)
			sc.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(Vector3(cos(a), 0, -sin(a)), Vector3.UP).scaled(Vector3.ONE * (0.6 + 0.5 * fmod(i * 0.37, 1.0))),
				Vector3(sin(a) * r, 3.9 + 4.3 * fmod(i * 0.277 + k * 0.33, 1.0), cos(a) * r)))
		inside.add_child(sc)
		sc.position = HALL
		_schools.append([sc, 0.16 + 0.05 * k])
	var whale := _put(inside, "whale_skeleton", HALL + Vector3(0, 15.6, 0), 0.5, 1.5)
	for x in [-4.0, 0.0, 4.5]:                                     # its cables
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = 0.02
		cm.height = 9.0
		cm.radial_segments = 5
		c.mesh = cm
		c.material_override = _mats["frame"]
		c.position = whale.position + Basis(Vector3.UP, 0.5) * Vector3(x, 4.6, 0)
		inside.add_child(c)
	# five sea windows along the back, seats before them, columns between
	for d in [110.0, 145.0, 180.0, 215.0, 250.0]:
		_put(inside, "aquarium_wall_6m", _at(17.4, d), PI - deg_to_rad(d))
		var trio := []
		for k in 3:
			var sc: MultiMeshInstance3D = FishKit.school(k, 4)
			sc.transform = Transform3D(Basis(Vector3.UP, PI - deg_to_rad(d)), _at(17.4, d))
			inside.add_child(sc)
			trio.append(sc)
		_walls.append([trio, d])
		_put(inside, "bench_lit", _at(12.6, d), -deg_to_rad(d))
		_put(inside, "info_stand", _at(15.0, d + 13.0), PI - deg_to_rad(d + 13.0))
		board(inside, _at(15.0, d + 13.0), PI - deg_to_rad(d + 13.0), TEXTS[int((d - 110.0) / 35.0)])
	for d in [92.5, 127.5, 162.5, 197.5, 232.5, 267.5]:
		_put(inside, "pillar_5m", _at(18.4, d), -deg_to_rad(d))
	for d in [48.0, 76.0, 284.0, 312.0]:
		_put(inside, "jelly_column", _at(16.6, d), d)
		_lamp(inside, _at(14.6, d, 2.6), 7.0, Color(0.72, 0.42, 1.0), 1.4)
	var desk := PI - deg_to_rad(322.0)                             # it looks into the hall
	_put(inside, "ticket_desk", _at(12.6, 322.0), desk)
	_text("TICKETS", _at(12.6, 322.0) + Basis(Vector3.UP, desk) * Vector3(0, 3.2, -2.86), desk + PI, 90)
	_put(inside, "gift_stand", _at(13.4, 40.0), -deg_to_rad(40.0) + PI)
	_put(inside, "touch_pool", _at(10.4, 82.0))
	_put(inside, "touch_pool", _at(10.4, 278.0))
	_put(inside, "coral_planter", _at(17.4, 338.0))                # its twin made room for the lift
	var big := _at(LIFT_R - 0.25, LIFT_A)
	_text("HALLS UNDER THE SEA", big + Vector3(0, 3.95, 0), -deg_to_rad(LIFT_A), 104)
	_text("▼ sharks · jellyfish · food ▼", big + Vector3(0, 3.6, 0), -deg_to_rad(LIFT_A), 56)
	for q in [["UNDER", 2.62, 150], ["THE SEA", 2.02, 150], ["lift this way ▶", 1.5, 74]]:   # on the side you see from the doors
		_text(q[0], _at(LIFT_R, LIFT_A) + Basis(Vector3.UP, -deg_to_rad(LIFT_A)) * Vector3(-1.64, q[1], -1.5), -deg_to_rad(LIFT_A) - PI * 0.5, q[2])
	_lamp(inside, _at(LIFT_R - 2.6, LIFT_A - 14.0, 3.2), 7.0, Color(1.0, 0.86, 0.62), 1.6)
	_lamp(inside, _at(LIFT_R - 2.2, LIFT_A, 3.4), 7.0, Color(0.4, 0.85, 1.0), 2.0)
	crew = Crew.new()
	inside.add_child(crew)
	crew.setup(self, "hall")
	for q in [[_at(9.0, 0, 7.5), 17.0], [_at(11.0, 120, 7.0), 16.0], [_at(11.0, 240, 7.0), 16.0]]:
		_lamp(inside, q[0], q[1], Color(1.0, 0.84, 0.6), 1.5)
	_lamp(inside, HALL + Vector3(0, 6.0, 5.4), 13.0, Color(0.35, 0.75, 1.0), 1.6)
	_lamp(inside, HALL + Vector3(0, 12.5, 0), 15.0, Color(0.45, 0.75, 1.0), 1.3)
	for n in inside.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _text(t: String, at: Vector3, yaw: float, size: int) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = 0.005
	l.outline_size = 0
	l.modulate = Color("ffd98a")
	l.position = at
	l.rotation.y = yaw
	inside.add_child(l)


func _process(dt: float) -> void:
	var far := Vector2(player.global_position.x - SPOT.x, player.global_position.z - SPOT.y).length()
	if not ready_:
		if not _asked and far < SEEN:
			_asked = true
			ResourceLoader.load_threaded_request(FILE)
		if _asked and ResourceLoader.load_threaded_get_status(FILE) == ResourceLoader.THREAD_LOAD_LOADED:
			_load()
		return
	if far > SEEN + 500.0 and not _coming:                                          # back on land: all of it goes
		_unload()
		return
	var q := to_local(player.global_position)
	var d := Vector2(q.x, q.z).length()
	if not lift.busy:
		if at == 1 and not dry(player.global_position + Vector3.UP * 0.6):   # you left some other way (Travel, a black out)
			_arrive(0)
		if at == 0:                                                 # a diver sees the halls from outside
			var deep := d < 80.0 and player.global_position.y < -16.0
			if deep and below == null:
				_go_down(true)
			elif below and not deep and (d > 95.0 or player.global_position.y > -10.0):
				_go_down(false)
	if inside == null and d < NEAR:
		_furnish()
	elif inside and d > NEAR + 45.0:
		inside.queue_free()
		inside = null
		crew = null
		_schools.clear()
		_walls.clear()
	var want := 1.0 if Vector2(q.x, q.z + 11.9).length() < 6.0 and q.y > -1.0 and q.y < 8.0 else 0.0
	if not is_equal_approx(want, _open):
		_open = move_toward(_open, want, dt * 1.6)
		for l in _doors:
			(l[0] as Node3D).position.x = float(l[1]) * (1.5 + 2.75 * smoothstep(0.0, 1.0, _open))
	if absf(float(main.night) - _night) > 0.02:                    # at night the petals, the letters and the lamps glow
		_night = main.night
		(_mats["shell_in"] as StandardMaterial3D).emission_energy_multiplier = 0.12 + 0.95 * _night
		(_mats["led_warm"] as StandardMaterial3D).emission_energy_multiplier = 1.0 + 1.8 * _night
		(_mats["glass"] as StandardMaterial3D).emission_energy_multiplier = 0.06 + 0.40 * _night
		_sign_mat.emission_energy_multiplier = 0.25 + 1.9 * _night
		for o in _lamps:
			o.light_energy = float(o.get_meta("e")) * _night
			o.visible = _night > 0.05 and Settings.villa_lights
	if inside == null or d > 60.0 or at == 1:
		return
	_t += dt
	for s in _schools:
		(s[0] as Node3D).rotation.y += float(s[1]) * dt
	for w in _walls:
		for k in 3:
			for i in 4:
				var a: float = _t * (0.14 + 0.03 * i) + i * 1.9 + k * 0.8 + float(w[1])
				var c := cos(a)
				var dir := Vector3(signf(c) * maxf(absf(c), 0.05), 0.0, 0.45 * (1.0 - absf(c)) * signf(sin(a)))
				(w[0][k] as MultiMeshInstance3D).multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP).scaled(Vector3.ONE * (0.42 + 0.1 * i)),
					Vector3(sin(a) * 1.7, 1.75 + fmod(i * 0.37 + k * 0.23, 1.0) * 1.35 + 0.08 * sin(a * 2.1), 0.35 + 0.25 * k)))
