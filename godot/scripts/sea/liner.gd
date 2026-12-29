extends StaticBody3D
## ONE SHIP OF THE FLEET (2026-12-24). scripts/sea/fleet.gd says where she is; this draws her, carries whoever stands on her, and
## fills her decks. Bow = +Z, y 0 = the keel, exactly the model's own frame (world/boats/<id>.glb from tools/boats/build_fleet.py).
##
## * She is a StaticBody3D that is moved every physics step, and everyone aboard is moved by exactly the same step (`_carry`). So you
##   stand, walk and jump on a deck that sails and turns as if it were a building; no sliding, however big the ship.
## * Three stages: far away she is only numbers; within SEEN the model streams in; within NEAR the decks get lamps, furniture,
##   passengers and sound, and go again when you leave.

const DIR := "res://world/boats/"
const SEEN := 1900.0
const NEAR := 70.0
const VillaKit := preload("res://scripts/world/villakit.gd")
const Dress := preload("res://scripts/sea/liner_decks.gd")
const PAINT := preload("res://shaders/boat_paint.gdshader")
const GLASS := preload("res://shaders/boat_glass.gdshader")
const WAKE := preload("res://shaders/boat_wake.gdshader")
const SEA_Y := -0.323

var id := ""
var def := {}                    # liner_decks.gd SHIPS: name, decks, spots
var info := {}                   # world/boats/fleet.json: length, waterline, widths
var fleet: Node3D
var main: Node
var player: CharacterBody3D
var ship_name := ""
var wl := 5.0
var half := 50.0
var beam := 10.0
var state := {}                  # fleet.gd sample(): pos, dir, v, stop, left, next
var speed := 0.0
var heading := 0.0
var _turn := 0.0
var _first := true
var _st := 0                     # 0 numbers only, 1 loading, 2 model in
var model: Node3D
var near: Node3D                 # lamps, furniture, people (only while you are close)
var _shape: CollisionShape3D
var _spin := []                  # [node, axis, turns per metre]
var _mats := []                  # shader materials that know the night
var _wake: MeshInstance3D
var _wake_mat: ShaderMaterial
var _smoke: Array = []
var lamps: Array = []            # OmniLights
var glow: Array = []             # [StandardMaterial3D, day, night]
var people: Array = []
var _night := -1.0
var _t := 0.0
var engine: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var music: AudioStreamPlayer3D
# at the wheel
var manual := false
var follow := {}                 # 2026-12-24: somebody else online has the wheel: their record (scripts/net/shipsync.gd)
var turning: float:
	get: return _turn
var _pos := Vector2.ZERO
var _dir := 0.0
var _want := 0.0
var _spring := 6.0
var _warn := 0.0


func setup(f: Node3D, key: String, d: Dictionary, i: Dictionary) -> void:
	fleet = f
	main = f.main
	player = f.player
	id = key
	def = d
	info = i
	name = "Liner_" + key
	ship_name = d.name
	wl = i.wl
	half = (float(i.water[1]) - float(i.water[0])) * 0.5
	for w in i.half:
		beam = maxf(beam if beam != 10.0 else 0.0, float(w))
	collision_layer = 1
	collision_mask = 0


# ------------------------------------------------------------------ where she is
## moves her to where the timetable (or the wheel) says, and everybody aboard with her
func step(dt: float) -> void:
	_t += dt
	var old := global_transform
	if manual:
		_steer(dt)
	elif not follow.is_empty():
		_follow(dt)
	else:
		state = fleet.sample(id, fleet.clock())
		_pos = state.pos
		var a := atan2(state.dir.x, state.dir.y)
		var rate := angle_difference(_dir, a) / maxf(dt, 0.001)
		_turn = lerpf(_turn, clampf(rate, -0.1, 0.1), 1.0 - exp(-dt))
		_dir = a
		speed = state.v
	heading = _dir
	var storm: float = main.weather.storm if main.get("weather") and main.weather else 0.0
	var calm := clampf(38.0 / half, 0.3, 1.0) * (1.0 + 1.6 * storm)
	var c: float = fmod(fleet.clock(), 3600.0)
	var pitch := sin(c * 0.62) * 0.0045 * calm
	var roll := sin(c * 0.47 + half) * 0.008 * calm + _turn * speed * 0.10
	var y := SEA_Y - wl + sin(c * 0.55) * 0.10 * calm
	var b := Basis(Vector3.UP, _dir) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	var new := Transform3D(b, Vector3(_pos.x, y, _pos.y))
	if new.is_equal_approx(old):
		return
	global_transform = new
	force_update_transform()
	if not _first and _st == 2:
		_carry(old, new)
	_first = false


