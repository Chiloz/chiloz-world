extends Node3D
## G4: the gameplay of the web game, ported to the app, as ONE connected loop:
##   interact (E) -> talk to residents (dialogue, relationships) -> earn and spend kwacha (coins, fishing, selling, shops)
##   -> quests (favours, hotel stories, the Explorer's Atlas) that count everything the other systems announce.
## Web sources: interact.js, dialogue.js + dialoguedata.js, inventory.js + shops.js, questengine.js + questworld.js + quests.js (coins).
## Logic lives here and in inventory.gd / relations.gd / questlog.gd; everything on screen is gameui.gd.

const SCAN_EVERY := 0.4
const COIN_R := 1.5
const FISH_LINES := ["a kapenta (tiny, but it counts)", "a Bangweulu bream, a beauty", "a catfish with a serious moustache",
	"a tiger fish with more teeth than manners", "a squeaker catfish, and it is squeaking at you", "one old flip-flop", "nothing but vibes"]
# questdata.js favourFor() pools (kept identical; tools test checks the result against the JS)
const WANT := ["coffee", "samosa", "bread", "mango", "corn", "munkoyo", "maheu", "mango_juice", "chips", "flowers", "postcard", "rooibos", "hot_chocolate", "burger"]
const SIGHTS := ["tower", "town", "mall", "pitch", "park", "coffee", "hotel", "oldhouse", "cabins", "source"]
const ASK := ["Could you do me a small favour?", "I could use a hand, if you have a minute.", "Since you ask, there is one thing.", "Funny you should ask!"]
const THANKS := ["Natotela! That is a weight off.", "You are a star. Thank you!", "Perfect. I owe you one.", "Bwino! Just what I needed."]
const GIFT_LINES := {1: "That is thoughtful. Natotela!", 2: "You really did not have to. I love it.", 3: "Oh! This is wonderful. You are too kind.", 4: "I... wow. I do not know what to say. Thank you!"}
# what the app cannot count yet (emotes and caves come in a later phase): stories that need them are not offered.
# Swimming counts since G6 (one "swim" per second in deep water, like quests.js), so the Lifeguard's "Deep Water Check" is on.
const NOT_YET := {"count": ["dance", "sit", "wave"], "discover": ["cave"], "visit_prefix": "cave:"}

var main: Node
var _swim_t := 0.0
var player: CharacterBody3D
var residents: Node
var ui: Control
var inv: Inventory
var rel: Relations
var quests: QuestLog
var topics: Array = []
var cur := {}                 # the conversation on screen: {person, id, npc}
var sites: Array = []         # shops and venues: {id, name, shop, pos, r, verb, eat}
var land := {}                # landmark id -> landmark
var _inside := {}
var _scan_t := 0.0
var _water: Array = []
# coins
var coins: Array = []         # {id, pos, place}
var coin_state := {"day": 0, "taken": {}, "lifetime": 0}
var _coin_mm: MultiMeshInstance3D
var _t := 0.0
# fishing
var fishing := {}
var _rod: Node3D
var _greet_seen := {}


func setup(m: Node, p: CharacterBody3D, res: Node) -> void:
	main = m
	player = p
	residents = res
	inv = Inventory.new()
	rel = Relations.new()
	quests = QuestLog.new()
	for l in GameData.D.landmarks:
		land[l.id] = l
	for w in get_tree().get_nodes_in_group("water_body"):
		var a: AABB = (w as MeshInstance3D).global_transform * (w as MeshInstance3D).get_aabb()
		if a.size.x > 12.0 and a.size.z > 12.0:        # the sea, lakes and the river; pools are too small to fish in
			_water.append(a)
	_build_sites()
	_build_topics()
	_build_coins()
	inv.changed.connect(_on_inventory)
	quests.changed.connect(_on_quest)
	ui = preload("res://scripts/game/gameui.gd").new()
	ui.name = "GameUI"
	main.hud.add_child(ui)
	ui.setup(self, main.hud)
	sync_bag()
	friends_now()


# ================================================================== the world: shops, venues, fishing (interaction provider)
func _ground(x: float, z: float, from_y := 300.0, to_y := -60.0):
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, to_y, z), 1))
	return hit.position.y if hit else null


func _build_sites() -> void:
	for s in GameData.D.shop_sites + GameData.D.venues:
		if String(s.id).begins_with("mall:"):          # 2026-12-26: the mall has real shelves, tills and people now (scripts/world/mall.gd)
			continue
		var y = s.y
		if y == null:
			y = _ground(float(s.x), float(s.z))
		if y == null:
			continue
		sites.append({"id": s.id, "name": s.name, "shop": s.shop, "pos": Vector3(float(s.x), float(y), float(s.z)), "r": float(s.r), "verb": s.get("verb", "Shop"), "eat": s.get("eat", false)})


func best(p: Vector3) -> Dictionary:
	if not fishing.is_empty():
		return {"d": 0.0, "name": "Fishing", "actions": [{"label": "Reel in", "run": stop_fishing.bind("You reel in. Nothing this time.")}]}
	var bestd := 99.0
	var out := {}
	for s in sites:
		if absf(p.y - s.pos.y) > 1.6:
			continue
		var d := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		if d < s.r and d < bestd:
			bestd = d
			var site: Dictionary = s
			out = {"d": d, "name": s.name, "actions": [{"label": s.verb, "run": func(): ui.open_shop(site.shop, site.name, site.eat)}]}
	if out.is_empty():
		var w := _water_ahead()
		if not w.is_empty():
			out = {"d": 2.6, "name": "Water", "actions": [{"label": "Cast a line", "run": start_fishing}]}
	return out


