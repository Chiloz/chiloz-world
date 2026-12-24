extends RefCounted
## THE SHIPS OF KOPALA: who they are (SHIPS) and what stands on their decks (2026-12-24). Everything is in the ship's own frame:
## bow +Z, port +X, y 0 = the keel. Built only while you are near (liner.gd `_furnish`) and thrown away again.

const VillaKit := preload("res://scripts/world/villakit.gd")
const SHIPS := {
	"queen": {"name": "Kopala Queen", "kind": "Cruise liner, 200 m", "goes": "Kopala Oceanarium", "fast": 11.0, "horn": 0.8, "top": 37.8, "hull": 11.4,
		"spawn": Vector3(0, 37.8, 27.5), "face": PI, "helm": Vector3(0, 37.8, 60.6), "band": Vector4(8.3, 10.9, 6.0, 96.0), "glass0": 2.7,
		"names": [["KOPALA QUEEN", -30.0, 9.6, 13.95, 2.3], ["JOKACHI", -67.9, 46.6, 3.98, 1.35]], "funnels": [Vector3(0, 51.0, -68.5)],
		"links": [[Vector3(10.0, 37.8, -58.0), "Stairs down to the stern terrace", Vector3(8.0, 29.2, -86.0), "Stairs up to the Lido deck"],
			[Vector3(-9.6, 37.8, 50.0), "Stairs down to the bow terrace", Vector3(-8.0, 29.2, 71.0), "Stairs up to the Lido deck"]]},
	"steamer": {"name": "Mweru Belle", "kind": "Paddle steamer", "goes": "along Samfya Beach", "fast": 7.0, "horn": 0.92, "top": 10.7, "hull": 2.5,
		"spawn": Vector3(0, 8.4, -12.5), "face": 0.0, "helm": Vector3(0, 10.8, 5.6), "glass0": 2.45, "ink": "7c1a20",
		"names": [["MWERU BELLE", -4.0, 9.0, 3.56, 1.0]], "funnels": [Vector3(-2.7, 19.9, 24.6), Vector3(2.7, 19.9, 24.6)],
		"links": [[Vector3(3.2, 8.4, -16.0), "Stairs down to the promenade", Vector3(2.4, 5.5, 27.0), "Stairs up to the boat deck"],
			[Vector3(-3.0, 8.4, -9.6), "Up the ladder to the top deck", Vector3(-1.5, 10.8, -4.5), "Down the ladder"]]},
	"ferry": {"name": "Luapula", "kind": "Double-ended car ferry", "goes": "Oceanarium shuttle", "fast": 9.0, "horn": 1.12, "top": 11.9, "hull": 4.2,
		"spawn": Vector3(0, 12.0, 8.0), "face": PI, "helm": Vector3(0, 12.0, 14.2), "glass0": 2.9,
		"names": [["LUAPULA", 0.0, 10.75, 9.25, 1.25]], "funnels": [Vector3(-2.3, 17.5, 0), Vector3(2.3, 17.5, 0)],
		"links": [[Vector3(6.4, 12.0, -14.0), "Stairs down to the cars", Vector3(4.6, 4.5, -29.0), "Stairs up to the sun deck"]]},
	"ropax": {"name": "Zambezi Star", "kind": "Ro-pax ferry, 160 m", "goes": "the far islands", "fast": 12.0, "horn": 0.7, "top": 27.4, "hull": 8.8,
		"spawn": Vector3(0, 27.5, 12.0), "face": 0.0, "helm": Vector3(0, 27.5, 22.5), "glass0": 1.0, "band": Vector4(14.4, 17.2, -78.0, 58.0),
		"cloth": ["e8b23a", "1c4f9c", "c4442a", "f3ead6"],
		"names": [["ZAMBEZI STAR", -10.0, 11.4, 13.08, 1.7]], "funnels": [Vector3(-5.6, 36.6, -54.5), Vector3(5.6, 36.6, -54.5)],
		"links": [[Vector3(9.0, 27.5, -62.0), "Stairs down to the stern deck", Vector3(8.0, 18.8, -72.0), "Stairs up to the sun deck"]]},
	"river": {"name": "Kafue Serenade", "kind": "River cruiser", "goes": "a sunset round", "fast": 7.0, "horn": 1.25, "top": 11.4, "hull": 3.0,
		"spawn": Vector3(0, 11.5, 12.0), "face": 0.0, "helm": Vector3(0, 11.5, 34.0), "glass0": 0.1, "cell": Vector2(2.4, 2.8),
		"names": [["KAFUE SERENADE", -4.0, 2.52, 5.68, 0.8]], "funnels": [], "links": []},
	"explorer": {"name": "Shoebill", "kind": "Expedition ship", "goes": "under the sky isles", "fast": 12.0, "horn": 0.95, "top": 25.1, "hull": 7.4,
		"spawn": Vector3(0, 25.2, -4.0), "face": PI, "helm": Vector3(0, 25.2, 27.0), "glass0": 1.9,
		"names": [["SHOEBILL", 0.0, 6.35, 8.98, 1.3]], "funnels": [Vector3(0, 31.8, -29.0)],
		"links": [[Vector3(5.0, 25.2, -23.0), "Stairs down to the whale deck", Vector3(5.0, 19.5, -41.0), "Stairs up to the helipad"]]},
}

