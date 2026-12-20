extends Node
## 2026-12-19 (late, Josaphat): the mini people on the sky isles (and every island to come) LIVE together:
## they go on dates, play, hug, kiss, fight, and fish off the edge of the island.
##
## Every few seconds the island picks someone who is free (not talking to you, not already busy) and starts something:
##  * DATE   - two of them walk to a spot with a view at the edge, sit down side by side, hearts now and then.
##             The couples (COUPLES) prefer each other; anyone else may still go on a date.
##  * HUG    - they meet, face each other, arms out, a heart.
##  * KISS   - they meet, lean in, hearts.
##  * PLAY   - tag: one runs off laughing, the other chases, then they swap; a happy jump at the end.
##  * FIGHT  - a scuffle: punches and kicks, the one hit staggers back; the loser falls over, gets up, shakes it off.
##             An island with "blood": true in world/floating_islands/islands.json gets blood on the hits (Josaphat
##             has a certain island in mind for that); everywhere else it is dust.
##  * FISH   - one walks to the edge with a rod and fishes the clouds; now and then a fish flies up out of the sky.
## While someone is busy their name tag says what they are doing. You can still walk up and talk (E): they stop for
## you and carry on after. Nothing here costs anything when you are not on the island (isle_life only ticks near it).

const COUPLES := [["Mwila", "Chanda"], ["Bupe", "Mutale"], ["Natasha", "Zib"]]
const KINDS := ["date", "hug", "kiss", "play", "fight", "fish"]
const WEIGHTS := [3.0, 2.0, 1.5, 2.0, 1.2, 2.0]
const SEA_FISH := ["fish1", "fish2", "fish3"]

var life: Node                 # isle_life.gd
var acts: Array = []           # {kind, a, b, phase, t, spot, ...}
var _next := 3.0
var blood := false
var stats := {"date": 0, "hug": 0, "kiss": 0, "play": 0, "fight": 0, "fish": 0, "hits": 0, "catches": 0, "blood": 0, "sat": 0}


func setup(l: Node) -> void:
	life = l
	name = "Social"
	blood = bool(l.isle.get("blood", false))


func busy(a: Dictionary) -> bool:
	return a.has("act") and a.act != null


func _people() -> Array:
	var out: Array = []
	for a in life.agents:
		if a.kind == "person" and not a.keeper:
			out.append(a)
	return out


func _free(a: Dictionary) -> bool:
	return not busy(a) and float(a.talk) <= 0.0


