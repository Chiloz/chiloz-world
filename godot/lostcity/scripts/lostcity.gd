extends Node3D
## THE LOST CITY, full quality first look (its own scene: nothing of Kopala is loaded with it, and Kopala never loads this).
## plan.json says where everything stands, seabed.bin is the ground, kit/*.glb are the pieces (lostcity/README.md).
## Swim: WASD + mouse, Space up, C down, Shift fast, Esc frees the mouse.
## Shots:  godot --path . res://lostcity/lostcity.tscn -- --lcshot=OUTDIR [--only=name]

const D := "res://lostcity/"
const LIFE_SCHOOLS := [Vector3(30, 44, 268), Vector3(-34, 66, 150), Vector3(60, 46, 120), Vector3(-20, 28, 372), Vector3(120, 40, -90), Vector3(-140, 52, -60)]
const SHOTS := {
	"avenue": [Vector3(5, 22, 366), Vector3(-5, 60, 120), 66.0],
	"arrival": [Vector3(-46, 88, 500), Vector3(8, 40, 170), 60.0],
	"kraken": [Vector3(-8, 24, 236), Vector3(-60, 50, 194), 78.0],
	"palace": [Vector3(-7, 13, 172), Vector3(2, 66, 0), 72.0],
	"street": [Vector3(3, 5.5, 330), Vector3(-9, 13, 262), 70.0],
}

var n := 0
var step := 1.0
var hs := PackedFloat32Array()
var mats := {}
var cam: Camera3D
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.05
var whales: Array[Node3D] = []
var shot_dir := ""
var env: Environment


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lcshot="):
			shot_dir = a.trim_prefix("--lcshot=")
	_materials()
	_water()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(D + "plan.json"))
	_ground(plan)
	for k in plan.items:
		_place(k, plan.items[k])
	_life()
	_lights(plan)
	cam = Camera3D.new()
	cam.far = 1500.0
	cam.near = 0.1
	cam.fov = 70.0
	add_child(cam)
	cam.position = Vector3(0, 16, 470)
	cam.make_current()
	if shot_dir != "":
		if "--lite" in OS.get_cmdline_user_args():      # software rendering: cheap settings, same scene
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			env.ssil_enabled = false
		print("built in ", Time.get_ticks_msec(), " ms")
		_shots()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _shader(file: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(D + "shaders/" + file + ".gdshader")
	for t in ["stone_n", "stone_m", "sand_n", "sand_m", "caustics"]:
		m.set_shader_parameter(t, load(D + "tex/" + t + ".png"))
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func _materials() -> void:
	mats = {
		"stone": _shader("stone"),
		"rock": _shader("stone", {"tint": Color(0.36, 0.35, 0.31), "tint2": Color(0.14, 0.16, 0.16), "blocks": 0.0, "growth": 1.1}),
		"gold": _shader("stone", {"tint": Color(1.0, 0.72, 0.28), "tint2": Color(0.72, 0.46, 0.16), "metal": 1.0, "rough": 0.3, "blocks": 0.0, "growth": 0.55}),
		"shell": _shader("stone", {"tint": Color(0.20, 0.56, 0.56), "tint2": Color(0.05, 0.25, 0.32), "metal": 0.35, "rough": 0.36, "blocks": 0.0, "growth": 0.6}),
		"glow_warm": _shader("glow", {"col": Color(1.0, 0.40, 0.08), "power": 2.6}),
		"glow_cyan": _shader("glow", {"col": Color(0.05, 0.62, 1.0), "power": 2.0}),
		"coral": _shader("coral"),
		"coral_tip": _shader("coral", {"tip": 1.0}),
		"flesh": _shader("flesh"),
		"sucker": _shader("flesh", {"sucker": 1.0}),
		"whale": _shader("flesh", {"whale": 1.0}),
		"kelp": _shader("kelp"),
		"fish": _shader("fish"),
		"jelly": _shader("jelly"),
	}


func _water() -> void:
	var e := Environment.new()
	env = e
	var sky := Sky.new()
	sky.sky_material = _shader("water_sky")
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.35
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.3
	e.fog_enabled = true
	e.fog_light_color = Color(0.008, 0.105, 0.19)
	e.fog_density = 0.0021
	e.fog_sky_affect = 0.25
	e.fog_aerial_perspective = 0.35
	e.fog_sun_scatter = 0.25
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.0019
	e.volumetric_fog_albedo = Color(0.45, 0.85, 0.95)
	e.volumetric_fog_length = 260.0
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_ambient_inject = 0.12
	e.ssao_enabled = true
	e.ssao_radius = 2.2
	e.ssao_intensity = 2.4
	e.ssil_enabled = true
	e.glow_enabled = true
	e.glow_intensity = 0.75
	e.glow_bloom = 0.06
	e.glow_hdr_threshold = 1.1
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.12
	e.adjustment_saturation = 1.18
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.look_at_from_position(Vector3(0.30, 0.90, 0.31), Vector3.ZERO)
	sun.light_color = Color(0.80, 0.97, 0.94)
	sun.light_energy = 1.75
	sun.light_angular_distance = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)


