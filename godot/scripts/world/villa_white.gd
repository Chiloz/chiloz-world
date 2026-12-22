extends Node3D
## THE WHITE VILLA (2026-12-22), from Josaphat's picture "Modern Villa with Infinity Pool Retreat": the first house put
## together from the villa kit (scripts/world/villakit.gd). No loading and no pocket room: you walk straight in.
##   * ground floor all glass round a living room, kitchen and dining table; the sliding doors open when you come near
##   * a wide white upper floor that hangs over the terrace: two bedrooms and a lounge behind a long balcony
##   * floating stairs up to a roof terrace: pergola, long table, sofa round a fire
##   * an infinity pool (swimmable) that spills over the front of the plot, sun deck, carport
## Built in the kit frame (front = -Z); villas.gd turns it to face the road. y = 0 is the terrace, B above the ground.

const VillaKit := preload("res://scripts/world/villakit.gd")
const B := 1.8                     # height of the plot above the road
const F := 3.6                     # floor to floor

var main: Node


## No trees on the plot or its drive (scripts/trees.gd). World metres; the plot is No. 4 at (-348, 322), facing east.
static func covers(x: float, z: float) -> bool:
	return (absf(x + 348.0) < 15.5 and absf(z - 322.0) < 15.5) or (x > -336.0 and x < -324.0 and z > 327.0 and z < 340.0)


var kit: VillaKit
var doors: Array = []              # {node, shut: x, at: Vector3, k}
var lamps: Array = []              # OmniLights, on at night
var pool: MeshInstance3D
var fire: CPUParticles3D
var _t := 0.0


func setup(m: Node, water_mat: Material) -> void:
	main = m
	name = "WhiteVilla"
	kit = VillaKit.new()
	_plot()
	_pool()
	_ground_floor()
	_upper_floor()
	_roof()
	_garden()
	var lawn := StandardMaterial3D.new()
	lawn.albedo_color = Color("4f7d38")
	lawn.roughness = 1.0
	kit.build(self, {"lawn": lawn})
	_water(water_mat)
	_doors()
	_lights()
	_fire(Vector3(-4.0, 2 * F + 0.42, 1.0))


# ---- the raised plot (30 x 30 m) with a hole for the pool; the drive comes up on the right
func _plot() -> void:
	var lo := -B - 0.6
	kit.box("stone_wall", Vector3(-15, lo, -6), Vector3(15, -0.2, 15))
	kit.box("stone_wall", Vector3(-15, lo, -12), Vector3(-6, -0.2, -6))
	kit.box("stone_wall", Vector3(6, lo, -12), Vector3(15, -0.2, -6))
	kit.box("stone_wall", Vector3(8, lo, -15), Vector3(15, -0.2, -12))
	# lawns and the drive
	kit.box("lawn", Vector3(-15, -0.2, 8), Vector3(15, -0.03, 15))
	kit.box("lawn", Vector3(-15, -0.2, -4), Vector3(-8, -0.03, 8))
	kit.box("lawn", Vector3(-15, -0.2, -12), Vector3(-12, -0.03, -4))
	kit.box("dark_concrete", Vector3(8, -0.2, -15), Vector3(15, 0, 8))
	# decks: in front of the house, round the pool, the sun deck on the left
	for x in range(-8, 8, 2):
		kit.put("floor_slab_2m", Vector3(x, 0, -6))
	for z in [-12, -10, -8]:
		kit.put("floor_slab_2m", Vector3(-8, 0, z))
		kit.put("floor_slab_2m", Vector3(6, 0, z))
	kit.put("floor_slab_4m", Vector3(-12, 0, -12))
	kit.put("floor_slab_4m", Vector3(-12, 0, -8))
	# garden walls with a marble cap: left, back, right
	for w in [[Vector3(-15, -0.2, -12), Vector3(-14.7, 1.3, 15)], [Vector3(-14.7, -0.2, 14.7), Vector3(14.7, 1.3, 15)],
			[Vector3(14.7, -0.2, -15), Vector3(15, 1.3, 15)]]:
		kit.box("white_plaster", w[0], w[1])
		kit.box("dark_concrete", w[0] + Vector3(-0.05, 1.5, -0.05), Vector3(w[1].x + 0.05, 1.4, w[1].z + 0.05), false)


