extends Node3D
## N6 MOVING CARS (2026-12-20, Josaphat: "we need moving cars").
##
## Cars from the web's car pack (godot/data/cars.json: Cop, Taxi, SUV, two saloons, two sports cars, the same pack as
## the parked ones) drive the road network that roadnet.gd built, on the LEFT like in Zambia, at town speeds
## (30-50 km/h). At the end of a road they turn into another road that starts there (or turn round at a dead end).
## They keep their distance from the car in front, slow down and wait at junction plazas when another car is in it,
## and stop for people: you, residents crossing, animals; if you stand in the road too long they hoot.
## Headlights and tail lights glow at night (cop cars flash blue). Each car has a solid body on the crowd layer, so you
## bump into it like into a person (it never runs you over: it stops first).
## Cheap: only cars within SIM_R of you are moved every frame and drawn; the rest jump along once a second, hidden.
## Settings -> Graphics -> "Moving cars" (Settings.traffic: 0 = none .. 24).

const SIM_R := 260.0
const LANE := 1.3                    # metres left of the centre line (keep left)
const SKIP_ROADS := ["ring", "park"] # lake ring path and the park path: no cars
const MODELS := ["NormalCar1", "NormalCar2", "SUV", "Taxi", "SportsCar", "SportsCar2", "Cop", "NormalCar1", "Taxi", "SUV"]
const PAINTS := [Color("a8231c"), Color("e8e8e4"), Color("15161a"), Color("1f4f9a"), Color("aab0b8"), Color("2f6b45"), Color("e8b012"), Color("d4621a")]
const OWN := {"Cop": Color("e8e8e4"), "Taxi": Color("e8b012")}
const PARTS := {"glass": Color("16222e"), "tyre": Color("0d0e10"), "trim": Color("4a4e55"), "chrome": Color("d5d8dc"), "paint2": Color("2a2c31")}

var main: Node
var net: Node                        # roadnet.gd
var roads: Array = []                # {name, P: [Vector2], H, L: PackedFloat32Array (cumulative length), len, loop, ends: [[], []]}
var cars: Array = []
var _models := {}                    # model -> {mesh: ArrayMesh}
var _light_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var stops := 0                       # tests: times a car stopped for someone
var hoots := 0
var turns := 0


func setup(m: Node) -> void:
	main = m
	net = m.roadnet
	name = "Traffic"
	if net == null or net.paths.is_empty():
		return
	_light_mat = _emissive(Color(1.0, 0.95, 0.75))
	_tail_mat = _emissive(Color(0.9, 0.08, 0.05))
	_beacon_mat = _emissive(Color(0.15, 0.35, 1.0))
	var f := FileAccess.open("res://data/cars.json", FileAccess.READ)
	if f == null:
		return
	var pack: Dictionary = JSON.parse_string(f.get_as_text())
	for nm in net.paths:
		if nm in SKIP_ROADS:
			continue
		var p: Dictionary = net.paths[nm]
		var P: Array = p.P
		if P.size() < 4:
			continue
		var L := PackedFloat32Array([0.0])
		for i in range(1, P.size()):
			L.append(L[i - 1] + (P[i] as Vector2).distance_to(P[i - 1]))
		roads.append({"name": nm, "P": P, "H": p.H, "L": L, "len": L[L.size() - 1], "loop": p.loop})
	for r in roads:                   # which roads start or end near each end of this one
		r.ends = [[], []]
		for e in 2:
			var at: Vector2 = r.P[0] if e == 0 else r.P[r.P.size() - 1]
			for o in roads:
				if o == r:
					continue
				for oe in 2:
					var ot: Vector2 = o.P[0] if oe == 0 else o.P[o.P.size() - 1]
					if at.distance_to(ot) < 9.0:
						r.ends[e].append([o, oe])
				# or joins the middle of another road (a T-junction)
				if r.ends[e].is_empty():
					for i in range(0, o.P.size(), 2):
						if at.distance_to(o.P[i]) < 6.0:
							r.ends[e].append([o, -1 - i])
							break
	for mname in MODELS:
		if pack.has(mname) and not _models.has(mname):
			_models[mname] = pack[mname]
	Settings.changed.connect(_respawn)
	_respawn()


