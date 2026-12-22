extends Node3D
## N1 HOMES (2026-12-20, Josaphat: "some doors are not working properly, they are mismatched").
##
## The 48 Mini Town houses came over from the web as solid boxes with a door painted on (the web only opened the
## one you stood next to, with code Godot never had), so every door you walked up to was fake. Now each painted
## door works: stand at it, E = "Go inside". Inside is a furnished room the size of that house, built when you
## enter and freed when you leave (one at a time, so it costs nothing while you are outside). It sits high above
## the house (POCKET_Y) so it never clips the world; the door inside takes you back out to the same front step.
## Every house is different (seeded): wall colour, floor, which side the bedroom is, rug, sofa colour.
## Door spots come from the web (godot/data/homes.json, tools/godot/exporthomes.mjs) so they match the painted doors.
## Furnished with the web furniture pack (scripts/world/furniture.gd): bed, lamp, closet, plant, sofa, coffee table,
## bookcase, dining table and chairs, vases; five colour schemes.

const POCKET_Y := 600.0
const RANGE := 2.4
const WALL_H := 2.75
const PALETTE_WALL := [Color("efe6d6"), Color("e8d9c4"), Color("dfe8e4"), Color("f0dede"), Color("e4e0f0"), Color("f3ead0")]
const PALETTE_SOFA := [Color("3d6b8c"), Color("8c3d4a"), Color("4a7a4a"), Color("8a6a3a"), Color("5a4a7a")]
const PALETTE_FLOOR := [Color("a77b52"), Color("8a6240"), Color("c09a6a"), Color("6f4f36")]

var main: Node
var player: Node3D
var homes: Array = []        # {id, door: Vector3, yaw, box}
var inside = null            # the home you are in (Dictionary) or null
var room: Node3D = null
var _exit_at := Vector3.ZERO
var entered := 0             # tests


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Homes"
	var f := FileAccess.open("res://data/homes.json", FileAccess.READ)
	if f == null:
		return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var space := get_world_3d().direct_space_state
	var n := 0
	var moves := {}
	for mv in preload("res://scripts/world/worldplan.gd").data().moves:      # 2026-12-22: West End and Riverside Crescent
		moves[mv.id] = mv
	for h in d.homes:
		if h.kind != "town" or h.door == null:
			continue
		n += 1
		if moves.has(h.id):
			var mv: Dictionary = moves[h.id]
			var turn := float(mv.rot) - float(mv.orot)
			var off := Vector3(float(h.door.x) - float(mv.ox), 0, float(h.door.z) - float(mv.oz)).rotated(Vector3.UP, turn)
			h.door.x = float(mv.x) + off.x
			h.door.z = float(mv.z) + off.z
			h.door.yaw = float(h.door.yaw) + turn
			h.box.x = mv.x
			h.box.z = mv.z
			h.box.rot = mv.rot
			h.box.fy = float(mv.y) + float(mv.up)
		var yaw := float(h.door.yaw)
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))              # web yaw: looking along -Z at 0
		var step := Vector3(float(h.door.x), 0, float(h.door.z))
		var door := step + fwd * 3.1
		var q := PhysicsRayQueryParameters3D.create(step + Vector3.UP * 60.0, step + Vector3.DOWN * 30.0, 1)
		var hit := space.intersect_ray(q)
		var gy: float = float(hit.position.y) if not hit.is_empty() else float(h.box.fy)
		homes.append({"id": h.id, "n": n, "door": Vector3(door.x, gy, door.z), "step": Vector3(step.x, gy, step.z), "yaw": yaw, "box": h.box})


## N8: other houses with a working door (the Kopala Heights villas: scripts/world/villas.gd). h = {id, n, label, door,
## step, yaw, lux, box: {x, z, hw, hd, fy, doorX, seed}}
func add_home(h: Dictionary) -> void:
	homes.append(h)


## Interaction provider (main.gd _interactions)
func best(p: Vector3) -> Dictionary:
	if inside != null:
		var d := p.distance_to(_exit_at)
		if d < RANGE:
			return {"d": d, "name": String(inside.get("label", "Home %d" % inside.n)), "actions": [{"label": "Go outside", "run": leave}]}
		return {}
	var bd := RANGE
	var bh = null
	for h in homes:
		var dd: float = Vector2(p.x - h.door.x, p.z - h.door.z).length()
		if dd < bd and absf(p.y - float(h.door.y)) < 2.5:
			bd = dd
			bh = h
	if bh == null:
		return {}
	var hh: Dictionary = bh
	var label: String = String(hh.get("label", "Home %d · Mini Town" % hh.n))
	return {"d": bd, "name": label, "actions": [{"label": "Go inside", "run": func(): enter(hh)}]}


