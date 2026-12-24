extends Node3D
## THE ROADS OF KOPALA. N1 (2026-12-20) stopped the flicker and the steps by building the roads in Godot; the master plan
## (2026-12-22, data/plan.json) gave them their lines and levelled the ground under them. Since 2026-12-22 (evening) they look
## like Josaphat's road pictures, made with the road kit (tools/roadkit/build_road_kit.py -> world/roadkit/):
##   * 6 m of real asphalt (shaders/road.gdshader): patches, cracks, tyre tracks, worn paint, zebra crossings, stop lines
##   * TOWN roads and Mini Town's streets: gutter, kerb stones, a paved footpath, lowered kerbs with yellow blister paving at
##     crossings and at every gate; every other road: a shoulder of red soil that runs out into the grass
##   * junctions with rounded kerbs, two roundabouts at the city's southern corners (`rounds`), a planted turning circle
##   * street furniture, set out by props() when the houses, villas and the stadium stand: scripts/world/streetprops.gd
## How it is built: _road() finds the line and height of each road, _corner()/_circle() lay the junctions, and _strip() sweeps
## the cross-section (gutter, kerb, paving or soil) along every edge, all merged per 160 m cell. You walk on a smooth ramp
## over the kerb, so nobody trips. The wooden bridges are built where a road crosses water.
## tools/world_import.gd drops the old baked tarmac, Mini Town's baked streets and the old lamp posts.

const ROAD_SHADER := preload("res://shaders/road.gdshader")
const SIDE_SHADER := preload("res://shaders/roadside.gdshader")
const KIT := "res://world/roadkit/"
const LIFT := 0.05
const J_R := 8.0                  # a junction reaches this far into each arm
const STREET_R := 6.9             # the crossings of Mini Town's streets
const ROUND_R := 14.0             # a roundabout: its arms start here
const ROUND_RING := 9.5           # the outer edge of its ring; the island is 4 m
const TOWN := ["cityS", "cityE", "cityN", "cityW", "stadium", "town", "market", "mall", "hotel", "westend", "westmid", "riverside", "heights", "east"]
const PAVE := 1.85                # gutter + kerb + footpath, from the edge of the tarmac
const PAVE_STREET := 2.4          # Mini Town has room for a wider one
const SOIL := 1.25                # the shoulder of a country road
const CELL := 160.0
const CIRCLE_R := 9.0             # turning circle at the end of a drive
const Plan := preload("res://scripts/world/worldplan.gd")
const WATER_LAYER := 16           # scripts/life/water.gd: water surfaces only
const PLANKS := preload("res://shaders/planks.gdshader")

var main: Node
var halfW := 3.0                  # data/plan.json still says 2.6: the line the ground was levelled for (flat 5 m to each side)
var data := {}
var junctions: Array = []         # {p: Vector2, y: float}
var mat: ShaderMaterial
var terrain: Node
var built := 0
var _done := {}                    # 4 m grid -> [[Vector2, y], ...] of road already laid (crossings meet at one height)
var _space: PhysicsDirectSpaceState3D
var paths := {}                  # N6: name -> {P: [Vector2], H: PackedFloat32Array, loop} for traffic.gd
var bridges: Array = []           # {road, from: Vector3, to: Vector3, water_y}  (tests + the audit)
var streets := {}                 # Mini Town's streets, same shape as paths (traffic.gd has its own copy of their lines)
var rounds: Array = []            # {p, y}: roundabouts, for traffic.gd
var edges: Array = []             # every finished strip: {P: [Vector3], N: [Vector2], town, w, road, dip, corner} (streetprops.gd)
var _side_mats := {}
var _runs: Array = []             # sides waiting for _strip()
var _acc := {}                    # cell -> {surface name: SurfaceTool, "col": PackedVector3Array}
var _wet := -1.0
var wood: ShaderMaterial
var wood_z: ShaderMaterial


func build(m: Node) -> void:
	main = m
	name = "RoadNet"
	terrain = main.get_node_or_null("World/Terrain")
	data = Plan.data()
	if terrain == null or data.roads.is_empty():
		push_warning("roadnet: no data/plan.json or World/Terrain")
		return
	mat = ShaderMaterial.new()
	mat.shader = ROAD_SHADER
	mat.set_shader_parameter("tar_a", load(KIT + "asphalt_a.jpg"))
	mat.set_shader_parameter("tar_n", load(KIT + "asphalt_n.png"))
	mat.set_shader_parameter("half_w", halfW)
	for q in [["paving", 2.0, 1.0], ["kerb", 1.0, 0.7], ["soil", 3.0, 1.0]]:
		var sm := ShaderMaterial.new()
		sm.shader = SIDE_SHADER
		sm.set_shader_parameter("tex_a", load(KIT + q[0] + "_a.jpg"))
		sm.set_shader_parameter("tex_n", load(KIT + q[0] + "_n.png"))
		sm.set_shader_parameter("tile", q[1])
		sm.set_shader_parameter("bump", q[2])
		sm.set_shader_parameter("ragged", q[0] == "soil")
		_side_mats[q[0]] = sm
	wood = ShaderMaterial.new()
	wood.shader = PLANKS
	wood_z = ShaderMaterial.new()
	wood_z.shader = PLANKS
	wood_z.set_shader_parameter("along_z", 1)
	_space = get_world_3d().direct_space_state
	var list: Array = data.junctions.duplicate()
	for c in _street_crossings():
		list.append([c.x, c.y, STREET_R])
	for c in data.get("rounds", []):
		list.append([c[0], c[1], ROUND_R])
	for j in list:
		var p := Vector2(float(j[0]), float(j[1]))
		var jr: float = j[2] if j.size() > 2 else J_R
		var y := -INF
		for k in 13:
			var o := Vector2.ZERO if k == 0 else Vector2(J_R * (0.35 if k < 7 else 0.6), 0).rotated(TAU * k / 6.0)
			y = maxf(y, ground(p.x + o.x, p.y + o.y, _plan_h(p) if jr != STREET_R else -0.4))
		junctions.append({"p": p, "y": y + LIFT, "arms": [], "r": jr, "round": jr == ROUND_R, "street": jr == STREET_R})
		if jr == ROUND_R:
			rounds.append({"p": p, "y": y + LIFT})
	for c in data.get("circles", []):
		var cp := Vector2(float(c[0]), float(c[1]))
		var cy := -INF
		for k in 9:
			var o2 := Vector2.ZERO if k == 0 else Vector2(CIRCLE_R * 0.9, 0).rotated(TAU * k / 8.0)
			cy = maxf(cy, ground(cp.x + o2.x, cp.y + o2.y, _plan_h(cp)))
		junctions.append({"p": cp, "y": cy + LIFT, "arms": [], "r": CIRCLE_R, "circle": true, "round": false, "street": false})
	# dry grass has no gloss: without this, whole fields turned white when you looked towards a low sun
	for mi in terrain.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var gm: Material = (mi as MeshInstance3D).get_active_material(s)
			if gm is BaseMaterial3D:
				gm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for nm in data.roads:
		_road(String(nm), data.roads[nm], TOWN.has(String(nm)))
	for nm in data.get("streets", {}):
		var a := Vector2(float(data.streets[nm][0][0]), float(data.streets[nm][0][1]))
		var b := Vector2(float(data.streets[nm][1][0]), float(data.streets[nm][1][1]))
		var pts: Array = []
		var n := roundi(a.distance_to(b) / 2.0)
		for i in n + 1:
			var q := a.lerp(b, float(i) / n)
			pts.append([q.x, q.y])
		_road(String(nm), {"pts": pts, "near": -0.4}, true, true)
	for j in junctions:
		if j.get("circle", false):
			_circle(j)
		elif j.round:
			_round(j)
		else:
			_corner(j)
	_find_dips()
	for r in _runs:
		_strip(r)
	_runs.clear()
	_commit_cells()
	print("[roadnet] %d roads, %d junctions, %d bridges %s" % [built, junctions.size(), bridges.size(), str(bridges.map(func(b): return [b.road, Vector2(b.from.x, b.from.z).round()]))])


