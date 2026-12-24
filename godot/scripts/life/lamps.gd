extends Node3D
## G6: the street lights come on at night (the web's streetlights.js cost model, in Godot).
##
## The posts along roads are the road kit's (_kit_posts); a few others are still baked in the world. This adds, for all 256 lamps (world/lamps.json, made by
## tools/godot/exportlamps.py):
##   bulbs  one MultiMesh of glowing globes                      1 draw call
##   halos  one MultiMesh of soft glows that always face you    1 draw call
##   pools  one MultiMesh of warm light pools on the ground     1 draw call
##   light  a handful of REAL lights (High 6, Medium 3, Low 0) lent to the lamps nearest to you, so people,
##          cars and walls near you are really lit. Everything fades in at dusk and out at dawn (main.night).

const WARM := Color(1.0, 0.8, 0.52)
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float amount = 1.0;
uniform bool billboard = true;
uniform float core = 0.12;
void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(core, 1.0, r)) * 0.6 + (1.0 - smoothstep(0.0, core, r)) * 0.4;
	a *= 1.0 - smoothstep(0.85, 1.0, r);
	ALBEDO = tint.rgb * a * amount;
}
"""

const PLAN := preload("res://scripts/world/worldplan.gd")

var main: Node
var player: Node
var lamps: Array = []         # Vector3 bulb positions
var bases: Array = []         # where the kit's posts stand (streetprops.gd keeps clear of them)
var grounds: Array = []       # ground height under each bulb
var lights: Array = []        # the real OmniLight3Ds
var _bulb_mat: StandardMaterial3D
var _halo_mat: ShaderMaterial
var _pool_mat: ShaderMaterial
var _assign_t := 0.0
var _on := -1.0


## Every lamp along a road or street is the road kit's (2026-12-22): it stands in the footpath, 0.7 m from the kerb, or on the
## shoulder of a country road, its arm over the lane. One MultiMesh per 160 m cell, thin solid poles.
func _kit_posts(want: Array, apart: float) -> void:
	var net: Node = main.roadnet
	var part: Dictionary = preload("res://scripts/world/streetprops.gd").lib()["street_lamp"]
	var body := StaticBody3D.new()
	body.name = "Poles"
	add_child(body)
	var cells := {}
	for w: Vector2 in want:
		var k: Dictionary = net.kerb_at(w, 0.7, 11.0)
		if k.is_empty():
			continue
		if not k.town:
			k = net.kerb_at(w, 1.15, 11.0)
		var at: Vector3 = k.at
		for h in main.homes.homes:                                # not in front of somebody's gate
			var s := Vector2(h.step.x, h.step.z)
			if s.distance_squared_to(w) < 200.0:
				var q := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), s, s - (k.out as Vector2) * 8.0)
				if q.distance_to(Vector2(at.x, at.z)) < 1.7:
					var k2: Dictionary = net.kerb_at(Vector2(at.x, at.z) + Vector2(-k.out.y, k.out.x) * 3.2, 0.7 if k.town else 1.15, 11.0)
					if not k2.is_empty():
						k = k2
						at = k.at
		if bases.any(func(b): return b.distance_squared_to(at) < apart * apart):
			continue
		bases.append(at)
		var t := Transform3D(Basis(Vector3.UP, atan2(k.out.x, k.out.y)), at)
		lamps.append(t * Vector3(0, 5.95, -1.5))
		var c := Vector2i(floori(at.x / 160.0), floori(at.z / 160.0))
		if not cells.has(c):
			cells[c] = []
		cells[c].append(t)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.14
		cy.height = 5.6
		cs.shape = cy
		cs.position = at + Vector3(0, 2.8, 0)
		body.add_child(cs)
	for c in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part.mesh
		mm.instance_count = cells[c].size()
		for n in mm.instance_count:
			mm.set_instance_transform(n, cells[c][n])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Posts_%d_%d" % [c.x, c.y]
		mi.multimesh = mm
		mi.visibility_range_end = 420.0
		add_child(mi)


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	var f := FileAccess.open("res://world/lamps.json", FileAccess.READ)
	if f == null:
		return
	var want: Array = []
	var fill: Array = []
	for a in JSON.parse_string(f.get_as_text()):
		if preload("res://scripts/world/stadium.gd").covers(float(a[0]), float(a[2])):
			continue                       # 2026-12-22: the old pitch lamps; the stadium has its own floodlights
		if PLAN.lamp_dropped(float(a[0]), float(a[2])):
			continue                       # its road is gone (master plan)
		if PLAN.street_dist(float(a[0]), float(a[2])) < 9.0:
			want.append(Vector2(a[0], a[2]))
			continue
		lamps.append(Vector3(a[0], float(a[1]) + PLAN.delta(float(a[0]), float(a[2])), a[2]))
	for a in PLAN.data().lamps:
		want.append(Vector2(float(a[0]), float(a[1])))
	# a town road without a dark stretch: a lamp at least every 26 m, now on one side, now on the other
	var flip := false
	for r in [main.roadnet.paths, main.roadnet.streets]:
		for nm in r:
			if r == main.roadnet.paths and not main.roadnet.TOWN.has(nm):
				continue
			var P: Array = r[nm].P
			for i in range(5, P.size() - 5, 13):
				var t := (Vector2(P[i + 1]) - Vector2(P[i - 1])).normalized()
				flip = not flip
				if main.roadnet.junctions.all(func(j): return (j.p as Vector2).distance_to(P[i]) > float(j.r) + 3.0):
					fill.append(Vector2(P[i]) + Vector2(-t.y, t.x) * (4.0 if flip else -4.0))
	_kit_posts(want, 9.0)
	_kit_posts(fill, 19.0)
	var space := get_world_3d().direct_space_state
	for b: Vector3 in lamps:
		var q := PhysicsRayQueryParameters3D.create(b + Vector3(0.0, -0.4, 0.0), b + Vector3(0.0, -30.0, 0.0), 1)
		var hit := space.intersect_ray(q)
		grounds.append(hit.position.y if not hit.is_empty() else b.y - 5.0)
	# bulbs
	var sphere := SphereMesh.new()
	sphere.radius = 0.19
	sphere.height = 0.38
	sphere.radial_segments = 10
	sphere.rings = 6
	_bulb_mat = StandardMaterial3D.new()
	_bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bulb_mat.albedo_color = Color(0.23, 0.2, 0.16)
	sphere.material = _bulb_mat
	_multi("Bulbs", sphere, func(i): return Transform3D(Basis(), lamps[i]), 500.0)
	# halos (billboards)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	_halo_mat = _glow(true, 0.08)
	quad.material = _halo_mat
	_multi("Halos", quad, func(i): return Transform3D(Basis(), lamps[i]), 420.0)
	# pools of light on the ground
	var disc := QuadMesh.new()
	disc.size = Vector2(1, 1)
	disc.orientation = PlaneMesh.FACE_Y
	_pool_mat = _glow(false, 0.35)
	disc.material = _pool_mat
	_multi("Pools", disc, func(i):
		var hgt: float = lamps[i].y - grounds[i]
		var r := clampf(hgt * 1.5, 6.0, 22.0)
		return Transform3D(Basis().scaled(Vector3(r, 1.0, r)), Vector3(lamps[i].x, grounds[i] + 0.18, lamps[i].z)), 260.0)
	_make_lights()
	Settings.changed.connect(_make_lights)


func _glow(bb: bool, core: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GLOW_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", WARM)
	m.set_shader_parameter("billboard", bb)
	m.set_shader_parameter("core", core)
	m.set_shader_parameter("amount", 0.0)
	return m


func _multi(nm: String, mesh: Mesh, xf: Callable, reach: float) -> void:
	# split into 120 m cells so far groups switch off by distance
	var cells := {}
	for i in lamps.size():
		var c := Vector2i(floori(lamps[i].x / 120.0), floori(lamps[i].z / 120.0))
		if not cells.has(c):
			cells[c] = []
		cells[c].append(i)
	for c in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells[c].size()
		var center := Vector3.ZERO
		for k in cells[c].size():
			var t: Transform3D = xf.call(cells[c][k])
			mm.set_instance_transform(k, t)
			center += t.origin
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_%d_%d" % [nm, c.x, c.y]
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = reach + 85.0
		if nm != "Bulbs":
			mi.set_meta("glow", true)
		add_child(mi)


func _make_lights() -> void:
	var want := 6 if Settings.preset == "high" or (Settings.preset == "custom" and Settings.shadows >= 2) else (3 if Settings.preset != "low" and not Settings.vertex else 0)
	while lights.size() > want:
		lights.pop_back().queue_free()
	while lights.size() < want:
		var l := OmniLight3D.new()
		l.light_color = WARM
		l.omni_range = 14.0
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		lights.append(l)
	_assign_t = 0.0


func _process(delta: float) -> void:
	if main == null or lamps.is_empty():
		return
	var n: float = main.night
	var on := smoothstep(0.0, 1.0, n)
	if absf(on - _on) > 0.002:
		_on = on
		_bulb_mat.albedo_color = Color(0.23, 0.2, 0.16).lerp(Color(1.0, 0.92, 0.72), on)
		_halo_mat.set_shader_parameter("amount", 0.75 * on)
		_pool_mat.set_shader_parameter("amount", 0.32 * on)
		for c in get_children():
			if c is MultiMeshInstance3D and c.has_meta("glow"):     # only the glows: until 2026-12-24 this hid the posts by day too
				(c as MultiMeshInstance3D).visible = on > 0.01
	_assign_t -= delta
	if _assign_t <= 0.0:
		_assign_t = 0.5
		var p: Vector3 = player.global_position
		var near: Array = []
		if on > 0.01:
			for i in lamps.size():
				var d := Vector2(lamps[i].x - p.x, lamps[i].z - p.z).length_squared()
				if d < 80.0 * 80.0:
					near.append([d, i])
			near.sort_custom(func(a, b): return a[0] < b[0])
		for k in lights.size():
			var l: OmniLight3D = lights[k]
			if k < near.size():
				var i: int = near[k][1]
				l.global_position = lamps[i] + Vector3.DOWN * 0.35
				l.omni_range = clampf((lamps[i].y - grounds[i]) * 2.4, 10.0, 30.0)
				l.visible = true
			else:
				l.visible = false
	for l in lights:
		l.light_energy = 1.4 * on