func enter(h: Dictionary) -> void:
	if main.hud and main.hud.has_method("fade"):
		main.hud.fade(func(): _go_in(h))
	else:
		_go_in(h)


func _go_in(h: Dictionary) -> void:
	_free_room()
	inside = h
	entered += 1
	room = _build(h)
	add_child(room)
	var start: Vector3 = room.get_meta("start")
	player.teleport(start, room.get_meta("yaw"), true)
	if main.sound and main.sound.has_method("ui"):
		main.sound.ui("open")


func leave() -> void:
	if inside == null:
		return
	var h: Dictionary = inside
	var out := func():
		inside = null
		_free_room()
		player.teleport(h.step + Vector3.UP * 0.4, float(h.yaw) + PI, false)
	if main.hud and main.hud.has_method("fade"):
		main.hud.fade(out)
	else:
		out.call()


func _free_room() -> void:
	if room and is_instance_valid(room):
		room.queue_free()
	room = null


## Leaving by any other way (Travel, respawn, falling) frees the room too.
func _physics_process(_dt: float) -> void:
	if inside != null and room and player.global_position.y < POCKET_Y - 20.0:
		inside = null
		_free_room()


# ------------------------------------------------------------------ the room
func _build(h: Dictionary) -> Node3D:
	var b: Dictionary = h.box
	var rng := RandomNumberGenerator.new()
	rng.seed = int(b.get("seed", 1))
	var hw: float = float(b.hw) - 0.15
	var hd: float = float(b.hd) - 0.15
	var dx: float = clampf(float(b.get("doorX", 0.9)), -hw + 0.8, hw - 0.8)
	var r := Node3D.new()
	r.name = "Room_" + String(h.id)
	r.position = Vector3(float(b.x), POCKET_Y, float(b.z))
	var wall := _mat(PALETTE_WALL[rng.randi() % PALETTE_WALL.size()], 0.9)
	var floor_m := _mat(PALETTE_FLOOR[rng.randi() % PALETTE_FLOOR.size()], 0.7)
	var ceil_m := _mat(Color("f7f4ee"), 0.95)
	var wood := _mat(Color("7a5536"), 0.6)
	var dark := _mat(Color("3b2a1e"), 0.6)
	var sofa := _mat(PALETTE_SOFA[rng.randi() % PALETTE_SOFA.size()], 0.85)
	var sheet := _mat(Color("f2efe8"), 0.9)
	var rug := _mat(Color.from_hsv(rng.randf(), 0.45, 0.6), 0.95)
	var T := 0.12
	# shell (local frame: +Z = front, door in the front wall at x = dx)
	_solid(r, floor_m, Vector3(0, -0.1, 0), Vector3(hw * 2 + 0.4, 0.2, hd * 2 + 0.4))
	_solid(r, ceil_m, Vector3(0, WALL_H + 0.1, 0), Vector3(hw * 2 + 0.4, 0.2, hd * 2 + 0.4))
	_solid(r, wall, Vector3(0, WALL_H / 2, -hd), Vector3(hw * 2, WALL_H, T))
	_solid(r, wall, Vector3(-hw, WALL_H / 2, 0), Vector3(T, WALL_H, hd * 2))
	_solid(r, wall, Vector3(hw, WALL_H / 2, 0), Vector3(T, WALL_H, hd * 2))
	var gl := dx - 0.6
	var gr := dx + 0.6
	_solid(r, wall, Vector3((-hw + gl) / 2, WALL_H / 2, hd), Vector3(gl + hw, WALL_H, T))
	_solid(r, wall, Vector3((gr + hw) / 2, WALL_H / 2, hd), Vector3(hw - gr, WALL_H, T))
	_solid(r, wall, Vector3(dx, (WALL_H + 2.15) / 2, hd), Vector3(1.2, WALL_H - 2.15, T))
	# the door you came in by (closed leaf, a bright gap of daylight around it)
	_solid(r, dark, Vector3(dx, 1.05, hd + 0.02), Vector3(1.1, 2.1, 0.06))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.95, 0.8)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.9, 0.7)
	glow.emission_energy_multiplier = 1.4
	_vis(r, glow, Vector3(dx, 2.12, hd - 0.01), Vector3(1.15, 0.03, 0.02))
	# windows (light boxes in the side walls)
	for sx in [-1.0, 1.0]:
		_vis(r, glow, Vector3(sx * (hw - 0.07), 1.5, -hd * 0.3), Vector3(0.02, 0.9, 1.1))
	var side := -1.0 if dx > 0 else 1.0                         # bedroom on the side away from the door
	var pal: String = ["classic", "navy", "wine", "forest", "sun"][rng.randi() % 5]
	var S := 1.3
	# bedroom (back corner): bed with its headboard to the back wall, a bedside lamp, a closet, a plant
	var bx := side * (hw - 1.2)
	var bed := "BedKing" if hw > 4.2 else "Bed"
	Furniture.place(r, bed, Vector3(bx, 0, -hd + 1.05), Vector3(0, 0, 1), S, pal)
	Furniture.place(r, "Lamp2", Vector3(bx - side * 1.35, 0, -hd + 0.35), Vector3(0, 0, 1), 1.0, pal)
	Furniture.place(r, "Closet", Vector3(-side * (hw - 0.35), 0, -hd + 1.0), Vector3(-side, 0, 0), S, pal)
	Furniture.place(r, "Plant", Vector3(-side * (hw - 0.4), 0, -hd + 2.1), Vector3(1, 0, 0), 1.6, pal, false)
	# living corner: rug, a double sofa against the side wall facing the room, coffee table, TV on the far wall,
	# a bookcase, a vase
	var lx := -side * (hw - 0.62)
	_vis(r, rug, Vector3(0, 0.01, hd * 0.15), Vector3(minf(2.6, hw * 1.2), 0.02, 1.8))
	Furniture.place(r, "SofaDouble", Vector3(lx, 0, hd * 0.15), Vector3(side, 0, 0), S, pal)
	Furniture.place(r, "CoffeeTable", Vector3(lx + side * 1.4, 0, hd * 0.15), Vector3(side, 0, 0), S, pal)
	Furniture.place(r, "Vase2", Vector3(lx + side * 1.4, 0.37, hd * 0.15), Vector3(1, 0, 0), 1.2, pal, false)
	_solid(r, dark, Vector3(side * (hw - 0.3), 0.35, hd * 0.15), Vector3(0.4, 0.7, 1.3))
	_vis(r, _mat(Color("101418"), 0.2), Vector3(side * (hw - 0.3), 1.05, hd * 0.15), Vector3(0.06, 0.65, 1.15))
	Furniture.place(r, "BookCaseBooks", Vector3(side * (hw - 0.3), 0, hd * 0.15 - 1.4), Vector3(-side, 0, 0), S, pal)
	# dining: a table and two chairs by the front wall, away from the door
	var tx := -dx * 0.9 if absf(dx) > 0.3 else hw * 0.5
	Furniture.place(r, "Table", Vector3(tx, 0, hd - 1.15), Vector3(1, 0, 0), 1.1, pal)
	for cz in [-1.0, 1.0]:
		Furniture.place(r, "ChairCushioned", Vector3(tx + cz * 0.95, 0, hd - 1.15), Vector3(-cz, 0, 0), 1.15, pal)
	Furniture.place(r, "Vase", Vector3(tx, 0.69, hd - 1.15), Vector3(1, 0, 0), 1.0, pal, false)
	if h.get("lux", false):                     # a villa: a long sofa, the big bookcase, plants, a lamp, a glass wall
		Furniture.place(r, "SofaLong", Vector3(0, 0, -0.6), Vector3(0, 0, 1), S, pal)
		Furniture.place(r, "BookCaseLargeBooks", Vector3(-side * (hw - 0.3), 0, 0.6), Vector3(side, 0, 0), S, pal)
		Furniture.place(r, "Lamp", Vector3(-1.9, 0, -0.6), Vector3(0, 0, 1), 1.2, pal)
		for k in 3:
			Furniture.place(r, "Plant", Vector3(-hw + 0.5 + k * (hw - 0.5), 0, hd - 0.4), Vector3(1, 0, 0), 1.9, pal, false)
		_vis(r, glow, Vector3(0, 1.6, -hd + 0.09), Vector3(hw * 1.6, 2.2, 0.02))          # the view through the back glass
	# warm ceiling light
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, WALL_H - 0.35, 0)
	lamp.light_color = Color(1.0, 0.88, 0.7)
	lamp.light_energy = 1.6
	lamp.omni_range = maxf(hw, hd) * 2.4
	lamp.shadow_enabled = false
	r.add_child(lamp)
	_vis(r, glow, Vector3(0, WALL_H - 0.05, 0), Vector3(0.5, 0.06, 0.5))
	_exit_at = r.position + Vector3(dx, 0, hd - 0.6)
	r.set_meta("start", r.position + Vector3(dx, 0.3, hd - 1.1))
	r.set_meta("yaw", PI)               # facing into the room (away from the door)
	return r


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _vis(parent: Node3D, m: Material, at: Vector3, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	return mi


func _solid(parent: Node3D, m: Material, at: Vector3, size: Vector3) -> void:
	var mi := _vis(parent, m, at, size)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	mi.add_child(body)
