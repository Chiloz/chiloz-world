extends Node3D
## The brains of the JOKACHI TOWER workers (2026-12-24, Josaphat: "smarter and more functions and more skeleton reflexes; those
## without legs can levitate"). One of these per furnished floor (tower_fit.gd adds it, it goes when the floor goes).
##
## Each worker keeps deciding what to do next by scoring what it could do (_choose): work at a real piece of furniture, serve a
## visitor, chat with a colleague, stretch at the window, rest. They walk round the furniture (A* on the floor plan). They only
## know you are there once they SEE or HEAR you: come up from behind quietly and they jump. They remember you between visits,
## notice when you are hungry, hurt or lost, and each one can do one useful thing for you (press E).

const StaffData := preload("res://scripts/staff/staff_data.gd")
const StaffBody := preload("res://scripts/staff/staff_body.gd")
const CELL := 0.5
const SEE := 11.0
const SAVE := "tower_staff"

var fit: Node3D
var main: Node
var n := 0
var team: Array = []
var stations: Array = []            # {p, face} beside a real piece of furniture
var grid: AStarGrid2D
var event := ""                      # the last thing that happened here, they talk about it
var party := 0.0                     # Ngomo plays: everybody dances
var spooks := 0                      # tests
var served := 0
var _scan := 0
var _w := 0
var _mem := {}
var _t := 0.0
var _greeted := false
var _idle := 0.0
var _pp := Vector3.ZERO
var _pv := 0.0
var _pvel := Vector3.ZERO
var _air := false
var rng := RandomNumberGenerator.new()


static func works_on(level: int) -> bool:
	return StaffData.ON.has(level)


func setup(f: Node3D, m: Node, level: int) -> void:
	fit = f
	main = m
	n = level
	name = "Staff"
	rng.seed = 4100 + n
	var s = GameData.load_save(SAVE)
	_mem = s if s is Dictionary else {}
	_make_grid()
	_make_stations()
	var kinds: Array = StaffData.ON[n]
	var many: int = 1 if kinds[0] == "bosso" or Settings.preset == "low" else (3 if fit.R > 15.0 else 2)      # fewer on weak machines
	for sp in kinds:
		for k in (mini(2, many) if kinds.size() > 1 else many):
			_hire(sp, k)
	rng.randomize()


func _hire(sp: String, k: int) -> void:
	var p = fit._free_point(rng)
	if k == 0:                                                # the one from the sheet stands where you see him first
		for r in [5.6, 7.0, 8.5, 10.0]:
			var q: Vector2 = fit.at(-16.0 if n > 0 else 0.0, r)
			if fit.fits(q, 0.45):
				p = q
				break
	if p == null:
		return
	var d: Dictionary = StaffData.WHO[sp]
	var b := Node3D.new()
	b.name = "staff-%s-%d" % [sp, k]
	b.position = Vector3(p.x, 0, p.y)
	b.rotation.y = PI if k == 0 else rng.randf() * TAU
	add_child(b)
	var body := StaffBody.new()
	b.add_child(body)
	body.setup(sp, n * 10 + k, [1.0, 0.92, 0.96][k % 3])
	var tag := Label3D.new()
	tag.text = "%s · %s" % [d.names[k % d.names.size()], d.job]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.0030
	tag.outline_size = 10
	tag.modulate = Color(1.0, 0.86, 0.5)
	tag.position.y = body.height + 0.22 + (0.45 if body.fly else 0.0)
	tag.visibility_range_end = 9.0
	b.add_child(tag)
	var say := Label3D.new()
	say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	say.font_size = 46
	say.pixel_size = 0.0030
	say.outline_size = 12
	say.width = 900
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	say.position.y = tag.position.y + 0.12
	say.offset = Vector2(0, 30)
	say.visible = false
	b.add_child(say)
	team.append({"node": b, "body": body, "tag": tag, "say": say, "sp": sp, "d": 999.0, "d_n": float(d.nerve), "d_work": d.work, "d_hi": d.hi, "d_again": d.again, "d_job": d.job, "d_service": d.service, "d_speed": d.speed, "name": d.names[k % d.names.size()], "k": k,
		"do": "idle", "t": rng.randf_range(0.2, 2.5), "path": [], "goal": null, "face": null, "speed": 0.0, "energy": rng.randf_range(0.6, 1.0),
		"social": rng.randf(), "aware": 0.0, "say_t": 0.0, "with": null, "mood_t": 0.0, "greet": false, "spook": 0.0, "bump": 0.0, "stuck": 0.0,
		"last": "", "follow": 0.0, "glance": null, "spin": 0.0})
	if main.get("crowd"):
		main.crowd.register(b, 0.27, body.height)


# ------------------------------------------------------------------ knowing the room
func _make_grid() -> void:
	_w = int(ceil(fit.R / CELL)) * 2 + 2
	grid = AStarGrid2D.new()
	grid.region = Rect2i(-_w / 2, -_w / 2, _w, _w)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	_scan = 0


## The floor plan is learned a bit per frame, so stepping out of the lift never hitches.
func _learn() -> void:
	if known():
		return
	var until := Time.get_ticks_usec() + 900
	while _scan < _w * _w and Time.get_ticks_usec() < until:
		for i in 12:
			if _scan >= _w * _w:
				break
			var c := Vector2i(_scan % _w - _w / 2, _scan / _w - _w / 2)
			if not room(_pos(c), 0.28):
				grid.set_point_solid(c)
			_scan += 1
	if known():
		_connect()


