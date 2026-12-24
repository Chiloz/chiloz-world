extends "res://tools/net_test.gd"
## 2026-12-24 TOGETHER ANYWHERE (job 2) against the local stand-in for Firebase, with the real database.rules.json deciding:
##   node tools/godot/mockfirebase.mjs 9199 &
##   godot --headless --path godot -- --netbase=http://127.0.0.1:9199 --togethertest --noupdate --clock=300
## One app (Josaphat's second account, not an owner) and a second player who writes to the database like another app would.
##   --togethertest=host / =guest : two real apps instead (tools/godot/together2.sh); host sails, guest joins.

const B := "uidJosaphat"          # the other player (an owner: may be in the private places)
var F: Node


func okk(c: bool, w: String) -> void:
	ok(c, w)


func _as(path: String, v) -> void:
	await req(HTTPClient.METHOD_PUT, "/__as/%s/%s" % [B, path], v)


func b_at(p: Vector3, extra := {}) -> void:
	var v := {"x": int(round(p.x * 10)), "z": int(round(p.z * 10)), "y": int(round(p.y * 10)), "yaw": 0, "a": 0, "t": {".sv": "timestamp"}}
	v.merge(extra, true)
	await _as("presence/" + B, v)
	await until(func(): return main.remote.R.has(B) and main.remote.R[B].tpos.distance_to(p) < 0.2, 3.0)


func b_on(id: String, local: Vector3, a := 0) -> void:
	var S: Node3D = F.places.ship(id)
	var w := S.to_global(local)
	await b_at(w, {"s": id, "sx": int(local.x * 100), "sy": int(local.y * 100), "sz": int(local.z * 100), "a": a})
	await until(func(): return main.remote.R[B].s == id, 3.0)


func beside(what: String, up := 1.2) -> void:
	var g: bool = await F.join(B)
	await wait(0.4)
	var d: Vector3 = main.player.global_position - main.remote.where_now(B)
	ok(g and Vector2(d.x, d.z).length() < 3.4 and absf(d.y) < up, "%s (%.1f m away, %.1f m higher)" % [what, Vector2(d.x, d.z).length(), d.y])
	if not g or d.length() > 5.0:
		var P: CharacterBody3D = main.player
		print("[g5test]    joined %s, me %s velocity %s swimming %s, they %s, rescues %d, sail0 %s, sail1 %s, liner %s" % [g, P.global_position, P.velocity, P.swimming, main.remote.where_now(B), main.water.rescues, main.sea.ships[0].global_position, main.sea.ships[1].global_position, main.fleet.on])


func rec(o := {}) -> Dictionary:
	var v := {"uid": B, "on": 1, "x": 0, "z": 0, "h": 0, "v": 0, "w": 0, "sl": 0, "an": 0, "t": {".sv": "timestamp"}}
	v.merge(o, true)
	return v


func _start(code: String, nm: String, ch: String) -> void:
	Net.sign_in_code("CW1." + code)
	await until(func(): return Net.online and Net.profile_loaded, 15.0)
	if not Net.profile_valid(Net.profile):
		Net.save_profile({"name": nm, "char": ch, "house": "home-3", "lastX": 20, "lastZ": -128})
	await until(func(): return Net.profile_valid(Net.profile))
	main.netui.panel.visible = false
	await wait(0.5)


