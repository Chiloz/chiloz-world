extends Node
## G6 "life and sound" test, run inside the real game (world, physics, water, lamps, animals, sound):
##   godot --headless --path godot -- --g6test
## Prints PASS / FAIL per check and quits with exit code 0 when everything passed. Never goes online.
## --g6demo=swim|dive|night|animals|lake|falls sets up a view for a screenshot (with --shot=...).

var main: Node
var player: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[g6test] PASS ", what)
	else:
		failed += 1
		print("[g6test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func put(p: Vector3, yaw := 0.0) -> void:
	player.teleport(p, yaw)
	player.velocity = Vector3.ZERO
	await frames(3)


## drop the player into water at (x, z): just under the surface
func into_water(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -40.0, z), main.water.LAYER)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	var s: float = hit.position.y if not hit.is_empty() else NAN
	player.global_position = Vector3(x, s - 1.0, z)
	player.velocity = Vector3.ZERO
	await frames(2)
	return s


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	await frames(4)
	var W: Node = main.water
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state

	# ---- 1. water: every pool, lake, stream and the sea is real water now
	var kinds := {}
	for b in W.bodies:
		kinds[b.kind] = kinds.get(b.kind, 0) + 1
	print("[g6test]   water bodies: ", kinds)
	ok(W.bodies.size() >= 8 and kinds.has("sea") and kinds.has("lake") and kinds.has("stream") and kinds.get("pool", 0) >= 4, "the sea, lakes, stream and pools are all water (%d bodies)" % W.bodies.size())
	var hq := PhysicsRayQueryParameters3D.create(Vector3(234, 5, -111), Vector3(234, -5, -111), 1)
	var hh := space.intersect_ray(hq)
	ok(not hh.is_empty() and hh.position.y < 0.2, "the hotel pool is no longer a solid grey slab (floor at %.2f)" % (hh.position.y if not hh.is_empty() else 99.0))
	var hs: float = W.surface_at(Vector3(234, -0.3, -111))
	ok(absf(hs - 0.54) < 0.1, "hotel pool surface found at %.2f" % hs)
	var mq := PhysicsRayQueryParameters3D.create(Vector3(28, 5, -318), Vector3(28, -20, -318), 1)
	var mh := space.intersect_ray(mq)
	ok(not mh.is_empty() and mh.position.y < -2.0, "the mountain lake is open water with a deep bed (bed at %.1f)" % (mh.position.y if not mh.is_empty() else 99.0))
	ok(W.shore.get("sea", PackedVector3Array()).size() > 20 and W.shore.get("lake", PackedVector3Array()).size() > 20, "shore points for the surf and lapping sounds")
	ok(is_nan(W.surface_at(Vector3(20, 1, -128))), "no water in the middle of KOPALA City")

	# ---- 2. swimming in the hotel pool
	await put(Vector3(232, 0.6, -111), 0.0)
	await into_water(234, -111)
	await secs(2.0)
	var fl: float = hs - player._height * 0.78
	ok(player.swimming and absf(player.global_position.y - fl) < 0.35, "swimming in the hotel pool, floating with the head out (y %.2f, float %.2f)" % [player.global_position.y, fl])
	player.touch_dive = true
	await secs(0.8)
	player.touch_dive = false
	ok(player.global_position.y < fl - 0.4 or player.is_on_floor(), "DIVE goes down to the bottom of the shallow pool (y %.2f)" % player.global_position.y)
	await secs(4.0)
	ok(player.swimming and absf(player.global_position.y - fl) < 0.4, "let go and you float back up (y %.2f)" % player.global_position.y)
	ok(main.sound.played.get("splash_small", 0) + main.sound.played.get("splash_in", 0) > 0, "a splash going in")
	# out by the shallow end (the beach-style slope on the hotel side)
	Input.action_press("move_left")
	player.yaw = 0.0
	for i in 240:
		await frames(1)
		if not player.swimming:
			break
	await secs(1.5)
	Input.action_release("move_left")
	ok(not player.swimming and player.global_position.y > hs - 0.6, "walk out up the shallow end (y %.2f)" % player.global_position.y)

	# ---- 3. the mountain lake: deep, fish, under water view
	await put(Vector3(28, 2, -300), PI)
	var ms: float = await into_water(28, -318)
	await secs(1.0)
	ok(player.swimming, "swimming in the mountain lake (surface %.2f)" % ms)
	player.touch_dive = true
	player.pitch = -0.9
	await secs(2.5)
	player.touch_dive = false
	await frames(3)
	ok(player.submerged and player.global_position.y < ms - 3.0, "dive deep in the mountain lake (y %.1f)" % player.global_position.y)
	main.player.spring.spring_length = 0.5
	await frames(6)
	ok(W.underwater, "under water: tint, fog and muffled sound (camera %.1f m deep)" % W.under_depth)
	main.player.spring.spring_length = 4.0
	ok(main.critters._schools.size() >= 4, "fish schools in the lakes (%d)" % main.critters._schools.size())
	await secs(0.5)
	ok(main.critters.fish.multimesh.visible_instance_count > 0, "fish swim near you (%d)" % main.critters.fish.multimesh.visible_instance_count)
	player.pitch = -0.15
	await put(Vector3(20, 0, -128))

	# ---- 4. street lights
	var L: Node = main.lamps
	ok(L.lamps.size() >= 165, "street lamps on every street of the master plan (%d)" % L.lamps.size())
	main.hour = 12.0
	await secs(1.2)
	ok(L._halo_mat.get_shader_parameter("amount") < 0.01, "lamps off at noon")
	var posts := L.get_children().filter(func(c): return c is MultiMeshInstance3D and c.multimesh.mesh is ArrayMesh)
	ok(posts.size() > 3 and posts.all(func(c): return c.visible), "the lamp posts stand there by day too (%d groups)" % posts.size())
	await put(Vector3(-195, 1, 104))
	main.hour = 21.0
	await secs(1.2)
	var lit: int = L.lights.filter(func(l): return l.visible).size()
	ok(L._halo_mat.get_shader_parameter("amount") > 0.6 and lit == L.lights.size(), "lamps on at 21:00, %d real lights lent to the nearest lamps" % lit)

	# ---- 5. animals and the statue
	var A: Node = main.life
	ok(A.animals.size() >= 14, "village animals spawned (%d of 16)" % A.animals.size())
	ok(A.statue != null and A.statue.global_position.distance_to(Vector3(-195, A.statue.global_position.y, 98)) < 1.0, "SILENT GOLDY stands on the civic square")
	var dog: Dictionary = {}
	for a in A.animals:
		if a.kind == "dog" and (dog.is_empty() or a.root.global_position.distance_to(player.global_position) < dog.root.global_position.distance_to(player.global_position)):
			dog = a
	var d0: float = dog.root.global_position.distance_to(player.global_position) if not dog.is_empty() else 999.0
	if not dog.is_empty() and d0 > 8.0:
		await put(dog.root.global_position + Vector3(6.0, 0.5, 0.0))
		d0 = dog.root.global_position.distance_to(player.global_position)
	await secs(4.0)
	var d1: float = dog.root.global_position.distance_to(player.global_position) if not dog.is_empty() else 999.0
	ok(d1 < d0 - 1.0 or d1 < 2.6, "a dog trots up to say hello (%.1f m -> %.1f m)" % [d0, d1])
	var offer: Dictionary = A.best(player.global_position)
	ok(not offer.is_empty() and String(offer.actions[0].label).contains("Pat"), "E: Pat the dog")

	# ---- 6. sound
	var S: Node = main.sound
	ok(AudioServer.get_bus_index("Ambience") > 0 and AudioServer.get_bus_index("Effects") > 0 and AudioServer.get_bus_index("UI") > 0, "audio buses: Ambience, Effects, UI")
	ok(S.beds.has("city") and S.beds.has("birds") and S.beds.has("woods") and S.beds.has("crickets"), "beds from his recordings + crickets")
	await put(Vector3(20, 0, -128))
	main.hour = 12.0
	await secs(4.0)
	var city_db: float = S.beds.city.volume_db
	var crick_db: float = S.beds.crickets.volume_db
	ok(city_db > -30.0 and crick_db < -40.0, "KOPALA by day: city wind on (%.0f dB), crickets off (%.0f dB)" % [city_db, crick_db])
	await put(Vector3(-23.5, 0.3, 160))
	main.hour = 22.0
	await secs(4.5)
	ok(S.beds.crickets.volume_db > -24.0 and S.beds.city.volume_db < -40.0, "the park at night: crickets (%.0f dB), no city wind (%.0f dB)" % [S.beds.crickets.volume_db, S.beds.city.volume_db])
	ok(main.critters.flies.multimesh.visible_instance_count > 0, "fireflies at night in the park")
	main.hour = 9.0
	await secs(1.0)
	ok(main.critters.birds.multimesh.visible_instance_count > 0, "birds over the park by day (%d)" % main.critters.birds.multimesh.visible_instance_count)
	var before: int = 0
	for k in S.played:
		if String(k).begins_with("step_"):
			before += S.played[k]
	await put(Vector3(20, 0, -128), 0.0)
	Input.action_press("move_forward")
	await secs(3.0)
	Input.action_release("move_forward")
	var after: int = 0
	for k in S.played:
		if String(k).begins_with("step_"):
			after += S.played[k]
	ok(after - before >= 3, "footsteps while walking (%d, surface %s)" % [after - before, S.last_surface])
	var hotel: Dictionary = main.spots.get("hotel", {})
	player.teleport(Vector3(206, 1.0, -110), 0.0, true)
	await frames(3)
	await secs(2.0)
	print("[g6test]   indoor at the hotel lobby: %.2f" % S.indoor)
	ok(S.indoor > 0.5, "inside the Samfya Grand the outside is muffled (indoor %.2f)" % S.indoor)
	Settings.set_sound("vol_master", 0.5)
	ok(absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.5)) < 0.1, "Volume slider sets the master bus")
	Settings.set_sound("vol_master", 0.9)

	print("[g6test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


## screenshots: --g6demo=swim|dive|night|animals|falls|lamps (with --shot=/tmp/x.png --shotframes=N)
func demo(m: Node, view: String) -> void:
	main = m
	player = m.player
	await frames(4)
	match view:
		"swim":
			main.hour = 16.0
			await put(Vector3(232, 0.6, -111), 0.0)
			await into_water(236, -104)
			player.yaw = 2.6
			player.pitch = -0.3
		"dive":
			main.hour = 13.0
			await into_water(28, -318)
			player.global_position.y -= 4.0
			player.touch_dive = true          # keep diving for the picture
			player.pitch = -0.2
			player.spring.spring_length = 2.4
		"falls":
			main.hour = 10.0
			await put(Vector3(24, 2, -297), 0.0)
			player.pitch = 0.12
		"night":
			main.hour = 20.5
			await put(Vector3(-195, 1, 85), 0.0)
			player.pitch = -0.05
		"city_night":
			main.hour = 21.0
			await put(Vector3(20, 0, -120), 0.0)
			player.pitch = 0.05
		"animals":
			main.hour = 10.0
			var A: Node = main.life
			for a in A.animals:
				print("[g6demo] ", a.kind, " at ", a.root.global_position.snapped(Vector3.ONE * 0.1), " size ", A._bounds(a.root).size.snapped(Vector3.ONE * 0.01))
			var cow: Node3D = A.animals[0].root
			var at := cow.global_position + Vector3(7.0, 0.0, 7.0)
			await put(at, 0.0)
			player.yaw = atan2(at.x - cow.global_position.x, at.z - cow.global_position.z)
			player.pitch = -0.2
		"goldy":
			main.hour = 11.0
			await put(Vector3(-195, 1, 106), 0.0)
			player.pitch = -0.05
		"park":
			main.hour = 21.5
			await put(Vector3(-40, 0.5, 170), -2.3)
	main.time_scale = 0.0