func tick(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = life.rng.randf_range(4.0, 9.0)
		if acts.size() < 3:
			start(_pick_kind())
	for act in acts.duplicate():
		_step(act, delta)


func _pick_kind() -> String:
	var total := 0.0
	for w in WEIGHTS:
		total += w
	var r: float = life.rng.randf() * total
	for i in KINDS.size():
		r -= WEIGHTS[i]
		if r <= 0.0:
			return KINDS[i]
	return "date"


## start an activity (tests call this directly); returns the activity or {} when nobody is free
func start(kind: String) -> Dictionary:
	var free: Array = _people().filter(_free)
	if free.is_empty() or (kind != "fish" and free.size() < 2):
		return {}
	var a: Dictionary = free[life.rng.randi() % free.size()]
	var b = null
	if kind != "fish":
		if kind in ["date", "kiss", "hug"]:
			for c in COUPLES:
				if a.name in c:
					for o in free:
						if o.name in c and o != a:
							b = o
		if b == null:
			var others: Array = free.filter(func(o): return o != a)
			b = others[life.rng.randi() % others.size()]
	var act := {"kind": kind, "a": a, "b": b, "phase": "meet", "t": 0.0, "spot": Vector3.ZERO, "n": 0}
	if kind == "date" or kind == "fish":
		act.spot = _edge_spot(a.node.global_position)
	else:
		var pa: Vector3 = a.node.global_position
		var pb: Vector3 = b.node.global_position
		var mid := (pa + pb) * 0.5
		act.spot = life._near(mid, 6.0) if is_nan(life._floor_y(mid)) else mid
	a.act = act
	if b != null:
		b.act = act
		Crowd.pair(a.node, b.node)              # N1: these two may touch (hug, kiss, fight, sit together)
	acts.append(act)
	stats[kind] = int(stats[kind]) + 1
	_voice(a, kind)
	if b != null:
		_voice(b, kind)
	_label(a, kind)
	if b != null:
		_label(b, kind)
	if kind == "fish":
		act.rod = _rod(a.node)
	return act


func _end(act: Dictionary) -> void:
	if act.get("b") != null:
		Crowd.unpair(act.a.node, act.b.node)
	for k in ["a", "b"]:
		var g = act.get(k)
		if g != null:
			g.act = null
			g.wait = life.rng.randf_range(1.0, 3.0)
			_label(g, "")
			(g.node as Node3D).rotation.x = 0.0
			(g.node as Node3D).rotation.z = 0.0
	if act.has("rod") and is_instance_valid(act.rod):
		(act.rod as Node).queue_free()
	acts.erase(act)


## a spot near the edge with a view (open ground far from the middle, not on the landing)
func _edge_spot(from: Vector3) -> Vector3:
	var best := from
	var bd := -1.0
	for i in 16:
		var g: Vector3 = life.ground[life.rng.randi() % life.ground.size()]
		var d := Vector2(g.x - life.centre.x, g.z - life.centre.z).length() - Vector2(g.x - from.x, g.z - from.z).length() * 0.15
		if life.isle.landing != Vector3.INF and g.distance_to(life.isle.landing) < 4.0:
			continue
		if d > bd:
			bd = d
			best = g
	return best


## N4: they talk while they do it (babble): sweet on a date, giggly at play, shouting in a fight
const SAY := {"date": ["Shall we sit here?", "love"], "hug": ["Come here, you!", "happy"], "kiss": ["Mwah!", "love"],
	"play": ["You're it! Catch me!", "happy"], "fight": ["What did you say to me?!", "angry"], "fish": ["Let's catch a big one", "neutral"]}
func _voice(a: Dictionary, kind: String) -> void:
	var v: Node = life.main.get("voices")
	if v and SAY.has(kind):
		v.speak(a.node, String(SAY[kind][0]), "human", life.voice_sex(a), String(a.name), String(SAY[kind][1]))


func _label(a: Dictionary, kind: String) -> void:
	var tag: Label3D = null
	for c in (a.node as Node3D).get_children():
		if c is Label3D:
			tag = c
	if tag == null:
		return
	var what := {"date": "on a date", "hug": "hugging", "kiss": "kissing", "play": "playing tag", "fight": "fighting!", "fish": "fishing"}
	tag.text = String(a.name) + (("\n" + String(what[kind])) if kind != "" else "")


# ------------------------------------------------------------------ one step of an activity
func _step(act: Dictionary, delta: float) -> void:
	act.t = float(act.t) + delta
	var a: Dictionary = act.a
	var b = act.b
	if float(a.talk) > 0.0 or (b != null and float(b.talk) > 0.0):
		return                                    # someone is talking to you: they wait
	var spot: Vector3 = act.spot
	match String(act.kind):
		"date":
			if act.phase == "meet":
				var side := _side_axis(a, b)
				var ok1: bool = _walk(a, spot + side * 0.45, delta)
				var ok2: bool = _walk(b, spot - side * 0.45, delta)
				if (ok1 and ok2) or float(act.t) > 25.0:
					act.phase = "sit"
					act.t = 0.0
					stats.sat = int(stats.sat) + 1
					_face_out(a, spot)
					_face_out(b, spot)
			elif act.phase == "sit":
				life._play(a.ap, "sit")
				life._play(b.ap, "sit")
				if fmod(float(act.t), 4.0) < delta:
					life._burst((a.node as Node3D).global_position.lerp((b.node as Node3D).global_position, 0.5) + Vector3(0, 1.3, 0), "heart", 1)
				if float(act.t) > 14.0:
					_end(act)
		"hug", "kiss":
			if act.phase == "meet":
				var side2 := _side_axis(a, b)
				var ok1: bool = _walk(a, spot + side2 * 0.38, delta)
				var ok2: bool = _walk(b, spot - side2 * 0.38, delta)
				if (ok1 and ok2) or float(act.t) > 20.0:
					act.phase = "do"
					act.t = 0.0
			else:
				_face(a, b)
				_face(b, a)
				if act.kind == "hug":
					life._play(a.ap, "holding-both")
					life._play(b.ap, "holding-both")
				else:
					life._play(a.ap, "idle")
					life._play(b.ap, "idle")
					var lean := 0.22 * clampf(float(act.t) / 0.6, 0.0, 1.0) * (1.0 if float(act.t) < 2.6 else 0.0)
					(a.node as Node3D).rotation.x = lean
					(b.node as Node3D).rotation.x = lean
				if int(act.n) == 0 and float(act.t) > 0.7:
					act.n = 1
					life._burst((a.node as Node3D).global_position.lerp((b.node as Node3D).global_position, 0.5) + Vector3(0, 1.4, 0), "heart", 3 if act.kind == "kiss" else 2)
				if float(act.t) > 3.2:
					_end(act)
		"play":
			# tag: the chaser runs after the runner; caught = swap; three rounds, then a happy jump
			if act.phase == "meet":
				act.phase = "run"
				act.runner = a
				act.chaser = b
				act.goal = life._near(spot, 14.0)
			var runner: Dictionary = act.runner
			var chaser: Dictionary = act.chaser
			if act.phase == "run":
				if _walk(runner, act.goal, delta, 1.9):
					act.goal = life._near((runner.node as Node3D).global_position, 12.0)
				_walk(chaser, (runner.node as Node3D).global_position, delta, 2.1)
				if (chaser.node as Node3D).global_position.distance_to((runner.node as Node3D).global_position) < 0.8:
					act.n = int(act.n) + 1
					act.runner = chaser
					act.chaser = runner
					act.goal = life._near((chaser.node as Node3D).global_position, 14.0)
					life._play(runner.ap, "emote-yes")
					if int(act.n) >= 3 or float(act.t) > 40.0:
						act.phase = "cheer"
						act.t = 0.0
			elif act.phase == "cheer":
				for g in [a, b]:
					life._play(g.ap, "jump")
					var h: float = absf(sin(float(act.t) * 6.0)) * 0.35
					var n: Node3D = g.node
					var fy: float = life._floor_y(n.global_position)
					if not is_nan(fy):
						n.global_position.y = fy + h
				if float(act.t) > 1.6:
					_end(act)
		"fight":
			if act.phase == "meet":
				var side3 := _side_axis(a, b)
				var ok1: bool = _walk(a, spot + side3 * 0.55, delta, 1.4)
				var ok2: bool = _walk(b, spot - side3 * 0.55, delta, 1.4)
				if (ok1 and ok2) or float(act.t) > 20.0:
					act.phase = "brawl"
					act.t = 0.0
					act.swing = 0.0
			elif act.phase == "brawl":
				_face(a, b)
				_face(b, a)
				act.swing = float(act.swing) - delta
				if float(act.swing) <= 0.0:
					act.swing = life.rng.randf_range(0.55, 0.9)
					var hitter: Dictionary = a if int(act.n) % 2 == 0 else b
					var hit: Dictionary = b if hitter == a else a
					act.n = int(act.n) + 1
					var moves := ["attack-melee-right", "attack-melee-left", "attack-kick-right", "attack-kick-left"]
					life._play(hitter.ap, moves[life.rng.randi() % moves.size()])
					_hit(hitter, hit)
				if float(act.t) > 6.0:
					act.phase = "down"
					act.t = 0.0
					act.loser = a if life.rng.randf() < 0.5 else b
					life._play((act.loser as Dictionary).ap, "die")
					var winner: Dictionary = b if act.loser == a else a
					life._play(winner.ap, "emote-yes")
			elif act.phase == "down":
				if float(act.t) > 2.4:
					life._play((act.loser as Dictionary).ap, "emote-no")
				if float(act.t) > 3.6:
					_end(act)
		"fish":
			if act.phase == "meet":
				if _walk(a, spot, delta) or float(act.t) > 25.0:
					act.phase = "cast"
					act.t = 0.0
					_face_out(a, spot)
					act.next_bite = life.rng.randf_range(3.0, 6.0)
			else:
				life._play(a.ap, "holding-both")
				if is_instance_valid(act.rod):
					(act.rod as Node3D).visible = true
				act.next_bite = float(act.next_bite) - delta
				if float(act.next_bite) <= 0.0:
					act.next_bite = life.rng.randf_range(4.0, 8.0)
					_catch(a)
				if float(act.t) > 22.0:
					_end(act)


## walk toward p; true when there
func _walk(a: Dictionary, p: Vector3, delta: float, fast := 1.0) -> bool:
	var n: Node3D = a.node
	var q := n.global_position
	var to := Vector3(p.x - q.x, 0, p.z - q.z)
	var d := to.length()
	if d < 0.25:
		life._play(a.ap, "idle")
		return true
	var sp: float = float(a.speed) * fast
	var np := q + to / d * minf(d, sp * delta)
	var fy: float = life._floor_y(np)
	if is_nan(fy) or absf(fy - q.y) > 0.9:
		return true                              # can't get closer: good enough
	np.y = fy
	n.global_position = np
	n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 8.0))
	life._play(a.ap, "sprint" if fast > 1.5 else "walk")
	return false


