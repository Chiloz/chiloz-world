extends Node
## FIN TOWER test (2026-12-22): walks in through the doors, up both mezzanines, rides the lift to both upper floors and back.
##   godot --headless --fixed-fps 60 --path godot -- --fintest --noupdate
var main: Node
var P: CharacterBody3D
var W: Node3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[fintest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func walk(to: Vector3, secs := 14.0) -> bool:
	Input.action_press("move_forward")
	var hit := false
	for i in int(secs * 60):
		var d := W.to_global(to) - P.global_position
		if Vector2(d.x, d.z).length() < 0.4:
			hit = true
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await frames(8)
	var l := W.to_local(P.global_position)
	if not hit or absf(l.y - to.y) > 0.4:
		print("[fintest]   wanted ", to, " got ", l.snappedf(0.01))
		for i in P.get_slide_collision_count():
			var c := P.get_slide_collision(i)
			print("[fintest]     ", c.get_collider().get_path(), " at ", W.to_local(c.get_position()).snappedf(0.01), " n ", c.get_normal().snappedf(0.01))
	return hit and absf(l.y - to.y) < 0.4


func run(m: Node) -> void:
	main = m
	P = m.player
	Settings.residents = 0
	Settings.traffic = 0
	Settings.changed.emit()
	await frames(30)
	W = main.fin
	var n := 0
	for c in W.get_children():
		if c is MeshInstance3D:
			n += 1
	ok(n < 30, "%d kit parts baked into %d meshes" % [W.kit.count, n])
	P.teleport(W.to_global(Vector3(0, 0.6, -9)), PI)
	await frames(30)
	for h in [0.2, 0.7, 1.2, 1.6]:
		var a: Vector3 = W.to_global(Vector3(0, h, -4))
		var r := P.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + Vector3(0, 0, 9), 1))
		if not r.is_empty():
			print("[fintest]   in the doorway: ", r.collider.get_path(), " ", W.to_local(r.position).snappedf(0.01))
	ok(await walk(Vector3(0, 0, 4)), "through the front doors into the lobby")
	ok(W.opened > 0.9 or P.global_position.distance_to(W.global_position) > 3.5, "the doors slid open")
	for s in [-1.0, 1.0]:
		P.teleport(W.to_global(Vector3(s * 12.4, 0.1, 5.5)), 0.0, true)
		await frames(5)
		var who := "co-working side" if s < 0 else "gallery side"
		ok(await walk(Vector3(s * 12.6, 0, 12.0)) and await walk(Vector3(s * 15.05, 0, 13.0)) and await walk(Vector3(s * 15.05, F(), 20.4)), "up the floating stairs, " + who)
		ok(await walk(Vector3(s * 18.0, F(), 20.4)) and await walk(Vector3(s * 18.0, F(), 8.0)), "along the mezzanine, " + who)
	P.teleport(W.to_global(Vector3(0, 0.1, 16)), 0.0, true)
	await frames(5)
	ok(await walk(Vector3(3.6, 0, 17.5)) and await walk(Vector3(3.4, 0, 22)) and await walk(Vector3(0, 0, 24.4)), "round the reception to the lift")
	var o: Dictionary = W.best(P.global_position)
	ok(not o.is_empty() and o.actions[0].label == "Call the lift", "E: Call the lift")
	for i in [1, 2]:
		W.go(i)
		await frames(20)
		var l := W.to_local(P.global_position)
		ok(absf(l.y - W.FLOORS[i].y) < 0.3, "%s: standing on level %s, %.0f m up" % [W.FLOORS[i].name, W.FLOORS[i].label, l.y])
		ok(await walk(Vector3(2.6, W.FLOORS[i].y, 21.5)) and await walk(Vector3(3.0, W.FLOORS[i].y, 16)), "walking about up there")
		P.teleport(W.to_global(Vector3(13.0, W.FLOORS[i].y + 0.1, 15.4)), 0.0, true)
		await frames(5)
		Input.action_press("move_forward")
		P.yaw = -PI / 2
		await frames(120)
		Input.action_release("move_forward")
		ok(absf(W.to_local(P.global_position).y - W.FLOORS[i].y) < 0.3, "the glass holds you in")
	W.go(0)
	await frames(20)
	ok(W.up == null and absf(W.to_local(P.global_position).y) < 0.3, "back in the lobby, the upper floor is gone")
	print("[fintest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func F() -> float:
	return 3.6