func _emissive(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.0
	return m


func _respawn() -> void:
	var want := int(Settings.get("traffic")) if Settings.get("traffic") != null else 14
	if want == cars.size():
		return
	for c in cars:
		(c.node as Node).queue_free()
	cars.clear()
	if roads.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 2512
	var total := 0.0
	for r in roads:
		total += float(r.len)
	for i in want:
		var pick := rng.randf() * total
		var r: Dictionary = roads[0]
		for rr in roads:
			if pick < float(rr.len):
				r = rr
				break
			pick -= float(rr.len)
		var model: String = MODELS[i % MODELS.size()]
		var paint: Color = OWN.get(model, PAINTS[rng.randi() % PAINTS.size()])
		var node := _make_car(model, paint)
		add_child(node)
		var c := {"node": node, "model": model, "road": r, "s": rng.randf() * float(r.len), "dir": 1 if rng.randf() < 0.5 else -1,
			"v": 0.0, "vmax": rng.randf_range(8.5, 13.5), "wait": 0.0, "hoot": 0.0, "cop": model == "Cop", "y": 0.0}
		cars.append(c)
		_place(c, 0.0)


## one mesh per car: the body in its paint and part colours (vertex colours), plus head/tail lights that glow at night
func _make_car(model: String, paint: Color) -> Node3D:
	var m: Dictionary = _models[model]
	var v: Array = m.v
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lights := {"head": SurfaceTool.new(), "tail": SurfaceTool.new(), "beacon": SurfaceTool.new()}
	for k in lights:
		lights[k].begin(Mesh.PRIMITIVE_TRIANGLES)
	var used := {"head": false, "tail": false, "beacon": false}
	for part in m.parts:
		var idx: Array = m.parts[part]
		var st: SurfaceTool = lights[part] if lights.has(part) else body
		if lights.has(part):
			used[part] = idx.size() > 0
		var col: Color = paint if part == "paint" else PARTS.get(part, PARTS.trim)
		for t in range(0, idx.size() - 2, 3):
			for k in [0, 2, 1]:                                   # three.js counter-clockwise -> Godot clockwise
				var i: int = int(idx[t + k])
				st.set_color(col)
				st.add_vertex(Vector3(float(v[i * 3]), float(v[i * 3 + 1]), float(v[i * 3 + 2])) / 1000.0 * 1.05)
	var mesh := ArrayMesh.new()
	body.generate_normals()
	body.commit(mesh)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.roughness = 0.42
	bm.metallic = 0.25
	mesh.surface_set_material(0, bm)
	for k in ["head", "tail", "beacon"]:
		if used[k]:
			lights[k].generate_normals()
			lights[k].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, {"head": _light_mat, "tail": _tail_mat, "beacon": _beacon_mat}[k])
	var root := Node3D.new()
	root.name = "car_" + model
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation.y = PI                    # the pack's nose points +Z; a car drives along its -Z like everything in Godot
	root.add_child(mi)
	var b := AnimatableBody3D.new()
	b.collision_layer = Crowd.LAYER
	b.collision_mask = 0
	b.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var sz: Array = m.size
	box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2])) * 1.05
	cs.shape = box
	cs.position.y = float(sz[1]) * 0.5
	b.add_child(cs)
	root.add_child(b)
	return root


## position + heading of a car at distance s along its road (its lane is on the left of its direction)
func _pose(c: Dictionary) -> Array:
	var r: Dictionary = c.road
	var L: PackedFloat32Array = r.L
	var s: float = clampf(float(c.s), 0.0, float(r.len))
	var i := L.bsearch(s) - 1
	i = clampi(i, 0, L.size() - 2)
	var seg := maxf(0.001, L[i + 1] - L[i])
	var k := (s - L[i]) / seg
	var a: Vector2 = r.P[i]
	var b: Vector2 = r.P[i + 1]
	var p := a.lerp(b, k)
	var t := (b - a).normalized() * float(c.dir)
	var left := Vector2(t.y, -t.x)                               # left of the way it drives
	p += left * LANE
	var y: float = lerpf(r.H[i], r.H[i + 1], k)
	return [Vector3(p.x, y, p.y), t]


func _place(c: Dictionary, delta: float) -> void:
	var pose := _pose(c)
	var n: Node3D = c.node
	var to: Vector3 = pose[0]
	var t: Vector2 = pose[1]
	var yaw := atan2(-t.x, -t.y)
	if delta > 0.0:
		n.rotation.y = lerp_angle(n.rotation.y, yaw, 1.0 - exp(-10.0 * delta))
	else:
		n.rotation.y = yaw
	n.global_position = to


