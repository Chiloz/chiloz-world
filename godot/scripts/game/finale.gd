extends Node3D
## THE FINALE OF THE BROKEN CROWN (2026-12-24, cloud Claude).
##   1. In the Crown Chamber the five shards fly onto the plinth, one on every note of the theme, and the crown is whole.
##   2. White light, and you stand on the CROWN BALCONY, high over Kopala at night: five beams of light rise where the shards were found,
##      fireworks, the crown turning in the air.
##   3. A message opens and stays as long as you want. You can read it again, walk round the balcony, take the crown, go home.
##
## THE MESSAGE IS PRIVATE. It is not in the app, not in the repo and never printed: it lives in the database under private/finale, the rules let only
## the two owners read it and only Josaphat write it (database.rules.json). Everybody else, and anybody offline, gets the general ending (GENERAL).
## Josaphat's account has the editor at the vault door, on the plinth and on the balcony ("Write the message"), and a preview.

const BAL := Vector3(150.0, 90.0, -60.0)
const LOOK := Vector3(0.0, 42.0, -160.0)
const BEAMS := [Vector3(-12, 60, -391), Vector3(420, -5, -20), Vector3(330, 0, -330), Vector3(-81, 20, -317), Vector3(57, 0, 40)]
const JOIN_AT := [2.86, 5.71, 8.57, 11.43, 14.29]      # seconds after the music starts here: the first beat of a bar each time
const MUSIC_FROM := 22.86                              # bar 8 of the theme; its big part (bar 16) is the moment on the balcony
const RISE := 22.4
const MAX_TEXT := 2000
const PATH := "private/finale"
const GENERAL := "To whoever carried it home:\n\nA crown is only gold until people come together under it. You climbed for it, dived for it, sailed for it and listened in the dark, and piece by piece you made it whole again.\n\nKopala's sky is quiet tonight because of you. The lamps are on, the ships are coming in, and somebody down there is looking up and wondering who lit the clouds.\n\nBring someone you love up here one day. The view is better with two.\n\nThank you for playing.\n\nCHILOZ WORLD"

signal read_done

var main: Node
var story: Node
var player: Node3D
var on := false                   # on the balcony (or on the way there)
var real := false                 # false = a preview or a visit: the story does not move
var root: Node3D
var text := ""                    # the private message, only in memory
var state := "none"               # none (not an owner) | loading | ok | empty | denied | offline
var opened := 0                   # tests
var shown := ""                   # tests: which ending is on the screen: "private", "general", "wait"
var bursts := 0
var _music: AudioStreamPlayer
var _layer: CanvasLayer
var _white: ColorRect
var _panel: PanelContainer
var _body: RichTextLabel
var _title: Label
var _row: HBoxContainer
var _edit: PanelContainer
var _box: TextEdit
var _info: Label
var _cam: Camera3D
var _crown: Node3D
var _keep := {}
var _fire_t := 0.0
var _type := 0.0
var _busy := false
var _grad: GradientTexture2D


func setup(m: Node, s: Node) -> void:
	main = m
	story = s
	player = m.player
	name = "Finale"
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	_white = ColorRect.new()
	_white.color = Color(1, 0.97, 0.9, 0)
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_white)
	_build_panel()
	Net.user_changed.connect(func():
		text = ""
		state = "none")


func owner_is(who: String) -> bool:
	return String(Net.user.get("owner", "")) == who


# ------------------------------------------------------------------ the private message
func fetch(done := Callable()) -> void:
	if String(Net.user.get("owner", "")) == "":
		state = "none"
		if done.is_valid():
			done.call()
		return
	state = "loading"
	Net.writer.send(HTTPClient.METHOD_GET, Net._url(PATH), null, "", func(code: int, body: String):
		if code == 200:
			var j = JSON.parse_string(body)
			text = String(j.get("text", "")) if j is Dictionary else ""
			state = "ok" if text.strip_edges() != "" else "empty"
		else:
			state = "denied" if code in [401, 403] else "offline"
		if done.is_valid():
			done.call())


