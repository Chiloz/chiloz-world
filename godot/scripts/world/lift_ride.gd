extends Node3D
## THE LIFT (2026-12-24, Josaphat: "the character has to see the elevator open and go in, the floors show on the right side to
## choose the floor, then the animation of the elevator moving when actually it is loading, instead of that annoying black screen").
## One cabin per tower, always waiting on the floor you are on. E: the doors slide open, you walk in and turn round, the buttons are on
## the right of the screen; pick one: the doors close, the shaft lights run past the glass, the display counts, and while nobody can
## look out the next floor is loaded and the cabin (with you) moves there. Ding, doors open, you walk out.
## Local frame: the doorway is at z = 0, the room at +Z, the cabin at -Z.

const W := 2.5
const D := 2.5
const H := 2.45
const IN := Vector3(-0.25, 0.05, -1.55)

var main: Node
var player: CharacterBody3D
var title := ""
var stops: Callable              # () -> [{label, tip, n, y}] top floor first
var here: Callable               # () -> n
var arrive: Callable             # (n): loads floor n and calls place()
var prepare := Callable()        # (n): start loading in the background
var busy := false
var rides := 0                   # tests
var _leaf: Array = []            # [node, side, inner]
var _open := 0.0
var _cam: Camera3D
var _bars: Node3D
var _num: Label3D
var _num_out: Label3D
var _panel: PanelContainer
var _grid: GridContainer
var _hum: AudioStreamPlayer
var _pick := -999
var _shake := 0.0
var _speed := 0.0
signal _picked


func setup(m: Node, p: CharacterBody3D, t: String, door_w := 1.8, door_h := 2.4) -> void:
	main = m
	player = p
	title = t
	name = "Lift"
	_cabin(door_w, door_h)
	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.near = 0.05
	add_child(_cam)
	_cam.position = Vector3(W * 0.5 - 0.14, 2.12, -0.3 - D + 0.14)
	_cam.basis = Basis.looking_at(Vector3(-0.55, 1.05, -0.2) - _cam.position, Vector3.UP)      # local: the towers stand anywhere
	_hum = AudioStreamPlayer.new()
	_hum.stream = _hum_wave()
	_hum.bus = "Effects"
	_hum.volume_db = -60.0
	add_child(_hum)
	_ui()


