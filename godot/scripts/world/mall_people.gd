extends Node3D
## THE PEOPLE OF RIVERDALE MALL (2026-12-26). A cashier at every till of the floor you are on, a guard at the doors, a cleaner, an usher,
## Father Christmas while it is Christmas, and shoppers who really shop: in through the doors, along the shelves, into the queue, out
## with a bag, up the escalators, to the food court, and home. They follow the mall's own grid (mall.gd way_all), no physics.

const BAGS := [Color("e63946"), Color("ffb703"), Color("2a9d8f"), Color("f4acb7"), Color("3a86ff"), Color("f1faee")]
const NEAR := 26.0

var M: Node3D
var main: Node
var staff: Array = []
var shoppers: Array = []
var talks := 0                         # tests
var paid := 0
var rides := 0
var _lv := -2
var _rng := RandomNumberGenerator.new()
var _pool: Array = []
var _staff_of := [[], [], []]


func setup(m: Node3D) -> void:
	M = m
	main = m.main
	name = "People"
	_rng.randomize()
	var used := ["penguin", "bunny", String(Settings.character)]
	for s in M.shops:
		used.append_array(s.staff)
	_pool = ChilozCharacter.roster().keys().filter(func(i): return not used.has(i))
	_pool.append_array(["penguin-m-01", "bunny-f-04", "penguin-m-04", "bunny-m-04", "penguin-f-10", "bunny-m-11", "penguin-m-06", "bunny-m-07", "penguin-f-09", "bunny-f-09", "penguin-m-12", "bunny-m-12"])
	_floor(maxi(0, M.lv_now))
	var n := 20 if int(Settings.residents) >= 20 else (10 if int(Settings.residents) >= 12 else 5)
	if not Settings.mall_people:
		n = 0
	for i in n:
		var w := _add(_pool[_rng.randi() % _pool.size()], "", Vector3.ZERO, 0.0, {}, 20.0)
		w.lv = i % 3 if i >= 6 else 0
		w.bags = 0
		w.pace = _rng.randf_range(0.85, 1.3)
		shoppers.append(w)
		var q: Vector2 = [Vector2(-20, 18), Vector2(20, 18), Vector2(-20, -17.5), Vector2(20, -17.5), Vector2(-31, 0), Vector2(31, 2), Vector2(0, 18)][_rng.randi() % 7] + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-1, 1))
		(w.node as Node3D).position = M.W(q.x, q.y, w.lv)
		_plan(w)


func _exit_tree() -> void:
	for w in shoppers:
		_leave_seat(w)


func _add(id: String, job: String, at: Vector3, yaw: float, def: Dictionary, rig := 18.0) -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	n.position = at
	n.rotation.y = yaw
	var c := ChilozCharacter.new()
	n.add_child(c)
	c.setup(id, false, rig, 55.0)
	var mk := func(size: int, y: float, col: Color) -> Label3D:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = size
		l.pixel_size = 0.0037
		l.outline_size = 11
		l.modulate = col
		l.position.y = c.height + y
		n.add_child(l)
		return l
	var tag: Label3D = mk.call(38, 0.28, Color(1.0, 0.86, 0.5) if job != "" else Color(1, 1, 1, 0.85))
	tag.text = String(c.info.name) + ((" · " + job) if job != "" else "")
	tag.visibility_range_end = 9.0
	var say: Label3D = mk.call(44, 0.5, Color(1.0, 0.95, 0.72))
	say.width = 900
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	say.offset = Vector2(0, 30)
	say.visible = false
	say.visibility_range_end = 20.0
	var w := {"node": n, "char": c, "say": say, "say_t": 0.0, "info": c.info, "def": def, "job": job, "home": at, "face": yaw, "path": [], "wait": 0.0, "look": null, "do": "", "talk": 0.0, "i": 0, "met": false, "greeted": false, "speed": 0.0, "seat": null, "stuck": 0.0}
	if main.crowd:
		main.crowd.register(n, 0.28, c.height, true, false)
	return w


