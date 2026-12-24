extends Node3D
## 2026-12-19 FLOATING ISLANDS, high in the sky far out over the open sea.
##
## * Every .glb in res://world/floating_islands/ is an island. A new file shows up by itself in the next free slot of
##   SLOTS; world/floating_islands/islands.json can give it a name, slot, scale and turn.
## * They are 1.8-3.8 km out to sea and 300-400 m up, each inside its own cloud bank (scripts/atmos/cloudbanks.gd), so you only find them by sailing out (scripts/sea/ship.gd).
## * STREAMING: nothing of an island is loaded at the start. Its model is read in the background (threaded) only when
##   the camera is within LOAD_R, fades in, and is freed again past FREE_R. So the island files never slow the loading
##   screen or weak devices that stay on land, however many islands there are.
## * LIFE (2026-12-19 UI update, scripts/sea/isle_life.gd): Kenney residents and pets, and the Cloud Steps jump
##   course with the sky chest. Its few small models are read in the background together with the island.
## * Islands you have found are remembered (GameData save "skyisles") and listed in the HUD's Travel popup.
## * Under each island a buoy floats on the sea with a rope up to the rock: E "Climb the sky rope" takes you up (and
##   "Slide down the rope" brings you back to the sea, or onto your ship when it is near). Or just jump off the edge:
##   the sea catches you.

const DIR := "res://world/floating_islands/"
const LIST := "res://world/floating_islands/islands.json"
const LOAD_R := 1350.0
const FREE_R := 1800.0
const SEA_Y := -0.323
## free places in the sky (x, y, z): far out over the open sea, at least ~600 m apart
## (2026-12-19 night: all raised 120 m so each island hangs IN its cloud bank, scripts/atmos/cloudbanks.gd)
const SLOTS := [
	Vector3(2000, 300, -250), Vector3(2600, 330, 650), Vector3(2450, 360, -1150), Vector3(3200, 320, 100),
	Vector3(3100, 380, 1400), Vector3(3300, 310, -1700), Vector3(1900, 340, 1500), Vector3(2000, 320, -2100),
	Vector3(3800, 350, -800), Vector3(3800, 370, 900), Vector3(2700, 400, 2200), Vector3(2800, 320, -2600),
]

var main: Node
var player: Node3D
var isles: Array = []          # {file, name, pos, scale, yaw, state (0 off, 1 loading, 2 in), node, buoy, landing, found}
var _t := 0.0
var loads := 0                 # tests: how many times an island was read in
var _life_asked := false
const ISLE_WATER := preload("res://scripts/sea/isle_water.gd")
const LIFE := preload("res://scripts/sea/isle_life.gd")
var frees := 0


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	var meta := {}
	var used := {}
	var f := FileAccess.open(LIST, FileAccess.READ)
	if f:
		var j = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			for e in j.get("islands", []):
				meta[String(e.file)] = e
				if e.has("slot"):
					used[int(e.slot)] = true
	var files: Array = []
	for fn in ResourceLoader.list_directory(DIR):
		if String(fn).get_extension().to_lower() in ["glb", "gltf"]:
			files.append(String(fn))
	files.sort()
	var next := 0
	for fn in files:
		var e: Dictionary = meta.get(fn, {})
		var slot := int(e.get("slot", -1))
		if slot < 0 or slot >= SLOTS.size():
			while used.has(next) and next < SLOTS.size():
				next += 1
			if next >= SLOTS.size():
				push_warning("skyisles: no free sky slot for %s (add one to SLOTS)" % fn)
				continue
			slot = next
			used[slot] = true
		var pos: Vector3 = SLOTS[slot]
		var nm := String(e.get("name", fn.get_basename().replace("_", " ").capitalize()))
		var isle := {"file": DIR + fn, "name": nm, "pos": pos, "scale": float(e.get("scale", 2.0)), "yaw": float(e.get("yaw", 0.0)),
			"state": 0, "node": null, "landing": Vector3.INF, "found": false, "life": null,
			"blood": bool(e.get("blood", false))}     # 2026-12-19 (late): fights on this island draw blood (isle_social.gd)
		isle.bottom = pos.y - 20.0 * float(isle.scale)      # the rope reaches up into the rock's underside
		isle.buoy = _buoy(isle)
		isles.append(isle)


