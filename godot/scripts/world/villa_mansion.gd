extends "res://scripts/world/villa_base.gd"
## MANSION 01 (2026-12-22, No. 3, Villa Chisomo), from Josaphat's night picture: white, three levels of light.
##   * a double-height lounge behind glass, with a floating stair, ring chandelier and an aquarium wall you see from the road
##   * a wing with the dining room, the main bedroom and a balcony over the pool; a garage for two with a bedroom on top
##   * a second stair to a roof terrace over the whole house; a pool that spills over the front, and a hot tub beside it


func design() -> void:
	name = "Mansion"
	ground([["floor_tile", -12, -6, 8, 12], ["floor_tile", 8, 0, 14, 12], ["floor_tile", 2, -12, 8, -6], ["floor_tile", -14, -12, -10, -6],
		["dark_concrete", 8, -15, 15, 0], ["floor_tile", 3, -15, 8, -12], ["low", -14, -15, 3, -12], ["hole", -10, -12, 2, -6]])
	garden_wall([[3.0, 8.0]])
	gate()
	kit.put("gate_driveway_4m", Vector3(3.9, 0, -14.6))
	pool_box(-10, -12, 2, -6, [-4], true)
	kit.put("spa_2m", Vector3(3.4, 0, -9.0), 0, Vector3(1.3, 1, 1.3))
	low_garden(-14, 3)
	for x in range(-14, -10, 2):
		kit.put("railing_glass_2m", Vector3(x, 0, -11.95))
	# ---- ground floor: wing, lounge, garage
	wall("F", 0, -12, 0, "G4 D4 G2 S2 G2 D4 G2 A6")
	wall("L", 0, 0, -12, "P4 G4 P4")
	wall("B", 0, -12, 12, "P4 G4 P4 G4 G4 P4 P2")
	wall("R", 0, 0, 14, "P4 P4 P4")
	wall("L", 0, 0, 8, "P4 P4 O2 P2")
	wall("B", 0, 8, 8, "P4 P2")
	kit.box("black_metal", Vector3(0, 3.38, 0), Vector3(8, 3.62, 0.14))
	kit.box("white_plaster", Vector3(8, 3.4, 0), Vector3(8.2, 3.6, 8))
	kit.box("white_plaster", Vector3(-0.2, 3.4, 0), Vector3(0, 3.6, 8))
	kit.put("aquarium_wall_4m", Vector3(-0.35, 0, 6.0), -90)
	kit.box("wood_ceiling", Vector3(-0.75, 3.0, 4.0), Vector3(0.05, 3.4, 8.0), false)
	kit.box("wood_ceiling", Vector3(-0.75, 0, 3.75), Vector3(0.05, 3.4, 4.0))
	# ---- first floor, with the lounge open up to the roof
	slab(F, -12, -2, 0, 0)
	slab(F, 8, -2, 14, 0)
	slab(F, -12, 0, 14, 12, [Rect2(0, 0, 8, 8)])
	eaves(F, -12, -2, 0, 12, "FL")
	eaves(F, 8, -2, 14, 12, "FR")
	wall("F", F, -12, 0, "W2 G4 D4 W2 G2 G4 G2 D4 W2")
	wall("L", F, 0, -12, "P4 G4 P4")
	wall("B", F, -12, 12, "P4 P4 P4 G4 G4 P4 P2")
	wall("R", F, 0, 14, "P4 G4 P4")
	wall("R", F, 0, 0, "W4 W4")
	wall("L", F, 0, 8, "W4 P4 O2 P2")
	wall("B", F, -12, 8, "P4 P4 O2 P2")
	rails("F", F, -12, -1.95, 12)
	rails("L", F, -2, -11.95, 2)
	rails("R", F, -2, -0.05, 2)
	rails("F", F, 8, -1.95, 6)
	rails("L", F, -2, 8.05, 2)
	rails("R", F, -2, 13.95, 2)
	rails("F", F, 0, 8.05, 6)
	kit.put("stair_floating", Vector3(7.75, 0, 2), -90)
	kit.put("stair_floating", Vector3(-4, F, 11.75), 180)
	# ---- the roof terrace
	var y := 2 * F
	slab(y, -12, -2, 14, 12, [Rect2(-10, 10, 6, 2)])
	eaves(y, -12, -2, 14, 12)
	rails("F", y, -12, -1.9, 26)
	rails("B", y, -12, 11.9, 26)
	rails("L", y, -2, -11.9, 14)
	rails("R", y, -2, 13.9, 14)
	rails("F", y, -10, 9.9, 6)
	rails("R", y, 10, -3.95, 2)
	for p in [Vector3(8.0, y, 3.0), Vector3(4.0, y, 3.0)]:
		kit.put("pergola_4x4m", p)
	_dining(Vector3(8.0, y, 3.0), false)
	kit.put("sofa_l", Vector3(3.8, y, 4.0))
	kit.put("coffee_table_marble", Vector3(4.4, y, 2.4))
	kit.put("sofa_l", Vector3(-6.0, y, 5.0))
	kit.put("coffee_table_marble", Vector3(-5.4, y, 3.4))
	for x in [-9.4, -7.4]:
		kit.put("sun_lounger", Vector3(x, y, 0.2), 180)
	kit.put("umbrella", Vector3(-8.4, y, 0.6))
	palms(y, [[-11.2, -1.2], [-3.0, -1.2], [1.0, -1.2], [6.0, -1.2], [13.1, -1.2], [13.1, 5.0], [13.1, 11.2], [0.0, 11.2], [6.0, 11.2], [-11.2, 6.0]])
	# the dark stone fin that ties the front together
	kit.box("stone_wall", Vector3(-1.9, 0, -0.55), Vector3(-0.1, y + 1.5, 0.35))
	kit.box("dark_concrete", Vector3(-2.0, y + 1.5, -0.65), Vector3(0.0, y + 1.62, 0.45), false)
	# ---- inside: the lounge
	_in("sofa_l", Vector3(3.2, 0, 5.4))
	_in("coffee_table_marble", Vector3(3.8, 0, 3.8))
	_in("ottoman", Vector3(2.2, 0, 2.6))
	_in("ottoman", Vector3(3.4, 0, 2.4))
	_in("chandelier_rings", Vector3(3.6, 5.0, 4.0), 0, Vector3(1.3, 1, 1.3))
	_in("kitchen_island", Vector3(3.4, 0, 10.0))
	for x in [2.4, 3.4, 4.4]:
		_in("bar_stool", Vector3(x, 0, 9.25), 180)
		_in("pendant_light", Vector3(x, 2.0, 10.0))
	palms(0, [[0.8, 0.8], [7.2, 11.2], [0.7, 11.2]], 1.1)
	# wing: dining at the front, library behind
	_dining(Vector3(-6.0, 0, 3.4), true)
	for x in [-7.0, -6.0, -5.0]:
		_in("pendant_light", Vector3(x, 2.0, 3.4))
	for x in [-10.4, -8.8]:
		_in("bookshelf", Vector3(x, 0, 11.55))
	_in("sofa_l", Vector3(-9.6, 0, 7.0), 90)
	_in("coffee_table_marble", Vector3(-8.0, 0, 7.4), 90)
	palms(0, [[-11.2, 0.9], [-2.0, 11.2]], 1.1)
	# upstairs
	_in("bed_king", Vector3(-7.0, F, 6.6))
	_in("bookshelf", Vector3(-10.6, F, 7.55))
	_in("ottoman", Vector3(-7.0, F, 4.7), 0, Vector3(1.8, 1, 0.8))
	_in("planter_palm", Vector3(-1.0, F, 1.0))
	_in("bed_king", Vector3(12.4, F, 4.0), 90)
	_in("bookshelf", Vector3(11.4, F, 11.55))
	_in("planter_palm", Vector3(9.0, F, 1.0))
	_in("bookshelf", Vector3(1.6, F, 11.55))
	_in("bookshelf", Vector3(3.2, F, 11.55))
	_in("sofa_l", Vector3(3.6, F, 10.0), 180, Vector3(0.8, 1, 0.6))
	# outside
	for x in [-13.0, -11.2]:
		kit.put("sun_lounger", Vector3(x, 0, -8.6), 180)
	kit.put("umbrella", Vector3(-12.1, 0, -8.2))
	palms(0, [[-9.0, -0.9], [2.6, -5.2], [7.3, -0.9], [7.3, -11.2], [-13.4, -5.2]], 1.35)
	for p in [[-13.4, 2.0], [-13.4, 8.0], [-6.0, 13.6], [4.0, 13.6], [7.4, -5.5]]:
		kit.put("bollard_light", Vector3(p[0], -0.03, p[1]))
	cars = [["SportsCar", Color("15161a"), Vector3(9.65, 0, 4.0), 0.0], ["SUV", Color("e8e8e4"), Vector3(12.35, 0, 4.0), 0.0]]
	tour = [["up the drive", [Vector3(11.5, 0, -13), Vector3(9.4, 0, -3.5)]],
		["through the sliding door into the lounge", [Vector3(4.0, 0, -3), Vector3(4.6, 0, 1.0)]],
		["to the stairs", [Vector3(6.9, 0, 1.1)]],
		["up to the gallery", [Vector3(6.9, F, 9.0)]],
		["into the bedroom over the garage", [Vector3(7.4, F, 9.0), Vector3(9.6, F, 9.0), Vector3(9.4, F, 2.0)]],
		["back along the gallery to the wing", [Vector3(9.6, F, 9.0), Vector3(7.0, F, 9.0), Vector3(6.4, F, 8.8), Vector3(-1.0, F, 8.8), Vector3(-2.6, F, 10.9)]],
		["up to the roof terrace", [Vector3(-10.8, 2 * F, 10.9)]],
		["across the roof", [Vector3(-10.9, 2 * F, 8.6), Vector3(0.0, 2 * F, 7.4)]]]


func finish() -> void:
	var tank: Node3D = preload("res://scripts/world/fishtank.gd").new()
	tank.position = P(Vector3(-0.35, 0, 6.0))
	tank.rotation.y = deg_to_rad(90 if mirror else -90)
	add_child(tank)
	lamp(Vector3(3.6, 4.8, 4.0), 12.0, 2.0)
	lamp(Vector3(3.4, 2.6, 9.8), 7.0, 1.2)
	lamp(Vector3(-6.0, 2.6, 4.0), 9.0, 1.4)
	lamp(Vector3(11.0, 2.8, 3.5), 8.0, 1.3)
	lamp(Vector3(-6.0, F + 2.7, 3.5), 9.0, 1.2)
	lamp(Vector3(11.0, F + 2.7, 3.5), 8.0, 1.1)
	lamp(Vector3(3.6, F + 2.7, 10.0), 7.0, 0.9)
	lamp(Vector3(6.0, 2 * F + 2.4, 3.0), 9.0, 1.2)
	fire(Vector3(-5.4, 2 * F + 0.42, 3.4))