func save_text(t: String, done := Callable()) -> void:
	t = t.strip_edges().left(MAX_TEXT)
	if not owner_is("penguin") or t == "":
		return
	Net.writer.send(HTTPClient.METHOD_PUT, Net._url(PATH), {"text": t, "t": {".sv": "timestamp"}}, "", func(code: int, _b: String):
		if code == 200:
			text = t
			state = "ok"
		if done.is_valid():
			done.call(code))


# ------------------------------------------------------------------ 1. the crown comes together (in the chamber)
func play(is_real: bool) -> void:
	if _busy or on:
		return
	_busy = true
	real = is_real
	fetch()
	var V: Node3D = story.vault
	player.piloting = true
	_sound(MUSIC_FROM)
	if V.inside and V.root:
		await _assemble(V)
	else:
		await _to_white(1.0)
	if V.inside:
		V.drop()
	_arrive()
	_busy = false


func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _assemble(V: Node3D) -> void:
	var c: Vector3 = V.at(V.PLINTH) + Vector3(0, 2.6, 0)
	var holder := Node3D.new()
	V.root.add_child(holder)
	holder.global_position = c
	var shards: Array = []
	var arcs: Array = []
	for i in 5:
		var s: Node3D = story._shard.duplicate()
		holder.add_child(s)
		s.visible = true
		s.scale = Vector3.ONE * 0.9
		shards.append(s)
		var a := GoldCrown.arc(i)
		holder.add_child(a)
		a.scale = Vector3.ONE * 0.8
		a.visible = false
		arcs.append(a)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.82, 0.45)
	glow.omni_range = 16.0
	glow.light_energy = 0.0
	holder.add_child(glow)
	_cam = Camera3D.new()
	_cam.environment = V.env
	_cam.fov = 60.0
	add_child(_cam)
	_hud(false)
	if not _headless():
		_cam.current = true
	var t := 0.0
	var joined := 0
	var from: Vector3 = player.global_position + Vector3(0, 1.0, 0) - c
	while t < RISE and is_instance_valid(holder):
		var dt := get_process_delta_time() if not _headless() else 0.1
		t += dt
		for i in 5:                                                # out of your hands, round the plinth, then each into its place
			var s: Node3D = shards[i]
			if not s.visible:
				continue
			var k := smoothstep(0.0, 2.2, t - i * 0.12)
			var a := TAU * i / 5.0 + t * 0.9 + PI / 5.0
			var orb := Vector3(sin(a) * 2.3, sin(t * 1.7 + i) * 0.35 + 0.4, cos(a) * 2.3)
			var q := smoothstep(JOIN_AT[i] - 1.1, JOIN_AT[i], t)
			var slot := Vector3(sin(TAU * (i + 0.5) / 5.0), 0.5, cos(TAU * (i + 0.5) / 5.0)) * 0.8
			s.position = from.lerp(orb, k).lerp(slot.rotated(Vector3.UP, holder.rotation.y * 0.0), q)
			s.rotation.y = t * 3.0
			if t >= JOIN_AT[i]:
				s.visible = false
				(arcs[i] as Node3D).visible = true
				joined += 1
				glow.light_energy = 7.0
				V.sfx("crystal", -1.0, pow(2.0, [4, 7, 9, 7, 12][i] / 12.0))
				_spark(holder, slot, 34, 0.5)
		glow.light_energy = maxf(joined * 0.35, glow.light_energy - dt * 6.0)
		if t > 15.5:                                                # whole: it rises and turns, the light grows
			var u := smoothstep(15.5, RISE, t)
			holder.global_position = c + Vector3(0, u * u * 6.5, 0)
			holder.rotation.y += dt * (0.6 + 4.0 * u)
			glow.light_energy = 2.0 + 14.0 * u
			(V.oculus.material_override as StandardMaterial3D).albedo_color.a = 0.06 + 0.5 * u
			_white.color.a = smoothstep(RISE - 1.6, RISE - 0.1, t)
		var ca := 0.5 + t * 0.075
		var r := lerpf(6.8, 4.6, smoothstep(0.0, 15.0, t)) + smoothstep(15.5, RISE, t) * 3.0
		_cam.look_at_from_position(c + Vector3(sin(ca) * r, 1.5 - smoothstep(14.0, RISE, t) * 2.2, cos(ca) * r), holder.global_position + Vector3(0, 0.35, 0), Vector3.UP)
		await get_tree().process_frame
	_white.color.a = 1.0
	_cam.queue_free()
	_cam = null