## The biggest connected piece of floor is the floor: pockets behind furniture are closed off, and so is work in them.
func _connect() -> void:
	var seen := {}
	var main_ := {}
	for x in range(-_w / 2, _w / 2):
		for y in range(-_w / 2, _w / 2):
			var from := Vector2i(x, y)
			if seen.has(from) or grid.is_point_solid(from):
				continue
			var piece := {from: true}
			var todo: Array = [from]
			while not todo.is_empty():
				var q: Vector2i = todo.pop_back()
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var c: Vector2i = q + d
					if not piece.has(c) and grid.is_in_boundsv(c) and not grid.is_point_solid(c):
						piece[c] = true
						todo.append(c)
			seen.merge(piece)
			if piece.size() > main_.size():
				main_ = piece
	for c in seen:
		if not main_.has(c):
			grid.set_point_solid(c)
	for w in team:                                            # hired into a corner nobody can leave: stand on the real floor
		var p := Vector2(w.node.position.x, w.node.position.z)
		if main_.has(_cell(p)) or main_.is_empty():
			continue
		var near = null
		for c in main_:
			if near == null or _pos(c).distance_squared_to(p) < _pos(near).distance_squared_to(p):
				if not team.any(func(o): return o != w and Vector2(o.node.position.x, o.node.position.z).distance_to(_pos(c)) < 0.8):
					near = c
		if near != null and _pos(near).distance_to(p) > 0.6:
			w.node.position = Vector3(_pos(near).x, 0, _pos(near).y)
			w.path = []
	stations = stations.filter(func(q): return main_.has(_cell(q.p)) or _pos(_open_cell(q.p)).distance_to(q.p) < 0.6)


## Room to walk: free floor, or the space in front of the lift (furniture stays out of it, people may cross it).
func room(p: Vector2, r: float) -> bool:
	if fit.fits(p, r):
		return true
	if absf(p.x) > 4.85 or p.y < -0.85 + r or p.y > 3.85:
		return false
	for u in fit._used:
		if p.distance_to(u[0]) < r + float(u[1]):
			return false
	return true


func clear(a: Vector2, b: Vector2) -> bool:
	var k := int(a.distance_to(b) / 0.3) + 1
	for i in range(1, k + 1):
		if not room(a.lerp(b, float(i) / k), 0.27):
			return false
	return true


func known() -> bool:
	return _scan >= _w * _w


func _pos(c: Vector2i) -> Vector2:
	return fit.C + Vector2(c) * CELL


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - fit.C) / CELL).round())


func _open_cell(p: Vector2) -> Vector2i:
	var c := _cell(p)
	for r in 7:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and grid.is_in_boundsv(q) and not grid.is_point_solid(q):
					return q
	return c


func way(a: Vector2, b: Vector2) -> Array:
	if clear(a, b):
		return [b]
	if not known():
		return []
	var ids := grid.get_id_path(_open_cell(a), _open_cell(b))
	if ids.size() < 2:
		return []
	var pts: Array = ids.map(func(c): return _pos(c))
	pts[pts.size() - 1] = b if fit.fits(b, 0.34) else pts[-1]
	var out: Array = []                                       # pull the string tight
	var at: Vector2 = a
	var i := 0
	while i < pts.size():
		var j := mini(i + 9, pts.size() - 1)
		while j > i and not clear(at, pts[j]):
			j -= 1
		out.append(pts[j])
		at = pts[j]
		i = j + 1
	return out


func _make_stations() -> void:
	for u in fit._used:
		if float(u[1]) < 0.85:
			continue                                          # columns and plants are not work
		for a in 8:
			var d := Vector2.from_angle(a * TAU / 8.0)
			var p: Vector2 = (u[0] as Vector2) + d * (float(u[1]) + 0.42)
			if fit.fits(p, 0.38):
				stations.append({"p": p, "face": u[0]})


# ------------------------------------------------------------------ every frame
func _process(dt: float) -> void:
	_t += dt
	_learn()
	party = maxf(0.0, party - dt)
	var P: Node3D = main.player
	var pl := to_local(P.global_position)
	var here: bool = absf(pl.y) < 2.4 and Vector2(pl.x, pl.z).distance_to(fit.C) < fit.R + 1.0
	if dt > 0.0:
		var v := (pl - _pp) / dt
		_pvel = v if v.length() < 12.0 else Vector3.ZERO
		_pv = lerpf(_pv, Vector2(_pvel.x, _pvel.z).length(), 1.0 - exp(-10.0 * dt))
	_pp = pl
	var landed := false
	if P is CharacterBody3D:
		var air: bool = not P.is_on_floor()
		landed = _air and not air
		_air = air
	if here:
		_idle = 0.0 if _pv > 0.4 else _idle + dt
		if not _greeted and _t > 0.6:
			_welcome()
	for w in team:
		_sense(w, dt, pl, here, landed)
		_think(w, dt, pl, here)
		_move(w, dt)
		_show(w, dt, pl, here)


