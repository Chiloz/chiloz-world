extends Node3D
## 2026-12-19 THE OPEN SEA: everything past Samfya Beach that you reach by ship or by diving.
##
## * FAR OCEAN: the old sea ended ~700 m out (x 986). Now the ocean reaches 4.6 km out and 4.6 km north and south,
##   swimmable everywhere (water.gd add_body), with a seabed under it that keeps going down from the old 55 m to ~64 m,
##   and an underwater mountain (seamount) under every floating island.
## * SAMFYA PIER: a wooden pier from the beach out to 64 m, where the ship (scripts/sea/ship.gd) is moored.
## * THE REEF BASE (Josaphat's underwater-reef-base.glb): a domed research station on a flat square of seabed ~300 m
##   out, ~54 m down (deepwater.gd REEF). Read in the background only when you come near it under water or by ship,
##   freed again when you leave. Its lamps glow in the dark.
## * SEABED DETAIL (his seabed tiles): seagrass meadows, coral rubble banks, mud banks and sea arches (you can swim
##   through them) scattered over the reef - one MultiMesh per kind, so a few draw calls.
##   Settings -> Atmosphere -> "Seabed details" (sea_decor) hides them.
## * FLOATING ISLANDS (scripts/sea/skyisles.gd) and SEA LIFE (scripts/sea/sealife.gd).
## * Out at sea the view reaches further (at least 1.7 km, even on Low) and the haze thins, so you can spot islands.

const SEA_Y := -0.323
const FAR := 4600.0             # the ocean reaches this far (x and |z|)
const PIER_Z := -31.5         # 2026-12-19 (late): moved from -22, a beach umbrella (baked into the world) stood right in the way
const PIER_W := 3.2
const PIER_OUT := 64.0           # how far the pier reaches past the waterline
const PIER_TOP := 1.6

var main: Node
var player: CharacterBody3D
var ship: Node3D                # The Penguin, the first ship (tests and older code use it)
var cur: Node3D                 # the ship you are on / at the wheel of / nearest to (one of `ships`)
var ships: Array = []           # 2026-12-19 (late): two ships, The Penguin (north side of the pier) and The Bunny (south side)
var isles: Node3D
var life: Node3D
var pier_x0 := 0.0
var pier_x1 := 0.0
var pier_end := Vector3.ZERO
var far_meshes: Array = []
var reef: Node3D = null
var _reef_state := 0            # 0 not loaded, 1 loading, 2 in
var _decor: Array = []
var _lights: Array = []
var _open := 0.0                # 0 near the coast .. 1 out on the open sea (view distance, haze)
var built := {}                 # tests

const DECOR_CELL := 45.0        # m of coast in one MultiMesh of seagrass / coral
const DECOR_DOWN := 170.0       # how far you see them when you dive
const DECOR_UP := 75.0          # ... and from above, through the surface
var _beds: Array = []
var _under := false             # the camera is under water (what lies deeper than the light reaches is only drawn then)

const REEF_FILE := "res://world/sea/reef_base.glb"


static func sea_x(z: float) -> float:
	return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0)


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p
	_far_ocean()
	_far_floor()
	_pier()
	var s2: Node3D = preload("res://scripts/sea/ship.gd").new()
	add_child(s2)
	s2.ship_name = "The Bunny"
	s2.tint = Color(0.78, 0.86, 1.0)
	s2.setup(main, player, self, Vector3(pier_x1 - 10.0, 0.0, PIER_Z - PIER_W * 0.5 - 0.7 - 3.5), PI * 0.5)
	ship = preload("res://scripts/sea/ship.gd").new()
	add_child(ship)
	ship.ship_name = "The Penguin"
	ship.setup(main, player, self, Vector3(pier_x1 - 10.0, 0.0, PIER_Z + PIER_W * 0.5 + 0.7 + 3.5), PI * 0.5)
	s2.name = "Ship2"
	ships = [ship, s2]
	cur = ship
	isles = preload("res://scripts/sea/skyisles.gd").new()
	isles.name = "SkyIsles"
	add_child(isles)
	isles.setup(main, player)
	life = preload("res://scripts/sea/sealife.gd").new()
	life.name = "SeaLife"
	add_child(life)
	life.setup(main, player, self)
	_seabed_decor()
	Settings.changed.connect(_apply)
	_apply()


