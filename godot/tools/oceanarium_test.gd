extends Node
## Kopala Oceanarium: by ship to its pier, across the plaza, up the steps, through the doors and round the hall. 2026-12-24.
##   godot --headless --fixed-fps 60 --path godot -- --oceantest --noupdate
var main: Node
var P: CharacterBody3D
var O: Node3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[oceantest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func walk(to: Vector3, secs := 30.0) -> bool:
	Input.action_press("move_forward")
	Input.action_press("run")
	var hit := false
	for i in int(secs * 60):
		var d := O.to_global(to) - P.global_position
		if Vector2(d.x, d.z).length() < 0.8:
			hit = true
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("run")
	await frames(10)
	var l := O.to_local(P.global_position)
	if not hit or absf(l.y - to.y) > 0.5:
		print("[oceantest]   wanted ", to, " got ", l.snappedf(0.01))
		for i in P.get_slide_collision_count():
			print("[oceantest]     ", (P.get_slide_collision(i).get_collider() as Node).get_path())
	return hit and absf(l.y - to.y) < 0.5


## 2026-12-24: the people, the lift and the halls under the sea
func _halls() -> void:
	ok(O.crew != null and O.crew.team.size() >= 9, "people in the hall: %d" % (O.crew.team.size() if O.crew else 0))
	var from: Array = O.crew.team.map(func(w): return (w.node as Node3D).position)
	await frames(900)
	var strolled := 0
	for i in from.size():
		if O.crew.team[i].job == "" and (O.crew.team[i].node as Node3D).position.distance_to(from[i]) > 1.0:
			strolled += 1
	ok(strolled >= 3, "visitors stroll about (%d)" % strolled)
	ok(_free_of_things(O.crew, 1.6), "nobody stands or walks in a tank, a desk or a wall")
	GameData.write_save("oceanarium", {"found": true})
	for w in O.crew.team:
		if w.job == "Tickets":
			O.crew.talk(w)
	ok(O.crew.stamps() == ["hall"], "the ticket lady stamps your card")
	for a in [160, 130, 100, 70, 40, 22]:
		await walk(O._at(7.6, a), 12.0)
	ok(await walk(O._at(14.6, 22.0)), "to the lift, right of the doors")
	var o: Dictionary = O.best(P.global_position)
	ok(not o.is_empty() and o.name == "Lift", "it offers: %s" % (o.actions[0].label if not o.is_empty() else "nothing"))
	O.lift.board(1)
	for i in 3000:
		await get_tree().process_frame
		if not O.lift.busy:
			break
	await frames(30)
	var q: Vector3 = O.below.to_local(P.global_position) if O.below else Vector3.INF
	ok(O.at == 1 and absf(q.y) < 0.3 and P.global_position.y < -40.0, "46 m down, on the floor of the great dome %s" % q.snappedf(0.1))
	ok(not P.swimming and is_nan(main.water.surface_at(P.global_position)) and not main.water.underwater, "with dry feet")
	ok(O.crew_down.team.size() >= 8, "people under the sea: %d" % O.crew_down.team.size())
	var B = O.below
	var off := Vector3(0, O.DOWN, 0)
	for h in B.HALLS:
		var v: Vector3 = B.dir(h.a)
		var there := true
		for a in ([60.0, 108.0] if h.a == 108.0 else ([180.0, 252.0] if h.a == 252.0 else [306.0, 0.0])):
			there = await walk(off + B.dir(a) * 4.6, 12.0) and there
		there = await walk(off + v * 10.5, 12.0) and await walk(off + v * 20.0, 12.0) and await walk(off + v * 34.0, 14.0) and there
		ok(there and B.holds(B.to_local(P.global_position)), "through the tunnel to the %s" % h.name)
		for w in O.crew_down.team:
			if w.def.get("stamp", "") == h.id:
				O.crew_down.talk(w)
		# the glass holds: run against it
		await walk(off + v * 60.0, 2.5)
		ok(B.holds(B.to_local(P.global_position)) and not P.swimming, "the glass of the %s holds" % h.name)
		await walk(off + v * 34.0, 8.0)
		there = await walk(off + v * 20.0, 12.0) and await walk(off + v * 10.0, 12.0)
		ok(there, "and back")
		await walk(off + v * 4.6, 12.0)
	ok(O.crew_down.stamps().size() == 4, "four stamps (%s)" % [O.crew_down.stamps()])
	var k: int = main.game.inv.k
	main.game.inv.add_money(200, "test")
	for w in O.crew_down.team:
		if w.def.get("do", "") == "feed":
			O.crew_down.serve(w)
	ok(B.feeding > 0.0 and main.game.inv.k == k + 185, "feeding the sharks costs K15")
	await frames(1500)
	ok(_free_of_things(O.crew_down, 0.0), "nobody down there walks through a thing either")
	P.teleport(B.to_global(Vector3(0, 0.2, 5.0)), 0.0, true)
	await frames(10)
	o = O.best(P.global_position)
	ok(not o.is_empty() and o.name == "Lift", "the lift is there for the way up")
	O.lift.board(0)
	for i in 3000:
		await get_tree().process_frame
		if not O.lift.busy:
			break
	await frames(60)
	ok(O.at == 0 and absf(O.to_local(P.global_position).y - 1.6) < 0.3 and P.camera.environment == null and O.below == null, "back in the main hall, the halls below are gone")
	# leaving by Travel or a black out while you are down there
	O._arrive(1)
	P.teleport(B_spot(), 0.0, true)
	await frames(10)
	P.teleport(O.to_global(Vector3(0, 0.3, -30)), 0.0, true)
	await frames(10)
	ok(O.at == 0 and P.camera.environment == null, "leaving some other way puts everything back")
	P.teleport(O.to_global(O._at(7.6, 22.0) + Vector3(0, 0.2, 0)), 0.0, true)
	await frames(10)
	for a in [60, 100, 140]:
		await walk(O._at(7.6, a), 12.0)


func B_spot() -> Vector3:
	return O.below.to_global(Vector3(0, 0.2, 5.0))


## every person: nothing solid at chest height round them (0.12 m), now
func _free_of_things(crew: Node3D, y: float) -> bool:
	var fine := true
	var sh := SphereShape3D.new()
	sh.radius = 0.12
	for w in crew.team:
		var n: Node3D = w.node
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform = Transform3D(Basis(), n.global_position + Vector3.UP * 0.7)
		q.collision_mask = 1
		q.exclude = [P.get_rid()]
		var hit := P.get_world_3d().direct_space_state.intersect_shape(q, 2)
		if not hit.is_empty():
			fine = false
			print("[oceantest]   in the way: ", w.info.name, " ", w.job, " ", w.spot, " at ", n.position.snappedf(0.1), " in ", (hit[0].collider as Node).get_parent().name)
	return fine


func run(m: Node) -> void:
	main = m
	P = m.player
	O = main.oceanarium
	Settings.residents = 0
	Settings.traffic = 0
	Settings.changed.emit()
	await frames(10)
	ok(not O.ready_, "on land nothing of it is loaded")
	var SH: Node3D = main.sea.ships[0]
	O.found = false
	ok(O.position.distance_to(main.sea.pier_end) > 1300.0, "it lies %.0f m from Samfya Pier" % O.position.distance_to(main.sea.pier_end))
	P.teleport(SH.deck_spot(), 0.0, true)
	await frames(5)
	var at: Vector3 = O.to_global(Vector3(0, 0, -118))
	SH._pos = Vector3(at.x, SH._pos.y, at.z)
	SH.anchored = true
	await frames(3)
	P.global_position = SH.deck_spot() + Vector3(0, 0.2, 0)
	for i in 2400:
		if O.ready_:
			break
		await get_tree().process_frame
	ok(O.ready_, "it appears as you sail near")
	P.teleport(SH.deck_spot(), 0.0, true)
	await frames(20)
	var o: Dictionary = O.best(P.global_position)
	ok(not o.is_empty() and o.actions[0].label == "Go ashore", "from the ship: Go ashore")
	ok(O.blocks(O.to_global(Vector3(30, 0, -30))) and not O.blocks(at), "ships keep clear of the platform")
	O._ashore()
	await frames(20)
	ok(O.found and absf(O.to_local(P.global_position).y) < 0.4, "you stand on its pier, and Travel knows it now")
	o = O.best(P.global_position)
	ok(o.actions.size() == 2 and String(o.actions[0].label).begins_with("Board"), "from the pier: back on board, or the ferry home")
	ok(await walk(Vector3(0, 0, -44)), "along the pier to the plaza")
	ok(O.inside != null, "the hall is furnished when you come near (%d things)" % (O.inside.get_child_count() if O.inside else 0))
	ok(await walk(Vector3(0, 0, -23)) and await walk(Vector3(0, 1.6, -15)), "across the plaza and up the steps")
	await frames(30)
	ok(O._open > 0.9, "the glass doors slide open")
	ok(await walk(Vector3(0, 1.6, -6)), "into the hall")
	var round := 0
	for a in [40, 75, 110, 145, 180, 215, 250, 285, 320, 360]:
		if await walk(O._at(7.6, a), 12.0):
			round += 1
	ok(round == 10, "all the way round the great tank (%d of 10)" % round)
	for a in [40, 75, 110, 145, 180]:
		await walk(O._at(7.6, a), 12.0)
	ok(await walk(O._at(15.0, 163.0)) or await walk(O._at(14.8, 180.0)), "up to a sea window")
	await walk(O._at(7.6, 180.0))
	await _halls()
	ok(await walk(O._at(7.6, 180)) and await walk(O._at(7.6, 270)) and await walk(O._at(7.6, 360)) and await walk(Vector3(0, 1.6, -15)), "and out again")
	ok(await walk(Vector3(0, 0, -23)) and await walk(Vector3(-15, 0, -20)) and await walk(Vector3(-23, 0, -18)), "round the plaza")
	O._home()
	await frames(20)
	ok(P.global_position.distance_to(main.sea.pier_end) < 6.0, "the ferry brings you home")
	P.teleport(Vector3(-600, 0, -100), 0.0)
	await frames(40)
	ok(not O.ready_ and O.inside == null, "far away it is unloaded")
	O.travel_to()
	await frames(20)
	ok(O.ready_ and absf(O.to_local(P.global_position).y) < 0.4, "Travel takes you back there")
	print("[oceantest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