# ---- 12 x 6 m, x -6..6, z -12..-6; the front edge spills over
func _pool() -> void:
	kit.put("pool_corner", Vector3(-6, 0, -12))
	kit.put("pool_corner", Vector3(6, 0, -12), -90)
	kit.put("pool_corner", Vector3(6, 0, -6), 180)
	kit.put("pool_corner", Vector3(-6, 0, -6), 90)
	kit.put("pool_edge_2m", Vector3(-6, 0, -8), 90)
	kit.put("pool_edge_2m", Vector3(6, 0, -10), -90)
	for x in [-4, -2, 0, 2]:
		kit.put("pool_infinity_edge_2m", Vector3(x, 0, -12))
		kit.put("pool_floor_2m", Vector3(x, 0, -10))
		kit.put("pool_steps" if x == 0 else "pool_edge_2m", Vector3(x + 2, 0, -6), 180)


func _ground_floor() -> void:
	for x in range(-8, 8, 4):
		for z in range(-4, 8, 4):
			kit.put("floor_slab_4m", Vector3(x, 0, z))
	# glass front and front corners, solid back
	kit.put("glass_panel_4m", Vector3(-6, 0, -2))
	kit.put("glass_door_frame_4m", Vector3(-2, 0, -2))
	kit.put("glass_panel_4m", Vector3(2, 0, -2))
	kit.put("glass_panel_4m", Vector3(-6, 0, 2), 90)
	kit.put("glass_panel_4m", Vector3(6, 0, -2), -90)
	kit.put("glass_panel_2m", Vector3(-6, 0, 4), 90)
	kit.put("wall_stone_4m", Vector3(-6, 0, 8), 90)
	kit.put("wall_stone_4m", Vector3(6, 0, 4), -90)
	kit.put("glass_panel_2m", Vector3(6, 0, 2), -90)
	for x in [-2, 2, 6]:
		kit.put("wall_plaster_4m", Vector3(x, 0, 8), 180)
	for c in [Vector2(-5.9, -1.9), Vector2(5.9, -1.9), Vector2(-7.7, -3.7), Vector2(7.7, -3.7), Vector2(-7.7, 7.7), Vector2(7.7, 7.7)]:
		kit.put("column", Vector3(c.x, 0, c.y))
	kit.put("stair_floating", Vector3(4, 0, 7.75), 180)
	# living room, looking at the pool
	_in("sofa_l", Vector3(-3.3, 0, 2.4))
	_in("coffee_table_marble", Vector3(-2.6, 0, 1.0))
	_in("ottoman", Vector3(-3.4, 0, -0.5))
	_in("chandelier_rings", Vector3(-2.8, 2.5, 1.0), 0, Vector3(1, 0.45, 1))
	_in("bookshelf", Vector3(-4.2, 0, 7.58))
	_in("planter_palm", Vector3(-5.4, 0, -1.3))
	_in("planter_palm", Vector3(5.3, 0, 5.3))
	# kitchen + dining
	_in("kitchen_island", Vector3(3.4, 0, 3.6))
	for x in [2.4, 3.4, 4.4]:
		_in("bar_stool", Vector3(x, 0, 2.85), 180)
		_in("pendant_light", Vector3(x, 2.0, 3.6))
	_dining(Vector3(3.9, 0, 0.3), true)


