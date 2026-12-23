extends Node3D
## CHILOZ TOWER / FIN TOWER INSIDE (2026-12-22, Josaphat: "decorate the interior of Chiloz tower / the Findeco building and make the doors
## open, that building has been there without proper attention"). The baked model (assets chiloz-tower) was a hollow box with a
## door painted on; tools/world_import.gd now leaves its front open and this builds, from the villa kit:
##   * a real glass front with sliding doors that open when you walk up (no loading, no pocket room)
##   * a double-height lobby: reception, chandeliers, two lounges, palms, three aquariums, a cafe bar with tables
##   * two mezzanines with floating stairs: a co-working floor and a gallery lounge over the lobby
##   * the lift (E): JOKACHI LABS on level 12 and the Sky Lounge on level 20, real floors at their real height with glass all
##     round, so you look out over Kopala. Those two are only built while you are up there.
## Frame: x = world x - 20, z = world z + 110 (0 = the front, growing into the building), y = 0 is the lobby floor.

const VillaKit := preload("res://scripts/world/villakit.gd")
const Tank := preload("res://scripts/world/fishtank.gd")
const F := 3.6
const FLOORS := [{"id": "lobby", "label": "G", "name": "Lobby", "y": 0.0}, {"id": "labs", "label": "12", "name": "JOKACHI Labs", "y": 32.0},
	{"id": "sky", "label": "20", "name": "Sky Lounge", "y": 57.4}]
const LIFT := Vector3(0, 0, 24.6)          # where you stand in front of the lift doors (lobby and upper floors alike)

var main: Node
var player: Node3D
var kit: VillaKit
var up: Node3D = null                      # the upper floor you are on
var up_kit: VillaKit
var at := 0                                # index in FLOORS
var doors: Array = []
var lamps: Array = []
const Shell := preload("res://scripts/world/outer_shell.gd")
var shell := Shell.new()
const Lift := preload("res://scripts/world/lift_ride.gd")
var lift: Lift
var opened := 0.0


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "FinTowerInside"
	global_position = Vector3(20.0, -1.1, -110.0)
	kit = VillaKit.new()
	_shell()
	_lobby()
	_side(-1.0)
	_side(1.0)
	kit.build(self, {}, 75.0)
	_doors()
	for q in [Vector3(27.3, 0, 10), Vector3(27.3, 0, 14.4), Vector3(27.3, 0, 18.8)]:
		var t := Tank.new()
		t.position = q
		t.rotation.y = PI / 2
		add_child(t)
	lift = Lift.new()
	add_child(lift)
	lift.setup(main, player, "CHILOZ TOWER", 2.6, 2.4)
	lift.stops = func():
		var L := []
		for i in range(FLOORS.size() - 1, -1, -1):
			L.append({"n": i, "label": FLOORS[i].label, "tip": FLOORS[i].name, "y": FLOORS[i].y})
		return L
	lift.here = func(): return at
	lift.arrive = func(i: int):
		_build_floor(i)
		at = i
		_place_lift()
	_place_lift()
	_label("CHILOZ TOWER", Vector3(0, 5.35, 25.55), 130, Color("ffd98a"))
	_label("HOME OF JOKACHI LABS · FINDECO HOUSE", Vector3(0, 4.5, 25.55), 46, Color("e8e2d4"))
	_label("LIFT", Vector3(0, 2.8, 25.55), 48, Color("ffd98a"))
	_label("CAFE KOPALA", Vector3(-22, 3.0, 33.4), 70, Color("ffd98a"))
	_label("Reception", Vector3(0, 1.02, 17.15), 30, Color("3a2c1c"), PI)
	for l in [Vector3(0, 5.6, 8), Vector3(0, 5.6, 19), Vector3(-22, 2.9, 12), Vector3(-22, 2.9, 27), Vector3(22, 2.9, 12), Vector3(22, 2.9, 27), Vector3(-22, 6.3, 18), Vector3(22, 6.3, 18)]:
		var o := OmniLight3D.new()
		o.position = l
		o.omni_range = 15.0
		o.light_color = Color(1.0, 0.86, 0.66)
		o.distance_fade_enabled = true
		o.distance_fade_begin = 55.0
		o.distance_fade_length = 20.0
		add_child(o)
		lamps.append(o)


func _place_lift() -> void:
	lift.place(to_global(Vector3(0, float(FLOORS[at].y), 25.78)), PI)


