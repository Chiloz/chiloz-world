extends Node3D
## RIVERDALE MALL, FURNISHED (2026-12-25, Josaphat: "is the mall fully furnished and has all things found in the mall?" It was not: four bare floors).
## Three shop floors round the atrium: 29 shops with walls, glass front, sign, goods, counter and shopkeeper (keepers.gd), a food court, a cinema, an arcade,
## a car showroom, an information desk, seats and plants, railings, and escalators that carry you (each has a lane up and a lane down).
## Everything a shop is made of (boxes, tubes, balls) goes into five MultiMeshes per shop, so a shop is five draw calls whatever is on its shelves. The mall is
## built shop by shop when you come near and freed when you are far away.
## A shop is laid out in its own frame: the door is at z 0, the back wall at z -d, x runs along the front, the floor is y 0.
## The buying places of the game (data/gameplay.json shop_sites) move from the door to the counter.

const VillaKit := preload("res://scripts/world/villakit.gd")
const FY := [1.061, 6.061, 11.061]
const H := 4.6
const BOX := AABB(Vector3(-20, -2, -14), Vector3(80, 24, 118))
const NAMES := {"mall:0": "Kopala Fresh", "mall:1": "Burger Bwalya", "mall:2": "Copper Cup Coffee", "mall:3": "The Golden Wing"}      # our own names inside
## id -> [width, depth] where it is not the usual size; the place itself comes from the shop site
const SIZE := {"mall:0": [23.0, 9.0], "mall:1": [16.0, 9.0], "mall:2": [16.0, 9.0], "mall:3": [23.0, 9.0], "mall:11": [12.0, 10.0], "mall:13": [21.0, 9.0], "mall:14": [21.0, 9.0],
	"mall:22": [17.0, 10.0], "mall:23": [22.0, 10.0], "mall:24": [17.0, 10.0], "mall:25": [21.0, 9.0]}
const TINT := {"supermarket": Color("2f8f4e"), "burgers": Color("c8452f"), "cafe": Color("6b4a33"), "jewelry": Color("2a2440"), "fashion": Color("b7597a"), "shoes": Color("d07a2c"),
	"kids": Color("4aa3c7"), "tech": Color("1f3a5c"), "toys": Color("e0a52e"), "sports": Color("2f6fb0"), "books": Color("5a4632"), "home": Color("8a7a5c"), "beauty": Color("c98fb0")}
const PEOPLE := ["bunny-f-01", "penguin-m-03", "penguin-f-07", "bunny-m-06", "penguin-f-02", "bunny-f-09", "penguin-m-11", "bunny-f-04", "bunny-m-12", "penguin-f-10", "penguin-m-05", "bunny-m-02",
	"bunny-f-07", "penguin-m-14", "penguin-f-12", "bunny-m-10", "bunny-f-15", "penguin-m-09", "penguin-f-05", "bunny-f-11", "bunny-m-04", "penguin-m-07", "penguin-f-15", "bunny-m-08", "bunny-f-03",
	"penguin-m-01", "penguin-f-09", "bunny-m-15", "bunny-f-08", "penguin-m-12", "penguin-f-03", "bunny-m-13", "bunny-f-10", "penguin-m-06", "penguin-f-13", "bunny-m-01", "bunny-f-06", "penguin-m-15"]
const FIRST := ["Bwalya", "Chanda", "Mutinta", "Kabwe", "Natasha", "Thandiwe", "Mulenga", "Precious", "Joseph", "Loveness", "Kelvin", "Moses", "Agness", "Brian", "Memory", "Gift", "Ireen", "Emmanuel",
	"Mwila", "Grace", "Lungu", "Peter", "Kasonde", "Webby", "Charity", "Mapalo", "Esther", "Davy", "Faith", "Simon", "Beauty", "Patrick", "Ruth", "Isaac", "Mary", "Justin", "Violet", "Collins"]
const HELLO := {
	"supermarket": ["Bread is still warm, milk is still cold. Aisle one.", "Basket? Trolley? Strong arms?"], "burgers": ["Welcome! One burger, or are we being honest today?", "Chips are fresh. I salted them with love. And salt."],
	"cafe": ["Coffee first, then questions.", "Sit anywhere, I'll bring it over. I won't, but I like saying it."], "jewelry": ["Real copper, real gold, real prices. Breathe first.", "Is it for somebody special? Then not the small one."],
	"fashion": ["That colour is you! I say it to everybody, but this time I mean it.", "The fitting room mirror is very kind. Try it."], "shoes": ["What size? Webbed or furry?", "These ones run by themselves. Almost."],
	"kids": ["Small people, big prices. I'm joking. Medium prices.", "Everything here survives jam."], "tech": ["Have you tried turning it off and on? Good, then buy a new one.", "Noise cancelling! What? NOISE CANCELLING!"],
	"toys": ["You break it, you marry it. That's the rule.", "The teddy chose you. Look at his face."], "sports": ["Chipolopolo colours are over there!", "No refunds if you still lose."],
	"books": ["Shh. The books are sleeping.", "This one made me cry. This one too. I need a holiday."], "home": ["Your house called. It wants a vase.", "Smell this candle. No, don't eat it."], "beauty": ["One spray and your ex will call. Be careful.", "You glow already. This is just insurance."]}
const THANKS := ["Natotela! Come again.", "Twatotela sana. Carry it with pride.", "Thank you! Tell your friends, not your enemies.", "Enjoy it. The receipt is in the bag. Probably.", "Good choice. I would have bought it too."]

var main: Node
var player: Node3D
var built := false
var shops: Array = []                    # what there is: {id, name, kind, fy, at, out, w, d}
var parts: Array = []                    # the built nodes
var made := 0
var _todo: Array = []
var _lights: Array = []
var _spots: Array = []                   # where a light helps (middle of each shop)
var _t := 0.0
var _mats := {}
var _market: Node3D                      # the stalls on the market square (they stay)
var _base: Node3D
var _rides: Array = []                   # escalator lanes: [x0, x1, y0, z, +1 up / -1 down]
var _reel: MeshInstance3D
var _reel_t := 0.0
var _reel_i := 0


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "RiverdaleMall"
	var used := 0
	for s in main.game.sites:
		if not String(s.id).begins_with("mall:"):
			continue
		var q: Vector3 = s.pos
		var out := Vector3(1, 0, 0) if q.x < -3.0 else (Vector3(-1, 0, 0) if q.x > 43.0 else (Vector3(0, 0, 1) if q.z < 10.0 else Vector3(0, 0, -1)))
		var sz: Array = SIZE.get(s.id, [13.4, 10.0])
		var z := q
		if s.id == "mall:3":
			z.z = 83.5
		z -= out * 0.6
		var sh := {"id": s.id, "name": NAMES.get(s.id, s.name), "kind": s.shop, "fy": q.y, "at": Vector3(z.x, q.y, z.z), "out": out, "w": sz[0], "d": sz[1], "n": used}
		used += 1
		shops.append(sh)
		_counter_site(s, sh)
	for q in [["mall:court", "", "court", 2, Vector3(44.6, 0, 45.0), Vector3(-1, 0, 0), 62.0, 10.0], ["mall:cinema", "KOPALA CINEMA", "cinema", 2, Vector3(-4.6, 0, 74.0), Vector3(1, 0, 0), 22.0, 9.0],
			["mall:arcade", "GAME ZONE", "arcade", 0, Vector3(44.6, 0, 22.0), Vector3(-1, 0, 0), 20.0, 10.0], ["mall:motors", "KOPALA MOTORS", "motors", 0, Vector3(44.6, 0, 54.0), Vector3(-1, 0, 0), 40.0, 10.5]]:
		shops.append({"id": q[0], "name": q[1], "kind": q[2], "fy": FY[q[3]], "at": q[4] + Vector3(0, FY[q[3]], 0), "out": q[5], "w": q[6], "d": q[7], "n": used})
		used += 1
	_court_sites()


## the frame of a shop in the world
func frame(sh: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(sh.out.x, sh.out.z)), sh.at)


func _counter_x(sh: Dictionary) -> float:
	return float(sh.w) * 0.5 - 3.0


func _counter_site(s: Dictionary, sh: Dictionary) -> void:
	s.pos = frame(sh) * Vector3(_counter_x(sh), 0, -float(sh.d) + 3.7)
	s.r = 2.4
	s.name = "%s · %s" % [FIRST[int(sh.n) % FIRST.size()], sh.name]
	s.verb = "Buy from " + FIRST[int(sh.n) % FIRST.size()]
	s.eat = sh.kind in ["burgers", "cafe"]


const COURT := [["NSHIMA CORNER", "restaurant", Color("b5522d")], ["CHIPS AND CHILL", "burgers", Color("c79a26")], ["FRESH PRESS", "bar", Color("3f8f52")], ["CUP AND CAKE", "cafe", Color("7a4d68")]]


func _court_sites() -> void:
	var sh: Dictionary = shops[-4]
	for i in 4:
		var who: String = FIRST[(int(sh.n) + 4 + i) % FIRST.size()]
		main.game.sites.append({"id": "mall:court%d" % i, "name": "%s · %s" % [who, COURT[i][0].capitalize()], "shop": COURT[i][1], "pos": frame(sh) * Vector3(-23.0 + i * 15.3, 0, -float(sh.d) + 3.9), "r": 2.6,
			"verb": "Order from " + who, "eat": true})


# ------------------------------------------------------------------ coming and going
func _process(dt: float) -> void:
	if main == null:
		return
	var p := player.global_position
	var q := p.clamp(BOX.position, BOX.end)
	var far := p.distance_to(q)
	if not built and far < 38.0:
		_open()
	elif built and far > 90.0:
		_close()
	if _market == null and main.keepers.market.size() > 0 and p.distance_to(main.keepers.market[0][0]) < 90.0:
		_stalls()
	if not _todo.is_empty():                                              # one shop a frame
		(_todo.pop_front() as Callable).call()
	if not built:
		return
	_t -= dt
	if _t <= 0.0:                                                         # five lamps for the shops nearest to you
		_t = 0.4
		var near := _spots.duplicate()
		near.sort_custom(func(a, b): return (a as Vector3).distance_squared_to(p) < (b as Vector3).distance_squared_to(p))
		for i in _lights.size():
			var on: bool = i < near.size() and (near[i] as Vector3).distance_to(p) < 34.0 and far < 6.0
			_lights[i].visible = on
			if on:
				_lights[i].global_position = near[i]
	if _reel and is_instance_valid(_reel):
		_reel_t += dt
		if _reel_t > 5.0:
			_reel_t = 0.0
			_reel_i = (_reel_i + 1) % STILLS.size()
			_show_film()


