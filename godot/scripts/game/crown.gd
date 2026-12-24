class_name GoldCrown
extends RefCounted
## THE CROWN (2026-12-24, story chapter 5 and the finale): made of five arcs, one for every shard of the story.
##   GoldCrown.arc(i)    one fifth of the crown (72 degrees), its point and its gem; radius 1, about 1.5 high
##   GoldCrown.whole()   all five in one Node3D, two meshes
## Wear it: story.gd puts a small one on the player's head.

const GEMS := [Color(0.55, 0.85, 1.0), Color(0.1, 0.55, 0.95), Color(1.0, 0.95, 0.75), Color(0.75, 0.35, 1.0), Color(1.0, 0.25, 0.3)]
static var _gold: StandardMaterial3D
static var _gem: StandardMaterial3D


static func gold() -> StandardMaterial3D:
	if _gold == null:
		_gold = StandardMaterial3D.new()
		_gold.albedo_color = Color(1.0, 0.74, 0.22)
		_gold.metallic = 0.75
		_gold.roughness = 0.28
		_gold.emission_enabled = true
		_gold.emission = Color(0.85, 0.5, 0.08)
		_gold.emission_energy_multiplier = 0.45
		_gem = StandardMaterial3D.new()
		_gem.vertex_color_use_as_albedo = true
		_gem.roughness = 0.08
		_gem.emission_enabled = true
		_gem.emission = Color(1, 1, 1)
		_gem.emission_energy_multiplier = 0.06
	return _gold


static func arc(i: int) -> Node3D:
	return _build([i])


static func whole() -> Node3D:
	return _build([0, 1, 2, 3, 4])


static func _build(which: Array) -> Node3D:
	gold()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sg := SurfaceTool.new()
	sg.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in which:
		var a0 := TAU * float(i) / 5.0
		var n := 10
		for k in n:
			var u0 := float(k) / n
			var u1 := float(k + 1) / n
			_slice(st, a0 + TAU / 5.0 * u0, a0 + TAU / 5.0 * u1, _top(u0), _top(u1))
		_cap(st, a0, _top(0.0), false)
		_cap(st, a0 + TAU / 5.0, _top(1.0), true)
		var mid := a0 + TAU / 10.0
		_ball(st, mid, 1.04, 1.52, 0.105, Color.WHITE)             # a bead on every point
		_ball(sg, mid, 1.13, 0.42, 0.15, GEMS[i])                  # the shard's stone
		for s in [0.18, 0.82]:
			_ball(st, a0 + TAU / 5.0 * s, 1.10, 0.10, 0.06, Color.WHITE)
	st.generate_normals()
	sg.generate_normals()
	var root := Node3D.new()
	for q in [[st, _gold], [sg, _gem]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (q[0] as SurfaceTool).commit()
		mi.material_override = q[1]
		root.add_child(mi)
	return root


## the height of the rim along one arc: a tall point in the middle, low shoulders
static func _top(u: float) -> float:
	var d := absf(u - 0.5) * 2.0
	return 0.55 + 0.9 * pow(1.0 - d, 1.6)


static func _p(a: float, r: float, y: float) -> Vector3:
	return Vector3(sin(a) * r, y, cos(a) * r)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


static func _slice(st: SurfaceTool, a0: float, a1: float, t0: float, t1: float) -> void:
	st.set_smooth_group(0xFFFFFFFF)
	st.set_color(Color.WHITE)
	var out := func(y: float) -> float: return 1.0 + 0.05 * y      # it opens a little toward the top
	var ro := 0.09
	# outside, inside, the rim; plus the thick band at the foot
	_quad(st, _p(a0, out.call(0.0) + ro, 0), _p(a0, out.call(0.0) + ro, 0.2), _p(a1, out.call(0.0) + ro, 0.2), _p(a1, out.call(0.0) + ro, 0))
	_quad(st, _p(a0, out.call(0.2) + ro, 0.2), _p(a0, out.call(0.2), 0.2), _p(a1, out.call(0.2), 0.2), _p(a1, out.call(0.2) + ro, 0.2))
	_quad(st, _p(a0, out.call(0.2), 0.2), _p(a0, out.call(t0), t0), _p(a1, out.call(t1), t1), _p(a1, out.call(0.2), 0.2))
	_quad(st, _p(a1, 0.93, 0), _p(a1, out.call(t1) - 0.07, t1), _p(a0, out.call(t0) - 0.07, t0), _p(a0, 0.93, 0))
	_quad(st, _p(a0, out.call(t0), t0), _p(a0, out.call(t0) - 0.07, t0), _p(a1, out.call(t1) - 0.07, t1), _p(a1, out.call(t1), t1))
	_quad(st, _p(a0, 0.93, 0), _p(a0, 1.09, 0), _p(a1, 1.09, 0), _p(a1, 0.93, 0))


static func _cap(st: SurfaceTool, a: float, t: float, far: bool) -> void:
	st.set_smooth_group(0xFFFFFFFF)
	var q := [_p(a, 0.93, 0), _p(a, 0.93, t), _p(a, 1.0 + 0.05 * t, t), _p(a, 1.09, 0)]
	if far:
		q.reverse()
	_quad(st, q[0], q[1], q[2], q[3])


static func _ball(st: SurfaceTool, a: float, r: float, y: float, size: float, col: Color) -> void:
	var c := _p(a, r, y)
	var N := 8
	var M := 5
	st.set_smooth_group(1)
	st.set_color(col)
	for i in M:
		for k in N:
			var pt := func(ii: int, kk: int) -> Vector3:
				var th := PI * ii / M
				var ph := TAU * kk / N
				return c + Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)) * size
			_quad(st, pt.call(i, k), pt.call(i + 1, k), pt.call(i + 1, k + 1), pt.call(i, k + 1))
