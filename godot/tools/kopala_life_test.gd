extends Node
## KOPALA LIFE test (2026-12-22): everybody finds cover in a storm and comes back out after it; an hour of traffic without
## jams, crashes or cars inside houses.
##   godot --headless --fixed-fps 60 --path godot -- --lifetest2 --noupdate
var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[lifetest2] ", "PASS " if cond else "FAIL ", what)


func secs(s: float) -> void:
	for i in int(s * 60):
		await get_tree().physics_frame


func run(m: Node) -> void:
	main = m
	main.hour = 11.0
	main.time_scale = 0.0
	Settings.residents = 30
	Settings.changed.emit()
	await secs(2.0)
	var R: Node = main.residents
	var S: Node = main.shelter
	var up: Array = R.people.filter(func(p): return not p.hidden)
	main.weather.force("clear")                       # start dry: at 11 it may be pouring, and then they are all under a roof already
	for i in 60:
		await secs(1.0)
		if up.all(func(p): return p.get("cover", "") == ""):
			break
	main.weather.force("rain")
	await secs(3.0)
	var um := 0
	for p in up:
		if p.get("umb") and p.umb.visible:
			um += 1
	if um < up.size() / 5:
		print("[lifetest2]    rain %.2f, %s" % [S.raining(), up.map(func(p): return "%s soc %s cover '%s' act %s talk %s follow %s hidden %s" % [p.npc.name, p.npc.social, p.get("cover", ""), p.get("act") != null, p.talk, p.follow, p.hidden])])
	ok(um >= up.size() / 5, "light rain: umbrellas up (%d of %d people)" % [um, up.size()])
	main.weather.force("storm")
	await secs(1.0)
	var running := 0
	for p in up:
		if p.get("cover", "") == "run":
			running += 1
	if running < up.size() * 0.7:
		print("[lifetest2]    storm %.2f, %s" % [S.raining(), up.filter(func(p): return p.get("cover", "") != "run").map(func(p): return "%s cover '%s' talk %s follow %s hidden %s" % [p.npc.name, p.get("cover", ""), p.talk, p.follow, p.hidden])])
	ok(running >= up.size() * 0.7, "it pours: %d of %d run for cover" % [running, up.size()])
	if main._args.get("only", "") == "rain":
		get_tree().quit(0 if failed == 0 else 1)
		return
	await secs(47.0)
	var under := 0
	var inside := 0
	var wet: Array = []
	var space: PhysicsDirectSpaceState3D = main.player.get_world_3d().direct_space_state
	for p in up:
		var n: Node3D = p.node
		if p.get("cover", "") == "in" and p.cover_door:
			inside += 1
			continue
		var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 0.5, n.global_position + Vector3.UP * 40.0, 1)
		q.hit_back_faces = true
		if not space.intersect_ray(q).is_empty():
			under += 1
		else:
			wet.append("%s %s %s" % [p.home, p.get("cover", "-"), n.global_position.round()])
	ok(wet.size() <= 1, "47 s later everyone is dry: %d under a roof, %d indoors, still wet: %s" % [under, inside, str(wet)])
	ok(under >= 4, "you can see people waiting under the roofs (%d)" % under)
	main.weather.force("clear")
	await secs(14.0)
	var out := 0
	for p in up:
		if p.get("cover", "") == "" and p.node.visible:
			out += 1
	ok(out >= up.size() - 1, "the sun is back and so are they (%d of %d)" % [out, up.size()])
	# traffic soak
	var T: Node = main.traffic
	Settings.traffic = 24
	Settings.changed.emit()
	await secs(1.0)
	ok(T.cars.size() == 24, "24 cars")
	var still := {}
	var worst := 0.0
	var jam := ""
	var crash := {}
	var solid := {}
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 0.8, 3.6)
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = box
	sq.collision_mask = 1
	var seen := {}
	for spot in [Vector3(-72, 0, -60), Vector3(-170, 0, 65), Vector3(100, 0, 160), Vector3(140, 0, 330)]:
		main.player.teleport(spot + Vector3(24, 0, 24), 0.0)
		for i in 180:
			await secs(1.0)
			for c in T.cars:
				if c.state != "drive" or not c.node.visible:
					still[c.id] = 0.0
					continue
				still[c.id] = float(still.get(c.id, 0.0)) + 1.0 if float(c.v) < 0.2 else 0.0
				if still[c.id] > worst:
					worst = still[c.id]
					jam = "%s %s" % [c.who.name, c.node.global_position.round()]
					if still[c.id] == 25.0:
						print("[lifetest2]   jam: ", c.who.name, " at ", c.node.global_position.snappedf(0.1), " s ", snappedf(c.s, 0.1), "/", snappedf(c.path.len, 0.1), " V ", c.path.V[T._at_path(c.path, c.s)], " wait ", c.wait, " wait_c ", c.wait_c, " fwd ", (-c.node.global_basis.z).snappedf(0.01))
						for o in T.cars:
							if o.man.visible and o.man.global_position.distance_to(c.node.global_position) < 14.0:
								print("[lifetest2]   jam: driver ", o.who.name, " ", o.state, " ", o.man.global_position.snappedf(0.1), " door ", o.place.door, " t ", o.walk_t)
						var fw: Vector3 = -c.node.global_basis.z
						for o in T.cars:
							if o != c and o.node.global_position.distance_to(c.node.global_position) < 15.0:
								print("[lifetest2]   jam: ", c.who.name, c.node.global_position.round(), " v other ", o.who.name, " ", o.state, " ", o.node.global_position.round(), " v=", snappedf(o.v, 0.1), " wait ", snappedf(o.wait_c, 0.1), " mine ", snappedf(c.wait_c, 0.1))
						for it in main.crowd.items:
							if is_instance_valid(it.node) and it.node.global_position.distance_to(c.node.global_position) < 10.0:
								print("[lifetest2]   jam: person ", it.node.name, " ", it.node.global_position.round(), " vis ", it.node.is_visible_in_tree())
				sq.transform = Transform3D(c.node.global_basis, c.node.global_position + c.node.global_basis.y * 1.0)
				for h in space.intersect_shape(sq, 4):
					var path := String(h.collider.get_path())
					if not path.contains("RoadNet") and not path.contains("World/Terrain"):
						solid["%s near %s" % [path.get_slice("/", 4) + "/" + path.get_file(), (c.node.global_position / 6.0).round() * 6.0]] = true
				for o in T.cars:
					if int(o.id) > int(c.id) and o.node.visible and o.node.global_position.distance_to(c.node.global_position) < 1.6:
						crash["%d-%d %s" % [c.id, o.id, c.node.global_position.round()]] = true
	ok(worst < 30.0, "no jams in 12 minutes (longest wait %d s: %s)" % [int(worst), jam])
	ok(crash.size() <= 2, "no cars inside each other %s" % str(crash.keys()))
	ok(solid.is_empty(), "no car drives through a building, post or wall %s" % str(solid.keys().slice(0, 12)))
	ok(T.trips >= 24, "%d trips finished" % T.trips)
	print("[lifetest2] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