func _to_white(s: float) -> void:
	var tw := create_tween()
	tw.tween_property(_white, "color:a", 1.0, s)
	await tw.finished


func _hud(on_: bool) -> void:
	if main.hud:
		main.hud.visible = on_


func _sound(from: float) -> void:
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		_music.volume_db = -3.0
		_music.stream = load("res://audio/story/crown_theme.ogg")
		add_child(_music)
		_music.finished.connect(func():
			if on:
				_music.volume_db = -10.0                               # it goes on quietly while you read
				_music.play(0.0))
	_music.volume_db = -3.0
	_music.play(from)


# ------------------------------------------------------------------ 2. the Crown Balcony
func _arrive() -> void:
	on = true
	story._refresh()
	_fire_t = 0.4
	_keep = {"local": main.clock_local, "hour": main.hour, "day": main.day, "speed": main.clock_speed, "weather": main.weather.forced if main.weather else ""}
	main.clock_local = true                                          # night on this screen only; the shared clock is not touched
	main.clock_speed = 0.0
	main.hour = 20.6
	if main.weather:
		main.weather.force("clear")
	_balcony()
	player.teleport(BAL + Vector3(0, 0.2, 1.5), _yaw(), true)
	player.pitch = -0.12
	_sweep()


func _yaw() -> float:
	var d := LOOK - BAL
	return atan2(-d.x, -d.z)


## the camera comes in over the city's shoulder, then you have your own eyes back, then the message opens
func _sweep() -> void:
	_cam = Camera3D.new()
	_cam.far = 2500.0
	_cam.fov = 66.0
	add_child(_cam)
	if not _headless():
		_cam.current = true
	var dir := (LOOK - BAL) * Vector3(1, 0, 1)
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	var t := 0.0
	var L := 9.0 if not _headless() else 0.4
	while t < L and on:
		t += get_process_delta_time() if not _headless() else 0.1
		var u := smoothstep(0.0, L, t)
		_white.color.a = 1.0 - smoothstep(0.0, 1.6, t)
		var e := BAL + (-dir * 11.0 + side * 9.0 + Vector3(0, 7.0, 0)).lerp(-dir * 6.4 + side * 1.6 + Vector3(0, 3.2, 0), u)
		_cam.look_at_from_position(e, (BAL + dir * 26.0 + Vector3(0, 6.0, 0)).lerp(BAL + dir * 30.0 + Vector3(0, 3.5, 0), u), Vector3.UP)
		await get_tree().process_frame
	_white.color.a = 0.0
	if _cam:
		_cam.queue_free()
		_cam = null
	player.camera.current = true
	player.piloting = false
	if on:
		open_message()
	else:
		_hud(true)