func _apply() -> void:
	for d in _decor:
		(d as Node3D).visible = Settings.sea_decor
	for l in _lights:
		(l as Light3D).visible = Settings.under_fx


# ------------------------------------------------------------------ far ocean + far seabed
func _far_ocean() -> void:
	var src: MeshInstance3D = null
	for b in main.water.bodies:
		if b.kind == "sea":
			src = b.mi
			break
	if src == null:
		return
	var box: AABB = main.water.bodies.filter(func(b): return b.mi == src)[0].box
	var x_end: float = box.end.x - 16.0  # 2026-12-24: 16 m over each other; with 1 m the waves pulled a crack open                   # the old sea's far edge (~986)
	var z_end: float = box.end.z - 16.0                   # and its north / south edges (~720)
	var x_in: float = sea_x(0.0) + 430.0                 # strips beside the land's end start here (seabed exists there)
	# A: everything past the old sea; B / C: north and south of it, beyond the land's end
	var parts := [
		["WATER_far_sea_A", Rect2(x_end, -FAR, FAR - x_end, FAR * 2.0)],
		["WATER_far_sea_B", Rect2(x_in, z_end, x_end - x_in, FAR - z_end)],
		["WATER_far_sea_C", Rect2(x_in, -FAR, x_end - x_in, FAR - z_end)],
	]
	for part in parts:
		var r: Rect2 = part[1]
		var pm := PlaneMesh.new()
		pm.size = r.size
		pm.subdivide_width = maxi(1, int(r.size.x / 90.0))
		pm.subdivide_depth = maxi(1, int(r.size.y / 90.0))
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = pm
		mi.material_override = src.material_override
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = Vector3(r.position.x + r.size.x * 0.5, box.position.y, r.position.y + r.size.y * 0.5)
		main.water.add_body(mi, false)
		far_meshes.append(mi)
	built["far_ocean"] = far_meshes.size()


## the open-sea floor at (x, z), or NAN where the old seabed (deepwater.gd) is
func far_floor_at(x: float, z: float) -> float:
	var d := x - sea_x(z)
	if d < 440.0:
		return NAN
	return _floor_raw(x, z, d)


func _far_floor() -> void:
	var deep: Node = main.deep
	var ds: Array = [440.0, 460.0, 500.0, 560.0]
	while ds[-1] < FAR - 280.0:
		ds.append(ds[-1] + 70.0)
	var zs: Array = []
	var z := -FAR
	while z < FAR:
		zs.append(z)
		z += 60.0
	zs.append(FAR)
	var holder := Node3D.new()
	holder.name = "FarSeabed"
	add_child(holder)
	var mesh: ArrayMesh = deep._grid(ds, zs, func(dd: float, zv: float) -> Vector3:
		var x := sea_x(zv) + dd
		return Vector3(x, _floor_raw(x, zv, dd), zv))
	var mi: MeshInstance3D = deep._add(holder, mesh, deep.mats[0], "far_seabed")
	deep.deep_meshes.append(mi)        # drawn only while you are under the sea (deepwater.gd), like the deep band
	mi.visible = false
	built["far_floor"] = floori(mesh.get_faces().size() / 3.0)


## the old seabed's formula carried on past 440 m out, slowly deeper, with a seamount under every sky slot
func _floor_raw(x: float, z: float, d: float) -> float:
	var y: float = main.deep.sea_floor(maxf(d, 440.0), z) - 9.0 * smoothstep(440.0, 1400.0, d)
	for s in preload("res://scripts/sea/skyisles.gd").SLOTS:
		var r := Vector2(x - s.x, z - s.z).length()
		if r < 400.0:
			y = maxf(y, -20.0 - r * r * 0.00028)
	return maxf(y, -68.0)


