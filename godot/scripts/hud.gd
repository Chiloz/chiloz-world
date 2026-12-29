extends CanvasLayer
## On-screen interface: title chip, clock, FPS, a TRAVEL button (popup of every district), a toast for messages,
## help text, and touch controls (left joystick, right side to look, jump button) when the device has a touch screen.
## 2026-12-19 (UI update): one look for every panel (scripts/ui/uikit.gd: Kenney UI pack + our own kit), the place
## list became a Travel popup (button top right, or M), Settings became a tabbed panel (Graphics, Atmosphere, Sound,
## Player, Updates). Esc closes whichever panel is open.

const GOLD := Color(0.98, 0.78, 0.25)
const INK := Color(0.04, 0.07, 0.14, 0.78)
## [spot id, name, one line about it, colour group]
const PLACES := [
	["city", "KOPALA City", "Downtown · JOKACHI Tower", "city"],
	["hotel", "Samfya Grand", "Five-star hotel by the beach", "city"],
	["mall", "Riverdale Mall", "Shops, food and errands", "city"],
	["coffee", "Daily Cup", "Coffee near the beach", "city"],
	["beach", "Samfya Beach", "Sand, sea and sunsets", "water"],
	["pier", "Samfya Pier", "The pirate ship waits here", "water"],
	["cruise", "Cruise Terminal", "Six ships, one of them 200 m long", "water"],
	["park", "Park & Lake", "Trees, fishing and the lake", "nature"],
	["mountain", "The Mountain", "Waterfall, lake and caves", "nature"],
	["hollow", "The Hollow", "Creepy woods... go at night", "nature"],
	["town", "Mini Town", "Quiet streets and homes", "home"],
	["villa", "The Villa", "Pool, aquarium, private home", "home"],
	["heights", "Kopala Heights", "Six modern villas with pools", "home"],
]
const GROUP_COL := {"city": Color(0.98, 0.78, 0.25), "water": Color(0.3, 0.8, 0.95), "nature": Color(0.45, 0.85, 0.45),
	"home": Color(0.95, 0.55, 0.7), "sky": Color(0.75, 0.7, 1.0)}

var main: Node
var player: Node
var clock_l: Label
var fps_l: Label
var toast_l: Label
var help_l: Label
var hint_l: Label
var talk_b: Button
var dive_b: Button           # G6: phones, while swimming
var _ver_l: Label            # G7 updates
var _upd_l: Label
var _upd_b: Button
var _banner: HBoxContainer
var _banner_b: Button
var _banner_hidden := -1
var _jump_b: Button
var top: HBoxContainer          # the top bar (gameui.gd adds the wallet and journal buttons)
var modals: Array = []          # gameplay panels: while one is open, E does nothing and touches on it do not steer
var prompt_row: HBoxContainer
var _toast_t := 0.0
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _look_id := -1
var _knob: Panel
var _base: Panel
var _touch := false
var _root: Control
var _settings_b: Button
var _travel_b: Button
var time_b: Button
var torch_b: Button
var time_panel: PanelContainer


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	_touch = DisplayServer.is_touchscreen_available()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	add_child(root)
	_root = root

	top = HBoxContainer.new()
	top.position = Vector2(14, 12)
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	top.add_child(_chip("CHILOZ WORLD", GOLD))
	clock_l = _chip("10:00", Color.WHITE)
	top.add_child(clock_l)
	fps_l = _chip("60 fps", Color(0.7, 0.85, 1.0))
	top.add_child(fps_l)
	var gear := UIKit.icon_button("ic_gear")
	gear.tooltip_text = "Settings"
	gear.custom_minimum_size = Vector2(40, 34)
	gear.pressed.connect(toggle_settings)
	top.add_child(gear)
	_settings_b = gear
	# 2026-12-19 (night): TIME & WEATHER switcher for testing (scripts/ui/timepanel.gd; F2). Admins only once live.
	time_b = UIKit.icon_button("ic_atmos")
	time_b.tooltip_text = "Time & weather (F2)"
	time_b.custom_minimum_size = Vector2(40, 34)
	top.add_child(time_b)
	# 2026-12-19 (late): first-person "eye view" (V) and the torch (L), mostly for phones
	var eye := UIKit.icon_button("ic_eye")
	eye.tooltip_text = "Eye view / follow view (V)"
	eye.custom_minimum_size = Vector2(40, 34)
	eye.pressed.connect(func(): player.set_first_person(not player.first_person))
	top.add_child(eye)
	torch_b = UIKit.icon_button("ic_torch")
	torch_b.tooltip_text = "Torch (L)"
	torch_b.custom_minimum_size = Vector2(40, 34)
	torch_b.pressed.connect(func(): if main.get("torch"): main.torch.toggle())
	top.add_child(torch_b)
	_build_settings(root)
	_build_choice(root)
	_build_travel(root)
	time_panel = preload("res://scripts/ui/timepanel.gd").new()
	root.add_child(time_panel)
	time_panel.setup(main, self)
	modals.append(time_panel)
	time_b.pressed.connect(time_panel.toggle)
	time_b.visible = time_panel.allowed()
	Net.user_changed.connect(func(): time_b.visible = time_panel.allowed())
	for pnl in [_panel, _choice, _travel]:
		pnl.z_index = 10                # panels sit above the toast row, banner and prompt pills
	_fader = ColorRect.new()
	_fader.color = Color(0.02, 0.03, 0.06, 0.0)
	_fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fader)

	# the old column of 11 place buttons took a whole side of the screen: now one button opens the Travel popup
	_travel_b = UIKit.icon_button("ic_travel", "TRAVEL", "PrimaryButton")
	_travel_b.tooltip_text = "Travel anywhere (M)"
	_travel_b.add_theme_font_size_override("font_size", 15)
	_travel_b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_travel_b.offset_left = -150
	_travel_b.offset_right = -14
	_travel_b.offset_top = 8
	_travel_b.offset_bottom = 50
	_travel_b.icon = _tint(UIKit.tex("ic_travel"), Color(0.3, 0.18, 0.02))
	_travel_b.pressed.connect(toggle_travel)
	root.add_child(_travel_b)

	toast_l = _chip("", GOLD)
	toast_l.visible = false
	toast_l.z_index = 20
	_centered_row(root, toast_l, true, 62.0)

	# G7: "update ready / new version" banner under the top bar (tap it, or x to hide)
	_banner = HBoxContainer.new()
	_banner.add_theme_constant_override("separation", 4)
	_banner.visible = false
	_banner_b = Button.new()
	_banner_b.focus_mode = Control.FOCUS_NONE
	_banner_b.add_theme_stylebox_override("normal", _box(Color(0.35, 0.27, 0.06, 0.95), 14))
	_banner_b.add_theme_stylebox_override("hover", _box(Color(0.5, 0.38, 0.08, 0.98), 14))
	_banner_b.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	_banner_b.pressed.connect(_update_action)
	_banner.add_child(_banner_b)
	var x := Button.new()
	x.text = "×"
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_stylebox_override("normal", _box(INK, 14))
	x.pressed.connect(func(): _banner.visible = false; _banner_hidden = Updater.state)
	_banner.add_child(x)
	_centered_row(root, _banner, true, 104.0)
	_on_update()

	hint_l = _chip("", Color.WHITE)
	hint_l.visible = false
	prompt_row = _centered_row(root, hint_l, false, 70.0)
	prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_row.add_theme_constant_override("separation", 8)

	help_l = Label.new()
	help_l.text = "Click to look around · WASD move · Shift run · Space jump / swim up · C dive · Wheel zoom · hold T fast time · Esc mouse · F1 hide" if not _touch else "Left thumb: walk (push far to run) · Right side: look · JUMP button"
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
		jump.button_down.connect(func(): player.touch_rise = true)      # G6: held = swim up
		jump.button_up.connect(func(): player.touch_rise = false)
		root.add_child(jump)
		_jump_b = jump
		dive_b = Button.new()
		dive_b.text = "DIVE"
		dive_b.add_theme_font_size_override("font_size", 16)
		dive_b.custom_minimum_size = Vector2(72, 72)
		dive_b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		dive_b.position = Vector2(-104, -212)
		dive_b.focus_mode = Control.FOCUS_NONE
		dive_b.add_theme_stylebox_override("normal", _box(Color(0.04, 0.3, 0.42, 0.55), 36))
		dive_b.button_down.connect(func(): player.touch_dive = true)
		dive_b.button_up.connect(func(): player.touch_dive = false)
		dive_b.visible = false
		root.add_child(dive_b)
		talk_b = Button.new()
		talk_b.text = "USE"
		talk_b.add_theme_font_size_override("font_size", 18)
		talk_b.custom_minimum_size = Vector2(84, 84)
		talk_b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		talk_b.position = Vector2(-210, -120)
		talk_b.focus_mode = Control.FOCUS_NONE
		talk_b.add_theme_stylebox_override("normal", _box(Color(0.35, 0.27, 0.06, 0.6), 42))
		talk_b.pressed.connect(func(): main.interact_now())
		talk_b.visible = false
		root.add_child(talk_b)