# ------------------------------------------------------------------ senses and reflexes
func _sense(w: Dictionary, dt: float, pl: Vector3, here: bool, landed: bool) -> void:
	var b: Node3D = w.node
	var body: StaffBody = w.body
	var to := Vector2(pl.x - b.position.x, pl.z - b.position.z)
	var d := to.length()
	w.d = d if here else 999.0
	w.spook = maxf(0.0, w.spook - dt)
	w.bump = maxf(0.0, w.bump - dt)
	if not here:
		w.aware = maxf(0.0, w.aware - dt * 0.3)
		return
	var fwd := Vector2(-sin(b.rotation.y), -cos(b.rotation.y))
	var facing := fwd.dot(to / maxf(d, 0.01))
	var sees: bool = d < SEE and facing > -0.05 and body.act != "sleep"
	var hears: bool = (_pv > 3.2 and d < 6.0) or (_pv > 1.2 and d < 2.4 and body.act != "sleep")
	var knew: float = w.aware
	if sees or hears:
		w.aware = minf(1.0, knew + dt * (3.0 if sees else 1.6))
	else:
		w.aware = maxf(0.0, knew - dt * 0.16)
	# somebody lands next to you, comes tearing past, or is suddenly just THERE
	var fright := 0.0
	if landed and d < 2.6:
		fright = 0.8
	elif d < 1.9 and _pv > 4.0 and knew < 0.6:
		fright = 1.0
	elif d < 1.25 and knew < 0.22:
		fright = 1.0
	if fright > 0.0 and w.spook <= 0.0:
		w.spook = 7.0
		if randf() < fright * (0.25 + float(w.d_n)):
			_spook(w, b.global_position + Vector3(to.x, 0, to.y), fright)
		else:
			w.aware = 1.0
	elif d < 0.62 and _pv > 0.8 and w.bump <= 0.0:            # bumped into: stagger, look, grumble
		w.bump = 4.0
		body.push(-Vector3(to.x, 0, to.y), 1.3 + _pv * 0.35)
		w.aware = 1.0
		if w.say_t <= 0.0:
			tell(w, StaffData.BUMPED[randi() % StaffData.BUMPED.size()], "angry" if randf() < 0.3 else "neutral")
	elif _pv > 4.2 and d < 1.7 and to.normalized().dot(-Vector2(_pvel.x, _pvel.z).normalized()) > 0.75 and w.do != "dodge" and w.aware > 0.5:
		var side := Vector2(_pvel.z, -_pvel.x).normalized()      # you are running straight at them: a quick step aside
		var at := Vector2(b.position.x, b.position.z)
		for s in [1.0, -1.0]:
			if clear(at, at + side * s * 0.8):
				w.do = "dodge"
				w.t = 0.5
				w.path = [at + side * s * 0.8]
				body.push(Vector3(side.x * s, 0, side.y * s), 1.2)
				break


func _spook(w: Dictionary, from: Vector3, power: float) -> void:
	spooks += 1
	w.body.stop()
	w.body.startle(from, power)
	w.aware = 1.0
	if w.do == "guide" or w.follow > 0.0:                    # a fright does not make them forget you
		w.wait = 0.9
	else:
		w.do = "react"
		w.t = 2.2
		w.path = []
	feel(w, "scared", 1.6)
	event = "Somebody crept up on %s. We're still laughing." % w.name
	get_tree().create_timer(0.45).timeout.connect(func():
		if is_instance_valid(self) and is_instance_valid(w.node):
			tell(w, StaffData.SPOOK[randi() % StaffData.SPOOK.size()], "shout"))
	for o in team:                                            # the others look round at the noise
		if o != w and o.node.position.distance_to(w.node.position) < 9.0 and o.do in ["work", "idle", "chat"]:
			o.glance = [w, 2.4]
			if randf() < 0.5:
				feel(o, "happy", 2.5)


# ------------------------------------------------------------------ deciding
func _think(w: Dictionary, dt: float, pl: Vector3, here: bool) -> void:
	w.t -= dt
	w.energy = clampf(w.energy + dt * (0.03 if w.do == "rest" else -0.004), 0.0, 1.0)
	w.social = clampf(w.social + dt * 0.012, 0.0, 1.0)
	var at := Vector2(w.node.position.x, w.node.position.z)
	var ppos := Vector2(pl.x, pl.z)
	if w.do in ["react", "dodge", "serve_you"]:
		if w.t <= 0.0:
			_next(w)
		return
	if w.follow > 0.0:
		w.follow -= dt
		w.re = float(w.get("re", 0.0)) - dt
		if not here or w.follow <= 0.0:
			w.follow = 0.0
			tell(w, "Right. Back to work.", "neutral")
			_next(w)
		elif w.d > 2.2 and w.re <= 0.0:
			w.re = 0.45
			w.path = way(at, ppos + (at - ppos).normalized() * 1.4)
			w.quick = 1.0 if w.d < 4.0 else 2.3
		elif w.d <= 1.7:
			w.path = []
		return
	if w.do == "guide":
		if w.path.is_empty() and w.t <= 0.0:
			w.body.point_at = to_global(Vector3(0, 1.4, -1.2))
			w.body.play("point", 3.0)
			tell(w, "Here's the lift. Press %s." % ("R" if int(w.get("dest", 0)) == 25 else ("G" if int(w.get("dest", 0)) == 0 else str(int(w.dest)))), "happy")
			w.do = "react"
			w.t = 3.2
		elif w.d > 5.5 and here:                             # wait for people who dawdle
			w.wait = 0.4
		return
	if party > 0.0 and w.sp != "ngomo":
		if w.do != "party":
			w.do = "party"
			w.path = []
			w.body.play("dance", party)
			feel(w, "happy", party)
		w.t = 0.2
		return
	# you stand there looking lost: the friendliest one comes over
	if here and _idle > 9.0 and w.do in ["idle", "work"] and w.d < 12.0 and w.d > 2.6 and _nearest(ppos) == w:
		_idle = -40.0
		w.path = way(at, ppos + (at - ppos).normalized() * 1.5)
		w.do = "come"
		w.t = 9.0
		return
	if w.do == "come" and (w.d < 1.9 or w.t <= 0.0):
		w.do = "react"
		w.t = 3.0
		w.path = []
		tell(w, _notice(w), "happy")
		if not w.body.both:
			w.body.play("shrug", 1.1)
		return
	if not w.path.is_empty():
		return
	if w.do == "going":                                       # arrived: start
		w.do = w.next_do
		match w.do:
			"work":
				var job: Array = w.job
				w.body.play(job[0], float(job[1]))
				w.t = float(job[1]) + 0.3
				if job[2] != "" and randf() < 0.55:
					tell(w, job[2], "neutral", 0.6)
			"window":
				w.body.play("listen" if randf() < 0.5 else "think", 5.0)
				w.t = 5.5
			"rest":
				w.body.play("sleep", 9.0)
				feel(w, "sleepy", 9.0)
				w.t = 9.0
			"guest":
				w.body.play("serve", 1.9)
				w.t = 2.4
				served += 1
				var g = w.guest
				if g != null and is_instance_valid(g.node):
					g.wait = maxf(float(g.wait), 3.0)
					g.char.wave(1.4)
				tell(w, ["There you are.", "Anything else?", "Enjoy!", "For you."][randi() % 4], "happy")
			"chat":
				w.t = 9.0
				_chat(w)
		return
	if w.t <= 0.0:
		_next(w)


