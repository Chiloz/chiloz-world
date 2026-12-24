extends Node
## The fleet (2026-12-24): stands, walks, swims and steers on all six ships while they really sail.
##   godot --headless --fixed-fps 60 --path godot -- --fleettest --noupdate --offline
var main: Node
var P: CharacterBody3D
var F: Node3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[fleettest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func walk(s: Node3D, to: Vector3, secs := 25.0, run := true) -> bool:
	Input.action_press("move_forward")
	if run:
		Input.action_press("run")
	var hit := false
	for i in int(secs * 60):
		var d: Vector3 = (s.to_global(to) if s else to) - P.global_position
		if Vector2(d.x, d.z).length() < 0.7:
			hit = true
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("run")
	await frames(8)
	if not hit:
		print("[fleettest]    wanted ", to, " got ", (s.to_local(P.global_position) if s else P.global_position).snappedf(0.01))
		for i in P.get_slide_collision_count():
			print("[fleettest]     ", P.get_slide_collision(i).get_collider())
	return hit


func run(m: Node) -> void:
	main = m
	P = m.player
	F = m.fleet
	F.free_run = true
	F._clock = float(m._args.get("clock", "0"))           # --clock=300 starts at another time of the round
	Settings.residents = 0
	Settings.traffic = 0
	Settings.changed.emit()
	if main.weather:
		main.weather.force("clear")
	await frames(20)
	ok(F.order.all(func(i): return F.ships[i]._st == 0 or i in ["queen", "steamer", "ferry", "river", "ropax", "explorer"]), "six ships have a timetable")
	# on foot from the beach to the ticket desk
	var sx: float = main.sea.sea_x(190.0)
	P.teleport(Vector3(sx - 27.0, 0, 190.0), -PI * 0.5)
	await frames(20)
	ok(await walk(null, Vector3(414.0, 0, 190.0), 40.0) and absf(P.global_position.y - F.TOP) < 0.4, "from the beach along the jetty to the quay")
	ok(await walk(null, Vector3(421.2, 0, 199.0)), "to the ticket desk")
	var o: Dictionary = F.best(P.global_position)
	ok(not o.is_empty() and o.actions.any(func(a): return a.label in ["Ships and tickets", "All ships"]), "the desk sells tickets")
	ok(await walk(null, Vector3(433.0, 0, 175.0)) and await walk(null, Vector3(433.0, 0, 300.0), 40.0) and await walk(null, Vector3(433.0, 0, 82.0), 50.0), "the whole quay is free to walk")
	F.open_desk()
	ok(main.hud._choice.visible and main.hud._choice_grid.get_child_count() >= 6, "six tickets on the panel")
	main.hud.close_panel()
	# the clock: when is everybody at sea?
	for id in F.order:
		if m._args.has("only") and m._args.only != id:           # --only=queen
			continue
		var S: Node3D = F.ships[id]
		var T: float = F.period
		for k in (0 if m._args.has("only") else int(T / 10.0)):                                   # find a moment well under way
			F.shift = k * 10.0
			var st: Dictionary = F.sample(id, F.clock())
			if st.v > 0.8 * 1.5 and st.due > 200.0:
				break
		await frames(3)
		await F.board(S)
		await frames(30)
		ok(F.on == S and P.is_on_floor() and S.speed > 0.5, "%s: aboard, under way at %.1f m/s" % [S.ship_name, S.speed])
		var l0: Vector3 = S.to_local(P.global_position)
		var w0: Vector3 = P.global_position
		await frames(600)
		var l1: Vector3 = S.to_local(P.global_position)
		ok(Vector2(l1.x - l0.x, l1.z - l0.z).length() < 0.12 and P.global_position.distance_to(w0) > 5.0, "%s: ten seconds standing still: she carried you %.0f m, you slid %.0f cm" % [S.ship_name, P.global_position.distance_to(w0), Vector2(l1.x - l0.x, l1.z - l0.z).length() * 100.0])
		for i in 400:
			if S.near:
				break
			await get_tree().process_frame
		ok(S.near != null and S.people.size() > 2, "%s: %d people on deck" % [S.ship_name, S.people.size()])
		var away: Vector3 = {"queen": Vector3(3.0, 0, 44.0), "ferry": Vector3(4.4, 0, 9.0), "ropax": Vector3(3.0, 0, 17.0), "explorer": Vector3(1.0, 0, 10.0), "river": Vector3(0, 0, 25.0)}.get(id, Vector3.ZERO)
		if id == "steamer":
			await F.stairs(S, S.def.links[1][2])
			ok(await walk(S, S.def.helm + Vector3(0, 0, -0.2)), "%s: to the wheel on foot" % S.ship_name)
		else:
			ok(await walk(S, away) and await walk(S, S.def.helm + Vector3(0, 0, -0.2)), "%s: to the wheel on foot" % S.ship_name)
		for l in S.def.links:
			await F.stairs(S, l[2])
			await frames(20)
			var a: Vector3 = S.to_local(P.global_position)
			ok(P.is_on_floor() and absf(a.y - l[2].y) < 0.6 and F.best(P.global_position).get("actions", [{"label": ""}])[0].label == l[3], "%s: %s (y %.1f)" % [S.ship_name, l[1], a.y])
			await F.stairs(S, l[0])
			await frames(20)
			a = S.to_local(P.global_position)
			ok(P.is_on_floor() and absf(a.y - l[0].y) < 0.6, "%s: and %s" % [S.ship_name, l[3]])
		# the wheel
		P.global_position = S.helm_spot() + Vector3(0, 0.1, 0)
		await frames(6)
		o = F.best(P.global_position)
		ok(o.actions[0].label == "Take the wheel", "%s: the captain offers the wheel" % S.ship_name)
		S.take_wheel()
		var h0: float = S.heading
		var p0: Vector3 = S.global_position
		Input.action_press("move_forward")
		Input.action_press("move_left")
		await frames(480)
		Input.action_release("move_forward")
		Input.action_release("move_left")
		ok(S.speed > 3.0 and absf(angle_difference(h0, S.heading)) > 0.05 and S.global_position.distance_to(p0) > 10.0, "%s: she obeys you: %.1f m/s, turned %.0f degrees" % [S.ship_name, S.speed, rad_to_deg(absf(angle_difference(h0, S.heading)))])
		S.give_back()
		await frames(20)
		ok(not S.manual and not P.piloting and F.on == S and P.is_on_floor(), "%s: back on her route, you still aboard" % S.ship_name)
		if id == "queen":
			await _queen(S)
	await _overboard()
	await _pirates()
	P.teleport(Vector3(-400, 0, 0), 0.0)
	for i in 60:
		await get_tree().process_frame
	ok(F.on == null, "back on land")
	print("[fleettest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _queen(S: Node3D) -> void:
	await F.stairs(S, Vector3(0, 37.8, 27.0))
	await frames(10)
	ok(await walk(S, Vector3(0, 0, 18.0)) and await walk(S, Vector3(0, 0, 4.0)), "through the doors into the Victoria Saloon")
	ok(await walk(S, Vector3(0, 0, -6.0)) and F.best(P.global_position).name == "Dance floor", "onto the dance floor")
	ok(await walk(S, Vector3(3.6, 0, -13.0)) and await walk(S, Vector3(4.8, 0, -24.0)) and F.best(P.global_position).name == "Buffet", "the buffet")
	main.vitals.hunger = 30.0
	F.best(P.global_position).actions[0].run.call()
	ok(main.vitals.hunger > 60.0, "and it fills you up")
	ok(await walk(S, Vector3(0, 0, -34.0)) and await walk(S, Vector3(0, 0, -42.5)), "out of the other door to the pool")
	Input.action_press("move_forward")
	for i in 240:
		var d: Vector3 = S.to_global(Vector3(0.5, 0, -49.0)) - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
		if P.swimming and Vector2(d.x, d.z).length() < 1.5:
			break
	Input.action_release("move_forward")
	ok(P.swimming, "swimming in the pool while she sails")
	await frames(300)
	var q: Vector3 = S.to_local(P.global_position)
	ok(P.swimming and absf(q.x) < 4.0 and absf(q.z + 49.3) < 5.0, "the pool takes you along (you are at %s)" % q.snappedf(0.1))
	Input.action_press("move_forward")
	for i in 500:
		var d: Vector3 = S.to_global(Vector3(-6.0, 0, -49.0)) - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
		if S.to_local(P.global_position).x < -5.0:
			break
	Input.action_release("move_forward")
	await frames(20)
	ok(not P.swimming and P.is_on_floor() and S.to_local(P.global_position).x < -4.0, "and out over the edge")
	F._slide_go(S)
	for i in 1200:
		await get_tree().physics_frame
		if F._ride.is_empty():
			break
	await frames(40)
	ok(F._ride.is_empty() and P.swimming and not P.piloting, "down the slide and into the water")
	F.shift += float(S.state.due) + 5.0                              # she arrives at one of her stops
	await frames(5)
	ok(int(S.state.stop) >= 0 and F.on == S, "she is alongside: " + ("the Oceanarium" if F.at_museum(S) else "the terminal"))
	if F.at_museum(S):
		await F.museum()
		await frames(20)
		ok(main.oceanarium.to_local(P.global_position).distance_to(main.oceanarium.PIER) < 4.0, "ashore at the Oceanarium")
		var o: Dictionary = F.best(P.global_position)
		ok(not o.is_empty() and o.actions[0].label == "Go aboard", "and she waits for you there")
	else:
		await F.ashore()
		await frames(20)
		ok(P.global_position.distance_to(F.LAND) < 3.0, "ashore at the terminal")


func _overboard() -> void:
	var S: Node3D = F.ships.explorer
	await F.board(S)
	await frames(10)
	P.global_position = S.to_global(Vector3(-30.0, S.wl - 1.0, 0))
	P.velocity = Vector3.ZERO
	await frames(120)
	var o: Dictionary = F.best(P.global_position)
	ok(F.on == null and P.swimming and not o.is_empty() and ("rescue" in o.actions[0].label or "Climb" in o.actions[0].label), "man overboard: " + (o.actions[0].label if not o.is_empty() else "nobody helps"))
	await o.actions[0].run.call()
	await frames(20)
	ok(F.on == S and P.is_on_floor(), "and back on board")


func _pirates() -> void:
	var B: Node3D = F.pirates
	ok(B.best(P.global_position).is_empty(), "nobody tells you about the pirates")
	await B.climb(F.ships.explorer)
	await frames(30)
	ok(B.aboard(P.global_position) and P.is_on_floor(), "on the deck of the Black Kapenta")
	ok(B.crew.size() == 5 and B.arms.size() == 6, "five crew and six arms")
	var k0: int = main.game.inv.balance()
	B.open_chest()
	var k1: int = main.game.inv.balance()
	B.open_chest()
	ok(k1 >= k0 and main.game.inv.balance() == k1, "the chest pays once a day (K%d)" % (k1 - k0))
	await frames(400)
	ok(B.arms.any(func(a): return a[0].position.y > -10.0), "something comes up out of the deep")
	var o: Dictionary = B.best(P.global_position)
	ok(not o.is_empty(), "and there is a way back")
	await F.ashore()
	await frames(10)
	ok(P.global_position.distance_to(F.LAND) < 3.0, "home at the terminal")