func set_clock(h: float) -> void:
	if clock_l:
		var hh := int(h)
		var mm := int((h - hh) * 60.0)
		clock_l.text = ("Night  " if h < 6.0 or h >= 19.0 else "") + "%02d:%02d" % [hh, mm]


func toast(t: String, secs := 2.2) -> void:
	toast_l.text = "  " + t + "  "
	toast_l.visible = true
	_toast_t = secs


func hint(t: String) -> void:
	prompt(t, [])


## The "press E" prompt (interact.js): the name of the thing, then one pill per action. E runs the first, Shift+E the
## second, and every pill can be tapped or clicked (phones show no key hints). Empty name and actions hides it.
func prompt(name: String, actions: Array) -> void:
	if hint_l == null:
		return
	for c in prompt_row.get_children():
		if c != hint_l:
			c.queue_free()
	hint_l.text = "  " + name + "  "
	hint_l.visible = name != ""
	for i in actions.size():
		var a: Dictionary = actions[i]
		var b := Button.new()
		var key := "" if _touch else ("E  " if i == 0 else ("Shift+E  " if i == 1 else ""))
		b.text = key + String(a.label)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 52 if _touch else 34)
		b.add_theme_font_size_override("font_size", 18 if _touch else 15)
		b.add_theme_color_override("font_color", Color(0.1, 0.07, 0.02) if i == 0 else Color.WHITE)
		b.add_theme_color_override("font_hover_color", Color(0.1, 0.07, 0.02) if i == 0 else Color.WHITE)
		b.add_theme_stylebox_override("normal", _box(Color(1.0, 0.7, 0.36, 0.95) if i == 0 else INK, 18))
		b.add_theme_stylebox_override("hover", _box(Color(1.0, 0.8, 0.5, 1.0) if i == 0 else Color(0.12, 0.2, 0.38, 0.9), 18))
		b.pressed.connect(a.run)
		prompt_row.add_child(b)
	if talk_b:
		talk_b.visible = false          # the pills are the buttons now


func fps_visible(on: bool) -> void:
	if fps_l:
		fps_l.visible = on


# ------------------------------------------------------------------ fade + choice panel (lift, stairs, doors)
var _fader: ColorRect
var _choice: PanelContainer
var _choice_title: Label
var _choice_grid: GridContainer