var S: Node3D                       # the liner
var N: Node3D                       # its "near" node
var kit: VillaKit
var M := {}
var rng := RandomNumberGenerator.new()
var pool := []


func dress(liner: Node3D) -> void:
	S = liner
	N = liner.near
	rng.seed = hash(liner.id)
	kit = VillaKit.new()
	_materials()
	var busy := {}
	for p in S.main.residents.people + S.main.residents.staff:
		busy[p.info.id] = true
	pool = ChilozCharacter.roster().values().filter(func(r): return not r.get("main", false) and not busy.has(r.id))
	_running_lights()
	call("_" + S.id)
	kit.build(N, M, 170.0)
	kit.led.emission_energy_multiplier = 1.0
	S.glow.append([kit.led, 0.35, 2.2])


# ------------------------------------------------------------------ building blocks
func _mat(k: String, c: Color, rough := 0.7, metal := 0.0, day := -1.0, night := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.resource_name = k
	if day >= 0.0:
		m.emission_enabled = true
		m.emission = c
		S.glow.append([m, day, night])
	M[k] = m


func _materials() -> void:
	_mat("navy", Color("16324f"), 0.6)
	_mat("cream", Color("efe4cf"), 0.7)
	var carpet := ShaderMaterial.new()
	carpet.shader = preload("res://shaders/boat_deck.gdshader")
	carpet.set_shader_parameter("kind", 2)
	carpet.set_shader_parameter("a", Color("5b1626"))
	carpet.set_shader_parameter("b", Color("173a5c"))
	carpet.set_shader_parameter("c", Color("d9a344"))
	M["carpet"] = carpet
	_mat("ceiling", Color("f0e2c8"), 0.8, 0.0, 0.42, 0.10)
	_mat("panel", Color("ffe3b4"), 0.5, 0.0, 0.55, 0.85)
	_mat("gold", Color("d8a94a"), 0.3, 0.85)
	_mat("steel", Color("b4bac0"), 0.28, 0.9)
	_mat("dark", Color("20262c"), 0.6)
	_mat("wood", Color("7a4a28"), 0.55)
	_mat("red", Color("b3202a"), 0.6)
	_mat("green", Color("1d6b45"), 0.6)
	_mat("orange", Color("e0701c"), 0.6)
	_mat("poolside", Color("2aa6b8"), 0.25, 0.0, 0.05, 0.9)
	_mat("bulb", Color("ffcf8a"), 0.4, 0.0, 0.5, 3.0)
	_mat("port", Color("ff2418"), 0.4, 0.0, 0.6, 4.0)
	_mat("starboard", Color("16ff62"), 0.4, 0.0, 0.6, 4.0)
	_mat("white_lamp", Color("fff4dc"), 0.4, 0.0, 0.6, 4.0)
	_mat("disco_a", Color("ff3f8e"), 0.3, 0.0, 0.25, 1.5)
	_mat("disco_b", Color("32b4ff"), 0.3, 0.0, 0.25, 1.5)
	_mat("disco_c", Color("ffc23a"), 0.3, 0.0, 0.25, 1.5)
	M["teak"] = S.shared("teak")


func _tube(mat: String, at: Vector3, r: float, h: float, solid := false, top := -1.0, tilt := Basis()) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = 16
	c.rings = 1
	kit.shape(mat, c, Transform3D(tilt, at + tilt * Vector3(0, h * 0.5, 0)), false, solid)


func _ball(mat: String, at: Vector3, r: float) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	kit.shape(mat, s, Transform3D(Basis(), at))


func _lamp(at: Vector3, reach: float, c: Color, e: float, day := 0.0) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = at
	o.omni_range = reach
	o.light_color = c
	o.light_energy = 0.0
	o.set_meta("e", e)
	o.set_meta("day", day)
	o.shadow_enabled = false
	o.distance_fade_enabled = true
	o.distance_fade_begin = 110.0
	o.distance_fade_length = 40.0
	N.add_child(o)
	S.lamps.append(o)
	return o


## a string of bulbs hanging from a to b
func _bulbs(a: Vector3, b: Vector3, sag := 0.7) -> void:
	var n := maxi(3, int(a.distance_to(b) / 1.1))
	var last := a
	for i in range(1, n + 1):
		var f := float(i) / n
		var p := a.lerp(b, f) - Vector3(0, sag * 4.0 * f * (1.0 - f), 0)
		var d := p - last
		if d.length() > 0.01:
			_tube("dark", last, 0.012, d.length(), false, -1.0, Basis(Quaternion(Vector3.UP, d.normalized())))
		if i < n:
			_ball("bulb", p - Vector3(0, 0.07, 0), 0.075)
		last = p


func _post(at: Vector3, h := 3.2) -> void:
	_tube("steel", at, 0.05, h, true)
	_ball("bulb", at + Vector3(0, h + 0.1, 0), 0.13)


func _bench(at: Vector3, yaw: float, len := 2.2) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	for i in 3:
		kit.block("wood", at + b * Vector3(0, 0.42, -0.18 + 0.18 * i), Vector3(len, 0.05, 0.15), yaw)
	for i in 2:
		kit.block("wood", at + b * Vector3(0, 0.62 + 0.2 * i, 0.31), Vector3(len, 0.13, 0.04), yaw)
	for s in [-1.0, 1.0]:
		kit.block("dark", at + b * Vector3(s * (len * 0.5 - 0.2), 0, 0.05), Vector3(0.06, 0.95, 0.5), yaw, false, false)


## a round table with four stools and a lamp
func _table(at: Vector3) -> void:
	_tube("cream", at + Vector3(0, 0.72, 0), 0.55, 0.05, true)
	_tube("gold", at, 0.05, 0.72)
	_tube("gold", at, 0.28, 0.03)
	_tube("gold", at + Vector3(0, 0.77, 0), 0.03, 0.16)
	_ball("bulb", at + Vector3(0, 0.98, 0), 0.07)
	for i in 4:
		var q := at + Basis(Vector3.UP, i * PI * 0.5 + 0.78) * Vector3(0, 0, 0.95)
		_tube("red", q + Vector3(0, 0.40, 0), 0.21, 0.09, true)
		_tube("gold", q, 0.03, 0.40)


## a wheel to steer by; you stand behind it (at `at`), looking forward
func _helm(at: Vector3) -> void:
	kit.block("wood", at + Vector3(0, 0, 0.95), Vector3(1.5, 1.0, 0.5))
	kit.block("gold", at + Vector3(0, 1.0, 0.95), Vector3(1.56, 0.04, 0.56), 0.0, false, false)
	_tube("steel", at + Vector3(0.5, 1.0, 0.95), 0.12, 0.35)
	_ball("gold", at + Vector3(0.5, 1.42, 0.95), 0.13)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.36
	ring.outer_radius = 0.42
	kit.shape("wood", ring, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0, 1.15, 0.62)))
	for i in 4:
		var b := Basis(Vector3.BACK, i * PI / 4.0)
		_tube("gold", at + Vector3(0, 1.15, 0.62) - b * Vector3(0, 0.52, 0), 0.02, 1.04, false, -1.0, b)


