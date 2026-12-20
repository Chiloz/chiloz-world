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


func _talk_at_goal(S: Node, P: Node3D) -> void:
	var at: Vector3 = S.goal_pos()
	P.teleport(at + Vector3(1.6, 0.5, 0), 0.0)
	P.global_position = at + Vector3(1.6, 0.3, 0)
	await frames(3)
	var o: Dictionary = S.best(P.global_position)
	if not o.is_empty():
		o.actions[0].run.call()
		for i in 6:
			S._next()
			await frames(1)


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
	ok(S.chapter == 2 and S.step == 0 and S.shards == 1, "chapter 1 done, 1 shard of 5, chapter 2 starts (ch %d step %d)" % [S.chapter, S.step])
	ok(main.game.inv.k >= k0 + 150, "Mama Bwalya pays K150")
	# chapter 2: Kalaba, the wreck, the shard on her deck, back to Mama Bwalya
	var at2: Vector3 = S.goal_pos()
	P.teleport(at2 + Vector3(1.6, 0.5, 0), 0.0)
	P.global_position = at2 + Vector3(1.6, 0.3, 0)
	await frames(3)
	var o2: Dictionary = S.best(P.global_position)
	ok(not o2.is_empty() and o2.name == "Old Kalaba", "chapter 2: Kalaba knows about the glow")
	o2.actions[0].run.call()
	for i in 6:
		S._next()
		await frames(1)
	ok(S.step == 1, "go to the wreck")
	var W: Node = S.wreck
	P.global_position = W.spot + Vector3(30, 6, 0)
	for i in 30:
		await frames(4)
		if W.built and W.deck_spot != Vector3.ZERO:
			break
	ok(W.built and W.deck_spot.y > W.spot.y, "the Mweru Queen lies on the sea floor (%s, deck %.1f m)" % [str(W.spot.round()), W.deck_spot.y])
	P.global_position = W.spot + Vector3(6, 5, 0)
	await frames(6)
	for i in 6:
		S._next()
		await frames(1)
	ok(S.step == 2, "reaching her counts")
	await frames(4)
	ok(S._shard2.visible, "the second shard glows on her deck")
	P.global_position = S._shard2.global_position + Vector3(1.0, 0, 0)
	await frames(2)
	var o3: Dictionary = S.best(P.global_position)
	ok(not o3.is_empty(), "next to it: Take it")
	if not o3.is_empty():
		o3.actions[0].run.call()
		for i in 6:
			S._next()
			await frames(1)
	at2 = S.goal_pos()
	P.teleport(at2 + Vector3(1.6, 0.5, 0), 0.0)
	P.global_position = at2 + Vector3(1.6, 0.3, 0)
	await frames(3)
	var o4: Dictionary = S.best(P.global_position)
	if not o4.is_empty():
		o4.actions[0].run.call()
		for i in 6:
			S._next()
			await frames(1)
	ok(S.shards == 2, "two shards home (%d)" % S.shards)
	# chapter 3: the sky isle
	ok(S.chapter == 3 and S.step == 0, "chapter 3 starts")
	await _talk_at_goal(S, P)
	ok(S.step == 1, "Kalaba tells you the way to the sky isles")
	var isle: Dictionary = S._isle()
	ok(not isle.is_empty(), "there is a sky isle")
	var Is: Node = main.sea.isles
	Is.travel_to(String(isle.name))
	for i in 120:
		await frames(6)
		if isle.get("landing", Vector3.INF) != Vector3.INF and isle.get("life") != null:
			break
	ok(isle.get("landing", Vector3.INF) != Vector3.INF, "the island is read in and has a landing")
	if isle.get("landing", Vector3.INF) != Vector3.INF:
		Is.climb_up(isle)
		await frames(40)
		P.global_position = isle.landing + Vector3(0, 1.0, 0)
		await frames(4)
		for i in 6:
			S._next()
			await frames(1)
		ok(S.step == 2, "on the island: the goal is the shard by the chest")
		for i in 60:
			await frames(4)
			if S._shard3.visible:
				break
		ok(S._shard3.visible, "the third shard shines by the sky chest")
		P.global_position = S._shard3.global_position + Vector3(0.8, -0.5, 0)
		await frames(2)
		var o5: Dictionary = S.best(P.global_position)
		if not o5.is_empty():
			o5.actions[0].run.call()
			for i in 6:
				S._next()
				await frames(1)
		ok(S.step == 3, "taken")
		await _talk_at_goal(S, P)
	ok(S.shards == 3 and S.chapter == 4, "three shards home, chapter 4 starts")
	# chapter 4: the Crystal Throat
	var m4: Vector3 = S.cave.mouth_pos()
	P.teleport(m4 + Vector3(2, 0.5, 2), 0.0)
	await frames(6)
	for i in 6:
		S._next()
		await frames(1)
	ok(S.step == 1, "at the cave mouth (step %d)" % S.step)
	var oc: Dictionary = S.best(P.global_position)
	ok(not oc.is_empty() and oc.actions[0].label == "Go into the cave", "E: Go into the cave")
	S.cave._build()
	S.cave.inside = true
	P.teleport(S.cave.entry + Vector3(0, 0.6, 0), 0.0, true)
	await frames(10)
	ok(P.is_on_floor() and P.global_position.y > 880.0, "inside the Crystal Throat, standing on its floor")
	ok(S._shard4.is_inside_tree() and S._shard4.visible, "the fourth shard waits in the Heart")
	P.global_position = S._shard4.global_position + Vector3(0.8, -0.8, 0)
	await frames(2)
	var o6: Dictionary = S.best(P.global_position)
	if not o6.is_empty():
		o6.actions[0].run.call()
		for i in 6:
			S._next()
			await frames(1)
	ok(S.step == 2, "taken (step %d)" % S.step)
	P.global_position = S.cave.entry + Vector3(0, 0.5, 0)
	await frames(2)
	var ol: Dictionary = S.best(P.global_position)
	ok(not ol.is_empty() and ol.actions[0].label == "Leave the cave", "the way out")
	S.cave.inside = false
	S.cave._dark(false)
	await _talk_at_goal(S, P)
	ok(S.shards == 4, "four shards home (%d)" % S.shards)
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
