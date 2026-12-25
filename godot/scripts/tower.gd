extends Node3D
## JOKACHI TOWER inside: ground lobby, 24 floors and the rooftop, from the tower package
## (tower/lvlNN_v1.glb + tower/tower_v1.json, the same files the web game streams).
##
##  * 2026-12-24: you walk in and out through real sliding doors (the lobby stands exactly where the baked tower stands; the
##    doorway is cut out of both, scripts/world/cutter.gd). It loads when you come near. No button, no black screen.
##  * LIFT: scripts/world/lift_ride.gd. The stairs button is gone (Josaphat: "how can stairs be loading").
##  * Streaming: only the floor you are on and the ones next to it are loaded; everything is released when you leave.
##  * Floor 24 (owners' floor) belongs to Josaphat and Corin. It has no button and no stairs for anybody else.
##    Until sign-in exists in the app (phase G5) nobody counts as an owner, so it stays locked for everyone.

const ROOF := 25
const OWNERS_LEVEL := 24
const STYLE := {"reception": "Reception", "open_classic": "Open office", "hex_coffer": "Hex lounge",
	"colonnade": "Colonnade", "executive": "Executive", "sky_lounge": "Sky lounge", "roof": "Rooftop deck"}

var main: Node
var player: CharacterBody3D
var meta := {}
var base := Vector3(20, -1.166, -172)     # tower origin: plan centre at ground level (spots.json "tower")
var level := -1                           # -1 = outside
var loaded := {}                          # level -> Node3D
var fit: Node3D                           # 2026-12-22: what fills the floor you are on (scripts/world/tower_fit.gd)
const Fit := preload("res://scripts/world/tower_fit.gd")
const Shell := preload("res://scripts/world/outer_shell.gd")
var shell := Shell.new()
const Cutter := preload("res://scripts/world/cutter.gd")
const Lift := preload("res://scripts/world/lift_ride.gd")
var lift: Lift
var doorway: Node3D
var _leaves: Array = []
var _door_k := 0.0
const DOOR_BOX := AABB(Vector3(-2.15, 0.08, 25.7), Vector3(4.3, 3.27, 2.9))      # tools/world_import.gd cuts the same box out of the city
var owner_access := false                 # becomes true when the signed-in account is Josaphat's or Corin's (G5)


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p
	var f := FileAccess.open("res://tower/tower_v1.json", FileAccess.READ)
	meta = JSON.parse_string(f.get_as_text())
	var t: Dictionary = main.spots.get("tower", {})
	if t.has("y"):
		base = Vector3(float(t.x), float(t.y), float(t.z))
	_build_doors()
	lift = Lift.new()
	add_child(lift)
	lift.setup(main, player, "JOKACHI TOWER")
	lift.stops = func(): return floors().map(func(n): return {"n": n, "label": label_of(n), "tip": name_of(n), "y": elev_of(n)})
	lift.here = func(): return level
	lift.prepare = _preload
	lift.arrive = func(n: int):
		level = n
		_want(n)
	lift.visible = false


