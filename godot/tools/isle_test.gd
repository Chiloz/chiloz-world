extends Node
## 2026-12-19 UI update test, run inside the real game: life on the sky isle (Kenney residents and pets, talking,
## petting), the Cloud Steps course (blocks, coins, a real run with physics jumps, the net, the arena, the sky chest),
## the found-isles list, and the new HUD (Travel popup, tabbed Settings, Esc).
##   godot --headless --path godot -- --isletest
## Screenshots (with a screen): --isledemo=life|steps|arena|pets --shot=x.png --shotframes=999999
## Prints PASS / FAIL per check, quits with exit code 0 when everything passed. Never goes online. The player's own
## sky-isle save (user://chiloz/<slot>/skyisles.json) is put back as it was afterwards.

var main: Node
var player: Node
var passed := 0
var failed := 0
var _saved = null


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[isletest] PASS ", what)
	else:
		failed += 1
		print("[isletest] FAIL ", what)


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


func offer() -> Dictionary:
	return main.sea.best(player.global_position)


func labels() -> Array:
	var o := offer()
	return [] if o.is_empty() else o.actions.map(func(a): return String(a.label))


func run_offer(label: String) -> bool:
	var o := offer()
	for a in o.get("actions", []):
		if String(a.label) == label:
			a.run.call()
			return true
	return false


