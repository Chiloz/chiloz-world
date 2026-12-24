extends Node3D
## The gardens of the 48 mini houses (2026-12-22, Josaphat: "fix the mini houses, we have assets we can use on them").
## The houses themselves are baked in the town; they stood bare on the grass, which is also why they looked so far apart.
## Now each one has its own plot that runs up to the neighbour's and to the street: a fence (four kinds), a gate with a path to
## the front door, plants on the steps, chairs on the veranda, and what a family has outside: vegetables, a washing line, a
## braai, a carport, a table under the tree. Built from the villa kit, the trees and bushes and a few simple shapes, baked per
## group of neighbours. The fences only stop the player (their own layer): the residents walk home as before.

const VillaKit := preload("res://scripts/world/villakit.gd")
const Plan := preload("res://scripts/world/worldplan.gd")
const LAYER := 1 << 10
const RANGE := 170.0
const GATE := 1.3                 # half the opening

var main: Node
var yards: Array = []             # {id, gate: Vector3, step: Vector3, w: [l, r, f, b]}
var _all: Array = []
var _green := {}                  # species -> [Transform3D]


func setup(m: Node) -> void:
	main = m
	name = "Yards"
	main.player.collision_mask |= LAYER
	_all = main.homes.homes.filter(func(h): return String(h.id).begins_with("home-"))
	var groups := {}
	for h in _all:
		var key := Vector2i(roundi(float(h.box.x) / 60.0), roundi(float(h.box.z) / 60.0))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(h)
	for key in groups:
		_group(groups[key])
	Settings.changed.connect(_show)
	_show()


## Settings -> Gardens: weak PCs can do without them.
func _show() -> void:
	visible = Settings.gardens
	if visible:
		main.player.collision_mask |= LAYER
	else:
		main.player.collision_mask &= ~LAYER


