@tool
extends EditorScenePostImport
## Runs when Godot imports a baked world chunk (world/world_*.glb).
## Gives every solid mesh a trimesh collision body, so the player can walk on the ground,
## up stairs and into walls, and gives water meshes the Chiloz water shader.
## Collisions are built once at import time and cached, so the game does no work for them at start.

const WATER_SHADER := preload("res://shaders/water.gdshader")

## Meshes whose names contain one of these never block the player.
const NO_COLLIDE := ["WATER_", "leaf", "Leaf", "foliage", "glass_light", "beam", "halo", "glow", "sky"]


func _post_import(scene: Node) -> Object:
	var solid := 0
	var water := 0
	for node in _meshes(scene):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.name.begins_with("WATER_"):
			mi.material_override = _water_material(String(mi.name))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water += 1
			continue
		if _skip(String(mi.name)):
			continue
		var shape := mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.name = "col"
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
		body.owner = scene
		cs.owner = scene
		solid += 1
	print("[world import] %s: %d solid meshes, %d water" % [scene.name, solid, water])
	return scene


func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _skip(n: String) -> bool:
	for k in NO_COLLIDE:
		if n.contains(k):
			return true
	return false


func _water_material(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	if n.contains("sea"):
		m.set_shader_parameter("shallow", Color(0.16, 0.62, 0.66))
		m.set_shader_parameter("deep", Color(0.03, 0.2, 0.36))
		m.set_shader_parameter("wave_height", 0.18)
		m.set_shader_parameter("wave_scale", 0.06)
	elif n.contains("lake") or n.contains("stream"):
		m.set_shader_parameter("shallow", Color(0.22, 0.5, 0.42))
		m.set_shader_parameter("deep", Color(0.05, 0.22, 0.24))
		m.set_shader_parameter("wave_height", 0.03)
		m.set_shader_parameter("wave_scale", 0.2)
	else:  # pools
		m.set_shader_parameter("shallow", Color(0.35, 0.82, 0.92))
		m.set_shader_parameter("deep", Color(0.1, 0.48, 0.72))
		m.set_shader_parameter("wave_height", 0.01)
		m.set_shader_parameter("wave_scale", 0.5)
	return m
