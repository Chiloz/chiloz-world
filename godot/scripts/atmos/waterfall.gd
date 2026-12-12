extends Node3D
## Play-test 1, bug 1: the great waterfall on the mountain (and anything else named WATER_fall*).
##  - the falling water gets shaders/waterfall.gdshader (flowing body, foam streaks, white churn at the base)
##  - where it lands: a churning foam ring on the lake (shaders/fall_foam.gdshader)
##  - rising mist at the base and spray droplets thrown out of the plunge (CPU particles: they run on both renderers)
##  - the sound is sound.gd's "falls" point (a recorded roar, CC0) - loud up close, a rumble far away
## Settings -> Atmosphere -> "Waterfall mist, spray and foam" (falls_fx) switches the ring and the particles off;
## the flowing water itself always stays (it costs no more than the old stripes).

const FALL_SHADER := preload("res://shaders/waterfall.gdshader")
const FOAM_SHADER := preload("res://shaders/fall_foam.gdshader")
const NEAR := 160.0                     # the effects only run when you are this close

var main: Node
var bases: Array = []                   # [{at: Vector3, fx: Node3D, mist, spray}]
var falls: Array = []                   # the MeshInstance3D of every fall


func setup(m: Node) -> void:
	main = m
	for n in m.find_children("WATER_fall*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		falls.append(mi)
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		var mat := ShaderMaterial.new()
		mat.shader = FALL_SHADER
		mat.set_shader_parameter("base_y", box.position.y)
		# which way it runs before the drop: from the far end of its box toward where it lands
		var land := _landing(mi, box)
		var far := Vector3(box.get_center().x, 0.0, box.position.z if absf(land.z - box.position.z) > absf(land.z - box.end.z) else box.end.z)
		var fl := Vector2(land.x - far.x, land.z - far.z)
		mat.set_shader_parameter("flow", fl.normalized() if fl.length() > 0.5 else Vector2(0, 1))
		mi.material_override = mat
		# the plunge: on the lake's surface, a little out in front of the falling sheet
		var f2: Vector2 = mat.get_shader_parameter("flow")
		land += Vector3(f2.x, 0.0, f2.y) * 1.5
		if main.water:
			var wy: float = main.water.surface_at(land - Vector3.UP * 1.0, 12.0)
			if not is_nan(wy):
				land.y = wy
		var dup := false
		for b in bases:
			if (b.at as Vector3).distance_to(land) < 6.0:
				dup = true
		if not dup:
			bases.append({"at": land})
	for b in bases:
		_build_base(b)
	Settings.changed.connect(_apply)
	_apply()


## where a fall meets the water: the middle of its lowest vertices
func _landing(mi: MeshInstance3D, box: AABB) -> Vector3:
	var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var sum := Vector3.ZERO
	var n := 0
	for p in v:
		var w: Vector3 = mi.global_transform * p
		if w.y < box.position.y + 0.8:
			sum += w
			n += 1
	return sum / n if n > 0 else box.get_center()


func _build_base(b: Dictionary) -> void:
	var at: Vector3 = b.at
	var fx := Node3D.new()
	fx.name = "FallBase"
	add_child(fx)
	fx.global_position = at
	# the foam ring on the lake
	var ring := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16, 16)
	ring.mesh = pm
	var fm := ShaderMaterial.new()
	fm.shader = FOAM_SHADER
	fm.render_priority = 10          # after the lake surface (both are transparent; the foam lies on top)
	ring.material_override = fm
	ring.position = Vector3(0, 0.05, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(ring)
	# mist: big soft puffs that rise and spread from the plunge
	var mist := CPUParticles3D.new()
	mist.name = "Mist"
	mist.amount = 80
	mist.lifetime = 6.0
	mist.preprocess = 6.0
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 3.0
	mist.direction = Vector3(0, 1, 0)
	mist.spread = 50.0
	mist.initial_velocity_min = 0.8
	mist.initial_velocity_max = 2.2
	mist.gravity = Vector3(0, 0.35, 0)
	mist.damping_min = 0.2
	mist.damping_max = 0.4
	mist.scale_amount_min = 3.0
	mist.scale_amount_max = 6.0
	var sc := Curve.new()
	sc.max_value = 2.0                   # (the default range stops at 1 and would clamp the growth)
	sc.add_point(Vector2(0, 0.5))
	sc.add_point(Vector2(1, 1.8))
	mist.scale_amount_curve = sc
	var mg := Gradient.new()
	mg.set_color(0, Color(1, 1, 1, 0.0))
	mg.set_color(1, Color(1, 1, 1, 0.0))
	mg.add_point(0.12, Color(0.96, 0.98, 1.0, 0.5))
	mg.add_point(0.55, Color(0.96, 0.98, 1.0, 0.28))
	mist.color_ramp = mg
	mist.mesh = _puff(1.0)
	mist.position = Vector3(0, 0.6, 0)
	fx.add_child(mist)
	# spray: small fast droplets thrown up and out, falling back
	var spray := CPUParticles3D.new()
	spray.name = "Spray"
	spray.amount = 140
	spray.lifetime = 1.4
	spray.preprocess = 1.4
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	spray.emission_sphere_radius = 1.4
	spray.direction = Vector3(0, 1, 0)
	spray.spread = 65.0
	spray.initial_velocity_min = 3.0
	spray.initial_velocity_max = 7.0
	spray.gravity = Vector3(0, -9.8, 0)
	spray.scale_amount_min = 0.05
	spray.scale_amount_max = 0.14
	var sg := Gradient.new()
	sg.set_color(0, Color(1, 1, 1, 0.75))
	sg.set_color(1, Color(1, 1, 1, 0.0))
	spray.color_ramp = sg
	spray.mesh = _puff(0.5)
	spray.position = Vector3(0, 0.3, 0)
	fx.add_child(spray)
	b.fx = fx
	b.mist = mist
	b.spray = spray


## a camera-facing soft round sprite
func _puff(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_receive_shadows = true
	m.render_priority = 11
	q.material = m
	return q


var _dot: Texture2D
func _soft_dot() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_dot = t
	return _dot


func _apply() -> void:
	_tick = 0.0


var _tick := 0.0
func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var cam := get_viewport().get_camera_3d()
	for b in bases:
		var on: bool = Settings.falls_fx and cam != null and cam.global_position.distance_to(b.at) < NEAR
		if on and not (b.fx as Node3D).visible:
			(b.mist as CPUParticles3D).restart()          # with its preprocess: the mist is already there
			(b.spray as CPUParticles3D).restart()
		(b.fx as Node3D).visible = on
		(b.mist as CPUParticles3D).emitting = on
		(b.spray as CPUParticles3D).emitting = on


## for tests: is everything there and switched the way the settings say
func state() -> Dictionary:
	var on := 0
	for b in bases:
		if (b.fx as Node3D).visible:
			on += 1
	var flowing := 0
	for mi in falls:
		if (mi as MeshInstance3D).material_override is ShaderMaterial and ((mi as MeshInstance3D).material_override as ShaderMaterial).shader == FALL_SHADER:
			flowing += 1
	return {"falls": falls.size(), "flowing": flowing, "bases": bases.size(), "fx_on": on}
