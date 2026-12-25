extends Node3D
## THE CINEMA on level 2 (2026-12-26). Ticket at the box office, popcorn next door, sit down in Screen 1 or 2 and the film starts.
## The films are drawn live (class Film below) into one SubViewport, 12 pictures a second, only while somebody is in a hall.

const PRICE := 25

var M: Node3D
var ticket := false
var film: Film
var watched := 0                       # tests
var _vp: SubViewport
var _t := 0.0
var _next := 0


func setup(m: Node3D) -> void:
	M = m
	name = "Cinema"
	_vp = SubViewport.new()
	_vp.size = Vector2i(768, 322)
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	film = Film.new()
	film.size = Vector2(768, 322)
	_vp.add_child(film)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _vp.get_texture()
	for hall in 2:
		var q := QuadMesh.new()
		q.size = Vector2(11.2, 4.7)
		var mi := MeshInstance3D.new()
		mi.name = "Screen%d" % (hall + 1)
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 60.0
		add_child(mi)
		var s := -1.0 if hall == 0 else 1.0
		var d := 18.9 if hall == 0 else 35.6
		mi.position = M.W(s * (14.0 + d - 0.27), -28.0, 2, 2.9)
		mi.rotation.y = 0.0 if hall == 0 else PI              # the quad looks along +Z: Screen 1 hangs at the low-z end


func in_hall() -> bool:
	if M.lv_now != 2:
		return false
	var q: Vector2 = M.L(M.player.global_position)
	return q.y < -21.1 and absf(q.x) > 14.0


func buy(w: Dictionary) -> void:
	w.talk = 5.0
	if ticket:
		M.people._say(w, "You have a ticket already. Screen 1 left, Screen 2 right. Go, go, the trailers!", 5.0)
	elif M.main.game.inv.spend(PRICE, "Cinema ticket"):
		ticket = true
		if M.main.sound:
			M.main.sound.ui("coin")
		M.people._say(w, "One ticket. Tonight: \"%s\". Phones off, my friend." % Film.TITLES[_next % Film.TITLES.size()], 6.0, "happy")
		M.main.hud.toast("🎟️ Cinema ticket · K%d. Sit down in Screen 1 or Screen 2." % PRICE, 5.0)
	else:
		M.people._say(w, "K%d for a ticket. The poster outside is free." % PRICE, 5.0, "sad")


func best(p: Vector3, _q: Vector2) -> Dictionary:
	if not in_hall():
		return {}
	var s: Dictionary = M._free_seat(p, ["film"], 1.5)
	if s.is_empty():
		return {}
	if not ticket:
		return {"d": 1.0, "name": "Cinema seat", "actions": [{"label": "You need a ticket (K%d, in the lobby)" % PRICE, "run": func(): M.main.hud.toast("The usher sells tickets at the purple desk in the lobby.", 3.0)}]}
	return {"d": 1.0, "name": "Cinema seat", "actions": [{"label": "Sit down and watch", "run": M.sit.bind(s)}]}


func sat(_s: Dictionary) -> void:
	film.start(_next % Film.TITLES.size())
	_next += 1


func _process(dt: float) -> void:
	var on := in_hall()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not on:
		return
	_t -= dt
	film.t += dt
	if _t <= 0.0:
		_t = 1.0 / 12.0
		film.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if film.t > film.length() and not film.done:
		film.done = true
		if not M.sitting.is_empty() and M.sitting.seat.kind == "film":
			watched += 1
			if M.main.get("vitals") and M.main.vitals:
				M.main.vitals.eat(0.0, 12.0)
			M.main.hud.toast("🎬 The end! You feel better. +12 health", 5.0)
		get_tree().create_timer(6.0).timeout.connect(func():
			film.start(_next % Film.TITLES.size())
			_next += 1)


