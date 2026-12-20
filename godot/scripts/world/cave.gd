extends Node3D
## THE CRYSTAL THROAT, INSIDE (2026-12-20; story chapter 4, roadmap #6 caves). Until now the cave on the mountain was a
## sign and a black hole. Now E at its mouth = "Go into the Crystal Throat": a winding tunnel, about 140 m long, built
## from a spline when you go in (and freed when you come out), far above the world (POCKET) so it never touches the
## mountain. Rooms (names from the web's cave_rooms): the Webbed Gate (webs across the way), the Glowworm Gallery
## (thousands of blue lights on the ceiling), the Crystal Hall (purple and blue crystal clusters that glow), the
## Narrow Throat, and the Heart, a round chamber where the crown's fourth shard waits on a pedestal (story.gd).
## Inside, the sky light is turned down (the environment's ambient light and the sun) and the crystals light the way;
## your torch (L) helps. E at the way in = back out to the mouth.

const POCKET := Vector3(-80.0, 900.0, -317.0)       # high in the sky: below -70 m the water rescue would pull you out
const MOUTH := Vector3(-80.912, 0.0, -316.839)
const ROOMS := [["The Webbed Gate", 0.12], ["The Glowworm Gallery", 0.32], ["The Crystal Hall", 0.55], ["The Narrow Throat", 0.75], ["The Heart of the Throat", 0.95]]

var main: Node
var story: Node
var inside := false
var root: Node3D
var path: Array = []           # Vector3 centre line (world)
var entry := Vector3.ZERO
var heart := Vector3.ZERO
var _room_i := -1
var _env_saved := {}
var visits := 0


func setup(m: Node, s: Node) -> void:
	main = m
	story = s
	name = "CrystalThroat"