## Everything they could do now, scored; a little chance keeps them from being clockwork.
func _next(w: Dictionary) -> void:
	w.face = null
	w.with = null
	w.quick = 1.0
	var at := Vector2(w.node.position.x, w.node.position.z)
	var s := {"work": 1.0, "window": 0.25, "rest": (0.35 - w.energy) * 4.0, "chat": 0.0, "guest": 0.0}
	var mate = null
	for o in team:
		if o != w and o.do in ["idle", "work"] and o.follow <= 0.0 and o.path.is_empty() and (mate == null or o.social > mate.social):
			mate = o
	if mate != null:
		s.chat = (w.social + mate.social) * 0.75 - 0.35
	var guest = null
	for g in fit.crew:
		if g.wait > 1.0 and (guest == null or randf() < 0.4):
			guest = g
	if guest != null:
		s.guest = 0.8 if w.sp in ["chikando", "nshimi", "bwalli", "smoovi", "steemo", "chungu", "popoko", "mwaisi"] else 0.15
	if w.last in s:
		s[w.last] *= 0.45
	var pick := "work"
	var top := -9.0
	for k in s:
		var v: float = s[k] + randf() * 0.45
		if v > top:
			top = v
			pick = k
	w.last = pick
	w.next_do = pick
	w.do = "going"
	var goal := at
	match pick:
		"work", "rest":
			w.job = w.d_work[randi() % w.d_work.size()]
			var free := stations.filter(func(q): return (q.p as Vector2).distance_to(at) > 2.0 and not team.any(func(o): return o != w and o.goal != null and (o.goal as Vector2).distance_to(q.p) < 1.1))
			if not free.is_empty():
				var best = null
				for i in 5:
					var q = free[randi() % free.size()]
					if best == null or (q.p as Vector2).distance_to(at) < (best.p as Vector2).distance_to(at) + randf() * 5.0:
						best = q
				goal = best.p
				w.face = best.face
		"window":
			var a := randf() * 360.0
			for r in [fit.R - 1.4, fit.R - 2.4, fit.R - 3.6]:
				if fit.fits(fit.at(a, r), 0.4):
					goal = fit.at(a, r)
					w.face = fit.at(a, r + 6.0)
					break
		"guest":
			var g := Vector2(guest.node.position.x, guest.node.position.z)
			w.guest = guest
			w.face = g
			goal = g + (at - g).normalized() * 1.1
		"chat":
			var m := Vector2(mate.node.position.x, mate.node.position.z)
			w.with = mate
			mate.with = w
			mate.do = "held"
			mate.t = 14.0
			mate.body.stop()
			w.face = m
			mate.face = at
			goal = m + (at - m).normalized() * 1.25
	w.goal = goal
	w.path = way(at, goal)
	w.t = 0.0
	if w.path.is_empty() and at.distance_to(goal) > 0.6:      # cannot get there: do it here
		w.goal = at


func _nearest(p: Vector2) -> Dictionary:
	var best := {}
	for w in team:
		if best.is_empty() or Vector2(w.node.position.x, w.node.position.z).distance_to(p) < Vector2(best.node.position.x, best.node.position.z).distance_to(p):
			best = w
	return best


## Two colleagues: one talks, the other listens, then the other way round. What just happened comes first.
func _chat(w: Dictionary) -> void:
	var m = w.with
	if m == null or not is_instance_valid(m.node):
		return
	w.social = 0.0
	m.social = 0.0
	var c: Array = StaffData.CHAT[randi() % StaffData.CHAT.size()]
	if event != "" and randf() < 0.7:
		c = [event, ["Classic.", "No! Really?", "I saw it. I'll never forget it."][randi() % 3]]
		event = ""
	tell(w, c[0], "neutral")
	w.body.play(["shrug", "think", "listen"][randi() % 3], 1.6)
	m.body.play("listen", 3.4)
	m.face = Vector2(w.node.position.x, w.node.position.z)
	get_tree().create_timer(3.4).timeout.connect(func():
		if not is_instance_valid(self) or m.with != w:
			return
		tell(m, c[1], "happy")
		m.body.play("nod" if randf() < 0.5 else "shrug", 1.2)
		w.body.play("nod", 1.5)
		w.t = 3.2
		m.do = "idle"
		m.t = 3.4
		m.with = null)


