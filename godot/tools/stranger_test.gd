extends Node
## --stranger --to=/folder (2026-12-24, job 4): plays the game like somebody who never saw it, on the REAL screen: only keys and mouse clicks,
## no shortcuts into the code (except being put down at a place when the walk there would take minutes). A picture and a line per step.
##   XDG_DATA_HOME=$(mktemp -d) godot --path godot --resolution 1280x720 -- --stranger --to=/tmp/s --noupdate --netbase=http://127.0.0.1:9199
var main: Node
var P: CharacterBody3D
var n := 0
var done := 0
var bad := 0


func note(ok: bool, what: String) -> void:
	done += 1
	bad += int(not ok)
	print("[stranger] %s %s" % ["ok  " if ok else "HMM ", what])


func secs(s: float) -> void:
	for i in int(s * 60):
		await get_tree().physics_frame


func shot(what: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	n += 1
	var f := "%02d_%s.jpg" % [n, what]
	get_viewport().get_texture().get_image().save_jpg(String(main._args.get("to", "/tmp")).path_join(f), 0.88)
	print("[stranger]      %s | %s | offer: %s | fps %d" % [f, P.global_position.snappedf(0.1), main._offer.get("sig", "-"), Engine.get_frames_per_second()])


func key(k: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.pressed = down
	Input.parse_input_event(e)


func tap(k: int) -> void:
	key(k, true)
	await secs(0.15)
	key(k, false)
	await secs(0.35)


func hold(k: int, s: float, with := 0) -> void:
	key(k, true)
	if with != 0:
		key(with, true)
	await secs(s)
	key(k, false)
	if with != 0:
		key(with, false)
	await secs(0.2)


## a real mouse click on the first visible button that says this
func click(text: String) -> bool:
	for b in get_tree().root.find_children("*", "Button", true, false):
		if not (b as Button).is_visible_in_tree() or (b as Button).disabled:
			continue
		var t := String(b.text)
		for l in b.find_children("*", "Label", true, false):
			t += " " + String(l.text)
		if (t.strip_edges() != text) if text.length() < 3 and not text.begins_with("K") else not t.to_lower().contains(text.to_lower()):
			continue
		var at: Vector2 = b.get_global_rect().get_center()
		var sc: Node = b.get_parent()
		while sc and not sc is ScrollContainer:
			sc = sc.get_parent()
		if sc:
			(sc as ScrollContainer).ensure_control_visible(b)
			await secs(0.1)
			at = b.get_global_rect().get_center()
		at = get_viewport().get_screen_transform() * at
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.position = at
			e.global_position = at
			e.pressed = down
			Input.parse_input_event(e)
			await secs(0.08)
		await secs(0.4)
		return true
	print("[stranger]      no button says \"%s\"" % text)
	return false


func toward(p: Vector3, s: float, run := true) -> float:
	key(KEY_W, true)
	if run:
		key(KEY_SHIFT, true)
	for i in int(s * 60):
		var d := p - P.global_position
		if Vector2(d.x, d.z).length() < 1.2:
			break
		P.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await secs(0.3)
	return Vector2(p.x - P.global_position.x, p.z - P.global_position.z).length()


func offers(t: String) -> bool:
	return String(main._offer.get("sig", "")).to_lower().contains(t.to_lower())


func run(m: Node) -> void:
	main = m
	P = m.player
	DirAccess.make_dir_recursive_absolute(String(main._args.get("to", "/tmp")))
	match String(main._args.get("part", "")):
		"inside":
			await _inside()
			return
		"again":
			await _again()
			return
	await secs(2.0)
	await shot("first_sight")
	var p0 := P.global_position
	await hold(KEY_W, 3.0)
	note(P.global_position.distance_to(p0) > 3.0, "W walks (%.1f m)" % P.global_position.distance_to(p0))
	await hold(KEY_W, 2.0, KEY_SHIFT)
	await tap(KEY_SPACE)
	await shot("walked")
	# ---- somebody to talk to
	var best: Node3D = null
	for q in main.residents.people:
		if q.node.visible and (best == null or q.node.global_position.distance_to(P.global_position) < best.global_position.distance_to(P.global_position)):
			best = q.node
	if best:
		for i in 5:
			await toward(best.global_position, 4.0)
			if offers("talk"):
				break
		await shot("met_somebody")
		note(offers("talk"), "a resident can be talked to")
		await tap(KEY_E)
		await secs(1.0)
		await shot("talking")
		await tap(KEY_ESCAPE)
		await secs(0.5)
	# ---- the panels
	await tap(KEY_Q)
	await shot("journal")
	await tap(KEY_Q)
	await tap(KEY_TAB)
	await shot("bag")
	await tap(KEY_TAB)
	await tap(KEY_N)
	await shot("big_map")
	await tap(KEY_N)
	note(await click("CHALLENGES"), "the CHALLENGES button")
	await shot("challenges")
	await tap(KEY_ESCAPE)
	# ---- the story: the star on the map leads to Mama Bwalya
	P.teleport(Vector3(20.0, P.global_position.y + 0.3, -128.0), 0.0, true)
	await secs(1.0)
	await toward(Vector3(25.0, 0, -123.5), 8.0, false)
	await shot("mama_bwalya")
	note(offers("talk") or offers("bwalya"), "Mama Bwalya can be talked to")
	await tap(KEY_E)
	await secs(1.0)
	await shot("story_scene")
	for i in 14:
		await tap(KEY_E)
		await secs(0.3)
	await shot("story_after")
	await tap(KEY_ESCAPE)
	# ---- travel by mouse, shop and eat
	await tap(KEY_M)
	await shot("travel")
	note(await click("Riverdale Mall"), "Travel to the mall by mouse")
	await secs(2.0)
	await shot("mall")
	note(P.global_position.distance_to(Vector3(-42, 0, 45)) < 30.0, "I am at the mall")
	var shop: Dictionary = {}
	for s in main.game.sites if main.game.get("sites") else []:
		if shop.is_empty() or Vector2(s.pos.x - P.global_position.x, s.pos.z - P.global_position.z).length() < Vector2(shop.pos.x - P.global_position.x, shop.pos.z - P.global_position.z).length():
			shop = s
	if not shop.is_empty():
		await toward(Vector3(shop.pos.x, 0, shop.pos.z), 14.0)
		await shot("at_a_shop")
		await tap(KEY_E)
		await secs(0.6)
		await shot("shop_open")
		var k0: float = main.game.inv.k
		note(await click("Buy"), "something can be bought")
		await shot("bought")
		note(main.game.inv.k < k0, "it cost money (K%s -> K%s)" % [k0, main.game.inv.k])
		await tap(KEY_ESCAPE)
		await tap(KEY_TAB)
		await shot("bag_after")
		if not await click("Eat"):
			await click("Drink")
		await shot("eating")
		await tap(KEY_ESCAPE)
	# ---- the beach and the sea
	await tap(KEY_M)
	await click("Samfya Beach")
	await secs(2.0)
	await shot("beach")
	await toward(P.global_position + Vector3(60, 0, 0), 16.0)
	await shot("in_the_sea")
	note(P.swimming, "I swim")
	await hold(KEY_C, 2.0, KEY_W)
	await shot("under_water")
	# ---- a ship
	await tap(KEY_M)
	await click("Samfya Pier")
	await secs(2.0)
	await toward(main.sea.pier_end, 14.0)
	await shot("pier")
	note(offers("board"), "a ship can be boarded at the pier")
	await tap(KEY_E)
	await secs(2.0)
	await toward(main.sea.cur.helm_spot(), 6.0, false)
	await shot("on_deck")
	await tap(KEY_E)
	await secs(0.5)
	note(main.sea.cur.piloting, "I have the wheel")
	await hold(KEY_W, 3.0)
	await secs(9.0)
	await shot("sailing")
	note(main.sea.cur.speed > 1.0, "she sails (%.0f km/h)" % (main.sea.cur.speed * 3.6))
	await tap(KEY_E)
	# ---- the cruise terminal
	await tap(KEY_M)
	await click("Cruise Terminal")
	await secs(3.0)
	await shot("cruise_terminal")
	# ---- the tower and its lift
	await tap(KEY_M)
	await click("KOPALA City")
	await secs(2.0)
	P.teleport(main.tower.at(0, main.tower.meta.elevator.exit_spawn_local), PI, true)
	await secs(2.0)
	await shot("tower_lobby")
	note(offers("lift") or offers("floor") or offers("elevator"), "the lift is offered")
	await tap(KEY_E)
	await secs(0.6)
	await shot("lift_panel")
	if not await click("Library"):
		await click("7")
	await secs(9.0)
	await shot("floor_after_lift")
	note(main.tower.level > 0, "the lift took me up (level %d)" % main.tower.level)
	# ---- the Oceanarium
	main.oceanarium.open_up()
	P.teleport(main.oceanarium.to_global(Vector3(0, 0.3, -30.0)), PI, true)
	main.tower.level = -1
	await secs(3.0)
	await shot("oceanarium_door")
	P.teleport(main.oceanarium.to_global(Vector3(0, 0.3, -5.0)), PI, true)
	await secs(2.0)
	await shot("oceanarium_hall")
	# ---- traffic, home, night
	await tap(KEY_M)
	await click("Mini Town")
	await secs(2.0)
	await shot("mini_town")
	var h: Dictionary = main.homes.homes[0]
	P.teleport(h.step + Vector3(0, 0.3, 0), 0.0)
	await secs(0.6)
	await shot("a_front_door")
	await tap(KEY_E)
	await secs(2.0)
	await shot("in_a_house")
	note(main.homes.inside != null, "I am inside a house")
	# ---- settings, signing in
	await tap(KEY_M)
	await click("KOPALA City")
	await secs(1.5)
	note(await click("Sign in"), "the Sign in button")
	await secs(0.6)
	await shot("sign_in")
	await tap(KEY_ESCAPE)
	main.hud.toggle_settings()
	await secs(0.5)
	await shot("settings")
	main.hud.toggle_settings()
	main.hour = 21.0
	await secs(2.0)
	await shot("night")
	print("[stranger] ALL DONE %d steps, %d to look at; money K%s" % [done, bad, main.game.inv.k])
	get_tree().quit(0)


func _end() -> void:
	print("[stranger] ALL DONE %d steps, %d to look at; money K%s" % [done, bad, main.game.inv.k])
	get_tree().quit(0)


## --part=inside: a new guest account, a shop and something to eat, the tower on foot and its lift, a house
func _inside() -> void:
	await secs(2.0)
	for i in 12:                                             # the loading picture is still up at first
		await click("Sign in")
		await secs(1.0)
		if await click("Play as guest"):
			break
		await secs(1.0)
	for i in 20:
		if get_node("/root/Net").signed_in():
			break
		await secs(1.0)
	note(get_node("/root/Net").signed_in(), "a new guest account")
	await shot("account")
	await tap(KEY_ESCAPE)
	var shop: Dictionary = {}
	for s in main.game.sites:
		if s.shop != "" and shop.is_empty() and P.global_position.y > -50.0:
			shop = s
	P.teleport(shop.pos + Vector3(0, 0.3, 0), 0.0, true)
	await secs(2.0)
	await shot("at_a_shop")
	note(String(main._offer.get("sig", "")) != "", "%s offers something" % shop.name)
	await tap(KEY_E)
	await secs(0.8)
	await shot("shop_open")
	var k0: int = main.game.inv.k
	for w in ["Buy", "K3", "K4", "K5", "K6", "K8"]:
		if await click(w) and main.game.inv.k < k0:
			break
	note(main.game.inv.k < k0, "it cost money (K%s -> K%s)" % [k0, main.game.inv.k])
	await tap(KEY_ESCAPE)
	await tap(KEY_TAB)
	await shot("bag_after")
	var full: int = main.game.inv.kinds()
	if not await click("Eat"):
		await click("Drink")
	note(main.game.inv.kinds() < full, "eaten")
	await tap(KEY_ESCAPE)
	var T: Node = main.tower
	P.teleport(T.base + Vector3(0, 0.1, 36), 0.0, true)
	await secs(4.0)
	await shot("tower_doors")
	await toward(T.base + Vector3(0, 0, 21), 8.0, false)
	await secs(1.0)
	note(T.level == 0, "walked into JOKACHI TOWER")
	await shot("lobby")
	P.teleport(T.at(0, [-1.9, 0.0, 1.4]), 0.0, true)
	await secs(0.6)
	note(offers("lift"), "the lift is offered")
	await tap(KEY_E)
	await secs(7.0)
	await shot("lift_panel")
	await click("7")
	for i in 40:
		if T.level == 7 and not T.lift.busy:
			break
		await secs(1.0)
	note(T.level == 7, "the lift took me up (level %d)" % T.level)
	await shot("floor_after_lift")
	await tap(KEY_M)
	await click("Mini Town")
	await secs(2.0)
	var h: Dictionary = main.homes.homes[0]
	P.teleport(h.step + Vector3(0, 0.3, 0), 0.0)
	await secs(0.5)
	await toward(h.door, 3.0, false)
	await shot("a_front_door")
	await tap(KEY_E)
	await secs(2.0)
	note(main.homes.inside != null, "I am inside a house")
	await shot("in_a_house")
	main.homes.leave()
	await secs(1.5)
	await shot("out_again")
	await _end()


## --part=again: the next start with the same folder (with or without a connection): who am I, and is my money still there?
func _again() -> void:
	await secs(9.0)
	var N: Node = get_node("/root/Net")
	print("[stranger]      signed in %s · %s · slot %s · K%s · story %s" % [N.signed_in(), N.get("status"), GameData.slot, main.game.inv.k, main.story.get("step")])
	await shot("again")
	await _end()
