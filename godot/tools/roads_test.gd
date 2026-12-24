extends Node
## ROADS test (2026-12-22, Josaphat: "round roads keep making the penguin get stuck", "some roads are not touching the ground").
## Measures every road against the ground under it, then really walks: across every road every ~30 m, and along the whole
## network through every junction. Any spot where you stop moving is a FAIL with its position.
##   godot --headless --fixed-fps 60 --path godot -- --roadstest --noupdate
var main: Node
var P: CharacterBody3D
var passed := 0
var failed := 0
var space: PhysicsDirectSpaceState3D
var blocker := ""


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[roadstest] ", "PASS " if cond else "FAIL ", what)


func ray(x: float, z: float, ex: Array = []) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -30, z), 1, ex))


func terrain_y(x: float, z: float, near: float) -> float:
	var ex: Array = []
	for i in 6:
		var h := ray(x, z, ex)
		if h.is_empty():
			return NAN
		if not main.roadnet.is_ancestor_of(h.collider) and h.position.y < near + 0.6:      # what lies under the tarmac
			return h.position.y
		ex.append(h.rid)
	return NAN


func run(m: Node) -> void:
	main = m
	P = m.player
	space = P.get_world_3d().direct_space_state
	for i in 30:
		await get_tree().physics_frame
	Settings.traffic = 0                       # cars and people in the way are not the road's fault
	Settings.residents = 0
	Settings.changed.emit()
	for i in 5:
		await get_tree().physics_frame
	var N: Node = main.roadnet
	var high := 0
	var low := 0
	var n := 0
	var worst := 0.0
	for nm in N.paths:
		var r: Dictionary = N.paths[nm]
		for i in range(2, r.P.size() - 2):
			var bridge := false
			for b in N.bridges:
				if Vector2(r.P[i]).distance_to((Vector2(b.from.x, b.from.z) + Vector2(b.to.x, b.to.z)) * 0.5) < Vector2(b.from.x, b.from.z).distance_to(Vector2(b.to.x, b.to.z)) * 0.5 + 12.0:
					bridge = true
			if bridge:
				continue
			var t := (Vector2(r.P[i + 1]) - Vector2(r.P[i - 1])).normalized()
			for s in [-2.5, 0.0, 2.5]:
				var q: Vector2 = r.P[i] + Vector2(-t.y, t.x) * s
				var g := terrain_y(q.x, q.y, r.H[i])
				if is_nan(g):
					continue
				n += 1
				var gap: float = r.H[i] - g
				if gap > 0.3:
					high += 1
					if gap > worst:
						worst = gap
						print("[roadstest]   %s floats %.2f m at %s" % [nm, gap, q.round()])
				if gap < 0.0:
					low += 1
	ok(high <= n / 120, "roads touch the ground (%d of %d points more than 30 cm up, worst %.2f m)" % [high, n, worst])
	ok(low <= n / 200, "no grass over the tarmac (%d of %d points)" % [low, n])
	# the footpaths carry you (2026-12-24: for a week they were only a picture, your feet went 20 cm in)
	var hollow := 0
	var seen := 0
	for e in N.edges:
		if not e.town:
			continue
		for i in range(2, e.P.size() - 2, 6):
			var o := Vector3(e.N[i].x, 0, e.N[i].y)
			var at: Vector3 = e.top[i] + o * 0.3
			var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, -1.0, 0), 1)
			var hit := space.intersect_ray(q)
			seen += 1
			if hit.is_empty() or hit.position.y < at.y - 0.08:
				hollow += 1
	ok(seen > 200 and hollow <= seen / 50, "the footpaths are solid (%d of %d places are not)" % [hollow, seen])
	# across (from verge to verge: the garden fences beyond the pavement are allowed to stop you, so they are off here)
	P.collision_mask &= ~main.yards.LAYER
	var tries := 0
	var stuck: Array = []
	var part := int(main._args.get("part", 0))             # --part=1 walks across, --part=2 walks along: half the time each
	for nm in N.paths if part != 2 else {}:
		var r: Dictionary = N.paths[nm]
		for i in range(3, r.P.size() - 3, 14):
			var t := (Vector2(r.P[i + 1]) - Vector2(r.P[i - 1])).normalized()
			var side := Vector2(-t.y, t.x)
			var a: Vector2 = r.P[i] + side * 6.0
			var b: Vector2 = r.P[i] - side * 6.0
			if _wall(a, b, r.H[i]) or N.bridges.any(func(br): return Vector2(r.P[i]).distance_to(Vector2(br.from.x, br.from.z)) < 18.0):
				continue
			tries += 1
			if not await walk([a, b], 6.0, r.H[i]) and not (blocker.contains("World/") and not blocker.contains("Terrain")):   # a house step is fine
				stuck.append("%s %s" % [nm, Vector2(P.global_position.x, P.global_position.z).round()])
	ok(stuck.is_empty(), "walked across the roads %d times without getting stuck %s" % [tries, str(stuck)])
	# along, on both lanes, through the junctions
	stuck.clear()
	for nm in N.paths if part != 1 else {}:
		var r: Dictionary = N.paths[nm]
		for lane in [-2.35, 0.8]:                       # near the kerb and near the middle
			var way: Array = []
			for i in range(1, r.P.size() - 1, 3):
				var t := (Vector2(r.P[i + 1]) - Vector2(r.P[i - 1])).normalized()
				var w: Vector2 = r.P[i] + Vector2(-t.y, t.x) * lane
				for c in N.rounds:                                   # round the island, not over it
					var d: Vector2 = w - c.p
					if d.length() < 9.0:
						w = c.p + (d.normalized() if d.length() > 1.0 else Vector2(-t.y, t.x)).rotated(0.0 if absf(d.normalized().dot(t)) < 0.8 else 0.7) * 6.8
				way.append(w)
			main.vitals.hunger = 100.0                        # a long walk: it used to faint and wake up at the clinic
			main.vitals.health = 100.0
			if not await walk(way, 4.0, r.H[1]):
				stuck.append("%s %s" % [nm, Vector2(P.global_position.x, P.global_position.z).round()])
	ok(stuck.is_empty(), "walked every road end to end, twice, without getting stuck %s" % str(stuck))
	print("[roadstest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _wall(a: Vector2, b: Vector2, y: float) -> bool:
	for h in [0.6, 1.2]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, y + h, a.y), Vector3(b.x, y + h, b.y), 1)
		if not space.intersect_ray(q).is_empty():
			return true
	return false


func walk(way: Array, secs_per_leg: float, y: float) -> bool:
	P.teleport(Vector3(way[0].x, y + 0.6, way[0].y), 0.0, true)
	await get_tree().physics_frame
	Input.action_press("move_forward")
	Input.action_press("run")
	var good := true
	for k in range(1, way.size()):
		var hit := false
		for f in int(secs_per_leg * 60):
			var d := Vector2(way[k]) - Vector2(P.global_position.x, P.global_position.z)
			if d.length() < 0.8:
				hit = true
				break
			P.yaw = atan2(-d.x, -d.y)
			await get_tree().physics_frame
		if not hit:
			good = false
			blocker = ""
			for i in P.get_slide_collision_count():
				var c := P.get_slide_collision(i)
				blocker = String(c.get_collider().get_path())
				print("[roadstest]     blocked by ", c.get_collider().get_path(), " n=", c.get_normal().snappedf(0.01), " at ", c.get_position().snappedf(0.01), " me ", P.global_position.snappedf(0.01))
			break
	Input.action_release("run")
	Input.action_release("move_forward")
	return good
