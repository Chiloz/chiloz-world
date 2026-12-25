extends Node3D
## CARS WITH A PURPOSE (2026-12-22, Josaphat: "the cars are moving like headless chickens going in a loop ... when moving they
## move with purpose"). First version N6, 2026-12-20.
##
## Every car belongs to a named driver from the cast, who has a home and a day: work or school in the morning, shops, coffee,
## the park or the beach later, the stadium on match day, home at night. A trip is: walk from the door to the car, get in,
## pull out, take the shortest way over the road network (roadnet.gd paths + Mini Town's own streets), drive on the LEFT like
## in Zambia, slow down for bends, park at the kerb (or in a stadium bay), get out, walk to the door, stay a while, and on to
## the next place. A small name tag says who it is and where they are going. The cop car patrols, the taxi serves the market.
##
## They keep their distance, stop for you, residents and animals, and hoot if you stand in the road too long. Each car has a
## solid body on the crowd layer (it never runs you over: it stops first). Headlights and tail lights glow at night.
## Cheap: only cars within SIM_R of you are drawn and steered every frame; the others just move along their trip.
## Settings -> Graphics -> "Moving cars" (Settings.traffic: 0 = none .. 24).

const SIM_R := 260.0
const LANE := 1.5                    # metres left of the centre line (keep left)
const KERB := 4.0                    # parked: up on the footpath or the red shoulder, out of the lane
const MODELS := ["NormalCar1", "NormalCar2", "SUV", "Taxi", "SportsCar", "SportsCar2", "Cop", "NormalCar1", "Taxi", "SUV"]
const PAINTS := [Color("a8231c"), Color("e8e8e4"), Color("15161a"), Color("1f4f9a"), Color("aab0b8"), Color("2f6b45"), Color("e8b012"), Color("d4621a")]
const OWN := {"Cop": Color("e8e8e4"), "Taxi": Color("e8b012")}
const PARTS := {"glass": Color("16222e"), "tyre": Color("0d0e10"), "trim": Color("4a4e55"), "chrome": Color("d5d8dc"), "paint2": Color("2a2c31")}
const Plan := preload("res://scripts/world/worldplan.gd")
## Where people go: [name, what the tag says, the door (x, z), when: work / shop / fun / patrol / match]
const PLACES := [
	["Chiloz Tower", "to work at Chiloz Tower", 20.0, -73.4, "work"], ["the city", "to the office", -66.0, -120.0, "work"],
	["the city east side", "to work in the city", 106.0, -150.0, "work"], ["JOKACHI Tower", "to JOKACHI Tower", 20.0, -222.0, "work"],
	["Riverdale Mall", "shopping at Riverdale Mall", -51.0, 45.0, "shop"], ["the mall market", "to the mall", -51.0, 96.0, "shop"],
	["The Daily Cup", "for coffee at The Daily Cup", 187.0, 3.0, "shop"], ["JOKACHI Grand", "to work at the hotel", 184.0, -56.0, "work"],
	["the park", "to the park", -36.0, 176.0, "fun"], ["the lake", "to the lake", 104.0, 222.0, "fun"],
	["the clinic", "to the clinic", -145.0, 99.0, "work"], ["the bank", "to the bank", -154.0, 114.0, "shop"],
	["the market", "to the market", -145.0, 160.0, "shop"], ["Town Hall", "to Town Hall", -195.0, 71.0, "work"],
	["the school", "to school", -262.0, 28.0, "work"], ["the church", "to church", -145.0, 26.0, "fun"],
	["the mountain trail", "hiking up the mountain", 20.0, -234.0, "fun"], ["the Hollow", "to the Hollow... brave", -205.0, -254.0, "fun"],
	["Kopala Stadium", "to Kopala Stadium", -200.0, -52.5, "match"],
]

var main: Node
var net: Node                        # roadnet.gd
var roads: Array = []                # {name, P: [Vector2], H, first: index of its first point in the graph, lane, kerb}
var cars: Array = []
var places: Array = []               # {name, say, door: Vector2, kind, spots: [{road, i, dir, at, yaw, car}]}
var _models := {}                    # model -> {mesh: ArrayMesh}
var _light_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var stops := 0                       # tests: times a car stopped for someone
var hoots := 0
var turns := 0                       # times a car went from one road into another
var trips := 0                       # trips finished (parked at the place they were going to)
var _astar := AStar2D.new()
var _of := []                        # graph point -> [road index, sample index]
var _rng := RandomNumberGenerator.new()


