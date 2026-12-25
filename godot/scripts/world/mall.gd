extends Node3D
## RIVERDALE MALL, OPEN FOR BUSINESS (2026-12-26, Josaphat: "i need the mall to be fully functional like a real mall"; cloud Claude).
##
## Until now the app had an EMPTY hall: the web game hides its shop floors while you are away, so the exporter never saw them and the
## 29 shops were invisible prompts on a bare floor. tools/godot/exportmall.mjs now writes them (world/mall/level0..2.glb + plan.json).
##  BUILDING  the three floors come and go with you; doors slide open for everybody; escalators carry you (E: nothing to press).
##  SHOPPING  E at a shelf puts the thing in front of you in your basket; pay at the till. Walk out without paying and see what happens.
##  PLACES    food court (sit down and eat from your bag), cinema (mall_cinema.gd), Fun Zone (mall_arcade.gd), restrooms, kiosks,
##            directory boards that draw the way on the floor, announcements, music.
##  PEOPLE    mall_people.gd: a cashier at every till, a guard, a cleaner, shoppers who shop, queue, eat and ride the escalators.
## Local mall frame like the web: lx = along the front, lz = towards the car park; world x = 20 - lz, z = 45 + lx. Stock: data/mall.json.

const LOAD_AT := 105.0
const FREE_AT := 170.0
const CELL := 0.5
const GRID := Rect2i(-101, -71, 203, 164)            # half metres: x -50.5..51, z -35.5..46.5
const LEVELS := ["ground floor", "level 1", "level 2"]
const FACE := {"+x": Vector2(1, 0), "-x": Vector2(-1, 0), "+z": Vector2(0, 1), "-z": Vector2(0, -1)}
const SAVE := "mall"

var main: Node
var player: CharacterBody3D
var plan := {}
var data := {}
var shops: Array = []              # every place that sells: {key, name, lv, rect (Rect2 or null), stock, staff, job, lines, posts: [[pos, yaw]], buy: Vector3 (where you stand), shop: {name, stock}}
var floors: Array = [null, null, null]
var people: Node3D
var cinema: Node3D
var arcade: Node
var basket := {}                   # {item id: n} not paid yet
var basket_shop := {}
var seats: Array = []              # {lv, pos, yaw, kind: food | bench | film, by: null or a node}
var sitting := {}
var goal := {}                     # the shop the directory is taking you to
var riding := 0.0                 # tests
var alarms := 0                    # tests
var inside := false
var lv_now := -1
var _doors_glass: MultiMesh
var _doors_frame: MultiMesh
var _steps: MultiMesh
var _dots: MultiMesh
var _open: PackedFloat32Array = []
var _belt := 0.0
var _astar: Array = []
var _shop_now := {}
var _alarm_t := -1.0
var _pa_t := 45.0
var _pa_i := 0
var _dot_t := 0.0
var _route: Array = []
var _t := 0.0
var _loading := false
var _music: AudioStreamPlayer
var _lit := false
var _shell: Node


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p
	name = "Mall"
	plan = JSON.parse_string(FileAccess.get_file_as_string("res://world/mall/plan.json"))
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/mall.json"))
	# the four street doors of the corner shops stay shut like before: behind them stand the shops' own back walls and fridges
	plan.doors = plan.doors.filter(func(d): return not (d.axis == "x" and is_equal_approx(float(d.c), 35.0)))
	_pa_i = randi() % (data.pa as Array).size()
	_make_shops()
	_make_seats()
	_solid()
	_make_grid()
	_make_doors()
	_make_escalators()
	_make_dots()
	cinema = preload("res://scripts/world/mall_cinema.gd").new()
	add_child(cinema)
	cinema.setup(self)
	arcade = preload("res://scripts/world/mall_arcade.gd").new()
	add_child(arcade)
	arcade.setup(self)
	_music = AudioStreamPlayer.new()
	_music.bus = "Ambience"
	_music.volume_db = -60.0
	add_child(_music)


# ------------------------------------------------------------------ the mall frame
func W(lx: float, lz: float, lv: int, up := 0.0) -> Vector3:
	return Vector3(float(plan.x) - lz, float(plan.y) + float(plan.floors[lv]) + up, float(plan.z) + lx)


func L(p: Vector3) -> Vector2:
	return Vector2(p.z - float(plan.z), float(plan.x) - p.x)


## the yaw of somebody who looks along this mall direction
func yaw_of(d: Vector2) -> float:
	return atan2(d.y, -d.x)


## -1 = not in the building
func level_of(p: Vector3) -> int:
	var q := L(p)
	if absf(q.x) > 50.0 or q.y < -35.0 or q.y > (38.2 if absf(q.x) < 8.0 else 35.0):
		return -1
	var y := p.y - float(plan.y)
	if y < -1.5 or y > 15.0:
		return -1
	return 0 if y < 4.2 else (1 if y < 9.2 else 2)


func place_name(p: Vector3) -> String:
	var lv := level_of(p)
	if lv < 0:
		return ""
	var s := shop_at(p)
	return "Riverdale Mall, " + (String(s.name) if not s.is_empty() else LEVELS[lv])


func shop_at(p: Vector3) -> Dictionary:
	var lv := level_of(p)
	if lv < 0:
		return {}
	var q := L(p)
	for s in shops:
		if s.lv == lv and s.has("rect") and (s.rect as Rect2).has_point(q):
			return s
	return {}


# ------------------------------------------------------------------ who sells what, and where they stand
static func _nice(n: String) -> String:
	if n == "McDONALD'S":
		return "McDonald's"
	return n.to_lower().capitalize().replace("'S", "'s")


## a store's own frame (mallstores.js): u along the shop front, v into the shop
func _uv(st: Dictionary, u: float, v: float) -> Vector2:
	var r: Array = st.rect
	var f: Vector2 = FACE[st.face]
	var o := Vector2((r[1] if f.x > 0 else r[0]) if f.x != 0 else (r[0] + r[1]) * 0.5, (r[3] if f.y > 0 else r[2]) if f.y != 0 else (r[2] + r[3]) * 0.5)
	var ry := atan2(-f.x, -f.y)
	return Vector2(o.x + cos(ry) * u + sin(ry) * v, o.y - sin(ry) * u + cos(ry) * v)