func _balcony() -> void:
	root = Node3D.new()
	root.name = "CrownBalcony"
	add_child(root)
	root.global_position = BAL
	root.rotation.y = _yaw()
	var V: Node3D = story.vault
	var mats: Dictionary = V._materials()
	var k: RefCounted = V.VILLAKIT.new()
	var R := 6.0
	k.shape("vlight", V._cyl(R - 1.8, R, 0.6, 48), Transform3D(Basis(), Vector3(0, -0.3, 0)), false, true)
	k.shape("vstone", V._cyl(0.2, R - 1.9, 3.0, 24), Transform3D(Basis(), Vector3(0, -2.1, 0)))
	k.shape("vgold", V._cyl(1.5, 1.5, 0.04, 40), Transform3D(Basis(), Vector3(0, 0.01, 0)))
	k.shape("vfloor", V._cyl(1.38, 1.38, 0.05, 40), Transform3D(Basis(), Vector3(0, 0.02, 0)))
	var N := 30
	for i in N:
		var a := TAU * i / N
		var p := Vector3(sin(a), 0, cos(a)) * (R - 0.3)
		k.shape("vlight", V._cyl(0.07, 0.07, 0.95, 8), Transform3D(Basis(), p + Vector3(0, 0.47, 0)))
		if i % 6 == 0:
			k.shape("vlight", V._cyl(0.2, 0.17, 1.5, 12), Transform3D(Basis(), p + Vector3(0, 0.75, 0)))
			var ball := SphereMesh.new()
			ball.radius = 0.2
			ball.height = 0.4
			ball.radial_segments = 14
			ball.rings = 7
			k.shape("glowgold", ball, Transform3D(Basis(), p + Vector3(0, 1.68, 0)))
	k.build(root, mats)
	var tr := TorusMesh.new()
	tr.inner_radius = R - 0.4
	tr.outer_radius = R - 0.2
	tr.rings = 60
	tr.ring_segments = 8
	V._mesh(tr, "vgold", Vector3(0, 0.98, 0), root)
	var body := StaticBody3D.new()                                   # nobody falls off: a ring of glass you cannot see
	body.collision_layer = 1
	root.add_child(body)
	for i in 24:
		var a := TAU * i / 24.0
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(1.7, 5.0, 0.3)
		cs.shape = b
		body.add_child(cs)
		cs.transform = Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * (R - 0.15) + Vector3(0, 2.4, 0))
	_crown = GoldCrown.whole()
	root.add_child(_crown)
	_crown.scale = Vector3.ONE * 0.9
	_crown.position = Vector3(0, 2.7, -3.4)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.82, 0.5)
	l.light_energy = 2.4
	l.omni_range = 13.0
	root.add_child(l)
	l.position = Vector3(0, 3.8, -1.5)
	if not Settings.story_fx:
		return
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.disable_fog = true
	bm.albedo_color = Color(1.0, 0.78, 0.35, 0.16)
	for b in BEAMS:                                                  # where the five shards were found
		for w in [1.6, 4.2]:
			var c := CylinderMesh.new()
			c.top_radius = w * 1.7
			c.bottom_radius = w
			c.height = 420.0
			c.radial_segments = 14
			c.rings = 1
			c.cap_top = false
			c.cap_bottom = false
			var mi: MeshInstance3D = V._mesh(c, bm, Vector3.ZERO, root)
			mi.global_transform = Transform3D(Basis(), b + Vector3(0, 205, 0))


# ------------------------------------------------------------------ fireworks
func _dot() -> GradientTexture2D:
	if _grad == null:
		_grad = GradientTexture2D.new()
		_grad.width = 32
		_grad.height = 32
		_grad.fill = GradientTexture2D.FILL_RADIAL
		_grad.fill_from = Vector2(0.5, 0.5)
		_grad.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.65))
		_grad.gradient = g
	return _grad


func _sparks(n: int, life: float, speed: float, size: float, col: Color, col2: Color, grav: float) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.emitting = false
	c.explosiveness = 1.0
	c.amount = n
	c.lifetime = life
	c.spread = 180.0
	c.gravity = Vector3(0, -grav, 0)
	c.initial_velocity_min = speed * 0.72
	c.initial_velocity_max = speed
	c.damping_min = speed * 0.42
	c.damping_max = speed * 0.5
	c.scale_amount_min = 0.7
	c.scale_amount_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(col2, 0.0))
	g.add_point(0.12, col)
	g.add_point(0.65, Color(col2, 0.85))
	c.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	c.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _dot()
	m.disable_fog = true
	c.material_override = m
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c


func _spark(parent: Node3D, p: Vector3, n: int, size: float) -> void:
	var c := _sparks(n, 0.9, 3.5, size * 0.35, Color(1.0, 0.85, 0.5), Color(1.0, 0.6, 0.2), 1.0)
	parent.add_child(c)
	c.position = p
	c.emitting = true
	c.finished.connect(c.queue_free)


