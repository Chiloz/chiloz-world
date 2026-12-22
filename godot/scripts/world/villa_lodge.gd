extends "res://scripts/world/villa_base.gd"
## THE LODGE (2026-12-22), from Josaphat's pictures of the stone and timber houses with one big sloping roof. Two versions:
##   * the sundeck lodge (No. 1, Villa Mwaiseni): white and stone, a long pool and the sunken fire seats beside it
##   * grand = true (No. 5, Villa Zikomo): the other way round, dark concrete, two chimneys, a pool that spills over the front
## One hall under the roof (glass from the floor to the ridge), a gallery behind it, a bedroom with a balcony over the
## garden, and a lower roof the other way over the outdoor table and the car.

var grand := false


func design() -> void:
	name = "LodgeGrand" if grand else "Lodge"
	var W := "K" if grand else "W"                                # the timber-clad walls
	var M := "C" if grand else "P"
	# ---- plot
	var pit := Vector2(-11, -12) if grand else Vector2(3, -12)
	var px := -4 if grand else -9
	var tile := "dark_concrete" if grand else "floor_tile"
	var areas := [["floor_tile", -12, -13, 8, 0], ["floor_tile", -12, 0, 8, 12], ["dark_concrete", 8, -15, 15, 12],
		["hole", pit.x, pit.y, pit.x + 4, pit.y + 4], ["hole", px, -12, px + 10, -6]]
	if grand:
		areas.insert(3, ["low", -4, -15, 6, -12])
	ground(areas)
	garden_wall([[-14.7, -4.0], [6.0, 8.0]] if grand else [[-14.7, 8.0]], "dark_concrete" if grand else "white_plaster")
	gate()
	pool_box(px, -12, px + 10, -6, [px + 4], grand)
	kit.put("firepit_sunken_4x4m", Vector3(pit.x + 2, 0, pit.y + 2))        # its pivot is the middle
	if grand:
		low_garden(-4, 6)
	# ---- ground floor
	wall("F", 0, -8, 0, "G4 G2 D4 G2")
	wall("L", 0, 0, -8, "S4 S4 G4")
	wall("B", 0, -8, 12, "S4 %s4 G4" % M)
	wall("R", 0, 0, 4, "%s4 %s4 D4" % [M, M])
	kit.box("black_metal", Vector3(-4, 3.38, 0.0), Vector3(4, 3.62, 0.14))
	kit.box("white_plaster" if not grand else "dark_concrete", Vector3(3.8, 3.4, 0), Vector3(4, 3.6, 8))
	# ---- first floor
	slab(F, -12, 0, 4, 12, [Rect2(-4, 0, 8, 8)])
	eaves(F, -12, 0, -4, 12, "FBL")
	wall("F", F, -8, 0, "%s2 G2 G2 G4 G2" % W)
	wall("L", F, 0, -8, "%s4 D4 %s4" % [W, W])
	wall("B", F, -8, 12, "%s4 %s4 %s4" % [M, M, M])
	wall("R", F, 0, 4, "%s4 %s4 %s4" % [M, W, M])
	wall("R", F, 0, -4, "%s4 %s4" % [W, W])
	wall("B", F, -8, 8, "%s2 O2" % M)
	rails("L", F, 0, -11.95, 12)
	rails("F", F, -12, 0.02, 4)
	rails("B", F, -12, 11.98, 4)
	rails("F", F, -4, 8.05, 6)
	kit.put("stair_floating", Vector3(3.75, 0, 2), -90)
	for z in [0.25, 6.0, 11.75]:
		kit.put("column", Vector3(-11.75, 0, z), 0, Vector3(1.3, 1, 1.3))
		kit.put("column", Vector3(11.75, 0, z), 0, Vector3(1, 0.86, 1))
	# ---- the big roof, 15 degrees, and the low one the other way
	slope(Vector2(-12, 2 * F - 0.2 - RISE), 1, 5, -2, 14)
	gable(-8, 2 * F - 0.2, 0.0, 3)
	gable(-8, 2 * F - 0.2, 11.8, 3)
	for z in [0, 4, 8]:
		kit.put("glass_panel_4m", Vector3(4, 2 * F - 0.2, z), -90, Vector3(1, RISE * 3 / 3.4, 1), false, false)
	slope(Vector2(12, 2.9), -1, 2, 0, 12)
	# stone: the pillar at the front and the chimneys
	kit.box("stone_wall", Vector3(-4.6, 0, -0.5), Vector3(-3.4, 7.95, 0.3))
	kit.put("chimney", Vector3(-5.6, 7.1, 6.0), 0, Vector3(1.25, 1.0, 1.25))
	if grand:
		kit.put("chimney", Vector3(1.4, 8.8, 9.0), 0, Vector3(1.2, 1.05, 1.2))
	kit.box("stone_wall", Vector3(-7.8, 0, 4.6), Vector3(-7.1, 3.4, 7.4))
	kit.box("dark_concrete", Vector3(-7.1, 0, 5.2), Vector3(-6.75, 0.35, 6.8))
	# ---- inside: the hall
	_in("sofa_l", Vector3(-1.0, 0, 5.2))
	_in("coffee_table_marble", Vector3(-0.5, 0, 3.6))
	_in("ottoman", Vector3(-1.3, 0, 2.1))
	_in("ottoman", Vector3(-5.4, 0, 6.0))
	kit.put("chandelier_rings", Vector3(-0.6, 5.0, 3.8), 0, Vector3.ONE, true)
	kit.box("black_metal", Vector3(-0.62, 6.9, 3.78), Vector3(-0.58, 9.0, 3.82), false)
	_in("kitchen_island", Vector3(-0.6, 0, 10.0))
	for x in [-1.6, -0.6, 0.4]:
		_in("bar_stool", Vector3(x, 0, 9.25), 180)
		_in("pendant_light", Vector3(x, 2.0, 10.0))
	_dining(Vector3(-6.0, 0, 10.0), true, 90)
	palms(0, [[-7.3, 0.8], [-4.4, 11.3], [3.3, 0.8]], 1.1)
	_in("bookshelf", Vector3(-6.2, 0, 2.6), 180)
	# gallery and bedroom
	_in("bookshelf", Vector3(-2.6, F, 11.55))
	_in("bookshelf", Vector3(-0.9, F, 11.55))
	_in("coffee_table_marble", Vector3(-1.4, F, 9.6))
	_in("bed_king", Vector3(-5.35, F, 3.0), 90)
	_in("planter_palm", Vector3(-7.3, F, 0.8))
	_in("ottoman", Vector3(-6.6, F, 10.6))
	for z in [2.2, 4.2]:
		kit.put("sun_lounger", Vector3(-10.4, F, z), 90)
	palms(F, [[-11.2, 0.8], [-11.2, 11.2], [-8.7, 9.6]])
	# outside
	_dining(Vector3(6.0, 0, 6.0), false, 90)
	kit.put("pendant_light", Vector3(6.0, 2.4, 6.0))
	palms(0, [[7.4, 0.8], [5.0, 11.2], [-9.0, -0.8], [4.9, -0.8]], 1.3)
	var lx := 7.2 if grand else -11.3
	if grand:
		kit.put("umbrella", Vector3(-9.0, 0, -4.4))
		for x in [-10.0, -8.0]:
			kit.put("sun_lounger", Vector3(x, 0, -4.4), 180)
	else:
		for z in [-10.6, -8.4]:
			kit.put("sun_lounger", Vector3(-10.6, 0, z), 90)
		kit.put("umbrella", Vector3(-11.6, 0, -9.5))
	for p in [[lx, -5.0], [-13.4, 2.0], [-13.4, 8.0], [2.6 if not grand else -4.8, -13.6]]:
		kit.put("bollard_light", Vector3(p[0], -0.03, p[1]))
	for g in [[-13.6, -13.8, 1.0], [-12.9, -14.2, 0.7], [-13.5, 12.8, 1.2], [-8.0, 13.5, 0.9]]:
		kit.put("boulder", Vector3(g[0], -0.06, g[1]), g[0] * 50.0, Vector3.ONE * g[2])
	cars = [["SUV", Color("15161a") if grand else Color("5b4a35"), Vector3(10.0, 0, 5.0), 0.0]]
	tour = [["up the drive", [Vector3(11.5, 0, -13), Vector3(9.4, 0, -4)]],
		["through the sliding door into the hall", [Vector3(0, 0, -3), Vector3(0, 0, 0.9)]],
		["to the stairs", [Vector3(1.4, 0, 1.0), Vector3(2.9, 0, 1.1)]],
		["up the stairs to the gallery", [Vector3(2.9, F, 9.0)]],
		["along the gallery into the bedroom", [Vector3(-4.8, F, 8.9), Vector3(-5.0, F, 6.4)]],
		["out onto the balcony", [Vector3(-7.0, F, 6.0), Vector3(-9.6, F, 6.0)]]]


func finish() -> void:
	lamp(Vector3(-0.6, 4.6, 3.8), 11.0, 1.8)
	lamp(Vector3(-0.6, 2.6, 9.6), 7.0, 1.2)
	lamp(Vector3(-6.0, 2.6, 5.0), 8.0, 1.2)
	lamp(Vector3(-6.0, F + 2.6, 4.0), 7.0, 1.0)
	lamp(Vector3(-0.6, F + 2.6, 10.0), 7.0, 0.9)
	lamp(Vector3(7.0, 2.7, 6.0), 8.0, 1.2)
	var pit := Vector2(-9, -10) if grand else Vector2(5, -10)
	lamp(Vector3(pit.x, 0.6, pit.y), 6.0, 1.6, Color(1.0, 0.55, 0.22))
	fire(Vector3(pit.x, -0.15, pit.y), Vector2(0.3, 0.3), 1.5)
	fire(Vector3(-6.9, 0.4, 6.0), Vector2(0.08, 0.5))