## two tall glass leaves in a gold frame at the main entrance; they open for you
func _build_doors() -> void:
	doorway = Node3D.new()
	doorway.position = base + Vector3(0, 0.03, 27.0)
	add_child(doorway)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("d8b068")
	gold.metallic = 0.6
	gold.roughness = 0.35
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.82, 0.95, 0.25)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	var bx := func(par: Node3D, a: Vector3, b: Vector3, m: Material):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b - a
		mi.mesh = bm
		mi.material_override = m
		mi.position = (a + b) * 0.5
		par.add_child(mi)
	for s in [-1.0, 1.0]:
		bx.call(doorway, Vector3(s * 2.17 - 0.08, 0, -0.14), Vector3(s * 2.17 + 0.08, 3.4, 0.14), gold)
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		doorway.add_child(b)
		bx.call(b, Vector3(-1.04, 0.05, -0.015), Vector3(1.04, 3.2, 0.015), glass)
		for q in [[-1.05, -0.97, 0.0, 3.26], [0.97, 1.05, 0.0, 3.26], [-1.05, 1.05, 0.0, 0.14], [-1.05, 1.05, 3.16, 3.26]]:
			bx.call(b, Vector3(q[0], q[2], -0.03), Vector3(q[1], q[3], 0.03), gold)
		bx.call(b, Vector3(-s * 0.86 - 0.025, 0.8, 0.03), Vector3(-s * 0.86 + 0.025, 1.8, 0.08), gold)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(2.1, 3.26, 0.08)
		cs.shape = sh
		cs.position.y = 1.63
		b.add_child(cs)
		b.position.x = s * 1.05
		_leaves.append([b, s])
	bx.call(doorway, Vector3(-2.25, 3.26, -0.14), Vector3(2.25, 3.42, 0.14), gold)
	var l := Label3D.new()
	l.text = "JOKACHI TOWER"
	l.font_size = 96
	l.pixel_size = 0.004
	l.modulate = Color("ffd98a")
	l.outline_size = 0
	l.position = Vector3(0, 3.66, 0.2)
	doorway.add_child(l)


func _preload(n: int) -> void:
	for k in [n - 1, n, n + 1]:
		if k >= 0 and k <= ROOF and not loaded.has(k) and may_be(k):
			ResourceLoader.load_threaded_request("res://tower/" + String(meta.levels[k].glb))


## The entrance, every frame: load the lobby when you come near, slide the doors, know whether you are in or out.
func _entrance(dt: float) -> void:
	if lift.busy or level > 0:
		return
	var q := player.global_position - base
	var d := Vector2(q.x, q.z - 27.0).length()
	var near_y := q.y > -2.0 and q.y < 6.0
	if level < 0:
		if near_y and d < 34.0 and not loaded.has(0) and not has_meta("asked"):
			set_meta("asked", true)
			_preload(0)
		if near_y and d < 16.0 and not loaded.has(0):
			_want(0)
			shell.close()                                          # you are still outside
		elif loaded.has(0) and d > 30.0:
			_release()
			remove_meta("asked")
		if near_y and loaded.has(0) and absf(q.x) < 2.2 and q.z < 26.6 and q.z > 20.0:
			level = 0
			_want(0)
			shell.open(main, at(0, [0, 0, 0]), float(meta.levels[0].r))
			main.hud.toast("JOKACHI TOWER · Ground lobby")
	elif near_y and q.z > 27.5 and Vector2(q.x, q.z).length() > 27.4:
		level = -1
		shell.close()
		main.hud.toast("KOPALA City")
	var want := 1.0 if near_y and d < 4.6 and loaded.has(0) else 0.0
	if not is_equal_approx(want, _door_k):
		_door_k = move_toward(_door_k, want, dt * 1.7)
		for l in _leaves:
			(l[0] as Node3D).position.x = float(l[1]) * (1.05 + 1.98 * smoothstep(0.0, 1.0, _door_k))


static func elev_of(n: int) -> float:
	return 0.0 if n <= 0 else 7.0 + 4.5 * (n - 1)


static func label_of(n: int) -> String:
	return "G" if n == 0 else ("R" if n == ROOF else str(n))


func name_of(n: int) -> String:
	var L: Dictionary = meta.levels[n]
	var nm := "Ground lobby" if n == 0 else ("Rooftop" if n == ROOF else ("Owners' floor" if n == OWNERS_LEVEL else "Floor %d" % n))
	return "%s · %s" % [nm, Fit.title(n) if n != OWNERS_LEVEL else STYLE.get(L.style, "")] if n != ROOF and n != 0 else nm


func may_be(n: int) -> bool:
	return n != OWNERS_LEVEL or owner_access


func floors() -> Array:
	var out := []
	for n in range(ROOF, -1, -1):
		if may_be(n):
			out.append(n)
	return out


## tower-local point (x, y above the level floor, z) -> world
func at(n: int, local: Array) -> Vector3:
	return base + Vector3(float(local[0]), elev_of(n) + float(local[1]), float(local[2]))


