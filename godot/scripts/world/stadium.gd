extends Node3D
## KOPALA STADIUM. Replaces the old town football pitch.
##
## Layout (local space: origin = pitch centre, +X = east, +Z = "north", the entrance side by the road):
##   pitch 105 x 68 + 5 m run-off, N/S stands 18 m deep (22 rows), E/W stands 10 m deep (12 rows).
##   Each stand is built in its own frame: s = along the stand, d = away from the pitch.
## Static geometry is merged per material, repeats are MultiMeshes, collision is boxes only.
## Public: setup(m), best(pos) (the "press E" offer), kick(dir, power), self_test(), force_match.

signal goal_scored(home: int, away: int)

const CENTER := Vector2(-200.0, -110.0)
const BOUNDS_MIN := Vector2(-271.0, -169.0)      # x, z
const BOUNDS_MAX := Vector2(-131.0, -51.0)
const PL := 105.0
const PW := 68.0
const HL := PL * 0.5
const HW := PW * 0.5
const APRON_X := HL + 5.0
const APRON_Z := HW + 5.0
const ROW_D := 0.8
const ROW_H := 0.45
const ROWS_LONG := 22
const ROWS_END := 12
const SEAT_STEP := 0.5
const AISLE_EVERY := 12.0
const AISLE_HW := 0.6
const TUNNEL_HW := 2.6
const BRIDGE_ROW := 8                  # rows from here up pass over the gate tunnels
const GOAL_HW := 3.66
const GOAL_H := 2.44
const GOAL_DEPTH := 2.0
const BALL_R := 0.22
const PITCH_Y := 0.08                  # clear of the terrain, so they never flicker through each other
const PAVE_Y := 0.12                  # 2026-12-22: 0.06 -> 0.12, the ground rises 6 cm at the south-east corner (flicker)
const PEN_X := HL - 11.0
const LAYER_WORLD := 1
const LAYER_PITCH_ONLY := 64           # ball walls (nets, boards): the player walks through them
const LAYER_BALL := 128
const GREEN := Color("12753b")
const GOLD := Color("f2b705")
const WHITE := Color("f4f4f0")
const FONT := {
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
}

## True where the stadium stands (its whole footprint). Trees, street lights and the baked old pitch,
## stand and floodlight tower are kept out of here (scripts/trees.gd, scripts/life/lamps.gd, tools/world_import.gd).
static func covers(x: float, z: float) -> bool:
	return x > BOUNDS_MIN.x and x < BOUNDS_MAX.x and z > BOUNDS_MIN.y and z < BOUNDS_MAX.y


var main: Node
var gates: Array[Node3D] = []
var seat_count := 0
var score_home := 0
var score_away := 0
var force_match := false               # testing: play a match now (also `-- --match`)
var match_on := false
var lights_on := false
var ball: RigidBody3D
var forecourt: Node3D                  # the entrance square on Stadium Avenue (forecourt.gd)

var _base := 0.0
var _pitch_node: Node3D                # the old town_pitch, if found
var _st := {}                          # material key -> SurfaceTool
var _mats := {}                        # material key -> Material
var _solid: StaticBody3D
var _ball_walls: StaticBody3D
var _spots: Array[SpotLight3D] = []
var _bank_mat: StandardMaterial3D
var _lamp_mat: StandardMaterial3D
var _letter_mat: StandardMaterial3D    # the white KOPALA seats glow softly under floodlights
var _crowd: Array[MultiMeshInstance3D] = []
var _crowd_mat: ShaderMaterial
var _seat_points: Array[Vector3] = []
var _score_label: Label3D
var _clock_label: Label3D
var _rng := RandomNumberGenerator.new()

# match and practice state (all local space, x/z as Vector2)
var _players: Array[Dictionary] = []   # {team, home: Vector2, pos: Vector2, cd: float, gk: bool}
var _bodies: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _keeper: Node3D                    # the practice keeper for penalties
var _pen_side := 0                     # -1 west goal, +1 east goal, 0 none set up
var _pen_live := 0.0                   # > 0 while a taken penalty is still in play
var _keeper_guess := 0.0
var _keeper_wait := 0.0
var _goal_wait := 0.0                  # > 0 after a goal, before the ball goes back
var _still := 0.0


func setup(m: Node) -> void:
	main = m
	name = "KopalaStadium"
	_rng.seed = 2026
	_base = _find_ground()
	global_position = Vector3(CENTER.x, _base, CENTER.y)
	_pitch_node = main.find_child("town_pitch", true, false) as Node3D
	if _pitch_node:
		_pitch_node.visible = false
	_make_materials()
	_solid = _body(LAYER_WORLD)
	_ball_walls = _body(LAYER_PITCH_ONLY)
	_build_pitch()
	_build_goals()
	_build_stand("North", Vector3(0, 0, APRON_Z), 0.0, APRON_X * 2.0, ROWS_LONG)
	_build_stand("South", Vector3(0, 0, -APRON_Z), PI, APRON_X * 2.0, ROWS_LONG)
	_build_stand("East", Vector3(APRON_X, 0, 0), PI * 0.5, APRON_Z * 2.0, ROWS_END)
	_build_stand("West", Vector3(-APRON_X, 0, 0), -PI * 0.5, APRON_Z * 2.0, ROWS_END)
	_build_pitchside()
	_build_outside()
	forecourt = preload("res://scripts/world/forecourt.gd").new()
	add_child(forecourt)
	forecourt.setup(m, _ball_material())
	_build_floodlights()
	_build_scoreboard()
	_commit_geometry()
	_build_crowd()
	_build_ball()
	_build_players()
	force_match = force_match or OS.get_cmdline_user_args().has("--match")
	if main.spots is Dictionary:
		main.spots["stadium"] = {"x": CENTER.x, "y": _base, "z": CENTER.y + 71.0, "yaw": 0.0}
	if not Settings.changed.is_connected(_apply_settings):
		Settings.changed.connect(_apply_settings)
	_apply_settings()


# ====================================================================== helpers
func _find_ground() -> float:
	# median of several rays, so the old stand or floodlight can't lift the whole stadium
	var hits: Array[float] = []
	var space := get_world_3d().direct_space_state
	for dx in [-45.0, -15.0, 15.0, 45.0]:
		for dz in [-25.0, 0.0, 25.0]:
			var p := Vector2(CENTER.x + dx, CENTER.y + dz)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 150, p.y), Vector3(p.x, -40, p.y), LAYER_WORLD)
			var h := space.intersect_ray(q)
			if not h.is_empty():
				hits.append(float(h.position.y))
	if hits.is_empty():
		return 0.0
	hits.sort()
	return hits[hits.size() / 2]


