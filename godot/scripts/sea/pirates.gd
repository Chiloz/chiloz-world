extends Node3D
## THE BLACK KAPENTA (2026-12-24): a pirate ship at anchor off the far islands. Not on the map, not in Travel, not in the update notes:
## you see her from the deck of the Zambezi Star, or you find her yourself. A crew of bones, a chest that fills up once a day, and
## something very big underneath that comes up when you do. Models: Quaternius' Pirate Kit (CC0), world/pirates/.

const DIR := "res://world/pirates/"
const AT := Vector2(2250.0, 1200.0)
const K := 2.3                                     # her size
const SEEN := 1100.0
const SEA_Y := -0.323
const DAILY := 60
const LINES := ["Captain Bwalya Bones, at your service. Mind the teeth.", "That chest? Help yourself. The dead don't pay rent.", "She's called the Black Kapenta. Small fish, big attitude.",
	"Don't look down. IT doesn't like it when you look down."]

var fleet: Node3D
var main: Node
var player: Node3D
var st := 0
var ship: StaticBody3D
var arms: Array = []                               # [node, how far down, delay]
var crew: Array = []
var cap: Node3D
var _tag: Label3D
var _up := 0.0
var _say := 0.0
var _line := 0
var from: Node3D                                   # the liner you came from
var chest := Vector3.ZERO
var _asked := false
var _coming := false                               # somebody is on the way: do not go away now


func setup(f: Node3D) -> void:
	fleet = f
	main = f.main
	player = f.player
	name = "BlackKapenta"
	position = Vector3(AT.x, SEA_Y, AT.y)
	rotation.y = 0.7


func near(p: Vector2, room: float) -> bool:
	return p.distance_to(AT) < room + 8.0


func _scene(n: String) -> Node3D:
	return (load(DIR + n + ".gltf") as PackedScene).instantiate()


func _anim(n: Node3D, clip: String, speed := 1.0) -> void:
	for a in n.find_children("*", "AnimationPlayer", true, false):
		var ap := a as AnimationPlayer
		for c in ap.get_animation_list():
			if String(c).ends_with(clip):
				ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
				ap.play(c, 0.3, speed)
				ap.seek(randf() * ap.get_animation(c).length, true)
				return


func build() -> void:
	if st == 2:
		return
	st = 2
	ship = StaticBody3D.new()
	add_child(ship)
	var hull := _scene("ship_large")
	hull.scale = Vector3.ONE * K
	ship.add_child(hull)
	var faces := PackedVector3Array()
	for mi in hull.find_children("*", "MeshInstance3D", true, false):
		var x := Transform3D(Basis.from_scale(Vector3.ONE * K)) * (mi as MeshInstance3D).transform
		for v in (mi as MeshInstance3D).mesh.get_faces():
			faces.append(x * v)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = sh
	ship.add_child(cs)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if ship == null:
		return
	for q in [["characters_skeleton", Vector2(-3.0, 1.1), 1.2, "Sword"], ["characters_skeleton", Vector2(-3.6, -1.2), 1.8, "Idle"], ["characters_sharky", Vector2(0.6, -1.4), 0.6, "Idle"], ["characters_skeleton", Vector2(0.9, 1.3), 2.4, "Wave"], ["characters_captain_barbarossa", Vector2(2.1, 0.2), -1.57, "Idle"],
			["prop_chest_gold", Vector2(-1.4, 0.0), -1.2, ""], ["prop_barrel", Vector2(1.7, 1.6), 0.0, ""], ["prop_skull", Vector2(-0.4, -1.6), 0.4, ""], ["prop_goldbag", Vector2(-1.9, 0.9), 0.4, ""]]:
		var n := _scene(q[0])
		ship.add_child(n)
		n.position = Vector3(q[1].x * K, deck(q[1].x * K, q[1].y * K), q[1].y * K)
		n.rotation.y = q[2]
		if q[3] != "":
			_anim(n, q[3])
			crew.append(n)
		if q[0] == "characters_captain_barbarossa":
			cap = n
		if q[0] == "prop_chest_gold":
			chest = n.position
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 44
	_tag.pixel_size = 0.0034
	_tag.outline_size = 10
	_tag.position = Vector3(0, 2.1, 0)
	_tag.visibility_range_end = 14.0
	_tag.text = "Captain Bwalya Bones"
	cap.add_child(_tag)
	for i in 6:
		var a := 0.5 + i * TAU / 6.0
		var t := _scene("characters_tentacle")
		add_child(t)
		var k := 0.62 + 0.13 * (i % 3)
		t.scale = Vector3.ONE * k
		t.position = Vector3(cos(a) * 27.0, -22.0, sin(a) * 15.0)
		t.rotation.y = -a + PI * 0.5
		_anim(t, "Tentacle_Idle" if i % 2 else "Tentacle_Poke", 0.55 + 0.1 * i)
		arms.append([t, 20.0 * k, i * 0.35])
	var l := OmniLight3D.new()                     # a sick green light, always on
	l.light_color = Color(0.35, 1.0, 0.6)
	l.light_energy = 1.6
	l.omni_range = 16.0
	l.position = Vector3(0, 7.0, 0)
	ship.add_child(l)