## the staff of the floor you are on; of the others only those in the open
func _floor(lv: int) -> void:
	if lv == _lv:
		return
	_lv = lv
	for i in 3:
		for w in _staff_of[i]:
			(w.node as Node3D).visible = i == lv or not (w.def.get("shop", {}) as Dictionary).has("rect")     # food court and kiosks: seen from above
			(w.node as Node3D).process_mode = Node.PROCESS_MODE_INHERIT if i == lv else Node.PROCESS_MODE_DISABLED
	if _staff_of[lv].is_empty():
		var L: Array = _staff_of[lv]
		for s in M.shops:
			if s.lv == lv:
				for i in mini(s.posts.size(), s.staff.size()):
					L.append(_add(s.staff[i], s.job, s.posts[i][0], s.posts[i][1], {"shop": s, "lines": s.lines, "counter": true}))
		var D: Dictionary = M.data
		if lv == 0:
			L.append(_add("bunny-m-07", "Security", M.W(7.0, 33.6, 0), M.yaw_of(Vector2(-1, 0.3)), {"lines": D.guard}))
			if M.xmas():
				L.append(_add("penguin-m-06", "Father Christmas", M.W(0, 7.2, 0), M.yaw_of(Vector2(0, 1)), {"lines": D.santa, "do": "gift", "label": "Tell him your wish"}))
				_red_hat(L.back())
			var cl := _add("penguin-f-10", "Cleaner", M.W(-20, -18, 0), 0.0, {"lines": D.cleaner, "walks": true})
			cl.lv = 0
			_mop(cl)
			L.append(cl)
		if lv == 2:
			L.append(_add("bunny-m-12", "Usher", M.W(5.2, -24.95, 2), M.yaw_of(Vector2(0, 1)), {"lines": D.usher, "do": "ticket", "label": "Cinema ticket · K25", "counter": true}))
			L.append(_add("bunny-m-04", "Fun Zone", M._r2(M.W(27.0, 23.9, 2)), M.yaw_of(Vector2(0, -1)), {"lines": D.arcade}))
	staff = _staff_of[lv]


func _red_hat(w: Dictionary) -> void:
	var c: ChilozCharacter = w.char
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.8, 0.08, 0.1)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.97, 0.97, 0.95)
	for b in [[0.24, 0.24, 0.09, 0.0, white], [0.21, 0.03, 0.4, 0.22, red], [0.07, 0.07, 0.1, 0.43, white]]:
		var m := MeshInstance3D.new()
		var y := CylinderMesh.new()
		y.bottom_radius = b[0]
		y.top_radius = b[1]
		y.height = b[2]
		m.mesh = y
		m.material_override = b[4]
		m.position = Vector3(0, c.height - 0.06 + b[3], 0)
		w.node.add_child(m)


func _mop(w: Dictionary) -> void:
	for b in [[Vector3(0.03, 1.2, 0.03), Vector3(0.3, 0.62, -0.42), Color("b98a5a")], [Vector3(0.34, 0.09, 0.16), Vector3(0.3, 0.05, -0.42), Color("d8dde2")]]:
		var m := MeshInstance3D.new()
		var x := BoxMesh.new()
		x.size = b[0]
		m.mesh = x
		var mat := StandardMaterial3D.new()
		mat.albedo_color = b[2]
		m.material_override = mat
		m.position = b[1]
		w.node.add_child(m)


func _bag(w: Dictionary) -> void:
	if w.bags >= 3:
		return
	var m := MeshInstance3D.new()
	var x := BoxMesh.new()
	x.size = Vector3(0.12, 0.3, 0.24)
	m.mesh = x
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BAGS[_rng.randi() % BAGS.size()]
	m.material_override = mat
	var s := -1.0 if w.bags % 2 == 0 else 1.0
	m.position = Vector3(s * (0.42 + 0.13 * (w.bags / 2)), 0.36, 0.0)
	m.visibility_range_end = 30.0
	w.node.add_child(m)
	w.bags += 1


# ------------------------------------------------------------------ what a shopper does next
func _leave_seat(w: Dictionary) -> void:
	if w.seat != null:
		if w.seat.by == w.node:
			w.seat.by = null
		w.seat = null