## Fades to black, runs `mid` (teleport, load a floor), waits `hold` seconds, fades back.
func fade(mid: Callable, hold := 0.25) -> void:
	var tw := create_tween()
	tw.tween_property(_fader, "color:a", 1.0, 0.25)
	await tw.finished
	await mid.call()
	await get_tree().create_timer(hold).timeout
	var tw2 := create_tween()
	tw2.tween_property(_fader, "color:a", 0.0, 0.35)


func panel_open() -> bool:
	return (_choice and _choice.visible) or (_panel and _panel.visible) or (_travel and _travel.visible) or modal_open()


func modal_open() -> bool:
	for m in modals:
		if is_instance_valid(m) and m.visible:
			return true
	return false


func _on_modal(pos: Vector2) -> bool:
	for m in modals + [_choice, _panel, _travel, top, _travel_b] + prompt_row.get_children():
		if is_instance_valid(m) and m.visible and (m as Control).get_global_rect().has_point(pos):
			return true
	return false


## a centred panel of a fixed size (the HUD is always 720 px tall: stretch mode canvas_items, aspect expand)
func _centre(p: Control, w: float, h: float) -> void:
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -w * 0.5
	p.offset_right = w * 0.5
	p.offset_top = -h * 0.5
	p.offset_bottom = h * 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH


## the panel's title row: Kenney title, a line under it, and a round close button
func _header(v: VBoxContainer, text: String, sub: String, close: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UIKit.title(text, 24))
	if sub != "":
		tv.add_child(UIKit.small(sub))
	h.add_child(tv)
	var x := UIKit.icon_button("ic_close")
	x.tooltip_text = "Close (Esc)"
	x.custom_minimum_size = Vector2(38, 38)
	x.pressed.connect(close)
	h.set_meta("close", x)
	v.add_child(h)
	h.add_child.call_deferred(x)          # after anything the caller puts in the row (quality switch)
	var line := ColorRect.new()
	line.color = Color(GOLD, 0.25)
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	return h


# ------------------------------------------------------------------ lift / stairs choice panel
func open_panel(title: String, items: Array, columns := 4) -> void:
	_choice_title.text = title
	_choice_grid.columns = columns
	for c in _choice_grid.get_children():
		c.queue_free()
	for it in items:
		var b := Button.new()
		b.text = it.label
		b.tooltip_text = it.get("tip", "")
		b.custom_minimum_size = Vector2(64, 48) if columns > 3 else Vector2(170, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		if it.get("current", false):
			b.disabled = true
		b.pressed.connect(it.action)
		_choice_grid.add_child(b)
	_choice.visible = true
	_choice.reset_size.call_deferred()
	_pop(_choice)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## today's challenges (game/challenges.gd keeps its own window). 2026-12-24: Esc did not close it and it stayed on top of the others
func board_open() -> bool:
	return main.get("challenges") != null and main.challenges._board != null and main.challenges._board.visible


func close_board() -> void:
	if board_open():
		main.challenges._board.visible = false


func close_panel() -> void:
	if _choice:
		_choice.visible = false


func _build_choice(root: Control) -> void:
	_choice = PanelContainer.new()
	_choice.set_anchors_preset(Control.PRESET_CENTER)
	_choice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_choice.grow_vertical = Control.GROW_DIRECTION_BOTH
	_choice.custom_minimum_size = Vector2(480, 0)
	_choice.visible = false
	root.add_child(_choice)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_choice.add_child(v)
	var h := _header(v, "", "", close_panel)
	_choice_title = (h.get_child(0) as VBoxContainer).get_child(0) as Label
	_choice_title.add_theme_font_size_override("font_size", 20)
	_choice_grid = GridContainer.new()
	_choice_grid.add_theme_constant_override("h_separation", 8)
	_choice_grid.add_theme_constant_override("v_separation", 8)
	v.add_child(_choice_grid)


## a panel pops in: quick scale + fade from its centre
func _pop(p: Control) -> void:
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(0.94, 0.94)
	p.modulate.a = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "scale", Vector2.ONE, 0.22)
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	ui_sound("open")


# ------------------------------------------------------------------ TRAVEL popup (button top right, or M)
var _travel: PanelContainer
var _travel_grid: GridContainer
var _online_box: VBoxContainer
var _online_sig := ""
var _found_box: VBoxContainer
var _back_b: Button
var _back := {}              # where you were before your last trip: {pos, yaw}


func toggle_travel() -> void:
	if _travel.visible:
		_travel.visible = false
		return
	_panel.visible = false
	close_panel()
	close_board()
	_online_sig = ""
	_fill_online()
	_fill_found()
	_back_b.visible = not _back.is_empty()
	_travel.visible = true
	_pop(_travel)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build_travel(root: Control) -> void:
	_travel = PanelContainer.new()
	_centre(_travel, 820, 560)
	_travel.visible = false
	root.add_child(_travel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_travel.add_child(v)
	var h := _header(v, "TRAVEL", "Pick a place and you're there. Press M any time.", toggle_travel)
	_back_b = UIKit.icon_button("ic_back", "Back to where I was", "Button")
	_back_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_b.pressed.connect(_travel_back)
	h.add_child(_back_b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 12)
	scroll.add_child(inner)
	_travel_grid = GridContainer.new()
	_travel_grid.columns = 3
	_travel_grid.add_theme_constant_override("h_separation", 10)
	_travel_grid.add_theme_constant_override("v_separation", 10)
	_online_box = VBoxContainer.new()
	_online_box.add_theme_constant_override("separation", 8)
	inner.add_child(_online_box)
	inner.add_child(_travel_grid)
	for pl in PLACES:
		_travel_grid.add_child(_place_card(pl[1], pl[2], GROUP_COL[pl[3]], "ic_pin", _travel_to.bind(pl[0], pl[1])))
	_found_box = VBoxContainer.new()
	_found_box.add_theme_constant_override("separation", 8)
	inner.add_child(_found_box)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 16)
	for g in [["city", "City"], ["water", "Beach & sea"], ["nature", "Nature"], ["home", "Homes"], ["sky", "Sky isles"]]:
		var dot := ColorRect.new()
		dot.color = GROUP_COL[g[0]]
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		legend.add_child(dot)
		legend.add_child(UIKit.small(g[1], UIKit.MUTED, 12))
	v.add_child(legend)