## The ground under (x, z): the terrain chunk (grass, pads, the wooden bridges), or a flat paved surface that sits
## just on top of it (a plaza, a car park) so the road meets it instead of disappearing under it.
## `near` = roughly how high the ground is (from the plan), so lamp arms, signs and roofs above the road are never taken for it.
func ground(x: float, z: float, near := NAN) -> float:
	var from := Vector3(x, 160.0 if is_nan(near) else near + 0.9, z)
	var to := Vector3(x, -40.0, z)
	var ex: Array = []
	var first := NAN
	for i in 8:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1, ex)
		var h := _space.intersect_ray(q)
		if h.is_empty():
			break
		var y: float = h.position.y
		if is_nan(first) and (h.normal as Vector3).y > 0.9:
			first = y
		if terrain.is_ancestor_of(h.collider):
			if not is_nan(first) and first > y and first - y < 0.35:
				return first
			return y
		ex.append(h.rid)
	return 0.0 if is_nan(first) else first


## the planned road height nearest to p
func _plan_h(p: Vector2) -> float:
	var best := INF
	var y := NAN
	for nm in data.roads:
		var r: Dictionary = data.roads[nm]
		for i in r.pts.size():
			var d := p.distance_squared_to(Vector2(float(r.pts[i][0]), float(r.pts[i][1])))
			if d < best:
				best = d
				y = float(r.h[i])
	return y


## where Mini Town's streets cross each other
func _street_crossings() -> Array:
	var out: Array = []
	var S: Dictionary = data.get("streets", {})
	for a in S:
		for b in S:
			if not (String(a).begins_with("ave") and String(b).begins_with("str")):
				continue
			var x := float(S[a][0][0])
			var z := float(S[b][0][1])
			if z >= float(S[a][0][1]) - 0.1 and z <= float(S[a][1][1]) + 0.1 and x >= float(S[b][0][0]) - 0.1 and x <= float(S[b][1][0]) + 0.1:
				out.append(Vector2(x, z))
	return out