func _follow(dt: float) -> void:
	var r := follow
	var a := clampf((Net.server_now() - float(r.t)) / 1000.0, 0.0, 4.0)
	var v := float(r.v) / 100.0
	var w := float(r.get("w", 0)) / 1000.0
	var h := float(r.h) / 1000.0
	var goal := Vector2(float(r.x), float(r.z)) / 100.0 + Vector2(sin(h + w * a * 0.5), cos(h + w * a * 0.5)) * v * a
	state = {"stop": -1, "v": v, "left": 0.0, "next": 0, "due": 0.0, "pos": goal, "dir": Vector2(sin(h), cos(h))}
	speed = move_toward(speed, v, 3.0 * dt)
	_turn = lerpf(_turn, w, 1.0 - exp(-2.0 * dt))
	if _pos.distance_to(goal) > 80.0:
		_pos = goal
		_dir = h + w * a
		return
	var k := 1.0 - exp(-1.5 * dt)
	_dir = lerp_angle(_dir + (w * dt if a < 4.0 else 0.0), h + w * a, k)
	_pos = (_pos + (Vector2(sin(_dir), cos(_dir)) * speed * dt if a < 4.0 else Vector2.ZERO)).lerp(goal, k)


## is p on (or over) her decks? Beside her in the water does not count.
func aboard(p: Vector3) -> bool:
	if _st != 2 or absf(p.x - global_position.x) > half + 6.0 or absf(p.z - global_position.z) > half + 6.0:
		return false
	var q := to_local(p)
	return absf(q.x) < beam + 1.6 and q.z > float(info.water[0]) - 3.0 and q.z < float(info.water[1]) + 3.0 and q.y > wl + 0.7 and q.y < float(def.top) + 9.0


func _carry(old: Transform3D, new: Transform3D) -> void:
	if fleet.on != self and not aboard(player.global_position):
		return
	var q := old.affine_inverse() * player.global_position
	if absf(q.x) > beam + 1.6 or q.y < wl + 0.7 or q.z < float(info.water[0]) - 3.0 or q.z > float(info.water[1]) + 3.0 or q.y > float(def.top) + 9.0:
		return
	var m := new * old.affine_inverse()
	player.global_position = new * q
	var dyaw := angle_difference(old.basis.get_euler().y, new.basis.get_euler().y)
	player.yaw += dyaw
	player.body.rotation.y += dyaw
	player.velocity = player.velocity.rotated(Vector3.UP, dyaw)
	# the places the player may be put back to (player.gd _unwedge) sail along
	for i in player._free.size():
		player._free[i] = m * (player._free[i] as Vector3)
	if player._open != Vector3.INF:
		player._open = m * player._open
	player._last_safe = m * player._last_safe


# ------------------------------------------------------------------ at the wheel
func helm_spot() -> Vector3:
	return to_global(def.helm)


func take_wheel() -> void:
	if main.get("friends") and not main.friends.ships.may_take(self):
		return
	fleet.on = self
	manual = true
	_want = speed
	player.piloting = true
	_spring = player.spring.spring_length
	player.spring.spring_length = half * 0.62 + 14.0
	player.spring.add_excluded_object(get_rid())
	player.pitch = -0.3
	player.yaw = heading + PI
	main.hud.toast("You have the wheel of %s! W / S engines · A / D rudder · Space brakes · E gives her back" % ship_name, 5.0)
	if main.get("friends"):
		main.friends.ships.took(self)