## one card: a coloured edge for its group, the name, one line about it
func _place_card(name: String, sub: String, col: Color, icon: String, go: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(246, 70)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st in ["normal", "hover", "pressed"]:
		var sb := UIKit.box(Color(1, 1, 1, 0.05 if st == "normal" else (0.11 if st == "hover" else 0.18)), 12)
		sb.border_width_left = 5
		sb.border_color = col
		b.add_theme_stylebox_override(st, sb)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 16
	hb.offset_right = -10
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := TextureRect.new()
	ic.texture = UIKit.tex(icon)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(22, 22)
	ic.modulate = col
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := Label.new()
	n.text = name
	n.add_theme_font_size_override("font_size", 17)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(n)
	var s := UIKit.small(sub, UIKit.MUTED, 12)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(s)
	hb.add_child(tv)
	b.add_child(hb)
	b.pressed.connect(go)
	return b


## 2026-12-24: who is online, where they are in words, and a card that takes you to them (scripts/net/friends.gd)
func _fill_online() -> void:
	var F: Node = main.get("friends")
	if F == null:
		return
	var people: Array = F.list() if F.ships.live() else []
	var sig := str(F.ships.live(), Settings.friends_join, people.map(func(o): return [o.uid, o.name, o.place.name, o.can]))
	if sig == _online_sig:
		return
	_online_sig = sig
	for c in _online_box.get_children():
		c.queue_free()
	if not F.ships.live():
		_online_box.add_child(UIKit.small("Sign in (Account, top bar) to see who is online and go to them.", UIKit.MUTED, 13))
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(UIKit.title("ONLINE NOW", 14, GROUP_COL.home))
	var inv := Button.new()
	inv.text = "Invite everybody to me"
	inv.focus_mode = Control.FOCUS_NONE
	inv.pressed.connect(F.invite)
	h.add_child(inv)
	var ck := CheckButton.new()
	ck.text = "Friends can join me"
	ck.focus_mode = Control.FOCUS_NONE
	ck.button_pressed = Settings.friends_join
	ck.toggled.connect(func(on): Settings.set_sound("friends_join", on))
	h.add_child(ck)
	_online_box.add_child(h)
	if people.is_empty():
		_online_box.add_child(UIKit.small("Nobody else right now.", UIKit.MUTED, 13))
		return
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	for o in people:
		var card := _place_card(("Join " if o.can == "" else "") + o.name, o.place.name if o.can in ["", "private"] else o.can, GROUP_COL.home, "ic_pin", func():
			_travel.visible = false
			F.join(o.uid))
		card.disabled = o.can != ""
		g.add_child(card)
	_online_box.add_child(g)


## sky isles you have found (by ship) show up here and take you to their rope buoy out at sea
func _fill_found() -> void:
	for c in _found_box.get_children():
		c.queue_free()
	if main and main.get("oceanarium") and main.oceanarium.found:          # only once you have sailed there
		_found_box.add_child(_place_card("Kopala Oceanarium", "The museum far out at sea", GROUP_COL.water, "ic_pin", func():
			_remember_back()
			_travel.visible = false
			fade(main.oceanarium.travel_to)))
	if main and main.get("blue_eye") and String(Net.user.get("owner", "")) == "penguin":      # Josaphat only, no other account ever sees this
		_found_box.add_child(_place_card("The eye", "Only you can see this card", GROUP_COL.water, "ic_pin", func():
			_travel.visible = false
			main.blue_eye.dive()))
	var isles: Node = main.sea.isles if main and main.get("sea") and main.sea and main.sea.get("isles") else null
	var found: Array = isles.found_list() if isles and isles.has_method("found_list") else []
	var head := UIKit.title("SKY ISLES YOU FOUND", 14, GROUP_COL.sky)
	_found_box.add_child(head)
	if found.is_empty():
		_found_box.add_child(UIKit.small("None yet. Sail the pirate ship from Samfya Pier far out to sea and look up...", UIKit.MUTED, 13))
		return
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	for nm in found:
		g.add_child(_place_card(nm, "Rope buoy out at sea", GROUP_COL.sky, "ic_isle", func():
			_remember_back()
			_travel.visible = false
			fade(func(): isles.travel_to(nm))))
	_found_box.add_child(g)


func _remember_back() -> void:
	if player:
		_back = {"pos": player.global_position, "yaw": player.yaw}


func _travel_to(id: String, name: String) -> void:
	_remember_back()
	_travel.visible = false
	fade(func():
		main.go(id)
		toast(name, 2.0))


func _travel_back() -> void:
	if _back.is_empty():
		return
	var b := _back
	_remember_back()
	_travel.visible = false
	fade(func():
		player.teleport(b.pos, b.yaw, true)
		toast("Back where you were", 2.0))


## a white kit icon in another colour (the Travel key is yellow, so its icon is dark)
func _tint(t: Texture2D, c: Color) -> Texture2D:
	var img := t.get_image()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y).a
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ SETTINGS (tabbed)
var _panel: PanelContainer
var _preset_btns := {}
var _rows := {}
var _atmos_rows: Array = []     # G11: keys of the Atmosphere switches / lists
var _pages := {}
var _tabs := {}
var _tab := "graphics"


