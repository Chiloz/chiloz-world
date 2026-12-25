extends Node3D
## CHRISTMAS INDOORS (2026-12-25, cloud Claude; Josaphat: "decorate all interiors"). No list of rooms: whenever you are in a room (or look into one through its
## door) that is not decorated yet, it is measured with rays: floor, ceiling and the walls all round. Then it gets
##   a garland with lights along the walls, under the ceiling       a tree with presents in a free corner (two in a big hall), never in the way
##   wreaths on free pieces of wall                                 paper snowflakes hanging from the ceiling
## So it works in the 48 houses, the villas, both towers, the mall, the hotel, cafes, ships and the Oceanarium. It hangs on what the floor belongs to: a
## ship takes it along, a house you leave takes it away. Not in the cave, the old vault, lifts, under bridges and canopies.

const RAYS := 72
const FAR := 24.0
const HIGH := 13.0

var main: Node
var X: Node                              # xmas.gd
var rooms: Array = []                    # {node, at: Vector3 (in node), reach: PackedFloat32Array, yaw0}
var made := 0
var why := ""
var _nope: Array = []                    # places that are no room
var _t := 0.0
var _tuft: ArrayMesh
var _tree: ArrayMesh
var _flake: ArrayMesh
var _bulbs_at: Array = []
var _space: PhysicsDirectSpaceState3D


func setup(m: Node, x: Node) -> void:
	main = m
	X = x
	name = "Inside"


func show_all(on: bool) -> void:
	for r in rooms:
		if is_instance_valid(r.node):
			r.node.visible = on
			for b in r.node.find_children("*", "StaticBody3D", true, false):
				(b as StaticBody3D).collision_layer = 1 if on else 0


func _physics_process(dt: float) -> void:
	if main == null or not X._state[1]:
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	if main.story and (main.story.cave.inside or main.story.vault.inside or main.story.finale.on):
		return
	if main.water and main.water.underwater:
		return
	_space = get_world_3d().direct_space_state
	var p: Vector3 = main.player.global_position + Vector3(0, 0.6, 0)
	if look(p):
		return
	var f: Vector3 = -main.player.global_transform.basis.z                 # the room behind the door you walk to
	for d in [4.0, 7.5]:
		if _ray(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) + f * d).is_empty() and look(p + f * d):
			return


## decorate the room p is in. True = something was built
func look(p: Vector3) -> bool:
	for q in _nope:
		if p.distance_squared_to(q) < 2.6:
			return false
	rooms = rooms.filter(func(r): return is_instance_valid(r.node) and r.node.is_inside_tree())
	for r in rooms:
		if _covers(r, p):
			return false
	if _dress(p):
		return true
	_nope.append(p)
	if _nope.size() > 60:
		_nope.pop_front()
	return false


func _covers(r: Dictionary, p: Vector3) -> bool:
	var q: Vector3 = r.node.to_local(p) - r.at
	if absf(q.y) > 2.4:
		return false
	var l := Vector2(q.x, q.z).length()
	if l < 1.5:
		return true
	var k := posmod(roundi(atan2(q.z, q.x) / TAU * RAYS), RAYS)
	return l < r.reach[k] + 0.6


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, [main.player.get_rid()]))


func _dress(p: Vector3) -> bool:
	if _try(p, FAR):
		return true
	if not _big:
		return false
	for k in 16:                                                           # a really big hall (the mall): roof all round you, not only a canopy
		var a := TAU * k / 16.0
		var q := p + Vector3(cos(a), 0.6, sin(a)) * Vector3(9, 1, 9)
		if _ray(q, q + Vector3(0, HIGH, 0)).is_empty():
			return false
	return _try(p, 75.0)


var _big := false