func _plan(w: Dictionary) -> void:
	var at: Vector2 = M.L((w.node as Node3D).position)
	var from := at
	if w.seat != null:
		_leave_seat(w)
	var lv: int = w.lv
	var r := _rng.randf()
	if w.do == "browse" and _rng.randf() < 0.75:            # chosen something: to the till
		var s: Dictionary = w.shop
		_walk(w, lv, from, s.lv, M.L(s.buy) + Vector2(_rng.randf_range(-0.5, 0.5), 0), "pay")
		w.look = s.posts[0][0]
		return
	if w.do == "pay":
		_bag(w)
	if w.bags >= 3 and lv == 0 and r < 0.6:                  # shopped enough: home, and somebody new walks in
		_walk(w, lv, from, 0, Vector2([-4.0, 4.0][_rng.randi() % 2], 45.0), "home")
		return
	if r < 0.17:
		var free: Array = M.seats.filter(func(s): return s.by == null and s.kind in (["food"] if _rng.randf() < 0.65 else ["bench"]) and (s.pos as Vector3).distance_to(main.player.global_position) > 1.5)
		if not free.is_empty():
			var s: Dictionary = free[_rng.randi() % free.size()]
			s.by = w.node
			w.seat = s
			_walk(w, lv, from, s.lv, M.L(s.pos), "sit")
			return
	var open: Array = M.shops
	if _rng.randf() < 0.62 and M.lv_now >= 0:                 # most stay on your floor
		open = open.filter(func(s): return s.lv == M.lv_now)
	var s: Dictionary = open[_rng.randi() % open.size()]
	w.shop = s
	if s.has("rect"):
		_walk(w, lv, from, s.lv, M.browse_spot(s, _rng), "browse")
		w.look = null
	else:
		_walk(w, lv, from, s.lv, M.L(s.buy) + Vector2(_rng.randf_range(-0.7, 0.7), 0), "pay")
		w.look = s.posts[0][0]


func _walk(w: Dictionary, lv: int, from: Vector2, lv2: int, to: Vector2, what: String) -> void:
	w.path = M.way_all(lv, from, lv2, to)
	w.do = what
	if w.path.is_empty():
		w.do = ""
		w.wait = 3.0


func _arrive(w: Dictionary) -> void:
	match w.do:
		"browse":
			w.wait = _rng.randf_range(4.0, 11.0)
		"pay":
			w.wait = _rng.randf_range(3.0, 6.0)
			paid += 1
			var c := _cashier_of(w.shop)
			if not c.is_empty() and _close(w):
				(c.char as ChilozCharacter).wave(1.4)
		"sit":
			w.wait = _rng.randf_range(16.0, 40.0)
		"home":
			var p := (w.node as Node3D).position                # out of the door: come back as somebody else, if you are not looking
			if p.distance_to(main.player.global_position) > 14.0:
				w.wait = 0.5
				for k in w.node.get_children():
					if k is MeshInstance3D:
						k.queue_free()
				w.bags = 0
				(w.char as ChilozCharacter).setup(_pool[_rng.randi() % _pool.size()], false, 20.0, 55.0)
				w.info = w.char.info
			else:
				w.wait = 5.0
		_:
			w.wait = 2.0


func _cashier_of(s: Dictionary) -> Dictionary:
	for w in staff:
		if w.def.has("shop") and w.def.shop == s:
			return w
	return {}


func _close(w: Dictionary) -> bool:
	return (w.node as Node3D).position.distance_to(main.player.global_position) < 14.0


# ------------------------------------------------------------------ living
func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	if M.lv_now >= 0:
		_floor(M.lv_now)
	var pl: Vector3 = main.player.global_position
	for w in staff:
		if not w.def.has("walks"):
			_stand(w, pl, dt)
		else:
			_shopper(w, pl, dt)
	for w in shoppers:
		_shopper(w, pl, dt)


func _tick_say(w: Dictionary, dt: float) -> void:
	if w.say_t > 0.0:
		w.say_t -= dt
		if w.say_t <= 0.0:
			(w.say as Label3D).visible = false