func setup(m: Node) -> void:
	main = m
	net = m.roadnet
	name = "Traffic"
	_rng.randomize()
	if net == null or net.paths.is_empty():
		return
	_light_mat = _emissive(Color(1.0, 0.95, 0.75))
	_tail_mat = _emissive(Color(0.9, 0.08, 0.05))
	_beacon_mat = _emissive(Color(0.15, 0.35, 1.0))
	var f := FileAccess.open("res://data/cars.json", FileAccess.READ)
	if f == null:
		return
	var pack: Dictionary = JSON.parse_string(f.get_as_text())
	_graph()
	for mname in MODELS:
		if pack.has(mname) and not _models.has(mname):
			_models[mname] = pack[mname]
	Settings.changed.connect(_respawn)


## the places need the houses, villas and the stadium to stand, so main.gd calls this after they are built
func open_places() -> void:
	for p in PLACES:
		_place_at(p[0], p[1], Vector2(p[2], p[3]), p[4])
	for h in main.homes.homes:
		if String(h.id).begins_with("home-"):
			_place_at("home", "home", Vector2(h.step.x, h.step.z), "home")
	if main.villas:
		for v in main.villas.villas:
			_place_at("home", "home to " + String(v.name), Vector2(v.step.x, v.step.z), "villa")
	if main.stadium and main.stadium.forecourt:                 # the painted bays
		for p in places:
			if p.kind == "match":
				p.spots.clear()
				for b in main.stadium.forecourt.bays:
					var n := _nearest(Vector2(b.at.x, b.at.z))
					p.spots.append({"road": n[0], "i": n[1], "dir": 0, "at": b.at, "yaw": b.yaw, "car": null, "bay": true})
	places = places.filter(func(p): return not p.spots.is_empty())
	_respawn()


# ------------------------------------------------------------------ the map the drivers have in their heads
func _graph() -> void:
	for nm in net.paths:
		if nm == "trunk":
			continue
		roads.append({"name": nm, "P": net.paths[nm].P, "H": net.paths[nm].H, "lane": LANE, "kerb": KERB})
	var space := get_world_3d().direct_space_state
	var streets: Dictionary = Plan.data().get("streets", {})
	for nm in streets:                                          # Mini Town's baked streets
		var a := Vector2(float(streets[nm][0][0]), float(streets[nm][0][1]))
		var b := Vector2(float(streets[nm][1][0]), float(streets[nm][1][1]))
		var n := int(a.distance_to(b) / 2.5)
		var P: Array = []
		var H := PackedFloat32Array()
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			P.append(p)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 3.0, p.y), Vector3(p.x, -12.0, p.y), 1))
			H.append(float(hit.position.y) if not hit.is_empty() else (H[H.size() - 1] if H.size() > 0 else -0.8))
		roads.append({"name": nm, "P": P, "H": H, "lane": 1.5, "kerb": 4.1, "town": true})
	for k in roads.size():
		var r: Dictionary = roads[k]
		r.first = _of.size()
		for i in r.P.size():
			_astar.add_point(_of.size(), r.P[i])
			_of.append([k, i])
			if i > 0:
				_astar.connect_points(_of.size() - 1, _of.size() - 2)
	for a in roads:
		for b in roads:
			if a == b:
				continue
			for e in [0, a.P.size() - 1]:                        # an end that meets another road
				_link(a, e, b, 7.0)
			if a.has("town") and b.has("town"):                  # crossings in the grid
				var best := 9.0
				var bi := -1
				for i in a.P.size():
					for j in b.P.size():
						var d: float = (a.P[i] as Vector2).distance_to(b.P[j])
						if d < best:
							best = d
							bi = i
				if bi >= 0 and best < 2.0:
					_link(a, bi, b, 2.0)