func _forward() -> Vector3:
	var yaw: float = player.body.rotation.y
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _water_ahead() -> Dictionary:
	if not player.is_on_floor():
		return {}
	var p := player.global_position
	var f := _forward()
	for a: AABB in _water:
		if p.y < a.position.y - 0.15:
			continue
		for dist in [1.8, 3.0, 4.2]:
			var q: Vector3 = p + f * dist
			if q.x > a.position.x and q.x < a.end.x and q.z > a.position.z and q.z < a.end.z:
				# 2026-12-22: the box round a winding stream covers half the map (you could fish in the stadium), so look
				# straight down: there has to be real water there, with the ground well under it
				var y := _real_water(q)
				if not is_nan(y) and p.y > y - 0.15:
					return {"pt": Vector3(q.x, y, q.z)}
	return {}


func _real_water(q: Vector3) -> float:
	var space := player.get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 8.0, 16)      # water.gd LAYER
	var w := space.intersect_ray(rq)
	if w.is_empty():
		return NAN
	rq.collision_mask = 1
	var g := space.intersect_ray(rq)
	if not g.is_empty() and g.position.y > w.position.y - 0.08:
		return NAN
	return w.position.y


func start_fishing() -> void:
	var w := _water_ahead()
	if w.is_empty():
		main.hud.toast("Face some water first. Fish don't live in the grass.")
		return
	fishing = {"t": randf_range(6.0, 12.0), "from": player.global_position, "pt": w.pt}
	_rod = Node3D.new()
	var rod := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.012
	cyl.bottom_radius = 0.025
	cyl.height = 1.7
	rod.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.22, 0.1)
	rod.material_override = mat
	rod.position = Vector3(0.28, 1.05, -0.55)
	rod.rotation = Vector3(-0.9, 0, 0)
	_rod.add_child(rod)
	player.body.add_child(_rod)
	var bob := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.07
	sph.height = 0.14
	bob.mesh = sph
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.95, 0.2, 0.15)
	bm.emission_enabled = true
	bm.emission = Color(0.6, 0.1, 0.05)
	bob.material_override = bm
	bob.name = "Bobber"
	add_child(bob)
	bob.global_position = w.pt + Vector3.UP * 0.03
	fishing.bob = bob
	main.hud.toast("Line in. Patience…", 3.0)


func stop_fishing(msg := "") -> void:
	if fishing.is_empty():
		return
	if fishing.has("bob"):
		fishing.bob.queue_free()
	if _rod:
		_rod.queue_free()
		_rod = null
	fishing = {}
	if msg != "":
		main.hud.toast(msg, 3.0)


func _fish_tick(dt: float) -> void:
	if fishing.is_empty():
		return
	if player.global_position.distance_to(fishing.from) > 0.6:
		stop_fishing("You walked off and the fish got away.")
		return
	fishing.t -= dt
	(fishing.bob as Node3D).position.y = fishing.pt.y + 0.03 + sin(_t * 5.0) * 0.02 - (0.06 if fishing.t < 1.2 else 0.0)
	if fishing.t > 0.0:
		return
	var i := randi() % FISH_LINES.size()
	var id = GameData.D.fish_item[i]
	stop_fishing()
	if id == null:
		main.hud.toast("You caught " + FISH_LINES[i] + "!", 4.0)
		return
	var it := GameData.item(id)
	if inv.add(id, 1) > 0:
		main.hud.toast("You caught %s (%s). In your bag, worth K%d." % [it.name, it.get("note", ""), int(it.sell)], 4.5)
	else:
		main.hud.toast("You caught %s but your bag is full, so it swam away." % it.name, 4.5)


## eat or drink something from the bag (the web plays a pose; the app shows the line for now)
func use_item(id: String) -> bool:
	var r := inv.consume(id)
	if not r.ok:
		main.hud.toast(r.reason, 2.6)
		return false
	main.hud.toast(String(r.use.msg), 3.2)
	if player.character:
		player.character.wave(0.8)
	return true


