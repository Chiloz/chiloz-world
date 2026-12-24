extends Node
## --stafftest (2026-12-24): the workers of JOKACHI TOWER. Every floor has its own people, they walk round the furniture, work,
## float where they have no legs, notice you, jump when you creep up, and their services do what they promise.
var main: Node
var passed := 0
var failed := 0
func ok(c: bool, t: String) -> void:
	if c: passed += 1
	else: failed += 1
	print("[stafftest] %s %s" % ["ok  " if c else "FAIL", t])
func frames(k: int) -> void:
	for i in k:
		await get_tree().physics_frame
func low(w: Dictionary) -> float:                              # the lowest bone above the floor
	var s: Skeleton3D = w.body.skel
	var y := 9999.0
	for i in s.get_bone_count():
		if s.get_bone_name(i) != "root":
			y = minf(y, (s.global_transform * s.get_bone_global_pose(i)).origin.y)
	return y - w.node.global_position.y
func run(m: Node) -> void:
	main = m
	var P: Node3D = m.player
	await frames(20)
	var T: Node = m.tower
	T.owner_access = true
	GameData.slot = "stafftest"
	DirAccess.remove_absolute("user://chiloz/stafftest/tower_staff.json")
	m.game.inv.k = 5000
	var kinds := {}
	for n in 26:
		if m._args.has("reflex") or (m._args.has("quick") and not n in ([int(m._args.floor)] if m._args.has("floor") else [0, 20, 21])):
			continue
		T.level = n
		T._want(n)
		await frames(3)
		if n == 0:                                                 # (the test starts out in the street: be inside first)
			P.teleport(T.at(0, [0, 0.3, 19.0]), PI, true)
			T.level = 0
		var F = T.fit
		var S = F.staff
		if n == 24:
			ok(S == null, "floor 24 stays theirs alone")
			continue
		P.teleport(T.at(n, T.meta.elevator.exit_spawn_local if n > 0 else [0, 0.3, 19.0]), PI, true)
		await frames(90)
		var told := 0
		for w in S.team:
			kinds[w.sp] = true
			told += int(w.say.visible)
		P.teleport(T.at(n, [0, 0.1, 1.0]), PI, true)
		var from: Array = S.team.map(func(w): return w.node.position)
		var far: Array = S.team.map(func(_w): return 0.0)
		var worked := 0
		var bad := 0
		var lowest := 9.0
		var twist := 0
		var clash := 0
		for i in 1500:
			await get_tree().physics_frame
			for k in S.team.size():
				var w: Dictionary = S.team[k]
				far[k] = maxf(far[k], w.node.position.distance_to(from[k]))
				if i % 10 == 0:
					worked += int(w.do == "work" or w.do == "guest" or w.do == "chat")
					var q := Vector2(w.node.position.x, w.node.position.z)
					bad += int(not S.room(q, 0.05))
					if w.body.fly: lowest = minf(lowest, low(w))
					for o in S.team:
						clash += int(o != w and o.node.position.distance_to(w.node.position) < 0.35)
					if not w.body.skel.get_bone_global_pose(w.body.bi.head).is_finite(): twist += 1
		var moved := far.filter(func(d): return d > 1.0).size()
		ok(S.known() and S.stations.size() > 3 and moved > 0 and (worked > 3 or S.team.size() == 1) and bad < 8 and twist == 0 and clash < 6 and told > 0,
			"%-3s %-20s %d %s, %d stations, %d moved, busy %d, in furniture %d, too close %d%s" % [T.label_of(n), F.title(n), S.team.size(), S.team[0].sp, S.stations.size(), moved, worked, bad, clash, "" if lowest > 8.0 else ", floats %.2f m up" % lowest])
		if S.team[0].body.fly:
			ok(lowest > 0.02, "%s never touches the floor" % S.team[0].name)
		# press E on the first one, and use what they offer
		var w: Dictionary = S.team[0]
		if n == 0:
			w.node.position = Vector3(F.at(20, 13).x, 0, F.at(20, 13).y)      # not right at the lift, that one has the word there
		P.teleport(w.node.global_position + Vector3(0, 0.05, 1.0), 0.0, true)
		await frames(5)
		var o: Dictionary = T.best(P.global_position)
		if not o.has("name"):
			print("   offer ", o, " d ", P.global_position.distance_to(w.node.global_position), " level ", T.level, " busy ", T.lift.busy)
		var before := [m.game.inv.balance(), m.vitals.health, m.vitals.hunger, m.game.inv.count("flowers")]
		ok(o.has("actions") and o.actions.size() == 2, "press E offers %s: %s" % [o.get("name", "?"), o.get("actions", [{}, {}])[1].get("label", "?")])
		m.vitals.health = 40.0
		m.vitals.hunger = 30.0
		w.say.visible = false
		S.service(w)
		await frames(20)
		var panel: bool = m.hud.panel_open()
		ok(w.say.visible or panel, "   and %s answers: %s" % [w.name, String(w.say.text).left(70) if not panel else "(a menu)"])
		if panel:
			(m.hud._choice_grid.get_children().filter(func(b): return not b.is_queued_for_deletion() and not b.disabled)[0] as Button).pressed.emit()
			await frames(10)
			ok(not m.hud.panel_open() and w.say.visible, "   the menu works: %s" % String(w.say.text).left(80))
		if w.sp in ["chikando", "nshimi", "smoovi", "chungu"]: ok(m.vitals.hunger > 35.0, "   you are fuller")
		if w.sp == "steemo": ok(m.vitals.health > 99.0 and m.game.inv.balance() == before[0] - 50, "   healed for K50")
		if w.sp == "mutiko": ok(m.game.inv.count("flowers") == before[3] + 1, "   a flower in the bag")
		S.talk_to(w)
		await frames(3)
		ok(m.hud.panel_open(), "   talk opens the card")
		m.hud.close_panel()
		S.how(w)
		S.trick(w)
		await frames(30)
	if not m._args.has("reflex"): ok(kinds.size() == ((1 if m._args.has("floor") else 3) if m._args.has("quick") else 26), "%d species at work" % kinds.size())
	# --- reflexes, on a jumpy one and on a calm one
	T.level = 7
	T._want(7)
	await frames(200)
	var S = T.fit.staff
	var w: Dictionary = S.team[0]
	var jumped := 0
	for i in 6:
		P.teleport(T.at(7, [0, 0.1, 1.0]), PI, true)
		w.do = "work"; w.t = 99.0; w.path = []; w.face = null; w.aware = 0.0; w.spook = 0.0; w.greet = true
		w.body._startle = 0.0
		await frames(20)
		w.aware = 0.0; w.spook = 0.0
		var back: Vector3 = w.node.global_transform.basis.z
		P.teleport(w.node.global_position + back * 1.05 + Vector3.UP * 0.05, 0.0, true)
		var y0 := 0.0
		for k in 40:
			await get_tree().physics_frame
			y0 = maxf(y0, w.body._startle)
		jumped += int(y0 > 0.3)
	ok(jumped >= 4, "crept up on the librarian 6 times: %d jumps" % jumped)
	w.body._lean = Vector3.ZERO
	w.body.push(Vector3(1, 0, 0), 2.5)
	var peak := 0.0
	for k in 90:
		await get_tree().physics_frame
		peak = maxf(peak, absf(w.body._lean.x) + absf(w.body._lean.z))
	ok(peak > 0.12 and absf(w.body._lean.z) < 0.05, "a shove tips them %.2f and they find their balance" % peak)
	# --- follow
	T.level = 0
	T._want(0)
	await frames(500)
	S = T.fit.staff
	w = S.team[0]
	P.teleport(w.node.global_position + Vector3(0.0, 0.05, 1.2), 0.0, true)
	await frames(5)
	w.follow = 60.0
	P.teleport(T.at(0, [0, 0.1, 17.0]), 0.0, true)
	await frames(900)
	ok(w.d < 3.5, "walk with me: %s came along (%.1f m)" % [w.name, w.d])
	w.follow = 0.0
	w.do = "guide"; w.dest = 10; w.t = 1.0; w.quick = 1.3
	w.path = S.way(Vector2(w.node.position.x, w.node.position.z), Vector2(1.6, 3.6))
	for i in 3000:
		await get_tree().physics_frame
		if w.do != "guide": break
		P.teleport(w.node.global_position + Vector3(0.6, 0.05, 1.4), 0.0, true) if i % 60 == 0 else null
	print("   guide: ", w.do, " ", w.node.position, " ", w.path, " t %.1f d %.1f" % [w.t, w.d], " ", w.say.text)
	ok(w.do != "guide" and Vector2(w.node.position.x, w.node.position.z).distance_to(Vector2(1.6, 3.6)) < 2.5, "and shows you to the lift")
	# --- cost
	var t0 := Time.get_ticks_usec()
	for i in 200:
		w.body.tick(0.016)
	var us := (Time.get_ticks_usec() - t0) / 200.0
	ok(us < 900.0, "one body costs %d microseconds a frame" % us)
	T.level = -1
	T._release()
	await frames(5)
	ok(T.fit == null, "they go when you go")
	print("[stafftest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