const COLS := [Color(1.0, 0.78, 0.3), Color(1.0, 0.35, 0.4), Color(0.35, 0.75, 1.0), Color(0.55, 1.0, 0.5), Color(0.85, 0.5, 1.0), Color(1.0, 0.55, 0.2), Color(1.0, 0.6, 0.85)]


func _rocket() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var dir := ((LOOK - BAL) * Vector3(1, 0, 1)).normalized()
	var side := dir.cross(Vector3.UP)
	var p := BAL + dir * rng.randf_range(75.0, 140.0) + side * rng.randf_range(-75.0, 75.0)
	p.y = rng.randf_range(104.0, 150.0)
	var col: Color = COLS[rng.randi() % COLS.size()]
	var trail := _sparks(1, 1.0, 0.01, 2.0, col, col, 0.0)               # the climbing light
	var dot := MeshInstance3D.new()
	dot.mesh = trail.mesh
	dot.material_override = (trail.material_override as StandardMaterial3D).duplicate()
	(dot.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	(dot.material_override as StandardMaterial3D).vertex_color_use_as_albedo = false
	(dot.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.85, 0.6, 0.9)
	trail.free()
	root.add_child(dot)
	dot.global_position = Vector3(p.x, p.y - 62.0, p.z)
	var tw := dot.create_tween()
	tw.tween_property(dot, "global_position:y", p.y, 1.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		dot.queue_free()
		if on and is_instance_valid(root):
			_burst(p, col, rng))


func _burst(p: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	bursts += 1
	var few := 0.4 if Settings.preset == "low" else (0.7 if Settings.preset == "medium" else 1.0)
	var big := rng.randf_range(24.0, 40.0)
	var two: Color = COLS[rng.randi() % COLS.size()] if rng.randf() < 0.5 else col
	var kinds := [[int(150 * few), 2.6, big, 2.1, col, two, 5.0]]
	if rng.randf() < 0.45:
		kinds.append([int(60 * few), 1.8, big * 0.5, 1.7, Color(1, 0.95, 0.8), two, 4.0])
	if rng.randf() < 0.3:                                             # a golden willow, long and falling
		kinds = [[int(170 * few), 4.2, big * 0.9, 1.7, Color(1.0, 0.85, 0.5), Color(1.0, 0.55, 0.15), 9.0]]
	for q in kinds:
		var c := _sparks(maxi(8, q[0]), q[1], q[2], q[3], q[4], q[5], q[6])
		root.add_child(c)
		c.global_position = p
		c.emitting = true
		c.finished.connect(c.queue_free)
	var d := p.distance_to(BAL) / 340.0
	get_tree().create_timer(d).timeout.connect(func():
		if on:
			story.vault.sfx("boom_%d" % (1 + rng.randi() % 2), -13.0 if _panel.visible else -8.0, rng.randf_range(0.85, 1.15))
			if rng.randf() < 0.4:
				story.vault.sfx("crackle", -18.0, rng.randf_range(0.9, 1.2)))


func _process(dt: float) -> void:
	if not on:
		return
	main.hour = 20.6
	if _crown and is_instance_valid(_crown):
		_crown.rotation.y += dt * 0.5
		_crown.position.y = 2.7 + sin(Time.get_ticks_msec() / 900.0) * 0.12
	if not _busy and player.global_position.distance_to(BAL) > 60.0:      # left by Travel, a respawn or Join
		_leave_balcony()
		return
	if Settings.story_fx and root:
		_fire_t -= dt
		if _fire_t <= 0.0:
			_fire_t = randf_range(0.35, 1.0) if not _panel.visible else randf_range(1.0, 2.2)
			_rocket()
	if _panel.visible and _type >= 0.0:                                  # the words appear at reading speed
		_type += dt * 34.0
		_body.visible_characters = int(_type)
		var ln := _body.get_character_line(mini(int(_type), maxi(0, _body.get_total_character_count() - 1)))
		if ln > 8:                                                         # a long letter moves up as it is written
			_body.scroll_to_line(ln - 8)
		if _type >= _body.get_total_character_count():
			_all_shown()


# ------------------------------------------------------------------ 3. the message
func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.theme = UIKit.theme()
	var pb := UIKit.panel_box()
	pb.bg_color = Color(0.03, 0.05, 0.12, 0.66)                           # the fireworks shine through
	pb.content_margin_left = 30
	pb.content_margin_right = 30
	_panel.add_theme_stylebox_override("panel", pb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.offset_left = -390
	_panel.offset_right = 390
	_panel.offset_top = -245
	_panel.offset_bottom = 245
	_panel.visible = false
	_layer.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	_title = UIKit.title("A MESSAGE FOR YOU", 24)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = false                                         # his words exactly as he typed them
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(720, 330)
	_body.add_theme_font_size_override("normal_font_size", 20)
	_body.add_theme_color_override("default_color", Color(1.0, 0.95, 0.86))
	_body.add_theme_constant_override("line_separation", 7)
	v.add_child(_body)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 12)
	v.add_child(_row)
	# ---- the editor (only Josaphat's account ever opens it)
	_edit = PanelContainer.new()
	_edit.theme = UIKit.theme()
	_edit.add_theme_stylebox_override("panel", UIKit.panel_box())
	_edit.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_edit.offset_left = -390
	_edit.offset_right = 390
	_edit.offset_top = -260
	_edit.offset_bottom = 260
	_edit.visible = false
	_layer.add_child(_edit)
	var w := VBoxContainer.new()
	w.add_theme_constant_override("separation", 10)
	_edit.add_child(w)
	w.add_child(UIKit.title("YOUR MESSAGE", 24))
	var help := UIKit.small("Only you can write it, and only the two owners can read it. It opens at the end of The Broken Crown.")
	w.add_child(help)
	_box = TextEdit.new()
	_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.custom_minimum_size = Vector2(720, 330)
	_box.add_theme_font_size_override("font_size", 18)
	_box.text_changed.connect(_count)
	w.add_child(_box)
	_info = UIKit.small("")
	w.add_child(_info)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	w.add_child(row)
	_button(row, "Close", close_editor)
	_button(row, "Save", _on_save, true)
	if main.hud and main.hud.get("modals") != null:
		main.hud.modals.append(_panel)
		main.hud.modals.append(_edit)


func _button(row: Container, t: String, f: Callable, first := false) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(130, 44)
	if first:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(f)
	row.add_child(b)
	return b


func open_message() -> void:
	opened += 1
	for c in _row.get_children():
		c.queue_free()
	_row.visible = false
	var t := GENERAL
	shown = "general"
	_title.text = "THE CROWN IS WHOLE"
	if state == "ok":
		t = text
		shown = "private"
		_title.text = "A MESSAGE FOR YOU"
	elif owner_is("penguin"):
		shown = "wait"
		t = "Your message is missing.\n\n" + {"empty": "Nothing is written yet. Press \"Write the message\" and it is there for her.",
			"denied": "The database said no: the new rules (private/finale) are not live yet.", "loading": "Still loading..."}.get(state, "No connection to the database right now.") + "\n\nOnly you see this note."
	elif owner_is("bunny") and state in ["loading", "denied", "offline"]:       # there IS something for her: never hide that behind the general ending
		shown = "wait"
		t = "There is a letter here with your name on it.\n\nThe light has not reached it yet. Check that you are online, then press Try again.\n\nIt will wait for you as long as it takes."
	_body.text = t
	_body.visible_characters = 0
	_body.scroll_to_line(0)
	_type = 0.0
	_panel.visible = true
	_hud(false)                                                           # only the night, the fireworks and the words
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.piloting = true


func _all_shown() -> void:
	_type = -1.0
	_body.visible_characters = -1
	_body.scroll_to_line(0)
	_row.visible = true
	if shown == "wait":
		if owner_is("penguin"):
			_button(_row, "Write the message", func():
				close_message()
				open_editor())
		_button(_row, "Try again", func(): fetch(open_message), true)
	_button(_row, "Look around", close_message, shown != "wait")


func close_message() -> void:
	_panel.visible = false
	_hud(true)
	player.piloting = false
	read_done.emit()


func open_editor() -> void:
	if not owner_is("penguin"):
		return
	_box.text = text
	_info.text = "Loading what you wrote before..."
	_box.editable = false
	_edit.visible = true
	player.piloting = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	fetch(func():
		if not _edit.visible:
			return
		if state in ["ok", "empty"]:
			_box.text = text
			_box.editable = true
			_box.grab_focus()
			_count()
		else:
			_info.text = "The database said no: the new rules are not live yet." if state == "denied" else "No connection right now. Close this and try again.")


func _count() -> void:
	_info.text = "%d of %d letters%s" % [_box.text.length(), MAX_TEXT, "  (too long: the end would be cut off)" if _box.text.length() > MAX_TEXT else ""]


func _on_save() -> void:
	if not _box.editable:
		return
	if _box.text.strip_edges() == "":
		_info.text = "Write something first."
		return
	if _box.text.strip_edges().length() > MAX_TEXT:
		_info.text = "Too long by %d letters. Shorten it a little, nothing is saved yet." % (_box.text.strip_edges().length() - MAX_TEXT)
		return
	_info.text = "Saving..."
	save_text(_box.text, func(code: int):
		_info.text = "Saved. It is waiting at the end of the story." if code == 200 else "NOT saved (%s). Copy your text somewhere safe and try again." % ("the rules are not live yet" if code in [401, 403] else "no connection"))


func close_editor() -> void:
	_box.release_focus()
	_edit.visible = false
	player.piloting = false


func _unhandled_input(e: InputEvent) -> void:
	if _panel and _panel.visible and (e.is_action_pressed("interact") or e.is_action_pressed("jump") or e.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		if _type >= 0.0:
			_all_shown()
	elif e.is_action_pressed("ui_cancel"):
		if _edit and _edit.visible:
			get_viewport().set_input_as_handled()
			close_editor()
		elif _panel and _panel.visible and _type < 0.0:
			get_viewport().set_input_as_handled()
			close_message()


# ------------------------------------------------------------------ on the balcony: E
func best(p: Vector3) -> Dictionary:
	if not on or _busy or _panel.visible or _edit.visible or _cam != null:
		return {}
	var d := p.distance_to(BAL)
	if d > 12.0:
		return {}
	var acts: Array = []
	if real:
		acts.append({"label": "Take the crown and go home", "run": take_crown})
	else:
		acts.append({"label": "Go back down to Kopala", "run": func(): go_home()})
	acts.append({"label": "Read the message again", "run": func():
		if state in ["ok", "empty", "none"]:
			open_message()
		else:
			fetch(open_message)})
	if owner_is("penguin"):
		acts.append({"label": "Write the message", "run": open_editor})
	return {"d": d, "name": "THE CROWN", "actions": acts}


func take_crown() -> void:
	go_home(true)


func go_home(with_crown := false) -> void:
	var go := func():
		_leave_balcony()
		var k: Vector3 = story.npcs.keeper.global_position
		player.teleport(k + Vector3(2.4, 0.3, 1.2), PI * 0.5, false)
		if with_crown:                                                    # only down here: a talk ends when you travel away from it
			story.crown_won()
	if main.hud and not _headless():
		main.hud.fade(go, 0.6)
	else:
		go.call()


func _leave_balcony() -> void:
	if not on:
		return
	on = false
	story._refresh()
	_panel.visible = false
	_white.color.a = 0.0
	player.piloting = false
	_hud(true)
	main.clock_local = _keep.get("local", false)
	main.clock_speed = _keep.get("speed", 1.0)
	main.hour = _keep.get("hour", 12.0)
	main.day = _keep.get("day", main.day)
	if main.weather:
		main.weather.force(_keep.get("weather", ""))
	if root:
		root.queue_free()
	root = null
	_crown = null
	if _cam:
		_cam.queue_free()
		_cam = null
		player.camera.current = true
	if _music and _music.playing:
		var tw := create_tween()
		tw.tween_property(_music, "volume_db", -50.0, 4.0)
		tw.tween_callback(func():
			if not on:
				_music.stop())
