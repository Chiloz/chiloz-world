extends Node
## N6 test (2026-12-20): cars drive the roads on the left, change roads, keep their distance, stop for you and hoot.
##   godot --headless --path godot -- --n6test --noupdate
var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[n6test] PASS ", what)
	else:
		failed += 1
		print("[n6test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func run(m: Node) -> void:
	main = m
	await frames(20)
	var T: Node = main.traffic
	ok(T != null and T.cars.size() == Settings.traffic, "%d cars on the roads" % (T.cars.size() if T else 0))
	ok(T.roads.size() >= 12, "they use the road network (%d roads)" % T.roads.size())
	var c: Dictionary = T.cars[0]
	main.player.teleport((c.node as Node3D).global_position + Vector3(0, 0, 40), 0.0)
	await frames(5)
	var p0: Vector3 = (c.node as Node3D).global_position
	await secs(3.0)
	var moved: float = (c.node as Node3D).global_position.distance_to(p0)
	ok(moved > 10.0, "a car drives (%.0f m in 3 s, %.0f km/h)" % [moved, float(c.v) * 3.6])
	# on the road surface
	var at: Vector3 = (c.node as Node3D).global_position
	var hit: Dictionary = main.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3, at + Vector3.DOWN * 3, 1))
	ok(not hit.is_empty() and absf(float(hit.position.y) - at.y) < 0.35, "its wheels are on the road (%.2f m)" % (at.y - float(hit.position.y) if not hit.is_empty() else 99.0))
	# stand in front of it
	var fwd: Vector3 = -(c.node as Node3D).global_transform.basis.z
	main.player.teleport((c.node as Node3D).global_position + fwd * 9.0, 0.0)
	await secs(4.0)
	var gap: float = (c.node as Node3D).global_position.distance_to(main.player.global_position)
	ok(float(c.v) < 0.5 and gap > 2.0, "it stops for you (%.1f m away, %.1f m/s)" % [gap, float(c.v)])
	ok(T.stops > 0, "stops counted (%d)" % T.stops)
	main.player.teleport(Vector3(20, 0, -128), 0.0)
	await secs(25.0)
	ok(T.turns > 0, "cars turn into other roads at the ends (%d turns)" % T.turns)
	var close := 0
	for a in T.cars:
		for b in T.cars:
			if a != b and (a.node as Node3D).visible and (b.node as Node3D).visible and (a.node as Node3D).global_position.distance_to((b.node as Node3D).global_position) < 2.0:
				close += 1
	ok(close == 0, "no two cars inside each other")
	Settings.traffic = 0
	T._respawn()
	ok(T.cars.is_empty(), "Settings: 0 moving cars")
	print("[n6test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
