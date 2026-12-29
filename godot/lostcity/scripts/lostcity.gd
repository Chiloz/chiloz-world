extends Node3D
## THE LOST CITY, full quality first look (its own scene: nothing of Kopala is loaded with it, and Kopala never loads this).
## plan.json says where everything stands, seabed.bin is the ground, kit/*.glb are the pieces (lostcity/README.md).
## Swim: WASD + mouse, Space up, C down, Shift fast, Esc frees the mouse.
## Shots:  godot --path . res://lostcity/lostcity.tscn -- --lcshot=OUTDIR [--only=name]

const D := "res://lostcity/"
## the kraken sits in its nest beside the tower it holds, watching the avenue. x, height of its middle, z
const KRAKEN := Vector3(-74, 46, 266)
const KRAKEN_SIZE := 82.0
## guards hold their place and look down the road; patrols swim rings: centre, radius, height over ground, how many, way round
const GUARDS := [Vector3(-10, 8, 414), Vector3(10, 8, 414), Vector3(-9, 7, 112), Vector3(9, 7, 112), Vector3(-6, 15, 101), Vector3(6, 15, 101)]
const PATROLS := [[Vector3(0, 0, 300), 24.0, 9.0, 4, 1.0], [Vector3(30, 0, 190), 46.0, 24.0, 3, -1.0], [Vector3(0, 0, 0), 118.0, 14.0, 8, 1.0], [Vector3(0, 0, 0), 250.0, 11.0, 9, -1.0]]
const SOLID := ["palace", "gate", "tower", "house", "ruin", "rock"]
## the real cast (tools/godot/lostcity/cast): each one appears as soon as its kit/<name>.glb is there. Until then the stand-ins
## mermaid_warrior and kraken fill in for fighter and mfinshi.
## name: size in metres, shader kind (2 = standing, breathes), [x, z, metres off the ground or NAN = palace terrace, look x, look z]
const TERRACE := 24.4
const CAST := {
	"king": [5.6, 2.0, [[-2.2, 45.0, NAN, 0.08, 1.0]]],
	"queen": [5.3, 2.0, [[2.2, 45.0, NAN, -0.08, 1.0]]],
	"fins": [4.2, 2.0, [[-15.5, 372.0, 0.0, 0.5, 1.0], [15.5, 372.0, 0.0, -0.5, 1.0], [-15.5, 322.0, 0.0, 1.0, 0.3], [15.5, 288.0, 0.0, -1.0, 0.3],
		[-15.5, 236.0, 0.0, 1.0, 0.4], [15.5, 204.0, 0.0, -1.0, 0.4], [-15.5, 138.0, 0.0, 0.6, 1.0], [15.5, 138.0, 0.0, -0.6, 1.0]]],
	# Ask and Answer: their own door (to the island in the sky) is not built yet, so they wait beside the palace stair
	"guard": [17.0, 2.0, [[-30.0, 100.0, 0.0, 0.35, 1.0]]],
}
const LIFE_SCHOOLS := [Vector3(30, 44, 268), Vector3(-34, 66, 150), Vector3(60, 46, 120), Vector3(-20, 28, 372), Vector3(120, 40, -90), Vector3(-140, 52, -60)]
const SHOTS := {
	"mfinshi": [Vector3(20, 14, 352), Vector3(-70, 44, 266), 58.0],
	"mfinshi_face": [Vector3(-26, 62, 318), Vector3(-73, 72, 266), 46.0],
	"terrace": [Vector3(0.6, 27.4, 54.5), Vector3(0, 27.3, 45), 52.0],
	"stair": [Vector3(-14, 9, 146), Vector3(-26, 9, 100), 60.0],
	"police": [Vector3(-11.8, 3.2, 378.6), Vector3(-15.5, 2.4, 372), 50.0],
	"avenue": [Vector3(5, 22, 366), Vector3(-5, 60, 120), 66.0],
	"arrival": [Vector3(-46, 88, 500), Vector3(8, 40, 170), 60.0],
	"kraken": [Vector3(-8, 24, 236), Vector3(-60, 50, 194), 78.0],
	"palace": [Vector3(-7, 13, 172), Vector3(2, 66, 0), 72.0],
	"mermaids": [Vector3(-6.6, 3.4, 420.5), Vector3(-7.4, 4.6, 414), 58.0],
	"patrol": [Vector3.ZERO, Vector3.ZERO, 46.0],
	"nest": [Vector3(4, 15, 338), Vector3(-62, 45, 266), 70.0],
	"street": [Vector3(3, 5.5, 330), Vector3(-9, 13, 262), 70.0],
}

