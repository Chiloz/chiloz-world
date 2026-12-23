extends RefCounted
## The ocean's fish (Quaternius, CC0, godot/life/sea) for tanks: the rest pose of the three small ones as plain meshes, drawn as
## MultiMeshes (one draw call per surface for a whole school) with the swimming done in the shader. Nose to local -Z, 1 unit long.

const KINDS := ["fish3", "fish1", "fish2"]                       # clownfish first
const SWIM := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 col : source_color;
void vertex() {
	float bend = smoothstep(-0.25, 0.5, VERTEX.z);
	VERTEX.x += sin(TIME * 7.0 + INSTANCE_CUSTOM.x * 6.28 - VERTEX.z * 4.0) * 0.09 * bend;
}
void fragment() {
	ALBEDO = col;
	EMISSION = col * 0.22;
	ROUGHNESS = 0.45;
}
"""
const WATER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float net(vec2 p) {
	p += vec2(sin(p.y * 1.7 + TIME * 0.7), sin(p.x * 1.9 - TIME * 0.6)) * 0.5;
	return pow(1.0 - abs(sin(p.x * 2.1 + TIME * 0.5) * 0.5 + sin(p.y * 2.6 - TIME * 0.4 + p.x) * 0.5), 6.0);
}
void fragment() {
	float light = net(vec2(w.x + w.z, w.y * 0.6) * 2.2);          // light that ripples through the water
	float up = clamp(UV.y, 0.0, 1.0);
	vec3 c = mix(vec3(0.10, 0.62, 0.72), vec3(0.01, 0.16, 0.34), up);
	ALBEDO = c;
	EMISSION = c * 0.45 + vec3(0.35, 0.75, 0.8) * light * 0.35;
	ROUGHNESS = 0.05;
	ALPHA = 0.30 + light * 0.10;
}
"""
static var _mesh := {}
static var _sh_swim: Shader
static var _sh_water: Shader


static func mesh(k: int) -> ArrayMesh:
	if _mesh.has(k):
		return _mesh[k]
	if _sh_swim == null:
		_sh_swim = Shader.new()
		_sh_swim.code = SWIM
	var root: Node = (load("res://life/sea/%s.fbx" % KINDS[k]) as PackedScene).instantiate()
	var src := (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var box := src.get_aabb()
	# the model lies along Y with its back to one side of Z (rest pose of the skin): long axis -> Z, height -> Y
	var x := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, HEAD), Vector3(0, UP, 0)), Vector3.ZERO).scaled(Vector3.ONE / box.size.y)
	x.origin = -(x.basis * box.get_center())
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i] = x * v[i]
			n[i] = (x.basis * n[i]).normalized()
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = v
		b[Mesh.ARRAY_NORMAL] = n
		b[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		var m := ShaderMaterial.new()
		m.shader = _sh_swim
		m.set_shader_parameter("col", (src.surface_get_material(s) as StandardMaterial3D).albedo_color)
		out.surface_set_material(s, m)
	root.free()
	_mesh[k] = out
	return out


const HEAD := -1.0
const UP := 1.0


static func school(k: int, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh(k)
	mm.instance_count = n
	for i in n:
		mm.set_instance_custom_data(i, Color(fmod(i * 0.377 + k * 0.21, 1.0), 0, 0, 0))
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


static func water() -> ShaderMaterial:
	if _sh_water == null:
		_sh_water = Shader.new()
		_sh_water.code = WATER
	var m := ShaderMaterial.new()
	m.shader = _sh_water
	return m