func height(x: float, z: float) -> float:
	var h := (n - 1) * step * 0.5
	var fx := clampf((x + h) / step, 0.0, n - 1.001)
	var fz := clampf((z + h) / step, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	return lerpf(lerpf(hs[j * n + i], hs[j * n + i + 1], fx - i), lerpf(hs[(j + 1) * n + i], hs[(j + 1) * n + i + 1], fx - i), fz - j)


func _ground(plan: Dictionary) -> void:
	n = int(plan.n)
	step = float(plan.step)
	hs = FileAccess.get_file_as_bytes(D + "seabed.bin").to_float32_array()
	var half := (n - 1) * step * 0.5
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var ix := PackedInt32Array()
	v.resize(n * n)
	nn.resize(n * n)
	ix.resize((n - 1) * (n - 1) * 6)
	var c := 0
	for j in n:
		for i in n:
			var k := j * n + i
			v[k] = Vector3(i * step - half, hs[k], j * step - half)
			var l := hs[k - 1] if i > 0 else hs[k]
			var r := hs[k + 1] if i < n - 1 else hs[k]
			var u := hs[k - n] if j > 0 else hs[k]
			var d := hs[k + n] if j < n - 1 else hs[k]
			nn[k] = Vector3(l - r, 2.0 * step, u - d).normalized()
			if i < n - 1 and j < n - 1:
				for q in [k, k + 1, k + n, k + 1, k + n + 1, k + n]:
					ix[c] = q
					c += 1
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = nn
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, _shader("seabed"))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.name = "Seabed"
	add_child(mi)


func _mesh(model: String) -> Mesh:
	var s: Node = load(D + "kit/" + model + ".glb").instantiate()
	var mi: MeshInstance3D = s.find_children("*", "MeshInstance3D", true, false)[0]
	var m := mi.mesh
	for i in m.get_surface_count():
		var nm := m.surface_get_material(i).resource_name
		assert(mats.has(nm), model + ": no material for " + nm)
		m.surface_set_material(i, mats[nm])
	s.free()
	return m


## one draw per piece and patch of city (150 m cells), so what is behind you or lost in the blue is not drawn
func _place(model: String, list: Array) -> void:
	var m := _mesh(model)
	var small := model.begins_with("coral") or model.begins_with("kelp") or model.begins_with("lamp")
	var cells := {}
	for p in list:
		var key := Vector2i(floori(p[0] / 150.0), floori(p[2] / 150.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(p)
	for key in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = cells[key].size()
		var org := Vector3(key.x * 150.0 + 75.0, 0, key.y * 150.0 + 75.0)
		for i in mm.instance_count:
			var p: Array = cells[key][i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, p[3]).scaled(Vector3.ONE * p[4]), Vector3(p[0], p[1], p[2]) - org))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = org
		mi.name = "%s_%d_%d" % [model, key.x, key.y]
		if small:
			mi.visibility_range_end = 420.0
		add_child(mi)


func _custom(mesh: Mesh, count: int, fill: Callable, at := Vector3.ZERO, r := 400.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		fill.call(mm, i)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -r, Vector3.ONE * r * 2.0)
	add_child(mi)
	return mi


func _life() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rnd := func(mm: MultiMesh, i: int) -> void:
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var fish := _mesh("fish")
	for s in LIFE_SCHOOLS:
		_custom(fish, 340, rnd, s, 45.0)
	var q := QuadMesh.new()
	q.material = _shader("snow")
	_custom(q, 5000, rnd, Vector3.ZERO, 2000.0)
	var sh := QuadMesh.new()
	sh.material = _shader("shaft", {"power": 0.12})
	_custom(sh, 46, func(mm: MultiMesh, i: int) -> void:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 380.0
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(cos(a) * r, 150.0, sin(a) * r + 90.0)))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(16.0, 52.0), 0, 0)), Vector3.ZERO, 900.0)
	var jm := _mesh("jelly")
	for i in 60:
		var mi := MeshInstance3D.new()
		mi.mesh = jm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var x := rng.randf_range(-130, 130)
		var z := rng.randf_range(110, 430)
		mi.position = Vector3(x, height(x, z) + rng.randf_range(14, 70), z)
		mi.scale = Vector3.ONE * rng.randf_range(0.8, 2.6)
		mi.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		add_child(mi)
	var wm := _mesh("whale")
	for i in 2:
		var w := MeshInstance3D.new()
		w.mesh = wm
		w.scale = Vector3.ONE * [1.25, 0.8][i]
		add_child(w)
		whales.append(w)
	_swim_whales(0.0)


