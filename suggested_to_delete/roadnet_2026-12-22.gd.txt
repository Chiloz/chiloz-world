extends Node3D
## N1 ROAD NETWORK (2026-12-20, Josaphat: "the roads all over the place are not properly aligned").
##
## The web baked its roads as flat ribbons that relied on WebGL polygon offset to draw over the grass. Godot has no
## such trick, so the grass poked through, junction patches sat on top of the lines at the wrong height and the edges
## stood up like steps (tools/audit.gd counted 596 steps and 301 flickering spots). Now Godot builds the roads itself
## from the same centre lines (godot/data/roads.json, from public/layout.js by tools/godot/exportroads.mjs):
##   * every road follows the ground (5 samples across, 2 m apart along) and is smoothed so it never bumps or
##     dips into the grass; it is always 5 cm above the ground under it
##   * 2026-12-22: the network comes from the master plan (data/plan.json, tools/godot/makeplan.py) and the ground under it is
##     levelled at import, so roads lie flat on the land. Junctions are real corners (each arm flows into the next with a
##     rounded kerb) instead of round discs, and nothing overlaps, so there is no edge left to get stuck on.
##   * a dark kerb skirt hangs 35 cm down each side, so a road on a slope never shows a gap
##   * the wooden bridges baked in world_terrain.glb are kept; the tarmac stops and starts exactly at their ends
##   * one trimesh collision per road (layer 1), so you walk on exactly what you see
## tools/world_import.gd drops the old baked tarmac (any surface with the web's 256x512 asphalt texture).

const ROAD_SHADER := preload("res://shaders/road.gdshader")
const LIFT := 0.05
const J_R := 7.2                  # a junction reaches this far into each arm (road half width 2.6)
const J_BLEND := 12.0             # roads ease to the junction height over this distance
const CIRCLE_R := 8.0             # turning circle at the end of a drive
const Plan := preload("res://scripts/world/worldplan.gd")
const SKIRT := 0.35
const WATER_LAYER := 16           # scripts/life/water.gd: water surfaces only
const PLANKS := preload("res://shaders/planks.gdshader")

var main: Node
var halfW := 2.6
var data := {}
var junctions: Array = []         # {p: Vector2, y: float}
var mat: ShaderMaterial
var terrain: Node
var built := 0
var _done := {}                    # 4 m grid -> [[Vector2, y], ...] of road already laid (crossings meet at one height)
var _space: PhysicsDirectSpaceState3D
var paths := {}                  # N6: name -> {P: [Vector2], H: PackedFloat32Array, loop} for traffic.gd
var bridges: Array = []           # {road, from: Vector3, to: Vector3, water_y}  (tests + the audit)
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
	halfW = float(data.get("halfW", 2.6))
	mat = ShaderMaterial.new()
	mat.shader = ROAD_SHADER
	wood = ShaderMaterial.new()
	wood.shader = PLANKS
	wood_z = ShaderMaterial.new()
	wood_z.shader = PLANKS
	wood_z.set_shader_parameter("along_z", 1)
	_space = get_world_3d().direct_space_state
	for j in data.junctions:
		var p := Vector2(float(j[0]), float(j[1]))
		var y := -INF
		for k in 13:
			var o := Vector2.ZERO if k == 0 else Vector2(J_R * (0.35 if k < 7 else 0.6), 0).rotated(TAU * k / 6.0)
			y = maxf(y, ground(p.x + o.x, p.y + o.y, _plan_h(p)))
		junctions.append({"p": p, "y": y + LIFT, "arms": [], "r": J_R})
	for c in data.get("circles", []):
		var cp := Vector2(float(c[0]), float(c[1]))
		var cy := -INF
		for k in 9:
			var o2 := Vector2.ZERO if k == 0 else Vector2(CIRCLE_R * 0.9, 0).rotated(TAU * k / 8.0)
			cy = maxf(cy, ground(cp.x + o2.x, cp.y + o2.y, _plan_h(cp)))
		junctions.append({"p": cp, "y": cy + LIFT, "arms": [], "r": CIRCLE_R, "circle": true})
	for nm in data.roads:
		_road(String(nm), data.roads[nm])
	for j in junctions:
		if j.get("circle", false):
			_circle(j)
		else:
			_corner(j)
	_done.clear()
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