## port red, starboard green, white at the masthead and the stern: the lights every ship must carry
func _running_lights() -> void:
	var top: float = S.def.top
	var bw: float = S.info.beam
	var z: float = {"queen": 57.0, "ropax": 42.0, "explorer": 23.8}.get(S.id, float(S.info.water[1]) * 0.45)
	_ball("port", Vector3(bw + 0.1, top - 0.4, z), 0.22)
	_ball("starboard", Vector3(-bw - 0.1, top - 0.4, z), 0.22)
	_ball("white_lamp", Vector3(0, top + 1.2, float(S.info.water[0]) + 4.0), 0.16)


func _text(t: String, at: Vector3, yaw: float, px: float, col := Color("ffe2a8")) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = 64
	l.pixel_size = px
	l.outline_size = 6
	l.modulate = col
	l.position = at
	l.rotation.y = yaw
	l.visibility_range_end = 60.0
	N.add_child(l)
	return l


func _strollers(n: int, area: Array, lines: Array) -> void:
	for i in n:
		S.add_person(rng, pool, area, lines)


func _stand(at: Vector3, yaw: float, lines: Array, act := "") -> void:
	S.add_person(rng, pool, [at.x, at.x, at.z, at.z, at.y], lines, yaw, act)


const TALK := ["First time at sea? You'll love it.", "Did you see the dolphins?", "I can see Kopala from here!", "The captain says calm water all day.", "Ichalo cisuma, look at that view."]


