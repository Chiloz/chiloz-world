extends Node
## Christmas (scripts/world/xmas.gd).  --xmasbake: world/snow_map.res   --xmastest: checks   --xmasdemo=plaza|street|night|city|town|gift|mall|snowman --hour=20 --shot=a.png
const N := 1040
const O := -520.0


func run(m: Node) -> void:
	if m._args.has("xmasbake"):
		await bake(m)
	elif m._args.has("xmastest"):
		await test(m)
	else:
		await demo(m, String(m._args.xmasdemo))


func bake(m: Node) -> void:
	for i in 40:
		await get_tree().physics_frame
	m.xmas.decor.process_mode = Node.PROCESS_MODE_DISABLED
	for b in m.xmas.decor.find_children("*", "StaticBody3D", true, false):
		b.collision_layer = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var img := Image.create(N, N, false, Image.FORMAT_RH)
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var skip: Array[RID] = [m.player.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, skip)
	var t := Time.get_ticks_msec()
	for z in N:
		for x in N:
			q.from = Vector3(O + x + 0.5, 180.0, O + z + 0.5)
			q.to = q.from - Vector3(0, 220.0, 0)
			var h := space.intersect_ray(q)
			img.set_pixel(x, z, Color(h.position.y if not h.is_empty() else -40.0, 0, 0))
	print("[xmas] map in %d ms: %s" % [Time.get_ticks_msec() - t, ResourceSaver.save(img, "res://world/snow_map.res", ResourceSaver.FLAG_COMPRESS)])
	var best_ := []                                                     # open, level circles for the tree near the tower
	for z in range(-150, -60):
		for x in range(-60, 90):
			var c := img.get_pixel(x - int(O), z - int(O)).r
			var ok := true
			for dz in range(-7, 8):
				for dx in range(-7, 8):
					if dx * dx + dz * dz < 50 and absf(img.get_pixel(x + dx - int(O), z + dz - int(O)).r - c) > 0.12:
						ok = false
						break
				if not ok:
					break
			if ok:
				best_.append(Vector3(x, snappedf(c, 0.1), z))
	print("[xmas] open circles: ", best_.size(), " ", best_.filter(func(v): return int(v.x) % 6 == 0 and int(v.z) % 6 == 0))
	get_tree().quit()


var passed := 0
var failed := 0


