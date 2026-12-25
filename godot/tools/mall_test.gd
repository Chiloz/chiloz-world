extends Node
## Riverdale Mall (2026-12-26): in through the doors, into the shops, basket, till, alarm, escalators, food court, cinema, arcade, people.
##   godot --headless --fixed-fps 60 --path godot -- --malltest --noupdate --offline
var main: Node
var P: CharacterBody3D
var M: Node3D
var passed := 0
var failed := 0


func ok(c: bool, what: String) -> void:
	if c: passed += 1
	else: failed += 1
	print("[malltest] ", "PASS " if c else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func q() -> Vector2:
	return M.L(P.global_position)


## with the keys, like a player
func to(x: float, z: float, secs := 25.0, near := 0.45) -> bool:
	Input.action_press("move_forward")
	var hit := false
	for i in int(secs * 60):
		var d := Vector2(x, z) - q()
		if d.length() < near:
			hit = true
			break
		P.yaw = M.yaw_of(d)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await frames(8)
	if not hit:
		print("[malltest]    wanted ", Vector2(x, z), " got ", q().snappedf(0.01), " y ", snappedf(P.global_position.y - float(M.plan.y), 0.01))
		for i in P.get_slide_collision_count():
			print("[malltest]      ", (P.get_slide_collision(i).get_collider() as Node).get_path())
	return hit


## along the mall's own way
func follow(lv: int, x: float, z: float) -> bool:
	for p in M.way(lv, q(), Vector2(x, z)):
		if not await to(M.L(p).x, M.L(p).y, 20.0, 0.5):
			return false
	return true


func offer() -> Dictionary:
	return M.best(P.global_position)


func press(label: String) -> bool:
	for a in offer().get("actions", []):
		if String(a.label).begins_with(label):
			a.run.call()
			return true
	print("[malltest]    no '", label, "' in ", offer())
	return false


func run(m: Node) -> void:
	main = m
	P = m.player
	M = m.mall
	await frames(60)
	var inv: Inventory = main.game.inv
	inv.bag = {}
	inv.k = 5000
	GameData.write_save("mall", {})
	P.teleport(M.W(-4, 45, 0, 0.3), M.yaw_of(Vector2(0, -1)), true)
	M.now()
	await frames(30)
	ok(M.floors.all(func(f): return f != null), "the three floors are there")
	ok(M.shops.size() == 41, "%d places to buy something" % M.shops.size())
	var bad := []
	for s in M.shops:
		for id in s.stock:
			if int(GameData.item(id).get("buy", 0)) <= 0:
				bad.append(id)
	ok(bad.is_empty(), "every product has a name and a price %s" % str(bad))
	# every till, every shop, every floor can be reached on foot from the front door
	var lost := []
	for s in M.shops:
		var w: Array = M.way_all(0, Vector2(-4, 45), s.lv, M.L(s.buy))
		if w.is_empty() or (w.back()[0] as Vector3).distance_to(s.buy) > 1.2:
			lost.append("%s %s" % [s.name, "" if w.is_empty() else str((w.back()[0] as Vector3).distance_to(s.buy))])
	ok(lost.is_empty(), "a way to every till %s" % str(lost))
	if not lost.is_empty():
		grid(0, 26, 50, 20, 35)
		grid(0, 37, 50, -35, -20)
		grid(1, 26, 50, -35, -20)
		grid(0, -50, -26, 20, 35)
	for w in M.people._staff_of[0]:
		if w.def.has("shop"):
			var hit := get_viewport().world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(w.home + Vector3(0, 0.6, 0), w.home + Vector3(0, -0.6, 0), 1))
			if hit.is_empty() or absf(hit.position.y - w.home.y) > 0.1:
				lost.append(w.info.name)
	ok(lost.is_empty(), "the staff stand on the floor, not in their counters %s" % str(lost))
	ok(await to(-4.9, 40) and await to(-4.9, 33), "in through the front doors")
	ok(M.lv_now == 0 and M.inside, "that is the ground floor")
	ok(main.friends == null or M.place_name(P.global_position).begins_with("Riverdale Mall"), M.place_name(P.global_position))
	# Diamond Lane... no: Urban Threads: shelf, basket, alarm, till
	var s: Dictionary = M.shops.filter(func(x): return x.key == "5")[0]
	ok(await follow(0, -34.5, 0), "to Urban Threads")
	ok(await to(-37.9, 0), "through its sliding door")
	ok(M.shop_at(P.global_position) == s, "I am in " + s.name)
	var o := offer()
	ok(String(o.actions[0].label).begins_with("Take"), "the shelf offers: " + str(o.actions[0].label))
	print("[malltest]    wallet K", inv.k, " (K5000 at the start; a new player is paid for discovering the mall)")
	inv.k = 5000
	press("Take")
	press("Take")
	ok(M.basket_count() == 2 and inv.k == 5000, "two things in the basket, nothing paid yet")
	ok(await to(-33, 0), "out of the door without paying")
	await frames(10)
	ok(M.alarms == 1 and not M.basket.is_empty(), "the alarm goes off")
	ok(await to(-37.9, 0), "back in")
	var b: Vector2 = M.L(s.buy)
	ok(await follow(0, b.x, b.y), "to the till")
	var total: int = M.basket_total()
	ok(press("Pay"), "the cashier takes the money")
	ok(M.basket.is_empty() and inv.k == 5000 - total and inv.bag.size() >= 1, "paid K%d, it is in the bag" % total)
	ok(await follow(0, -34, 0), "out again")
	await frames(60)
	ok(M.alarms == 1, "and no alarm this time")
	ok(await follow(0, -36.5, -28) and await to(-39.6, -28), "to the restrooms")
	ok(press("Wash"), "wash your hands")
	# the escalators carry you
	P.teleport(M.W(-23.25, 16.4, 0, 0.1), M.yaw_of(Vector2(0, -1)), true)
	await frames(10)
	ok(await to(-23.25, 14.4), "on to the escalator")
	var t := 0
	while M.lv_now != 1 and t < 1500 or (q().y > 4.4 and t < 1500):
		t += 1
		await get_tree().physics_frame
	print("[malltest]    ", q().snappedf(0.01), " y ", P.global_position.y, " after ", t / 60.0)
	ok(M.lv_now == 1 and absf(P.global_position.y - M.W(0, 0, 1).y) < 0.25, "level 1 without walking, in %.1f s" % (t / 60.0))
	await frames(20)
	ok(await follow(1, -23.25, 3.9), "to the next one")
	ok(await to(-23.25, 2.0), "on")
	t = 0
	while (M.lv_now != 2 or q().y > -8.1) and t < 1500:
		t += 1
		await get_tree().physics_frame
	ok(M.lv_now == 2, "level 2")
	P.teleport(M.W(-24.75, -9.4, 2, 0.1), 0.0, true)
	await frames(10)
	await to(-24.75, -7.4)
	t = 0
	while (M.lv_now != 1 or q().y < 2.4) and t < 1500:
		t += 1
		await get_tree().physics_frame
	ok(M.lv_now == 1, "and down again on the other side")
	# food court
	P.teleport(M.W(0, -28.9, 0, 0.1), 0.0, true)
	await frames(20)
	ok(offer().get("actions", [{"label": ""}])[0].label == "Order", "the Grill House takes orders")
	press("Order")
	ok(main.game.ui.sheet.visible, "the menu opens")
	main.game.ui._buy("tbone")
	main.game.ui.close_sheet()
	ok(inv.has("tbone"), "T-bone and nshima in the bag")
	var seat: Dictionary = {}
	for x in M.seats:
		if x.kind == "food" and x.by == null and M.L(x.pos).distance_to(Vector2(10, -26)) < 7.0:
			seat = x
	P.teleport(seat.pos + Vector3(0, 0.1, 0), 0.0, true)
	await frames(5)
	M.sit(seat)
	await frames(20)
	ok(P.piloting and P.character.gest == "sit", "sitting")
	var h: float = main.vitals.hunger
	main.vitals.hunger = 20.0
	ok(press("Eat"), "eat")
	ok(main.vitals.hunger > 40.0, "not hungry any more (%d)" % int(main.vitals.hunger))
	M.stand()
	await frames(10)
	ok(not P.piloting and seat.by == null, "up again")
	# cinema
	P.teleport(M.W(5.2, -23.0, 2, 0.1), 0.0, true)
	await frames(30)
	ok(press("Cinema ticket"), "a ticket at the box office")
	ok(M.cinema.ticket, "ticket in hand")
	ok(await follow(2, 12.6, -28), "to Screen 2")
	ok(await to(20, -28), "through the door, up the ramp")
	ok(await to(40, -28, 40.0), "down the aisle")
	ok(absf(P.global_position.y - M.W(40, -28, 2, M.ramp(40)).y) < 0.25, "on the raked floor")
	ok(press("Sit down"), "sit down")
	await frames(30)
	ok(not M.sitting.is_empty() and M.cinema.film.t > 0.0 and M.cinema.film.t < 3.0, "the film starts")
	M.cinema.film.t = M.cinema.film.length() - 0.2
	await frames(60)
	ok(M.cinema.watched == 1, "watched to the end")
	M.stand()
	# arcade
	P.teleport(M._r2(M.W(M.arcade.cabinets()[0].x, M.arcade.cabinets()[0].y, 2)) + Vector3(0, 0.1, 0), 0.0, true)
	await frames(20)
	ok(press("Play"), "a game of Kapenta Catch")
	for i in 3000:
		if not M.arcade.playing:
			break
		var fish: Array = M.arcade._things.filter(func(f): return f.kind != "shoe" and f.y < 0.9)
		if not fish.is_empty():
			fish.sort_custom(func(a, c): return a.y > c.y)
			M.arcade._x = move_toward(M.arcade._x, fish[0].x, 0.02)
		await get_tree().process_frame
	ok(not M.arcade.playing and M.arcade.score > 5, "caught %d" % M.arcade.score)
	ok(not P.piloting, "and I can walk again")
	# the board
	P.teleport(M.W(-12, 18.6, 0, 0.1), 0.0, true)
	await frames(20)
	ok(press("Where is"), "the directory")
	ok(main.hud.panel_open(), "a list of shops")
	M._go("Book Nook", 1, M.L(M.shops.filter(func(x): return x.key == "24")[0].buy))
	await frames(60)
	ok(M._dots.visible_instance_count > 10, "%d gold dots on the floor" % M._dots.visible_instance_count)
	M.goal = {}
	# people: watch for three minutes
	P.teleport(M.W(0, 18, 1, 0.1), 0.0, true)
	var walls := 0
	var moved := {}
	var from: Array = M.people.shoppers.map(func(w): return (w.node as Node3D).position)
	for i in 10800:
		await get_tree().process_frame
		if i % 60 == 0:
			for k in M.people.shoppers.size():
				var w: Dictionary = M.people.shoppers[k]
				var p: Vector3 = (w.node as Node3D).position
				if p.distance_to(from[k]) > 6.0:
					moved[k] = true
				if w.do != "sit" and M.level_of(p) >= 0 and M._near(w.lv, M.L(p)) != Vector2i((M.L(p) / 0.5).round()) and not _on_belt(p) and M.seats.all(func(e): return (e.pos as Vector3).distance_to(p) > 1.3) and Vector2(M._near(w.lv, M.L(p))).distance_to(M.L(p) / 0.5) > 1.6:
					walls += 1
					if walls < 6:
						print("[malltest]    in a wall? ", w.info.name, " ", w.do, " ", M.L(p).snappedf(0.1), " lv ", w.lv)
	ok(moved.size() >= M.people.shoppers.size() - 1, "%d of %d shoppers went somewhere" % [moved.size(), M.people.shoppers.size()])
	ok(M.people.paid > 8, "%d times somebody paid" % M.people.paid)
	ok(M.people.rides > 0, "%d escalator rides" % M.people.rides)
	ok(walls == 0, "nobody walks through walls or counters (%d)" % walls)
	P.teleport(Vector3(20, 0, -128), 0.0)
	await frames(90)
	ok(M.floors[0] == null and M.people == null, "far away: the shop floors are put away")
	ok(h >= 0.0, "done")
	print("[malltest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _on_belt(p: Vector3) -> bool:
	var a: Vector2 = M.L(p)
	return absf(absf(a.x) - 24.0) < 1.6 and a.y > -9.5 and a.y < 16.5


## picture of the grid round a till, for finding blocked ways
func grid(lv: int, x0: float, x1: float, z0: float, z1: float) -> void:
	var z := z1
	while z >= z0:
		var row := ""
		var x := x0
		while x <= x1:
			row += "." if M.cell_free(lv, Vector2(x, z)) else "#"
			x += 0.5
		print("[malltest]    %6.1f %s" % [z, row])
		z -= 0.5