## the buoy and the rope under an island (cheap: a few primitives, only drawn within LOAD_R)
func _buoy(isle: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "SkyRope_" + String(isle.name).replace(" ", "")
	add_child(root)
	root.global_position = Vector3(isle.pos.x + 6.0, SEA_Y, isle.pos.z + 4.0)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.18, 0.12)
	red.roughness = 0.5
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.93, 0.88)
	var buoy := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.1
	sm.height = 1.8
	sm.material = red
	buoy.mesh = sm
	buoy.position.y = 0.3
	root.add_child(buoy)
	var band := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.95
	tm.outer_radius = 1.15
	tm.material = white
	band.mesh = tm
	band.position.y = 0.35
	root.add_child(band)
	var rope := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.09
	cm.bottom_radius = 0.09
	cm.radial_segments = 6
	var len := float(isle.bottom) - SEA_Y
	cm.height = len
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.62, 0.5, 0.33)
	cm.material = rm
	rope.mesh = cm
	rope.position.y = len * 0.5 + 0.8
	root.add_child(rope)
	var lab := Label3D.new()
	lab.text = "☁ Sky rope ☁"
	lab.font_size = 56
	lab.pixel_size = 0.01
	lab.outline_size = 12
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.position.y = 3.2
	root.add_child(lab)
	for c in root.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = LOAD_R
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_near_only(lab)
	return root


## 2026-12-19 (late, Josaphat: the words on the rope are annoying): a sign only shows when you are right next to it
## (by the PLAYER's distance, not the camera's: the camera hangs several metres behind you)
var _signs: Array = []
func _near_only(l: Label3D) -> void:
	l.visible = false
	_signs.append(l)


func _show_signs() -> void:
	for l in _signs.duplicate():
		if not is_instance_valid(l):
			_signs.erase(l)
			continue
		var lp: Vector3 = (l as Label3D).global_position
		var pp: Vector3 = player.global_position
		var on: bool = Vector2(pp.x - lp.x, pp.z - lp.z).length() < 4.0 and absf(pp.y - lp.y) < 6.0
		if on != (l as Label3D).visible:
			(l as Label3D).visible = on


func _process(delta: float) -> void:
	_show_signs()
	_t -= delta
	for isle in isles:
		if int(isle.state) == 1:
			_poll(isle)
	if _t > 0.0:
		return
	_t = 0.5
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam else player.global_position
	for isle in isles:
		var d := Vector2(at.x - isle.pos.x, at.z - isle.pos.z).length()
		if int(isle.state) == 0 and d < LOAD_R:
			ResourceLoader.load_threaded_request(isle.file)
			isle.state = 1
		elif int(isle.state) == 2 and d > FREE_R:
			(isle.node as Node).queue_free()
			isle.node = null
			isle.state = 0
			frees += 1


## a friend is up there: load it now
func want(isle: Dictionary) -> void:
	if int(isle.state) == 0:
		ResourceLoader.load_threaded_request(isle.file)
		isle.state = 1