## the captain takes over and puts her back on her timetable, with you aboard
func give_back() -> void:
	player.piloting = false
	player.spring.spring_length = _spring
	player.spring.remove_excluded_object(get_rid())
	player.global_position = helm_spot() + Vector3(0, 0.15, 0)
	var back := func():
		manual = false
		if main.get("friends"):
			main.friends.ships.let_go(self)
		main.hud.toast("\"Not bad, captain.\" %s is back on her route." % ship_name, 3.0)
	if DisplayServer.get_name() == "headless":
		back.call()
	else:
		main.hud.fade(back)


func _steer(dt: float) -> void:
	var steer := 0.0
	if not main.typing():
		var up: bool = Input.is_action_pressed("move_forward") or player.touch_move.y < -0.45
		var down: bool = Input.is_action_pressed("move_back") or player.touch_move.y > 0.45
		_want = clampf(_want + (3.0 if up else 0.0) * dt - (4.0 if down else 0.0) * dt, -2.5, float(def.fast))
		steer = Input.get_axis("move_right", "move_left")
		if absf(player.touch_move.x) > 0.2:
			steer = -player.touch_move.x
		if Input.is_action_pressed("jump") or player.touch_rise:
			_want = move_toward(_want, 0.0, 9.0 * dt)
			speed = move_toward(speed, 0.0, 1.6 * dt)
	speed = move_toward(speed, _want, 0.9 * dt)
	var agile := 0.16 * clampf(38.0 / half, 0.3, 1.2)
	_turn = lerpf(_turn, steer * agile * clampf(speed / 5.0, -0.4, 1.0), 1.0 - exp(-0.9 * dt))
	_dir += _turn * dt
	var to := _pos + Vector2(sin(_dir), cos(_dir)) * speed * dt
	var why: String = fleet.blocked(self, to, _dir)
	if why == "" or fleet.blocked(self, _pos, _dir) != "":      # already too close: any way out is allowed
		_pos = to
	else:
		speed = 0.0
		_want = 0.0
		_dir -= _turn * dt
		_warn -= dt
		if _warn <= 0.0:
			_warn = 3.0
			main.hud.toast(why, 3.0)


func blow() -> void:
	if horn:
		horn.play()
	fleet.horns += 1


# ------------------------------------------------------------------ coming and going
## called every frame by fleet.gd; d = how far the camera is
func stream(d: float) -> void:
	if _st == 0 and d < SEEN + half:
		ResourceLoader.load_threaded_request(DIR + id + ".glb")
		_st = 1
	elif _st == 1:
		var s := ResourceLoader.load_threaded_get_status(DIR + id + ".glb")
		if s == ResourceLoader.THREAD_LOAD_LOADED:
			_build(ResourceLoader.load_threaded_get(DIR + id + ".glb") as PackedScene)
		elif s != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_st = 3
	elif _st == 2 and d > SEEN + half + 400.0:
		_unload()
	if _st != 2:
		return
	var hull := maxf(0.0, d - half)
	_shape.disabled = hull > 320.0
	# decks high over your head are not worth a single draw call: a tall ship is furnished when you are up there (or flying past)
	var cam := get_viewport().get_camera_3d()
	var eye := (cam.global_position.y - global_position.y) if cam else 0.0
	var side: float = fleet._hull_dist(self, cam.global_position, 0.0).x if cam else 999.0
	var see: bool = fleet.on == self or (side < NEAR and eye > float(def.top) - 7.0)
	if near == null and see:
		_furnish()
	elif near and not see and (side > NEAR + 30.0 or eye < float(def.top) - 12.0):
		_strip()


func now() -> void:              # tests and boarding: she has to be there this very moment
	if _st == 2:
		return
	if _st == 0:
		ResourceLoader.load_threaded_request(DIR + id + ".glb")
	_build(ResourceLoader.load_threaded_get(DIR + id + ".glb") as PackedScene)
	_shape.disabled = false