## the lift core with a doorway and room for the cabin behind it
func _core(k: VillaKit, hw: float, h: float, z1: float) -> void:
	for s in [-1.0, 1.0]:
		k.box("dark_concrete", Vector3(minf(s * 1.3, s * hw), 0, 25.8), Vector3(maxf(s * 1.3, s * hw), h, z1))
	k.box("dark_concrete", Vector3(-1.3, 2.4, 25.8), Vector3(1.3, h, z1))
	k.box("dark_concrete", Vector3(-1.3, 0, 28.75), Vector3(1.3, 2.4, z1))


func _label(t: String, pos: Vector3, size: int, c: Color, yaw := PI, parent: Node3D = self) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = 0.008
	l.outline_size = 0
	l.modulate = c
	l.position = pos
	l.rotation.y = yaw
	l.visibility_range_end = 60.0
	parent.add_child(l)


func _shell() -> void:
	kit.box("floor_tile", Vector3(-28, -0.6, 0.0), Vector3(28, 0, 35.9))
	kit.box("dark_concrete", Vector3(-3.0, -0.02, 0.2), Vector3(3.0, 0.006, 25.6), false)               # the dark runner to the lift
	kit.box("floor_tile", Vector3(-4, -0.6, -1.4), Vector3(4, -0.02, 0.0))                             # the doorstep
	kit.box("white_plaster", Vector3(-28, 6.95, 0.0), Vector3(28, 7.1, 35.9))                          # ceiling with light coves
	for z in [6.0, 14.0, 22.0]:
		kit.box("led_warm", Vector3(-12, 6.9, z - 0.06), Vector3(12, 6.95, z + 0.06), false)
	for x in [-12.0, 12.0]:
		kit.box("led_warm", Vector3(x - 0.06, 6.9, 2), Vector3(x + 0.06, 6.95, 26), false)
	for x in range(-28, -4, 4):
		kit.put("glass_double_height_4m", Vector3(x, 0, 0))
		kit.put("glass_double_height_4m", Vector3(-x - 4, 0, 0))
	for y in [0.0, F]:
		for x in [-4, 2]:
			kit.put("glass_panel_2m", Vector3(x, y, 0))
	kit.put("glass_door_frame_4m", Vector3(-2, 0, 0))
	kit.put("glass_panel_4m", Vector3(-2, F, 0))
	for y in [0.0, F]:
		for x in range(-24, 32, 4):
			kit.put("wall_plaster_4m", Vector3(x, y, 35.8), 180)
		for z in range(0, 36, 4):
			kit.put("wall_plaster_4m", Vector3(-27.95, y, z + 4 - (0.2 if z == 32 else 0.0)), 90)
			kit.put("wall_plaster_4m", Vector3(27.95, y, z - (0.2 if z == 32 else 0.0)), -90)
	kit.box("white_plaster", Vector3(-28.0, 3.34, 0.0), Vector3(-27.68, 3.66, 35.9))
	kit.box("white_plaster", Vector3(27.68, 3.34, 0.0), Vector3(28.0, 3.66, 35.9))
	kit.box("white_plaster", Vector3(-28.0, 3.34, 35.52), Vector3(28.0, 3.66, 35.9))
	kit.box("black_metal", Vector3(-4.0, 3.36, -0.06), Vector3(4.0, 3.64, 0.06))
	for x in [-14.0, 14.0]:                                       # columns along the hall
		for z in [4.0, 12.0, 28.0, 34.0]:
			kit.put("column_stone", Vector3(x, 0, z), 90, Vector3(0.9, 1.94, 1.6))
	# the back door on the street side (drivers use it)
	kit.box("black_metal", Vector3(-1.3, -0.1, 36.0), Vector3(1.3, 2.7, 36.12), false)
	kit.box("led_warm", Vector3(-1.3, 2.75, 36.0), Vector3(1.3, 2.83, 36.16), false)