func _link(a: Dictionary, i: int, b: Dictionary, reach: float) -> void:
	var best := reach
	var bj := -1
	for j in b.P.size():
		var d: float = (a.P[i] as Vector2).distance_to(b.P[j])
		if d < best:
			best = d
			bj = j
	if bj >= 0:
		_astar.connect_points(int(a.first) + i, int(b.first) + bj)


func _nearest(at: Vector2) -> Array:
	return _of[_astar.get_closest_point(at)]


func _tan(r: Dictionary, i: int) -> Vector2:
	var n: int = r.P.size()
	return ((r.P[mini(n - 1, i + 1)] as Vector2) - (r.P[maxi(0, i - 1)] as Vector2)).normalized()


## A place and its two kerb spots (one for each way you can arrive), at the free bit of kerb nearest to its door.
func _place_at(nm: String, say: String, door: Vector2, kind: String) -> void:
	var best := _nearest(door)
	var r: Dictionary = roads[best[0]]
	if (r.P[best[1]] as Vector2).distance_to(door) > 45.0:
		return
	var pl := {"name": nm, "say": say, "door": door, "kind": kind, "spots": []}
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.0, 10.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	for dir in [1, -1]:
		for k in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8, -8, 9, -9, 10, -10, 11, -11, 12, -12]:
			var i: int = int(best[1]) + k
			if i < 3 or i > r.P.size() - 4 or _busy_corner(r, i):
				continue
			var t := _tan(r, i) * float(dir)
			var p: Vector2 = r.P[i] + Vector2(t.y, -t.x) * float(r.kerb)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, r.H[i] + 1.5, p.y), Vector3(p.x, r.H[i] - 1.5, p.y), 1))
			if hit.is_empty() or absf(hit.position.y - r.H[i]) > 0.45:
				continue
			var yaw := atan2(-t.x, -t.y)
			q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, hit.position.y + 1.05, p.y))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			var taken := false
			for o in places:
				for s in o.spots:
					taken = taken or (s.at as Vector3).distance_to(hit.position) < 15.0
			for s in pl.spots:                                   # not right opposite each other: room to turn round
				taken = taken or (s.at as Vector3).distance_to(hit.position) < 15.0
			if taken or _before_a_gate(p, t):
				continue
			pl.spots.append({"road": best[0], "i": i, "dir": dir, "at": hit.position, "yaw": yaw, "car": null})
			break
	if not pl.spots.is_empty():
		places.append(pl)


## would a car standing here along t close somebody's garden gate? (2026-12-24: one did)
func _before_a_gate(p: Vector2, t: Vector2) -> bool:
	for y in main.yards.yards if main.yards else []:
		var d := Vector2(y.gate.x, y.gate.z) - p
		if absf(d.dot(t)) < 3.2 and absf(d.cross(t)) < 5.0:
			return true
	return false


func _busy_corner(r: Dictionary, i: int) -> bool:
	for j in net.junctions:
		if (r.P[i] as Vector2).distance_to(j.p) < 13.0:
			return true
	if r.has("town"):
		for o in roads:
			if o != r and o.has("town"):
				for q in o.P:
					if (q as Vector2).distance_to(r.P[i]) < 9.0:
						return true
	return false