# ------------------------------------------------------------------ KOPALA QUEEN
func _queen() -> void:
	var y := 37.79
	# --- the pool: a real one. The hole is in the model (x -4..4, z -54.31..-44.31)
	var a := Vector3(-4.0, 35.9, -54.31)
	var b := Vector3(4.0, y, -44.31)
	kit.box("poolside", Vector3(a.x, 35.9, a.z), Vector3(b.x, 36.1, b.z))
	for q in [[Vector3(a.x - 0.2, 35.9, a.z - 0.2), Vector3(a.x, y, b.z + 0.2)], [Vector3(b.x, 35.9, a.z - 0.2), Vector3(b.x + 0.2, y, b.z + 0.2)],
			[Vector3(a.x, 35.9, a.z - 0.2), Vector3(b.x, y, a.z)], [Vector3(a.x, 35.9, b.z), Vector3(b.x, y, b.z + 0.2)]]:
		kit.box("poolside", q[0], q[1])
	for s in [-1.0, 1.0]:                                                   # the white coping
		kit.box("marble", Vector3(s * 4.25 - 0.3, y - 0.05, a.z - 0.55), Vector3(s * 4.25 + 0.3, y + 0.05, b.z + 0.55))
		kit.box("marble", Vector3(-3.95, y - 0.05, (a.z + b.z) * 0.5 + s * 5.25 - 0.3), Vector3(3.95, y + 0.05, (a.z + b.z) * 0.5 + s * 5.25 + 0.3))
	for i in 3:                                                             # steps out of it
		kit.box("marble", Vector3(-3.9, 36.1, -46.3 + 0.65 * i), Vector3(-1.6, 36.5 + 0.42 * i, -44.35))
	_pool_water(Vector3(0, y - 0.16, -49.31), Vector2(8.0, 10.0))
	_lamp(Vector3(0, y + 0.8, -49.3), 11.0, Color(0.35, 0.85, 1.0), 2.4)
	for i in 5:
		kit.put("sun_lounger", Vector3(-9.6, y, -57.0 + 3.3 * i), -90.0)
		if i % 2 == 0:
			kit.put("umbrella", Vector3(-10.0, y, -55.4 + 3.3 * i), 0.0, Vector3.ONE * 0.85)
	for z in [-41.4, -57.2]:
		for s in [-1.0, 1.0]:
			kit.put("planter_palm", Vector3(s * 5.4, y, z))
	# --- strings of lights over the pool deck and the fore deck
	for z in [-57.5, -41.0]:
		for s in [-1.0, 1.0]:
			_post(Vector3(s * 11.0, y, z), 4.2)
	for q in [[Vector3(-11, 42.0, -57.5), Vector3(11, 42.0, -57.5)], [Vector3(-11, 42.0, -41), Vector3(11, 42.0, -41)], [Vector3(-11, 42.0, -57.5), Vector3(-11, 42.0, -41)],
			[Vector3(11, 42.0, -57.5), Vector3(11, 42.0, -41)]]:
		_bulbs(q[0], q[1], 0.9)
	for s in [-1.0, 1.0]:
		_post(Vector3(s * 10.6, y, 42.0), 4.2)
		_bulbs(Vector3(s * 10.6, 42.0, 42.0), Vector3(s * 5.0, 41.2, 22.4), 1.2)
		_bulbs(Vector3(s * 10.6, 42.0, 42.0), Vector3(0, 44.5, 45.6), 1.0)
	_lamp(Vector3(0, y + 4.0, 33.0), 16.0, Color(1.0, 0.78, 0.5), 2.0)
	_lamp(Vector3(0, y + 4.0, -34.0 - 6.0), 12.0, Color(1.0, 0.78, 0.5), 1.4)
	# --- the fore deck: sofas in the sun, and the wheel right at the front
	for s in [-1.0, 1.0]:
		kit.put("sofa_l", Vector3(s * 7.4, y, 33.0), 90.0 * s, Vector3(1, 1, 1))
		kit.put("coffee_table_marble", Vector3(s * 5.1, y, 33.0), 90.0)
		kit.put("planter_palm", Vector3(s * 9.8, y, 25.4))
		_bench(Vector3(s * 9.6, y, 54.0), 90.0 * s + 180.0)
	_helm(S.def.helm)
	_text("THE BRIDGE\nask for the wheel", Vector3(0, y + 2.3, 61.6), PI, 0.0035)
	_saloon(y)
	# --- people
	_strollers(5, [-10.4, 10.4, 24.5, 30.0, y], TALK)
	_strollers(3, [-7.4, -5.2, -57.0, -43.0, y], ["The water is perfect!", "Cannonball? I dare you.", "The slide is faster than it looks."])
	_strollers(2, [9.2, 10.9, -34.0, 18.0, y], TALK)
	_stand(Vector3(2.3, y, 60.2), PI, ["Captain Mwansa. Want to take her for a while?", "Two hundred metres, and she turns like a minibus."])


func _pool_water(at: Vector3, size: Vector2) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "WATER_pool_ship"
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pw := ShaderMaterial.new()
	pw.shader = preload("res://shaders/boat_pool.gdshader")
	pw.set_shader_parameter("night", S.main.night)
	mi.material_override = pw
	S._mats = S._mats.slice(0, 2) + [pw]
	N.add_child(mi)
	var body := StaticBody3D.new()                 # water.gd looks for this layer: you can swim in it
	body.collision_layer = S.main.water.LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(pm.get_faces())
	sh.backface_collision = true
	cs.shape = sh
	body.add_child(cs)
	mi.add_child(body)