func _physics_process(_dt: float) -> void:
	player.carry = Vector3.ZERO
	if not built:
		return
	var p := player.global_position
	for r in _rides:                                                      # one lane up, one lane down; the player's own legs do the steps
		var k: float = 5.0 / (r[1] - r[0])
		if p.x > r[0] - 0.3 and p.x < r[1] + 0.3 and absf(p.z - r[3]) < 0.62 and absf(p.y - (r[2] + (p.x - r[0]) * k)) < 0.7:
			player.carry = Vector3(1.3 * r[4], 0, 0)
			return


func _open() -> void:
	built = true
	_base = Node3D.new()
	_base.name = "Inside"
	add_child(_base)
	_todo.append(_floors)
	for sh in shops:
		_todo.append(_shop.bind(sh))
	for i in 5:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.93, 0.82)
		o.light_energy = 1.7
		o.omni_range = 13.0
		o.omni_attenuation = 0.8
		o.shadow_enabled = false
		o.visible = false
		_base.add_child(o)
		_lights.append(o)


func _close() -> void:
	built = false
	_todo.clear()
	_lights.clear()
	_spots.clear()
	_rides.clear()
	_base.queue_free()
	_base = null
	_reel = null
	main.keepers.drop("mall:")


func ready_now() -> void:                                                 # tests
	if not built:
		_open()
	while not _todo.is_empty():
		(_todo.pop_front() as Callable).call()


# ------------------------------------------------------------------ the pieces a shop is made of
var _b: Array
var _c: Array
var _s: Array
var _g: Array
var _w: Array
var _solid: Array
var _kit: RefCounted
var _f: Transform3D
var _rng := RandomNumberGenerator.new()


func _begin(sh: Dictionary) -> void:
	_b = []
	_c = []
	_s = []
	_g = []
	_w = []
	_solid = []
	_kit = VillaKit.new()
	_f = frame(sh)
	_rng.seed = hash(String(sh.id))


func box(at: Vector3, size: Vector3, col: Color, solid := false, yaw := 0.0) -> void:
	_b.append([Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), at), col])
	if solid:
		_solid.append([at, size, yaw])


func tube(at: Vector3, r: float, h: float, col: Color, b := Basis()) -> void:
	_c.append([Transform3D(b * Basis.from_scale(Vector3(r * 2.0, h, r * 2.0)), at), col])


func ball(at: Vector3, r: float, col: Color, k := Vector3.ONE) -> void:
	_s.append([Transform3D(Basis.from_scale(k * r * 2.0), at), col])


func glow(at: Vector3, size: Vector3, col: Color, yaw := 0.0) -> void:
	_g.append([Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), at), col])


func pane(at: Vector3, size: Vector3, solid := false) -> void:
	_w.append([Transform3D(Basis.from_scale(size), at), Color(0.75, 0.88, 0.95, 0.16)])
	if solid:
		_solid.append([at, size, 0.0])


func kit(part: String, at: Vector3, yaw := 0.0, k := Vector3.ONE) -> void:       # a villa kit part, in the shop's frame
	_kit.put(part, at, yaw, k)


func words(t: String, at: Vector3, size: int, col: Color, yaw := 0.0, px := 0.006, far := 60.0) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.double_sided = false
	l.visibility_range_end = far
	l.position = at
	l.rotation.y = yaw
	return l


var _labels: Array = []


func say(t: String, at: Vector3, size: int, col: Color, yaw := 0.0, px := 0.006, far := 60.0) -> void:
	_labels.append(words(t, at, size, col, yaw, px, far))


func _mat(k: String) -> StandardMaterial3D:
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.75
		if k == "glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		elif k == "glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.06
			m.metallic = 0.2
		elif k == "shiny":
			m.roughness = 0.3
		_mats[k] = m
	return _mats[k]


func _mm(mesh: PrimitiveMesh, at: Array, mat: String, parent: Node3D, far: float) -> void:
	if at.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mesh.material = _mat(mat)
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i][0])
		mm.set_instance_color(i, at[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	parent.add_child(mi)


func _finish(sh: Dictionary, into: Node3D = null) -> void:
	var n := Node3D.new()
	n.name = String(sh.id).replace(":", "_")
	(into if into else _base).add_child(n)
	n.global_transform = _f
	_mm(BoxMesh.new(), _b, "plain", n, 95.0)
	var cy := CylinderMesh.new()
	cy.top_radius = 0.5
	cy.bottom_radius = 0.5
	cy.height = 1.0
	cy.radial_segments = 12
	cy.rings = 1
	_mm(cy, _c, "shiny", n, 60.0)
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	sp.radial_segments = 12
	sp.rings = 6
	_mm(sp, _s, "shiny", n, 60.0)
	_mm(BoxMesh.new(), _g, "glow", n, 95.0)
	_mm(BoxMesh.new(), _w, "glass", n, 60.0)
	for l in _labels:
		n.add_child(l)
	_labels.clear()
	if _kit.count > 0:
		_kit.build(n, {}, 60.0)
	if not _solid.is_empty():
		var body := StaticBody3D.new()
		body.collision_layer = 1
		n.add_child(body)
		for q in _solid:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = q[1]
			cs.shape = bs
			body.add_child(cs)
			cs.position = q[0]
			cs.rotation.y = q[2]
	if into == null:
		parts.append(n)
		made += 1


# ------------------------------------------------------------------ a shop
func _shop(sh: Dictionary) -> void:
	_begin(sh)
	var w: float = sh.w
	var d: float = sh.d
	var kind: String = sh.kind
	match kind:
		"court":
			_court(sh)
			_finish(sh)
			return
		"motors":
			_motors(sh)
			_finish(sh)
			return
	var tint: Color = TINT.get(kind, Color("33415c"))
	_room(w, d, String(sh.name), tint, kind)
	match kind:
		"supermarket": _supermarket(w, d)
		"burgers": _burgers(w, d)
		"cafe": _cafe(w, d)
		"jewelry": _jeweller(w, d)
		"fashion": _fashion(w, d)
		"shoes": _shoes(w, d)
		"kids": _toys(w, d, true)
		"toys": _toys(w, d, false)
		"tech": _tech(w, d)
		"sports": _sports(w, d)
		"books": _books(w, d)
		"home": _home(w, d)
		"beauty": _beauty(w, d)
		"cinema": _cinema(w, d)
		"arcade": _arcade(w, d)
	if kind != "cinema":
		_counter(sh, tint)
	else:
		_ticket(sh, tint)
	_finish(sh)


## walls, floor, glass front with a wide doorway, the sign, lights in the ceiling
func _room(w: float, d: float, name_: String, tint: Color, kind: String) -> void:
	var wall := Color(0.93, 0.91, 0.87) if kind not in ["cinema", "arcade", "tech"] else (Color(0.16, 0.16, 0.22) if kind != "tech" else Color(0.42, 0.46, 0.54))
	var hw := w * 0.5
	var wood := kind in ["cafe", "books", "home", "fashion", "burgers"]
	box(Vector3(0, 0.012, -d * 0.5), Vector3(w, 0.024, d), Color(0.55, 0.38, 0.25) if wood else (Color(0.14, 0.13, 0.19) if kind in ["cinema", "arcade"] else Color(0.64, 0.63, 0.61)))
	if wood:
		for i in int(w / 0.9):
			box(Vector3(-hw + 0.9 * (i + 0.5), 0.0255, -d * 0.5), Vector3(0.02, 0.004, d), Color(0.36, 0.24, 0.15))
	for s in [-1.0, 1.0]:
		box(Vector3(s * (hw - 0.08), H * 0.5, -d * 0.5), Vector3(0.16, H, d), wall, true)
	box(Vector3(0, H * 0.5, -d + 0.08), Vector3(w, H, 0.16), wall.lerp(tint, 0.35), true)
	box(Vector3(0, 0.06, -d + 0.2), Vector3(w - 0.3, 0.12, 0.05), tint.darkened(0.3))
	# the front
	var door := minf(4.2, w * 0.36)
	box(Vector3(0, 3.72, -0.1), Vector3(w, 1.5, 0.24), tint.darkened(0.25))
	box(Vector3(0, 2.99, -0.06), Vector3(w, 0.07, 0.34), Color(0.85, 0.7, 0.4))
	glow(Vector3(0, 4.42, 0.05), Vector3(w - 0.3, 0.05, 0.06), Color(1.0, 0.9, 0.7))
	if name_ != "":
		var fs := int(clampf(130.0, 60.0, (w - 1.0) / maxf(1.0, name_.length()) * 255.0))
		say(name_.to_upper(), Vector3(0, 3.72, 0.04), fs, Color(1.0, 0.95, 0.85), 0.0, 0.0062, 85.0)
	for s in [-1.0, 1.0]:
		var gw := hw - door * 0.5 - 0.3
		pane(Vector3(s * (door * 0.5 + 0.15 + gw * 0.5), 1.62, -0.08), Vector3(gw, 2.7, 0.05), true)
		box(Vector3(s * (door * 0.5 + 0.08), 1.48, -0.08), Vector3(0.14, 2.96, 0.2), tint.darkened(0.45), true)
		box(Vector3(s * (hw - 0.1), H * 0.5, -0.06), Vector3(0.26, H, 0.3), tint.darkened(0.4))
		box(Vector3(s * (door * 0.5 + 0.15 + gw * 0.5), 0.14, -0.08), Vector3(gw, 0.28, 0.14), tint.darkened(0.45))
	# light
	for z in [-d * 0.28, -d * 0.7]:
		for i in maxi(1, int(w / 6.0)):
			var x := (i - (maxi(1, int(w / 6.0)) - 1) * 0.5) * 6.0
			glow(Vector3(x, H - 0.05, z), Vector3(2.4, 0.05, 0.22), Color(1.0, 0.97, 0.9) if kind != "arcade" else Color(0.6, 0.3, 1.0))
	_spots.append(_f * Vector3(0, 3.6, -d * 0.45))


## the counter with its till, and the one behind it
func _counter(sh: Dictionary, tint: Color, wide := 3.4) -> void:
	var x := _counter_x(sh)
	var z := -float(sh.d) + 2.5
	box(Vector3(x, 0.5, z), Vector3(wide, 1.0, 0.7), tint.lerp(Color(0.3, 0.2, 0.14), 0.35), true)
	box(Vector3(x, 1.03, z), Vector3(wide + 0.12, 0.06, 0.82), Color(0.94, 0.92, 0.88))
	glow(Vector3(x, 0.12, z + 0.36), Vector3(wide - 0.1, 0.04, 0.03), Color(1.0, 0.8, 0.5))
	box(Vector3(x - wide * 0.3, 1.16, z), Vector3(0.38, 0.2, 0.36), Color(0.12, 0.12, 0.14))                 # till
	box(Vector3(x - wide * 0.3, 1.38, z - 0.02), Vector3(0.36, 0.24, 0.04), Color(0.1, 0.1, 0.12))
	glow(Vector3(x - wide * 0.3, 1.38, z - 0.045), Vector3(0.31, 0.19, 0.01), Color(0.5, 0.85, 1.0))
	box(Vector3(x + wide * 0.32, 1.12, z + 0.05), Vector3(0.28, 0.12, 0.2), Color(0.9, 0.75, 0.35))
	box(Vector3(x, 2.6, -float(sh.d) + 0.2), Vector3(wide + 0.4, 1.3, 0.08), tint.darkened(0.35))
	say(String(sh.name), Vector3(x, 2.6, -float(sh.d) + 0.26), 64, Color(1.0, 0.88, 0.6), 0.0, minf(0.005, (wide + 0.1) / (String(sh.name).length() * 40.0)), 30.0)
	_keeper(sh, Vector3(x + 0.35, 0, z - 0.95), String(sh.kind), tint)


func _keeper(sh: Dictionary, at: Vector3, kind: String, tint: Color, n := -1, title := "") -> void:
	at.y += 0.42                                                          # a step behind the counter: we are small
	box(at - Vector3(0, 0.21, 0.05), Vector3(1.5, 0.42, 0.8), Color(0.36, 0.26, 0.19), true)
	var i: int = int(sh.n) if n < 0 else n
	main.keepers.post({"id": "%s/%d" % [sh.id, i], "who": PEOPLE[i % PEOPLE.size()], "name": FIRST[i % FIRST.size()], "role": title if title != "" else String(sh.name), "at": _f * at, "yaw": _f.basis.get_euler().y + PI,
		"hello": HELLO.get(kind, ["Welcome to Riverdale Mall!"]), "thanks": THANKS, "col": tint})


# ---- furniture for goods
func _shelf(x: float, z: float, yaw: float, w: float, goods: Callable, rows := 4, col := Color(0.86, 0.84, 0.8)) -> void:     # against a wall, open to its front
	var b := Basis(Vector3.UP, yaw)
	var o := Vector3(x, 0, z)
	_b.append([Transform3D(b * Basis.from_scale(Vector3(w, 2.3, 0.04)), o + b * Vector3(0, 1.15, -0.2)), col.darkened(0.15)])
	_solid.append([o + Vector3(0, 1.15, 0), Vector3(w, 2.3, 0.44), yaw])
	for s in [-1.0, 1.0]:
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.04, 2.3, 0.42)), o + b * Vector3(s * w * 0.5, 1.15, 0)), col])
	for r in rows:
		var y := 0.18 + r * (2.0 / rows)
		_b.append([Transform3D(b * Basis.from_scale(Vector3(w, 0.035, 0.42)), o + b * Vector3(0, y, 0)), col])
		goods.call(o, b, y + 0.02, w - 0.12, 2.0 / rows - 0.08)