func _try(p: Vector3, FAR_: float) -> bool:
	_big = false
	var fl := _ray(p, p - Vector3(0, 3.0, 0))
	if fl.is_empty() or (fl.normal as Vector3).y < 0.9:
		return false
	var up := _ray(p, p + Vector3(0, HIGH, 0))
	if up.is_empty():
		why = "no roof"
		return false
	var y0: float = fl.position.y
	var room_h: float = up.position.y - y0
	if room_h < 2.1:
		return false
	var h := y0 + minf(room_h - 0.3, 4.3)
	var c := Vector3(p.x, h, p.z)
	var hits: Array = []
	var reach := PackedFloat32Array()
	var walls := 0
	for k in RAYS:
		var a := TAU * k / RAYS
		var d := Vector3(cos(a), 0, sin(a))
		var q := _ray(c, c + d * FAR_)
		hits.append(q)
		reach.append(FAR_ if q.is_empty() else (q.position as Vector3).distance_to(c))
		if not q.is_empty() and absf(q.normal.y) < 0.35:
			walls += 1
	var mean := 0.0
	for r in reach:
		mean += r / RAYS
	why = "roof %.1f m up, walls in %d of %d directions, %.1f m away" % [room_h, walls, RAYS, mean]
	_big = FAR_ == FAR and mean > 9.0
	if walls < RAYS * (0.66 if FAR_ == FAR else 0.5) or mean < 1.7:                                  # a canopy, a bridge, the open air; or a lift, a cupboard
		return false
	var host: Node3D = fl.collider as Node3D
	var gb := host.global_transform.basis if host else Basis()
	var top: Node3D = Node3D.new()
	top.name = "XmasRoom"
	if host and gb.get_scale().distance_to(Vector3.ONE) < 0.01 and host.is_visible_in_tree():
		host.add_child(top)
	else:
		add_child(top)
	top.global_transform = Transform3D(Basis(), Vector3(p.x, y0, p.z))
	var o := top.global_position
	# ---- the garland: from hit to hit along the same wall, with little swags
	var tufts: Array = []
	var bulbs: Array = []
	var balls: Array = []
	var run := 0.0
	for k in RAYS:
		var A: Dictionary = hits[k]
		var B: Dictionary = hits[(k + 1) % RAYS]
		if A.is_empty() or B.is_empty() or tufts.size() > 1300:
			continue
		var na: Vector3 = A.normal
		var a: Vector3 = A.position + na * 0.07
		var b: Vector3 = B.position + (B.normal as Vector3) * 0.07
		var L := a.distance_to(b)
		if L < 0.02 or L > maxf(5.0, FAR_ * 0.11) or absf(na.y) > 0.35 or na.dot(B.normal) < 0.8 or absf((b - a).normalized().dot(na)) > 0.35:
			run += 0.4                                                       # round a corner, or a gap
			continue
		var n := maxi(1, roundi(L / 0.17))
		for i in n:
			var q := a.lerp(b, (i + 0.5) / n)
			run += L / n
			var u := fmod(run, 1.8) / 1.8
			q.y -= 0.62 * u * (1.0 - u)
			var yaw := atan2(na.x, na.z)
			tufts.append(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, run * 5.0), q - o))
			if tufts.size() % 2 == 0:
				bulbs.append([q - o + na * 0.075 - Vector3(0, 0.03, 0), X.COLS[(tufts.size() / 2) % X.COLS.size()]])
			if tufts.size() % 11 == 0:
				balls.append(Transform3D(Basis(), q - o + na * 0.06 - Vector3(0, 0.12, 0)))
	if tufts.size() < 8:
		top.queue_free()
		return false
	X._many(_garland(), tufts, top, 60.0 if FAR_ == FAR else 130.0)
	X._bulbs(bulbs, top, 0.028, 60.0)
	# ---- wreaths: flat, free pieces of wall at eye height
	var ws: Array = []
	for k in range(0, RAYS, 3):
		if ws.size() >= clampi(int(mean / 2.0) + 1, 2, 8):
			break
		var a := TAU * k / RAYS
		var d := Vector3(cos(a), 0, sin(a))
		var e := Vector3(p.x, y0 + 1.95, p.z)
		var q := _ray(e, e + d * FAR_)
		if q.is_empty() or absf(q.normal.y) > 0.05 or room_h < 2.4:
			continue
		var n: Vector3 = q.normal
		var s := n.cross(Vector3.UP)
		var flat := true
		for t in [s * 0.4, -s * 0.4, Vector3(0, 0.4, 0), Vector3(0, -0.4, 0)]:
			var z := _ray(q.position + t + n * 0.5, q.position + t - n * 0.2)
			if z.is_empty() or absf((z.position - q.position).dot(n)) > 0.02:
				flat = false
				break
		if not flat or ws.any(func(w): return (w.origin as Vector3).distance_to(q.position - o) < 3.2):
			continue
		ws.append(Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)).scaled(Vector3.ONE * 0.66), q.position + n * 0.05 - o))
	if ws.size() > 0:
		X._many(X.wreath(), ws, top, 60.0 if FAR_ == FAR else 130.0)
	# ---- trees: near a wall, best in a corner, with room to walk round and away from where you come in
	var best := []
	for k in RAYS:
		var a := TAU * k / RAYS
		var d := Vector3(cos(a), 0, sin(a))
		var e := Vector3(p.x, y0 + 0.9, p.z)
		var q := _ray(e, e + d * FAR_)
		if q.is_empty() or absf(q.normal.y) > 0.2:
			continue
		var at: Vector3 = q.position + (q.normal as Vector3) * 0.8
		at.y = y0
		var away := Vector2(at.x - p.x, at.z - p.z).length()
		if away < 1.7 or not _free(at, 0.62, minf(room_h - 0.4, 2.2)):
			continue
		var f := _ray(at + Vector3(0, 0.5, 0), at - Vector3(0, 0.3, 0))
		if f.is_empty() or absf(f.position.y - y0) > 0.03:
			continue
		var near := 0.0
		for j in 8:                                                        # how much of a corner is it
			var g := Vector3(cos(TAU * j / 8.0), 0, sin(TAU * j / 8.0))
			near += 1.0 if not _ray(at + Vector3(0, 0.9, 0), at + Vector3(0, 0.9, 0) + g * 1.5).is_empty() else 0.0
		best.append([near + minf(away, 6.0) * 0.25, at])
	best.sort_custom(func(a, b): return a[0] > b[0])
	if FAR_ > FAR:                                                         # the walls of a big hall are far off: trees stand free, in the middle of it
		best = []
		for k in 24:
			var a := TAU * k / 24.0 + 0.26
			var at := Vector3(p.x + cos(a) * (7.0 + 5.0 * (k % 2)), y0, p.z + sin(a) * (7.0 + 5.0 * (k % 2)))
			var f := _ray(at + Vector3(0, 0.5, 0), at - Vector3(0, 0.3, 0))
			if _free(at, 1.5, minf(room_h - 0.4, 3.4)) and not f.is_empty() and absf(f.position.y - y0) < 0.03:
				best.append([1.0, at])
	var put: Array = []
	for q in best:
		if put.size() >= (4 if mean > 14.0 else (2 if mean > 7.0 else 1)):
			break
		if put.any(func(w): return (w as Vector3).distance_to(q[1]) < 6.0):
			continue
		put.append(q[1])
		var size := clampf(room_h - 0.45, 1.6, 2.5 if mean < 7.0 else 3.4)
		_plant(top, q[1] - o, size)
	# ---- snowflakes under the ceiling
	var fl_at: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.x * 7.0 + p.z * 13.0)
	for i in 60:
		if fl_at.size() >= clampi(int(mean * 1.6), 4, 22):
			break
		var k := rng.randi() % RAYS
		var r := rng.randf_range(0.5, 0.86) * minf(reach[k], 9.0 if FAR_ == FAR else 18.0)
		var a := TAU * k / RAYS
		var q := Vector3(p.x + cos(a) * r, y0 + 2.0, p.z + sin(a) * r)
		var z := _ray(q, q + Vector3(0, HIGH, 0))
		if z.is_empty() or fl_at.any(func(w): return Vector2(w.origin.x - q.x + o.x, w.origin.z - q.z + o.z).length() < 1.3):
			continue
		var y := maxf(y0 + 2.35, z.position.y - rng.randf_range(0.25, 0.6))
		if y > z.position.y - 0.18:
			continue
		fl_at.append(Transform3D(Basis(Vector3.UP, rng.randf() * PI).scaled(Vector3.ONE * rng.randf_range(0.75, 1.25) * (2.2 if FAR_ > FAR else 1.0)), Vector3(q.x, y, q.z) - o))
	if fl_at.size() > 0:
		X._many(_snowflake(), fl_at, top, 45.0 if FAR_ == FAR else 90.0)
	if balls.size() > 0:
		var bm: SphereMesh = X._ball(0.055, 10)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.08, 0.1)
		m.roughness = 0.25
		bm.material = m
		X._many(bm, balls, top, 40.0)
	rooms.append({"node": top, "at": Vector3(0, p.y - y0, 0), "reach": reach, "trees": put.size(), "tufts": tufts.size(), "wreaths": ws.size(), "flakes": fl_at.size()})
	made += 1
	return true