func run(m: Node) -> void:
	main = m
	F = main.friends
	if not Net.db.begins_with("http://127.0.0.1"):
		print("[g5test] needs --netbase=http://127.0.0.1:<port> (the mock), refusing to test against the real database")
		get_tree().quit(2)
		return
	var role: String = main._args.get("togethertest", "1")
	get_tree().create_timer(420.0).timeout.connect(func(): print("[g5test] watchdog: stuck, %d passed, %d failed" % [passed, failed]); get_tree().quit(3))
	await wait(0.5)
	if role == "host":
		await _host()
	elif role == "guest":
		await _guest()
	elif role == "look":
		await _look()
	elif role == "ocean":
		await _ocean()
	else:
		await _all()
	print("[g5test] ALL DONE %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed else 0)


## --togethertest=look --to=/folder : pictures of what a friend looks like (needs a real window)
func _snap(nm: String) -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(String(main._args.get("to", "/tmp")).path_join(nm + ".jpg"), 0.9)


func _look() -> void:
	var P: CharacterBody3D = main.player
	await _start("rt-second", "Josa Two", "penguin-m-04")
	await _as("players/" + B, {"name": "Josaphat", "char": "main_penguin", "house": "main", "lastX": 20, "lastZ": -128, "updatedAt": {".sv": "timestamp"}})
	await _as("players/uidThird", {"name": "Mwila", "char": "bunny-f-02", "house": "home-2", "lastX": 20, "lastZ": -128, "updatedAt": {".sv": "timestamp"}})
	await until(func(): return Net.profiles.has(B) and Net.profiles.has("uidThird"))
	await _as("presence/uidThird", {"x": 1870, "z": 3350, "y": 3, "yaw": 0, "a": 0, "t": {".sv": "timestamp"}})
	var S: Node3D = main.sea.ships[0]
	await _as("ships/sail0", rec({"x": 90000, "z": 20000, "h": 1570, "v": 800, "sl": 80}))
	await wait(0.5)
	await b_on("sail0", S.HELM * S.SCALE + Vector3(0, 0.05, 0), 30)
	main.hud.toggle_travel()
	await wait(0.5)
	await _snap("travel")
	main.hud.toggle_travel()
	await _as("invites/" + B, {"name": "Josaphat", "t": {".sv": "timestamp"}})
	await until(func(): return F._card != null)
	await _snap("card")
	F.accept()
	await until(func(): return not F.busy, 20.0)
	for i in 6:
		await _as("ships/sail0", rec({"x": int(S._pos.x * 100) + 200, "z": int(S._pos.z * 100), "h": 1570, "v": 800, "sl": 80}))
		await wait(0.3)
	await _snap("wheel")
	var Q: Node3D = F.places.ship("queen")
	await b_on("queen", Vector3(0, 37.8, 22.0), 4)
	await F.join(B)
	await wait(1.0)
	await _snap("sitting_queen")
	var sw := Vector3(main.sea.sea_x(-300.0) + 60.0, -0.8, -300.0)
	await b_at(sw, {"a": 6})
	await F.join(B)
	await wait(1.0)
	await _snap("swimming")


## --togethertest=ocean: twelve times to the Oceanarium from a ship, each time with its hall not loaded yet
func _ocean() -> void:
	var P: CharacterBody3D = main.player
	await _start("rt-second", "Josa Two", "penguin-m-04")
	await _as("players/" + B, {"name": "Josaphat", "char": "main_penguin", "house": "main", "lastX": 20, "lastZ": -128, "updatedAt": {".sv": "timestamp"}})
	await until(func(): return Net.profiles.has(B))
	for guard in [false, true]:                                   # a floor that jumps 40 m in one step
		var f := AnimatableBody3D.new()
		f.sync_to_physics = true
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.shape.size = Vector3(8, 1, 8)
		f.add_child(cs)
		main.add_child(f)
		f.global_position = Vector3(20, 80, -128)
		P.launch_guard = guard
		await wait(0.2)
		P.teleport(Vector3(20, 80.6, -128), 0.0, true)
		await wait(0.4)
		f.global_position.y += 40.0
		var top := -99.0
		for k in 90:
			await get_tree().physics_frame
			top = maxf(top, P.global_position.y - 80.6)
		print("[g5test]    a floor jumps 40 m, guard %s: thrown %.0f m up" % [guard, top])
		if guard:
			ok(top < 2.0, "nobody is thrown up by a floor that jumps (%.1f m)" % top)
		f.queue_free()
	var O: Node3D = main.oceanarium
	for i in 12:
		P.teleport(main.sea.ships[1].deck_spot(), 0.0, true)
		await wait(0.3)
		if O.ready_:
			O._unload()
		await wait(0.3)
		var S2: Node3D = main.sea.ships[1]                         # just before: both at the wheel, I lose it, she goes home
		S2.take_helm()
		await _as("ships/sail1", rec({"x": int(S2._pos.x * 100), "z": int(S2._pos.z * 100), "h": 1570}))
		await wait(1.0)
		S2.leave_helm()
		await _as("ships/sail1", rec({"on": 0, "x": int(S2.home_pos.x * 100), "z": int(S2.home_pos.z * 100), "h": 1570}))
		await b_at(O.to_global(Vector3(0, 0.1, -30.0)))
		var g: bool = await F.join(B)
		var y0: float = P.global_position.y
		var track := []
		for k in 24:
			await get_tree().physics_frame
			track.append(snappedf(P.global_position.y - y0, 0.01))
		var d: Vector3 = P.global_position - main.remote.where_now(B)
		ok(g and d.length() < 3.4, "cold join %d (%s) y0 %.2f" % [i, d.snappedf(0.1), y0])
		if d.length() > 3.4:
			print("   ", track, " rescues ", main.water.rescues, " vel ", P.velocity, " swim ", P.swimming, " cur ", main.sea.cur.ship_name, " at ", main.sea.cur.global_position)


func _all() -> void:
	var P: CharacterBody3D = main.player
	await _start("rt-second", "Josa Two", "penguin-m-04")
	ok(Net.user.uid == "uidSecond" and F.ships.live(), "signed in as somebody who is not an owner")
	await _as("players/" + B, {"name": "Josaphat", "char": "main_penguin", "house": "main", "lastX": 20, "lastZ": -128, "updatedAt": {".sv": "timestamp"}})
	await until(func(): return Net.profiles.has(B))
	# ---- far out: the wire
	await b_at(Vector3(4200.0, 0.0, -3000.0))
	ok(main.remote.R[B].tpos.distance_to(Vector3(4200, 0, -3000)) < 0.2, "somebody 4 km out at sea arrives at the right place")
	ok(String(F.list()[0].place.name).begins_with("at sea"), "in words: " + F.list()[0].place.name)
	# ---- on land, in the water
	await b_at(Vector3(20.0, main.remote.R[B].tpos.y, -120.0))
	var sp := P.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(20, 60, -120), Vector3(20, -20, -120), 1))
	await b_at(sp.position if not sp.is_empty() else Vector3(20, 0, -120))
	await beside("join on land: beside them")
	var pub: Dictionary = await dbget("presence/uidSecond")
	ok(absf(float(pub.x) / 10.0 - P.global_position.x) < 1.0 and not pub.has("s"), "and my own place is published")
	var sw := Vector3(main.sea.sea_x(-300.0) + 160.0, -0.8, -300.0)
	await b_at(sw, {"a": 6})
	await beside("join a swimmer: in the water beside them", 2.5)
	ok(P.swimming, "and I swim")
	await wait(0.8)
	var rb: Dictionary = main.remote.R[B]
	ok(rb.node != null and rb.char.rotation.x < -0.1, "their body swims")
	# ---- the liners
	for q in [["queen", Vector3(0, 37.8, 22.0)], ["steamer", Vector3(0, 8.4, -10.0)], ["ferry", Vector3(0, 12.0, 6.0)]]:
		await b_on(q[0], q[1])
		ok(F.list()[0].place.name == "aboard the " + F.places.ship(q[0]).ship_name, "in words: " + F.list()[0].place.name)
		await beside("join aboard " + F.places.ship(q[0]).ship_name)
		ok(main.fleet.on == F.places.ship(q[0]), "and I am on her")
	var Q: Node3D = F.places.ship("queen")
	await b_on("queen", Vector3(0, 37.8, 22.0))
	await F.join(B)
	await wait(0.6)
	pub = await dbget("presence/uidSecond")
	var mine: Vector3 = Q.to_local(P.global_position)
	ok(pub.get("s", "") == "queen" and Vector3(pub.sx, pub.sy, pub.sz).distance_to(mine * 100.0) < 60.0, "I publish which ship and where on her")
	ok(rb.node != null and Q.to_local(rb.node.global_position).distance_to(Vector3(0, 37.8, 22.0)) < 0.3, "their body stands on her deck")
	main.fleet.shift += 260.0                                      # she sails on
	await wait(0.6)
	ok(Q.to_local(rb.node.global_position).distance_to(Vector3(0, 37.8, 22.0)) < 0.3 and Q.to_local(P.global_position).distance_to(mine) < 1.5, "she sails on and carries us both")
	# ---- a friend at the liner's wheel
	var at := Vector2(1500.0, 600.0)
	await _as("ships/queen", rec({"x": int(at.x * 100), "z": int(at.y * 100), "h": 1570, "v": 500}))
	await wait(1.0)
	ok(Q._pos.distance_to(at) < 25.0 and Q.to_local(P.global_position).distance_to(mine) < 3.0, "a friend steers the Queen: she is where they took her, with me aboard")
	Q.take_wheel()
	ok(not Q.manual, "their wheel can't be taken")
	await _as("ships/queen", rec({"on": 0, "x": int(at.x * 100), "z": int(at.y * 100), "h": 1570, "v": 0}))
	await wait(0.6)
	ok(Q.follow.is_empty() and Q._pos.distance_to(Vector2(Q.state.pos)) < 1.0, "they let go: back on her timetable")
	# ---- his sailing ship
	var S: Node3D = main.sea.ships[0]
	await _as("ships/sail0", rec({"x": 90000, "z": 20000, "h": 1570, "v": 800, "sl": 80}))
	await wait(0.4)
	var x0: float = S._pos.x
	ok(Vector2(S._pos.x - 900.0, S._pos.z - 200.0).length() < 15.0, "a friend sails The Penguin: she is where they are")
	P.teleport(S.deck_spot(), 0.0, true)                           # seen from her deck, where it matters
	await wait(0.4)
	var seen := {"last": S._pos, "jerk": 0.0, "n": 0}              # every physics step, also while a message is under way
	var watch := func():
		seen.jerk = maxf(seen.jerk, S._pos.distance_to(seen.last))
		seen.last = S._pos
		seen.n += 1
	get_tree().physics_frame.connect(watch)
	var t0 := Net.server_now()
	for i in 8:                                                   # their 5 messages a second
		await _as("ships/sail0", rec({"x": int((900.0 + 8.0 * (Net.server_now() - t0) / 1000.0 + 4.0) * 100), "z": 20000, "h": 1570, "v": 800, "sl": 80}))
		for k in 6:
			await get_tree().physics_frame
	get_tree().physics_frame.disconnect(watch)
	ok(S._pos.x > x0 + 2.0 and seen.jerk < 0.3, "she moves on smoothly (largest of %d steps %.2f m, 0.13 is perfect)" % [seen.n, seen.jerk])
	var dk := Vector3(1.4, S.DECK * S.SCALE + 0.05, -1.5)
	await b_on("sail0", dk)
	await beside("join on her deck")
	ok(S.has_on_deck(P.global_position), "I stand on her deck")
	S.take_helm()
	ok(not S.piloting and F.ships.captain("sail0") == B, "the wheel is theirs while they hold it")
	var me0: Vector3 = P.global_position
	P.global_position = S.helm_spot() + Vector3(0, 0.1, 0)
	await wait(0.3)
	var of: Array = main.sea.best(P.global_position).get("actions", []).map(func(a): return a.label)
	ok(not of.has("Take the helm") and not of.has("Drop anchor"), "and nobody is offered it (%s)" % ", ".join(of))
	P.global_position = me0
	await wait(0.1)
	await _as("ships/sail0", rec({"on": 0, "x": int(S._pos.x * 100), "z": int(S._pos.z * 100), "h": 1570, "v": 300, "sl": 30}))
	await wait(0.4)
	ok(S.speed > 0.5 and F.ships.captain("sail0") == "", "they let go: she holds her course, nobody at the wheel")
	S.take_helm()
	ok(S.piloting, "now I can take it")
	ok(await until(func(): return F.ships.rec.get("sail0", {}).get("uid", "") == "uidSecond"), "the database says I am the captain")
	var r2: Dictionary = await dbget("ships/sail0")
	await _as("ships/sail0", rec({"x": 0}))
	await wait(0.4)
	r2 = await dbget("ships/sail0")
	ok(r2.uid == "uidSecond" and S.piloting, "somebody else can't snatch it")
	var w0: int = F.ships.writes
	S.sails = 1.0
	S.speed = 8.0
	await wait(2.0)
	ok(F.ships.writes - w0 >= 6, "I report her course while a friend is near (%d times in 2 s)" % (F.ships.writes - w0))
	pub = await dbget("presence/uidSecond")
	ok(int(pub.a) == 30 and pub.s == "sail0", "and they see me at the wheel")
	S.leave_helm()
	S.drop_anchor()
	await wait(3.0)
	r2 = await dbget("ships/sail0")
	ok(int(r2.on) == 0 and int(r2.an) == 1 and absf(float(r2.v)) < 60, "wheel free, anchor down, and everybody knows")
	# ---- both grab the wheel in the same moment
	var S2: Node3D = main.sea.ships[1]
	P.teleport(S2.deck_spot(), 0.0, true)
	await wait(0.2)
	S2.take_helm()                                                 # mine is on its way ...
	await _as("ships/sail1", rec({"x": int(S2._pos.x * 100), "z": int(S2._pos.z * 100), "h": 1570}))
	await wait(1.0)
	r2 = await dbget("ships/sail1")
	ok((r2.uid == B) != S2.piloting, "two at the wheel at once: only the database's first has it (%s)" % r2.uid)
	S2.leave_helm()
	await _as("ships/sail1", rec({"on": 0, "x": int(S2.home_pos.x * 100), "z": int(S2.home_pos.z * 100), "h": 1570}))
	# ---- the Oceanarium, above and below
	var O: Node3D = main.oceanarium
	await b_at(O.to_global(Vector3(0, 0.1, -30.0)))
	ok(F.list()[0].place.kind == "oceanarium", "in words: " + F.list()[0].place.name)
	await beside("join at the Oceanarium")
	await b_at(O.to_global(Vector3(3.0, O.DOWN + 0.1, 0.0)))
	ok(F.list()[0].place.kind == "below", "in words: " + F.list()[0].place.name)
	await beside("join in the halls under the sea")
	ok(O.at == 1 and not P.swimming, "it is dry down there")
	var sh: Vector3 = Vector3(0, O.DOWN + 0.1, 0) + F.places.Below.dir(108.0) * (F.places.Below.OUT - 1.0)
	await b_at(O.to_global(sh))
	ok(F.list()[0].place.name == "Oceanarium, Shark Theatre", "in words: " + F.list()[0].place.name)
	await beside("join in the Shark Theatre", 2.5)
	# ---- towers, a house, a sky isle
	var T: Node3D = main.tower
	await b_at(T.at(7, T.meta.elevator.exit_spawn_local))
	ok(F.list()[0].place.id == "7", "in words: " + F.list()[0].place.name)
	await beside("join on floor 7 of JOKACHI TOWER")
	ok(T.level == 7 and O.at == 0, "that floor is loaded, the halls are closed behind me")
	await b_at(T.at(24, T.meta.elevator.exit_spawn_local))
	var l: Dictionary = F.list()[0]
	ok(l.can == "private" and l.place.name == "in a private place" and not await F.join(B), "the owners' floor: \"%s\", no joining" % l.place.name)
	await b_at(Vector3(187.0, 0.3, 335.0))
	ok(F.list()[0].can == "private" and not await F.join(B), "the Villa: private too")
	var fy: float = main.fin.FLOORS[1].y
	await b_at(main.fin.to_global(Vector3(0, fy, 20.0)))
	ok(F.list()[0].place.kind == "fin", "in words: " + F.list()[0].place.name)
	await beside("join in JOKACHI Labs, CHILOZ TOWER")
	var h: Dictionary = main.homes.homes[2]
	main.homes._go_in(h)
	await wait(0.3)
	var spot: Vector3 = P.global_position
	P.teleport(Vector3(20, 0, -128), 0.0)
	await wait(0.4)
	await b_at(spot)
	ok(F.list()[0].place.kind == "home" and F.list()[0].place.id == h.id, "in words: " + F.list()[0].place.name)
	await beside("join in their house")
	ok(main.homes.inside != null, "the room is there")
	var I: Dictionary = main.sea.isles.isles[0]
	P.global_position = I.pos + Vector3(0, 60, 0)
	P.set_physics_process(false)
	main.sea.isles.want(I)
	await until(func(): return int(I.state) == 2, 40.0)
	await wait(0.3)
	var top: Vector3 = I.landing
	P.set_physics_process(true)
	P.teleport(Vector3(20, 0, -128), 0.0)
	main.sea.isles.find_child("Isle_*", false, false).queue_free()   # as after a long time away
	I.node = null
	I.state = 0
	await wait(0.4)
	await b_at(top + Vector3(0, 0.1, 0))
	ok(F.list()[0].place.kind == "isle", "in words: " + F.list()[0].place.name)
	await beside("join on the sky isle, loaded on the way", 2.0)
	# ---- who may join, inviting
	Settings.friends_join = false
	P.global_position += Vector3(0.3, 0, 0)
	await until(func(): return false, 1.0)
	pub = await dbget("presence/uidSecond")
	ok(int(pub.get("j", 1)) == 0, "\"Friends can join me\" off is sent")
	Settings.friends_join = true
	await b_at(top, {"j": 0})
	await until(func(): return not main.remote.R[B].j, 3.0)
	ok(F.list()[0].can != "" and not await F.join(B), "somebody who wants no visitors can't be joined")
	await b_at(sp.position)
	F.invite()
	await wait(0.6)
	var iv = await dbget("invites/uidSecond")
	ok(typeof(iv) == TYPE_DICTIONARY and iv.name == "Josa Two", "my invitation is out")
	await _as("invites/" + B, {"name": "Josaphat", "t": {".sv": "timestamp"}})
	ok(await until(func(): return F._card != null), "their invitation shows a card")
	F.accept()
	ok(await until(func(): return not F.busy and P.global_position.distance_to(sp.position) < 4.0, 10.0), "Join on the card takes me there")
	main.hud.toggle_travel()
	await wait(0.2)
	ok(main.hud._online_box.get_child_count() >= 2, "the Travel popup lists who is online")
	main.hud.toggle_travel()
	# ---- leaving
	await _as("presence/" + B, null)
	await until(func(): return not main.remote.R.has(B))
	ok(not await F.join(B), "somebody who left can't be joined")
	# ---- how much goes over the wire
	await wait(1.0)
	w0 = Net.writer.sent
	await wait(12.0)
	ok(Net.writer.sent - w0 <= 3, "standing still alone I send almost nothing (%d messages in 12 s)" % (Net.writer.sent - w0))