func _mat(c: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _y(x: float, z: float, near: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, near + 2.2, z), Vector3(x, near - 4.0, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit.position.y) if not hit.is_empty() else near


## Is this spot still this house's own ground? Nearer to it than to any other house, off the road and the pavement.
func _mine(h: Dictionary, p: Vector2) -> bool:
	if Plan.on_road(p.x, p.y, 2.3):
		return false
	var d := _dist(h, p)
	for o in _all:
		if o != h and absf(float(o.box.x) - p.x) < 30.0 and absf(float(o.box.z) - p.y) < 30.0 and _dist(o, p) < d + 0.25:
			return false
	return true


func _dist(h: Dictionary, p: Vector2) -> float:
	var b: Dictionary = h.box
	var q := (p - Vector2(b.x, b.z)).rotated(float(b.rot))         # into the house's frame
	var e := q.abs() - Vector2(b.hw, b.hd)
	return Vector2(maxf(e.x, 0), maxf(e.y, 0)).length() + minf(maxf(e.x, e.y), 0.0)


## Something solid already standing here (a shop, a lamp, a tree)?
func _blocked(p: Vector3, r := 0.35) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform.origin = p + Vector3(0, 0.45 + r, 0)
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _group(list: Array) -> void:
	var node := Node3D.new()
	add_child(node)
	var c := Vector3.ZERO
	for h in list:
		c += Vector3(h.box.x, 0, h.box.z) / list.size()
	node.position = c
	var kit := VillaKit.new()
	_green = {"Bush_Common": [], "CommonTree_1": [], "CommonTree_3": []}
	for h in list:
		_yard(h, kit, c, node)
	kit.merge_plain = true
	kit.quiet = ["red", "yellow", "pink", "path", "soil", "leaf"]
	kit.build(node, {"white": _mat(Color("f3f1ea")), "hedge": _mat(Color("3f6b32"), 1.0), "soil": _mat(Color("6b4630"), 1.0), "leaf": _mat(Color("5d9a3c"), 1.0),
		"maize": _mat(Color("7fae3f"), 1.0), "red": _mat(Color("d9483b")), "yellow": _mat(Color("f2c53d")), "pink": _mat(Color("e77aa8")),
		"blue": _mat(Color("4d7fc4")), "brick": _mat(Color("a65a42"), 1.0), "tin": _mat(Color("9aa3a8"), 0.45, 0.6), "path": _mat(Color("bdb3a2"), 1.0)})
	for g in node.get_children():
		if g is MeshInstance3D:
			(g as MeshInstance3D).visibility_range_end = RANGE
			for small in ["plainq", "led_warm", "marble"]:
				if String(g.name).ends_with(small):
					(g as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif g is StaticBody3D:
			(g as StaticBody3D).collision_layer = LAYER
			(g as StaticBody3D).collision_mask = 0
	var root: Node = (load("res://world/trees_v1.glb") as PackedScene).instantiate()
	for sp in _green:
		var src := root.find_child(sp, true, false) as MeshInstance3D
		if src == null or _green[sp].is_empty():
			continue
		var mesh: Mesh = src.mesh.duplicate()
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, src.get_active_material(s))
		var bb := mesh.get_aabb()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = _green[sp].size()
		for i in mm.instance_count:
			var t: Transform3D = _green[sp][i]                       # its scale is the height in metres
			t.basis = t.basis * (1.0 / bb.size.y)
			t.origin -= Vector3(0, bb.position.y * t.basis.get_scale().y + 0.04, 0)
			mm.set_instance_transform(i, t)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = RANGE
		node.add_child(mi)
	root.free()


func _yard(h: Dictionary, kit: VillaKit, c: Vector3, node: Node3D) -> void:
	var b: Dictionary = h.box
	var rng := RandomNumberGenerator.new()
	rng.seed = int(b.seed) + 77
	var o := Vector2(b.x, b.z)
	var rot := float(b.rot)
	var ax := Vector2(1, 0).rotated(-rot)                          # local +x and +z (the front) in the world
	var az := Vector2(0, 1).rotated(-rot)
	var hw := float(b.hw)
	var hd := float(b.hd)
	var dx := float(b.doorX)
	var base: float = h.step.y
	var W := func(x: float, z: float) -> Vector2: return o + ax * x + az * z
	# how far the plot goes: right, left, front, back
	var ext := [hw + 0.8, hw + 0.8, 7.0, hd + 0.8]
	var most := [hw + 7.0, hw + 7.0, 10.4, hd + 6.5]
	for step in 26:
		for s in 4:
			var e: float = ext[s] + 0.4
			if e > most[s]:
				continue
			var good := true
			for k in 5:
				var t := k / 4.0
				var p: Vector2
				if s < 2:
					p = W.call(e * (1 if s == 0 else -1), lerpf(-ext[3], ext[2], t))
				else:
					p = W.call(lerpf(-ext[1], ext[0], t), e * (1 if s == 2 else -1))
				good = good and _mine(h, p)
			if good:
				ext[s] = e
			else:
				most[s] = 0.0
	var L: float = -ext[1]
	var R: float = ext[0]
	var T: float = ext[2]
	var K: float = -ext[3]
	var yaw := rad_to_deg(rot)
	var at := func(x: float, z: float, up := 0.0) -> Vector3:
		var p: Vector2 = W.call(x, z)
		return Vector3(p.x, _y(p.x, p.y, base) + up, p.y) - c
	var free := func(x: float, z: float, r := 0.5) -> bool:
		if x - r < L or x + r > R or z - r < K or z + r > T or absf(x - dx) < 1.2 + r and z > hd:
			return false
		var p: Vector3 = at.call(x, z)
		return not _blocked(p + c, r)
	# ---- the fence
	var kind := rng.randi_range(0, 3)
	var line := func(x0: float, z0: float, x1: float, z1: float) -> void:
		var len := Vector2(x1 - x0, z1 - z0).length()
		var n := maxi(1, roundi(len / 1.9))
		for i in n:
			var a := Vector2(lerpf(x0, x1, float(i) / n), lerpf(z0, z1, float(i) / n))
			var e := Vector2(lerpf(x0, x1, float(i + 1) / n), lerpf(z0, z1, float(i + 1) / n))
			var pa: Vector3 = at.call(a.x, a.y)
			var pe: Vector3 = at.call(e.x, e.y)
			var m := (pa + pe) * 0.5
			if _blocked(m + c, 0.3) or absf(pa.y - pe.y) > 0.7:
				continue
			m.y = minf(pa.y, pe.y)
			var up := absf(pa.y - pe.y)
			var w := len / n + 0.02
			var y := yaw + (0.0 if absf(x1 - x0) > absf(z1 - z0) else 90.0)
			match kind:
				0:                                                 # a painted wall with a cap
					kit.block("white", m - Vector3(0, 0.3, 0), Vector3(w, 0.95 + up, 0.16), y)
					kit.block("brick", m + Vector3(0, 0.65 + up, 0), Vector3(w, 0.07, 0.24), y, false, false)
				1:                                                 # pickets
					var bs := Basis(Vector3.UP, deg_to_rad(y))
					for k in 6:
						kit.block("white", m + bs * Vector3((k - 2.5) * w / 6.0, -0.1, 0), Vector3(0.13, 0.95 + up, 0.04), y, false, false)
					for q in [0.25, 0.6]:
						kit.block("white", m + Vector3(0, q + up * 0.5, 0) + bs * Vector3(0, 0, 0.04), Vector3(w, 0.07, 0.04), y, false, q < 0.5)
				2:                                                 # a hedge
					kit.block("hedge", m - Vector3(0, 0.2, 0), Vector3(w + 0.1, 1.0 + up, 0.5), y)
					var g: Vector3 = m + Vector3(0, up * 0.5, 0)
					if i % 3 == 1:
						_green["Bush_Common"].append(Transform3D(Basis(Vector3.UP, i * 2.1) * 1.15, g))
				_:                                                 # brick feet and timber boards
					kit.block("brick", m - Vector3(0, 0.3, 0), Vector3(w, 0.6 + up, 0.2), y)
					for q in [0.42, 0.68]:
						kit.block("wood_ceiling", m + Vector3(0, q + up, 0), Vector3(w, 0.16, 0.05), y, false, false)
					kit.block("brick", pa - Vector3(0, 0.3, 0), Vector3(0.26, 1.3 + up, 0.26), y, false, false)
	line.call(L, K, R, K)
	line.call(L, K, L, T)
	line.call(R, K, R, T)
	if dx - GATE - L > 0.6:
		line.call(L, T, dx - GATE, T)
	if R - dx - GATE > 0.6:
		line.call(dx + GATE, T, R, T)
	for s in [-1.0, 1.0]:                                          # gate posts, one with the light
		var p: Vector3 = at.call(dx + s * (GATE + 0.16), T)
		if not _blocked(p + c, 0.2):
			kit.block("brick" if kind != 1 else "white", p - Vector3(0, 0.3, 0), Vector3(0.36, 1.55, 0.36), yaw)
			kit.block("dark_concrete", p + Vector3(0, 1.25, 0), Vector3(0.46, 0.08, 0.46), yaw, false, false)
			kit.block("led_warm", p + Vector3(0, 1.33, 0), Vector3(0.18, 0.16, 0.18), yaw, false, false)
	# ---- the path to the step, flowers on both sides
	var z := hd + 2.7
	while z < T + 0.3:
		kit.block("path", at.call(dx, z, -0.05), Vector3(1.25, 0.085, 0.62), yaw, false, false)
		if z > hd + 3.0 and z < T - 0.4:
			for s in [-1.0, 1.0]:
				var p: Vector3 = at.call(dx + s * 0.95, z)
				_flower(kit, p, ["red", "yellow", "pink", "white"][(int(z * 3) + int(b.seed)) % 4])
		z += 0.78
	# ---- the veranda: chairs, a plant at the steps
	var vz := hd + 1.25
	for s in [-1.0, 1.0]:
		var x: float = dx + s * 2.0
		if absf(x) < hw - 0.5:
			var p: Vector3 = at.call(x, vz)
			if p.y + c.y > base - 0.5:
				if s * dx < 0.0 or absf(dx) < 0.1:
					kit.put("dining_chair", p, yaw + 180.0 + 15.0 * s, Vector3.ONE, false, false)
					kit.put("dining_chair", at.call(x + s * 0.8, vz), yaw + 180.0 - 20.0 * s, Vector3.ONE, false, false)
				else:
					kit.put("planter_palm", p, x * 40.0, Vector3.ONE * 0.8, false, false)
	# ---- what this family has outside. Try the places round the house, biggest things first.
	var todo := ["car", "veg", "wash", "table", "braai", "tree", "maize", "tree2", "bushes", "dog"]
	if rng.randf() < 0.6:
		todo.erase("car")
	for what in todo:
		var r: float = {"car": 1.75, "veg": 1.25, "wash": 1.3, "table": 1.35, "braai": 0.7, "tree": 1.0, "tree2": 1.0, "maize": 1.2, "bushes": 0.6, "dog": 0.6}[what]
		for i in 14:
			var x := rng.randf_range(L + r + 0.2, R - r - 0.2)
			var y := rng.randf_range(K + r + 0.2, T - r - 0.2)
			if what == "car":
				if i > 1:
					break
				x = (R - r - 0.15) if i == 0 else (L + r + 0.15)
				y = T - 2.9
				if not free.call(x, y - 1.4, 1.45) or not free.call(x, y + 1.3, 1.45):
					continue
			var taken := false
			for u in h.get("_things", []):
				if Vector2(x, y).distance_to(u[0]) < r + float(u[1]) + 0.25:
					taken = true
			if taken or not free.call(x, y, r) or absf(x) < hw + r and absf(y) < hd + r + (2.0 if y > 0 else 0.0):
				continue
			if not h.has("_things"):
				h["_things"] = []
			h["_things"].append([Vector2(x, y), r if what != "car" else 2.7])
			_thing(kit, what, at.call(x, y), yaw + (0.0 if what in ["car", "veg", "maize"] else rng.randf_range(-25, 25)), rng, node)
			break
	h.erase("_things")
	var g: Vector2 = W.call(dx, T + 0.9)
	yards.append({"id": h.id, "gate": Vector3(g.x, _y(g.x, g.y, base), g.y), "step": h.step, "w": [L, R, T, K]})


func _flower(kit: VillaKit, p: Vector3, col: String) -> void:
	kit.block("leaf", p - Vector3(0, 0.03, 0), Vector3(0.3, 0.2, 0.3), p.x * 50.0, false, false)
	for i in 3:
		var a := i * 2.1 + p.z
		kit.block(col, p + Vector3(cos(a) * 0.12, 0.2, sin(a) * 0.12), Vector3(0.12, 0.1, 0.12), i * 30.0, false, false)


func _thing(kit: VillaKit, what: String, p: Vector3, yaw: float, rng: RandomNumberGenerator, node: Node3D) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	match what:
		"car":
			for q in [Vector3(-1.55, 0, -2.4), Vector3(1.55, 0, -2.4), Vector3(-1.55, 0, 2.4), Vector3(1.55, 0, 2.4)]:
				kit.block("black_metal", p + b * q - Vector3(0, 0.2, 0), Vector3(0.12, 2.6, 0.12), yaw)
			kit.block("tin", p + Vector3(0, 2.4, 0), Vector3(3.5, 0.08, 5.4), yaw, false, false)
			kit.block("path", p - Vector3(0, 0.06, 0), Vector3(3.1, 0.09, 5.2), yaw, false, false)
			var T: Node = main.traffic
			if T and T.get("_models"):
				var m: String = ["NormalCar1", "NormalCar2", "SUV"][rng.randi() % 3]
				if T._models.has(m):
					var car: Node3D = T._make_car(m, [Color("a8231c"), Color("e8e8e4"), Color("1f4f9a"), Color("3c6e47")][rng.randi() % 4])
					node.add_child(car)
					car.position = p + Vector3(0, 0.03, 0)
					car.rotation.y = deg_to_rad(yaw)
		"veg":
			kit.block("wood_slat", p - Vector3(0, 0.1, 0), Vector3(2.3, 0.3, 1.7), yaw)
			kit.block("soil", p + Vector3(0, 0.12, 0), Vector3(2.15, 0.1, 1.55), yaw, false, false)
			for i in 4:
				for k in 3:
					var q := p + b * Vector3(-0.8 + i * 0.53, 0.2, -0.5 + k * 0.5)
					kit.block("leaf", q, Vector3(0.26, 0.16, 0.26), i * 25.0 + k * 40.0, false, false)
					if (i + k) % 3 == 0:
						kit.block("red", q + Vector3(0, 0.14, 0), Vector3(0.09, 0.09, 0.09), 20, false, false)
		"maize":
			kit.block("soil", p - Vector3(0, 0.05, 0), Vector3(2.2, 0.12, 1.7), yaw, false, false)
			for i in 5:
				for k in 4:
					var q := p + b * Vector3(-0.85 + i * 0.42, 0.0, -0.6 + k * 0.4)
					var tall := 1.1 + 0.4 * fmod(i * 0.37 + k * 0.61, 1.0)
					kit.block("maize", q, Vector3(0.05, tall, 0.05), 0, false, false)
					kit.block("maize", q + Vector3(0, tall * 0.45, 0), Vector3(0.5, 0.03, 0.08), i * 70.0 + k * 33.0, false, false)
					kit.block("maize", q + Vector3(0, tall * 0.7, 0), Vector3(0.4, 0.03, 0.08), i * 40.0 + k * 81.0, false, false)
					kit.block("yellow", q + Vector3(0, tall * 0.95, 0), Vector3(0.07, 0.18, 0.07), 0, false, false)
		"wash":
			for s in [-1.2, 1.2]:
				kit.block("tin", p + b * Vector3(s, -0.2, 0), Vector3(0.08, 2.1, 0.08), yaw)
				kit.block("tin", p + b * Vector3(s, 1.82, 0), Vector3(0.06, 0.06, 0.7), yaw, false, false)
			for z in [-0.28, 0.28]:
				kit.block("white", p + b * Vector3(0, 1.84, z), Vector3(2.4, 0.015, 0.015), yaw, false, false)
				for i in 4:
					var tall := 0.45 + 0.35 * rng.randf()
					kit.block(["red", "blue", "white", "yellow", "pink"][rng.randi() % 5], p + b * Vector3(-0.85 + i * 0.55, 1.84 - tall, z), Vector3(0.42, tall, 0.03), yaw, false, false)
		"table":
			if rng.randf() < 0.5:
				kit.put("umbrella", p, yaw, Vector3.ONE * 0.9)
			kit.put("coffee_table_marble", p, yaw, Vector3(0.6, 1.3, 0.8), false, false)
			for s in [-1.0, 1.0]:
				kit.put("dining_chair", p + b * Vector3(s * 0.95, 0, 0), yaw + 90.0 * s, Vector3.ONE, false, false)
		"braai":
			var c := CylinderMesh.new()
			c.top_radius = 0.32
			c.bottom_radius = 0.26
			c.height = 0.3
			c.radial_segments = 10
			c.rings = 1
			kit.shape("black_metal", c, Transform3D(b, p + Vector3(0, 0.75, 0)))
			for i in 3:
				kit.block("black_metal", p + Vector3(cos(i * 2.1) * 0.22, 0, sin(i * 2.1) * 0.22), Vector3(0.04, 0.7, 0.04), 0, false, false)
			kit.block("led_warm", p + Vector3(0, 0.86, 0), Vector3(0.3, 0.05, 0.3), yaw, false, false)
			kit.block("wood_ceiling", p + b * Vector3(0.62, 0, 0.1), Vector3(0.4, 0.42, 0.4), yaw + 20, false, false)
		"tree", "tree2":
			var k := "CommonTree_1" if what == "tree" else "CommonTree_3"
			_green[k].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * rng.randf_range(3.6, 5.2), p))
			for i in 7:
				kit.block("path", p + Vector3(cos(i * 0.9) * 0.62, -0.06, sin(i * 0.9) * 0.62), Vector3(0.3, 0.18, 0.22), -rad_to_deg(i * 0.9) + 90.0, false, false)
			kit.block("wood_slat", p - Vector3(0, 0.1, 0), Vector3(0.22, 1.6, 0.22), 0, false, true)
		"bushes":
			for i in 3:
				_green["Bush_Common"].append(Transform3D(Basis(Vector3.UP, i * 1.7) * (0.7 + 0.25 * i), p + Vector3(cos(i * 2.1) * 0.5, 0, sin(i * 2.1) * 0.5)))
		"dog":
			kit.block("wood_ceiling", p, Vector3(0.75, 0.6, 0.95), yaw)
			var r := PrismMesh.new()
			r.size = Vector3(0.95, 0.35, 1.1)
			kit.shape("red", r, Transform3D(b, p + Vector3(0, 0.77, 0)))
			kit.block("black_metal", p + b * Vector3(0, 0.02, 0.476), Vector3(0.36, 0.42, 0.01), yaw, false, false)