func _add_shop(key: String, nm: String, lv: int, def: Dictionary, posts: Array, buy: Vector2, rect = null) -> void:
	var s := {"key": key, "name": nm, "lv": lv, "stock": def.stock, "staff": def.staff, "job": def.job, "lines": def.lines, "posts": [], "buy": W(buy.x, buy.y, lv), "shop": {"name": nm, "stock": def.stock}}
	for p in posts:
		s.posts.append([W(p[0].x, p[0].y, lv), yaw_of(p[1])])
	if rect != null:
		s.rect = rect
	shops.append(s)


func _make_shops() -> void:
	for st in plan.stores:
		var key := str(int(st.id))
		var r: Array = st.rect
		var across := absf(FACE[st.face].x) > 0.0
		var w := float(r[3] - r[2]) if across else float(r[1] - r[0])
		var d := (float(r[1] - r[0]) if across else float(r[3] - r[2])) - 0.4
		var out: Vector2 = FACE[st.face]
		if data.stores.has(key):
			var at: Array = []                     # [u, v of the cashier, v of the customer]
			match String(st.type):
				"supermarket": at = [[2.9, 2.3, 1.4], [-2.9, 2.3, 1.4]]
				"mcd", "lion": at = [[0.0, d - 2.05, d - 4.1], [3.0, d - 2.05, d - 4.1]]
				"starbucks", "cafe": at = [[3.0, d - 1.55, d - 3.6]] + ([[-1.0, d - 1.55, d - 3.6]] if st.type == "starbucks" else [])
				"jewelry": at = [[0.0, d - 1.3, d - 3.1]]
				"books": at = [[w / 2 - 1.6, 3.0, 1.2]]
				"home", "tech": at = [[w / 2 - 2.0, 3.2, 1.3]]
				_: at = [[w / 2 - 2.0, 3.2, 1.3]]
			var posts := at.map(func(a): return [_uv(st, a[0], a[1]), out])
			_add_shop(key, _nice(st.name), int(st.level), data.stores[key], posts, _uv(st, at[0][0], at[0][2]) if st.type != "supermarket" else _uv(st, 1.4, 1.5), Rect2(r[0], r[2], r[1] - r[0], r[3] - r[2]))
			shops[-1].type = st.type
	var P: Dictionary = data.places
	var i := 0
	for k in ["wok", "pizza", "grill", "sweet", "taco"]:
		var lx := -(i - 2) * 15.0
		_add_shop(k, P[k].name, 0, P[k], [[Vector2(lx, -31.0), Vector2(0, 1)]], Vector2(lx, -28.9))
		i += 1
	i = 0
	for k in ["kiosk0a", "kiosk0b", "kiosk1a", "kiosk1b", "kiosk2a", "kiosk2b"]:
		var a := i % 2 == 0
		_add_shop(k, P[k].name, i / 2, P[k], [[Vector2(-9, 14.45) if a else Vector2(9, -14.45), Vector2(0, 1) if a else Vector2(0, -1)]], Vector2(-9, 16.6) if a else Vector2(9, -16.6))
		i += 1
	_add_shop("popcorn", P.popcorn.name, 2, P.popcorn, [[Vector2(-5.2, -24.95), Vector2(0, 1)]], Vector2(-5.2, -23.0))
	for id in data.items:                          # the new things to buy
		GameData.items[id] = data.items[id]


func _seat(lv: int, q: Vector2, look: Vector2, kind: String, up := 0.0) -> void:
	seats.append({"lv": lv, "pos": W(q.x, q.y, lv, up), "yaw": yaw_of(look), "kind": kind, "by": null})


func _make_seats() -> void:
	for r in 3:                                    # the food court's tables, four chairs each
		for i in 7:
			var u := -32.0 + i * 64.0 / 6.0
			var v := 2.6 + r * 2.6
			if absf(u) < 3.0 and r < 1:
				continue
			for k in 4:
				var a := k * TAU / 4.0 + 0.4
				var d := Vector2(-sin(a), -cos(a))         # u and v both run backwards there
				_seat(0, Vector2(-u, -21.0 - v) + d * 0.85, -d, "food")
	for lv in 3:
		for s in [-1.0, 1.0]:
			for z in [-9.0, 9.0]:
				for o in [-0.45, 0.45]:
					_seat(lv, Vector2(s * 33.0, z + o), Vector2(-s, 0), "bench")
			for z in [-8.6, 8.6]:
				for o in [-0.45, 0.45]:
					_seat(lv, Vector2(s * 16.6, z + o), Vector2(-s, 0), "bench")
	for hall in 2:                                 # the cinema: 14 rows; you sit in the good ones
		var s := -1.0 if hall == 0 else 1.0
		var d := 18.9 if hall == 0 else 35.6
		for r in 14:
			var v := d - 3.5 - r * (d - 8.0) / 13.0
			for i in 12:
				var u := (i - 5.5) * 0.62 + (0.5 if i > 5 else -0.5)
				_seat(2, Vector2(s * (14.0 + v), -28.0 - s * u), Vector2(s, 0), "film", ramp(s * (14.0 + v)))
				seats[-1].hall = hall


## the floor of the two cinema halls rises towards the back rows (cinemaRampY)
func ramp(lx: float) -> float:
	var D := 19.0 if lx < 0.0 else 36.0
	var v := absf(lx) - 14.0
	if v <= 0.0:
		return 0.0
	return 1.3 * (v / 3.5 if v <= 3.5 else maxf(0.0, (D - 3.0 - v) / (D - 6.5)))


