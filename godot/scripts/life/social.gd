extends Node
## N5 KOPALA SOCIAL LIFE (2026-12-20, Josaphat: "people in the city need to be a lil advanced: dating, kissing,
## playing, buying coffee for a friend, they can also have disagreements and fight or just argue").
##
## The residents of Kopala, Mini Town, the park, the beach and the mall (scripts/residents.gd) now live WITH each other,
## not just next to each other. Every few seconds, near you (the sim bubble: SIM_R), someone free starts something
## with someone close by. Who does what depends on what the two of them are to each other, and that is remembered
## (saved per player slot, GameData "social"): every pair starts as strangers, couples, friends or rivals (seeded from
## their names, so it is the same in every game), and what happens changes it: a coffee treat or a date brings them
## closer, a fight pushes them apart, and enough of either turns friends into a couple or friends into rivals.
##
##  COFFEE  "Coffee's on me!": both walk to the nearest café (The Daily Cup or the mall's coffee bar), one pays
##          (the price of a coffee), both stand and drink and chat.             friends, couples
##  DATE    a walk to a spot with a view, side by side, hearts, ends in a hug or a kiss.            couples
##  KISS    they meet, lean in, hearts.                                                              couples
##  HUG     arms out, a heart.                                                                       friends, couples
##  PLAY    tag: one runs off laughing, the other chases, they swap, a cheer at the end.             friends
##  CHAT    stand and talk (babble voices), nod, laugh.                                              anyone
##  ARGUE   face to face, waving arms, angry voices, the lines say what it is about; sometimes it
##          blows over ("Fine. Sorry."), sometimes it turns into a FIGHT.                          rivals, sometimes friends
##  FIGHT   a cartoon scuffle: punches, the one hit staggers, a dust puff, then they storm off.     rivals
## Walk up and press E on someone busy: they stop for you (the talk sheet), then carry on.
## Nearby, a little news line tells you what is going on ("Mwila bought Chanda a coffee").

const SIM_R := 70.0
const PAIR_R := 22.0
const MAX_ACTS := 4
const LINES := {
	"argue": [["You still owe me K50!", "I paid you back on Friday!"], ["You took my parking spot!", "I was here first!"],
		["Why didn't you call me back?", "My phone was off, relax!"], ["That was MY mango!", "It was on the table!"],
		["You told everyone my secret!", "I did not!"], ["Turn your music down at night!", "It's not even loud!"]],
	"chat": [["Did you see the new tower?", "It's so tall!"], ["How's work?", "Busy busy. You?"],
		["The market had fresh kapenta today.", "I'll go tomorrow."], ["Going to the beach later?", "If it doesn't rain!"]],
	"make_up": ["Fine. Sorry.", "Okay, okay. Friends?"],
	"fight": ["That's it!", "Come here!", "Ow!", "Hey!"],
}

var main: Node
var res: Node                    # residents.gd
var acts: Array = []
var rel := {}                    # "a|b" -> {"a": affinity -10..10}
var stats := {"coffee": 0, "date": 0, "kiss": 0, "hug": 0, "play": 0, "chat": 0, "argue": 0, "fight": 0, "made_up": 0}
var _next := 4.0
var _heart_tex: Texture2D
var _cafes: Array = []
var _save_t := 0.0


func setup(m: Node) -> void:
	main = m
	res = m.residents
	name = "Social"
	var s = GameData.load_save("social")
	if s is Dictionary:
		rel = s.get("rel", {})
	_heart_tex = _make_heart()
	if main.spots.has("coffee"):
		var c: Dictionary = main.spots.coffee
		_cafes.append(Vector3(float(c.x), float(c.y), float(c.z)))
	for site in GameData.D.get("shop_sites", []):
		if String(site.shop) in ["cafe", "coffee"]:
			_cafes.append(Vector3(float(site.x), float(site.get("y", 0.0)), float(site.z)))


# ------------------------------------------------------------------ relationships
static func key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


func affinity(a: Dictionary, b: Dictionary) -> float:
	var k := key(String(a.info.id), String(b.info.id))
	if not rel.has(k):
		var h := float(hash(k) % 1000) / 1000.0           # same start in every game
		rel[k] = {"a": (8.0 if h > 0.9 else (4.0 if h > 0.55 else (-5.0 if h < 0.12 else 0.0)))}
	return float(rel[k].a)


func nudge(a: Dictionary, b: Dictionary, d: float) -> void:
	affinity(a, b)
	var k := key(String(a.info.id), String(b.info.id))
	rel[k].a = clampf(float(rel[k].a) + d, -10.0, 10.0)


func bond(a: Dictionary, b: Dictionary) -> String:
	var f := affinity(a, b)
	return "couple" if f >= 7.0 else ("friends" if f >= 3.0 else ("rivals" if f <= -4.0 else "strangers"))