# ================================================================== coins (the Kopala Journal's gold JOKACHI coins, K5 each, back every day)
func _build_coins() -> void:
	var j = GameData.load_save("coins")
	if typeof(j) == TYPE_DICTIONARY:
		coin_state.day = GameData.clampi_safe(j.get("day"), 0, 99999999)
		coin_state.lifetime = GameData.clampi_safe(j.get("lifetime"), 0, 999999)
		if typeof(j.get("taken")) == TYPE_DICTIONARY:
			coin_state.taken = j.taken
	if int(coin_state.day) != GameData.today():
		coin_state.day = GameData.today()
		coin_state.taken = {}
	var space := get_world_3d().direct_space_state
	for pi in GameData.D.coin_places.size():
		var P: Dictionary = GameData.D.coin_places[pi]
		var rs: int = (7919 * (pi + 3)) & 0xFFFFFFFF
		# ground level of this place: a low percentile of the first surfaces under the sky (roofs are higher)
		var hs := []
		for gx in 7:
			for gz in 7:
				var g = _ground(float(P.x) + (gx / 3.0 - 1.0) * float(P.hx) * 0.8, float(P.z) + (gz / 3.0 - 1.0) * float(P.hz) * 0.8)
				if g != null:
					hs.append(g)
		if hs.is_empty():
			continue
		hs.sort()
		var ref: float = hs[int(hs.size() * 0.25)]
		var got := 0
		var tries := 0
		while got < int(P.coins) and tries < 400:
			tries += 1
			rs = (rs * 1664525 + 1013904223) & 0xFFFFFFFF
			var rx := float(rs) / 4294967296.0
			rs = (rs * 1664525 + 1013904223) & 0xFFFFFFFF
			var rz := float(rs) / 4294967296.0
			var x: float = float(P.x) + (rx * 2.0 - 1.0) * float(P.hx) * 0.85
			var z: float = float(P.z) + (rz * 2.0 - 1.0) * float(P.hz) * 0.85
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, ref + 30.0, z), Vector3(x, ref - 6.0, z), 1))
			if not hit or hit.normal.y < 0.8 or absf(hit.position.y - ref) > 4.0:
				continue
			var pos: Vector3 = hit.position + Vector3.UP * 0.9
			if _in_water(pos):
				continue
			var sq := PhysicsShapeQueryParameters3D.new()
			var sh := SphereShape3D.new()
			sh.radius = 0.6
			sq.shape = sh
			sq.transform = Transform3D(Basis(), pos + Vector3.UP * 0.15)
			sq.collision_mask = 1
			if space.intersect_shape(sq, 1).size() > 0:
				continue
			var near := false
			for c in coins:
				if (c.pos as Vector3).distance_squared_to(pos) < 36.0:
					near = true
					break
			if near:
				continue
			coins.append({"id": "%s%d" % [P.id, got], "pos": pos, "place": P.name})
			got += 1
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.55
	mesh.bottom_radius = 0.55
	mesh.height = 0.1
	mesh.radial_segments = 24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.72, 0.16)
	mat.metallic = 0.6
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = Color(0.54, 0.35, 0.0)
	mat.emission_energy_multiplier = 0.6
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = coins.size()
	_coin_mm = MultiMeshInstance3D.new()
	_coin_mm.name = "Coins"
	_coin_mm.multimesh = mm
	_coin_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_coin_mm)
	_draw_coins()


func _in_water(v: Vector3) -> bool:
	for w in get_tree().get_nodes_in_group("water_body"):
		var a: AABB = (w as MeshInstance3D).global_transform * (w as MeshInstance3D).get_aabb()
		if v.x > a.position.x and v.x < a.end.x and v.z > a.position.z and v.z < a.end.z and v.y < a.end.y + 1.2:
			return true
	return false


func _draw_coins() -> void:
	var mm := _coin_mm.multimesh
	for i in coins.size():
		var c: Dictionary = coins[i]
		if coin_state.taken.has(c.id):
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -500, 0)))
		else:
			var b := Basis(Vector3.UP, _t * 2.2 + i) * Basis(Vector3.RIGHT, PI / 2.0)
			mm.set_instance_transform(i, Transform3D(b, c.pos + Vector3.UP * sin(_t * 2.0 + i) * 0.12))


func _coin_tick() -> void:
	if int(coin_state.day) != GameData.today():      # a new day: every coin is back
		coin_state.day = GameData.today()
		coin_state.taken = {}
	var p := player.global_position + Vector3.UP * 0.8
	for c in coins:
		if not coin_state.taken.has(c.id) and p.distance_to(c.pos) < COIN_R:
			coin_state.taken[c.id] = 1
			coin_state.lifetime = int(coin_state.lifetime) + 1
			GameData.write_save("coins", coin_state)
			inv.add_money(int(GameData.D.coin_k), "coin")
			quests.event("count", {"ev": "coin", "n": 1})
			main.hud.toast("+K%d  gold coin (%d/%d today)" % [int(GameData.D.coin_k), coin_state.taken.size(), coins.size()], 1.6)


func nearest_coin(x: float, z: float) -> Dictionary:
	var b := {}
	var bd := 1e12
	for c in coins:
		if coin_state.taken.has(c.id):
			continue
		var d := Vector2(c.pos.x - x, c.pos.z - z).length_squared()
		if d < bd:
			bd = d
			b = c
	return b


# ================================================================== per frame
func _physics_process(dt: float) -> void:
	if inv == null:
		return
	_t += dt
	_fish_tick(dt)
	_coin_tick()
	if player.get("swimming"):
		_swim_t += dt
		if _swim_t >= 1.0:
			_swim_t -= 1.0
			quests.event("count", {"ev": "swim", "n": 1})
	else:
		_swim_t = 0.0
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN_EVERY
		_scan_landmarks()


func _process(_dt: float) -> void:
	if _coin_mm:
		_draw_coins()


# ================================================================== the Explorer's Atlas
func _scan_landmarks() -> void:
	var p := player.global_position
	for l in GameData.D.landmarks:
		var d := Vector2(p.x - float(l.x), p.z - float(l.z)).length()
		var near: bool = d < float(l.r) and (not l.has("minY") or p.y > float(l.minY))
		if near and not _inside.has(l.id):
			_inside[l.id] = true
			quests.event("visit", {"id": l.id})
			found(l.id, l.name, int(l.k), l.get("item", {}), l.lore)
		elif not near and _inside.has(l.id) and d > float(l.r) + 4.0:
			_inside.erase(l.id)