func _free(at: Vector3, r: float, h: float) -> bool:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = s
	q.transform = Transform3D(Basis(), at + Vector3(0, h * 0.5 + 0.08, 0))
	q.collision_mask = 0xFFFFFFFF
	return _space.intersect_shape(q, 1).is_empty()


func _plant(parent: Node3D, at: Vector3, size: float) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	n.scale = Vector3.ONE * size
	X._show(_small_tree(), n, Vector3.ZERO, 60.0)
	X._bulbs(_bulbs_at, n, 0.012, 60.0)
	var c := CylinderShape3D.new()
	c.radius = 0.3
	c.height = 1.6
	X._body(parent, c, at + Vector3(0, 0.8, 0))


## a tree 1 m high (it is scaled to the room) with its presents
func _small_tree() -> ArrayMesh:
	if _tree:
		return _tree
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	X._start()
	X._add(X._cone(0.03, 0.025, 0.2, 8), X._t(Vector3(0, 0.12, 0)), Color(0.28, 0.17, 0.1))
	X._add(X._cone(0.075, 0.09, 0.1, 12), X._t(Vector3(0, 0.05, 0)), Color(0.75, 0.1, 0.1))
	for i in 5:
		var u := i / 4.0
		var r := lerpf(0.27, 0.09, u)
		var y := lerpf(0.17, 0.72, u)
		var N := 15
		for k in N:
			var a0 := TAU * (k + i * 0.5) / N
			var a1 := TAU * (k + 1 + i * 0.5) / N
			var am := (a0 + a1) * 0.5
			var g := Color(0.06, 0.29, 0.13).lerp(Color(0.12, 0.40, 0.19), rng.randf())
			var top := Vector3(0, y + 0.2, 0)
			var i0 := Vector3(sin(a0) * r * 0.66, y + 0.06, cos(a0) * r * 0.66)
			var i1 := Vector3(sin(a1) * r * 0.66, y + 0.06, cos(a1) * r * 0.66)
			var tip := Vector3(sin(am) * r, y - 0.012, cos(am) * r)
			X._tri(top, i1, i0, g.darkened(0.25), g, g)
			X._tri(i0, i1, tip, g, g, g.lightened(0.35))
			X._tri(i1, i0, tip, g.darkened(0.5), g.darkened(0.5), g.darkened(0.4))
		for k in 7:
			var a := TAU * k / 7.0 + i * 0.9
			_bulbs_at.append([Vector3(sin(a) * r * 0.88, y + 0.03, cos(a) * r * 0.88), X.COLS[(k + i) % X.COLS.size()]])
			if k % 2 == 0:
				X._add(X._ball(0.018, 8), X._t(Vector3(sin(a + 0.4) * r * 0.93, y + 0.012, cos(a + 0.4) * r * 0.93)), [Color(0.85, 0.08, 0.1), Color(1.0, 0.74, 0.2), Color(0.92, 0.94, 1.0)][(k + i) % 3])
	for k in 5:                                                            # the star
		var a := TAU * k / 5.0
		for s in [1.0, -1.0]:
			var c := Vector3(0, 0.955, 0.014 * s)
			var t := Vector3(sin(a) * 0.052, 0.955 + cos(a) * 0.052, 0)
			var l := Vector3(sin(a - TAU / 10.0) * 0.022, 0.955 + cos(a - TAU / 10.0) * 0.022, 0)
			var r := Vector3(sin(a + TAU / 10.0) * 0.022, 0.955 + cos(a + TAU / 10.0) * 0.022, 0)
			var g := Color(1.0, 0.82, 0.3)
			X._tri(c, l, t, g, g, g)
			X._tri(c, t, r, g, g, g)
	var paper := [Color(0.8, 0.1, 0.12), Color(0.15, 0.3, 0.68), Color(0.95, 0.93, 0.88), Color(0.12, 0.48, 0.25)]
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		X._present(Vector3(sin(a) * 0.17, 0, cos(a) * 0.17), Vector3(0.1, rng.randf_range(0.06, 0.11), 0.09), a, paper[i % 4], Color(1.0, 0.8, 0.35))
	_tree = X._done(0.7, 0.0, true)
	return _tree