func mouth_pos() -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(MOUTH + Vector3.UP * 120.0, MOUTH + Vector3.DOWN * 40.0, 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return (h.position as Vector3) if not h.is_empty() else MOUTH


## interaction provider (via story.gd best -> main): at the mouth, and at the way out inside
func best(p: Vector3) -> Dictionary:
	if inside:
		var d := p.distance_to(entry)
		if d < 3.5:
			return {"d": d, "name": "The way out", "actions": [{"label": "Leave the cave", "run": leave}]}
		return {}
	var m := mouth_pos()
	var dm := Vector2(p.x - m.x, p.z - m.z).length()
	if dm < 7.0 and absf(p.y - m.y) < 6.0:
		return {"d": dm, "name": "THE CRYSTAL THROAT", "actions": [{"label": "Go into the cave", "run": enter}]}
	return {}


func enter() -> void:
	var go := func():
		_build()
		inside = true
		visits += 1
		_dark(true)
		main.player.teleport(entry + Vector3(0, 0.6, 0), _yaw_along(0), true)
	if main.hud and main.hud.has_method("fade"):
		main.hud.fade(go, 0.6)
	else:
		go.call()


func leave() -> void:
	var go := func():
		inside = false
		_dark(false)
		if root:
			root.queue_free()
		root = null
		var m := mouth_pos()
		main.player.teleport(m + Vector3(3.0, 0.5, 4.0), 0.0)
	if main.hud and main.hud.has_method("fade"):
		main.hud.fade(go, 0.4)
	else:
		go.call()


func _yaw_along(i: int) -> float:
	var d: Vector3 = path[mini(i + 1, path.size() - 1)] - path[i]
	return atan2(-d.x, -d.z)


func _dark(on: bool) -> void:
	var env: Environment = main.get("env")
	if env == null:
		return
	if on:
		_env_saved = {"amb": env.ambient_light_energy, "sky": env.background_energy_multiplier, "sun": main.sun.light_energy if main.sun else 1.0}
		env.ambient_light_energy = 0.08
		if main.sun:
			main.sun.light_energy = 0.0
	elif not _env_saved.is_empty():
		env.ambient_light_energy = _env_saved.amb
		if main.sun:
			main.sun.light_energy = _env_saved.sun


func _physics_process(_dt: float) -> void:
	if not inside or path.is_empty():
		return
	var p: Vector3 = main.player.global_position
	if p.y < POCKET.y - 30.0 or p.y > POCKET.y + 40.0:
		inside = false                                     # left by Travel or a respawn
		_dark(false)
		if root:
			root.queue_free()
		root = null
		return
	if main.sun and main.sun.light_energy > 0.0:
		main.sun.light_energy = 0.0                        # the sky keeps trying to light us; not in here
	# which room are we in
	var best_i := 0
	var bd := INF
	for i in range(0, path.size(), 2):
		var d := p.distance_to(path[i])
		if d < bd:
			bd = d
			best_i = i
	var t := float(best_i) / float(path.size() - 1)
	var r := -1
	for k in ROOMS.size():
		if t >= float(ROOMS[k][1]) - 0.06:
			r = k
	if r != _room_i and r >= 0:
		_room_i = r
		if main.hud:
			main.hud.toast(String(ROOMS[r][0]), 2.5)


# ------------------------------------------------------------------ building the tunnel
func _build() -> void:
	if root:
		root.queue_free()
	root = Node3D.new()
	root.name = "Throat"
	add_child(root)
	_room_i = -1
	# centre line: a wandering spline down into the mountain
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	var ctrl: Array = []
	var p := POCKET
	var dir := Vector3(0, 0, -1)
	for i in 9:
		ctrl.append(p)
		dir = dir.rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
		p += dir * 17.0 + Vector3(0, rng.randf_range(-2.0, 1.0), 0)
	path.clear()
	var curve := Curve3D.new()
	for c in ctrl:
		curve.add_point(c)
	for i in curve.point_count:                              # smooth handles
		var a: Vector3 = curve.get_point_position(maxi(0, i - 1))
		var b: Vector3 = curve.get_point_position(mini(curve.point_count - 1, i + 1))
		curve.set_point_in(i, (a - b) * 0.25)
		curve.set_point_out(i, (b - a) * 0.25)
	var L := curve.get_baked_length()
	var n := int(L / 1.5)
	for i in n + 1:
		path.append(curve.sample_baked(L * float(i) / float(n)))
	entry = path[1]
	heart = path[path.size() - 3]
	# the tube: a ring of rock round every sample, radius by room (wide hall, narrow throat, round heart)
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.32, 0.29, 0.33)
	rock.roughness = 0.95
	rock.vertex_color_use_as_albedo = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var SEG := 14
	var rings: Array = []
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		var c: Vector3 = path[i]
		var fwd: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := fwd.cross(Vector3.UP).normalized()
		var rad := 3.4
		if t > 0.45 and t < 0.66:
			rad = 7.0                                      # the Crystal Hall
		elif t > 0.68 and t < 0.82:
			rad = 2.4                                      # the Narrow Throat
		elif t > 0.88:
			rad = 6.0                                      # the Heart
		var edge := smoothstep(0.0, 0.03, t) * smoothstep(1.0, 0.97, t)
		rad = lerpf(1.2, rad, edge)
		var ring: Array = []
		for k in SEG:
			var a := TAU * k / SEG
			var nz := rng.randf_range(-0.35, 0.35) + sin(float(i) * 0.7 + k) * 0.25
			var r := rad + nz
			var off := side * cos(a) * r + Vector3.UP * sin(a) * r * 0.8
			if off.y < -1.0:
				off.y = -1.0 + (off.y + 1.0) * 0.15            # a flat-ish floor to walk on
			ring.append(c + off + Vector3(0, 1.0, 0))
		rings.append(ring)
	for i in rings.size() - 1:
		for k in SEG:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % SEG]
			var c2: Vector3 = rings[i + 1][k]
			var d2: Vector3 = rings[i + 1][(k + 1) % SEG]
			var shade := Color(0.7, 0.66, 0.72) if (a.y - path[i].y) < 0.2 else Color(1, 1, 1)
			for v in [a, c2, b, b, c2, d2]:
				st.set_color(shade)
				st.add_vertex(v)
	# end caps
	for cap in [0, rings.size() - 1]:
		var cc: Vector3 = path[cap] + Vector3(0, 1.0, 0)
		for k in SEG:
			for v in [cc, rings[cap][(k + 1) % SEG], rings[cap][k]]:
				st.set_color(Color(0.6, 0.6, 0.6))
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = rock
	rock.cull_mode = BaseMaterial3D.CULL_DISABLED
	root.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := mesh.create_trimesh_shape()
	(shape as ConcavePolygonShape3D).backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)
	_dress(rng)


func _at(t: float) -> int:
	return clampi(int(t * (path.size() - 1)), 0, path.size() - 1)


