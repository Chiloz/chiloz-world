extends Node3D
## KOPALA OCEANARIUM, THE HALLS UNDER THE SEA (2026-12-24, Josaphat: "I went to the aquarium at the sea and I never found the underground").
## 46 m down, under the building, on their own piece of reef: a great dome where the lift arrives, three glass tunnels and a dome at the end
## of each (Shark Theatre, Jelly Garden, Deep Cafe). Made of the parts of ocean_kit.glb by oceanarium.gd when you ride down or dive close,
## gone when you leave. Local frame: y 0 = the floor, the middle = the middle of the platform overhead, -Z = the front of the building.
## The building's own columns stand round the domes (rings of radius 26 and 45.4), so the tunnels leave between them.

const Cutter := preload("res://scripts/world/cutter.gd")
const FishKit := preload("res://scripts/world/fishkit.gd")
const SeaLife := preload("res://scripts/sea/sealife.gd")
const BIG := 12.0
const SMALL := 7.0
const OUT := 36.4                      # the small domes' middles from the great one's
const T0 := 11.7                       # a tunnel starts here, three pieces of 6 m
const HALLS := [{"id": "shark", "name": "Shark Theatre", "a": 108.0}, {"id": "jelly", "name": "Jelly Garden", "a": 252.0}, {"id": "cafe", "name": "Deep Cafe", "a": 0.0}]
const LIFT_AT := Vector3(0, 0, 7.2)    # its doorway; you step out towards the middle
const SAND := -0.3

var O: Node3D                          # oceanarium.gd
var glass: StandardMaterial3D
var env: Environment                   # what you see from in here: deep blue water
var feeding := 0.0
var _swim: Array = []                  # [node, radius, height, m/s, phase, middle]
var _schools: Array = []
var _jelly: Array = []
var _lights: Array = []
var _t := 0.0


static func dir(a: float) -> Vector3:              # 0 = the front, 90 = +X
	return Vector3(sin(deg_to_rad(a)), 0, -cos(deg_to_rad(a)))


## is q (local) inside the halls, where it is dry? The sea itself asks (water.gd)
static func holds(q: Vector3) -> bool:
	if q.y < -0.5 or q.y > 12.0:
		return false
	if _in_dome(q, BIG, 9.5, 1.4):
		return true
	for h in HALLS:
		var d := dir(h.a)
		if _in_dome(q - d * OUT, SMALL, 5.6, 2.1):
			return true
		var along := q.x * d.x + q.z * d.z
		if along > BIG - 1.5 and along < OUT - SMALL + 1.5 and absf(q.x * d.z - q.z * d.x) < 2.95 and q.y < 3.8:
			return true
	return false


static func _in_dome(q: Vector3, r: float, h: float, base: float) -> bool:
	var y := maxf(q.y - base, 0.0) / (h + 0.3)
	return Vector2(q.x, q.z).length_squared() < (r + 0.3) * (r + 0.3) * (1.0 - y * y) and y < 1.0


func setup(o: Node3D) -> void:
	O = o
	name = "UnderTheSea"
	glass = (O._mats["glass"] as StandardMaterial3D).duplicate()
	glass.albedo_color = Color(0.30, 0.72, 0.86, 0.13)
	glass.emission_enabled = false
	glass.roughness = 0.04
	_look()
	_shell()
	_seabed()
	_shafts()
	_great_dome()
	_shark_theatre(dir(108.0) * OUT)
	_jelly_garden(dir(252.0) * OUT)
	_cafe(dir(0.0) * OUT)
	if Settings.sea_life:
		_animals()
	for n in find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## the camera's own surroundings while you are down here (the world outside goes on as it is)
func _look() -> void:
	env = (O.main.env as Environment).duplicate()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.235, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.70, 0.86)
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.028, 0.25, 0.375)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_density = 0.019
	env.fog_height_density = 0.0
	env.fog_aerial_perspective = 0.0
	env.volumetric_fog_enabled = false


