extends Node3D
## What every walk-in villa of Kopala Heights shares (2026-12-22): it is put together from the villa kit
## (scripts/world/villakit.gd) in the kit frame: FRONT = -Z, the plot is 30 x 30 m round the origin, y = 0 is the terrace,
## B above the road, floors F apart. The drive comes up at x = +11.5; a villa with `mirror` is built the other way round
## (drive at x = -11.5). A design only has to override design(); see villa_lodge.gd, villa_mansion.gd ...
##
## wall(side, y, start, fixed, "P4 D4 G2 ..."): side = the way the OUTSIDE looks: F -Z, B +Z, L -X, R +X.
##   P plaster  C concrete  S stone  G glass  D glass with a sliding door  O doorway  W plaster + timber slats
##   K concrete + timber slats  T timber slats alone  H double-height glass  A garage opening  _ nothing;  number = metres

const VillaKit := preload("res://scripts/world/villakit.gd")
const B := 1.8                     # height of the plot above the road
const F := 3.6                     # floor to floor
const RISE := 1.0718               # a 4 m roof slope climbs this much
const PARTS := {"P": "wall_plaster_%dm", "C": "wall_concrete_%dm", "S": "wall_stone_%dm", "G": "glass_panel_%dm", "D": "glass_door_frame_%dm",
	"O": "wall_doorway_%dm", "H": "glass_double_height_%dm", "A": "garage_opening_%dm"}

var main: Node
var kit: VillaKit
var mirror := false
var doors: Array = []              # {node, shut, slide, at, k}
var lamps: Array = []              # OmniLights, on at night
var pool: MeshInstance3D
var fires: Array = []
var cars: Array = []               # [model, colour, place, yaw]
var entry: Array = []              # [door, step in front of it] when that is not the first sliding door
var tour: Array = []               # the walk of --villatest: [what, [points]]
var _t := 0.0


func design() -> void:
	pass


## After build(): lamps, fires and other live things.
func finish() -> void:
	pass


func setup(m: Node, water_mat: Material) -> void:
	main = m
	kit = VillaKit.new()
	kit.mirror = mirror
	_water_mat = water_mat
	design()
	var lawn := StandardMaterial3D.new()
	lawn.albedo_color = Color("4f7d38")
	lawn.roughness = 1.0
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color("8a5236")
	soil.roughness = 1.0
	kit.build(self, {"lawn": lawn, "soil": soil})
	finish()


## A point or direction of the design in this node's frame (mirrored villas are built the other way round).
func P(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z) if mirror else v


func _in(part: String, at: Vector3, yaw := 0.0, scale := Vector3.ONE) -> void:
	kit.put(part, at, yaw, scale, true)


func wall(side: String, y: float, start: float, fixed: float, spec: String) -> void:
	var a := start
	for s in spec.split(" ", false):
		var n := int(s.substr(1))
		var at: Vector3
		var yaw := 0.0
		match side:
			"F": at = Vector3(a, y, fixed)
			"B":
				at = Vector3(a + n, y, fixed)
				yaw = 180.0
			"L":
				at = Vector3(fixed, y, a + n)
				yaw = 90.0
			"R":
				at = Vector3(fixed, y, a)
				yaw = -90.0
		a += n
		var c := s[0]
		if c == "_":
			continue
		if c in ["W", "K"]:
			kit.put((PARTS["P" if c == "W" else "C"] as String) % n, at, yaw)
		if c in ["W", "K", "T"]:
			for k in int(n / 2.0):
				kit.put("wood_slat_panel_2m", at + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(k * 2, 0, 0), yaw)
			continue
		kit.put((PARTS[c] as String) % n, at, yaw)
		if c == "D":
			_door(at, yaw)


func rails(side: String, y: float, start: float, fixed: float, length: int) -> void:
	for k in int(length / 2.0):
		var a := start + k * 2
		match side:
			"F": kit.put("railing_glass_2m", Vector3(a, y, fixed))
			"B": kit.put("railing_glass_2m", Vector3(a + 2, y, fixed), 180)
			"L": kit.put("railing_glass_2m", Vector3(fixed, y, a + 2), 90)
			"R": kit.put("railing_glass_2m", Vector3(fixed, y, a), -90)


## A floor on the 2 m grid with holes (Rect2 in x, z).
func slab(y: float, x0: int, z0: int, x1: int, z1: int, holes: Array = []) -> void:
	var free := func(x: int, z: int, n: int) -> bool:
		if x + n > x1 or z + n > z1:
			return false
		for h in holes:
			if (h as Rect2).intersects(Rect2(x, z, n, n)):
				return false
		return true
	var done := {}
	for z in range(z0, z1, 2):
		for x in range(x0, x1, 2):
			if done.has(Vector2i(x, z)) or not free.call(x, z, 2):
				continue
			var big: bool = free.call(x, z, 4) and not done.has(Vector2i(x + 2, z))
			kit.put("floor_slab_4m" if big else "floor_slab_2m", Vector3(x, y, z))
			if big:
				for q in [Vector2i(x, z + 2), Vector2i(x + 2, z), Vector2i(x + 2, z + 2)]:
					done[q] = true


