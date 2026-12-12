extends Node3D
## Play-test 1, bug 10: swimming you can see.
##  - jumping in: a burst of droplets thrown up and out, a bright crown ring of churned water, ripples
##  - every stroke (sound.gd's "stroked", the same moment you hear it): a little spray at your hands and a ripple ring
##  - moving at the surface: a foam wake that spreads behind you and fades
##  - climbing out (player "climbed_out"): water dripping off you for a second and a half
## The sounds are in sound.gd (splash_big / splash_in, swim_stroke, drip: CC0 recordings, REPORT_PLAYTEST1.md).
## Settings -> Atmosphere -> "Swimming splashes, ripples and wake" (swim_fx) switches all of it off.

const RINGS := 96

var main: Node
var player: Node
var rings: MultiMeshInstance3D
var _mat: ShaderMaterial
var _ri := 0
var _now := 0.0
var _was_swim := false
var _fall_v := 0.0
var _wake_t := 0.0
var burst: CPUParticles3D       # droplets thrown up (jump in, strokes)
var drips: CPUParticles3D       # drops off you after climbing out
var made := {"splash": 0, "stroke": 0, "wake": 0, "drips": 0}   # tests


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/swim_ring.gdshader")
	_mat.render_priority = 10        # on top of the (transparent) water surface
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = RINGS
	for i in RINGS:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
		mm.set_instance_custom_data(i, Color(-100.0, 0, 1, 0))
	mm.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1500, 10000))
	rings = MultiMeshInstance3D.new()
	rings.name = "SwimRings"
	rings.multimesh = mm
	rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rings)
	burst = _drops("SplashDrops", 90, 1.1, Vector3(0, -9.8, 0))
	burst.one_shot = true
	burst.explosiveness = 0.92
	drips = _drops("Drips", 26, 0.7, Vector3(0, -9.8, 0))
	drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drips.emission_box_extents = Vector3(0.25, 0.45, 0.25)
	drips.direction = Vector3(0, -1, 0)
	drips.spread = 10.0
	drips.initial_velocity_min = 0.0
	drips.initial_velocity_max = 0.4
	if main.sound and main.sound.has_signal("stroked"):
		main.sound.stroked.connect(_stroke)
	if player.has_signal("climbed_out"):
		player.climbed_out.connect(_climbed_out)


func _drops(nm: String, n: int, life: float, g: Vector3) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.name = nm
	c.amount = n
	c.lifetime = life
	c.emitting = false
	c.local_coords = false
	c.gravity = g
	c.scale_amount_min = 0.04
	c.scale_amount_max = 0.1
	var gr := Gradient.new()
	gr.set_color(0, Color(0.92, 0.96, 1.0, 0.85))
	gr.set_color(1, Color(0.92, 0.96, 1.0, 0.0))
	c.color_ramp = gr
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.render_priority = 11
	var t := GradientTexture2D.new()
	var tg := Gradient.new()
	tg.set_color(0, Color(1, 1, 1, 1))
	tg.set_color(1, Color(1, 1, 1, 0))
	t.gradient = tg
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	m.albedo_texture = t
	qm.material = m
	c.mesh = qm
	add_child(c)
	return c


func _ring(at: Vector3, kind: int, size: float) -> void:
	var mm := rings.multimesh
	mm.set_instance_transform(_ri, Transform3D(Basis(), at))
	mm.set_instance_custom_data(_ri, Color(_now, float(kind), size, 0))
	_ri = (_ri + 1) % RINGS


func _surface_point() -> Vector3:
	var p: Vector3 = player.global_position
	var wy: float = player.water_y
	return Vector3(p.x, (wy if not is_nan(wy) else p.y) + 0.03, p.z)


func _process(delta: float) -> void:
	_now += delta
	_mat.set_shader_parameter("now", _now)
	if player == null:
		return
	var swim: bool = player.swimming
	var on: bool = Settings.swim_fx
	rings.visible = on
	if swim and not _was_swim and on:
		_splash(absf(_fall_v))
	_was_swim = swim
	if not player.is_on_floor() and not swim:
		_fall_v = player.velocity.y
	elif player.is_on_floor():
		_fall_v = 0.0
	# the wake: foam patches dropped behind you while you swim at the surface
	if swim and on and not player.submerged:
		var hv := Vector2(player.velocity.x, player.velocity.z)
		if hv.length() > 0.8:
			_wake_t -= delta * clampf(hv.length() / 2.5, 0.5, 1.6)
			if _wake_t <= 0.0:
				_wake_t = 0.22
				var back := -Vector3(hv.x, 0, hv.y).normalized() * 0.5
				_ring(_surface_point() + back, 1, 0.75 + randf() * 0.3)
				made.wake += 1
	if drips.emitting:
		drips.global_position = player.global_position + Vector3.UP * 0.7


## jumping (or falling) in: bigger the faster you hit the water
func _splash(speed: float) -> void:
	var at := _surface_point()
	var k := clampf(speed / 9.0, 0.25, 1.0)
	burst.global_position = at
	burst.direction = Vector3.UP
	burst.spread = 38.0
	burst.initial_velocity_min = 2.0 + 2.0 * k
	burst.initial_velocity_max = 4.0 + 4.5 * k
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	burst.emission_ring_axis = Vector3.UP
	burst.emission_ring_radius = 0.45
	burst.emission_ring_inner_radius = 0.2
	burst.emission_ring_height = 0.05
	burst.amount = int(40 + 50 * k)
	burst.restart()
	burst.emitting = true
	_ring(at, 2, 0.9 + 0.8 * k)
	_ring(at, 0, 1.0 + k)
	get_tree().create_timer(0.35).timeout.connect(func(): _ring(at, 0, 1.4 + k))
	made.splash += 1


## a stroke at the surface: a little spray thrown forward-up and a ripple ring
func _stroke() -> void:
	if not Settings.swim_fx or not player.swimming or player.submerged:
		return
	var at := _surface_point()
	var fwd := Vector3(player.velocity.x, 0, player.velocity.z).normalized()
	var hand := at + fwd * 0.35
	burst.global_position = hand
	burst.direction = (Vector3.UP * 1.2 + fwd).normalized()
	burst.spread = 30.0
	burst.initial_velocity_min = 1.2
	burst.initial_velocity_max = 2.6
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 0.2
	burst.amount = 18
	burst.restart()
	burst.emitting = true
	_ring(hand, 0, 0.55)
	made.stroke += 1


func _climbed_out(_at: Vector3) -> void:
	if not Settings.swim_fx:
		return
	drips.global_position = player.global_position + Vector3.UP * 0.7
	drips.emitting = true
	made.drips += 1
	get_tree().create_timer(1.6).timeout.connect(func(): drips.emitting = false)