func _boxes_on(o: Vector3, b: Basis, y: float, w: float, h: float, cols: Array, step := 0.2, deep := 0.24) -> void:      # packets in a row
	var n := int(w / step)
	var c: Color = cols[_rng.randi() % cols.size()]
	for i in n:
		if i % 5 == 0:
			c = cols[_rng.randi() % cols.size()]
		var k := h * _rng.randf_range(0.62, 0.86)
		_b.append([Transform3D(b * Basis.from_scale(Vector3(step * 0.82, k, deep)), o + b * Vector3(-w * 0.5 + step * (i + 0.5), y + k * 0.5, 0.03)), c.lightened(_rng.randf() * 0.12)])


func _bottles_on(o: Vector3, b: Basis, y: float, w: float, h: float, cols: Array, step := 0.15) -> void:
	var c: Color = cols[0]
	for i in int(w / step):
		if i % 6 == 0:
			c = cols[_rng.randi() % cols.size()]
		var p := o + b * Vector3(-w * 0.5 + step * (i + 0.5), y + h * 0.34, 0.05)
		tube(p, step * 0.36, h * 0.68, c)
		tube(p + Vector3(0, h * 0.42, 0), step * 0.15, h * 0.16, Color(0.95, 0.95, 0.95))


func _rail(x: float, z: float, yaw: float, w: float, cols: Array) -> void:                       # clothes on a rail
	var b := Basis(Vector3.UP, yaw)
	var o := Vector3(x, 0, z)
	for s in [-1.0, 1.0]:
		tube(o + b * Vector3(s * w * 0.5, 0.75, 0), 0.02, 1.5, Color(0.75, 0.75, 0.78))
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.05, 0.03, 0.5)), o + b * Vector3(s * w * 0.5, 0.015, 0)), Color(0.3, 0.3, 0.33)])
	tube(o + Vector3(0, 1.5, 0), 0.018, w, Color(0.75, 0.75, 0.78), b * Basis(Vector3.BACK, PI * 0.5))
	var n := int(w / 0.13)
	var c: Color = cols[0]
	for i in n:
		if i % 3 == 0:
			c = cols[_rng.randi() % cols.size()]
		var l := _rng.randf_range(0.62, 0.95)
		var p := b * Vector3(-w * 0.5 + 0.13 * (i + 0.5), 0, 0)
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.05, l, 0.44)), o + p + Vector3(0, 1.42 - l * 0.5, 0)), c])
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.045, 0.2, 0.62)), o + p + Vector3(0, 1.32, 0)), c.darkened(0.08)])
	_solid.append([o + Vector3(0, 0.75, 0), Vector3(w, 1.5, 0.5), yaw])


func _dummy(x: float, z: float, yaw: float, a: Color, bcol: Color) -> void:                      # a penguin-shaped mannequin
	var o := Vector3(x, 0, z)
	var skin := Color(0.88, 0.85, 0.8)
	tube(o + Vector3(0, 0.03, 0), 0.3, 0.06, Color(0.25, 0.25, 0.28))
	ball(o + Vector3(0, 0.58, 0), 0.36, bcol, Vector3(0.92, 1.0, 0.85))
	ball(o + Vector3(0, 0.82, 0), 0.33, a, Vector3(0.95, 1.0, 0.85))
	ball(o + Vector3(0, 1.28, 0), 0.24, skin)
	var b := Basis(Vector3.UP, yaw)
	for s in [-1.0, 1.0]:
		ball(o + b * Vector3(s * 0.35, 0.78, 0), 0.2, a, Vector3(0.35, 1.0, 0.6))
	_solid.append([o + Vector3(0, 0.8, 0), Vector3(0.6, 1.6, 0.6), 0.0])


func _table(x: float, z: float, w: float, d: float, top := Color(0.75, 0.6, 0.42), h := 0.85) -> void:
	box(Vector3(x, h, z), Vector3(w, 0.06, d), top)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(x + sx * (w * 0.5 - 0.06), h * 0.5, z + sz * (d * 0.5 - 0.06)), Vector3(0.06, h, 0.06), top.darkened(0.4))
	_solid.append([Vector3(x, h * 0.5, z), Vector3(w, h, d), 0.0])