# ------------------------------------------------------------------ Samfya Pier
func _pier() -> void:
	var sx := sea_x(PIER_Z)
	pier_x0 = sx - 14.0
	pier_x1 = sx + PIER_OUT
	pier_end = Vector3(pier_x1 - 3.0, PIER_TOP, PIER_Z)
	var root := StaticBody3D.new()
	root.name = "SamfyaPier"
	root.collision_layer = 1
	add_child(root)
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://shaders/planks.gdshader")
	var wood_z := ShaderMaterial.new()
	wood_z.shader = preload("res://shaders/planks.gdshader")
	wood_z.set_shader_parameter("along_z", 1)
	var ground := _ground_y(pier_x0 - 8.0, PIER_Z)
	# the deck
	var len := pier_x1 - pier_x0
	_box(root, Vector3(pier_x0 + len * 0.5, PIER_TOP - 0.15, PIER_Z), Vector3(len, 0.3, PIER_W), wood, 0.0)
	# the ramp down to the sand
	var rl := 8.0
	var drop := PIER_TOP - ground
	var ang := atan2(drop, rl)
	_box(root, Vector3(pier_x0 - rl * 0.5, ground + drop * 0.5 - 0.15, PIER_Z), Vector3(sqrt(rl * rl + drop * drop) + 0.2, 0.3, PIER_W), wood, ang)
	# posts down to the sand / seabed, railings
	var x := pier_x0
	while x <= pier_x1 + 0.01:
		for s in [-1.0, 1.0]:
			var pz: float = PIER_Z + s * (PIER_W * 0.5 - 0.1)
			var fy := _bottom_y(x, pz)
			var h := PIER_TOP + 1.0 - fy
			_box(root, Vector3(x, fy + h * 0.5, pz), Vector3(0.28, h, 0.28), wood_z, 0.0, false)
		x += 4.0
	for s in [-1.0, 1.0]:
		var rz: float = PIER_Z + s * (PIER_W * 0.5 - 0.06)
		var gap0 := pier_x1 - 22.0       # both rails are open where the two ships lie alongside
		var a := pier_x0
		_box(root, Vector3((a + gap0) * 0.5, PIER_TOP + 0.9, rz), Vector3(gap0 - a, 0.12, 0.1), wood, 0.0)
	_box(root, Vector3(pier_x1 - 0.06, PIER_TOP + 0.9, PIER_Z), Vector3(0.1, 0.12, PIER_W), wood_z, 0.0)
	# lanterns at the end (lit at night by _process)
	for s in [-1.0, 1.0]:
		var at := Vector3(pier_x1 - 0.4, PIER_TOP, PIER_Z + s * (PIER_W * 0.5 - 0.25))
		_box(root, at + Vector3(0, 1.4, 0), Vector3(0.14, 2.8, 0.14), wood_z, 0.0, false)
		var lamp := MeshInstance3D.new()
		var lm := SphereMesh.new()
		lm.radius = 0.22
		lm.height = 0.44
		var em := StandardMaterial3D.new()
		em.albedo_color = Color(1.0, 0.85, 0.55)
		em.emission_enabled = true
		em.emission = Color(1.0, 0.75, 0.4)
		lm.material = em
		lamp.mesh = lm
		lamp.position = at + Vector3(0, 2.95, 0)
		root.add_child(lamp)
		var ol := OmniLight3D.new()
		ol.omni_range = 12.0
		ol.light_color = Color(1.0, 0.78, 0.45)
		ol.shadow_enabled = false
		ol.position = at + Vector3(0, 2.9, 0)
		ol.name = "PierLight"
		root.add_child(ol)
	# the sign at the land end
	var sign := Label3D.new()
	sign.text = "⚓  SAMFYA PIER  ⚓\nShip to the open sea"
	sign.font_size = 72
	sign.pixel_size = 0.009
	sign.outline_size = 14
	sign.modulate = Color(1.0, 0.95, 0.82)
	sign.position = Vector3(pier_x0 - 9.0, ground + 3.0, PIER_Z + PIER_W * 0.5 + 0.6)
	sign.rotation.y = -PI * 0.5
	root.add_child(sign)
	_box(root, Vector3(pier_x0 - 9.0, ground + 1.2, PIER_Z + PIER_W * 0.5 + 0.6), Vector3(0.2, 2.4, 0.2), wood_z, 0.0, false)
	built["pier"] = len