func toggle_settings() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		close_board()
		_travel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh()
		_pop(_panel)


func show_tab(id: String) -> void:
	if not _pages.has(id):
		return
	_tab = id
	for k in _pages:
		(_pages[k] as Control).visible = k == id
		(_tabs[k] as Button).set_pressed_no_signal(k == id)


func _build_settings(root: Control) -> void:
	_panel = PanelContainer.new()
	_centre(_panel, 860, 600)
	_panel.visible = false
	root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	var h := _header(v, "SETTINGS", "Everything saves by itself.", toggle_settings)
	# quality: one segmented switch, always in view
	var q := HBoxContainer.new()
	q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	q.add_theme_constant_override("separation", 4)
	q.add_child(UIKit.small("Quality  ", UIKit.TEXT, 14))
	var seg := PanelContainer.new()
	seg.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.35), 10))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 2)
	seg.add_child(sh)
	q.add_child(seg)
	for name in ["low", "medium", "high"]:
		var b := Button.new()
		b.text = name.capitalize()
		b.toggle_mode = true
		b.theme_type_variation = "SegButton"
		b.custom_minimum_size = Vector2(84, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): Settings.use(name); _refresh(); toast("Quality: " + name.capitalize(), 1.6))
		sh.add_child(b)
		_preset_btns[name] = b
	h.add_child(q)
	# body: tab rail on the left, the chosen page on the right
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	v.add_child(body)
	var rail := VBoxContainer.new()
	rail.custom_minimum_size = Vector2(180, 0)
	rail.add_theme_constant_override("separation", 4)
	body.add_child(rail)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	var group := ButtonGroup.new()
	for t in [["graphics", "Graphics", "ic_graphics"], ["atmos", "Atmosphere", "ic_atmos"], ["sound", "Sound", "ic_sound"],
			["player", "Player", "ic_player"], ["updates", "Updates", "ic_updates"]]:
		var tb := UIKit.icon_button(t[2], t[1], "TabButton")
		tb.toggle_mode = true
		tb.button_group = group
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.custom_minimum_size = Vector2(0, 42)
		tb.add_theme_font_size_override("font_size", 16)
		tb.pressed.connect(func(): show_tab(t[0]); scroll.scroll_vertical = 0)
		rail.add_child(tb)
		_tabs[t[0]] = tb
		var pg := VBoxContainer.new()
		pg.add_theme_constant_override("separation", 6)
		pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pages.add_child(pg)
		_pages[t[0]] = pg
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(spacer)
	_ver_l = UIKit.small("", UIKit.MUTED, 11)
	_ver_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rail.add_child(_ver_l)
	# footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	var tip := UIKit.small("Tip: slow? Pick Low, or switch off effects under Atmosphere.", UIKit.MUTED, 13)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(tip)
	var done := Button.new()
	done.text = "DONE"
	done.theme_type_variation = "PrimaryButton"
	done.custom_minimum_size = Vector2(140, 44)
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(toggle_settings)
	foot.add_child(done)
	v.add_child(foot)
	_build_pages()
	show_tab(_tab)


