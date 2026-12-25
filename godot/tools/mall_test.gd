extends Node
## The mall and the shopkeepers (scripts/world/mall.gd, scripts/life/keepers.gd).  --mallscan: what stands empty   --malltest   --malldemo=shop0 --shot=a.png
func run(m: Node) -> void:
	for i in 30:
		await get_tree().physics_frame
	if m._args.has("mallscan"):
		await scan(m)
	if m._args.has("malltest"):
		await test(m)
	if m._args.has("malldemo"):
		await demo(m)
	if not m._args.has("malldemo"):
		get_tree().quit()


var good := 0
var bad := 0
func ok(c: bool, t: String) -> void:
	if c:
		good += 1
	else:
		bad += 1
	print("  ", "ok   " if c else "FAIL ", t)


func test(m: Node) -> void:
	var M: Node3D = m.mall
	var P: CharacterBody3D = m.player
	P.global_position = Vector3(19, 1.3, 36)
	P.velocity = Vector3.ZERO
	for i in 60:
		await get_tree().physics_frame
	ok(M.built, "the mall builds itself when you come near")
	for i in 90:
		await get_tree().physics_frame
	ok(M.made == M.shops.size() + 1 and M._todo.is_empty(), "%d places built, one a frame" % M.made)
	var sp: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	# ---- nothing overlaps, everything stands on the floor
	var rects := {}
	for sh in M.shops:
		var f: Transform3D = M.frame(sh)
		var a: Vector3 = f * Vector3(-sh.w * 0.5, 0, 0)
		var b: Vector3 = f * Vector3(sh.w * 0.5, 0, -sh.d)
		var r := Rect2(minf(a.x, b.x), minf(a.z, b.z), absf(a.x - b.x), absf(a.z - b.z))
		for k in rects:
			if absf(rects[k][1] - sh.fy) < 1.0 and rects[k][0].grow(-0.02).intersects(r.grow(-0.02)):
				ok(false, "%s runs into %s: %s %s" % [sh.name, k, r, rects[k][0]])
		rects[sh.id + " " + sh.name] = [r, sh.fy]
		var hang := 0
		for q in [a, b, Vector3(a.x, sh.fy, b.z), Vector3(b.x, sh.fy, a.z)]:
			var c: Vector3 = q.lerp(f * Vector3(0, 0, -sh.d * 0.5), 0.06)
			var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, sh.fy + 0.1, c.z), Vector3(c.x, sh.fy - 0.5, c.z), 1, [P.get_rid()]))
			hang += int(h.is_empty() or absf(h.position.y - sh.fy) > 0.15)
		if hang > 0:
			ok(false, "%s: %d corners hang over nothing %s" % [sh.name, hang, r])
	# ---- can you walk to every counter? flood each floor from the middle with a body the size of a player
	var S := 0.3
	var cap := CylinderShape3D.new()
	cap.radius = 0.3
	cap.height = 1.0
	var u := PhysicsShapeQueryParameters3D.new()
	u.shape = cap
	u.collision_mask = 1
	u.exclude = [P.get_rid()]
	var need := {}
	for s in m.game.sites:
		if String(s.id).begins_with("mall:"):
			need[s.id] = s
	var reach := 0
	for fl in 3:
		var y: float = M.FY[fl]
		var st := Vector2i(int(3.0 / S), int(45.0 / S))
		var seen := {st: true}
		var q: Array = [st]
		while not q.is_empty():
			var c: Vector2i = q.pop_back()
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if seen.has(n) or n.x * S < -21 or n.x * S > 58 or n.y * S < -9 or n.y * S > 98:
					continue
				seen[n] = false
				u.transform = Transform3D(Basis(), Vector3(n.x * S, y + 0.85, n.y * S))
				if not sp.intersect_shape(u, 1).is_empty():
					continue
				var g := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(n.x * S, y + 0.4, n.y * S), Vector3(n.x * S, y - 0.4, n.y * S), 1))
				if g.is_empty():
					continue
				seen[n] = true
				q.append(n)
		for id in need:
			var s: Dictionary = need[id]
			if absf(s.pos.y - y) > 1.0:
				continue
			var k := false
			for n in seen:
				if seen[n] and Vector2(n.x * S - s.pos.x, n.y * S - s.pos.z).length() < 0.6:
					k = true
					break
			reach += int(k)
			if not k:
				ok(false, "cannot walk to the counter of %s %s" % [s.name, s.pos])
	ok(reach == need.size(), "%d of %d counters can be reached on foot" % [reach, need.size()])
	# ---- a keeper at every counter, standing free, and you can buy
	var K: Node3D = m.keepers
	var served := 0
	for id in need:
		var s: Dictionary = need[id]
		var near := false
		for d in K.posts:
			if (d.at as Vector3).distance_to(s.pos) < 3.2:
				near = true
				u.transform = Transform3D(Basis(), d.at + Vector3(0, 0.85, 0))
				if not sp.intersect_shape(u, 1).is_empty():
					ok(false, "%s stands inside something" % d.name)
		served += int(near)
		if not near:
			ok(false, "nobody behind the counter of " + s.name)
	ok(served == need.size(), "%d counters have somebody behind them" % served)
	for id in ["mall:2", "mall:14", "mall:court0"]:
		var s: Dictionary = need[id]
		P.global_position = s.pos + Vector3(0, 0.1, 0)
		P.velocity = Vector3.ZERO
		for i in 120:
			await get_tree().physics_frame
		var b: Dictionary = m.game.best(P.global_position)
		ok(not b.is_empty() and b.name == s.name, "%s: the prompt says %s" % [id, b.get("name", "nothing")])
		var d: Dictionary = K.nearest()
		ok(not d.is_empty() and d.last > 0.0, "%s greets you" % d.get("name", "nobody"))
		if b.is_empty():
			continue
		var n: int = K.sales
		b.actions[0].run.call()
		await get_tree().physics_frame
		ok(not m.game.ui.mode.is_empty(), "the shop window opens")
		K.sold()
		ok(K.sales == n + 1 and d.say.text != "", "and says: " + d.say.text)
		m.game.ui.close_sheet()
	for d in K.posts:
		if not String(d.id).begins_with("mall:"):
			print("     outside: ", d.name, " ", d.at)
	# ---- the escalators carry you
	for e in [[Vector3(7.5, 2.4, 21.8), 6.06, true], [Vector3(19.5, 7.4, 69.8), 11.06, true], [Vector3(13.5, 6.2, 68.2), 1.06, false], [Vector3(25.5, 11.0, 20.2), 6.06, false]]:
		P.global_position = e[0]
		P.velocity = Vector3.ZERO
		for i in 60 * 14:
			await get_tree().physics_frame
			if absf(P.global_position.y - e[1]) < 0.12:
				break
		ok(absf(P.global_position.y - e[1]) < 0.35, "escalator %s from %s: now at %s" % ["up" if e[2] else "down", e[0], P.global_position.snappedf(0.1)])
	P.global_position = Vector3(198, 3, 0)
	for i in 60:
		await get_tree().physics_frame
	ok(not M.built and M._base == null, "far away the mall inside is gone again")
	print("MALLTEST ", good, " ok, ", bad, " FAIL")


