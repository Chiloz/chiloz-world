extends Node
## G5 online test against the local stand-in for Firebase (tools/godot/mockfirebase.mjs):
##   node tools/godot/mockfirebase.mjs 9199 &
##   godot --headless --path godot -- --netbase=http://127.0.0.1:9199 --g5test
## Signs in as the owner, creates the profile, publishes presence, meets a second account (as the web game would
## write it), chats both ways, follows the shared clock, hides a silent player, checks the owner/Villa rules and signs out.
## Exit code 0 = everything passed. Real accounts and the real database are never touched.

var main: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[g5test] PASS ", what)
	else:
		failed += 1
		print("[g5test] FAIL ", what)


func wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func until(fn: Callable, secs := 6.0) -> bool:
	var t := 0.0
	while t < secs:
		if fn.call():
			return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return bool(fn.call())


func req(method: int, path: String, body = null) -> Variant:
	var r := HTTPRequest.new()
	add_child(r)
	r.request(Net.db + path, ["Content-Type: application/json"], method, "" if body == null else JSON.stringify(body))
	var res: Array = await r.request_completed
	r.queue_free()
	return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())


func dbget(path: String):
	var d = await req(HTTPClient.METHOD_GET, "/__db")
	for k in path.split("/", false):
		if typeof(d) != TYPE_DICTIONARY:
			return null
		d = d.get(k)
	return d


func _browser(path: String):
	var r := HTTPRequest.new()
	add_child(r)
	r.request("http://127.0.0.1:%d%s" % [Net._login_port, path])
	var res: Array = await r.request_completed
	r.queue_free()
	return (res[3] as PackedByteArray).get_string_from_utf8()


func demo(m: Node, view: String) -> void:
	main = m
	Net.sign_in_code("CW1.rt-josaphat")
	await until(func(): return Net.online and Net.profile_loaded)
	if not Net.profile_valid(Net.profile):
		Net.save_profile({"name": "Josaphat", "char": "penguin", "house": "main", "lastX": 20, "lastZ": -128})
		await until(func(): return Net.profile_valid(Net.profile))
	main.netui.panel.visible = false
	main.player.teleport(Vector3(20, 0, -128), 0.0)
	await wait(0.4)
	var p: Vector3 = main.player.global_position
	await req(HTTPClient.METHOD_PUT, "/__as/uidSecond/players/uidSecond", {"name": "Josaphat 2", "char": "bunny-f-03", "house": "home-3", "lastX": p.x, "lastZ": p.z - 3, "updatedAt": {".sv": "timestamp"}})
	await req(HTTPClient.METHOD_PUT, "/__as/uidSecond/presence/uidSecond", {"x": int(p.x * 10 + 8), "z": int((p.z - 3.2) * 10), "y": int(p.y * 10), "yaw": 0, "a": 0, "t": {".sv": "timestamp"}})
	await wait(0.6)
	Net.send_chat("Muli shani, it's me from the app!")
	await req(HTTPClient.METHOD_POST, "/__as/uidSecond/chat/town", {"uid": "uidSecond", "name": "Josaphat 2", "text": "Bwino! And this is me on the web.", "t": {".sv": "timestamp"}})
	if view == "account":
		main.netui.open()


func _r() -> Dictionary:
	return main.remote.R.get("uidSecond", {})


## what a restart looks like to Net: everything in memory gone, the saved file still there
func _restart() -> void:
	Net._stop_streams()
	Net.user = {}
	Net.id_token = ""
	Net.refresh = ""
	Net.profile = {}
	Net.online = false
	Net.remembered = {}
	Net._session = false
	Net._retry_n = 0
	Net._retry_t = -1.0
	Net.user_changed.emit()
	Net.init_session()
	await wait(0.2)