func _box(parent: Node3D, c: Vector3, size: Vector3, mat: Material, tilt: float, collide := true) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = c
	mi.rotation.z = tilt
	parent.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = c
		cs.rotation.z = tilt
		parent.add_child(cs)


func _ground_y(x: float, z: float) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -80, z), 1))
	return hit.position.y if not hit.is_empty() else 0.4


## the sand or the seabed under a pier post
func _bottom_y(x: float, z: float) -> float:
	var f: float = main.deep.floor_below(Vector3(x, 0, z)) if main.deep else NAN
	return f if not is_nan(f) else _ground_y(x, z)


## does a ship at p (hull half-beam ~3.5 m, length ±margin) touch the pier?
func pier_hit(p: Vector3, margin: float) -> bool:
	return p.x > pier_x0 - margin and p.x < pier_x1 + margin and absf(p.z - PIER_Z) < PIER_W * 0.5 + 3.2


# ------------------------------------------------------------------ seabed detail (his tiles)
## a whole small scene (many meshes) baked into one mesh, one surface per material, for a MultiMesh
func _bake(path: String) -> ArrayMesh:
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	var by_mat := {}
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := _rel(inst, m)
		for s in m.mesh.get_surface_count():
			var mat: Material = m.get_active_material(s)
			if not by_mat.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st
			(by_mat[mat] as SurfaceTool).append_from(m.mesh, s, xf)
	var out := ArrayMesh.new()
	for mat in by_mat:
		var st: SurfaceTool = by_mat[mat]
		st.set_material(mat)
		st.commit(out)
	inst.free()
	# simpler versions for a distance (Godot picks them by itself)
	var im := ImporterMesh.from_mesh(out)
	im.generate_lods(60.0, 25.0, [])
	var lod := im.get_mesh()
	return lod if lod != null and lod.get_surface_count() == out.get_surface_count() else out


func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


func _seabed_decor() -> void:
	var deep: Node = main.deep
	var rng := RandomNumberGenerator.new()
	rng.seed = 1912
	# [file, how many, out from (m), out to, size from, size to, sink into the floor]
	var kinds := [
		["turtle_grass_tile", 220, 10.0, 52.0, 0.8, 1.5, 0.05],
		["coral_rubble_bank", 90, 48.0, 100.0, 1.2, 2.4, 0.2],
		["mud_bank_tile", 50, 20.0, 70.0, 1.0, 1.8, 0.1],
		["flat_sand_tile", 60, 6.0, 40.0, 1.0, 1.6, 0.03],
	]
	for k in kinds:
		var mesh := _bake("res://world/sea/%s.glb" % k[0])
		if mesh == null:
			continue
		# 2026-12-24 (speed): one MultiMesh per stretch of coast. One for all of it was always "near" and drew a million triangles
		# of seagrass from anywhere on the beach.
		var cells := {}
		for i in int(k[1]):
			var z := rng.randf_range(-540.0, 540.0)
			var d := rng.randf_range(float(k[2]), float(k[3]))
			if absf(z - PIER_Z) < 6.0 and d < PIER_OUT + 4.0:
				d = float(k[3])                                  # not under the pier
			var x := sea_x(z) + d
			var y: float = deep.sea_floor(d, z) - float(k[6])
			var s := rng.randf_range(float(k[4]), float(k[5]))
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
			var c := floori(z / DECOR_CELL)
			if not cells.has(c):
				cells[c] = []
			cells[c].append(Transform3D(b, Vector3(x, y, z)))
		for c in cells:
			var mid := Vector3.ZERO
			for t in cells[c]:
				mid += (t as Transform3D).origin / cells[c].size()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cells[c].size()
			for i in cells[c].size():
				mm.set_instance_transform(i, Transform3D(cells[c][i].basis, cells[c][i].origin - mid))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Seabed_%s_%d" % [k[0], c + 100]
			mmi.multimesh = mm
			mmi.position = mid
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = DECOR_UP
			add_child(mmi)
			_decor.append(mmi)
			_beds.append(mmi)
		built[k[0]] = int(k[1])
	# sea arches on the reef (with collision: swim through them), two more by the reef base
	var arch := load("res://world/sea/sea_arch.glb") as PackedScene
	if arch:
		var spots := [[-380.0, 72.0], [-170.0, 88.0], [-40.0, 66.0], [130.0, 92.0], [300.0, 70.0], [450.0, 84.0]]
		var R: Vector3 = deep.REEF
		for sp in spots:
			var z: float = sp[0]
			var d: float = sp[1]
			_arch(arch, Vector3(sea_x(z) + d, deep.sea_floor(d, z) - 0.6, z), rng.randf() * TAU, rng.randf_range(2.2, 3.2))
		_arch(arch, R + Vector3(-70.0, -0.5, -75.0), 0.7, 3.6)
		_arch(arch, R + Vector3(78.0, -0.5, 70.0), 2.1, 3.0)
		built["arches"] = spots.size() + 2


