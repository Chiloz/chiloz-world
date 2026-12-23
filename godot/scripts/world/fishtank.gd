extends Node3D
## Water, light and fish for one "aquarium_wall_4m" of the villa kit (its glass looks to local -Z). 2026-12-22.
## 2026-12-23: the ocean's own fish (scripts/world/fishkit.gd) and moving water instead of flat paper fish in a blue box.

const FishKit := preload("res://scripts/world/fishkit.gd")
var _schools: Array = []
var _t := 0.0
var _seed := 0.0
const N := 15


func _ready() -> void:
	_seed = position.x * 3.7 + position.z
	var w := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.76, 1.92, 0.7)
	w.mesh = bm
	w.position = Vector3(0, 1.86, 0.0)
	var m := FishKit.water()
	w.material_override = m
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)
	for k in FishKit.KINDS.size():
		var mm := FishKit.school(k, N / 3)
		mm.visibility_range_end = 45.0
		add_child(mm)
		_schools.append(mm)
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
		var sp := 0.16 + fmod(i * 0.37 + _seed, 0.22)
		var a := _t * sp + i * 2.1 + _seed
		var c := cos(a)
		# out and back along the glass; turning round takes a moment (the nose swings through, no flipping)
		var dir := Vector3(signf(c) * maxf(absf(c), 0.05), 0.0, 0.45 * (1.0 - absf(c)) * signf(sin(a)))
		var pos := Vector3(sin(a) * 1.45, 1.15 + fmod(i * 0.61, 1.3) + sin(a * 2.3) * 0.06, -0.12 + fmod(i * 0.29, 0.26))
		var size := 0.26 + 0.2 * fmod(i * 0.53, 1.0)
		(_schools[i % 3] as MultiMeshInstance3D).multimesh.set_instance_transform(i / 3, Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP).scaled(Vector3.ONE * size), pos))