## three short films, drawn with circles and a lot of heart
class Film extends Control:
	const TITLES := ["The Penguin Who Wanted to Fly", "Lost at Samfya", "The Last Vitumbuwa"]
	const TEXT := [
		["Every morning he looked up.", "He tried feathers.", "He tried a hill.", "He tried a VERY big hill.", "The ground had opinions.", "Then a bunny said: come, sit here.", "She had an airship.", "Some of us fly together."],
		["They only went out for five minutes.", "The lake had other plans.", "\"Do you know the way?\" \"Of course.\"", "He did not know the way.", "It got dark. The stars came to help.", "She counted them. He counted her.", "Morning. The beach was right behind them.", "\"Same time tomorrow?\""],
		["One plate. Two friends.", "One vitumbuwa left.", "Nobody spoke.", "Nobody blinked.", "A thousand years of friendship...", "...against one ball of dough.", "He broke it in half.", "The bigger half was hers. That is love."]]
	const NIGHT := Color("0b1640")
	var which := 0
	var t := 0.0
	var done := false
	var f: Font = ThemeDB.fallback_font

	func start(i: int) -> void:
		which = i
		t = 0.0
		done = false
		queue_redraw()

	func length() -> float:
		return 5.0 + TEXT[which].size() * 6.0 + 4.0

	func _ball(p: Vector2, r: float, c: Color, sx := 1.0) -> void:
		draw_set_transform(p, 0.0, Vector2(sx, 1.0))
		draw_circle(Vector2.ZERO, r, c)
		draw_set_transform(Vector2.ZERO)

	func _penguin(p: Vector2, s: float, tilt := 0.0, wing := 0.0) -> void:
		var ink := Color("161a24")
		draw_set_transform(p, tilt, Vector2(s, s))
		draw_circle(Vector2(0, -26), 22, ink)
		draw_circle(Vector2(0, -8), 21, ink)
		draw_circle(Vector2(0, -12), 15, Color("f4f1ea"))
		draw_circle(Vector2(0, -52), 16, ink)
		draw_circle(Vector2(6, -55), 4, Color.WHITE)
		draw_circle(Vector2(7, -55), 2, Color.BLACK)
		draw_colored_polygon(PackedVector2Array([Vector2(12, -52), Vector2(25, -48), Vector2(12, -45)]), Color("ff9f1c"))
		draw_line(Vector2(-18, -32), Vector2(-34, -20 - wing * 26), ink, 8)
		draw_line(Vector2(18, -32), Vector2(34, -20 - wing * 26), ink, 8)
		draw_circle(Vector2(-9, 13), 6, Color("ff9f1c"))
		draw_circle(Vector2(9, 13), 6, Color("ff9f1c"))
		draw_set_transform(Vector2.ZERO)

	func _bunny(p: Vector2, s: float, look := -1.0) -> void:
		var w := Color("fbf3f6")
		draw_set_transform(p, 0.0, Vector2(s * -look, s))
		for x in [-8, 8]:
			draw_line(Vector2(x, -66), Vector2(x * 1.6, -104), w, 13)
			draw_line(Vector2(x, -68), Vector2(x * 1.5, -98), Color("f6a5c0"), 5)
		draw_circle(Vector2(0, -12), 25, Color("e83e8c"))
		draw_circle(Vector2(0, -52), 20, w)
		draw_circle(Vector2(7, -55), 3, Color.BLACK)
		draw_circle(Vector2(18, -49), 3, Color("f6a5c0"))
		draw_circle(Vector2(-24, 2), 8, w)
		draw_circle(Vector2(-9, 13), 8, w)
		draw_circle(Vector2(10, 13), 8, w)
		draw_set_transform(Vector2.ZERO)

	func _heart(p: Vector2, s: float) -> void:
		var c := Color("ff4d6d")
		draw_circle(p + Vector2(-s * 0.5, 0), s * 0.58, c)
		draw_circle(p + Vector2(s * 0.5, 0), s * 0.58, c)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 1.0, s * 0.25), p + Vector2(s * 1.0, s * 0.25), p + Vector2(0, s * 1.5)]), c)

	func _sky(a: Color, b: Color) -> void:
		for i in 23:
			draw_rect(Rect2(0, i * 14, 768, 15), a.lerp(b, i / 22.0))

	func _hill(x: float, h: float, w: float, c: Color) -> void:
		var pts := PackedVector2Array()
		for i in 25:
			var k := i / 24.0
			pts.append(Vector2(x + (k - 0.5) * w, 322 - sin(k * PI) * h))
		draw_colored_polygon(pts, c)

	func _mid(text: String, y: float, size: int, c: Color) -> void:
		draw_string_outline(f, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, 768, size, 7, Color(0, 0, 0, 0.75))
		draw_string(f, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, 768, size, c)

	func _draw() -> void:
		var L: Array = TEXT[which]
		if t < 5.0:
			draw_rect(Rect2(0, 0, 768, 322), Color("09070f"))
			var k := smoothstep(0.3, 1.6, t)
			_mid("JOKACHI PICTURES PRESENTS", 96, 17, Color(0.9, 0.75, 0.35, k))
			_mid(TITLES[which], 172, 40, Color(1, 1, 1, smoothstep(1.4, 2.6, t)))
			return
		var i := int((t - 5.0) / 6.0)
		var u := fmod(t - 5.0, 6.0) / 6.0
		if i >= L.size():
			draw_rect(Rect2(0, 0, 768, 322), Color("09070f"))
			_mid("THE END", 150, 46, Color("ffd166"))
			_mid("No penguins were harmed. One vitumbuwa was.", 206, 17, Color.WHITE)
			return
		call(["_fly", "_lost", "_dough"][which], i, u)
		draw_rect(Rect2(0, 276, 768, 46), Color(0, 0, 0, 0.55))
		_mid(L[i], 307, 22, Color("fff4d6"))
		var fade := maxf(1.0 - u * 9.0, (u - 0.93) * 14.0)
		if fade > 0.0:
			draw_rect(Rect2(0, 0, 768, 322), Color(0, 0, 0, clampf(fade, 0, 1)))

	func _fly(i: int, u: float) -> void:
		_sky(Color("3a86d8"), Color("fbd9a0"))
		_ball(Vector2(640, 70), 30, Color("fff3b0"))
		for k in 4:
			_ball(Vector2(fmod(k * 210.0 + t * 9.0, 900.0) - 60, 60 + k % 2 * 34), 20, Color(1, 1, 1, 0.85), 2.2)
		_hill(180, 90, 700, Color("2d7a4a"))
		_hill(600, 60, 700, Color("3f9a55"))
		match i:
			0: _penguin(Vector2(330, 250), 1.5, -0.12)
			1:
				_penguin(Vector2(380, 250 - absf(sin(u * 20)) * 14), 1.5, 0.0, sin(t * 16))
				for k in 7:
					_ball(Vector2(280 + k * 33, 120 + fmod(t * 40 + k * 37, 130)), 4, Color.WHITE, 2.4)
			2, 3:
				var h := 70.0 if i == 2 else 215.0
				_hill(120, h, 320, Color("7a5c3e"))
				var p := Vector2(120, 322 - h - 10).lerp(Vector2(610, 262), clampf((u - 0.35) / 0.55, 0, 1))
				_penguin(p - Vector2(0, sin(clampf((u - 0.35) / 0.55, 0, 1) * PI) * 70), 0.9, clampf(u - 0.35, 0, 1) * (3.0 if i == 2 else 9.0), sin(t * 30))
			4:
				_penguin(Vector2(400, 262), 1.5, PI * 0.5)
				for k in 5:
					var a := t * 3 + k * TAU / 5
					_ball(Vector2(480 + cos(a) * 42, 190 + sin(a) * 13), 5, Color("ffd166"))
			5:
				_bunny(Vector2(480, 252), 1.4)
				_penguin(Vector2(lerpf(150, 370, minf(1, u * 2)), 252), 1.4)
			_:
				var p := Vector2(lerpf(140, 560, u), 150 + sin(t * 1.4) * 9)
				_ball(p, 46, Color("20356e"), 2.5)
				_ball(p + Vector2(0, -6), 34, Color("3459b8"), 2.9)
				draw_rect(Rect2(p + Vector2(-46, 40), Vector2(92, 30)), Color("8a5a36"))
				_penguin(p + Vector2(20, 60), 0.62)
				_bunny(p + Vector2(-20, 60), 0.55)
				if i == 7:
					_heart(p + Vector2(0, -76 - sin(t * 3) * 5), 16)

	func _lost(i: int, u: float) -> void:
		var night := i in [4, 5]
		_sky(NIGHT if night else Color("58b4e8"), Color("233a80") if night else (Color("ffd9a8") if i >= 6 else Color("cfeefb")))
		if night:
			for k in 60:
				var tw := 0.5 + 0.5 * sin(t * 2.0 + k)
				_ball(Vector2(fmod(k * 137.5, 768), fmod(k * 61.3, 170)), 1.2 + tw * 1.4, Color(1, 1, 0.85, 0.5 + tw * 0.5))
			_ball(Vector2(620, 62), 26, Color("fdf6d8"))
		var sea := Color("10275c") if night else Color("1f86b8")
		draw_rect(Rect2(0, 200, 768, 122), sea)
		if i == 0 or i >= 6:
			_hill(650, 130, 460, Color("f0d79a"))
			draw_line(Vector2(690, 205), Vector2(706, 110), Color("7a5c3e"), 9)
			for k in 6:
				draw_line(Vector2(706, 110), Vector2(706, 110) + Vector2.from_angle(k * PI / 5 - PI) * 46 + Vector2(0, 12), Color("2d7a4a"), 7)
		var x := lerpf(560, 300, u) if i == 0 else (384.0 + sin(t * 0.6) * 22.0 if i < 6 else lerpf(250, 450, minf(1, u * 1.4)))
		var y := 232.0 + sin(t * 1.7) * 5
		_bunny(Vector2(x - 40, y), 0.95)
		_penguin(Vector2(x + 40, y), 0.95, 0.0, 0.8 if i == 2 else 0.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 100, y - 4), Vector2(x + 100, y - 4), Vector2(x + 72, y + 34), Vector2(x - 72, y + 34)]), Color("a4562a"))
		for k in 9:
			draw_arc(Vector2(k * 96 - fmod(t * 22, 96), 262), 34, PI * 1.15, PI * 1.85, 10, Color(1, 1, 1, 0.35), 3)
		if i in [3]:
			_mid("?", 120, 60, Color("ffd166"))
		if i in [5, 7]:
			_heart(Vector2(x, y - 130 - sin(t * 3) * 5), 15)

	func _dough(i: int, u: float) -> void:
		_sky(Color("6b2d1a"), Color("e08a3c"))
		draw_rect(Rect2(0, 236, 768, 86), Color("4d2a18"))
		_ball(Vector2(384, 240), 78, Color("f1efe9"), 1.5)
		_ball(Vector2(384, 236), 60, Color("d9d4c8"), 1.5)
		var zoom := 1.5 + (0.5 * u if i in [2, 3, 4] else 0.0)
		_penguin(Vector2(150, 262), zoom, 0.04 * sin(t * 2))
		_bunny(Vector2(618, 262), zoom)
		if i == 0:
			for k in 5:
				_ball(Vector2(320 + k * 32, 214 - (k % 2) * 18), 17, Color("b8722c"))
		elif i < 6:
			_ball(Vector2(384, 212 + sin(t * 2) * 2), 19 + u * 3, Color("b8722c"))
			draw_arc(Vector2(384, 212), 32 + sin(t * 4) * 4, 0, TAU, 28, Color(1, 0.85, 0.4, 0.6), 3)
		else:
			_ball(Vector2(lerpf(376, 250, u), 208), 14, Color("b8722c"))
			_ball(Vector2(lerpf(392, 524, u), 208), 18, Color("b8722c"))
			if i == 7:
				_heart(Vector2(384, 110 - sin(t * 3) * 6), 24)
		if i in [3, 4]:
			draw_rect(Rect2(0, 0, 768, 74 * minf(1, u * 3)), Color.BLACK)