func _reward(k: int, items: Dictionary, why: String) -> Array:
	if k > 0:
		inv.add_money(k, why)
	var got := []
	for id in items:
		if inv.add(id, int(items[id])) > 0:
			got.append(GameData.item(id).name)
		else:
			main.hud.toast("Your bag is full, so the %s was left behind." % GameData.item(id).name, 4.0)
	return got


func atlas_total() -> int:
	return GameData.D.landmarks.size() + GameData.D.cave_rooms.size()


func found(id: String, label: String, k: int, items: Dictionary, lore := "") -> bool:
	if not quests.discover(id):
		return false
	var got := _reward(k, items, "atlas:" + id)
	var n := quests.counts()
	var total: int = n.land + n.cave
	ui.discovered(label, k, got, lore, total, atlas_total())
	_rank_check(total)
	quests.event("discover", {"count": total, "counts": n})
	return true


func rank_for(n: int) -> int:
	var r := 0
	for i in GameData.D.ranks.size():
		if n >= int(GameData.D.ranks[i].at):
			r = i
	return r


func _rank_check(total: int) -> void:
	var r := rank_for(total)
	while quests.ranks < r:
		var next := quests.ranks + 1
		var rk: Dictionary = GameData.D.ranks[next]
		quests.set_rank(next)
		var got := _reward(int(rk.k), rk.get("item", {}), "rank:" + String(rk.name))
		main.hud.toast("New Explorer rank: %s!  +K%d%s" % [rk.name, int(rk.k), (" + " + ", ".join(got)) if got.size() else ""], 6.0)


func nearest_unfound(x: float, z: float) -> Dictionary:
	var b := {}
	var bd := 1e12
	for l in GameData.D.landmarks:
		if quests.has_found(l.id):
			continue
		var d := Vector2(float(l.x) - x, float(l.z) - z).length_squared()
		if d < bd:
			bd = d
			b = l
	return b


# ================================================================== quests: events in, favours and stories out
func count_for(s: Dictionary) -> int:
	return inv.count(s.item) if s.has("item") else inv.count_kind(s.kind)


func sync_bag() -> void:
	quests.sync_bag(count_for)


func friends_now() -> void:
	quests.event("friends", {"count": rel.friends()})


func _on_inventory(ev: String, e: Dictionary) -> void:
	if ev == "add" and GameData.item(e.id).get("kind", "") == "fish":
		quests.event("count", {"ev": "fish", "n": e.n, "kind": "fish", "id": e.id})
	if ev in ["buy", "sell", "gift", "use"]:
		quests.event("count", {"ev": ev, "n": int(e.get("n", 1)), "id": e.id})
	if ev in ["add", "remove"]:
		sync_bag()
	if ui:
		ui.refresh()


func _on_quest(ev: String, e: Dictionary) -> void:
	match ev:
		"accept":
			main.hud.toast("New quest: " + String(e.q.def.title), 4.0)
		"step":
			if e.done:
				main.hud.toast("Done: " + String(e.step.get("text", "a step of " + String(e.q.def.title))), 3.2)
		"ready":
			main.hud.toast("Quest ready: %s. Return to %s." % [e.q.def.title, giver_text(e.q.def)], 5.0)
	if ui:
		ui.refresh()


func giver_text(def: Dictionary) -> String:
	return String(def.giverName) if def.giverName != "" else "the " + String(def.giver)


static func _supported(steps: Array) -> bool:
	for s in steps:
		if s.t == "count" and NOT_YET.count.has(s.ev):
			return false
		if s.t == "discover" and NOT_YET.discover.has(s.get("kind", "")):
			return false
		if s.t == "visit" and String(s.id).begins_with(NOT_YET.visit_prefix):
			return false
	return true


static func story_def(s: Dictionary) -> Dictionary:
	return {"id": "story:" + String(s.id), "kind": "story", "giver": s.giver, "title": s.title, "offer": s.offer, "thanks": s.thanks, "steps": s.steps, "reward": s.reward}


func _story_ok(s: Dictionary) -> bool:
	if not _supported(s.steps):
		return false
	for r in s.get("requires", []):
		if not quests.is_done("story:" + String(r)):
			return false
	return not quests.is_done("story:" + String(s.id))


func story_for(job: String, level: int) -> Dictionary:
	if job == "":
		return {}
	for s in GameData.D.stories:
		if s.giver == job and int(s.get("minLevel", 0)) <= level and _story_ok(s) and not quests.is_active("story:" + String(s.id)):
			return story_def(s)
	return {}


func story_locked(job: String, level: int) -> bool:
	for s in GameData.D.stories:
		if s.giver == job and int(s.get("minLevel", 0)) > level and _story_ok(s):
			return true
	return false


