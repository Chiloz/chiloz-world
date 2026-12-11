extends CanvasLayer
## On-screen interface: title chip, clock, FPS, "go to" buttons for every district,
## a toast for messages, help text, and touch controls (left joystick, right side to look,
## jump button) when the device has a touch screen.

const GOLD := Color(0.98, 0.78, 0.25)
const INK := Color(0.04, 0.07, 0.14, 0.78)
const PLACES := [["city", "KOPALA City"], ["hotel", "Samfya Grand"], ["beach", "Samfya Beach"], ["mall", "Riverdale Mall"],
	["town", "Mini Town"], ["park", "Park & Lake"], ["mountain", "The Mountain"], ["hollow", "The Hollow"],
	["villa", "The Villa"], ["coffee", "Daily Cup"]]

var main: Node
var player: Node
var clock_l: Label
var fps_l: Label
var toast_l: Label
var help_l: Label
var _toast_t := 0.0
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _look_id := -1
var _knob: Panel
var _base: Panel
var _touch := false


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	_touch = DisplayServer.is_touchscreen_available()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top := HBoxContainer.new()
	top.position = Vector2(14, 12)
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	top.add_child(_chip("CHILOZ WORLD", GOLD))
	clock_l = _chip("10:00", Color.WHITE)
	top.add_child(clock_l)
	fps_l = _chip("60 fps", Color(0.7, 0.85, 1.0))
	top.add_child(fps_l)

	var places := VBoxContainer.new()
	places.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	places.position = Vector2(-150, 12)
	places.add_theme_constant_override("separation", 4)
	root.add_child(places)
	for pl in PLACES:
		var b := Button.new()
		b.text = pl[1]
		b.custom_minimum_size = Vector2(136, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", _box(INK))
		b.add_theme_stylebox_override("hover", _box(Color(0.12, 0.2, 0.38, 0.9)))
		b.add_theme_stylebox_override("pressed", _box(Color(0.35, 0.27, 0.06, 0.95)))
		b.pressed.connect(main.go.bind(pl[0]))
		places.add_child(b)

	toast_l = _chip("", GOLD)
	toast_l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_l.position = Vector2(-90, 64)
	toast_l.visible = false
	root.add_child(toast_l)

	help_l = Label.new()
	help_l.text = "Click to look around · WASD move · Shift run · Space jump · Wheel zoom · hold T fast time · Esc mouse · F1 hide" if not _touch else "Left thumb: walk (push far to run) · Right side: look · JUMP button"
	help_l.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	help_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	help_l.add_theme_font_size_override("font_size", 13)
	help_l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_l.position = Vector2(14, -28)
	root.add_child(help_l)

	var sig := Label.new()
	sig.text = "Josaphat · JOKACHI"
	sig.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	sig.add_theme_font_size_override("font_size", 11)
	sig.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sig.position = Vector2(-128, -22)
	root.add_child(sig)

	if _touch:
		_base = _circle(120, Color(1, 1, 1, 0.12))
		_knob = _circle(54, Color(1, 1, 1, 0.35))
		_base.visible = false
		_knob.visible = false
		root.add_child(_base)
		root.add_child(_knob)
		var jump := Button.new()
		jump.text = "JUMP"
		jump.add_theme_font_size_override("font_size", 18)
		jump.custom_minimum_size = Vector2(84, 84)
		jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		jump.position = Vector2(-110, -120)
		jump.focus_mode = Control.FOCUS_NONE
		jump.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0.3), 42))
		jump.pressed.connect(func(): player.touch_jump = true)
		root.add_child(jump)


func set_clock(h: float) -> void:
	if clock_l:
		var hh := int(h)
		var mm := int((h - hh) * 60.0)
		clock_l.text = ("Night  " if h < 6.0 or h >= 19.0 else "") + "%02d:%02d" % [hh, mm]


func toast(t: String) -> void:
	toast_l.text = "  " + t + "  "
	toast_l.visible = true
	_toast_t = 2.2


func _process(delta: float) -> void:
	if fps_l:
		fps_l.text = "%d fps" % Engine.get_frames_per_second()
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			toast_l.visible = false
	if Input.is_action_just_pressed("toggle_hud"):
		for c in get_children():
			c.visible = not c.visible


func _input(event: InputEvent) -> void:
	if not _touch:
		return
	var half := get_viewport().get_visible_rect().size.x * 0.5
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < half and _stick_id < 0:
				_stick_id = event.index
				_stick_origin = event.position
				_base.visible = true
				_knob.visible = true
				_base.position = event.position - _base.size * 0.5
				_knob.position = event.position - _knob.size * 0.5
			elif event.position.x >= half and _look_id < 0:
				_look_id = event.index
		else:
			if event.index == _stick_id:
				_stick_id = -1
				player.touch_move = Vector2.ZERO
				_base.visible = false
				_knob.visible = false
			elif event.index == _look_id:
				_look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			var d: Vector2 = (event.position - _stick_origin).limit_length(60.0)
			_knob.position = _stick_origin + d - _knob.size * 0.5
			player.touch_move = d / 60.0
		elif event.index == _look_id:
			player.look(event.relative * player.touch_sensitivity)


func _chip(t: String, col: Color) -> Label:
	var l := Label.new()
	l.text = "  " + t + "  "
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_stylebox_override("normal", _box(INK))
	return l


func _box(c: Color, r := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _circle(d: float, c: Color) -> Panel:
	var p := Panel.new()
	p.size = Vector2(d, d)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _box(c, int(d / 2)))
	return p
