extends Node
## N5 test (2026-12-20): residents live with each other: coffee, date, kiss, hug, play, chat, argue, fight.
##   godot --headless --path godot -- --n5test --noupdate
var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[n5test] PASS ", what)
	else:
		failed += 1
		print("[n5test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func run(m: Node) -> void:
	main = m
	await frames(20)
	main.hour = 12.0
	var S: Node = main.social
	ok(S != null, "social life is running")
	var P: Node = main.player
	P.teleport(Vector3(20, 0, -128), 0.0)
	await frames(5)
	var people: Array = main.residents.people.filter(func(p): return not p.hidden)
	# pull 8 residents round the player so every kind can be tried here
	var pp: Vector3 = P.global_position
	for i in mini(8, people.size()):
		var p: Dictionary = people[i]
		(p.node as Node3D).global_position = pp + Vector3(4 + (i % 4) * 2.0, 0, -4 - int(i / 4) * 2.0)
		p.ground = pp.y
		p.center = pp
	for kind in ["chat", "hug", "kiss", "argue", "fight", "coffee", "play", "date"]:
		var free: Array = people.filter(func(p): return S._free(p))
		if free.size() < 2:
			await secs(3.0)
			free = people.filter(func(p): return S._free(p))
		var act: Dictionary = S.start(kind, free[0], free[1])
		ok(not act.is_empty() and act.a.act == act, "%s starts (%s and %s)" % [kind, act.a.info.name, act.b.info.name])
		var t := 0.0
		while S.acts.has(act) and t < 75.0:
			await secs(0.5)
			t += 0.5
		ok(not S.acts.has(act) and act.a.get("act") != act and act.b.get("act") != act, "%s plays out and ends (%.0f s)" % [kind, t])
	ok(S.stats.argue >= 1 and (S.stats.fight + S.stats.made_up) >= 1, "arguments end in a fight or making up")
	ok(S.rel.size() > 0, "who is what to whom is remembered (%d pairs)" % S.rel.size())
	# a spontaneous one near the player
	var before: int = 0
	for k in S.stats:
		before += int(S.stats[k])
	await secs(20.0)
	var after: int = 0
	for k in S.stats:
		after += int(S.stats[k])
	ok(after > before, "people near you start things by themselves (%d new)" % (after - before))
	print("[n5test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