## The Victoria Saloon: the glass house on the top deck, x -8.5..8.5, z -38.3..21.7. Doors in both ends, the sea on both sides.
func _saloon(y: float) -> void:
	kit.box("carpet", Vector3(-8.4, y, -37.9), Vector3(8.4, y + 0.02, 21.3), false)
	kit.box("ceiling", Vector3(-8.45, 40.36, -38.1), Vector3(8.45, 40.42, 21.5), false)
	for z in range(-34, 20, 6):
		for s in [-1.0, 1.0]:
			_tube("gold", Vector3(s * 8.1, y, z), 0.14, 2.6, true)
			kit.box("led_warm", Vector3(s * 7.6 - 0.06, 40.30, z - 2.6), Vector3(s * 7.6 + 0.06, 40.37, z + 2.6), false)
	for z in range(-37, 21, 6):                                     # the ceiling: beams, and a glowing panel in every bay
		kit.box("wood", Vector3(-8.4, 40.18, z - 0.12), Vector3(8.4, 40.37, z + 0.12), false)
		if z < 18:
			kit.box("panel", Vector3(-4.6, 40.33, z + 1.2), Vector3(-1.0, 40.35, z + 4.8), false)
			kit.box("panel", Vector3(1.0, 40.33, z + 1.2), Vector3(4.6, 40.35, z + 4.8), false)
	for s in [-1.0, 1.0]:
		kit.box("wood", Vector3(s * 0.12 - 0.12, 40.2, -37.9), Vector3(s * 0.12 + 0.12, 40.37, 21.3), false)
		kit.box("wood", Vector3(s * 5.4 - 0.12, 40.2, -37.9), Vector3(s * 5.4 + 0.12, 40.37, 21.3), false)
	kit.box("gold", Vector3(-1.9, 40.2, -38.5), Vector3(1.9, 40.36, -38.0), false)
	kit.box("gold", Vector3(-1.9, 40.2, 21.5), Vector3(1.9, 40.36, 22.0), false)
	_text("THE VICTORIA SALOON", Vector3(0, 40.75, 22.05), 0.0, 0.007)
	_text("THE VICTORIA SALOON", Vector3(0, 40.75, -38.6), PI, 0.007)
	# dance floor: lit tiles
	for i in 6:
		for j in 6:
			kit.box(["disco_a", "disco_b", "disco_c"][(i + j * 2) % 3], Vector3(-3.0 + i, y + 0.02, -9.0 + j) + Vector3(0.03, 0, 0.03), Vector3(-2.0 + i, y + 0.05, -8.0 + j) - Vector3(0.03, 0, 0.03), false)
	_ball("steel", Vector3(0, 39.95, -6.0), 0.3)
	# the stage on the port side, the band on it
	kit.box("wood", Vector3(4.7, y, -9.0), Vector3(8.0, y + 0.3, -3.0))
	kit.box("red", Vector3(7.95, y + 0.3, -8.8), Vector3(8.05, y + 2.3, -3.2), false)
	for q in [[6.4, -7.9, 0.34, 0.55], [6.9, -4.3, 0.26, 0.7], [6.3, -4.5, 0.22, 0.6]]:      # drums
		_tube("orange", Vector3(q[0], y + 0.3, q[1]), q[2], q[3], false, float(q[2]) * 1.15)
		_tube("cream", Vector3(q[0], y + 0.3 + float(q[3]), q[1]), float(q[2]) * 1.15, 0.02)
	for z in [-8.7, -3.3]:
		kit.block("dark", Vector3(5.2, y + 0.3, z), Vector3(0.6, 1.3, 0.5))
	# the bar on the starboard side
	kit.box("wood", Vector3(-6.4, y, -30.0), Vector3(-5.8, y + 1.05, -19.0))
	kit.box("marble", Vector3(-6.6, y + 1.05, -30.2), Vector3(-5.6, y + 1.12, -18.8), false)
	kit.box("led_warm", Vector3(-5.78, y + 0.1, -29.9), Vector3(-5.74, y + 0.16, -19.1), false)
	for i in 6:
		kit.put("bar_stool", Vector3(-5.0, y, -28.8 + 1.8 * i), 90.0)
	for k in 2:
		kit.box("wood", Vector3(-8.2, y + 0.9 + 0.5 * k, -29.0), Vector3(-7.85, y + 0.95 + 0.5 * k, -20.0), false)
		for i in 15:
			_tube(["green", "orange", "red", "navy"][(i + k) % 4], Vector3(-8.02, y + 0.95 + 0.5 * k, -28.6 + 0.58 * i), 0.05, 0.26, false, 0.03)
	# the buffet on the port side
	kit.box("cream", Vector3(5.6, y, -31.0), Vector3(6.7, y + 0.92, -17.0))
	kit.box("marble", Vector3(5.5, y + 0.92, -31.1), Vector3(6.8, y + 0.98, -16.9), false)
	for i in 9:
		var z := -30.2 + 1.5 * i
		_tube("steel", Vector3(6.15, y + 0.98, z), 0.36, 0.05)
		match i % 4:
			0:
				_ball("cream", Vector3(6.15, y + 1.05, z), 0.24)                 # nshima
			1:
				for k in 5:
					_ball("green", Vector3(6.15, y + 1.07, z) + Basis(Vector3.UP, k * 1.25) * Vector3(0.18, 0, 0), 0.10)      # ifisashi
			2:
				for k in 4:
					kit.block("orange", Vector3(6.0 + 0.1 * k, y + 1.03, z), Vector3(0.07, 0.07, 0.36), 20.0, false, false)       # fried bream
			3:
				for k in 6:
					_ball("red", Vector3(6.15, y + 1.07, z) + Basis(Vector3.UP, k * 1.05) * Vector3(0.2, 0, 0), 0.09)
	for q in [Vector3(-5.6, y, -13.2), Vector3(-5.6, y, -8.4), Vector3(-5.6, y, -3.6), Vector3(-5.2, y, 2.2), Vector3(5.2, y, 2.2), Vector3(-5.2, y, 7.6), Vector3(5.2, y, 7.6), Vector3(-5.2, y, 13.0), Vector3(5.2, y, 13.0), Vector3(5.4, y, -13.4)]:
		_table(q)
	for s in [-1.0, 1.0]:
		kit.put("sofa_l", Vector3(s * 5.9, y, 18.2), 90.0 * s)
		kit.put("planter_palm", Vector3(s * 3.3, y, -36.3))
	for z in [-31.0, -19.0, 4.0, 15.0]:
		_lamp(Vector3(0, 39.9, z), 12.0, Color(1.0, 0.82, 0.58), 4.5, 0.35)
	_lamp(Vector3(0, 39.4, -6.0), 9.0, Color(1.0, 0.45, 0.8), 5.0, 0.25)
	var band: AudioStreamPlayer3D = S._voice("band_loop.wav", 5.0, 60.0, true)
	S.remove_child(band)
	N.add_child(band)
	band.position = Vector3(6.4, y + 1.4, -6.0)
	band.volume_db = -8.0
	band.play()
	S.music = band
	for z in [-7.8, -6.0, -4.2]:
		_stand(Vector3(5.6, y + 0.3, z), PI * 0.5, ["We're the Copperbelt Waves! Any requests?", "One, two, one two three four!"], "cheer")
	for q in [Vector3(-1.6, y, -7.6), Vector3(0.6, y, -5.0), Vector3(1.8, y, -7.8), Vector3(-1.2, y, -4.6)]:
		_stand(q, rng.randf() * TAU, ["Dance with us!", "This is my song!"], "cheer")
	_stand(Vector3(-7.2, y, -24.6), -PI * 0.5, ["What can I get you? Everything's on the house.", "Munkoyo on ice, coming up."])
	_stand(Vector3(7.5, y, -24.0), PI * 0.5, ["Nshima, ifisashi, fresh bream. Eat!", "Take two plates, nobody's counting."])
	_strollers(3, [-3.0, 3.0, 3.0, 17.0, y], TALK)