# ------------------------------------------------------------------ getting there
func _move(w: Dictionary, dt: float) -> void:
	var b: Node3D = w.node
	var body: StaffBody = w.body
	var at := Vector2(b.position.x, b.position.z)
	w.squeeze = maxf(0.0, float(w.get("squeeze", 0.0)) - dt)
	w.wait = maxf(0.0, float(w.get("wait", 0.0)) - dt)
	var face = w.face
	var v := 0.0
	w.near = float(w.get("near", 0.0)) + dt if w.d < 1.6 else 0.0        # polite, but nobody waits for ever
	var polite: bool = w.near < 5.0 and w.d < 1.5 and w.aware > 0.4 and w.follow <= 0.0 and not w.do in ["dodge", "guide", "party", "held", "chat"]
	if not w.path.is_empty() and w.wait <= 0.0 and not polite:
		var to: Vector2 = (w.path[0] as Vector2) - at
		if to.length() < 0.14:
			w.path.pop_front()
			w.stuck = 0.0
		else:
			var want: float = float(w.d_speed) * float(w.get("quick", 1.0)) * (2.4 if w.do == "dodge" else 1.0)
			if w.path.size() == 1:
				want = minf(want, 0.25 + to.length() * 2.2)        # slow down before you arrive, not at the wall
			v = move_toward(w.speed, want, dt * 3.4)
			var step := to.normalized() * minf(v * dt, to.length())
			var p2 := at + step
			for o in team:                                     # keep out of each other's way
				if o != w:
					var g := p2 - Vector2(o.node.position.x, o.node.position.z)
					if g.length() < 0.62 and g.length() > 0.01:
						p2 += (g.normalized() + Vector2(g.y, -g.x).normalized() * 0.8) * dt * 1.1
			if w.get("squeeze", 0.0) > 0.0 or room(p2, 0.26) or not room(at, 0.26):      # (somebody squeezed into a corner may always walk out)
				b.position.x = p2.x
				b.position.z = p2.y
				w.stuck = 0.0 if p2.distance_to(at) > v * dt * 0.3 else w.stuck + dt
			else:
				w.stuck += dt
			if w.stuck > 1.2:                                # think again
				w.stuck = 0.0
				w.squeeze = 0.8                               # chairs move a little when you squeeze past them
			face = at + to
	w.speed = v
	if polite or w.do in ["react", "come", "serve_you"]:
		if w.d < 6.0:
			face = Vector2(_pp.x, _pp.z)
	if w.follow > 0.0 and w.path.is_empty():
		face = Vector2(_pp.x, _pp.z)
	if face != null and not (body.act == "dance"):
		var f: Vector2 = (face as Vector2) - Vector2(b.position.x, b.position.z)
		if f.length() > 0.05:
			var aim := atan2(-f.x, -f.y)
			var off := wrapf(aim - b.rotation.y, -PI, PI)
			# the head turns first; the body follows only when it is really needed
			if v > 0.05 or absf(off) > (0.5 if not body.one else 0.2) or w.get("turning", false):
				w.turning = absf(off) > 0.12
				b.rotation.y += clampf(off, -1.0, 1.0) * (1.0 - exp(-(7.5 if v > 0.05 else 4.5) * dt))
	body.speed = v


func _show(w: Dictionary, dt: float, _pl: Vector3, here: bool) -> void:
	var body: StaffBody = w.body
	w.mood_t -= dt
	if w.mood_t <= 0.0:
		body.mood = "sleepy" if w.energy < 0.12 else "neutral"
	var P: Node3D = main.player
	body.look = null
	if w.has("glance") and w.glance != null:
		w.glance[1] -= dt
		body.look = w.glance[0].body.head_pos()
		if w.glance[1] <= 0.0:
			w.glance = null
	elif w.with != null and is_instance_valid(w.with.node):
		body.look = w.with.body.head_pos()
	elif here and w.aware > 0.3 and w.d < (7.0 if body.act == "" else 3.2):
		body.look = P.global_position + Vector3.UP * 1.25
	elif w.face != null and w.path.is_empty():
		body.look = to_global(Vector3(w.face.x, 1.0, w.face.y))
	if w.say_t > 0.0:
		w.say_t -= dt
		if w.say_t <= 0.0:
			w.say.visible = false
			w.tag.visible = true
	if w.sp == "mutiko":
		body.bloom = lerpf(body.bloom, 1.0 if here and w.d < 4.0 else 0.25, 1.0 - exp(-2.2 * dt))
	if w.sp == "swatcha" and w.get("spin", 0.0) > 0.0:
		w.spin -= dt
		body.spin += dt * 7.0 * minf(1.0, w.spin)
	# hello, once per visit, and only when they have noticed you
	if here and not w.greet and w.d < 3.0 and w.aware > 0.6 and w.say_t <= 0.0 and w.do in ["work", "idle", "going"]:
		w.greet = true
		body.play("wave" if randf() < 0.7 else "nod", 1.7)
		w.t = maxf(w.t, 1.8)
		tell(w, w.d_hi[randi() % w.d_hi.size()], "happy")
	# far away or behind you they think less often, nobody can tell
	w.acc = float(w.get("acc", 0.0)) + dt
	var cam := get_viewport().get_camera_3d()
	var gap := 0.0
	if cam:
		var cd: Vector3 = w.node.global_position - cam.global_position
		if cd.length() > 4.0 and cd.dot(-cam.global_transform.basis.z) < 0.0:
			gap = 0.12
		elif cd.length() > 16.0:
			gap = 0.05
	if w.acc >= gap:
		body.tick(w.acc)
		w.acc = 0.0


# ------------------------------------------------------------------ talking
func feel(w: Dictionary, mood: String, secs: float) -> void:
	w.body.mood = mood
	w.mood_t = secs


func tell(w: Dictionary, text: String, mood := "neutral", quiet := 1.0) -> void:
	if text == "":
		return
	w.say.text = text
	w.say.visible = true
	w.say_t = 2.0 + text.length() * 0.055
	w.body.talk(clampf(text.length() * 0.05, 0.6, 5.0))
	if mood in ["happy", "angry"]:
		feel(w, mood, w.say_t)
	if main.get("voices") and w.d < 9.0 * quiet:
		main.voices.speak(w.node, text, w.sp, "m" if w.k != 1 else "f", "%s%d" % [w.sp, w.k], mood)


func memory(sp: String) -> Dictionary:
	if not _mem.get(sp) is Dictionary:
		_mem[sp] = {"v": 0, "day": 0, "done": {}}
	return _mem[sp]