# ------------------------------------------------------------------ picking
func busy(p: Dictionary) -> bool:
	return p.has("act") and p.act != null


func _free(p: Dictionary) -> bool:
	return p.get("cover", "") == "" and not (main.shelter and main.shelter.raining() > 0.6) and not busy(p) and not p.hidden and float(p.talk) <= 0.0 and float(p.follow) <= 0.0


const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
func _physics_process(delta: float) -> void:
	delta = _beat.due(delta)                 # once per picture is enough (scripts/beat.gd)
	if delta <= 0.0:
		return
	if res == null or main.player == null:
		return
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(3.0, 7.0)
		if acts.size() < MAX_ACTS:
			_start_one()
	for act in acts.duplicate():
		_step(act, delta)
	_save_t += delta
	if _save_t > 30.0:
		_save_t = 0.0
		GameData.write_save("social", {"rel": rel})


func _start_one() -> Dictionary:
	var pp: Vector3 = main.player.global_position
	var near: Array = res.people.filter(func(p): return _free(p) and (p.node as Node3D).global_position.distance_to(pp) < SIM_R)
	if near.size() < 2:
		return {}
	near.shuffle()
	var a: Dictionary = near[0]
	var best = null
	var bd := PAIR_R
	for b in near:
		if b == a:
			continue
		var d := (a.node as Node3D).global_position.distance_to((b.node as Node3D).global_position)
		if d < bd:
			bd = d
			best = b
	if best == null:
		return {}
	return start(_pick(a, best), a, best)


func _pick(a: Dictionary, b: Dictionary) -> String:
	var bd := bond(a, b)
	var opts: Array
	match bd:
		"couple":
			opts = ["date", "date", "kiss", "hug", "coffee", "chat"]
		"friends":
			opts = ["coffee", "coffee", "play", "hug", "chat", "chat", "argue"]
		"rivals":
			opts = ["argue", "argue", "fight", "chat"]
		_:
			opts = ["chat", "chat", "coffee", "play", "argue"]
	return opts[randi() % opts.size()]


func start(kind: String, a: Dictionary, b: Dictionary) -> Dictionary:
	if kind == "coffee" and _cafe_near(a) == Vector3.INF:
		kind = "chat"
	var pa: Vector3 = (a.node as Node3D).global_position
	var pb: Vector3 = (b.node as Node3D).global_position
	var act := {"kind": kind, "a": a, "b": b, "phase": "meet", "t": 0.0, "spot": (pa + pb) * 0.5, "n": 0}
	if kind == "coffee":
		act.spot = _cafe_near(a)
	elif kind == "date":
		act.spot = res._random_point(a)
	for p in [a, b]:
		p.act = act
		p.wait = 9999.0
	Crowd.pair(a.node, b.node)
	acts.append(act)
	stats[kind] = int(stats[kind]) + 1
	return act


func _end(act: Dictionary, mood_a := 0.0) -> void:
	Crowd.unpair(act.a.node, act.b.node)
	for p in [act.a, act.b]:
		p.act = null
		p.wait = randf_range(1.0, 4.0)
		p.target = res._random_point(p)
		(p.char as ChilozCharacter).gesture("", 0.0)
		(p.node as Node3D).rotation.x = 0.0
		(p.node as Node3D).rotation.z = 0.0
	if mood_a != 0.0:
		nudge(act.a, act.b, mood_a)
	acts.erase(act)


# ------------------------------------------------------------------ the acts
func _step(act: Dictionary, delta: float) -> void:
	var a: Dictionary = act.a
	var b: Dictionary = act.b
	if not is_instance_valid(a.node) or not is_instance_valid(b.node):
		acts.erase(act)
		return
	if a.hidden or b.hidden:
		_end(act)
		return
	# the player is talking to one of them: everything waits
	if float(a.talk) > 0.0 or float(b.talk) > 0.0:
		return
	act.t = float(act.t) + delta
	var na: Node3D = a.node
	var nb: Node3D = b.node
	var ca: ChilozCharacter = a.char
	var cb: ChilozCharacter = b.char
	var kind: String = act.kind
	if (act.t as float) > 70.0:
		_end(act)
		return
	match act.phase:
		"meet":
			var side := _side(na, nb)
			var ok1 := _walk(a, act.spot - side * 0.45, delta, 1.2)
			var ok2 := _walk(b, act.spot + side * 0.45, delta, 1.2)
			if ok1 and ok2:
				_face(a, nb.global_position)
				_face(b, na.global_position)
				act.phase = "do"
				act.t = 0.0
				_open(act)
			elif float(act.t) > 30.0:
				_end(act)
		"do":
			ca.animate(delta, 0.0)
			cb.animate(delta, 0.0)
			_do(act, delta)