# ------------------------------------------------------------------ two real apps
func _host() -> void:
	await _start("rt-josaphat", "Josaphat", "penguin")
	var S: Node3D = main.sea.ships[0]
	main.player.teleport(S.deck_spot(), 0.0, true)
	await wait(0.3)
	S.take_helm()
	S.sails = 0.6
	ok(await until(func(): return main.remote.names_online().any(func(o): return o.uid == "uidSecond" and o.s == "sail0"), 200.0), "host: my guest came aboard while I sail")
	var far := 0.0
	for i in 40:
		await wait(0.25)
		var r: Dictionary = main.remote.R.get("uidSecond", {})
		if r.get("s", "") == "sail0":
			far = maxf(far, absf(r.l.y - S.DECK * S.SCALE))
	ok(far < 1.0 and S.sailed > 20.0, "host: they stayed on deck over %.0f m" % S.sailed)
	S.leave_helm()
	ok(await until(func(): return F.ships.captain("sail0") == "uidSecond", 60.0), "host: they took the wheel over")
	var p0: Vector3 = S._pos
	await wait(6.0)
	ok(S._pos.distance_to(p0) > 8.0 and S.has_on_deck(main.player.global_position), "host: they sail (%.0f m) and I am carried" % S._pos.distance_to(p0))
	await wait(4.0)


func _guest() -> void:
	await _start("rt-second", "Josa Two", "penguin-m-04")
	ok(await until(func(): return F.list().any(func(o): return o.uid == B and o.place.kind == "sail"), 200.0), "guest: I see my host aboard The Penguin")
	await wait(4.0)
	ok(await F.join(B), "guest: joined under way")
	var S: Node3D = main.sea.ships[0]
	await wait(8.0)
	ok(S.has_on_deck(main.player.global_position), "guest: still on deck 8 s later")
	ok(await until(func(): return F.ships.captain("sail0") == "", 60.0), "guest: the host let go")
	S.take_helm()
	S.sails = 0.8
	await wait(1.0)
	ok(S.piloting and F.ships.rec.sail0.uid == "uidSecond", "guest: I have the wheel")
	await wait(12.0)