func _mirror(x: float, z: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	_b.append([Transform3D(b * Basis.from_scale(Vector3(0.9, 2.1, 0.05)), Vector3(x, 1.15, z)), Color(0.75, 0.6, 0.35)])
	_g.append([Transform3D(b * Basis.from_scale(Vector3(0.78, 1.96, 0.02)), Vector3(x, 1.15, z) + b * Vector3(0, 0, 0.03)), Color(0.72, 0.80, 0.86)])


# ---- the shops
const CLOTH := [Color("c23b4b"), Color("2f5d8c"), Color("e3b23c"), Color("3f7d58"), Color("8a4f9e"), Color("e8e2d6"), Color("23262f"), Color("d9774a"), Color("6fb1c7")]
const PACK := [Color("d8392b"), Color("2467b3"), Color("f0b323"), Color("3a9a4b"), Color("f4efe2"), Color("7b3fa0"), Color("e8702a"), Color("1c1c22")]


func _supermarket(w: float, d: float) -> void:
	var hw := w * 0.5
	for i in 5:                                                          # aisles, front to back
		var x := -hw + 3.0 + i * 2.9
		for s in [-1.0, 1.0]:
			_shelf(x + s * 0.24, -d * 0.42, s * PI * 0.5, 4.4, func(o, b, y, ww, h):
				if (i + int(y * 3.0)) % 3 == 0:
					_bottles_on(o, b, y, ww, h, PACK)
				else:
					_boxes_on(o, b, y, ww, h, PACK))
		say(["BREAD", "DRINKS", "MEALIE MEAL", "SWEETS", "HOME"][i], Vector3(x, 3.0, -d * 0.42 + 2.3), 60, Color(1, 1, 1), 0.0, 0.0045, 26.0)
		box(Vector3(x, 3.0, -d * 0.42 + 2.27), Vector3(1.7, 0.42, 0.04), Color("2f8f4e"))
	for i in 3:                                                          # fridges on the back wall
		var x := -hw + 2.4 + i * 3.1
		box(Vector3(x, 1.15, -d + 0.55), Vector3(2.9, 2.3, 0.75), Color(0.9, 0.92, 0.94), true)
		glow(Vector3(x, 1.2, -d + 0.935), Vector3(2.7, 1.95, 0.01), Color(0.70, 0.86, 0.95))
		for r in 4:
			_bottles_on(Vector3(x, 0, -d + 0.93), Basis(), 0.3 + r * 0.48, 2.6, 0.4, [Color("f4f4f4"), Color("c8102e"), Color("1f7a3a"), Color("f2a900"), Color("3a7fc1")], 0.17)
	for i in 3:                                                          # fruit by the door
		var x := -hw + 2.2 + i * 1.7
		_table(x, -1.5, 1.5, 1.0, Color(0.45, 0.32, 0.2), 0.7)
		for k in 26:
			ball(Vector3(x + _rng.randf_range(-0.62, 0.62), 0.8 + _rng.randf() * 0.12, -1.5 + _rng.randf_range(-0.38, 0.38)), 0.075, [Color("f0a020"), Color("c8342c"), Color("7fb53a")][i])
	for i in 4:                                                          # trolleys
		var z := -1.2 - i * 0.42
		for q in [[Vector3(hw - 1.0, 0.72, z), Vector3(0.55, 0.04, 0.8)], [Vector3(hw - 1.28, 0.85, z), Vector3(0.03, 0.3, 0.8)], [Vector3(hw - 0.72, 0.85, z), Vector3(0.03, 0.3, 0.8)], [Vector3(hw - 1.0, 0.95, z + 0.45), Vector3(0.6, 0.05, 0.05)]]:
			box(q[0], q[1], Color(0.7, 0.72, 0.75))
	_solid.append([Vector3(hw - 1.0, 0.5, -1.8), Vector3(0.6, 1.0, 2.2), 0.0])


func _menu(x: float, z: float, lines: String, tint: Color, yaw := 0.0) -> void:
	box(Vector3(x, 2.75, z), Vector3(2.3, 1.2, 0.08), Color(0.1, 0.09, 0.09), false, yaw)
	say(lines, Vector3(x, 2.75, z + 0.05), 40, tint.lightened(0.6), yaw, 0.0042, 22.0)


func _seat_set(x: float, z: float, col: Color) -> void:                                          # a round table with two chairs
	tube(Vector3(x, 0.74, z), 0.42, 0.05, Color(0.9, 0.86, 0.8))
	tube(Vector3(x, 0.37, z), 0.04, 0.72, Color(0.25, 0.25, 0.27))
	tube(Vector3(x, 0.02, z), 0.26, 0.04, Color(0.25, 0.25, 0.27))
	for s in [-1.0, 1.0]:
		box(Vector3(x + s * 0.8, 0.45, z), Vector3(0.44, 0.07, 0.44), col)
		box(Vector3(x + s * 1.0, 0.75, z), Vector3(0.05, 0.6, 0.42), col)
		for q in [Vector2(-0.18, -0.18), Vector2(0.18, -0.18), Vector2(-0.18, 0.18), Vector2(0.18, 0.18)]:
			box(Vector3(x + s * 0.8 + q.x, 0.21, z + q.y), Vector3(0.04, 0.42, 0.04), Color(0.2, 0.18, 0.17))
		_solid.append([Vector3(x + s * 0.85, 0.5, z), Vector3(0.5, 1.0, 0.44), 0.0])
	_solid.append([Vector3(x, 0.4, z), Vector3(0.7, 0.8, 0.7), 0.0])


func _burgers(w: float, d: float) -> void:
	var hw := w * 0.5
	var x0 := hw - 3.0
	for i in 2:
		_menu(x0 - 3.6 - i * 2.5, -d + 0.2, ["BURGER  K35\nCHIPS  K18\nCOLA  K10", "FAMILY BOX\nask for the\nbig one"][i], Color("ffcc33"))
	box(Vector3(x0 - 4.6, 0.5, -d + 2.5), Vector3(5.4, 1.0, 0.7), Color("8f2f22"), true)                    # the long counter goes on
	box(Vector3(x0 - 4.6, 1.03, -d + 2.5), Vector3(5.5, 0.06, 0.8), Color(0.92, 0.9, 0.86))
	for i in 5:
		var x := x0 - 2.6 - i * 0.9
		tube(Vector3(x, 1.1, -d + 2.5), 0.17, 0.05, Color("b3202a"))
		ball(Vector3(x, 1.2, -d + 2.5), 0.1, Color("d99a4e"), Vector3(1.0, 0.75, 1.0))
	for i in int((w - 2.0) / 3.2):
		for z in [-1.6, -3.7]:
			_seat_set(-hw + 2.0 + i * 3.2, z, Color("c8452f"))


func _cafe(w: float, d: float) -> void:
	var hw := w * 0.5
	var x0 := hw - 3.0
	_menu(x0 - 3.4, -d + 0.2, "COFFEE  K18\nHOT CHOCOLATE\nROOIBOS\nSAMOSA  K8", Color("e8c67a"))
	box(Vector3(x0 - 3.6, 0.55, -d + 2.5), Vector3(3.6, 1.1, 0.75), Color(0.35, 0.24, 0.17), true)            # cakes under glass
	pane(Vector3(x0 - 3.6, 1.38, -d + 2.5), Vector3(3.5, 0.55, 0.7))
	for i in 9:
		var x := x0 - 5.2 + i * 0.4
		tube(Vector3(x, 1.18, -d + 2.5 + 0.12 * (i % 2)), 0.13, 0.12, [Color("e9c9a0"), Color("7a3f2a"), Color("e8a7b5")][i % 3])
		ball(Vector3(x, 1.28, -d + 2.5 + 0.12 * (i % 2)), 0.05, Color("c21f35"))
	box(Vector3(x0 + 0.5, 1.32, -d + 0.65), Vector3(0.9, 0.55, 0.5), Color(0.72, 0.74, 0.77))                  # the machine, on the back bench
	box(Vector3(x0 + 0.5, 0.5, -d + 0.55), Vector3(2.4, 1.0, 0.6), Color(0.3, 0.2, 0.15), true)
	for i in 6:
		tube(Vector3(x0 - 0.5 + i * 0.13, 1.06, -d + 0.6), 0.05, 0.1, Color(0.96, 0.95, 0.92))
	for i in int((w - 2.0) / 3.0):
		for z in [-1.5, -3.6]:
			_seat_set(-hw + 1.9 + i * 3.0, z, Color(0.55, 0.36, 0.22))
	for s in [-1.0, 1.0]:
		tube(Vector3(s * (hw - 0.7), 0.3, -0.7), 0.24, 0.6, Color(0.9, 0.88, 0.84))
		for k in 7:
			ball(Vector3(s * (hw - 0.7) + _rng.randf_range(-0.2, 0.2), 0.85 + _rng.randf() * 0.5, -0.7 + _rng.randf_range(-0.2, 0.2)), 0.2, Color(0.22, 0.45, 0.25).lightened(_rng.randf() * 0.15))


func _jeweller(w: float, d: float) -> void:
	var hw := w * 0.5
	var gold := [Color(1.0, 0.78, 0.3), Color(0.9, 0.9, 0.95), Color(0.95, 0.6, 0.5)]
	for i in 3:                                                          # glass cases down the middle
		var x := -hw + 2.6 + i * 3.0
		for z in [-2.2, -5.0]:
			box(Vector3(x, 0.45, z), Vector3(1.9, 0.9, 0.8), Color(0.13, 0.11, 0.2), true)
			box(Vector3(x, 0.92, z), Vector3(1.8, 0.03, 0.72), Color(0.5, 0.12, 0.22))
			pane(Vector3(x, 1.13, z), Vector3(1.85, 0.4, 0.76))
			glow(Vector3(x, 1.32, z), Vector3(1.8, 0.02, 0.04), Color(1.0, 0.95, 0.85))
			for k in 12:
				var p := Vector3(x - 0.78 + 0.142 * k, 0.99, z + _rng.randf_range(-0.22, 0.22))
				tube(p, 0.045, 0.03, gold[k % 3])
				ball(p + Vector3(0, 0.035, 0), 0.022, [Color(0.5, 0.9, 1.0), Color(1.0, 0.3, 0.4), Color(0.4, 1.0, 0.6)][_rng.randi() % 3])
	for i in 4:                                                          # lit niches in the wall
		var x := -hw + 1.6 + i * 1.8
		if x > hw - 5.5:
			break
		box(Vector3(x, 1.7, -d + 0.22), Vector3(1.3, 1.5, 0.12), Color(0.08, 0.07, 0.13))
		glow(Vector3(x, 2.4, -d + 0.3), Vector3(1.1, 0.03, 0.04), Color(1.0, 0.9, 0.7))
		tube(Vector3(x, 1.35, -d + 0.4), 0.11, 0.5, Color(0.2, 0.17, 0.3))
		ball(Vector3(x, 1.68, -d + 0.4), 0.13, Color(0.2, 0.17, 0.3))
		for k in 9:
			ball(Vector3(x + sin(k * 0.7 - 2.8) * 0.13, 1.42 + cos(k * 0.7 - 2.8) * 0.07, -d + 0.52), 0.022, gold[i % 3])


func _fashion(w: float, d: float) -> void:
	var hw := w * 0.5
	for i in int((w - 4.5) / 2.6):
		for z in [-2.4, -4.5]:
			_rail(-hw + 2.0 + i * 2.6, z, 0.0, 1.9, CLOTH)
	for z in [-3.0, -5.6]:                                               # folded shirts on the wall
		_shelf(-hw + 0.4, z, PI * 0.5, 2.2, func(o, b, y, ww, h):
			for k in int(ww / 0.42):
				var c: Color = CLOTH[_rng.randi() % CLOTH.size()]
				for j in 3:
					_b.append([Transform3D(b * Basis.from_scale(Vector3(0.34, 0.06, 0.3)), o + b * Vector3(-ww * 0.5 + 0.42 * (k + 0.5), y + 0.035 + j * 0.068, 0.02)), c.lightened(j * 0.06)]), 5, Color(0.82, 0.7, 0.55))
	for i in 2:                                                          # in the window
		for s in [-1.0, 1.0]:
			_dummy(s * (hw - 1.3 - i * 1.3), -0.85, 0.0, CLOTH[_rng.randi() % CLOTH.size()], CLOTH[_rng.randi() % CLOTH.size()])
	_mirror(hw - 0.25, -3.0, -PI * 0.5)
	for i in 2:                                                          # fitting rooms
		var x := -hw + 1.5 + i * 1.7
		box(Vector3(x, 1.15, -d + 0.95), Vector3(1.4, 2.2, 0.08), Color("7a2f45").lightened(0.08 * i))
		box(Vector3(x, 2.32, -d + 0.95), Vector3(1.6, 0.08, 0.1), Color(0.8, 0.65, 0.4))
		_solid.append([Vector3(x, 1.15, -d + 0.6), Vector3(1.6, 2.3, 0.8), 0.0])


func _shoe(o: Vector3, b: Basis, c: Color) -> void:
	for s in [-1.0, 1.0]:
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.09, 0.07, 0.26)), o + b * Vector3(s * 0.065, 0.045, 0)), c])
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.085, 0.09, 0.12)), o + b * Vector3(s * 0.065, 0.11, -0.06)), c.darkened(0.12)])
		_b.append([Transform3D(b * Basis.from_scale(Vector3(0.095, 0.02, 0.27)), o + b * Vector3(s * 0.065, 0.01, 0)), Color(0.95, 0.95, 0.95)])


