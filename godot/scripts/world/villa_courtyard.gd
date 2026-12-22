extends "res://scripts/world/villa_base.gd"
## THE COURTYARD HOUSE (2026-12-22, No. 2, Villa Kalulu), from Josaphat's night picture: one storey of dark concrete in a U
## round a garden with a big old tree and a 16 m lap pool. Every room is glass on the garden side, under a deep roof with a
## timber ceiling: two bedrooms on one side, kitchen and dining across the back, a lounge with a bar on the other.


func design() -> void:
	name = "Courtyard"
	ground([["floor_tile", -8, -13, 8, 14], ["floor_tile", -14, -8, -8, 14], ["floor_tile", 8, -4, 14, 14], ["dark_concrete", 8, -15, 15, -4],
		["lawn", -7, -8, -1, 5], ["hole", 0, -10, 6, 6]])
	garden_wall([[-14.7, 8.0]], "dark_concrete")
	gate()
	pool_box(0, -10, 6, 6, [2])
	# ---- walls
	wall("F", 0, -14, -8, "K4 K2")
	wall("L", 0, -8, -14, "C4 C4 C4 C4 C4 C2")
	wall("R", 0, -8, -8, "D4 G4 D4 G4")
	wall("F", 0, -8, 8, "G4 D4 D4 G4")
	wall("L", 0, -4, 8, "D4 G4 G4")
	wall("F", 0, 8, -4, "K2 K4")
	wall("R", 0, -4, 14, "C4 C4 C4 C4 C2")
	wall("B", 0, -14, 14, "C4 G4 C4 G4 C4 G4 C4")
	wall("F", 0, -14, 0, "P4 P2")
	wall("F", 0, -14, 8, "P4 O2")
	wall("F", 0, 8, 8, "O2 P4")
	# ---- the roof: deep eaves over the garden side, timber underneath, a thin line of light along the edge
	for r in [[-14.4, -9.6, -6.2, 14.4], [-6.2, 6.2, 6.2, 14.4], [6.2, -5.6, 14.4, 14.4]]:
		kit.box("wood_ceiling", Vector3(r[0], 3.34, r[1]), Vector3(r[2], 3.4, r[3]), false)
		kit.box("dark_concrete", Vector3(r[0], 3.4, r[1]), Vector3(r[2], 3.95, r[3]))
	for l in [[Vector3(-6.24, 3.3, -9.6), Vector3(-6.18, 3.36, 6.2)], [Vector3(-6.2, 3.3, 6.16), Vector3(6.2, 3.36, 6.22)],
			[Vector3(6.18, 3.3, -5.6), Vector3(6.24, 3.36, 6.2)], [Vector3(-14.4, 3.3, -9.62), Vector3(-6.2, 3.36, -9.56)],
			[Vector3(6.2, 3.3, -5.62), Vector3(14.4, 3.36, -5.56)]]:
		kit.box("led_warm", l[0], l[1], false)
	for c in [[-6.6, -9.2], [6.6, -5.2]]:
		kit.put("column", Vector3(c[0], 0, c[1]))
	kit.put("chimney", Vector3(11.0, 3.7, 9.0))
	# ---- bedrooms
	for z in [-2.0, 6.0]:
		_in("bed_king", Vector3(-12.3, 0, z - 2.4), -90)
		_in("bookshelf", Vector3(-10.4, 0, z + 1.55))
		_in("planter_palm", Vector3(-13.2, 0, z + 1.0))
		_in("pendant_light", Vector3(-13.3, 1.95, z - 0.7))
	# ---- kitchen, dining and living across the back
	_in("kitchen_island", Vector3(-10.8, 0, 11.2), 90)
	for z in [10.2, 11.2, 12.2]:
		_in("bar_stool", Vector3(-11.55, 0, z), -90)
		_in("pendant_light", Vector3(-10.8, 1.95, z))
	_dining(Vector3(-5.0, 0, 11.4), true)
	for x in [-6.0, -5.0, -4.0]:
		_in("pendant_light", Vector3(x, 1.95, 11.4))
	_in("sofa_l", Vector3(2.4, 0, 12.4))
	_in("coffee_table_marble", Vector3(3.0, 0, 10.9))
	_in("ottoman", Vector3(1.4, 0, 10.4))
	for x in [5.4, 7.0]:
		_in("bookshelf", Vector3(x, 0, 13.55))
	palms(0, [[-1.2, 13.2], [7.2, 9.0], [-7.4, 13.2]], 1.1)
	# ---- the lounge
	_in("aquarium_wall_4m", Vector3(13.45, 0, 2.0), 90)
	_in("sofa_l", Vector3(10.4, 0, 1.6), -90)
	_in("coffee_table_marble", Vector3(11.9, 0, 2.2), 90)
	_in("kitchen_island", Vector3(11.0, 0, 6.6))
	for x in [10.0, 11.0, 12.0]:
		_in("bar_stool", Vector3(x, 0, 5.85), 180)
	_in("bookshelf", Vector3(11.0, 0, -3.55), 180)
	_dining(Vector3(11.4, 0, 11.4), true)
	palms(0, [[13.2, -3.0], [13.2, 13.2]], 1.1)
	# ---- the garden: stones round the tree, a path of slabs, seats by the water
	for k in 14:
		var a := TAU * k / 14.0
		kit.put("boulder", Vector3(-4.0 + cos(a) * 1.75, -0.12, -1.2 + sin(a) * 1.75), rad_to_deg(a) * 3.0, Vector3.ONE * (0.32 + 0.1 * (k % 3)), false, false)
	kit.box("soil", Vector3(-5.2, -0.05, -2.4), Vector3(-2.8, 0.03, 0.0), false)
	for z in [-7.4, -6.0, -4.6]:
		kit.box("floor_tile", Vector3(-2.6, -0.05, z), Vector3(-1.4, 0.01, z + 1.0), false)
	for z in [2.0, 3.4]:
		kit.box("floor_tile", Vector3(-4.8, -0.05, z), Vector3(-3.4, 0.01, z + 1.0), false)
	for p in [[-6.4, -4.4], [-1.6, 1.6], [-6.4, 2.4], [-1.6, -7.6], [-5.0, -7.4]]:
		kit.put("bollard_light", Vector3(p[0], -0.03, p[1]))
	for x in [1.2, 3.4]:
		kit.put("sun_lounger", Vector3(x, 0, -11.6), 180)
	kit.put("umbrella", Vector3(2.3, 0, -11.9))
	palms(0, [[-7.3, -8.6], [-7.3, 7.2], [7.3, 7.2], [7.3, -5.0], [6.9, -11.6], [-1.0, -11.8]], 1.35)
	for g in [[-12.0, -12.0, 1.3], [-10.4, -12.8, 0.8], [-13.2, -10.6, 0.7]]:
		kit.put("boulder", Vector3(g[0], -0.06, g[1]), g[0] * 50.0, Vector3.ONE * g[2])
	cars = [["SportsCar2", Color("a8231c"), Vector3(12.4, 0, -7.6), 0.0]]
	entry = [Vector3(8, 1, -2), Vector3(6.9, 0.05, -2)]
	tour = [["up the drive", [Vector3(11.5, 0, -13), Vector3(9.5, 0, -10.5), Vector3(7.6, 0, -9)]],
		["into the lounge", [Vector3(7.0, 0, -2.0), Vector3(8.9, 0, -2.0)]],
		["past the bar to the back rooms", [Vector3(8.8, 0, -0.9), Vector3(8.75, 0, 6.8), Vector3(9.0, 0, 9.4)]],
		["across the kitchen side", [Vector3(5.0, 0, 9.2), Vector3(-9.0, 0, 9.2)]],
		["into the bedroom", [Vector3(-9.0, 0, 6.6)]],
		["out to the garden", [Vector3(-9.0, 0, 2.0), Vector3(-6.4, 0, 2.0)]]]