func _arch(ps: PackedScene, at: Vector3, yaw: float, s: float) -> void:
	var n := ps.instantiate() as Node3D
	n.name = "SeaArch"
	add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).create_trimesh_collision()
		(mi as MeshInstance3D).visibility_range_end = 220.0
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_decor.append(n)


# ------------------------------------------------------------------ the reef base
func _reef_tick(at: Vector3) -> void:
	var R: Vector3 = main.deep.REEF
	var d := Vector2(at.x - R.x, at.z - R.z).length()
	var near := d < 420.0 and under_sea() or d < 150.0      # 54 m down nobody sees it from the beach
	if reef:
		reef.visible = under_sea()
	if _reef_state == 0 and near:
		ResourceLoader.load_threaded_request(REEF_FILE)
		_reef_state = 1
	elif _reef_state == 1:
		var st := ResourceLoader.load_threaded_get_status(REEF_FILE)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_reef_in(ResourceLoader.load_threaded_get(REEF_FILE) as PackedScene)
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_reef_state = 3
	elif _reef_state == 2 and d > 650.0:
		reef.queue_free()
		reef = null
		_lights.clear()
		_reef_state = 0


func _reef_in(ps: PackedScene) -> void:
	var R: Vector3 = main.deep.REEF
	reef = Node3D.new()
	reef.name = "ReefBase"
	add_child(reef)
	var inst := ps.instantiate() as Node3D
	reef.add_child(inst)
	inst.position = Vector3.ZERO
	reef.global_position = R - Vector3(0, 24.0, 0)          # the model's base level (its root, 24 up) on our seabed
	var base := inst.get_child(0) as Node3D if inst.get_child_count() == 1 else inst
	for c in base.get_children():
		var n := c as Node3D
		if n == null:
			continue
		var nm := String(n.name)
		if nm == "Ground" or nm.begins_with("manta_ray") or nm.begins_with("shark"):
			n.visible = false                                     # our seabed (and animated mantas / sharks) instead
		elif nm.begins_with("Coral_Patch"):
			n.position.y = 0.05
		elif nm.begins_with("Coral_"):
			n.position.y = -0.55
		elif nm.begins_with("Rock_"):
			n.position.y = -0.4
		elif nm.begins_with("Kelp_"):
			n.position.y = -0.3
		if nm.begins_with("Lamp_") and _lights.size() < 6:
			var ol := OmniLight3D.new()
			ol.omni_range = 26.0
			ol.light_energy = 4.0
			ol.light_color = Color(0.6, 0.95, 1.0)
			ol.shadow_enabled = false
			reef.add_child(ol)
			ol.global_position = n.global_position + Vector3(0, 4.4, 0)
			ol.visible = Settings.under_fx
			_lights.append(ol)
		for want in ["Dome", "Tube", "Hangar", "Research_Sub"]:
			if nm.contains(want) and n is MeshInstance3D:
				(n as MeshInstance3D).create_trimesh_collision()
	for g in inst.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_reef_state = 2
	built["reef"] = true


