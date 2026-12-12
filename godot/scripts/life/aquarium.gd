extends Node3D
## Play-test 1, bug 3: the Villa's floor-to-ceiling oval reef tank (web public/aquarium.js) gets real water inside it:
## a tinted water volume with a rippling surface and caustics, rising bubbles and a few tropical fish swimming loops.
## (Before, the baker's grey "light on the floor" patch had been turned into water lying on the living-room floor;
## tools/world_import.gd now drops that patch.)
## Villa local (2.2, -4.2) -> world (187.8, 344.2); the tank is an ellipse rx 1.40 x rz 0.86, glass from y 1.25 to 3.80,
## water up to 3.55 (villaplan.js AQ, TOP1 - 0.25).

const CENTER := Vector3(187.8, 0.0, 344.2)
const RX := 1.34
const RZ := 0.80
const Y0 := 1.27
const Y1 := 3.53
const FISH := 7
const ACTIVE := 35.0           # only animate while someone is this close

const WATER_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
uniform vec4 tint : source_color = vec4(0.10, 0.55, 0.62, 0.32);
uniform float caustics = 1.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float c_wave(vec2 p, float t) {
	return sin(p.x * 6.0 + t * 1.3) * sin(p.y * 7.0 - t * 1.1) + sin((p.x + p.y) * 5.0 + t * 0.9);
}
void fragment() {
	float h = clamp((wpos.y - 1.27) / 2.26, 0.0, 1.0);
	float c = c_wave(wpos.xz + wpos.y * 0.3, TIME);
	float glow = smoothstep(1.2, 1.9, c) * caustics;
	ALBEDO = mix(tint.rgb * 0.7, tint.rgb * 1.25, h) + glow * 0.25;
	EMISSION = tint.rgb * 0.18 + vec3(0.6, 0.9, 1.0) * glow * 0.12;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALPHA = clamp(tint.a + fres * 0.25, 0.0, 0.7);
}
"""

const SURFACE_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 9.0 + TIME * 2.0) * 0.006 + sin(wpos.z * 11.0 - TIME * 1.7) * 0.006;
}
void fragment() {
	float r = sin(wpos.x * 22.0 + TIME * 3.0) * sin(wpos.z * 19.0 - TIME * 2.4);
	ALBEDO = vec3(0.55, 0.85, 0.9) + r * 0.08;
	EMISSION = vec3(0.12, 0.3, 0.32) * (0.6 + 0.4 * r);
	ROUGHNESS = 0.05;
	ALPHA = 0.45;
}
"""

const FISH_CODE := """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float w = sin(TIME * 9.0 + INSTANCE_CUSTOM.x * 6.28) * 0.05;
	VERTEX.x += w * smoothstep(-0.05, 0.25, VERTEX.z) * 2.0;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.15;
	ROUGHNESS = 0.4;
}
"""

var main: Node
var fish: MultiMeshInstance3D
var bubbles: CPUParticles3D
var _paths: Array = []        # per fish: [radius scale, height, speed, phase, wobble]
var _t := 0.0
var _wmat: ShaderMaterial