## White eaves with an LED strip along the sides of a slab.
func eaves(y: float, x0: int, z0: int, x1: int, z1: int, sides := "FBLR") -> void:
	for x in range(x0, x1, 2):
		if sides.contains("F"): kit.put("roof_edge_2m", Vector3(x, y, z0))
		if sides.contains("B"): kit.put("roof_edge_2m", Vector3(x + 2, y, z1), 180)
	for z in range(z0, z1, 2):
		if sides.contains("L"): kit.put("roof_edge_2m", Vector3(x0, y, z + 2), 90)
		if sides.contains("R"): kit.put("roof_edge_2m", Vector3(x1, y, z), -90)
	if sides.contains("F") and sides.contains("L"): kit.put("roof_edge_corner", Vector3(x0, y, z0))
	if sides.contains("F") and sides.contains("R"): kit.put("roof_edge_corner", Vector3(x1, y, z0), -90)
	if sides.contains("B") and sides.contains("R"): kit.put("roof_edge_corner", Vector3(x1, y, z1), 180)
	if sides.contains("B") and sides.contains("L"): kit.put("roof_edge_corner", Vector3(x0, y, z1), 90)


## A big sloping roof, `n` pieces of 4 m from `low` (x, underside y), climbing to +X (dir 1) or -X (dir -1).
func slope(low: Vector2, dir: int, n: int, z0: int, z1: int) -> void:
	for k in n:
		for z in range(z0, z1, 2):
			var at := Vector3(low.x + dir * 4 * k, low.y + RISE * k, z + 2 if dir > 0 else z)
			kit.put("roof_slope_2x4m", at, 90.0 if dir > 0 else -90.0)


## The glass that fills a front between a level wall top and the slope above it (climbing to +X), `n` x 4 m.
func gable(x: float, y: float, z: float, n: int) -> void:
	for k in n:
		if k > 0:
			kit.put("glass_panel_4m", Vector3(x + 4 * k, y, z), 0, Vector3(1, RISE * k / 3.4, 1), false, false)
		kit.put("roof_gable_glass_4m", Vector3(x + 4 * k, y + RISE * k, z))


# ------------------------------------------------------------------------------------------------ the plot
## The raised plot. areas: [what, x0, z0, x1, z1] on whole metres, later ones win; "hole" = nothing at all (pools, pits),
## "low" = down at road level (planted), "lawn", or a kit material (floor_tile, dark_concrete ...).
func ground(areas: Array) -> void:
	var g := {}
	for x in range(-15, 15):
		for z in range(-15, 15):
			var w := "lawn"
			for a in areas:
				if x >= a[1] and x < a[3] and z >= a[2] and z < a[4]:
					w = a[0]
			g[Vector2i(x, z)] = w
	var lo := -B - 0.6
	_merge(g, func(w: String) -> String: return "" if w in ["hole", "low"] else "s",
		func(_w: String, a: Vector2i, b: Vector2i) -> void: kit.box("stone_wall", Vector3(a.x, lo, a.y), Vector3(b.x, -0.2, b.y)))
	_merge(g, func(w: String) -> String: return "" if w in ["hole", "low"] else w,
		func(w: String, a: Vector2i, b: Vector2i) -> void: kit.box(w, Vector3(a.x, -0.2, a.y), Vector3(b.x, -0.03 if w == "lawn" else 0.0, b.y)))
	_merge(g, func(w: String) -> String: return "low" if w == "low" else "",
		func(_w: String, a: Vector2i, b: Vector2i) -> void: kit.box("soil", Vector3(a.x, lo, a.y), Vector3(b.x, -B + 0.03, b.y)))


## Big rectangles instead of 900 little squares.
func _merge(g: Dictionary, key: Callable, out: Callable) -> void:
	var done := {}
	for z in range(-15, 15):
		for x in range(-15, 15):
			var p := Vector2i(x, z)
			var k: String = key.call(g[p])
			if k == "" or done.has(p):
				continue
			var x1 := x
			while x1 < 15 and not done.has(Vector2i(x1, z)) and key.call(g[Vector2i(x1, z)]) == k:
				x1 += 1
			var z1 := z + 1
			while z1 < 15:
				var all := true
				for q in range(x, x1):
					if done.has(Vector2i(q, z1)) or key.call(g[Vector2i(q, z1)]) != k:
						all = false
						break
				if not all:
					break
				z1 += 1
			for a in range(x, x1):
				for b in range(z, z1):
					done[Vector2i(a, b)] = true
			out.call(g[p], p, Vector2i(x1, z1))