func _dress(rng: RandomNumberGenerator) -> void:
	# a dim light at the way in, and the sign
	_light(entry + Vector3(0, 2.0, 0), Color(0.8, 0.85, 1.0), 1.2, 10.0)
	var l := Label3D.new()
	l.text = "THE CRYSTAL THROAT\n(the way out: E here)"
	l.font_size = 48
	l.pixel_size = 0.008
	l.modulate = Color(0.85, 0.9, 1.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(l)
	l.global_position = entry + Vector3(0, 2.6, 0)
	# the Webbed Gate
	var web := StandardMaterial3D.new()
	web.albedo_color = Color(0.92, 0.92, 0.95, 0.35)
	web.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	web.cull_mode = BaseMaterial3D.CULL_DISABLED
	web.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in 5:
		var i := _at(0.1 + k * 0.012)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(rng.randf_range(1.5, 3.0), rng.randf_range(1.2, 2.2))
		q.mesh = qm
		q.material_override = web
		root.add_child(q)
		q.global_position = path[i] + Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(1.6, 3.0), 0)
		q.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
	# the Glowworm Gallery: tiny blue lights on the ceiling (one MultiMesh)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var dot := SphereMesh.new()
	dot.radius = 0.035
	dot.height = 0.07
	mm.mesh = dot
	mm.instance_count = 900
	for k in mm.instance_count:
		var i := _at(rng.randf_range(0.22, 0.45))
		var a := rng.randf_range(0.6, PI - 0.6)
		var c: Vector3 = path[i]
		var fwd: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := fwd.cross(Vector3.UP).normalized()
		mm.set_instance_transform(k, Transform3D(Basis(), c + side * cos(a) * 3.0 + Vector3.UP * (1.0 + sin(a) * 2.6)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.4, 0.85, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.35, 0.8, 1.0)
	glow.emission_energy_multiplier = 4.0
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmi.material_override = glow
	root.add_child(mmi)
	_light(path[_at(0.33)] + Vector3(0, 2.5, 0), Color(0.35, 0.7, 1.0), 1.5, 14.0)
	# the Crystal Hall: clusters of glowing crystals on the floor and walls
	var cols := [Color(0.7, 0.35, 1.0), Color(0.3, 0.8, 1.0), Color(0.95, 0.4, 0.85)]
	for k in 14:
		var t := rng.randf_range(0.47, 0.64)
		var i := _at(t)
		var c: Vector3 = path[i]
		var fwd: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := fwd.cross(Vector3.UP).normalized()
		var at := c + side * rng.randf_range(-5.0, 5.0) + Vector3(0, 0.1, 0)
		_crystals(at, cols[k % 3], rng)
	for k in 3:
		_light(path[_at(0.5 + k * 0.05)] + Vector3(0, 2.0, 0), cols[k], 2.2, 13.0)
	_light(path[_at(0.75)] + Vector3(0, 1.8, 0), Color(0.55, 0.45, 0.8), 0.9, 8.0)
	# the Heart: a pedestal; story.gd puts the fourth shard on it while that is the goal
	heart = path[_at(0.95)]
	var rockm := StandardMaterial3D.new()
	rockm.albedo_color = Color(0.4, 0.37, 0.42)
	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.6
	cyl.bottom_radius = 0.9
	cyl.height = 1.0
	ped.mesh = cyl
	ped.material_override = rockm
	root.add_child(ped)
	ped.global_position = heart + Vector3(0, 0.5, 0)
	_light(heart + Vector3(0, 3.0, 0), Color(1.0, 0.8, 0.4), 2.0, 12.0)
	for k in 8:
		_crystals(heart + Vector3(cos(k * 0.8) * 4.5, 0.0, sin(k * 0.8) * 4.5), cols[k % 3], rng)
	if story and story.get("_shard4"):
		var s4: Node3D = story._shard4
		if s4.get_parent():
			s4.get_parent().remove_child(s4)
		root.add_child(s4)
		s4.global_position = heart + Vector3(0, 1.7, 0)
		s4.visible = story.step < story._steps().size() and String(story._steps()[story.step].goal) == "shard4"


func _crystals(at: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.6
	m.metallic = 0.3
	m.roughness = 0.15
	for k in rng.randi_range(3, 6):
		var c := MeshInstance3D.new()
		var pm := PrismMesh.new()
		var h := rng.randf_range(0.5, 1.6)
		pm.size = Vector3(0.25, h, 0.25)
		c.mesh = pm
		c.material_override = m
		root.add_child(c)
		c.global_position = at + Vector3(rng.randf_range(-0.4, 0.4), h * 0.45, rng.randf_range(-0.4, 0.4))
		c.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))


func _light(at: Vector3, col: Color, e: float, r: float) -> void:
	var o := OmniLight3D.new()
	o.light_color = col
	o.light_energy = e
	o.omni_range = r
	o.shadow_enabled = false
	root.add_child(o)
	o.global_position = at
