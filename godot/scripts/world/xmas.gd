extends Node3D
## CHRISTMAS IN KOPALA (2026-12-25, cloud Claude; Josaphat's wish). From 24 December to 6 January, by the computer's own calendar, then it is gone by itself.
##   SNOW     it falls (whenever the weather says rain it falls thicker, nothing gets wet), the grass is white, the trees are powdered, and with
##            "Christmas snow: Full" roofs, pavements and streets too (shaders/snowcover.gdshader as next_pass; world/snow_map.res says where the sky is open)
##   TREE     on the plaza before JOKACHI TOWER, with lights, a star, presents (E) and two carols on the kalimba
##   LIGHTS   strings of fairy lights from lamp post to lamp post in the city, a wreath on every post near it
##   SNOWMEN, SANTA HATS on the people (and on you, from your present)
## Settings: "Christmas snow" off / light / full, "Christmas tree, lights and hats".
## After building work in the city: godot --headless --path godot -- --xmasbake --noupdate --offline   makes the snow map again.

const MAP := "res://world/snow_map.res"
const TREE_AT := Vector2(2.0, -130.0)
const FLAKES := 6500
const COLS := [Color(1.0, 0.72, 0.25), Color(1.0, 0.16, 0.12), Color(0.2, 0.95, 0.3), Color(0.25, 0.5, 1.0), Color(1.0, 0.85, 0.55)]
const GIFT_ALL := 250
const GIFT_BUNNY := 2512
const DECOR_R := 330.0                     # lights and wreaths this far round the tree

var main: Node
var player: Node3D
var tree: Node3D
var decor: Node3D
var fall: MultiMeshInstance3D
var strings := 0
var wreaths := 0
var snowy_trees := 0
var _fmat: ShaderMaterial
var _bulb: ShaderMaterial
var _cover := {}                           # material -> its snow pass
var _ground: Array = []                    # [StandardMaterial3D, its own texture]
var _snow_tex: ImageTexture
var _map: ImageTexture
var _light: OmniLight3D
var _music: AudioStreamPlayer3D
var _hat_mesh: ArrayMesh
var _hats: Array = []
var _hat_t := 0.0
var _state := [-1, false]
var _save := {}
var _slot := ""
var inside: Node3D                          # scripts/world/xmas_inside.gd: every room you come into
var doors := 0
var prints := 0                            # footprints made (tests)
var _heights: Image
var _pm: MultiMesh
var _pmat: ShaderMaterial
var _pi := 0
var _now := 0.0
var _foot := {}
var _puff: Array = []
var _white := {}                           # collider -> is it grass (white with Light too)


static func season(m: Node) -> bool:
	if m._args.has("xmastest") or m._args.has("xmasdemo") or m._args.has("xmasbake") or (m._args.has("bench") and m._args.has("xmas")):
		return true
	if m._args.has("noxmas") or not m._plays_online():
		return false
	var d := Time.get_date_dict_from_system()
	return (int(d.month) == 12 and int(d.day) >= 24) or (int(d.month) == 1 and int(d.day) <= 6)


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Christmas"
	if ResourceLoader.exists(MAP):
		_heights = load(MAP)
		_map = ImageTexture.create_from_image(_heights)
	_falling()
	_find_ground()
	_decorate()
	_house_doors()
	_footprints()
	inside = preload("res://scripts/world/xmas_inside.gd").new()
	add_child(inside)
	inside.setup(main, self)
	Settings.changed.connect(_apply)
	_apply()


func ground(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -20.0, z), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return float(h.position.y) if not h.is_empty() else 0.0


func _apply() -> void:
	var want := [int(Settings.snow) if _map else 0, bool(Settings.xmas)]
	if want == _state:
		return
	_state = want
	main.weather.snowing = want[0] > 0
	for g in _ground:
		(g[0] as StandardMaterial3D).albedo_texture = _snow_tex if want[0] > 0 else g[1]
	for m in _cover:
		(m as Material).next_pass = _cover[m] if want[0] == 2 else null
	var trees: Node = main.find_children("*", "Node3D", true, false).filter(func(n): return n.get_script() == preload("res://scripts/trees.gd")).pop_front()
	var cache: Dictionary = trees._wind_cache if trees else {}
	snowy_trees = cache.size() if want[0] > 0 else 0
	for src in cache:
		var tm: Mesh = cache[src]
		for i in tm.get_surface_count():
			if tm.surface_get_material(i) is ShaderMaterial:
				(tm.surface_get_material(i) as ShaderMaterial).set_shader_parameter("snow", 0.85 if want[0] > 0 else 0.0)
	decor.visible = want[1]
	decor.process_mode = Node.PROCESS_MODE_INHERIT if want[1] else Node.PROCESS_MODE_DISABLED
	for b in decor.find_children("*", "StaticBody3D", true, false):
		(b as StaticBody3D).collision_layer = 1 if want[1] else 0
	_music.stream_paused = not want[1]
	inside.show_all(want[1])
	if want[0] == 0:
		for i in PRINTS:
			_pm.set_instance_custom_data(i, Color(-1000.0, 0, 0))


