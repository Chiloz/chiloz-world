extends Node
## Walks into JOKACHI TOWER through the front doors, rides the lift up and down, walks out again; then Chiloz Tower's lift. 2026-12-24.
##   godot --headless --fixed-fps 60 --path godot -- --lifttest --noupdate       (--shots=/tmp/dir with a real renderer: pictures)
var main: Node
var P: CharacterBody3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[lifttest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func shot(nm: String) -> void:
	if main._args.has("shots"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [main._args.shots, nm])


func walk(to: Vector3, secs := 12.0) -> bool:
	Input.action_press("move_forward")
	var hit := false
	for i in int(secs * 60):
		var d := to - P.global_position
		if Vector2(d.x, d.z).length() < 0.5:
			hit = true
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await frames(6)
	if not hit:
		print("[lifttest]   wanted ", to, " got ", P.global_position)
	return hit


func ride(L: Node, n: int, tag: String) -> void:
	L.board()
	for i in 100:
		if L._open > 0.6:
			break
		await get_tree().process_frame
	await shot(tag + "_1_open")
	while not L._panel.visible:
		await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	await shot(tag + "_2_buttons")
	L._choose(n)
	while L._shake < 0.95:
		await get_tree().process_frame
	await shot(tag + "_3_ride")
	while L.rides == 0 or L._shake > 0.0:
		await get_tree().process_frame
	while L._open < 0.7:
		await get_tree().process_frame
	await shot(tag + "_4_arrive")
	while L.busy:
		await get_tree().process_frame
	await frames(10)


func run(m: Node) -> void:
	main = m
	P = m.player
	Settings.residents = 0
	Settings.traffic = 0
	Settings.changed.emit()
	await frames(20)
	var T: Node = main.tower
	var b: Vector3 = T.base
	if main._args.has("shots"):
		await get_tree().create_timer(8.0).timeout
	if main._args.has("fin"):
		P.teleport(main.fin.to_global(Vector3(0, 0.1, 23.8)), 0.0, true)
		await frames(10)
		await ride(main.fin.lift, 1, "c")
		get_tree().quit()
		return
	P.teleport(b + Vector3(0, 0, 38), 0.0)
	await frames(20)
	ok(T.level == -1, "outside")
	P.teleport(b + Vector3(0, 0, 36), 0.0)
	ok(await walk(b + Vector3(0, 0, 30.5)), "up to the entrance")
	await frames(60)
	await shot("a_doors")
	ok(T._door_k > 0.95 and T.loaded.has(0), "the doors slide open, the lobby is there")
	ok(await walk(b + Vector3(0, 0, 21)), "you simply walk in")
	ok(T.level == 0 and absf(P.global_position.y - b.y) < 0.4, "you are in the lobby, no loading screen")
	P.teleport(T.at(0, [-1.9, 0.0, 1.4]), 0.0, true)
	await frames(10)
	var o: Dictionary = T.best(P.global_position)
	ok(o.get("text", "") == "Call the lift", "E: Call the lift")
	await ride(T.lift, 6, "b")
	ok(T.level == 6 and absf(P.global_position.y - T.elev_of(6) - b.y) < 0.4 and P.is_physics_processing(), "floor 6: you walked out of the lift (%.1f m up)" % (P.global_position.y - b.y))
	ok(P.camera.current, "your own camera is back")
	ok(not String(T.best(P.global_position).get("text", "")).contains("stairs"), "no stairs button")
	if main._args.has("shots"):
		P.teleport(main.fin.to_global(Vector3(0, 0.1, 23.8)), 0.0, true)
		T.level = -1
		await frames(10)
		await ride(main.fin.lift, 1, "c")
		get_tree().quit()
		return
	await T.lift.board(-999)
	await frames(10)
	ok(T.level == 6 and not T.lift.busy, "step out again without riding")
	main.go("mall")
	await frames(30)
	ok(T.level == -1 and P.global_position.distance_to(b) > 100.0, "Travel from floor 6 really takes you away (level %d)" % T.level)
	T.level = 6
	T._want(6)
	P.teleport(T.at(6, T.meta.elevator.exit_spawn_local), PI, true)
	await frames(20)
	await T.lift.board(25)
	await frames(20)
	ok(T.level == 25 and absf(P.global_position.y - T.elev_of(25) - b.y) < 0.6, "the rooftop (%.1f)" % (P.global_position.y - b.y))
	await T.lift.board(0)
	await frames(20)
	ok(T.level == 0, "and down to the lobby")
	P.teleport(T.at(0, [0, 0, 21.0]), PI, true)
	await frames(20)
	ok(await walk(b + Vector3(0, 0, 33.0)), "out through the doors")
	ok(T.level == -1 and absf(P.global_position.y - b.y) < 0.6, "you are in the city, on the ground")
	P.teleport(b + Vector3(0, 0, 60), 0.0)
	await frames(30)
	ok(T.loaded.is_empty(), "the lobby is gone when you are away")
	var F: Node = main.fin
	P.teleport(F.to_global(Vector3(0, 0.1, 23.8)), 0.0, true)
	await frames(20)
	await ride(F.lift, 1, "c")
	ok(F.at == 1 and absf(F.to_local(P.global_position).y - 32.0) < 0.4, "Chiloz Tower: JOKACHI Labs")
	await F.lift.board(0)
	await frames(10)
	ok(F.at == 0 and absf(F.to_local(P.global_position).y) < 0.4, "Chiloz Tower: back in the lobby")
	ok((-F.lift._cam.global_basis.z).dot(F.lift.global_basis.z) > 0.6, "the cabin camera looks at the doors")
	print("[lifttest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
