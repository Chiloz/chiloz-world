extends Node3D
## G6: the street lights come on at night (the web's streetlights.js cost model, in Godot).
##
## The posts and the dark bulbs are already in the baked world. This adds, for all 256 lamps (world/lamps.json, made by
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
var grounds: Array = []       # ground height under each bulb
var lights: Array = []        # the real OmniLight3Ds
var _bulb_mat: StandardMaterial3D
var _halo_mat: ShaderMaterial
var _pool_mat: ShaderMaterial
var _assign_t := 0.0
var _on := -1.0


## The posts of the new streets (master plan "lamps": [x, z, yaw towards the road]): one MultiMesh, thin solid poles.
func _new_posts(space: PhysicsDirectSpaceState3D) -> void:
	var list: Array = PLAN.data().lamps
	if list.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in [[Vector3(0, 0.15, 0), Vector3(0.3, 0.5, 0.3)], [Vector3(0, 2.8, 0), Vector3(0.12, 5.6, 0.12)], [Vector3(0, 5.55, 0.65), Vector3(0.08, 0.08, 1.4)], [Vector3(0, 5.45, 1.3), Vector3(0.24, 0.12, 0.5)]]:
		var bm := BoxMesh.new()
		bm.size = b[1]
		st.append_from(bm, 0, Transform3D(Basis(), b[0]))
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("2b2f33")
	m.metallic = 0.5
	m.roughness = 0.5
	mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	var body := StaticBody3D.new()
	add_child(body)
	for i in list.size():
		var x := float(list[i][0])
		var z := float(list[i][1])
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -20, z), 1))
		var y: float = hit.position.y if not hit.is_empty() else 0.0
		var t := Transform3D(Basis(Vector3.UP, float(list[i][2])), Vector3(x, y, z))
		mm.set_instance_transform(i, t)
		lamps.append(t * Vector3(0, 5.3, 1.3))
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.12
		cy.height = 5.0
		cs.shape = cy
		cs.position = Vector3(x, y + 2.5, z)
		body.add_child(cs)
	var mi := MultiMeshInstance3D.new()
	mi.name = "NewPosts"
	mi.multimesh = mm
	mi.add_to_group("world_small", true)
	add_child(mi)


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	var f := FileAccess.open("res://world/lamps.json", FileAccess.READ)
	if f == null:
		return
	for a in JSON.parse_string(f.get_as_text()):
		if preload("res://scripts/world/stadium.gd").covers(float(a[0]), float(a[2])):
			continue                       # 2026-12-22: the old pitch lamps; the stadium has its own floodlights
		if PLAN.lamp_dropped(float(a[0]), float(a[2])):
			continue                       # its road is gone (master plan)
		lamps.append(Vector3(a[0], float(a[1]) + PLAN.delta(float(a[0]), float(a[2])), a[2]))
	var space := get_world_3d().direct_space_state
	_new_posts(space)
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
		return Transform3D(Basis().scaled(Vector3(r, 1.0, r)), Vector3(lamps[i].x, grounds[i] + 0.06, lamps[i].z)), 260.0)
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
			if c is MultiMeshInstance3D and not String(c.name).begins_with("Bulbs"):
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