func _open(act: Dictionary) -> void:
	var a: Dictionary = act.a
	var b: Dictionary = act.b
	match act.kind:
		"coffee":
			var price := int(GameData.item("coffee").get("buy", 25))
			res.speak(a, "Coffee's on me!", 3.0, "happy")
			_news("%s bought %s a coffee (K%d)" % [a.info.name, b.info.name, price], a.node)
		"date":
			res.speak(a, "Isn't the view lovely?", 3.0, "love")
		"kiss":
			res.speak(a, "Come here, you.", 2.5, "love")
		"hug":
			res.speak(a, "It's so good to see you!", 3.0, "happy")
		"play":
			res.speak(a, "Tag! You're it!", 2.5, "happy")
			act.runner = a
			act.chaser = b
			act.goal = res._random_point(a)
		"chat":
			var l: Array = LINES.chat[randi() % LINES.chat.size()]
			act.lines = l
			res.speak(a, l[0], 3.5)
		"argue":
			var l2: Array = LINES.argue[randi() % LINES.argue.size()]
			act.lines = l2
			res.speak(a, l2[0], 3.5, "angry")
			_news("%s and %s are arguing" % [a.info.name, b.info.name], a.node)
		"fight":
			res.speak(a, LINES.fight[0], 2.0, "shout")
			_news("A fight broke out: %s vs %s!" % [a.info.name, b.info.name], a.node)


func _do(act: Dictionary, delta: float) -> void:
	var a: Dictionary = act.a
	var b: Dictionary = act.b
	var ca: ChilozCharacter = a.char
	var cb: ChilozCharacter = b.char
	var t: float = act.t
	match act.kind:
		"coffee":
			if t > 3.0 and t - delta <= 3.0:
				ca.gesture("drink", 9.0)
				cb.gesture("drink", 9.0)
				res.speak(b, "Thank you! Mmm, that's good.", 3.0, "happy")
			if t > 8.0 and t - delta <= 8.0:
				res.speak(a, "We should do this more often.", 3.0, "happy")
			if t > 12.0:
				_end(act, 1.2)
		"date":
			_hearts(act, delta, 1.4)
			if t > 4.0 and t - delta <= 4.0:
				res.speak(b, "It really is. I'm glad we came.", 3.0, "love")
			if t > 9.0 and t - delta <= 9.0:
				ca.gesture("kiss" if randf() < 0.6 else "hug", 3.0)
				cb.gesture(ca.gest, 3.0)
				_burst((a.node as Node3D).global_position.lerp((b.node as Node3D).global_position, 0.5) + Vector3.UP * 1.6, 5)
				stats.kiss += 1 if ca.gest == "kiss" else 0
			if t > 13.0:
				_end(act, 1.5)
		"kiss":
			ca.gesture("kiss", 0.2)
			cb.gesture("kiss", 0.2)
			_hearts(act, delta, 0.6)
			if t > 4.0:
				_end(act, 1.0)
		"hug":
			ca.gesture("hug", 0.2)
			cb.gesture("hug", 0.2)
			if t > 0.2 and t - delta <= 0.2:
				_burst((a.node as Node3D).global_position.lerp((b.node as Node3D).global_position, 0.5) + Vector3.UP * 1.6, 2)
			if t > 3.5:
				_end(act, 0.8)
		"chat":
			if t > 3.6 and t - delta <= 3.6:
				res.speak(b, act.lines[1], 3.5)
			if t > 7.5 and t - delta <= 7.5:
				res.speak(a, "Ha! Anyway, see you around.", 2.5, "happy")
				(a.char as ChilozCharacter).wave(1.5)
			if t > 10.0:
				_end(act, 0.4)
		"play":
			var runner: Dictionary = act.runner
			var chaser: Dictionary = act.chaser
			var arrived := _walk(runner, act.goal, delta, 3.4)
			var caught := _walk(chaser, (runner.node as Node3D).global_position, delta, 3.0)
			if caught or (chaser.node as Node3D).global_position.distance_to((runner.node as Node3D).global_position) < 0.9:
				act.n = int(act.n) + 1
				res.speak(chaser, "Got you!", 1.5, "happy")
				act.runner = chaser
				act.chaser = runner
				act.goal = res._random_point(chaser)
			elif arrived:
				act.goal = res._random_point(runner)
			if int(act.n) >= 3 or t > 30.0:
				ca.gesture("cheer", 2.0)
				cb.gesture("cheer", 2.0)
				_end(act, 1.0)
		"argue":
			ca.gesture("argue", 0.2)
			cb.gesture("argue", 0.2)
			if t > 3.6 and t - delta <= 3.6:
				res.speak(b, act.lines[1], 3.5, "angry")
			if t > 7.2 and t - delta <= 7.2:
				res.speak(a, "Don't you dare walk away from me!", 3.0, "shout")
			if t > 10.0:
				var rivals := bond(a, b) == "rivals"
				if randf() < (0.55 if rivals else 0.2):
					act.kind = "fight"
					act.t = 0.0
					_open(act)
				else:
					res.speak(b, LINES.make_up[randi() % 2], 2.5, "sad")
					stats.made_up += 1
					_end(act, -0.5)
		"fight":
			var hitter: Dictionary = a if fmod(t, 2.0) < 1.0 else b
			var hit: Dictionary = b if hitter == a else a
			(hitter.char as ChilozCharacter).gesture("punch", 0.2)
			(hit.char as ChilozCharacter).gesture("hit", 0.2)
			if fmod(t, 1.0) < delta:
				res.speak(hit, LINES.fight[2 + randi() % 2], 1.0, "shout")
				_dust((hit.node as Node3D).global_position + Vector3.UP * 0.9)
				var away: Vector3 = ((hit.node as Node3D).global_position - (hitter.node as Node3D).global_position)
				away.y = 0.0
				(hit.node as Node3D).global_position += away.normalized() * 0.18
			if t > 6.0:
				res.speak(a, "This isn't over!", 2.0, "angry")
				_end(act, -2.5)