func _mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _noise_texture(base: Color, spread: float, px: int) -> ImageTexture:
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	for y in px:
		for x in px:
			var v := _rng.randf_range(-spread, spread)
			img.set_pixel(x, y, Color(base.r + v, base.g + v, base.b + v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _textured(tex: Texture2D, metres: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.92
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	return m


func _make_materials() -> void:
	_mats["concrete"] = _textured(_noise_texture(Color("aeaca6"), 0.05, 64), 4.0)
	_mats["wall"] = _textured(_noise_texture(Color("8f908e"), 0.04, 64), 5.0)
	_mats["paving"] = _textured(_noise_texture(Color("b39a83"), 0.07, 32), 3.0)
	_mats["dark"] = _mat(Color("2b2f33"), 0.6)
	_mats["steel"] = _mat(Color("e9ecee"), 0.4, 0.3)
	_mats["green"] = _mat(GREEN, 0.7)
	_mats["gold"] = _mat(GOLD, 0.6)
	_mats["white"] = _mat(WHITE, 0.5)
	_mats["red"] = _mat(Color("c01f1f"), 0.6)
	var panel := _mat(Color(0.82, 0.85, 0.88, 0.88), 0.45, 0.1)
	panel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	panel.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["panel"] = panel
	_bank_mat = _mat(Color("dfe6ee"), 0.3)
	_bank_mat.emission_enabled = true
	_bank_mat.emission = Color(1.0, 0.97, 0.9)
	_mats["bank"] = _bank_mat
	_lamp_mat = _mat(Color("fff0d0"), 0.4)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.85, 0.6)
	_mats["lamp"] = _lamp_mat


func _body(layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	add_child(b)
	return b


func _collide(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)


func _tool(key: String) -> SurfaceTool:
	if not _st.has(key):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = s
	return _st[key]


## a, b, c, d go round the face clockwise as seen from the side it shows (Godot's front-face winding)
func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var s := _tool(key)
	var n := (c - a).cross(b - a).normalized()
	for v in [a, b, c, a, c, d]:
		s.set_normal(n)
		s.add_vertex(v)


func _mesh_box(key: String, xf: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for i in 8:
		p.append(xf * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	_quad(key, p[6], p[7], p[5], p[4])   # +Z
	_quad(key, p[3], p[2], p[0], p[1])   # -Z
	_quad(key, p[7], p[3], p[1], p[5])   # +X
	_quad(key, p[2], p[6], p[4], p[0])   # -X
	_quad(key, p[2], p[3], p[7], p[6])   # +Y
	_quad(key, p[4], p[5], p[1], p[0])   # -Y


func _box(key: String, at: Vector3, size: Vector3, solid := false, frame := Transform3D.IDENTITY) -> void:
	var xf := frame * Transform3D(Basis.IDENTITY, at)
	_mesh_box(key, xf, size)
	if solid:
		_collide(_solid, xf, size)


func _beam(key: String, a: Vector3, b: Vector3, thick: float, frame := Transform3D.IDENTITY) -> void:
	var from := frame * a
	var to := frame * b
	var dir := to - from
	if dir.length() < 0.01:
		return
	var z := dir.normalized()
	var up := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	_mesh_box(key, Transform3D(Basis(x, y, z), (from + to) * 0.5), Vector3(thick, thick, dir.length()))


func _commit_geometry() -> void:
	for key in _st:
		var s: SurfaceTool = _st[key]
		var mi := MeshInstance3D.new()
		mi.name = "Geo_" + String(key)
		mi.mesh = s.commit()
		mi.material_override = _mats[key]
		if key == "panel" or key == "paving":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_st.clear()


func _label(text: String, at: Vector3, yaw: float, font_px: int, col: Color, far := 250.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_px
	l.pixel_size = 0.01
	l.outline_size = maxi(4, font_px / 10)
	l.modulate = col
	l.position = at
	l.rotation.y = yaw
	l.double_sided = false
	l.visibility_range_end = far
	add_child(l)
	return l


func _multi(mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors: Array[Color] = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return mi


# ====================================================================== pitch
func _pitch_texture() -> ImageTexture:
	const PPM := 10                    # pixels per metre
	var w := int(APRON_X * 2.0) * PPM
	var h := int(APRON_Z * 2.0) * PPM
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	var dark := Color("2f7d2b")
	var light := Color("41953a")
	var stripes := 23
	for i in stripes:
		var x0 := i * w / stripes
		img.fill_rect(Rect2i(x0, 0, (i + 1) * w / stripes - x0, h), dark if i % 2 == 0 else light)
	for i in 14000:                    # grass grain
		var p := Vector2i(_rng.randi_range(0, w - 3), _rng.randi_range(0, h - 3))
		img.fill_rect(Rect2i(p, Vector2i(2, 2)), img.get_pixelv(p).darkened(_rng.randf_range(0.04, 0.12)))
	var line := func(x0: float, z0: float, x1: float, z1: float) -> void:
		var a := Vector2i(roundi((minf(x0, x1) + APRON_X) * PPM) - 1, roundi((minf(z0, z1) + APRON_Z) * PPM) - 1)
		var b := Vector2i(roundi((maxf(x0, x1) + APRON_X) * PPM) + 1, roundi((maxf(z0, z1) + APRON_Z) * PPM) + 1)
		img.fill_rect(Rect2i(a, b - a), WHITE)
	var dot := func(x: float, z: float, r: float) -> void:
		var px := int(r * PPM)
		img.fill_rect(Rect2i(roundi((x + APRON_X) * PPM) - px, roundi((z + APRON_Z) * PPM) - px, px * 2 + 1, px * 2 + 1), WHITE)
	var arc := func(c: Vector2, r: float, a0: float, a1: float) -> void:
		var steps := int(absf(a1 - a0) * r * PPM) + 2
		for k in steps + 1:
			var a := lerpf(a0, a1, float(k) / steps)
			dot.call(c.x + cos(a) * r, c.y + sin(a) * r, 0.1)
	line.call(-HL, -HW, HL, -HW)
	line.call(-HL, HW, HL, HW)
	line.call(-HL, -HW, -HL, HW)
	line.call(HL, -HW, HL, HW)
	line.call(0.0, -HW, 0.0, HW)
	arc.call(Vector2.ZERO, 9.15, 0.0, TAU)
	dot.call(0.0, 0.0, 0.25)
	for side in [-1.0, 1.0]:
		for area in [[16.5, 20.16], [5.5, 9.16]]:        # penalty area, six-yard box
			var fx: float = side * (HL - float(area[0]))
			var hz: float = area[1]
			line.call(side * HL, -hz, fx, -hz)
			line.call(side * HL, hz, fx, hz)
			line.call(fx, -hz, fx, hz)
		dot.call(side * PEN_X, 0.0, 0.2)
		var half := acos(5.5 / 9.15)                      # the D: only the part outside the box
		var mid := 0.0 if side < 0.0 else PI
		arc.call(Vector2(side * PEN_X, 0), 9.15, mid - half, mid + half)
		for sz in [-1.0, 1.0]:
			var a0 := atan2(0.0, -side)
			var a1 := atan2(-sz, 0.0)
			arc.call(Vector2(side * HL, sz * HW), 1.0, a0, a0 + angle_difference(a0, a1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_pitch() -> void:
	# paved ground under everything (and the entrance plaza), then the grass
	var side_x := 67.5 - APRON_X
	for sx in [-1.0, 1.0]:
		_box("paving", Vector3(sx * (APRON_X + side_x * 0.5), PAVE_Y - 0.5, 0), Vector3(side_x, 1.0, APRON_Z * 2.0), true)
	_box("paving", Vector3(0, PAVE_Y - 0.5, -(APRON_Z + 57.0) * 0.5), Vector3(135.0, 1.0, 57.0 - APRON_Z), true)
	_box("paving", Vector3(0, PAVE_Y - 0.5, (APRON_Z + 58.8) * 0.5), Vector3(135.0, 1.0, 58.8 - APRON_Z), true)
	var mi := MeshInstance3D.new()
	mi.name = "Pitch"
	var pm := PlaneMesh.new()
	pm.size = Vector2(APRON_X * 2.0, APRON_Z * 2.0)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _pitch_texture()
	m.roughness = 0.95
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = m
	mi.position.y = PITCH_Y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_collide(_solid, Transform3D(Basis.IDENTITY, Vector3(0, PITCH_Y - 0.25, 0)), Vector3(APRON_X * 2.0, 0.5, APRON_Z * 2.0))


func _build_goals() -> void:
	var net := SurfaceTool.new()
	net.begin(Mesh.PRIMITIVE_LINES)
	var seg := func(a: Vector3, b: Vector3) -> void:
		net.add_vertex(a)
		net.add_vertex(b)
	for side in [-1.0, 1.0]:
		var fx: float = side * HL
		var bx: float = side * (HL + GOAL_DEPTH)
		for z in [-GOAL_HW, GOAL_HW]:
			_box("white", Vector3(fx, GOAL_H * 0.5, z), Vector3(0.12, GOAL_H, 0.12), true)
			_beam("white", Vector3(fx, GOAL_H, z), Vector3(bx, GOAL_H * 0.85, z), 0.06)
			_beam("white", Vector3(bx, 0, z), Vector3(bx, GOAL_H * 0.85, z), 0.06)
		_box("white", Vector3(fx, GOAL_H, 0), Vector3(0.12, 0.12, GOAL_HW * 2.0 + 0.12), true)
		var n := 24
		for i in n + 1:                                   # back net + roof net
			var z := -GOAL_HW + i * GOAL_HW * 2.0 / n
			seg.call(Vector3(bx, 0, z), Vector3(bx, GOAL_H * 0.85, z))
			seg.call(Vector3(bx, GOAL_H * 0.85, z), Vector3(fx, GOAL_H, z))
		for i in 8:
			var y := i * GOAL_H * 0.85 / 7.0
			seg.call(Vector3(bx, y, -GOAL_HW), Vector3(bx, y, GOAL_HW))
			for z in [-GOAL_HW, GOAL_HW]:
				seg.call(Vector3(fx, y / 0.85, z), Vector3(bx, y, z))
		# the ball stays in the net
		var mid: float = (fx + bx) * 0.5
		_collide(_ball_walls, Transform3D(Basis.IDENTITY, Vector3(bx + side * 0.2, 1.5, 0)), Vector3(0.4, 3.0, GOAL_HW * 2.0 + 0.4))
		for z in [-GOAL_HW - 0.2, GOAL_HW + 0.2]:
			_collide(_ball_walls, Transform3D(Basis.IDENTITY, Vector3(mid, 1.5, z)), Vector3(GOAL_DEPTH, 3.0, 0.3))
		_collide(_ball_walls, Transform3D(Basis.IDENTITY, Vector3(mid, GOAL_H + 0.3, 0)), Vector3(GOAL_DEPTH, 0.3, GOAL_HW * 2.0))
	var mi := MeshInstance3D.new()
	mi.name = "Nets"
	mi.mesh = net.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.94, 0.95)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	add_child(mi)


# ====================================================================== stands
func _seat_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [
		[Vector3(-0.2, 0.3, -0.18), Vector3(0.2, 0.3, -0.18), Vector3(0.2, 0.3, 0.14), Vector3(-0.2, 0.3, 0.14), Vector3.UP],
		[Vector3(-0.2, 0.72, 0.2), Vector3(0.2, 0.72, 0.2), Vector3(0.2, 0.3, 0.14), Vector3(-0.2, 0.3, 0.14), Vector3.FORWARD],
	]
	for f in faces:
		for i in [0, 1, 2, 0, 2, 3]:
			s.set_normal(f[4])
			s.add_vertex(f[i])
	return s.commit()


## the stretches of a row between the stair aisles
func _segments(length: float) -> Array[Vector2]:
	var cuts: Array[float] = []
	var k := 1
	while k * AISLE_EVERY < length * 0.5 - 2.0:
		cuts.append(-k * AISLE_EVERY)
		cuts.append(k * AISLE_EVERY)
		k += 1
	cuts.sort()
	var out: Array[Vector2] = []
	var from := -length * 0.5
	for c in cuts:
		out.append(Vector2(from, c - AISLE_HW))
		from = c + AISLE_HW
	out.append(Vector2(from, length * 0.5))
	return out


func _seat_color(stand: String, s: float, row: int) -> Color:
	var block := int(floor(s / AISLE_EVERY))
	if stand == "South":
		var x := -s                                   # the south stand faces north, so its s runs west
		if row >= BRIDGE_ROW and absf(x) < 36.0:
			var letter := int(floor((x + 36.0) / 12.0))
			var u := x + 36.0 - letter * 12.0 - 1.6    # 8.8 m letter centred in its 12 m bay
			var col := int(floor(u / 1.76))
			var line := 6 - (row - BRIDGE_ROW) / 2
			if u >= 0.0 and col < 5 and line >= 0 and FONT["KOPALA"[letter]][line][col] == "1":
				return WHITE
			return GREEN
		return GOLD if absf(x) >= 48.0 else GREEN
	if row < 7:
		return GOLD if posmod(block, 3) == 0 else GREEN
	return GOLD if posmod(block, 4) == 1 else GREEN


func _build_stand(stand: String, origin: Vector3, yaw: float, length: float, rows: int) -> void:
	var f := Transform3D(Basis(Vector3.UP, yaw), origin)
	var depth := rows * ROW_D
	var top := rows * ROW_H
	var segs := _segments(length)
	var seats: Array[Transform3D] = []
	var colors: Array[Color] = []
	for row in rows:
		var h := (row + 1) * ROW_H
		var d := (row + 0.5) * ROW_D
		for seg in segs:
			var parts: Array[Vector2] = [seg]
			if seg.x < -TUNNEL_HW and seg.y > TUNNEL_HW:      # this stretch crosses the gate tunnel
				parts = [Vector2(seg.x, -TUNNEL_HW), Vector2(TUNNEL_HW, seg.y)]
				if row >= BRIDGE_ROW:
					var under := maxf(3.4, h - 0.9)
					_box("concrete", Vector3(0, (under + h) * 0.5, d), Vector3(TUNNEL_HW * 2.0, h - under, ROW_D), true, f)
			for p in parts:
				_box("concrete", Vector3((p.x + p.y) * 0.5, h * 0.5, d), Vector3(p.y - p.x, h, ROW_D), true, f)
			var s: float = seg.x + 0.3
			while s <= seg.y - 0.3:
				if row >= BRIDGE_ROW or absf(s) > TUNNEL_HW + 0.25:
					var local := Vector3(s, h, d + 0.05)
					seats.append(f * Transform3D(Basis.IDENTITY, local))
					colors.append(_seat_color(stand, s, row))
				s += SEAT_STEP
	# stair aisles: half steps to look at, one smooth ramp to walk on
	var angle := atan2(top, depth)
	var ramp_basis := Basis(Vector3.RIGHT, -angle)
	var ramp_len := Vector2(depth, top).length()
	for i in segs.size() - 1:
		var a := (segs[i].y + segs[i + 1].x) * 0.5
		for row in rows:
			for half in 2:
				var h := row * ROW_H + (half + 0.5) * ROW_H * 0.5
				_box("wall", Vector3(a, h * 0.5, row * ROW_D + (half + 0.5) * ROW_D * 0.5), Vector3(AISLE_HW * 2.0, h, ROW_D * 0.5), false, f)
		var centre := Vector3(a, top * 0.5, depth * 0.5) - ramp_basis.y * 0.15
		_collide(_solid, f * Transform3D(ramp_basis, centre), Vector3(AISLE_HW * 2.0, 0.3, ramp_len))
		_box("gold", Vector3(a, ROW_H * 0.25 + 0.01, ROW_D * 0.25), Vector3(AISLE_HW * 2.0, 0.02, ROW_D * 0.5), false, f)
	# front rail (open at the aisles and the tunnel)
	for seg in segs:
		var parts: Array[Vector2] = [seg]
		if seg.x < -TUNNEL_HW and seg.y > TUNNEL_HW:
			parts = [Vector2(seg.x, -TUNNEL_HW), Vector2(TUNNEL_HW, seg.y)]
		for p in parts:
			var mid := (p.x + p.y) * 0.5
			var w := p.y - p.x
			_box("steel", Vector3(mid, ROW_H + 0.95, 0.06), Vector3(w, 0.07, 0.07), false, f)
			var x := p.x
			while x <= p.y:
				_box("steel", Vector3(x, ROW_H + 0.48, 0.06), Vector3(0.05, 0.95, 0.05), false, f)
				x += 2.0
			_collide(_solid, f * Transform3D(Basis.IDENTITY, Vector3(mid, ROW_H + 0.5, 0.06)), Vector3(w, 1.0, 0.1))
	# back wall with the gate opening, outer pilasters, a gate sign inside and out
	var wall_h := top + 1.2
	var wd := depth + 0.15
	var side_w := length * 0.5 - TUNNEL_HW
	for side in [-1.0, 1.0]:
		_box("wall", Vector3(side * (TUNNEL_HW + side_w * 0.5), wall_h * 0.5, wd), Vector3(side_w, wall_h, 0.3), true, f)
		_box("concrete", Vector3(side * (TUNNEL_HW + 0.3), 1.75, wd), Vector3(0.6, 3.5, 0.5), true, f)
	_box("wall", Vector3(0, (3.4 + wall_h) * 0.5, wd), Vector3(TUNNEL_HW * 2.0, wall_h - 3.4, 0.3), true, f)
	if stand != "North":                                 # the north side gets the full facade
		var x := -length * 0.5 + 3.0
		while x < length * 0.5:
			if absf(x) > TUNNEL_HW + 1.0:
				_box("concrete", Vector3(x, wall_h * 0.5, wd + 0.25), Vector3(0.7, wall_h, 0.2), false, f)
				_box("dark", Vector3(x + 3.0, wall_h * 0.5, wd + 0.16), Vector3(3.2, wall_h * 0.45, 0.04), false, f)
			x += 8.0
	_box("green", Vector3(0, 3.85, wd + 0.2), Vector3(4.6, 0.8, 0.1), false, f)
	var letter: String = {"North": "A", "East": "B", "South": "C", "West": "D"}[stand]
	var sign_at := f * Vector3(0, 3.85, wd + 0.27)
	_label("GATE " + letter, sign_at, yaw, 60, WHITE, 90.0)
	var gate := Node3D.new()
	gate.name = "Gate" + letter
	gate.transform = f * Transform3D(Basis.IDENTITY, Vector3(0, 0, wd))
	add_child(gate)
	gates.append(gate)
	_build_roof(f, length, depth, top)
	var seat_mat := StandardMaterial3D.new()
	seat_mat.vertex_color_use_as_albedo = true
	seat_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	seat_mat.roughness = 0.55
	var plain: Array[Transform3D] = []
	var plain_colors: Array[Color] = []
	var letters: Array[Transform3D] = []
	for i in seats.size():
		if stand == "South" and colors[i] == WHITE:
			letters.append(seats[i].scaled_local(Vector3(1.25, 1.2, 1.0)))
		else:
			plain.append(seats[i])
			plain_colors.append(colors[i])
	var mm := _multi(_seat_mesh(), seat_mat, plain, plain_colors)
	mm.name = "Seats" + stand
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not letters.is_empty():
		_letter_mat = _mat(WHITE, 0.55)
		_letter_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_letter_mat.emission_enabled = true
		_letter_mat.emission = WHITE
		_letter_mat.emission_energy_multiplier = 0.0
		var lm := _multi(_seat_mesh(), _letter_mat, letters)
		lm.name = "SeatsLettering"
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seat_count += seats.size()
	for t in seats:
		_seat_points.append(t.origin)


func _build_roof(f: Transform3D, length: float, depth: float, top: float) -> void:
	var back := depth + 0.05
	var front := depth * 0.22
	var y_back := top + 3.6
	var y_front := top + 4.5
	var half := length * 0.5 - 0.2
	var posts: Array[float] = [-half]
	var x := -floorf((half - 6.0) / 12.0) * 12.0 - 6.0
	while x < half - 2.0:
		posts.append(x)
		x += 12.0
	posts.append(half)
	for s in posts:
		var foot := Vector3(s, 0, depth - 0.25)
		var head := Vector3(s, y_back + 2.2, depth - 0.25)
		var tip := Vector3(s, y_front, front)
		_box("steel", Vector3(s, head.y * 0.5, foot.z), Vector3(0.3, head.y, 0.3), false, f)
		_collide(_solid, f * Transform3D(Basis.IDENTITY, Vector3(s, (top + y_back) * 0.5, foot.z)), Vector3(0.3, y_back - top, 0.3))
		var low_back := Vector3(s, y_back, back)
		_beam("steel", low_back, tip, 0.22, f)
		_beam("steel", head, tip, 0.16, f)
		for i in range(1, 5):
			var low := low_back.lerp(tip, i / 5.0)
			var high := head.lerp(tip, i / 5.0)
			_beam("steel", low, high, 0.09, f)
			_beam("steel", low, head.lerp(tip, (i - 1) / 5.0), 0.09, f)
	# lattice along the front edge and purlins across
	var n := int(length / 3.0)
	for i in n:
		var a := -half + i * half * 2.0 / n
		var b := -half + (i + 1) * half * 2.0 / n
		var m := (a + b) * 0.5
		_beam("steel", Vector3(a, y_front, front), Vector3(m, y_front + 1.3, front), 0.11, f)
		_beam("steel", Vector3(m, y_front + 1.3, front), Vector3(b, y_front, front), 0.11, f)
		if i < n - 1:
			_beam("steel", Vector3(m, y_front + 1.3, front), Vector3(m + half * 2.0 / n, y_front + 1.3, front), 0.11, f)
	for k in 4:
		var t := k / 3.0
		var y := lerpf(y_front, y_back, t)
		var d := lerpf(front, back, t)
		_beam("steel", Vector3(-half, y, d), Vector3(half, y, d), 0.14, f)
	_quad("panel", f * Vector3(-half, y_front + 0.1, front), f * Vector3(half, y_front + 0.1, front),
		f * Vector3(half, y_back + 0.1, back), f * Vector3(-half, y_back + 0.1, back))
	var lx := -half + 3.0
	while lx < half:
		_box("lamp", Vector3(lx, y_front - 0.15, front + 0.4), Vector3(0.7, 0.14, 0.35), false, f)
		lx += 6.0


# ====================================================================== pitchside + outside
func _build_pitchside() -> void:
	# dugouts either side of the players' tunnel (the south gate)
	for x in [-8.0, 8.0]:
		var z := -HW - 3.6
		_box("dark", Vector3(x, 0.25, z - 0.3), Vector3(5.6, 0.5, 0.7), true)
		_box("green", Vector3(x, 0.8, z - 0.55), Vector3(5.6, 0.6, 0.15))
		_box("panel", Vector3(x, 1.25, z - 0.75), Vector3(6.0, 1.7, 0.06), true)
		_box("panel", Vector3(x, 2.15, z), Vector3(6.0, 0.06, 1.6))
		for e in [-3.0, 3.0]:
			_box("steel", Vector3(x + e, 1.08, z + 0.75), Vector3(0.08, 2.16, 0.08), true)
			_box("panel", Vector3(x + e, 1.25, z), Vector3(0.06, 1.7, 1.5), true)
	for x in [-TUNNEL_HW, TUNNEL_HW]:                     # the tunnel's extendable cover
		for z in [-APRON_Z + 0.4, -APRON_Z + 2.6]:
			_box("steel", Vector3(x, 1.4, z), Vector3(0.1, 2.8, 0.1), true)
	_box("green", Vector3(0, 2.85, -APRON_Z + 1.5), Vector3(TUNNEL_HW * 2.0 + 0.2, 0.12, 2.6))
	# corner flags
	for x in [-HL, HL]:
		for z in [-HW, HW]:
			_box("white", Vector3(x, 0.75, z), Vector3(0.05, 1.5, 0.05))
			_box("gold", Vector3(x - signf(x) * 0.22, 1.32, z), Vector3(0.42, 0.3, 0.02))
	# advert boards, leaving gaps at the gates and dugouts
	var ads := ["KOPALA STADIUM", "JOKACHI LABS", "CHILOZ WORLD", "KOPALA STADIUM"]
	var i := 0
	for x in [-42.0, -28.0, -18.0, 18.0, 28.0, 42.0]:
		for z in [-HW - 2.2, HW + 2.2]:
			_box("green", Vector3(x, 0.45, z), Vector3(8.0, 0.9, 0.12), true)
			_label(ads[i % ads.size()], Vector3(x, 0.45, z - signf(z) * 0.08), 0.0 if z < 0.0 else PI, 56, WHITE, 110.0)
			i += 1
	# invisible walls that keep the ball on the grass
	for z in [-APRON_Z + 0.5, APRON_Z - 0.5]:
		_collide(_ball_walls, Transform3D(Basis.IDENTITY, Vector3(0, 3.0, z)), Vector3(APRON_X * 2.0, 6.0, 0.4))
	for x in [-APRON_X + 0.5, APRON_X - 0.5]:
		_collide(_ball_walls, Transform3D(Basis.IDENTITY, Vector3(x, 3.0, 0)), Vector3(0.4, 6.0, APRON_Z * 2.0))


func _build_outside() -> void:
	# corners closed with fences, so the four gates are the way in
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box("wall", Vector3(sx * 62.375, 1.5, sz * 56.75), Vector3(9.75, 3.0, 0.3), true)
			_box("wall", Vector3(sx * 67.25, 1.5, sz * 47.95), Vector3(0.3, 3.0, 17.9), true)
	# north facade
	_box("dark", Vector3(0, 8.3, 57.0), Vector3(32.0, 4.8, 0.2))
	for k in 9:                                              # the green and gold crest panels
		var hgt := 3.6 - absf(k - 4.0) * 0.3
		_box("gold" if k % 2 == 1 else "green", Vector3((k - 4.0) * 1.4, 10.7 + hgt * 0.5, 56.95), Vector3(1.35, hgt, 0.25))
	var crest := MeshInstance3D.new()
	crest.name = "Crest"
	var cm := SphereMesh.new()
	cm.radius = 1.2
	cm.height = 2.4
	crest.mesh = cm
	crest.material_override = _ball_material()
	crest.position = Vector3(0, 12.4, 57.2)
	crest.scale = Vector3(1, 1, 0.3)
	add_child(crest)
	_label("KOPALA STADIUM", Vector3(0, 8.4, 57.15), 0.0, 300, WHITE)
	_box("gold", Vector3(-6.0, 6.5, 57.15), Vector3(13.0, 0.22, 0.05))
	_box("green", Vector3(6.0, 6.3, 57.15), Vector3(13.0, 0.22, 0.05))
	for x in [-54.0, -46.0, -38.0, -30.0, -18.0, 18.0, 30.0, 38.0, 46.0, 54.0]:
		_box("concrete", Vector3(x, 5.8, 57.1), Vector3(1.0, 11.6, 0.4))
		_box("dark", Vector3(x + 4.0, 7.2, 56.93), Vector3(5.0, 3.6, 0.05))
	# entrance canopy, columns, turnstiles
	_box("steel", Vector3(0, 4.7, 57.9), Vector3(24.0, 0.35, 1.9))
	for x in [-11.0, -7.0, -3.2, 3.2, 7.0, 11.0]:
		_box("concrete", Vector3(x, 2.3, 57.3), Vector3(0.6, 4.6, 0.6), true)
	for x in [-9.0, -5.0, 0.0, 5.0, 9.0]:
		_box("lamp", Vector3(x, 4.5, 58.0), Vector3(0.9, 0.06, 0.3))
	for x in [-2.5, -0.85, 0.85, 2.5]:
		_box("steel", Vector3(x, 0.55, 57.75), Vector3(0.3, 1.1, 0.6), true)
		_box("green", Vector3(x, 1.14, 57.75), Vector3(0.32, 0.08, 0.62))
	_booth(-21.0, "FOOD & DRINKS", "gold")
	_booth(14.0, "TICKET BOOTH", "green")
	_booth(23.0, "SNACKS", "gold")
	# bollards, flag poles, banners, the Zambian flag
	for x in [-16.0, -10.0, -6.0, 6.0, 10.0, 18.5, 27.0]:
		_box("steel", Vector3(x, 0.45, 58.75), Vector3(0.18, 0.9, 0.18), true)
		_box("gold", Vector3(x, 0.78, 58.75), Vector3(0.2, 0.08, 0.2))
	for x in [-40.0, -28.0, 33.0, 46.0]:
		_box("steel", Vector3(x, 4.5, 58.4), Vector3(0.14, 9.0, 0.14), true)
		_box("green", Vector3(x + 0.75, 6.8, 58.4), Vector3(1.3, 3.6, 0.06))
		_box("gold", Vector3(x + 1.47, 6.8, 58.4), Vector3(0.14, 3.6, 0.07))
		_label("KOPALA\nSTADIUM", Vector3(x + 0.72, 6.8, 58.46), 0.0, 30, WHITE, 90.0)
	_box("steel", Vector3(9.2, 7.0, 58.6), Vector3(0.14, 14.0, 0.14))
	var flag := MeshInstance3D.new()
	flag.name = "ZambianFlag"
	var qm := QuadMesh.new()
	qm.size = Vector2(3.6, 2.4)
	flag.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _flag_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	flag.material_override = m
	flag.position = Vector3(11.07, 12.7, 58.6)
	add_child(flag)


func _booth(x: float, title: String, awning: String) -> void:
	_box("wall", Vector3(x, 1.5, 57.6), Vector3(6.0, 3.0, 1.2), true)
	_box("dark", Vector3(x, 1.55, 58.22), Vector3(5.0, 1.2, 0.05))
	_box("concrete", Vector3(x, 0.95, 58.35), Vector3(5.4, 0.1, 0.3))
	_box(awning, Vector3(x, 2.35, 58.55), Vector3(6.2, 0.14, 0.7))
	_box("dark", Vector3(x, 3.4, 58.1), Vector3(6.0, 0.8, 0.15))
	_label(title, Vector3(x, 3.4, 58.2), 0.0, 52, WHITE, 80.0)


func _flag_texture() -> ImageTexture:
	var img := Image.create_empty(150, 100, false, Image.FORMAT_RGB8)
	img.fill(Color("198a00"))
	var cols := [Color("de2010"), Color("000000"), Color("ef7d00")]
	for i in 3:
		img.fill_rect(Rect2i(90 + i * 20, 35, 20, 65), cols[i])
	for x in range(92, 149):                                   # the fish eagle, in silhouette
		var spread := absi(x - 120)
		img.fill_rect(Rect2i(x, 12 + spread / 6, 1, maxi(2, 10 - spread / 4)), cols[2])
	img.fill_rect(Rect2i(117, 10, 7, 20), cols[2])
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ====================================================================== floodlights + scoreboard
func _build_floodlights() -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var foot := Vector3(sx * 63.0, 0, sz * 50.0)
			_box("steel", foot + Vector3(0, 19.0, 0), Vector3(0.7, 38.0, 0.7), true)
			_box("concrete", foot + Vector3(0, 0.6, 0), Vector3(1.8, 1.2, 1.8), true)
			var head := foot + Vector3(0, 39.0, 0)
			var aim := Vector3(sx * 20.0, 0, sz * 10.0)
			var face := Transform3D(Basis.looking_at(aim - head, Vector3.UP), head)   # -Z looks at the pitch
			_box("dark", Vector3.ZERO, Vector3(6.2, 3.8, 0.35), false, face)
			for i in 6:
				for j in 4:
					_box("bank", Vector3(-2.5 + i, -1.35 + j * 0.9, -0.25), Vector3(0.75, 0.65, 0.15), false, face)
			var light := SpotLight3D.new()
			light.transform = Transform3D(face.basis, head - face.basis.z * 0.6)
			light.spot_range = 130.0
			light.spot_angle = 46.0
			light.spot_attenuation = 0.45
			light.light_color = Color(0.97, 0.98, 1.0)
			light.light_energy = 1.9
			light.light_specular = 0.2
			light.shadow_enabled = false
			light.shadow_bias = 0.15
			light.shadow_normal_bias = 3.0
			light.visible = false
			add_child(light)
			_spots.append(light)


func _build_scoreboard() -> void:
	var x := -65.0
	for z in [-7.0, 7.0]:
		_box("steel", Vector3(x - 1.0, 7.5, z), Vector3(0.4, 15.0, 0.4), true)
	_box("dark", Vector3(x - 0.4, 15.5, 0), Vector3(0.7, 8.0, 18.0))
	_box("green", Vector3(x, 14.6, 0), Vector3(0.1, 5.2, 16.0))
	var face := PI * 0.5
	_label("KOPALA STADIUM", Vector3(x + 0.1, 18.4, 0), face, 150, WHITE, 400.0)
	_score_label = _label("0 - 0", Vector3(x + 0.1, 15.3, 0), face, 320, WHITE, 400.0)
	_clock_label = _label("00:00", Vector3(x + 0.1, 12.7, 0), face, 150, GOLD, 400.0)


# ====================================================================== crowd
func _build_crowd() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float brightness = 1.0;
varying vec3 shirt;
void vertex() {
	shirt = COLOR.rgb;
	float phase = INSTANCE_CUSTOM.x * 6.2831;
	VERTEX.y += max(0.0, sin(TIME * (2.0 + INSTANCE_CUSTOM.y * 2.0) + phase)) * 0.07;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = cross(right, vec3(0.0, 1.0, 0.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV - vec2(0.5, 0.22);
	bool head = length(p * vec2(0.55, 0.95)) < 0.14;
	bool body = UV.y > 0.38 && abs(UV.x - 0.5) < 0.46 - max(0.0, 0.52 - UV.y) * 1.6;
	if (!head && !body) {
		discard;
	}
	vec3 skin = mix(vec3(0.16, 0.08, 0.05), vec3(0.42, 0.25, 0.16), fract(shirt.r * 7.0 + shirt.g * 3.0 + UV.x * 0.0));
	ALBEDO = (head ? skin : shirt) * brightness;
}
"""
	_crowd_mat = ShaderMaterial.new()
	_crowd_mat.shader = shader
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.95)
	quad.center_offset = Vector3(0, 0.475, 0)
	var shirts := [GREEN, GREEN, GOLD, GOLD, WHITE, Color("c92a2a"), Color("1f4f9a"), Color("222428")]
	var picked: Array[Vector3] = []
	for p in _seat_points:
		var lettering := p.z < -APRON_Z and absf(p.x) < 36.0 and p.y > BRIDGE_ROW * ROW_H + 0.2
		if not lettering and _rng.randf() < 0.33:
			picked.append(p)
	# four quarters, so the camera can cull what is behind it
	for quarter in 4:
		var list: Array[Vector3] = []
		for p in picked:
			if (1 if p.x > 0.0 else 0) + (2 if p.z > 0.0 else 0) == quarter:
				list.append(p)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, list[i] + Vector3(0, 0.2, 0)))
			var c: Color = shirts[_rng.randi() % shirts.size()]
			mm.set_instance_color(i, c.darkened(_rng.randf() * 0.15))
			mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.name = "Crowd%d" % quarter
		mi.multimesh = mm
		mi.material_override = _crowd_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 320.0
		mi.visible = false
		add_child(mi)
		_crowd.append(mi)


# ====================================================================== ball + players
func _ball_material() -> StandardMaterial3D:
	var img := Image.create_empty(128, 64, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for j in 3:
		for i in 5:
			img.fill_rect(Rect2i(i * 26 + (j % 2) * 13 + 4, j * 20 + 6, 11, 11), Color("141414"))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.4
	return m


func _build_ball() -> void:
	ball = RigidBody3D.new()
	ball.name = "Ball"
	ball.mass = 0.43
	ball.collision_layer = LAYER_BALL
	ball.collision_mask = LAYER_WORLD | LAYER_PITCH_ONLY
	ball.continuous_cd = true
	ball.linear_damp = 0.45
	ball.angular_damp = 1.2
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.55
	pm.friction = 0.5
	ball.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = BALL_R
	cs.shape = sh
	ball.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = BALL_R
	sm.height = BALL_R * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = _ball_material()
	ball.add_child(mi)
	ball.position = Vector3(0, PITCH_Y + BALL_R + 0.02, 0)
	add_child(ball)


func _build_players() -> void:
	# 4-4-2 for the home side (attacking +X); the away side mirrors it
	var shape := [Vector2(-50, 0), Vector2(-35, -22), Vector2(-37, -8), Vector2(-37, 8), Vector2(-35, 22),
		Vector2(-18, -22), Vector2(-20, -7), Vector2(-20, 7), Vector2(-18, 22), Vector2(-3, -9), Vector2(-3, 9)]
	var colors: Array[Color] = []
	var heads: Array[Color] = []
	var zero: Array[Transform3D] = []
	for team in 2:
		for i in shape.size():
			var h: Vector2 = shape[i] * (1.0 if team == 0 else -1.0)
			_players.append({"team": team, "home": h, "pos": h, "cd": 0.0, "gk": i == 0})
			var kit := GREEN if team == 0 else WHITE
			if i == 0:
				kit = Color("7b3fb5") if team == 0 else Color("e8641c")
			colors.append(kit)
			heads.append(Color(0.28, 0.16, 0.1).lightened(_rng.randf() * 0.15))
			zero.append(Transform3D.IDENTITY)
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.45
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.34
	head.radial_segments = 10
	head.rings = 5
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	_bodies = _multi(cap, m, zero, colors)
	_heads = _multi(head, m, zero, heads)
	_bodies.visible = false
	_heads.visible = false
	_place_players()
	_keeper = Node3D.new()
	_keeper.name = "PracticeKeeper"
	var body := MeshInstance3D.new()
	body.mesh = cap
	body.material_override = _mat(Color("e8641c"), 0.7)
	body.position.y = 0.75
	_keeper.add_child(body)
	var skull := MeshInstance3D.new()
	skull.mesh = head
	skull.material_override = _mat(Color("4a2c1c"), 0.8)
	skull.position.y = 1.65
	_keeper.add_child(skull)
	_keeper.visible = false
	add_child(_keeper)


func _place_players() -> void:
	for i in _players.size():
		var p: Vector2 = _players[i].pos
		_bodies.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, 0.76, p.y)))
		_heads.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, 1.66, p.y)))


func _put_ball(x: float, z: float) -> void:
	var at := Vector3(x, PITCH_Y + BALL_R + 0.02, z)
	ball.position = at
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	var rid := ball.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, to_global(at)))
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	ball.sleeping = false
	_still = 0.0


## push the ball along a flat direction; power is the ground speed it leaves with, in m/s
func kick(dir: Vector3, power := 14.0) -> void:
	var flat := Vector3(dir.x, 0, dir.z)
	if flat.length() < 0.001:
		return
	ball.sleeping = false
	ball.apply_central_impulse((flat.normalized() * power + Vector3.UP * power * 0.16) * ball.mass)


func _facing() -> Vector3:
	var body: Variant = main.player.get("body")
	if body is Node3D:
		var yaw: float = (body as Node3D).global_rotation.y
		return Vector3(-sin(yaw), 0, -cos(yaw))      # Godot faces -Z (2026-12-22: it was the other way round, so kicks flew backwards)
	return -(main.player as Node3D).global_basis.z


func _player_kick(power: float) -> void:
	var penalty := _pen_side != 0 and _pen_live <= 0.0
	kick(_facing(), power)
	if penalty:
		_pen_live = 4.0
		_keeper_wait = 0.18
		_keeper_guess = _rng.randf_range(-3.0, 3.0)


func _setup_penalty(side: int) -> void:
	_pen_side = side
	_pen_live = 0.0
	_put_ball(side * PEN_X, 0.0)
	_keeper.position = Vector3(side * (HL - 0.4), 0, 0)
	_keeper.visible = true
	_toast("Penalty! Stand behind the ball, face the goal, press E.")


func _clear_penalty() -> void:
	_pen_side = 0
	_pen_live = 0.0
	_keeper.visible = false
	_keeper.rotation.x = 0.0


## the "press E" offer, same shape as the other providers in main._interactions()
func best(pos: Vector3) -> Dictionary:
	if main == null or match_on or _goal_wait > 0.0 or _pen_live > 0.0:
		return {}
	var p := to_local(pos)
	if p.y > 2.5 or p.y < -2.0:
		return {}
	var d := Vector2(p.x - ball.position.x, p.z - ball.position.z).length()
	if d <= 2.0 and ball.position.y < 1.5:
		return {"d": d, "name": "Penalty" if _pen_side != 0 else "Football", "actions": [
			{"label": "Kick", "run": _player_kick.bind(15.0)},
			{"label": "Blast it", "run": _player_kick.bind(23.0)}]}
	for side in [-1, 1]:
		var ds := Vector2(p.x - side * PEN_X, p.z).length()
		if ds <= 2.5 and _pen_side != side:
			return {"d": ds, "name": "Penalty spot", "actions": [{"label": "Set up a penalty", "run": _setup_penalty.bind(side)}]}
	return {}


func _toast(msg: String) -> void:
	var hud: Variant = main.get("hud")
	if hud != null and hud.has_method("toast") and _player_near(120.0):
		hud.toast(msg, 3.0)


func _player_near(dist: float) -> bool:
	var p: Variant = main.get("player")
	return p is Node3D and (p as Node3D).global_position.distance_to(global_position) < dist


func _goal(side: int) -> void:
	# side +1 = the ball went into the east goal, which the home side attacks
	if side > 0:
		score_home += 1
	else:
		score_away += 1
	_goal_wait = 2.5
	_toast("GOOOAL!  %d - %d" % [score_home, score_away])
	var sound: Variant = main.get("sound")
	if sound != null and sound.has_method("cheer") and _player_near(200.0):
		sound.cheer()
	if _pen_live > 0.0 and side == _pen_side:
		var ch: Variant = main.get("challenges")
		if ch != null:
			ch.count("penalty", 1)
	_pen_live = 0.0
	goal_scored.emit(score_home, score_away)


func _check_goal() -> void:
	var b := ball.position
	if absf(b.x) > HL + BALL_R and absf(b.x) < HL + GOAL_DEPTH + 0.3 and absf(b.z) < GOAL_HW and b.y < GOAL_H:
		_goal(1 if b.x > 0.0 else -1)


func _kick_off() -> void:
	for p in _players:
		p.pos = p.home
		p.cd = 0.0
	_put_ball(0.0, 0.0)
	_place_players()


func _run_match(delta: float) -> void:
	var b := Vector2(ball.position.x, ball.position.z)
	var chaser := [-1, -1]
	var near := [INF, INF]
	for i in _players.size():
		var pl := _players[i]
		var d: float = (pl.pos as Vector2).distance_squared_to(b)
		if not pl.gk and d < near[pl.team]:
			near[pl.team] = d
			chaser[pl.team] = i
	for i in _players.size():
		var pl := _players[i]
		var attack := 1.0 if pl.team == 0 else -1.0
		var pos: Vector2 = pl.pos
		var target: Vector2 = pl.home
		var speed := 4.0
		pl.cd = maxf(0.0, float(pl.cd) - delta)
		if pl.gk:
			target.y = clampf(b.y, -3.2, 3.2)
			if pos.distance_to(b) < 6.0 and absf(b.x) > HL - 8.0:
				target = b
			speed = 6.0
		elif i == chaser[pl.team]:
			target = b
			speed = _rng.randf_range(5.6, 6.8)
		else:
			target += (b - pl.home) * Vector2(0.28, 0.2)   # the shape slides with the ball
		pos = pos.move_toward(target, speed * delta)
		pl.pos = pos
		if pl.cd <= 0.0 and ball.position.y < 1.8 and pos.distance_to(b) < (1.4 if pl.gk else 0.9):
			var goal := Vector2(attack * (HL + 1.0), _rng.randf_range(-4.2, 4.2))
			var shooting := b.distance_to(goal) < 28.0
			var aim := (goal - b).normalized().rotated(_rng.randf_range(-0.1, 0.1) if shooting else _rng.randf_range(-0.45, 0.45))
			var power := _rng.randf_range(19.0, 25.0) if shooting else _rng.randf_range(10.0, 16.0)
			ball.linear_velocity = Vector3(aim.x * power, _rng.randf_range(0.3, 3.0), aim.y * power)
			ball.sleeping = false
			pl.cd = 0.8
	_place_players()
	# a ball nobody can reach goes back to the middle
	_still = _still + delta if ball.linear_velocity.length() < 0.3 else 0.0
	if _still > 6.0:
		_put_ball(0.0, 0.0)


func _set_match(on: bool) -> void:
	match_on = on
	_bodies.visible = on
	_heads.visible = on
	for c in _crowd:
		c.visible = on and _setting("stadium_crowd")
	_clear_penalty()
	_goal_wait = 0.0
	if on:
		score_home = 0
		score_away = 0
		_kick_off()
		_toast("MATCH DAY at Kopala Stadium!")
	else:
		_put_ball(0.0, 0.0)


func _game_hours() -> float:
	if main.has_method("game_hours"):
		return main.game_hours()
	return float(main.get("hour"))


## in-game Saturday (day 5 of a Monday-first week), 15:00 to 17:00
func is_match_time(game_hours: float) -> bool:
	var day := int(floor(game_hours / 24.0))
	var h := fposmod(game_hours, 24.0)
	return posmod(day, 7) == 5 and h >= 15.0 and h < 17.0


func _physics_process(delta: float) -> void:
	if main == null or ball == null:
		return
	var want := force_match or is_match_time(_game_hours())
	if want != match_on:
		_set_match(want)
	var near := _player_near(260.0)
	ball.freeze = not near
	if not near:
		return
	# never lose the ball
	var b := ball.position
	if absf(b.x) > APRON_X or absf(b.z) > APRON_Z or b.y < -3.0 or b.y > 25.0:
		_clear_penalty()
		_put_ball(0.0, 0.0)
	if _goal_wait > 0.0:
		_goal_wait -= delta
		if _goal_wait <= 0.0:
			_clear_penalty()
			if match_on:
				_kick_off()
			else:
				_put_ball(0.0, 0.0)
		return
	if match_on:
		_run_match(delta)
	else:
		_run_practice(delta)
	_check_goal()


func _run_practice(delta: float) -> void:
	# walking into the ball nudges it along (the ball does not block the player)
	var p := to_local((main.player as Node3D).global_position)
	var off := Vector3(ball.position.x - p.x, 0, ball.position.z - p.z)
	if _pen_side == 0 and off.length() < 0.6 and absf(ball.position.y - p.y) < 1.2 and ball.linear_velocity.length() < 2.0:
		ball.linear_velocity = off.normalized() * 3.0
	if _pen_side == 0:
		return
	if _pen_live > 0.0:
		_pen_live -= delta
		_keeper_wait -= delta
		if _keeper_wait <= 0.0:
			# he commits to a guess first, then adjusts a little once the ball is close
			var want := _keeper_guess
			if absf(ball.position.x - _keeper.position.x) < 4.0:
				want = clampf(ball.position.z, -3.2, 3.2)
			_keeper.position.z = move_toward(_keeper.position.z, want, 4.5 * delta)
		var reach := Vector2(ball.position.x - _keeper.position.x, ball.position.z - _keeper.position.z).length()
		if reach < 0.55 and ball.position.y < 2.0:
			ball.linear_velocity = Vector3(-_pen_side * 7.0, 2.0, signf(ball.position.z - _keeper.position.z) * 4.0)
			_pen_live = 0.0
			_goal_wait = 2.0
			_toast("SAVED! The keeper says try harder.")
		elif _pen_live <= 0.0:
			_goal_wait = 0.5
			_toast("Missed!")


# ====================================================================== day/night + settings
func _setting(key: String) -> bool:
	var v: Variant = Settings.get(key)
	return true if v == null else bool(v)


func _night() -> float:
	return float(main.get("night")) if main.get("night") != null else 0.0


func _update_lights() -> void:
	var night := _night()
	lights_on = night > 0.35 and _setting("stadium_lights")
	var shadows: Variant = Settings.get("shadows")
	var cast: bool = shadows != null and int(shadows) >= 2
	for s in _spots:
		s.visible = lights_on
		s.shadow_enabled = lights_on and cast
	_bank_mat.emission_energy_multiplier = 5.0 if lights_on else 0.0
	_letter_mat.emission_energy_multiplier = 0.55 if lights_on else lerpf(0.35, 0.05, night)
	_lamp_mat.emission_energy_multiplier = 0.1 + night * 2.4
	_crowd_mat.set_shader_parameter("brightness", lerpf(1.0, 0.75 if lights_on else 0.25, night))


func _apply_settings() -> void:
	for c in _crowd:
		c.visible = match_on and _setting("stadium_crowd")
	_update_lights()


func _process(_delta: float) -> void:
	if main == null or _score_label == null:
		return
	_update_lights()
	var gh := _game_hours()
	var h := fposmod(gh, 24.0)
	var clock := "%02d:%02d" % [int(h), int(fposmod(h * 60.0, 60.0))]
	if match_on and h >= 15.0 and h < 17.0:
		clock = "%d'   %s" % [int((h - 15.0) * 45.0), clock]
	var score := "%d - %d" % [score_home, score_away]
	if _clock_label.text != clock:
		_clock_label.text = clock
	if _score_label.text != score:
		_score_label.text = score


# ====================================================================== self test
func _set_hour(h: float) -> void:
	main.set("hour", h)
	if main.has_method("_update_sky"):
		main._update_sky()
	else:
		main.set("night", 1.0 if h < 6.0 or h >= 19.0 else 0.0)
	_update_lights()


func self_test() -> Array:
	var fails: Array = []
	# 1. everything drawn is inside the loop road
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if forecourt and forecourt.is_ancestor_of(g):
			continue                                   # the entrance square lies between the bounds and the avenue
		var box := g.global_transform * g.get_aabb()
		if box.position.x < BOUNDS_MIN.x or box.end.x > BOUNDS_MAX.x or box.position.z < BOUNDS_MIN.y or box.end.z > BOUNDS_MAX.y:
			fails.append("outside bounds: %s %s" % [g.name, box])
	# 2. old pitch hidden
	var old := main.find_child("town_pitch", true, false) as Node3D
	if old and old.visible:
		fails.append("town_pitch is still visible")
	# 3. gates
	if gates.size() != 4:
		fails.append("expected 4 gates, got %d" % gates.size())
	# 4. lights by day and night
	var hour_was: float = main.get("hour")
	var night_was: float = _night()
	var lights_was: bool = _setting("stadium_lights")
	Settings.set("stadium_lights", true)
	_set_hour(12.0)
	if lights_on:
		fails.append("floodlights on at 12:00")
	_set_hour(21.0)
	if not lights_on:
		fails.append("floodlights off at 21:00")
	Settings.set("stadium_lights", lights_was)
	_set_hour(hour_was)
	if not main.has_method("_update_sky"):
		main.set("night", night_was)
		_update_lights()
	# 5. a kick moves the ball
	ball.freeze = false
	_put_ball(0.0, 0.0)
	kick(Vector3.RIGHT, 10.0)
	var v: Vector3 = PhysicsServer3D.body_get_state(ball.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
	if v.x < 5.0:
		fails.append("kick did not move the ball (velocity %s)" % v)
	_put_ball(0.0, 0.0)
	return fails
