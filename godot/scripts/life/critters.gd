extends Node3D
## G6: small life that makes the world feel lived in. All MultiMesh (one draw call per kind), all near you only.
##   birds        flocks wheeling over the woods, the park, Mini Town and the mountain by day; gulls over Samfya Beach
##   butterflies  in the park, the Villa garden and Mini Town's gardens by day
##   fish         schools in the park lake and the mountain lake; they dart away from a swimmer
##   fireflies    blinking over grass and trees at night (not in the city, not indoors)

const FLOCKS := [   # [x, z, kind, radius]
	[-20, 185, "bird", 34], [-150, -205, "bird", 40], [-195, 104, "bird", 30], [10, -300, "bird", 45],
	[120, 20, "bird", 36], [255, -70, "gull", 40], [250, 40, "gull", 34], [190, 330, "bird", 26],
]
const GARDENS := [[-20, 185, 70], [190, 335, 30], [-195, 104, 45], [117, 6, 25]]
const FLAP := """
shader_type spatial;
render_mode cull_disabled;
uniform float rate = 12.0;
uniform float amp = 0.9;
uniform float wiggle = 0.0;
void vertex() {
	float ph = dot(MODEL_MATRIX[3].xyz, vec3(1.37, 0.71, 1.13));   // each one its own phase (no INSTANCE_ID on Compatibility)
	VERTEX.y += sin(TIME * rate + ph) * abs(VERTEX.x) * amp;
	VERTEX.x += sin(TIME * rate + ph + VERTEX.z * 14.0) * wiggle * clamp(VERTEX.z + 0.05, 0.0, 1.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
}
"""
const BLINK := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float amount = 1.0;
varying float vid;
void vertex() {
	vid = COLOR.r * 64.0;          // which firefly (set as the instance colour)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float id = vid;
	float b = clamp(sin(TIME * (1.3 + fract(id * 0.37)) + id * 2.1) * 1.6 - 0.2, 0.0, 1.0);
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(0.0, 1.0, r));
	a = a * a;
	ALBEDO = vec3(0.75, 1.0, 0.35) * a * b * amount;
}
"""

var main: Node
var player: Node
var birds: MultiMeshInstance3D
var flies: MultiMeshInstance3D
var butterflies: MultiMeshInstance3D
var fish: MultiMeshInstance3D
var _flocks: Array = []       # {c: Vector3, kind, r, n, ph, w}
var _schools: Array = []      # {c, r, y, n, ph, w, top, bottom, flee}
var _fly: Array = []          # firefly offsets
var _bfly: Array = []         # butterfly state
var _fly_mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _t := 0.0
const BIRDS_PER := 9
const FISH_PER := 7
const FLIES := 36
const BUTTER := 10


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	_rng.seed = 41
	var space := get_world_3d().direct_space_state
	for f in FLOCKS:
		var q := PhysicsRayQueryParameters3D.create(Vector3(f[0], 300, f[1]), Vector3(f[0], -60, f[1]), 1)
		var hit := space.intersect_ray(q)
		var gy: float = hit.position.y if not hit.is_empty() else 0.0
		_flocks.append({"c": Vector3(f[0], gy, f[1]), "kind": f[2], "r": float(f[3]), "ph": _rng.randf() * TAU, "w": _rng.randf_range(0.12, 0.2) * (1 if _rng.randf() < 0.5 else -1)})
	birds = _multi("Birds", _bird_mesh(), _flap_mat(11.0, 0.9, 0.0), 4 * BIRDS_PER)
	butterflies = _multi("Butterflies", _bird_mesh(0.22), _flap_mat(22.0, 1.6, 0.0), BUTTER)
	fish = _multi("Fish", _fish_mesh(), _flap_mat(9.0, 0.0, 0.05), 0)
	for i in BUTTER:
		_bfly.append({"o": Vector3(_rng.randf_range(-10, 10), _rng.randf_range(0.4, 1.6), _rng.randf_range(-10, 10)), "ph": _rng.randf() * TAU,
			"col": [Color(0.98, 0.78, 0.2), Color(0.95, 0.45, 0.15), Color(0.95, 0.95, 0.9), Color(0.45, 0.6, 0.98), Color(0.9, 0.35, 0.7)][i % 5]})
	# fireflies
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	var sh := Shader.new()
	sh.code = BLINK
	_fly_mat = ShaderMaterial.new()
	_fly_mat.shader = sh
	quad.material = _fly_mat
	flies = _multi("Fireflies", quad, null, FLIES)
	for i in FLIES:
		_fly.append(Vector3(_rng.randf_range(-16, 16), _rng.randf_range(0.3, 2.4), _rng.randf_range(-16, 16)))
	_build_schools()


func _multi(nm: String, mesh: Mesh, mat: Material, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	if mat:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 400.0
	add_child(mi)
	return mi


func _flap_mat(rate: float, amp: float, wiggle: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = FLAP
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("rate", rate)
	m.set_shader_parameter("amp", amp)
	m.set_shader_parameter("wiggle", wiggle)
	return m


## a bird seen from below: a small body and two swept wings (they flap in the shader)
func _bird_mesh(s := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3):
		st.set_normal(Vector3.UP)
		st.add_vertex(a * s)
		st.add_vertex(b * s)
		st.add_vertex(c * s)
	tri.call(Vector3(0, 0, -0.22), Vector3(-0.05, 0, 0.1), Vector3(0.05, 0, 0.1))         # body
	tri.call(Vector3(0, 0.0, 0.18), Vector3(-0.05, 0, 0.1), Vector3(0.05, 0, 0.1))        # tail
	tri.call(Vector3(-0.03, 0, -0.08), Vector3(-0.5, 0.04, 0.02), Vector3(-0.03, 0, 0.06))  # left wing
	tri.call(Vector3(0.03, 0, -0.08), Vector3(0.03, 0, 0.06), Vector3(0.5, 0.04, 0.02))     # right wing
	return st.commit()


func _fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := [Vector3(0, 0, -0.18), Vector3(0, 0.06, 0.0), Vector3(0, -0.05, 0.0), Vector3(0.035, 0, 0), Vector3(-0.035, 0, 0), Vector3(0, 0, 0.14)]
	var tris := [[0, 1, 3], [0, 3, 2], [0, 2, 4], [0, 4, 1], [5, 3, 1], [5, 2, 3], [5, 4, 2], [5, 1, 4]]
	for t in tris:
		var n: Vector3 = ((v[t[1]] - v[t[0]]).cross(v[t[2]] - v[t[0]])).normalized()
		for k in t:
			st.set_normal(n)
			st.add_vertex(v[k])
	for t in [[5, Vector3(0, 0.07, 0.25), Vector3(0, -0.07, 0.25)]]:           # tail fin
		st.set_normal(Vector3.RIGHT)
		st.add_vertex(v[t[0]])
		st.add_vertex(t[1])
		st.add_vertex(t[2])
	return st.commit()


## fish schools: random points in each lake where the water is at least 1.2 m deep
func _build_schools() -> void:
	if main.water == null:
		return
	var space := get_world_3d().direct_space_state
	var tints := [Color(0.55, 0.6, 0.62), Color(0.85, 0.55, 0.25), Color(0.45, 0.55, 0.4), Color(0.75, 0.75, 0.7)]
	for b in main.water.bodies:
		if b.kind != "lake":
			continue
		var box: AABB = b.box
		var made := 0
		for attempt in 60:
			if made >= 5:
				break
			var x := _rng.randf_range(box.position.x + 3, box.end.x - 3)
			var z := _rng.randf_range(box.position.z + 3, box.end.z - 3)
			var s: float = main.water.surface_at(Vector3(x, box.end.y - 0.5, z), 2.0)
			if is_nan(s):
				continue
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, s - 0.05, z), Vector3(x, s - 30.0, z), 1)
			var hit := space.intersect_ray(q)
			var bottom: float = hit.position.y if not hit.is_empty() else s - 4.0
			if s - bottom < 1.2:
				continue
			var deep := s - bottom > 3.0 and _rng.randf() < 0.5
			_schools.append({"c": Vector3(x, 0, z), "r": _rng.randf_range(2.5, 6.0), "top": s - 0.35, "bottom": bottom + 0.4,
				"y": lerpf(s - 0.5, bottom + 0.8, _rng.randf_range(0.5, 1.0) if deep else _rng.randf_range(0.0, 0.35)),
				"ph": _rng.randf() * TAU, "w": _rng.randf_range(0.35, 0.8) * (1 if _rng.randf() < 0.5 else -1), "flee": Vector3.ZERO,
				"tint": tints[_rng.randi() % tints.size()]})
			made += 1
	fish.multimesh.instance_count = _schools.size() * FISH_PER
	fish.multimesh.visible_instance_count = 0


func _process(delta: float) -> void:
	if main == null:
		return
	_t += delta
	var p: Vector3 = player.global_position
	var sun_e: float = main.sun.light_energy if main.sun.visible else 0.0
	var day := clampf(sun_e / 0.5, 0.0, 1.0)
	var night: float = main.night
	var indoor: float = main.sound.indoor if main.sound else 0.0
	var city: float = main.sound._city_amount(p) if main.sound else 0.0
	_birds(p, day)
	_butterflies(p, day, indoor)
	_fireflies(p, night, indoor, city)
	_fish(p, delta)


func _birds(p: Vector3, day: float) -> void:
	var mm := birds.multimesh
	if day < 0.15:
		mm.visible_instance_count = 0
		return
	var near := _flocks.map(func(f): return [Vector2(f.c.x - p.x, f.c.z - p.z).length(), f]).filter(func(e): return e[0] < 320.0)
	near.sort_custom(func(a, b): return a[0] < b[0])
	var cap := 4 if Settings.preset == "high" else (3 if Settings.preset != "low" else 2)
	var k := 0
	for e in near.slice(0, cap):
		var f: Dictionary = e[1]
		var gull: bool = f.kind == "gull"
		for i in BIRDS_PER:
			var th: float = f.ph + _t * f.w * (1.0 + (i % 3) * 0.08) + i * 0.33
			var r: float = f.r * (0.55 + 0.45 * sin(i * 1.7 + _t * 0.05))
			var h: float = f.c.y + (14.0 if gull else 20.0) + (i % 4) * 1.6 + sin(_t * 0.6 + i) * 1.5 + (1.0 - day) * 15.0
			var wx: float = f.c.x + sin(_t * 0.03 + f.ph) * 25.0
			var wz: float = f.c.z + cos(_t * 0.025 + f.ph) * 25.0
			var pos := Vector3(wx + cos(th) * r, h, wz + sin(th) * r)
			var tang := Vector3(-sin(th), 0.0, cos(th)) * signf(f.w)
			var b := Basis.looking_at(tang, Vector3.UP).rotated(tang.normalized(), -0.35 * signf(f.w))
			mm.set_instance_transform(k, Transform3D(b.scaled(Vector3.ONE * (1.25 if gull else 0.9)), pos))
			mm.set_instance_color(k, Color(0.95, 0.95, 0.93) if gull else Color(0.12, 0.11, 0.1))
			k += 1
	mm.visible_instance_count = k


func _in_garden(p: Vector3) -> bool:
	for g in GARDENS:
		if Vector2(p.x - g[0], p.z - g[1]).length() < g[2]:
			return true
	return false


func _butterflies(p: Vector3, day: float, indoor: float) -> void:
	var mm := butterflies.multimesh
	if day < 0.4 or indoor > 0.5 or not _in_garden(p) or player.swimming:
		mm.visible_instance_count = 0
		return
	for i in BUTTER:
		var b: Dictionary = _bfly[i]
		var o: Vector3 = b.o
		var t: float = _t * 0.6 + b.ph
		var pos := p + Vector3(o.x + sin(t * 1.3) * 2.0, o.y + sin(t * 3.1) * 0.35, o.z + cos(t * 1.1) * 2.0)
		var dir := Vector3(cos(t * 1.3) * 1.3, 0.0, -sin(t * 1.1) * 1.1)
		mm.set_instance_transform(i, Transform3D(Basis.looking_at(dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD, Vector3.UP), pos))
		mm.set_instance_color(i, b.col)
	mm.visible_instance_count = BUTTER


func _fireflies(p: Vector3, night: float, indoor: float, city: float) -> void:
	var mm := flies.multimesh
	var amt := night * (1.0 - indoor) * (1.0 - city)
	if amt < 0.05 or player.swimming:
		mm.visible_instance_count = 0
		return
	_fly_mat.set_shader_parameter("amount", amt * 1.3)
	for i in FLIES:
		var o: Vector3 = _fly[i]
		var t := _t * 0.25 + i
		var pos := Vector3(p.x + o.x + sin(t * 1.1) * 1.5, p.y + o.y - 0.6 + sin(t * 1.7) * 0.3, p.z + o.z + cos(t * 0.9) * 1.5)
		# keep them round you: wrap any that fall behind
		if absf(pos.x - p.x) > 17.0:
			_fly[i].x = -o.x * 0.9
		if absf(pos.z - p.z) > 17.0:
			_fly[i].z = -o.z * 0.9
		mm.set_instance_transform(i, Transform3D(Basis(), pos))
		mm.set_instance_color(i, Color(i / 64.0, 0.0, 0.0))
	mm.visible_instance_count = FLIES


func _fish(p: Vector3, delta: float) -> void:
	var mm := fish.multimesh
	if _schools.is_empty():
		return
	var k := 0
	var swimmer := p + Vector3.UP * 0.8
	for s in _schools:
		var c: Vector3 = s.c
		if Vector2(c.x - p.x, c.z - p.z).length() > 90.0:
			continue
		# dart away from a swimmer (and drift back when you leave)
		var away := Vector3(c.x - swimmer.x, s.y - swimmer.y, c.z - swimmer.z)
		var want := Vector3.ZERO
		if player.swimming and away.length() < s.r + 3.5:
			want = away.normalized() * (s.r + 4.0)
		s.flee = (s.flee as Vector3).lerp(want, 1.0 - exp(-delta * (3.0 if want != Vector3.ZERO else 0.4)))
		for i in FISH_PER:
			var th: float = s.ph + _t * s.w * (1.0 + i * 0.04) + i * 0.6
			var r: float = s.r * (0.7 + 0.3 * sin(i * 2.3))
			var y: float = clampf(s.y + sin(_t * 0.5 + i) * 0.3 + (i % 3) * 0.15, s.bottom, s.top)
			var pos := Vector3(c.x + cos(th) * r, y, c.z + sin(th) * r) + Vector3(s.flee.x, 0.0, s.flee.z)
			var tang := Vector3(-sin(th), 0.0, cos(th)) * signf(s.w)
			var sc := 0.9 + (i % 3) * 0.3
			mm.set_instance_transform(k, Transform3D(Basis.looking_at(tang, Vector3.UP).scaled(Vector3.ONE * sc), pos))
			mm.set_instance_color(k, s.tint)
			k += 1
	mm.visible_instance_count = k