static var _shared := {}
static func shared(k: String) -> Material:
	if _shared.has(k):
		return _shared[k]
	if k == "teak" or k == "deck":
		var d := ShaderMaterial.new()
		d.shader = preload("res://shaders/boat_deck.gdshader")
		if k == "deck":
			d.set_shader_parameter("kind", 1)
			d.set_shader_parameter("a", Color(0.42, 0.50, 0.49))
		d.resource_name = k
		_shared[k] = d
		return d
	var m := StandardMaterial3D.new()
	match k:
		"rail":
			m.albedo_color = Color(0.55, 0.78, 0.86, 0.32)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic = 0.3
		"clear":
			m.albedo_color = Color(0.45, 0.66, 0.74, 0.22)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.04
			m.metallic = 0.4
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.resource_name = k
	_shared[k] = m
	return m


func _build(ps: PackedScene) -> void:
	model = ps.instantiate()
	add_child(model)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("wl", wl)
	paint.set_shader_parameter("plates", Vector2(0.0, float(def.hull)))
	if def.has("band"):
		paint.set_shader_parameter("band", def.band)
	if def.has("cloth"):
		for i in 4:
			paint.set_shader_parameter(["ca", "cb", "cc", "cd"][i], Color(def.cloth[i]))
	var glass := ShaderMaterial.new()
	glass.shader = GLASS
	glass.set_shader_parameter("seed", float(hash(id) % 97))
	glass.set_shader_parameter("cell", def.get("cell", Vector2(2.6, 2.87)))
	glass.set_shader_parameter("y0", float(def.get("glass0", 0.0)))
	_mats = [paint, glass]
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name == "col":
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(mi.mesh.get_faces())
			_shape = CollisionShape3D.new()
			_shape.shape = shape
			add_child(_shape)
			mi.queue_free()
			continue
		for s in mi.mesh.get_surface_count():
			var k := mi.mesh.surface_get_material(s).resource_name
			mi.set_surface_override_material(s, paint if k == "paint" else (glass if k == "glass" else shared(k)))
		if mi.name == "wheel":
			_spin.append([mi, Vector3.RIGHT, 1.0 / float(info.turn.wheel[3])])
		elif String(mi.name).begins_with("prop"):
			_spin.append([mi, Vector3.BACK, 0.9])
	_build_wake()
	_name_her()
	for f in def.get("funnels", []):
		_smoke.append(_build_smoke(f))
	horn = _voice("whistle.wav" if id == "steamer" else "horn.wav", 26.0, 900.0, false)
	horn.pitch_scale = float(def.get("horn", 1.0))
	horn.position = Vector3(0, float(def.top), half * 0.4)
	_st = 2
	_night = -1.0


func _unload() -> void:
	_strip()
	for c in get_children():
		c.queue_free()
	model = null
	_wake = null
	horn = null
	_mats.clear()
	_spin.clear()
	_smoke.clear()
	_st = 0


func _voice(file: String, unit: float, reach: float, loop: bool) -> AudioStreamPlayer3D:
	var s: AudioStreamWAV = load("res://audio/ships/" + file)
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	var a := AudioStreamPlayer3D.new()
	a.stream = s
	a.bus = "Effects"
	a.unit_size = unit
	a.max_distance = reach
	add_child(a)
	return a


## foam round the hull at the waterline, and the white road behind her
func _build_wake() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: Array = info.half
	var z0: float = info.water[0]
	var z1: float = info.water[1]
	var y := wl + 0.24
	var n := hw.size()
	for s in [-1.0, 1.0]:
		for i in n - 1:
			var q := []
			for k in [i, i + 1]:
				var f: float = float(k) / (n - 1)            # 0 stern .. 1 bow
				var out: float = 0.8 + 3.2 * sin(PI * clampf(1.0 - f, 0.0, 1.0) * 0.6)
				var z := lerpf(z0, z1, f)
				q.append([Vector3(s * maxf(0.0, float(hw[k]) - 0.35), y, z), 0.0])
				q.append([Vector3(s * (float(hw[k]) + out), y, z - out * 0.3), 1.0])
			for v in [0, 1, 2, 2, 1, 3]:
				st.set_color(Color(q[v][1], 0, 0))
				st.set_uv(Vector2.ZERO)
				st.add_vertex(q[v][0])
	var L := half * 3.4
	var w0 := maxf(float(hw[2]), beam * 0.7)
	for i in 28:
		for j in range(-5, 5):
			var q := []
			for k in [i, i + 1]:
				var d: float = L * pow(k / 28.0, 1.4)
				var w: float = w0 + d * 0.20
				for u in [j, j + 1]:
					q.append([Vector3(w * u / 5.0, y, z0 + 1.5 - d), absf(u / 5.0), d])
			for v in [0, 1, 2, 2, 1, 3]:
				st.set_color(Color(q[v][1], 1, 0))
				st.set_uv(Vector2(0, q[v][2]))
				st.add_vertex(q[v][0])
	_wake = MeshInstance3D.new()
	_wake.mesh = st.commit()
	_wake_mat = ShaderMaterial.new()
	_wake_mat.shader = WAKE
	_wake_mat.render_priority = 2
	_wake_mat.set_shader_parameter("len", L)
	_wake.material_override = _wake_mat
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake)