# ------------------------------------------------------------------ solid things
func _hall_seats(c: Array) -> bool:                # the web blocks whole rows from wall to wall; here you can reach your seat
	var a := L(Vector3(c[1], 0, c[2]))
	var b := L(Vector3(c[0], 0, c[3]))
	return c[4] > float(plan.y) + 9.0 and b.y < -21.0 and a.y > -35.0 and minf(absf(a.x), absf(b.x)) > 14.3 and absf(b.x - a.x) < 0.7 and absf(b.y - a.y) > 6.0


func _solid() -> void:
	var body := StaticBody3D.new()
	body.name = "Fittings"
	body.collision_layer = 1
	add_child(body)
	var boxes: Array = []
	for c in plan.cols:
		if c[1] < -18.4 or c[0] > 55.0 or c[3] < -5.0 or c[2] > 95.0 or _hall_seats(c):
			continue                                   # outside: the car park has its own
		if c[4] < -10.0 or c[5] > 50.0:
			continue                                   # the outer walls are solid already
		boxes.append(c)
	for hall in 2:
		var s := -1.0 if hall == 0 else 1.0
		var d := 18.9 if hall == 0 else 35.6
		for r in 14:
			var x := s * (14.0 + d - 3.5 - r * (d - 8.0) / 13.0)
			for q in [-1.0, 1.0]:
				var a := W(x - 0.28 + s * -0.1, -28.0 + q * 0.6, 2)
				var b := W(x + 0.28 + s * -0.1, -28.0 + q * 4.2, 2, ramp(x) + 1.05)
				boxes.append([minf(a.x, b.x), maxf(a.x, b.x), minf(a.z, b.z), maxf(a.z, b.z), a.y, b.y])
		var pts := PackedVector3Array()                # and the floor under them
		for i in 24:
			var x0 := s * (14.0 + (19.0 if hall == 0 else 36.0) * i / 24.0)
			var x1 := s * (14.0 + (19.0 if hall == 0 else 36.0) * (i + 1) / 24.0)
			var A := W(x0, -35, 2, ramp(x0))
			var B := W(x0, -21, 2, ramp(x0))
			var C := W(x1, -35, 2, ramp(x1))
			var D := W(x1, -21, 2, ramp(x1))
			pts.append_array([A, B, C, C, B, D])
		var tri := ConcavePolygonShape3D.new()
		tri.backface_collision = true
		tri.set_faces(pts)
		var cs := CollisionShape3D.new()
		cs.shape = tri
		body.add_child(cs)
	plan.boxes = boxes
	for c in boxes:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(maxf(0.05, c[1] - c[0]), c[5] - c[4], maxf(0.05, c[3] - c[2]))
		cs.shape = b
		cs.position = Vector3((c[0] + c[1]) * 0.5, (c[4] + c[5]) * 0.5, (c[2] + c[3]) * 0.5)
		body.add_child(cs)


# ------------------------------------------------------------------ the way (one grid per floor, half a metre)
func _make_grid() -> void:
	for lv in 3:
		var g := AStarGrid2D.new()
		g.region = GRID
		g.cell_size = Vector2(CELL, CELL)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
		g.fill_solid_region(GRID, true)
		_fill(g, -49.4, 49.4, -34.4, 34.6, false)
		if lv == 0:
			_fill(g, -7.6, 7.6, 34.0, 46.0, false)
			_fill(g, -10.0, 10.0, 38.6, 46.0, false)
			for x in [[-10.0, -5.6], [-4.2, -3.8], [-2.4, 2.4], [3.8, 4.2], [5.6, 10.0]]:
				_fill(g, x[0], x[1], 37.9, 38.5, true)
			_fill(g, -4.4, 4.4, -4.4, 4.4, true)       # the fountain
		else:
			_fill(g, -14.5, 14.5, -12.5, 12.5, true)
		for s in [-24.0, 24.0]:
			for conn in 2:
				var z0 := 4.34 if conn == 0 else -8.06
				var z1 := 15.0 if conn == 0 else 2.6
				if lv == conn or lv == conn + 1:
					_fill(g, s - 1.75, s + 1.75, z0 - 0.35, z1 + 0.35, true)
		var y := float(plan.y) + float(plan.floors[lv])
		for c in plan.boxes:
			if c[4] < y + 1.5 and c[5] > y + 0.25:
				var a := L(Vector3(c[1], 0, c[2]))
				var b := L(Vector3(c[0], 0, c[3]))
				_fill(g, a.x - 0.27, b.x + 0.27, a.y - 0.27, b.y + 0.27, true)
		_astar.append(g)


func _fill(g: AStarGrid2D, x0: float, x1: float, z0: float, z1: float, solid: bool) -> void:
	var a := Vector2i(ceili(x0 / CELL), ceili(z0 / CELL))
	var b := Vector2i(floori(x1 / CELL), floori(z1 / CELL))
	if b.x >= a.x and b.y >= a.y:
		g.fill_solid_region(Rect2i(a, b - a + Vector2i.ONE).intersection(GRID), solid)


func xmas() -> bool:
	return main.get("xmas") != null or main._args.has("malltest")


## a spot nobody can be put inside a counter: the nearest free half metre
func _r2(p: Vector3) -> Vector3:
	var c := _near(level_of(p), L(p))
	return p if c.x == 9999 else W(c.x * CELL, c.y * CELL, level_of(p))


func cell_free(lv: int, q: Vector2) -> bool:
	var c := Vector2i((q / CELL).round())
	return GRID.has_point(c) and not _astar[lv].is_point_solid(c)


func _near(lv: int, q: Vector2) -> Vector2i:
	var c := Vector2i((q / CELL).round())
	for r in 9:
		var best := Vector2i(9999, 0)
		var bd := 1e9
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				var d := c + Vector2i(x, z)
				if GRID.has_point(d) and not _astar[lv].is_point_solid(d):
					var e := Vector2(d).distance_squared_to(q / CELL)
					if e < bd:
						bd = e
						best = d
		if best.x != 9999:
			return best
	return Vector2i(9999, 0)