# ------------------------------------------------------------------ parts
func _put(part: String, at: Vector3, yaw := 0.0, k := 1.0) -> MeshInstance3D:
	var n: MeshInstance3D = O._put(self, part, at, yaw, k)
	if part.begins_with("dome") or part.begins_with("tunnel"):
		for s in n.mesh.get_surface_count():
			if n.mesh.surface_get_material(s).resource_name == "glass":
				n.set_surface_override_material(s, glass)
	return n


## an opening in a dome's wall and glass where a tunnel meets it: a box round the direction a, in the dome's own frame
func _open(n: MeshInstance3D, r: float, angles: Array) -> void:
	var box := AABB(Vector3(-2.6, -0.5, r - 1.7), Vector3(5.2, 4.1, 3.0))
	var faces := ArrayMesh.new()
	var cs := n.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = (cs.shape as ConcavePolygonShape3D).get_faces()
	faces.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var out := ArrayMesh.new()
	var mats := []
	for s in n.mesh.get_surface_count():
		var m: Mesh = n.mesh
		var k := s
		var hit := false
		for a in angles:
			var d := dir(a)
			var c := Cutter.surface(m, k, Transform3D(Basis(Vector3(d.z, 0, -d.x), Vector3.UP, d).transposed(), Vector3.ZERO), box)
			if c == null:
				m = null
				break
			hit = hit or c != m
			if c != m:
				k = 0
			m = c
		if m == null:
			continue
		if hit:                                                     # the cut leaves the tangents out: the stone needs them
			var st := SurfaceTool.new()
			st.create_from(m, k)
			st.generate_tangents()
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		else:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(k))
		mats.append(n.get_active_material(s))
	n.mesh = out
	for i in mats.size():
		n.set_surface_override_material(i, mats[i])
	var col: Mesh = faces
	for a in angles:
		var d := dir(a)
		col = Cutter.surface(col, 0, Transform3D(Basis(Vector3(d.z, 0, -d.x), Vector3.UP, d).transposed(), Vector3.ZERO), box)
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(col.get_faces())
	cs.shape = sh