# ------------------------------------------------------------------ helpers
func _walk(p: Dictionary, to: Vector3, delta: float, speed: float) -> bool:
	var n: Node3D = p.node
	var d := to - n.global_position
	d.y = 0.0
	if d.length() < 0.35:
		(p.char as ChilozCharacter).animate(delta, 0.0)
		return true
	var dir := d.normalized()
	n.global_position += dir * minf(d.length(), speed * delta)
	n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * delta))
	if Engine.get_physics_frames() % 5 == 0:
		var from := n.global_position + Vector3.UP * 1.6
		var hit := n.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1))
		if hit:
			p.ground = float(hit.position.y)
	n.global_position.y = lerpf(n.global_position.y, float(p.ground), 1.0 - exp(-12.0 * delta))
	(p.char as ChilozCharacter).animate(delta, speed, speed > 3.0)
	return false


func _side(a: Node3D, b: Node3D) -> Vector3:
	var d := b.global_position - a.global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.RIGHT


func _face(p: Dictionary, at: Vector3) -> void:
	var n: Node3D = p.node
	var d := at - n.global_position
	n.rotation.y = atan2(-d.x, -d.z)


func _cafe_near(p: Dictionary) -> Vector3:
	var best := Vector3.INF
	var bd := 70.0
	for c in _cafes:
		var d := (p.node as Node3D).global_position.distance_to(c)
		if d < bd:
			bd = d
			best = c + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	return best


func _news(t: String, at: Node3D) -> void:
	if main.hud and at.global_position.distance_to(main.player.global_position) < 22.0:
		main.hud.toast(t, 3.0)


var _heart_acc := 0.0
func _hearts(act: Dictionary, delta: float, every: float) -> void:
	_heart_acc += delta
	if _heart_acc > every:
		_heart_acc = 0.0
		_burst((act.a.node as Node3D).global_position.lerp((act.b.node as Node3D).global_position, 0.5) + Vector3.UP * 1.7, 1)


func _burst(at: Vector3, n: int) -> void:
	for i in n:
		var s := Sprite3D.new()
		s.texture = _heart_tex
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.pixel_size = 0.006
		s.no_depth_test = false
		s.shaded = false
		add_child(s)
		s.global_position = at + Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.3), randf_range(-0.3, 0.3))
		var tw := s.create_tween()
		tw.set_parallel(true)
		tw.tween_property(s, "global_position:y", s.global_position.y + 1.0, 1.6)
		tw.tween_property(s, "modulate:a", 0.0, 1.6).set_delay(0.5)
		tw.chain().tween_callback(s.queue_free)


func _dust(at: Vector3) -> void:
	for i in 6:
		var m := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.12
		sp.height = 0.24
		m.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.78, 0.72, 0.62, 0.8)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.material_override = mat
		add_child(m)
		m.global_position = at
		var tw := m.create_tween()
		tw.set_parallel(true)
		tw.tween_property(m, "global_position", at + Vector3(randf_range(-0.7, 0.7), randf_range(0.1, 0.6), randf_range(-0.7, 0.7)), 0.7)
		tw.tween_property(m, "scale", Vector3.ONE * 2.5, 0.7)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.7)
		tw.chain().tween_callback(m.queue_free)


func _make_heart() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var u := (float(x) - 32.0) / 26.0
			var v := (32.0 - float(y)) / 26.0 + 0.25
			var f := pow(u * u + v * v - 1.0, 3.0) - u * u * v * v * v       # the classic heart curve
			if f <= 0.0:
				img.set_pixel(x, y, Color(0.95, 0.2, 0.35))
	return ImageTexture.create_from_image(img)