## the way on one floor: world points
func way(lv: int, from: Vector2, to: Vector2) -> Array:
	var a := _near(lv, from)
	var b := _near(lv, to)
	if a.x == 9999 or b.x == 9999:
		return []
	var out: Array = []
	var ids: Array = _astar[lv].get_id_path(a, b, true)
	for i in ids.size():
		if i > 0 and i < ids.size() - 1 and ids[i] - ids[i - 1] == ids[i + 1] - ids[i]:
			continue                                   # corners only
		var q := Vector2(ids[i]) * CELL
		var h := ramp(q.x) if lv == 2 and q.y < -21.0 else 0.0
		out.append(W(q.x, q.y, lv, h))
	return out


## the way between floors: [[point, ride?], ...]; a ride point is reached standing still on the moving steps
func way_all(lv: int, from: Vector2, lv2: int, to: Vector2) -> Array:
	var out: Array = []
	var at := from
	while lv != lv2:
		var up := lv2 > lv
		var conn := lv if up else lv - 1
		var best := {}
		var bd := 1e9
		for l in plan.esc.lanes:
			if bool(l.up) == up and is_equal_approx(float(l.yLow), float(plan.floors[conn])):
				var d := absf(float(l.x) - at.x) + absf(float(l.x) - to.x) * 0.6
				if d < bd:
					bd = d
					best = l
		var x := float(best.x)
		var z0 := float(best.zLow)
		var z1 := float(best.zHigh)
		var on := Vector2(x, z0 + 0.8) if up else Vector2(x, z1 - 0.8)
		var part := way(lv, at, on)
		if part.is_empty():
			return []
		for p in part:
			out.append([p, false])
		var line := [[z0, 0.0], [z0 - 1.0, 0.0], [z1 + 1.0, 5.0], [z1, 5.0]]
		if not up:
			line.reverse()
		out.append([W(x, line[0][0], conn, line[0][1]), false])
		for i in range(1, 4):
			out.append([W(x, line[i][0], conn, line[i][1]), true])
		at = Vector2(x, z1 - 0.8) if up else Vector2(x, z0 + 0.8)
		lv += 1 if up else -1
	var last := way(lv, at, to)
	if last.is_empty():
		return []
	for p in last:
		out.append([p, false])
	return out


## somewhere to stand in front of a shelf of this shop
func browse_spot(s: Dictionary, rng: RandomNumberGenerator) -> Vector2:
	var r: Rect2 = s.rect.grow(-1.0)
	for i in 30:
		var q := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		if cell_free(s.lv, q) and W(q.x, q.y, s.lv).distance_to(s.posts[0][0]) > 2.0:
			return q
	return L(s.buy)


# ------------------------------------------------------------------ doors
func _box_into(st: SurfaceTool, a: Vector3, b: Vector3, col := Color.WHITE) -> void:
	var m := BoxMesh.new()
	m.size = (b - a).abs()
	var arr := m.get_mesh_arrays()
	var off := (a + b) * 0.5
	for i in arr[Mesh.ARRAY_INDEX]:
		st.set_color(col)
		st.set_normal(arr[Mesh.ARRAY_NORMAL][i])
		st.add_vertex(arr[Mesh.ARRAY_VERTEX][i] + off)


func _mm(mesh: Mesh, mat: Material, n: int, nm: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(W(-51, 40, 0) - Vector3(2, 2, 0), Vector3(80, 18, 102))
	mi.visible = false
	add_child(mi)
	return mm


func _make_doors() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.62, 0.78, 0.84, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.1, 0.11, 0.12)
	steel.roughness = 0.45
	var n: int = plan.doors.size() * 2
	var pane := BoxMesh.new()                       # one leaf, 1 m wide: every door stretches it
	pane.size = Vector3(0.96, 2.94, 0.03)
	_doors_glass = _mm(pane, glass, n, "DoorGlass")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in [[Vector3(-0.5, -1.5, -0.035), Vector3(0.5, -1.43, 0.035)], [Vector3(-0.5, 1.43, -0.035), Vector3(0.5, 1.5, 0.035)], [Vector3(-0.5, -1.5, -0.035), Vector3(-0.46, 1.5, 0.035)], [Vector3(0.46, -1.5, -0.035), Vector3(0.5, 1.5, 0.035)]]:
		_box_into(st, b[0], b[1])
	_doors_frame = _mm(st.commit(), steel, n, "DoorFrames")
	_open.resize(plan.doors.size())
	for i in plan.doors.size():
		_open[i] = 0.0
		_put_door(i)


func _put_door(i: int) -> void:
	var d: Dictionary = plan.doors[i]
	var half := float(d.w) * 0.5
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		var along := float(d.a) + s * (half * 0.5 + _open[i] * (half - 0.05))
		var q := Vector2(along, float(d.c) + float(d.off)) if d.axis == "x" else Vector2(float(d.c) + float(d.off), along)
		var b := Basis(Vector3.UP, PI * 0.5 if d.axis == "x" else 0.0) * Basis.from_scale(Vector3(half, 1, 1))
		var at := W(q.x, q.y, 0)
		at.y = float(plan.y) + float(d.y) + 1.5
		_doors_glass.set_instance_transform(i * 2 + k, Transform3D(b, at))
		_doors_frame.set_instance_transform(i * 2 + k, Transform3D(b, at))


func _doors(dt: float, who: Array) -> void:
	for i in plan.doors.size():
		var d: Dictionary = plan.doors[i]
		var c := Vector2(d.a, d.c) if d.axis == "x" else Vector2(d.c, d.a)
		var want := 0.0
		for w in who:
			if w[1] == int(d.lv) and c.distance_squared_to(w[0]) < 10.0:
				want = 1.0
				break
		if absf(_open[i] - want) > 0.004:
			_open[i] += (want - _open[i]) * minf(1.0, dt * 5.0)
			_put_door(i)