func _shoe_shelf(x: float, z: float, yaw: float, w: float) -> void:
	_shelf(x, z, yaw, w, func(o, b, y, ww, _h):
		for k in int(ww / 0.38):
			_shoe(o + b * Vector3(-ww * 0.5 + 0.38 * (k + 0.5), y, 0.03), b, CLOTH[_rng.randi() % CLOTH.size()]), 6, Color(0.8, 0.66, 0.48))


func _shoes(w: float, d: float) -> void:
	var hw := w * 0.5
	for z in [-2.4, -5.0]:
		_shoe_shelf(-hw + 0.42, z, PI * 0.5, 2.3)
	_shoe_shelf(-hw + 2.6, -d + 0.45, 0.0, 3.2)
	_shoe_shelf(-hw + 6.0, -d + 0.45, 0.0, 3.0)
	for i in 3:
		_table(-hw + 3.2 + i * 2.6, -3.0, 1.8, 0.9, Color(0.9, 0.88, 0.84), 0.6)
		for k in 4:
			_shoe(Vector3(-hw + 2.55 + i * 2.6 + k * 0.43, 0.64, -3.0), Basis(), CLOTH[_rng.randi() % CLOTH.size()])
	box(Vector3(-0.5, 0.24, -5.0), Vector3(3.4, 0.46, 0.6), Color("d07a2c"), true)


func _teddy(o: Vector3, k: float, c: Color) -> void:
	ball(o + Vector3(0, 0.16, 0) * k, 0.15 * k, c)
	ball(o + Vector3(0, 0.38, 0) * k, 0.12 * k, c)
	ball(o + Vector3(0, 0.36, 0.1) * k, 0.05 * k, c.lightened(0.35))
	for s in [-1.0, 1.0]:
		ball(o + Vector3(s * 0.09, 0.48, 0) * k, 0.045 * k, c.darkened(0.1))
		ball(o + Vector3(s * 0.15, 0.2, 0.05) * k, 0.055 * k, c)
		ball(o + Vector3(s * 0.09, 0.05, 0.12) * k, 0.06 * k, c.darkened(0.08))
		ball(o + Vector3(s * 0.045, 0.41, 0.105) * k, 0.014 * k, Color(0.05, 0.05, 0.06))


func _toys(w: float, d: float, kids: bool) -> void:
	var hw := w * 0.5
	var fur := [Color("b07a4a"), Color("8a5a36"), Color("e6d3b3"), Color("e59ab0"), Color("8fb7d9")]
	for z in [-2.4, -5.0]:
		_shelf(-hw + 0.42, z, PI * 0.5, 2.3, func(o, b, y, ww, h):
			for k in int(ww / 0.4):
				_teddy(o + b * Vector3(-ww * 0.5 + 0.4 * (k + 0.5), y, 0.0), 0.62, fur[_rng.randi() % fur.size()]), 4, Color("f3d36b"))
	for i in 2:
		_shelf(-hw + 2.4 + i * 3.2, -d + 0.45, 0.0, 3.0, func(o, b, y, ww, h): _boxes_on(o, b, y, ww, h, PACK, 0.32), 4, Color("7cc4e0"))
	for i in 9:                                                          # a tower of big bricks
		box(Vector3(-hw + 3.0 + (i % 3) * 0.52 - int(i / 6) * 0.2, 0.25 + int(i / 3) * 0.5, -2.0 + (i % 2) * 0.05), Vector3(0.48, 0.48, 0.48), [Color("e0453a"), Color("2f7fd0"), Color("f2c12e"), Color("3fae5a")][i % 4], i < 3)
	_teddy(Vector3(hw - 1.8, 0.02, -1.2), 3.2, fur[0])                      # the big one in the window
	_solid.append([Vector3(hw - 1.8, 0.8, -1.2), Vector3(1.0, 1.6, 0.9), 0.0])
	_table(0.4, -4.0, 3.4, 1.7, Color("5aa469"), 0.55)                       # a play table with a little town
	for i in 7:
		box(Vector3(-1.0 + i * 0.46, 0.66, -4.35 + 0.25 * (i % 3)), Vector3(0.22, 0.16 + 0.08 * (i % 3), 0.2), [Color("e8e2d6"), Color("c85a45"), Color("e2b04a")][i % 3])
	for i in 6:
		var p := Vector3(-0.9 + i * 0.5, 0.62, -3.5)
		box(p, Vector3(0.26, 0.07, 0.13), CLOTH[i])
		box(p + Vector3(0, 0.06, 0), Vector3(0.13, 0.06, 0.11), Color(0.75, 0.88, 0.95))
	if kids:
		_rail(2.6, -6.3, 0.0, 1.8, [Color("f08aa5"), Color("7cc4e0"), Color("f3d36b"), Color("8fd19e")])


func _tech(w: float, d: float) -> void:
	var hw := w * 0.5
	for i in int((w - 5.0) / 3.4):
		for z in [-2.3, -4.8]:
			var x := -hw + 2.6 + i * 3.4
			_table(x, z, 2.4, 0.95, Color(0.86, 0.72, 0.52), 0.9)
			for k in 4:
				var p := Vector3(x - 0.85 + k * 0.57, 0.95, z)
				if (i + k) % 2 == 0:                                       # a laptop
					box(p, Vector3(0.36, 0.02, 0.25), Color(0.7, 0.72, 0.75))
					box(p + Vector3(0, 0.13, -0.13), Vector3(0.36, 0.25, 0.015), Color(0.15, 0.15, 0.17))
					glow(p + Vector3(0, 0.13, -0.12), Vector3(0.33, 0.21, 0.01), [Color(0.35, 0.7, 1.0), Color(0.95, 0.5, 0.35), Color(0.4, 0.9, 0.6)][_rng.randi() % 3])
				else:                                                      # a phone on its stand
					box(p + Vector3(0, 0.1, 0), Vector3(0.1, 0.19, 0.015), Color(0.08, 0.08, 0.1))
					glow(p + Vector3(0, 0.1, 0.01), Vector3(0.09, 0.17, 0.006), Color(0.55, 0.8, 1.0))
	for i in int((w - 6.5) / 2.7):                                        # televisions
		var x := -hw + 1.9 + i * 2.7
		box(Vector3(x, 1.95, -d + 0.22), Vector3(2.4, 1.38, 0.08), Color(0.05, 0.05, 0.06))
		var c: Color = [Color(0.15, 0.45, 0.8), Color(0.85, 0.45, 0.2), Color(0.2, 0.65, 0.4), Color(0.6, 0.3, 0.75)][i % 4]
		glow(Vector3(x, 1.95, -d + 0.265), Vector3(2.28, 1.26, 0.01), c)
		glow(Vector3(x - 0.3, 1.7, -d + 0.275), Vector3(1.4, 0.5, 0.01), c.lightened(0.3))
		glow(Vector3(x + 0.6, 2.25, -d + 0.275), Vector3(0.34, 0.34, 0.01), Color(1.0, 0.95, 0.75))
	for i in 5:                                                          # headphones on the wall
		var z := -1.6 - i * 0.95
		var b := Basis(Vector3.UP, PI * 0.5)
		for s in [-1.0, 1.0]:
			tube(Vector3(-hw + 0.3, 1.5, z + s * 0.09), 0.055, 0.05, CLOTH[i], b * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5))
		box(Vector3(-hw + 0.3, 1.62, z), Vector3(0.03, 0.03, 0.2), Color(0.1, 0.1, 0.12))
		glow(Vector3(-hw + 0.18, 1.9, z), Vector3(0.02, 0.03, 0.6), Color(0.4, 0.8, 1.0))


func _sports(w: float, d: float) -> void:
	var hw := w * 0.5
	for i in 5:                                                          # Chipolopolo colours
		_rail(-hw + 2.0 + i * 2.6, -2.5, 0.0, 1.9, [Color("1f8a44"), Color("e8702a"), Color("c8252c"), Color("1c1c22"), Color("f4f4f4")])
	for z in [-3.4]:
		_shoe_shelf(-hw + 0.42, z, PI * 0.5, 3.0)
	for q in [[-hw + 3.4, Color(0.95, 0.95, 0.95)], [-hw + 6.6, Color("e8822a")], [-hw + 9.8, Color("d8e04a")]]:      # cages with balls
		for s in [-1.0, 1.0]:
			box(Vector3(q[0] + s * 0.8, 0.5, -5.2), Vector3(0.04, 1.0, 1.2), Color(0.3, 0.32, 0.36))
		for s in [-1.0, 1.0]:
			box(Vector3(q[0], 0.95, -5.2 + s * 0.6), Vector3(1.6, 0.04, 0.04), Color(0.3, 0.32, 0.36))
			box(Vector3(q[0], 0.4, -5.2 + s * 0.6), Vector3(1.6, 0.04, 0.04), Color(0.3, 0.32, 0.36))
		_solid.append([Vector3(q[0], 0.5, -5.2), Vector3(1.6, 1.0, 1.2), 0.0])
		for k in 22:
			ball(Vector3(q[0] + _rng.randf_range(-0.62, 0.62), 0.14 + _rng.randf() * 0.72, -5.2 + _rng.randf_range(-0.42, 0.42)), 0.13, q[1].darkened(_rng.randf() * 0.1))
	for i in 4:                                                          # shirts on the back wall
		var x := -hw + 2.0 + i * 2.2
		var c: Color = [Color("1f8a44"), Color("e8702a"), Color("2f6fb0"), Color("c8252c")][i]
		box(Vector3(x, 2.4, -d + 0.22), Vector3(0.9, 1.0, 0.05), c)
		box(Vector3(x, 2.72, -d + 0.22), Vector3(1.45, 0.34, 0.05), c)
		say(["10", "7", "9", "1"][i], Vector3(x, 2.35, -d + 0.255), 90, Color(1, 1, 1), 0.0, 0.0055, 25.0)
	for s in [-1.0, 1.0]:
		_dummy(s * (hw - 1.5), -0.85, 0.0, Color("1f8a44") if s > 0 else Color("e8702a"), Color(0.95, 0.95, 0.95))