var n := 0
var step := 1.0
var hs := PackedFloat32Array()
var mats := {}
var cam: Camera3D
var body: CharacterBody3D
signal finished                    # everything stands (gate.gd clears the fog)
signal step_done(k: float)
var played := false                # entered from the game (gate.gd): your own character, words, the way home
var built := false
var light := false                 # weak machine: OpenGL, or Graphics on Low / Medium
var words: CanvasLayer
var people: Array = []             # who talks: {who, n, r}
var _leaving := false
var _sun: DirectionalLight3D
var _lod_was := 1.0
var _slow := 0.0
var _eased := 0
var patrol: Array = []
var yaw := 0.0
var pitch := 0.05
var whales: Array[Node3D] = []
var shot_dir := ""
var walltest := false
var plan_items := {}
var vel := Vector3.ZERO
var env: Environment


func _ready() -> void:
	played = played or "--play" in OS.get_cmdline_user_args()          # straight in, without Kopala
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lcshot="):
			shot_dir = a.trim_prefix("--lcshot=")
	light = not "--full" in OS.get_cmdline_user_args() and shot_dir == "" and (RenderingServer.get_current_rendering_method() == "gl_compatibility" or Settings.preset != "high")
	if "--light" in OS.get_cmdline_user_args():
		light = true
	_materials()
	_water()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(D + "plan.json"))
	plan_items = plan.items
	_ground(plan)
	var done := 0
	for k in plan.items:
		_place(k, plan.items[k])
		done += 1
		if played:
			step_done.emit(float(done) / (plan.items.size() + 3))
			await get_tree().process_frame
	_life()
	if played:
		await get_tree().process_frame
	_people()
	_lights(plan)
	if played:
		_play()
		return
	cam = Camera3D.new()
	cam.far = 1500.0
	cam.near = 0.1
	cam.fov = 70.0
	add_child(cam)
	body = CharacterBody3D.new()               # the diver: a ball that slides along walls
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.8
	cs.shape = ball
	body.add_child(cs)
	add_child(body)
	body.position = Vector3(0, 16, 470)
	cam.make_current()
	if "--walltest" in OS.get_cmdline_user_args():
		_walltest()
	elif shot_dir != "":
		if "--lite" in OS.get_cmdline_user_args():      # software rendering: cheap settings, same scene
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			env.ssil_enabled = false
		print("built in ", Time.get_ticks_msec(), " ms")
		_shots()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## in from the game: your own character in front of the gate
func _play() -> void:
	body = preload("res://lostcity/scripts/diver.gd").new()
	add_child(body)
	body.setup(self)
	body.position = Vector3(0, 34, 520)
	cam = body.cam
	if light:
		cam.far = 420.0
	cam.make_current()
	_lod_was = get_viewport().mesh_lod_threshold
	get_viewport().mesh_lod_threshold = maxf(_lod_was, 4.0 if light else 2.0)
	_sun.directional_shadow_max_distance = 240.0
	words = preload("res://lostcity/scripts/hud.gd").new()
	add_child(words)
	words.setup(self)
	var a := AudioStreamPlayer.new()
	a.stream = load(D + "sound/lost_city_underwater.mp3")
	if a.stream is AudioStreamMP3:
		a.stream.loop = true
	a.volume_db = -80.0 if Settings.mute else linear_to_db(maxf(0.0001, Settings.vol_master * Settings.vol_ambience))
	add_child(a)
	a.play()
	built = true
	step_done.emit(1.0)
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--playshot="):               # --playshot=DIR [--at=x,y,z --yaw=r --pitch=r]: what a player sees
			_play_shots(x.trim_prefix("--playshot="))
	finished.emit()


func _exit_tree() -> void:
	if played and built:
		get_viewport().mesh_lod_threshold = _lod_was


## too slow for 6 seconds on end: the city gets lighter by itself, in three steps, and says so once
func _process(dt: float) -> void:
	if not built or not played or _leaving or _eased >= 3 or DisplayServer.get_name() == "headless":
		return
	_slow = _slow + dt if Engine.get_frames_per_second() < 24 else maxf(0.0, _slow - dt * 2.0)
	if _slow > 6.0:
		_slow = 0.0
		ease_off()