# ------------------------------------------------------------------ escalators
func _make_escalators() -> void:
	for l in plan.esc.lanes:
		var conn := 0 if float(l.yLow) < 3.0 else 1
		var x := float(l.x)
		var z0 := float(l.zLow)
		var z1 := float(l.zHigh)
		var pts := [W(x, z0 + 0.05, conn), W(x, z0 - 1.0, conn), W(x, z1 + 1.0, conn, 5.0), W(x, z1 - 0.05, conn, 5.0)]
		for i in 3:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var side := Vector3(0, 0, 0.49)              # the lane is 1 m wide, along the world's z
			var body := StaticBody3D.new()
			body.name = "Belt"
			body.collision_layer = 1
			var shape := ConvexPolygonShape3D.new()
			var dn := Vector3(0, -0.25, 0)
			shape.points = PackedVector3Array([a + side, a - side, b + side, b - side, a + side + dn, a - side + dn, b + side + dn, b - side + dn])
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
			add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box_into(st, Vector3(-0.2, -0.04, -0.49), Vector3(0.2, 0.0, 0.49), Color(0.4, 0.42, 0.46))
	_box_into(st, Vector3(-0.2, -0.24, -0.49), Vector3(-0.17, -0.04, 0.49), Color(0.07, 0.07, 0.08))
	_box_into(st, Vector3(0.155, -0.002, -0.49), Vector3(0.195, 0.006, 0.49), Color(0.95, 0.72, 0.06))
	for i in 7:
		_box_into(st, Vector3(-0.165, 0.0, -0.43 + i * 0.14), Vector3(0.15, 0.007, -0.405 + i * 0.14), Color(0.16, 0.17, 0.2))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.3
	mat.roughness = 0.45
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.1, 0.11)
	_steps = _mm(st.commit(), mat, plan.esc.lanes.size() * 30, "EscalatorSteps")
	_run_steps()


const PLEN := 12.0


func _run_steps() -> void:
	var n := 0
	for l in plan.esc.lanes:
		var conn := 0 if float(l.yLow) < 3.0 else 1
		for i in 30:
			var s := fposmod(i * 0.4 + (_belt if l.up else -_belt), PLEN)
			var h := s
			var y := 0.0
			if s >= 11.0:
				h = 1.0 + 8.6603 + s - 11.0
				y = 5.0
			elif s > 1.0:
				h = 1.0 + (s - 1.0) * 0.866025
				y = (s - 1.0) * 0.5
			var sink := 0.3 * (1.0 - smoothstep(0.0, 0.5, s)) + 0.3 * (1.0 - smoothstep(0.0, 0.5, PLEN - s))
			_steps.set_instance_transform(n, Transform3D(Basis(), W(float(l.x), float(l.zLow) - h, conn, y - sink)))
			n += 1


## the moving steps take you along: straight up the middle of your lane, walking makes it faster. Set directly, like the web game does:
## a moving floor (constant_linear_velocity) snagged on the comb plates.
func _physics_process(dt: float) -> void:
	if not inside or player.piloting:
		return
	var p := player.global_position
	var q := L(p)
	if absf(absf(q.x) - 24.0) > 1.3:
		return
	var y := p.y - float(plan.y)
	for l in plan.esc.lanes:
		var z0 := float(l.zLow)
		var z1 := float(l.zHigh)
		if absf(q.x - float(l.x)) > 0.55 or q.y > z0 or q.y < z1:
			continue
		var h := z0 - q.y
		var by := float(l.yLow) + clampf((h - 1.0) * 0.57735, 0.0, 5.0)
		if y < by - 0.7 or y > by + 0.45:
			continue
		h += dt * (0.866 if h > 1.0 and h < 9.66 else 1.0) * (1.0 if l.up else -1.0)
		if h > 10.66 or h < 0.0:
			h += 0.12 * signf(h - 5.0)                   # over the comb plate
		var to := W(lerpf(q.x, float(l.x), minf(1.0, dt * 4.0)), z0 - h, 0)
		to.y = maxf(p.y, float(plan.y) + float(l.yLow) + clampf((h - 1.0) * 0.57735, 0.0, 5.0) + 0.01) if l.up else p.y
		player.global_position = to
		riding += dt
		return


# ------------------------------------------------------------------ the floors come and go
const LIT := "shader_type spatial;\nrender_mode diffuse_burley;\nuniform float k = 0.34; uniform float rough = 0.65; uniform float metal = 0.0;\nvoid fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = rough; METALLIC = metal; EMISSION = COLOR.rgb * vec3(1.04, 1.0, 0.95) * k; }"


func _path(lv: int) -> String:
	return "res://world/mall/level%d.glb" % lv


