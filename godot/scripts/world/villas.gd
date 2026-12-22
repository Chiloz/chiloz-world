extends Node3D
## N8 KOPALA HEIGHTS (2026-12-20, Josaphat: "we need more real expensive villas and houses").
##
## 2026-12-22 moved next to Josaphat's own Villa: a curving drive climbs two round hills (master plan, data/plan.json) and SIX
## modern villas stand along it, neighbours close together, each on its own walled plot facing the drive:
##   * two storeys: a white rendered ground floor with a full glass front, a dark timber-clad upper floor that
##     cantilevers over the terrace, flat roofs with parapets, a roof terrace rail
##   * a real swimming pool (swimmable, lit blue at night) on a stone deck with loungers
##   * a garage with a car in front, a low garden wall with a gate gap, garden lights, a house-number sign
##   * the front door works: E = Go inside (scripts/world/homes.gd, a big luxury room: king bed, long sofa,
##     big bookcase, dining table, plants, glass wall)
## Every villa is different (seeded): render colour, cladding, glass tint, pool side, car, name. A FOR SALE board
## shows a price in kwacha (buying comes with the economy update).
## The whole district is built once at start (it is small) and its lights only glow at night.

const NAMES := ["Villa Mwaiseni", "Villa Kalulu", "Villa Chisomo", "Villa Tiyende", "Villa Zikomo", "Villa Bwino"]
const PRICES := [250000, 320000, 280000, 410000, 360000, 295000]
const RENDER := [Color("f4f1ea"), Color("ece6da"), Color("e8ecef"), Color("f2ebe2"), Color("efefe9"), Color("e6e0d6")]
const CLAD := [Color("5a3d28"), Color("3b3f45"), Color("6e4a2f"), Color("2f2a26"), Color("7b5a3c"), Color("44403a")]
const CARS := ["SportsCar", "SUV", "SportsCar2", "NormalCar2", "SUV", "SportsCar"]

var main: Node
var center := Vector2(150, 385)
const Plan := preload("res://scripts/world/worldplan.gd")
var villas: Array = []           # {name, at: Vector3, yaw, door, step, pool}
var _night_mats: Array = []
var _glass: StandardMaterial3D
var white: Node3D                # the first villa built from the villa kit (scripts/world/villa_white.gd, 2026-12-22)
const WHITE := 3                 # its plot: No. 4, Villa Tiyende


func setup(m: Node) -> void:
	main = m
	name = "KopalaHeights"
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.55, 0.7, 0.78, 0.45)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.metallic = 0.6
	_glass.roughness = 0.05
	var lots: Array = Plan.data().lots                          # master plan: along the drive, on the hills
	center = Vector2.ZERO
	for i in mini(6, lots.size()):
		var l: Dictionary = lots[i]
		var p := Vector2(float(l.x), float(l.z))
		center += p / minf(6.0, lots.size())
		var face := Vector2(sin(float(l.yaw)), cos(float(l.yaw)))   # the front looks at the drive
		if i == WHITE:
			_kit_villa(i, Vector3(p.x, float(l.y), p.y), face)
		else:
			_villa(i, Vector3(p.x, float(l.y), p.y), face)
	if main.spots is Dictionary:
		var P: Array = Plan.data().roads.heights.pts
		var a := Vector2(float(P[14][0]), float(P[14][1]))
		var b := Vector2(float(P[20][0]), float(P[20][1]))
		main.spots["heights"] = {"x": a.x, "y": float(Plan.data().roads.heights.h[14]) + 0.1, "z": a.y, "yaw": atan2(-(b - a).x, -(b - a).y)}


func _ground(p: Vector2) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 150, p.y), Vector3(p.x, -40, p.y), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return float(h.position.y) if not h.is_empty() else 0.0


## A drive from the plot's edge down to the road, whatever the hill does: it measures the ground where it lands.
func _drive(v: Node3D, m: Material, top: Vector3, dir: float) -> void:
	var from := v.to_global(top)
	var to := v.to_global(top + Vector3(0, 0, dir * 7.6))
	to.y = maxf(_ground(Vector2(to.x, to.z)), from.y - 4.0)
	var d := from.distance_to(to) + 0.3
	var r := _box(v, m, Vector3.ZERO, Vector3(5.0, 0.4, d))
	r.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), (from + to) * 0.5)
	r.global_position -= r.global_basis.y * 0.19


func _mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, m: Material, at: Vector3, size: Vector3, solid := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		b.add_child(cs)
		mi.add_child(b)
	return mi