# ------------------------------------------------------------------ MWERU BELLE
func _steamer() -> void:
	var y := 8.32
	for z in [-17.5, -9.0]:
		for s in [-1.0, 1.0]:
			_post(Vector3(s * 4.6, y, z), 2.6)
	for q in [[-17.5, -9.0]]:
		_bulbs(Vector3(-4.6, y + 2.6, q[0]), Vector3(4.6, y + 2.6, q[0]))
		_bulbs(Vector3(-4.6, y + 2.6, q[1]), Vector3(4.6, y + 2.6, q[1]))
		for s in [-1.0, 1.0]:
			_bulbs(Vector3(s * 4.6, y + 2.6, q[0]), Vector3(s * 4.6, y + 2.6, q[1]))
	_table(Vector3(-2.6, y, -14.8))
	_table(Vector3(2.4, y, -12.6))
	_bench(Vector3(0, y, -18.2), 180.0, 3.0)
	for z in [27.2]:
		_bench(Vector3(0, 5.42, z - 0.6), 0.0, 3.0)
	for s in [-1.0, 1.0]:
		_bulbs(Vector3(s * 2.7, 17.5, 24.5), Vector3(s * 3.2, 11.9, 9.0), 1.0)
	_helm(S.def.helm)
	_lamp(Vector3(0, y + 2.6, -13.0), 11.0, Color(1.0, 0.76, 0.46), 2.2)
	_lamp(Vector3(0, 7.6, 27.0), 9.0, Color(1.0, 0.76, 0.46), 1.5)
	_strollers(3, [-3.6, 3.6, -11.6, -9.4, y], ["Listen to that wheel. Chug, chug, chug.", "They don't build them like this any more."] + TALK)
	_stand(Vector3(1.9, 10.72, 5.0), PI, ["Old lady's got one speed: beautiful.", "Pull the whistle if you like!"])


# ------------------------------------------------------------------ LUAPULA
func _ferry() -> void:
	var y := 11.93
	for z in [-9.5, 6.0]:
		for s in [-1.0, 1.0]:
			_bench(Vector3(s * 5.8, y, z), 90.0 * s + 180.0, 3.0)
			_bench(Vector3(s * 5.8, y, z + 4.0), 90.0 * s + 180.0, 3.0)
	for s in [-1.0, 1.0]:
		_post(Vector3(s * 7.9, y, -12.0), 2.8)
		_post(Vector3(s * 7.9, y, 12.0), 2.8)
		_bulbs(Vector3(s * 7.9, y + 2.8, -12.0), Vector3(s * 7.9, y + 2.8, 12.0), 1.2)
		_lamp(Vector3(0, 8.0, s * 14.0), 14.0, Color(0.9, 0.95, 1.0), 1.6)
	_lamp(Vector3(0, y + 3.0, 6.0), 13.0, Color(1.0, 0.8, 0.55), 1.8)
	_helm(S.def.helm)
	_cars()
	_strollers(4, [-4.0, 4.0, 4.5, 11.5, y], ["I left my car running. Don't tell anyone.", "Both ends are the front. Clever, eh?"] + TALK)
	_stand(Vector3(-3.4, 4.45, -27.0), PI, ["Handbrake on, please!", "Mind the ramp."])