## Something they do for you once a day
func _today(sp: String, what: String) -> bool:
	var m := memory(sp)
	if not m.get("done") is Dictionary:
		m.done = {}
	if int(m.done.get(what, 0)) == GameData.today():
		return false
	m.done[what] = GameData.today()
	GameData.write_save(SAVE, _mem)
	return true


func _welcome() -> void:
	_greeted = true
	var lead: Dictionary = {} if team.is_empty() else team[0]
	for sp in StaffData.ON[n]:
		var m := memory(sp)
		m.v = int(m.get("v", 0)) + 1
		m.day = GameData.today()
	GameData.write_save(SAVE, _mem)
	if lead.is_empty():
		return
	lead.greet = true
	lead.aware = 1.0
	lead.do = "react"
	lead.t = 3.6
	lead.face = Vector2(_pp.x, _pp.z)
	var v := int(memory(lead.sp).v)
	var line: String = lead.d_hi[v % lead.d_hi.size()]
	if v > 1 and randf() < 0.6:
		line = lead.d_again
		line = line % ([v, v] if line.count("%d") == 2 else [v])
	lead.body.play("ring" if lead.sp == "mwaisi" else ("flex" if lead.sp == "makamo" else ("drum" if lead.sp == "ngomo" else "wave")), 2.6)
	tell(lead, line, "happy")


## What a person with eyes would say to you right now
func _notice(w: Dictionary) -> String:
	var vit = main.get("vitals")
	if vit:
		if vit.health < 45.0:
			return "You're hurt! Steemo on 22 can fix that. Lift. Now."
		if vit.hunger < 35.0:
			return "I can hear your stomach from here. Canteen is floor 2, Nshima House is 16."
	var h: float = main.hour
	if h >= 22.0 or h < 5.0:
		return "It's late. Even the lift is yawning."
	if n == 0:
		return "Lost? The lift is behind the wall. 25 floors, all of them strange."
	return ["Can I help, or are you admiring the ceiling?", "You've gone very quiet. Everything okay?", "Looking for something? I know everybody here."][randi() % 3]


# ------------------------------------------------------------------ press E
func best(p: Vector3) -> Dictionary:
	var b := {}
	for w in team:
		var d: float = p.distance_to(w.node.global_position)
		if d < 2.1 and (b.is_empty() or d < b.d):
			b = {"d": d, "w": w}
	if b.is_empty():
		return {}
	var w: Dictionary = b.w
	return {"d": b.d, "name": "%s · %s" % [w.name, w.d_job], "actions": [{"label": "Talk", "run": talk_to.bind(w)}, {"label": w.d_service, "run": service.bind(w)}]}


func _attend(w: Dictionary, secs := 6.0) -> void:
	w.do = "serve_you"
	w.t = secs
	w.path = []
	w.aware = 1.0
	w.with = null
	w.body.stop()


func talk_to(w: Dictionary) -> void:
	_attend(w, 14.0)
	var h: Node = main.hud
	var go := func(f: Callable): return func():
		h.close_panel()
		f.call()
	var items := [
		{"label": w.d_service, "action": go.call(service.bind(w))},
		{"label": "How's it going?", "action": go.call(how.bind(w))},
		{"label": "Who works where?", "action": go.call(directory.bind(w))},
		{"label": "Show me a trick", "action": go.call(trick.bind(w))}]
	if w.follow > 0.0:
		items.append({"label": "Back to work", "action": go.call(func():
			w.follow = 0.01)})
	else:
		items.append({"label": "Walk with me", "action": go.call(func():
			w.follow = 60.0
			w.do = "idle"
			tell(w, "On a break! Lead the way.", "happy"))})
	h.open_panel("%s · %s" % [w.name, w.d_job], items, 2)


func how(w: Dictionary) -> void:
	_attend(w)
	var h: float = main.hour
	var a: Array = []
	if event != "":
		a.append(event)
	if w.energy < 0.35:
		a.append("Tired. I've been on my feet since six." if not w.body.fly else "Tired. And I don't even have feet.")
	elif h < 10.0:
		a.append("Good morning! Ask me again after coffee.")
	elif h > 18.0:
		a.append("Long day. The good kind.")
	else:
		a.append("Can't complain. I tried, nobody listened.")
	var mates := team.filter(func(o): return o != w)
	if not mates.is_empty():
		var o: Dictionary = mates[randi() % mates.size()]
		a.append({"work": "%s is actually working over there. Look." % o.name, "rest": "%s is asleep. Don't tell Bosso." % o.name,
			"chat": "%s talks more than the radio." % o.name}.get(o.do, "%s says hi, by the way." % o.name))
	var v := int(memory(w.sp).v)
	if v > 3:
		a.append("You've been here %d times. At this point, get a badge." % v)
	w.body.play("shrug", 1.2)
	tell(w, " ".join(a.slice(0, 2)), "happy" if w.energy > 0.35 else "sad")


func directory(w: Dictionary) -> void:
	_attend(w, 20.0)
	var items := []
	for f in StaffData.ON:
		var d: Dictionary = StaffData.WHO[StaffData.ON[f][0]]
		items.append({"label": "%s  %s" % ["G" if f == 0 else ("R" if f == 25 else str(f)), d.names[0]], "tip": "%s, %s" % [fit.title(f), d.job], "current": f == n, "action": func():
			main.hud.close_panel()
			var hint: String = "%s is the %s on %s, floor %s." % [d.names[0], String(d.job).to_lower(), fit.title(f), "R" if f == 25 else str(f)]
			tell(w, hint + (" Follow me to the lift!" if known() else ""), "happy")
			w.dest = f
			w.do = "guide"
			w.quick = 1.25
			w.t = 1.0
			w.path = way(Vector2(w.node.position.x, w.node.position.z), Vector2(1.6, 3.6))})
	main.hud.open_panel("Who works where?", items, 4)