func _build_pages() -> void:
	# ---- Graphics
	var g: VBoxContainer = _pages.graphics
	_section(g, "PICTURE")
	var sh := OptionButton.new()
	for t in ["Off", "Soft (near)", "Sharp (far)"]:
		sh.add_item(t)
	sh.item_selected.connect(func(i): Settings.set_value("shadows", i); _refresh())
	_rows["shadows"] = sh
	_row(g, "Shadows", sh)
	_slider(g, "scale", "Resolution", 0.5, 1.0, 0.05, func(x): return "%d%%" % int(x * 100), false, "Lower = faster, a bit softer")
	var fps := OptionButton.new()
	for t in ["30", "60", "Unlimited"]:
		fps.add_item(t)
	fps.item_selected.connect(func(i): Settings.set_value("max_fps", [30, 60, 0][i]); _refresh())
	_rows["max_fps"] = fps
	_row(g, "Frame limit", fps)
	_section(g, "HOW FAR YOU SEE")
	_slider(g, "view", "View distance", 250.0, 1500.0, 50.0, func(x): return "%d m" % int(x))
	_slider(g, "props", "Small details", 60.0, 400.0, 10.0, func(x): return "%d m" % int(x), false, "Benches, lamps, cars, signs")
	_slider(g, "trees", "Trees", 120.0, 600.0, 20.0, func(x): return "%d m" % int(x))
	_slider(g, "traffic", "Moving cars", 0.0, 24.0, 2.0, func(x): return "%d" % int(x), false, "Cars driving on the roads (0 = none)")
	_section(g, "RENDERER")
	var r := OptionButton.new()
	r.add_item("Compatibility (runs everywhere)")
	r.add_item("Forward+ (SSAO, fog, reflections)")
	r.item_selected.connect(func(i):
		Settings.set_renderer("forward_plus" if i == 1 else "gl_compatibility")
		toast("Renderer changes when you restart Chiloz World.", 4.0)
		_refresh())
	_rows["renderer"] = r
	_row(g, "Renderer", r, "Changes after a restart")
	_check(g, "ssao", "Ambient occlusion", "Forward+ only")
	_check(g, "volfog", "Volumetric fog", "Forward+ only")
	_check(g, "ssr", "Screen-space reflections", "Forward+ only")
	_section(g, "ON SCREEN")
	var show := CheckButton.new()
	show.toggled.connect(func(on): Settings.set_value("show_fps", on))
	_rows["show_fps"] = show
	_row(g, "Show FPS", show)
	# ---- Atmosphere
	var a: VBoxContainer = _pages.atmos
	_section(a, "SKY & WEATHER")
	_opt(a, "clouds", "Clouds", ["Off", "Simple", "Detailed"])
	_check(a, "weather", "Weather changes", "Off = always clear")
	_opt(a, "rain_fx", "Rain drops", ["Off", "Light", "Full"])
	_check(a, "lightning", "Lightning in storms")
	_check(a, "splashes", "Rain splashes and ripples")
	_check(a, "wet", "Wet, shiny ground in the rain")
	_check(a, "wind_fx", "Trees sway in the wind")
	_check(a, "stars", "Stars and the Milky Way")
	_check(a, "moon_shadows", "Moonlight shadows")
	_check(a, "fog_fx", "Dawn, dusk and storm haze")
	_check(a, "glow", "Glow", "Sun, lamps, lightning")
	_check(a, "sky_reflect", "Sky reflections")
	_section(a, "WATER")
	_opt(a, "water_q", "Water", ["Simple", "Good", "Best"])
	_check(a, "under_fx", "Light rays and caustics under water")
	_check(a, "falls_fx", "Waterfall mist, spray and foam")
	_check(a, "swim_fx", "Swimming splashes, ripples and wake")
	_section(a, "BEACH, SEA & SKY ISLES")
	_check(a, "beach_sand", "Wide sandy beach (Samfya)")
	_check(a, "footprints", "Footprints in the sand")
	_check(a, "sea_life", "Sea life", "Fish, dolphins, a whale")
	_check(a, "sea_decor", "Seabed details", "Seagrass, coral, arches")
	_check(a, "isle_life", "People and pets on sky isles")
	_check(a, "cloud_banks", "3D clouds (sky and sky isles)")
	_check(a, "ship_fx", "Ships' wake, foam and smoke")
	_check(a, "story_fx", "Story fireworks and light beams")
	_opt(a, "snow", "Christmas snow", ["Off", "Light", "Full"])
	_check(a, "xmas", "Christmas tree, lights and hats")
	_check(a, "mall_people", "Shoppers in Riverdale Mall")
	_check(a, "stadium_lights", "Stadium floodlights at night")
	_check(a, "stadium_crowd", "Stadium crowd on match day")
	_check(a, "villa_lights", "Villa lamps at night")
	_check(a, "gardens", "Gardens round the mini houses")
	_check(a, "street_props", "Street furniture: benches, signs, shelters")
	# ---- Sound
	var s: VBoxContainer = _pages.sound
	_section(s, "VOLUME")
	var pct := func(x): return "%d%%" % int(x * 100)
	_slider(s, "vol_master", "Volume", 0.0, 1.0, 0.05, pct, true)
	_slider(s, "vol_ambience", "Nature & city", 0.0, 1.0, 0.05, pct, true)
	_slider(s, "vol_effects", "Steps & water", 0.0, 1.0, 0.05, pct, true)
	_slider(s, "vol_ui", "Buttons & coins", 0.0, 1.0, 0.05, pct, true)
	var mute := CheckButton.new()
	mute.toggled.connect(func(on): Settings.set_sound("mute", on))
	_rows["mute"] = mute
	_row(s, "Mute all sound", mute)
	var vo := CheckButton.new()                     # N4: babble voices (scripts/sound/voices.gd)
	vo.focus_mode = Control.FOCUS_NONE
	vo.button_pressed = Settings.voices
	vo.toggled.connect(func(on): Settings.set_sound("voices", on))
	_row(s, "Character voices", vo, "Babble voices when people talk")
	# ---- Player
	var p: VBoxContainer = _pages.player
	_section(p, "WHO YOU ARE")
	var who := OptionButton.new()
	who.custom_minimum_size = Vector2(250, 0)
	who.fit_to_longest_item = false
	var ids: Array = ChilozCharacter.roster().keys()
	for i in ids.size():
		var rr: Dictionary = ChilozCharacter.roster()[ids[i]]
		who.add_item(("%s (main)" % rr.name) if rr.get("main", false) else "%s · %s" % [rr.name, String(rr.species).capitalize()])
		who.set_item_metadata(i, ids[i])
	who.item_selected.connect(func(i):
		Settings.character = who.get_item_metadata(i)
		Settings.save()
		player.set_character(Settings.character)
		toast("You are now " + String(ChilozCharacter.roster()[Settings.character].name)))
	_rows["character"] = who
	_row(p, "Character", who)
	_section(p, "THE WORLD")
	_slider(p, "residents", "Residents", 0.0, 40.0, 2.0, func(x): return "%d" % int(x), false, "People walking around Kopala")
	var mm := CheckButton.new()                      # 2026-12-20: the minimap (scripts/ui/minimap.gd)
	mm.focus_mode = Control.FOCUS_NONE
	mm.button_pressed = Settings.minimap
	mm.toggled.connect(func(on): Settings.set_sound("minimap", on))
	_row(p, "Minimap", mm, "Round map top-right · N or click it for the big map")
	_section(p, "CONTROLS")
	var keys := [["W A S D", "Walk"], ["Shift", "Run (Caps Lock: keep running)"], ["Space", "Jump · swim up"], ["C / Ctrl", "Dive"],
		["E · Shift+E", "Use, talk, open"], ["M", "Travel"], ["N", "Map"], ["H", "Challenges"], ["Tab", "Bag"], ["Q / J", "Journal"], ["T (hold)", "Fast time"],
		["Wheel", "Zoom"], ["Esc", "Free the mouse · close panels"], ["F1", "Hide the interface"]]
	if _touch:
		keys = [["Left thumb", "Walk (push far to run)"], ["Right side", "Look around"], ["JUMP / UP", "Jump · swim up"],
			["DIVE", "Dive (in water)"], ["Pills", "Tap to use, talk, open"], ["TRAVEL", "Go anywhere"]]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	for k in keys:
		var kl := Label.new()
		kl.text = " %s " % k[0]
		kl.add_theme_color_override("font_color", UIKit.GOLD_SOFT)
		kl.add_theme_stylebox_override("normal", UIKit.box(Color(1, 1, 1, 0.08), 6))
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kl.custom_minimum_size = Vector2(120, 0)
		grid.add_child(kl)
		grid.add_child(UIKit.small(k[1], UIKit.TEXT, 14))
	var card := _card(p)
	card.add_child(grid)
	# ---- Updates
	var u: VBoxContainer = _pages.updates
	_section(u, "THIS VERSION")
	var uc := _card(u)
	var uv := VBoxContainer.new()
	uv.add_theme_constant_override("separation", 8)
	uc.add_child(uv)
	_ver2_l = Label.new()
	_ver2_l.add_theme_font_size_override("font_size", 17)
	uv.add_child(_ver2_l)
	_upd_l = Label.new()
	_upd_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upd_l.custom_minimum_size = Vector2(420, 0)
	_upd_l.add_theme_color_override("font_color", Color(0.8, 0.88, 1.0))
	uv.add_child(_upd_l)
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 8)
	var chk := UIKit.icon_button("ic_updates", "Check for updates", "Button")
	chk.pressed.connect(Updater.check)
	uh.add_child(chk)
	_upd_b = Button.new()
	_upd_b.theme_type_variation = "PrimaryButton"
	_upd_b.visible = false
	_upd_b.pressed.connect(_update_action)
	uh.add_child(_upd_b)
	uv.add_child(uh)
	_section(u, "CREDITS")
	var cr := _card(u)
	var cl := UIKit.small("Chiloz World by Josaphat · JOKACHI.\nSky isle people, pets, Cloud Steps and interface pieces: Kenney (www.kenney.nl, CC0).\nShips: vinish.dev (CC BY 4.0, changed by us). Pirates: Quaternius (CC0).\nSounds and other assets: see the credits files in the game folder.", UIKit.TEXT, 13)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.custom_minimum_size = Vector2(420, 0)
	cr.add_child(cl)
	Updater.changed.connect(_on_update)
	_on_update()