## cars on the car deck, the game's own (data/cars.json, world_city has them baked; here simple bodies)
func _cars() -> void:
	var cols := ["red", "navy", "cream", "green", "orange", "steel"]
	var k := 0
	for z in [-16.0, -10.4, -4.8, 0.8, 6.4, 12.0]:
		for x in [-2.6, 2.6]:
			if rng.randf() < 0.82:
				_car(Vector3(x, 4.3, z), cols[k % cols.size()])
			k += 1


func _car(at: Vector3, col: String) -> void:
	var body := PrismMesh.new()
	kit.block(col, at + Vector3(0, 0.34, 0), Vector3(1.78, 0.56, 4.1))
	body.size = Vector3(1.0, 1.0, 1.0)
	kit.block("dark", at + Vector3(0, 0.90, -0.2), Vector3(1.52, 0.46, 2.1))
	kit.block(col, at + Vector3(0, 1.36, -0.2), Vector3(1.5, 0.07, 1.9), 0.0, false, false)
	for x in [-0.82, 0.82]:
		for z in [-1.25, 1.25]:
			_tube("dark", at + Vector3(x - 0.11, 0.34, z), 0.34, 0.22, false, -1.0, Basis(Vector3.BACK, -PI * 0.5))
	for x in [-0.6, 0.6]:
		kit.block("white_lamp", at + Vector3(x, 0.56, 2.05), Vector3(0.3, 0.14, 0.05), 0.0, false, false)
		kit.block("port", at + Vector3(x, 0.60, -2.05), Vector3(0.3, 0.12, 0.05), 0.0, false, false)


# ------------------------------------------------------------------ ZAMBEZI STAR
func _ropax() -> void:
	var y := 27.42
	for z in [-40.0, -14.0, 12.0]:
		for s in [-1.0, 1.0]:
			_post(Vector3(s * 8.6, y, z), 3.4)
	for s in [-1.0, 1.0]:
		_bulbs(Vector3(s * 8.6, y + 3.4, -40.0), Vector3(s * 8.6, y + 3.4, -14.0), 1.4)
		_bulbs(Vector3(s * 8.6, y + 3.4, -14.0), Vector3(s * 8.6, y + 3.4, 12.0), 1.4)
	_lamp(Vector3(0, y + 4.0, 6.0), 17.0, Color(1.0, 0.8, 0.55), 2.0)
	_lamp(Vector3(0, y + 4.0, -26.0), 17.0, Color(1.0, 0.8, 0.55), 2.0)
	# five-a-side on the roof: a lorry crew has to do something for a week
	kit.box("green", Vector3(-7.5, y, -34.0), Vector3(7.5, y + 0.015, -10.0), false)
	for q in [[Vector3(-7.5, y, -34.0), Vector3(7.5, y + 0.022, -33.88)], [Vector3(-7.5, y, -10.12), Vector3(7.5, y + 0.022, -10.0)], [Vector3(-7.5, y, -34.0), Vector3(-7.38, y + 0.022, -10.0)],
			[Vector3(7.38, y, -34.0), Vector3(7.5, y + 0.022, -10.0)], [Vector3(-7.5, y, -22.06), Vector3(7.5, y + 0.022, -21.94)]]:
		kit.box("cream", q[0], q[1], false)
	for z in [-33.9, -10.1]:
		for s in [-1.0, 1.0]:
			_tube("cream", Vector3(s * 1.6, y, z), 0.05, 1.9, true)
		kit.box("cream", Vector3(-1.65, y + 1.85, z - 0.05), Vector3(1.65, y + 1.95, z + 0.05), false)
	_ball("cream", Vector3(1.2, y + 0.16, -20.0), 0.16)
	_helm(S.def.helm)
	# containers on the stern deck
	var k := 0
	for z in [-76.0]:
		for x in [-8.0, -4.6, -1.2]:
			for h in (2 if k % 2 == 0 else 1):
				kit.block(["orange", "navy", "red", "green"][(k + h) % 4], Vector3(x, 18.72 + 2.6 * h, z), Vector3(2.4, 2.55, 5.8))
				for i in 9:
					kit.block("dark", Vector3(x + 1.21, 18.9 + 2.6 * h, z - 2.6 + 0.65 * i), Vector3(0.03, 2.2, 0.07), 0.0, false, false)
			k += 1
	_strollers(5, [-6.5, 6.5, -31.0, -13.0, y], ["Pass! Pass! ... why do I even bother.", "Chipolopolo trials are next week.", "We've been at sea so long the ball has a name."])
	_strollers(3, [-7.5, 7.5, 0.0, 18.0, y], TALK)