## loading in the background: when it is ready, put it in the sky and fade it in
func _poll(isle: Dictionary) -> void:
	var st := ResourceLoader.load_threaded_get_status(isle.file)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if st != ResourceLoader.THREAD_LOAD_LOADED:
		push_warning("skyisles: could not load " + String(isle.file))
		isle.state = 3                     # broken file: leave it
		return
	var ps := ResourceLoader.load_threaded_get(isle.file) as PackedScene
	var n := Node3D.new()
	n.name = "Isle_" + String(isle.name).replace(" ", "")
	add_child(n)
	n.global_position = isle.pos
	n.rotation.y = isle.yaw
	n.scale = Vector3.ONE * float(isle.scale)
	var inst := ps.instantiate()
	n.add_child(inst)
	# collision: the model's own (Godot import hints -colonly / -convcolonly), or one made from the rock and ground
	# (Gemini's sky_isle_01 has an "Island-colonly" body whose shape comes through EMPTY: count only real shapes)
	var solid := 0
	for cs in inst.find_children("*", "CollisionShape3D", true, false):
		if (cs as CollisionShape3D).shape is ConcavePolygonShape3D:
			solid += 1
	if solid == 0:
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var nm := String(mi.name).to_lower()
			if nm.contains("rock") or nm.contains("ground"):
				(mi as MeshInstance3D).create_trimesh_collision()
	for co in inst.find_children("*", "CollisionObject3D", true, false):
		(co as CollisionObject3D).collision_layer = 1
	# made in other tools, a model's faces can be wound the "wrong" way round: make the ground solid from both sides
	for cs in inst.find_children("*", "CollisionShape3D", true, false):
		if (cs as CollisionShape3D).shape is ConcavePolygonShape3D:
			((cs as CollisionShape3D).shape as ConcavePolygonShape3D).backface_collision = true
	# real running water: the stream flows downhill and over the falls, the falls turn to mist (isle_water.gd)
	isle.mists = ISLE_WATER.dress(inst, float(isle.scale))
	var geo := inst.find_children("*", "GeometryInstance3D", true, false)
	for g in geo:
		(g as GeometryInstance3D).transparency = 1.0
		if not ((g as GeometryInstance3D).material_override is ShaderMaterial or g is CPUParticles3D):    # not the water / mist
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var tw := create_tween().set_parallel(true)
	for g in geo:
		tw.tween_property(g, "transparency", 0.0, 2.5)
	isle.node = n
	isle.state = 2
	loads += 1
	_find_landing.call_deferred(isle)
	if not isle.found:
		isle.found = true
		_remember(isle.name)
		if main.hud:
			main.hud.toast("Look up! %s floats in the sky out here. ☁" % isle.name, 5.0)


## where the rope comes out on top: the open ground nearest the island's middle (not in a tree, not in the stream)
func _find_landing(isle: Dictionary) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if isle.node == null:
		return
	var space := get_world_3d().direct_space_state
	var n: Node3D = isle.node
	var s: float = isle.scale
	var best := Vector3.INF
	for off in [Vector2(6, 12), Vector2(-6, 12), Vector2(0, 0), Vector2(14, 4), Vector2(-14, 4), Vector2(4, -6), Vector2(-20, -6), Vector2(22, -14)]:
		var p := n.to_global(Vector3(off.x, 0, off.y))
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, n.global_position.y + 30.0 * s, p.z), Vector3(p.x, n.global_position.y - 30.0 * s, p.z), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf(hit.normal.y) < 0.8 or String((hit.collider as Node).name).to_lower().begins_with("tree"):
			continue                       # not on a tree's top, not on a slope
		best = hit.position
		break
	if best == Vector3.INF:
		best = n.global_position + Vector3(0, 6.0 * s, 0)
	isle.landing = best
	var post := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.16
	cm.height = 1.6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.36, 0.22)
	cm.material = mat
	post.mesh = cm
	n.add_child(post)
	post.global_position = best + Vector3(1.2, 0.8, 0)
	post.scale = Vector3.ONE / s
	var lab := Label3D.new()
	lab.text = "Rope down to the sea"
	lab.font_size = 48
	lab.pixel_size = 0.008
	lab.outline_size = 10
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	n.add_child(lab)
	lab.global_position = best + Vector3(1.2, 2.2, 0)
	lab.scale = Vector3.ONE / s
	_near_only(lab)
	# people, pets and the Cloud Steps (the island's collision is in place now)
	var life := Node3D.new()
	life.set_script(LIFE)
	life.name = "Life_" + String(isle.name).replace(" ", "")
	add_child(life)
	isle.life = life
	life.setup(self, main, player, isle)