func finish() -> void:
	# the old tree
	var root: Node = (load("res://world/trees_v1.glb") as PackedScene).instantiate()
	var src := root.find_child("CommonTree_3", true, false) as MeshInstance3D
	if src:
		var t := MeshInstance3D.new()
		t.name = "OldTree"
		t.mesh = src.mesh
		for s in src.mesh.get_surface_count():
			t.set_surface_override_material(s, src.get_active_material(s))
		var bb := src.mesh.get_aabb()
		t.scale = Vector3(1.55, 1, 1.55) * (8.5 / bb.size.y)
		t.position = P(Vector3(-4.0, -bb.position.y * t.scale.y - 0.05, -1.2))
		add_child(t)
	root.free()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.4
	cy.height = 4.0
	cs.shape = cy
	cs.position.y = 2.0
	body.add_child(cs)
	body.position = P(Vector3(-4.0, 0, -1.2))
	add_child(body)
	var tank: Node3D = preload("res://scripts/world/fishtank.gd").new()
	tank.position = P(Vector3(13.45, 0, 2.0))
	tank.rotation.y = deg_to_rad(-90 if mirror else 90)
	add_child(tank)
	lamp(Vector3(-4.0, 0.6, -2.8), 8.0, 2.4)                          # up into the tree
	for p in [[-11.0, -4.0], [-11.0, 4.0], [-9.0, 11.0], [-2.0, 11.0], [5.0, 11.0], [11.0, 2.0], [11.0, 10.5]]:
		lamp(Vector3(p[0], 2.7, p[1]), 7.5, 1.2)