func _lobby() -> void:
	# the lift core
	_core(kit, 6.0, 6.95, 33.0)
	for s in [-1.0, 1.0]:
		for k in 2:
			kit.put("wood_slat_panel_2m", Vector3(s * 4.0 - 1.0 + (k - 0.5) * 2.0, 0, 25.8), 0, Vector3(1, 2.04, 1), true)
	_lift_doors(kit, 0.0)
	# reception
	kit.box("wood_slat", Vector3(-2.6, 0, 17.2), Vector3(2.6, 1.0, 17.9))
	kit.box("marble", Vector3(-2.8, 1.0, 17.05), Vector3(2.8, 1.08, 18.05))
	kit.box("led_warm", Vector3(-2.6, 0.04, 17.17), Vector3(2.6, 0.08, 17.2), false)
	for x in [-1.3, 1.3]:
		kit.box("black_metal", Vector3(x - 0.3, 1.12, 17.55), Vector3(x + 0.3, 1.5, 17.58), false)
		_in("bar_stool", Vector3(x, 0, 18.6), 0)
	# chandeliers over the hall
	for z in [8.0, 14.0]:
		_in("chandelier_rings", Vector3(0, 4.95, z), z * 9.0, Vector3(1.6, 1.0, 1.6))
	# two lounges facing each other over the runner
	for s in [-1.0, 1.0]:
		_in("sofa_l", Vector3(s * 9.4, 0, 9.2), 90 if s < 0 else -90)
		_in("coffee_table_marble", Vector3(s * 7.4, 0, 9.6), 90)
		_in("ottoman", Vector3(s * 7.4, 0, 6.6))
		_in("sofa_l", Vector3(s * 9.4, 0, 20.4), 90 if s < 0 else -90)
		_in("coffee_table_marble", Vector3(s * 7.4, 0, 20.8), 90)
		for z in [1.6, 14.8, 24.6]:
			_in("planter_palm", Vector3(s * 5.4, 0, z), z * 40.0, Vector3.ONE * 1.6)
		_in("planter_palm", Vector3(s * 12.4, 0, 1.8), 20.0, Vector3.ONE * 2.0)


func _lift_doors(k: VillaKit, y: float) -> void:
	for s in [-1.0, 1.0]:
		k.box("black_metal", Vector3(minf(s * 1.3, s * 1.5), y, 25.66), Vector3(maxf(s * 1.3, s * 1.5), y + 2.5, 25.8), false)
	k.box("led_warm", Vector3(-1.62, y, 25.68), Vector3(-1.5, y + 2.6, 25.78), false)
	k.box("led_warm", Vector3(1.5, y, 25.68), Vector3(1.62, y + 2.6, 25.78), false)
	k.box("led_warm", Vector3(-1.62, y + 2.5, 25.68), Vector3(1.62, y + 2.6, 25.78), false)