func _upper_floor() -> void:
	# the slab leaves x -2..4, z 6..8 open for the stairs
	for z in [-4, 0]:
		for x in range(-8, 8, 4):
			kit.put("floor_slab_4m", Vector3(x, F, z))
	_slab_back(F)
	_eaves(F)
	for z in [0, 4, 8]:
		kit.put("wall_plaster_4m", Vector3(-8, F, z), 90)
		kit.put("wall_plaster_4m", Vector3(8, F, z - 4), -90)
	for x in [-4, 0, 4, 8]:
		kit.put("wall_plaster_4m", Vector3(x, F, 8), 180)
	# the front stands back behind a balcony: timber, glass, sliding door, glass, timber
	for x in [-8, 6]:
		kit.put("wall_plaster_2m", Vector3(x, F, -2))
		kit.put("wood_slat_panel_2m", Vector3(x, F, -2))
	kit.put("glass_panel_4m", Vector3(-6, F, -2))
	kit.put("glass_door_frame_4m", Vector3(-2, F, -2))
	kit.put("glass_panel_4m", Vector3(2, F, -2))
	for x in range(-8, 8, 2):
		kit.put("railing_glass_2m", Vector3(x, F, -3.95))
	# stairwell rail
	for x in [-2, 0, 2]:
		kit.put("railing_glass_2m", Vector3(x, F, 5.9))
	kit.put("stair_floating", Vector3(4, F, 7.75), 180)
	# two bedrooms
	for s in [-1.0, 1.0]:
		kit.put("wall_plaster_4m", Vector3(-7.8 if s < 0 else 3.8, F, 4.4))
		kit.put("wall_doorway_2m", Vector3(s * 3.8, F, 4.4) if s < 0 else Vector3(3.8, F, 2.4), 90 if s < 0 else -90)
		kit.put("wall_plaster_4m", Vector3(s * 3.8, F, 2.4) if s < 0 else Vector3(3.8, F, -1.6), 90 if s < 0 else -90)
		_in("bed_king", Vector3(s * 5.9, F, 3.15))
		_in("planter_palm", Vector3(s * 7.1, F, -1.2))
		_in("pendant_light", Vector3(s * 7.4, F + 2.0, 3.9))
	# lounge
	_in("sofa_l", Vector3(0, F, 2.6))
	_in("coffee_table_marble", Vector3(0.7, F, 1.1))
	_in("bookshelf", Vector3(-6, F, 7.58))
	kit.put("planter_palm", Vector3(-7.3, F, -3.2))
	kit.put("planter_palm", Vector3(7.3, F, -3.2))


func _roof() -> void:
	var y := 2 * F
	for z in [-4, 0]:
		for x in range(-8, 8, 4):
			kit.put("floor_slab_4m", Vector3(x, y, z))
	_slab_back(y)
	_eaves(y)
	for x in range(-8, 8, 2):
		kit.put("railing_glass_2m", Vector3(x, y, -3.9))
		kit.put("railing_glass_2m", Vector3(x + 2, y, 7.9), 180)
	for z in range(-4, 8, 2):
		kit.put("railing_glass_2m", Vector3(-7.9, y, z + 2), 90)
		kit.put("railing_glass_2m", Vector3(7.9, y, z), -90)
	for x in [-2, 0, 2]:
		kit.put("railing_glass_2m", Vector3(x, y, 5.9))
	kit.put("railing_glass_2m", Vector3(4.05, y, 6), -90)
	kit.put("pergola_4x4m", Vector3(4.6, y, 0.6))
	_dining(Vector3(4.6, y, 0.6), false)
	kit.put("sofa_l", Vector3(-4.6, y, 2.6))
	kit.put("coffee_table_marble", Vector3(-4.0, y, 1.0))
	kit.put("sofa_l", Vector3(-3.4, y, -1.2), 180, Vector3(0.9, 1, 0.8))
	for p in [Vector2(-7.2, -3.2), Vector2(7.2, -3.2), Vector2(0.4, -3.2), Vector2(-7.2, 7.2), Vector2(7.2, 7.2)]:
		kit.put("planter_palm", Vector3(p.x, y, p.y), p.x * 40.0, Vector3.ONE * 1.1)


