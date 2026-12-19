extends PanelContainer
## 2026-12-19 (night): TIME & WEATHER, the testing switcher (Josaphat: "bring back the time switcher, it's hard to wait
## for a certain colour"). The sun button in the top bar or F2 opens it.
##
## * Jump to any hour (slider or the quick buttons: Dawn, Morning, Noon, Golden hour, Sunset, Dusk, Night, Midnight),
##   pause the clock or run it 1x / 10x / 60x, hold one weather (Clear, Cloudy, Rain, Storm) or leave it on Auto.
## * Online the world clock is shared, so a change here is only on THIS screen ("local clock"). "Back to the world
##   clock" hands time and weather back to the server / the normal clock.
## * WHO MAY USE IT: while the game is in testing, everybody (OPEN_TO_ALL). When the game goes live, set OPEN_TO_ALL to
##   false and only the admins may change time and weather: the owner accounts (Net.user.owner = "penguin" or "bunny",
##   from the verified owner emails in net config). Everybody else never sees the button and F2 does nothing.

const OPEN_TO_ALL := true

const QUICK := [["Dawn", 5.8], ["Morning", 8.5], ["Noon", 12.0], ["Golden hour", 17.2], ["Sunset", 18.2],
		["Dusk", 18.9], ["Night", 22.0], ["Midnight", 0.0]]
const SPEEDS := [["Pause", 0.0], ["1x", 1.0], ["10x", 10.0], ["60x", 60.0]]
const WEATHER := [["Auto", ""], ["Clear", "clear"], ["Cloudy", "cloudy"], ["Rain", "rain"], ["Storm", "storm"]]

var main: Node
var hud: Node
var _slider: HSlider
var _time_l: Label
var _state_l: Label
var _speed_bs: Array = []
var _weather_bs: Array = []
var _busy := false


## may this player change time and weather?
static func allowed() -> bool:
	if OPEN_TO_ALL:
		return true
	return String(Net.user.get("owner", "")) != ""


func setup(m: Node, h: Node) -> void:
	main = m
	hud = h
	name = "TimePanel"
	visible = false
	z_index = 10
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -330
	offset_right = 330
	offset_top = -230
	offset_bottom = 230
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	hud._header(v, "TIME & WEATHER", "For testing: pick any hour and any sky. F2 any time.", toggle)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_time_l = UIKit.title("10:00", 30, Color.WHITE)
	_time_l.custom_minimum_size = Vector2(110, 0)
	row.add_child(_time_l)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 24.0
	_slider.step = 0.05
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.custom_minimum_size = Vector2(0, 30)
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(_on_slide)
	row.add_child(_slider)

	v.add_child(UIKit.small("Jump to"))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	for q in QUICK:
		var b := _btn(q[0])
		b.pressed.connect(set_hour.bind(float(q[1])))
		g.add_child(b)

	v.add_child(UIKit.small("Clock speed"))
	var sp := HBoxContainer.new()
	sp.add_theme_constant_override("separation", 8)
	v.add_child(sp)
	for s in SPEEDS:
		var b := _btn(s[0])
		b.toggle_mode = true
		b.pressed.connect(set_speed.bind(float(s[1])))
		sp.add_child(b)
		_speed_bs.append([b, float(s[1])])

	v.add_child(UIKit.small("Weather"))
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 8)
	v.add_child(wr)
	for w in WEATHER:
		var b := _btn(w[0])
		b.toggle_mode = true
		b.pressed.connect(set_weather.bind(String(w[1])))
		wr.add_child(b)
		_weather_bs.append([b, String(w[1])])

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	v.add_child(bottom)
	_state_l = UIKit.small("", UIKit.MUTED, 12)
	_state_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(_state_l)
	var back := UIKit.icon_button("ic_back", "Back to the world clock", "Button")
	back.pressed.connect(reset)
	bottom.add_child(back)


func _btn(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func toggle() -> void:
	if visible:
		visible = false
		return
	if not allowed():
		return
	hud._panel.visible = false
	hud._travel.visible = false
	hud.close_panel()
	visible = true
	_refresh()
	hud._pop(self)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ------------------------------------------------------------------ the actions (tests call these too)
func _take_clock() -> void:
	if not main.clock_local and Net.online and not Net.profile.is_empty():
		main.day = int(Net.world_game_hours() / 24.0)       # keep today's moon and weather spell
	main.clock_local = true


func set_hour(h: float) -> void:
	_take_clock()
	main.hour = fposmod(h, 24.0)
	main._update_sky(0.0)
	_refresh()


func set_speed(s: float) -> void:
	_take_clock()
	main.clock_speed = s
	_refresh()


func set_weather(s: String) -> void:
	if main.weather:
		main.weather.force(s)
	_refresh()


func reset() -> void:
	main.clock_local = false
	main.clock_speed = 1.0
	if main.weather:
		main.weather.force("")
	hud.toast("Back to the world clock and its weather.", 2.5)
	_refresh()


func _on_slide(v: float) -> void:
	if _busy:
		return
	set_hour(v)


func _refresh() -> void:
	_busy = true
	_slider.value = main.hour
	_busy = false
	var hh := int(main.hour)
	_time_l.text = "%02d:%02d" % [hh, int((main.hour - hh) * 60.0)]
	var spd: float = main.clock_speed if main.clock_local else 1.0
	for e in _speed_bs:
		(e[0] as Button).set_pressed_no_signal(is_equal_approx(e[1], spd))
	var forced: String = String(main.weather.forced) if main.weather else ""
	for e in _weather_bs:
		(e[0] as Button).set_pressed_no_signal(e[1] == forced)
	var bits: Array = []
	bits.append("Local clock (only on this screen)" if main.clock_local and Net.online else ("Your clock" if main.clock_local else "World clock"))
	bits.append("weather held: " + forced if forced != "" else "weather: " + (String(main.weather.state) if main.weather else "?"))
	if not OPEN_TO_ALL:
		bits.append("admins only")
	_state_l.text = " · ".join(bits)


func _process(_d: float) -> void:
	if visible and Engine.get_process_frames() % 10 == 0:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if main and main.has_method("typing") and main.typing():
		return
	if event.is_action_pressed("time_panel"):
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		visible = false
		get_viewport().set_input_as_handled()