## one side of the building: the ground floor under the mezzanine, the mezzanine and its stairs. s = -1 cafe side, 1 aquarium side
func _side(s: float) -> void:
	for z in range(4, 32, 4):
		for x in [16, 20, 24]:
			kit.put("floor_slab_4m", Vector3(x if s > 0 else -x - 4, F, z))
	# the stairs climb away from the door along the hall edge and arrive on a small landing
	kit.put("stair_floating", Vector3(15.9 if s > 0 else -14.2, 0, 13.5), -90)
	kit.put("floor_slab_2m", Vector3(14 if s > 0 else -16, F, 19.5))
	var x0 := s * 15.95
	for z in range(4, 32, 2):
		if z == 20 or z == 18:
			continue
		kit.put("railing_glass_2m", Vector3(x0, F, z + 2 if s > 0 else z), 90 if s > 0 else -90)
	kit.put("railing_glass_2m", Vector3(s * 14.05, F, 21.5 if s > 0 else 19.5), 90 if s > 0 else -90)
	kit.put("railing_glass_2m", Vector3(14 if s > 0 else -16, F, 21.42))
	for z in [4.02, 31.9]:
		for x in [16, 18, 20, 22, 24, 26]:
			kit.put("railing_glass_2m", Vector3(x if s > 0 else -x - 2, F, z))
	if s < 0:
		# Cafe Kopala
		kit.box("wood_slat", Vector3(-26, 0, 31.2), Vector3(-18, 1.0, 31.9))
		kit.box("marble", Vector3(-26.2, 1.0, 31.0), Vector3(-17.8, 1.08, 32.0))
		kit.box("wood_slat", Vector3(-27, 0, 35.1), Vector3(-17, 2.6, 35.6))
		for y in [1.1, 1.8]:
			kit.box("led_warm", Vector3(-26.8, y, 35.05), Vector3(-17.2, y + 0.04, 35.1), false)
		for i in 5:
			_in("bar_stool", Vector3(-25.0 + i * 1.5, 0, 30.4), 180)
			_in("pendant_light", Vector3(-25.0 + i * 1.5, 2.0, 31.4))
		for z in [9.0, 15.5, 22.0]:
			_in("dining_table", Vector3(-22.5, 0, z), 90, Vector3(0.8, 1, 0.9))
			for k in [-0.7, 0.7]:
				_in("dining_chair", Vector3(-21.65, 0, z + k), 90)
				_in("dining_chair", Vector3(-23.35, 0, z + k), -90)
			_in("planter_palm", Vector3(-26.9, 0, z + 3.2), z * 13.0, Vector3.ONE * 1.4)
		# upstairs: co-working
		for z in [8.0, 14.0, 26.0]:
			_desk(kit, Vector3(-23.0, F, z), 90.0, true)
		_in("bookshelf", Vector3(-27.4, F, 11.0), 90 + 180)
		_in("bookshelf", Vector3(-27.4, F, 17.0), 90 + 180)
		_in("sofa_l", Vector3(-24.5, F, 20.8), -90 + 180)
	else:
		for z in [10.0, 14.4, 18.8]:
			_in("aquarium_wall_4m", Vector3(27.3, 0, z), 90)
		for z in [10.0, 18.8]:
			_in("ottoman", Vector3(23.0, 0, z))
			_in("ottoman", Vector3(23.0, 0, z + 1.4))
		_in("sofa_l", Vector3(20.6, 0, 26.6), 180)
		_in("coffee_table_marble", Vector3(20.0, 0, 28.2))
		_in("bookshelf", Vector3(24.0, 0, 35.5))
		_in("bookshelf", Vector3(19.0, 0, 35.5))
		# upstairs: the gallery lounge
		_in("sofa_l", Vector3(22.0, F, 9.6), 0)
		_in("coffee_table_marble", Vector3(22.6, F, 8.2))
		_in("dining_table", Vector3(22.0, F, 26.0), 0)
		for k in [-0.8, 0.0, 0.8]:
			_in("dining_chair", Vector3(22.0 + k, F, 26.75))
			_in("dining_chair", Vector3(22.0 + k, F, 25.25), 180)
		for z in [7.0, 13.0, 19.0, 25.0]:                         # pictures on the wall
			kit.box("black_metal", Vector3(27.68, F + 1.0, z - 1.1), Vector3(27.75, F + 2.5, z + 1.1), false)
			kit.box(["marble", "wood_ceiling", "stone_wall", "roof_metal"][int(z / 6.0) % 4], Vector3(27.65, F + 1.1, z - 1.0), Vector3(27.68, F + 2.4, z + 1.0), false)
			_in("planter_palm", Vector3(26.9, F, z + 3.0), z * 31.0, Vector3.ONE * 1.3)


## a desk with a glowing screen and a chair; yaw 0 = you sit on the +Z side
func _desk(k: VillaKit, p: Vector3, yaw: float, inside: bool) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	k.put("dining_table", p, yaw, Vector3(0.75, 1, 0.75), inside)
	for x in [-0.45, 0.45]:
		k.put("dining_chair", p + b * Vector3(x, 0, 0.75), yaw, Vector3.ONE, inside)
	if yaw == 0.0:
		for x in [-0.45, 0.45]:
			k.box("black_metal", p + Vector3(x - 0.3, 0.85, -0.12), p + Vector3(x + 0.3, 1.22, -0.09), false)
			k.box("screen", p + Vector3(x - 0.28, 0.87, -0.09), p + Vector3(x + 0.28, 1.2, -0.085), false)
			k.box("black_metal", p + Vector3(x - 0.03, 0.77, -0.12), p + Vector3(x + 0.03, 0.86, -0.08), false)


func _in(part: String, pos: Vector3, yaw := 0.0, scale := Vector3.ONE) -> void:
	kit.put(part, pos, yaw, scale, true)


## two leaves that slide apart
func _doors() -> void:
	var p: Dictionary = VillaKit.parts()["glass_sliding_door"]
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	var mi := MeshInstance3D.new()
	mi.mesh = p.mesh
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(p.faces)
	sh.backface_collision = true
	cs.shape = sh
	b.add_child(cs)
	b.position = Vector3(-0.97, 0, 0)
	add_child(b)
	doors.append(b)