func _stand(w: Dictionary, pl: Vector3, dt: float) -> void:
	_tick_say(w, dt)
	var n: Node3D = w.node
	var d := n.position.distance_to(pl)
	if d > 40.0:
		return
	w.talk = maxf(0.0, w.talk - dt)
	if d < 5.5:
		_face(n, pl, dt)
		if not w.greeted and d < 4.6 and w.say_t <= 0.0:
			w.greeted = true
			(w.char as ChilozCharacter).wave(1.6)
			_say(w, ["Muli shani!", "Mwaiseni!", "Welcome, welcome!", "Yes, boss?", "Come in, come in!"][_rng.randi() % 5], 2.4)
	else:
		n.rotation.y = lerp_angle(n.rotation.y, float(w.face), 1.0 - exp(-3.0 * dt))
		if d > 14.0:
			w.greeted = false
	(w.char as ChilozCharacter).animate(dt, 0.0)


func _shopper(w: Dictionary, pl: Vector3, dt: float) -> void:
	_tick_say(w, dt)
	var n: Node3D = w.node
	var c: ChilozCharacter = w.char
	var d := n.position.distance_to(pl)
	var sp := 0.0
	if w.talk > 0.0:
		w.talk -= dt
		if w.seat == null or w.do != "sit" or not w.path.is_empty():
			_face(n, pl, dt)
	elif not w.path.is_empty():
		var step: Array = w.path[0]
		var to: Vector3 = step[0] - n.position
		if step[1]:                                             # on the escalator: it carries you
			n.position += to.normalized() * minf(1.0 * dt, to.length())
		else:
			sp = 1.15 * float(w.get("pace", 0.8))
			var flat := Vector3(to.x, 0, to.z)
			if flat.length() > 0.05 and d < 1.0 and flat.normalized().dot((pl - n.position).normalized()) > 0.6:
				w.stuck += dt
				if w.stuck < 1.6:
					sp = 0.0                                      # after you... no, after you... fine
			else:
				w.stuck = 0.0
			n.position += to.normalized() * minf(sp * dt, to.length())
		if to.length() < 0.12:
			if step[1] and w.path.size() > 1 and not w.path[1][1]:
				rides += 1
			w.path.pop_front()
			w.lv = _level(n.position)
			if w.path.is_empty():
				_arrive(w)
		if Vector2(to.x, to.z).length() > 0.03:
			_face(n, step[0], dt)
	else:
		w.wait -= dt
		if w.do == "sit" and w.seat != null:
			var s: Dictionary = w.seat
			n.position = n.position.lerp(s.pos + Vector3(0, M.seat_up(c.bunny), 0), 1.0 - exp(-6.0 * dt))
			n.rotation.y = lerp_angle(n.rotation.y, float(s.yaw), 1.0 - exp(-7.0 * dt))
			c.gesture("drink" if s.kind == "food" and fmod(w.wait, 7.0) < 2.4 else "sit", 0.25)
		elif w.do == "pay" and w.look != null:
			_face(n, w.look, dt)
		if d < 8.0 and w.say_t <= 0.0 and _rng.randf() < dt * 0.05 and w.job == "":
			var L: Array = M.data.eating if w.do == "sit" else (M.data.queue if w.do == "pay" else M.data.chat)
			_say(w, L[_rng.randi() % L.size()], 4.0)
		if w.wait <= 0.0:
			if w.do == "sit" and w.seat != null:
				n.position = M.W(M.L(w.seat.pos).x, M.L(w.seat.pos).y, w.lv)
			if w.job != "":
				var q := Vector2(_rng.randf_range(-34, 34), _rng.randf_range(13, 19) * (1.0 if _rng.randf() < 0.5 else -1.0))
				_walk(w, 0, M.L(n.position), 0, q, "mop")
			else:
				_plan(w)
	# nobody may block an escalator or its landing: there you pass each other
	var a: Vector2 = M.L(n.position)
	var pass_by := absf(absf(a.x) - 24.0) < 2.2 and a.y > -11.5 and a.y < 18.5
	if pass_by != w.get("ghost", false):
		w.ghost = pass_by
		var body := n.get_node_or_null("CrowdBody") as CollisionObject3D
		if body:
			body.collision_layer = 0 if pass_by else Crowd.LAYER
	w.speed = lerpf(w.speed, sp, 1.0 - exp(-8.0 * dt))
	if d < 45.0:
		c.animate(dt, w.speed)


func _level(p: Vector3) -> int:
	var y: float = p.y - float(M.plan.y)
	return 0 if y < 2.6 else (1 if y < 7.6 else 2)


