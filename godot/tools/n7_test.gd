extends Node
## N7 test (2026-12-20): The Broken Crown chapter 1 plays through; daily challenges (a race and a task) pay.
##   godot --headless --path godot -- --n7test --noupdate
var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[n7test] PASS ", what)
	else:
		failed += 1
		print("[n7test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func run(m: Node) -> void:
	main = m
	await frames(20)
	var S: Node = main.story
	var P: Node3D = main.player
	S.chapter = 1
	S.step = 0
	S.shards = 0
	S._refresh()
	await frames(2)
	ok(S.npcs.keeper != null and S.npcs.fisher != null, "Mama Bwalya and Old Kalaba are in the world")
	ok(S._track.visible and S._track.text.contains("Mama Bwalya"), "the goal line shows: talk to Mama Bwalya")
	var k0: int = main.game.inv.k
	for goal in ["keeper", "fisher", "summit", "keeper"]:
		var at: Vector3 = S.goal_pos()
		P.teleport(at + Vector3(1.6, 0.5, 0), 0.0)
		P.global_position = at + Vector3(1.6, 0.3, 0)
		await frames(3)
		var o: Dictionary = S.best(P.global_position)
		ok(not o.is_empty(), "at the goal (%s): %s" % [goal, o.get("name", "-")])
		if o.is_empty():
			break
		o.actions[0].run.call()
		var guard := 0
		while S._panel.visible and guard < 10:
			S._next()
			guard += 1
			await frames(1)
	ok(S.step == 4 and S.shards == 1, "chapter 1 done, 1 shard of 5 (step %d)" % S.step)
	ok(main.game.inv.k >= k0 + 150, "Mama Bwalya pays K150")
	var C: Node = main.challenges
	C.allow_jumps = true
	C.paid = {}
	C.prog = {}
	C.best = {}
	ok(C.today.size() == 3, "three challenges today")
	var task = null
	var race = null
	for c in C.today:
		if c.kind == "task" and task == null:
			task = c
		if c.kind == "race" and race == null:
			race = c
	ok(race != null and task != null, "a race and a task")
	var kc: int = main.game.inv.k
	for i in int(task.n):
		C.count(String(task.ev))
	ok(C.is_paid(task) and main.game.inv.k == kc + int(task.k), "the task pays when done (%s)" % task.title)
	# run the race by teleporting through it (the timer starts, the finish counts)
	var start: Node3D = C._rings[race.id + ":start"]
	P.teleport(start.global_position + Vector3(0, 0.5, 0), 0.0)
	P.global_position = start.global_position + Vector3(0, 0.3, 0)
	await secs(4.0)
	ok(C.race != null and C.race.stage == "run", "into the START ring: 3-2-1-GO")
	if race.has("via"):
		var via: Node3D = C._rings[race.id + ":via"]
		P.global_position = via.global_position + Vector3(0, 0.3, 0)
		await frames(3)
	var fin: Node3D = C._rings[race.id + ":finish"]
	P.global_position = fin.global_position + Vector3(0, 0.3, 0)
	await frames(3)
	ok(C.race == null and C.best.has(race.id), "the FINISH ring stops the clock (best %.1f s)" % float(C.best.get(race.id, -1)))
	ok(C.is_paid(race), "under par: the race pays")
	print("[n7test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