## Garden walls with a dark cap: both sides and the back, and pieces of the front ([x0, x1] pairs).
func garden_wall(front: Array = [], mat := "white_plaster") -> void:
	var w := [[Vector3(-15.02, -B - 0.5, -15), Vector3(-14.7, 1.3, 15)], [Vector3(-14.7, -0.2, 14.7), Vector3(14.7, 1.3, 15.02)],
		[Vector3(14.7, -0.2, -15), Vector3(15.02, 1.3, 15)]]
	for f in front:
		w.append([Vector3(f[0], -0.2, -15), Vector3(f[1], 0.55, -14.7)])
	for q in w:
		var top: float = q[1].y
		kit.box(mat, q[0], q[1])
		kit.box("dark_concrete", Vector3(q[0].x - 0.05, top, q[0].z - 0.05), Vector3(q[1].x + 0.05, top + 0.1, q[1].z + 0.05), false)


## The planted strip at road level, under a pool that spills over.
func low_garden(x0: float, x1: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(x0 * 7 + x1 * 31)
	var x := x0 + 0.8
	var k := 0
	while x < x1 - 0.5:
		var z := -13.9 + rng.randf_range(-0.4, 0.5)
		if k % 3 == 0:
			kit.put("boulder", Vector3(x, -B - 0.02, z), rng.randf() * 360.0, Vector3.ONE * rng.randf_range(0.6, 1.1))
		elif k % 3 == 1:
			kit.put("planter_palm", Vector3(x, -B, z), rng.randf() * 360.0, Vector3.ONE * rng.randf_range(0.9, 1.15))
		else:
			kit.put("bollard_light", Vector3(x, -B, z - 0.4))
		x += rng.randf_range(1.5, 2.1)
		k += 1


func palms(y: float, at: Array, size := 1.2) -> void:
	for p in at:
		kit.put("planter_palm", Vector3(p[0], y, p[1]), p[0] * 47.0, Vector3.ONE * size)


func gate() -> void:
	kit.put("gate_pillar", Vector3(8.4, 0, -14.4))
	kit.put("gate_pillar", Vector3(14.3, 0, -14.4))
	for z in [-11.0, -7.0, -3.0]:
		kit.put("bollard_light", Vector3(8.3, 0, z))


# ------------------------------------------------------------------------------------------------ water
var _water_mat: Material
var _sheets: Array = []

## A real pool, 1.7 m deep. steps: the x of each 2 m flight on the house side; spill: the front edge runs over.
func pool_box(x0: int, z0: int, x1: int, z1: int, steps: Array, spill := false) -> void:
	kit.put("pool_corner", Vector3(x0, 0, z0))
	kit.put("pool_corner", Vector3(x1, 0, z0), -90)
	kit.put("pool_corner", Vector3(x1, 0, z1), 180)
	kit.put("pool_corner", Vector3(x0, 0, z1), 90)
	for x in range(x0 + 2, x1 - 2, 2):
		kit.put("pool_infinity_edge_2m" if spill else "pool_edge_2m", Vector3(x, 0, z0))
		kit.put("pool_steps" if x in steps else "pool_edge_2m", Vector3(x + 2, 0, z1), 180)
		for z in range(z0 + 2, z1 - 2, 2):
			kit.put("pool_floor_2m", Vector3(x, 0, z))
	for z in range(z0 + 2, z1 - 2, 2):
		kit.put("pool_edge_2m", Vector3(x0, 0, z + 2), 90)
		kit.put("pool_edge_2m", Vector3(x1, 0, z), -90)
	var c := Vector3((x0 + x1) * 0.5, -0.11, (z0 + z1) * 0.5 - (0.08 if spill else 0.0))
	pool = _sheet("WATER_pool_heights_%s" % String(name).to_lower(), Vector2(x1 - x0 - 0.6, z1 - z0 - 0.45), c, _water_mat)
	pool.add_to_group("water_body", true)
	_sheets.append(pool)
	if spill:
		_spill(x0 + 2.0, x1 - 2.0, z0)
	lamp(Vector3(c.x, -1.0, c.z), maxf(8.0, (x1 - x0) * 0.6), 2.2, Color(0.25, 0.7, 1.0))
	if z1 - z0 > 10:
		lamp(Vector3(c.x, -1.0, z0 + 3.0), 8.0, 2.0, Color(0.25, 0.7, 1.0))


## A thin sheet down the tiles, and the lit trough it lands in.
func _spill(x0: float, x1: float, z: float) -> void:
	var fall := MeshInstance3D.new()
	fall.name = "Spill"
	var q := QuadMesh.new()
	q.size = Vector2(x1 - x0, 1.42)
	fall.mesh = q
	fall.position = P(Vector3((x0 + x1) * 0.5, -0.83, z - 0.04))
	fall.rotation.y = PI
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/villa_spill.gdshader")
	fall.material_override = sm
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fall)
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.25, 0.62, 0.78, 0.8)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.roughness = 0.08
	_sheet("Trough", Vector2(x1 - x0, 0.48), Vector3((x0 + x1) * 0.5, -1.5, z - 0.24), tm)
	lamp(Vector3((x0 + x1) * 0.5, -1.0, z - 1.2), 6.0, 1.4, Color(0.35, 0.75, 1.0))


