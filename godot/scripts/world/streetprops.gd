extends Node3D
## Street furniture (2026-12-22, from Josaphat's road pictures): benches with bins, bus shelters, stop and give-way signs,
## street names, speed limits, bollards at the corners, drains in the gutter, manholes, speed humps in the housing streets,
## stone frames round the street trees, guard rails and marker posts in the bends of country roads, and the planted islands.
## All parts come from world/roadkit/road_kit.glb; every kind is one MultiMesh per 160 m cell. Built last (roadnet.props()),
## and every piece first looks whether its spot is free, so nothing stands in a wall, a gate or a parked car's way.
## Settings -> "Street furniture" hides them on weak PCs (the islands stay).

const FILE := "res://world/roadkit/road_kit.glb"
const Plan := preload("res://scripts/world/worldplan.gd")
const CELL := 160.0
const RANGE := {"storm_drain": 45.0, "manhole": 60.0, "bollard": 90.0, "bench": 110.0, "bin": 90.0, "tree_pit": 80.0, "marker_post": 130.0, "guard_rail_4m": 190.0}
const FLAT := ["storm_drain", "manhole", "speed_hump_1m", "tree_pit", "marker_post"]        # nothing to bump into
const NAMES := {"stadium": "STADIUM AVENUE", "westend": "WEST END", "westmid": "WEST END", "riverside": "RIVERSIDE CRESCENT", "heights": "HEIGHTS DRIVE",
	"cityS": "SOUTH PARADE", "cityE": "EAST PARADE", "cityN": "NORTH PARADE", "cityW": "WEST PARADE", "mall": "MALL ROAD", "hotel": "SAMFYA BEACH ROAD",
	"east": "LAKE ROAD", "market": "MARKET ROAD", "park": "PARK LANE", "villa": "VILLA ROAD", "hollow": "HOLLOW ROAD", "north": "MOUNTAIN ROAD",
	"str1": "INDEPENDENCE STREET", "str2": "KWACHA STREET", "str3": "MARKET STREET", "ave1": "FREEDOM AVENUE", "ave2": "JACARANDA AVENUE"}
const SHELTERS := [Vector2(-20, -60), Vector2(112, -140), Vector2(-57, 40), Vector2(-240, 65), Vector2(-120, 130), Vector2(150, -45), Vector2(-150, -31), Vector2(-320, 155)]

static var _lib := {}             # part -> {mesh, faces}
var main: Node
var net: Node3D
var count := {}
var _put := {}                    # part -> cell -> [Transform3D]
var _used: Array = []             # [Vector2, radius]
var _faces := PackedVector3Array()
var _space: PhysicsDirectSpaceState3D
var _extras := Node3D.new()