func _books(w: float, d: float) -> void:
	var hw := w * 0.5
	var row := func(o, b, y, ww, h):
		var x: float = -ww * 0.5
		while x < ww * 0.5 - 0.05:
			var t := _rng.randf_range(0.035, 0.075)
			var k: float = h * _rng.randf_range(0.6, 0.88)
			_b.append([Transform3D(b * Basis.from_scale(Vector3(t * 0.9, k, 0.24)), o + b * Vector3(x + t * 0.5, y + k * 0.5, 0.02)), (CLOTH[_rng.randi() % CLOTH.size()] as Color).darkened(_rng.randf() * 0.3)])
			x += t
	for i in 3:
		_shelf(-hw + 2.4 + i * 3.0, -d + 0.45, 0.0, 2.9, row, 5, Color(0.42, 0.28, 0.18))
	for z in [-2.2, -4.8]:
		_shelf(-hw + 0.42, z, PI * 0.5, 2.4, row, 5, Color(0.42, 0.28, 0.18))
	for i in 2:
		_shelf(-hw + 4.4 + i * 3.4, -3.6, PI * 0.5, 2.6, row, 5, Color(0.42, 0.28, 0.18))
		_shelf(-hw + 3.95 + i * 3.4, -3.6, -PI * 0.5, 2.6, row, 5, Color(0.42, 0.28, 0.18))
	_table(hw - 3.2, -2.4, 2.2, 1.1, Color(0.5, 0.34, 0.22), 0.75)            # the new ones, in piles
	for i in 12:
		for j in 1 + i % 3:
			box(Vector3(hw - 4.05 + (i % 6) * 0.34, 0.8 + j * 0.045, -2.65 + int(i / 6) * 0.45), Vector3(0.24, 0.04, 0.32), CLOTH[(i + j) % CLOTH.size()], false, 0.1 * (i % 3 - 1))
	kit("ottoman", Vector3(hw - 2.0, 0, -4.6))


func _home(w: float, d: float) -> void:
	var hw := w * 0.5
	kit("sofa_l", Vector3(-hw + 3.4, 0, -4.6), 0.0)
	kit("coffee_table_marble", Vector3(-hw + 3.6, 0, -2.6), 0.0)
	kit("dining_table", Vector3(-hw + 9.0, 0, -3.0), 0.0)
	for q in [[-0.8, -1.0, 0.0], [0.8, -1.0, 0.0], [-0.8, 1.0, 180.0], [0.8, 1.0, 180.0]]:
		kit("dining_chair", Vector3(-hw + 9.0 + q[0], 0, -3.0 + q[1]), q[2] + 180.0)
	kit("bed_king", Vector3(-hw + 9.2, 0, -d + 1.6), 180.0)
	kit("bookshelf", Vector3(-hw + 1.6, 0, -d + 0.45), 180.0)
	for i in 2:
		_shelf(hw - 0.42, -2.0 - i * 2.4, -PI * 0.5, 2.2, func(o, b, y, ww, h):
			for k in int(ww / 0.36):                                          # vases and candles
				var p: Vector3 = o + b * Vector3(-ww * 0.5 + 0.36 * (k + 0.5), y, 0.02)
				var c: Color = CLOTH[_rng.randi() % CLOTH.size()]
				if k % 2 == 0:
					ball(p + Vector3(0, 0.1, 0), 0.1, c)
					tube(p + Vector3(0, 0.23, 0), 0.04, 0.14, c)
				else:
					tube(p + Vector3(0, 0.08, 0), 0.05, 0.16, Color(0.95, 0.92, 0.85))
					_g.append([Transform3D(Basis.from_scale(Vector3(0.018, 0.04, 0.018)), p + Vector3(0, 0.19, 0)), Color(1.0, 0.75, 0.3)]), 4, Color(0.7, 0.56, 0.4))
	for x in [-hw + 6.0, -hw + 12.2]:
		tube(Vector3(x, 0.75, -1.3), 0.02, 1.5, Color(0.2, 0.2, 0.22))
		tube(Vector3(x, 0.02, -1.3), 0.16, 0.04, Color(0.2, 0.2, 0.22))
		_g.append([Transform3D(Basis.from_scale(Vector3(0.34, 0.3, 0.34)), Vector3(x, 1.6, -1.3)), Color(1.0, 0.88, 0.65)])


func _beauty(w: float, d: float) -> void:
	var hw := w * 0.5
	var pk := [Color("f2a7bd"), Color("b98be0"), Color("f6d9a0"), Color("8fd6c9"), Color("e85d75"), Color("f7f3ee")]
	for z in [-2.4, -5.0]:
		_shelf(-hw + 0.42, z, PI * 0.5, 2.3, func(o, b, y, ww, h): _bottles_on(o, b, y, ww, h * 0.75, pk, 0.13), 5, Color(0.96, 0.9, 0.92))
	_shelf(-hw + 2.6, -d + 0.45, 0.0, 3.0, func(o, b, y, ww, h): _bottles_on(o, b, y, ww, h * 0.75, pk, 0.13), 5, Color(0.96, 0.9, 0.92))
	for i in 3:                                                          # make-up tables with a lamp mirror
		var x := -hw + 3.4 + i * 2.7
		_table(x, -3.4, 1.7, 0.7, Color(0.97, 0.94, 0.93), 0.8)
		box(Vector3(x, 1.35, -3.68), Vector3(1.1, 0.95, 0.05), Color(0.95, 0.8, 0.84))
		_g.append([Transform3D(Basis.from_scale(Vector3(0.9, 0.75, 0.02)), Vector3(x, 1.35, -3.65)), Color(0.75, 0.82, 0.88)])
		for k in 5:
			for s in [-1.0, 1.0]:
				_g.append([Transform3D(Basis.from_scale(Vector3(0.06, 0.06, 0.04)), Vector3(x + s * 0.5, 1.0 + k * 0.17, -3.64)), Color(1.0, 0.95, 0.8)])
		for k in 8:
			tube(Vector3(x - 0.6 + k * 0.17, 0.9, -3.3), 0.035, 0.13, pk[k % pk.size()])
		kit("ottoman", Vector3(x, 0, -2.5), 0.0, Vector3(0.6, 0.9, 0.6))


func _arcade(w: float, d: float) -> void:
	var hw := w * 0.5
	var neon := [Color(1.0, 0.25, 0.6), Color(0.25, 0.8, 1.0), Color(0.6, 1.0, 0.3), Color(1.0, 0.75, 0.2), Color(0.7, 0.4, 1.0)]
	for i in 7:                                                          # cabinets along the back
		var x := -hw + 1.4 + i * 1.6
		var c: Color = neon[i % 5]
		box(Vector3(x, 0.95, -d + 0.75), Vector3(0.85, 1.9, 0.8), Color(0.10, 0.09, 0.14), true)
		box(Vector3(x, 0.98, -d + 1.25), Vector3(0.85, 0.1, 0.35), c.darkened(0.3))
		glow(Vector3(x, 1.38, -d + 1.16), Vector3(0.68, 0.55, 0.01), c.darkened(0.35))
		for k in 7:
			glow(Vector3(x + _rng.randf_range(-0.28, 0.28), 1.38 + _rng.randf_range(-0.22, 0.22), -d + 1.17), Vector3(0.06, 0.06, 0.01), neon[_rng.randi() % 5].lightened(0.3))
		glow(Vector3(x, 1.78, -d + 1.16), Vector3(0.8, 0.18, 0.02), c)
		for k in 3:
			ball(Vector3(x + 0.05 + k * 0.11, 1.05, -d + 1.28), 0.03, neon[(i + k) % 5])
	for i in 3:                                                          # claw machines with toys
		var x := -hw + 1.3
		var z := -1.7 - i * 1.6
		box(Vector3(x, 0.45, z), Vector3(1.1, 0.9, 1.1), neon[(i + 1) % 5].darkened(0.35), true)
		pane(Vector3(x, 1.45, z), Vector3(1.06, 1.1, 1.06), true)
		box(Vector3(x, 2.08, z), Vector3(1.12, 0.16, 1.12), neon[(i + 1) % 5].darkened(0.2))
		for k in 11:
			ball(Vector3(x + _rng.randf_range(-0.38, 0.38), 1.0 + _rng.randf() * 0.2, z + _rng.randf_range(-0.38, 0.38)), 0.13, neon[_rng.randi() % 5])
		tube(Vector3(x, 1.8, z), 0.02, 0.45, Color(0.8, 0.8, 0.85))
	box(Vector3(1.6, 0.42, -3.6), Vector3(2.7, 0.84, 1.4), Color(0.12, 0.25, 0.5), true)                      # air hockey
	box(Vector3(1.6, 0.86, -3.6), Vector3(2.5, 0.04, 1.2), Color(0.9, 0.95, 1.0))
	glow(Vector3(1.6, 0.885, -3.6), Vector3(0.04, 0.01, 1.2), Color(1.0, 0.3, 0.4))
	for s in [-1.0, 1.0]:
		tube(Vector3(1.6 + s * 0.9, 0.92, -3.6), 0.08, 0.06, Color(1.0, 0.3, 0.3))
	for s in [-1.0, 1.0]:
		glow(Vector3(s * (hw - 0.2), 2.6, -d * 0.5), Vector3(0.03, 0.06, d - 1.0), neon[0 if s < 0 else 1])


const STILLS := ["mansion", "bridge", "villa_white", "firepit", "lounge", "roof", "courtyard", "lodge"]
const FILM := [Color(0.95, 0.55, 0.25), Color(0.2, 0.5, 0.85), Color(0.25, 0.65, 0.4), Color(0.75, 0.3, 0.55), Color(0.95, 0.8, 0.35)]


