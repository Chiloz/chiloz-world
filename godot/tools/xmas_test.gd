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
	await steps(m)
	await rooms(m)
	m.weather.force("rain")
	Settings.snow = 0
	Settings.xmas = false
	Settings.changed.emit()
	await frames(300)
	ok(not X.snowy(X.tree.global_position + Vector3(0, 0, 14.0)), "no snow, no new footprints")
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
	if w.begins_with("in-") or w in ["prints", "door"]:
		await look_in(m, w.trim_prefix("in-"))
		return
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


func walk(m: Node, secs: float) -> void:
	Input.action_press("move_forward")
	await frames(int(secs * 60))
	Input.action_release("move_forward")
	await frames(5)


func steps(m: Node) -> void:
	var X: Node = m.xmas
	var P: Node3D = m.player
	P.teleport(Vector3(-20, 1.0, -100), 0.0)
	await frames(30)
	var n: int = X.prints
	await walk(m, 2.0)
	ok(X.prints - n > 4 and m.sound.last_surface == "snow", "footprints on the grass: %d, and it crunches" % (X.prints - n))
	P.teleport(X.tree.global_position + Vector3(0, 0.4, 14.0), 0.0)
	await frames(20)
	n = X.prints
	await walk(m, 1.5)
	ok(X.prints - n > 3, "and on the snowy plaza (%d)" % (X.prints - n))
	Settings.snow = 1
	Settings.changed.emit()
	P.teleport(X.tree.global_position + Vector3(0, 0.4, 14.0), 0.0)
	await frames(20)
	ok(not X.snowy(P.global_position), "Light: the plaza is clear, no prints there")
	Settings.snow = 2
	Settings.changed.emit()
	ok(X.doors >= 50, "%d front doors with a wreath and lights" % X.doors)


## where: name, how to get there
func places(m: Node) -> Array:
	var S: Dictionary = m.spots
	var at := func(n: String) -> Vector3: return Vector3(S[n].x, float(S[n].get("y", 0.0)) + 0.4, S[n].z)
	var L := []
	L.append(["house", func():
		m.homes._go_in(m.homes.homes[3])])
	L.append(["house2", func():
		m.homes._go_in(m.homes.homes[20])])
	for n in [0, 2, 9, 16, 23]:
		L.append(["tower%d" % n, func():
			m.homes.inside = null
			m.tower.level = n
			m.tower._want(n)
			m.player.teleport(m.tower.at(n, [0, 0.4, 2.2]) if false else m.tower.base + Vector3(0, m.tower.elev_of(n) + 0.4, 3.0), PI, true)])
	L.append(["fin", func(): m.player.teleport(m.fin.to_global(Vector3(0, 0.3, 8.0)), PI, true)])
	L.append(["finlabs", func(): m.fin.go(1)])
	L.append(["finsky", func(): m.fin.go(2)])
	L.append(["mall", func():
		m.fin.go(0)
		m.player.teleport(Vector3(-8, 1.6, 45), -PI * 0.5, true)])
	for v in 6:
		L.append(["villa%d" % (v + 1), func():
			var w: Dictionary = m.villas.villas[v]
			var d: Vector3 = (w.door - w.step) * Vector3(1, 0, 1)
			m.player.teleport(w.door + d.normalized() * 2.4 + Vector3(0, 0.4, 0), atan2(-d.x, -d.z), true)])
	L.append(["hotel", func(): m.player.teleport(Vector3(214, 1.3, -118), -PI * 0.5, true)])
	L.append(["coffee", func(): m.player.teleport(Vector3(203.5, 1.6, 1.5), -PI * 0.5, true)])
	L.append(["mall2", func(): m.player.teleport(Vector3(20, 1.6, 28), -PI * 0.5, true)])
	L.append(["mallshop", func(): m.player.teleport(Vector3(20, 1.6, 7.2), -PI * 0.5, true)])
	L.append(["ourvilla", func(): m.player.teleport(at.call("villa") + Vector3(-3, 0.5, 14), PI, true)])
	return L