func _floor(at: Vector3, r: float) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nm := PackedVector3Array()
	for i in 64:
		for p in [Vector3.ZERO, Vector3(sin(TAU * i / 64.0), 0, -cos(TAU * i / 64.0)) * r, Vector3(sin(TAU * (i + 1) / 64.0), 0, -cos(TAU * (i + 1) / 64.0)) * r]:
			v.append(p)
			uv.append(Vector2(p.x, p.z) * 0.25)
			nm.append(Vector3.UP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in v.size():
		st.set_normal(nm[i])
		st.set_uv(uv[i])
		st.add_vertex(v[i])
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = O._mats["tile_dark"]
	mi.position = at
	add_child(mi)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = r
	c.height = 1.0
	cs.shape = c
	cs.position.y = -0.5
	b.add_child(cs)
	mi.add_child(b)


func _shell() -> void:
	var angles := HALLS.map(func(h): return float(h.a))
	_floor(Vector3.ZERO, BIG + 0.9)
	_open(_put("dome_main_12m", Vector3.ZERO), BIG, angles)
	for h in HALLS:
		var a: float = h.a
		var d := dir(a)
		var out := PI - deg_to_rad(a)                               # local +Z looks outwards
		_floor(d * OUT, SMALL + 0.8)
		_open(_put("dome_small_7m", d * OUT), SMALL, [a + 180.0])
		for i in 3:
			_put("tunnel_6m", d * (T0 + 6.0 * i), out)
		_put("entrance_arch", d * (BIG - 0.1), out)
		_put("entrance_arch", d * (OUT - SMALL + 0.1), out + PI)
		letters(String(h.name).to_upper(), d * (BIG - 0.75) + Vector3(0, 5.95, 0), out, 120)
		letters("GREAT DOME · LIFT", d * (OUT - SMALL + 0.8) + Vector3(0, 5.75, 0), out + PI, 90)
		lamp(d * (T0 + 9.0) + Vector3(0, 2.9, 0), 9.5, Color(0.45, 0.85, 1.0), 1.1)


## letters you read when you look along `yaw`'s +Z
func letters(t: String, at: Vector3, yaw: float, size: int, parent: Node3D = self) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = 0.0048
	l.outline_size = 18
	l.outline_modulate = Color(0.02, 0.05, 0.09, 0.9)
	l.modulate = Color("ffd98a")
	l.position = at
	l.rotation.y = yaw + PI
	l.double_sided = false
	parent.add_child(l)


func lamp(at: Vector3, reach: float, c: Color, e: float) -> void:
	_lights.append(O._lamp(self, at, reach, c, e))


# ------------------------------------------------------------------ the reef outside
func _ground(x: float, z: float) -> float:
	var q := Vector3(x, 0, z)
	var d := Vector2(x, z).length() - BIG                           # how far from the nearest hall
	for h in HALLS:
		var v := dir(h.a)
		d = minf(d, (q - v * OUT).length() - SMALL)
		var along := clampf(q.dot(v), BIG, OUT - SMALL)
		d = minf(d, (q - v * along).length() - 3.0)
	var hill := 0.55 * sin(x * 0.21 + 1.3) * cos(z * 0.17) + 0.45 * sin(x * 0.09 - z * 0.13)
	return SAND + smoothstep(1.0, 12.0, d) * (0.7 + hill) + smoothstep(28.0, 62.0, d) * 5.0


func _seabed() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var w := 156.0
	for j in n + 1:
		for i in n + 1:
			var x := (float(i) / n - 0.5) * w
			var z := (float(j) / n - 0.5) * w
			st.set_uv(Vector2(x, z) * 0.12)
			st.add_vertex(Vector3(x, _ground(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "Reef"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float net(vec2 p) {
	p += vec2(sin(p.y * 1.7 + TIME * 0.6), sin(p.x * 1.9 - TIME * 0.5)) * 0.5;
	return pow(1.0 - abs(sin(p.x * 2.1 + TIME * 0.4) * 0.5 + sin(p.y * 2.6 - TIME * 0.35 + p.x) * 0.5), 6.0);
}
void fragment() {
	float r = sin(w.x * 3.1 + sin(w.z * 0.9) * 2.0) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.44, 0.40, 0.30), vec3(0.60, 0.55, 0.42), r * 0.5 + 0.25 * sin(w.z * 0.37 + w.x * 0.21));
	ALBEDO = c;
	EMISSION = vec3(0.10, 0.30, 0.34) * net(w.xz * 0.42) * 0.55;
	ROUGHNESS = 0.95;
}
"""
	mi.material_override = m
	mi.create_trimesh_collision()
	add_child(mi)
	# corals: one draw call per kind and material
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	for q in [["coral_tubes", 26, 1.6], ["coral_brain", 22, 1.7], ["coral_table", 20, 1.9], ["coral_anemone", 26, 1.2], ["coral_fan", 9, 2.0], ["coral_branch_pink", 7, 2.2], ["coral_branch_orange", 7, 2.2], ["coral_branch_purple", 7, 2.4]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = (O._parts[q[0]] as MeshInstance3D).mesh
		mm.instance_count = int(q[1])
		for i in int(q[1]):
			var at := Vector3.ZERO
			for tries in 60:                                        # beside a hall, not under one
				var a := rng.randf() * 360.0
				at = dir(a) * rng.randf_range(BIG + 1.6, 43.0)
				if not _near_hall(at, 1.7) and _near_hall(at, 9.0):
					break
			var k: float = float(q[2]) * rng.randf_range(0.6, 1.25)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * k), Vector3(at.x, _ground(at.x, at.z) - 0.05, at.z)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		add_child(mmi)
	for a in [36.0, 72.0, 144.0, 180.0, 216.0, 300.0, 324.0]:         # floodlights in the sand
		var at := dir(a) * 18.0
		lamp(Vector3(at.x, _ground(at.x, at.z) + 2.2, at.z), 13.0, Color(0.5, 0.92, 1.0), 1.5)


## light that falls between the columns, and bubbles
func _shafts() -> void:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz; }
void fragment() {
	float edge = pow(abs(dot(NORMAL, VIEW)), 2.2);
	float k = 0.75 + 0.25 * sin(TIME * 0.5 + w.x * 3.0 + w.z);
	ALBEDO = vec3(0.16, 0.50, 0.58) * edge * k * smoothstep(1.0, 0.25, UV.y * 2.0) * 0.34;
}
"""
	var c := CylinderMesh.new()
	c.top_radius = 1.1
	c.bottom_radius = 3.0
	c.height = 26.0
	c.radial_segments = 20
	c.cap_top = false
	c.cap_bottom = false
	c.material = m
	var ball := SphereMesh.new()
	ball.radius = 0.05
	ball.height = 0.1
	ball.radial_segments = 6
	ball.rings = 3
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.8, 0.96, 1.0, 0.6)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = bm
	for q in [[36.0, 18.0], [66.0, 21.0], [150.0, 19.0], [184.0, 22.0], [214.0, 18.0], [292.0, 20.0], [326.0, 19.0], [84.0, 38.0], [136.0, 37.0], [276.0, 38.0], [24.0, 40.0]]:
		var at := dir(q[0]) * float(q[1])
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.position = at + Vector3(2.0, 13.0, 0)
		mi.rotation.z = -0.13
		add_child(mi)
		if int(q[0]) % 4 == 0 and Settings.under_fx:
			var b := GPUParticles3D.new()
			var pm := ParticleProcessMaterial.new()
			pm.direction = Vector3.UP
			pm.spread = 6.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 1.7
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.5
			pm.scale_max = 1.8
			pm.turbulence_enabled = false
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.25
			b.process_material = pm
			b.draw_pass_1 = ball
			b.amount = 18
			b.lifetime = 9.0
			b.preprocess = 9.0
			b.position = dir(float(q[0]) + 7.0) * (float(q[1]) - 1.5)
			b.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 20, 6))
			add_child(b)


