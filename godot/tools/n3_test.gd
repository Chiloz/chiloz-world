extends Node
## N3 test (2026-12-20): health + hunger, eating heals, sharks hunt and bite, black out + respawn with a clinic bill.
##   godot --headless --path godot -- --n3test --noupdate

var main: Node
var player: Node3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[n3test] PASS ", what)
	else:
		failed += 1
		print("[n3test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func run(m: Node) -> void:
	main = m
	player = m.player
	await frames(20)
	var V: Node = main.vitals
	ok(V != null and main.hud._hp_bar != null, "health and hunger bars under the top bar")
	V.health = 60.0
	V.hunger = 20.0
	var inv = main.game.inv
	inv.add("nshima_chicken", 1)
	inv.consume("nshima_chicken")
	await frames(2)
	ok(V.hunger >= 64.0 and V.health >= 84.0, "eating nshima and chicken fills you up and heals (hunger %d, health %d)" % [V.hunger, V.health])
	V.hunger = 0.0
	V.health = 50.0
	await secs(2.0)
	ok(V.health < 50.0, "at 0 hunger you slowly lose health (%.1f)" % V.health)
	V.hunger = 80.0
	var h0: float = V.health
	await secs(2.0)
	ok(V.health > h0, "fed: health comes back by itself")
	# black out
	inv.add_money(200, "test")
	var k0: int = inv.k
	player.teleport(Vector3(20, 0, -128), 0.0)
	await frames(3)
	V.hurt(500.0, "fall")
	ok(V.dead and V.deaths == 1, "0 health: you black out")
	await secs(3.0)
	ok(not V.dead and absf(V.health - 50.0) < 2.0, "you wake up with half your health")
	ok(player.global_position.distance_to(V.CLINIC) < 6.0, "at the Mini Town clinic (%s)" % str(player.global_position))
	ok(inv.k == k0 - clampi(int(round(k0 * 0.1)), 5, 50), "the clinic bill is 10%% of your kwacha (K%d -> K%d)" % [k0, inv.k])
	# sharks
	var S: Node = main.sea.life if main.sea and main.sea.get("life") else null
	if S == null:
		for c in main.sea.get_children():
			if c.has_method("_hunt"):
				S = c
	ok(S != null, "sea life found")
	var g = null
	for gg in S.groups:
		if gg.kind == "shark" and gg.get("fin", false) and Vector3(gg.center) != Vector3.INF:
			g = gg
			break
	ok(g != null, "a shark patrol near the surface")
	if g != null:
		V.health = 100.0
		player.teleport(Vector3(g.center.x + 8.0, -0.2, g.center.z), 0.0)
		player.global_position = Vector3(g.center.x + 8.0, -1.4, g.center.z)
		var bitten := false
		for i in 60:
			await secs(0.5)
			if V.bites > 0:
				bitten = true
				break
			if not bool(player.swimming):
				player.global_position = Vector3(g.center.x + 8.0, -1.4, g.center.z)
		ok(S.attacks > 0, "a shark sees you in the water and comes for you")
		ok(bitten and V.health < 100.0, "it bites: health %d" % int(V.health))
	# N4 voices (babble)
	var VO: Node = main.voices
	ok(VO != null and VO.syl.size() == 70, "70 babble syllables loaded (%d)" % (VO.syl.size() if VO else 0))
	player.teleport(Vector3(20, 0, -128), 0.0)
	await frames(3)
	var r: Dictionary = main.residents.people[0]
	(r.node as Node3D).global_position = player.global_position + Vector3(2, 0, 0)
	var n0: int = VO.spoken
	main.residents.speak(r, "Hello there, how are you today?", 3.0, "happy")
	await frames(2)
	ok(VO.spoken == n0 + 1 and VO.active.size() > 0, "a resident speaks out loud (babble voice)")
	Settings.voices = false
	main.residents.speak(r, "Quiet now", 3.0)
	ok(VO.spoken == n0 + 1, "Settings: voices off = silent")
	Settings.voices = true
	print("[n3test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