## 0..1: how much the reef base's floodlights light the water where the camera is (sky.gd, water.gd use it)
var _glow := 0.0
func reef_glow() -> float:
	return _glow


## is the camera under the surface? The water takes 7 percent of the light per metre: whatever lies 45 m down cannot be seen from above
func under_sea() -> bool:
	return main.water != null and main.water.underwater


# ------------------------------------------------------------------ the player and the ship
func on_ship() -> bool:
	if main.get("fleet") and main.fleet.on:                   # 2026-12-24: on one of the big ships
		return true
	for sh in ships:
		if sh.piloting or sh.has_on_deck(player.global_position):
			return true
	return false


## which ship the player is dealing with: the one at whose wheel he stands, the one he is on, else the nearest
func pick_ship(p: Vector3) -> Node3D:
	var best_s: Node3D = ship
	var bd := 1e9
	for sh in ships:
		if sh.piloting:
			return sh
		if sh.has_on_deck(p):
			return sh
		var d := Vector2(p.x - sh.global_position.x, p.z - sh.global_position.z).length()
		if d < bd:
			bd = d
			best_s = sh
	return best_s


## the ship is out past the swimmers' edge (water.gd BOUNDARY)
func ship_far_out() -> bool:
	if cur == null:
		return false
	var p: Vector3 = cur.global_position
	return p.x - sea_x(p.z) > 380.0 or absf(p.z) > 540.0


## no current here: you are near your ship out on the open sea
func current_free(p: Vector3) -> bool:
	if preload("res://scripts/sea/blue_eye.gd").near(p):          # 2026-12-29: still water there
		return true
	return ship_far_out() and Vector2(p.x - cur.global_position.x, p.z - cur.global_position.z).length() < 220.0


func leave_helm() -> void:
	for sh in ships:
		if sh.piloting:
			sh.leave_helm()


## "press E" offers at sea
func best(p: Vector3) -> Dictionary:
	var out := {}
	if ship == null:
		return out
	cur = pick_ship(p)
	var nm: String = cur.ship_name
	var o: Dictionary = isles.best(p) if isles else {}
	if cur.piloting:
		var acts := [{"label": "Let go of the wheel", "run": cur.leave_helm}]
		if not cur.at_home(60.0):
			acts.append({"label": "Sail home to Samfya Pier", "run": cur.sail_home})
		if not o.is_empty() and o.actions[0].label == "Climb the sky rope":
			return o
		return {"d": 0.0, "name": nm + " · wheel", "actions": acts}
	if not o.is_empty():
		out = o
	var deck: bool = cur.has_on_deck(p)
	if deck:
		var hd: float = p.distance_to(cur.helm_spot())
		var acts2: Array = []
		var held: bool = main.get("friends") != null and main.friends.ships.captain(main.friends.ships.id_of(cur)) != ""      # a friend sails her
		if hd < 3.5 and not held:
			acts2.append({"label": "Take the helm", "run": cur.take_helm})
		if not held and not cur.anchored and not cur.at_home(10.0):
			acts2.append({"label": "Drop anchor", "run": cur.drop_anchor})
		var near_pier: bool = Vector2(cur.global_position.x - pier_end.x, cur.global_position.z - pier_end.z).length() < 30.0
		if near_pier:
			acts2.append({"label": "Go ashore", "run": _ashore})
		else:
			acts2.append({"label": "Dive into the sea", "run": _dive_off})
		var d2 := minf(hd, 2.0)
		if out.is_empty() or d2 < out.d:
			out = {"d": d2, "name": nm, "actions": acts2}
		return out
	# on the pier, at the end where she is moored
	var pd := p.distance_to(pier_end)
	if pd < 7.0 and (out.is_empty() or pd < out.d):
		# both ships lie here: the one on your side of the pier first
		var acts3: Array = []
		var by_side := ships.duplicate()
		by_side.sort_custom(func(a, b): return absf(p.z - a.home_pos.z) < absf(p.z - b.home_pos.z))
		for sh in by_side:
			if sh.at_home():
				acts3.append({"label": "Board %s" % sh.ship_name, "run": _board.bind(sh)})
		if not acts3.is_empty():
			var first: Node3D = by_side[0] if by_side[0].at_home() else by_side[1]
			acts3.insert(1, {"label": "Board %s and take the helm" % first.ship_name, "run": _board_helm.bind(first)})
			out = {"d": pd, "name": "Samfya Pier", "actions": acts3}
	# swimming next to her
	var sd := Vector2(p.x - cur.global_position.x, p.z - cur.global_position.z).length()
	if (player.swimming or player.wading or player.global_position.y < 0.0) and sd < 16.0 and (out.is_empty() or sd < out.d):
		out = {"d": sd, "name": nm, "actions": [{"label": "Climb aboard", "run": _board.bind(cur)}]}
	return out


