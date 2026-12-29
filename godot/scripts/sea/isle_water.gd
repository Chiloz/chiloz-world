extends RefCounted
## 2026-12-19 (night): real water on the floating islands (Josaphat: "the water on the floating island is so fake").
## skyisles.gd calls dress() on every island model it reads in. It looks for the model's water by name:
##   * a stream / pond / pool / lake / river / water mesh (not a fall) -> shaders/isle_stream.gdshader. Every vertex gets
##     the way the water runs in UV2: downhill (from the surface's slope), pulled toward the nearest fall's top so the
##     stream really pours over the edge, faster where it is steeper.
##   * "waterfall" / "fall" meshes -> the world's flowing-waterfall shader (shaders/waterfall.gdshader), running outward
##     off the island; where a fall ends in mid-air it does not land in a pool, it turns to MIST that drifts down into
##     the clouds (soft puffs, CPU particles, Settings -> Atmosphere -> "Waterfall mist, spray and foam").
## Any new island named the same way (Water_*, *Stream*, *Waterfall*) gets the same treatment, nothing else to do.

const STREAM_SHADER := preload("res://shaders/isle_stream.gdshader")
const FALL_SHADER := preload("res://shaders/waterfall.gdshader")


## inst: the instanced island model (under a node scaled by `scale`). Returns the mist emitters it made.
static func dress(inst: Node3D, scale: float) -> Array:
	var falls: Array = []
	var waters: Array = []
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name).to_lower()
		if nm.contains("colonly"):
			continue
		if nm.contains("fall"):
			falls.append(mi)
		elif nm.contains("water") or nm.contains("stream") or nm.contains("river") or nm.contains("pond") or nm.contains("lake") or nm.contains("pool"):
			waters.append(mi)
	# the tops of the falls (in the island model's space): where the stream pours over
	var tops: Array = []
	var centre := Vector3.ZERO
	var rock := inst.find_children("*", "MeshInstance3D", true, false)
	if not rock.is_empty():
		var box := AABB()
		var first := true
		for r in rock:
			var b: AABB = (r as MeshInstance3D).transform * (r as MeshInstance3D).mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		centre = box.get_center()
	for f in falls:
		var top := _fall_top(f)
		tops.append(top)
	for w in waters:
		_stream(w, tops, scale)
	var mists: Array = []
	for i in falls.size():
		mists.append(_fall(falls[i], tops[i], centre, scale))
	return mists


## the middle of a fall's highest vertices (model space)
static func _fall_top(mi: MeshInstance3D) -> Vector3:
	var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hi := -1e9
	for p in v:
		hi = maxf(hi, p.y)
	var sum := Vector3.ZERO
	var n := 0
	for p in v:
		if p.y > hi - 0.6:
			sum += p
			n += 1
	return mi.transform * (sum / maxf(n, 1))


static func _fall_bottom(mi: MeshInstance3D) -> Vector3:
	var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo := 1e9
	for p in v:
		lo = minf(lo, p.y)
	var sum := Vector3.ZERO
	var n := 0
	for p in v:
		if p.y < lo + 0.8:
			sum += p
			n += 1
	return mi.transform * (sum / maxf(n, 1))