## questdata.js favourFor(): the favour a resident asks for the `count`-th time (same result as the web for the same resident)
func favour_for(npc: Dictionary, count := 0) -> Dictionary:
	var nid: String = npc.get("id", "")
	if nid == "":
		return {}
	var nm: String = String(npc.get("name", ""))
	var h := GameData.fnv(nid)
	var kind := (h + count) % 5
	var pk := func(a: Array): return a[(h + count * 7) % a.size()]
	var base := {"id": "fav:%s:%d" % [nid, count], "kind": "favour", "giver": nid, "giverName": nm.left(40),
		"title": "A favour for " + (nm.left(24) if nm != "" else "a resident"), "thanks": pk.call(THANKS)}
	if kind == 0:
		var w: String = pk.call(WANT)
		var it := GameData.item(w)
		base.offer = pk.call(ASK) + " I would love " + String(it.name).to_lower() + ". Could you bring me one?"
		base.steps = [{"t": "have", "item": w, "n": 1, "consume": 1, "text": "Bring " + nm + " " + String(it.name).to_lower()}]
		base.reward = {"k": int(round(float(it.get("buy", 10)) * 1.5)) + 10, "rel": 3}
	elif kind == 1:
		var s: Dictionary = {}
		var sid: String = pk.call(SIGHTS)
		for l in GameData.D.landmarks:
			if l.id == sid:
				s = l
		base.offer = pk.call(ASK) + " I never get to see " + String(s.name) + ". Go there for me, and I will want to hear about it."
		base.steps = [{"t": "visit", "id": s.id, "text": "Visit " + String(s.name)}]
		base.reward = {"k": 30, "rel": 3}
	elif kind == 2:
		var n := 2 + (h % 2)
		base.offer = pk.call(ASK) + " Fresh fish, %d of them, from any water. I will pay you well." % n
		base.steps = [{"t": "have", "kind": "fish", "n": n, "consume": 1, "text": "Bring %s %d fish" % [nm, n]}]
		base.reward = {"k": 20 * n, "rel": 3}
	elif kind == 3:
		var n := 4 + (h % 3)
		base.offer = pk.call(ASK) + " There are gold coins lying around the valley. Collect %d of them, and I will swap them for notes." % n
		base.steps = [{"t": "count", "ev": "coin", "n": n, "text": "Collect %d gold coins" % n}]
		base.reward = {"k": 8 * n, "rel": 3}
	else:
		base.offer = pk.call(ASK) + " I have been meaning to say hello to some new faces. Greet two other residents for me."
		base.steps = [{"t": "talk", "n": 2, "unique": 1, "not": nid, "text": "Say hello to 2 other residents"}]
		base.reward = {"k": 25, "rel": 3}
	return base


func step_line(q: Dictionary, i: int) -> String:
	var s: Dictionary = q.def.steps[i]
	return String(s.get("text", "Keep going")) + ((" (%d/%d)" % [int(q.p[i]), int(s.n)]) if int(s.n) > 1 else "")


## the "Anything I can help with?" answer: hand in, remind, or offer the next story / favour
func offer_for(ctx: Dictionary) -> Dictionary:
	var npc: Dictionary = ctx.npc
	var lvl: int = int(ctx.level.id)
	sync_bag()
	for q in quests.active:
		if q.def.giver == npc.id or (npc.job != "" and q.def.giver == npc.job):
			if quests.ready(q):
				var r := quests.complete(q.def.id, inv, count_for)
				if not r.ok:
					return {"say": r.reason, "mood": "neutral"}
				friends_now()
				var bits := GameData.reward_text({"k": r.reward.k, "items": r.reward.items})
				main.hud.toast("Quest complete: %s  +%s" % [q.def.title, bits], 6.0)
				return {"say": "%s (%s)" % [q.def.thanks if q.def.thanks != "" else "Thank you!", bits], "mood": "excited", "gain": int(r.reward.rel)}
			var i := quests.first_open(q)
			return {"say": "Still on it? " + ((step_line(q, i) + ".") if i >= 0 else "Almost there.") + " Take your time.", "mood": "happy"}
	var story := story_for(npc.job, lvl)
	if not story.is_empty():
		story.giverName = npc.name
		var a := quests.accept(story)
		return {"say": story.offer, "mood": "happy", "gain": 1} if a.ok else {"say": a.reason, "mood": "neutral"}
	if story_locked(npc.job, lvl):
		return {"say": "I might have something for you, but I would rather know you a little better first.", "mood": "curious"}
	if quests.favour_done_today(npc.id):
		return {"say": "You have done more than enough for me today. Come back tomorrow, I will find something.", "mood": "happy"}
	var fav := favour_for(npc, quests.done_count_for(npc.id))
	if fav.is_empty():
		return {"say": "Nothing right now, but thank you for asking.", "mood": "happy"}
	var a2 := quests.accept(fav)
	return {"say": fav.offer, "mood": "happy", "gain": 1} if a2.ok else {"say": a2.reason, "mood": "neutral"}


## where the tracked quest points: a landmark for visit steps, the giver when it is ready
func target_of(q: Dictionary):
	if quests.ready(q):
		if q.def.kind == "story":
			var who = residents.find_job(q.def.giver)
			return who if who != null else Vector3(float(GameData.D.hotel_at.x), 0, float(GameData.D.hotel_at.z))
		return residents.find_id(q.def.giver)
	var i := quests.first_open(q)
	if i >= 0 and q.def.steps[i].t == "visit" and land.has(q.def.steps[i].id):
		var l: Dictionary = land[q.def.steps[i].id]
		return Vector3(float(l.x), 0, float(l.z))
	return null


