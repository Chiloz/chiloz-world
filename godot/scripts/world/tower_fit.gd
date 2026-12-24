extends Node3D
## What fills JOKACHI TOWER (2026-12-22, Josaphat: "fill it up"). The tower package only has bare round floors; this gives
## every one of them a job (FLOORS) and furnishes it from the villa kit plus a few simple shapes. Only the floor you stand
## on is furnished (tower.gd frees it when you leave), so it costs nothing outside.
##
## A floor is a disc of radius R round C with the lift core in the middle (x -4..4, z -8..-1; you step out at z 0.4 looking
## at +Z). at(a, r): a = degrees, 0 = straight ahead from the lift, 90 = +X. Everything goes through fits(), which keeps the
## lift, the stairs, the columns and the other furniture free, so the same rooms work on wide and on narrow floors.

const VillaKit := preload("res://scripts/world/villakit.gd")
const FishKit := preload("res://scripts/world/fishkit.gd")
const Plan := preload("res://scripts/world/worldplan.gd")
const Staff := preload("res://scripts/staff/tower_staff.gd")
const FLOORS := [
	["lobby", "Ground lobby"], ["studio", "JOKACHI Web Studio"], ["cafe", "The Canteen"], ["gallery", "Kopala Gallery"],
	["board", "Boardroom"], ["studio", "Chiloz World Studio"], ["games", "Games room"], ["library", "Library"],
	["suites", "Meeting suites"], ["studio", "Brand & Design"], ["gym", "Gym"], ["academy", "JOKACHI Academy"],
	["suites", "Client suites"], ["studio", "App Lab"], ["cinema", "Cinema"], ["garden", "Winter garden"],
	["restaurant", "Nshima House"], ["hall", "Auditorium"], ["models", "Kopala in miniature"], ["aquarium", "Aquarium hall"],
	["board", "Executive office"], ["servers", "AI Lab"], ["spa", "Spa"], ["bar", "Sky bar"], ["home", "Owners' floor"], ["roof", "Rooftop"]]
const RUGS := [Color("2d4a63"), Color("7a3b2e"), Color("3f5a45"), Color("6b5a86"), Color("8a6a35")]
const LINES := {
	"lobby": ["Welcome to JOKACHI TOWER!", "The lift is right behind the wall. 25 floors!", "Try the Sky bar on 23."],
	"studio": ["It works on my machine.", "Who pushed to main on a Friday?", "One more bug, then lunch.", "Ship it!"],
	"cafe": ["The coffee here is dangerous.", "Is there any chikanda left?"], "gallery": ["I like this one.", "They really built all of that?"],
	"board": ["Let's take that offline.", "Kwacha is up today."], "games": ["Best of five!", "You're next."],
	"library": ["Shh...", "Third shelf on the left."], "suites": ["The client loves it.", "Can we move the logo a bit?"],
	"gym": ["Two more! Come on!", "Leg day again..."], "academy": ["Today: how to build your first app.", "Any questions?"],
	"cinema": ["Shh, it's starting.", "Who took the popcorn?"], "garden": ["So quiet up here.", "The palms like the light."],
	"restaurant": ["Nshima and ifisashi, coming up!", "A table for two?"], "hall": ["Mic check, one two.", "Doors open at six."],
	"models": ["Look, that's my house!", "Every road is on it."], "aquarium": ["The yellow one is called Banana."],
	"servers": ["Please don't touch the red cable.", "The model is still training."], "spa": ["Relax. You earned it."],
	"bar": ["The sunset from here!", "One more song!"], "home": [], "roof": ["You can see the whole of Kopala.", "Hold on to your hat."]}

var kit: VillaKit
var main: Node
var n := 0
var R := 20.0
var C := Vector2.ZERO
var H := 4.1
var kind := ""
var dim := 1.0                     # how much of the ceiling light this room wants (the cinema is dark)
var crew: Array = []
var staff: Node3D = null
var _used: Array = []              # [Vector2, radius]
var _live: Array = []              # nodes that turn: [node, speed]
var _mats := {}
var _t := 0.0


static func title(level: int) -> String:
	return FLOORS[level][1]


func setup(m: Node, level: int, info: Dictionary) -> void:
	main = m
	n = level
	kind = FLOORS[n][0]
	name = "Fit_" + kind
	R = float(info.r)
	C = Vector2(float(info.c[0]), float(info.c[1]))
	H = float(info.h)
	kit = VillaKit.new()
	_materials()
	if String(info.style) in ["colonnade", "sky_lounge", "reception"]:
		var cr: float = 21.0 if n == 0 else R - 2.5
		for k in 12:
			_used.append([C + _dir(15 + 30 * k) * cr, 0.6])
	call("_" + kind)
	if not kind in ["lobby", "home", "roof", "garden", "spa"]:
		_fill()
	kit.build(self, _mats, 200.0)
	if n > 0:
		sign_(title(n).to_upper(), Vector3(0, 3.42, -0.93), 40)
	if Staff.works_on(n):                                            # 2026-12-24: the tower's own people, a species per floor
		_crew(3 if R > 15.0 else 2)                              # and a few residents as visitors
		staff = Staff.new()
		add_child(staff)
		staff.setup(self, m, n)


# ------------------------------------------------------------------ placing
func _dir(a: float) -> Vector2:
	return Vector2(sin(deg_to_rad(a)), cos(deg_to_rad(a)))


## degrees round the disc, metres from its middle
func at(a: float, r: float) -> Vector2:
	return C + _dir(a) * r


## the kit yaw that makes a thing's FRONT (-Z) look along d
static func face(d: Vector2) -> float:
	return rad_to_deg(atan2(-d.x, -d.y))


func fits(p: Vector2, r: float) -> bool:
	if (p - C).length() + r > R - 0.7:
		return false
	for q in [Rect2(-4.7, -8.7, 9.4, 7.8), Rect2(-4.4, -1.0, 8.8, 4.4)]:       # the core; the space in front of the lift
		if (q as Rect2).grow(r).has_point(p):
			return false
	for u in _used:
		if p.distance_to(u[0]) < r + float(u[1]):
			return false
	return true


## Four aisles from the core to the glass stay open in the busy rooms, so you can always walk everywhere.
const AISLES := ["studio", "cafe", "games", "academy", "cinema", "garden", "restaurant", "hall", "servers", "spa"]
func claim(p: Vector2, r: float) -> bool:
	if not fits(p, r):
		return false
	if kind in AISLES:
		for a in [60.0, 120.0, 240.0, 300.0]:
			var d := _dir(a)
			var q := p - C
			if q.dot(d) > 0.0 and absf(q.cross(d)) < r + 0.42:
				return false
	_used.append([p, r])
	return true


## Calls make(p, angle) all round the disc wherever there is room for something of this radius.
func ring(r: float, size: float, make: Callable, from := 0.0, to := 360.0, gap := 0.0, most := 99) -> int:
	if r < 1.0:
		return 0
	var step := rad_to_deg((size * 2.0 + gap) / r)
	var k := 0
	var a := from
	while a < to - 0.01 and k < most:
		if claim(at(a, r), size):
			make.call(at(a, r), a)
			k += 1
			a += step
		else:
			a += 4.0
	return k


## a small frame of its own: local point -> the floor, front = -Z
class Spot:
	var kit
	var o: Vector3
	var yaw: float
	var b: Basis
	func _init(k, p: Vector2, y: float, h := 0.0) -> void:
		kit = k
		o = Vector3(p.x, h, p.y)
		yaw = y
		b = Basis(Vector3.UP, deg_to_rad(y))
	func put(part: String, x: float, y: float, z: float, turn := 0.0, scale := Vector3.ONE) -> void:
		kit.put(part, o + b * Vector3(x, y, z), yaw + turn, scale)
	func block(mat: String, x: float, y: float, z: float, size: Vector3, solid := true, turn := 0.0) -> void:
		kit.block(mat, o + b * Vector3(x, y, z), size, yaw + turn, false, solid)
	func tube(mat: String, x: float, y: float, z: float, r: float, h: float, solid := false, top := -1.0) -> void:
		var c := CylinderMesh.new()
		c.bottom_radius = r
		c.top_radius = r if top < 0.0 else top
		c.height = h
		c.radial_segments = 20
		c.rings = 1
		kit.shape(mat, c, Transform3D(b, o + b * Vector3(x, y + h * 0.5, z)), false, solid)


func spot(p: Vector2, d: Vector2) -> Spot:
	return Spot.new(kit, p, face(d))