func ease_off() -> void:
	_eased += 1
	match _eased:
		1:
			env.volumetric_fog_enabled = false
			env.ssil_enabled = false
			env.ssao_enabled = false
			get_viewport().mesh_lod_threshold = 5.0
			words.tell("Made the sea lighter for this computer", 4.0)
		2:
			_sun.shadow_enabled = false
			cam.far = 420.0
			env.fog_density = maxf(env.fog_density, 0.0062)
		3:
			get_viewport().mesh_lod_threshold = 10.0
			cam.far = 260.0
			env.fog_density = 0.0095


func _play_shots(dir: String) -> void:
	for q in [["start", Vector3(0, 30, 500), 0.0, -0.05], ["road", Vector3(3, 6, 392), 0.25, 0.12], ["throne", Vector3(0, 27.5, 58), 0.0, 0.02], ["stair", Vector3(-22, 14, 122), 0.35, -0.05]]:
		body.position = q[1]
		body.yaw = q[2]
		body.pitch = q[3]
		for i in 6:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/play_%s.png" % [dir, q[0]])
		print("playshot ", q[0], " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()


func leave() -> void:
	if _leaving:
		return
	_leaving = true
	body.frozen = true
	load(D + "scripts/gate.gd").up(get_tree())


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
	if light:                                          # the look stays, the expensive parts go: thicker blue hides what is not drawn
		e.volumetric_fog_enabled = false
		e.ssao_enabled = false
		e.ssil_enabled = false
		e.fog_density = 0.0062
		e.glow_enabled = Settings.glow
	else:
		e.volumetric_fog_enabled = Settings.volfog
		e.ssao_enabled = Settings.ssao
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.look_at_from_position(Vector3(0.30, 0.90, 0.31), Vector3.ZERO)
	sun.light_color = Color(0.80, 0.97, 0.94)
	sun.light_energy = 1.75
	sun.light_angular_distance = 0.8
	sun.shadow_enabled = not light and Settings.shadows > 0
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)
	_sun = sun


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
	for pre in SOLID:
		if model.begins_with(pre):
			_solid(model, m, list)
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
			mi.visibility_range_end = 150.0 if light else 420.0
		elif light and model != "palace":
			mi.visibility_range_end = 340.0
		add_child(mi)


## real walls: the building's own shape, shared by every copy of it
func _solid(model: String, m: Mesh, list: Array) -> void:
	var shape := m.create_trimesh_shape()
	shape.backface_collision = true
	for p in list:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = shape
		b.add_child(c)
		b.name = "Solid_" + model
		b.set_meta("at", Vector3(p[0], p[1], p[2]))
		b.transform = Transform3D(Basis(Vector3.UP, p[3]).scaled(Vector3.ONE * p[4]), Vector3(p[0], p[1], p[2]))
		add_child(b)


func _creature(model: String, kind: float) -> Mesh:
	var s: Node = load(D + "kit/" + model + ".glb").instantiate()
	var m: Mesh = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var o: BaseMaterial3D = m.surface_get_material(0)
	m.surface_set_material(0, _shader("creature", {"albedo_t": o.albedo_texture, "normal_t": o.normal_texture, "orm_t": o.roughness_texture, "kind": kind, "light_up": 2.3 if kind < 0.5 else 1.5}))
	s.free()
	return m