# --------------------------------------------------------------------------- streaming
func _want(n: int) -> void:
	for k in [n - 1, n, n + 1]:
		if k >= 0 and k <= ROOF and not loaded.has(k) and may_be(k):
			var scn: PackedScene = load("res://tower/" + String(meta.levels[k].glb))
			var node: Node3D = scn.instantiate()
			node.name = "JT_LEVEL_%d" % k
			node.position = base + Vector3(0, elev_of(k), 0)
			if k == 0:
				Cutter.tree(node, DOOR_BOX)
			_open_shaft(node)
			_light(node, k)
			add_child(node)
			loaded[k] = node
			_indoors(node, k)
	for k in loaded.keys():
		if absi(k - n) > 1:
			loaded[k].queue_free()
			loaded.erase(k)
	for k in loaded:                                            # the floor above has its underside exactly at this ceiling: they flickered
		loaded[k].visible = k == n
	_furnish(n)
	lift.visible = n != ROOF or loaded.has(n)
	lift.place(at(n, [-1.9, 0.0, -1.1]), 0.0)


## the package's painted lift doors go: the cabin of lift_ride.gd stands behind them
func _open_shaft(node: Node3D) -> void:
	Cutter.tree(node, AABB(Vector3(-2.79, 0.06, -1.5), Vector3(1.78, 2.34, 0.62)))      # the doorway
	Cutter.tree(node, AABB(Vector3(-3.3, 0.06, -4.05), Vector3(2.8, 2.6, 2.75)))         # the room the cabin needs


## Only the floor you stand on is furnished.
func _furnish(n: int) -> void:
	if fit and is_instance_valid(fit):
		if fit.n == n:
			return
		fit.queue_free()
	fit = null
	if not may_be(n):
		return
	fit = Fit.new()
	fit.position = base + Vector3(0, elev_of(n) + (0.035 if n == 0 else 0.0), 0)      # the lobby has the town's paving on top
	add_child(fit)
	fit.setup(main, n, meta.levels[n])
	if n != ROOF:
		var L: Dictionary = meta.levels[n]
		shell.open(main, at(n, [L.c[0], 0.0, L.c[1]]), float(L.r))
	else:
		shell.close()
	_indoors(fit, n)
	if loaded.has(n):                                          # the cinema is dark, the sky bar is dim
		for o in loaded[n].get_children():
			if o is OmniLight3D:
				o.light_energy = float(o.get_meta("e", 0.8)) * fit.dim


## The sun and the moon do not light these rooms (their shadows striped every ceiling); the lamps do. They live on their own
## render layer, which the directional lights leave out. The rooftop is outside.
const INDOORS := 1 << 9
func _indoors(node: Node, k: int) -> void:
	if k == ROOF:
		return
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		if not g is Label3D:
			(g as GeometryInstance3D).layers = INDOORS
	for l in main.find_children("*", "DirectionalLight3D", true, false):
		(l as DirectionalLight3D).light_cull_mask &= ~INDOORS


## Warm ceiling lights: a centre light and a ring under the ceiling, so floors are not lit by the sky alone.
func _light(node: Node3D, k: int) -> void:
	var h: float = float(meta.levels[k].h)
	var c := Vector2(float(meta.levels[k].c[0]), float(meta.levels[k].c[1]))
	var r: float = maxf(float(meta.levels[k].r) * 0.62, 8.0)
	var ring: Array = [Vector2(0, 4.0), c + Vector2(r, 0), c + Vector2(-r, 0), c + Vector2(0, r), c + Vector2(0, -r)]
	for i in ring.size():
		var o := OmniLight3D.new()
		o.position = Vector3(ring[i].x, h - 0.6, ring[i].y)
		o.omni_range = 18.0
		o.light_energy = 1.7 if i == 0 else 1.5
		o.set_meta("e", o.light_energy)
		o.light_color = Color(1.0, 0.88, 0.7)
		o.shadow_enabled = false
		node.add_child(o)


func _release() -> void:
	shell.close()
	lift.visible = false
	for k in loaded:
		loaded[k].queue_free()
	loaded.clear()
	if fit:
		fit.queue_free()
		fit = null