func setup(m: Node) -> void:
	main = m
	name = "Aquarium"
	# the water volume (an elliptic cylinder) and its surface
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = Y1 - Y0
	cyl.radial_segments = 40
	cyl.rings = 1
	_wmat = ShaderMaterial.new()
	_wmat.shader = _shader(WATER_CODE)
	var vol := MeshInstance3D.new()
	vol.name = "TankWater"
	vol.mesh = cyl
	vol.material_override = _wmat
	vol.scale = Vector3(RX, 1.0, RZ)
	vol.position = CENTER + Vector3(0, (Y0 + Y1) * 0.5, 0)
	vol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vol)
	var top := CylinderMesh.new()
	top.top_radius = 1.0
	top.bottom_radius = 1.0
	top.height = 0.002
	top.radial_segments = 40
	var smat := ShaderMaterial.new()
	smat.shader = _shader(SURFACE_CODE)
	var surf := MeshInstance3D.new()
	surf.name = "TankSurface"
	surf.mesh = top
	surf.material_override = smat
	surf.scale = Vector3(RX, 1.0, RZ)
	surf.position = CENTER + Vector3(0, Y1, 0)
	surf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surf)
	# bubbles from two air stones on the bottom
	bubbles = CPUParticles3D.new()
	bubbles.name = "Bubbles"
	bubbles.amount = 48
	bubbles.lifetime = 2.6
	bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	bubbles.emission_box_extents = Vector3(0.05, 0.02, 0.05)
	bubbles.direction = Vector3.UP
	bubbles.spread = 6.0
	bubbles.gravity = Vector3(0, 0.6, 0)
	bubbles.initial_velocity_min = 0.45
	bubbles.initial_velocity_max = 0.75
	bubbles.scale_amount_min = 0.5
	bubbles.scale_amount_max = 1.4
	var bm := SphereMesh.new()
	bm.radius = 0.012
	bm.height = 0.024
	bm.radial_segments = 6
	bm.rings = 3
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.85, 0.97, 1.0, 0.55)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = Color(0.3, 0.45, 0.5)
	bm.material = bmat
	bubbles.mesh = bm
	bubbles.position = CENTER + Vector3(0.75, Y0 + 0.05, 0.15)
	add_child(bubbles)
	var b2 := bubbles.duplicate() as CPUParticles3D
	b2.name = "Bubbles2"
	b2.amount = 24
	b2.position = CENTER + Vector3(-0.8, Y0 + 0.05, -0.2)
	add_child(b2)
	# fish
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _fish_mesh()
	mm.instance_count = FISH
	var cols := [Color(1.0, 0.45, 0.08), Color(0.98, 0.85, 0.12), Color(0.15, 0.45, 1.0), Color(1.0, 0.45, 0.08), Color(0.9, 0.2, 0.5), Color(0.2, 0.85, 0.75), Color(0.98, 0.85, 0.12)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in FISH:
		mm.set_instance_color(i, cols[i % cols.size()])
		mm.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
		_paths.append([rng.randf_range(0.35, 0.8), rng.randf_range(Y0 + 0.35, Y1 - 0.3), rng.randf_range(0.35, 0.7) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU, rng.randf_range(0.05, 0.2)])
	fish = MultiMeshInstance3D.new()
	fish.name = "TankFish"
	fish.multimesh = mm
	var fmat := ShaderMaterial.new()
	fmat.shader = _shader(FISH_CODE)
	fish.material_override = fmat
	fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fish)
	_place_fish(0.0)
	Settings.changed.connect(_on_settings)
	_on_settings()


func _on_settings() -> void:
	_wmat.set_shader_parameter("caustics", 1.0 if Settings.under_fx else 0.0)


func _shader(code: String) -> Shader:
	var s := Shader.new()
	s.code = code
	return s


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(CENTER + Vector3(0, 2, 0)) < ACTIVE
	bubbles.emitting = near
	(get_node("Bubbles2") as CPUParticles3D).emitting = near
	if not near:
		return
	_t += delta
	_place_fish(_t)


func _place_fish(t: float) -> void:
	var mm := fish.multimesh
	for i in FISH:
		var p: Array = _paths[i]
		var a: float = p[3] + t * float(p[2])
		var r: float = p[0]
		var pos := CENTER + Vector3(cos(a) * RX * r, float(p[1]) + sin(t * 0.7 + float(p[3])) * float(p[4]), sin(a) * RZ * r)
		var vel := Vector3(-sin(a) * RX * r, 0.0, cos(a) * RZ * r) * signf(float(p[2]))
		var b := Basis.looking_at(vel.normalized(), Vector3.UP) if vel.length() > 0.001 else Basis()
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * 0.75), pos))


func _fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := [Vector3(0, 0, -0.12), Vector3(0, 0.055, 0.0), Vector3(0, -0.045, 0.0), Vector3(0.022, 0, 0), Vector3(-0.022, 0, 0), Vector3(0, 0, 0.09)]
	var tris := [[0, 1, 3], [0, 3, 2], [0, 2, 4], [0, 4, 1], [5, 3, 1], [5, 2, 3], [5, 4, 2], [5, 1, 4]]
	for t in tris:
		var n: Vector3 = ((v[t[1]] - v[t[0]]).cross(v[t[2]] - v[t[0]])).normalized()
		for k in t:
			st.set_normal(n)
			st.add_vertex(v[k])
	st.set_normal(Vector3.RIGHT)
	st.add_vertex(v[5])
	st.add_vertex(Vector3(0, 0.05, 0.16))
	st.add_vertex(Vector3(0, -0.05, 0.16))
	return st.commit()