func _mat(c: Color, rough := 0.8, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _materials() -> void:
	for i in RUGS.size():
		_mats["rug%d" % i] = _mat(RUGS[i], 1.0)
	_mats["gold"] = _mat(Color("c9a35a"), 0.3, 0.8)
	_mats["screen"] = _mat(Color(0.2, 0.55, 0.95), 0.3, 0.0, 0.9)
	_mats["code"] = _mat(Color(0.12, 0.75, 0.5), 0.3, 0.0, 0.6)
	_mats["pink"] = _mat(Color(1.0, 0.3, 0.55), 0.4, 0.0, 1.0)
	_mats["felt"] = _mat(Color("1f7a4a"), 1.0)
	_mats["grass"] = _mat(Color("4f7d38"), 1.0)
	_mats["water"] = _mat(Color(0.15, 0.6, 0.75), 0.05, 0.2, 0.25)
	_mats["steel"] = _mat(Color("aeb4ba"), 0.25, 0.9)
	_mats["rubber"] = _mat(Color("22262b"), 0.95)
	_mats["cloth"] = _mat(Color("8e2f3a"), 1.0)


func picture(file: String) -> String:
	var key := "pic_" + file.get_file().get_basename()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(file)
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.35
		m.roughness = 0.6
		_mats[key] = m
	return key


## a framed picture on the front (-Z) side, w metres wide (16:9), its middle at height y
func frame(s: Spot, key: String, x: float, y: float, z: float, w: float) -> void:
	var h := w * 9.0 / 16.0
	s.block("black_metal", x, y - h * 0.5 - 0.05, z - 0.03, Vector3(w + 0.1, h + 0.1, 0.05), false)
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	kit.shape(key, q, Transform3D(s.b * Basis(Vector3.UP, PI), s.o + s.b * Vector3(x, y, z - 0.065)))


func sign_(text: String, pos: Vector3, size := 48, yaw := 0.0, col := Color("e8c67a")) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size * 2
	l.pixel_size = 0.0025
	l.outline_size = 6
	l.modulate = col
	l.position = pos
	l.rotation.y = deg_to_rad(yaw)
	add_child(l)


func glow(p: Vector2, y: float, col: Color, energy := 1.0, reach := 8.0) -> void:
	var o := OmniLight3D.new()
	o.position = Vector3(p.x, y, p.y)
	o.light_color = col
	o.light_energy = energy
	o.omni_range = reach
	add_child(o)


# ------------------------------------------------------------------ furniture groups (local front = -Z)
func plant(p: Vector2, size := 1.4) -> void:
	kit.put("planter_palm", Vector3(p.x, 0, p.y), p.x * 41.0 + p.y * 17.0, Vector3.ONE * size)


func plants(r: float, gap := 5.0, size := 1.4) -> void:
	ring(r, 0.6, func(p, _a): plant(p, size), 7.5, 367.5, gap)


## sofa, table, footstool on a rug; you sit looking along d. Needs 2.6 m.
func sit(p: Vector2, d: Vector2, rug := 0) -> void:
	var s := spot(p, d)
	s.tube("rug%d" % (rug % RUGS.size()), 0, 0.005, 0, 2.3, 0.02)
	s.put("sofa_l", 0, 0, 0.9)
	s.put("coffee_table_marble", 0.4, 0, -0.6)
	s.put("ottoman", 1.2, 0, -1.6)


## two armchair-size stools at a small round table. 1.1 m
func pair(p: Vector2, d: Vector2) -> void:
	var s := spot(p, d)
	s.tube("marble", 0, 0.7, 0, 0.42, 0.04)
	s.tube("black_metal", 0, 0, 0, 0.05, 0.7, true)
	s.put("dining_chair", 0, 0, 0.72)
	s.put("dining_chair", 0, 0, -0.72, 180)


## table with six chairs and a lamp over it. 1.9 m
func table(p: Vector2, d: Vector2, lamp := true) -> void:
	var s := spot(p, d)
	s.put("dining_table", 0, 0, 0)
	for x in [-0.85, 0.0, 0.85]:
		s.put("dining_chair", x, 0, 0.72)
		s.put("dining_chair", x, 0, -0.72, 180)
	if lamp and H < 5.0:
		s.put("pendant_light", 0, H - 1.42, 0)


## four work places back to back with screens. 2.1 m
func pod(p: Vector2, d: Vector2) -> void:
	var s := spot(p, d)
	s.block("wood_ceiling", 0, 0.72, 0, Vector3(3.2, 0.05, 1.7))
	for x in [-1.5, 1.5]:
		s.block("black_metal", x, 0, 0, Vector3(0.06, 0.72, 1.5))
	s.block("dark_concrete", 0, 0.77, 0, Vector3(3.2, 0.35, 0.04), false)
	for x in [-0.8, 0.8]:
		for z in [-1.0, 1.0]:
			s.block("black_metal", x, 0.85, z * 0.2, Vector3(0.72, 0.42, 0.04), false)
			s.block("code" if x * z > 0 else "screen", x, 0.88, z * 0.223, Vector3(0.66, 0.36, 0.01), false)
			s.block("black_metal", x, 0.77, z * 0.2, Vector3(0.06, 0.1, 0.06), false)
			s.block("steel", x, 0.775, z * 0.5, Vector3(0.44, 0.02, 0.16), false)
			s.put("dining_chair", x, 0, z * 1.05, 0.0 if z > 0 else 180.0)


## a counter `len` metres long with stools in front, shelves behind. Stools on -Z.
func counter(p: Vector2, d: Vector2, length := 6.0, shelves := true) -> void:
	var s := spot(p, d)
	s.block("wood_slat", 0, 0, 0, Vector3(length, 1.0, 0.7))
	s.block("marble", 0, 1.0, 0, Vector3(length + 0.2, 0.07, 0.95))
	s.block("led_warm", 0, 0.92, -0.37, Vector3(length, 0.04, 0.03), false)
	var k := int(length / 1.1)
	for i in k:
		var x := (i - (k - 1) * 0.5) * 1.1
		s.put("bar_stool", x, 0, -0.85, 180)
		if i % 2 == 0 and H < 5.0:
			s.put("pendant_light", x, H - 1.42, -0.1)
	if shelves:
		for i in int(length / 1.7):
			s.put("bookshelf", (i - (int(length / 1.7) - 1) * 0.5) * 1.65, 0, 1.9)


## a big wall screen on feet, looking to -Z
func bigscreen(p: Vector2, d: Vector2, w := 4.0, key := "screen") -> void:
	var s := spot(p, d)
	for q in [-0.36, 0.0, 0.36]:                                  # nothing grows through the screen, or stands right in front of it
		_used.append([p + Vector2(-d.y, d.x) * w * q, w * 0.2 + 0.55])
	s.block("black_metal", 0, 0, 0.12, Vector3(w * 0.6, 0.12, 0.5))
	s.block("black_metal", 0, 0.1, 0.1, Vector3(0.3, 1.0, 0.1), false)
	if key == "screen":
		s.block("black_metal", 0, 0.8, 0.03, Vector3(w + 0.1, w * 0.5625 + 0.1, 0.06))
		s.block("screen", 0, 0.85, -0.01, Vector3(w, w * 0.5625, 0.02), false)
	else:
		frame(s, key, 0, 0.85 + w * 0.28125, 0.1, w)


## No big empty stretches: what is still free gets corners to sit in, small tables, benches.
func _fill() -> void:
	for r in [R - 4.4, R - 9.0, R - 13.0]:
		if r > 6.0 and not kind in ["cafe", "games"]:
			ring(r, 2.5, func(p, a): sit(p, -_dir(a) if r > R - 6.0 else _dir(a), int(a / 37)), 6, 366, 3.2)
	for r in [R - 2.6, R - 6.5, R - 10.5]:
		if r > 6.0 and not kind in ["cafe", "games"]:
			ring(r, 1.15, func(p, a): pair(p, _dir(a + 90)), 0, 360, 2.6)
	ring(R - 1.5, 0.6, func(p, _a): plant(p, 1.4), 0, 360, 4.0)


## the twelve bays between the columns of a colonnade floor
func bays(r: float, size: float, make: Callable, which: Array) -> void:
	for k in which:
		if claim(at(30.0 * k, r), size):
			make.call(at(30.0 * k, r), 30.0 * k)


# ------------------------------------------------------------------ the floors
func _lobby() -> void:
	_used.append([Vector2(0, 10), 6.6])                          # the desk and its screen are in the package
	for q in [[0, 14], [0, 17], [0, 20], [0, 23]]:
		_used.append([Vector2(q[0], q[1]), 2.6])                  # the way in from the doors
	# a red-gold carpet from the doors to the desk
	kit.block("rug1", Vector3(0, 0.0, 19.6), Vector3(4.0, 0.025, 13.0), 0, false, false)
	for x in [-2.05, 2.05]:
		kit.block("gold", Vector3(x, 0.0, 19.6), Vector3(0.08, 0.03, 13.0), 0, false, false)
		for z in [14.5, 17.5, 20.5, 23.5]:
			kit.put("bollard_light", Vector3(x * 1.25, 0, z))
	# waiting corners left and right, the coffee bar on one side, the shop window of the studio on the other
	for sx in [-1.0, 1.0]:
		for a in [28.0, 48.0]:
			if claim(at(a * sx, 18.5), 2.6):
				sit(at(a * sx, 18.5), -_dir(a * sx), 0 if sx > 0 else 4)
	if claim(Vector2(-15.0, -2.0), 3.8):
		counter(Vector2(-16.6, -2.0), Vector2(1, 0), 7.0)
		sign_("COFFEE", Vector3(-17.9, 3.4, -2.0), 80, 90)
	for z in [-7.0, 3.6]:
		if claim(Vector2(-12.0, z), 1.2):
			pair(Vector2(-12.0, z), Vector2(1, 0))
	for z in [-5.0, 0.0, 5.0]:
		if claim(Vector2(16.5, z), 1.9):
			bigscreen(Vector2(17.5, z), Vector2(-1, 0), 3.6, picture("res://tower/gallery/%s.jpg" % ["mansion", "bridge", "villa_white"][int((z + 5) / 5)]))
	sign_("BUILT BY JOKACHI", Vector3(17.4, 3.9, 0), 70, -90)
	# behind the core: the aquarium and a quiet garden
	for x in [-4.2, 0.0, 4.2]:
		if claim(Vector2(x, -13.0), 2.0):
			_tank(Vector2(x, -13.0), Vector2(0, -1))
	ring(19.5, 2.6, func(p, a): sit(p, -_dir(a), 2), 150, 211, 1.0)
	for a in [0.0, 90.0, 180.0, 270.0]:
		var q := at(a, 12.5 if a != 0.0 else 16.5)
		kit.put("chandelier_rings", Vector3(q.x, H - 2.0, q.y), 0, Vector3(2.0, 1.0, 2.0))
	plants(23.6, 4.0, 1.9)
	plants(9.6, 7.0, 1.4)
	# the directory next to the lift
	kit.block("black_metal", Vector3(-6.4, 0, 1.6), Vector3(1.9, 3.3, 0.12), 0)
	_used.append([Vector2(-6.4, 1.6), 1.2])
	var txt := ""
	for k in range(23, 0, -1):
		txt += "%d  %s\n" % [k, title(k)]
	var l := Label3D.new()
	l.text = "JOKACHI TOWER\n" + txt.strip_edges()
	l.font_size = 48
	l.pixel_size = 0.0021
	l.outline_size = 4
	l.modulate = Color("f0dca8")
	l.position = Vector3(-6.4, 1.66, 1.67)
	add_child(l)


func _studio() -> void:
	var v: int = [1, 5, 9, 13].find(n)
	if claim(at(0, R - 5.5), 2.6):
		sit(at(0, R - 5.5), -_dir(0), v)
	if claim(at(180, R - 3.2), 2.2):
		table(at(180, R - 3.2), _dir(90))
	for sx in [-1.0, 1.0]:                                      # the wall where the work hangs
		var p := Vector2(5.9 * sx, 1.0)
		if claim(p, 1.6):
			bigscreen(p, Vector2(0, 1).rotated(-0.35 * sx), 2.9, picture("res://tower/gallery/%s.jpg" % [["lounge", "roof"], ["courtyard", "firepit"], ["bridge", "villa_white"], ["lodge", "mansion"]][v][0 if sx < 0 else 1]))
	ring(R - 4.6, 2.1, func(p, a): pod(p, _dir(a + 90)), 24, 336, 1.1)
	if R > 19.0:
		ring(R - 10.0, 2.1, func(p, a): pod(p, _dir(a + 90)), 24, 336, 1.4)
	plants(R - 1.6, 4.5)
	plants(8.0, 5.0, 1.2)
	for a in range(0, 360, 30):
		var q := at(a, R - 4.6)
		kit.block("led_warm", Vector3(q.x, H - 0.06, q.y), Vector3(3.6, 0.04, 0.12), face(_dir(a)), false, false)


func _cafe() -> void:
	if claim(at(0, R - 4.4), 3.6):
		counter(at(0, R - 3.4), -_dir(0), 6.6)
	sign_("THE CANTEEN", Vector3(at(0, R - 1.6).x, 3.2, at(0, R - 1.6).y), 80, 180)
	ring(R - 4.0, 2.6, func(p, a): sit(p, -_dir(a), int(a / 60)), 45, 320, 4.4)
	ring(R - 3.6, 1.9, func(p, a): table(p, _dir(a + 90)), 24, 340, 0.8)
	ring(R - 9.6, 1.9, func(p, a): table(p, _dir(a)), 24, 340, 1.0)
	ring(R - 7.2, 1.15, func(p, a): pair(p, _dir(a + 90)), 24, 340, 1.8)
	plants(R - 1.5, 3.4)


func _gallery() -> void:
	var pics := ["mansion", "lodge", "bridge", "villa_white", "courtyard", "lounge", "firepit", "roof"]
	var k := [0]
	ring(R - 6.2, 2.0, func(p, a):
		var s := spot(p, _dir(a + 90))
		s.block("white_plaster", 0, 0, 0, Vector3(3.6, 2.9, 0.24))
		frame(s, picture("res://tower/gallery/%s.jpg" % pics[k[0] % 8]), 0, 1.65, -0.12, 3.0)
		var t := spot(p, _dir(a - 90))
		frame(t, picture("res://tower/gallery/%s.jpg" % pics[(k[0] + 3) % 8]), 0, 1.65, -0.12, 3.0)
		k[0] += 1, 10, 350, 2.6)
	# stones from the Kafue on lit plinths, and benches
	ring(10.6 if R > 17 else 9.4, 0.8, func(p, a):
		var s := spot(p, _dir(a))
		s.block("marble", 0, 0, 0, Vector3(0.8, 1.0, 0.8))
		s.block("led_warm", 0, 0.94, 0, Vector3(0.83, 0.03, 0.83), false)
		s.put("boulder", 0, 0.98, 0, a * 3.0, Vector3(0.5, 0.9 + 0.5 * fmod(a, 1.7), 0.5)), 20, 340, 3.4)
	ring(R - 2.0, 0.9, func(p, a): spot(p, _dir(a)).put("ottoman", 0, 0, 0, 0, Vector3(1.8, 1, 0.9)), 0, 360, 4.0)
	if claim(at(0, 8.0), 1.6):                                  # the piece in the middle: a gold J
		var s := spot(at(0, 8.0), -_dir(0))
		s.tube("marble", 0, 0, 0, 1.3, 0.35, true)
		s.block("gold", -0.35, 0.95, 0, Vector3(0.4, 1.9, 0.4))
		s.block("gold", 0.0, 0.55, 0, Vector3(1.1, 0.4, 0.4))
		s.block("gold", 0.4, 0.9, 0, Vector3(0.34, 0.45, 0.4))
		s.block("gold", -0.35, 2.75, 0, Vector3(1.0, 0.3, 0.4))


func _board() -> void:
	# the long table, straight ahead from the lift
	var top := R - 2.4
	var len := clampf(R - 8.6, 5.0, 10.0)
	var mid := at(0, top - 1.2 - len * 0.5)
	if claim(mid + Vector2(0, len * 0.25), len * 0.25 + 1.2):
		_used.append([mid - Vector2(0, len * 0.25), len * 0.25 + 1.0])
		var s := spot(mid, _dir(90))
		s.block("rug0" if n < 10 else "rug3", 0, 0.005, 0, Vector3(len + 1.6, 0.02, 4.4), false)
		s.block("marble", 0, 0.74, 0, Vector3(len, 0.08, 1.7))
		s.block("dark_concrete", 0, 0, 0, Vector3(len * 0.7, 0.74, 0.7))
		s.block("gold", 0, 0.7, 0, Vector3(len - 0.1, 0.04, 1.6), false)
		var k := int(len / 1.0)
		for i in k:
			var x := (i - (k - 1) * 0.5) * 1.0
			s.put("dining_chair", x, 0, 1.15)
			s.put("dining_chair", x, 0, -1.15, 180)
			if i % 2 == 0:
				s.put("pendant_light", x, H - 1.42, 0)
	bigscreen(at(0, R - 1.6), -_dir(0), 3.6, picture("res://tower/gallery/%s.jpg" % ("mansion" if n < 10 else "roof")))
	# corner offices: a real desk with a view
	for a in [62.0, 298.0, 118.0, 242.0]:
		var p := at(a, R - 4.0)
		if claim(p, 2.4):
			var s := spot(p, _dir(a))
			s.tube("rug%d" % (int(a) % 5), 0, 0.005, 0, 2.2, 0.02)
			s.block("wood_ceiling", 0, 0.7, 0, Vector3(2.6, 0.08, 1.1))
			s.block("wood_slat", 0, 0, -0.4, Vector3(2.4, 0.7, 0.08))
			for x in [-1.1, 1.1]:
				s.block("wood_slat", x, 0, 0, Vector3(0.3, 0.7, 0.9))
			s.block("black_metal", 0.4, 0.85, -0.2, Vector3(0.9, 0.5, 0.04), false)
			s.block("screen", 0.4, 0.88, -0.17, Vector3(0.84, 0.44, 0.02), false)
			s.block("black_metal", 0.4, 0.78, -0.2, Vector3(0.1, 0.1, 0.08), false)
			s.put("dining_chair", 0, 0, 0.95, 0, Vector3(1.25, 1.2, 1.25))
			for x in [-0.7, 0.7]:
				s.put("dining_chair", x, 0, -1.2, 180)
	ring(R - 4.2, 2.6, func(p, a): sit(p, -_dir(a), int(a)), 130, 300, 1.0)
	ring(R - 1.7, 0.95, func(p, a): spot(p, -_dir(a)).put("bookshelf", 0, 0, 0), 140, 221, 0.2)
	plants(R - 1.6, 4.0)


func _games() -> void:
	# pool tables
	ring(R - 5.6, 2.2, func(p, a):
		var s := spot(p, _dir(a))
		s.block("wood_ceiling", 0, 0.62, 0, Vector3(2.7, 0.24, 1.5))
		s.block("felt", 0, 0.85, 0, Vector3(2.4, 0.02, 1.2), false)
		for q in [[-1.1, -0.5], [1.1, -0.5], [-1.1, 0.5], [1.1, 0.5]]:
			s.block("black_metal", q[0], 0, q[1], Vector3(0.14, 0.62, 0.14))
		for i in 9:
			s.tube(["gold", "cloth", "screen", "marble"][i % 4], -0.7 + 0.13 * (i % 5) + 0.3 * int(i / 5), 0.87, -0.2 + 0.1 * (i % 4), 0.035, 0.07)
		s.put("pendant_light", -0.6, H - 1.42, 0)
		s.put("pendant_light", 0.6, H - 1.42, 0), 330, 400, 1.0)
	# arcade machines along the glass
	ring(R - 2.0, 0.62, func(p, a):
		var s := spot(p, -_dir(a))
		var c: String = ["rug0", "cloth", "rug3", "felt"][int(a / 7) % 4]
		s.block(c, 0, 0, 0.1, Vector3(0.85, 1.0, 0.8))
		s.block(c, 0, 1.0, 0.3, Vector3(0.85, 1.0, 0.4))
		s.block("screen" if int(a) % 2 else "pink", 0, 1.1, 0.08, Vector3(0.68, 0.55, 0.05), false)
		s.block("led_warm", 0, 1.8, 0.08, Vector3(0.8, 0.16, 0.06), false)
		s.tube("gold", -0.2, 1.0, -0.12, 0.02, 0.14)
		s.tube("pink", 0.15, 1.0, -0.12, 0.04, 0.03), 60, 150, 0.1)
	# the big sofa and the console
	for a in [215.0, 262.0]:
		if claim(at(a, R - 6.0), 2.6):
			sit(at(a, R - 6.0), _dir(a), 3)
			bigscreen(at(a, R - 2.1), -_dir(a), 3.2)
	# table tennis
	if claim(at(180, R - 3.4), 2.0):
		var t := spot(at(180, R - 3.4), _dir(0))
		t.block("rug0", 0, 0.72, 0, Vector3(2.74, 0.05, 1.5))
		t.block("marble", 0, 0.77, 0, Vector3(0.03, 0.16, 1.6), false)
		for x in [-1.0, 1.0]:
			t.block("black_metal", x, 0, 0, Vector3(0.1, 0.72, 1.1))
	ring(R - 4.0, 1.2, func(p, a): pair(p, _dir(a)), 60, 330, 1.2)
	plants(R - 1.6, 3.6)


func _library() -> void:
	ring(R - 5.4, 2.6, func(p, a):                              # rows of shelves pointing at the windows
		for side in [-1.0, 1.0]:
			var s := spot(p, _dir(a + 90 * side))
			for i in 3:
				s.put("bookshelf", (i - 1) * 1.62, 0, 0.22), 40, 330, -2.1)
	if claim(at(0, R - 4.6), 2.6):
		sit(at(0, R - 4.6), -_dir(0), 4)
	ring(R - 1.9, 0.9, func(p, a): spot(p, -_dir(a)).put("bookshelf", 0, 0, 0.3), 100, 260, 0.05)
	ring(8.6, 1.9, func(p, a): table(p, _dir(a)), 0, 360, 1.0)
	ring(R - 1.9, 1.1, func(p, a): pair(p, _dir(a + 90)), 0, 360, 2.4)
	plants(R - 1.5, 3.4, 1.2)


func _suites() -> void:
	# six glass rooms round the outside, open to the corridor
	var step := 60.0
	for k in 6:
		var a := 30.0 + k * step
		var r0 := maxf(R - 6.4, 9.8)
		if (at(a, r0) - Vector2(0, -4)).length() > 7.0:
			var w := R - 0.5 - r0
			var p := at(a, r0)
			kit.put("glass_panel_4m", Vector3(p.x, 0, p.y), a - 90.0, Vector3(w / 4.0, 4.05 / 3.4, 1))
			for i in 9:
				_used.append([at(a, r0 + w * i / 8.0), 0.25])
		var m := a + step * 0.5
		var q := at(m, R - 3.6)
		if claim(q, 1.9):
			if k % 3 == 2:
				table(q, _dir(m + 90))
				bigscreen(at(m, R - 1.3), -_dir(m), 2.4)
			elif k % 3 == 1:
				var s := spot(q, _dir(m))
				s.tube("rug%d" % k if k < 5 else "rug0", 0, 0.005, 0, 2.0, 0.02)
				s.tube("marble", 0, 0.7, 0, 1.0, 0.06, true)
				s.tube("black_metal", 0, 0, 0, 0.3, 0.7, true)
				for i in 6:
					var b := Basis(Vector3.UP, TAU * i / 6.0)
					s.put("dining_chair", (b * Vector3(0, 0, 1.35)).x, 0, (b * Vector3(0, 0, 1.35)).z, 60.0 * i)
				s.put("chandelier_rings", 0, H - 0.85, 0, 0, Vector3(0.7, 0.42, 0.7))
			else:
				var s := spot(q, _dir(m))
				s.put("sofa_l", 0, 0, 0.7, 0, Vector3(0.85, 1, 0.8))
				s.put("coffee_table_marble", 0.2, 0, -0.8)
	if claim(at(0, 6.6), 1.4) and R > 15.0:
		var s := spot(at(0, 6.6), -_dir(0))
		s.block("wood_slat", 0, 0, 0, Vector3(2.6, 1.05, 0.6))
		s.block("marble", 0, 1.05, 0, Vector3(2.8, 0.06, 0.8))
	ring(R - 7.4, 0.6, func(p, _a): plant(p, 1.3), 0, 360, 4.0)
	plants(R - 1.5, 4.0, 1.2)


func _gym() -> void:
	# treadmills at the glass, running towards the view
	ring(R - 2.9, 1.15, func(p, a):
		var s := spot(p, _dir(a))
		s.block("rubber", 0, 0, 0, Vector3(0.9, 0.2, 1.9))
		s.block("steel", 0, 0.2, 0, Vector3(0.6, 0.015, 1.7), false)
		for x in [-0.42, 0.42]:
			s.block("steel", x, 0.2, -0.75, Vector3(0.07, 1.15, 0.07), false)
		s.block("black_metal", 0, 1.3, -0.78, Vector3(0.95, 0.35, 0.1), false)
		s.block("screen", 0, 1.35, -0.72, Vector3(0.5, 0.25, 0.02), false), 292, 428, 0.1)
	# mats and balls
	ring(R - 3.4, 1.2, func(p, a):
		var s := spot(p, _dir(a))
		s.block("rug%d" % (int(a / 10) % 4), 0, 0.0, 0, Vector3(0.9, 0.03, 2.0), false)
		var b := SphereMesh.new()
		b.radius = 0.36
		b.height = 0.72
		kit.shape(["cloth", "screen", "gold"][int(a / 11) % 3], b, Transform3D(Basis(), Vector3(p.x, 0.36, p.y) + s.b * Vector3(0.85, 0, 0.6)), false, true), 75, 150, 0.0)
	# benches with a bar over them, racks of weights
	ring(R - 3.6, 1.7, func(p, a):
		var s := spot(p, -_dir(a))
		s.block("rubber", 0, 0.0, 0, Vector3(2.8, 0.02, 2.8), false)
		s.block("cloth", 0, 0.4, 0.2, Vector3(0.45, 0.12, 1.5))
		s.block("steel", 0, 0, 0.2, Vector3(0.12, 0.4, 1.3))
		for x in [-0.6, 0.6]:
			s.block("steel", x, 0, 0.75, Vector3(0.08, 1.25, 0.08))
		var bar := CylinderMesh.new()
		bar.top_radius = 0.025
		bar.bottom_radius = 0.025
		bar.height = 2.1
		kit.shape("steel", bar, Transform3D(s.b * Basis(Vector3.BACK, PI / 2), s.o + s.b * Vector3(0, 1.28, 0.7)))
		for x in [-0.95, -0.85, 0.85, 0.95]:
			var pl := CylinderMesh.new()
			pl.top_radius = 0.26
			pl.bottom_radius = 0.26
			pl.height = 0.06
			kit.shape("rubber", pl, Transform3D(s.b * Basis(Vector3.BACK, PI / 2), s.o + s.b * Vector3(x, 1.28, 0.7))), 160, 285, 0.2)
	for sx in [-1.0, 1.0]:
		var p := Vector2(5.7 * sx, -3.5)
		if claim(p, 1.3):
			var s := spot(p, Vector2(sx, 0))
			for y in [0.35, 0.75, 1.15]:
				s.block("black_metal", 0, y, 0, Vector3(2.4, 0.06, 0.4))
				for i in 6:
					s.tube("rubber", -1.0 + i * 0.4, y + 0.06, 0, 0.12, 0.16)
			for x in [-1.2, 1.2]:
				s.block("black_metal", x, 0, 0, Vector3(0.07, 1.35, 0.4))
	if claim(at(0, 7.0), 2.0):                                  # the ring in the middle
		var s := spot(at(0, 7.0), _dir(0))
		s.block("rug1", 0, 0, 0, Vector3(2.8, 0.1, 2.8))
		s.tube("cloth", 0, 1.1, 0, 0.24, 1.2, true)
		s.tube("black_metal", 0, 2.3, 0, 0.02, H - 2.3)
	plants(R - 1.4, 5.0, 1.2)


func _academy() -> void:
	bigscreen(at(0, R - 2.2), -_dir(0), 4.4, picture("res://tower/gallery/bridge.jpg"))
	_used.append([at(0, R - 2.2), 1.8])
	var z := R - 5.4
	while z > 4.6:
		for x in [-6.0, -2.9, 2.9, 6.0]:
			var p := Vector2(x, z)
			if claim(p, 1.0):
				var s := spot(p, Vector2(0, 1))
				s.block("wood_ceiling", 0, 0.7, 0, Vector3(2.2, 0.05, 0.75))
				for q in [-1.0, 1.0]:
					s.block("black_metal", q, 0, 0, Vector3(0.06, 0.7, 0.6))
				for q in [-0.5, 0.5]:
					s.block("steel", q, 0.75, 0.0, Vector3(0.36, 0.02, 0.25), false)
					s.block("screen", q, 0.77, -0.13, Vector3(0.36, 0.24, 0.02), false)
					s.put("dining_chair", q, 0, 0.7)
		z -= 2.1
	ring(R - 4.2, 2.1, func(p, a): pod(p, _dir(a + 90)), 75, 290, 1.4)
	ring(R - 1.7, 0.95, func(p, a): spot(p, -_dir(a)).put("bookshelf", 0, 0, 0), 140, 221, 0.3)
	plants(R - 1.6, 4.0)


func _cinema() -> void:
	dim = 0.22
	var w := minf(R * 0.8, 11.0)
	var s := spot(at(0, R - 3.0), -_dir(0))
	_used.append([at(0, R - 2.0), 2.4])
	s.block("black_metal", 0, 0.3, 0.1, Vector3(w * 0.72 + 0.4, 3.6, 0.15))
	_slides(s, 2.1, minf(w * 0.7, 6.0))
	for x in [-1.0, 1.0]:
		s.block("cloth", x * (w * 0.36 + 0.7), 0.0, 0.05, Vector3(1.0, 4.0, 0.3))
	glow(at(0, R - 5.5), 2.0, Color(0.6, 0.75, 1.0), 1.4, 9.0)
	for z in [R - 6.8, R - 9.2, R - 11.6]:             # rows of sofas with a lit step
		for x in [-9.4, -4.7, 0.0, 4.7, 9.4]:
			if Vector2(x, z).length() < R - 2.5 and z > 4.6 and _row_fits(Vector2(x, z)):
				var q := spot(Vector2(x, z), Vector2(0, 1))
				q.block("cloth", 0, 0.12, 0, Vector3(3.4, 0.35, 1.0))
				q.block("cloth", 0, 0.12, 0.5, Vector3(3.4, 1.0, 0.25))
				for i in [-1.65, -0.55, 0.55, 1.65]:
					q.block("rubber", i, 0.12, 0.0, Vector3(0.16, 0.62, 1.0))
				q.block("led_warm", 0, 0.02, 0.66, Vector3(3.4, 0.03, 0.03), false)
	if claim(at(180, R - 3.4), 2.2):
		counter(at(180, R - 2.8), _dir(0), 3.6, false)
		var c := at(180, R - 2.8)
		sign_("POPCORN", Vector3(c.x, 2.9, c.y - 0.4), 70, 0, Color(1.0, 0.5, 0.4))
	ring(R - 3.8, 2.6, func(p, a): sit(p, -_dir(a), 1), 90, 271, 2.0)
	for a in range(20, 341, 20):
		kit.block("led_warm", Vector3(at(a, R - 0.75).x, 0.03, at(a, R - 0.75).y), Vector3(1.2, 0.04, 0.05), face(_dir(a)), false, false)
	plants(R - 1.6, 5.0)


## a sofa is 3.4 x 1.1 m: as a circle it would keep the rows far apart
func _row_fits(p: Vector2) -> bool:
	for x in [-1.3, 0.0, 1.3]:
		if not fits(p + Vector2(x, 0), 0.62):
			return false
	for x in [-1.3, 0.0, 1.3]:
		_used.append([p + Vector2(x, 0), 0.7])
	return true


## The cinema shows pictures of Kopala one after the other, each sliding in from the right over the last one.
var _show: ShaderMaterial
var _show_pics: Array = []
const SLIDE_SECS := 6.0
func _slides(s: Spot, y: float, w: float) -> void:
	for f in ["mansion", "bridge", "villa_white", "courtyard", "lodge", "lounge", "firepit", "roof"]:
		_show_pics.append(load("res://tower/gallery/%s.jpg" % f))
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nuniform sampler2D a : source_color, filter_linear_mipmap;\nuniform sampler2D b : source_color, filter_linear_mipmap;\nuniform float k = 0.0;\nvoid fragment() {\n\tfloat e = 1.0 - k;\n\tALBEDO = UV.x < e ? texture(a, vec2(UV.x + k * 0.35, UV.y)).rgb * (1.0 - k * 0.6) : texture(b, vec2(UV.x - e, UV.y)).rgb;\n}"
	_show = ShaderMaterial.new()
	_show.shader = sh
	_mats["cinema_show"] = _show
	_show.set_shader_parameter("a", _show_pics[0])
	_show.set_shader_parameter("b", _show_pics[1])
	frame(s, "cinema_show", 0, y, 0.02, w)


func _run_show() -> void:
	var i := int(_t / SLIDE_SECS)
	_show.set_shader_parameter("a", _show_pics[i % _show_pics.size()])
	_show.set_shader_parameter("b", _show_pics[(i + 1) % _show_pics.size()])
	_show.set_shader_parameter("k", smoothstep(SLIDE_SECS - 1.1, SLIDE_SECS, fmod(_t, SLIDE_SECS)))


func _garden() -> void:
	# lawns with real trees, a pond, benches along the glass
	var root: Node = (load("res://world/trees_v1.glb") as PackedScene).instantiate()
	ring(R - 4.6, 2.5, func(p, a):
		var s := spot(p, _dir(a))
		s.tube("stone_wall", 0, 0, 0, 2.3, 0.35, true)
		s.tube("grass", 0, 0.35, 0, 2.15, 0.04)
		var src := root.find_child(["CommonTree_1", "CommonTree_5", "CommonTree_3"][int(a / 30) % 3], true, false) as MeshInstance3D
		if src:
			var t := MeshInstance3D.new()
			t.mesh = src.mesh
			for k in src.mesh.get_surface_count():
				t.set_surface_override_material(k, src.get_active_material(k))
			t.scale = Vector3(1.25, 1, 1.25) * (3.35 / src.mesh.get_aabb().size.y)
			t.position = Vector3(p.x, 0.36, p.y)
			t.rotation.y = a
			add_child(t)
		for i in 3:
			var q: Vector2 = p + _dir(a + i * 120) * 1.5
			kit.put("boulder", Vector3(q.x, 0.34, q.y), a * i, Vector3.ONE * 0.4)
			var w: Vector2 = p + _dir(a + 60 + i * 120) * 1.55
			kit.put("bollard_light", Vector3(w.x, 0.36, w.y), 0, Vector3.ONE * 0.7), 28, 335, 0.5)
	root.free()
	if claim(at(0, R - 4.6), 2.6):
		var s := spot(at(0, R - 4.6), _dir(0))
		s.tube("stone_wall", 0, 0, 0, 2.5, 0.45, true)
		s.tube("water", 0, 0.45, 0, 2.3, 0.02)
		s.put("boulder", 0.8, 0.35, 0.6, 30, Vector3.ONE * 0.8)
		s.put("boulder", -1.1, 0.35, -0.5, 100, Vector3.ONE * 0.6)
		glow(at(0, R - 4.6), 1.0, Color(0.3, 0.8, 0.9), 0.9, 5.0)
	ring(R - 1.5, 0.95, func(p, a): spot(p, _dir(a)).put("ottoman", 0, 0, 0, 0, Vector3(1.9, 1, 0.8)), 0, 360, 3.6)
	plants(8.6 if R > 14 else 8.0, 1.6, 1.8)
	plants(R - 1.7, 1.2, 1.7)


func _restaurant() -> void:
	if claim(at(200, R - 4.4), 3.9):
		counter(at(200, R - 3.4), -_dir(200), 6.6)
		sign_("NSHIMA HOUSE", Vector3(at(200, R - 1.2).x, 3.3, at(200, R - 1.2).y), 80, 200.0 - 180.0)
	ring(R - 3.4, 1.9, func(p, a): table(p, _dir(a + 90)), 0, 360, 0.7)
	ring(R - 7.6, 1.9, func(p, a): table(p, _dir(a)), 0, 360, 1.2)
	ring(R - 11.4, 1.15, func(p, a): pair(p, _dir(a)), 0, 360, 1.4)
	plants(R - 1.4, 2.8)
	plants(R - 5.5, 6.0, 1.2)
	for a in [0.0, 72.0, 144.0, 216.0, 288.0]:
		var q := at(a, R - 5.5)
		kit.put("chandelier_rings", Vector3(q.x, H - 0.95, q.y), 0, Vector3(1.0, 0.46, 1.0))


func _hall() -> void:
	# a stage on the wide side, rows of seats looking at it
	var a := 0.0
	var d := _dir(a)
	var side := _dir(a + 90)
	var s := spot(at(a, R - 4.0), -d)
	_used.append([at(a, R - 4.0), 4.6])
	s.block("wood_ceiling", 0, 0, 0, Vector3(9.0, 0.45, 4.0))
	s.block("led_warm", 0, 0.36, -2.02, Vector3(9.0, 0.05, 0.03), false)
	for x in [-5.0, 5.0]:
		s.block("cloth", x, 0, 1.0, Vector3(1.0, 4.0, 1.6))
	s.block("black_metal", 0, 0.45, 1.7, Vector3(6.4, 3.4, 0.1), false)
	frame(s, picture("res://tower/gallery/bridge.jpg"), 0, 2.2, 1.6, 5.4)
	s.block("wood_slat", -2.8, 0.45, -1.0, Vector3(0.8, 1.1, 0.5))
	s.block("gold", -2.8, 1.1, -1.27, Vector3(0.3, 0.3, 0.02), false)
	for i in 3:
		s.put("dining_chair", 1.6 + i * 0.9, 0.45, 0.2, 180)
	for row in 7:
		for k in range(-6, 7):
			if k == 0:
				continue                                         # the aisle
			var p := at(a, R - 8.4 - row * 1.25) + side * (k * 0.78 + signf(k) * 0.35)
			if fits(p, 0.3):
				_used.append([p, 0.3])
				kit.put("dining_chair", Vector3(p.x, 0, p.y), face(d))
	ring(R - 3.4, 2.6, func(p, q): sit(p, -_dir(q), int(q)), a + 60, a + 300, 1.8)
	ring(R - 3.4, 1.15, func(p, q): pair(p, _dir(q)), a + 50, a + 310, 1.0)
	plants(R - 1.6, 4.0)


## the whole land on a table, from the same plan the game's roads and houses come from
func _models() -> void:
	var p := at(10, R - 7.0)
	_used.append([p, 5.2])
	var o := Vector3(p.x, 0.62, p.y)
	kit.block("wood_slat", Vector3(p.x, 0, p.y), Vector3(8.2, 0.5, 8.2))
	kit.block("led_warm", Vector3(p.x, 0.46, p.y), Vector3(8.26, 0.04, 8.26), 0, false, false)
	kit.block("water", Vector3(p.x, 0.5, p.y), Vector3(8.4, 0.1, 8.4))
	kit.block("grass", Vector3(p.x, 0.58, p.y), Vector3(7.2, 0.04, 7.2), 0, false, false)
	var k := 0.0085
	var mid := Vector2(-20, 60)
	var on := func(x: float, z: float) -> bool: return absf(x - mid.x) * k < 3.55 and absf(z - mid.y) * k < 3.55
	var plan: Dictionary = Plan.data()
	for r in plan.roads:
		var pts: Array = plan.roads[r].pts
		for i in range(0, pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if on.call(a.x, a.y) and on.call(b.x, b.y):
				var c := ((a + b) * 0.5 - mid) * k
				kit.block("rubber", o + Vector3(c.x, 0, c.y), Vector3(0.07, 0.008, a.distance_to(b) * k + 0.01), face(b - a), false, false)
	for h in main.homes.homes:
		var b: Dictionary = h.box
		if on.call(b.x, b.z):
			var c := (Vector2(b.x, b.z) - mid) * k
			kit.block("cloth" if String(h.id).begins_with("home-") else "white_plaster", o + Vector3(c.x, 0, c.y), Vector3(float(b.hw) * 2.2 * k, 0.06, float(b.hd) * 2.2 * k), 0, false, false)
	for v in main.villas.villas:
		if on.call(v.at.x, v.at.z):
			var c := (Vector2(v.at.x, v.at.z) - mid) * k
			kit.block("white_plaster", o + Vector3(c.x, 0, c.y), Vector3(0.16, 0.07, 0.12), 0, false, false)
			kit.block("screen", o + Vector3(c.x, 0, c.y - 0.1), Vector3(0.1, 0.02, 0.06), 0, false, false)
	for t in [["tower", 1.0, "gold"], ["city", 0.5, "steel"], ["hotel", 0.45, "marble"], ["mall", 0.2, "steel"]]:
		var q: Dictionary = main.spots.get(t[0], {})
		if q.has("x") and on.call(float(q.x), float(q.z)):
			var c := (Vector2(float(q.x), float(q.z)) - mid) * k
			var s := Spot.new(kit, p + c, 0.0, 0.62)
			s.tube(t[2], 0, 0, 0, 0.16, t[1], false, 0.07)
	sign_("KOPALA 1:118", Vector3(p.x, 0.9, p.y - 4.15), 40, 180)
	for i in 4:
		var a := 45.0 + 90.0 * i
		var q := p + _dir(a) * 5.9
		if fits(q, 0.5):
			plant(q, 1.3)
	# drawings and smaller models round the walls
	ring(R - 3.4, 1.7, func(q, a):
		bigscreen(q, -_dir(a), 2.8, picture("res://tower/gallery/%s.jpg" % ["lodge", "courtyard", "mansion", "villa_white", "bridge"][int(a / 23) % 5])), 0, 360, 2.2)
	ring(R - 7.0, 1.0, func(q, a):
		var s := spot(q, _dir(a))
		s.block("marble", 0, 0, 0, Vector3(1.1, 0.95, 1.1))
		for i in 7:
			s.block(["steel", "gold", "white_plaster"][i % 3], -0.36 + 0.24 * (i % 4), 0.95, -0.3 + 0.5 * int(i / 4), Vector3(0.16, 0.2 + 0.13 * ((i * 5) % 6), 0.16), false), 0, 360, 2.6)
	plants(R - 1.6, 3.6)


func _aquarium() -> void:
	dim = 0.45
	if claim(at(0, R - 4.4), 2.2):                              # the round one in the middle, floor to ceiling
		var p := at(0, R - 4.4)
		var s := spot(p, _dir(0))
		s.tube("black_metal", 0, 0, 0, 1.7, 0.5, true)
		s.tube("black_metal", 0, H - 0.4, 0, 1.7, 0.4)
		var w := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 1.6
		c.bottom_radius = 1.6
		c.height = H - 0.9
		w.mesh = c
		w.position = Vector3(p.x, 0.5 + c.height * 0.5, p.y)
		w.material_override = FishKit.water()
		w.create_convex_collision()
		add_child(w)
		var school := Node3D.new()
		school.position = Vector3(p.x, 0, p.y)
		add_child(school)
		for k in 3:                                                # a real school, each fish nose first on its own ring
			var mm := FishKit.school(k, 9)
			for i in 9:
				var a := i * 0.7 + k * 0.23
				var rr := 0.55 + 0.7 * fmod(i * 0.61 + k * 0.3, 1.0)
				var q := Vector3(sin(a) * rr, 0.9 + (H - 1.9) * fmod(i * 0.277 + k * 0.33, 1.0), cos(a) * rr)
				mm.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(Vector3(cos(a), 0, -sin(a)), Vector3.UP).scaled(Vector3.ONE * (0.3 + 0.2 * fmod(i * 0.37, 1.0))), q))
			school.add_child(mm)
		_live.append([school, 0.45])
		glow(p, 2.2, Color(0.3, 0.7, 1.0), 1.6, 9.0)
	bays(R - 2.4, 1.6, func(p, a): _tank(p, -_dir(a)), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
	ring(R - 5.6, 0.9, func(p, a): spot(p, _dir(a)).put("ottoman", 0, 0, 0, 0, Vector3(1.8, 1, 0.8)), 30, 331, 1.6)


func _tank(p: Vector2, d: Vector2) -> void:
	kit.put("aquarium_wall_4m", Vector3(p.x, 0, p.y), face(d))
	var t: Node3D = preload("res://scripts/world/fishtank.gd").new()
	t.position = Vector3(p.x, 0, p.y)
	t.rotation.y = deg_to_rad(face(d))
	add_child(t)


func _servers() -> void:
	ring(R - 3.0, 1.0, func(p, a):
		var s := spot(p, -_dir(a))
		for x in [-0.45, 0.45]:
			s.block("black_metal", x, 0, 0, Vector3(0.84, 2.4, 0.9))
			for r in 8:
				s.block("code" if (r + int(a)) % 3 else "led_warm", x - 0.1 + 0.05 * ((r * 3) % 4), 0.3 + r * 0.25, -0.46, Vector3(0.3 + 0.06 * (r % 4), 0.035, 0.01), false), 60, 301, 0.15)
	ring(R - 3.6, 2.1, func(p, a): pod(p, _dir(a + 90)), 20, 341, 0.8)
	if claim(at(0, 7.0), 1.6):                                  # the hologram: a slow turning globe of light
		var p := at(0, 7.0)
		var s := spot(p, _dir(0))
		s.tube("black_metal", 0, 0, 0, 1.2, 0.6, true, 0.9)
		s.tube("screen", 0, 0.6, 0, 0.8, 0.02)
		var g := Node3D.new()
		g.position = Vector3(p.x, 1.95, p.y)
		add_child(g)
		var m := _mat(Color(0.25, 0.75, 1.0, 0.35), 0.5, 0.0, 1.2)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in 7:
			var t := MeshInstance3D.new()
			var q := TorusMesh.new()
			q.inner_radius = 0.88
			q.outer_radius = 0.905
			q.rings = 40
			q.ring_segments = 5
			t.mesh = q
			t.material_override = m
			if i < 4:
				t.rotation = Vector3(PI / 2, i * PI / 4, 0)
			else:
				var y: float = [-0.5, 0.0, 0.5][i - 4]
				t.position.y = y
				t.scale = Vector3.ONE * sqrt(1.0 - y * y / 0.81)
			g.add_child(t)
		_live.append([g, 0.5])
		glow(p, 1.8, Color(0.3, 0.75, 1.0), 1.3, 7.0)
	plants(R - 1.4, 4.0, 1.2)


func _spa() -> void:
	ring(R - 3.9, 2.0, func(p, a):
		var s := spot(p, _dir(a))
		s.put("spa_2m", -1.3, 0, -1.3, 0, Vector3(1.3, 1.2, 1.3))
		s.tube("water", 0, 0.42, 0, 1.0, 0.04)
		glow(p, 1.0, Color(0.3, 0.85, 0.95), 0.8, 4.0), 325, 396, 0.6)
	ring(R - 3.0, 1.2, func(p, a):
		var s := spot(p, _dir(a))
		s.put("sun_lounger", 0, 0, 0)
		s.tube("wood_ceiling", 0.75, 0, 0.3, 0.2, 0.45, true), 60, 140, 0.1)
	ring(R - 3.4, 1.7, func(p, a):                              # massage beds between timber screens
		var s := spot(p, _dir(a))
		s.block("fabric_cream", 0, 0.62, 0, Vector3(0.8, 0.14, 2.0))
		s.block("wood_ceiling", 0, 0, 0, Vector3(0.6, 0.62, 1.6))
		s.block("cloth", 0, 0.76, 0.5, Vector3(0.82, 0.03, 0.8), false)
		s.block("wood_slat", 1.45, 0, 0, Vector3(0.08, 2.3, 2.4)), 160, 300, 0.1)
	plants(R - 1.5, 1.8, 1.6)
	plants(7.6, 2.0, 1.4)


func _bar() -> void:
	dim = 0.6
	if claim(at(0, R - 4.6), 2.4):
		counter(at(0, R - 4.2), -_dir(0), 5.0, false)
	var q := at(0, R - 1.3)
	kit.block("led_warm", Vector3(q.x, 3.1, q.y), Vector3(4.0, 0.05, 0.05), 0, false, false)
	sign_("SKY BAR", Vector3(q.x, 3.35, q.y - 0.1), 110, 180, Color(1.0, 0.45, 0.65))
	bays(R - 5.0, 2.2, func(p, a): sit(p, _dir(a), 3), [2, 4, 6, 8, 10])
	ring(R - 2.2, 1.1, func(p, a): pair(p, _dir(a + 90)), 30, 331, 0.6)
	if claim(Vector2(6.4, 4.4), 1.3):                          # the DJ
		var s := spot(Vector2(6.4, 4.4), Vector2(-1, 0.6).normalized())
		s.block("rubber", 0, 0, 0, Vector3(2.0, 1.0, 0.7))
		s.block("pink", 0, 0.45, -0.36, Vector3(1.8, 0.1, 0.02), false)
		for x in [-0.6, 0.6]:
			s.tube("steel", x, 1.0, 0, 0.24, 0.03)
			s.block("rubber", x * 2.2, 0, 0.1, Vector3(0.5, 1.7, 0.5))
	glow(at(0, R - 4.0), 2.8, Color(1.0, 0.5, 0.65), 1.2, 7.0)
	glow(at(120, R - 4.0), 2.6, Color(0.6, 0.45, 1.0), 1.2, 8.0)
	glow(at(240, R - 4.0), 2.6, Color(1.0, 0.6, 0.35), 1.2, 8.0)
	plants(R - 1.5, 3.0)


## the owners' floor: a home with the best view of Kopala
func _home() -> void:
	var s := spot(at(0, R - 4.6), -_dir(0))                    # living room, straight ahead
	claim(at(0, R - 4.6), 2.7)
	s.tube("rug0", 0, 0.005, 0, 2.6, 0.02)
	s.put("sofa_l", 0, 0, 1.2, 0)
	s.put("coffee_table_marble", 0.4, 0, -0.5)
	kit.put("chandelier_rings", Vector3(0, H - 0.95, at(0, R - 4.8).y), 0, Vector3(1.1, 0.46, 1.1))
	if claim(at(62, R - 3.6), 2.4):                            # kitchen
		counter(at(62, R - 3.4), -_dir(62), 3.2, false)
	if claim(at(100, R - 3.0), 1.9):
		table(at(100, R - 3.0), _dir(100))
	if claim(at(262, R - 3.1), 2.0):                           # the bedroom, looking at the sunrise
		var b := spot(at(262, R - 3.2), _dir(262))
		b.tube("rug3", 0, 0.005, 0, 2.2, 0.02)
		b.put("bed_king", 0, 0, 0.2)
		b.block("wood_slat", 0, 0, 1.55, Vector3(3.6, 2.4, 0.1))
	if claim(at(305, R - 2.6), 1.5):                           # a grand piano
		var g := spot(at(305, R - 2.6), -_dir(305))
		g.tube("rubber", 0.2, 0.7, 0.3, 0.75, 0.3, true)
		g.block("rubber", 0, 0.7, -0.35, Vector3(1.5, 0.3, 0.7))
		g.block("marble", 0, 0.84, -0.72, Vector3(1.35, 0.05, 0.16), false)
		for q in [[-0.6, -0.4], [0.6, -0.4], [0.2, 0.8]]:
			g.block("rubber", q[0], 0, q[1], Vector3(0.1, 0.7, 0.1))
		g.put("ottoman", 0, 0, -1.25, 0, Vector3(1.0, 1, 0.5))
	for sx in [-1.0, 1.0]:                                      # two desks side by side behind the core
		var p := Vector2(1.7 * sx, -R + 2.0)
		if claim(p, 0.9):
			var d := spot(p, Vector2(0, -1))
			d.block("wood_ceiling", 0, 0.7, 0, Vector3(1.6, 0.05, 0.7))
			d.block("black_metal", 0, 0, 0, Vector3(1.4, 0.7, 0.06))
			d.block("screen" if sx > 0 else "pink", 0, 0.85, -0.2, Vector3(0.7, 0.4, 0.03), false)
			d.put("dining_chair", 0, 0, 0.75)
	sign_("J & C", Vector3(at(262, R - 1.0).x, 2.9, at(262, R - 1.0).y), 90, 262.0 - 180.0)
	ring(R - 1.6, 0.95, func(p, a): spot(p, -_dir(a)).put("bookshelf", 0, 0, 0), 130, 171, 0.2)
	plants(R - 1.5, 2.4, 1.5)


func _roof() -> void:
	for k in 8:
		_used.append([Vector2(sin(PI / 8 + k * PI / 4), cos(PI / 8 + k * PI / 4)) * 10.5, 0.4])
	_used.append([Vector2(0, 0), 2.4])
	if claim(at(0, 7.0), 2.6):
		var s := spot(at(0, 7.0), _dir(0))
		s.tube("rug0", 0, 0.03, 0, 2.6, 0.02)
		s.put("sofa_l", -0.2, 0, -1.7, 180)
		s.put("sofa_l", 0.2, 0, 1.7, 0)
		s.put("coffee_table_marble", 0, 0, 0)
	if claim(at(70, 7.6), 2.4):
		var p := at(70, 7.6)
		kit.put("pergola_4x4m", Vector3(p.x, 0, p.y), face(_dir(70)))
		H = 9.0
		table(p, _dir(160), false)
	if claim(at(290, 7.6), 2.0):
		var p := at(290, 7.6)
		var s := spot(p, _dir(290))
		s.put("spa_2m", -1.5, 0, -1.5, 0, Vector3(1.5, 1.2, 1.5))
		s.tube("water", 0, 0.42, 0, 1.2, 0.04)
		glow(p, 1.0, Color(0.3, 0.8, 1.0), 1.0, 5.0)
	ring(8.8, 1.1, func(p, a): spot(p, _dir(a)).put("sun_lounger", 0, 0, 0), 120, 250, 0.4)
	if claim(at(35, 9.3), 0.6):                                 # the telescope
		var s := spot(at(35, 9.3), _dir(35))
		s.tube("black_metal", 0, 0, 0, 0.25, 1.1, true, 0.04)
		var t := CylinderMesh.new()
		t.top_radius = 0.11
		t.bottom_radius = 0.07
		t.height = 1.1
		kit.shape("marble", t, Transform3D(s.b * Basis(Vector3.RIGHT, -PI / 2 + 0.6), s.o + s.b * Vector3(0, 1.25, 0)))
	plants(10.0, 3.0, 1.4)


# ------------------------------------------------------------------ people at work
func _crew(count: int) -> void:
	if count == 0 or main.residents == null:
		return
	var busy := {}
	for p in main.residents.people + main.residents.staff:
		busy[p.info.id] = true
	var ids: Array = ChilozCharacter.roster().values().filter(func(r): return not r.get("main", false) and not busy.has(r.id))
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + n                                          # the same faces work on the same floor
	for k in mini(count, ids.size()):
		var j := rng.randi_range(k, ids.size() - 1)
		var r: Dictionary = ids[j]
		ids[j] = ids[k]
		var p = _free_point(rng)
		if p == null:
			continue
		var b := Node3D.new()
		b.name = "crew-" + String(r.id)
		b.position = Vector3(p.x, 0, p.y)
		b.rotation.y = rng.randf() * TAU
		add_child(b)
		var c := ChilozCharacter.new()
		b.add_child(c)
		c.setup(r.id, false)
		var tag := Label3D.new()
		tag.text = r.name
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 40
		tag.pixel_size = 0.0032
		tag.outline_size = 10
		tag.position.y = c.height + 0.35
		tag.visibility_range_end = 9.0
		b.add_child(tag)
		crew.append({"node": b, "char": c, "tag": tag, "name": r.name, "to": p, "wait": rng.randf_range(1.0, 9.0), "say": 0.0, "k": k})


func _free_point(rng = null):
	for i in 40:
		var a: float = (rng.randf() if rng else randf()) * 360.0
		var r: float = 5.0 + (R - 6.5) * (rng.randf() if rng else randf())
		var p := at(a, r)
		if fits(p, 0.38):
			return p
	return null


func _way_clear(a: Vector2, b: Vector2) -> bool:
	var k := int(a.distance_to(b) / 0.35) + 1
	for i in range(1, k + 1):
		if not fits(a.lerp(b, float(i) / k), 0.32):
			return false
	return true


func _process(dt: float) -> void:
	_t += dt
	for l in _live:
		(l[0] as Node3D).rotation.y += float(l[1]) * dt
	if _show:
		_run_show()
	if kit.led:
		kit.led.emission_energy_multiplier = 0.9
	var me := to_local(main.player.global_position)
	for p in crew:
		var b: Node3D = p.node
		var here := Vector2(b.position.x, b.position.z)
		var to_me := Vector2(me.x, me.z) - here
		var near := to_me.length() < 2.4
		if near and p.say <= 0.0 and not LINES[kind].is_empty() and _t > float(p.get("next", 0.0)):
			p.say = 4.0
			p["next"] = _t + 14.0
			(p.tag as Label3D).text = "%s\n%s" % [p.name, LINES[kind][(int(p.k) + int(_t / 14.0)) % LINES[kind].size()]]
			(p.char as ChilozCharacter).wave(1.6)
		elif p.say > 0.0:
			p.say -= dt
			if p.say <= 0.0:
				(p.tag as Label3D).text = p.name
		var speed := 0.0
		var go: Vector2 = p.to - here
		if near:                                                  # they stop and look at you
			b.rotation.y = lerp_angle(b.rotation.y, atan2(-to_me.x, -to_me.y), 1.0 - exp(-7.0 * dt))
		elif go.length() > 0.1:
			speed = 1.15
			var d := go.normalized()
			b.position += Vector3(d.x, 0, d.y) * speed * dt
			b.rotation.y = lerp_angle(b.rotation.y, atan2(-d.x, -d.y), 1.0 - exp(-7.0 * dt))
		else:
			p.wait -= dt
			if p.wait <= 0.0:
				p.wait = randf_range(4.0, 14.0)
				for i in 6:
					var q = _free_point()
					if q != null and here.distance_to(q) < 14.0 and _way_clear(here, q):
						p.to = q
						break
		(p.char as ChilozCharacter).animate(dt, speed)