func _side_axis(a: Dictionary, b) -> Vector3:
	var pa: Vector3 = a.node.global_position
	var pb: Vector3 = b.node.global_position if b != null else pa + Vector3.RIGHT
	var v := Vector3(pa.x - pb.x, 0, pa.z - pb.z)
	return v.normalized() if v.length() > 0.01 else Vector3.RIGHT


func _face(a: Dictionary, b: Dictionary) -> void:
	var pa: Vector3 = a.node.global_position
	var pb: Vector3 = b.node.global_position
	(a.node as Node3D).rotation.y = atan2(pb.x - pa.x, pb.z - pa.z)


## look out over the edge (away from the island's middle)
func _face_out(a: Dictionary, spot: Vector3) -> void:
	var c: Vector3 = life.centre
	(a.node as Node3D).rotation.y = atan2(spot.x - c.x, spot.z - c.z)


func _hit(hitter: Dictionary, hit: Dictionary) -> void:
	stats.hits = int(stats.hits) + 1
	var hn: Node3D = hit.node
	var from: Vector3 = (hitter.node as Node3D).global_position
	var back := Vector3(hn.global_position.x - from.x, 0, hn.global_position.z - from.z).normalized() * 0.25
	var np := hn.global_position + back
	var fy: float = life._floor_y(np)
	if not is_nan(fy):
		var tw := hn.create_tween()
		tw.tween_property(hn, "global_position", Vector3(np.x, fy, np.z), 0.12)
	var at := hn.global_position + Vector3(0, 1.1, 0)
	if blood:
		stats.blood = int(stats.blood) + 1
		_spray(at, Color(0.62, 0.02, 0.03), 18, 2.6)
	else:
		_spray(at, Color(0.85, 0.8, 0.7, 0.8), 8, 1.4)
	if life.main.sound:
		life.main.sound.ui("tap")


