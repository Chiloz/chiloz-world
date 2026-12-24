extends Node3D
## N7 CHALLENGES (2026-12-20, Josaphat: "we need actual challenges in the game now").
##
## Every day the board (top bar: CHALLENGES, or H) offers three challenges, picked from the pool by the date so
## everybody gets the same three (good for racing your friend). Two kinds:
##   RACES  walk into the gold START ring, 3-2-1-GO, reach the FINISH ring before the par time. A clock shows on screen.
##          Your best time is kept; beating the par pays. Sharks and cars do not wait for you.
##   TASKS  do something N times today: catch fish, grab coins, buy things, eat, swim far.
## Rewards in kwacha, once per challenge per day. Saved per player slot (GameData "challenges").

const POOL := [
	{"id": "sprint", "kind": "race", "title": "Kopala Sprint", "text": "From the KOPALA CITY sign to The Daily Cup", "from": Vector3(60.0, 0, -62.0), "to": Vector3(191.5, 0, 1.5), "par": 45.0, "k": 40},
	{"id": "swim", "kind": "race", "title": "Samfya Swim", "text": "Swim to the BLUE light at the pier head, then back to the GREEN light on the sand", "from": Vector3(242.5, 0, -74.0), "to": Vector3(244.0, 0, -20.0), "via": Vector3(266.0, 0, -31.5), "par": 75.0, "k": 60},
	{"id": "climb", "kind": "race", "title": "Summit Dash", "text": "From the foot of the trail to the summit", "from": Vector3(-43.96, 0, -279.3), "to": Vector3(-11.99, 0, -390.8), "par": 150.0, "k": 80},
	{"id": "town", "kind": "race", "title": "Mini Town Loop", "text": "From the clinic to Kopala Stadium", "from": Vector3(-145.0, 0, 97.5), "to": Vector3(-200.0, 0, -110.0), "par": 60.0, "k": 40},
	{"id": "fish3", "kind": "task", "title": "Fisher's Morning", "text": "Catch 3 fish", "ev": "fish", "n": 3, "k": 35},
	{"id": "coins8", "kind": "task", "title": "Coin Rush", "text": "Pick up 8 gold coins", "ev": "coin", "n": 8, "k": 30},
	{"id": "buy3", "kind": "task", "title": "Shop Local", "text": "Buy 3 things from shops or residents", "ev": "buy", "n": 3, "k": 25},
	{"id": "eat2", "kind": "task", "title": "Hungry Hippo", "text": "Eat or drink 2 times", "ev": "use", "n": 2, "k": 20},
	{"id": "penalty3", "kind": "task", "title": "Penalty King", "text": "Score 3 penalties at Kopala Stadium", "ev": "penalty", "n": 3, "k": 45},
]

var main: Node
var player: Node3D
var today: Array = []                 # the three of today
var day := ""
var prog := {}                        # id -> count today
var paid := {}                        # id -> day it paid
var tried := {}                       # race id -> day you finished it over par (a small prize)
var best := {}                        # race id -> best seconds
var race = null                       # {def, t, stage: "ready"|"count"|"run", via_done}
var _rings := {}
var _clock: Label
var _board: PanelContainer
var _list: VBoxContainer
var completed := 0                    # tests
var allow_jumps := false              # tests: teleporting through a race
var _last := Vector3.ZERO


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Challenges"
	var s = GameData.load_save("challenges")
	if s is Dictionary:
		prog = s.get("prog", {})
		paid = s.get("paid", {})
		best = s.get("best", {})
		tried = s.get("tried", {})
		day = String(s.get("day", ""))
	_roll()
	if main.game and main.game.inv:
		main.game.inv.changed.connect(_on_inv)
	_build_ui()
	_build_rings()


func _today_key() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


func _roll() -> void:
	var k := _today_key()
	if k != day:
		day = k
		prog = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var races: Array = POOL.filter(func(c): return c.kind == "race")
	var tasks: Array = POOL.filter(func(c): return c.kind == "task")
	today = [races[rng.randi() % races.size()], tasks[rng.randi() % tasks.size()]]
	var third: Array = POOL.filter(func(c): return not today.has(c))
	today.append(third[rng.randi() % third.size()])


func _save() -> void:
	GameData.write_save("challenges", {"day": day, "prog": prog, "paid": paid, "best": best, "tried": tried})


func _on_inv(ev: String, data: Dictionary) -> void:
	var e := ""
	if ev == "money" and String(data.get("why", "")) == "coin":
		e = "coin"
	elif ev == "buy":
		e = "buy"
	elif ev == "use":
		e = "use"
	elif ev == "add" and String(GameData.item(String(data.get("id", ""))).get("kind", "")) == "fish":
		e = "fish"
	if e != "":
		count(e, int(data.get("n", 1)) if e != "coin" else 1)