func _physics_process(delta: float) -> void:
	if cars.is_empty() or main.player == null:
		return
	var pp: Vector3 = main.player.global_position
	var night: float = float(main.get("night")) if main.get("night") != null else 0.0
	var e := clampf(night * 3.0, 0.0, 3.0)
	_light_mat.emission_energy_multiplier = e
	_tail_mat.emission_energy_multiplier = e * 0.8 + 0.2
	_beacon_mat.emission_energy_multiplier = 3.0 if fmod(Time.get_ticks_msec() / 400.0, 2.0) < 1.0 else 0.0
	var blockers: Array = [pp]
	if main.crowd:
		for it in main.crowd.items:
			if is_instance_valid(it.node) and (it.node as Node3D).is_visible_in_tree() and not (it.node as Node3D).get_parent() == self:
				var q: Vector3 = (it.node as Node3D).global_position
				if absf(q.x - pp.x) < SIM_R and absf(q.z - pp.z) < SIM_R:
					blockers.append(q)
	for c in cars:
		var n: Node3D = c.node
		var near := n.global_position.distance_to(pp) < SIM_R
		n.visible = near
		var want: float = c.vmax
		if near:
			want = minf(want, _clear_ahead(c, blockers, pp))
		c.v = move_toward(float(c.v), want, (9.0 if want < float(c.v) else 2.5) * delta)
		c.s = float(c.s) + float(c.v) * delta * float(c.dir)
		if float(c.s) < 0.0 or float(c.s) > float(c.road.len):
			_next_road(c)
		if near:
			_place(c, delta)
		elif Engine.get_physics_frames() % 60 == 0:
			_place(c, 0.0)


## how fast this car may go given what is in front of it: people, other cars, a busy junction
func _clear_ahead(c: Dictionary, blockers: Array, pp: Vector3) -> float:
	var n: Node3D = c.node
	var fwd := -n.global_transform.basis.z
	var at := n.global_position
	var lim: float = c.vmax
	for q in blockers:
		var d: Vector3 = q - at
		if absf(d.y) > 2.5:
			continue
		var ahead := d.dot(fwd)
		var side := absf(d.dot(n.global_transform.basis.x))
		if ahead > 0.0 and ahead < 11.0 and side < 1.9:
			lim = minf(lim, maxf(0.0, (ahead - 3.2) * 1.4))
			if lim < 0.3:
				if float(c.wait) <= 0.0:
					stops += 1
				c.wait = float(c.wait) + get_physics_process_delta_time()
				if q == pp and float(c.wait) > 2.5 and float(c.hoot) <= 0.0 and main.hud and at.distance_to(pp) < 14.0:
					c.hoot = 6.0
					hoots += 1
					if main.sound and main.sound.has_method("ui"):
						main.sound.ui("switch")
					main.hud.toast("BEEP BEEP! A %s wants to get past." % String(c.model).replace("NormalCar1", "car").replace("NormalCar2", "car"), 2.0)
	c.hoot = maxf(0.0, float(c.hoot) - get_physics_process_delta_time())
	if lim >= 0.3:
		c.wait = 0.0
	for o in cars:
		if o == c or not (o.node as Node3D).visible:
			continue
		var d2: Vector3 = (o.node as Node3D).global_position - at
		var ahead2 := d2.dot(fwd)
		if ahead2 > 0.0 and ahead2 < 14.0 and absf(d2.dot(n.global_transform.basis.x)) < 1.8:
			lim = minf(lim, maxf(0.0, (ahead2 - 6.0) * 1.2 + float(o.v) * 0.6))
	return lim


func _next_road(c: Dictionary) -> void:
	var r: Dictionary = c.road
	var end := 0 if float(c.s) < 0.0 else 1
	if r.loop:
		c.s = fposmod(float(c.s), float(r.len))
		return
	var opts: Array = r.ends[end]
	if opts.is_empty():
		c.dir = -int(c.dir)                                   # dead end: turn round
		c.s = clampf(float(c.s), 0.0, float(r.len))
		return
	var o: Array = opts[randi() % opts.size()]
	var nr: Dictionary = o[0]
	var oe: int = o[1]
	turns += 1
	c.road = nr
	if oe == 0:
		c.s = 0.5
		c.dir = 1
	elif oe == 1:
		c.s = float(nr.len) - 0.5
		c.dir = -1
	else:
		var i := -1 - oe
		c.s = float(nr.L[clampi(i, 0, nr.L.size() - 1)])
		c.dir = 1 if randf() < 0.5 else -1