func _board(sh: Node3D = null) -> void:
	if sh:
		cur = sh
	var s0: Node3D = cur
	_fade(func():
		player.teleport(s0.deck_spot(), s0.heading + PI, true)
		main.hud.toast("All aboard %s! The wheel is at the back of the main deck." % s0.ship_name, 3.0))


func _board_helm(sh: Node3D = null) -> void:
	if sh:
		cur = sh
	var s0: Node3D = cur
	_fade(func():
		player.teleport(s0.deck_spot(), s0.heading + PI, true)
		s0.take_helm())


func _ashore() -> void:
	cur.left_behind()
	_fade(func():
		player.teleport(pier_end + Vector3(-2.0, 0.4, 0.0), -PI * 0.5, true)
		main.hud.toast("Back on Samfya Pier.", 2.0))


func _dive_off() -> void:
	cur.left_behind()            # nobody aboard: she waits for you instead of sailing off without you
	var side: Vector3 = Vector3(cur.forward().z, 0, -cur.forward().x)
	player.global_position = cur.global_position + side * 7.0
	player.global_position.y = SEA_Y - 0.4
	player.velocity = Vector3(side.x, -3.0, side.z) * 2.0
	main.hud.toast("Splash!", 1.5)


func _fade(f: Callable) -> void:
	if main.hud.has_method("fade") and DisplayServer.get_name() != "headless":
		player.set_physics_process(false)
		main.hud.fade(func():
			f.call()
			player.set_physics_process(true))
	else:
		f.call()


func _process(delta: float) -> void:
	if main == null:
		return
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam else player.global_position
	if under_sea() != _under:
		_under = under_sea()
		for b in _beds:
			(b as GeometryInstance3D).visibility_range_end = DECOR_DOWN if _under else DECOR_UP
	_reef_tick(at)
	var R: Vector3 = main.deep.REEF
	var want_glow := 0.0
	if _reef_state == 2 and main.water and main.water.underwater:
		want_glow = 1.0 - smoothstep(70.0, 130.0, Vector2(at.x - R.x, at.z - R.z).length())
	_glow = move_toward(_glow, want_glow, delta * 0.6)
	# out on the open sea: see further, thinner haze (so islands can be spotted even on Low)
	var d := at.x - sea_x(at.z)
	var want := clampf((d - 300.0) / 400.0, 0.0, 1.0) if at.y > -1.0 else 0.0
	_open = move_toward(_open, want, delta * 0.5)
	if cam and _open > 0.0:
		cam.far = lerpf(Settings.view, maxf(Settings.view, 1750.0), _open)
	elif cam and cam == player.camera:
		cam.far = Settings.view
	if main.atmos:
		main.atmos.set("open_sea", _open)
	# the pier lanterns at night
	var lit: float = main.night if main.get("night") != null else 0.0
	var root := get_node_or_null("SamfyaPier")
	if root:
		for c in root.get_children():
			if c is OmniLight3D:
				(c as OmniLight3D).light_energy = 1.6 * lit
				(c as OmniLight3D).visible = lit > 0.05