## sail close, wait for the island and its life, stand on it
func _go_up() -> Dictionary:
	var S: Node = main.sea
	S.ship._pos = Vector3(1900.0, 0, -200.0)
	await frames(3)
	player.teleport(S.ship.deck_spot(), 0.0, true)
	await wait_until(func(): return int(S.isles.isles[0].state) == 2, 150.0)
	var isle: Dictionary = S.isles.isles[0]
	await wait_until(func(): return isle.get("life") != null and isle.life.built, 60.0)
	return isle


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	main.hour = 11.0
	_saved = GameData.load_save("skyisles")
	GameData.write_save("skyisles", {})
	await frames(10)

	# ---- 1. the island streams in with its life
	var isle := await _go_up()
	var L: Node = isle.get("life")
	ok(L != null and L.built, "the island streamed in and its life was built")
	if L == null or not L.built:
		_end()
		return
	ok(L.ground.size() >= 20, "open ground found on the island (%d spots)" % L.ground.size())
	var people: Array = L.agents.filter(func(a): return a.kind == "person")
	var pets: Array = L.agents.filter(func(a): return a.kind == "pet")
	ok(people.size() == L.PEOPLE.size(), "%d Kenney residents live there" % people.size())
	ok(pets.size() == L.PETS.size(), "%d Kenney pets live there" % pets.size())
	var animated: Array = L.agents.filter(func(a): return a.ap != null and (a.ap as AnimationPlayer).has_animation("walk"))
	ok(animated.size() == L.agents.size(), "every resident and pet has its walk animation (%d/%d)" % [animated.size(), L.agents.size()])
	ok(GameData.load_save("skyisles").get("found", []).has(isle.name), "the island is remembered as found")
	ok(main.sea.isles.found_list().has(isle.name), "found_list() has it for the Travel popup")

	# ---- 2. they walk around and stay on the island
	player.teleport(isle.landing + Vector3(0, 0.5, 0), 0.0, true)
	await frames(5)
	var before: Array = L.agents.map(func(a): return (a.node as Node3D).global_position)
	await secs(8.0)
	var moved := 0
	var on_ground := 0
	for i in L.agents.size():
		var p: Vector3 = (L.agents[i].node as Node3D).global_position
		if p.distance_to(before[i]) > 0.5:
			moved += 1
		if not is_nan(L._floor_y(p)) and absf(L._floor_y(p) - p.y) < 0.3:
			on_ground += 1
	ok(moved >= L.agents.size() / 3, "they stroll around (%d of %d moved in 8 s)" % [moved, L.agents.size()])
	ok(on_ground == L.agents.size(), "everyone is still standing on the island's ground (%d/%d)" % [on_ground, L.agents.size()])
	var bunny: Dictionary = L.agents.filter(func(a): return a.name == "Bunny")[0]
	var penguin: Dictionary = L.agents.filter(func(a): return a.name == "Penguin")[0]
	ok((bunny.node as Node3D).global_position.distance_to((penguin.node as Node3D).global_position) < 6.0, "Penguin sticks close to Bunny")

	# ---- 3. talking and petting
	var mw: Dictionary = L.agents.filter(func(a): return a.name == "Mwila")[0]
	player.global_position = (mw.node as Node3D).global_position + Vector3(1.2, 0.2, 0)
	await frames(3)
	ok(labels().has("Talk to Mwila"), "next to Mwila: Talk to Mwila (%s)" % str(labels()))
	run_offer("Talk to Mwila")
	await frames(2)
	ok(main.hud.toast_l.visible and main.hud.toast_l.text.contains("Mwila"), "she answers (%s)" % main.hud.toast_l.text.strip_edges())
	var p0: Vector3 = (mw.node as Node3D).global_position
	await secs(1.0)
	ok((mw.node as Node3D).global_position.distance_to(p0) < 0.05, "she stands still while talking")
	player.global_position = (bunny.node as Node3D).global_position + Vector3(0.9, 0.2, 0)
	await frames(3)
	ok(labels().has("Pet Bunny"), "next to Bunny: Pet Bunny (%s)" % str(labels()))
	var kids: int = L.get_child_count()
	run_offer("Pet Bunny")
	await frames(2)
	ok(L.get_child_count() > kids, "hearts pop up over Bunny")
	var keeper: Dictionary = L.agents.filter(func(a): return a.keeper)[0]
	player.global_position = (keeper.node as Node3D).global_position + Vector3(1.0, 0.2, 0)
	await frames(3)
	ok(labels().has("Take me to the Cloud Steps"), "the Sky Keeper offers the Cloud Steps (%s)" % str(labels()))

	# ---- 4. the course is built and can be jumped (geometry)
	ok(L.blocks.size() == L.STEPS.size() and L.coins.size() == L.STEPS.size(), "%d blocks with a coin each" % L.blocks.size())
	var worst_gap := 0.0
	var worst_rise := 0.0
	var prev_top: Vector3 = L.start
	var prev_w := 0.0
	for b in L.blocks:
		var top: Vector3 = b.top
		var gap := Vector2(top.x - prev_top.x, top.z - prev_top.z).length() - prev_w * 0.5 - float(b.w) * 0.5
		worst_gap = maxf(worst_gap, gap)
		worst_rise = maxf(worst_rise, top.y - prev_top.y)
		prev_top = top
		prev_w = float(b.w)
	ok(worst_gap < 5.2 and worst_rise < 0.9, "every gap is jumpable when running (widest %.1f m, highest step %.1f m)" % [worst_gap, worst_rise])
	ok(L.chest != null and L.spring != null and L.trophy_l != null, "the arena has the sky chest, the spring and the trophy")

	# ---- 5. a real run: the player runs and jumps block to block (physics), the clock and the coins
	L.blocks.map(func(b): return b)       # (keep the moving blocks still for a fair, repeatable test)
	var movers: Array = L.blocks.filter(func(b): return b.mover != "")
	for b in movers:
		b.mover_saved = b.mover
		b.mover = ""
		(b.body as Node3D).global_position = b.base
	await frames(2)
	var dir := Vector3(L.start.x - L.centre.x, 0, L.start.z - L.centre.z).normalized()
	player.teleport(L.start - dir * 1.5 + Vector3(0, 0.3, 0), atan2(-dir.x, -dir.z), true)
	await frames(10)
	var reached := 0
	for i in L.blocks.size():
		var b: Dictionary = L.blocks[i]
		var land := await _jump_to(b)
		if not land:
			break
		reached += 1
	ok(L.running or L.finished, "stepping onto the first block started the clock")
	ok(reached == L.blocks.size(), "the player ran and jumped across all %d blocks for real (made %d)" % [L.blocks.size(), reached])
	ok(L.run_coins >= reached - 1, "coins grabbed on the way (%d)" % L.run_coins)
	var arena_land := await _jump_to({"top": L.arena, "w": 6.0, "body": null})
	await frames(5)
	ok(arena_land and L.finished and not L.running, "landed on the arena: run finished in %.1f s" % L.run_t)
	ok(float(GameData.load_save("skyisles").get("best", {}).get(isle.name, 0.0)) > 0.0, "the best time is saved")
	ok(L.trophy_l.text.contains("s"), "the trophy shows it (%s)" % L.trophy_l.text.replace("\n", " "))
	for b in movers:
		b.mover = b.mover_saved

	# ---- 6. the sky chest: kwacha once a day, more for coins
	var k0: int = main.game.inv.balance()
	player.global_position = L.chest.global_position + Vector3(0, 0.3, 0) - (L.chest.global_position - L.arena).normalized() * 1.2
	await frames(3)
	ok(labels().has("Open the sky chest"), "by the chest: Open the sky chest (%s)" % str(labels()))
	run_offer("Open the sky chest")
	await frames(2)
	var got: int = main.game.inv.balance() - k0
	ok(got == L.CHEST_BASE + L.CHEST_COIN * L.run_coins, "the chest paid K%d (30 + 5 per coin)" % got)
	run_offer("Open the sky chest")
	await frames(2)
	ok(main.game.inv.balance() - k0 == got, "a second time the same day: empty")
	main.game.inv.spend(got, "test")       # give the test's kwacha back: the player's wallet stays as it was

	# ---- 7. the spring home, and the net when you fall
	player.global_position = L.spring.global_position + Vector3(0, 0.3, 0)
	await frames(3)
	ok(labels().has("Bounce back to the isle"), "by the spring: Bounce back (%s)" % str(labels()))
	run_offer("Bounce back to the isle")
	await frames(5)
	ok(player.global_position.distance_to(L.start) < 4.0, "the spring put you back at the start")
	player.global_position = L.blocks[2].top + Vector3(0, 0.3, 0)
	L._begin()
	await frames(2)
	player.global_position = L.blocks[2].top + Vector3(0, -20.0, 0)
	await frames(5)
	ok(not L.running and player.global_position.distance_to(L.start) < 4.0, "fell off: the Sky Keeper's net put you back at the start")

	# ---- 8. moving blocks move
	var mv: Dictionary = movers[0]
	var m0: Vector3 = (mv.body as Node3D).global_position
	await secs(1.0)
	ok((mv.body as Node3D).global_position.distance_to(m0) > 0.3, "the moving blocks move")

	# ---- 9. the HUD: Travel popup with the found isle, tabbed Settings, Esc closes
	var H: Node = main.hud
	H.toggle_travel()
	await frames(2)
	ok(H._travel.visible and H._travel_grid.get_child_count() == H.PLACES.size(), "Travel popup: %d places" % H._travel_grid.get_child_count())
	var found_cards := 0
	for c in H._found_box.find_children("*", "Label", true, false):
		if (c as Label).text == isle.name:
			found_cards += 1
	ok(found_cards == 1, "Travel lists the found sky isle")
	ok(H.panel_open(), "while Travel is open the game knows a panel is open (E and steering are off)")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	H._unhandled_input(esc)
	ok(not H._travel.visible, "Esc closes Travel")
	var mkey := InputEventAction.new()
	mkey.action = "map"
	mkey.pressed = true
	H._unhandled_input(mkey)
	ok(H._travel.visible, "M opens Travel")
	H.toggle_travel()
	H.toggle_settings()
	await frames(2)
	ok(H._panel.visible and H._pages.size() == 5, "Settings has 5 tabs")
	H.show_tab("atmos")
	ok((H._pages.atmos as Control).visible and not (H._pages.graphics as Control).visible, "tabs switch pages")
	ok(H._rows.has("isle_life") and H._rows.isle_life is CheckButton, "Atmosphere has the sky-isle life switch")
	Settings.set_value("isle_life", false)
	H._refresh()
	ok(not (H._rows.isle_life as CheckButton).button_pressed, "the switch follows the setting")
	Settings.set_value("isle_life", true)
	H.toggle_settings()
	# travel to the isle from the list
	main.sea.isles.travel_to(isle.name)
	await frames(3)
	var bp: Vector3 = (isle.buoy as Node3D).global_position
	ok(Vector2(player.global_position.x - bp.x, player.global_position.z - bp.z).length() < 6.0, "Travel → sky isle puts you at its rope buoy")
	_end()