func _garden() -> void:
	# sun deck
	for z in [-10.4, -8.6]:
		kit.put("sun_lounger", Vector3(-10, 0, z), 90)
	kit.put("umbrella", Vector3(-11.3, 0, -9.5))
	for x in range(-12, -6, 2):
		kit.put("railing_glass_2m", Vector3(x, 0, -11.95))
	kit.put("railing_glass_2m", Vector3(6, 0, -11.95))
	for p in [Vector2(-7.2, -5.2), Vector2(7.2, -5.2), Vector2(-11.4, -5.0)]:
		kit.put("planter_palm", Vector3(p.x, 0, p.y), p.x * 33.0, Vector3.ONE * 1.25)
	kit.put("pergola_4x4m", Vector3(11.5, 0, 3.5), 0, Vector3(1.4, 1, 1.4))        # carport
	kit.put("gate_pillar", Vector3(8.6, 0, -14.4))
	kit.put("gate_pillar", Vector3(14.3, 0, -14.4))
	for z in [-11.0, -7.0, -3.0]:
		kit.put("bollard_light", Vector3(8.4, 0, z))
	for p in [Vector2(-13, 0), Vector2(-9, 4), Vector2(-13, 9), Vector2(-4, 12), Vector2(5, 12)]:
		kit.put("bollard_light", Vector3(p.x, -0.03, p.y))
	# the low garden under the waterfall
	for g in [[-12.5, -13.4, 1.0], [-10.6, -14.0, 0.7], [-7.2, -13.2, 1.15], [6.7, -13.3, 0.8]]:
		kit.put("boulder", Vector3(g[0], -B - 0.05, g[1]), g[0] * 50.0, Vector3.ONE * g[2])
	for x in [-9.0, -5.4, 5.2]:
		kit.put("planter_palm", Vector3(x, -B, -13.4), x * 60.0, Vector3.ONE * 1.1)
	for x in [-11.4, -6.2, 6.0]:
		kit.put("bollard_light", Vector3(x, -B, -14.4))


func _in(part: String, at: Vector3, yaw := 0.0, scale := Vector3.ONE) -> void:
	kit.put(part, at, yaw, scale, true)


func _dining(at: Vector3, inside: bool) -> void:
	kit.put("dining_table", at, 0, Vector3.ONE, inside)
	for x in [-0.85, 0.0, 0.85]:
		kit.put("dining_chair", at + Vector3(x, 0, 0.72), 0, Vector3.ONE, inside)
		kit.put("dining_chair", at + Vector3(x, 0, -0.72), 180, Vector3.ONE, inside)


## The back row of an upper slab (z 4..8) with the 6 x 2 m stair hole at x -2..4, z 6..8.
func _slab_back(y: float) -> void:
	kit.put("floor_slab_4m", Vector3(-8, y, 4))
	kit.put("floor_slab_4m", Vector3(4, y, 4))
	for z in [4, 6]:
		kit.put("floor_slab_2m", Vector3(-4, y, z))
	for x in [-2, 0, 2]:
		kit.put("floor_slab_2m", Vector3(x, y, 4))


## White eaves with an LED strip all round a 16 x 12 m slab.
func _eaves(y: float) -> void:
	for x in range(-8, 8, 2):
		kit.put("roof_edge_2m", Vector3(x, y, -4))
		kit.put("roof_edge_2m", Vector3(x + 2, y, 8), 180)
	for z in range(-4, 8, 2):
		kit.put("roof_edge_2m", Vector3(-8, y, z + 2), 90)
		kit.put("roof_edge_2m", Vector3(8, y, z), -90)
	kit.put("roof_edge_corner", Vector3(-8, y, -4))
	kit.put("roof_edge_corner", Vector3(8, y, -4), -90)
	kit.put("roof_edge_corner", Vector3(8, y, 8), 180)
	kit.put("roof_edge_corner", Vector3(-8, y, 8), 90)


func _water(mat: Material) -> void:
	pool = _sheet("WATER_pool_heights_white", Vector2(11.4, 5.55), Vector3(0, -0.11, -9.08), mat)
	pool.add_to_group("water_body", true)
	if main.water and main.water.has_method("add_body"):
		main.water.add_body(pool, false)
	# the spill: a thin sheet down the tiles, and the lit trough it lands in
	var fall := MeshInstance3D.new()
	fall.name = "Spill"
	var q := QuadMesh.new()
	q.size = Vector2(8, 1.42)
	fall.mesh = q
	fall.position = Vector3(0, -0.83, -12.04)
	fall.rotation.y = PI
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/villa_spill.gdshader")
	fall.material_override = sm
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fall)
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.25, 0.62, 0.78, 0.8)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.roughness = 0.08
	_sheet("Trough", Vector2(8, 0.48), Vector3(0, -1.5, -12.24), tm)


