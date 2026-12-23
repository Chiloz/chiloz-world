extends Node3D
## JOKACHI TOWER inside: ground lobby, 24 floors and the rooftop, from the tower package
## (tower/lvlNN_v1.glb + tower/tower_v1.json, the same files the web game streams).
##
##  * Enter at the main doors (E) -> lobby. Leave the same way.
##  * LIFT: E at the lift doors opens the panel; pick a floor, the doors close, it rides, ding, you step out.
##  * STAIRS: E at the stair door takes you one floor up or down.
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
var owner_access := false                 # becomes true when the signed-in account is Josaphat's or Corin's (G5)


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p
	var f := FileAccess.open("res://tower/tower_v1.json", FileAccess.READ)
	meta = JSON.parse_string(f.get_as_text())
	var t: Dictionary = main.spots.get("tower", {})
	if t.has("y"):
		base = Vector3(float(t.x), float(t.y), float(t.z))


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
		var trig: Array = meta.exterior.main_entrance_trigger_world
		var d := p.distance_to(base + Vector3(float(trig[0]), 0.0, float(trig[2])))
		return {"d": d, "text": "Enter JOKACHI TOWER", "action": enter} if d < 4.5 else {}
	var opts := []
	opts.append([p.distance_to(at(level, meta.elevator.exit_spawn_local)), "Call the lift", open_lift_panel])
	opts.append([p.distance_to(at(level, meta.stairs.exit_spawn_local)), "Take the stairs", open_stairs_panel])
	if level == 0:
		var door: Array = meta.exterior.main_entrance_door_world
		opts.append([p.distance_to(at(0, [door[0], 0.0, float(door[2]) - 2.0])), "Leave the tower", leave])
	opts.sort_custom(func(a, b): return a[0] < b[0])
	if opts[0][0] < 2.6:
		return {"d": opts[0][0], "text": opts[0][1], "action": opts[0][2]}
	return {}


func _physics_process(_dt: float) -> void:
	if level < 0 or player == null:
		return
	# walked out of the floor somehow (fell down a stair well, glitch): put them back on this floor
	var fy := player.global_position.y - base.y
	if fy < elev_of(level) - 3.0:
		player.teleport(at(level, meta.elevator.exit_spawn_local), PI, true)
