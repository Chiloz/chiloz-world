extends CanvasLayer
## On-screen interface: title chip, clock, FPS, "go to" buttons for every district,
## a toast for messages, help text, and touch controls (left joystick, right side to look,
## jump button) when the device has a touch screen.

const GOLD := Color(0.98, 0.78, 0.25)
const INK := Color(0.04, 0.07, 0.14, 0.78)
const PLACES := [["city", "KOPALA City"], ["hotel", "Samfya Grand"], ["beach", "Samfya Beach"], ["pier", "Samfya Pier"], ["mall", "Riverdale Mall"],
	["town", "Mini Town"], ["park", "Park & Lake"], ["mountain", "The Mountain"], ["hollow", "The Hollow"],
	["villa", "The Villa"], ["coffee", "Daily Cup"]]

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


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	_touch = DisplayServer.is_touchscreen_available()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	top = HBoxContainer.new()
	top.position = Vector2(14, 12)
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	top.add_child(_chip("CHILOZ WORLD", GOLD))
	clock_l = _chip("10:00", Color.WHITE)
	top.add_child(clock_l)
	fps_l = _chip("60 fps", Color(0.7, 0.85, 1.0))
	top.add_child(fps_l)
	var gear := Button.new()
	gear.text = "Settings"
	gear.focus_mode = Control.FOCUS_NONE
	gear.add_theme_stylebox_override("normal", _box(INK))
	gear.add_theme_stylebox_override("hover", _box(Color(0.12, 0.2, 0.38, 0.9)))
	gear.pressed.connect(toggle_settings)
	top.add_child(gear)
	_build_settings(root)
	_build_choice(root)
	_fader = ColorRect.new()
	_fader.color = Color(0.02, 0.03, 0.06, 0.0)
	_fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fader)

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
	toast_l.visible = false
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
	return (_choice and _choice.visible) or (_panel and _panel.visible) or modal_open()


func modal_open() -> bool:
	for m in modals:
		if is_instance_valid(m) and m.visible:
			return true
	return false


func _on_modal(pos: Vector2) -> bool:
	for m in modals + [_choice, _panel, top] + prompt_row.get_children():
		if is_instance_valid(m) and m.visible and (m as Control).get_global_rect().has_point(pos):
			return true
	return false


func open_panel(title: String, items: Array, columns := 4) -> void:
	_choice_title.text = title
	_choice_grid.columns = columns
	for c in _choice_grid.get_children():
		c.queue_free()
	for it in items:
		var b := Button.new()
		b.text = it.label
		b.tooltip_text = it.get("tip", "")
		b.custom_minimum_size = Vector2(64, 48) if columns > 3 else Vector2(150, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		if it.get("current", false):
			b.disabled = true
		b.pressed.connect(it.action)
		_choice_grid.add_child(b)
	_choice.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_panel() -> void:
	if _choice:
		_choice.visible = false


func _build_choice(root: Control) -> void:
	_choice = PanelContainer.new()
	_choice.add_theme_stylebox_override("panel", _box(Color(0.04, 0.07, 0.14, 0.95), 16))
	_choice.set_anchors_preset(Control.PRESET_CENTER)
	_choice.position = Vector2(-230, -220)
	_choice.custom_minimum_size = Vector2(460, 0)
	_choice.visible = false
	root.add_child(_choice)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_choice.add_child(v)
	_choice_title = Label.new()
	_choice_title.add_theme_font_size_override("font_size", 20)
	_choice_title.add_theme_color_override("font_color", GOLD)
	v.add_child(_choice_title)
	_choice_grid = GridContainer.new()
	_choice_grid.add_theme_constant_override("h_separation", 6)
	_choice_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(_choice_grid)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 36)
	close.pressed.connect(close_panel)
	v.add_child(close)


# ------------------------------------------------------------------ settings panel
var _panel: PanelContainer
var _preset_btns := {}
var _rows := {}
var _atmos_rows: Array = []     # G11: keys of the Atmosphere card


func toggle_settings() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh()