## run at a block and jump at the right moment, like a player would (touch controls: push far = run)
var _trail: Array = []


func _jump_to(b: Dictionary) -> bool:
	_trail = []
	# a little run-up: step back toward the rear of the block you stand on first
	var top0: Vector3 = b.top if b.body == null else (b.body as Node3D).global_position + Vector3(0, b.top.y - (b.body as Node3D).global_position.y, 0)
	var back := Vector3(top0.x - player.global_position.x, 0, top0.z - player.global_position.z)
	player.yaw = atan2(-back.x, -back.z)
	player.touch_move = Vector2(0, 0.55)
	await frames(14)
	player.touch_move = Vector2.ZERO
	await frames(4)
	var top: Vector3 = b.top if b.body == null else (b.body as Node3D).global_position + Vector3(0, b.top.y - (b.body as Node3D).global_position.y, 0)
	var t := 0.0
	var jumped := false
	while t < 4.0:
		var p: Vector3 = player.global_position
		var to := Vector3(top.x - p.x, 0, top.z - p.z)
		player.yaw = atan2(-to.x, -to.z)
		var d := to.length()
		# run hard until over the target, then ease off (air control steers you onto it, like a player does)
		# (in the air over the block: keep pulling toward its middle at full stick, which brakes like a player does)
		var hs0 := Vector2(player.velocity.x, player.velocity.z).length()
		if not player.is_on_floor() and jumped and d < hs0 * hs0 / 50.0 + 0.2 and hs0 > 1.5:
			player.yaw = atan2(-player.velocity.x, -player.velocity.z)
			player.touch_move = Vector2(0, 1.0)         # over the block: pull back against your speed to brake
		elif d > float(b.w) * 0.5 + 0.8 or not player.is_on_floor():
			player.touch_move = Vector2(0, -1.0)
		else:
			player.touch_move = Vector2(0, -clampf(d / 3.0, 0.1, 0.9))
		# jump at the edge, like a player: when the ground runs out just ahead (or close enough to make it anyway)
		var fwd := to.normalized()
		var ahead := _floor_at(p + fwd * 0.45)
		var hs := Vector2(player.velocity.x, player.velocity.z).length()
		var edge := (is_nan(ahead) or ahead < p.y - 0.4) and (hs > 6.5 or t > 0.5)
		if not jumped and player.is_on_floor() and (edge or d < float(b.w) * 0.5 + 2.0) and d > float(b.w) * 0.5:
			player.touch_jump = true
			jumped = true
		await frames(1)
		t += 1.0 / Engine.physics_ticks_per_second
		var q: Vector3 = player.global_position
		_trail.append("%.1f,%.1f,%.1f%s%s" % [Vector2(q.x - top.x, q.z - top.z).length(), q.y - top.y, Vector2(player.velocity.x, player.velocity.z).length(), "J" if jumped else "", "F" if player.is_on_floor() else ""])
		if jumped and player.is_on_floor() and Vector2(q.x - top.x, q.z - top.z).length() < float(b.w) * 0.5 + 0.3 and absf(q.y - top.y) < 0.6:
			player.touch_move = Vector2.ZERO
			await frames(4)            # stop on it
			return true
		if q.y < top.y - 8.0:
			break
	player.touch_move = Vector2.ZERO
	print("[isletest] (missed a block: player %s, block top %s, w %.1f, floor there %.2f, log %s)" % [player.global_position, top, float(b.w), _floor_at(top + Vector3(0, 0.5, 0)), str(_trail.slice(0, 60))])
	return false


