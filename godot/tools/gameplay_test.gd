extends Node
## G4 gameplay test, run inside the real game (world, residents, staff and physics loaded):
##   godot --headless --path godot -- --g4test
## Uses its own save slot (user://chiloz/g4test-*) so a real player's kwacha and quests are never touched, prints
## PASS / FAIL per check and quits with exit code 0 when everything passed.

var main: Node
var game: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[g4test] PASS ", what)
	else:
		failed += 1
		print("[g4test] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run(m: Node) -> void:
	main = m
	game = m.game
	var real_slot := GameData.slot
	GameData.slot = "g4test-%d" % (Time.get_ticks_usec() % 1000000)
	game.inv = Inventory.new()
	game.rel = Relations.new()
	game.quests = QuestLog.new()
	game.inv.changed.connect(game._on_inventory)
	game.quests.changed.connect(game._on_quest)
	game.coin_state = {"day": GameData.today(), "taken": {}, "lifetime": 0}
	game.set_physics_process(false)          # no coins or landmarks while the wallet is being checked
	await frames(2)

	# ---- 1. the favour a resident asks is the same as in the web game (questdata.js favourFor, via exportgameplay.mjs)
	var same := 0
	for s in GameData.D.parity:
		var f: Dictionary = game.favour_for({"id": s.id, "name": String(s.id).left(1).to_upper() + String(s.id).substr(1)}, int(s.count))
		var st: Dictionary = f.steps[0]
		var good: bool = f.title == s.title and f.offer == s.offer and f.thanks == s.thanks and int(f.reward.k) == int(s.reward.k) and st.t == s.step.t and st.get("text", "") == s.step.get("text", "")
		if good:
			same += 1
		else:
			print("[g4test]   parity differs: ", s.id, " #", s.count, "\n     app: ", f.offer, "\n     web: ", s.offer)
	ok(same == GameData.D.parity.size(), "favours match the web for %d/%d samples" % [same, GameData.D.parity.size()])
	ok(GameData.slug("Sione 2") == "sione-2" and GameData.slug("Kofi") == "kofi", "resident ids are the web's name slugs")

	# ---- 2. wallet and bag
	var inv: Inventory = game.inv
	ok(inv.balance() == 0 and inv.kinds() == 0, "a new player starts with K0 and an empty bag")
	ok(not inv.buy(GameData.shops.coffee, "coffee").ok, "cannot buy a coffee with K0")
	inv.add_money(100, "test")
	var r: Dictionary = inv.buy(GameData.shops.coffee, "coffee")
	ok(r.ok and inv.balance() == 82 and inv.count("coffee") == 1, "buy a coffee: K100 -> K82, one coffee in the bag")
	ok(not inv.buy(GameData.shops.coffee, "ring").ok, "a shop only sells its own stock")
	inv.add("bream", 2)
	r = inv.sell(GameData.shops.market, "bream", 2)
	ok(r.ok and int(r.gain) == 36 and inv.count("bream") == 0, "the market buys 2 bream for K36")
	ok(not inv.sell(GameData.shops.coffee, "coffee").ok, "the Daily Cup does not buy things back")
	for id in GameData.items.keys().slice(0, 30):
		inv.add(id, 1)
	ok(inv.kinds() == int(GameData.D.bag_slots), "the bag stops at %d kinds" % int(GameData.D.bag_slots))
	inv.add("coffee", 500)
	ok(inv.count("coffee") == 99, "a stack stops at 99")
	var c: Dictionary = inv.consume("coffee")
	ok(c.ok and inv.count("coffee") == 98, "drinking a coffee takes one")
	var top := 0
	for e in inv.list():
		top = maxi(top, int(e.item.get("gift", 0)))
	ok(inv.gift_choice() != "" and int(GameData.item(inv.gift_choice()).gift) == top, "the best gift in the bag is chosen for a resident")
	# reload from disk: the save is rebuilt field by field
	var inv2 := Inventory.new()
	ok(inv2.balance() == inv.balance() and inv2.count("coffee") == 98, "wallet and bag survive a restart")
	for e in inv.list():
		inv.remove(e.id, int(e.n))
	inv.spend(inv.balance())

	# ---- 3. relationships: daily cap
	var rel: Relations = game.rel
	var a: Dictionary = rel.add("test-npc", 5)
	var b: Dictionary = rel.add("test-npc", 5)
	ok(int(a.gained) == 5 and int(b.gained) == 3 and int(rel.get_rel("test-npc").p) == 8, "8 points a day per resident at most")

	game.set_physics_process(true)
	# ---- 4. the full loop with the real staff: the Receptionist's "Welcome to Samfya"
	var res: Node = main.residents
	ok(res.staff.size() == 13, "13 hotel staff on shift (%d)" % res.staff.size())
	var desk = _staff("Receptionist")
	ok(desk != null, "the Receptionist is at the desk")
	if desk == null:
		_finish(real_slot)
		return
	main.player.teleport(desk.node.global_position + Vector3(0, 0.3, 1.6), 0.0, true)
	await frames(6)
	ok(main._offer.get("name", "").begins_with(String(desk.npc.name)), "standing at the desk offers Talk to the Receptionist (%s)" % main._offer.get("name", ""))
	game.open_talk(desk)
	ok(game.ui.talk.visible and game.cur.npc.job == "Receptionist", "Talk opens the conversation sheet")
	var fav := _topic("favour")
	ok(game.topic_min(fav, game.ctx_for(desk)) == 0, "a newcomer can ask the Receptionist for her first story")
	game.run_topic(fav)
	var q = game.quests.rec("story:welcome")
	ok(q != null, "Welcome to Samfya accepted")
	game.ui.close_talk()
	for job in ["Lifeguard", "Bartender"]:
		var s = _staff(job)
		game.open_talk(s)
		game.ui.close_talk()
	inv.add_money(50, "test")
	game.open_talk(_staff("Bartender"))
	game.ui.show_view("shop")
	var shop_topics: Array = game.topics_for("shop", game.ctx_for(game.cur.person))
	ok(shop_topics.size() == 4, "the Bartender sells 4 drinks through the dialogue")
	game.run_topic(shop_topics[0])
	game.ui.close_talk()
	ok(q != null and game.quests.ready(q), "talk to the Lifeguard and the Bartender and buy something: quest ready")
	var k_before := inv.balance()
	game.open_talk(desk)
	game.run_topic(fav)
	game.ui.close_talk()
	ok(game.quests.is_done("story:welcome") and inv.balance() == k_before + 60 and inv.count("lucky_coin") == 1, "hand-in pays K60 and a lucky coin")

	# ---- 5. a favour from an ordinary resident, then gated by friendship
	var someone: Dictionary = res.people[0] if res.people.size() > 0 else {}
	if not someone.is_empty():
		game.open_talk(someone)
		game.run_topic(fav)
		ok(game.quests.rec("fav:%s:0" % someone.npc.id) == null, "a stranger does not hand out favours yet")
		game.rel.add(someone.npc.id, 0)
		game.rel.all[someone.npc.id].p = 12
		game.run_topic(fav)
		ok(game.quests.rec("fav:%s:0" % someone.npc.id) != null, "an acquaintance asks a favour")
		game.ui.close_talk()

	# ---- 6. stories the app cannot count yet are not offered (caves); swimming counts since G6
	ok(not game.story_for("Lifeguard", 3).is_empty() and game.story_for("Butler", 3).is_empty(), "the Lifeguard's swim story is offered (G6); cave stories still wait")
	ok(not game.story_for("Head chef", 3).is_empty(), "the Head chef's fish story is offered")

	# ---- 7. coins
	ok(game.coins.size() >= 50, "%d gold coins placed (web: 72)" % game.coins.size())
	if game.coins.size() > 0:
		var coin: Dictionary = game.coins[0]
		var kb := inv.balance()
		main.player.teleport(coin.pos - Vector3(0, 0.9, 0), 0.0, true)
		await frames(8)
		ok(game.coin_state.taken.has(coin.id) and inv.balance() == kb + int(GameData.D.coin_k), "walking into a coin pays K5 (%s)" % coin.place)

	# ---- 8. the Atlas
	var l: Dictionary = GameData.D.landmarks[0]
	main.player.teleport(Vector3(float(l.x), 10.0, float(l.z)), 0.0)
	await frames(40)
	ok(game.quests.has_found(l.id), "walking into %s discovers it" % l.name)

	# ---- 9. fishing at Samfya Beach
	var sea: AABB = game._water[0]
	for wa: AABB in game._water:
		if wa.size.x * wa.size.z > sea.size.x * sea.size.z:
			sea = wa
	main.player.teleport(Vector3(sea.position.x - 1.5, 0.0, float(main.spots.beach.z)), 0.0)
	await frames(10)
	var facing := -1
	for step in 12:                              # the wide sandy beach: walk down it to where the water really starts
		for k in 16:
			main.player.body.rotation.y = k * TAU / 16.0
			if not game._water_ahead().is_empty():
				facing = k
				break
		if facing >= 0:
			break
		main.player.teleport(main.player.global_position + Vector3(1.5, 0.0, 0.0), 0.0)
		await frames(8)
	if facing < 0:
		print("[g4test]   player at ", main.player.global_position, " floor=", main.player.is_on_floor())
		for wa in game._water:
			print("[g4test]   water ", wa)
	var here: Vector3 = main.player.global_position
	main.player.teleport(Vector3(-200.0, 0.0, -100.0), 0.0)
	await frames(10)
	var dry := true
	for k in 16:
		main.player.body.rotation.y = k * TAU / 16.0
		dry = dry and game._water_ahead().is_empty()
	ok(dry, "no fishing on the football pitch")
	main.player.teleport(here, 0.0)
	await frames(10)
	main.player.body.rotation.y = facing * TAU / 16.0
	ok(facing >= 0, "Cast a line is offered at the shore of Samfya Beach")
	if facing >= 0:
		var fish_before: int = inv.count_kind("fish") + inv.count_kind("junk")
		for attempt in 12:
			game.start_fishing()
			game.fishing.t = 0.05
			await frames(4)
			if inv.count_kind("fish") + inv.count_kind("junk") > fish_before:
				break
		ok(inv.count_kind("fish") + inv.count_kind("junk") > fish_before, "a catch goes into the bag")
		game.start_fishing()
		main.player.global_position += Vector3(1.5, 0, 0)
		await frames(3)
		ok(game.fishing.is_empty(), "walking off cancels fishing")

	# ---- 10. shops in the world and directions
	ok(game.sites.size() + main.mall.shops.size() >= 30, "%d shop counters and venues in the world (%d in the mall)" % [game.sites.size() + main.mall.shops.size(), main.mall.shops.size()])
	ok(GameData.directions(GameData.D.places[0], 0, 0).contains(" m "), "Where is…? gives metres and a compass direction")
	_finish(real_slot)


## screenshot set-ups (own save slot as well)
func demo(m: Node, view: String) -> void:
	main = m
	game = m.game
	GameData.slot = "g4demo"
	game.inv = Inventory.new()
	game.rel = Relations.new()
	game.quests = QuestLog.new()
	game.inv.changed.connect(game._on_inventory)
	game.quests.changed.connect(game._on_quest)
	var inv: Inventory = game.inv
	if inv.balance() == 0:
		inv.add_money(245, "demo")
		for id in ["coffee", "samosa", "bream", "tigerfish", "flowers", "mango", "chitenge"]:
			inv.add(id, 2 if id in ["bream", "mango"] else 1)
	if game.quests.active.is_empty():
		game.quests.accept(game.story_def(GameData.D.stories[0]))
		game.quests.accept(game.favour_for({"id": "kofi", "name": "Kofi"}, 0))
		game.quests.accept(game.story_def(GameData.D.stories[4]))
		for id in ["city", "tower", "hotel", "coffee", "mall"]:
			game.quests.discover(id)
		game.quests.event("talk", {"id": "x", "job": "Lifeguard"})
	game.ui.refresh()
	await frames(4)
	var bar = _staff("Bartender")
	match view:
		"talk", "shop":
			main.player.teleport(bar.node.global_position + Vector3(0, 0.3, 1.8), 0.0, true)
			await frames(4)
			main.player.yaw = 0.0
			game.rel.add(bar.npc.id, 8)
			game.open_talk(bar)
			game.run_topic(_topic("joke"))
			if view == "shop":
				game.ui.show_view("shop")
			await frames(3)
			print("[g4demo] talk visible=", game.ui.talk.visible, " rect=", game.ui.talk.get_global_rect(), " cur=", game.cur.get("id", ""), " chips=", game.ui.talk_chips.get_child_count())
			if DisplayServer.get_name() == "headless":
				get_tree().quit()
		"prompt":
			main.player.teleport(bar.node.global_position + Vector3(0, 0.3, 1.8), 0.0, true)
			await frames(3)
			main.player.yaw = 0.0
			main.player.pitch = -0.25
		"bag", "quests", "atlas":
			game.ui.open_journal(view)
		"counter":
			game.ui.open_shop("market", "Mini Town market")


func _staff(job: String):
	for p in main.residents.staff:
		if p.npc.job == job:
			return p
	return null


func _topic(id: String) -> Dictionary:
	for t in game.topics:
		if t.id == id:
			return t
	return {}


func _finish(real_slot: String) -> void:
	var dir := "user://chiloz/" + GameData.slot
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)
	GameData.slot = real_slot
	print("[g4test] %d passed, %d failed" % [passed, failed])
	if main._args.has("shot"):
		return
	get_tree().quit(0 if failed == 0 else 1)
