extends Node
## WHITE VILLA test (2026-12-22): walks the whole house like a player: up the drive, through the sliding door, up both
## stairs to the roof, and swims in the infinity pool.
##   godot --headless --path godot -- --villatest --noupdate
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
	print("[villatest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Walk (real input) to a point given in the villa's frame. False when stuck.
func walk(to: Vector3, secs := 12.0) -> bool:
	Input.action_press("move_forward")
	var hit := false
	for i in int(secs * 60):
		var d := W.to_global(to) - P.global_position
		if Vector2(d.x, d.z).length() < 0.35:
			hit = true
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await frames(8)
	var l := W.to_local(P.global_position)
	print("[villatest]   at (%.1f, %.2f, %.1f)" % [l.x, l.y, l.z])
	return hit and absf(l.y - to.y) < 0.35


## The other five: each design brings its own walk (villa_base.gd `tour`). And you can swim in every pool.
func tours() -> void:
	for i in main.villas.houses.size():
		W = main.villas.houses[i]
		if W.tour.is_empty():
			continue
		var nm := "%s (%s)" % [main.villas.villas[i].name, W.name]
		var meshes: int = W.find_children("*", "MeshInstance3D", true, false).size()
		print("[villatest] --- %s: %d parts, %d meshes, %d lamps" % [nm, W.kit.count, meshes, W.lamps.size()])
		P.teleport(W.to_global(W.P(Vector3(11.5, -1.4, -24.0))), 0.0)
		await frames(40)
		for leg in W.tour:
			var good := true
			for p in leg[1]:
				good = good and await walk(W.P(p), 14.0)
			ok(good, nm + ": " + String(leg[0]))
			if not good:                                       # carry on from where the leg should have ended
				P.teleport(W.to_global(W.P(leg[1][-1]) + Vector3(0, 0.1, 0)), 0.0, true)
				await frames(6)
		P.global_position = W.pool.global_position + Vector3(0, 0.3, 0)
		P.velocity = Vector3.ZERO
		for k in 60:
			await frames(2)
			if P.swimming:
				break
		ok(P.swimming, nm + ": you swim in the pool")


func run(m: Node) -> void:
	main = m
	P = m.player
	await frames(20)
	W = main.villas.white
	ok(W != null and W.kit.count > 200, "the white villa stands on No. 4 (%d kit parts)" % (W.kit.count if W else 0))
	var meshes := 0
	for c in W.get_children():
		if c is MeshInstance3D:
			meshes += 1
	ok(meshes <= 34, "baked down to %d meshes" % meshes)
	P.teleport(W.to_global(Vector3(11.5, -1.4, -24.5)), 0.0)
	await frames(30)
	ok(await walk(Vector3(11.5, 0, -13)), "up the drive from the road")
	ok(await walk(Vector3(10, 0, -5)) and await walk(Vector3(0, 0, -5)), "along the drive to the terrace")
	P.teleport(W.to_global(Vector3(0, 0.1, -5)), 0.0)
	await frames(90)
	ok(await walk(Vector3(0, 0, 0)), "through the sliding door into the living room")
	ok(W.doors[0].k > 0.9, "the door slid open by itself")
	ok(await walk(Vector3(0.6, 0, 5)) and await walk(Vector3(5, 0, 5.2)) and await walk(Vector3(5.2, 0, 6.9)), "past the kitchen to the stairs")
	ok(await walk(Vector3(-2.8, 3.6, 6.9)), "up the floating stairs to the first floor")
	ok(await walk(Vector3(-2.8, 3.6, 5.2)) and await walk(Vector3(-3.2, 3.6, 3.4)) and await walk(Vector3(-5, 3.6, 1)), "into the left bedroom")
	P.teleport(W.to_global(Vector3(-2.8, 3.7, 5.2)), 0.0, true)
	await frames(6)
	ok(await walk(Vector3(5.2, 3.6, 5.2)) and await walk(Vector3(5.2, 3.6, 6.9)), "round the stairwell")
	ok(await walk(Vector3(-2.8, 7.2, 6.9)), "up to the roof terrace")
	ok(await walk(Vector3(-3, 7.2, 5)) and await walk(Vector3(0, 7.2, 2)), "across the roof")
	P.teleport(W.to_global(Vector3(-2.6, 3.7, -1.0 + 1.6)), 0.0, true)
	await frames(6)
	ok(await walk(Vector3(0, 3.6, -0.6)) and await walk(Vector3(0, 3.6, -3)), "out onto the balcony")
	P.global_position = W.to_global(Vector3(0, 0.4, -9))
	P.velocity = Vector3.ZERO
	for i in 60:
		await frames(2)
		if P.swimming:
			break
	ok(P.swimming, "you swim in the infinity pool")
	Input.action_press("move_forward")
	for i in 420:
		var d := W.to_global(Vector3(1, 0, -4.6)) - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
		if W.to_local(P.global_position).z > -5.4:
			break
	Input.action_release("move_forward")
	await frames(20)
	ok(W.to_local(P.global_position).y > -0.1 and not P.swimming, "and climb out up the steps")
	await tours()
	print("[villatest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