# ------------------------------------------------------------------ the cabin
func _mat(c: Color, rough := 0.5, metal := 0.0, glow := 0.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha)
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _box(a: Vector3, b: Vector3, m: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	mi.mesh = bm
	mi.material_override = m
	mi.position = (a + b) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cabin(dw: float, dh: float) -> void:
	var wood := _mat(Color("5a3a24"), 0.45)
	var gold := _mat(Color("d8b068"), 0.3, 0.7)
	var dark := _mat(Color("20242c"), 0.35, 0.3)
	var steel := _mat(Color("aeb6c0"), 0.28, 0.6)
	var lamp := _mat(Color("ffe6bd"), 0.5, 0.0, 1.6)
	var glass := _mat(Color("9fd0ea"), 0.05, 0.0, 0.0, 0.22)
	var x := W * 0.5
	var z0 := -0.3
	var z1 := z0 - D
	_box(Vector3(-x, -0.1, -0.02), Vector3(x, 0.045, z1), dark)                          # floor, threshold included
	for i in 3:
		_box(Vector3(-0.8 + i * 0.05, 0.045, z0 - 0.5 - i * 0.05), Vector3(0.8 - i * 0.05, 0.047 + i * 0.002, z1 + 0.5 + i * 0.05), gold if i % 2 == 0 else dark)
	_box(Vector3(-x, H, z0), Vector3(x, H + 0.1, z1), dark)
	_box(Vector3(-0.85, H - 0.03, z0 - 0.4), Vector3(0.85, H, z1 + 0.4), lamp)
	for s in [-1.0, 1.0]:
		_box(Vector3(s * x, 0, z0), Vector3(s * (x + 0.08), H, z1), wood)
		_box(Vector3(s * (x - 0.05), 0.92, z0 - 0.15), Vector3(s * (x - 0.1), 0.98, z1 + 0.1), gold)
		_box(Vector3(s * (x - 0.005), 0.0, z0), Vector3(s * x, 0.16, z1), gold)
		_box(Vector3(s * dw * 0.5, 0, z0 + 0.02), Vector3(s * x, H, z0 - 0.05), dark)   # the front beside the doors
	_box(Vector3(-x, 0, z1), Vector3(x, H, z1 - 0.08), wood)
	_box(Vector3(-x + 0.3, 1.0, z1 + 0.012), Vector3(x - 0.3, 2.2, z1), _mat(Color("c9d8e2"), 0.04, 0.9))
	_box(Vector3(-dw * 0.5, dh, z0 + 0.02), Vector3(dw * 0.5, H, z0 - 0.05), dark)
	# the doors: outer pair (the floor's) and inner pair (the cabin's), each leaf with a tall window
	for inner in [false, true]:
		for s in [-1.0, 1.0]:
			var n := Node3D.new()
			add_child(n)
			var z := -0.24 if inner else -0.12
			var hw := dw * 0.25
			var c0 := -hw
			for q in [[c0, -0.13, 0.0, dh], [0.13, hw, 0.0, dh], [-0.13, 0.13, 0.0, 0.5], [-0.13, 0.13, 2.05, dh]]:
				_box(Vector3(q[0], q[2] + 0.02, z - 0.02), Vector3(q[1], q[3], z + 0.02), steel, n)
			_box(Vector3(-0.13, 0.5, z - 0.008), Vector3(0.13, 2.05, z + 0.008), glass, n)
			_box(Vector3(-s * hw, 0.02, z - 0.024), Vector3(-s * (hw - 0.02), dh, z + 0.024), gold, n)
			n.position.x = s * hw
			_leaf.append([n, s, hw])
	# what runs past the windows while it rides
	_bars = Node3D.new()
	add_child(_bars)
	_bars.visible = false
	_box(Vector3(-dw * 0.5, 0, -0.17), Vector3(dw * 0.5, dh, -0.172), _mat(Color("0a0d14"), 0.9), _bars)
	for i in 3:
		var b := _box(Vector3(-dw * 0.5, 0, -0.18), Vector3(dw * 0.5, 0.16, -0.19), _mat(Color("ffc873"), 0.5, 0.0, 2.0), _bars)
		b.set_meta("i", i)
	_num = _label(Vector3(0, dh - 0.3, z0 - 0.1), PI, 42)
	_num_out = _label(Vector3(0, dh + 0.24, 0.13), 0.0, 38)
	var o := OmniLight3D.new()
	o.position = Vector3(0, H - 0.35, z0 - D * 0.5)
	o.omni_range = 3.4
	o.light_color = Color(1.0, 0.9, 0.74)
	o.light_energy = 1.1
	add_child(o)
	# nobody walks into the shaft: the player only goes in when the lift takes him
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(dw + 0.3, H, 0.16)
	cs.shape = sh
	cs.position = Vector3(0, H * 0.5, -0.12)
	body.add_child(cs)
	add_child(body)
	_set_doors(0.0)


func _label(p: Vector3, yaw: float, size: int) -> Label3D:
	var l := Label3D.new()
	l.font_size = size * 2
	l.pixel_size = 0.0022
	l.outline_size = 0
	l.modulate = Color("ffc873")
	l.position = p
	l.rotation.y = yaw
	add_child(l)
	return l


func _set_doors(k: float) -> void:
	_open = k
	for l in _leaf:
		(l[0] as Node3D).position.x = float(l[1]) * float(l[2]) * (1.0 + 1.92 * k)


func _hum_wave() -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 11025
	var d := PackedByteArray()
	d.resize(11025 * 2)
	for i in 11025:                                               # one second of whole waves: loops without a click
		var t := i / 11025.0 * TAU
		d.encode_s16(i * 2, int((sin(t * 58.0) * 0.5 + sin(t * 116.0) * 0.22 + sin(t * 174.0 + sin(t * 3.0)) * 0.12) * 15000.0))
	w.data = d
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = 11025
	return w


# ------------------------------------------------------------------ the buttons, on the right of the screen
func _ui() -> void:
	_panel = PanelContainer.new()
	_panel.theme = UIKit.theme()
	_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.offset_right = -22
	_panel.visible = false
	_panel.z_index = 12
	main.hud.add_child(_panel)
	main.hud.modals.append(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 17)
	t.add_theme_color_override("font_color", Color("ffd98a"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(_grid)
	var out := Button.new()
	out.text = "Step out"
	out.focus_mode = Control.FOCUS_NONE
	out.pressed.connect(func(): _choose(-999))
	v.add_child(out)


func _fill() -> void:
	for c in _grid.get_children():
		c.queue_free()
	var L: Array = stops.call()
	_grid.columns = 4 if L.size() > 8 else 1
	for f in L:
		var b := Button.new()
		b.text = String(f.label) if L.size() > 8 else "%s  %s" % [f.label, f.tip]
		b.tooltip_text = f.tip
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(52, 40) if L.size() > 8 else Vector2(200, 44)
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = int(f.n) == int(here.call())
		b.pressed.connect(_choose.bind(int(f.n)))
		_grid.add_child(b)


func _choose(n: int) -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	_pick = n
	_picked.emit()


# ------------------------------------------------------------------ the ride
func _stop(n: int) -> Dictionary:
	for f in stops.call():
		if int(f.n) == n:
			return f
	return {}


## tests and other code: go straight to floor n once inside (skips the panel)
func board(to := -998) -> void:
	if busy:
		return
	busy = true
	_num.text = String(_stop(int(here.call())).get("label", ""))
	main.hud.prompt("", [])
	var was_first: bool = player.first_person
	if was_first:
		player.set_first_person(false)
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	_sound("open")
	await _doors(1.0, 0.8)
	await _walk(Vector3(0, 0.03, 0.75))
	await _walk(IN)
	await _turn(global_rotation.y + PI)                            # face the doors again
	_cam.current = true
	if to == -998:
		_fill()
		_panel.visible = true
		_panel.reset_size.call_deferred()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await _picked
	else:
		_pick = to
	if _pick != -999 and _pick != int(here.call()):
		await _go(_pick)
	await _doors(1.0, 0.7)
	await _walk(Vector3(0, 0.03, 0.3))
	player.camera.current = true
	player.yaw = global_rotation.y + PI
	player.pitch = -0.15
	await _walk(Vector3(0, 0.03, 1.7))
	player.teleport(to_global(Vector3(0, 0.1, 1.7)), global_rotation.y + PI, true)
	player.set_physics_process(true)
	if was_first:
		player.set_first_person(true)
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	busy = false
	await _doors(0.0, 0.8)


func _go(n: int) -> void:
	var from: Dictionary = _stop(int(here.call()))
	var to: Dictionary = _stop(n)
	if to.is_empty():
		return
	if prepare.is_valid():
		prepare.call(n)
	await _doors(0.0, 0.8)
	_bars.visible = true
	_hum.play()
	var up := signf(float(to.y) - float(from.y))
	var trip := clampf(absf(float(to.y) - float(from.y)) / 14.0, 2.4, 5.5)
	var t := 0.0
	var moved := false
	var labels: Array = stops.call().filter(func(f): return (float(f.y) - float(from.y)) * up >= 0.0 and (float(to.y) - float(f.y)) * up >= 0.0)
	if up > 0.0:
		labels.reverse()
	while t < trip:
		await get_tree().process_frame
		var dt := minf(get_process_delta_time(), 0.1)               # a loading hiccup does not skip the ride
		t += dt
		var k := clampf(t / trip, 0.0, 1.0)
		_speed = up * smoothstep(0.0, 0.22, k) * (1.0 - smoothstep(0.78, 1.0, k))
		_shake = absf(_speed)
		_hum.volume_db = lerpf(-46.0, -17.0, _shake)
		_hum.pitch_scale = 0.8 + 0.45 * _shake
		_run_bars(dt)
		_num.text = ("▲ " if up > 0.0 else "▼ ") + String(labels[clampi(int(smoothstep(0.0, 1.0, k) * labels.size()), 0, labels.size() - 1)].label)
		if not moved and k > 0.45:
			moved = true
			var local := to_local(player.global_position)
			arrive.call(n)                                         # loads the floor and moves this cabin
			player.global_position = to_global(local)
			player.moved.emit(player.global_position)
			_cam.current = true
	_hum.stop()
	_shake = 0.0
	_bars.visible = false
	_num.text = String(to.label)
	rides += 1
	main.hud.toast("Ding · " + String(to.tip))
	_sound("ding")
	await get_tree().create_timer(0.35).timeout


func _run_bars(dt: float) -> void:
	for b in _bars.get_children():
		if b.has_meta("i"):
			if not b.has_meta("y"):
				b.set_meta("y", float(b.get_meta("i")) * 1.1)
			var y := fposmod(float(b.get_meta("y")) - _speed * 5.5 * dt, 3.3)
			b.set_meta("y", y)
			(b as Node3D).position.y = y - 0.4
			(b as Node3D).visible = y > 0.45 and y < 2.7


func _process(dt: float) -> void:
	if _cam.current:
		var t := Time.get_ticks_msec() / 1000.0
		_cam.h_offset = sin(t * 31.0) * 0.0035 * _shake
		_cam.v_offset = sin(t * 23.0) * 0.006 * _shake
		player.character.animate(dt, 0.0)


func _doors(k: float, secs: float) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(_set_doors, _open, k, secs)
	await tw.finished


## the character walks there by itself (its own walking animation)
func _walk(to: Vector3) -> void:
	var last := INF
	for i in 900:
		var goal := to_global(to)
		var d := goal - player.global_position
		var flat := Vector2(d.x, d.z)
		if flat.length() < 0.06 or flat.length() > last + 0.5:
			break
		last = flat.length()
		var dt := minf(get_process_delta_time(), 0.1)
		var step := minf(2.3 * dt, flat.length())
		player.global_position += Vector3(flat.x, 0, flat.y).normalized() * step
		player.global_position.y = lerpf(player.global_position.y, goal.y, minf(1.0, dt * 10.0))
		player.body.rotation.y = lerp_angle(player.body.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-12.0 * dt))
		player.character.animate(dt, 2.3)
		player.moved.emit(player.global_position)
		await get_tree().process_frame


func _turn(yaw: float) -> void:
	for i in 60:
		if absf(angle_difference(player.body.rotation.y, yaw)) < 0.05:
			break
		var dt := minf(get_process_delta_time(), 0.1)
		player.body.rotation.y = lerp_angle(player.body.rotation.y, yaw, 1.0 - exp(-9.0 * dt))
		player.character.animate(dt, 1.0)
		await get_tree().process_frame


func _sound(n: String) -> void:
	if main.sound:
		main.sound.ui(n)


func place(p: Vector3, yaw: float) -> void:
	global_position = p
	rotation.y = yaw


func label_out(t: String) -> void:
	_num_out.text = t