func _build_settings(root: Control) -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _box(Color(0.04, 0.07, 0.14, 0.94), 16))
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(430, 0)
	_panel.position = Vector2(-215, -300)
	_panel.visible = false
	root.add_child(_panel)
	var scroll := ScrollContainer.new()               # G6: the Sound card made it taller than a phone screen
	scroll.custom_minimum_size = Vector2(430, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	v.add_child(title)
	var q := HBoxContainer.new()
	q.add_theme_constant_override("separation", 6)
	v.add_child(_labeled("Quality", q))
	for name in ["low", "medium", "high"]:
		var b := Button.new()
		b.text = name.capitalize()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(84, 32)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): Settings.use(name); _refresh())
		q.add_child(b)
		_preset_btns[name] = b
	var who := OptionButton.new()
	who.custom_minimum_size = Vector2(240, 0)
	var ids: Array = ChilozCharacter.roster().keys()
	for i in ids.size():
		var r: Dictionary = ChilozCharacter.roster()[ids[i]]
		who.add_item(("%s (main)" % r.name) if r.get("main", false) else "%s · %s" % [r.name, String(r.species).capitalize()])
		who.set_item_metadata(i, ids[i])
	who.item_selected.connect(func(i):
		Settings.character = who.get_item_metadata(i)
		Settings.save()
		player.set_character(Settings.character)
		toast("You are now " + String(ChilozCharacter.roster()[Settings.character].name)))
	_rows["character"] = who
	v.add_child(_labeled("Character", who))
	_slider(v, "residents", "Residents", 0.0, 40.0, 2.0, func(x): return "%d" % int(x))
	_slider(v, "scale", "Resolution", 0.5, 1.0, 0.05, func(x): return "%d%%" % int(x * 100))
	_slider(v, "view", "View distance", 250.0, 1500.0, 50.0, func(x): return "%d m" % int(x))
	_slider(v, "props", "Small details", 60.0, 400.0, 10.0, func(x): return "%d m" % int(x))
	_slider(v, "trees", "Trees", 120.0, 600.0, 20.0, func(x): return "%d m" % int(x))
	var sh := OptionButton.new()
	for t in ["Off", "Soft (near)", "Sharp (far)"]:
		sh.add_item(t)
	sh.item_selected.connect(func(i): Settings.set_value("shadows", i); _refresh())
	_rows["shadows"] = sh
	v.add_child(_labeled("Shadows", sh))
	var fps := OptionButton.new()
	for t in ["30", "60", "Unlimited"]:
		fps.add_item(t)
	fps.item_selected.connect(func(i): Settings.set_value("max_fps", [30, 60, 0][i]); _refresh())
	_rows["max_fps"] = fps
	v.add_child(_labeled("Frame limit", fps))
	_build_atmos(v)
	var snd := Label.new()
	snd.text = "Sound"
	snd.add_theme_font_size_override("font_size", 17)
	snd.add_theme_color_override("font_color", GOLD)
	v.add_child(snd)
	var pct := func(x): return "%d%%" % int(x * 100)
	_slider(v, "vol_master", "Volume", 0.0, 1.0, 0.05, pct, true)
	_slider(v, "vol_ambience", "Nature & city", 0.0, 1.0, 0.05, pct, true)
	_slider(v, "vol_effects", "Steps & water", 0.0, 1.0, 0.05, pct, true)
	_slider(v, "vol_ui", "Buttons & coins", 0.0, 1.0, 0.05, pct, true)
	var mute := CheckBox.new()
	mute.text = "Mute all sound"
	mute.toggled.connect(func(on): Settings.set_sound("mute", on))
	_rows["mute"] = mute
	v.add_child(mute)
	var show := CheckBox.new()
	show.text = "Show FPS"
	show.toggled.connect(func(on): Settings.set_value("show_fps", on))
	_rows["show_fps"] = show
	v.add_child(show)
	# G7: version and updates
	var upd_h := Label.new()
	upd_h.text = "Updates"
	upd_h.add_theme_font_size_override("font_size", 17)
	upd_h.add_theme_color_override("font_color", GOLD)
	v.add_child(upd_h)
	_ver_l = Label.new()
	v.add_child(_ver_l)
	_upd_l = Label.new()
	_upd_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upd_l.custom_minimum_size = Vector2(400, 0)
	_upd_l.add_theme_color_override("font_color", Color(0.8, 0.88, 1.0))
	v.add_child(_upd_l)
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 8)
	var chk := Button.new()
	chk.text = "Check for updates"
	chk.pressed.connect(Updater.check)
	uh.add_child(chk)
	_upd_b = Button.new()
	_upd_b.visible = false
	_upd_b.pressed.connect(_update_action)
	uh.add_child(_upd_b)
	v.add_child(uh)
	Updater.changed.connect(_on_update)
	_on_update()
	var close := Button.new()
	close.text = "Done"
	close.custom_minimum_size = Vector2(0, 36)
	close.pressed.connect(toggle_settings)
	v.add_child(close)


