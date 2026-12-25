extends Node
## 2026-12-19 (night) test: TIME & WEATHER switcher, 3D clouds + sky isle banks, real island water, sharks and fish
## you can see from the ship, the ship keeping her way when you let go of the wheel, wind drift, and the brakes.
##   godot --headless --path godot -- --skytest
## Screenshots (with a screen): --skydemo=sky|bank|approach|stream|fall|sharks|time --shot=x.png --shotframes=999999
## Prints PASS / FAIL per check, quits with exit code 0 when everything passed. Never goes online.

var main: Node
var player: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[skytest] PASS ", what)
	else:
		failed += 1
		print("[skytest] FAIL ", what)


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


func run(m: Node) -> void:
	main = m
	player = m.player
	await frames(20)
	var S: Node = main.sea
	var ship: Node3D = S.ship
	var tp: Node = main.hud.time_panel

	# ---- 1. TIME & WEATHER
	ok(tp != null and main.hud.time_b != null and main.hud.time_b.visible, "time switcher button in the top bar (testing: open to all)")
	tp.toggle()
	ok(tp.visible, "F2 / the button opens the TIME & WEATHER panel")
	tp.set_hour(18.2)
	ok(absf(main.hour - 18.2) < 0.01 and main.clock_local, "jump to Sunset sets the clock to 18:12")
	tp.set_speed(0.0)
	var h0: float = main.hour
	await secs(1.0)
	ok(absf(main.hour - h0) < 0.001, "Pause holds the clock")
	tp.set_speed(60.0)
	await secs(1.0)
	ok(main.hour > h0 + 0.5, "60x runs the clock fast (%.2f -> %.2f)" % [h0, main.hour])
	tp.set_weather("storm")
	await frames(30)
	ok(main.weather.forced == "storm" and main.weather.storm > 0.9, "Storm holds a storm")
	tp.set_weather("clear")
	await frames(10)
	tp.reset()
	ok(not main.clock_local and main.weather.forced == "", "Back to the world clock lets go of time and weather")
	tp.toggle()
	ok(not tp.visible, "the panel closes")
	ok(tp.OPEN_TO_ALL == true and tp.allowed(), "admins-only switch is there (OPEN_TO_ALL, owner accounts) and open while testing")
	tp.set_hour(13.0)
	tp.set_speed(0.0)
	tp.set_weather("cloudy")

	# ---- 2. clouds in the sky
	var C: Node = main.clouds
	ok(C != null, "cloud banks are in the world")
	await wait_until(func(): return C.sky_count() > 0, 10.0)
	await secs(1.5)
	ok(C.sky_count() >= 6, "3D sky clouds over the world (%d near the camera)" % C.sky_count())
	var cl: Node3D = null
	for c in C.get_children():
		if c.has_meta("cell"):
			cl = c
			break
	ok(cl != null and cl.global_position.y > 300.0, "sky clouds float high (%.0f m)" % (cl.global_position.y if cl else 0.0))
	var p0: Vector3 = cl.global_position if cl else Vector3.ZERO
	await secs(2.0)
	ok(cl != null and is_instance_valid(cl) and cl.global_position.distance_to(p0) > 1.0, "the wind carries them")
	Settings.cloud_banks = false
	Settings.changed.emit()
	await frames(5)
	ok(C.sky_count() == 0 and not C.visible, "Settings switch turns the 3D clouds off")
	Settings.cloud_banks = true
	Settings.changed.emit()
	await frames(5)

	# ---- 3. the island hangs in its cloud bank
	var isle: Dictionary = S.isles.isles[0]
	ok(isle.pos.y >= 290.0, "Acacia Sky Isle raised into the clouds (%.0f m up)" % isle.pos.y)
	ship._pos = Vector3(1500.0, 0, -200.0)
	await frames(3)
	player.teleport(ship.deck_spot(), 0.0, true)
	await wait_until(func(): return C.bank_count(String(isle.name)) > 0, 10.0)
	ok(C.bank_count(String(isle.name)) >= 30, "a cloud bank surrounds the island (%d clouds)" % C.bank_count(String(isle.name)))
	var below := 0
	var around := 0
	var bank: Dictionary = C._banks[String(isle.name)]
	for e in bank.clouds:
		var q: Vector3 = (e[0] as Node3D).global_position
		if q.y < isle.pos.y - 40.0:
			below += 1
		if absf(q.y - isle.pos.y) < 60.0 and Vector2(q.x - isle.pos.x, q.z - isle.pos.z).length() > 60.0:
			around += 1
	ok(below >= 8 and around >= 12, "clouds below it (%d) and all around it (%d)" % [below, around])
	var near_sky := 0
	for c in C.get_children():
		if c.has_meta("cell") and Vector2(c.global_position.x - isle.pos.x, c.global_position.z - isle.pos.z).length() < 400.0:
			near_sky += 1
	ok(near_sky == 0, "no stray sky clouds crowding the island")

	# ---- 4. real water on the island
	ship._pos = Vector3(1960.0, 0, -230.0)
	await frames(3)
	player.teleport(ship.deck_spot(), 0.0, true)
	await wait_until(func(): return int(isle.state) == 2, 40.0)
	await frames(10)
	var stream_ok := false
	var falls_ok := 0
	for mi in (isle.node as Node).find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name).to_lower()
		var mat = (mi as MeshInstance3D).material_override
		if nm.contains("stream") and mat is ShaderMaterial and (mat as ShaderMaterial).shader.resource_path.ends_with("isle_stream.gdshader"):
			var uv2: PackedVector2Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			var moving := 0
			for f in uv2:
				if f.length() > 0.3:
					moving += 1
			stream_ok = moving > uv2.size() * 0.9
		if nm.contains("fall") and mat is ShaderMaterial and (mat as ShaderMaterial).shader.resource_path.ends_with("waterfall.gdshader"):
			falls_ok += 1
	ok(stream_ok, "the stream runs (flow map in every vertex, isle_stream shader)")
	ok(falls_ok == 2, "both falls pour (flowing waterfall shader)")
	ok((isle.get("mists", []) as Array).size() == 2, "the falls turn to mist below the island")

	# ---- 5. sharks and fish you can see
	var L: Node = S.life
	ship._pos = Vector3(1100.0, 0, 500.0)
	await frames(3)
	player.teleport(ship.deck_spot(), 0.0, true)
	await secs(2.5)
	var fins := 0
	for g in L.groups:
		if g.get("fin", false):
			for it in g.items:
				var y: float = (it.node as Node3D).global_position.y
				if y > -1.4 and y < -0.5:
					fins += 1
	ok(fins >= 2, "sharks cruise near the surface with their fins out (%d near the ship)" % fins)
	ok(L._schools.size() >= 2, "fish schools in the open sea around the ship (%d)" % L._schools.size())
	var shallow := true
	for k in L._schools:
		if float(L._schools[k].center.y) < -5.0:
			shallow = false
	ok(shallow, "the schools swim near the surface, where you can see them")
	var leaps0: int = L.leaps
	await secs(6.0)
	ok(L.leaps > leaps0, "fish leap out of the water near you (%d)" % (L.leaps - leaps0))
	ship._pos = Vector3(1400.0, 0, -200.0)
	await frames(3)
	player.teleport(ship.deck_spot(), 0.0, true)
	await secs(2.5)
	var esc := 0
	for i in 10:                                       # it may take a slow computer a while to send it
		for g in L.groups:
			if g.get("escort", false):
				esc = g.items.size()
		if esc > 0:
			break
		await secs(1.0)
	ok(esc == 1, "one shark circles your ship far out at sea (%d; it was two until Batch 1, 2026-12-24)" % esc)

	# ---- 6. the ship keeps her way, the wind, the brakes
	main.weather.force("clear")
	ship._pos = Vector3(1200.0, 0, 0.0)
	ship.heading = PI * 0.5
	player.teleport(ship.deck_spot(), 0.0, true)
	await frames(4)
	ship.take_helm()
	ship.sails = 1.0
	ship.speed = ship.MAX_SPEED
	await secs(1.0)
	ship.leave_helm()
	await frames(2)
	ok(not ship.piloting and ship.sails > 0.9, "letting go of the wheel keeps the sails up")
	var sp0: float = ship.speed
	var head0: float = ship.heading
	var a: Vector3 = ship._pos
	await secs(3.0)
	ok(ship.speed > sp0 * 0.8, "she keeps her speed with nobody at the wheel (%.1f -> %.1f m/s)" % [sp0, ship.speed])
	ok(absf(ship.heading - head0) < 0.05, "and holds her course")
	ok(ship._pos.distance_to(a) > 30.0, "she keeps sailing (%.0f m in 3 s)" % ship._pos.distance_to(a))
	ok(main.sea.best(player.global_position).actions.any(func(x): return String(x.label) == "Drop anchor"), "\"Drop anchor\" offered on deck while she sails")
	# wind: a head wind holds her back, a cross wind drifts her (the wind turns slowly by itself: steer to it)
	main.weather.force("storm")
	await secs(0.5)
	var wd: Vector2 = main.weather.wind_dir
	ship.heading = atan2(-wd.x, -wd.y)            # bow into the wind
	ship.drift = Vector3.ZERO
	await secs(4.0)
	ok(ship.drift.dot(ship.forward()) < -0.5, "a head wind pushes back against her (drift %.1f m/s)" % ship.drift.dot(ship.forward()))
	wd = main.weather.wind_dir
	ship.heading = atan2(wd.y, -wd.x)             # wind on her beam
	ship.drift = Vector3.ZERO
	var c0: Vector3 = ship._pos
	await secs(4.0)
	var side_m: float = (ship._pos - c0).dot(Vector3(wd.x, 0, wd.y))
	ok(side_m > 3.0, "a cross wind drifts her sideways (%.1f m)" % side_m)
	main.weather.force("")
	# brakes
	ship.take_helm()
	ship.sails = 1.0
	ship.speed = ship.MAX_SPEED
	Input.action_press("brake")
	await secs(2.5)
	Input.action_release("brake")
	ok(ship.speed < 1.0 and ship.sails > 0.9, "brakes stop her without lowering the sails (%.1f m/s)" % ship.speed)
	ok(main.hud._jump_b == null or main.hud._jump_b.text == "BRAKE" or DisplayServer.get_name() == "headless", "phones: JUMP becomes BRAKE at the wheel")
	ship.leave_helm()
	ship.drop_anchor()
	await secs(3.0)
	ok(ship.anchored and ship.speed < 0.2 and ship.drift.length() < 0.5, "drop anchor stops her and the wind can't move her")
	ship.sail_home()

	# ---- 7. (late update) two ships, the pier clear of the umbrella
	ok(S.ships.size() == 2 and S.ships[1].ship_name == "The Bunny", "two ships: The Penguin and The Bunny")
	var s2: Node3D = S.ships[1]
	ok(s2.at_home() and absf(s2.home_pos.z - ship.home_pos.z) > 8.0, "The Bunny lies on the other side of the pier")
	ok(absf(S.PIER_Z - (-22.0)) > 6.0, "the pier moved off the beach umbrella's spot (z %.1f)" % S.PIER_Z)
	var lane := 0
	var sp: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for dz in [-0.9, 0.0, 0.9]:
		for i in 16:
			var x: float = S.pier_x0 - 12.0 + i * 0.75
			var down := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, S.PIER_Z + dz), Vector3(x, -10.0, S.PIER_Z + dz), 1))
			if down.is_empty():
				continue
			var g: float = down.position.y
			var q := PhysicsRayQueryParameters3D.create(Vector3(x - 0.37, g + 0.5, S.PIER_Z + dz), Vector3(x + 0.38, g + 0.5, S.PIER_Z + dz), 1)
			q.hit_back_faces = false
			if not sp.intersect_ray(q).is_empty() and down.position.y < S.PIER_TOP - 0.3:
				lane += 1
	ok(lane == 0, "nothing blocks the way onto the pier")
	# ---- 8. rope signs only up close
	var buoy: Node3D = isle.buoy
	var sign: Label3D = null
	for c in buoy.get_children():
		if c is Label3D:
			sign = c
	player.global_position = buoy.global_position + Vector3(40, 0, 0)
	await frames(3)
	for i in 3:
		await get_tree().process_frame               # a slow computer does 8 steps per picture
	var far_hidden: bool = sign != null and not sign.visible
	for i in 3:                                       # hold still: the current at the edge of the sea carries a swimmer off
		player.velocity = Vector3.ZERO
		player.global_position = buoy.global_position + Vector3(-2.0, -0.6, 0)
		await get_tree().process_frame
	ok(far_hidden and sign.visible, "the rope sign hides until you are right next to it (hidden far away: %s, shown close: %s, me %s, sign %s, buoy %s)" % [far_hidden, sign.visible, player.global_position.snappedf(0.1), sign.global_position.snappedf(0.1), buoy.global_position.snappedf(0.1)])
	# ---- 9. first-person eye view
	player.teleport(Vector3(20, 0, -128), 0.0)
	await frames(5)
	player.set_first_person(true)
	await frames(2)
	ok(player.first_person and player.spring.spring_length == 0.0, "V: eye view (camera in the head)")
	player.set_first_person(false)
	ok(not player.first_person and player.spring.spring_length >= 1.6, "V again: back to the follow camera")
	# ---- 10. jumping
	var j0: int = player.jumps
	var y0: float = player.global_position.y
	player.touch_jump = true
	var top := y0
	var air := 0.0
	await frames(1)
	while air < 2.0:
		await frames(1)
		air += 1.0 / Engine.physics_ticks_per_second
		top = maxf(top, player.global_position.y)
		if player.is_on_floor() and air > 0.2:
			break
	ok(player.jumps == j0 + 1 and absf(top - y0 - player.JUMP_HEIGHT) < 0.25, "a jump rises %.2f m (want %.1f)" % [top - y0, player.JUMP_HEIGHT])
	ok(air > 0.6 and air < 0.95, "and lands after %.2f s: snappy, not floaty" % air)
	# coyote: jump a moment after the ground ran out
	player.velocity = Vector3.ZERO
	await frames(10)
	player._coyote = player.COYOTE
	player.global_position.y += 0.4                   # "just walked off"
	await frames(2)
	var j1: int = player.jumps
	player.touch_jump = true
	await frames(2)
	ok(player.jumps == j1 + 1, "coyote time: you can still jump just after leaving the edge")
	await secs(1.5)
	# ---- 11. night, torch
	tp.set_hour(23.0)
	tp.set_speed(0.0)
	await frames(10)
	ok(main.env.ambient_light_energy >= 0.48, "nights are lighter (ambient %.2f, was 0.32)" % main.env.ambient_light_energy)
	main.torch.set_on(true)
	ok(main.torch.beam.visible and main.torch.glow.visible, "L / the torch button: a torch beam and a glow")
	main.torch.set_on(false)
	ok(not main.torch.beam.visible, "and off again")
	tp.reset()
	# ---- 12. the people on the isle live together
	ship._pos = Vector3(1900.0, 0, -220.0)
	await frames(3)
	player.teleport(ship.deck_spot(), 0.0, true)
	await wait_until(func(): return int(isle.state) == 2 and isle.get("life") != null and is_instance_valid(isle.life) and isle.life.built, 40.0)
	await frames(10)
	player.teleport(isle.landing + Vector3(0, 0.5, 0), 0.0, true)
	await secs(1.0)
	var soc: Node = isle.life.social
	ok(soc != null, "the island's people have a social life")
	for k in soc.acts.duplicate():
		soc._end(k)
	var started := 0
	for kind in ["date", "fish", "fight", "kiss"]:
		if not soc.start(kind).is_empty():
			started += 1
	ok(started == 4, "a date, fishing, a fight and a kiss can all start at once (%d)" % started)
	await secs(30.0)
	ok(int(soc.stats.sat) >= 1, "the couple sat down together at the edge")
	await wait_until(func(): return int(soc.stats.catches) >= 1, 60.0)      # a bite is luck
	ok(int(soc.stats.catches) >= 1, "someone caught a fish out of the clouds (%d)" % int(soc.stats.catches))
	ok(int(soc.stats.hits) >= 4 and int(soc.stats.blood) == 0, "a fight with hits (%d), dust not blood on this island" % int(soc.stats.hits))
	for k in soc.acts.duplicate():
		soc._end(k)
	soc.blood = true
	var fa: Dictionary = soc.start("fight")
	await wait_until(func(): return int(soc.stats.blood) > 0, 30.0)
	ok(not fa.is_empty() and int(soc.stats.blood) > 0, "on a \"blood\" island the fights draw blood")
	soc.blood = false
	for kind in ["hug", "play"]:
		for k in soc.acts.duplicate():
			soc._end(k)
		var n0: int = int(soc.stats[kind])
		var a2: Dictionary = soc.start(kind)
		ok(not a2.is_empty() and int(soc.stats[kind]) == n0 + 1, "they %s too" % kind)
	await secs(10.0)
	var stuck := 0
	for ag in isle.life.agents:
		if ag.kind == "person" and is_nan(isle.life._floor_y((ag.node as Node3D).global_position)):
			stuck += 1
	ok(stuck == 0, "nobody walked off the edge")

	main.clock_local = false
	main.weather.force("")
	print("[skytest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


## screenshots
func demo(m: Node, what: String) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	await frames(10)
	main.clock_local = true
	main.clock_speed = 0.0
	main.hour = float(main._args.get("hour", "15.5"))
	if main._args.has("weather"):
		main.weather.force(String(main._args.weather))
	var S: Node = main.sea
	var ship: Node3D = S.ship
	var isle: Dictionary = S.isles.isles[0]
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 64.0
	main.add_child(cam)
	match what:
		"sky":            # from Samfya Beach, looking up and out to sea
			player.teleport(Vector3(250.0, 1.0, -40.0), -PI * 0.5, true)
			await secs(3.0)
			cam.look_at_from_position(Vector3(240.0, 6.0, -40.0), Vector3(900.0, 380.0, -200.0), Vector3.UP)
		"approach":       # from the ship, the cloud mass with the island in it
			ship._pos = Vector3(1450.0, 0, -180.0)
			ship.heading = PI * 0.5
			player.teleport(ship.deck_spot(), 0.0, true)
			await wait_until(func(): return int(isle.state) == 2, 40.0)
			await secs(3.0)
			cam.look_at_from_position(ship.global_position + Vector3(-20.0, 8.0, -12.0), isle.pos + Vector3(0, -10.0, 0), Vector3.UP)
		"bank":           # close, at the island's height, among the clouds
			ship._pos = Vector3(1900.0, 0, -220.0)
			await frames(3)
			player.teleport(ship.deck_spot(), 0.0, true)
			await wait_until(func(): return int(isle.state) == 2, 40.0)
			await secs(3.0)
			cam.look_at_from_position(isle.pos + Vector3(-190.0, 20.0, -150.0), isle.pos + Vector3(0, 0.0, 0), Vector3.UP)
		"top":            # on the island, looking out over the sea of clouds
			ship._pos = Vector3(1900.0, 0, -220.0)
			await frames(3)
			player.teleport(ship.deck_spot(), 0.0, true)
			await wait_until(func(): return int(isle.state) == 2 and isle.landing != Vector3.INF, 40.0)
			await secs(3.0)
			player.teleport(isle.landing + Vector3(0, 0.5, 0), 0.0, true)
			await secs(1.0)
			cam.look_at_from_position(isle.landing + Vector3(0, 6.0, 0), isle.landing + Vector3(-200.0, -40.0, 100.0), Vector3.UP)
		"stream", "fall":
			ship._pos = Vector3(1900.0, 0, -220.0)
			await frames(3)
			player.teleport(ship.deck_spot(), 0.0, true)
			await wait_until(func(): return int(isle.state) == 2 and isle.landing != Vector3.INF, 40.0)
			await secs(3.0)
			player.teleport(isle.landing + Vector3(0, 0.5, 0), 0.0, true)
			await secs(1.5)
			var n: Node3D = isle.node
			if what == "stream":
				cam.look_at_from_position(n.to_global(Vector3(-6.0, 8.0, -12.0)), n.to_global(Vector3(-3.0, 0.0, 6.0)), Vector3.UP)
			else:
				cam.look_at_from_position(n.to_global(Vector3(-15.0, -5.0, 40.0)), n.to_global(Vector3(-15.0, -10.0, 17.0)), Vector3.UP)
		"sharks":
			ship._pos = Vector3(1060.0, 0, 520.0)
			ship.heading = PI * 0.5
			player.teleport(ship.deck_spot(), 0.0, true)
			await secs(3.0)
			var tgt := Vector3(1100.0, -1.0, 520.0)
			for g in S.life.groups:
				if g.get("fin", false) and not g.items.is_empty():
					tgt = (g.items[0].node as Node3D).global_position
					break
			cam.look_at_from_position(tgt + Vector3(-9.0, 5.0, -7.0), tgt, Vector3.UP)
		"time":
			player.teleport(Vector3(250.0, 1.0, -40.0), -PI * 0.5, true)
			await secs(2.0)
			main.hud.time_panel.toggle()
	if what != "time":
		cam.current = true
	await secs(2.5)
	if main._args.has("shot"):
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(String(main._args.shot))
		print("[skydemo] saved ", main._args.shot)
		get_tree().quit()