func _section(v: Control, text: String) -> void:
	var l := UIKit.title(text, 13, Color(UIKit.GOLD, 0.9))
	if v.get_child_count() > 0:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(0, 6)
		v.add_child(sp)
	v.add_child(l)


func _card(v: Control) -> PanelContainer:
	var c := PanelContainer.new()
	var sb := UIKit.box(UIKit.CARD, 10)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.content_margin_left = 14
	c.add_theme_stylebox_override("panel", sb)
	v.add_child(c)
	return c


## one settings row: name (and a small line under it) on the left, the control on the right
func _row(v: Control, label: String, c: Control, help := "") -> void:
	var card := _card(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 15)
	tv.add_child(l)
	if help != "":
		tv.add_child(UIKit.small(help, UIKit.MUTED, 12))
	h.add_child(tv)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if c is OptionButton:
		c.custom_minimum_size.x = maxf(c.custom_minimum_size.x, 190)
	h.add_child(c)


func _opt(v: Control, key: String, label: String, items: Array) -> void:
	var o := OptionButton.new()
	for t in items:
		o.add_item(t)
	o.item_selected.connect(func(i): Settings.set_value(key, i); _refresh())
	_rows[key] = o
	_atmos_rows.append(key)
	_row(v, label, o)


func _check(v: Control, key: String, label: String, help := "") -> void:
	var c := CheckButton.new()
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on): Settings.set_value(key, on); _refresh())
	_rows[key] = c
	_atmos_rows.append(key)
	_row(v, label, c, help)