func _body(m: Mesh, size: float, at: Vector3, look: Vector3, phase: float, speed: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.scale = Vector3.ONE * size
	add_child(mi)
	mi.set_instance_shader_parameter("phase", phase)
	mi.set_instance_shader_parameter("speed", speed)
	mi.extra_cull_margin = size * 0.3
	_face(mi, size, at, look, 0.0, 0.0)
	return mi


## the models look along +X. lean = how far she tips forward into the swim, roll = banking in the turn
func _face(mi: Node3D, size: float, at: Vector3, look: Vector3, lean: float, roll: float) -> void:
	var yaw_b := Basis(Vector3.UP, atan2(-look.z, look.x))
	mi.transform = Transform3D((yaw_b * Basis(Vector3.RIGHT, roll) * Basis(Vector3.BACK, -lean)).scaled(Vector3.ONE * size), at)


func _people() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	var mm := _creature("fighter" if _has("fighter") else "mermaid_warrior", 0.0)
	for g in GUARDS:
		var gn := _body(mm, rng.randf_range(3.0, 3.4), Vector3(g.x, g.y if g.z < 105.0 else height(g.x, g.z) + g.y - 5.0, g.z), Vector3(-signf(g.x) * 0.25, 0, 1), rng.randf() * 9.0, 0.55)
		people.append({"who": "fighter", "n": gn, "r": 9.0})
	for p in PATROLS:
		for i in (ceili(p[3] / 2.0) if light else p[3]):
			var size := rng.randf_range(2.8, 3.5)
			patrol.append({"n": _body(mm, size, Vector3.ZERO, Vector3.RIGHT, rng.randf() * 9.0, 1.25), "size": size, "p": p, "a": TAU * (i + rng.randf_range(-0.3, 0.3)) / p[3], "r": rng.randf_range(-2.5, 2.5), "y": rng.randf_range(-2.0, 3.0), "v": rng.randf_range(3.0, 4.2)})
	_swim_patrols(0.0)
	if _has("mfinshi"):                                # on his own tentacles, sunk a little into the sand
		var mf := _creature("mfinshi", 3.0)
		var at := Vector3(KRAKEN.x, height(KRAKEN.x, KRAKEN.z) - mf.get_aabb().position.y * KRAKEN_SIZE - 1.6, KRAKEN.z)
		var big := _body(mf, KRAKEN_SIZE, at, Vector3(0.70, 0, 0.71), 0.0, 1.0)
		big.name = "mfinshi"
		people.append({"who": "mfinshi", "n": big, "r": 78.0})
		_post(Vector3(at.x, at.y, at.z), 15.0, KRAKEN_SIZE)
	else:
		_body(_creature("kraken", 1.0), KRAKEN_SIZE, KRAKEN, Vector3(0.62, 0, 0.78), 0.0, 1.0)
	for who in CAST:
		if not _has(who):
			continue
		var m := _creature(who, CAST[who][1])
		for q in CAST[who][2]:
			var foot: float = TERRACE if is_nan(q[2]) else height(q[0], q[1]) + q[2]
			var size: float = CAST[who][0]
			# stood on its feet: the lowest point of the model goes on the ground, wherever its middle is
			var b := _body(m, size, Vector3(q[0], foot - m.get_aabb().position.y * size, q[1]), Vector3(q[3], 0, q[4]), rng.randf() * 9.0, 1.0)
			b.name = who
			b.set_meta("foot", foot)
			people.append({"who": who, "n": b, "r": 9.0 + size})
			_post(Vector3(q[0], foot + size * 0.5, q[1]), size * 0.24, size)


## you bump into them, you do not swim through them
func _post(at: Vector3, r: float, h: float) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var k := CylinderShape3D.new()
	k.radius = r
	k.height = h
	c.shape = k
	b.add_child(c)
	b.position = at
	add_child(b)


func _has(model: String) -> bool:
	return ResourceLoader.exists(D + "kit/" + model + ".glb")


func _swim_patrols(t: float) -> void:
	for q in patrol:
		var p: Array = q.p
		var r: float = p[1] + q.r
		var a: float = q.a + p[4] * t * q.v / r
		var at := Vector3(p[0].x + cos(a) * r, 0, p[0].z + sin(a) * r)
		at.y = height(at.x, at.z) + p[2] + q.y + sin(t * 0.5 + q.a * 5.0) * 0.6
		_face(q.n, q.size, at, Vector3(-sin(a), 0, cos(a)) * p[4], 0.8, 0.22 * p[4])


## --walltest: swims straight at a tower, a house and the palace and checks the diver is stopped, then through the gate and checks it is open
func _walltest() -> void:
	walltest = true
	for i in 3:
		await get_tree().physics_frame
	var ok := 0
	var tw: Array = plan_items["tower_0"][0]
	var ho: Array = plan_items["house_0"][0]
	var all := [["tower", Vector3(tw[0], tw[1] + 12.0, tw[2]), 5.0, 22.0], ["house", Vector3(ho[0], ho[1] + 5.0, ho[2]), 3.0, 17.0], ["palace", Vector3(0, 34, 0), 30.0, 80.0]]
	for c in all:
		body.position = c[1] + Vector3(0, 0, c[3])
		var hit: Object = null
		for i in 400:
			body.velocity = Vector3(0, 0, -20)
			body.move_and_slide()
			if body.get_slide_collision_count() > 0:
				hit = body.get_slide_collision(0).get_collider()
				break
		var d := Vector2(body.position.x - c[1].x, body.position.z - c[1].z).length()
		var good: bool = d > c[2] and hit != null and hit.has_meta("at") and Vector2(hit.get_meta("at").x - c[1].x, hit.get_meta("at").z - c[1].z).length() < 0.1
		ok += int(good)
		print("walltest ", c[0], " stopped ", snappedf(d, 0.1), " m from the middle: ", "ok" if good else "FAIL")
	body.position = Vector3(0, 12, 440)
	for i in 200:
		body.velocity = Vector3(0, 0, -20)
		body.move_and_slide()
	ok += int(body.position.z < 385.0)
	print("walltest gate is open: ", "ok" if body.position.z < 385.0 else "FAIL", " z ", body.position.z)
	print("walltest ", ok, "/4")
	get_tree().quit(0 if ok == 4 else 1)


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
		_custom(fish, 90 if light else 340, rnd, s, 45.0)
	var q := QuadMesh.new()
	q.material = _shader("snow")
	_custom(q, 1200 if light else 5000, rnd, Vector3.ZERO, 2000.0)
	var sh := QuadMesh.new()
	sh.material = _shader("shaft", {"power": 0.12})
	_custom(sh, 46, func(mm: MultiMesh, i: int) -> void:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 380.0
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(cos(a) * r, 150.0, sin(a) * r + 90.0)))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(16.0, 52.0), 0, 0)), Vector3.ZERO, 900.0)
	var jm := _mesh("jelly")
	for i in (24 if light else 60):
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
		if absf(p[0]) < 20.0 and p[2] > 100.0 and (not light or int(p[2]) % 3 == 0):
			_omni(Vector3(p[0], p[1] + 9.2, p[2]), Color(0.25, 0.85, 1.0), 5.0, 20.0)
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		_omni(Vector3(cos(a) * 44.0, 36.0, sin(a) * 44.0), Color(1.0, 0.58, 0.22), 14.0, 42.0)
		if i % 2 == 0:
			_omni(Vector3(cos(a) * 40.0, 70.0, sin(a) * 40.0), Color(0.3, 0.88, 1.0), 12.0, 46.0)
	_omni(Vector3(0, 32, 92), Color(1.0, 0.6, 0.25), 6.0, 46.0)
	_omni(Vector3(1.6, 29.5, 50.5), Color(0.85, 0.95, 1.0), 5.0, 11.0)          # the King and Queen, out of the pillars' shadow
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
	if played:
		return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= ev.relative.x * 0.0024
		pitch = clampf(pitch - ev.relative.y * 0.0024, -1.45, 1.45)
	elif ev is InputEventMouseButton and ev.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0 if shot_dir == "" else 0.0
	_swim_whales(now)
	_swim_patrols(now)
	if shot_dir != "" or cam == null or walltest or played:
		return
	var k := func(a: Key, b: Key) -> float: return float(Input.is_physical_key_pressed(a)) - float(Input.is_physical_key_pressed(b))
	cam.basis = Basis.from_euler(Vector3(pitch, yaw, sin(Time.get_ticks_msec() * 0.0009) * 0.012))
	var want: Vector3 = cam.basis * Vector3(k.call(KEY_D, KEY_A), 0, k.call(KEY_S, KEY_W)) + Vector3.UP * k.call(KEY_SPACE, KEY_C)
	vel = vel.lerp(want.limit_length() * (34.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 11.0), 1.0 - exp(-dt * 2.2))
	body.velocity = vel
	body.move_and_slide()
	vel = body.velocity
	var q := body.position
	body.position = Vector3(clampf(q.x, -640, 640), clampf(q.y, height(q.x, q.z) + 1.7, 230.0), clampf(q.z, -640, 660))
	cam.position = body.position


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
		if k == "patrol":
			var g: Node3D = patrol[2].n
			var fw := g.basis.x.normalized()
			cam.look_at_from_position(g.position + Vector3(fw.x, 0, fw.z).normalized() * 2.6 + Vector3(0, 0.3, 0) + Vector3(-fw.z, 0, fw.x) * 4.6, g.position + Vector3(0, 0.1, 0))
		for i in (5 if "--lite" in OS.get_cmdline_user_args() else 12):                        # fog, glow and SSIL need a few frames to settle
			await RenderingServer.frame_post_draw
			print("frame ", i, " ", Time.get_ticks_msec())
		get_viewport().get_texture().get_image().save_png(shot_dir + "/" + k + ".png")
		print("shot ", k, " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