# ================================================================== dialogue (dialogue.js): topics, relationships, the conversation
func _personality(npc: Dictionary) -> String:
	var s: float = npc.social
	return "cheeky" if s > 0.7 else ("shy" if s < 0.4 else "warm")


func _job_shop(ctx: Dictionary) -> Dictionary:
	return GameData.D.job_shop.get(ctx.npc.job, {}) if ctx.npc.job != "" else {}


func _build_topics() -> void:
	var D: Dictionary = GameData.D
	var T: Array = topics
	T.append({"id": "town", "group": "ask", "label": "Tell me about the town", "run": func(_c): return {"say": GameData.pick(D.town_facts), "mood": "happy"}})
	T.append({"id": "news", "group": "ask", "label": "Heard any news?", "run": func(_c): return {"say": GameData.pick(D.rumours), "mood": "curious"}})
	T.append({"id": "work", "group": "ask", "label": "How is work?", "when": func(c): return c.npc.job != "",
		"run": func(c): return {"say": "I am working as the %s today. %s" % [c.npc.job, c.npc.hello if c.npc.hello != "" else "Come say hello any time."], "mood": "happy"}})
	T.append({"id": "where", "group": "ask", "label": "Where is…?", "sub": "where"})
	T.append({"id": "explore", "group": "ask", "label": "Anything worth seeing?", "run": _topic_explore})
	T.append({"id": "shiny", "group": "ask", "label": "Seen anything shiny?", "min": 2, "hint": "Friends only", "run": _topic_shiny})
	T.append({"id": "compliment", "group": "chat", "label": "Pay a compliment", "run": _t_compliment})
	T.append({"id": "joke", "group": "chat", "label": "Tell a joke", "run": _t_joke})
	T.append({"id": "walk", "group": "chat", "label": "Walk with me", "min": 1, "hint": "Get to know them first", "run": _t_walk})
	T.append({"id": "gift", "group": "chat", "label": "Give a gift", "run": _topic_gift})
	T.append({"id": "stay", "group": "chat", "label": "See you around", "run": _t_stay})
	T.append({"id": "favour", "group": "favour", "label": "Anything I can help with?", "min": 1, "hint": "Get to know them first", "run": offer_for})
	# shops behind residents with a job (shops.js): bartender, waiters, chef, gardener, receptionist
	var seen := {}
	for job in D.job_shop:
		var js: Dictionary = D.job_shop[job]
		var shop: Dictionary = D.shops.get(js.shop, {})
		for id in shop.get("stock", []):
			var tid := "buy:%s:%s" % [js.shop, id]
			if seen.has(tid):
				continue
			seen[tid] = true
			var it := GameData.item(id)
			T.append({"id": tid, "group": "shop", "label": "%s (K%d)" % [it.name, int(it.buy)],
				"when": _t_sells.bind(String(js.shop)), "run": _t_buy.bind(String(js.shop), String(id))})
	T.append({"id": "sellfish", "group": "shop", "label": "Sell my fish", "when": func(c): return _job_shop(c).has("buysFish"), "run": _t_sellfish})


func _t_compliment(c: Dictionary) -> Dictionary:
	if c.rel.f.get("compDay", 0) == c.day:
		return {"say": "You already made my day today. Do not wear it out!", "mood": "happy"}
	return {"say": GameData.pick(GameData.D.compliments[_personality(c.npc)]), "mood": "happy", "gain": 3, "flag": {"compDay": c.day}}


func _t_joke(c: Dictionary) -> Dictionary:
	if c.rel.f.get("jokeDay", 0) == c.day:
		return {"say": "Ha, save some for tomorrow, I am out of laughs.", "mood": "neutral"}
	var jokes: Array = GameData.D.jokes
	var j: Array = jokes[GameData.fnv(String(c.npc.name) + str(c.day)) % jokes.size()]
	var funny: bool = float(c.npc.social) + randf() * 0.5 > 0.7
	return {"say": "%s %s %s" % [j[0], j[1], "…Ha! That is terrible. I love it." if funny else "…Hm. I will pretend I did not hear that."],
		"mood": "excited" if funny else "annoyed", "gain": 3 if funny else 1, "flag": {"jokeDay": c.day}}


func _t_walk(_c: Dictionary) -> Dictionary:
	return {"say": GameData.pick(["Sure, lead the way!", "Why not? I could use the company.", "Go on then, I will keep up."]), "mood": "happy", "action": "follow_player", "gain": 1}


func _t_stay(_c: Dictionary) -> Dictionary:
	return {"say": GameData.pick(["Tukamonana! Come by again.", "Take care out there!", "See you around, friend."]), "mood": "happy", "action": "wave", "close": true}


func _t_sells(c: Dictionary, shop_id: String) -> bool:
	return _job_shop(c).get("shop", "") == shop_id


func _t_buy(c: Dictionary, shop_id: String, item_id: String) -> Dictionary:
	var r := inv.buy(GameData.D.shops[shop_id], item_id, 1)
	if not r.ok:
		if String(r.reason).begins_with("You need K"):
			return {"say": "That is K%d, friend, and your pocket says K%d. Come back with more." % [int(GameData.item(item_id).buy), inv.balance()], "mood": "neutral"}
		return {"say": r.reason, "mood": "neutral"}
	return {"say": "%s That is K%d, into your bag it goes." % [_job_shop(c).line, int(r.cost)], "mood": "happy"}