func _floor_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, -1.5, 0), 1)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	return NAN if hit.is_empty() else hit.position.y


func _end() -> void:
	GameData.write_save("skyisles", _saved if _saved is Dictionary else {})
	print("[isletest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func demo(m: Node, what: String) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	main.hour = float(main._args.get("hour", "16.0"))
	await frames(10)
	var isle := await _go_up()
	var L: Node = isle.life
	var dir := Vector3(L.start.x - L.centre.x, 0, L.start.z - L.centre.z).normalized()
	var cam := Camera3D.new()
	cam.far = 3000.0
	cam.fov = 60.0
	main.add_child(cam)
	match what:
		"life":
			player.teleport(L.centre + Vector3(0, 0.5, 0), 0.0, true)
			await secs(4.0)
			var mw: Node3D = L.agents.filter(func(a): return a.name == "Mwila")[0].node
			cam.look_at_from_position(mw.global_position + Vector3(5.5, 3.0, 5.5), mw.global_position + Vector3(0, 0.8, 0), Vector3.UP)
		"pets":
			var bn: Node3D = L.agents.filter(func(a): return a.name == "Bunny")[0].node
			player.teleport(bn.global_position + Vector3(2.0, 0.5, 2.0), 0.0, true)
			await secs(2.0)
			bn = L.agents.filter(func(a): return a.name == "Bunny")[0].node
			cam.look_at_from_position(bn.global_position + Vector3(3.2, 1.8, 3.2), bn.global_position + Vector3(0, 0.3, 0), Vector3.UP)
		"steps":
			player.teleport(L.start - dir * 1.5 + Vector3(0, 0.3, 0), atan2(-dir.x, -dir.z), true)
			await secs(2.0)
			var side := Vector3(-dir.z, 0, dir.x)
			cam.look_at_from_position(L.start - dir * 6.0 + side * 14.0 + Vector3(0, 9.0, 0), L.start + dir * 30.0 + Vector3(0, 3.0, 0), Vector3.UP)
		"arena":
			player.teleport(L.arena + Vector3(0, 0.5, 0) - dir * 2.0, atan2(-dir.x, -dir.z), true)
			L.finished = true
			await secs(2.0)
			cam.look_at_from_position(L.arena - dir * 9.0 + Vector3(0, 5.0, 0), L.arena + dir * 2.0 + Vector3(0, 1.0, 0), Vector3.UP)
	cam.current = true
	await secs(1.0)
	if main._args.has("shot"):
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(String(main._args.shot))
		print("[isledemo] saved ", main._args.shot)
		get_tree().quit()
