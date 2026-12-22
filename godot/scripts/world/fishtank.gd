extends Node3D
## Water, light and fish for one "aquarium_wall_4m" of the villa kit (its glass looks to local -Z). 2026-12-22.

var _fish: MultiMeshInstance3D
var _t := 0.0
var _seed := 0.0
const N := 14
const COL := [Color("ffb52e"), Color("4fc3ff"), Color("ff6f61"), Color("f4f4f0"), Color("ffd83d")]


func _ready() -> void:
	_seed = position.x * 3.7 + position.z
	var w := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.76, 1.92, 0.7)
	w.mesh = bm
	w.position = Vector3(0, 1.86, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.5, 0.8, 0.28)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.05, 0.4, 0.75)
	m.emission_energy_multiplier = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	w.material_override = m
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)
	var st := SurfaceTool.new()                                    # a small flat fish, nose to +X
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [Vector3(0.13, 0, 0), Vector3(0.03, 0.06, 0), Vector3(-0.08, 0.015, 0), Vector3(-0.15, 0.06, 0), Vector3(-0.15, -0.06, 0), Vector3(-0.08, -0.015, 0), Vector3(0.03, -0.06, 0)]
	for s in [1.0, -1.0]:
		var mid := Vector3(0.01, 0, 0.022 * s)
		for i in ring.size():
			st.add_vertex(mid)
			st.add_vertex(ring[i])
			st.add_vertex(ring[(i + 1) % ring.size()])
	st.generate_normals()
	var fm := StandardMaterial3D.new()
	fm.vertex_color_use_as_albedo = true
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.emission_enabled = true
	fm.emission = Color(0.25, 0.25, 0.25)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = st.commit()
	mm.instance_count = N
	for i in N:
		mm.set_instance_color(i, COL[i % COL.size()])
	_fish = MultiMeshInstance3D.new()
	_fish.multimesh = mm
	_fish.material_override = fm
	_fish.visibility_range_end = 45.0
	add_child(_fish)
	var o := OmniLight3D.new()
	o.position = Vector3(0, 2.2, -1.2)
	o.omni_range = 6.0
	o.light_color = Color(0.3, 0.7, 1.0)
	o.light_energy = 0.8
	add_child(o)


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(global_position) > 2000.0:
		return
	_t += dt
	for i in N:
		var sp := 0.25 + fmod(i * 0.37 + _seed, 0.3)
		var a := _t * sp + i * 2.1 + _seed
		var x := sin(a) * 1.55
		var dir := signf(cos(a))
		var b := Basis(Vector3.UP, 0.0 if dir > 0 else PI)
		_fish.multimesh.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * (0.8 + fmod(i * 0.53, 0.9))),
			Vector3(x, 1.15 + fmod(i * 0.61, 1.35) + sin(a * 2.3) * 0.06, -0.16 + fmod(i * 0.29, 0.34))))