func _load_floors() -> void:
	if floors[0] != null:
		return
	if not _loading:
		_loading = true
		for lv in 3:
			ResourceLoader.load_threaded_request(_path(lv))
		return
	for lv in 3:
		if ResourceLoader.load_threaded_get_status(_path(lv)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	now()


## all three floors at once (tests and pictures call this directly)
func now() -> void:
	if floors[0] != null:
		return
	for lv in 3:
		var ps: PackedScene = (ResourceLoader.load_threaded_get(_path(lv)) if _loading else load(_path(lv)))
		var n: Node3D = ps.instantiate()
		n.name = "Level%d" % lv
		add_child(n)
		floors[lv] = n
		_dress(n)
	_loading = false
	for c in ["DoorGlass", "DoorFrames", "EscalatorSteps"]:
		get_node(c).visible = true
	_old_shell()
	people = preload("res://scripts/world/mall_people.gd").new()
	add_child(people)
	people.setup(self)


func _free_floors() -> void:
	for lv in 3:
		if floors[lv]:
			floors[lv].queue_free()
			floors[lv] = null
	if people:
		people.queue_free()
		people = null
	for s in seats:
		s.by = null


## the ceiling lamps are on: everything indoors shines a little by itself, day and night (mallmesh.js "indoor")
func _dress(n: Node) -> void:
	var sh := Shader.new()
	sh.code = LIT
	for g in n.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			var nm := m.resource_name
			if nm == "matt" or nm == "metal":
				var s := ShaderMaterial.new()
				s.shader = sh
				if nm == "metal":
					s.set_shader_parameter("rough", 0.35)
					s.set_shader_parameter("metal", 0.4)
				mi.set_surface_override_material(i, s)
			elif nm.begins_with("in") and m.albedo_texture:
				m.emission_enabled = true
				m.emission = Color(0.36, 0.35, 0.33)
				m.emission_texture = m.albedo_texture
				m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			elif nm.begins_with("sign"):
				mi.visibility_range_end = 48.0


## the baked shell keeps still copies of what moves now, and its inside is as dark as the outside
func _old_shell() -> void:
	if _lit:
		return
	_lit = true
	for g in main.find_children("m*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.get_parent() == null or mi.get_parent().name != "Merged":
			continue
		var b := mi.global_transform * mi.get_aabb()
		var c := b.get_center()
		if c.x < -16.0 or c.x > 40.0 or c.z < 0.0 or c.z > 95.0 or b.position.y < 0.3:
			continue
		var step := b.position.x > 4.0 and b.end.x < 29.0 and b.size.z > 2.3 and b.size.z < 2.7 and b.size.x < 26.0 and b.size.y < 12.0 and (absf(c.z - 21.0) < 0.3 or absf(c.z - 69.0) < 0.3) and b.size.x > 3.0
		if step:
			mi.visible = false
			for k in mi.find_children("*", "StaticBody3D", true, false):
				(k as StaticBody3D).collision_layer = 0
	var space := get_world_3d().direct_space_state
	var done := {}
	for lv in 3:                                       # what is over, under and round you in here
		for q in [Vector2(-17, 0), Vector2(17, 17), Vector2(0, 17), Vector2(0, 25), Vector2(-38, 28), Vector2(-17, 28), Vector2(17, 28), Vector2(38, 28), Vector2(-43, 14), Vector2(-43, 0), Vector2(43, 14), Vector2(43, 0), Vector2(43, -14), Vector2(-43, -28), Vector2(0, -26), Vector2(43, -28), Vector2(-20, -28), Vector2(0, 5)]:
			for d in [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				var a := W(q.x, q.y, lv, 4.2 if d.y == 0.0 else 1.7)
				var rq := PhysicsRayQueryParameters3D.create(a, a + d * 40.0, 1, [get_node("Fittings").get_rid()])
				var hit := space.intersect_ray(rq)
				if hit.is_empty():
					continue
				var mi := (hit.collider as Node).get_parent() as MeshInstance3D
				if mi == null or done.has(mi) or not String(mi.get_path()).contains("Merged"):
					continue
				done[mi] = true
				for i in mi.mesh.get_surface_count():
					var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
					if m == null or m.emission_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						continue
					var bb := mi.global_transform * mi.get_aabb()
					if bb.position.x < -16.5 and d.y == 0.0:
						continue                               # the outside wall stays an outside wall
					m = m.duplicate()
					m.emission_enabled = true
					m.emission = Color(0.37, 0.36, 0.34)
					if m.albedo_texture:
						m.emission_texture = m.albedo_texture
						m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					else:
						m.emission = m.albedo_color * 0.3
					mi.set_surface_override_material(i, m)


# ------------------------------------------------------------------ living
func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	_t += dt
	var p := player.global_position
	var d := Vector2(p.x - float(plan.x), p.z - float(plan.z)).length()
	if d < LOAD_AT and p.y > -15.0 and p.y < 60.0:
		_load_floors()
	elif d > FREE_AT and floors[0] != null:
		_free_floors()
	var was := inside
	lv_now = level_of(p)
	inside = lv_now >= 0
	if floors[0] == null:
		_sound(dt, false)
		return
	if d < 75.0:
		_belt = fposmod(_belt + dt, PLEN)
		if inside:
			_run_steps()
		var who := [[L(p), lv_now if inside else 0]]
		if people:
			for w in people.shoppers:
				who.append([L((w.node as Node3D).global_position), level_of((w.node as Node3D).global_position)])
		_doors(dt, who)
	_sound(dt, inside)
	if inside and not was:
		_ding(0.4)
		if _saved("welcome", 0) != GameData.today():
			_save_day("welcome", GameData.today())
			main.hud.toast("Welcome to Riverdale Mall! Take things off the shelves with E and pay at the till. Lost? Use the boards.", 7.0)
	if not inside and was:
		goal = {}
		cinema.ticket = false
	_shoplift(dt, p)
	_guide(dt, p)
	if inside:
		_pa_t -= dt
		if _pa_t <= 0.0 and not main.hud.panel_open():
			_pa_t = randf_range(80.0, 140.0)
			_ding(0.7)
			main.hud.toast("📢 " + String(data.pa[_pa_i % data.pa.size()]), 6.0)
			_pa_i += 1
	if not sitting.is_empty():
		_sit_tick()


func _ding(v: float) -> void:
	if main.sound:
		main.sound.shot("ding", v, 0.9)


func _sound(dt: float, on: bool) -> void:
	var quiet: bool = cinema != null and cinema.in_hall()
	var want := -60.0 if not on else (-34.0 if quiet else -17.0)
	if on and not _music.playing and DisplayServer.get_name() != "headless":
		if _music.stream == null and ResourceLoader.exists("res://audio/beds/mall_music.ogg"):
			_music.stream = load("res://audio/beds/mall_music.ogg")
			(_music.stream as AudioStreamOggVorbis).loop = true
		if _music.stream:
			_music.play()
	_music.volume_db = move_toward(_music.volume_db, want, dt * 26.0)
	if _music.playing and _music.volume_db < -58.0:
		_music.stop()


func _saved(k: String, d):
	var s = GameData.load_save(SAVE)
	return s.get(k, d) if s is Dictionary else d


func _save_day(k: String, v) -> void:
	var s = GameData.load_save(SAVE)
	var o: Dictionary = s if s is Dictionary else {}
	o[k] = v
	GameData.write_save(SAVE, o)


# ------------------------------------------------------------------ shopping: shelf -> basket -> till
func basket_total() -> int:
	var k := 0
	for id in basket:
		k += int(GameData.item(id).buy) * int(basket[id])
	return k


func basket_count() -> int:
	var n := 0
	for id in basket:
		n += int(basket[id])
	return n


## what stands on the shelf in front of you: every 2 m something else
func on_shelf(s: Dictionary, p: Vector3) -> String:
	var q := L(p)
	return s.stock[posmod(floori(q.x / 2.0) * 7 + floori(q.y / 2.0) * 3, s.stock.size())]


func take(s: Dictionary, id: String) -> void:
	if basket_shop.get("key", "") != s.key:
		basket = {}
		basket_shop = s
	if int(basket.get(id, 0)) >= 9:
		main.hud.toast("Nine is enough. Leave some for the others.", 2.6)
		return
	basket[id] = int(basket.get(id, 0)) + 1
	if player.character:
		player.character.gesture("drink", 0.5)
	if main.sound:
		main.sound.ui("tap")
	main.hud.toast("%s %s in your basket. Basket: %d thing%s, K%d. Pay at the till." % [GameData.icon(id), GameData.item(id).name, basket_count(), "" if basket_count() == 1 else "s", basket_total()], 3.0)


func put_back() -> void:
	basket = {}
	basket_shop = {}
	main.hud.toast("You put everything back. Your wallet says natotela.", 2.6)


func pay(s: Dictionary) -> bool:
	var total := basket_total()
	var inv: Inventory = main.game.inv
	if not inv.can(total):
		_cashier(s, "That's K%d, and you have K%d. Put something back, my friend. Slowly. With dignity." % [total, inv.balance()], "sad")
		return false
	var bought := []
	for id in basket.keys():
		var r := inv.buy(s.shop, id, int(basket[id]))
		if r.ok:
			bought.append("%s×%d" % [GameData.icon(id), int(basket[id])])
			basket.erase(id)
		else:
			main.hud.toast(String(r.reason), 3.0)
	if not basket.is_empty():
		return false
	basket_shop = {}
	if main.sound:
		main.sound.ui("coin")
	main.hud.toast("Paid K%d. In your bag: %s" % [total, "  ".join(bought)], 4.0)
	_cashier(s, ["Thank you! Come again. Bring your cousins.", "Natotela! Slip is in the bag. Nobody ever needs the slip.", "All yours now. No crying at home."][randi() % 3], "happy")
	return true


func _cashier(s: Dictionary, text: String, mood := "neutral") -> void:
	if people:
		people.shout(s, text, mood)


## out of the shop with a full basket
func _shoplift(dt: float, p: Vector3) -> void:
	if basket.is_empty():
		_alarm_t = -1.0
		return
	var r: Rect2 = basket_shop.rect
	var out := lv_now != int(basket_shop.lv) or not r.grow(0.6).has_point(L(p))
	if not out:
		_alarm_t = -1.0
		return
	if _alarm_t < 0.0:
		_alarm_t = 0.0
		alarms += 1
		var line: String = data.alarm[randi() % data.alarm.size()]
		_cashier(basket_shop, line, "angry")
		main.hud.toast("🚨 %s: \"%s\" Go back and pay, or they take it." % [basket_shop.name, line], 5.0)
	var was := _alarm_t
	_alarm_t += dt
	if floori(was * 2.0) != floori(_alarm_t * 2.0) and main.sound:
		main.sound.shot("ding", 0.7, 1.7)
	if _alarm_t > 8.0:
		basket = {}
		main.hud.toast("The guard took the basket back to %s. He is not angry, only disappointed." % basket_shop.name, 4.5)
		basket_shop = {}
		_alarm_t = -1.0


# ------------------------------------------------------------------ sit down, eat something
func _free_seat(p: Vector3, kinds: Array, r := 1.25) -> Dictionary:
	var out := {}
	var bd := r
	for s in seats:
		if s.lv == lv_now and s.by == null and kinds.has(s.kind):
			var d := (s.pos as Vector3).distance_to(p)
			if d < bd:
				bd = d
				out = s
	return out


func sit(s: Dictionary) -> void:
	s.by = player
	sitting = {"seat": s, "from": player.global_position, "t": 0.0}
	player.piloting = true
	player.velocity = Vector3.ZERO
	player.global_position = s.pos + Vector3(0, seat_up(player.character.bunny), 0)
	player.body.rotation.y = float(s.yaw)
	if s.kind == "film":
		player.yaw = float(s.yaw)
		player.pitch = 0.05
		cinema.sat(s)


## the seat is 48 cm high; a sitting character's feet are at the origin
static func seat_up(bunny: bool) -> float:
	return 0.34 if not bunny else 0.3


func _sit_tick() -> void:
	sitting.t += get_process_delta_time()
	player.character.gesture("sit", 0.3) if float(sitting.get("eat", 0.0)) < sitting.t else player.character.gesture("drink", 0.3)
	player.body.rotation.y = float(sitting.seat.yaw)
	if sitting.t > 0.6 and not main.typing() and not main.hud.panel_open():
		if Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.4 or player.touch_move.length() > 0.4 or Input.is_action_just_pressed("jump"):
			stand()


func stand() -> void:
	if sitting.is_empty():
		return
	sitting.seat.by = null
	var back: Vector3 = sitting.from
	sitting = {}
	player.piloting = false
	player.global_position = back + Vector3(0, 0.05, 0)


func _bag_food() -> String:
	for e in main.game.inv.list():
		if e.item.has("use"):
			return e.id
	return ""


# ------------------------------------------------------------------ the directory: dots on the floor
func _make_dots() -> void:
	var m := CylinderMesh.new()
	m.top_radius = 0.13
	m.bottom_radius = 0.13
	m.height = 0.02
	m.radial_segments = 14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.76, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dots = _mm(m, mat, 60, "Way")
	_dots.visible_instance_count = 0


func directory() -> void:
	var items := []
	for s in shops:
		var t: Dictionary = s
		items.append({"label": s.name, "tip": LEVELS[s.lv], "action": func(): _go(t.name, t.lv, L(t.buy))})
	for e in [["Cinema", 2, Vector2(5.2, -23.0)], ["Fun Zone", 2, Vector2(29, 22.5)], ["Restrooms", 0, Vector2(-39.5, -28)], ["Way out", 0, Vector2(-4, 40)]]:
		items.append({"label": e[0], "tip": LEVELS[e[1]], "action": func(): _go(e[0], e[1], e[2])})
	items.sort_custom(func(a, b): return a.label < b.label)
	main.hud.open_panel("Where do you want to go?", items, 5)


func _go(nm: String, lv: int, q: Vector2) -> void:
	main.hud.close_panel()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	goal = {"name": nm, "lv": lv, "at": q}
	_dot_t = 0.0
	main.hud.toast("%s is on the %s. Follow the gold dots." % [nm, LEVELS[lv]], 4.0)


func _guide(dt: float, p: Vector3) -> void:
	var node: Node3D = get_node("Way")
	node.visible = not goal.is_empty()
	if goal.is_empty():
		return
	if lv_now == goal.lv and L(p).distance_to(goal.at) < 2.6:
		main.hud.toast("Here it is: %s." % goal.name, 3.0)
		goal = {}
		return
	_dot_t -= dt
	if _dot_t > 0.0:
		return
	_dot_t = 0.6
	var on := false
	for l in plan.esc.lanes:                           # riding: keep the dots that are there
		if absf(L(p).x - float(l.x)) < 0.6 and L(p).y < float(l.zLow) and L(p).y > float(l.zHigh):
			on = on or absf(p.y - float(plan.y) - float(l.yLow) - 2.5) < 2.7
	if on:
		return
	_route = way_all(lv_now, L(p), goal.lv, goal.at)
	var n := 0
	var left := 0.9
	for i in range(1, _route.size()):
		var a: Vector3 = _route[i - 1][0]
		var b: Vector3 = _route[i][0]
		var len := a.distance_to(b)
		while left < len and n < 60:
			_dots.set_instance_transform(n, Transform3D(Basis(), a.lerp(b, left / len) + Vector3(0, 0.03, 0)))
			n += 1
			left += 0.9
		left -= len
		if _route[i][1]:
			break                                          # up to the first escalator, then again from there
	_dots.visible_instance_count = n


# ------------------------------------------------------------------ press E
func best(p: Vector3) -> Dictionary:
	if arcade.playing:
		return {}
	if not sitting.is_empty():
		var acts := [{"label": "Stand up", "run": stand}]
		var f := _bag_food()
		if f != "" and float(sitting.get("eat", 0.0)) < sitting.t:
			acts.push_front({"label": "%s %s" % ["Drink" if GameData.item(f).kind == "drink" else "Eat", String(GameData.item(f).name).to_lower()], "run": func():
				sitting.eat = sitting.t + 3.0
				main.game.use_item(f)})
		return {"d": 0.0, "name": "Take your time", "actions": acts}
	if lv_now < 0 or floors[0] == null or lv_now != level_of(p):
		return {}
	var q := L(p)
	var out := {}
	if people:
		out = people.best(p)
	var c: Dictionary = cinema.best(p, q)
	if not c.is_empty() and (out.is_empty() or c.d < out.d):
		out = c
	c = arcade.best(p, q)
	if not c.is_empty() and (out.is_empty() or c.d < out.d):
		out = c
	if not out.is_empty() and out.d < 1.7:
		return out
	var s := shop_at(p)
	if not s.is_empty() and not s.type in ["mcd", "lion", "starbucks", "cafe"] and (s.rect as Rect2).grow(-0.8).has_point(q) and (out.is_empty() or out.d > 2.3):
		var id := on_shelf(s, p)
		var acts := [{"label": "Take %s · K%d" % [String(GameData.item(id).name).to_lower(), int(GameData.item(id).buy)], "run": take.bind(s, id)}]
		if not basket.is_empty():
			acts.append({"label": "Put everything back", "run": put_back})
		return {"d": 1.7, "name": s.name + (("  ·  basket K%d" % basket_total()) if not basket.is_empty() else ""), "actions": acts}
	var st := _free_seat(p, ["food", "bench"])
	if not st.is_empty() and (out.is_empty() or out.d > 1.2):
		return {"d": 1.2, "name": "Food court" if st.kind == "food" else "Bench", "actions": [{"label": "Sit down", "run": sit.bind(st)}]}
	if lv_now == 0:
		for x in [-12.0, 12.0]:
			var dd := q.distance_to(Vector2(x, 17.0))
			if dd < 2.2 and (out.is_empty() or dd < out.d):
				out = {"d": dd, "name": "Directory", "actions": [{"label": "Where is…?", "run": directory}]}
				if not goal.is_empty():
					out.actions.append({"label": "Stop showing the way", "run": func(): goal = {}})
	if q.x < -38.3 and q.y < -21.4:                    # the restrooms, the same corner on every floor
		if q.x < -45.5:
			out = {"d": 1.4, "name": "Restrooms", "actions": [{"label": "Use the toilet", "run": _toilet}]}
		elif q.x > -40.6:
			out = {"d": 1.4, "name": "Restrooms", "actions": [{"label": "Wash your hands", "run": func():
				if main.sound:
					main.sound.shot("splash_small", 0.6, 1.4)
				main.hud.toast("Clean hands. The dryer screamed at you and did nothing.", 3.0)}]}
	return out


func _toilet() -> void:
	main.hud.fade(func(): pass, 0.9)
	if main.sound:
		get_tree().create_timer(1.0).timeout.connect(func(): main.sound.shot("splash_in", 0.7, 0.8))
	main.hud.toast(String(data.wc[randi() % data.wc.size()]), 4.0)