## the foyer in front, the hall with the screen behind it
func _cinema(w: float, d: float) -> void:
	var hw := w * 0.5
	for i in 4:                                                          # posters by the door
		var x: float = -hw + 1.4 + (i if i < 2 else i + 4.6) * 1.75
		box(Vector3(x, 1.75, 0.03), Vector3(1.15, 1.7, 0.05), Color(0.8, 0.65, 0.35))
		glow(Vector3(x, 1.75, 0.06), Vector3(1.0, 1.55, 0.01), FILM[i].darkened(0.25))
		glow(Vector3(x, 1.45, 0.07), Vector3(0.6, 0.6, 0.01), FILM[(i + 2) % 5])
		say(["THE\nLAST\nKAPENTA", "PENGUINS\nIN\nPARIS", "KOPALA\nDRIFT", "MY\nBUNNY\nVALENTINE"][i], Vector3(x, 1.95, 0.085), 40, Color(1, 1, 1), 0.0, 0.0042, 24.0)
	# the screen on the left wall, seats looking at it
	box(Vector3(-hw + 0.25, 2.35, -d * 0.55), Vector3(0.1, 3.0, 6.4), Color(0.05, 0.05, 0.06))
	_reel = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(6.1, 2.75)
	_reel.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_reel.material_override = m
	_reel.position = Vector3(-hw + 0.32, 2.35, -d * 0.55)
	_reel.rotation.y = PI * 0.5
	_labels.append(_reel)
	_show_film()
	for r in 5:
		for i in 6:
			var x := -hw + 4.6 + r * 1.35
			var z := -d * 0.55 - 2.75 + i * 1.1 + 0.0
			var y := r * 0.12
			box(Vector3(x, 0.42 + y, z), Vector3(0.6, 0.14, 0.62), Color("8e1f2f"))
			box(Vector3(x + 0.32, 0.8 + y, z), Vector3(0.12, 0.8, 0.62), Color("a32638"))
			box(Vector3(x, 0.55 + y, z + 0.36), Vector3(0.55, 0.08, 0.08), Color(0.12, 0.1, 0.12))
			_solid.append([Vector3(x + 0.1, 0.5 + y, z), Vector3(0.7, 1.0, 0.66), 0.0])
		box(Vector3(-hw + 4.75 + r * 1.35, 0.06 + r * 0.06, -d * 0.55), Vector3(1.35, 0.024 + r * 0.12, 6.9), Color(0.14, 0.08, 0.1))


func _show_film() -> void:
	var m := _reel.material_override as StandardMaterial3D                  # stills from the towers and villas of this same world
	m.albedo_texture = load("res://tower/gallery/%s.jpg" % STILLS[_reel_i % STILLS.size()])


func _ticket(sh: Dictionary, tint: Color) -> void:
	var hw := float(sh.w) * 0.5
	var x := hw - 3.2
	var z := -2.6
	box(Vector3(x, 0.5, z), Vector3(3.6, 1.0, 0.7), Color("7a1f2d"), true)
	box(Vector3(x, 1.03, z), Vector3(3.7, 0.06, 0.8), Color(0.9, 0.75, 0.4))
	box(Vector3(x + 1.2, 1.45, z), Vector3(0.75, 0.8, 0.6), Color(0.85, 0.15, 0.18))                          # popcorn
	pane(Vector3(x + 1.2, 1.5, z + 0.02), Vector3(0.7, 0.6, 0.6))
	for k in 34:
		ball(Vector3(x + 1.2 + _rng.randf_range(-0.28, 0.28), 1.86 + _rng.randf() * 0.08, z + _rng.randf_range(-0.22, 0.22)), 0.045, Color(1.0, 0.95, 0.75))
	say("TICKETS AND POPCORN", Vector3(x, 0.6, z + 0.37), 44, Color(1.0, 0.88, 0.5), 0.0, 0.0045, 24.0)
	_keeper(sh, Vector3(x - 0.3, 0, z - 0.95), "cinema", tint, -1, "Kopala Cinema")
	main.keepers.posts[-1].hello = ["Next film starts when you sit down. We are flexible.", "Popcorn? The film is better with popcorn. So is life."]


## the food court: four kitchens along the wall, tables in front
func _court(sh: Dictionary) -> void:
	var w: float = sh.w
	var d: float = sh.d
	box(Vector3(0, 0.012, -d * 0.5), Vector3(w, 0.024, d), Color(0.72, 0.62, 0.5))
	for i in 4:
		var x := -23.0 + i * 15.3
		var c: Color = COURT[i][2]
		box(Vector3(x, H * 0.5, -d + 0.1), Vector3(9.5, H, 0.16), c.darkened(0.45), true)
		for s in [-1.0, 1.0]:
			box(Vector3(x + s * 4.75, H * 0.5, -d + 1.6), Vector3(0.16, H, 3.2), c.darkened(0.3), true)
		box(Vector3(x, 3.55, -d + 2.9), Vector3(9.5, 1.0, 0.3), c)
		say(COURT[i][0], Vector3(x, 3.55, -d + 3.07), 120, Color(1.0, 0.95, 0.85), 0.0, 0.0065, 80.0)
		box(Vector3(x, 0.52, -d + 2.7), Vector3(8.6, 1.04, 0.7), c.lerp(Color(0.25, 0.17, 0.12), 0.5), true)
		box(Vector3(x, 1.07, -d + 2.7), Vector3(8.8, 0.06, 0.82), Color(0.93, 0.91, 0.87))
		_menu(x - 2.6, -d + 0.2, ["NSHIMA AND CHICKEN\nBREAM\nIFISASHI", "CHIPS  K18\nBURGER  K35", "MANGO JUICE\nMUNKOYO\nMAHEU", "COFFEE\nSAMOSA\nCAKE"][i], c)
		for k in 7:                                                        # food on the counter
			var p := Vector3(x + 0.6 + k * 0.5, 1.12, -d + 2.7)
			if i == 2:
				tube(p + Vector3(0, 0.1, 0), 0.06, 0.24, [Color("f2a01e"), Color("d9364f"), Color("f4ecd8")][k % 3])
			else:
				tube(p, 0.17, 0.03, Color(0.96, 0.95, 0.93))
				ball(p + Vector3(-0.04, 0.05, 0), 0.08, [Color("f7f3e6"), Color("e0b04a"), Color.WHITE, Color("7a4030")][i], Vector3(1, 0.7, 1))
				ball(p + Vector3(0.07, 0.045, 0.03), 0.05, [Color("9a5a2a"), Color("9a4a26"), Color.WHITE, Color("e8a7b5")][i])
		box(Vector3(x, 0.95, -d + 0.55), Vector3(5.0, 1.9, 0.7), Color(0.72, 0.74, 0.77), true)
		glow(Vector3(x, 3.02, -d + 2.75), Vector3(9.0, 0.05, 0.1), Color(1.0, 0.85, 0.6))
		_keeper(sh, Vector3(x, 0, -d + 1.7), "court", c, int(sh.n) + 4 + i, String(COURT[i][0]).capitalize())
		main.keepers.posts[-1].hello = [["Nshima is ready! Wash your hands, we eat properly here.", "You look like somebody who needs ifisashi."], ["Chips! Hot chips! Hotter than gossip!", "Extra salt? Extra extra salt?"],
			["Munkoyo is cold, the mango is sweet, life is good.", "One maheu and you can skip lunch. Don't tell the others."], ["Cake first. Everything else can wait.", "The samosas come out in one minute. They came out."]][i]
		_spots.append(_f * Vector3(x, 3.6, -d + 5.0))
	for i in 13:
		for z in [-1.0, -3.4]:
			var x := -28.5 + i * 4.75
			_seat_set(x, z - (0.6 if i % 2 else 0.0), [Color("b5522d"), Color("c79a26"), Color("3f8f52"), Color("7a4d68")][i % 4])


func _motors(sh: Dictionary) -> void:
	var w: float = sh.w
	var d: float = sh.d
	box(Vector3(0, 0.012, -d * 0.5), Vector3(w, 0.024, d), Color(0.2, 0.21, 0.24))
	box(Vector3(0, H * 0.5, -d + 0.1), Vector3(w, H, 0.16), Color(0.12, 0.14, 0.18), true)
	box(Vector3(0, 3.8, -d + 0.4), Vector3(16.0, 1.2, 0.3), Color("a8202c"))
	say("KOPALA MOTORS", Vector3(0, 3.8, -d + 0.57), 170, Color(1, 1, 1), 0.0, 0.0065, 90.0)
	var cars: Array = main.traffic._models.keys().filter(func(k): return k not in ["Cop", "Taxi"]) if main.traffic else []
	var paint := [Color("b3202a"), Color("1d3f7a"), Color("e8e6e0")]
	for i in mini(3, cars.size()):
		var x := -12.5 + i * 12.5
		tube(Vector3(x, 0.09, -4.6), 3.3, 0.18, Color(0.85, 0.86, 0.88))
		glow(Vector3(x, 4.5, -4.6), Vector3(4.0, 0.05, 0.3), Color(1.0, 0.98, 0.94))
		_solid.append([Vector3(x, 0.8, -4.6), Vector3(4.4, 1.6, 2.0), 0.35])
		var car: Node3D = main.traffic._make_car(cars[(i * 3) % cars.size()], paint[i])
		car.position = Vector3(x, 0.18, -4.6)
		car.rotation.y = 0.35 + PI * 0.5
		_labels.append(car)
		_spots.append(_f * Vector3(x, 3.6, -3.2))
	box(Vector3(17.0, 0.4, -3.0), Vector3(2.2, 0.8, 0.9), Color(0.85, 0.86, 0.88), true)
	_keeper(sh, Vector3(17.0, 0, -4.0), "motors", Color("a8202c"), -1, "Kopala Motors")
	main.keepers.posts[-1].hello = ["Sit in it! Not that one. Or that one.", "Zero to a hundred, if the road has no goats.", "Not for sale yet. Look, dream, come back in January."]


