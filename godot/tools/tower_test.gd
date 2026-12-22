extends Node
## JOKACHI TOWER furnished floors (2026-12-22): every floor gets its room, the lift and the stairs stay free, nobody works
## inside a table, and only the floor you are on is furnished.
##   godot --headless --path godot -- --towertest --noupdate
var main: Node
var P: CharacterBody3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[towertest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func walk(to: Vector3, secs := 6.0) -> bool:
	Input.action_press("move_forward")
	var hit := false
	for i in int(secs * 60):
		var d := to - P.global_position
		if Vector2(d.x, d.z).length() < 0.4:
			hit = true
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await frames(4)
	return hit


func run(m: Node) -> void:
	main = m
	P = m.player
	await frames(20)
	var T: Node = main.tower
	ok(T.floors().size() == 25 and not T.floors().has(24), "the owners' floor stays private")
	T._want(24)
	ok(T.fit == null or T.fit.n != 24, "and is not furnished for anybody else")
	T.owner_access = true
	var slow := 0
	for n in 26:
		T.level = n
		var t0 := Time.get_ticks_msec()
		T._want(n)
		var ms := Time.get_ticks_msec() - t0
		slow = maxi(slow, ms)
		await frames(3)
		var F: Node3D = T.fit
		var things: int = F.kit.count + F._used.size()
		var spawn: Array = T.meta.elevator.exit_spawn_local if n > 0 else [0, 0.3, 22.9]
		P.teleport(T.at(n, spawn), PI, true)
		await frames(10)
		var good := await walk(T.at(n, [-1.9, 0, 3.0]) if n > 0 else T.at(n, [0.0, 0, 19.0]))
		if n > 0:
			good = good and await walk(T.at(n, [1.9, 0, 0.6]))
		var bad := 0
		for c in F.crew:
			if not F.fits(Vector2(c.node.position.x, c.node.position.z), 0.3):
				bad += 1
		# can you get everywhere on foot? flood the free floor from the lift
		var seen := {Vector2i(0, 4): true}                    # half metre steps
		var todo := [Vector2i(0, 4)]
		var free := 0
		for x in range(-56, 57):
			for z in range(-56, 57):
				# (the last strip behind the arcade machines and the servers, against the glass, does not count)
				if F.fits(Vector2(x, z) * 0.5, 0.25) and (Vector2(x, z) * 0.5).distance_to(F.C) < F.R - 2.6:
					free += 1
		var got := 0
		while not todo.is_empty():
			var q: Vector2i = todo.pop_back()
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var w: Vector2i = q + d
				var lift := absi(w.x) <= 9 and w.y >= 0 and w.y <= 7
				if not seen.has(w) and (lift or F.fits(Vector2(w) * 0.5, 0.25)):
					seen[w] = true
					todo.append(w)
					got += 0 if lift or (Vector2(w) * 0.5).distance_to(F.C) >= F.R - 2.6 else 1
		var reach := float(got) / maxf(free, 1)
		if n == 0:
			print("[towertest]   lobby floor is %.3f above its zero" % (P.global_position.y - T.at(0, [0, 0, 0]).y))
		ok(F.n == n and reach > 0.8 and things > 24 and good and bad == 0 and absf(P.global_position.y - T.at(n, [0, 0, 0]).y) < 0.4,
			"%-3s %-22s %3d kit parts, %3d things, %d people, %2d%% reachable, %d ms" % [T.label_of(n), F.title(n), F.kit.count, F._used.size(), F.crew.size(), int(reach * 100), ms])
	var fits := 0
	for c in T.get_children():
		if String(c.name).begins_with("Fit_") and not c.is_queued_for_deletion():
			fits += 1
	ok(fits == 1, "only one floor is furnished at a time")
	# somebody walks
	T.level = 5
	T._want(5)
	await frames(2)
	var a: Array = T.fit.crew.map(func(c): return c.node.position)
	P.teleport(T.at(5, [-1.9, 0, 0.4]), PI, true)
	await frames(1200)
	var moved := 0
	for i in a.size():
		if a[i].distance_to(T.fit.crew[i].node.position) > 0.5:
			moved += 1
	ok(moved >= 2, "%d of %d people went somewhere in 20 s" % [moved, a.size()])
	T.level = -1
	T._release()
	await frames(2)
	ok(T.fit == null and T.loaded.is_empty(), "everything is gone when you leave")
	print("[towertest] slowest floor: %d ms" % slow)
	print("[towertest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