# ------------------------------------------------------------------ KAFUE SERENADE
func _river() -> void:
	var y := 11.39
	for q in [Vector3(-2.7, y, 8.0), Vector3(2.7, y, 8.0), Vector3(-2.7, y, 14.5), Vector3(2.7, y, 14.5), Vector3(-2.7, y, 21.0), Vector3(2.7, y, 21.0), Vector3(-2.7, y, 2.4), Vector3(2.7, y, 2.4)]:
		_table(q)
	for z in [0.0, 12.0, 25.0]:
		for s in [-1.0, 1.0]:
			_post(Vector3(s * 4.7, y, z), 2.9)
		_bulbs(Vector3(-4.7, y + 2.9, z), Vector3(4.7, y + 2.9, z), 0.5)
	for s in [-1.0, 1.0]:
		_bulbs(Vector3(s * 4.7, y + 2.9, 0.0), Vector3(s * 4.7, y + 2.9, 12.0), 0.8)
		_bulbs(Vector3(s * 4.7, y + 2.9, 12.0), Vector3(s * 4.7, y + 2.9, 25.0), 0.8)
	for z in [6.0, 18.0]:
		_lamp(Vector3(0, y + 2.8, z), 11.0, Color(1.0, 0.72, 0.42), 2.2)
	_lamp(Vector3(0, y + 2.0, -20.0), 12.0, Color(0.6, 0.8, 1.0), 1.2)
	_helm(S.def.helm)
	_strollers(3, [-0.8, 0.8, 1.0, 24.0, y], ["This is where you bring somebody you love.", "Best table on the water.", "The bream melts. It melts!"])
	for q in [[Vector3(-2.7, y, 9.6), 0.0], [Vector3(2.7, y, 16.1), 0.0], [Vector3(-2.7, y, 19.4), PI]]:
		_stand(q[0], q[1], ["To us.", "Look at that sunset."], "drink")


# ------------------------------------------------------------------ SHOEBILL
func _explorer() -> void:
	var y := 25.12
	# the helipad
	_tube("dark", Vector3(0, y - 0.02, -11.0), 6.4, 0.05, false)
	var ring := TorusMesh.new()
	ring.inner_radius = 5.7
	ring.outer_radius = 6.05
	kit.shape("orange", ring, Transform3D(Basis.from_scale(Vector3(1, 0.12, 1)), Vector3(0, y + 0.03, -11.0)))
	for s in [-1.0, 1.0]:
		kit.box("cream", Vector3(s * 1.5 - 0.35, y + 0.03, -13.6), Vector3(s * 1.5 + 0.35, y + 0.045, -8.4), false)
	kit.box("cream", Vector3(-1.5, y + 0.03, -11.35), Vector3(1.5, y + 0.045, -10.65), false)
	for i in 12:
		_ball("bulb", Vector3(0, y + 0.06, -11.0) + Basis(Vector3.UP, i * TAU / 12.0) * Vector3(6.6, 0, 0), 0.09)
	_helicopter(Vector3(0, y + 0.04, -11.0))
	# big binoculars along the rail, crates, whale watchers
	for q in [Vector3(-6.4, y, 6.0), Vector3(6.4, y, 6.0), Vector3(-6.4, y, 14.0), Vector3(6.4, y, 14.0)]:
		_tube("steel", q, 0.06, 1.15, true)
		for s in [-0.09, 0.09]:
			_tube("orange", q + Vector3(s, 1.22, -0.25), 0.08, 0.5, false, 0.1, Basis(Vector3.RIGHT, PI * 0.5))
	for q in [[Vector3(-4.0, y, 1.5), 1.0], [Vector3(-2.7, y, 1.9), 0.8], [Vector3(-3.6, y + 1.0, 1.5), 0.6]]:
		kit.block("wood", q[0], Vector3.ONE * float(q[1]), 12.0)
	_helm(S.def.helm)
	_lamp(Vector3(0, y + 3.6, -11.0), 14.0, Color(1.0, 0.85, 0.65), 1.8)
	_lamp(Vector3(0, y + 3.4, 12.0), 12.0, Color(1.0, 0.8, 0.55), 1.6)
	for z in [-40.0, 35.0]:
		_bench(Vector3(0, 19.42, z), 0.0 if z > 0.0 else 180.0, 3.0)
	_strollers(4, [-4.5, 4.5, 3.6, 19.0, y], ["There! No... that was a wave.", "I log every bird. Today: one. A gull.", "People say there are islands in the clouds out here.", "The sonar shows something huge north of here."])
	_stand(Vector3(2.4, y, 26.0), PI, ["Shoebill can go anywhere. Where to?", "Keep her off the reef and we'll get along."])


func _helicopter(at: Vector3) -> void:
	var cap := CapsuleMesh.new()
	cap.radius = 0.95
	cap.height = 3.6
	kit.shape("orange", cap, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0, 1.55, 0.4)), false, true)
	_ball("dark", at + Vector3(0, 1.7, 1.55), 0.86)
	_tube("orange", at + Vector3(0, 1.9, -1.0), 0.32, 4.2, false, 0.12, Basis(Vector3.RIGHT, -PI * 0.5))
	kit.block("cream", at + Vector3(0, 1.8, -5.0), Vector3(0.09, 1.3, 0.7), 0.0, false, false)
	_tube("steel", at + Vector3(0, 2.4, 0.3), 0.09, 0.55)
	for i in 2:
		kit.block("dark", at + Vector3(0, 2.92, 0.3), Vector3(0.22, 0.04, 8.6), 35.0 + 90.0 * i, false, false)
	for s in [-1.0, 1.0]:
		_tube("steel", at + Vector3(s * 0.95, 0.1, -1.6), 0.05, 3.4, false, -1.0, Basis(Vector3.RIGHT, PI * 0.5))
		for z in [-0.7, 1.1]:
			_tube("steel", at + Vector3(s * 0.95, 0.1, z), 0.04, 0.9)