func _t_sellfish(c: Dictionary) -> Dictionary:
	var bonus: float = float(_job_shop(c).buysFish)
	var total := 0
	var n := 0
	for e in inv.list():
		if e.item.kind == "fish":
			var r := inv.sell({"name": "Head chef", "buys": ["fish"]}, e.id, int(e.n), bonus)
			if r.ok:
				total += int(r.gain)
				n += int(r.n)
	if n == 0:
		return {"say": "Fish? Bring me something from the lake and I will pay more than the market does.", "mood": "curious"}
	return {"say": "Lovely, %d fish for the pot. K%d for you. Fresh is best." % [n, total], "mood": "excited", "gain": 1}


func _topic_explore(c: Dictionary) -> Dictionary:
	var n := nearest_unfound(c.player.x, c.player.z)
	var lv: int = int(c.level.id)
	if n.is_empty():
		return {"say": "You have seen every corner of the valley that I know about. Impressive. Have you tried the caves?", "mood": "excited", "gain": 1}
	var w2 := ""
	if lv >= 2:
		w2 = " It is " + GameData.where(c.player.x, c.player.z, float(n.x), float(n.z)) + " from here."
	elif lv == 1:
		w2 = " Somewhere " + GameData.compass(c.player.x, c.player.z, float(n.x), float(n.z)) + " of here, I think."
	return {"say": "Have you been to %s? %s.%s" % [n.name if lv >= 1 else "the " + String(n.region) + " side of the valley", String(n.lore).split(". ")[0].trim_suffix("."), w2], "mood": "happy", "gain": 1}


func _topic_shiny(c: Dictionary) -> Dictionary:
	var k := nearest_coin(c.player.x, c.player.z)
	if k.is_empty():
		return {"say": "Not a thing left! You have been busy collecting, have you not?", "mood": "happy"}
	var d := int(round(GameData.metres(c.player.x, c.player.z, k.pos.x, k.pos.z) / 10.0) * 10.0)
	return {"say": "Between you and me, something gold glinted %s of here, maybe %d m away, near %s. Do not tell anyone!" % [GameData.compass(c.player.x, c.player.z, k.pos.x, k.pos.z), maxi(10, d), k.place], "mood": "excited", "gain": 1}


func _topic_gift(c: Dictionary) -> Dictionary:
	var id := inv.gift_choice()
	if id == "":
		return {"say": "No gift? Your company is gift enough, honestly.", "mood": "happy"}
	if c.rel.f.get("giftDay", 0) == c.day:
		return {"say": "You already spoiled me today. Save something for tomorrow!", "mood": "happy"}
	var r := inv.gift(id)
	if not r.ok:
		return {"say": r.reason, "mood": "neutral"}
	return {"say": "A %s? %s" % [String(GameData.item(id).name).to_lower(), GIFT_LINES[int(r.gift)]], "mood": "excited", "gain": int(r.gift), "flag": {"giftDay": c.day}}


func player_name() -> String:
	if Net.signed_in() and String(Net.profile.get("name", "")) != "":
		return String(Net.profile.name)           # online: residents call you by your profile name
	return String(ChilozCharacter.roster().get(Settings.character, {}).get("name", "Traveller"))


## G5: a different account signed in (or out): its own wallet, bag, friendships, quests and coins
func switch_slot() -> void:
	if inv == null:
		return
	if not cur.is_empty():
		ui.close_talk()
	stop_fishing()
	inv.load_slot()
	rel.load_slot()
	quests.load_slot()
	coin_state = {"day": GameData.today(), "taken": {}, "lifetime": 0}
	var j = GameData.load_save("coins")
	if typeof(j) == TYPE_DICTIONARY and GameData.clampi_safe(j.get("day"), 0, 99999999) == GameData.today() and typeof(j.get("taken")) == TYPE_DICTIONARY:
		coin_state.taken = j.taken
		coin_state.lifetime = GameData.clampi_safe(j.get("lifetime"), 0, 999999)
	_inside = {}
	sync_bag()
	friends_now()
	ui.close_sheet()
	ui.refresh()


func ctx_for(person: Dictionary) -> Dictionary:
	var npc: Dictionary = person.npc
	var r := rel.get_rel(npc.id)
	var p := player.global_position
	return {"npc": npc, "person": person, "rel": r, "level": GameData.level_for(int(r.p)), "day": GameData.today(),
		"player": {"x": p.x, "y": p.y, "z": p.z, "name": player_name()}}


func topics_for(group: String, c: Dictionary) -> Array:
	return topics.filter(func(t): return t.group == group and (not t.has("when") or t.when.call(c)))


## Talk (E): open the conversation sheet
func open_talk(person: Dictionary) -> void:
	var npc: Dictionary = person.npc
	cur = {"person": person, "id": npc.id, "npc": npc}
	var first := int(rel.get_rel(npc.id).t) < 1
	var opening := _opening(npc, first)
	var r := rel.add(npc.id, 1)
	rel.note(npc.id, {"t": int(rel.get_rel(npc.id).t) + 1})
	residents.hold(person, 9999.0)
	ui.open_talk(person, opening)
	if r.up:
		ui.talk_status("You and %s are now %s! ♥" % [npc.name, _level_word(r.level)])
	quests.event("talk", {"id": npc.id, "job": npc.job})
	friends_now()