func _sheet(nm: String, size: Vector2, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 10
	p.subdivide_depth = 5
	mi.mesh = p
	mi.position = P(at)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if nm.begins_with("WATER") and main.water and main.water.has_method("add_body"):
		main.water.add_body(mi, false)
	return mi


# ------------------------------------------------------------------------------------------------ live things
func _door(at: Vector3, yaw: float) -> void:
	var p: Dictionary = VillaKit.parts()["glass_sliding_door"]
	var r := Basis(Vector3.UP, deg_to_rad(yaw))
	var b := AnimatableBody3D.new()
	b.name = "SlidingDoor"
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
	# the leaf's pivot is its corner, so a mirrored one starts from the other end and slides the other way
	b.position = P(at + r * Vector3(1.03 + (1.94 if mirror else 0.0), 0, 0))
	b.rotation.y = deg_to_rad(-yaw if mirror else yaw)
	add_child(b)
	doors.append({"node": b, "shut": b.position, "slide": P(r * Vector3(1.8, 0, 0)), "at": P(at + r * Vector3(2, 1, 0)), "k": 0.0})


func lamp(at: Vector3, reach := 8.0, energy := 1.2, col := Color(1.0, 0.72, 0.42)) -> void:
	var o := OmniLight3D.new()
	o.position = P(at)
	o.omni_range = reach
	o.set_meta("e", energy * 1.5)
	o.light_color = col
	o.light_energy = 0.0
	o.visible = false
	o.distance_fade_enabled = true
	o.distance_fade_begin = 60.0
	o.distance_fade_length = 25.0
	add_child(o)
	lamps.append(o)


func _dining(at: Vector3, inside: bool, yaw := 0.0) -> void:
	kit.put("dining_table", at, yaw, Vector3.ONE, inside)
	var r := Basis(Vector3.UP, deg_to_rad(yaw))
	for x in [-0.85, 0.0, 0.85]:
		kit.put("dining_chair", at + r * Vector3(x, 0, 0.72), yaw, Vector3.ONE, inside)
		kit.put("dining_chair", at + r * Vector3(x, 0, -0.72), yaw + 180, Vector3.ONE, inside)


func fire(at: Vector3, half := Vector2(0.45, 0.12), size := 1.0) -> void:
	var f := CPUParticles3D.new()
	f.name = "Fire"
	f.position = P(at)
	f.amount = 28
	f.lifetime = 0.8
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.36) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	m.albedo_texture = g
	q.material = m
	f.mesh = q
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = Vector3(half.x, 0.02, half.y)
	f.direction = Vector3.UP
	f.spread = 8.0
	f.gravity = Vector3(0, 0.6, 0)
	f.initial_velocity_min = 0.35
	f.initial_velocity_max = 0.8 * size
	var c := Gradient.new()
	c.colors = PackedColorArray([Color(1.0, 0.75, 0.25, 0.9), Color(1.0, 0.35, 0.08, 0.6), Color(0.6, 0.1, 0.02, 0.0)])
	c.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	f.color_ramp = c
	var sz := Curve.new()
	sz.add_point(Vector2(0, 1.0))
	sz.add_point(Vector2(1, 0.25))
	f.scale_amount_curve = sz
	f.visibility_range_end = 120.0
	f.emitting = false
	add_child(f)
	fires.append(f)


## Called by villas.gd every frame.
func update(dt: float, night: float, near: Vector3) -> void:
	kit.led.emission_energy_multiplier = 0.45 + night * 0.95
	_t += dt
	var me := to_local(near)
	var close := me.length() < 90.0
	for d in doors:
		var want := 1.0 if close and (me - (d.at as Vector3)).length() < 3.2 else 0.0
		if not is_equal_approx(d.k, want):
			d.k = move_toward(d.k, want, dt * 1.8)
			(d.node as Node3D).position = (d.shut as Vector3) + (d.slide as Vector3) * smoothstep(0.0, 1.0, d.k)
	var on := bool(Settings.villa_lights) and night > 0.05 and close
	for o in lamps:
		o.visible = on
		if on:
			o.light_energy = float(o.get_meta("e")) * night
	for f in fires:
		if f.emitting != close:
			f.emitting = close
