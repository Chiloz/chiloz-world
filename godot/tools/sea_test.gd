extends Node
## 2026-12-19 open sea test, run inside the real game (pier, ship, sailing, far ocean, floating islands, reef base,
## sea life, the swimmers' current, the wet sand fix):
##   godot --headless --path godot -- --seatest
## Screenshots (with a screen): --seademo=pier|helm|sailing|isle|ontop|reef|sand
## Prints PASS / FAIL per check and quits with exit code 0 when everything passed. Never goes online.

var main: Node
var player: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[seatest] PASS ", what)
	else:
		failed += 1
		print("[seatest] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func wait_until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while t < limit:
		if cond.call():
			return true
		await frames(6)
		t += 0.1
	return cond.call()


func offer_labels() -> Array:
	var o: Dictionary = main.sea.best(player.global_position)
	return [] if o.is_empty() else o.actions.map(func(a): return String(a.label))


func run_offer(label: String) -> bool:
	var o: Dictionary = main.sea.best(player.global_position)
	if o.is_empty():
		return false
	for a in o.actions:
		if String(a.label) == label:
			a.run.call()
			return true
	return false


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	main.hour = 11.0
	Settings.use("high")
	await frames(10)
	var S: Node = main.sea
	var ship: Node3D = S.ship
	var Wa: Node = main.water

	# ---- 1. wet sand: wet at the water, dry inland (the old shader had it the other way round)
	var sh := FileAccess.get_file_as_string("res://shaders/sand.gdshaderinc")
	ok(not sh.contains("float wet = 1.0 - smoothstep(") and sh.contains("float damp = smoothstep("), "sand shader: wet at the water, dry inland")

	# ---- 2. far ocean, far seabed (and nothing of the islands loaded on land)
	var I0: Node = S.isles
	ok(I0.isles.size() >= 1 and int(I0.isles[0].state) == 0 and I0.isles[0].node == null, "on land the island is NOT loaded")
	ok(I0.loads == 0, "nothing of the islands was read at the start")
	ok(S.far_meshes.size() == 3, "the far ocean is laid (%d parts)" % S.far_meshes.size())
	var far := Vector3(2400.0, -3.0, 900.0)
	ok(not is_nan(Wa.surface_at(far)) and absf(Wa.surface_at(far) + 0.32) < 2.5, "you can swim 2.4 km out (surface %.2f)" % Wa.surface_at(far))
	var ff: float = S.far_floor_at(1500.0, 900.0)
	ok(ff < -55.0 and ff > -69.0, "the open sea is deep (%.1f m at 1.5 km out)" % ff)
	var seam: float = S.far_floor_at(2000.0, -250.0)
	ok(seam > -25.0, "a seamount rises under the first sky island (%.1f m)" % seam)
	var edge_old: float = main.deep.sea_floor(439.9, 0.0)
	var edge_new: float = S.far_floor_at(main.deep.sea_x(0.0) + 440.5, 0.0)
	ok(absf(edge_old - edge_new) < 0.6, "the far seabed meets the old one (%.2f vs %.2f)" % [edge_old, edge_new])
	ok(main.deep.floor_below(Vector3(2300.0, -20.0, 1950.0)) < -50.0, "the safety net knows the far seabed")
	var rf: float = main.deep.sea_floor(main.deep.REEF.x - main.deep.sea_x(main.deep.REEF.z), main.deep.REEF.z)
	ok(absf(rf - main.deep.REEF.y) < 0.05, "the reef base stands on flat seabed (%.2f)" % rf)

	# ---- 3. pier and boarding
	main.go("pier")
	await frames(10)
	ok(player.is_on_floor() or absf(player.global_position.y - 1.7) < 1.5, "Samfya Pier spot is on the pier (y %.2f)" % player.global_position.y)
	# walk to the end of the pier
	player.teleport(S.pier_end + Vector3(-1.0, 0.5, 0.0), -PI * 0.5, true)
	await frames(20)
	ok(absf(player.global_position.y - S.PIER_TOP) < 0.4, "the end of the pier holds you (y %.2f)" % player.global_position.y)
	ok(offer_labels().has("Board The Penguin") and offer_labels().has("Board The Bunny"), "at the end of the pier: board either ship (%s)" % str(offer_labels()))
	run_offer("Board The Penguin")
	await frames(20)
	ok(ship.has_on_deck(player.global_position) and player.is_on_floor(), "aboard and standing on the deck (%s)" % str(player.global_position.snapped(Vector3.ONE * 0.1)))
	# walk on the deck a little
	player.teleport(ship.helm_spot() + Vector3(0, 0.3, 0), 0.0, true)
	await frames(10)
	ok(offer_labels().has("Take the helm"), "at the wheel: Take the helm (%s)" % str(offer_labels()))
	run_offer("Take the helm")
	await frames(3)
	ok(ship.piloting and player.piloting, "at the helm")

	# ---- 4. sailing
	var start: Vector3 = ship.global_position
	Input.action_press("move_forward")
	await secs(3.0)
	Input.action_release("move_forward")
	ok(ship.sails > 0.9, "W raises the sails (%.2f)" % ship.sails)
	await secs(6.0)
	ok(ship.speed > 8.0 and ship.global_position.x > start.x + 40.0, "she sails out to sea (%.1f m/s, %.0f m)" % [ship.speed, ship.global_position.x - start.x])
	ok(player.global_position.distance_to(ship.helm_spot()) < 0.6, "you ride along at the wheel")
	var h0: float = ship.heading
	Input.action_press("move_left")
	await secs(2.0)
	Input.action_release("move_left")
	ok(absf(angle_difference(h0, ship.heading)) > 0.15, "A turns her (%.2f rad)" % angle_difference(h0, ship.heading))
	# shallow water stops her: point her at the beach
	ship.heading = -PI * 0.5
	ship._pos = Vector3(main.deep.sea_x(150.0) + 45.0, 0, 150.0)
	ship.sails = 1.0
	ship.speed = 10.0
	await secs(2.0)
	ok(ship.global_position.x - main.deep.sea_x(ship.global_position.z) >= ship.MIN_D - 0.5, "she can't run aground on the beach")
	# far out
	ship._pos = Vector3(1300.0, 0, -250.0)
	ship.heading = PI * 0.5
	ship.sails = 1.0
	ship.speed = ship.MAX_SPEED
	await secs(1.0)
	ok(player.camera.far >= 1700.0 or S._open > 0.0, "out at sea you see further (far %.0f)" % player.camera.far)

	# ---- 5. floating islands: streamed in only when near
	var I: Node = S.isles
	var got := await wait_until(func(): return int(I.isles[0].state) == 2, 40.0)
	ok(got, "sailing near, the island streams in (%.0f m away)" % Vector2(ship.global_position.x - I.isles[0].pos.x, ship.global_position.z - I.isles[0].pos.z).length())
	await secs(1.0)
	ok(I.isles[0].landing != Vector3.INF and I.isles[0].landing.y > 150.0, "the rope's top is on the island (y %.1f)" % (I.isles[0].landing.y if I.isles[0].landing != Vector3.INF else -1.0))
	# sail to the buoy and climb up
	var b: Vector3 = (I.isles[0].buoy as Node3D).global_position
	ship._pos = Vector3(b.x - 10.0, 0, b.z + 2.0)
	ship.speed = 0.0
	ship.sails = 0.0
	await frames(6)
	ok(offer_labels().has("Climb the sky rope"), "by the buoy: Climb the sky rope (%s)" % str(offer_labels()))
	run_offer("Climb the sky rope")
	await frames(30)
	ok(not player.piloting and player.global_position.y > 150.0 and player.is_on_floor(), "you stand on the floating island (y %.1f)" % player.global_position.y)
	ok(offer_labels().has("Slide down the rope"), "on top: Slide down the rope (%s)" % str(offer_labels()))
	run_offer("Slide down the rope")
	await frames(20)
	ok(ship.has_on_deck(player.global_position), "down the rope and back on the ship")
	# far away again: freed
	ship._pos = Vector3(1300.0, 0, 2400.0)
	await frames(10)
	player.teleport(ship.deck_spot(), 0.0, true)
	var freed := await wait_until(func(): return int(I.isles[0].state) == 0, 5.0)
	ok(freed and I.frees > 0, "sailing away, the island is freed again")

	# ---- 6. swimming out at sea next to the ship: no current; far from it: pushed back to the ship
	run_offer("Dive into the sea")
	await frames(30)
	ok(player.swimming, "dived off the ship: swimming far out at sea")
	var p0: Vector3 = player.global_position
	var push0: int = Wa.pushes
	await secs(1.0)
	ok(Wa.pushes == push0, "next to your ship there is no current")
	player.global_position = ship.global_position + Vector3(300.0, -4.0, 0.0)
	player.velocity = Vector3.ZERO
	await secs(2.0)
	ok(Wa.pushes > push0 and player.global_position.x < ship.global_position.x + 300.0, "too far from the ship: the current carries you back to it")
	player.global_position = ship.global_position + Vector3(0, -1.0, 9.0)
	player.global_position.y = -1.0
	await frames(10)
	ok(offer_labels().has("Climb aboard"), "swimming by the ship: Climb aboard (%s)" % str(offer_labels()))
	run_offer("Climb aboard")
	await frames(20)
	ok(ship.has_on_deck(player.global_position), "back aboard from the water")

	# ---- 7. reef base: loads only near it
	ok(S._reef_state == 0, "the reef base is not loaded far away")
	var R: Vector3 = main.deep.REEF
	player.global_position = R + Vector3(0, 20.0, -60.0)
	player.velocity = Vector3.ZERO
	var reef_in := await wait_until(func(): return S._reef_state == 2, 40.0)
	ok(reef_in and S.reef != null, "diving near it, the reef base streams in")
	if reef_in:
		var hub := S.reef.find_child("Hub_Dome_0", true, false) as Node3D
		ok(hub != null and absf(hub.global_position.y - R.y) < 1.5, "its domes stand on the seabed (y %.1f)" % (hub.global_position.y if hub else 0.0))
	# sea life near the reef
	await secs(1.5)
	ok(main.sea.life.alive > 0, "sea life swims near the reef base (%d)" % main.sea.life.alive)
	Settings.set_value("sea_life", false)
	await frames(3)
	for i in 2:                      # sea life looks once per drawn picture
		await get_tree().process_frame
	ok(main.sea.life.alive == 0, "Settings: Sea life off clears it")
	Settings.set_value("sea_life", true)
	ok(S._decor.size() >= 4, "seabed details are laid (%d)" % S._decor.size())

	# ---- 8. sail home
	player.teleport(ship.deck_spot(), 0.0, true)
	await frames(10)
	player.teleport(ship.helm_spot() + Vector3(0, 0.3, 0), 0.0, true)
	await frames(6)
	run_offer("Take the helm")
	await frames(3)
	ok(offer_labels().has("Sail home to Samfya Pier"), "far out at the wheel: Sail home (%s)" % str(offer_labels()))
	run_offer("Sail home to Samfya Pier")
	await frames(10)
	ok(ship.at_home(), "home at the pier")
	run_offer("Let go of the wheel")
	await frames(10)
	ok(not player.piloting and offer_labels().has("Go ashore"), "let go; at the pier: Go ashore (%s)" % str(offer_labels()))
	run_offer("Go ashore")
	await frames(20)
	ok(absf(player.global_position.y - S.PIER_TOP) < 0.5 and not ship.has_on_deck(player.global_position), "back on the pier")

	print("[seatest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


## screenshots: --seademo=pier|helm|sailing|isle|ontop|reef|sand
func demo(m: Node, what: String) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	main.hour = float(main._args.get("hour", "15.5"))
	await frames(10)
	var S: Node = main.sea
	var ship: Node3D = S.ship
	match what:
		"pier":
			player.teleport(S.pier_end + Vector3(-30.0, 0.5, -0.5), -PI * 0.5, true)
			player.yaw = -PI * 0.5 + 0.35
			player.pitch = -0.12
			player.spring.spring_length = 7.0
		"helm", "sailing":
			player.teleport(ship.deck_spot(), 0.0, true)
			await frames(4)
			ship.take_helm()
			if what == "sailing":
				ship._pos = Vector3(900.0, 0, -150.0)
				ship.heading = PI * 0.5 - 0.2
				ship.sails = 1.0
				ship.speed = ship.MAX_SPEED
				player.yaw = ship.heading + PI + 0.7
		"isle":
			ship._pos = Vector3(1560.0, 0, -120.0)
			ship.heading = PI * 0.5 + 0.25
			player.teleport(ship.deck_spot(), 0.0, true)
			await frames(4)
			ship.take_helm()
			player.yaw = ship.heading + PI
			await wait_until(func(): return int(S.isles.isles[0].state) == 2, 40.0)
			await secs(3.0)
			var cam := Camera3D.new()          # a look from the deck up at the island
			cam.far = 3000.0
			main.add_child(cam)
			cam.look_at_from_position(ship.global_position + Vector3(-14.0, 4.0, -10.0), S.isles.isles[0].pos + Vector3(0, 10.0, 0), Vector3.UP)
			cam.fov = 62.0
			cam.current = true
		"ontop":
			ship._pos = Vector3(1900.0, 0, -200.0)
			await frames(3)
			player.teleport(ship.deck_spot(), 0.0, true)
			await wait_until(func(): return int(S.isles.isles[0].state) == 2, 40.0)
			await secs(3.0)
			var isle: Dictionary = S.isles.isles[0]
			player.teleport(isle.landing + Vector3(0, 0.5, 0), 0.0, true)
			player.yaw = 0.0
			player.pitch = -0.2
			player.spring.spring_length = 9.0
		"reef":
			var R: Vector3 = main.deep.REEF
			player.global_position = R + Vector3(-10.0, 22.0, -70.0)
			await wait_until(func(): return S._reef_state == 2, 40.0)
			player.global_position = R + Vector3(-3.0, 9.0, -30.0)
			player.yaw = PI + 0.15
			player.pitch = -0.2
			player.spring.spring_length = 5.0
		"sand":
			player.teleport(Vector3(248.0, 1.0, -60.0), -PI * 0.5, true)
			player.yaw = -PI * 0.5 - 0.5
			player.pitch = -0.3
			player.spring.spring_length = 8.0
	await secs(2.0)
	if main._args.has("shot"):
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(String(main._args.shot))
		print("[seademo] saved ", main._args.shot)
		get_tree().quit()