func _emissive(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.0
	return m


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


# ------------------------------------------------------------------ cars and drivers
func _respawn() -> void:
	var want := int(Settings.get("traffic")) if Settings.get("traffic") != null else 14
	if want == cars.size() or places.is_empty():
		return
	for c in cars:
		(c.node as Node).queue_free()
		(c.man as Node).queue_free()
	cars.clear()
	for p in places:
		for s in p.spots:
			s.car = null
	var used := {}
	if main.residents:
		for p in main.residents.people + main.residents.staff:
			used[p.info.id] = true
	var cast: Array = ChilozCharacter.roster().values().filter(func(r): return not r.get("main", false) and not used.has(r.id))
	cast.shuffle()
	var homes: Array = places.filter(func(p): return p.kind == "home")
	var villas: Array = places.filter(func(p): return p.kind == "villa")
	homes.shuffle()
	for i in want:
		var model: String = MODELS[i % MODELS.size()]
		var node := _make_car(model, OWN.get(model, PAINTS[_rng.randi() % PAINTS.size()]))
		add_child(node)
		var who: Dictionary = cast[i % cast.size()] if not cast.is_empty() else ChilozCharacter.roster().values()[i]
		var rich: bool = model.begins_with("Sports") and not villas.is_empty()
		var home: Dictionary = villas[i % villas.size()] if rich or homes.is_empty() else homes[i % homes.size()]
		var man := Node3D.new()
		man.name = "driver_" + String(who.id)
		add_child(man)
		var ch := ChilozCharacter.new()
		man.add_child(ch)
		ch.setup(who.id, false)
		man.visible = false
		var tag := Label3D.new()
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 38
		tag.pixel_size = 0.0045
		tag.outline_size = 10
		tag.position.y = 2.2
		tag.visibility_range_end = 30.0
		node.add_child(tag)
		var c := {"id": i, "node": node, "model": model, "man": man, "char": ch, "who": who, "tag": tag, "home": home, "cop": model == "Cop",
			"state": "parked", "place": null, "spot": null, "path": {}, "s": 0.0, "v": 0.0, "vmax": _rng.randf_range(9.0, 13.5),
			"wait": 0.0, "wait_c": 0.0, "hoot": 0.0, "t": 0.0, "road": roads[0], "dest": null, "walk_t": 0.0}
		cars.append(c)
		_park_at_start(c, i)


func _park_at_start(c: Dictionary, i: int) -> void:
	var tries: Array = [c.home] + _wishes(c)
	tries.append_array(places)
	for p in tries:
		for s in p.spots:
			if s.car == null:
				s.car = c
				c.place = p
				c.spot = s
				c.node.global_transform = Transform3D(Basis(Vector3.UP, float(s.yaw)), s.at)
				c.state = "inside"
				# half of them set off within seconds, the others take their time
				c.t = _rng.randf_range(0.5, 6.0) if i % 2 == 0 else _rng.randf_range(10.0, 70.0)
				return


## where this driver would like to go now, best first
func _wishes(c: Dictionary) -> Array:
	var h: float = main.hour
	var kinds: Array = ["shop", "fun", "home"]
	if c.cop:
		kinds = ["work", "shop", "fun", "match"]
	elif c.model == "Taxi":
		kinds = ["shop", "work", "fun"]
	elif main.stadium and main.stadium.match_on:
		kinds = ["match", "shop"]
	elif h >= 20.0 or h < 5.5:
		kinds = ["home"]
	elif h < 9.5:
		kinds = ["work", "shop"]
	elif h < 16.0:
		kinds = ["shop", "work", "fun"]
	var out: Array = []
	for k in kinds:
		var some: Array = [c.home] if k == "home" else places.filter(func(p): return p.kind == k)
		some.shuffle()
		out.append_array(some)
	return out


## Plans the next trip: a place with a free spot, the shortest way there, and the line the car will drive.
func _set_off(c: Dictionary) -> bool:
	var from: Dictionary = c.spot
	var start: int = int(roads[from.road].first) + int(from.i)
	for p in _wishes(c):
		if p == c.place:
			continue
		var free: Array = p.spots.filter(func(s): return s.car == null)
		if free.is_empty():
			continue
		var goal: Dictionary = free[0]
		var ids := _astar.get_id_path(start, int(roads[goal.road].first) + int(goal.i))
		if ids.size() < 12:
			continue
		if not goal.get("bay", false):                          # park on the side you arrive on
			var a: Array = _of[ids[ids.size() - 2]]
			var way := 1 if a[0] == goal.road and int(a[1]) < int(goal.i) else -1
			for s in free:
				if int(s.dir) == way:
					goal = s
			if int(goal.dir) != way:
				continue
			ids = _astar.get_id_path(start, int(roads[goal.road].first) + int(goal.i))
			if ids.size() < 12:
				continue
		c.path = _line(from, goal, ids)
		from.car = null
		goal.car = c
		c.dest = p
		c.spot = goal
		c.s = 0.0
		c.v = 0.0
		c.state = "drive"
		return true
	return false


## The line the car drives: P points 1 m apart with heights, L = length, back = metres of it driven in reverse (out of a bay).
func _line(from: Dictionary, goal: Dictionary, ids: PackedInt64Array) -> Dictionary:
	var pts: Array = []                                         # Vector3
	var first: Vector2 = _astar.get_point_position(ids[0])
	var ahead: Vector2 = (_astar.get_point_position(ids[3]) - first).normalized()
	var left := Vector2(ahead.y, -ahead.x)
	var back := 0.0
	var skip := 3
	if from.get("bay", false):
		var b: Vector3 = from.at
		var e := first + left * LANE
		var out := Vector3(b.x, b.y, b.z + 4.0)
		var end := Vector3(b.x - ahead.x * 5.5, roads[from.road].H[from.i], e.y)
		pts = [b, b.lerp(out, 0.5), out, end]
		back = b.distance_to(out) + out.distance_to(end)
		skip = 1
	else:
		pts = [from.at]
		var nose := Vector2(-sin(float(from.yaw)), -cos(float(from.yaw)))
		if nose.dot(ahead) < 0.0:                               # the other way: swing round over the road, slowly
			var c0 := Vector2(from.at.x, from.at.z)
			var other: Vector2 = first + left * LANE
			var mid := (c0 + other) * 0.5 + nose * 4.2
			for q in [c0 + nose * 2.0, mid, other + nose * 2.0, other]:
				pts.append(Vector3(q.x, roads[from.road].H[from.i], q.y))
			skip = 2
	var n := ids.size()
	var last_road := -1
	for k in range(skip, n - (3 if goal.get("bay", false) else 4)):
		var o: Array = _of[ids[k]]
		var r: Dictionary = roads[o[0]]
		if last_road >= 0 and int(o[0]) != last_road:
			turns += 0
		last_road = o[0]
		var p := _astar.get_point_position(ids[k])
		var t := (_astar.get_point_position(ids[mini(n - 1, k + 1)]) - _astar.get_point_position(ids[maxi(0, k - 1)])).normalized()
		var q := p + Vector2(t.y, -t.x) * float(r.lane)
		pts.append(Vector3(q.x, r.H[o[1]], q.y))
	if goal.get("bay", false):
		var g: Vector3 = goal.at
		pts.append(Vector3(g.x, g.y, g.z + 3.6))
	else:
		var nose2 := Vector3(-sin(float(goal.yaw)), 0, -cos(float(goal.yaw)))
		pts.append((goal.at as Vector3) - nose2 * 3.0)
	pts.append(goal.at)
	pts = _go_round(pts)
	# to points 1 m apart, then rounded: corners become bends
	var out2 := PackedVector3Array()
	var carry := 0.0
	var back_n := 0
	var walked := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b2: Vector3 = pts[i + 1]
		var d := a.distance_to(b2)
		var x := carry
		while x < d:
			out2.append(a.lerp(b2, x / d))
			if walked + x < back:
				back_n = out2.size()
			x += 1.0
		carry = x - d
		walked += d
	out2.append(goal.at)
	var fixed := {0: true, out2.size() - 1: true}
	if back_n > 0:
		fixed[back_n] = true
	for pass_i in 3:
		var sm := out2.duplicate()
		for i in out2.size():
			if fixed.has(i):
				continue
			var acc := Vector3.ZERO
			var w := 0
			var reach := mini(3, mini(i, out2.size() - 1 - i))
			if back_n > 0:
				reach = mini(reach, absi(i - back_n))
			for j in range(-reach, reach + 1):
				acc += out2[i + j]
				w += 1
			sm[i] = acc / w
		out2 = sm
	var L := PackedFloat32Array([0.0])
	for i in range(1, out2.size()):
		L.append(L[i - 1] + out2[i].distance_to(out2[i - 1]))
	# how fast the bend allows
	var V := PackedFloat32Array()
	V.resize(out2.size())
	for i in out2.size():
		var a3 := out2[maxi(0, i - 3)]
		var b3 := out2[i]
		var c3 := out2[mini(out2.size() - 1, i + 3)]
		var bend := absf(Vector2(b3.x - a3.x, b3.z - a3.z).angle_to(Vector2(c3.x - b3.x, c3.z - b3.z)))
		V[i] = clampf(1.4 / maxf(bend, 0.02) * 1.6, 2.2, 14.0)
		if i < back_n + 1:
			V[i] = 1.8
	for i in range(out2.size() - 2, -1, -1):                     # brake in time
		V[i] = minf(V[i], sqrt(V[i + 1] * V[i + 1] + 2.0 * 2.2 * (L[i + 1] - L[i])))
	V[out2.size() - 1] = 0.6
	return {"P": out2, "L": L, "V": V, "len": L[L.size() - 1], "back": L[back_n] if back_n > 0 else 0.0, "ids": ids}


## Roundabouts (roadnet.gd `rounds`): a line that crosses one goes round its island, clockwise, as you do when you keep left.
func _go_round(pts: Array) -> Array:
	const RING := 6.7
	for r in net.rounds:
		if r.get("end", false):
			continue
		var a := -1
		var b := -1
		for i in pts.size():
			if Vector2(pts[i].x, pts[i].z).distance_to(r.p) < 9.5:
				if a < 0:
					a = i
				b = i
		if a < 1 or b > pts.size() - 2:
			continue
		var a0: float = (Vector2(pts[a - 1].x, pts[a - 1].z) - r.p).angle()
		var a1: float = (Vector2(pts[b + 1].x, pts[b + 1].z) - r.p).angle()
		# x east, z south: a rising angle is clockwise seen from above
		var sweep := fposmod(a1 - a0, TAU)
		if sweep < 0.35:
			sweep += TAU
		var arc: Array = []
		var n := maxi(2, int(sweep / 0.22))
		for k in range(1, n):
			var q: Vector2 = r.p + Vector2(RING, 0).rotated(a0 + sweep * k / n)
			arc.append(Vector3(q.x, r.y, q.y))
		pts = pts.slice(0, a) + arc + pts.slice(b + 1)
	return pts


func _at_path(path: Dictionary, s: float) -> int:
	return clampi((path.L as PackedFloat32Array).bsearch(s) - 1, 0, path.L.size() - 2)


func _place(c: Dictionary, delta: float) -> void:
	var path: Dictionary = c.path
	var i := _at_path(path, c.s)
	var a: Vector3 = path.P[i]
	var b: Vector3 = path.P[i + 1]
	var k := clampf((float(c.s) - path.L[i]) / maxf(0.001, path.L[i + 1] - path.L[i]), 0.0, 1.0)
	var t := (path.P[mini(path.P.size() - 1, i + 2)] as Vector3) - (path.P[maxi(0, i - 1)] as Vector3)
	if float(c.s) < float(path.back):
		t = -t
	var n: Node3D = c.node
	n.global_position = a.lerp(b, k)
	if t.length() < 0.01:
		return
	var flat := Vector2(t.x, t.z).length()
	var want := Vector3(atan2(t.y, flat), atan2(-t.x, -t.z), 0.0)      # nose up on the hills
	if delta > 0.0:
		var f := 1.0 - exp(-7.0 * delta)
		n.rotation = Vector3(lerp_angle(n.rotation.x, want.x, f), lerp_angle(n.rotation.y, want.y, f), 0.0)
	else:
		n.rotation = want


const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
var _step_dt := 0.0166
func _physics_process(delta: float) -> void:
	delta = _beat.due(delta)                 # once per picture is enough (scripts/beat.gd)
	if delta <= 0.0:
		return
	if cars.is_empty() or main.player == null:
		return
	_step_dt = delta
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
		if c.man.visible and c.state != "drive":
			blockers.append((c.man as Node3D).global_position)
	for c in cars:
		var n: Node3D = c.node
		var near := n.global_position.distance_to(pp) < SIM_R
		n.visible = near
		match c.state:
			"drive":
				_drive_tick(c, delta, near, blockers, pp)
			"to_door", "to_car":
				_foot_tick(c, delta, near)
			"ready":
				c.t = float(c.t) - delta
				c.walk_t = float(c.walk_t) + delta
				if float(c.t) <= 0.0:
					c.t = 0.6
					if _road_clear(c) and _set_off(c):
						_tag(c)
			_:                                                   # inside a building, or waiting for a free spot somewhere
				c.t = float(c.t) - delta
				if float(c.t) <= 0.0:
					c.t = 6.0
					if c.place != null and near:
						_step_out(c)
					elif _road_clear(c) and _set_off(c):
						_tag(c)


func _drive_tick(c: Dictionary, delta: float, near: bool, blockers: Array, pp: Vector3) -> void:
	var path: Dictionary = c.path
	var i := _at_path(path, c.s)
	var want := minf(float(c.vmax), path.V[i])
	if near:
		want = minf(want, _clear_ahead(c, blockers, pp))
	c.v = move_toward(float(c.v), want, (9.0 if want < float(c.v) else 2.6) * delta)
	c.s = float(c.s) + float(c.v) * delta
	var rid: int = _of[path.ids[clampi(int(float(i) / path.P.size() * path.ids.size()), 0, path.ids.size() - 1)]][0]
	if roads[rid] != c.road:
		c.road = roads[rid]
		turns += 1
	if float(c.s) >= float(path.len) - 0.15:
		c.s = path.len
		c.v = 0.0
		_place(c, 0.0)
		c.node.global_transform = Transform3D(Basis(Vector3.UP, float(c.spot.yaw)), c.spot.at)
		c.place = c.dest
		c.dest = null
		trips += 1
		(c.tag as Label3D).visible = false
		if near:
			c.state = "to_door"
			c.walk_t = 0.0
			c.man.global_position = _car_door(c)
			c.man.visible = true
		else:
			_go_inside(c)
		return
	if near:
		_place(c, delta)
	elif Engine.get_process_frames() % 20 == 0:
		_place(c, 0.0)


func _tag(c: Dictionary) -> void:
	var t := c.tag as Label3D
	t.text = String(c.who.name) + "\n" + ("on patrol" if c.cop else ("taxi " + String(c.dest.say) if c.model == "Taxi" else String(c.dest.say)))
	t.visible = true


## right-hand drive: the driver's door is on the right
func _car_door(c: Dictionary) -> Vector3:
	var n: Node3D = c.node
	return n.global_position + n.global_basis.x * 1.45


func _go_inside(c: Dictionary) -> void:
	c.man.visible = false
	c.state = "inside"
	var h: float = main.hour
	c.t = _rng.randf_range(18.0, 55.0) if not (c.place.kind in ["home", "villa"]) else (_rng.randf_range(25.0, 80.0) if h > 5.5 and h < 20.0 else 240.0)


## nobody driving past, pulling out or parking right here?
func _road_clear(c: Dictionary) -> bool:
	for o in cars:
		if o == c or o.state != "drive":
			continue
		var d: float = (o.node as Node3D).global_position.distance_to((c.node as Node3D).global_position)
		if d < (16.0 if float(o.v) > 0.5 else 6.5):              # a car standing still further off is letting you out
			return false
	return true


func _step_out(c: Dictionary) -> void:
	var d: Vector2 = c.place.door
	c.man.global_position = _ground3(d, c.node.global_position.y)
	c.man.visible = true
	c.state = "to_car"
	c.walk_t = 0.0


func _ground3(p: Vector2, y: float) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 2.6, p.y), Vector3(p.x, y - 6.0, p.y), 1))
	return Vector3(p.x, hit.position.y if not hit.is_empty() else y, p.y)