func demo(m: Node) -> void:
	m.mall.ready_now()


func scan(m: Node) -> void:
	var sp: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var skip: Array[RID] = [m.player.get_rid()]
	var ray := func(a: Vector3, b: Vector3) -> Dictionary: return sp.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, skip))
	print("MALL maps, 2 m a sign: . floor, # wall/thing, ' ' hole; x from -20 to 58, z from -14 down to 104")
	for fy in [1.06, 6.06, 11.06, 16.06]:
		print("FLOOR ", fy)
		for z in range(-14, 106, 3):
			var l := ""
			for x in range(-20, 60, 2):
				var h: Dictionary = ray.call(Vector3(x + 0.5, fy + 3.6, z + 0.5), Vector3(x + 0.5, fy - 0.6, z + 0.5))
				if h.is_empty():
					l += " "
				elif absf(h.position.y - fy) < 0.12:
					l += "."
				else:
					l += "#"
			print("%4d %s" % [z, l])
	# ---- buildings you can walk into: cells under a roof, joined to the open air through a door
	var H: Image = load("res://world/snow_map.res")
	var W := 1040
	var cell := {}
	for z in range(0, W, 1):
		for x in range(0, W, 1):
			var top := H.get_pixel(x, z).r
			var wx := x - 520 + 0.5
			var wz := z - 520 + 0.5
			if wx > -22 and wx < 60 and wz > -16 and wz < 106:
				continue
			var g: Dictionary = ray.call(Vector3(wx, top - 0.5, wz), Vector3(wx, top - 30.0, wz))
			if g.is_empty() or top - g.position.y < 2.2 or g.normal.y < 0.9:
				continue
			cell[Vector2i(x, z)] = [g.position.y, top]
	var seen := {}
	var out := []
	for k in cell:
		if seen.has(k):
			continue
		var q: Array = [k]
		seen[k] = true
		var part: Array = []
		var door := 0
		while not q.is_empty():
			var c: Vector2i = q.pop_back()
			part.append(c)
			var y: float = cell[c][0]
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				var a := Vector3(c.x - 519.5, y + 1.1, c.y - 519.5)
				var b := Vector3(n.x - 519.5, y + 1.1, n.y - 519.5)
				if not (ray.call(a, b) as Dictionary).is_empty() or not (ray.call(b, a) as Dictionary).is_empty():
					continue
				if cell.has(n) and absf(cell[n][0] - y) < 0.5:
					if not seen.has(n):
						seen[n] = true
						q.append(n)
				elif n.x >= 0 and n.y >= 0 and n.x < W and n.y < W and absf(H.get_pixel(n.x, n.y).r - y) < 0.6:
					door += 1
		if part.size() < 24 or door == 0:
			continue
		var mid := Vector2.ZERO
		var lo := INF
		for c in part:
			mid += Vector2(c.x - 519.5, c.y - 519.5) / part.size()
			lo = minf(lo, cell[c][0])
		var things := 0
		for c in part:
			things += int(cell[c][0] > lo + 0.25)
		# an open canopy has more way out than wall
		out.append([part.size(), door, mid.round(), snappedf(lo, 0.1), snappedf(cell[part[0]][1] - lo, 0.1), things])
	out.sort_custom(func(a, b): return a[0] > b[0])
	for o in out.slice(0, 60):
		if float(o[1]) / sqrt(float(o[0])) < 2.2:
			print("ROOM %4d m2  ways out %3d  at %s  floor %.1f  height %.1f  things on the floor %d" % o)