func _garland() -> ArrayMesh:
	if _tuft:
		return _tuft
	X._start()
	for k in 9:
		var a := TAU * k / 9.0
		var g := Color(0.07, 0.31, 0.14) if k % 2 else Color(0.12, 0.42, 0.2)
		var t := Vector3(cos(a) * 0.10, sin(a) * 0.10, 0.02 * (k % 3))
		var s := Vector3(-sin(a), cos(a), 0) * 0.028
		X._tri(Vector3(0, 0, 0.05) - s, Vector3(0, 0, 0.05) + s, t, g, g, g.lightened(0.2))
		X._tri(Vector3(-0.1, 0, 0.03) + s * 0.6, Vector3(0.1, 0, 0.03) - s * 0.6, t * 0.7 + Vector3(0, 0, 0.05), g.darkened(0.2), g.darkened(0.2), g)
	_tuft = X._done(0.9, 0.0, true)
	return _tuft


func _snowflake() -> ArrayMesh:
	if _flake:
		return _flake
	X._start()
	var w := Color(0.94, 0.97, 1.0)
	for k in 6:
		var b := Basis(Vector3.BACK, TAU * k / 6.0)
		X._add(X._box(Vector3(0.016, 0.17, 0.01)), X._t(b * Vector3(0, 0.085, 0), b), w, 0xFFFFFFFF)
		for s in [-1.0, 1.0]:
			for y in [0.075, 0.12]:
				X._add(X._box(Vector3(0.012, 0.055, 0.01)), X._t(b * Vector3(s * 0.02, y + 0.018, 0), b * Basis(Vector3.BACK, -s * 0.9)), w, 0xFFFFFFFF)
	X._add(X._box(Vector3(0.004, 0.6, 0.004)), X._t(Vector3(0, 0.46, 0)), Color(0.8, 0.85, 0.9), 0xFFFFFFFF)
	_flake = X._done(0.6)
	return _flake