# ------------------------------------------------------------------ snow
func _falling() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	_fmat = ShaderMaterial.new()
	_fmat.shader = preload("res://shaders/snowfall.gdshader")
	_fmat.set_shader_parameter("snow_map", _map)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = _fmat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = FLAKES
	for i in FLAKES:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf(), rng.randf(), rng.randf())))
	mm.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1500, 10000))
	fall = MultiMeshInstance3D.new()
	fall.name = "Flakes"
	fall.multimesh = mm
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fall)


## the grass: one shared material per texture gets a snow texture instead. Everything else that belongs to the world gets the snow pass (full only).
func _find_ground() -> void:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var ns := FastNoiseLite.new()
	ns.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ns.frequency = 0.02
	var noise := ns.get_seamless_image(256, 256)
	for y in 256:
		for x in 256:
			var v := 0.86 + 0.12 * noise.get_pixel(x, y).r
			img.set_pixel(x, y, Color(v * 0.95, v * 0.975, v * 1.02))
	img.generate_mipmaps()
	_snow_tex = ImageTexture.create_from_image(img)
	var seen := {}
	for mi: MeshInstance3D in main.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_inside_tree():
			continue
		var path := String(main.get_path_to(mi))
		if path.contains("Christmas") or path.contains("Vault") or path.contains("Player") or mi.global_position.y > 200.0:
			continue
		var world_part := false
		var up: Node = mi
		while up != null and up != main:
			if up == main.roadnet or up == main.yards or up == main.villas or String(up.scene_file_path).begins_with("res://world/world_"):
				world_part = true
				break
			up = up.get_parent()
		if not world_part:
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(i)
			if m == null or seen.has(m):
				continue
			seen[m] = true
			var land := String(up.scene_file_path).contains("terrain")
			if m is StandardMaterial3D:
				var s := m as StandardMaterial3D
				if s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or s.albedo_color.a < 0.99 or s.emission_enabled:
					continue
				if land and s.albedo_texture:
					_ground.append([s, s.albedo_texture])
					continue
			elif not (m is ShaderMaterial and up == main.roadnet):
				continue
			if String(up.scene_file_path).contains("water") or m.next_pass != null:
				continue
			var c := ShaderMaterial.new()
			c.shader = preload("res://shaders/snowcover.gdshader")
			c.set_shader_parameter("snow_map", _map)
			c.set_shader_parameter("cover", 0.42 if m is ShaderMaterial and (m as ShaderMaterial).shader == main.roadnet.ROAD_SHADER else 0.95)
			_cover[m] = c


# ------------------------------------------------------------------ building bits
var _st: SurfaceTool


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	for q in [[a, ca], [b, cb], [c, cc]]:
		_st.set_color(q[1])
		_st.add_vertex(q[0])


func _start() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _done(rough := 0.8, glow := 0.0, two := false) -> ArrayMesh:
	_st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	if two:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = Color(1.0, 0.75, 0.25)
		m.emission_energy_multiplier = glow
	_st.set_material(m)
	return _st.commit()


## any engine mesh, painted, into the mesh that is being built
func _add(m: Mesh, t: Transform3D, col: Color, smooth := 1) -> void:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	_st.set_smooth_group(smooth)
	for i in ix:
		_st.set_color(col)
		_st.add_vertex(t * v[i])