func _sheet(nm: String, size: Vector2, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 10
	p.subdivide_depth = 5
	mi.mesh = p
	mi.position = at
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _doors() -> void:
	var p: Dictionary = VillaKit.parts()["glass_sliding_door"]
	for y in [0.0, F]:
		var b := AnimatableBody3D.new()
		b.name = "SlidingDoor"
		b.sync_to_physics = false
		var mi := MeshInstance3D.new()
		mi.mesh = p.mesh
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(p.faces)
		sh.backface_collision = true
		cs.shape = sh
		b.add_child(cs)
		b.position = Vector3(-2 + 1.03, y, -2)
		add_child(b)
		doors.append({"node": b, "shut": b.position.x, "at": Vector3(0, y + 1, -2), "k": 0.0})


func _lights() -> void:
	# a few warm lamps carry the look; the LED strips glow by themselves
	for l in [[Vector3(-2.8, 2.7, 1.0), 9.0, 1.5], [Vector3(3.5, 2.6, 2.2), 8.0, 1.3], [Vector3(0, F + 2.8, 1.5), 9.0, 1.2],
			[Vector3(-5.9, F + 2.6, 1.6), 6.0, 0.9], [Vector3(5.9, F + 2.6, 1.6), 6.0, 0.9], [Vector3(4.6, 2 * F + 2.4, 0.6), 7.0, 1.0],
			[Vector3(0, -1.0, -9.0), 8.0, 2.2, Color(0.25, 0.7, 1.0)], [Vector3(0, -1.0, -13.2), 6.0, 1.4, Color(0.35, 0.75, 1.0)]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.omni_range = l[1]
		o.set_meta("e", l[2])
		o.light_color = l[3] if l.size() > 3 else Color(1.0, 0.78, 0.5)
		o.light_energy = 0.0
		o.visible = false
		o.distance_fade_enabled = true
		o.distance_fade_begin = 60.0
		o.distance_fade_length = 25.0
		add_child(o)
		lamps.append(o)


func _fire(at: Vector3) -> void:
	fire = CPUParticles3D.new()
	fire.name = "Fire"
	fire.position = at
	fire.amount = 28
	fire.lifetime = 0.8
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.36)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	m.albedo_texture = g
	q.material = m
	fire.mesh = q
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fire.emission_box_extents = Vector3(0.45, 0.02, 0.12)
	fire.direction = Vector3.UP
	fire.spread = 8.0
	fire.gravity = Vector3(0, 0.6, 0)
	fire.initial_velocity_min = 0.35
	fire.initial_velocity_max = 0.8
	var c := Gradient.new()
	c.colors = PackedColorArray([Color(1.0, 0.75, 0.25, 0.9), Color(1.0, 0.35, 0.08, 0.6), Color(0.6, 0.1, 0.02, 0.0)])
	c.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fire.color_ramp = c
	var sz := Curve.new()
	sz.add_point(Vector2(0, 1.0))
	sz.add_point(Vector2(1, 0.25))
	fire.scale_amount_curve = sz
	fire.visibility_range_end = 120.0
	add_child(fire)


## Called by villas.gd every frame.
func update(dt: float, night: float, near: Vector3) -> void:
	kit.led.emission_energy_multiplier = 0.45 + night * 0.95
	_t += dt
	var me := to_local(near)
	var close := me.length() < 90.0
	for d in doors:
		var want := 1.0 if (me - (d.at as Vector3)).length() < 3.2 else 0.0
		if not is_equal_approx(d.k, want):
			d.k = move_toward(d.k, want, dt * 1.8)
			(d.node as Node3D).position.x = float(d.shut) + 1.8 * smoothstep(0.0, 1.0, d.k)
	var on := bool(Settings.villa_lights) and night > 0.05 and close
	for o in lamps:
		o.visible = on
		if on:
			o.light_energy = float(o.get_meta("e")) * night
	fire.emitting = close