# ------------------------------------------------------------------ upstairs
func _build_floor(i: int) -> void:
	_drop_floor()
	if i == 0:
		return
	var y: float = FLOORS[i].y
	up = Node3D.new()
	up.name = "Level_" + String(FLOORS[i].id)
	up.position.y = y
	add_child(up)
	var k := VillaKit.new()
	up_kit = k
	# the plate inside the shaft: x -14..14, z 9..33, glass all round, the lift core in the middle of the back
	k.box("floor_tile", Vector3(-14, -0.2, 9), Vector3(14, 0, 33))
	k.box("white_plaster", Vector3(-14, 3.42, 9), Vector3(14, 3.55, 33))
	for x in range(-14, 14, 4):
		k.put("glass_panel_4m", Vector3(x, 0, 9))
		k.put("glass_panel_4m", Vector3(x + 4, 0, 33), 180)
	for z in range(9, 33, 4):
		k.put("glass_panel_4m", Vector3(-14, 0, z + 4), 90)
		k.put("glass_panel_4m", Vector3(14, 0, z), -90)
	_core(k, 3.5, 3.42, 30.5)
	_lift_doors(k, 0.0)
	for z in [12.0, 17.0, 22.0]:
		k.box("led_warm", Vector3(-12, 3.38, z - 0.05), Vector3(12, 3.42, z + 0.05), false)
	if FLOORS[i].id == "labs":
		for x in [-10.0, -5.5, 5.5, 10.0]:
			for z in [13.0, 18.0]:
				_desk(k, Vector3(x, 0, z), 0.0, false)
		k.put("dining_table", Vector3(-9.5, 0, 26.5), 0, Vector3(1.4, 1, 1.2))
		for q in [-1.2, 0.0, 1.2]:
			k.put("dining_chair", Vector3(-9.5 + q, 0, 27.4))
			k.put("dining_chair", Vector3(-9.5 + q, 0, 25.6), 180)
		for q in 5:                                              # the server wall
			k.box("black_metal", Vector3(7.0 + q * 1.15, 0, 28.0), Vector3(8.0 + q * 1.15, 2.3, 28.9))
			for r in 7:
				k.box("screen" if (q + r) % 3 else "led_warm", Vector3(7.15 + q * 1.15, 0.3 + r * 0.27, 27.97), Vector3(7.15 + q * 1.15 + 0.2 + 0.09 * ((q * r) % 5), 0.34 + r * 0.27, 28.0), false)
		k.put("sofa_l", Vector3(0, 0, 12.4), 0)
		k.put("coffee_table_marble", Vector3(0.6, 0, 11.0))
		for q in [Vector2(-12.8, 10.4), Vector2(12.8, 10.4), Vector2(-12.8, 31.6), Vector2(4.6, 24.6), Vector2(-4.6, 24.6)]:
			k.put("planter_palm", Vector3(q.x, 0, q.y), q.x * 30.0, Vector3.ONE * 1.3)
		_label("JOKACHI LABS", Vector3(0, 2.95, 25.6), 60, Color("ffd98a"), PI, up)
	else:
		for s in [-1.0, 1.0]:
			k.put("sofa_l", Vector3(s * 9.6, 0, 13.2), 0)
			k.put("coffee_table_marble", Vector3(s * 9.0, 0, 11.6))
			k.put("sofa_l", Vector3(s * 9.6, 0, 20.4), 180)
			k.put("coffee_table_marble", Vector3(s * 9.6, 0, 22.0))
			k.put("planter_palm", Vector3(s * 12.9, 0, 17.0), 0, Vector3.ONE * 1.7)
			k.put("planter_palm", Vector3(s * 4.4, 0, 24.8), 50, Vector3.ONE * 1.4)
		k.box("wood_slat", Vector3(5.5, 0, 28.6), Vector3(12.5, 1.0, 29.3))
		k.box("marble", Vector3(5.3, 1.0, 28.4), Vector3(12.7, 1.08, 29.4))
		for q in 5:
			k.put("bar_stool", Vector3(6.4 + q * 1.3, 0, 27.8), 180)
			k.put("pendant_light", Vector3(6.4 + q * 1.3, 2.0, 28.9))
		_desk(k, Vector3(-9.0, 0, 28.8), 0.0, false)
		k.put("chandelier_rings", Vector3(0, 2.45, 14.5), 0, Vector3(1.5, 0.46, 1.5))
		k.put("ottoman", Vector3(-0.8, 0, 12.0))
		k.put("ottoman", Vector3(0.8, 0, 12.0))
		_label("SKY LOUNGE", Vector3(0, 2.95, 25.6), 60, Color("ffd98a"), PI, up)
	k.build(up, {"screen": _screen()}, 200.0)
	shell.open(main, to_global(Vector3(0, y, 21)), 19.0)
	for q in [Vector3(-8, 2.9, 15), Vector3(8, 2.9, 15), Vector3(-8, 2.9, 27), Vector3(8, 2.9, 27)]:
		var o := OmniLight3D.new()
		o.position = q
		o.omni_range = 13.0
		o.light_color = Color(1.0, 0.86, 0.66)
		o.light_energy = 0.9
		up.add_child(o)


