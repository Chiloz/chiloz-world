extends Node
## Story chapter 5 (the vault) and the finale, from start to end the way a player does it (2026-12-24).
##   godot --headless --fixed-fps 60 --path godot -- --finaletest --noupdate --offline                                   the story, the general ending
##   node tools/godot/mockfirebase.mjs 9199 &  godot ... -- --finaletest=net --noupdate --netbase=http://127.0.0.1:9199     + the private message
##   --finaledemo=door|stairs|light|water|wind|song|vault|chamber|assemble|balcony|message|crown --shot=/tmp/a.png            pictures
var main: Node
var S: Node
var V: Node
var X: Node
var P: Node3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[finaletest] PASS ", what)
	else:
		failed += 1
		print("[finaletest] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * 60))


func until(f: Callable, s: float) -> bool:
	for i in int(s * 60):
		if f.call():
			return true
		await get_tree().physics_frame
	return f.call()


func say_all() -> void:
	for i in 10:
		if not S._panel.visible:
			return
		S._next()
		await frames(1)


## stand at p, take the offer there called `label`
func use(p: Vector3, label: String) -> bool:
	P.teleport(p + Vector3(0, 0.3, 0), P.yaw, true)
	await frames(8)
	var o: Dictionary = S.best(P.global_position)
	for a in o.get("actions", []):
		if String(a.label) == label:
			a.run.call()
			await frames(2)
			return true
	print("   no '", label, "' here, but: ", o.get("name", "-"), " ", o.get("actions", []).map(func(a): return a.label))
	return false


## walk with the real keys to a place (straight), so walls and gates count
func walk(to: Vector3, s := 8.0, hop := false) -> bool:
	for i in int(s * 60):
		var d := to - P.global_position
		if Vector2(d.x, d.z).length() < 0.45 and (not hop or P.is_on_floor()):
			break
		P.yaw = atan2(-d.x, -d.z)
		Input.action_press("move_forward")
		if hop and P.is_on_floor():
			Input.action_press("jump")
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("jump")
	var e := to - P.global_position
	return Vector2(e.x, e.z).length() < 0.8


func bind(m: Node) -> void:
	main = m
	S = m.story
	V = S.vault
	X = S.finale
	P = m.player


func run(m: Node) -> void:
	bind(m)
	await frames(20)
	# ---- saves
	GameData.write_save("story", {"chapter": 4, "step": 3, "shards": 4})
	S.reload()
	ok(S.chapter == 5 and S.step == 0 and S.shards == 4, "an old save from the end of chapter 4 walks on into chapter 5")
	# ---- the door
	ok(V.door_at.x > 50.0 and V.door_at.x < 65.0, "the door is on the back wall of the mall (%s)" % str(V.door_at.round()))
	P.teleport(V.door_at + Vector3(4, 0.5, 0), PI * 0.5)
	await frames(10)
	ok(await walk(V.door_at + Vector3(0.3, 0, 0), 4.0), "you can walk up to it from the yard")
	var o: Dictionary = S.best(P.global_position)
	ok(o.get("actions", [{}])[0].get("label", "") == "Listen at the door" and o.actions.size() == 1, "before Mama Bwalya tells you it is only a humming door")
	await use(S.npcs.keeper.global_position + Vector3(1.6, 0, 0), "Talk")
	await say_all()
	ok(S.goal() == "door", "Mama Bwalya knows the way in")
	ok(await use(V.door_at, "Open the old door"), "E: Open the old door")
	await say_all()
	await frames(20)
	ok(V.inside and P.is_on_floor() and P.global_position.y > 950.0, "down in the vault, on its floor")
	ok(main.sun.light_cull_mask == 0 and P.camera.environment == V.env, "no sun in here")
	# ---- light
	ok(await walk(V.at(Vector3(0, 0, -9)), 5.0), "through the doorway into the room of light")
	ok(not await walk(V.at(Vector3(0, 0, -25)), 5.0), "its gate is closed")
	var shortcut := 0
	for c in 256:                                                   # every way the four mirrors can stand
		for i in 4:
			V._mirrors[i].k = (c >> (i * 2)) & 3
		V.solved.light = true
		if V._trace():
			shortcut += 1
	V.solved.light = false
	for i in 4:
		V._mirrors[i].k = int(V.MIRRORS[i][1])
	ok(shortcut == 1, "one way out of 256 lets the light through (%d)" % shortcut)
	ok(not V._trace(), "at first the eye is dark")
	for q in [[0, 1], [1, 1], [2, 1], [3, 3]]:
		for n in q[1]:
			await use(V.at(V.MIRRORS[q[0]][0] + Vector3(0, 0, 1.2)), "Turn the mirror")
	ok(V.solved.light, "the beam reaches the eye")
	await secs(2.5)
	P.teleport(V.at(Vector3(0, 0.3, -20)), 0.0, true)
	ok(await walk(V.at(Vector3(0, 0, -25.5)), 6.0), "the gate is open, on to the water")
	# ---- water
	for i in 3:
		await use(V.at(Vector3(V.TANK_X[1], 0, -27.0)), "Turn the wheel")
	ok(not V.solved.water, "two tanks are not enough")
	await use(V.at(Vector3(V.TANK_X[2], 0, -27.0)), "Turn the wheel")
	ok(V.solved.water and V.level == V.GOAL, "three waters at their rings %s" % str(V.level))
	await secs(2.5)
	P.teleport(V.at(Vector3(2.2, 0.3, -36.8)), 0.0, true)
	await walk(V.at(Vector3(0, 0, -37.2)), 3.0)
	ok(await walk(V.at(Vector3(0, 0, -42.5)), 6.0), "into the room of wind")
	# ---- wind
	for i in 3:
		P.global_position = V.at(Vector3(4, -2, -50))
		await until(func(): return P.is_on_floor() and P.global_position.y > V.POCKET.y - 1.0, 4.0)
	ok(V.falls == 3 and P.global_position.z > V.POCKET.z - 44.0, "falling is no harm: carried back (%d)" % V.falls)
	await secs(0.3)
	var top := true
	var tries := 0
	while tries < 6:                                                 # jump it for real, with the keys
		tries += 1
		top = true
		P.teleport(V.at(Vector3(0, 0.3, -43.4)), 0.0, true)
		await frames(5)
		for i in V.STONES.size():
			if not await walk(V.at(V.STONES[i]), 3.0, true) or P.global_position.y < V.at(V.STONES[i]).y - 0.6:
				top = false
				break
			await frames(6)
		if top:
			top = await walk(V.at(Vector3(0, V.F, -62.5)), 3.0, true)
			break
	ok(top and P.global_position.y > V.POCKET.y + 5.5, "up the stones with jumps only (try %d)" % tries)
	ok(await walk(V.at(Vector3(0, V.F, -67)), 6.0), "into the room of song")
	await frames(3)
	ok(S.reached_wind, "from now on you come back behind the wind")
	# ---- song
	await use(V.at(V.SONG_AT + Vector3(0, 0, 3.6)), "Listen to the song")
	await until(func(): return V.song.mode == "listen", 8.0)
	await use(V.at(V.crystal_pos(0) * Vector3(1, 1, 1) + Vector3(0.6, 0, 0.9)), "Sing")
	ok(V.song.mode == "again" and not V.solved.song, "a wrong note: listen again")
	for r in 3:
		ok(await until(func(): return V.song.mode == "listen", 12.0), "the crystals sing %d notes" % V.LENS[r])
		for n in V.LENS[r]:
			var c: Vector3 = V.crystal_pos(V.TUNE[n])
			await use(V.at(c + (V.SONG_AT - c).normalized() * 1.1), "Sing")
	ok(V.solved.song, "sung back, the gate opens")
	await secs(2.5)
	# ---- leave in the middle and come back
	V.drop()
	ok(main.sun.light_cull_mask != 0 and P.camera.environment == null and V.root == null, "outside again: sun and sky are back, the vault is freed")
	S.reload()
	ok(V.solved.light and V.solved.water and V.solved.song and S.goal() == "shard5", "the save remembers the rooms")
	V.arrive()
	await frames(8)
	ok(P.global_position.z < V.at(Vector3(0, 0, -81)).z and P.is_on_floor(), "you come back in the last room")
	ok(S._shard5.visible, "the fifth shard waits")
	ok(await walk(V.at(V.PEDESTAL + Vector3(0, 0, 2.9)), 4.0), "up to the pedestal")
	ok(await use(V.at(V.PEDESTAL + Vector3(0, 0, 2.7)), "Take it"), "E: Take it")
	await say_all()
	ok(S.goal() == "keeper" and not S._shard5.visible, "taken")
	P.teleport(V.at(Vector3(0, V.F + 0.3, -94)), 0.0, true)
	ok(not await walk(V.at(Vector3(0, V.F, -99)), 3.0), "the round door behind the vault is still closed")
	ok(await use(V.at(Vector3(5.0, V.F, -83.5)), "Go up into the daylight"), "the old stairs lead up")
	await frames(10)
	ok(not V.inside and P.global_position.y < 60.0 and P.global_position.distance_to(V.door_at) < 4.0, "back in the loading yard")
	var k0: int = main.game.inv.k
	await use(S.npcs.keeper.global_position + Vector3(1.6, 0, 0), "Talk")
	await say_all()
	ok(S.shards == 5 and S.chapter == 6 and main.game.inv.k == k0 + 1000, "five of five, K1000, the finale begins")
	# ---- the chamber
	ok(await use(V.door_at, "Go down to the Crown Chamber"), "E: Go down to the Crown Chamber")
	await frames(10)
	await walk(V.at(Vector3(0, V.F, -102)), 4.0)
	ok(S._panel.visible and V.keeper != null, "Mama Bwalya is there and speaks")
	await say_all()
	ok(S.goal() == "crown", "she steps back")
	ok(await use(V.at(V.PLINTH + Vector3(0, 0, 3.4)), "Lay down the five shards"), "E: Lay down the five shards")
	ok(await until(func(): return X.on, 20.0), "the crown is whole, up to the balcony")
	ok(await until(func(): return X._panel.visible, 20.0), "the message opens")
	ok(X.shown == "general" and X._body.text == X.GENERAL, "not an owner: the general ending")
	X._all_shown()
	await secs(4.0)
	ok(X._panel.visible, "it stays as long as you want")
	ok(X.bursts > 0, "fireworks (%d)" % X.bursts)
	ok(main.hour > 20.0 and main.clock_local, "night over Kopala, on this screen only")
	X.close_message()
	ok(not await walk(X.BAL + Vector3(14, 0, 0), 3.0) and P.global_position.y > X.BAL.y - 0.5, "nobody falls off the balcony")
	ok(await use(X.BAL + Vector3(0, 0, 1), "Take the crown and go home"), "E: Take the crown and go home")
	await frames(20)
	await say_all()
	ok(not X.on and P.global_position.distance_to(S.npcs.keeper.global_position) < 6.0 and not main.clock_local, "home, next to Mama Bwalya, the clock is right again")
	await secs(0.7)
	ok(S.crown and is_instance_valid(S._worn) and S._worn.is_visible_in_tree(), "the crown is on your head")
	await use(S.npcs.keeper.global_position + Vector3(1.6, 0, 0), "Talk")
	await say_all()
	ok(S.finished() and not S._track.visible and not S._beam.visible, "the story is told")
	S.reload()
	ok(S.finished() and S.crown and S.wearing, "and saved")
	await use(S.npcs.keeper.global_position + Vector3(1.6, 0, 0), "Take off the crown")
	await secs(0.7)
	ok(not is_instance_valid(S._worn), "the crown comes off")
	# ---- Travel out of the vault and off the balcony
	V.arrive("chamber")
	await frames(6)
	ok(await use(V.at(V.PLINTH + Vector3(0, 0, 3.4)), "Go up to the Crown Balcony"), "the balcony can be visited again")
	await until(func(): return X.on and X._panel.visible, 40.0)
	X.close_message()
	main.go("city")
	await frames(10)
	ok(not X.on and X.root == null and not main.clock_local, "Travel from the balcony cleans up")
	V.arrive("chamber")
	await frames(6)
	main.go("beach")
	await frames(10)
	ok(not V.inside and main.sun.light_cull_mask != 0, "Travel out of the vault cleans up")
	if String(main._args.finaletest) == "net":
		await _net()
	print("[finaletest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _sign(code: String, owner: String) -> void:
	Net.sign_in_code("CW1." + code)
	await until(func(): return String(Net.user.get("owner", "x")) == owner and Net.id_token != "", 8.0)
	await secs(0.5)


func _see(what: String) -> void:
	X.fetch()
	await until(func(): return X.state != "loading", 5.0)
	X.on = true
	X.root = Node3D.new()
	X.add_child(X.root)
	P.global_position = X.BAL
	X.open_message()
	ok(X.shown == what, "%s sees: %s (state %s)" % [Net.user.get("name", "?"), X.shown, X.state])
	X.close_message()
	X._leave_balcony()


func _net() -> void:
	const SECRET := "Test words, not the real ones: åäö 'quotes' \"double\"\n\nsecond paragraph ❤"
	S.chapter = 3
	S.step = 1
	S.shards = 2
	S.crown = false
	S._save()
	await _sign("rt-josaphat", "penguin")
	ok(S.chapter == 3 and S.step == 1, "first sign-in: the guest's story comes along")
	var names: Array = S.door_actions().map(func(a): return a.label)
	ok("Write the message" in names and "Preview the ending" in names, "Josaphat can write and preview at the door")
	await _see("wait")
	X.open_editor()
	await until(func(): return X._box.editable, 5.0)
	X._box.text = SECRET
	X._on_save()
	ok(await until(func(): return X._info.text.begins_with("Saved"), 5.0), "written and saved: " + X._info.text)
	X.close_editor()
	await _see("private")
	ok(X.text == SECRET, "exactly the same words come back")
	S.chapter = 6
	S.step = 2
	S._save()
	await _sign("rt-corin", "bunny")
	ok(S.chapter == 1 or S.chapter == 3, "another account has its own story (%d)" % S.chapter)
	ok(not S.door_actions().any(func(a): return a.label == "Write the message"), "she cannot write it")
	await _see("private")
	ok(X._body.text == SECRET, "she reads his words")
	X.state = "offline"
	X.on = true
	X.open_message()
	ok(X.shown == "wait", "no connection: she is told to try again, never given the wrong ending")
	X.close_message()
	X.on = false
	await _sign("rt-second", "")
	await _see("general")
	ok(X.text == "" and X.state == "none", "a stranger never even asks for it")
	var res := [0]
	Net.writer.send(HTTPClient.METHOD_GET, Net._url(X.PATH), null, "", func(code, _b): res[0] = code)
	await until(func(): return res[0] != 0, 5.0)
	ok(res[0] == 401, "and the database refuses a stranger (%d)" % res[0])
	await _sign("rt-josaphat", "penguin")
	ok(S.chapter == 6 and S.step == 2, "back on the first account: its own story, where it was")
	var log_ := FileAccess.get_file_as_string("user://chiloz/net.log")
	ok(not log_.contains("Test words"), "nothing of it in the log")


# ------------------------------------------------------------------ pictures
func demo(m: Node, what: String) -> void:
	bind(m)
	await frames(30)
	var W := what
	if W == "door":
		S.chapter = 5
		S.step = 1
		S._refresh()
		P.teleport(V.door_at + Vector3(3.2, 0.3, 0.8), PI * 0.5, true)
		P.yaw = 1.45
	elif W in ["stairs", "light", "water", "wind", "song", "vault", "chamber", "assemble"]:
		S.chapter = 6 if W in ["chamber", "assemble"] else 5
		S.step = 1 if W == "assemble" else (0 if W == "chamber" else 2)
		S.shards = 4
		if W == "water":
			V.solved.light = true
		V.arrive()
		if W == "light" and main._args.has("done"):
			V._mirrors[0].k = 2
			V._mirrors[1].k = 1
			V._mirrors[2].k = 3
			V._mirrors[3].k = 3
			for i in 4:
				V._mirrors[i].node.rotation.y = V._mirror_yaw(V._mirrors[i].k)
			V._trace()
		var at_: Array = {"stairs": [Vector3(1.0, 0, -1.5), 0.05], "light": [Vector3(2.5, 0, -9.2), 0.25], "water": [Vector3(1.2, 0, -25), 0.1], "wind": [Vector3(1.0, 0, -41.0), 0.0],
			"song": [Vector3(1.4, V.F, -66.8), 0.12], "vault": [Vector3(1.6, V.F, -82.6), 0.16], "chamber": [Vector3(2.2, V.F, -99.0), 0.18], "assemble": [Vector3(0, V.F, -105.2), 0.0]}[W]
		P.teleport(V.at(at_[0]) + Vector3(0, 0.3, 0), at_[1], true)
		P.pitch = 0.05 if W == "wind" else -0.08
		if W == "song":
			V._lit = [0.0, 0.0, 1.0, 0.0, 0.6]
			V.song.mode = "done"
			for i in 5:
				(V._cry[i].light as OmniLight3D).light_energy = 2.0
		if W == "assemble":
			X.play(true)
	elif W in ["balcony", "message"]:
		S.chapter = 6
		S.step = 1
		X.real = true
		X.fetch()
		X._arrive()
	elif W == "crown":
		S.chapter = 6
		S.step = 3
		S.crown = true
		S.wearing = true
		S._wear_t = 0.0
		P.teleport(S.npcs.keeper.global_position + Vector3(2.0, 0.3, 1.0), 0.0)
		P.body.rotation.y = PI
		P.spring.spring_length = 2.4
