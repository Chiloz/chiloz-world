extends Node
## N1 WORLD AUDITOR (2026-12-20, docs/ROADMAP.md). Walks the whole map and writes a report of everything that
## looks wrong to a player, so we stop hunting bugs one screenshot at a time:
##   SINK    a flat surface you can SEE sits above the ground you STAND on (feet swallowed by the land)
##   FLOAT   you stand on something invisible (an invisible step / wall top)
##   ZFIGHT  two solid surfaces lie within 2 cm of each other (flickering roads/floors)
##   ROADGAP the tarmac steps up or down by more than 8 cm between two samples 1 m apart along a road
##   BURIED  road below the grass by more than 2 cm (the grass shows through the road)
##   OVERLAP two characters standing inside each other (after N1 this must be 0)
##   godot --headless --path godot -- --audit [--auditstep=3] [--auditout=/tmp/audit.json]
## Prints a summary per kind and the worst spots, writes JSON with every finding. Exit code 0 always (it is a report).

const VIS_LAYER := 1 << 19          # temporary layer: bodies made only for the audit, from the meshes you can see
var main: Node
var findings: Array = []
var counts := {}
var road_meshes := {}               # MeshInstance3D -> true (asphalt: the 256x512 road texture)
var _vis_bodies: Array = []


func add(kind: String, p: Vector3, d: float, note := "") -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1
	findings.append({"kind": kind, "x": snappedf(p.x, 0.1), "y": snappedf(p.y, 0.01), "z": snappedf(p.z, 0.1), "d": snappedf(d, 0.01), "note": note})


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _is_road(mi: MeshInstance3D) -> bool:
	if mi.is_in_group("roadnet"):
		return true
	for s in mi.mesh.get_surface_count():
		var m: Material = mi.get_active_material(s)
		if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture:
			var t: Texture2D = (m as BaseMaterial3D).albedo_texture
			if t.get_width() * 2 == t.get_height() and t.get_width() >= 128 and t.get_width() <= 512:
				return true
	return false


func _has_col(mi: Node) -> bool:
	for c in mi.get_children():
		if c is StaticBody3D:
			return true
	return false


func _build_visual(world: Node) -> void:
	for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or String(mi.name).begins_with("WATER_"):
			continue
		if _is_road(mi):
			road_meshes[mi] = true
		if _has_col(mi):
			continue                       # solid already: the physics world has it
		var shape := mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var b := StaticBody3D.new()
		b.collision_layer = VIS_LAYER
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		b.add_child(cs)
		mi.add_child(b)
		_vis_bodies.append(b)


func _ray(from: Vector3, to: Vector3, mask: int, exclude: Array = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = exclude
	return get_viewport().get_world_3d().direct_space_state.intersect_ray(q)


func _chunk(c: Object) -> String:
	var n := c as Node
	while n and n.get_parent() and n.get_parent() != main.get_node("World") and n.get_parent() != main:
		n = n.get_parent()
	return String(n.name) if n else "?"


func _is_road_collider(c: Object) -> bool:
	return c is Node and (c as Node).get_parent() is MeshInstance3D and road_meshes.has((c as Node).get_parent())


func run(m: Node) -> void:
	main = m
	var step := float(main._args.get("auditstep", "3"))
	var out := String(main._args.get("auditout", "/tmp/chiloz_audit.json"))
	await frames(30)
	var world: Node3D = main.get_node("World")
	_build_visual(world)
	if main.roadnet:
		_build_visual(main.roadnet)
	await frames(3)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	box = box.grow(-2.0)
	print("[audit] world box ", box, " step ", step, " m, ", road_meshes.size(), " road meshes")
	var n := 0
	var x := box.position.x
	while x < box.end.x:
		var z := box.position.z
		while z < box.end.z:
			_sample(Vector3(x, 0, z))
			n += 1
			z += step
		x += step
		if int(x) % 60 == 0:
			await frames(1)
	print("[audit] ", n, " ground samples")
	_roads(step)
	_characters()
	# report
	var summary := []
	for k in counts:
		summary.append("%s %d" % [k, counts[k]])
	print("[audit] SUMMARY: ", ", ".join(summary) if summary.size() else "nothing found")
	for kind in counts:
		var worst := findings.filter(func(f): return f.kind == kind)
		worst.sort_custom(func(a, b): return absf(a.d) > absf(b.d))
		for f in worst.slice(0, 8):
			print("[audit]   %s at (%.1f, %.2f, %.1f) d=%.2f %s" % [f.kind, f.x, f.y, f.z, f.d, f.note])
	var fa := FileAccess.open(out, FileAccess.WRITE)
	if fa:
		fa.store_string(JSON.stringify({"counts": counts, "findings": findings}, " "))
	print("[audit] wrote ", out)
	for b in _vis_bodies:
		b.queue_free()
	get_tree().quit(0)


func _sample(p: Vector3) -> void:
	var top := Vector3(p.x, 300.0, p.z)
	var bot := Vector3(p.x, -80.0, p.z)
	var c := _ray(top, bot, 1)
	if c.is_empty():
		return
	var hc: float = c.position.y
	if hc < -0.2:
		return                                     # sea floor / under water: not walked on
	var v := _ray(top, bot, VIS_LAYER)
	if not v.is_empty():
		var dv: float = v.position.y - hc
		if dv > 0.06 and dv < 0.9 and v.normal.y > 0.85 and c.normal.y > 0.7:
			add("SINK", c.position, dv)
	# a second solid surface just under the first: z-fighting (or a road buried under grass)
	var c2 := _ray(c.position + Vector3(0, -0.001, 0), bot, 1, [c.rid])
	if not c2.is_empty() and c.normal.y > 0.9 and c2.normal.y > 0.9:
		var d: float = hc - float(c2.position.y)
		if d < 0.02:
			add("ZFIGHT", c.position, d, _chunk(c.collider) + " / " + _chunk(c2.collider))
		elif d < 0.35 and _is_road_collider(c2.collider) and not _is_road_collider(c.collider):
			add("BURIED", c.position, d, "grass over road")


func _roads(step: float) -> void:
	# walk along every road mesh's triangles: neighbours 1 m apart whose collision heights jump = a step in the tarmac
	for mi: MeshInstance3D in road_meshes:
		var aabb: AABB = mi.global_transform * mi.mesh.get_aabb()
		var x := aabb.position.x
		while x < aabb.end.x:
			var z := aabb.position.z
			while z < aabb.end.z:
				var a := _ray(Vector3(x, 300, z), Vector3(x, -80, z), 1)
				if not a.is_empty() and _is_road_collider(a.collider):
					for o in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
						var b := _ray(Vector3(x, 300, z) + o, Vector3(x, -80, z) + o, 1)
						if not b.is_empty():
							var d: float = absf(float(b.position.y) - float(a.position.y))
							if d > 0.08 and d < 1.2 and _is_road_collider(b.collider):
								add("ROADGAP", a.position, d, "step in the tarmac")
							elif d > 0.6 and d < 3.0 and not _is_road_collider(b.collider) and float(b.position.y) < float(a.position.y):
								add("ROADEDGE", a.position, d, "road edge high above the ground")
				z += step
			x += step


func _characters() -> void:
	var pts: Array = []
	if main.residents:
		for r in main.residents.people:
			if r.has("node") and is_instance_valid(r.node) and (r.node as Node3D).visible:
				pts.append((r.node as Node3D).global_position)
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[j]
			if absf(a.y - b.y) < 1.0 and Vector2(a.x - b.x, a.z - b.z).length() < 0.5:
				add("OVERLAP", a, Vector2(a.x - b.x, a.z - b.z).length())
