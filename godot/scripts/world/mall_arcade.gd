extends Node
## THE FUN ZONE on level 2 (2026-12-26): "Kapenta Catch" (K5, a real little game: 30 seconds, move with A/D, the arrows, the mouse or a
## finger) and the claw machine (K10). Prizes: at 15 fish chips, at 28 a plush toy, one of each a day, so nobody gets rich here.

const COST := 5
const CLAW := 10
const TIME := 30.0

var M: Node3D
var playing := false
var score := 0
var plays := 0                         # tests
var left := 0.0
var _layer: CanvasLayer
var _pic: Board
var _x := 0.5
var _things: Array = []                # {x, y, v, kind}
var _next := 0.0


func setup(m: Node3D) -> void:
	M = m
	name = "Arcade"


## the cabinets: three rows of six (mallstores.js G.arcade); you play from the shop-door side
func cabinets() -> Array:
	var out := []
	for r in 3:
		for i in 6:
			out.append(Vector2(29.0 + (-42.0 * 0.38 + i * 42.0 * 0.15), 21.0 + 4.0 + r * 2.8 - 0.95))
	return out


func best(_p: Vector3, q: Vector2) -> Dictionary:
	if M.lv_now != 2 or q.x < 8.0 or q.y < 21.0:
		return {}
	var L := cabinets()
	for i in L.size():
		if q.distance_to(L[i]) < 0.95:
			if i % 5 == 4:
				return {"d": 0.8, "name": "Claw machine", "actions": [{"label": "Try your luck · K%d" % CLAW, "run": claw}]}
			return {"d": 0.8, "name": "Kapenta Catch  ·  best %d" % int(M._saved("best", 0)), "actions": [{"label": "Play · K%d" % COST, "run": play}]}
	return {}


func claw() -> void:
	if not M.main.game.inv.spend(CLAW, "Claw machine"):
		M.main.hud.toast("The claw machine wants K%d. It has no feelings." % CLAW, 3.0)
		return
	if M.main.sound:
		M.main.sound.ui("coin")
	M.main.hud.toast("The claw goes down… it touches the teddy… it lifts…", 2.4)
	await get_tree().create_timer(2.4).timeout
	if randf() < 0.22 and _prize("claw", ["doll", "teddy", "toy_car"]):
		return
	M.main.hud.toast(["…and drops it. The claw is laughing.", "…and lets go. It was YOUR teddy. It looked at you.", "…air. You won air. Congratulations."][randi() % 3], 3.5)


func _prize(day_key: String, ids: Array) -> bool:
	var id: String = ids[randi() % ids.size()]
	if int(M._saved(day_key, 0)) == GameData.today() or M.main.game.inv.add(id, 1) < 1:
		return false
	M._save_day(day_key, GameData.today())
	if M.main.sound:
		M.main.sound.ui("coin")
	M.main.hud.toast("🎉 You won: %s %s!" % [GameData.icon(id), GameData.item(id).name], 4.5)
	return true


func play() -> void:
	if playing:
		return
	if not M.main.game.inv.spend(COST, "Kapenta Catch"):
		M.main.hud.toast("K%d a game. Go and catch a real fish first." % COST, 3.0)
		return
	plays += 1
	playing = true
	score = 0
	left = TIME
	_x = 0.5
	_things = []
	_next = 0.0
	M.player.piloting = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
	_pic = Board.new()
	_pic.A = self
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_pic)


func finish(quit := false) -> void:
	if not playing:
		return
	playing = false
	_layer.queue_free()
	_layer = null
	M.player.piloting = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if quit:
		return
	var rec := score > int(M._saved("best", 0))
	if rec:
		M._save_day("best", score)
	if score >= 28 and _prize("plush", ["teddy", "doll"]):
		return
	if score >= 15 and _prize("snack", ["chips", "popcorn"]):
		return
	M.main.hud.toast("%d fish.%s %s" % [score, " NEW RECORD!" if rec else "", "The kapenta are impressed." if score >= 15 else "The kapenta are telling their friends."], 4.5)


func _process(dt: float) -> void:
	if playing:
		tick(minf(dt, 0.05), Input.get_axis("move_left", "move_right"))
		if _pic:
			_pic.queue_redraw()


func _input(e: InputEvent) -> void:
	if not playing:
		return
	if e is InputEventMouseMotion or e is InputEventScreenDrag or e is InputEventScreenTouch:
		var r: Rect2 = _pic.field()
		_x = clampf((e.position.x - r.position.x) / r.size.x, 0.05, 0.95)
	elif e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(true)