func _screen() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.12, 0.2)
	m.emission_enabled = true
	m.emission = Color(0.25, 0.65, 1.0)
	m.emission_energy_multiplier = 1.1
	return m


func _drop_floor() -> void:
	shell.close()
	if up:
		up.queue_free()
		up = null
		up_kit = null


func ride(i: int) -> void:
	if i == at:
		return
	main.hud.close_panel()
	var trip := clampf(absf(FLOORS[i].y - FLOORS[at].y) / 14.0, 0.8, 4.0)
	main.hud.fade(func():
		go(i)
		main.hud.toast("Ding · " + String(FLOORS[i].name))
		if main.sound:
			main.sound.ui("ding"), trip)


func go(i: int) -> void:
	_build_floor(i)
	at = i
	_place_lift()
	player.teleport(to_global(LIFT + Vector3(0, float(FLOORS[i].y) + 0.1, -0.6)), 0.0, true)


func _panel() -> void:
	var items := []
	for i in range(FLOORS.size() - 1, -1, -1):
		items.append({"label": FLOORS[i].label, "tip": FLOORS[i].name, "current": i == at, "action": ride.bind(i)})
	main.hud.open_panel("CHILOZ TOWER · Lift", items, 3)


## Interaction provider (main.gd)
func best(p: Vector3) -> Dictionary:
	var q := to_local(p)
	if absf(q.x) > 30.0 or q.z < -4.0 or q.z > 38.0:
		return {}
	var d := q.distance_to(LIFT + Vector3(0, float(FLOORS[at].y), 0))
	if d < 2.4 and not lift.busy:
		return {"d": d, "name": "CHILOZ TOWER · " + String(FLOORS[at].name), "actions": [{"label": "Call the lift", "run": lift.board}]}
	return {}


func _process(dt: float) -> void:
	var night: float = main.night
	kit.led.emission_energy_multiplier = 0.6 + night * 0.8
	if up_kit and up_kit.led:
		up_kit.led.emission_energy_multiplier = 0.7 + night * 0.7
	var q := to_local(player.global_position)
	var near := q.length() < 90.0
	for o in lamps:
		o.visible = near and (Settings.villa_lights or absf(o.position.x) < 1.0)      # weak PCs keep the two hall lamps
		o.light_energy = 0.55 + night * 0.6
	var want := 1.0 if Vector2(q.x, q.z).length() < 4.2 and absf(q.y) < 3.0 else 0.0
	if want == 0.0 and near and main.residents:                   # it opens for everybody (people running in from the rain)
		for p in main.residents.people:
			var r := to_local((p.node as Node3D).global_position)
			if Vector2(r.x, r.z).length() < 3.0:
				want = 1.0
	if not is_equal_approx(opened, want):
		opened = move_toward(opened, want, dt * 1.8)
		doors[0].position.x = -0.97 + 1.85 * smoothstep(0.0, 1.0, opened)
	if at > 0 and not lift.busy and (q.y < float(FLOORS[at].y) - 4.0 or q.length() > 120.0):       # teleported away, or fell: the floor goes, you are outside
		if q.length() < 120.0 and q.y > -20.0 and absf(q.x) < 16.0 and q.z > 7.0 and q.z < 35.0 and q.y > 8.0:
			player.teleport(to_global(LIFT + Vector3(0, float(FLOORS[at].y) + 0.1, -0.6)), 0.0, true)
		else:
			at = 0
			_drop_floor()
			_place_lift()