func _villa(i: int, at: Vector3, face: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + i
	var v := Node3D.new()
	v.name = NAMES[i].replace(" ", "_")
	add_child(v)
	v.global_position = at + Vector3(0, 0.0, 0)
	v.rotation.y = atan2(face.x, face.y)                      # local +Z = front (towards the road)
	var render := _mat(RENDER[i], 0.9)
	var clad := _mat(CLAD[i], 0.7)
	var dark := _mat(Color("1d1f22"), 0.5)
	var stone := _mat(Color("cfc6b6"), 0.95)
	var wood := _mat(Color("8a6240"), 0.7)
	var metal := _mat(Color("2a2d31"), 0.35, 0.7)
	var lawn := _mat(Color("5a8a40"), 1.0)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.9, 0.7)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.82, 0.55)
	_night_mats.append(lamp)
	var pool_light := StandardMaterial3D.new()
	pool_light.albedo_color = Color(0.4, 0.8, 1.0)
	pool_light.emission_enabled = true
	pool_light.emission = Color(0.3, 0.75, 1.0)
	_night_mats.append(pool_light)
	var mirror := rng.randf() < 0.5
	var sx := -1.0 if mirror else 1.0
	# the plot is a raised terrace (B m up, stone retaining walls), so the pool can be a real 1.6 m deep pool
	var B := 1.8
	var px := sx * 6.5
	var pz := 7.0
	var pw := 9.0
	var pd := 4.2
	var x0 := px - pw / 2
	var x1 := px + pw / 2
	var z0 := pz - pd / 2
	var z1 := pz + pd / 2
	for r in [[-15.0, 15.0, -15.0, z0], [-15.0, 15.0, z1, 15.0], [-15.0, x0, z0, z1], [x1, 15.0, z0, z1]]:
		var cx: float = (r[0] + r[1]) * 0.5
		var cz: float = (r[2] + r[3]) * 0.5
		_box(v, stone, Vector3(cx, B * 0.5 - 0.3, cz), Vector3(r[1] - r[0], B + 0.6, r[3] - r[2]))
		_box(v, lawn, Vector3(cx, B + 0.02, cz), Vector3(r[1] - r[0], 0.06, r[3] - r[2]), false)
	_drive(v, stone, Vector3(0, B, 15.0), 1.0)                  # the drive up from the road
	var b := Node3D.new()
	b.position.y = B
	v.add_child(b)
	# garden walls on the terrace (front has a gate gap) + the drive
	for side in [-1.0, 1.0]:
		_box(b, stone, Vector3(side * 15.0, 0.6, 0), Vector3(0.35, 1.2, 30))
	_box(b, stone, Vector3(0, 0.6, -15.0), Vector3(30, 1.2, 0.35))
	_box(b, stone, Vector3(-10.0, 0.6, 15.0), Vector3(10, 1.2, 0.35))
	_box(b, stone, Vector3(10.0, 0.6, 15.0), Vector3(10, 1.2, 0.35))
	_box(b, stone, Vector3(0, 0.08, 10.0), Vector3(5, 0.16, 10), false)
	# ground floor: back + sides solid, the front all glass with a door gap in the middle
	var gw := 15.0
	var gd := 10.0
	var gh := 3.4
	var gz := -4.0                                            # house centre (back of the plot)
	_box(b, stone, Vector3(0, 0.15, gz), Vector3(gw + 0.6, 0.3, gd + 0.6))             # plinth
	_box(b, render, Vector3(0, 0.3 + gh / 2, gz - gd / 2), Vector3(gw, gh, 0.3))
	_box(b, render, Vector3(-gw / 2, 0.3 + gh / 2, gz), Vector3(0.3, gh, gd))
	_box(b, render, Vector3(gw / 2, 0.3 + gh / 2, gz), Vector3(0.3, gh, gd))
	_box(b, _glass, Vector3(-gw / 4 - 0.4, 0.3 + gh / 2, gz + gd / 2), Vector3(gw / 2 - 0.8, gh, 0.08))
	_box(b, _glass, Vector3(gw / 4 + 0.4, 0.3 + gh / 2, gz + gd / 2), Vector3(gw / 2 - 0.8, gh, 0.08))
	_box(b, dark, Vector3(0, 0.3 + 1.2, gz + gd / 2 + 0.02), Vector3(1.5, 2.4, 0.12))     # the front door (closed)
	_box(b, render, Vector3(0, 0.3 + gh - 0.5, gz + gd / 2), Vector3(1.6, 1.0, 0.3))
	for k in 5:                                              # glass mullions
		_box(b, metal, Vector3(-gw / 2 + 1.2 + k * (gw - 2.4) / 4.0, 0.3 + gh / 2, gz + gd / 2 + 0.05), Vector3(0.08, gh, 0.1), false)
	var warm := _box(b, lamp, Vector3(0, 0.3 + gh - 0.15, gz), Vector3(gw - 1.0, 0.08, gd - 1.0), false)   # the lit ceiling inside
	warm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(b, render, Vector3(0, 0.3 + gh + 0.15, gz), Vector3(gw + 0.4, 0.3, gd + 0.4))          # first floor slab
	# upper floor: timber clad, cantilevered forward over the terrace, a ribbon window
	var uw := 12.0
	var ud := 9.0
	var uh := 3.1
	var uy := 0.3 + gh + 0.3
	var ux := sx * 1.8
	var uz := gz + 1.6
	_box(b, clad, Vector3(ux, uy + uh / 2, uz - ud / 2), Vector3(uw, uh, 0.3))
	_box(b, clad, Vector3(ux - uw / 2, uy + uh / 2, uz), Vector3(0.3, uh, ud))
	_box(b, clad, Vector3(ux + uw / 2, uy + uh / 2, uz), Vector3(0.3, uh, ud))
	_box(b, clad, Vector3(ux, uy + 0.5, uz + ud / 2), Vector3(uw, 1.0, 0.3))
	_box(b, _glass, Vector3(ux, uy + 1.0 + (uh - 1.4) / 2, uz + ud / 2), Vector3(uw - 0.4, uh - 1.4, 0.08), false)
	_box(b, clad, Vector3(ux, uy + uh - 0.2, uz + ud / 2), Vector3(uw, 0.4, 0.3))
	_box(b, render, Vector3(ux, uy + uh + 0.15, uz), Vector3(uw + 0.6, 0.3, ud + 0.6))           # roof
	for side in [-1.0, 1.0]:                                  # parapet
		_box(b, render, Vector3(ux + side * (uw / 2 + 0.15), uy + uh + 0.55, uz), Vector3(0.15, 0.5, ud + 0.6), false)
	# roof terrace on the ground floor roof (the part not covered by the upper floor): glass rail
	_box(b, _glass, Vector3(-sx * (gw / 2 - 0.1), uy + 0.55, gz), Vector3(0.06, 1.0, gd), true)
	# garage + car on the other side
	var gx := -sx * (gw / 2 + 3.2)
	_box(b, clad, Vector3(gx, 1.5, gz - 1.0), Vector3(5.6, 3.0, 7.0))
	_box(b, metal, Vector3(gx, 1.2, gz + 2.52), Vector3(4.4, 2.4, 0.06), false)
	if main.traffic and main.traffic.get("_models") and main.traffic._models.has(CARS[i]):
		var car: Node3D = main.traffic._make_car(CARS[i], [Color("a8231c"), Color("15161a"), Color("e8e8e4"), Color("1f4f9a")][i % 4])
		b.add_child(car)
		car.position = Vector3(gx, 0.16, gz + 6.5)
		car.rotation.y = PI * 0.04 * (1 if mirror else -1)
	# the pool on a stone deck, in front of the glass, on the side away from the garage
	var deck := 1.4
	_box(b, stone, Vector3(px, 0.15, pz - pd / 2 - deck / 2), Vector3(pw + deck * 2, 0.3, deck))
	_box(b, stone, Vector3(px, 0.15, pz + pd / 2 + deck / 2), Vector3(pw + deck * 2, 0.3, deck))
	_box(b, stone, Vector3(px - pw / 2 - deck / 2, 0.15, pz), Vector3(deck, 0.3, pd))
	_box(b, stone, Vector3(px + pw / 2 + deck / 2, 0.15, pz), Vector3(deck, 0.3, pd))
	var tile := _mat(Color("6fc3dd"), 0.3)
	_box(b, tile, Vector3(px, -1.55, pz), Vector3(pw, 0.2, pd))                          # floor 1.6 m down
	for side in [-1.0, 1.0]:
		_box(b, tile, Vector3(px, -0.7, pz + side * pd / 2), Vector3(pw, 1.7, 0.1))
		_box(b, tile, Vector3(px + side * pw / 2, -0.7, pz), Vector3(0.1, 1.7, pd))
	_box(b, pool_light, Vector3(px, -1.4, pz - pd / 2 + 0.08), Vector3(0.6, 0.2, 0.05), false)
	_box(b, pool_light, Vector3(px, -1.4, pz + pd / 2 - 0.08), Vector3(0.6, 0.2, 0.05), false)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(pw, pd)
	plane.subdivide_width = 8
	plane.subdivide_depth = 4
	water.mesh = plane
	water.name = "WATER_pool_heights_%d" % i
	water.position = Vector3(px, -0.1, pz)
	water.material_override = _pool_material()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(water)
	water.add_to_group("water_body", true)
	if main.water and main.water.has_method("add_body"):
		main.water.add_body(water, false)
	# two loungers
	for k in 2:
		var lz := pz + pd / 2 + deck / 2
		var l := _box(b, wood, Vector3(px - 2.0 + k * 2.2, 0.45, lz), Vector3(0.7, 0.12, 1.2), false)
		l.rotation.x = -0.15
	# garden lights along the drive + the house sign + FOR SALE board
	for k in 4:
		var lx := 5.6 * (1 if k % 2 == 0 else -1)
		var post := _box(b, metal, Vector3(lx, 0.45, 13.0 - int(k / 2) * 6.0), Vector3(0.12, 0.9, 0.12), false)
		_box(post, lamp, Vector3(0, 0.5, 0), Vector3(0.22, 0.16, 0.22), false)
	var sign := Label3D.new()
	sign.text = NAMES[i] + "\nKOPALA HEIGHTS · No. %d" % (i + 1)
	sign.font_size = 44
	sign.pixel_size = 0.008
	sign.outline_size = 8
	sign.modulate = Color(0.95, 0.85, 0.6)
	sign.position = Vector3(-6.0, 1.6, 15.25)
	sign.visibility_range_end = 40.0
	b.add_child(sign)
	var sale := Label3D.new()
	sale.text = "FOR SALE\nK %s" % _money(PRICES[i])
	sale.font_size = 52
	sale.pixel_size = 0.008
	sale.outline_size = 10
	sale.modulate = Color(1.0, 0.45, 0.35)
	sale.position = Vector3(6.0, 1.7, 15.3)
	sale.visibility_range_end = 40.0
	b.add_child(sale)
	_box(b, wood, Vector3(6.0, 0.8, 15.45), Vector3(0.1, 1.6, 0.1), false)
	# the front door works (homes.gd pocket room, the luxury kind)
	var door: Vector3 = b.to_global(Vector3(0, 0.3, gz + gd / 2 + 0.3))
	var step: Vector3 = b.to_global(Vector3(0, 0.3, gz + gd / 2 + 3.0))
	var fwd := door - step
	var rec := {"name": NAMES[i], "at": v.global_position, "door": door, "step": step, "pool": b.to_global(Vector3(px, -0.1, pz))}
	villas.append(rec)
	if main.homes:
		main.homes.add_home({"id": "heights-%d" % i, "n": i + 1, "label": NAMES[i], "door": Vector3(door.x, door.y - 0.3, door.z),
			"step": step, "yaw": atan2(-fwd.x, -fwd.z), "lux": true,
			"box": {"x": door.x, "z": door.z, "hw": 6.5, "hd": 4.6, "fy": door.y, "doorX": 0.0, "seed": 500 + i}})