# --------------------------------------------------------------------------- moving around
func enter() -> void:
	main.hud.fade(func():
		level = 0
		_want(0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var door: Array = meta.exterior.main_entrance_door_world
		player.teleport(at(0, [door[0], 0.3, float(door[2]) - 4.0]), 0.0, true)
		main.hud.toast("JOKACHI TOWER · Ground lobby"))


func leave() -> void:
	main.hud.fade(func():
		level = -1
		_release()
		var trig: Array = meta.exterior.main_entrance_trigger_world
		player.teleport(base + Vector3(float(trig[0]), 0.0, float(trig[2]) + 1.5), PI, true)      # true: look for the ground from head height, not from the sky (that put you on top of the entrance canopy)
		main.hud.toast("KOPALA City"))


func ride_to(n: int) -> void:
	if not may_be(n) or n == level:
		return
	main.hud.close_panel()
	var trip: float = clampf(absf(elev_of(n) - elev_of(level)) / 8.0, 0.8, 4.0)   # the car does 8 m/s
	main.hud.fade(func():
		level = n
		_want(n)
		await get_tree().physics_frame
		await get_tree().physics_frame
		player.teleport(at(n, meta.elevator.exit_spawn_local), PI, true)
		main.hud.toast("Ding · " + name_of(n))
		if main.sound:
			main.sound.ui("ding"), trip)


func stairs(dir: int) -> void:
	var n := level + dir
	while n >= 0 and n <= ROOF and not may_be(n):
		n += dir                       # the stairs skip a floor you may not enter
	if n < 0 or n > ROOF:
		return
	main.hud.close_panel()
	main.hud.fade(func():
		level = n
		_want(n)
		await get_tree().physics_frame
		await get_tree().physics_frame
		player.teleport(at(n, meta.stairs.exit_spawn_local), PI, true)
		main.hud.toast(name_of(n)), 1.2)


func open_lift_panel() -> void:
	var items := []
	for n in floors():
		items.append({"label": label_of(n), "tip": name_of(n), "current": n == level, "action": ride_to.bind(n)})
	main.hud.open_panel("JOKACHI TOWER · Lift", items, 6)


func open_stairs_panel() -> void:
	var items := []
	if level < ROOF:
		items.append({"label": "Up", "tip": "One floor up", "action": stairs.bind(1)})
	if level > 0:
		items.append({"label": "Down", "tip": "One floor down", "action": stairs.bind(-1)})
	main.hud.open_panel("Stairs · " + name_of(level), items, 2)


## Interaction provider (main.gd asks every frame): returns {d, text, action} or {}.
func best(p: Vector3) -> Dictionary:
	if meta.is_empty():
		return {}
	if level < 0:
		return {}
	if lift.busy:
		return {}
	if fit and is_instance_valid(fit) and fit.staff:           # the worker next to you, unless the lift is nearer
		var who: Dictionary = fit.staff.best(p)
		if not who.is_empty() and who.d < p.distance_to(at(level, meta.elevator.exit_spawn_local)):
			return who
	var opts := []
	opts.append([p.distance_to(at(level, meta.elevator.exit_spawn_local)), "Call the lift", lift.board])
	opts.sort_custom(func(a, b): return a[0] < b[0])
	if opts[0][0] < 2.6:
		return {"d": opts[0][0], "text": opts[0][1], "action": opts[0][2]}
	return {}


func _physics_process(dt: float) -> void:
	if player == null or lift == null:
		return
	_entrance(dt)
	if lift.busy or level < 0 or player == null:
		return
	# walked out of the floor somehow (fell down a stair well, glitch): put them back on this floor
	var fy := player.global_position.y - base.y
	if Vector2(player.global_position.x - base.x, player.global_position.z - base.z).length() > 36.0:
		level = -1                      # 2026-12-25: far outside = Travel, a friend, the clinic. It used to pull you back up into the tower
		_release()
		return
	if fy < elev_of(level) - 3.0:
		player.teleport(at(level, meta.elevator.exit_spawn_local), PI, true)
