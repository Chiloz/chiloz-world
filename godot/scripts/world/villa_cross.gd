extends "res://scripts/world/villa_base.gd"
## THE BRIDGE HOUSE (2026-12-22, No. 6, Villa Bwino): an own design in the same family. A long low house of dark concrete,
## and across it a white box that flies 12 m out over the terrace and stands with two stone feet in the pool. Under it, in
## the shade: a sunken fire with seats. On top of the low house: two terraces with the view.


func design() -> void:
	name = "Bridge"
	ground([["floor_tile", -12, -12, 8, 12], ["dark_concrete", 8, -15, 15, 8], ["hole", -10, -12, 4, -4], ["low", -14, -15, 6, -12],
		["hole", -6, -3, -2, 1]])
	garden_wall([[6.0, 8.0]], "dark_concrete")
	gate()
	pool_box(-10, -12, 4, -4, [0], true)
	low_garden(-14, 6)
	for x in range(-14, -10, 2):
		kit.put("railing_glass_2m", Vector3(x, 0, -11.95))
	kit.put("railing_glass_2m", Vector3(4, 0, -11.95))
	kit.put("firepit_sunken_4x4m", Vector3(-4, 0, -1))
	# ---- the low house
	wall("F", 0, -12, 4, "K4 G4 D4 G4 S4")
	wall("B", 0, -12, 12, "C4 G4 C4 G4 C4")
	wall("L", 0, 4, -12, "C4 G4")
	wall("R", 0, 4, 8, "S4 C4")
	slab(F, -12, 4, 8, 12, [Rect2(0, 10, 6, 2)])
	slab(F, -8, -8, 0, 4)
	eaves(F, -12, 4, -8, 12, "FBL")
	eaves(F, 0, 4, 8, 12, "FBR")
	kit.put("stair_floating", Vector3(6, 0, 11.75), 180)
	# ---- the white box across it
	for x in [-7.4, -0.6]:
		kit.box("stone_wall", Vector3(x - 0.45, -1.75, -7.6), Vector3(x + 0.45, 3.4, -6.2))
	kit.box("wood_ceiling", Vector3(-8, 3.32, -8), Vector3(0, 3.4, 3.9), false)
	for x in [-7.6, -0.46]:
		kit.box("led_warm", Vector3(x, 3.28, -7.9), Vector3(x + 0.06, 3.33, 3.8), false)
	wall("F", F, -8, -8, "G2 G4 G2")
	wall("L", F, -8, -8, "W4 G4 P4 D4 P4")
	wall("R", F, -8, 0, "W4 G4 P4 D4 P2 O2")
	wall("B", F, -8, 12, "P4 P4")
	slab(2 * F, -8, -8, 0, 12)
	eaves(2 * F, -8, -8, 0, 12, "BLR")
	# a deep white frame round the big window
	for q in [[Vector3(-8.5, F - 0.35, -9.4), Vector3(0.5, F, -8)], [Vector3(-8.5, 2 * F - 0.2, -9.4), Vector3(0.5, 2 * F + 0.2, -8)],
			[Vector3(-8.5, F, -9.4), Vector3(-8.0, 2 * F - 0.2, -8)], [Vector3(0.0, F, -9.4), Vector3(0.5, 2 * F - 0.2, -8)]]:
		kit.box("white_plaster", q[0], q[1])
	kit.box("led_warm", Vector3(-7.9, 2 * F - 0.24, -9.3), Vector3(-0.1, 2 * F - 0.2, -9.24), false)
	# ---- the two terraces on the low roof
	rails("F", F, 0, 4.05, 8)
	rails("R", F, 4, 7.95, 8)
	rails("B", F, 6, 11.95, 2)
	rails("B", F, 0, 11.95, 6)
	rails("F", F, 2, 9.95, 4)
	rails("R", F, 10, 6.05, 2)
	rails("F", F, -12, 4.05, 4)
	rails("L", F, 4, -11.95, 8)
	rails("B", F, -12, 11.95, 4)
	kit.put("pergola_4x4m", Vector3(5.0, F, 7.0))
	_dining(Vector3(5.0, F, 7.0), false)
	for z in [6.0, 8.0]:
		kit.put("sun_lounger", Vector3(-10.2, F, z), 90)
	palms(F, [[7.2, 4.9], [1.0, 4.9], [7.2, 11.2], [-11.2, 4.9], [-11.2, 11.2]])
	# ---- inside the low house
	_in("sofa_l", Vector3(-5.6, 0, 9.0))
	_in("coffee_table_marble", Vector3(-5.0, 0, 7.4))
	_in("ottoman", Vector3(-6.4, 0, 6.4))
	_in("chandelier_rings", Vector3(-5.2, 2.5, 7.6), 0, Vector3(1, 0.45, 1))
	_dining(Vector3(-10.0, 0, 8.0), true, 90)
	_in("bookshelf", Vector3(-3.0, 0, 11.55))
	_in("bookshelf", Vector3(-1.4, 0, 11.55))
	_in("kitchen_island", Vector3(3.6, 0, 7.4))
	for x in [2.6, 3.6, 4.6]:
		_in("bar_stool", Vector3(x, 0, 6.65), 180)
		_in("pendant_light", Vector3(x, 2.0, 7.4))
	palms(0, [[-11.2, 4.9], [7.2, 4.9], [-11.2, 11.2]], 1.1)
	# ---- inside the box: the bedroom looks straight out over Kopala
	wall("B", F, -8, 0, "P4 O2 P2")
	_in("bed_king", Vector3(-6.1, F, -1.45))
	_in("sofa_l", Vector3(-4.4, F, -5.8), 180, Vector3(0.9, 1, 0.8))
	_in("planter_palm", Vector3(-0.9, F, -7.2))
	_in("planter_palm", Vector3(-7.2, F, -7.2))
	_in("sofa_l", Vector3(-5.4, F, 10.6))
	_in("coffee_table_marble", Vector3(-4.8, F, 9.0))
	_in("bookshelf", Vector3(-6.9, F, 0.45), 180)
	_in("ottoman", Vector3(-6.4, F, 2.6))
	# ---- outside
	for x in [-13.2, -11.4]:
		kit.put("sun_lounger", Vector3(x, 0, -9.0), 180)
	kit.put("umbrella", Vector3(-12.3, 0, -8.6))
	palms(0, [[-8.6, 3.0], [0.8, 3.0], [7.2, -3.4], [7.2, -11.0], [-13.6, -5.0]], 1.35)
	kit.put("pergola_4x4m", Vector3(11.5, 0, 3.5), 0, Vector3(1.4, 1, 1.4))
	for p in [[-13.4, 2.0], [-13.4, 8.0], [-6.0, 13.6], [4.0, 13.6], [5.4, -5.0]]:
		kit.put("bollard_light", Vector3(p[0], -0.03, p[1]))
	cars = [["SportsCar", Color("1f4f9a"), Vector3(11.5, 0, 3.5), 0.0]]
	tour = [["up the drive", [Vector3(11.5, 0, -13), Vector3(9.4, 0, -3), Vector3(6.0, 0, -1.5)]],
		["under the box and through the sliding door", [Vector3(0.6, 0, 1.6), Vector3(-1.6, 0, 2.0), Vector3(-2.0, 0, 5.4)]],
		["to the stairs", [Vector3(-0.8, 0, 6.0), Vector3(-0.6, 0, 9.2), Vector3(6.9, 0, 9.4), Vector3(6.9, 0, 10.9)]],
		["up the stairs into the white box", [Vector3(-1.2, F, 10.9)]],
		["out onto the roof terrace", [Vector3(-1.4, F, 6.0), Vector3(2.0, F, 6.0)]],
		["and into the bedroom", [Vector3(-1.4, F, 6.0), Vector3(-3.0, F, 1.4), Vector3(-3.0, F, -2.6)]]]


func finish() -> void:
	lamp(Vector3(-5.2, 2.7, 7.6), 9.0, 1.5)
	lamp(Vector3(3.6, 2.6, 7.4), 8.0, 1.3)
	lamp(Vector3(-10.0, 2.6, 8.0), 7.0, 1.0)
	lamp(Vector3(-4.0, F + 2.7, -4.0), 9.0, 1.4)
	lamp(Vector3(-4.0, F + 2.7, 6.0), 9.0, 1.2)
	lamp(Vector3(5.0, F + 2.4, 7.0), 7.0, 1.0)
	lamp(Vector3(-4.0, 1.6, -1.0), 8.0, 1.6, Color(1.0, 0.6, 0.28))
	fire(Vector3(-4.0, -0.15, -1.0), Vector2(0.3, 0.3), 1.5)