func deck(x: float, z: float) -> float:            # from below the yards down to her planks
	var a := ship.to_global(Vector3(x, 6.2, z))
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a - Vector3(0, 9.0, 0), 1))
	return ship.to_local(h.position).y if not h.is_empty() else 1.5


func _drop() -> void:
	for c in get_children():
		c.queue_free()
	ship = null
	cap = null
	arms.clear()
	crew.clear()
	st = 0
	_asked = false
	_up = 0.0


func _physics_process(dt: float) -> void:
	if main == null:
		return
	var d := Vector2(player.global_position.x - AT.x, player.global_position.z - AT.y).length()
	if st == 0 and d < SEEN:
		if not _asked:
			_asked = true
			for n in ["ship_large", "characters_skeleton", "characters_tentacle", "characters_captain_barbarossa", "characters_sharky", "prop_chest_gold"]:
				ResourceLoader.load_threaded_request(DIR + n + ".gltf")
		elif ["ship_large", "characters_skeleton", "characters_tentacle", "characters_captain_barbarossa", "characters_sharky", "prop_chest_gold"].all(func(n): return ResourceLoader.load_threaded_get_status(DIR + n + ".gltf") == ResourceLoader.THREAD_LOAD_LOADED):
			build()
	elif st == 2 and d > SEEN + 300.0 and not _coming:
		_drop()
	if st != 2 or arms.is_empty():
		return
	_up = move_toward(_up, 1.0 if d < 330.0 else 0.0, dt * 0.22)
	for a in arms:
		var k := smoothstep(0.0, 1.0, clampf(_up * 2.2 - float(a[2]) * 0.6, 0.0, 1.0))
		(a[0] as Node3D).position.y = lerpf(-22.0, -4.0, k)
		(a[0] as Node3D).visible = k > 0.01 or d < 330.0
	if _say > 0.0:
		_say -= dt
		if _say <= 0.0 and _tag:
			_tag.text = "Captain Bwalya Bones"


func aboard(p: Vector3) -> bool:
	if st != 2 or ship == null:
		return false
	var q := to_local(p)
	return absf(q.x) < 15.0 and absf(q.z) < 6.5 and q.y > 0.6 and q.y < 14.0


func climb(liner: Node3D = null) -> void:
	from = liner
	await fleet._go(func():
		main.sea.leave_helm()
		fleet._leave_wheels()
		if main.sea.cur and main.sea.cur.global_position.distance_to(global_position) < 200.0:
			main.sea.cur.anchored = true
			main.sea.cur.sails = 0.0
		fleet.on = null
		_coming = true
		if st != 2:
			await build()
		player.teleport(ship.to_global(Vector3(0.0, deck(0.0, 0.6) + 0.3, 0.6 * K)), rotation.y, true)
		_coming = false
		if not _known():
			GameData.write_save("kapenta", {"found": true})
			main.hud.toast("You found the BLACK KAPENTA!", 5.0))


func _save() -> Dictionary:
	var s = GameData.load_save("kapenta")
	return s if s is Dictionary else {}


func _known() -> bool:
	return bool(_save().get("found", false))


func open_chest() -> void:
	var s := _save()
	if int(s.get("day", -1)) == GameData.today():
		main.hud.toast("Empty. Even skeletons only get paid once a day.", 3.0)
		return
	s.day = GameData.today()
	s.found = true
	GameData.write_save("kapenta", s)
	var got: int = main.game.inv.add_money(DAILY, "The Black Kapenta")
	main.hud.toast("Pirate gold: K%d! The captain pretends not to see." % got, 4.0)


func _talk() -> void:
	_tag.text = "Captain Bwalya Bones\n" + LINES[_line % LINES.size()]
	_line += 1
	_say = 6.0


func best(p: Vector3) -> Dictionary:
	if st != 2 or ship == null or cap == null:
		return {}
	if aboard(p):
		var q := ship.to_local(p)
		if q.distance_to(chest) < 2.4:
			return {"d": 0.1, "name": "A chest", "actions": [{"label": "Open it", "run": open_chest}]}
		if q.distance_to(cap.position) < 3.0:
			return {"d": 0.2, "name": "Captain Bwalya Bones", "actions": [{"label": "Talk", "run": _talk}]}
		var acts := []
		var back: Node3D = fleet.last
		if main.sea.cur and main.sea.cur.global_position.distance_to(global_position) < 200.0:
			acts.append({"label": "Back to %s" % main.sea.cur.ship_name, "run": main.sea._board.bind(main.sea.cur)})
		if back:
			acts.append({"label": "Row back to %s" % back.ship_name, "run": fleet.board.bind(back)})
		acts.append({"label": "Row home to the terminal", "run": fleet.ashore})
		return {"d": 1.8, "name": "The Black Kapenta", "actions": acts}
	var d := Vector2(p.x - AT.x, p.z - AT.y).length()
	if d < 60.0 and (player.swimming or main.sea.on_ship()):
		return {"d": -1.0, "name": "A pirate ship", "actions": [{"label": "Climb aboard. What could go wrong?", "run": climb}]}
	if fleet.on and d < 420.0 and not fleet.on.manual:
		return {}
	return {}
