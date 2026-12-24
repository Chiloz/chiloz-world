extends Node
## The gardens of the mini houses (2026-12-22): every house has one, and you can walk from the street through every gate to
## every front door.
##   godot --headless --path godot -- --yardstest --noupdate
var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[yardstest] ", "PASS " if cond else "FAIL ", what)


func run(m: Node) -> void:
	main = m
	var P: CharacterBody3D = m.player
	for i in 20:
		await get_tree().physics_frame
	var Y: Node = m.yards
	ok(Y != null and Y.yards.size() == 48, "48 gardens")
	var meshes := Y.find_children("*", "GeometryInstance3D", true, false).size()
	print("[yardstest] %d meshes in %d groups" % [meshes, Y.get_child_count()])
	var area := 0.0
	var stuck := []
	for y in Y.yards:
		area += (y.w[1] - y.w[0]) * (y.w[2] - y.w[3])
		if m._args.has("only") and y.id != m._args.only:                # --only=home-20
			continue
		P.teleport(y.gate + Vector3(0, 0.1, 0), 0.0, true)
		for i in 4:
			await get_tree().physics_frame
		Input.action_press("move_forward")
		var hit := false
		for i in 360:
			var d: Vector3 = y.step - P.global_position
			if Vector2(d.x, d.z).length() < 0.45:
				hit = true
				break
			P.yaw = atan2(-d.x, -d.z)
			await get_tree().physics_frame
		var home: Dictionary = m.homes.homes.filter(func(h): return h.id == y.id)[0]
		for i in 200:                                             # and on, up the step to the door
			if not m.homes.best(P.global_position).is_empty():
				break
			var d: Vector3 = home.door - P.global_position
			P.yaw = atan2(-d.x, -d.z)
			await get_tree().physics_frame
		Input.action_release("move_forward")
		if not hit or m.homes.best(P.global_position).is_empty():
			var by := []
			for c in P.get_slide_collision_count():
				by.append(P.get_slide_collision(c).get_collider().get_path())
			stuck.append([y.id, y.w, P.global_position, y.step, by])
	ok(stuck.is_empty(), "through every gate to every front door %s" % [stuck])
	var shut := []
	for y in Y.yards:
		for pl in m.traffic.places:
			for s in pl.spots:
				if Vector2(s.at.x - y.gate.x, s.at.z - y.gate.z).length() < 3.0:
					shut.append(y.id)
	ok(shut.is_empty(), "no parking place in front of a gate %s" % [shut])
	print("[yardstest] homes to drive to: ", m.traffic.places.filter(func(q): return q.kind == "home").size())
	ok(m._args.has("only") or area / 48.0 > 120.0, "a garden is %.0f m2 on average, house included" % (area / 48.0))
	# a fence stops you (not at the gate)
	var y: Dictionary = Y.yards[4]
	var out: Vector3 = (y.gate - y.step).normalized()
	var side := out.cross(Vector3.UP) * 3.4
	P.teleport(y.gate + side + Vector3(0, 0.1, 0), 0.0, true)
	Input.action_press("move_forward")
	for i in 90:
		P.yaw = atan2(out.x, out.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	ok((P.global_position - y.gate).dot(out) > -1.2, "the fence is really there")
	print("[yardstest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