## the driver on foot between the car and the door
func _foot_tick(c: Dictionary, delta: float, near: bool) -> void:
	var man: Node3D = c.man
	var to_car: bool = c.state == "to_car"
	var goal := _car_door(c) if to_car else Vector3(c.place.door.x, man.global_position.y, c.place.door.y)
	var d := goal - man.global_position
	d.y = 0.0
	c.walk_t = float(c.walk_t) + delta
	if d.length() < 0.5 or float(c.walk_t) > 40.0 or not near:
		if not to_car:
			_go_inside(c)
		else:                                                    # in the car; now wait for a gap (never standing in the road)
			man.visible = false
			c.state = "ready"
			c.t = 0.4
			c.walk_t = 0.0
		return
	if float(c.walk_t) <= delta * 1.5:                           # setting out: walk round your own car, not through it
		c.way = []
		var a: Vector3 = c.node.to_local(man.global_position)
		var b: Vector3 = c.node.to_local(goal)
		if a.x * b.x < 0.0:
			var end := 3.3 if a.z + b.z > 0.0 else -3.3
			for x in [a.x, b.x]:
				c.way.append(c.node.to_global(Vector3(1.75 * signf(x), 0, end)))
	if not (c.get("way", []) as Array).is_empty():
		var w: Vector3 = c.way[0] - man.global_position
		w.y = 0.0
		if w.length() < 0.4:
			c.way.pop_front()
		else:
			d = w
	var dir := d.normalized()
	man.global_position += dir * 1.45 * delta
	man.rotation.y = lerp_angle(man.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * delta))
	if (Engine.get_process_frames() + int(c.id)) % maxi(1, int(0.066 / delta)) == 0:
		c.gy = _ground3(Vector2(man.global_position.x, man.global_position.z), man.global_position.y).y
	man.global_position.y = lerpf(man.global_position.y, float(c.get("gy", man.global_position.y)), 1.0 - exp(-12.0 * delta))
	(c.char as ChilozCharacter).animate(delta, 1.45)