## the market square had nothing on it: a stall for every seller (keepers.gd says where they stand)
func _stalls() -> void:
	_market = Node3D.new()
	_market.name = "MarketStalls"
	add_child(_market)
	var i := 0
	for q in main.keepers.market:
		_begin({"id": "stall%d" % i, "out": Vector3(0, 0, 1), "at": Vector3.ZERO})
		_f = Transform3D(Basis(Vector3.UP, float(q[1]) + PI), q[0])              # the seller at 0, the buyer at +z
		var c: Color = [Color("d8392b"), Color("2f8f4e"), Color("e0a52e"), Color("2467b3"), Color("8a4f9e")][i % 5]
		var wood := Color(0.46, 0.32, 0.2)
		box(Vector3(0, 0.75, 1.0), Vector3(2.7, 0.07, 1.1), wood)
		box(Vector3(0, 0.38, 1.45), Vector3(2.6, 0.7, 0.04), wood.lightened(0.12))
		_solid.append([Vector3(0, 0.4, 1.0), Vector3(2.7, 0.8, 1.1), 0.0])
		for sx in [-1.0, 1.0]:
			for z in [-0.6, 1.6]:
				tube(Vector3(sx * 1.4, 1.25, z), 0.035, 2.5, wood.darkened(0.2))
		for k in 10:                                                       # striped roof
			_b.append([Transform3D(Basis(Vector3.RIGHT, 0.16) * Basis.from_scale(Vector3(0.31, 0.04, 2.7)), Vector3(-1.4 + 0.311 * k, 2.55, 0.55)), c if k % 2 == 0 else Color(0.96, 0.94, 0.88)])
			box(Vector3(-1.4 + 0.311 * k, 2.24, 1.88), Vector3(0.31, 0.24, 0.03), c if k % 2 == 0 else Color(0.96, 0.94, 0.88))
		for b in 4:                                                        # four baskets
			var x := -0.99 + b * 0.66
			tube(Vector3(x, 0.84, 1.0), 0.29, 0.12, Color(0.72, 0.54, 0.32))
			var g: Color = [[Color("f2a01e"), Color("f0c22e"), Color("8fbf3a"), Color("d9562e")], [Color("f0d264"), Color("e8e0c0"), Color("f0d264"), Color("8a5a36")], [Color("d9302a"), Color("7a2f7a"), Color("d9302a"), Color("3f8f3a")],
				[Color("c4884a"), Color("a86a38"), Color("e0c090"), Color("c4884a")], [Color("3f8f3a"), Color("5fae48"), Color("e8702a"), Color("2f7a35")]][i % 5][b]
			for k in 13:
				ball(Vector3(x + _rng.randf_range(-0.19, 0.19), 0.92 + _rng.randf() * 0.12, 1.0 + _rng.randf_range(-0.19, 0.19)), 0.075, g.lightened(_rng.randf() * 0.12), Vector3(1.6, 0.8, 0.8) if i % 5 == 1 else Vector3.ONE)
		say(["MANGOES", "FRESH MAIZE", "TOMATOES", "GROUNDNUTS", "VEGETABLES"][i % 5], Vector3(0, 0.45, 1.475), 60, Color(1.0, 0.95, 0.82), 0.0, 0.005, 40.0)
		_finish({"id": "stall%d" % i}, _market)
		i += 1


# ------------------------------------------------------------------ what is not a shop: rails, escalators, the middle of the ground floor
func _floors() -> void:
	_begin({"id": "mall:floors", "out": Vector3(0, 0, 1), "at": Vector3.ZERO})
	_f = Transform3D()
	for i in [1, 2]:                                                     # glass rails round the holes in the floor
		var y: float = FY[i]
		_ring(Rect2(8.0, 31.0, 22.0, 28.5), y, [])
		var ex := 6.0 if i == 1 else 18.0
		for z in [19.0, 67.0]:
			_ring(Rect2(ex - 0.2, z, 9.4, 4.0), y, ["+x"])                      # open where the escalator arrives
	for z in [21.0, 69.0]:                                               # the mall's escalators are solid already, two lanes each; now they run
		for q in [[6.0, 14.7, 0], [18.0, 26.9, 1]]:
			for s in [1.0, -1.0]:
				_rides.append([q[0], q[1], FY[q[2]], z + 0.8 * s, s])
				glow(Vector3(q[0] - 0.35 if s > 0 else q[1] + 0.5, FY[q[2] + (0 if s > 0 else 1)] + 0.02, z + 0.8 * s), Vector3(0.5, 0.01, 0.9), Color(0.3, 1.0, 0.5))
				glow(Vector3(q[1] + 0.5 if s > 0 else q[0] - 0.35, FY[q[2] + (1 if s > 0 else 0)] + 0.02, z + 0.8 * s), Vector3(0.5, 0.01, 0.9), Color(1.0, 0.3, 0.25))
	# the atrium on the ground floor: information, seats, plants
	var y0: float = FY[0]
	tube(Vector3(5.4, y0 + 0.5, 45), 2.0, 1.0, Color("24476b"))
	tube(Vector3(5.4, y0 + 1.03, 45), 2.15, 0.06, Color(0.94, 0.92, 0.88))
	tube(Vector3(5.4, y0 + 0.6, 45), 1.3, 1.21, Color(0.3, 0.32, 0.36))
	_solid.append([Vector3(5.4, y0 + 0.5, 45), Vector3(3.4, 1.0, 3.4), 0.0])
	tube(Vector3(5.4, y0 + 3.1, 45), 1.7, 0.5, Color("24476b"))
	for s in [0.0, PI * 0.5, PI, -PI * 0.5]:
		say("INFORMATION", Vector3(5.4, y0 + 3.1, 45) + Vector3(sin(s), 0, cos(s)) * 1.72, 70, Color(1.0, 0.92, 0.7), s, 0.0052, 50.0)
	for a in 4:
		tube(Vector3(5.4 + cos(a * PI * 0.5 + 0.78) * 1.5, y0 + 1.9, 45 + sin(a * PI * 0.5 + 0.78) * 1.5), 0.04, 1.9, Color(0.75, 0.62, 0.35))
	main.keepers.post({"id": "mall:info", "who": "penguin-f-08", "name": "Mrs Phiri", "role": "Information", "at": Vector3(2.6, y0, 45), "yaw": PI * 0.5, "col": Color("24476b"),
		"hello": ["Ground floor: food, fashion, coffee, cars and games. First floor: tech, toys, books, sport. Second floor: food court and cinema.", "Lost? So is everybody. Follow the green light on the floor: that lane takes you where you want."], "thanks": THANKS})
	for q in [[Vector3(11, y0, 38), 0.0], [Vector3(27, y0, 38), 0.0], [Vector3(11, y0, 52), 180.0], [Vector3(27, y0, 52), 180.0]]:
		kit("sofa_l", q[0], q[1])
		kit("planter_palm", q[0] + Vector3(-2.8, 0, 0))
		kit("planter_palm", q[0] + Vector3(2.8, 0, 0))
	for q in [Vector3(1.5, y0, 34), Vector3(1.5, y0, 56), Vector3(38, y0, 30), Vector3(38, y0, 62), Vector3(1.5, FY[1], 28), Vector3(1.5, FY[1], 62), Vector3(38, FY[1], 28), Vector3(38, FY[1], 62), Vector3(1.5, FY[2], 28), Vector3(1.5, FY[2], 62)]:
		kit("planter_palm", q)
		_bench(q + Vector3(0, 0, 2.2))
	for i in 3:                                                          # a board by every escalator
		for z in [17.6, 65.4]:
			var x := 4.6 if i == 0 else 16.9
			box(Vector3(x, FY[i] + 1.1, z), Vector3(1.6, 2.2, 0.12), Color("1c2a3c"), true)
			glow(Vector3(x, FY[i] + 2.1, z - 0.065), Vector3(1.4, 0.05, 0.01), Color(1.0, 0.8, 0.4))
			for s in [0.0, PI]:
				say("RIVERDALE MALL\n\n2  Food court · Cinema\n    Home · Beauty\n1  Tech · Toys · Books\n    Sport · Fashion\nG  Groceries · Coffee\n    Shoes · Games · Cars\n\nYou are on %s" % ["G", "1", "2"][i], Vector3(x, FY[i] + 1.05, z + (0.07 if s == 0.0 else -0.07)), 30, Color(0.95, 0.93, 0.88), s, 0.004, 14.0)
	for i in 4:                                                          # banners in the atrium
		var x := 11.0 + i * 5.4
		box(Vector3(x, 10.6, 32.2), Vector3(1.6, 4.6, 0.03), [Color("c8452f"), Color("2f6fb0"), Color("e0a52e"), Color("3f8f52")][i])
		for s in [0.0, PI]:
			say(["EAT", "PLAY", "SHOP", "MEET"][i], Vector3(x, 10.8, 32.2 + (0.03 if s == 0.0 else -0.03)), 110, Color(1, 1, 1), s, 0.0055, 90.0)
	_finish({"id": "mall:floors"})


func _bench(at: Vector3) -> void:
	box(at + Vector3(0, 0.42, 0), Vector3(1.9, 0.08, 0.5), Color(0.62, 0.44, 0.28))
	for s in [-1.0, 1.0]:
		box(at + Vector3(s * 0.75, 0.2, 0), Vector3(0.1, 0.4, 0.45), Color(0.2, 0.2, 0.23))
	_solid.append([at + Vector3(0, 0.23, 0), Vector3(1.9, 0.46, 0.5), 0.0])


func _ring(r: Rect2, y: float, open_: Array) -> void:
	var c := Vector3(r.position.x + r.size.x * 0.5, y, r.position.y + r.size.y * 0.5)
	for q in [["-x", Vector3(r.position.x, y, c.z), Vector3(0.05, 1.0, r.size.y)], ["+x", Vector3(r.end.x, y, c.z), Vector3(0.05, 1.0, r.size.y)],
			["-z", Vector3(c.x, y, r.position.y), Vector3(r.size.x, 1.0, 0.05)], ["+z", Vector3(c.x, y, r.end.y), Vector3(r.size.x, 1.0, 0.05)]]:
		if q[0] in open_:
			continue
		pane(q[1] + Vector3(0, 0.55, 0), q[2], true)
		var s: Vector3 = q[2]
		box(q[1] + Vector3(0, 1.07, 0), Vector3(maxf(0.09, s.x), 0.06, maxf(0.09, s.z)), Color(0.75, 0.77, 0.8))