## her name on both sides in raised letters, JOKACHI on the funnel
func _name_her() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(def.get("ink", "f2c462"))
	m.metallic = 0.35
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = Color("ffc266")
	glow.append([m, 0.0, 1.1])
	for t in def.names:                     # [text, z, y, x, letter height]
		var tm := TextMesh.new()
		tm.text = t[0]
		tm.font_size = 96
		tm.pixel_size = float(t[4]) / 70.0
		tm.depth = 0.12
		tm.curve_step = 6.0
		for s in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			mi.material_override = m
			mi.position = Vector3(s * float(t[3]), float(t[2]), float(t[1]))
			mi.rotation.y = s * PI * 0.5
			mi.visibility_range_end = 700.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


static var _puff_ref: WeakRef          # not the material itself: a static outlives the graphics engine, and the app crashed on closing
func _build_smoke(at: Vector3) -> CPUParticles3D:
	var _puff: StandardMaterial3D = _puff_ref.get_ref() if _puff_ref else null
	if _puff == null:
		_puff = StandardMaterial3D.new()
		_puff_ref = weakref(_puff)
		_puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_puff.vertex_color_use_as_albedo = true
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(0.5, 0.0)
		g.width = 64
		g.height = 64
		g.gradient = Gradient.new()
		g.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)])
		_puff.albedo_texture = g
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (3.4 if id == "queen" or id == "ropax" else 2.2)
	q.material = _puff
	p.mesh = q
	p.amount = 26
	p.lifetime = 8.0
	p.local_coords = false
	p.position = at
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.8
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1.0))
	c.max_value = 4.0
	c.set_point_value(1, 3.6)
	p.scale_amount_curve = c
	var gr := Gradient.new()
	var soot := Color(0.20, 0.20, 0.22) if id == "steamer" else Color(0.62, 0.64, 0.67)
	gr.colors = PackedColorArray([Color(soot, 0.55), Color(soot.lightened(0.25), 0.28), Color(soot.lightened(0.4), 0.0)])
	gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	p.color_ramp = gr
	p.visibility_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 60, 120))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


# ------------------------------------------------------------------ the decks, while you are near
func _furnish() -> void:
	near = Node3D.new()
	near.name = "Decks"
	add_child(near)
	Dress.new().dress(self)
	engine = _voice("paddle_loop.wav" if id == "steamer" else "engine_loop.wav", 9.0, 170.0, true)
	engine.position = Vector3(0, wl + 1.0, float(info.water[0]) + 6.0)
	engine.volume_db = -60.0
	engine.play()
	_night = -1.0


func _strip() -> void:
	if near:
		near.queue_free()
	near = null
	if engine:
		engine.queue_free()
	engine = null
	music = null
	people.clear()
	lamps.clear()
	glow = glow.slice(0, 1) if _st == 2 else []