func tick(dt: float, move: float) -> void:
	left -= dt
	_x = clampf(_x + move * dt * 1.15, 0.05, 0.95)
	_next -= dt
	if _next <= 0.0:
		_next = lerpf(0.36, 0.75, left / TIME)
		var r := randf()
		_things.append({"x": randf_range(0.07, 0.93), "y": -0.05, "v": randf_range(0.42, 0.62) + (1.0 - left / TIME) * 0.3, "kind": "gold" if r < 0.07 else ("shoe" if r < 0.27 else "fish")})
	for i in range(_things.size() - 1, -1, -1):
		var o: Dictionary = _things[i]
		o.y += o.v * dt
		if o.y > 0.86 and o.y < 0.96 and absf(o.x - _x) < 0.075:
			score = maxi(0, score + {"fish": 1, "gold": 5, "shoe": -3}[o.kind])
			if M.main.sound:
				M.main.sound.shot("ding" if o.kind == "shoe" else "drip_%d" % (randi() % 5 + 1), 0.6, 0.5 if o.kind == "shoe" else 1.3)
			_things.remove_at(i)
		elif o.y > 1.05:
			_things.remove_at(i)
	if left <= 0.0:
		finish()


class Board extends Control:
	var A: Node
	var f: Font = ThemeDB.fallback_font

	func field() -> Rect2:
		var h := minf(size.y * 0.86, size.x * 0.7)
		return Rect2((size.x - h * 1.15) * 0.5, (size.y - h) * 0.5, h * 1.15, h)

	func _fish(p: Vector2, s: float, c: Color) -> void:
		draw_set_transform(p, PI * 0.5, Vector2(s * 1.7, s))
		draw_circle(Vector2.ZERO, 1.0, c)
		draw_set_transform(p)
		draw_colored_polygon(PackedVector2Array([Vector2(0, -s * 1.4), Vector2(-s, -s * 2.8), Vector2(s, -s * 2.8)]), c)
		draw_circle(Vector2(s * 0.35, s * 0.9), s * 0.2, Color.BLACK)
		draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		var r := field()
		draw_rect(r.grow(10), Color("ff2d95"))
		for i in 24:
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * i / 24.0, r.size.x, r.size.y / 24.0 + 1), Color("12205e").lerp(Color("0aa3b8"), i / 23.0))
		var u := r.size.y / 100.0
		for o in A._things:
			var p := r.position + Vector2(o.x, clampf(o.y, 0.03, 1.0)) * r.size
			match o.kind:
				"shoe":
					draw_rect(Rect2(p - Vector2(2.0, 4.5) * u, Vector2(4.0, 9.0) * u), Color("d62828"))
					draw_line(p + Vector2(-1.8, -1) * u, p + Vector2(0, -3) * u, Color.WHITE, u * 0.7)
					draw_line(p + Vector2(1.8, -1) * u, p + Vector2(0, -3) * u, Color.WHITE, u * 0.7)
				"gold": _fish(p, 2.4 * u, Color("ffd23f"))
				_: _fish(p, 1.9 * u, Color("dfe9f2"))
		var b := r.position + Vector2(A._x, 0.91) * r.size
		draw_colored_polygon(PackedVector2Array([b + Vector2(-8.5, -3) * u, b + Vector2(8.5, -3) * u, b + Vector2(6, 5) * u, b + Vector2(-6, 5) * u]), Color("b98a5a"))
		draw_line(b + Vector2(-8.5, -3) * u, b + Vector2(8.5, -3) * u, Color("5a3a24"), u)
		draw_string(f, r.position + Vector2(3, 8) * u, "FISH %d" % A.score, HORIZONTAL_ALIGNMENT_LEFT, -1, int(6 * u), Color.WHITE)
		draw_string(f, r.position + Vector2(r.size.x - 25 * u, 8 * u), "%d s" % ceili(A.left), HORIZONTAL_ALIGNMENT_RIGHT, 22 * u, int(6 * u), Color("ffd23f"))
		if A.left > 26.5:
			draw_string(f, Vector2(r.position.x, r.get_center().y), "KAPENTA CATCH", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(9 * u), Color("ff9ad0"))
			draw_string(f, Vector2(r.position.x, r.get_center().y + 9 * u), "A / D or the mouse. No flip-flops!", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(4.5 * u), Color.WHITE)
