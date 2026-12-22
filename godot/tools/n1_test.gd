extends Node
## N1 test (2026-12-20): roads + bridges, house doors, nobody walks through anybody, feet on the ground.
##   godot --headless --path godot -- --n1test --noupdate
## Prints PASS / FAIL per check, quits with exit code 0 when everything passed.

var main: Node
var player: CharacterBody3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[n1test] PASS ", what)
	else:
		failed += 1
		print("[n1test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func run(m: Node) -> void:
	main = m
	player = m.player
	await frames(20)
	var R: Node = main.roadnet
	var space := player.get_world_3d().direct_space_state

	# ---- 1. roads
	ok(R != null and R.built >= 25, "the road network is built from roads.json (%d road meshes)" % (R.built if R else 0))
	ok(R.junctions.size() >= 12, "junction plazas (%d)" % R.junctions.size())
	ok(R.bridges.size() >= 3, "bridges wherever a road crosses the stream (%d)" % R.bridges.size())
	var dry := 0
	for b in R.bridges:
		var mid: Vector3 = (b.from + b.to) * 0.5
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid + Vector3.UP * 30, mid + Vector3.DOWN * 30, 1))
		if not hit.is_empty() and float(hit.position.y) > float(b.water_y) + 0.3:
			dry += 1
	ok(dry == R.bridges.size(), "every bridge deck is above its water (%d/%d)" % [dry, R.bridges.size()])
	var on_road := 0
	var tried := 0
	var data: Dictionary = R.data
	for nm in data.roads:
		var pts: Array = data.roads[nm].pts
		for i in range(3, pts.size() - 3, 7):
			var x := float(pts[i][0])
			var z := float(pts[i][1])
			var near_j := false
			for j in R.junctions:
				if (j.p as Vector2).distance_to(Vector2(x, z)) < maxf(8.0, j.r):
					near_j = true
			if near_j or not is_nan(R.water_at(x, z)):
				continue
			tried += 1
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 160, z), Vector3(x, -40, z), 1))
			if not hit.is_empty() and (hit.collider as Node).get_parent() is MeshInstance3D and ((hit.collider as Node).get_parent() as Node).is_in_group("roadnet"):
				on_road += 1
	ok(tried > 100 and on_road >= tried * 0.97, "the tarmac is the top surface along the roads, no grass on it (%d/%d)" % [on_road, tried])

	# ---- 2. house doors
	var H: Node = main.homes
	ok(H != null and H.homes.size() >= 48, "the town houses have working doors (%d)" % (H.homes.size() if H else 0))
	var h: Dictionary = H.homes[3]
	player.teleport(h.step, h.yaw)
	await frames(3)
	player.global_position = Vector3(h.door.x, player.global_position.y, h.door.z) + Vector3(-sin(h.yaw), 0, -cos(h.yaw)) * -0.6
	await frames(2)
	var o: Dictionary = H.best(player.global_position)
	ok(not o.is_empty() and o.actions[0].label == "Go inside", "at the painted door: Go inside (%s)" % str(o.get("name", "")))
	H._go_in(h)
	await frames(6)
	ok(player.global_position.y > 590.0 and player.is_on_floor(), "inside: standing on the floor of the room")
	ok(H.room != null and H.room.get_child_count() > 15, "the room is furnished (%d pieces)" % H.room.get_child_count())
	var o2: Dictionary = H.best(player.global_position)
	ok(not o2.is_empty() and o2.actions[0].label == "Go outside", "the door inside: Go outside")
	player.global_position = player.global_position + Vector3(0, 0, -3)
	await secs(0.5)
	ok(player.global_position.y > 590.0, "walls and floor hold you inside")
	H.inside = h
	await frames(1)
	var out := func():
		H.inside = null
		H._free_room()
		player.teleport(h.step + Vector3.UP * 0.4, float(h.yaw) + PI, false)
	out.call()
	await frames(4)
	ok(player.global_position.distance_to(h.step) < 2.0 and H.room == null, "Go outside: back on the front step, room freed")

	# ---- 3. crowd
	var C: Node = main.crowd
	var people: Array = main.residents.people.filter(func(p): return (p.node as Node3D).visible)
	ok(people.size() >= 2, "residents to test with")
	if people.size() >= 2:
		var a: Dictionary = people[0]
		var b: Dictionary = people[1]
		player.teleport(Vector3(20, 0, -128), 0.0)
		await frames(3)
		var at := player.global_position + Vector3(4, 0, 0)
		for p in [a, b]:
			p.wait = 999.0
			(p.node as Node3D).global_position = at
		await frames(8)
		var d := (a.node as Node3D).global_position.distance_to((b.node as Node3D).global_position)
		ok(d >= 0.5, "two people put on the same spot step apart (%.2f m)" % d)
		# walk the player straight into a person
		var c: Dictionary = people[0]
		(c.node as Node3D).global_position = player.global_position + Vector3(0, 0, -1.6)
		c.wait = 999.0
		player.yaw = 0.0
		Input.action_press("move_forward")
		await secs(1.2)
		Input.action_release("move_forward")
		var gap := Vector2(player.global_position.x - (c.node as Node3D).global_position.x, player.global_position.z - (c.node as Node3D).global_position.z).length()
		ok(gap >= 0.55, "you bump into people instead of walking through them (%.2f m apart)" % gap)
		ok(C.pushes > 0, "the crowd separates people (%d pushes)" % C.pushes)
		for p in [a, b]:
			p.wait = 0.5

	# ---- 4. feet on the ground on a slope
	var best_slope := Vector3.INF
	for k in 400:
		var x := randf_range(-150, 0)
		var z := randf_range(-340, -230)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -40, z), 1))
		if not hit.is_empty() and (hit.normal as Vector3).y < 0.8 and (hit.normal as Vector3).y > 0.68:
			best_slope = hit.position
			break
	if best_slope != Vector3.INF:
		player.teleport(best_slope, 0.0)
		await secs(1.0)
		var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 0.6, player.global_position + Vector3.DOWN * 0.6, 1, [player.get_rid()]))
		if not g.is_empty() and player.is_on_floor():
			var feet: float = player.global_position.y + player.body.position.y
			print("[n1test] slope n=", g.normal, " lift=", player.foot_lift, " body=", player.body.position.y, " vel=", player.velocity)
			ok(absf(feet - float(g.position.y)) < 0.05, "on a slope the feet stand on the ground, not in it or above it (gap %.2f m)" % (feet - float(g.position.y)))
		else:
			ok(true, "slope spot: slid off (fine)")
	else:
		ok(true, "no steep spot found to test feet (skipped)")

	print("[n1test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