func ok(c: bool, w: String) -> void:
	passed += int(c)
	failed += int(not c)
	print("[xmastest] ", "PASS " if c else "FAIL ", w)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func test(m: Node) -> void:
	var X: Node = m.xmas
	GameData.write_save("xmas", {})
	X._slot = ""
	await frames(130)
	ok(X != null and X._map != null, "Christmas is here, with its snow map")
	ok(X._ground.size() > 0, "the grass can turn white (%d materials)" % X._ground.size())
	ok(X._cover.size() > 20, "roofs and streets too (%d materials)" % X._cover.size())
	Settings.snow = 2
	Settings.xmas = true
	Settings.changed.emit()
	ok(X._ground[0][0].albedo_texture == X._snow_tex and X._cover.keys()[0].next_pass != null, "full snow is on")
	ok(X.snowy_trees > 3, "snow on the trees (%d kinds)" % X.snowy_trees)
	m.weather.force("storm")
	await frames(300)
	ok(m.weather.rain < 0.02 and m.weather.storm < 0.02 and m.weather.wet == 0.0 and m.weather.flakes > 0.8, "a storm is thick snow: no rain, no thunder, nothing wet (%.2f)" % m.weather.flakes)
	ok(m.weather.state != "storm", "and nobody runs from it")
	ok(X.strings > 25 and X.wreaths > 40, "%d strings of lights, %d posts with a wreath" % [X.strings, X.wreaths])
	ok(X.hats_now() > 4, "Santa hats: %d" % X.hats_now())
	var mall: Image = load("res://world/snow_map.res")
	var hq := PhysicsRayQueryParameters3D.create(Vector3(20, 4.0, 45), Vector3(20, -5, 45), 1)
	var hf: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(hq)
	ok(not hf.is_empty() and mall.get_pixel(540, 565).r > hf.position.y + 2.0, "no snow on the floor inside the mall (roof %.1f, floor %.1f)" % [mall.get_pixel(540, 565).r, hf.position.y if not hf.is_empty() else -99.0])
	var T: Vector3 = X.tree.global_position
	var P: Node3D = m.player
	P.teleport(T + Vector3(0, 0.4, 9.0), 0.0)
	await frames(20)
	ok(P.is_on_floor() and absf(P.global_position.y - T.y) < 0.3, "the tree stands on the plaza's ground")
	Input.action_press("move_forward")
	await frames(240)
	Input.action_release("move_forward")
	var d := Vector2(P.global_position.x - T.x, P.global_position.z - T.z).length()
	ok(d > 2.0 and d < 4.5, "you can walk up to it, not through it (%.1f m)" % d)
	var o: Dictionary = X.best(P.global_position)
	ok(o.get("actions", [{}])[0].get("label", "") == "Open your present", "E: Open your present")
	var k: int = m.game.inv.k
	X.open_mine()
	X.open_mine()
	await frames(5)
	ok(m.game.inv.k == k + X.GIFT_ALL, "K%d, once" % X.GIFT_ALL)
	ok(P.character._parts.HEAD.has_node("SantaHat"), "the hat is on your head")
	ok(not X.best(P.global_position).actions.any(func(a): return a.label == "Open your present"), "the present is open")
	Net.user = {"uid": "x", "owner": "bunny"}
	var b: Array = X.best(P.global_position).actions
	ok(b[0].label == "Open the present from Penguin", "Bunny finds hers")
	X.open_bunny()
	X.open_bunny()
	ok(m.game.inv.k == k + X.GIFT_ALL + X.GIFT_BUNNY, "K%d, once" % X.GIFT_BUNNY)
	Net.user = {}
	X._slot = ""
	ok(X._mine().has("open") and X._mine().get("wear", false), "saved")
	X.wear()
	await frames(5)
	ok(not P.character._parts.HEAD.has_node("SantaHat"), "the hat comes off")
	m.weather.force("rain")
	Settings.snow = 0
	Settings.xmas = false
	Settings.changed.emit()
	await frames(300)
	ok(X._ground[0][0].albedo_texture == X._ground[0][1] and X._cover.keys()[0].next_pass == null and not X.fall.visible, "snow off: green again")
	ok(m.weather.rain > 0.3, "and it can rain (%.2f)" % m.weather.rain)
	ok(not X.decor.visible and X.hats_now() == 0 and X.best(T + Vector3(0, 0, 3)).is_empty(), "decorations off: tree, lights and hats are gone")
	P.teleport(T + Vector3(0, 0.4, 5.0), 0.0)
	await frames(10)
	Input.action_press("move_forward")
	await frames(100)
	Input.action_release("move_forward")
	ok(Vector2(P.global_position.x - T.x, P.global_position.z - T.z).length() > 1.0 or P.global_position.z < T.z, "and nothing invisible stands there")
	Settings.snow = 2
	Settings.xmas = true
	print("[xmastest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func demo(m: Node, w: String) -> void:
	for i in 6:
		await get_tree().physics_frame
	var T: Vector3 = m.xmas.tree.global_position
	Settings.snow = 2
	Settings.xmas = true
	Settings.changed.emit()
	m.weather.flakes = 0.8
	var V := {"plaza": [T + Vector3(9, 3.2, 17), T + Vector3(0, 5.5, 0)], "night": [T + Vector3(-8, 2.6, 16), T + Vector3(0, 5.8, 0)], "gift": [T + Vector3(2.5, 1.9, 8.2), T + Vector3(0.2, 1.3, 1.0)],
		"city": [Vector3(150, 62, -40), Vector3(10, 10, -130)], "street": [Vector3(-20, 9, -60), Vector3(-75, 2, -20)], "town": [Vector3(-130, 32, 120), Vector3(-190, 2, 190)], "mall": [Vector3(-75, 14, 100), Vector3(0, 5, 45)]}
	var e: Array = V.get(w, V.plaza)
	if w == "gift":
		m.xmas.open_mine()
		m.player.teleport(T + Vector3(1.9, 0.3, 5.4), 0.0)
		m.player.body.rotation.y = PI * 0.85
	var cam := Camera3D.new()
	cam.far = 2000.0
	cam.fov = 68.0
	add_child(cam)
	cam.look_at_from_position(e[0], e[1], Vector3.UP)
	cam.current = true
	m.hud.visible = false