func _level_word(l: Dictionary) -> String:
	return "close friends" if int(l.id) >= 3 else ("friends" if int(l.id) == 2 else "acquaintances")


func _opening(npc: Dictionary, first: bool) -> String:
	var r := rel.get_rel(npc.id)
	var l := GameData.level_for(int(r.p))
	var name := player_name()
	if npc.job != "":
		return npc.hello
	if first or int(r.t) < 1:
		return residents.line_for(cur.person)
	var line := "%s! My favourite person in the valley. How have you been?" % name if int(l.id) >= 3 else ("Muli shani, %s! Good to see you again." % name if int(l.id) == 2 else "Oh, hello again, %s." % name)
	for t in topics:
		if t.id == r.last and t.group != "chat" and randf() < 0.4:
			line += " Last time we talked about " + String(t.label).to_lower().replace("?", "").replace("…", "") + "."
	return line


func close_talk() -> void:
	if cur.is_empty():
		return
	residents.hold(cur.person, 1.5)
	cur = {}


## a player choice -> the resident's answer, affinity, events
func run_topic(t: Dictionary) -> void:
	if cur.is_empty():
		return
	var c := ctx_for(cur.person)
	if t.has("sub"):
		ui.show_view(t.sub)
		return
	if topic_min(t, c) > int(c.level.id):
		say(t.label, {"say": GameData.pick(GameData.D.social_no), "mood": "neutral"}, {})
		return
	var r = t.run.call(c)
	if typeof(r) != TYPE_DICTIONARY or r.is_empty():
		r = {"say": "Hm, I lost my train of thought. Ask me again?", "mood": "curious"}
	say(t.label, r, t)


## the level a topic needs. One change from the web: a newcomer can ask the staff whose first story is for strangers
## (the Receptionist's "Welcome to Samfya") without first becoming acquaintances, which the daily cap made a two-day wait.
func topic_min(t: Dictionary, c: Dictionary) -> int:
	if t.id == "favour":
		if not story_for(String(c.npc.job), 0).is_empty():
			return 0
		for q in quests.active:            # handing in (or asking about) a quest you already have is always possible
			if q.def.giver == c.npc.id or (c.npc.job != "" and q.def.giver == c.npc.job):
				return 0
	return int(t.get("min", 0))


func say(player_text: String, r: Dictionary, topic: Dictionary) -> void:
	if cur.is_empty():
		return
	var id: String = cur.id
	var npc: Dictionary = cur.npc
	var person: Dictionary = cur.person
	var gain := int(r.get("gain", 0))
	var res := {}
	if gain > 0:
		res = rel.add(id, gain)
	if r.has("flag"):
		var f: Dictionary = rel.get_rel(id).f.duplicate()
		f.merge(r.flag, true)
		rel.note(id, {"f": f})
	if not topic.is_empty():
		rel.note(id, {"last": topic.id})
	ui.talk_line(player_text, r.say, r.get("mood", "neutral"))
	residents.speak(person, r.say, 5.0, String(r.get("mood", "neutral")))
	var act: String = r.get("action", "")
	if act == "wave":
		(person.char as ChilozCharacter).wave(1.6)
	elif act == "follow_player":
		residents.follow(person, 90.0)
	if gain > 0:
		ui.talk_status(("♥ +%d with %s" % [res.gained, npc.name]) if int(res.gained) > 0 else "They have given you all the warmth they have for today. Come back tomorrow.")
		if res.up:
			ui.talk_status("You and %s are now %s! ♥" % [npc.name, _level_word(res.level)])
			friends_now()
	ui.talk_head()
	if r.get("close", false):
		get_tree().create_timer(1.5).timeout.connect(func(): if cur.get("id", "") == id: ui.close_talk())


## Greet (Shift+E or the second pill): a wave and a line, no sheet, one point a day
func greet(person: Dictionary) -> void:
	var npc: Dictionary = person.npc
	var r := rel.get_rel(npc.id)
	var l := GameData.level_for(int(r.p))
	var name := player_name()
	var line: String = ("%s! Always a pleasure." % name) if int(l.id) >= 3 else (("Muli shani, %s!" % name) if int(l.id) == 2 else (("Hello again, %s." % name) if int(l.id) == 1 else GameData.pick(["Hello there!", "Muli shani!", "Good to see a new face."])))
	residents.hold(person, 3.5)
	(person.char as ChilozCharacter).wave(1.6)
	residents.speak(person, line)
	var first: bool = int(r.day) != GameData.today() or int(_greet_seen.get(npc.id, 0)) != GameData.today()
	_greet_seen[npc.id] = GameData.today()
	var res := rel.add(npc.id, 1) if first else {"gained": 0, "up": false}
	main.hud.toast(("You greeted %s  ♥ +1" % npc.name) if int(res.gained) > 0 else "You greeted " + String(npc.name), 2.2)
	if res.up:
		main.hud.toast("You and %s are now %s! ♥" % [npc.name, _level_word(res.level)], 3.5)
	quests.event("talk", {"id": npc.id, "job": npc.job})
	friends_now()