func _near_hall(q: Vector3, m: float) -> bool:
	if Vector2(q.x, q.z).length() < BIG + m:
		return true
	for h in HALLS:
		var v := dir(h.a)
		if (q - v * OUT).length() < SMALL + m or (q - v * clampf(q.dot(v), BIG, OUT - SMALL)).length() < 3.2 + m:
			return true
	return false


# ------------------------------------------------------------------ the rooms
func _great_dome() -> void:
	_put("jelly_column", Vector3.ZERO, 0.0, 1.35)
	for i in 4:
		_put("floor_band_90", Vector3(0, 0.005, 0), PI * 0.5 * i, 0.72)
	for a in [54.0, 306.0]:
		_put("bench_lit", dir(a) * 8.6, -deg_to_rad(a) + PI)
		_put("coral_planter", dir(a + (12.0 if a > 180.0 else -12.0)) * 10.0, 0.0, 0.6)
	for a in [140.0, 220.0]:
		_put("pillar_5m", dir(a) * 9.4, -deg_to_rad(a), 0.8)
	for q in [[28.0, "You are 46 metres under the Samfya sea.\nThree tunnels: sharks, jellyfish, food.\nPlease do not knock. They knock back."], [332.0, "SEA STAMPS\nTalk to the guide in every hall.\nFour stamps in a day pay K60."]]:
		_stand(dir(q[0]) * 8.3, -deg_to_rad(q[0]) + PI, q[1])
	lamp(Vector3(0, 7.5, 0), 15.0, Color(1.0, 0.86, 0.64), 1.5)
	lamp(Vector3(0, 2.4, 0), 8.0, Color(0.72, 0.45, 1.0), 1.4)
	lamp(LIFT_AT + Vector3(0, 3.4, -2.2), 7.0, Color(1.0, 0.86, 0.6), 1.2)


