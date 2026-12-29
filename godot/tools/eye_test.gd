extends Node
## --eyetest: finds the eye, dives, arrives in the sea city as your own character, swims, is stopped by walls, meets people, goes home.
## Lives on the root, because the world under it is changed twice.
var ok := 0
var bad := 0


static func start(main: Node) -> void:
	if main.get_tree().root.has_node("EyeTest"):      # second Kopala of the same test
		return
	var t: Node = load("res://tools/eye_test.gd").new()
	t.name = "EyeTest"
	main.get_tree().root.add_child.call_deferred(t)
	t.run.call_deferred(main)


func check(what: String, good: bool, more = "") -> void:
	ok += int(good)
	bad += int(not good)
	print("eyetest ", "ok   " if good else "FAIL ", what, " ", more)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func run(main: Node) -> void:
	await wait(3.0)
	if "--eyequit=reload" in OS.get_cmdline_user_args():       # Kopala twice, without the city between
		main.queue_free()
		get_tree().current_scene = null
		await wait(0.3)
		var l: Node = load("res://scenes/main.tscn").instantiate()
		get_tree().root.add_child(l)
		get_tree().current_scene = l
		await wait(25.0)
		return finish()
	var eye: Node3D = main.blue_eye
	check("the eye is at sea", eye != null and main.sea.sea_x(eye.position.z) + 1000.0 < eye.position.x)
	var pl: CharacterBody3D = main.player
	pl.teleport(Vector3(eye.position.x + 40.0, -0.8, eye.position.z), 0.0)
	await wait(4.0)
	check("still water at the eye", Vector2(pl.global_position.x - eye.position.x - 40.0, pl.global_position.z - eye.position.z).length() < 8.0, pl.global_position)
	check("it does not take you at the surface", not eye.gone)
	pl.global_position = Vector3(eye.position.x + 5.0, -7.0, eye.position.z)
	await wait(0.5)
	check("diving in the middle takes you", eye.gone)
	var t0 := Time.get_ticks_msec()
	var city: Node = null
	while Time.get_ticks_msec() - t0 < 240000:
		await wait(0.5)
		city = get_tree().current_scene
		if city != null and city.name.begins_with("Lost") and city.get("built"):
			break
	check("the sea city stands", city != null and city.get("built") == true, "%d ms" % (Time.get_ticks_msec() - t0))
	if city == null or not city.get("built"):
		return finish()
	if "--eyequit=city" in OS.get_cmdline_user_args():
		return finish()
	check("Kopala is gone from memory", not is_instance_valid(main))
	await wait(4.0)
	var d: CharacterBody3D = city.body
	check("your own character", d.who != null and d.who.id == Settings.character, d.who.id)
	var a := d.position
	d.touch_move = Vector2(0, -1)
	await wait(2.0)
	check("you swim forward", a.z - d.position.z > 8.0, a.z - d.position.z)
	d.touch_move = Vector2.ZERO
	d.position = Vector3(20, 60, 330)
	await wait(4.0)
	check("a soft pull down", d.position.y < 58.0 and d.position.y > 50.0, d.position.y)
	d.position = Vector3(0, -50, 330)
	await wait(0.2)
	check("never under the ground", d.position.y >= city.height(d.position.x, d.position.z) + 0.9)
	for q in city.people:
		if q.who in ["king", "guard", "fins", "mfinshi"] and not q.has("t"):
			var got := false
			for o in city.people:
				if o.who == q.who and o.has("t"):
					got = true
			if got:
				continue
			q.t = true
			city.words._hold = 0.0
			d.position = q.n.position + Vector3(0, 0, q.r * 0.8)
			await wait(0.4)
			check(q.who + " speaks", String(city.words.talk.text).begins_with(city.words.SAY[q.who][0]), String(city.words.talk.text).left(60))
			d.position = Vector3(300, 60, 500)
			await wait(0.3)
	for i in 3:
		city.ease_off()
	check("lighter in three steps", city.cam.far == 260.0 and not city._sun.shadow_enabled)
	city.words.toggle()
	check("Esc menu stops you", d.frozen)
	city.words.toggle()
	d.position = Vector3(0, 230, 400)
	t0 = Time.get_ticks_msec()
	var home: Node = null
	while Time.get_ticks_msec() - t0 < 300000:
		await wait(0.5)
		home = get_tree().current_scene
		if home != null and home.name == "Main" and home.get("blue_eye") != null and home.get("_spawned"):
			break
	await wait(3.0)
	check("home again in Kopala", home != null and home.name == "Main", "%d ms" % (Time.get_ticks_msec() - t0))
	check("the city is gone from memory", not is_instance_valid(city))
	if home != null and home.name == "Main":
		var p: Vector3 = home.player.global_position
		check("on the pier", Vector2(p.x - float(home.spots.pier.x), p.z - float(home.spots.pier.z)).length() < 12.0, p)
		check("the eye can take you again", home.blue_eye.gone == false)
	finish()


func finish() -> void:
	print("eyetest ", ok, "/", ok + bad)
	get_tree().quit(0 if bad == 0 else 1)