## "press E" offers: the rope at the buoy (swimming, or on a ship right next to it), and the rope's top on the island
func best(p: Vector3) -> Dictionary:
	var out := {}
	for isle in isles:
		var b: Vector3 = (isle.buoy as Node3D).global_position
		var d := Vector2(p.x - b.x, p.z - b.z).length()
		if d < (16.0 if main.sea and main.sea.on_ship() else 6.0) and p.y < 12.0:
			if int(isle.state) == 2 and isle.landing != Vector3.INF:
				out = {"d": d, "name": isle.name, "actions": [{"label": "Climb the sky rope", "run": climb_up.bind(isle)}]}
			else:
				out = {"d": d, "name": isle.name, "actions": [{"label": "The rope is swaying… (loading the island)", "run": func(): pass}]}
		if isle.get("life") and is_instance_valid(isle.life):
			var lo: Dictionary = isle.life.best(p)
			if not lo.is_empty() and (out.is_empty() or lo.d < out.d):
				out = lo
		if isle.landing != Vector3.INF and isle.node != null:
			var dl: float = p.distance_to(isle.landing)
			if dl < 4.0 and (out.is_empty() or dl < out.d):
				out = {"d": dl, "name": isle.name, "actions": [{"label": "Slide down the rope", "run": climb_down.bind(isle)}]}
	return out


func climb_up(isle: Dictionary) -> void:
	if main.sea:
		main.sea.leave_helm()
	var go := func():
		player.teleport(isle.landing + Vector3(0, 0.5, 0), player.yaw, true)
		main.hud.toast("You climb all the way up to %s. Mind the edge!" % isle.name, 3.5)
	_fade(go)


func climb_down(isle: Dictionary) -> void:
	var go := func():
		var ship: Node3D = main.sea.cur if main.sea else null
		var b: Vector3 = (isle.buoy as Node3D).global_position
		if ship and Vector2(ship.global_position.x - b.x, ship.global_position.z - b.z).length() < 250.0:
			player.teleport(ship.deck_spot(), player.yaw, true)
			main.hud.toast("Down the rope and back on board.", 2.5)
		else:
			player.global_position = b + Vector3(-3.0, -0.6, 0.0)
			player.velocity = Vector3.ZERO
			main.hud.toast("Splash! Down the rope into the sea.", 2.5)
	_fade(go)


func _fade(f: Callable) -> void:
	if main.hud and main.hud.has_method("fade") and DisplayServer.get_name() != "headless":
		player.set_physics_process(false)
		main.hud.fade(func():
			f.call()
			player.set_physics_process(true))
	else:
		f.call()


# ------------------------------------------------------------------ found islands (HUD Travel popup)
func _remember(nm: String) -> void:
	var d = GameData.load_save("skyisles")
	if not (d is Dictionary):
		d = {}
	var f: Array = d.get("found", [])
	if not f.has(nm):
		f.append(nm)
		d.found = f
		GameData.write_save("skyisles", d)


func found_list() -> Array:
	var d = GameData.load_save("skyisles")
	var out: Array = []
	if d is Dictionary:
		for nm in d.get("found", []):
			for isle in isles:
				if isle.name == nm:
					out.append(nm)
	return out


## Travel popup: put the player in the sea at the island's rope buoy (the island streams in; climb the rope)
func travel_to(nm: String) -> void:
	for isle in isles:
		if isle.name == nm:
			var b: Vector3 = (isle.buoy as Node3D).global_position
			if main.sea:
				main.sea.leave_helm()
			player.global_position = b + Vector3(-3.0, -0.6, 0.0)
			player.velocity = Vector3.ZERO
			if main.hud:
				main.hud.toast("Splash! You're at the sky rope of %s. Swim to the buoy and climb." % nm, 4.0)
			return