func _road(nm: String, r: Dictionary, town := false, street := false) -> void:
	var raw: Array = r.pts
	var n := raw.size()
	if n < 2:
		return
	var P: Array = []
	for q in raw:
		P.append(Vector2(float(q[0]), float(q[1])))
	var loop: bool = r.get("loop", false)
	# tangents / sideways normals
	var T: Array = []
	for i in n:
		var a: Vector2 = P[(i - 1 + n) % n] if (loop or i > 0) else P[i]
		var b: Vector2 = P[(i + 1) % n] if (loop or i < n - 1) else P[i]
		T.append((b - a).normalized())
	# heights: highest ground across the road, then smoothed without ever going below it
	var raw_h := PackedFloat32Array()
	raw_h.resize(n)
	for i in n:
		var side := Vector2(-T[i].y, T[i].x)
		var y := -INF
		for o in [-halfW, -halfW * 0.5, 0.0, halfW * 0.5, halfW]:
			var s: Vector2 = P[i] + side * o
			y = maxf(y, ground(s.x, s.y, float(r.h[i]) if r.has("h") else float(r.get("near", NAN))))
		raw_h[i] = y + LIFT
	var H := raw_h.duplicate()
	for pass_i in 3:
		var nh := H.duplicate()
		for i in n:
			var s := 0.0
			var c := 0
			for k in range(-2, 3):
				var j := i + k
				if loop:
					j = (j + n) % n
				elif j < 0 or j >= n:
					continue
				s += H[j]
				c += 1
			nh[i] = maxf(s / c, raw_h[i])
		H = nh
	# where this road crosses or runs into one already laid, take that road's height (no step where they meet)
	for i in n:
		var best := INF
		var by := 0.0
		var cell := Vector2i(floori(P[i].x / 4.0), floori(P[i].y / 4.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for e in _done.get(cell + Vector2i(dx, dz), []):
					var dd: float = (e[0] as Vector2).distance_to(P[i])
					if dd < best:
						best = dd
						by = e[1]
		if best < halfW * 2.0:
			H[i] = lerpf(by, H[i], clampf((best - halfW * 0.8) / (halfW * 1.2), 0.0, 1.0))
	if street:
		for i in n:
			H[i] = raw_h[i]
	# ease into the junction plazas; no paint inside them
	var paint := PackedFloat32Array()
	paint.resize(n)
	var hide := PackedByteArray()
	hide.resize(n)
	for i in n:
		paint[i] = 1.0
		for j in junctions:
			var d: float = (P[i] as Vector2).distance_to(j.p)
			var reach: float = float(j.r) + 5.0
			if d < reach:
				var k := smoothstep(reach, float(j.r) * 0.8, d)
				H[i] = lerpf(H[i], maxf(j.y, raw_h[i]), k)
				paint[i] = minf(paint[i], smoothstep(j.r - 0.4, j.r - 0.1, d))
			if d < j.r:
				hide[i] = 1
	var mouths: Array = []                                   # [sample, +1 when the junction lies ahead, has a crossing]
	# the arms: the first visible sample on each side of a junction; the corner is built onto exactly that edge
	for j in junctions:
		for i in range(0, n - 1):
			if hide[i] != hide[i + 1] and ((P[i] as Vector2).distance_to(j.p) < j.r) != ((P[i + 1] as Vector2).distance_to(j.p) < j.r):
				var o: int = i if hide[i] == 0 else i + 1
				var out: Vector2 = T[o] if o == i + 1 else -T[o]
				j.arms.append({"p": P[o], "out": out, "y": o, "road": nm, "town": town})
				mouths.append([o, 1.0 if o == i else -1.0, town and (j.street or j.round or j.r == J_R)])
	# bridges: wherever the road really crosses water (the stream moved since the web placed its bridges, so the old
	# baked bridges stood on the grass next to it; world_import.gd drops them). The deck arcs over the water.
	var wet := PackedByteArray()
	wet.resize(n)
	var wy := PackedFloat32Array()
	wy.resize(n)
	for i in n:
		var side := Vector2(-T[i].y, T[i].x)
		wy[i] = NAN
		for o in [0.0, -halfW * 0.8, halfW * 0.8]:
			var s2: Vector2 = P[i] + side * o
			var w := water_at(s2.x, s2.y)
			if not is_nan(w) and w > ground(s2.x, s2.y) - 0.1:
				wet[i] = 1
				wy[i] = w if is_nan(wy[i]) else maxf(wy[i], w)
	var wi := 0
	while wi < n:
		if wet[wi] == 0:
			wi += 1
			continue
		var k := wi
		var top: float = wy[wi]
		while k + 1 < n and wet[k + 1] == 1:
			k += 1
			top = maxf(top, wy[k])
		if k - wi <= 20:
			var i0 := maxi(0, wi - 2)
			var i1 := mini(n - 1, k + 2)
			for q in range(i0 + 1, i1):
				hide[q] = 2
			var deck_y := _bridge(nm, P.slice(i0, i1 + 1), T.slice(i0, i1 + 1), H[i0], H[i1], top)
			for q in deck_y.size():
				H[i0 + q] = deck_y[q]                   # cars drive over the deck
		wi = k + 1
	for j in junctions:
		for arm in j.arms:
			if arm.road == nm and arm.y is int:
				arm.y = H[arm.y]
	(streets if street else paths)[nm] = {"P": P, "H": H, "loop": loop}
	for i in n:
		var cell := Vector2i(floori(P[i].x / 4.0), floori(P[i].y / 4.0))
		if not _done.has(cell):
			_done[cell] = []
		_done[cell].append([P[i], H[i], nm])
	# build runs of visible samples
	var S := PackedFloat32Array()                            # metres along
	S.resize(n)
	for i in range(1, n):
		S[i] = S[i - 1] + (P[i] as Vector2).distance_to(P[i - 1])
	var zeb := PackedVector2Array()                          # metres to the nearest crossing, and on which side it lies
	zeb.resize(n)
	for i in n:
		zeb[i] = Vector2(99, 1)
		var best := 1e9
		for m in mouths:
			var d := absf(S[i] - S[m[0]])
			if d < best:
				best = d
				zeb[i] = Vector2(d if m[2] else 99.0, m[1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := SurfaceTool.new()
	col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var run := [[], []]
	for i in n:
		var next := i < n - 1 and hide[i] == 0 and hide[i + 1] == 0
		if hide[i] == 0:
			var nn := Vector2(-T[i].y, T[i].x)
			for s in 2:
				var sd := 1.0 if s == 1 else -1.0
				run[s].append([Vector3(P[i].x + nn.x * halfW * sd, H[i], P[i].y + nn.y * halfW * sd), nn * sd, 1.0 if town and zeb[i].x < 2.6 else 0.0, S[i]])
		if next:
			_quad(st, col, P[i], P[i + 1], T[i], T[i + 1], H[i], H[i + 1], S[i], S[i + 1], paint[i], paint[i + 1], zeb[i], zeb[i + 1])
			any = true
		else:
			for s in 2:
				if run[s].size() > 1:
					_runs.append({"pts": run[s], "town": town, "w": PAVE_STREET if street else PAVE, "road": nm, "corner": false})
				run[s] = []
	if any:
		_add(st, col, "road_" + nm)


func _quad(st: SurfaceTool, col: SurfaceTool, a: Vector2, b: Vector2, ta: Vector2, tb: Vector2, ya: float, yb: float, va: float, vb: float, pa: float, pb: float, za: Vector2, zb: Vector2) -> void:
	var na := Vector2(-ta.y, ta.x)
	var nb := Vector2(-tb.y, tb.x)
	if za.y != zb.y:                                          # halfway between two crossings
		zb = Vector2(minf(za.x + 2.0, 99.0), za.y)
	var al := Vector3(a.x - na.x * halfW, ya, a.y - na.y * halfW)
	var ar := Vector3(a.x + na.x * halfW, ya, a.y + na.y * halfW)
	var bl := Vector3(b.x - nb.x * halfW, yb, b.y - nb.y * halfW)
	var br := Vector3(b.x + nb.x * halfW, yb, b.y + nb.y * halfW)
	var ca := Color(pa, 0, 0)
	var cb := Color(pb, 0, 0)
	# four triangles round the middle, so the lines stay straight in a bend
	var m := (al + ar + bl + br) * 0.25
	var um := Vector2(0, (va + vb) * 0.5)
	var zm := (za + zb) * 0.5
	var cm := Color((pa + pb) * 0.5, 0, 0)
	for f in [[al, ar, Vector2(-1, va), Vector2(1, va), ca, ca, za, za], [ar, br, Vector2(1, va), Vector2(1, vb), ca, cb, za, zb],
			[br, bl, Vector2(1, vb), Vector2(-1, vb), cb, cb, zb, zb], [bl, al, Vector2(-1, vb), Vector2(-1, va), cb, ca, zb, za]]:
		_tri(st, [m, f[0], f[1]], [um, f[2], f[3]], [cm, f[4], f[5]], [zm, f[6], f[7]])
	for v in [al, bl, br, al, br, ar]:
		col.add_vertex(v)


func _tri(st: SurfaceTool, v: Array, uv: Array, c: Array, uv2 := []) -> void:
	# make sure the face points up/out (winding seen from above): Godot front faces are clockwise
	var nrm := ((v[1] as Vector3) - (v[0] as Vector3)).cross((v[2] as Vector3) - (v[0] as Vector3))
	var order := [0, 1, 2] if nrm.y <= 0.0 or absf(nrm.y) < 1e-6 else [0, 2, 1]
	for k in order:
		st.set_color(c[k])
		st.set_uv(uv[k])
		if not uv2.is_empty():
			st.set_uv2(uv2[k])
		st.add_vertex(v[k])


func water_at(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 160.0, z), Vector3(x, -40.0, z), WATER_LAYER)
	q.collide_with_areas = true
	var h := _space.intersect_ray(q)
	if h.is_empty():
		return NAN
	var mi: Node = (h.collider as Node).get_parent()      # swim_<name> body under the water mesh
	var nm := String(mi.name) if mi else ""
	if not (nm.contains("stream") or nm.contains("lake") or nm.contains("sea") or nm.contains("river")):
		return NAN                                         # pools and fountains are not crossed by roads
	return float(h.position.y)


## A wooden road bridge: plank deck arched over the water, a beam under each edge, posts and a hand rail both sides.
func _bridge(nm: String, P: Array, T: Array, ya: float, yb: float, water_y: float) -> PackedFloat32Array:
	var n := P.size()
	var rise := maxf(0.5, water_y + 0.7 - (ya + yb) * 0.5)
	var Y := PackedFloat32Array()
	Y.resize(n)
	for i in n:
		var t := float(i) / float(n - 1)
		Y[i] = lerpf(ya, yb, t) + rise * 4.0 * t * (1.0 - t)
	var d := (P[n - 1] as Vector2) - (P[0] as Vector2)
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := SurfaceTool.new()
	col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := halfW + 0.15
	var white := Color(0, 0, 0)
	for i in n - 1:
		var a: Vector2 = P[i]
		var b: Vector2 = P[i + 1]
		var na := Vector2(-T[i].y, T[i].x)
		var nb := Vector2(-T[i + 1].y, T[i + 1].x)
		var al := Vector3(a.x - na.x * w, Y[i], a.y - na.y * w)
		var ar := Vector3(a.x + na.x * w, Y[i], a.y + na.y * w)
		var bl := Vector3(b.x - nb.x * w, Y[i + 1], b.y - nb.y * w)
		var br := Vector3(b.x + nb.x * w, Y[i + 1], b.y + nb.y * w)
		var dn := Vector3.DOWN * 0.45
		for f in [[al, bl, br], [al, br, ar], [al, al + dn, bl + dn], [al, bl + dn, bl], [ar, br, br + dn], [ar, br + dn, ar + dn], [al + dn, br + dn, bl + dn], [al + dn, ar + dn, br + dn]]:
			_tri(deck, f, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [white, white, white])
		for v in [al, bl, br, al, br, ar]:
			col.add_vertex(v)
	# posts + hand rails (solid, so nobody walks off the side)
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "rails"
	for side in [-1.0, 1.0]:
		for i in n:
			var c: Vector2 = P[i]
			var nn := Vector2(-T[i].y, T[i].x)
			var at := Vector3(c.x + nn.x * w * side, Y[i], c.y + nn.y * w * side)
			_box(rails, at + Vector3(0, 0.5, 0), Vector3(0.14, 1.0, 0.14), atan2(T[i].x, T[i].y))
			if i < n - 1:
				var c2: Vector2 = P[i + 1]
				var n2 := Vector2(-T[i + 1].y, T[i + 1].x)
				var at2 := Vector3(c2.x + n2.x * w * side, Y[i + 1], c2.y + n2.y * w * side)
				var mid := (at + at2) * 0.5 + Vector3(0, 0.95, 0)
				var seg := at2 - at
				_box(rails, mid, Vector3(0.1, 0.09, seg.length() + 0.12), atan2(seg.x, seg.z), -atan2(seg.y, Vector2(seg.x, seg.z).length()))
				var cs := CollisionShape3D.new()
				var bx := BoxShape3D.new()
				bx.size = Vector3(0.18, 1.1, seg.length())
				cs.shape = bx
				cs.transform = Transform3D(Basis(Vector3.UP, atan2(seg.x, seg.z)), (at + at2) * 0.5 + Vector3(0, 0.55, 0))
				body.add_child(cs)
	var wm: ShaderMaterial = wood if absf(d.x) > absf(d.y) else wood_z
	var mi := MeshInstance3D.new()
	mi.name = "bridge_" + nm
	deck.generate_normals()
	mi.mesh = deck.commit()
	rails.generate_normals()
	rails.commit(mi.mesh)
	mi.material_override = wm
	mi.add_to_group("roadnet_bridge", true)
	add_child(mi)
	var cm := col.commit()
	var dbody := StaticBody3D.new()
	var dcs := CollisionShape3D.new()
	dcs.shape = cm.create_trimesh_shape()
	dbody.add_child(dcs)
	mi.add_child(dbody)
	mi.add_child(body)
	bridges.append({"road": nm, "from": Vector3(P[0].x, ya, P[0].y), "to": Vector3(P[n - 1].x, yb, P[n - 1].y), "water_y": water_y})
	return Y


func _box(st: SurfaceTool, c: Vector3, size: Vector3, yaw: float, pitch := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var h := size * 0.5
	var corners: Array = []
	for k in 8:
		corners.append(c + b * Vector3(h.x * (1 if k & 1 else -1), h.y * (1 if k & 2 else -1), h.z * (1 if k & 4 else -1)))
	var black := Color(0, 0, 0)
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		var q: Array = f
		_tri(st, [corners[q[0]], corners[q[1]], corners[q[2]]], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [black, black, black])
		_tri(st, [corners[q[0]], corners[q[2]], corners[q[3]]], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [black, black, black])


## A junction: one flat piece whose outline runs along the end of every arm and rounds the corner to the next arm; the
## kerb, the footpath and the white edge line follow the same outline.
func _corner(j: Dictionary) -> void:
	var arms: Array = _sorted_arms(j)
	if arms.is_empty():
		return
	var E: Array = []                                         # for each arm: the edge from it to the next one
	for i in arms.size():
		var a: Dictionary = arms[i]
		var b: Dictionary = arms[(i + 1) % arms.size()]
		var p1: Vector2 = a.p + Vector2(-a.out.y, a.out.x) * halfW
		var q0: Vector2 = b.p - Vector2(-b.out.y, b.out.x) * halfW
		var line: Array = []
		if arms.size() == 1:                                   # a road that simply ends: a round end
			var sweep: float = TAU - absf((q0 - j.p).angle_to(p1 - j.p))
			for k in 17:
				var e: Vector2 = (j.p as Vector2) + (p1 - j.p).rotated(sweep * k / 16.0) * lerpf(1.0, 0.75, sin(PI * k / 16.0))
				line.append(Vector3(e.x, lerpf(a.y, b.y, k / 16.0), e.y))
			E.append(line)
			continue
		var cross: float = a.out.cross(b.out)
		var ctrl := (p1 + q0) * 0.5
		if absf(cross) > 0.2:
			var t: float = (q0 - p1).cross(b.out) / (-(a.out as Vector2)).cross(b.out)
			if t > 0.0 and t < 16.0:
				ctrl = p1 - a.out * t
		for k in 13:
			var u := k / 12.0
			var e := p1.lerp(ctrl, u).lerp(ctrl.lerp(q0, u), u)
			line.append(Vector3(e.x, lerpf(a.y, b.y, u), e.y))
		E.append(line)
	_plate(j, arms, E, "junction", false)


func _sorted_arms(j: Dictionary) -> Array:
	var arms: Array = j.arms
	arms.sort_custom(func(a, b): return (a.p - j.p).angle() < (b.p - j.p).angle())
	return arms


## A roundabout: the arms open out into a ring round the planted island (road_kit.glb roundabout_island).
func _round(j: Dictionary) -> void:
	var arms: Array = _sorted_arms(j)
	if arms.size() < 2:
		return _corner(j)
	var E: Array = []
	for i in arms.size():
		var a: Dictionary = arms[i]
		var b: Dictionary = arms[(i + 1) % arms.size()]
		var p1: Vector2 = a.p + Vector2(-a.out.y, a.out.x) * halfW
		var q0: Vector2 = b.p - Vector2(-b.out.y, b.out.x) * halfW
		var a0: float = (p1 - j.p).angle() + 0.34
		var sweep := fposmod((q0 - j.p).angle() - 0.34 - a0, TAU)
		var pts: Array = [p1, p1 - a.out * 1.6]
		if sweep < 5.0:
			var m := maxi(2, int(sweep / 0.16))
			for k in m + 1:
				pts.append((j.p as Vector2) + Vector2(ROUND_RING, 0).rotated(a0 + sweep * k / m))
		else:                                                   # two arms close together
			pts.append((j.p as Vector2) + ((p1 + q0) * 0.5 - j.p).normalized() * (ROUND_RING + 1.5))
		pts.append(q0 - b.out * 1.6)
		pts.append(q0)
		for pass_i in 3:                                        # round off the corners
			var sm: Array = [pts[0]]
			for k in pts.size() - 1:
				sm.append((pts[k] as Vector2).lerp(pts[k + 1], 0.25))
				sm.append((pts[k] as Vector2).lerp(pts[k + 1], 0.75))
			sm.append(pts[-1])
			pts = sm
		var line: Array = []
		var last := Vector2.INF
		for k in pts.size():
			if (pts[k] as Vector2).distance_to(last) < 0.45 and k < pts.size() - 1:
				continue
			last = pts[k]
			line.append(Vector3(last.x, 0, last.y))
		for k in line.size():
			line[k].y = lerpf(lerpf(a.y, j.y, minf(1.0, k / 4.0)), b.y, clampf((k - line.size() + 5) / 4.0, 0.0, 1.0))
		E.append(line)
	_plate(j, arms, E, "roundabout", true)


## A turning circle at the end of a drive, round a planted island.
func _circle(j: Dictionary) -> void:
	rounds.append({"p": j.p, "y": j.y, "end": true})
	j.r = ROUND_RING - 0.8
	var arm: Dictionary = j.arms[0]
	var p1: Vector2 = arm.p + Vector2(-arm.out.y, arm.out.x) * halfW
	var q0: Vector2 = arm.p - Vector2(-arm.out.y, arm.out.x) * halfW
	var line: Array = [Vector3(p1.x, arm.y, p1.y)]
	var a0: float = (p1 - j.p).angle() + 0.12
	var sweep := fposmod((q0 - j.p).angle() - 0.12 - a0, TAU)
	for k in 37:
		var e: Vector2 = (j.p as Vector2) + Vector2(j.r, 0).rotated(a0 + sweep * k / 36.0)
		line.append(Vector3(e.x, j.y, e.y))
	line.append(Vector3(q0.x, arm.y, q0.y))
	_plate(j, [arm], [line], "roundabout", true)


## The tarmac of a junction inside its edges E, the edge line, the collision, and the sides handed on to _strip().
func _plate(j: Dictionary, arms: Array, E: Array, nm: String, round_: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := SurfaceTool.new()
	col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(j.p.x, j.y, j.p.y)
	var none := Color(0, 0, 1 if round_ else 0)
	var far := Vector2(99, 1)
	var uvof := func(v: Vector3) -> Vector2: return Vector2(v.x - c.x, v.z - c.z) if round_ else Vector2.ZERO
	var ring: Array = []
	for i in E.size():
		var line: Array = E[i]
		var N := _normals(line)
		var inner: Array = []
		for k in line.size():
			inner.append(line[k] - Vector3(N[k].x, 0, N[k].y) * 0.6)
		var L := 0.0
		for k in line.size() - 1:
			var d: float = line[k].distance_to(line[k + 1])
			var u := 1.0 - 0.6 / halfW
			var on := Color(1, 0, 0)
			_tri(st, [line[k], line[k + 1], inner[k + 1]], [Vector2(1, L), Vector2(1, L + d), Vector2(u, L + d)], [on, on, on], [far, far, far])
			_tri(st, [line[k], inner[k + 1], inner[k]], [Vector2(1, L), Vector2(u, L + d), Vector2(u, L)], [on, on, on], [far, far, far])
			for v in [line[k], line[k + 1], inner[k + 1], line[k], inner[k + 1], inner[k]]:
				col.add_vertex(v)
			L += d
		ring.append_array(inner)
		# the sides
		var a: Dictionary = arms[i]
		var b: Dictionary = arms[(i + 1) % arms.size()]
		var pts: Array = []
		var s := 0.0
		for k in line.size():
			if k > 0:
				s += line[k].distance_to(line[k - 1])
			pts.append([line[k], N[k], 0.0, s])
		var w := PAVE_STREET if j.get("street", false) else PAVE
		if a.town and arms.size() > 1:
			pts[0][2] = 1.0
			pts[1][2] = 0.6
		if b.town and arms.size() > 1:
			pts[-1][2] = 1.0
			pts[-2][2] = 0.6
		if a.town == b.town:
			_runs.append({"pts": pts, "town": a.town, "w": w, "road": "", "corner": true, "j": j})
		else:                                                     # the footpath ends here, the soil begins
			var h := pts.size() / 2
			_runs.append({"pts": pts.slice(0, h + 1), "town": a.town, "w": w, "road": "", "corner": true, "j": j})
			_runs.append({"pts": pts.slice(h), "town": b.town, "w": w, "road": "", "corner": true, "j": j})
	for i in ring.size():
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % ring.size()]
		if p0.distance_to(p1) < 0.01:
			continue
		_tri(st, [c, p0, p1], [Vector2.ZERO, uvof.call(p0), uvof.call(p1)], [none, none, none], [far, far, far])
		for v in [c, p0, p1]:
			col.add_vertex(v)
	_add(st, col, nm)


## outward directions along an edge that goes round its junction by rising angle
func _normals(line: Array) -> Array:
	var out: Array = []
	for k in line.size():
		var a: Vector3 = line[maxi(0, k - 1)]
		var b: Vector3 = line[mini(line.size() - 1, k + 1)]
		var t := Vector2(b.x - a.x, b.z - a.z).normalized()
		out.append(Vector2(t.y, -t.x))
	return out


# ------------------------------------------------------------------------------------------------ the sides
## Lowered kerbs: at every garden gate and villa drive.
func _find_dips() -> void:
	var at: Array = []
	var f := FileAccess.open("res://data/homes.json", FileAccess.READ)
	if f:
		var moves := {}
		for mv in data.moves:
			moves[mv.id] = mv
		for h in JSON.parse_string(f.get_as_text()).homes:
			var q := Vector2(float(h.door.x), float(h.door.z))
			if moves.has(h.id):                                   # like homes.gd
				var mv: Dictionary = moves[h.id]
				q = (q - Vector2(float(mv.ox), float(mv.oz))).rotated(-(float(mv.rot) - float(mv.orot))) + Vector2(float(mv.x), float(mv.z))
			at.append(q)
	for l in data.lots:
		var yaw := float(l.yaw)
		for s in [-1.0, 1.0]:
			at.append(Vector2(float(l.x), float(l.z)) + Vector2(sin(yaw), cos(yaw)) * 21.0 + Vector2(cos(yaw), -sin(yaw)) * 11.5 * s)
	for p in at:
		var best := 9.0
		var hit = null
		for r in _runs:
			if not r.town or r.corner:
				continue
			for q in r.pts:
				var d := Vector2(q[0].x, q[0].z).distance_to(p)
				if d < best and (p - Vector2(q[0].x, q[0].z)).dot(q[1]) > 0.0:
					best = d
					hit = q
		if hit != null and hit[2] == 0.0:
			hit[2] = 0.99                                         # lowered, but no blister paving


## Does another road, a junction or the stadium's forecourt already cover this spot?
func _taken(p: Vector2, r: Dictionary) -> bool:
	var fc: Dictionary = data.get("forecourt", {})
	if not fc.is_empty() and absf(p.x - float(fc.x)) < float(fc.hx) and absf(p.y - float(fc.z)) < float(fc.hz):
		return true
	var cell := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for e in _done.get(cell + Vector2i(dx, dz), []):
				if e[2] != r.road and (e[0] as Vector2).distance_to(p) < halfW + 0.5:
					if not r.corner:
						return true
					var ang := false                                  # a corner touches its own arms: only the ones beyond its mouths count
					for a in r.j.arms:
						ang = ang or a.road == e[2]
					if not ang:
						return true
	if not r.corner:
		for j in junctions:
			if p.distance_to(j.p) < (ROUND_RING + 0.4 if j.get("round", false) else halfW + 1.0):
				return true
	return false


## Sweeps the cross-section along one edge. pts: [[edge point, outward, lowered 0..1, metres], ...]
func _strip(r: Dictionary) -> void:
	var part: Array = []
	for q in r.pts:
		var p := Vector2(q[0].x, q[0].z) + (q[1] as Vector2) * 1.2
		if _taken(p, r):
			_sweep(part, r)
			part = []
		else:
			part.append(q)
	_sweep(part, r)


func _sweep(pts: Array, r: Dictionary) -> void:
	var n := pts.size()
	if n < 2:
		return
	var town: bool = r.town
	var W: float = r.w if town else SOIL
	# a tight inside corner has no room for the whole width: squeeze it there
	var lim := PackedFloat32Array()
	lim.resize(n)
	lim.fill(1.0)
	for i in range(0, n - 1):
		var e := Vector2(pts[i + 1][0].x - pts[i][0].x, pts[i + 1][0].z - pts[i][0].z)
		var bend: float = (pts[i][1] as Vector2).angle_to(pts[i + 1][1])
		var turn: float = (pts[i + 1][1] - pts[i][1]).dot(e.normalized())
		if turn < -1e-4:
			var rad := e.length() / absf(bend)
			for k in range(maxi(0, i - 2), mini(n, i + 4)):
				lim[k] = minf(lim[k], clampf(rad * 0.88 / W, 0.12, 1.0))
	var mid: Vector3 = pts[n / 2][0]
	var A := _cell(mid)
	# rows of the cross-section: [metres out, height, height when lowered, surface]; the surface is that of the band up to the next row
	var rows: Array
	if town:
		rows = [[0.0, 0.0, 0.0, "kerb"], [0.24, -0.025, -0.02, "kerb"], [0.26, 0.105, 0.005, "kerb"], [0.29, 0.125, 0.012, "kerb"], [0.42, 0.13, 0.018, "paving"],
			[1.05, 0.137, 0.137, "paving"], [W - 0.1, 0.15, 0.15, "kerb"], [W, 0.15, 0.15, "skirt"], [W, -0.45, -0.45, ""]]
	else:
		rows = [[-0.02, -0.004, 0, "soil"], [0.45, -0.02, 0, "soil"], [W, NAN, 0, ""]]
	var V: Array = []                                          # V[row][i]
	for q in rows:
		V.append(PackedVector3Array())
	for i in n:
		var e: Vector3 = pts[i][0]
		var o: Vector2 = pts[i][1]
		var dip: float = pts[i][2]
		var far := Vector2(e.x, e.z) + o * W * lim[i]
		var g := ground(far.x, far.y, e.y + 0.1)
		var lift := clampf(g + 0.05 - (e.y + 0.15), 0.0, 0.45) if town else 0.0      # the ground beside it is higher: the path leans up
		for k in rows.size():
			var d: float = rows[k][0]
			if d > 0.5:
				d *= lim[i]
				if town:
					d = maxf(d, 0.43 + 0.01 * k)
			var y: float
			if is_nan(rows[k][1]):
				y = clampf(g + 0.035, e.y - 0.7, e.y + 0.3)
			else:
				y = e.y + lerpf(rows[k][1], rows[k][2], ceilf(dip) if dip >= 0.99 else dip) + lift * smoothstep(0.42, W, d)
			V[k].append(Vector3(e.x + o.x * d, y, e.z + o.y * d))
	for k in rows.size() - 1:
		var surf: String = rows[k][3]
		var st: SurfaceTool = A["kerb" if surf == "skirt" else surf]
		var u0: float = rows[k][0]
		var u1: float = rows[k + 1][0] if surf != "skirt" else u0 + 0.6
		for i in n - 1:
			var tac := surf == "paving" and k == 4 and float(pts[i][2]) == 1.0 and float(pts[i + 1][2]) == 1.0
			var c0 := Color(1, 1 if tac else 0, 0, 1.0 if surf != "soil" or k == 0 else 0.62)
			var c1 := Color(1, 1 if tac else 0, 0, 1.0 if surf != "soil" else (0.62 if k == 0 else 0.0))
			_face(st, [V[k][i], V[k + 1][i], V[k + 1][i + 1], V[k][i + 1]], pts[i][1], pts[i + 1][1],
				[Vector2(u0, pts[i][3]), Vector2(u1, pts[i][3]), Vector2(u1, pts[i + 1][3]), Vector2(u0, pts[i + 1][3])], [c0, c1, c1, c0])
	# the ends, where the footpath stops
	if town:
		for i in [0, n - 1]:
			if r.corner and i == 0 and pts[0] == r.pts[0] or r.corner and i == n - 1 and pts[-1] == r.pts[-1]:
				continue                                             # it goes on along the arm
			for k in range(2, rows.size() - 2):
				var lo0: Vector3 = V[k][i]
				var lo1: Vector3 = V[k + 1][i]
				var out2 := Vector2(pts[0][0].x - pts[1][0].x, pts[0][0].z - pts[1][0].z) if i == 0 else Vector2(pts[-1][0].x - pts[-2][0].x, pts[-1][0].z - pts[-2][0].z)
				var base: float = pts[i][0].y - 0.4
				_face(A.kerb, [lo0, lo1, Vector3(lo1.x, base, lo1.z), Vector3(lo0.x, base, lo0.z)], out2.normalized(), out2.normalized(),
					[Vector2(rows[k][0], 0.2), Vector2(rows[k + 1][0], 0.2), Vector2(rows[k + 1][0], 0.7), Vector2(rows[k][0], 0.7)], [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE], true)
	# what you walk on: a ramp over the kerb, the path, a ramp down on the far side
	var W0: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in n:
		var o3 := Vector3(pts[i][1].x, 0, pts[i][1].y)
		W0[0].append(pts[i][0])
		if town:
			W0[1].append(V[4][i])
			W0[2].append(V[7][i])
			W0[3].append(V[7][i] + o3 * 0.5 - Vector3(0, 0.5, 0))
		else:
			W0[1].append(V[1][i])
			W0[2].append(V[2][i])
			W0[3].append(V[2][i] + o3 * 0.3 - Vector3(0, 0.3, 0))
	for k in 3:
		for i in n - 1:
			A.col.append_array(PackedVector3Array([W0[k][i], W0[k + 1][i], W0[k + 1][i + 1], W0[k][i], W0[k + 1][i + 1], W0[k][i + 1]]))   # never "(A.col as ...)": that fills a copy, and until 2026-12-24 no footpath was solid
	var line: Array = []
	var nor: Array = []
	var dips: Array = []
	for q in pts:
		line.append(q[0])
		nor.append(q[1])
		dips.append(q[2])
	edges.append({"P": line, "N": nor, "dip": dips, "town": town, "w": W, "road": r.road, "corner": r.corner, "top": V[4] if town else V[2]})


func _cell(p: Vector3) -> Dictionary:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	if not _acc.has(c):
		var d := {"col": PackedVector3Array()}
		for k in ["paving", "kerb", "soil"]:
			d[k] = SurfaceTool.new()
			d[k].begin(Mesh.PRIMITIVE_TRIANGLES)
		_acc[c] = d
	return _acc[c]


## One quad v0 v1 (outwards) v2 v3 (and one step along). Normals follow the bend, so a round kerb is round.
func _face(st: SurfaceTool, v: Array, o0: Vector2, o1: Vector2, uv: Array, c: Array, flat := false) -> void:
	var v0: Vector3 = v[0]
	var v1: Vector3 = v[1]
	var v2: Vector3 = v[2]
	var v3: Vector3 = v[3]
	var fn: Vector3 = (v2 - v0).cross(v3 - v1)                    # of the two diagonals
	if fn.length_squared() < 1e-10:
		return
	fn = fn.normalized()
	var facing := Vector3(o0.x, 0, o0.y)                       # away from the road
	var up: bool = fn.y > 0.02 or (absf(fn.y) <= 0.02 and fn.dot(facing) > 0.0)
	var order := [0, 1, 2, 0, 2, 3]
	if up:
		order = [0, 2, 1, 0, 3, 2]                                # Godot's front faces are clockwise
	else:
		fn = -fn
	var ns: Array = [fn, fn, fn, fn]
	if not flat:
		var h := Vector2(fn.x, fn.z).length() * (1.0 if Vector2(fn.x, fn.z).dot(o0) > 0.0 else -1.0)
		var n0 := Vector3(o0.x * h, fn.y, o0.y * h).normalized()
		var n1 := Vector3(o1.x * h, fn.y, o1.y * h).normalized()
		ns = [n0, n0, n1, n1]
	for k in order:
		var nn: Vector3 = ns[k]
		var along: Vector3 = Vector3(-o0.y, 0, o0.x) if k < 2 else Vector3(-o1.y, 0, o1.x)
		var tan := along.cross(nn).normalized()
		if tan.dot(facing) < 0.0:
			tan = -tan
		st.set_normal(nn)
		st.set_tangent(Plane(tan, 1.0 if nn.cross(tan).dot(v3 - v0) < 0.0 else -1.0))
		st.set_uv(uv[k])
		st.set_color(c[k])
		st.add_vertex(v[k])


func _commit_cells() -> void:
	for c in _acc:
		var A: Dictionary = _acc[c]
		for k in ["paving", "kerb", "soil"]:
			var mesh: ArrayMesh = (A[k] as SurfaceTool).commit()
			if mesh.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d_%d" % [k, c.x, c.y]
			mi.mesh = mesh
			mi.material_override = _side_mats[k]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_to_group("roadnet", true)
			add_child(mi)
		if (A.col as PackedVector3Array).is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(A.col)
		shape.backface_collision = true
		var body := StaticBody3D.new()
		body.name = "sides_%d_%d" % [c.x, c.y]
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)
	_acc.clear()


## The kerb nearest to p: {at: on the footpath/shoulder `off` metres from the tarmac, out: away from the road, d}. {} = no road within reach.
func kerb_at(p: Vector2, off: float, reach := 12.0) -> Dictionary:
	var best := reach
	var out := {}
	for e in edges:
		if e.corner:
			continue
		var P: Array = e.P
		if Vector2(P[0].x, P[0].z).distance_to(p) > reach + P.size() * 2.4:
			continue
		for i in P.size() - 1:
			var a := Vector2(P[i].x, P[i].z)
			var b := Vector2(P[i + 1].x, P[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := q.distance_to(p)
			if d < best:
				best = d
				var t := q.distance_to(a) / maxf(0.01, a.distance_to(b))
				var o: Vector2 = (e.N[i] as Vector2).lerp(e.N[i + 1], t).normalized()
				var y: float = lerpf(P[i].y, P[i + 1].y, t) + (0.14 if e.town else -0.05)
				out = {"at": Vector3(q.x + o.x * off, y, q.y + o.y * off), "out": o, "d": d, "town": e.town, "road": e.road}
	return out


## benches, signs, drains ... once everything that could stand in the way is there (main.gd)
func props() -> void:
	var P: Node3D = preload("res://scripts/world/streetprops.gd").new()
	P.name = "StreetProps"
	add_child(P)
	P.setup(main, self)


## wet and shiny in the rain
func _process(_dt: float) -> void:
	if main == null or main.weather == null or mat == null:
		return
	var w: float = main.weather.wet if Settings.wet else 0.0
	if absf(w - _wet) > 0.01:
		_wet = w
		mat.set_shader_parameter("wet", w)
		for k in _side_mats:
			_side_mats[k].set_shader_parameter("wet", w)


func _add(st: SurfaceTool, col: SurfaceTool, nm: String) -> void:
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("roadnet", true)
	add_child(mi)
	var cm := col.commit()
	var shape := cm.create_trimesh_shape() if cm else null
	if shape:
		shape.backface_collision = true
		var body := StaticBody3D.new()
		body.name = "col"
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	built += 1