func _road(nm: String, r: Dictionary) -> void:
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
			y = maxf(y, ground(s.x, s.y, float(r.h[i]) if r.has("h") else NAN))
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
	# ease into the junction plazas; no paint inside them
	var paint := PackedFloat32Array()
	paint.resize(n)
	var hide := PackedByteArray()
	hide.resize(n)
	for i in n:
		paint[i] = 1.0
		for j in junctions:
			var d: float = (P[i] as Vector2).distance_to(j.p)
			if d < J_BLEND:
				var k := smoothstep(J_BLEND, J_R * 0.8, d)
				H[i] = lerpf(H[i], maxf(j.y, raw_h[i]), k)
				paint[i] = minf(paint[i], smoothstep(j.r - 0.2, j.r + 1.6, d))
			if d < j.r:
				hide[i] = 1
	# the arms: the first visible sample on each side of a junction; the corner is built onto exactly that edge
	for j in junctions:
		for i in range(0, n - 1):
			if hide[i] != hide[i + 1] and ((P[i] as Vector2).distance_to(j.p) < j.r) != ((P[i + 1] as Vector2).distance_to(j.p) < j.r):
				var o: int = i if hide[i] == 0 else i + 1
				var out: Vector2 = T[o] if o == i + 1 else -T[o]
				j.arms.append({"p": P[o], "out": out, "y": o, "road": nm})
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
	paths[nm] = {"P": P, "H": H, "loop": loop}
	for i in n:
		var cell := Vector2i(floori(P[i].x / 4.0), floori(P[i].y / 4.0))
		if not _done.has(cell):
			_done[cell] = []
		_done[cell].append([P[i], H[i]])
	# build runs of visible samples
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := SurfaceTool.new()
	col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := 0.0
	var segs := n if loop else n - 1
	var any := false
	for i in segs:
		var i2 := (i + 1) % n
		var len := (P[i2] as Vector2).distance_to(P[i])
		if hide[i] != 0 or hide[i2] != 0:
			dist += len
			continue
		if hide[i] == 2 or hide[i2] == 2:
			dist += len
			continue
		_quad(st, col, P[i], P[i2], T[i], T[i2], H[i], H[i2], dist, dist + len, paint[i], paint[i2])
		dist += len
		any = true
	if not any:
		return
	_add(st, col, "road_" + nm)


func _quad(st: SurfaceTool, col: SurfaceTool, a: Vector2, b: Vector2, ta: Vector2, tb: Vector2, ya: float, yb: float, va: float, vb: float, pa: float, pb: float) -> void:
	var na := Vector2(-ta.y, ta.x)
	var nb := Vector2(-tb.y, tb.x)
	var al := Vector3(a.x - na.x * halfW, ya, a.y - na.y * halfW)
	var ar := Vector3(a.x + na.x * halfW, ya, a.y + na.y * halfW)
	var bl := Vector3(b.x - nb.x * halfW, yb, b.y - nb.y * halfW)
	var br := Vector3(b.x + nb.x * halfW, yb, b.y + nb.y * halfW)
	var ca := Color(pa, 0, 0)
	var cb := Color(pb, 0, 0)
	# top (two triangles, counter-clockwise seen from above)
	_tri(st, [al, bl, br], [Vector2(-1, va), Vector2(-1, vb), Vector2(1, vb)], [ca, cb, cb])
	_tri(st, [al, br, ar], [Vector2(-1, va), Vector2(1, vb), Vector2(1, va)], [ca, cb, ca])
	for v in [al, bl, br, al, br, ar]:
		col.add_vertex(v)
	# kerb skirts
	var dk := Color(0, 1, 0)
	var d := Vector3.DOWN * SKIRT
	_tri(st, [al, al + d, bl + d], [Vector2(-1, va), Vector2(-1.1, va), Vector2(-1.1, vb)], [dk, dk, dk])
	_tri(st, [al, bl + d, bl], [Vector2(-1, va), Vector2(-1.1, vb), Vector2(-1, vb)], [dk, dk, dk])
	_tri(st, [ar, br, br + d], [Vector2(1, va), Vector2(1, vb), Vector2(1.1, vb)], [dk, dk, dk])
	_tri(st, [ar, br + d, ar + d], [Vector2(1, va), Vector2(1.1, vb), Vector2(1.1, va)], [dk, dk, dk])