func run(m: Node) -> void:
	main = m
	get_tree().create_timer(180.0).timeout.connect(func(): print("[g5test] watchdog: stuck, %d passed, %d failed" % [passed, failed]); get_tree().quit(3))
	if not Net.db.begins_with("http://127.0.0.1"):
		print("[g5test] needs --netbase=http://127.0.0.1:<port> (the mock), refusing to test against the real database")
		get_tree().quit(2)
		return
	await wait(0.5)
	# ---- 1. sign in with a code (what the browser page hands back), as the owner
	Net.sign_in_code("CW1.rt-josaphat")
	ok(await until(func(): return Net.signed_in()), "sign-in with a code works")
	if not Net.signed_in():
		print("[g5test] status: ", Net.status_text)
		get_tree().quit(1)
		return
	ok(Net.user.get("owner", "") == "penguin" and Net.user.get("email", "") == "josaphatkychiloz@gmail.com", "Josaphat's verified email is the Penguin owner")
	ok(GameData.slot == Net.user.uid, "saves switched to this account's slot (%s)" % GameData.slot)
	ok(main.tower.owner_access, "the owners' floor of JOKACHI TOWER opens for the owner")
	ok(await until(func(): return Net.online and Net.profile_loaded), "the live database streams are connected")
	ok(main.netui.panel.visible, "a new account is asked: who are you?")
	# ---- 2. the profile
	Settings.character = "penguin"
	main.player.set_character("penguin")
	main.netui._paint()
	var saved := [false]
	var ch: String = main.netui._char_for_profile()
	ok(ch == "penguin", "the owner goes online as the main Penguin")
	Net.save_profile({"name": "Josaphat", "char": ch, "house": "main", "lastX": 20, "lastZ": -128}, func(good): saved[0] = good)
	ok(await until(func(): return saved[0]), "profile saved")
	var prof = await dbget("players/" + Net.user.uid)
	ok(typeof(prof) == TYPE_DICTIONARY and prof.char == "main_penguin" and prof.house == "main" and float(prof.updatedAt) > 1.7e12, "the database holds the profile in the web's format")
	# ---- 3. presence
	main.player.teleport(Vector3(20, 0, -128), 0.0)
	ok(await until(func(): return Net._have_offset, 8.0), "my presence comes back through the live stream (server clock offset %.0f ms)" % Net.offset_ms)
	for k in Net.streams:
		print("[g5test]   stream ", k, " live=", Net.streams[k].live, " mirror=", str(Net.streams[k].mirror).left(160))
	var pres = await dbget("presence/" + Net.user.uid)
	ok(typeof(pres) == TYPE_DICTIONARY and absi(int(pres.x) - 200) <= 3 and absi(int(pres.z) + 1280) <= 3 and pres.has("t"), "presence is in decimetres like the web (%s)" % str(pres))
	# ---- 4. the second account (Josaphat's other Google account, as the web game writes it)
	var t := Time.get_unix_time_from_system() * 1000.0
	await req(HTTPClient.METHOD_PUT, "/__as/uidSecond/players/uidSecond", {"name": "Josaphat 2", "char": "penguin-m-04", "house": "home-3", "lastX": 22, "lastZ": -126, "updatedAt": {".sv": "timestamp"}})
	await req(HTTPClient.METHOD_PUT, "/__as/uidSecond/presence/uidSecond", {"x": 230, "z": -1260, "y": 0, "yaw": 0, "a": 1, "t": {".sv": "timestamp"}})
	ok(await until(func(): return _r().get("node") != null), "the other account appears in the world with a body")
	var r: Dictionary = main.remote.R.get("uidSecond", {})
	ok(not r.is_empty() and r.char_id == "penguin-m-04" and r.name == "Josaphat 2", "with the character and name from their profile")
	await req(HTTPClient.METHOD_PUT, "/__as/uidSecond/presence/uidSecond", {"x": 260, "z": -1240, "y": 0, "yaw": 157, "a": 2, "t": {".sv": "timestamp"}})
	ok(await until(func(): return _r().has("tpos") and _r().tpos.distance_to(Vector3(26, 0, -124)) < 0.05), "their moves arrive live")
	await wait(1.0)
	ok(_r().get("node") != null and (_r().node as Node3D).global_position.distance_to(Vector3(26, 0, -124)) < 0.5, "and the body walks there smoothly")
	# ---- 5. chat both ways
	var got := []
	Net.chat_received.connect(func(msg): got.append(msg))
	ok(Net.send_chat("Muli shani from the app!"), "chat sent")
	ok(await until(func(): return got.any(func(x): return x.text == "Muli shani from the app!")), "my line comes back through the live chat")
	await req(HTTPClient.METHOD_POST, "/__as/uidSecond/chat/town", {"uid": "uidSecond", "name": "Josaphat 2", "text": "Bwino! I see you.", "t": {".sv": "timestamp"}})
	ok(await until(func(): return got.any(func(x): return x.uid == "uidSecond")), "their line arrives")
	await wait(0.3)
	ok(_r().get("bubble") != null and (_r().bubble as Label3D).visible and String((_r().bubble as Label3D).text).contains("Bwino"), "as a speech bubble over their head")
	# ---- 6. the shared clock
	await req(HTTPClient.METHOD_PUT, "/__as/admin/world", {"dayMinutes": 12, "anchorMs": Time.get_unix_time_from_system() * 1000.0, "anchorHour": 18.0, "anchorDay": 20420})
	ok(await until(func(): return absf(main.hour - 18.0) < 0.2), "the app follows the shared clock (hour %.2f)" % main.hour)
	# ---- 7. a silent player fades out
	await req(HTTPClient.METHOD_PUT, "/__as/uidSecond/presence/uidSecond", {"x": 260, "z": -1240, "y": 0, "yaw": 0, "a": 0, "t": t - 200000.0})
	ok(await until(func(): return _r().get("node") == null), "someone silent for 90 s disappears")
	await req(HTTPClient.METHOD_DELETE, "/__as/uidSecond/presence/uidSecond")
	ok(await until(func(): return not main.remote.R.has("uidSecond")), "and leaving removes them")
	# ---- 8. rules: a guest
	Net.sign_out()
	ok(await until(func(): return not Net.signed_in()), "sign-out")
	var gone = await dbget("presence/uidJosaphat")
	ok(gone == null, "signing out removes my presence")
	ok(GameData.slot == "guest" and not main.tower.owner_access, "back to the guest slot, owners' floor closed")
	Net.sign_in_guest()
	ok(await until(func(): return Net.signed_in() and Net.user.anon), "play as guest")
	ok(not Net.char_ok("penguin") and Net.char_ok("penguin-m-01"), "a guest cannot be the main Penguin, a resident is fine")
	ok(await until(func(): return Net.profile_loaded), "guest connected")
	Settings.character = "penguin"
	ok(main.netui._char_for_profile() != "penguin", "the guest's profile gets a resident character")
	saved[0] = false
	Net.save_profile({"name": "Visitor", "char": main.netui._char_for_profile(), "house": "home-0"}, func(good): saved[0] = good)
	ok(await until(func(): return saved[0]), "guest profile saved")
	await until(func(): return main._went_online == Net.user.uid)
	main.player.teleport(Vector3(190, 0, 330), 0.0)
	await wait(0.6)
	var p: Vector3 = main.player.global_position
	ok(not main._in_villa(p.x, p.z), "a guest walking into the Villa is shown out")
	Net.sign_out()
	await until(func(): return not Net.signed_in())
	# ---- 9. Google through the browser: the page hands the session back to 127.0.0.1 (here the "browser" is this test)
	Net.sign_in_google()
	ok(Net._login != null and Net._login.is_listening(), "Continue with Google listens on 127.0.0.1:%d for the browser" % Net._login_port)
	var bad = await _browser("/done?state=wrong&code=CW1.rt-second")
	ok(String(bad).contains("did not work") and not Net.signed_in(), "a hand-back with the wrong state is refused")
	var good = await _browser("/done?state=%s&code=%s" % [Net._login_state, "CW1.rt-second".uri_encode()])
	ok(String(good).contains("signed in"), "the browser is told to go back to the app")
	ok(await until(func(): return Net.signed_in() and Net.user.uid == "uidSecond" and Net.user.owner == ""), "signed in as the second Google account (not an owner)")
	# ---- 10. staying signed in across restarts (0.9.2 fix)
	ok(FileAccess.file_exists("user://chiloz/%s.json" % Net.account_file), "the sign-in is saved on this computer")
	await _restart()
	ok(await until(func(): return Net.signed_in() and Net.user.uid == "uidSecond"), "after a restart you are signed back in by yourself")
	# no connection when the game starts: keep the account, show who you are, retry until Google answers
	var real_st: String = Net.base_st
	Net.base_st = "http://127.0.0.1:9"                 # nothing listens there
	await _restart()
	await wait(1.0)
	ok(not Net.signed_in() and FileAccess.file_exists("user://chiloz/%s.json" % Net.account_file) and not Net.remembered.is_empty(), "offline at start: the saved sign-in is kept (%s)" % Net.status_text)
	ok(main.netui.acct_b.text.begins_with("◌") and not main.netui.acct_b.text.contains("Sign in"), "the Account button says who is signing back in (%s), not Sign in" % main.netui.acct_b.text)
	Net.base_st = real_st
	ok(await until(func(): return Net.signed_in() and Net.user.uid == "uidSecond", 20.0), "when the connection comes back it signs in by itself")
	# everything that is saved belongs to the account: also the story and your health (2026-12-25)
	main.story.step = 2
	main.vitals.hunger = 61.0
	Net.sign_out()
	ok(GameData.slot == "guest" and main.story.step == 0 and main.vitals.hunger > 90.0, "signed out: the guest's own story and health")
	Net.sign_in_code("CW1.rt-second")
	ok(await until(func(): return Net.signed_in() and Net.user.uid == "uidSecond"), "signed in again")
	await wait(0.3)
	ok(main.story.step == 2 and absf(main.vitals.hunger - 61.0) < 3.0, "the account's story and health are back (step %d, hunger %.0f)" % [main.story.step, main.vitals.hunger])
	# a sign-in Google really cancelled is forgotten
	Net.sign_out()
	DirAccess.make_dir_recursive_absolute("user://chiloz")
	var fz := FileAccess.open("user://chiloz/%s.json" % Net.account_file, FileAccess.WRITE)
	fz.store_string(JSON.stringify({"refresh": "rt-revoked", "uid": "x", "email": "x@y.z", "name": "X"}))
	fz = null
	await _restart()
	ok(await until(func(): return Net.remembered.is_empty()), "a revoked sign-in is forgotten (and you are asked to sign in)")
	ok(FileAccess.get_file_as_string("user://chiloz/net.log").contains("refresh failed"), "what happened is written to user://chiloz/net.log")
	Net.sign_out()
	await wait(0.5)
	print("[g5test] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
