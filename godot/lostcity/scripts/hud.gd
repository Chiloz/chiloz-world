extends CanvasLayer
## Words on the screen in the sea city: who is talking to you, the pause menu (Esc), the way back up, buttons for phones.
const SAY := {
	"king": ["KING MUMANA", ["A land creature? Those are a story we tell children.", "My fins are poison. My patience is worse.", "Bow, or be furniture."]],
	"queen": ["QUEEN MUMANA", ["Mumana, it has LEGS. Kill it or feed it, but decide.", "Swim slower. I am deciding whether you are dinner."]],
	"fins": ["THE FINS", ["Licence to breathe down here? No? Move along.", "I count two legs. That is two offences.", "Keep to the road, dry-skin."]],
	"guard": ["ASK and ANSWER", ["ASK: Welcome, sweet thing! Where are you going?   ANSWER: NOWHERE.", "ASK: There is a door...   ANSWER: AND IT IS SHUT.", "ASK: Come back later, darling!   ANSWER: OR DO NOT COME BACK."]],
	"mfinshi": ["MFINSHI", ["...", "SMALL.", "I SANK SHIPS BIGGER THAN YOUR WHOLE FAMILY."]],
	"fighter": ["FIGHTER", ["You bleed red? I have always wondered.", "Not today, land thing. Today I am on duty."]],
}
var city: Node3D
var talk: Label
var note: Label
var menu: Control
var _said := {}
var _hold := 0.0
var _up_t := 0.0


func _label(size: int, y: float) -> Label:
	var l := Label.new()
	l.anchor_left = 0.08
	l.anchor_right = 0.92
	l.anchor_top = y
	l.anchor_bottom = y
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0.03, 0.06, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func setup(c: Node3D) -> void:
	city = c
	layer = 20
	talk = _label(22, 0.86)
	note = _label(16, 0.14)
	note.modulate = Color(0.75, 0.93, 1.0)
	var phone := DisplayServer.is_touchscreen_available()
	tell("Swim up into the light to go home" if phone else "WASD swim   Space up   C down   Shift fast   Esc menu\nSwim up into the light to go home", 9.0)
	menu = CenterContainer.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.visible = false
	add_child(menu)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.08, 0.13, 0.93)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(26)
	sb.border_color = Color(0.25, 0.8, 1.0, 0.5)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	menu.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	for q in [["Keep swimming", toggle], ["Go home to Kopala", func(): city.leave()]]:
		var b := Button.new()
		b.text = q[0]
		b.custom_minimum_size = Vector2(280, 52)
		b.pressed.connect(q[1])
		v.add_child(b)
	var credit := Label.new()
	credit.text = "Characters made with Tripo\nSound: ElevenLabs"
	credit.add_theme_font_size_override("font_size", 12)
	credit.modulate.a = 0.6
	v.add_child(credit)
	if phone:
		_hold_button("UP", Vector2(-120, -250), func(on): city.body.touch_up = on)
		_hold_button("DOWN", Vector2(-120, -130), func(on): city.body.touch_down = on)
		_hold_button("FAST", Vector2(-240, -130), func(on): city.body.touch_fast = on)
		var m := _hold_button("II", Vector2(-100, 0), func(on): if on: toggle())
		m.anchor_top = 0.0
		m.anchor_bottom = 0.0
		m.offset_top = 20
		m.offset_bottom = 90


func _hold_button(t: String, at: Vector2, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = at.x
	b.offset_right = at.x + 96
	b.offset_top = at.y
	b.offset_bottom = at.y + 96
	b.modulate.a = 0.75
	b.button_down.connect(f.bind(true))
	b.button_up.connect(f.bind(false))
	add_child(b)
	return b


func tell(s: String, secs: float) -> void:
	note.text = s
	note.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(note, "modulate:a", 0.0, 1.2)


func toggle() -> void:
	menu.visible = not menu.visible
	city.body.frozen = menu.visible
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if menu.visible else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


## whoever you come close to has something to say (each line in turn, not again until you have been away)
func _process(dt: float) -> void:
	var p: Vector3 = city.body.position
	_hold -= dt
	if _hold <= 0.0:
		talk.modulate.a = move_toward(talk.modulate.a, 0.0, dt * 2.0)
	for q in city.people:
		if not is_instance_valid(q.n):
			continue
		var d: float = p.distance_to(q.n.position)
		if d < q.r and not q.get("near", false):
			q.near = true
			if _hold <= 0.0 and SAY.has(q.who):
				var k: int = _said.get(q.who, 0)
				_said[q.who] = k + 1
				var ls: Array = SAY[q.who][1]
				talk.text = "%s\n%s" % [SAY[q.who][0], ls[k % ls.size()]]
				talk.modulate.a = 1.0
				_hold = 5.0
		elif d > q.r * 1.6:
			q.near = false
	if p.y > 222.0:
		_up_t += dt
		if _up_t > 0.4:
			city.leave()
	else:
		_up_t = 0.0