## how fast this car may go given what is in front of it: people and other cars
func _clear_ahead(c: Dictionary, blockers: Array, pp: Vector3) -> float:
	var n: Node3D = c.node
	var fwd := -n.global_transform.basis.z
	if float(c.s) < float(c.path.back):
		fwd = -fwd
	var at := n.global_position
	var lim: float = c.vmax
	var dt := _step_dt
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
				c.wait = float(c.wait) + dt
				if q != pp and float(c.wait) > 4.0 and main.crowd:      # somebody chatting in the road: they step aside
					var off: Vector3 = n.global_transform.basis.x * signf(d.dot(n.global_transform.basis.x) + 0.01)
					for it in main.crowd.items:
						if is_instance_valid(it.node) and (it.node as Node3D).global_position.distance_squared_to(q) < 0.04:
							(it.node as Node3D).global_position += off * 1.3 * dt
							break
					for o in cars:
						if o != c and o.man.visible and (o.man as Node3D).global_position.distance_squared_to(q) < 0.04:
							(o.man as Node3D).global_position += off * 1.3 * dt
				if q == pp and float(c.wait) > 2.5 and float(c.hoot) <= 0.0 and main.hud and at.distance_to(pp) < 14.0:
					c.hoot = 6.0
					hoots += 1
					if main.sound and main.sound.has_method("ui"):
						main.sound.ui("switch")
					main.hud.toast("BEEP BEEP! %s wants to get past." % String(c.who.name), 2.0)
	c.hoot = maxf(0.0, float(c.hoot) - dt)
	if lim >= 0.3:
		c.wait = 0.0
	var held := false
	c.push = maxf(0.0, float(c.get("push", 0.0)) - dt)
	if float(c.wait_c) > 12.0:                                  # waited long enough: squeeze through for a few seconds
		c.push = 5.0
		c.wait_c = 0.0
	for o in cars:
		if o == c or not (o.node as Node3D).visible:
			continue
		var d2: Vector3 = (o.node as Node3D).global_position - at
		var ahead2 := d2.dot(fwd)
		if ahead2 > 0.0 and ahead2 < 14.0 and absf(d2.dot(n.global_transform.basis.x)) < 1.75:
			var room := maxf(0.0, (ahead2 - 6.0) * 1.2 + (float(o.v) * 0.6 if o.state == "drive" else 0.0))
			# two cars waiting for each other at a corner: after 3 s the one with the lower number goes first
			if room < 0.3 and float(c.push) > 0.0 and (int(c.id) < int(o.id) or float(o.get("push", 0.0)) <= 0.0):
				continue
			var apart: float = (o.node as Node3D).global_position.distance_to(at)
			if apart < 4.4:                                      # bumper to bumper: only the squeeze above gets you out
				room = 0.0
			elif room < 0.3 and float(c.wait_c) > 3.0 and (int(c.id) < int(o.id) or o.state != "drive" or float(c.wait_c) > 9.0):
				continue
			lim = minf(lim, room)
			held = held or room < 0.3
	c.wait_c = float(c.wait_c) + dt if held else maxf(0.0, float(c.wait_c) - dt * 0.7)
	return lim