## A villa from the kit: no pocket room, you walk in through the sliding doors.
func _kit_villa(i: int, at: Vector3, face: Vector2) -> void:
	white = preload("res://scripts/world/villa_white.gd").new()
	add_child(white)
	white.global_position = at + Vector3(0, white.B, 0)
	white.rotation.y = atan2(face.x, face.y) + PI              # the kit's front is -Z
	white.setup(main, _pool_material())
	# the drive up from the road, on the right of the pool
	_drive(white, _mat(Color("6d6a67"), 0.95), Vector3(11.5, 0.0, -15.0), -1.0)
	if main.traffic and main.traffic.get("_models") and main.traffic._models.has(CARS[i]):
		var car: Node3D = main.traffic._make_car(CARS[i], Color("15161a"))
		white.add_child(car)
		car.position = Vector3(11.5, 0.0, 3.5)
	for t in [["%s\nKOPALA HEIGHTS · No. %d" % [NAMES[i], i + 1], 44, Color(0.95, 0.85, 0.6), Vector3(8.6, 2.85, -14.75)],
			["FOR SALE\nK %s" % _money(PRICES[i]), 40, Color(1.0, 0.45, 0.35), Vector3(14.3, 2.85, -14.75)]]:
		var l := Label3D.new()
		l.text = t[0]
		l.font_size = t[1]
		l.pixel_size = 0.006
		l.outline_size = 8
		l.modulate = t[2]
		l.position = t[3]
		l.rotation.y = PI
		l.visibility_range_end = 40.0
		white.add_child(l)
	villas.append({"name": NAMES[i], "at": at, "door": white.to_global(Vector3(0, 0, -2)), "step": white.to_global(Vector3(0, 0.05, -4.8)),
		"pool": white.pool.global_position, "kit": true})


func _pool_material() -> Material:
	for w in get_tree().get_nodes_in_group("water_body"):
		var mi := w as MeshInstance3D
		if mi and String(mi.name).contains("pool") and mi.material_override:
			return mi.material_override.duplicate()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.65, 0.85, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _money(n: int) -> String:
	var s := str(n)
	var out := ""
	for k in s.length():
		if k > 0 and (s.length() - k) % 3 == 0:
			out += ","
		out += s[k]
	return out


func _process(dt: float) -> void:
	var night: float = float(main.get("night")) if main.get("night") != null else 0.0
	for m in _night_mats:
		(m as StandardMaterial3D).emission_energy_multiplier = 0.15 + night * 2.6
	if white and main.player:
		white.update(dt, night, main.player.global_position)