## one passenger or one of the crew; `area` = [x from, x to, z from, z to, y] they stroll in, or a place to stand
func add_person(rng: RandomNumberGenerator, pool: Array, area: Array, lines: Array, stays := NAN, act := "") -> void:
	if pool.is_empty():
		return
	var r: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1))
	var b := Node3D.new()
	near.add_child(b)
	b.position = Vector3(rng.randf_range(area[0], area[1]), area[4], rng.randf_range(area[2], area[3]))
	b.rotation.y = stays if not is_nan(stays) else rng.randf() * TAU
	var c := ChilozCharacter.new()
	b.add_child(c)
	c.setup(r.id, false)
	var tag := Label3D.new()
	tag.text = r.name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.0032
	tag.outline_size = 10
	tag.position.y = c.height + 0.35
	tag.visibility_range_end = 9.0
	b.add_child(tag)
	people.append({"node": b, "char": c, "tag": tag, "name": r.name, "to": b.position, "wait": rng.randf_range(0.5, 8.0), "say": 0.0, "next": 0.0,
		"area": area, "lines": lines, "still": not is_nan(stays), "act": act, "k": people.size(), "r": r, "yaw": b.rotation.y})


func _folk(dt: float) -> void:
	var me := to_local(player.global_position)
	for p in people:
		var b: Node3D = p.node
		var to_me := Vector2(me.x - b.position.x, me.z - b.position.z)
		var close := to_me.length() < 2.3 and absf(me.y - b.position.y) < 1.5
		if close and p.say <= 0.0 and _t > p.next and not (p.lines as Array).is_empty():
			var s: String = p.lines[(int(p.k) + int(_t / 13.0)) % (p.lines as Array).size()]
			p.say = 4.2
			p.next = _t + 13.0
			(p.tag as Label3D).text = "%s\n%s" % [p.name, s]
			(p.char as ChilozCharacter).wave(1.5)
			if main.residents.has_method("speak") and main.get_node_or_null("Voices"):
				main.get_node("Voices").speak(b, s, String(p.r.get("species", "penguin")), String(p.r.get("sex", "m")), String(p.r.id))
		elif p.say > 0.0:
			p.say -= dt
			if p.say <= 0.0:
				(p.tag as Label3D).text = p.name
		var v := 0.0
		var go: Vector3 = p.to - b.position
		if close:
			b.rotation.y = lerp_angle(b.rotation.y, atan2(-to_me.x, -to_me.y), 1.0 - exp(-7.0 * dt))
		elif p.still:
			b.rotation.y = lerp_angle(b.rotation.y, p.yaw, 1.0 - exp(-3.0 * dt))
			if p.act != "" and fmod(_t + float(p.k) * 1.3, 5.0) < dt:
				(p.char as ChilozCharacter).gesture(p.act, 3.4)
		elif go.length() > 0.12:
			v = 1.1
			b.position += go.normalized() * v * dt
			b.rotation.y = lerp_angle(b.rotation.y, atan2(-go.x, -go.z), 1.0 - exp(-6.0 * dt))
		else:
			p.wait -= dt
			if p.wait <= 0.0:
				p.wait = randf_range(3.0, 12.0)
				p.to = Vector3(randf_range(p.area[0], p.area[1]), p.area[4], randf_range(p.area[2], p.area[3]))
		(p.char as ChilozCharacter).animate(dt, v)


# ------------------------------------------------------------------ every frame
func tick(dt: float) -> void:
	if _st != 2:
		return
	var k := clampf(absf(speed) / 7.0, 0.0, 1.0)
	for s in _spin:
		(s[0] as Node3D).rotate_object_local(s[1], speed * float(s[2]) * dt)
	if _wake:
		_wake.visible = Settings.ship_fx
		_wake_mat.set_shader_parameter("go", sqrt(k))
		_wake_mat.set_shader_parameter("bend", clampf(-_turn / maxf(absf(speed), 1.5), -0.004, 0.004))
	for s in _smoke:
		(s as CPUParticles3D).emitting = Settings.ship_fx
	if absf(float(main.night) - _night) > 0.02:
		_night = main.night
		for m in _mats:
			(m as ShaderMaterial).set_shader_parameter("night", _night)
		for g in glow:
			(g[0] as StandardMaterial3D).emission_energy_multiplier = lerpf(g[1], g[2], _night)
		for o in lamps:
			o.light_energy = float(o.get_meta("e")) * maxf(_night, float(o.get_meta("day", 0.0)))
			o.visible = Settings.villa_lights and o.light_energy > 0.05
	if near:
		_folk(dt)
		if engine:
			engine.volume_db = lerpf(-22.0, -5.0, k)
			engine.pitch_scale = lerpf(0.75, 1.15, k)
