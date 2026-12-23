extends SceneTree
## Pictures of a kit without starting the game: godot --path godot -s tools/kitshot.gd -- <out dir>   (needs a display / xvfb)
func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new()
	root.add_child(w)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ProceduralSkyMaterial.new()
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 1.0
	e.tonemap_exposure = 0.62
	we.environment = e
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 205, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200
	w.add_child(sun)
	var cam := Camera3D.new()
	cam.far = 900
	w.add_child(cam)
	cam.current = true
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1600, 1600)
	sea.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.03, 0.2, 0.32)
	sm.roughness = 0.15
	sea.material_override = sm
	sea.position.y = -3.6
	w.add_child(sea)
	var ex: Node3D = load("res://world/oceankit/ocean_exterior.glb").instantiate()
	var kit: Node3D = load("res://world/oceankit/ocean_kit.glb").instantiate()
	var show: Array = []
	for n in ex.get_children():
		n.get_parent().remove_child(n)
		w.add_child(n)
		(n as Node3D).position = {"oceanarium": Vector3.ZERO, "pier_20m": Vector3(0, 0, -47.6), "ferry": Vector3(-13, -3.4, -62)}.get(String(n.name), Vector3.ZERO)
		show.append(n)
	for q in [["ext_front", Vector3(-26, 17, -112), Vector3(0, 9, 0), 52], ["ext_close", Vector3(5, 3.2, -50), Vector3(0, 9.5, -10), 70], ["ext_top", Vector3(0, 118, -8), Vector3(0, 0, -7.9), 60], ["ext_side", Vector3(-108, 20, 6), Vector3(0, 9, 0), 52]]:
		await _shot(cam, q, out)
	sun.light_energy = 0.12
	(e.sky.sky_material as ProceduralSkyMaterial).sky_energy_multiplier = 0.08
	(e.sky.sky_material as ProceduralSkyMaterial).ground_energy_multiplier = 0.05
	await _shot(cam, ["ext_night", Vector3(-26, 17, -112), Vector3(0, 9, 0), 52], out)
	sun.light_energy = 1.0
	(e.sky.sky_material as ProceduralSkyMaterial).sky_energy_multiplier = 1.0
	(e.sky.sky_material as ProceduralSkyMaterial).ground_energy_multiplier = 1.0
	for n in show:
		(n as Node3D).visible = false
	if OS.get_cmdline_user_args().size() > 1:                  # only the building
		quit()
		return
	sm.albedo_color = Color(0.62, 0.64, 0.68)
	sm.roughness = 0.9
	sea.position.y = -0.02
	for n in kit.get_children():
		n.get_parent().remove_child(n)
		w.add_child(n)
		var bx: AABB = _box(n)
		(n as Node3D).position = -Vector3(bx.get_center().x, 0, bx.get_center().z)
		if bx.position.y < -0.5:
			(n as Node3D).position.y = -bx.position.y
		var r: float = bx.size.length() * 0.5
		var c := Vector3(0, bx.size.y * 0.5, 0)
		await _shot(cam, ["kit_" + String(n.name), c + Vector3(-0.55, 0.38, -0.95).normalized() * r * 2.5, c, 48], out)
		(n as Node3D).visible = false
	quit()


func _box(n: Node) -> AABB:
	return (n as MeshInstance3D).mesh.get_aabb()


func _shot(cam: Camera3D, q: Array, out: String) -> void:
	cam.fov = q[3]
	cam.look_at_from_position(q[1], q[2], Vector3.UP if absf((q[2] - q[1]).normalized().y) < 0.99 else Vector3.FORWARD)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, q[0]])