func trick(w: Dictionary) -> void:
	_attend(w, 5.0)
	var t: String = {"mwaisi": "ring", "makamo": "flex", "ngomo": "drum", "nonos": "measure", "steemo": "massage", "tabomo": "read", "mutiko": "water",
		"nodi": "nod", "bosso": "angry", "smudja": "paint", "swatcha": "dance", "smoovi": "bow", "bwalli": "bow", "popoko": "bow"}.get(w.sp, "dance")
	w.body.play(t, 4.4)
	w.spin = 4.0
	tell(w, ["Watch closely.", "I've been practising.", "Don't try this at home."][randi() % 3], "happy")


# ------------------------------------------------------------------ the one useful thing each of them does
func _pay(k: int, why: String) -> bool:
	if k <= 0 or main.game.inv.spend(k, why):
		return true
	return false


func _feed(w: Dictionary, price: int, fill: float, heal: float, what: String, free_line: String) -> void:
	var first := _today(w.sp, "free")
	if not first and not _pay(price, what):
		tell(w, "That's K%d, and your pocket says no. Come back tomorrow, the first one's free." % price, "sad")
		w.body.play("shrug", 1.2)
		return
	w.body.play("serve", 1.9)
	served += 1
	if main.get("vitals"):
		main.vitals.eat(fill, heal)
	tell(w, free_line if first else "K%d, thank you! %s" % [price, ["Eat slowly.", "Seconds are allowed.", "Tell your friends."][randi() % 3]], "happy")
	main.hud.toast("%s · %s" % [what, "on the house" if first else "K%d" % price], 2.6)


func service(w: Dictionary) -> void:
	_attend(w, 7.0)
	var pick := func(a: Array): return a[randi() % a.size()]
	var inv = main.game.inv
	match String(w.sp):
		"mwaisi":
			directory(w)
		"tabbo", "fundi":
			_quiz(w)
		"chikando":
			_feed(w, 20, 45.0, 8.0, "Canteen plate", "First plate of the day is on the house. Don't tell Kwachi.")
		"nshimi":
			_feed(w, 35, 80.0, 15.0, "Nshima and ifisashi", "Your first today is mine to give. Eat with your hands, like a person.")
		"bwalli":
			_feed(w, 10, 18.0, 4.0, "A taste of relish", "One spoon. From the BOWL. Not from me.")
		"smoovi":
			_feed(w, 5, 10.0, 3.0, "The biscuit", "For you? Always. We only have the one. Every day.")
		"chungu":
			_feed(w, 25, 22.0, 6.0, "Kopala Sunset (no alcohol)", "Mango, baobab and a secret. The secret is more mango.")
		"steemo":
			if _pay(50, "Massage"):
				w.body.play("massage", 5.0)
				if main.get("vitals"):
					main.vitals.eat(0.0, 100.0)
				tell(w, "Breathe in. Breathe out. That was K50.", "happy")
				main.hud.toast("Massage · K50 · good as new", 2.8)
			else:
				tell(w, "It's K50. Breathing is free, though. Try that.", "neutral")
		"makamo":
			w.body.play("lift", 8.0)
			w.t = 9.0
			var m := memory("makamo")
			m.sets = int(m.get("sets", 0)) + 1
			GameData.write_save(SAVE, _mem)
			tell(w, "With me! One! Two! Set number %d in the book! %s" % [m.sets, pick.call(["Knees!", "Breathe!", "Why are you smiling?!"])], "shout")
			if main.get("vitals"):
				main.vitals.eat(-6.0 if main.vitals.hunger > 20.0 else 0.0, 12.0)
			main.hud.toast("Set %d done · fitter, and a bit hungrier" % m.sets, 2.8)
		"kwachi":
			var k: int = inv.balance()
			w.body.play("think", 2.0)
			tell(w, "You have K%d. Earned K%d, spent K%d. %s" % [k, inv.stats.earned, inv.stats.spent, "Stop buying snacks." if inv.stats.spent > inv.stats.earned * 0.7 else ("Respectable." if k > 200 else "We need to talk.")], "neutral")
			if _today("kwachi", "coin"):
				inv.add_money(15, "Kwachi's interest")
				main.hud.toast("Interest for today: +K15", 2.8)
		"bosso":
			w.body.play("angry", 2.6)
			if not _today("bosso", "raise"):
				tell(w, "You asked TODAY already. The answer got bigger. NO.", "angry")
			elif randf() < 0.25:
				inv.add_money(60, "A raise")
				tell(w, "...fine. SIXTY kwacha. Tell anyone and I'll deny it.", "neutral")
				main.hud.toast("A raise from Bosso: +K60", 3.2)
				event = "Bosso gave somebody a raise. I'm not joking."
			else:
				tell(w, pick.call(["A raise? You don't even WORK here.", "I'll raise my voice. How's that?", "Denied. Next. Why are you still here."]), "angry")
		"smudja":
			w.body.play("point", 3.0)
			tell(w, pick.call(StaffData.PAINTINGS), "neutral")
		"polyko":
			w.body.play("think", 2.0)
			tell(w, pick.call(GameData.D.town_facts), "happy")
		"glitchi":
			w.body.play("think", 2.2)
			var g: Dictionary = main.game.nearest_unfound(main.player.global_position.x, main.player.global_position.z)
			if g.is_empty():
				tell(w, "You have found every place I know. I am 98% impressed.", "happy")
			else:
				var pp: Vector3 = main.player.global_position
				tell(w, "You haven't been to %s. It's %s of here, about %d metres. I'm 98%% sure." % [g.name, GameData.compass(pp.x, pp.z, float(g.x), float(g.z)), int(GameData.metres(pp.x, pp.z, float(g.x), float(g.z)))], "happy")
		"tabomo":
			w.body.play("read", 7.0)
			tell(w, pick.call(StaffData.STORIES), "shy")
		"nodi":
			w.body.play("nod", 2.4)
			tell(w, pick.call(StaffData.ORACLE), "neutral")
		"swatcha":
			w.spin = 3.0
			w.body.play("think", 2.4)
			var day := GameData.today()
			tell(w, "Today you're " + StaffData.COLOURS[(day + GameData.fnv(main.game.player_name())) % StaffData.COLOURS.size()], "happy")
		"bugzi":
			w.body.play("inspect", 3.2)
			var fps := int(Engine.get_frames_per_second())
			tell(w, "I count %d frames a second. %s" % [fps, "Smooth! Suspiciously smooth." if fps >= 40 else ("Playable. I've seen worse. I AM worse." if fps >= 18 else "Oof. Settings, then a lower quality. Doctor's orders.")], "happy" if fps >= 18 else "sad")
		"popoko":
			w.body.play("bow", 1.6)
			tell(w, "Now showing: Kopala, the whole city, in pictures. Critics said '%s'" % pick.call(["I was there!", "Long, but tall.", "The mountain steals every scene."]), "happy")
		"mutiko":
			w.body.play("bow", 1.6)
			if _today("mutiko", "flower") and inv.add("flowers", 1) > 0:
				tell(w, "Here. She chose you. Give her to somebody you love.", "love")
				main.hud.toast("Bunch of flowers · in your bag", 3.0)
			else:
				tell(w, "One a day, or the garden sulks. Come tomorrow.", "shy")
		"ngomo":
			w.body.play("drum", 11.0)
			w.t = 11.5
			party = 10.5
			tell(w, "EVERYBODY! One! Two! There's three!", "shout")
			event = "Ngomo made the whole floor dance again."
		"nonos":
			w.body.play("measure", 4.0)
			var hgt: float = main.player.character.height if main.player.character else 1.4
			tell(w, "%d centimetres! No, %d! ...write %d!" % [int(hgt * 100) + 40, int(hgt * 100) - 9, int(hgt * 100)], "happy")
		"sabu":
			w.body.play("wave", 2.6)
			if _today("sabu", "feed"):
				inv.add_money(10, "Fed the fish")
				tell(w, "Gently... look at Banana go! Here, helper's pay.", "happy")
				main.hud.toast("Helped feed the fish: +K10", 2.8)
			else:
				tell(w, "They're full! Banana says she isn't. Banana lies.", "happy")
		"mwela":
			w.body.play("cheer", 2.4)
			var wd: Vector2 = main.weather.wind_dir if main.get("weather") else Vector2(1, 0)
			var wi: float = main.weather.wind if main.get("weather") else 0.2
			tell(w, "It's blowing %s. %s" % [GameData.compass(0, 0, wd.x * 50.0, wd.y * 50.0), "Barely a tickle." if wi < 0.25 else ("Perfect kite weather!" if wi < 0.6 else "HOLD ON TO SOMETHING!")], "happy")
		"dubbu":
			_dice(w)


