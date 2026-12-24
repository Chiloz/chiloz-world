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


class EveryStep extends "res://scripts/beat.gd":
	func due(dt: float) -> float:
		return dt


## --only=stop [--everystep]: ten times in the way of a moving car, 11 m ahead on its own line (about a minute)
func _stop_only(T: Node) -> void:
	if main._args.has("everystep"):
		T._beat = EveryStep.new()
	var good := 0
	var n := 0
	for i in 400:
		var c: Dictionary = {}
		for k in T.cars:
			if k.state == "drive" and float(k.v) > 5.0 and k.path.len - k.s > 40.0 and float(k.s) > float(k.path.back) + 5.0:
				c = k
		if c.is_empty():
			await frames(10)
			continue
		main.player.teleport((c.node as Node3D).global_position + Vector3(0, 0, 40), 0.0)
		await frames(6)
		var v0 := float(c.v)
		if c.state != "drive" or v0 < 4.0:
			continue
		var q = c.path.P[T._at_path(c.path, float(c.s) + 11.0)]
		main.player.teleport(Vector3(q.x, (c.node as Node3D).global_position.y, q.z if q is Vector3 else q.y), 0.0)
		var least := 99.0
		var stood := false
		for f in 200:
			await get_tree().physics_frame
			least = minf(least, (c.node as Node3D).global_position.distance_to(main.player.global_position))
			stood = stood or float(c.v) < 0.5
		n += 1
		good += int(stood and least > 2.0)
		print("[n6test]    %.0f km/h: %s, nearest %.1f m" % [v0 * 3.6, "stopped" if stood else "DID NOT STOP", least])
		main.player.teleport(Vector3(20, 0, -128), 0.0)
		await frames(30)
		if n >= 10:
			break
	ok(n >= 6 and good == n, "cars stop for you: %d of %d" % [good, n])
	get_tree().quit(0 if failed == 0 else 1)


func run(m: Node) -> void:
	main = m
	await frames(20)
	var T: Node = main.traffic
	if main._args.get("only", "") == "stop":
		await _stop_only(T)
		return
	ok(T != null and T.cars.size() == Settings.traffic, "%d cars on the roads" % (T.cars.size() if T else 0))
	ok(T.roads.size() >= 12, "they use the road network (%d roads)" % T.roads.size())
	ok(T.places.size() >= 40, "%d places to go, each with its own parking" % T.places.size())
	var lost := 0
	for p in T.places:                                      # every place can be reached from the city
		if T._astar.get_id_path(int(T.roads[0].first) + 5, int(T.roads[p.spots[0].road].first) + int(p.spots[0].i)).is_empty():
			lost += 1
			print("[n6test]   no way to ", p.name, p.door)
	ok(lost == 0, "the road network connects all of them")
	var c: Dictionary = {}
	for i in 60:                                            # someone on the open road
		await frames(30)
		for k in T.cars:
			if k.state == "drive" and k.s > 20.0 and k.path.len - k.s > 90.0:
				c = k
		if not c.is_empty():
			break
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
	Engine.time_scale = 4.0
	for i in 40:
		await secs(5.0)
		if T.trips >= 6:
			break
	Engine.time_scale = 1.0
	ok(T.trips >= 6, "drivers arrive where they were going and park (%d trips done)" % T.trips)
	var P: Dictionary = {}
	for k in T.cars:
		if k.state == "inside" and k.place != null:
			P = k
	ok(not P.is_empty() and (P.node as Node3D).global_position.distance_to(P.spot.at) < 0.5, "a parked car stands exactly in its spot")
	if not P.is_empty():
		main.player.teleport(P.spot.at + Vector3(6, 0, 6), 0.0)
		await frames(10)
		P.t = 0.0
		await frames(10)
		ok(P.man.visible and P.state == "to_car", "%s comes out of the door and walks to the car" % P.who.name)
		for i in 60:
			await secs(1.0)
			if P.state == "drive":
				break
		ok(P.state == "drive" and P.tag.visible, "gets in and drives off (%s)" % String(P.tag.text).replace("\n", ": "))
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