## an info stand whose screen you can read; it looks to its local -Z
func _stand(at: Vector3, yaw: float, text: String) -> void:
	_put("info_stand", at, yaw)
	O.board(self, at, yaw, text)


func _shark_theatre(c: Vector3) -> void:
	for q in [[74.0, 3.7], [142.0, 3.7]]:
		_put("bench_lit", c + dir(q[0]) * float(q[1]), -deg_to_rad(q[0]))          # they look out to sea
	for a in [44.0, 172.0]:
		_put("coral_planter", c + dir(a) * 5.4, 0.0, 0.55)
	_stand(c + dir(12.0) * 5.3, -deg_to_rad(12.0) + PI, "SHARKS\nOlder than trees. Truly.\nThey lose about 30,000 teeth in a life\nand never once visit a dentist.")
	lamp(c + Vector3(0, 4.6, 0), 9.0, Color(0.4, 0.75, 1.0), 1.1)


func _jelly_garden(c: Vector3) -> void:
	for a in [190.0, 230.0, 274.0, 314.0]:
		_put("jelly_column", c + dir(a) * 4.7, deg_to_rad(a), 0.82)
	_put("bench_lit", c + dir(252.0) * 0.9, -deg_to_rad(252.0))
	_stand(c + dir(345.0) * 5.3, -deg_to_rad(345.0) + PI, "JELLYFISH\nNo brain. No heart. No bones.\n500 million years and still working.\nThere is hope for all of us.")
	lamp(c + dir(210.0) * 3.2 + Vector3(0, 2.2, 0), 7.5, Color(0.95, 0.35, 0.85), 1.7)
	lamp(c + dir(294.0) * 3.2 + Vector3(0, 2.2, 0), 7.5, Color(0.45, 0.4, 1.0), 1.7)
	for i in 7:                                                     # loose ones, up in the dome
		var j := _put("jellyfish", c + dir(i * 51.0) * (1.2 + 0.45 * i), i, 0.62)
		_jelly.append([j, c + dir(i * 51.0) * (0.8 + 0.4 * i) + Vector3(0, 4.7 - 0.12 * i, 0), i * 1.7, 0.62])


func _cafe(c: Vector3) -> void:
	for a in [322.0, 38.0, 0.0]:
		_put("restaurant_table", c + dir(a) * 4.1, deg_to_rad(a), 0.86)
	_put("ticket_desk", c + dir(262.0) * 4.6, -deg_to_rad(262.0) + PI, 0.8)
	letters("DEEP CAFE", c + dir(262.0) * 2.15 + Vector3(0, 2.6, 0), PI - deg_to_rad(262.0), 62)
	_put("coral_planter", c + dir(95.0) * 5.4, 0.0, 0.55)
	lamp(c + Vector3(0, 4.2, 0), 9.5, Color(1.0, 0.76, 0.46), 1.8)


# ------------------------------------------------------------------ what swims outside
func _animal(kind: String, r: float, y: float, speed: float, ph: float, k := 1.0, mid := Vector3.ZERO) -> void:
	var n := Node3D.new()
	var inst := (load("res://life/sea/%s.fbx" % kind) as PackedScene).instantiate() as Node3D
	var K: Array = SeaLife.KINDS[kind]
	inst.scale = Vector3.ONE * (float(K[1]) / float(K[0])) * k
	n.add_child(inst)
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		var p := ap as AnimationPlayer
		var L := p.get_animation_list()
		if L.size() > 0:
			p.get_animation(L[0]).loop_mode = Animation.LOOP_LINEAR
			p.play(L[0])
			p.seek(fmod(ph, 1.0), true)
	add_child(n)
	_swim.append([n, r, y, speed, ph, mid, kind])