func _tri(st: SurfaceTool, v: Array, uv: Array, c: Array) -> void:
	# make sure the face points up/out (winding seen from above): Godot front faces are clockwise
	var nrm := ((v[1] as Vector3) - (v[0] as Vector3)).cross((v[2] as Vector3) - (v[0] as Vector3))
	var order := [0, 1, 2] if nrm.y <= 0.0 or absf(nrm.y) < 1e-6 else [0, 2, 1]
	for k in order:
		st.set_color(c[k])
		st.set_uv(uv[k])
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


## A junction: one flat piece whose outline runs along the end of every arm and rounds the corner to the next arm.
func _corner(j: Dictionary) -> void:
	var arms: Array = j.arms
	if arms.is_empty():
		return
	arms.sort_custom(func(a, b): return (a.p - j.p).angle() < (b.p - j.p).angle())
	var ring: Array = []                                      # outline, going round by rising angle
	for i in arms.size():
		var a: Dictionary = arms[i]
		var b: Dictionary = arms[(i + 1) % arms.size()]
		var sa := Vector2(-a.out.y, a.out.x)                   # towards rising angle
		var sb := Vector2(-b.out.y, b.out.x)
		var p0: Vector2 = a.p - sa * halfW
		var p1: Vector2 = a.p + sa * halfW
		var q0: Vector2 = b.p - sb * halfW
		ring.append(Vector3(p0.x, a.y, p0.y))
		ring.append(Vector3(p1.x, a.y, p1.y))
		if arms.size() == 1:
			for k in range(1, 8):                               # a road that simply ends: a round end
				var e: Vector2 = (j.p as Vector2) + (p1 - j.p).normalized().rotated((TAU - absf((p0 - j.p).angle_to(p1 - j.p))) * k / 8.0) * halfW * 1.4
				ring.append(Vector3(e.x, j.y, e.y))
			continue
		# the corner: from p1 to q0, pulled towards where the two kerb lines meet
		var cross: float = a.out.cross(b.out)
		var ctrl := (p1 + q0) * 0.5
		if absf(cross) > 0.2:
			var t: float = (q0 - p1).cross(b.out) / (-(a.out as Vector2)).cross(b.out)
			if t > 0.0 and t < 14.0:
				ctrl = p1 - a.out * t
		for k in range(1, 8):
			var u := k / 8.0
			var e := p1.lerp(ctrl, u).lerp(ctrl.lerp(q0, u), u)
			ring.append(Vector3(e.x, lerpf(a.y, b.y, u), e.y))
	_fan(j, ring, "junction")


## A turning circle with a planted island in the middle.
func _circle(j: Dictionary) -> void:
	var ring: Array = []
	for i in 40:
		var p: Vector2 = (j.p as Vector2) + Vector2(j.r, 0).rotated(TAU * i / 40.0)
		ring.append(Vector3(p.x, j.y, p.y))
	_fan(j, ring, "circle")
	for arm in j.arms:                                       # the last metre between the road's end and the circle
		var s := Vector2(-arm.out.y, arm.out.x) * halfW
		var quad: Array = []
		for v in [arm.p - s, arm.p + s, arm.p + s - arm.out * 2.4, arm.p - s - arm.out * 2.4]:
			quad.append(Vector3(v.x, arm.y if quad.size() < 2 else j.y, v.y))
		_fan({"p": arm.p - arm.out * 1.2, "y": (float(arm.y) + float(j.y)) * 0.5 - 0.008}, quad, "junction")


func _fan(j: Dictionary, ring: Array, nm: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)                                  # flat: no dark smears from the kerb onto the tarmac
	var col := SurfaceTool.new()
	col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(j.p.x, j.y, j.p.y)
	var none := Color(0, 0, 0)
	var dk := Color(0, 1, 0)
	for i in ring.size():
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % ring.size()]
		if p0.distance_to(p1) < 0.01:
			continue
		_tri(st, [c, p0, p1], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [none, none, none])
		for v in [c, p0, p1]:                                  # facing UP. Until 2026-12-22 the round junctions faced down, so
			col.add_vertex(v)                                  # you sank through them and got wedged between road and ground
		var d := Vector3.DOWN * SKIRT
		_tri(st, [p0, p0 + d, p1 + d], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [dk, dk, dk])
		_tri(st, [p0, p1 + d, p1], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [dk, dk, dk])
	_add(st, col, nm)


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