## G11: Atmosphere card. Every sky / weather / water / lighting effect can be switched off for weaker machines.
func _build_atmos(v: Control) -> void:
	var h := Label.new()
	h.text = "Atmosphere"
	h.add_theme_font_size_override("font_size", 17)
	h.add_theme_color_override("font_color", GOLD)
	v.add_child(h)
	_opt(v, "clouds", "Clouds", ["Off", "Simple", "Detailed"])
	_opt(v, "water_q", "Water", ["Simple", "Good", "Best"])
	_opt(v, "rain_fx", "Rain drops", ["Off", "Light", "Full"])
	_check(v, "weather", "Weather changes (off = always clear)")
	_check(v, "lightning", "Lightning in storms")
	_check(v, "splashes", "Rain splashes and ripples")
	_check(v, "wet", "Wet, shiny ground in the rain")
	_check(v, "wind_fx", "Trees sway in the wind")
	_check(v, "stars", "Stars and the Milky Way")
	_check(v, "sky_reflect", "Sky reflections")
	_check(v, "glow", "Glow (sun, lamps, lightning)")
	_check(v, "fog_fx", "Dawn, dusk and storm haze")
	_check(v, "moon_shadows", "Moonlight shadows")
	_check(v, "under_fx", "Light rays and caustics under water")
	_check(v, "falls_fx", "Waterfall mist, spray and foam")
	_check(v, "swim_fx", "Swimming splashes, ripples and wake")
	_check(v, "beach_sand", "Wide sandy beach (Samfya)")
	_check(v, "footprints", "Footprints in the sand")
	_check(v, "sea_life", "Sea life (fish, dolphins, whale)")
	_check(v, "sea_decor", "Seabed details (seagrass, coral, arches)")
	var r := OptionButton.new()
	r.add_item("Compatibility (runs everywhere)")
	r.add_item("Forward+ (SSAO, volumetric fog, SSR)")
	r.item_selected.connect(func(i):
		Settings.set_renderer("forward_plus" if i == 1 else "gl_compatibility")
		toast("Renderer changes when you restart Chiloz World.", 4.0)
		_refresh())
	_rows["renderer"] = r
	v.add_child(_labeled("Renderer", r))
	_check(v, "ssao", "Ambient occlusion (Forward+)")
	_check(v, "volfog", "Volumetric fog (Forward+)")
	_check(v, "ssr", "Screen-space reflections (Forward+)")


func _opt(v: Control, key: String, label: String, items: Array) -> void:
	var o := OptionButton.new()
	for t in items:
		o.add_item(t)
	o.item_selected.connect(func(i): Settings.set_value(key, i); _refresh())
	_rows[key] = o
	_atmos_rows.append(key)
	v.add_child(_labeled(label, o))


func _check(v: Control, key: String, label: String) -> void:
	var c := CheckBox.new()
	c.text = label
	c.toggled.connect(func(on): Settings.set_value(key, on); _refresh())
	_rows[key] = c
	_atmos_rows.append(key)
	v.add_child(c)


func _slider(parent: Control, key: String, label: String, lo: float, hi: float, step: float, fmt: Callable, sound := false) -> void:
	var h := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(170, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val := Label.new()
	val.custom_minimum_size = Vector2(60, 0)
	s.value_changed.connect(func(x): val.text = fmt.call(x))
	_rows[key + "_fmt"] = func(x): val.text = fmt.call(x)
	if sound:
		s.value_changed.connect(func(x): Settings.set_sound(key, x))
	else:
		s.drag_ended.connect(func(_c): Settings.set_value(key, s.value); _refresh())
	h.add_child(s)
	h.add_child(val)
	_rows[key] = s
	parent.add_child(_labeled(label, h))


func _on_update() -> void:
	if _ver_l == null or _banner == null:
		return
	_ver_l.text = "Chiloz World %s%s · %s" % [Boot.version, " (update on %s)" % Boot.base_version if Boot.patch_mounted != "" else "", OS.get_name()]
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
	if main and main.sound:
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
			(_rows[k] as CheckBox).set_pressed_no_signal(bool(Settings.get(k)))
	var fplus := RenderingServer.get_current_rendering_method() == "forward_plus"
	(_rows.renderer as OptionButton).select(1 if Settings.renderer == "forward_plus" else 0)
	(_rows.ssao as CheckBox).disabled = not fplus
	(_rows.volfog as CheckBox).disabled = not fplus
	(_rows.ssr as CheckBox).disabled = not fplus
	# Forward+ chosen but Godot fell back to Compatibility (no Vulkan / D3D12 on this machine): say so
	(_rows.renderer as OptionButton).tooltip_text = "" if fplus or Settings.renderer != "forward_plus" \
			else "Forward+ is not supported here: Chiloz World is running on Compatibility."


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