func _animals() -> void:
	var s := dir(108.0) * OUT
	_animal("shark", 19.5, 6.4, 2.3, 0.0, 1.25)                     # over the tunnels, round the great dome
	_animal("shark", 21.0, 8.2, 2.0, 2.2, 1.0)
	_animal("shark", 10.6, 7.0, -1.9, 0.6, 1.15, s)                 # round the theatre
	_animal("shark", 11.4, 5.2, -2.2, 3.6, 0.95, s)
	_animal("manta_ray", 17.5, 11.5, -1.6, 1.0, 1.0)
	_animal("manta_ray", 20.0, 10.0, -1.7, 4.2, 0.8)
	_animal("dolphin", 15.5, 13.4, 3.4, 0.4)
	_animal("dolphin", 15.5, 13.0, 3.4, 0.7)
	_animal("whale", 56.0, 13.0, 2.4, 1.2)
	for i in 9:
		var k := i % 3
		var sc: MultiMeshInstance3D = FishKit.school(k, 16)
		for j in 16:
			var a := j * 0.075 + 0.05 * sin(j * 2.4)
			var r := 14.6 + 1.3 * fmod(j * 0.61, 1.0) + (i / 3) * 1.4
			sc.multimesh.set_instance_transform(j, Transform3D(Basis.looking_at(Vector3(cos(a), 0, sin(a)), Vector3.UP).scaled(Vector3.ONE * (0.55 + 0.4 * fmod(j * 0.37, 1.0))),
				Vector3(sin(a) * r, 4.5 + (i % 4) * 1.1 + 1.0 * fmod(j * 0.277, 1.0), -cos(a) * r)))
		sc.rotation.y = i * TAU / 9.0
		add_child(sc)
		_schools.append([sc, -(0.07 + 0.012 * k)])                   # noses first


func _process(dt: float) -> void:
	_t += dt
	feeding = maxf(0.0, feeding - dt)
	for w in _swim:
		var hungry: bool = feeding > 0.0 and w[6] == "shark"
		var sp: float = float(w[3]) * (2.1 if hungry else 1.0)
		w[4] += sp / float(w[1]) * dt
		var a: float = w[4]
		var y: float = float(w[2]) + sin(_t * 0.31 + float(w[1])) * 0.5
		var r: float = float(w[1])
		if hungry and w[5] != Vector3.ZERO:                          # to and fro before the benches, right up to the glass
			var k := smoothstep(0.0, 1.5, feeding)
			var b := deg_to_rad(108.0) + 0.95 * sin(_t * 0.75 + float(w[1]) * 2.0)
			a = lerp_angle(a, b, k)
			r = lerpf(r, 8.9 + 0.35 * sin(_t * 1.9 + float(w[1])), k)
			y = lerpf(y, 3.1 + 0.8 * sin(_t * 0.9 + float(w[1]) * 3.0), k)
		var n: Node3D = w[0]
		var to := (w[5] as Vector3) + Vector3(sin(a) * r, y, -cos(a) * r)
		var was := n.position
		n.position = to if was == Vector3.ZERO else was.lerp(to, 1.0 - exp(-3.0 * dt))
		var f := n.position - was
		if was == Vector3.ZERO or f.length() < 0.0005:
			f = Vector3(cos(a), 0, sin(a)) * signf(sp)
		f.y *= 0.4
		n.basis = Basis(n.basis.get_rotation_quaternion().slerp(Basis.looking_at(f.normalized(), Vector3.UP, true).get_rotation_quaternion(), 1.0 - exp(-4.0 * dt)))   # heads point to +Z
	for s in _schools:
		(s[0] as Node3D).rotation.y += float(s[1]) * dt
	for j in _jelly:
		var b := sin(_t * 1.6 + float(j[2]))
		(j[0] as Node3D).position = (j[1] as Vector3) + Vector3(sin(_t * 0.2 + float(j[2])) * 0.4, 0.22 * sin(_t * 0.8 + float(j[2])), cos(_t * 0.17 + float(j[2])) * 0.4)
		(j[0] as Node3D).scale = Vector3(1.0 + 0.09 * b, 1.0 - 0.08 * b, 1.0 + 0.09 * b) * float(j[3])