func rooms(m: Node) -> void:
	var I: Node = m.xmas.inside
	var none := []
	if m._args.has("probe"):
		for nm in ["coffee", "oldHouse", "mall", "hollow", "park", "mountain"]:
			var c := Vector3(m.spots[nm].x, 0, m.spots[nm].z)
			m.player.teleport(c + Vector3(0, 3, 0), 0.0)
			await frames(20)
			var sp: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
			var found := {}
			for dz in range(-24, 25, 2):
				for dx in range(-24, 60, 2):
					var top: float = m.xmas._heights.get_pixel(clampi(int(c.x + dx + 520), 0, 1039), clampi(int(c.z + dz + 520), 0, 1039)).r
					var q := PhysicsRayQueryParameters3D.create(Vector3(c.x + dx, top - 0.6, c.z + dz), Vector3(c.x + dx, -4, c.z + dz), 1)
					var h := sp.intersect_ray(q)
					if not h.is_empty() and top - h.position.y > 2.6 and top - h.position.y < 9.0:
						found["%.1f/%.1f" % [h.position.y, top]] = (found.get("%.1f/%.1f" % [h.position.y, top], []) as Array) + [Vector2(c.x + dx, c.z + dz)]
			for k in found:
				if found[k].size() > 5:
					print("   PROBE ", nm, " floor/roof ", k, " x", found[k].size(), " ", found[k][found[k].size() / 2])
	for pl in places(m):
		var n: int = I.made
		pl[1].call()
		await frames(50)
		var p: Vector3 = m.player.global_position
		var r = null
		for q in I.rooms:
			if is_instance_valid(q.node) and q.node.is_inside_tree() and I._covers(q, p + Vector3(0, 0.6, 0)):
				r = q
		print("   %-9s %s  %s" % [pl[0], p.round(), "tufts %d, wreaths %d, trees %d, snowflakes %d" % [r.tufts, r.wreaths, r.trees, r.flakes] if r else "nothing here: " + I.why])
		if r == null:
			none.append(pl[0])
		else:
			var q0: Vector3 = p
			await walk(m, 0.7)
			var a := m.player.global_position.distance_to(q0) as float
			if a < 0.25:
				m.player.yaw += PI
				await walk(m, 0.7)
				a = m.player.global_position.distance_to(q0)
			if a < 0.25:
				print("      cannot walk here! ", a)
				none.append(pl[0] + " (stuck)")
	ok(none.is_empty(), "every room is decorated, and you can still walk in it %s" % str(none))
	m.homes.inside = null
	m.player.teleport(Vector3(-20, 1.0, -100), 0.0)
	await frames(60)
	ok(not I.look(m.player.global_position + Vector3(0, 0.6, 0)), "the open air is not a room")


func look_in(m: Node, w: String) -> void:
	Settings.snow = 2
	Settings.xmas = true
	Settings.changed.emit()
	var cam := Camera3D.new()
	cam.far = 2000.0
	cam.fov = 78.0
	add_child(cam)
	if w == "door":
		var h: Dictionary = m.homes.homes[3]
		var f := Vector3(-sin(float(h.yaw)), 0, -cos(float(h.yaw)))
		m.player.teleport(h.step - f * 14.0, 0.0)
		cam.look_at_from_position(h.step - f * 1.2 + Vector3(1.6, 1.9, 0), h.step + f * 3.0 + Vector3(0, 1.4, 0), Vector3.UP)
	elif w == "prints":
		m.weather.flakes = 0.3
		for q in 2:
			m.player.teleport(m.xmas.tree.global_position + Vector3(9.0 - q * 1.4, 0.4, 19.0 - q), 0.35)
			await frames(20)
			await walk(m, 2.2)
		var p: Vector3 = m.player.global_position
		var b := Basis(Vector3.UP, m.player.yaw)
		print("[xmas] prints ", m.xmas.prints, " player ", p, " last ", m.xmas._pm.get_instance_transform(m.xmas._pi - 1), " ", m.xmas._pm.get_instance_custom_data(m.xmas._pi - 1), " now ", m.xmas._now, " vis ", m.xmas.get_node("Footprints").is_visible_in_tree())
		cam.fov = 60.0
		cam.look_at_from_position(p + b.z * 5.2 + b.x * 1.5 + Vector3(0, 1.7, 0), p + b.z * 0.4 + Vector3(0, 0.35, 0), Vector3.UP)
	else:
		for pl in places(m):
			if pl[0] == w:
				pl[1].call()
		await frames(14)
		var p: Vector3 = m.player.global_position + Vector3(0, 1.75, 0)
		var a: float = m.player.yaw + float(m._args.get("turn", "0"))
		cam.look_at_from_position(p, p + Vector3(-sin(a), -0.03, -cos(a)), Vector3.UP)
		m.player.body.visible = false
	cam.current = true
	m.hud.visible = false
