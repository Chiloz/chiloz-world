extends Node3D
## G11: flags that show the wind. Two lifeguard flags (red over yellow) on Samfya Beach; their poles turn so the
## cloth streams downwind, and shaders/flag.gdshader ripples it faster and straighter the stronger the wind.
## Add more spots to SPOTS (x, z) to put flags elsewhere.

const SPOTS := [Vector2(262.0, -60.0), Vector2(262.0, -90.0)]
const POLE_H := 5.0

var main: Node
var poles: Array = []


func setup(m: Node) -> void:
	main = m
	var space := get_world_3d().direct_space_state
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/flag.gdshader")
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(1.4, 0.9)
	cloth.subdivide_width = 14
	cloth.subdivide_depth = 4
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.center_offset = Vector3(0.7, 0.0, 0.0)
	cloth.material = mat
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.035
	pole_mesh.bottom_radius = 0.045
	pole_mesh.height = POLE_H
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.85, 0.86, 0.88)
	pole_mat.metallic = 0.6
	pole_mat.roughness = 0.35
	pole_mesh.material = pole_mat
	for sp in SPOTS:
		var q := PhysicsRayQueryParameters3D.create(Vector3(sp.x, 60.0, sp.y), Vector3(sp.x, -20.0, sp.y), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var root := Node3D.new()
		root.name = "Flag"
		add_child(root)
		root.global_position = hit.position
		var pole := MeshInstance3D.new()
		pole.mesh = pole_mesh
		pole.position = Vector3(0, POLE_H * 0.5, 0)
		root.add_child(pole)
		var flag := MeshInstance3D.new()
		flag.mesh = cloth
		flag.position = Vector3(0.03, POLE_H - 0.5, 0)
		root.add_child(flag)
		poles.append(root)


func _process(delta: float) -> void:
	if main == null or main.weather == null:
		return
	var w: Vector2 = main.weather.wind_dir
	var yaw := atan2(-w.y, w.x)            # the flag's +X (away from the pole) points downwind
	for r in poles:
		(r as Node3D).rotation.y = lerp_angle((r as Node3D).rotation.y, yaw, 1.0 - exp(-delta * 1.5))