func _swim_whales(t: float) -> void:
	for i in whales.size():
		var a: float = t * 0.018 + [1.02, 0.80][i]
		var r: float = [175.0, 205.0][i]
		var c := Vector3(cos(a) * r, 118.0 + i * 16.0 + sin(t * 0.1 + i) * 5.0, sin(a) * r + 30.0)
		whales[i].position = c
		whales[i].basis = Basis.looking_at(Vector3(-sin(a), 0.05, cos(a)).normalized()).rotated(Vector3.UP, 0.0).scaled(Vector3.ONE * [1.25, 0.8][i])


func _lights(plan: Dictionary) -> void:
	for p in plan.items.lamp:
		if absf(p[0]) < 20.0 and p[2] > 100.0:
			_omni(Vector3(p[0], p[1] + 9.2, p[2]), Color(0.25, 0.85, 1.0), 5.0, 20.0)
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		_omni(Vector3(cos(a) * 44.0, 36.0, sin(a) * 44.0), Color(1.0, 0.58, 0.22), 14.0, 42.0)
		if i % 2 == 0:
			_omni(Vector3(cos(a) * 40.0, 70.0, sin(a) * 40.0), Color(0.3, 0.88, 1.0), 12.0, 46.0)
	_omni(Vector3(0, 32, 92), Color(1.0, 0.6, 0.25), 6.0, 46.0)
	_omni(Vector3(0, 122, 14), Color(0.3, 0.9, 1.0), 7.0, 40.0)
	for s in [-1.0, 1.0]:
		_omni(Vector3(s * 21.0, 16, 408), Color(0.25, 0.85, 1.0), 6.0, 30.0)
	_omni(Vector3(-46, 14, 214), Color(1.0, 0.28, 0.2), 7.0, 42.0)


func _omni(at: Vector3, c: Color, e: float, r: float) -> void:
	var o: OmniLight3D = OmniLight3D.new()
	o.position = at
	o.light_color = c
	o.light_energy = e
	o.omni_range = r
	o.omni_attenuation = 1.3
	o.light_volumetric_fog_energy = 0.7
	o.distance_fade_enabled = true
	o.distance_fade_begin = 320.0
	add_child(o)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= ev.relative.x * 0.0024
		pitch = clampf(pitch - ev.relative.y * 0.0024, -1.45, 1.45)
	elif ev is InputEventMouseButton and ev.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(dt: float) -> void:
	_swim_whales(Time.get_ticks_msec() / 1000.0 if shot_dir == "" else 0.0)
	if shot_dir != "" or cam == null:
		return
	var k := func(a: Key, b: Key) -> float: return float(Input.is_physical_key_pressed(a)) - float(Input.is_physical_key_pressed(b))
	cam.basis = Basis.from_euler(Vector3(pitch, yaw, sin(Time.get_ticks_msec() * 0.0009) * 0.012))
	var want: Vector3 = cam.basis * Vector3(k.call(KEY_D, KEY_A), 0, k.call(KEY_S, KEY_W)) + Vector3.UP * k.call(KEY_SPACE, KEY_C)
	vel = vel.lerp(want.limit_length() * (34.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 11.0), 1.0 - exp(-dt * 2.2))
	cam.position += vel * dt
	cam.position.y = clampf(cam.position.y, height(cam.position.x, cam.position.z) + 1.7, 230.0)
	cam.position.x = clampf(cam.position.x, -640, 640)
	cam.position.z = clampf(cam.position.z, -640, 660)


func _shots() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for k in SHOTS:
		if only != "" and not k in only.split(","):
			continue
		cam.fov = SHOTS[k][2]
		cam.look_at_from_position(SHOTS[k][0], SHOTS[k][1])
		for i in (5 if "--lite" in OS.get_cmdline_user_args() else 12):                        # fog, glow and SSIL need a few frames to settle
			await RenderingServer.frame_post_draw
			print("frame ", i, " ", Time.get_ticks_msec())
		get_viewport().get_texture().get_image().save_png(shot_dir + "/" + k + ".png")
		print("shot ", k, " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