func _face(n: Node3D, at: Vector3, dt: float) -> void:
	var t := at - n.position
	if Vector2(t.x, t.z).length() > 0.05:
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-t.x, -t.z), 1.0 - exp(-7.0 * dt))


func _say(w: Dictionary, text: String, secs := 5.0, mood := "neutral") -> void:
	main.residents.speak(w, text, secs, mood)


## the shop's cashier says this (the till, the alarm)
func shout(s: Dictionary, text: String, mood := "neutral") -> void:
	var w := _cashier_of(s)
	if not w.is_empty():
		w.talk = 5.0
		if mood == "angry":
			(w.char as ChilozCharacter).gesture("argue", 3.5)
		elif mood == "happy":
			(w.char as ChilozCharacter).wave(1.6)
		_say(w, text, 5.0, mood)


# ------------------------------------------------------------------ press E
func best(p: Vector3) -> Dictionary:
	var who := {}
	var bd := 2.9
	var here: Dictionary = M.shop_at(p)                          # among shelves E is for the shelf, not for whoever squeezes past
	var shelves: bool = not here.is_empty() and not here.get("type", "") in ["mcd", "lion", "starbucks", "cafe"]
	for w in (staff if shelves else staff + shoppers):
		var n: Node3D = w.node
		if absf(n.position.y - p.y) > 1.6:
			continue
		var d := n.position.distance_to(p)
		if w.def.has("counter"):
			d -= 1.35                                               # across the counter
		elif w.job == "":
			d += 0.9                                                # shoppers only when you really mean them
		if d < bd:
			bd = d
			who = w
	if who.is_empty():
		return {}
	var acts := []
	var s: Dictionary = who.def.get("shop", {})
	if not s.is_empty():
		if not M.basket.is_empty() and M.basket_shop == s:
			acts.append({"label": "Pay K%d (%d thing%s)" % [M.basket_total(), M.basket_count(), "" if M.basket_count() == 1 else "s"], "run": func(): M.pay(s)})
			acts.append({"label": "Put everything back", "run": M.put_back})
		else:
			var cooks: bool = s.get("type", "") in ["mcd", "lion", "starbucks", "cafe"] or not s.has("rect")
			acts.append({"label": "Order" if cooks else "What do you have?", "run": func(): main.game.ui.open_shop_def(s.shop, s.name)})
			acts.append({"label": "Talk", "run": talk.bind(who)})
	else:
		acts.append({"label": "Talk", "run": talk.bind(who)})
		if who.def.get("do", "") == "ticket":
			acts.push_front({"label": who.def.label, "run": func(): M.cinema.buy(who)})
		elif who.def.get("do", "") == "gift":
			acts.append({"label": who.def.label, "run": _wish.bind(who)})
	return {"d": maxf(bd, 0.3), "name": (String(s.name) + " · " if not s.is_empty() else "") + String(who.info.name) + ((" · " + String(who.job)) if who.job != "" and s.is_empty() else ""), "actions": acts}


func talk(w: Dictionary) -> void:
	talks += 1
	w.talk = 5.0
	var L: Array = w.def.get("lines", M.data.eating if w.do == "sit" else M.data.chat)
	if w.seat == null:
		(w.char as ChilozCharacter).wave(1.1)
	_say(w, L[int(w.i) % L.size()], 6.0)
	w.i = int(w.i) + 1 if w.def.has("lines") else _rng.randi() % L.size()


func _wish(w: Dictionary) -> void:
	w.talk = 6.0
	if int(M._saved("wish", 0)) == GameData.today():
		_say(w, "One wish a day! I am Father Christmas, not a bank.", 5.0)
		return
	var id: String = ["teddy", "chocolate", "doll", "socks", "cookies"][_rng.randi() % 5]
	if main.game.inv.add(id, 1) < 1:
		_say(w, "Your bag is full. Even my sleigh has more room.", 5.0)
		return
	M._save_day("wish", GameData.today())
	(w.char as ChilozCharacter).gesture("cheer", 2.0)
	_say(w, "That is a big wish. I can do %s. Merry Christmas!" % String(GameData.item(id).name).to_lower(), 6.0, "happy")
	main.hud.toast("🎁 %s %s, from Father Christmas" % [GameData.icon(id), GameData.item(id).name], 4.0)
