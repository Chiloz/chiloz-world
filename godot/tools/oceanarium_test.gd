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