func count(ev: String, n := 1) -> void:
	for c in today:
		if c.kind == "task" and c.ev == ev and not is_paid(c):
			prog[c.id] = int(prog.get(c.id, 0)) + n
			if int(prog[c.id]) >= int(c.n):
				_pay(c, "Challenge done: %s! +K%d" % [c.title, c.k])
	_save()
	_fill()


func is_paid(c: Dictionary) -> bool:
	return String(paid.get(c.id, "")) == day


func _pay(c: Dictionary, msg: String) -> void:
	if is_paid(c):
		return
	paid[c.id] = day
	completed += 1
	if main.game and main.game.inv:
		main.game.inv.add_money(int(c.k), "challenge")
	if main.hud:
		main.hud.toast(msg, 4.0)
	if main.sound and main.sound.has_method("ui"):
		main.sound.ui("coin")


# ------------------------------------------------------------------ races
func _ground(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 200.0, at + Vector3.DOWN * 60.0, 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(at.x, maxf(float(h.position.y), -0.3) if not h.is_empty() else 0.0, at.z)


func _ring(at: Vector3, col: Color, label: String) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = _ground(at)
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.3
	tm.outer_radius = 2.6
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.5
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position.y = 0.15
	n.add_child(mi)
	var beam := MeshInstance3D.new()                               # a column of light: you can see where to go from far away
	var cy := CylinderMesh.new()
	cy.top_radius = 0.9
	cy.bottom_radius = 0.9
	cy.height = 40.0
	cy.radial_segments = 12
	cy.cap_top = false
	cy.cap_bottom = false
	beam.mesh = cy
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(col, 0.28)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bm
	beam.position.y = 20.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(beam)
	var l := Label3D.new()
	l.text = label
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 64
	l.pixel_size = 0.01
	l.outline_size = 14
	l.modulate = col
	l.position.y = 3.2
	n.add_child(l)
	return n


func _build_rings() -> void:
	for c in _rings.values():
		(c as Node).queue_free()
	_rings.clear()
	for c in today:
		if c.kind == "race":
			_rings[c.id + ":start"] = _ring(c.from, Color(1.0, 0.8, 0.2), "START\n" + String(c.title))
			var fin := _ring(c.to, Color(0.3, 1.0, 0.5), "FINISH")
			fin.visible = false
			_rings[c.id + ":finish"] = fin
			if c.has("via"):
				var via := _ring(c.via, Color(0.4, 0.8, 1.0), "ROUND HERE")
				via.visible = false
				_rings[c.id + ":via"] = via


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var p := player.global_position
	if race == null:
		for c in today:
			if c.kind == "race" and _rings.has(c.id + ":start"):
				var r: Node3D = _rings[c.id + ":start"]
				if Vector2(p.x - r.global_position.x, p.z - r.global_position.z).length() < 2.6 and absf(p.y - r.global_position.y) < 3.0:
					start_race(c)
		return
	race.t = float(race.t) + delta
	var def: Dictionary = race.def
	if race.stage == "run" and not allow_jumps and _last.distance_to(p) > 15.0:
		_last = p
		_end_race("No shortcuts! Travelling cancels the race.")
		return
	_last = p
	if race.stage == "count":
		var left := 3.0 - float(race.t)
		_clock.text = "  %s   %d...  " % [def.title, int(ceil(left))] if left > 0.0 else "  GO!  "
		if left <= 0.0:
			race.stage = "run"
			race.t = 0.0
		return
	var goal: Node3D = _rings[def.id + (":via" if def.has("via") and not race.via_done else ":finish")]
	_clock.text = "  %s   %.1f / %d s   %s %s light: %d m  " % [def.title, race.t, int(def.par), _arrow(goal.global_position),
		"BLUE" if def.has("via") and not race.via_done else "GREEN", int(Vector2(p.x - goal.global_position.x, p.z - goal.global_position.z).length())]
	if def.has("via") and not race.via_done:
		var v: Node3D = _rings[def.id + ":via"]
		if Vector2(p.x - v.global_position.x, p.z - v.global_position.z).length() < 4.0:
			race.via_done = true
			v.visible = false
			main.hud.toast("Got it! Now back to the GREEN light!", 2.0)
		return
	var f: Node3D = _rings[def.id + ":finish"]
	if Vector2(p.x - f.global_position.x, p.z - f.global_position.z).length() < 3.0:
		finish_race()
	elif float(race.t) > float(def.par) * 3.0:
		_end_race("Too slow this time. Try again!")


## which way the next light is, seen from where you look
func _arrow(to: Vector3) -> String:
	var d := to - player.global_position
	var a := wrapf(atan2(-d.x, -d.z) - float(player.yaw), -PI, PI)      # 0 = straight ahead, + = left
	return ["↑", "↖", "←", "↙", "↓", "↘", "→", "↗"][posmod(int(round(a / (PI / 4))), 8)]


func start_race(c: Dictionary) -> void:
	_last = player.global_position
	race = {"def": c, "t": 0.0, "stage": "count", "via_done": false}
	(_rings[c.id + ":finish"] as Node3D).visible = true
	if c.has("via"):
		(_rings[c.id + ":via"] as Node3D).visible = true
	_clock.visible = true
	if main.hud:
		main.hud.toast("%s: %s. Par %d s!" % [c.title, c.text, int(c.par)], 3.0)


func finish_race() -> void:
	var def: Dictionary = race.def
	var t: float = race.t
	var rec := not best.has(def.id) or t < float(best[def.id])
	if rec:
		best[def.id] = snappedf(t, 0.1)
	var msg := "%s: %.1f s%s" % [def.title, t, " NEW BEST!" if rec else ""]
	if t <= float(def.par):
		_pay(def, msg + " Under par! +K%d" % int(def.k))
	else:
		var k := int(float(def.k) * 0.25)
		if String(tried.get(def.id, "")) != day and not is_paid(def):       # you made it: a little something, once a day
			tried[def.id] = day
			if main.game and main.game.inv:
				main.game.inv.add_money(k, "challenge")
			msg += " +K%d for finishing." % k
		main.hud.toast(msg + " Under %d s wins K%d!" % [int(def.par), int(def.k)], 5.0)
	_end_race("")
	_save()
	_fill()


func _end_race(msg: String) -> void:
	if race:
		var def: Dictionary = race.def
		(_rings[def.id + ":finish"] as Node3D).visible = false
		if def.has("via"):
			(_rings[def.id + ":via"] as Node3D).visible = false
	race = null
	_clock.visible = false
	if msg != "" and main.hud:
		main.hud.toast(msg, 3.0)


# ------------------------------------------------------------------ the board
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_H and not (get_viewport().gui_get_focus_owner() is LineEdit):
		toggle()


func toggle() -> void:
	_board.visible = not _board.visible
	if _board.visible:
		main.hud._travel.visible = false                       # one window at a time
		main.hud._panel.visible = false
		_fill()


func _build_ui() -> void:
	_clock = Label.new()
	_clock.add_theme_font_size_override("font_size", 22)
	_clock.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
	var bx := StyleBoxFlat.new()
	bx.bg_color = Color(0.04, 0.06, 0.1, 0.8)
	bx.set_corner_radius_all(10)
	bx.content_margin_left = 10
	bx.content_margin_right = 10
	_clock.add_theme_stylebox_override("normal", bx)
	_clock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_clock.offset_top = 96
	_clock.offset_left = -220
	_clock.offset_right = 220
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.visible = false
	main.hud.add_child(_clock)
	_board = PanelContainer.new()
	_board.theme = UIKit.theme()
	_board.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_board.offset_left = -260
	_board.offset_right = 260
	_board.offset_top = -190
	_board.offset_bottom = 190
	_board.visible = false
	_board.z_index = 10
	main.hud.add_child(_board)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_board.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var t := Label.new()
	t.text = "TODAY'S CHALLENGES"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var x := Button.new()
	x.text = "Close"
	x.pressed.connect(toggle)
	h.add_child(x)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	v.add_child(_list)
	var foot := Label.new()
	foot.text = "New challenges every day. Races: walk into the gold START ring."
	foot.add_theme_font_size_override("font_size", 12)
	foot.modulate.a = 0.7
	v.add_child(foot)
	var b := Button.new()
	b.text = "CHALLENGES"
	b.tooltip_text = "Today's challenges (H)"
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(toggle)
	if main.hud.top:
		main.hud.top.add_child(b)


func _fill() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		c.queue_free()
	for c in today:
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(480, 0)
		var status := ""
		if is_paid(c):
			status = "DONE ✓"
		elif c.kind == "task":
			status = "%d / %d" % [int(prog.get(c.id, 0)), int(c.n)]
		else:
			status = ("best %.1f s" % best[c.id]) if best.has(c.id) else "par %d s" % int(c.par)
		l.text = "%s  ·  K%d  ·  %s\n%s" % [c.title, int(c.k), status, c.text]
		l.add_theme_font_size_override("font_size", 15)
		_list.add_child(l)
		if c.kind == "race" and not is_paid(c):
			var go := Button.new()
			go.text = "Take me to the start"
			go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			var cc: Dictionary = c
			go.pressed.connect(func():
				toggle()
				player.teleport(_ground(cc.from) + Vector3(4.0, 0.5, 0.0), 0.0))
			_list.add_child(go)