func _quiz(w: Dictionary) -> void:
	var bank: Array = StaffData.QUIZ[w.sp]
	var q: Array = bank[randi() % bank.size()]
	w.t = 40.0
	w.body.play("think", 0.0)
	tell(w, q[0], "neutral")
	var a: Array = [q[1], q[2], q[3]]
	a.shuffle()
	main.hud.open_panel(q[0], a.map(func(x): return {"label": x, "action": func():
		main.hud.close_panel()
		w.t = 4.0
		if x == q[1]:
			w.body.play("cheer", 2.0)
			var pay := _today(w.sp, "quiz")
			tell(w, "Correct! " + ("K20 for that brain." if pay else "You already got paid today, genius."), "happy")
			if pay:
				main.game.inv.add_money(20, "Quiz")
				main.hud.toast("Right answer: +K20", 2.6)
		else:
			w.body.play("shake", 1.6)
			tell(w, "No. It's %s. Write it down." % q[1], "sad")}), 1)


## Dubbu's game: rock, paper, scissors, but he watches what you like to throw (he remembers it) and plays against that.
func _dice(w: Dictionary) -> void:
	w.t = 40.0
	tell(w, "Rock, paper, scissors! Winner gets K10!", "shout")
	var names := ["Rock", "Paper", "Scissors"]
	main.hud.open_panel("Beat %s" % w.name, [0, 1, 2].map(func(me): return {"label": names[me], "action": func():
		main.hud.close_panel()
		w.t = 5.0
		var m := memory("dubbu")
		var h: Array = m.get("throws", [0, 0, 0])
		var fav := 0
		for i in 3:
			if int(h[i]) > int(h[fav]):
				fav = i
		var his := (fav + 1) % 3 if randf() < 0.45 else randi() % 3
		h[me] = int(h[me]) + 1
		m.throws = h
		var r := posmod(me - his, 3)
		if r == 0:
			w.body.play("shrug", 1.2)
			tell(w, "%s too? Stop reading my mind!" % names[his], "neutral")
		elif r == 1:
			w.body.play("shake", 1.8)
			var pay := int(m.get("won_day", 0)) != GameData.today() or int(m.get("wins", 0)) < 3
			m.wins = 1 if int(m.get("won_day", 0)) != GameData.today() else int(m.get("wins", 0)) + 1
			m.won_day = GameData.today()
			tell(w, "%s?! You WIN. The floor was slippery." % names[his], "sad")
			if pay:
				main.game.inv.add_money(10, "Beat Dubbu")
				main.hud.toast("You beat Dubbu: +K10", 2.6)
		else:
			w.body.play("cheer", 2.6)
			tell(w, "%s! I win! You like %s, I can tell!" % [names[his], names[fav].to_lower()], "happy")
		GameData.write_save(SAVE, _mem)}), 3)