static func lib() -> Dictionary:
	if _lib.is_empty():
		var root: Node = (load(FILE) as PackedScene).instantiate()
		for c in root.get_children():
			var mi := c as MeshInstance3D
			if mi == null:
				continue
			var f := PackedVector3Array()
			for b in mi.find_children("*", "CollisionShape3D", true, false):
				f.append_array(((b as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
			_lib[String(mi.name)] = {"mesh": mi.mesh, "faces": f}
		root.free()
	return _lib


func setup(m: Node, n: Node3D) -> void:
	main = m
	net = n
	_space = get_world_3d().direct_space_state
	_extras.name = "Extras"
	add_child(_extras)
	for b in (main.lamps.bases if main.lamps else []):
		_used.append([Vector2(b.x, b.z), 0.5])
	for t in Plan.data().get("street_trees", []):
		_used.append([Vector2(float(t[0]), float(t[1])), 0.9])
		var k: Dictionary = net.kerb_at(Vector2(float(t[0]), float(t[1])), 1.3, 6.0)
		if not k.is_empty():
			_add("tree_pit", Vector3(float(t[0]), k.at.y - 0.015, float(t[1])), k.out)
	for h in main.homes.homes:
		_used.append([Vector2(h.step.x, h.step.z), 2.5])
	_islands()
	_junctions()
	_shelters()
	_along()
	_bends()
	_commit()
	Settings.changed.connect(_show)
	_show()


func _show() -> void:
	for c in get_children():
		if c is MultiMeshInstance3D and not String(c.name).begins_with("roundabout"):
			c.visible = Settings.street_props
	_extras.visible = Settings.street_props


## face: the way from the road to the thing (its back); every part looks at the road with its -Z
func _add(part: String, at: Vector3, out: Vector2, turn := 0.0) -> void:
	var x := Transform3D(Basis(Vector3.UP, atan2(out.x, out.y) + turn), at)
	var c := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	if not _put.has(part):
		_put[part] = {}
	if not _put[part].has(c):
		_put[part][c] = []
	_put[part][c].append(x)
	count[part] = int(count.get(part, 0)) + 1
	if not part in FLAT:
		_faces.append_array(x * (lib()[part].faces as PackedVector3Array))


func _free(p: Vector3, r: float, tall := 2.0) -> bool:
	var q := Vector2(p.x, p.z)
	for u in _used:
		if q.distance_to(u[0]) < r + float(u[1]):
			return false
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = tall
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = s
	ask.transform.origin = p + Vector3(0, tall * 0.5 + 0.3, 0)
	ask.collision_mask = 1 | (1 << 10)                             # walls, posts, trees, garden fences
	return _space.intersect_shape(ask, 1).is_empty()


func _claim(part: String, at: Vector3, out: Vector2, r: float, tall := 2.0, turn := 0.0) -> bool:
	if not _free(at, r, tall):
		return false
	_used.append([Vector2(at.x, at.z), r])
	_add(part, at, out, turn)
	return true


func _text(s: String, at: Vector3, out: Vector2, size: int, col: Color) -> void:
	var l := Label3D.new()
	l.text = s
	l.font_size = size
	l.pixel_size = 0.0025
	l.outline_size = 0
	l.modulate = col
	l.double_sided = false
	l.position = at
	l.rotation.y = atan2(-out.x, -out.y)
	l.visibility_range_end = 60.0
	_extras.add_child(l)


# ------------------------------------------------------------------------------------------------
func _islands() -> void:
	var trees: Node = (load("res://world/trees_v1.glb") as PackedScene).instantiate()
	for r in net.rounds:
		var at := Vector3(r.p.x, r.y, r.p.y)
		_add("roundabout_island", at, Vector2(0, 1))
		_used.append([r.p, 4.5])
		_green(trees, "CommonTree_3", at + Vector3(0, 0.85, 0), 7.5 if not r.get("end", false) else 6.0, true)
		for i in 9:
			var a := TAU * i / 9.0
			_green(trees, "Bush_Common", at + Vector3(cos(a), 0, sin(a)) * 1.75 + Vector3(0, 0.6, 0), 0.75 + 0.2 * (i % 3), false, i % 3 == 0)
		var s := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.35
		cy.height = 5.0
		cs.shape = cy
		cs.position = at + Vector3(0, 3.0, 0)
		s.add_child(cs)
		add_child(s)
	trees.free()


func _green(root: Node, nm: String, at: Vector3, tall: float, purple: bool, _bloom := false) -> void:
	var src := root.find_child(nm, true, false) as MeshInstance3D
	if src == null:
		return
	var mi := MeshInstance3D.new()
	var T: Node = get_tree().root.find_child("Trees", true, false)
	mi.mesh = src.mesh if T == null or not T.has_method("_fix_leaves") else T._street_tree(T._fix_leaves(src.mesh, true)) if purple else T._fix_leaves(src.mesh, false)
	var bb := src.mesh.get_aabb()
	mi.scale = Vector3.ONE * tall / bb.size.y
	mi.position = at - Vector3(0, bb.position.y * mi.scale.y, 0)
	mi.rotation.y = at.x * 3.1 + at.z
	mi.visibility_range_end = 320.0
	add_child(mi)


## stop signs, give way signs, street names and bollards
func _junctions() -> void:
	var named := {}
	for j in net.junctions:
		for a in j.arms:
			var out: Vector2 = a.out                                 # away from the junction
			var left := Vector2(-out.y, out.x)                       # driving IN you keep left: that is this side
			if not a.town:
				continue
			var y: float = float(a.y) + 0.14
			var p: Vector2 = a.p + out * 4.4 + left * (net.halfW + 0.65)
			var part := "sign_yield" if j.get("round", false) else "sign_stop"
			if j.arms.size() > 1 and not j.get("circle", false) and (part == "sign_yield" or j.arms.size() == 3 or fmod(absf(j.p.x * 0.37 + j.p.y + out.x * 9.0), 2.0) < 1.0):
				_claim(part, Vector3(p.x, y, p.y), -out, 0.3, 2.4)
			var nm: String = NAMES.get(a.road, "")
			if nm != "" and int(named.get(a.road, 0)) < 3 and j.arms.size() > 1:
				var q: Vector2 = a.p + out * 1.6 - left * (net.halfW + 1.35)
				var at := Vector3(q.x, y, q.y)
				var o := -left
				if _claim("sign_name", at, o, 0.9, 2.2):
					named[a.road] = int(named.get(a.road, 0)) + 1
					for f in [[-0.045, o], [0.105, -o]]:                 # readable from both sides
						_text(nm, at + Vector3(o.x * f[0], 2.2, o.y * f[0]), f[1], 62 if nm.length() < 15 else 46, Color(0.97, 0.96, 0.9))
			if nm != "" and j.arms.size() > 1 and not j.get("street", false):
				var s: Vector2 = a.p + out * 11.0 - left * (net.halfW + 0.65)
				var at2 := Vector3(s.x, y, s.y)
				if _claim("sign_round", at2, out, 0.3, 2.4):
					_text("40", at2 + Vector3(-out.x * 0.045, 2.35, -out.y * 0.045), out, 130, Color(0.08, 0.08, 0.1))
	for e in net.edges:
		if e.corner and e.town and e.P.size() > 6:
			var n: int = e.P.size()
			var bend: float = absf((e.N[0] as Vector2).angle_to(e.N[n - 1]))
			if bend < 0.6 or bend > 2.6:
				continue
			for k in [n / 2 - 2, n / 2, n / 2 + 2]:
				var p2: Vector3 = e.P[k] + Vector3(e.N[k].x, 0, e.N[k].y) * 0.62 + Vector3(0, 0.13, 0)
				_claim("bollard", p2, e.N[k], 0.2, 0.9)


func _shelters() -> void:
	for s in SHELTERS:
		for tries in [0.0, 7.0, -7.0, 14.0, -14.0, 21.0]:
			var p: Vector2 = s + (Vector2(tries, 0) if absf(s.y) < 100 and s.y != 130.0 else Vector2(0, tries))
			var k: Dictionary = net.kerb_at(p, 2.05, 20.0)
			if k.is_empty() or not k.town:
				continue
			var at: Vector3 = k.at
			var a := Vector2(-k.out.y, k.out.x)
			var good := true
			for x in [-1.6, 0.0, 1.6]:
				good = good and _free(at + Vector3(a.x * x, 0, a.y * x), 0.95, 2.6)
			for x in [-2.2, 2.2]:
				var g: float = net.ground(at.x + a.x * x + k.out.x, at.z + a.y * x + k.out.y, at.y)
				good = good and absf(g - at.y) < 0.6
			if good:
				_add("bus_shelter", at - Vector3(0, 0.0, 0), k.out)
				var f := BoxMesh.new()                                 # its floor
				f.size = Vector3(4.4, 0.5, 2.0)
				var mi := MeshInstance3D.new()
				mi.mesh = f
				mi.material_override = lib()["bus_shelter"].mesh.surface_get_material(0)
				mi.transform = Transform3D(Basis(Vector3.UP, atan2(k.out.x, k.out.y)), at - Vector3(0, 0.245, 0) + Vector3(k.out.x, 0, k.out.y) * 0.25)
				_extras.add_child(mi)
				for x in [-1.8, 0.0, 1.8]:
					_used.append([Vector2(at.x + a.x * x, at.z + a.y * x), 1.6])
				break


## drains, manholes, humps, benches and bins along the town roads
func _along() -> void:
	var side := 0
	for e in net.edges:
		if e.corner or not e.town:
			continue
		side += 1
		var P: Array = e.P
		var housing: bool = e.road in ["westend", "westmid", "riverside", "heights"]
		var s := 7.0 + (side % 3) * 4.0
		var next := {"storm_drain": s, "bench": s + 10.0, "manhole": s + 5.0, "hump": 24.0}
		var L := 0.0
		for i in P.size() - 1:
			var o: Vector2 = e.N[i]
			var a: Vector3 = P[i]
			var out := Vector3(o.x, 0, o.y)
			L += a.distance_to(P[i + 1])
			if float(e.dip[i]) > 0.0:
				continue
			if L > next.storm_drain:
				next.storm_drain = L + 23.0
				_add("storm_drain", a + out * 0.13 - Vector3(0, 0.02, 0), o, 0.0)
			if L > next.manhole and side % 2 == 0:
				next.manhole = L + 41.0
				_add("manhole", a - out * (net.halfW - 1.4) + Vector3(0, 0.004, 0), o, 0.4)
			if L > next.bench and not housing:
				var at := a + out * (float(e.w) - 0.5) + Vector3(0, 0.14, 0)
				if _claim("bench", at, o, 0.75, 1.6):
					next.bench = L + 34.0
					var t: Vector3 = (P[i + 1] - a).normalized() * 1.45
					_claim("bin", at + t, o, 0.28, 1.2)
			if housing and L > next.hump and side % 2 == 0 and P.size() > 14:
				next.hump = L + 55.0
				var c: Vector3 = a - out * net.halfW
				for k in 6:
					_add("speed_hump_1m", c + out * (k - 3), Vector2(-o.y, o.x))


## country bends: a guard rail outside a tight one, white posts along a gentle one
func _bends() -> void:
	for e in net.edges:
		if e.corner or e.town:
			continue
		var P: Array = e.P
		var last_post := -99.0
		var L := 0.0
		var i := 2
		while i < P.size() - 4:
			var step: float = P[i].distance_to(P[i + 1])
			var turn: float = (e.N[i - 2] as Vector2).angle_to(e.N[i + 2])
			var t := Vector2(P[i + 1].x - P[i].x, P[i + 1].z - P[i].z).normalized()
			var outside: bool = (e.N[i + 2] - e.N[i - 2]).dot(t) > 0.0
			var rad := 4.0 * step / maxf(absf(turn), 1e-4)
			if outside and rad < 34.0:
				var a: Vector3 = P[i] + Vector3(e.N[i].x, 0, e.N[i].y) * 0.95
				var b: Vector3 = P[i + 2] + Vector3(e.N[i + 2].x, 0, e.N[i + 2].y) * 0.95
				var d := b - a
				var mid := (a + b) * 0.5
				if _free(mid, 0.7, 1.0) and net.water_at(mid.x, mid.z) != net.water_at(mid.x, mid.z):
					var bas := Basis.looking_at(d.normalized(), Vector3.UP) * Basis(Vector3.UP, PI / 2)       # local +X along d
					if (bas * Vector3(0, 0, -1)).dot(Vector3(e.N[i].x, 0, e.N[i].y)) > 0.0:
						bas = bas * Basis(Vector3.UP, PI)
						a = b
					bas = bas * Basis.from_scale(Vector3(d.length() / 4.0 * 1.01, 1, 1))
					var x := Transform3D(bas, a - Vector3(0, 0.06, 0))
					_place("guard_rail_4m", x)
				L += step * 2.0
				i += 2
				continue
			if outside and rad < 150.0 and L - last_post > 9.0:
				var at := P[i] as Vector3 + Vector3(e.N[i].x, 0, e.N[i].y) * 1.0
				if _claim("marker_post", at - Vector3(0, 0.06, 0), Vector2(t.x, t.y), 0.15, 0.9):
					last_post = L
			L += step
			i += 1


func _place(part: String, x: Transform3D) -> void:
	var c := Vector2i(floori(x.origin.x / CELL), floori(x.origin.z / CELL))
	if not _put.has(part):
		_put[part] = {}
	if not _put[part].has(c):
		_put[part][c] = []
	_put[part][c].append(x)
	count[part] = int(count.get(part, 0)) + 1
	_faces.append_array(x * (lib()[part].faces as PackedVector3Array))


func _commit() -> void:
	for part in _put:
		for c in _put[part]:
			var L: Array = _put[part][c]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = lib()[part].mesh
			mm.instance_count = L.size()
			var mid := Vector3.ZERO
			for x in L:
				mid += x.origin / L.size()
			for i in L.size():
				mm.set_instance_transform(i, Transform3D(L[i].basis, L[i].origin - mid))
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d_%d" % [part, c.x, c.y]
			mi.multimesh = mm
			mi.position = mid
			var reach: float = RANGE.get(part, 160.0) + (CELL * 0.5 if L.size() > 1 else 0.0)
			if part != "roundabout_island":
				mi.visibility_range_end = reach
			if part in FLAT or part == "bollard":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	_put.clear()
	if _faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	print("[streetprops] ", count)
