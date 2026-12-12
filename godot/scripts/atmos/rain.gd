extends Node3D
## G11 rain you can see: falling streaks around you (GPU-animated, shaders/rain.gdshader), little splashes where drops
## hit the ground and ripple rings where they hit water (shaders/splash.gdshader). The drops slant with the wind.
## Under a roof (sound.gd's indoor check) the streaks near you disappear and no splashes are made.
## Settings: Rain (off / light / full) sets how many drops; Splashes on/off.

const DROPS := 7000
const SPLASHES := 260
const RADIUS := 16.0

var main: Node
var weather: Node
var streaks: MultiMeshInstance3D
var splashes: MultiMeshInstance3D
var _rmat: ShaderMaterial
var _smat: ShaderMaterial
var _si := 0
var _acc := 0.0
var _now := 0.0
var made := 0                      # splashes made so far (tests)


func setup(m: Node, w: Node) -> void:
	main = m
	weather = w
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# ---- streaks
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_rmat = ShaderMaterial.new()
	_rmat.shader = preload("res://shaders/rain.gdshader")
	q.material = _rmat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = DROPS
	for i in DROPS:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf(), rng.randf(), rng.randf())))
	mm.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1500, 10000))
	streaks = MultiMeshInstance3D.new()
	streaks.name = "Streaks"
	streaks.multimesh = mm
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streaks)
	# ---- splashes and ripples
	var q2 := QuadMesh.new()
	q2.size = Vector2(2, 2)
	_smat = ShaderMaterial.new()
	_smat.shader = preload("res://shaders/splash.gdshader")
	q2.material = _smat
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	mm2.use_custom_data = true
	mm2.mesh = q2
	mm2.instance_count = SPLASHES
	for i in SPLASHES:
		mm2.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
		mm2.set_instance_custom_data(i, Color(-10.0, 0, 0, 0))
	mm2.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1500, 10000))
	splashes = MultiMeshInstance3D.new()
	splashes.name = "Splashes"
	splashes.multimesh = mm2
	splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(splashes)


func _process(delta: float) -> void:
	if main == null:
		return
	_now += delta
	var quality: float = [0.0, 0.45, 1.0][clampi(int(Settings.rain_fx), 0, 2)]
	var rain: float = weather.rain
	var under: bool = main.water != null and main.water.underwater
	var indoor: float = main.sound.indoor if main.sound else 0.0
	var amount: float = clampf(rain * 1.15, 0.0, 1.0) * quality
	streaks.visible = amount > 0.005 and not under
	_rmat.set_shader_parameter("amount", amount)
	_rmat.set_shader_parameter("shelter", indoor)
	_smat.set_shader_parameter("now", _now)
	splashes.visible = streaks.visible and Settings.splashes
	if not splashes.visible or indoor > 0.6:
		return
	# new splashes: how many drops land near you this frame (a few hundred a second in a storm)
	_acc += delta * amount * 420.0
	var space := get_world_3d().direct_space_state
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := cam.global_position
	var mm := splashes.multimesh
	var budget := 24
	while _acc >= 1.0 and budget > 0:
		_acc -= 1.0
		budget -= 1
		var a := randf() * TAU
		var r := sqrt(randf()) * RADIUS
		var x := c.x + cos(a) * r
		var z := c.z + sin(a) * r
		var rq := PhysicsRayQueryParameters3D.create(Vector3(x, c.y + 30.0, z), Vector3(x, c.y - 30.0, z), 1 | 16)
		rq.hit_from_inside = false
		var hit := space.intersect_ray(rq)
		if hit.is_empty():
			continue
		var on_water := (hit.collider as CollisionObject3D).collision_layer == 16 if hit.collider is CollisionObject3D else false
		mm.set_instance_transform(_si, Transform3D(Basis(), hit.position + Vector3.UP * (0.02 if on_water else 0.0)))
		mm.set_instance_custom_data(_si, Color(_now + randf() * 0.05, 1.0 if on_water else 0.0, 0, 0))
		_si = (_si + 1) % SPLASHES
		made += 1
	_acc = minf(_acc, 30.0)
