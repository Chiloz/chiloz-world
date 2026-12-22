extends Node
## N8 test (2026-12-20): Kopala Heights: six villas with working doors (luxury rooms) and real pools, a road + loop.
##   godot --headless --path godot -- --n8test --noupdate
var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[n8test] PASS ", what)
	else:
		failed += 1
		print("[n8test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run(m: Node) -> void:
	main = m
	await frames(20)
	var V: Node = main.villas
	var P: CharacterBody3D = main.player
	ok(V != null and V.villas.size() == 6, "six villas in Kopala Heights")
	ok(main.roadnet.paths.has("heights") and V.center.distance_to(Vector2(187, 337)) < 90.0, "Kopala Heights lies beside the main Villa, with its own drive")
	ok(main.spots.has("heights"), "Travel: Kopala Heights")
	main.go("heights")
	await frames(5)
	ok(P.global_position.distance_to(Vector3(V.center.x, P.global_position.y, V.center.y)) < 75.0, "travel lands in the district")
	var v: Dictionary = V.villas[2]
	P.teleport(v.step, 0.0)
	await frames(4)
	P.global_position = v.door + (v.step - v.door).normalized() * 1.0
	var o: Dictionary = main.homes.best(P.global_position)
	ok(not o.is_empty() and String(o.name) == String(v.name), "at the front door: %s" % o.get("name", "-"))
	if not o.is_empty():
		var hh = null
		for h in main.homes.homes:
			if h.get("label", "") == v.name:
				hh = h
		main.homes._go_in(hh)
		await frames(6)
		ok(P.global_position.y > 590.0 and main.homes.room.get_child_count() > 30, "inside: a big furnished room (%d pieces)" % main.homes.room.get_child_count())
		main.homes.inside = null
		main.homes._free_room()
	# the pool
	P.global_position = v.pool + Vector3(0, 0.3, 0)
	P.velocity = Vector3.ZERO
	for i in 60:
		await frames(2)
		if P.swimming:
			break
	ok(P.swimming, "the pool is deep enough to swim (water %.2f, you %.2f)" % [v.pool.y, P.global_position.y])
	# Old Kopala under the sea
	var U: Node = main.sunken
	ok(U != null and U.spot.y < -40.0, "Old Kopala lies deep (%.0f m)" % (U.spot.y if U else 0.0))
	U.found = false
	var k0: int = main.game.inv.k
	P.global_position = U.spot + Vector3(10, 8, 0)
	for i in 30:
		await frames(4)
		if U.built and U.found:
			break
	ok(U.built and U.root.get_child_count() > 60, "the ruins are built when you come near (%d pieces)" % (U.root.get_child_count() if U.root else 0))
	ok(U.found and main.game.inv.k == k0 + 100, "finding it pays K100")
	# the minimap
	var MM: Control = main.minimap
	ok(MM != null and MM.tex != null, "the minimap has its map")
	main.go("town")
	await frames(6)
	ok(MM._small.visible, "outdoors: the minimap shows")
	MM.toggle_big()
	await frames(2)
	var names: Array = MM._labels.map(func(b): return String(b.text))
	ok(MM.big_open and names.size() >= 8, "N: the big map with %d places" % names.size())
	var sky := false
	for pl in main.hud.PLACES:
		if String(pl[3]) == "sky" and names.has(String(pl[1])):
			sky = true
	ok(not sky, "no sky isle on the big map")
	MM.toggle_big()
	main.homes._go_in(main.homes.homes[0])
	await frames(4)
	ok(not MM._small.visible, "inside a home: no minimap")
	main.homes.inside = null
	main.homes._free_room()
	print("[n8test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
