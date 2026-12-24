extends Node
## N8 test (2026-12-20): Kopala Heights: six walk-in villas with sliding doors and real pools, a road + loop.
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
	# 2026-12-22: no pocket rooms any more, the sliding door opens and you walk in (the full walks are in villa_test.gd)
	P.teleport(v.step, 0.0)
	await frames(80)
	var H: Node3D = V.houses[2]
	ok(H.doors.any(func(d): return d.k > 0.9), "at the front door of %s: it slides open" % v.name)
	ok(H.kit.count > 150, "inside: a big furnished house (%d parts)" % H.kit.count)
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
	for i in 2:                      # the map looks once per drawn picture; a slow laptop does 8 physics steps in one
		await get_tree().process_frame
	ok(not MM._small.visible, "inside a home: no minimap")
	main.homes.inside = null
	main.homes._free_room()
	print("[n8test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