func _ball(r: float, seg := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s


func _cone(r0: float, r1: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _torus(r: float, w: float, n := 20) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - w
	t.outer_radius = r + w
	t.rings = n
	t.ring_segments = 8
	return t


func _show(m: Mesh, parent: Node3D, at := Vector3.ZERO, far := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	parent.add_child(mi)
	mi.position = at
	mi.visibility_range_end = far
	return mi


func _t(p: Vector3, b := Basis()) -> Transform3D:
	return Transform3D(b, p)


func _body(parent: Node3D, sh: Shape3D, at: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	c.shape = sh
	b.add_child(c)
	parent.add_child(b)
	b.position = at


func _bulbs(at: Array, parent: Node3D, r: float, far: float) -> void:              # at: [Vector3, Color]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _ball(r, 6)
	(mm.mesh as SphereMesh).material = _bulb
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, _t(at[i][0]))
		mm.set_instance_color(i, at[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	parent.add_child(mi)


# ------------------------------------------------------------------ the decorations
func _decorate() -> void:
	decor = Node3D.new()
	decor.name = "Decor"
	add_child(decor)
	_bulb = ShaderMaterial.new()
	_bulb.shader = preload("res://shaders/fairylight.gdshader")
	_make_tree()
	_garlands()
	for s in [[TREE_AT + Vector2(-7.0, 5.0), 0], [TREE_AT + Vector2(7.5, 3.5), 1]]:
		_snowman(s[0], TREE_AT + Vector2(0, 40), s[1])
	for nm in ["beach", "mall", "town", "park"]:                       # one near every place you travel to; the one on the beach is on holiday
		if main.spots.has(nm):
			var sp: Dictionary = main.spots[nm]
			var a := float(sp.get("yaw", 0.0))
			var f := Vector2(-sin(a), -cos(a))
			var at := Vector2(float(sp.x), float(sp.z)) + f * 6.5 + Vector2(-f.y, f.x) * 3.2
			_snowman(at, Vector2(float(sp.x), float(sp.z)), 2 if nm == "beach" else 0)


func _make_tree() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2512
	tree = Node3D.new()
	tree.name = "Tree"
	decor.add_child(tree)
	tree.position = Vector3(TREE_AT.x, ground(TREE_AT.x, TREE_AT.y), TREE_AT.y)
	_start()
	var N := 22
	var lights: Array = []
	var tiers := 9
	for i in tiers:                                                     # skirts of branches with snow on their tips
		var u := float(i) / (tiers - 1)
		var r := lerpf(3.5, 0.75, u)
		var y := lerpf(1.7, 11.0, u)
		var h := lerpf(2.3, 1.9, u)
		var off := rng.randf() * TAU
		for k in N:
			var a0 := off + TAU * k / N
			var a1 := off + TAU * (k + 1) / N
			var am := (a0 + a1) * 0.5
			var rr := r * rng.randf_range(0.88, 1.08)
			var top := Vector3(0, y + h, 0)
			var in0 := Vector3(sin(a0) * r * 0.62, y + h * 0.34, cos(a0) * r * 0.62)
			var in1 := Vector3(sin(a1) * r * 0.62, y + h * 0.34, cos(a1) * r * 0.62)
			var tip := Vector3(sin(am) * rr, y - 0.1, cos(am) * rr)
			var g := Color(0.05, 0.26, 0.12).lerp(Color(0.10, 0.36, 0.17), rng.randf())
			var w := Color(0.82, 0.88, 0.95)
			_tri(top, in1, in0, g.darkened(0.3), g, g)
			_tri(in0, in1, tip, g.lerp(w, 0.22), g.lerp(w, 0.22), w)
			_tri(in1, in0, tip, g.darkened(0.55), g.darkened(0.55), g.darkened(0.3))
		for k in int(lerpf(30, 8, u)):                                   # the lights wind round every skirt
			var a := TAU * k / int(lerpf(30, 8, u)) + i * 0.7
			lights.append([Vector3(sin(a) * r * 0.86, y + h * 0.12 + 0.1, cos(a) * r * 0.86), COLS[(k + i) % COLS.size()]])
	_show(_done(0.9, 0.0, true), tree, Vector3.ZERO, 500.0)
	_bulbs(lights, tree, 0.075, 420.0)
	_start()                                                            # trunk, tub, baubles, presents: one mesh
	_add(_cone(0.42, 0.34, 2.2, 14), _t(Vector3(0, 1.3, 0)), Color(0.24, 0.15, 0.09))
	_add(_box(Vector3(2.4, 0.75, 2.4)), _t(Vector3(0, 0.37, 0)), Color(0.55, 0.09, 0.08), 0xFFFFFFFF)
	_add(_box(Vector3(2.5, 0.12, 2.5)), _t(Vector3(0, 0.78, 0)), Color(0.9, 0.68, 0.25), 0xFFFFFFFF)
	for i in 64:
		var u := pow(rng.randf(), 1.4)
		var a := rng.randf() * TAU
		var r := lerpf(3.2, 0.7, u) * rng.randf_range(0.86, 0.98)
		_add(_ball(rng.randf_range(0.13, 0.2), 10), _t(Vector3(sin(a) * r, lerpf(1.75, 11.4, u) + 0.1, cos(a) * r)), [Color(0.85, 0.08, 0.1), Color(1.0, 0.72, 0.2), Color(0.9, 0.92, 0.98), Color(0.12, 0.3, 0.75)][i % 4])
	var paper := [Color(0.80, 0.10, 0.12), Color(0.10, 0.45, 0.22), Color(0.15, 0.28, 0.65), Color(0.95, 0.93, 0.88), Color(0.55, 0.2, 0.6), Color(0.95, 0.55, 0.7)]
	for i in 19:
		var a := TAU * i / 19.0 + rng.randf() * 0.2
		var r := rng.randf_range(2.0, 3.5)
		_present(Vector3(sin(a) * r, 0, cos(a) * r), Vector3(rng.randf_range(0.4, 0.85), rng.randf_range(0.3, 0.75), rng.randf_range(0.4, 0.85)), rng.randf() * TAU, paper[i % paper.size()], Color(1.0, 0.78, 0.3) if i % 3 else Color(0.95, 0.95, 0.98))
	_present(Vector3(0.6, 0, 3.9), Vector3(1.25, 1.0, 1.1), 0.25, Color(1.0, 0.72, 0.82), Color(1.0, 0.76, 0.25))
	_show(_done(0.35), tree, Vector3.ZERO, 300.0)
	var tag := Label3D.new()
	tag.text = "For Bunny\nfrom Penguin"
	tag.font_size = 64
	tag.pixel_size = 0.0026
	tag.outline_size = 14
	tag.modulate = Color(0.45, 0.1, 0.2)
	tag.outline_modulate = Color(1, 0.97, 0.92)
	tag.visibility_range_end = 25.0
	tree.add_child(tag)
	tag.position = Vector3(0.6, 0.5, 3.9) + Basis(Vector3.UP, 0.25) * Vector3(0.3, 0.06, 0.58)
	tag.rotation.y = 0.25
	_start()                                                            # the star
	for s in [-1.0, 1.0]:
		for k in 10:
			var a := TAU * k / 10.0
			var b := TAU * (k + 1) / 10.0
			var ra := 0.85 if k % 2 == 0 else 0.36
			var rb := 0.36 if k % 2 == 0 else 0.85
			var p := Vector3(sin(a) * ra, cos(a) * ra, 0)
			var q := Vector3(sin(b) * rb, cos(b) * rb, 0)
			var c := Vector3(0, 0, 0.22 * s)
			var g := Color(1.0, 0.8, 0.3)
			if s > 0:
				_tri(c, p, q, g, g, g)
			else:
				_tri(c, q, p, g, g, g)
	_st.set_smooth_group(0xFFFFFFFF)
	var star := _show(_done(0.3, 1.6, true), tree, Vector3(0, 13.55, 0), 700.0)
	star.name = "Star"
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.75, 0.42)
	_light.omni_range = 20.0
	_light.light_energy = 0.0
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 90.0
	tree.add_child(_light)
	_light.position = Vector3(0, 5.0, 5.2)
	var cy := CylinderShape3D.new()
	cy.radius = 2.0
	cy.height = 3.0
	_body(tree, cy, Vector3(0, 1.5, 0))
	_music = AudioStreamPlayer3D.new()
	var s: AudioStreamOggVorbis = load("res://audio/story/carols.ogg")
	s.loop = true
	_music.stream = s
	_music.bus = "Ambience"
	_music.unit_size = 9.0
	_music.max_distance = 60.0
	_music.volume_db = -2.0
	tree.add_child(_music)
	_music.position = Vector3(0, 3, 0)
	_music.play()


func _present(p: Vector3, s: Vector3, yaw: float, col: Color, rib: Color) -> void:
	var b := Basis(Vector3.UP, yaw)
	var c := p + Vector3(0, s.y * 0.5, 0)
	_add(_box(s), _t(c, b), col, 0xFFFFFFFF)
	_add(_box(Vector3(s.x * 0.16, s.y + 0.02, s.z + 0.02)), _t(c, b), rib, 0xFFFFFFFF)
	_add(_box(Vector3(s.x + 0.02, s.y + 0.02, s.z * 0.16)), _t(c, b), rib, 0xFFFFFFFF)
	for k in [-1.0, 1.0]:
		_add(_torus(s.x * 0.16, s.x * 0.05, 10), _t(p + Vector3(0, s.y + s.x * 0.10, 0) + b * Vector3(k * s.x * 0.16, 0, 0), b * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.BACK, k * 0.5)), rib)


var _wreath: ArrayMesh
func wreath() -> ArrayMesh:
	if _wreath == null:
		_start()
		_add(_torus(0.42, 0.11, 16), _t(Vector3.ZERO, Basis(Vector3.RIGHT, PI * 0.5)), Color(0.08, 0.33, 0.14))
		for k in 9:
			var a := TAU * k / 9.0
			_add(_ball(0.055, 6), _t(Vector3(sin(a) * 0.42, cos(a) * 0.42, 0.1)), Color(0.85, 0.07, 0.08))
		for k in [-1.0, 1.0]:
			_add(_box(Vector3(0.26, 0.17, 0.05)), _t(Vector3(k * 0.14, -0.42, 0.13), Basis(Vector3.BACK, k * 0.35)), Color(0.85, 0.07, 0.08), 0xFFFFFFFF)
			_add(_box(Vector3(0.09, 0.32, 0.04)), _t(Vector3(k * 0.08, -0.62, 0.12), Basis(Vector3.BACK, k * 0.3)), Color(0.75, 0.05, 0.07), 0xFFFFFFFF)
		_wreath = _done(0.7)
	return _wreath


## strings of lights from post to post, and a wreath on every post near the tree
func _garlands() -> void:
	var tops: Array = []
	var bases: Array = main.lamps.bases if main.lamps else []
	var lampat: Array = main.lamps.lamps if main.lamps else []
	var cells := {}
	for b: Vector3 in bases:
		if Vector2(b.x, b.z).distance_to(TREE_AT) > DECOR_R:
			continue
		var arm := Vector3.ZERO                                          # the side of the post the lamp hangs over: the road
		for l: Vector3 in lampat:
			if Vector2(l.x - b.x, l.z - b.z).length() < 2.2:
				arm = Vector3(l.x - b.x, 0, l.z - b.z).normalized()
				break
		tops.append([b, arm])
		var c := Vector2i(floori(b.x / 160.0), floori(b.z / 160.0))
		if not cells.has(c):
			cells[c] = {"w": [], "b": []}
		for side in [1.0, -1.0]:                                         # one for each way you come along the road
			var dir: Vector3 = arm.cross(Vector3.UP) * side
			if dir.length() > 0.5:
				cells[c].w.append(_t(b + Vector3(0, 3.5, 0) + dir * 0.2, Basis(Vector3.UP, atan2(dir.x, dir.z))))
	wreaths = tops.size()
	var done := {}
	_start()
	for i in tops.size():
		var near: Array = []
		for j in tops.size():
			var d: float = (tops[i][0] as Vector3).distance_to(tops[j][0])
			if j != i and d > 9.0 and d < 36.0:
				near.append([d, j])
		near.sort_custom(func(a, b): return a[0] < b[0])
		for q in near.slice(0, 2):
			var key := Vector2i(mini(i, q[1]), maxi(i, q[1]))
			if done.has(key):
				continue
			done[key] = true
			var p0: Vector3 = tops[i][0] + Vector3(0, 5.35, 0)
			var p1: Vector3 = tops[q[1]][0] + Vector3(0, 5.35, 0)
			var rq := PhysicsRayQueryParameters3D.create(p0.lerp(p1, 0.03), p1.lerp(p0, 0.03), 1)
			if not get_world_3d().direct_space_state.intersect_ray(rq).is_empty():
				continue                                                   # a house or a shelter stands between them
			var n := int(float(q[0]) / 0.95)
			var c := Vector2i(floori(p0.x / 160.0), floori(p0.z / 160.0))
			var prev := p0
			for k in range(1, n + 1):
				var u := float(k) / n
				var p := p0.lerp(p1, u) - Vector3(0, float(q[0]) * 0.13 * u * (1.0 - u), 0)
				var side := (p - prev).cross(Vector3.UP).normalized() * 0.012
				var dk := Color(0.06, 0.09, 0.07)
				_tri(prev - side, prev + side, p + side, dk, dk, dk)
				_tri(prev - side, p + side, p - side, dk, dk, dk)
				if k < n:
					cells[c].b.append([p - Vector3(0, 0.07, 0), COLS[(k + strings) % COLS.size()]])
				prev = p
			strings += 1
	if strings > 0:
		var w := _show(_done(0.9, 0.0, true), decor)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in cells:
		if cells[c].b.size() > 0:
			_bulbs(cells[c].b, decor, 0.065, 0.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = wreath()
		mm.instance_count = cells[c].w.size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, cells[c].w[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor.add_child(mi)


## kind 0 top hat, 1 Santa hat, 2 on holiday: sunglasses and a straw hat
func _snowman(at: Vector2, look: Vector2, kind: int) -> void:
	var g := ground(at.x, at.y)
	_start()
	var w := Color(0.93, 0.95, 1.0)
	_add(_ball(0.62, 18), _t(Vector3(0, 0.5, 0)), w)
	_add(_ball(0.45, 18), _t(Vector3(0, 1.25, 0)), w)
	_add(_ball(0.32, 18), _t(Vector3(0, 1.85, 0)), w)
	_add(_cone(0.06, 0.0, 0.34, 8), _t(Vector3(0, 1.85, 0.45), Basis(Vector3.RIGHT, PI * 0.5)), Color(1.0, 0.45, 0.1))
	var bk := Color(0.04, 0.04, 0.05)
	for k in [-1.0, 1.0]:
		if kind == 2:
			_add(_ball(0.1, 10), _t(Vector3(k * 0.12, 1.94, 0.28), Basis().scaled(Vector3(1, 0.8, 0.35))), bk)
		else:
			_add(_ball(0.045, 8), _t(Vector3(k * 0.12, 1.94, 0.28)), bk)
		_add(_cone(0.03, 0.02, 0.8, 6), _t(Vector3(k * 0.72, 1.5, 0), Basis(Vector3.BACK, -k * 1.05)), Color(0.3, 0.19, 0.1))
	for y in [1.08, 1.28, 1.47]:
		_add(_ball(0.05, 8), _t(Vector3(0, y, 0.44 if y < 1.4 else 0.38)), bk)
	for k in 5:
		_add(_ball(0.022, 6), _t(Vector3((k - 2) * 0.055, 1.74 + absf(k - 2) * 0.018, 0.30)), bk)
	_add(_torus(0.31, 0.07, 18), _t(Vector3(0, 1.6, 0)), Color(0.8, 0.1, 0.12) if kind != 2 else Color(0.1, 0.6, 0.6))
	if kind == 0:
		_add(_cone(0.38, 0.38, 0.04, 18), _t(Vector3(0, 2.11, 0)), bk)
		_add(_cone(0.23, 0.25, 0.36, 18), _t(Vector3(0, 2.3, 0)), bk)
		_add(_cone(0.24, 0.24, 0.07, 18), _t(Vector3(0, 2.16, 0)), Color(0.8, 0.1, 0.12))
	elif kind == 1:
		_hat_into(_t(Vector3(0, 2.02, 0), Basis().scaled(Vector3.ONE * 1.15)))
	else:
		_add(_cone(0.5, 0.46, 0.04, 18), _t(Vector3(0, 2.1, 0)), Color(0.88, 0.72, 0.4))
		_add(_cone(0.25, 0.2, 0.2, 18), _t(Vector3(0, 2.2, 0)), Color(0.88, 0.72, 0.4))
	var mi := _show(_done(0.85), decor, Vector3(at.x, g, at.y), 160.0)
	mi.rotation.y = atan2(look.x - at.x, look.y - at.y)
	var cy := CylinderShape3D.new()
	cy.radius = 0.5
	cy.height = 2.0
	_body(decor, cy, Vector3(at.x, g + 1.0, at.y))


# ------------------------------------------------------------------ the front doors
## a wreath on every door in Mini Town and Kopala Heights, and an arch of lights round it
func _house_doors() -> void:
	var space := get_world_3d().direct_space_state
	var where: Array = []                                                # [a point before the door, the way to the door]
	for h in main.homes.homes:
		where.append([h.step, Vector3(-sin(float(h.yaw)), 0, -cos(float(h.yaw)))])
	for v in main.villas.villas if main.villas else []:
		var to: Vector3 = v.door - v.step
		where.append([v.step, Vector3(to.x, 0, to.z).normalized()])
	var cells := {}
	for w in where:
		var o: Vector3 = w[0] + Vector3(0, 1.62, 0)
		var q := PhysicsRayQueryParameters3D.create(o - w[1] * 0.5, o + w[1] * 7.0, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf(hit.normal.y) > 0.3:
			continue
		doors += 1
		var n := Vector3(hit.normal.x, 0, hit.normal.z).normalized()
		var b := Basis(Vector3.UP, atan2(n.x, n.z))
		var at: Vector3 = hit.position + n * 0.05
		var c := Vector2i(floori(at.x / 120.0), floori(at.z / 120.0))
		if not cells.has(c):
			cells[c] = {"w": [], "b": []}
		cells[c].w.append(_t(at, b.scaled(Vector3.ONE * 0.62)))
		var y0: float = (w[0] as Vector3).y + 0.15
		var lift := 0.0                                                    # the door lies back in its frame: the lights go on the wall
		for q2 in [[-0.8, 1.5], [0.8, 1.5], [0.0, 2.32]]:
			var e: Vector3 = Vector3(at.x, y0 + q2[1], at.z) + b * Vector3(q2[0], 0, 0)
			var z := space.intersect_ray(PhysicsRayQueryParameters3D.create(e + n * 0.9, e - n * 0.3, 1))
			if not z.is_empty():
				lift = maxf(lift, ((z.position as Vector3) - at).dot(n))
		for k in 27:                                                       # up one side, over the top, down the other
			var u := float(k) / 26.0 * 6.0
			var p := Vector3(-0.72, u, 0) if u < 2.28 else (Vector3(-0.72 + (u - 2.28), 2.28, 0) if u < 3.72 else Vector3(0.72, 6.0 - u, 0))
			cells[c].b.append([Vector3(at.x, y0, at.z) + b * p * Vector3(1.0, 1.0, 1.0) + n * (lift + 0.04), COLS[k % COLS.size()]])
	for c in cells:
		_bulbs(cells[c].b, decor, 0.05, 0.0)
		_many(wreath(), cells[c].w, decor)


func _many(m: Mesh, at: Array, parent: Node3D, far := 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	parent.add_child(mi)
	return mi


# ------------------------------------------------------------------ footprints: everybody's, pressed into the snow, for four minutes
const PRINTS := 700


func _footprints() -> void:
	_pmat = ShaderMaterial.new()
	_pmat.shader = preload("res://shaders/snowprint.gdshader")
	_pmat.render_priority = 3
	var pl := PlaneMesh.new()
	pl.size = Vector2(1, 1)
	pl.material = _pmat
	_pm = MultiMesh.new()
	_pm.transform_format = MultiMesh.TRANSFORM_3D
	_pm.use_custom_data = true
	_pm.mesh = pl
	_pm.instance_count = PRINTS
	for i in PRINTS:
		_pm.set_instance_transform(i, _t(Vector3(0, -900, 0)))
		_pm.set_instance_custom_data(i, Color(-1000.0, 0, 0))
	_pm.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1500, 10000))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Footprints"
	mi.multimesh = _pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for i in 6:                                                            # a little snow kicked up by every step
		var c := CPUParticles3D.new()
		c.one_shot = true
		c.emitting = false
		c.explosiveness = 1.0
		c.amount = 9
		c.lifetime = 0.6
		c.direction = Vector3.UP
		c.spread = 60.0
		c.gravity = Vector3(0, -5.0, 0)
		c.initial_velocity_min = 0.6
		c.initial_velocity_max = 1.5
		c.scale_amount_min = 0.5
		var b := _ball(0.028, 6)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.97, 1.0)
		b.material = m
		c.mesh = b
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		_puff.append(c)


## is there snow underfoot at p: under the open sky, and grass (Light) or anything but the beach (Full)
func snowy(p: Vector3) -> bool:
	if _state[0] < 1 or _heights == null:
		return false
	var x := int(p.x + 520.0)
	var z := int(p.z + 520.0)
	if x < 0 or z < 0 or x >= _heights.get_width() or z >= _heights.get_height() or absf(_heights.get_pixel(x, z).r - p.y) > 0.6:
		return false
	if Settings.beach_sand and p.x > main.beach.sea_x(p.z) - 38.0:
		return false
	return _state[0] == 2 or _hit(p).get("grass", false)


func _hit(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p - Vector3(0, 0.7, 0), 1, [player.get_rid()])
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty():
		return {}
	var id: int = h.collider.get_instance_id()
	if not _white.has(id):
		var up: Node = h.collider
		while up != null and not String(up.scene_file_path).contains("world_terrain"):
			up = up.get_parent()
		_white[id] = up != null
	return {"at": h.position, "n": h.normal, "grass": _white[id]}


func step(p: Vector3, fwd: Vector3, who: Node) -> bool:
	if not snowy(p):
		return false
	var h := _hit(p)
	if h.is_empty():
		return false
	var f := Vector3(fwd.x, 0, fwd.z)
	if f.length() < 0.1:
		f = -player.global_transform.basis.z
	f = f.normalized()
	var id := who.get_instance_id() if who else 0
	_foot[id] = -float(_foot.get(id, 1.0))
	var side := f.cross(Vector3.UP) * 0.13 * float(_foot[id])
	var n: Vector3 = h.n
	var z := (-f).slide(n).normalized()
	var s := 0.52                                                          # a bit bigger than the foot: snow gives way
	var bunny := who != null and String(who.get("id") if who.get("id") != null else "").contains("bunny")
	_pm.set_instance_transform(_pi, Transform3D(Basis(n.cross(z).normalized() * s, n * s, z * s), h.at + side + n * 0.03))
	_pm.set_instance_custom_data(_pi, Color(_now, 1.0 if bunny else 0.0, float(_foot[id]), 0))
	_pi = (_pi + 1) % PRINTS
	prints += 1
	var c: CPUParticles3D = _puff[prints % _puff.size()]
	c.global_position = h.at + side
	c.restart()
	return true


# ------------------------------------------------------------------ Santa hats
func _hat_into(t: Transform3D) -> void:
	var red := Color(0.82, 0.06, 0.08)
	var wh := Color(0.96, 0.96, 0.98)
	_add(_torus(0.215, 0.06, 18), t * _t(Vector3(0, 0.02, 0)), wh)
	_add(_cone(0.215, 0.13, 0.2, 14), t * _t(Vector3(0, 0.12, 0)), red)
	_add(_cone(0.135, 0.06, 0.2, 12), t * _t(Vector3(0.05, 0.28, 0), Basis(Vector3.BACK, -0.55)), red)
	_add(_cone(0.065, 0.02, 0.16, 10), t * _t(Vector3(0.155, 0.32, 0), Basis(Vector3.BACK, -1.9)), red)
	_add(_ball(0.062, 10), t * _t(Vector3(0.235, 0.285, 0)), wh)


func hat() -> ArrayMesh:
	if _hat_mesh == null:
		_start()
		_hat_into(Transform3D())
		_hat_mesh = _done(0.85)
	return _hat_mesh


func _hat_on(ch: ChilozCharacter, on: bool) -> void:
	var head: Node3D = ch._parts.get("HEAD") if ch and is_instance_valid(ch) else null
	if head == null:
		return
	var h := head.get_node_or_null("SantaHat")
	if on and h == null:
		var mi := MeshInstance3D.new()
		mi.name = "SantaHat"
		mi.mesh = hat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 70.0
		head.add_child(mi)
		mi.position = Vector3(0, 0.175, -0.01)
		mi.rotation.x = -0.12
		_hats.append(mi)
	elif not on and h != null:
		head.remove_child(h)
		h.queue_free()


func hats_now() -> int:
	_hats = _hats.filter(func(h): return is_instance_valid(h) and h.is_inside_tree())
	return _hats.size()


func _hat_round() -> void:
	var on: bool = _state[1]
	var i := 0
	for p in main.residents.people + main.residents.staff:
		i += 1
		if i % 5 < 3:                                                      # three out of five
			_hat_on(p.char, on)
	if main.story:
		for k in main.story.npcs:
			_hat_on(main.story.npcs[k].get_meta("char"), on)
	_hat_on(player.get("character"), on and bool(_mine().get("wear", false)) and not main.story.wearing)


# ------------------------------------------------------------------ the presents
func _mine() -> Dictionary:
	if _slot != GameData.slot:
		_slot = GameData.slot
		var s = GameData.load_save("xmas")
		_save = s if s is Dictionary else {}
	return _save


func _keep() -> void:
	GameData.write_save("xmas", _save)


func _year() -> String:                                                   # January still belongs to last Christmas
	var d := Time.get_date_dict_from_system()
	return str(int(d.year) - (1 if int(d.month) < 6 else 0))


func best(p: Vector3) -> Dictionary:
	if tree == null or not _state[1]:
		return {}
	var d := p.distance_to(tree.global_position)
	if d > 5.8:
		return {}
	var m := _mine()
	var acts: Array = []
	if String(m.get("open", "")) != _year():
		acts.append({"label": "Open your present", "run": open_mine})
	var pink := p.distance_to(tree.to_global(Vector3(0.6, 0, 3.9))) < 2.6
	if pink or acts.is_empty():
		if String(Net.user.get("owner", "")) == "bunny":
			if String(m.get("bunny", "")) != _year():
				acts.push_front({"label": "Open the present from Penguin", "run": open_bunny})
		elif pink:
			acts.append({"label": "Peek at the pink one", "run": func(): main.hud.toast("It says: For Bunny, from Penguin. No peeking!", 3.5)})
	if m.has("open"):
		acts.append({"label": "Take off the Santa hat" if m.get("wear", false) else "Wear the Santa hat", "run": wear})
	return {"d": d - 1.5, "name": "THE CHRISTMAS TREE", "actions": acts} if acts.size() > 0 else {}


func _cheer() -> void:
	main.story.vault.sfx("crystal", -6.0, 1.0)
	get_tree().create_timer(0.16).timeout.connect(func(): main.story.vault.sfx("crystal", -6.0, 1.26))
	get_tree().create_timer(0.32).timeout.connect(func(): main.story.vault.sfx("crystal", -5.0, 1.5))
	for k in 3:
		main.story.finale._spark(tree, Vector3(randf_range(-1, 1), 1.2, 3.4), 46, 0.8)


func open_mine() -> void:
	if String(_mine().get("open", "")) == _year():
		return
	_save["open"] = _year()
	_save["wear"] = true
	_keep()
	main.game.inv.add_money(GIFT_ALL, "christmas")
	_hat_t = 0.0
	_cheer()
	main.hud.toast("Merry Christmas! K%d and a Santa hat. It suits you." % GIFT_ALL, 5.0)


func open_bunny() -> void:
	if String(_mine().get("bunny", "")) == _year():
		return
	_save["bunny"] = _year()
	_keep()
	main.game.inv.add_money(GIFT_BUNNY, "christmas")
	_cheer()
	main.hud.toast("Merry Christmas, Bunny! K%d from Penguin. And look up: he made it snow for you." % GIFT_BUNNY, 8.0)


func wear() -> void:
	_mine()["wear"] = not bool(_save.get("wear", false))
	_keep()
	_hat_t = 0.0


func _process(dt: float) -> void:
	if main == null:
		return
	var cam := get_viewport().get_camera_3d()
	var y := cam.global_position.y if cam else 0.0
	var under: bool = main.water != null and (main.water.underwater or (main.oceanarium != null and main.oceanarium.down()))
	var a: float = main.weather.flakes * (1.0 if Settings.preset == "high" else 0.75)
	fall.visible = _state[0] > 0 and a > 0.01 and not under and y > -2.0 and y < 420.0
	_fmat.set_shader_parameter("amount", a)
	_fmat.set_shader_parameter("shelter", main.sound.indoor if main.sound else 0.0)
	_now += dt
	_pmat.set_shader_parameter("now", _now)
	var n: float = main.night
	_bulb.set_shader_parameter("night", n)
	_light.light_energy = n * 3.2
	if _state[1] and tree:
		(tree.get_node("Star") as Node3D).rotation.y += dt * 0.4
	_hat_t -= dt
	if _hat_t <= 0.0:
		_hat_t = 1.5
		_hat_round()