func _slider(parent: Control, key: String, label: String, lo: float, hi: float, step: float, fmt: Callable, sound := false, help := "") -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(200, 26)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var val := Label.new()
	val.custom_minimum_size = Vector2(62, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_color_override("font_color", UIKit.GOLD_SOFT)
	s.value_changed.connect(func(x): val.text = fmt.call(x))
	_rows[key + "_fmt"] = func(x): val.text = fmt.call(x)
	if sound:
		s.value_changed.connect(func(x): Settings.set_sound(key, x))
	else:
		s.drag_ended.connect(func(_c): Settings.set_value(key, s.value); _refresh())
	h.add_child(s)
	h.add_child(val)
	_rows[key] = s
	_row(parent, label, h, help)


var _ver2_l: Label


func _on_update() -> void:
	if _ver_l == null or _banner == null:
		return
	var ver := "Chiloz World %s%s · %s" % [Boot.version, " (update on %s)" % Boot.base_version if Boot.patch_mounted != "" else "", OS.get_name()]
	_ver_l.text = ver
	if _ver2_l:
		_ver2_l.text = ver
	_upd_l.text = Updater.text if Updater.text != "" else "Updates are checked when the game starts."
	match Updater.state:
		Updater.READY:
			_upd_b.text = "Restart now" if Updater.can_restart() else "Close & reopen"
			_upd_b.visible = Updater.can_restart()
			_banner_b.text = "Update %s ready · %s" % [Updater.patch_ver, "Restart now" if Updater.can_restart() else "close and reopen the app"]
		Updater.FULL:
			_upd_b.text = "Download %s" % Updater.full_ver
			_upd_b.visible = true
			_banner_b.text = "Chiloz World %s is out · Download" % Updater.full_ver
		_:
			_upd_b.visible = false
	var show: bool = (Updater.state == Updater.READY or Updater.state == Updater.FULL) and _banner_hidden != Updater.state
	if show and not _banner.visible:
		ui_sound("open")
	_banner.visible = show


func _update_action() -> void:
	if Updater.state == Updater.READY:
		Updater.restart()
	elif Updater.state == Updater.FULL:
		Updater.get_full()


func ui_sound(n: String) -> void:
	if main and main.get("sound") and main.sound:
		main.sound.ui(n)


func _labeled(text: String, c: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(130, 0)
	h.add_child(l)
	h.add_child(c)
	return h


func _refresh() -> void:
	for n in _preset_btns:
		_preset_btns[n].set_pressed_no_signal(Settings.preset == n)
	var who: OptionButton = _rows.character
	for i in who.item_count:
		if who.get_item_metadata(i) == Settings.character:
			who.select(i)
	_rows.mute.set_pressed_no_signal(Settings.mute)
	for k in ["vol_master", "vol_ambience", "vol_effects", "vol_ui"]:
		_rows[k].set_value_no_signal(Settings.get(k))
		_rows[k + "_fmt"].call(Settings.get(k))
	for k in ["residents", "scale", "view", "props", "trees"]:
		_rows[k].set_value_no_signal(Settings.get(k))
		_rows[k].value_changed.emit(Settings.get(k))
	_rows.shadows.select(Settings.shadows)
	_rows.max_fps.select({30: 0, 60: 1, 0: 2}.get(Settings.max_fps, 1))
	_rows.show_fps.set_pressed_no_signal(Settings.show_fps)
	for k in _atmos_rows:
		if _rows[k] is OptionButton:
			(_rows[k] as OptionButton).select(int(Settings.get(k)))
		else:
			(_rows[k] as BaseButton).set_pressed_no_signal(bool(Settings.get(k)))
	var fplus := RenderingServer.get_current_rendering_method() == "forward_plus"
	(_rows.renderer as OptionButton).select(1 if Settings.renderer == "forward_plus" else 0)
	(_rows.ssao as BaseButton).disabled = not fplus
	(_rows.volfog as BaseButton).disabled = not fplus
	(_rows.ssr as BaseButton).disabled = not fplus
	# Forward+ chosen but Godot fell back to Compatibility (no Vulkan / D3D12 on this machine): say so
	(_rows.renderer as OptionButton).tooltip_text = "" if fplus or Settings.renderer != "forward_plus" \
			else "Forward+ is not supported here: Chiloz World is running on Compatibility."


func _unhandled_input(event: InputEvent) -> void:
	if main and main.has_method("typing") and main.typing():
		return
	if event.is_action_pressed("map"):
		toggle_travel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and (_travel.visible or _panel.visible or _choice.visible or board_open()):
		_travel.visible = false
		_panel.visible = false
		close_panel()
		close_board()
		get_viewport().set_input_as_handled()



func _process(delta: float) -> void:
	if fps_l:
		fps_l.text = "%d fps" % Engine.get_frames_per_second()
	if _upd_l and Updater.state == Updater.DOWNLOADING and _panel.visible:
		_upd_l.text = "%s %d%%" % [Updater.text, int(Updater.progress * 100)]
	if dive_b and player:
		var sw: bool = player.swimming
		if dive_b.visible != sw:
			dive_b.visible = sw
			_jump_b.text = "UP" if sw else "JUMP"
			if not sw:
				player.touch_dive = false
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
		if event.pressed and _on_modal(event.position):
			return                      # a tap on a panel or a pill is for the button, not the joystick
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


## A full-width row that keeps its label centred (toasts at the top, prompts at the bottom).
func _centered_row(root: Control, l: Control, at_top: bool, from_edge: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if at_top else Control.PRESET_BOTTOM_WIDE)
	if at_top:
		row.offset_top = from_edge
		row.offset_bottom = from_edge + 34.0
	else:
		row.offset_top = -from_edge - 34.0
		row.offset_bottom = -from_edge
	row.add_child(l)
	root.add_child(row)
	return row


# ------------------------------------------------------------------ N3: health + hunger bars (scripts/game/vitals.gd)
var _hp_bar: ProgressBar
var _food_bar: ProgressBar
func vitals_bars(v: Node) -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 52)
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	_hp_bar = _vbar(box, "Health", Color(0.86, 0.2, 0.22))
	_food_bar = _vbar(box, "Hunger", Color(0.95, 0.62, 0.18))
	v.changed.connect(_on_vitals)
	_on_vitals(v.health, v.hunger)


func _vbar(parent: Control, tip: String, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(132, 9)
	b.show_percentage = false
	b.max_value = 100.0
	b.tooltip_text = tip
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var bg := _box(Color(0.05, 0.07, 0.12, 0.75), 5)
	bg.content_margin_top = 0
	bg.content_margin_bottom = 0
	var fg := _box(col, 5)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.set_meta("col", col)
	parent.add_child(b)
	return b


func _on_vitals(hp: float, food: float) -> void:
	if _hp_bar == null:
		return
	_hp_bar.value = hp
	_food_bar.value = food
	for pair in [[_hp_bar, hp], [_food_bar, food]]:
		var b: ProgressBar = pair[0]
		var low: bool = float(pair[1]) < 25.0
		(b.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = (Color(1, 0.25, 0.25) if low else b.get_meta("col"))
	_hp_bar.tooltip_text = "Health %d / 100" % int(hp)
	_food_bar.tooltip_text = "Hunger %d / 100 (eat or drink from your bag)" % int(food)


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