## a quick one-shot burst of little particles (blood on a "blood" island, dust elsewhere)
func _spray(at: Vector3, col: Color, n: int, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = n
	p.lifetime = 0.8
	p.explosiveness = 0.95
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.04
	p.scale_amount_max = 0.09
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.3 if col.r > col.g * 2.0 else 1.0
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = m
	p.mesh = sm
	life.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


## a fishing rod in the hands, its line hanging down over the edge
func _rod(holder: Node3D) -> Node3D:
	var rod := Node3D.new()
	rod.name = "Rod"
	holder.add_child(rod)
	rod.position = Vector3(0.12, 0.75, 0.2)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.3, 0.16)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.025
	cm.height = 1.8
	cm.material = wood
	pole.mesh = cm
	pole.rotation.x = deg_to_rad(55.0)
	pole.position = Vector3(0, 0.5, 0.65)
	rod.add_child(pole)
	var line := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.004
	lm.bottom_radius = 0.004
	lm.height = 7.0
	var lw := StandardMaterial3D.new()
	lw.albedo_color = Color(0.95, 0.95, 0.95)
	lw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.material = lw
	line.mesh = lm
	line.position = Vector3(0, 1.2 - 3.5, 1.4)
	rod.add_child(line)
	rod.visible = false
	return rod


## a fish flies up out of the clouds on the line, flips, and goes into the bag
func _catch(a: Dictionary) -> void:
	stats.catches = int(stats.catches) + 1
	var n: Node3D = a.node
	var ps := load("res://life/sea/%s.fbx" % SEA_FISH[life.rng.randi() % SEA_FISH.size()]) as PackedScene
	if ps == null:
		return
	var f := ps.instantiate() as Node3D
	life.add_child(f)
	f.scale = Vector3.ONE * 0.06
	var fwd := n.global_transform.basis.z
	var from := n.global_position + fwd * 1.4 + Vector3(0, -5.0, 0)
	var to := n.global_position + Vector3(0, 1.6, 0) + fwd * 0.4
	f.global_position = from
	var tw := f.create_tween()
	tw.tween_property(f, "global_position", to, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(f, "rotation:z", TAU * 1.5, 0.9)
	tw.tween_interval(0.6)
	tw.tween_property(f, "scale", Vector3.ONE * 0.001, 0.3)
	tw.tween_callback(f.queue_free)
	life._play(a.ap, "pick-up")
	if life.player.global_position.distance_to(n.global_position) < 14.0 and life.main.hud:
		life.main.hud.toast("%s caught a fish out of the clouds!" % a.name, 2.5)