static func _stream(mi: MeshInstance3D, tops: Array, scale: float) -> void:
	var src := mi.mesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a: Array = src.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv2 := PackedVector2Array()
		uv2.resize(vs.size())
		for i in vs.size():
			var p: Vector3 = mi.transform * vs[i]
			var nn: Vector3 = (mi.transform.basis * ns[i]).normalized() if ns.size() == vs.size() else Vector3.UP
			var down := Vector2(nn.x, nn.z)                    # a tilted surface's normal leans downhill
			var steep := clampf(down.length() * 3.0, 0.0, 1.0)
			var to_fall := Vector2.ZERO
			var best := 1e9
			for t in tops:
				var d := Vector2((t as Vector3).x - p.x, (t as Vector3).z - p.z)
				if d.length() < best:
					best = d.length()
					to_fall = d
			var dir := down.normalized() * steep
			if to_fall.length() > 0.01:
				dir += to_fall.normalized() * (0.55 + 0.45 * (1.0 - clampf(best / 25.0, 0.0, 1.0)))
			if dir.length() < 0.01:
				dir = Vector2(0, 1)
			var spd := 0.5 + steep * 2.0 + (1.0 - clampf(best / 8.0, 0.0, 1.0)) * 1.2   # rushes near the lip
			var d2 := dir.normalized() * spd
			# back into the mesh's own space (the shader turns it with MODEL_MATRIX)
			var loc := mi.transform.basis.inverse() * Vector3(d2.x, 0, d2.y)
			uv2[i] = Vector2(loc.x, loc.z)
		a[Mesh.ARRAY_TEX_UV2] = uv2
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mi.mesh = out
	var mat := ShaderMaterial.new()
	mat.shader = STREAM_SHADER
	mat.set_shader_parameter("scale", 1.0)        # UV2 is in model units per second; MODEL_MATRIX scales it to metres
	mat.set_shader_parameter("ripples", 1.0 if Settings.splashes else 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _fall(mi: MeshInstance3D, top: Vector3, centre: Vector3, scale: float) -> CPUParticles3D:
	var out := Vector2(top.x - centre.x, top.z - centre.z)
	var mat := ShaderMaterial.new()
	mat.shader = FALL_SHADER
	mat.set_shader_parameter("base_y", -100000.0)         # no pool below: it never churns, it turns to mist instead
	var wf: Vector3 = mi.global_transform.basis * Vector3(out.x, 0, out.y) if mi.is_inside_tree() else Vector3(out.x, 0, out.y)
	mat.set_shader_parameter("flow", Vector2(wf.x, wf.z).normalized() if out.length() > 0.1 else Vector2(0, 1))
	mat.set_shader_parameter("speed", 9.0)
	var bottom := _fall_bottom(mi)
	var top_w: Vector3 = mi.get_parent().to_global(top) if mi.is_inside_tree() else top
	var bot_w: Vector3 = mi.get_parent().to_global(bottom) if mi.is_inside_tree() else bottom
	mat.set_shader_parameter("end_y", bot_w.y)
	mat.set_shader_parameter("end_fade", maxf((top_w.y - bot_w.y) * 0.45, 4.0))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# mist where the sheet ends in the air: soft puffs drifting down and out into the clouds
	bottom += Vector3(0, 3.0, 0)
	var mist := CPUParticles3D.new()
	mist.name = "FallMist"
	mist.amount = 90
	mist.lifetime = 7.0
	mist.preprocess = 7.0
	mist.local_coords = false
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 1.5
	mist.direction = Vector3(out.x, -2.5, out.y).normalized() if out.length() > 0.1 else Vector3.DOWN
	mist.spread = 35.0
	mist.initial_velocity_min = 1.5
	mist.initial_velocity_max = 3.5
	mist.gravity = Vector3(0, -0.9, 0)
	mist.damping_min = 0.3
	mist.damping_max = 0.6
	mist.scale_amount_min = 3.5
	mist.scale_amount_max = 7.0
	var sc := Curve.new()
	sc.max_value = 3.0
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 2.6))
	mist.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.1, Color(0.86, 0.9, 0.95, 0.6))
	g.add_point(0.6, Color(0.9, 0.93, 0.97, 0.3))
	mist.color_ramp = g
	mist.mesh = _puff()
	mist.position = bottom
	mi.get_parent().add_child(mist)
	mist.emitting = Settings.falls_fx
	return mist


## shared by the falls that use it, but only as long as one of them exists: kept in a plain static it outlived the graphics engine
## and the released app crashed when it closed (2026-12-29)
static var _puff_ref: WeakRef
static func _puff() -> QuadMesh:
	var old: QuadMesh = _puff_ref.get_ref() if _puff_ref else null
	if old:
		return old
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = gr
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	m.albedo_texture = t
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_receive_shadows = true
	m.render_priority = 11
	q.material = m
	_puff_ref = weakref(q)
	return q
