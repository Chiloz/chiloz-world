extends Node3D
## Play-test 1, bug 8: a wide sandy Samfya Beach.
## The imported terrain only had a thin pale line at the water (the web's 22 m sand belt lived in a web-only shader),
## so this lays a sand skin over the ground: from 4 m out under the water to WIDTH m inland along the whole coast.
## It is built from rays straight down (a little above the ground, no collision of its own). Where a ray finds paving,
## a path, a road or a floor lying flat on the ground, it leaves a hole, so the beach never covers them. Chairs,
## umbrellas and the lifeguard tower stand on it.
## Look: shaders/sand.gdshader (CC0 Poly Haven sand, a darker wet strip where the waves wash up, footprints).
## Footprints: every step the player takes on sand (sound.gd "stepped") leaves a print that fades in a minute.
## Settings -> Atmosphere -> "Wide sandy beach" (beach_sand, off on Low) hides the sand (the old thin strip is back);
## "Footprints in the sand" (footprints) switches the prints off.

const WIDTH := 40.0          # m of sand inland from the waterline (was ~22 in the web, and barely visible here)
const OUT := 4.0             # m under the water
const STEP := 1.5            # grid spacing (m)
const Z0 := -600.0
const Z1 := 600.0
const CHUNK := 60.0          # m of coast per mesh (culling)
const PRINTS := 48
const LIFT := 0.035

var main: Node
var player: Node
var mat: ShaderMaterial
var chunks: Array = []
var _todo: Array = []         # chunk start z still to build (one per frame, so loading does not stall)
var _prints: PackedVector4Array
var _pi := 0
var _now := 0.0
var _side := 1.0
var prints_made := 0          # tests
var cells := 0                # tests: sand vertices placed


static func sea_x(z: float) -> float:
	return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0)


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/sand.gdshader")
	mat.set_shader_parameter("sand_albedo", preload("res://textures/sand/aerial_beach_01_diff_1k.jpg"))
	mat.set_shader_parameter("sand_normal", preload("res://textures/sand/aerial_beach_01_nor_gl_1k.jpg"))
	mat.set_shader_parameter("sand_rough", preload("res://textures/sand/aerial_beach_01_rough_1k.jpg"))
	mat.set_shader_parameter("width", WIDTH)
	_prints.resize(PRINTS)
	for i in PRINTS:
		_prints[i] = Vector4(0, 0, 0, -1000.0)
	mat.set_shader_parameter("prints", _prints)
	var z := Z0
	while z < Z1:
		_todo.append(z)
		z += CHUNK
	# build the chunk you are standing near first
	var pz: float = player.global_position.z
	_todo.sort_custom(func(a, b): return absf(a + CHUNK * 0.5 - pz) < absf(b + CHUNK * 0.5 - pz))
	if main.sound and main.sound.has_signal("stepped"):
		main.sound.stepped.connect(_on_step)
	Settings.changed.connect(_apply)
	_apply()


func _apply() -> void:
	# Settings -> "Wide sandy beach" (beach_sand, off on Low): hidden, and not even built until it is switched on
	visible = Settings.beach_sand
	mat.set_shader_parameter("show_prints", 1.0 if Settings.footprints else 0.0)
	# Low (Simple water): the cheap sand shader - one sample, no alpha test (keeps the GPU's early depth test)
	mat.shader = preload("res://shaders/sand_low.gdshader") if int(Settings.water_q) == 0 else preload("res://shaders/sand.gdshader")


## build everything now (tests and the bench, which do not want to wait)
func build_all() -> void:
	while Settings.beach_sand and not _todo.is_empty():
		_build(_todo.pop_front())


func _is_ground(col: Object) -> bool:
	var n := col as Node
	if n == null:
		return false
	var terrain: Node = main.get_node_or_null("World/Terrain")
	return terrain != null and terrain.is_ancestor_of(n)


## the ground height at (x, z), and whether sand belongs there (bare ground, or something standing tall on it)
func _probe(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Vector2:
	var ex: Array[RID] = []
	var first_y := NAN
	var seabed := NAN
	for k in 5:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -30.0, z), 1, ex)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var hn := hit.collider as Node
		if main.deep != null and hn != null and main.deep.is_ancestor_of(hn):
			# the sea floor collision (deepwater.gd) reaches a few metres inland under the beach: look past it
			if is_nan(seabed):
				seabed = hit.position.y
			ex.append((hit.collider as CollisionObject3D).get_rid())
			continue
		if is_nan(first_y):
			first_y = hit.position.y
		if _is_ground(hit.collider):
			var gy: float = hit.position.y
			# something lying flat on the ground (paving, a path, a road, a deck): no sand here
			var flat_cover := first_y - gy < 0.3 and first_y - gy > 0.005
			return Vector2(gy, 0.0 if flat_cover else 1.0)
		ex.append((hit.collider as CollisionObject3D).get_rid())
	return Vector2(seabed, 1.0) if not is_nan(seabed) else Vector2(NAN, 0.0)


func _build(z0: float) -> void:
	var space := get_world_3d().direct_space_state
	var nz := int(CHUNK / STEP) + 1
	var nx := int((WIDTH + OUT) / STEP) + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var ok := PackedByteArray()
	verts.resize(nz * nx)
	cols.resize(nz * nx)
	ok.resize(nz * nx)
	var any := false
	for iz in nz:
		var z := z0 + iz * STEP
		var sx := sea_x(z)
		for ix in nx:
			var x := sx + OUT - ix * STEP
			var g := _probe(space, x, z)
			var i := iz * nx + ix
			ok[i] = 0 if is_nan(g.x) else 1
			verts[i] = Vector3(x, (g.x if not is_nan(g.x) else -5.0) + LIFT, z)
			cols[i] = Color(g.y, 0, 0)
			if not is_nan(g.x) and g.y > 0.5:
				any = true
				cells += 1
	if not any:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		st.set_color(cols[i])
		st.set_uv(Vector2(verts[i].x, verts[i].z))
		st.add_vertex(verts[i])
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + nx
			if ok[a] and ok[b] and ok[a + 1] and ok[b + 1]:
				if cols[a].r + cols[b].r + cols[a + 1].r + cols[b + 1].r < 0.5:
					continue
				st.add_index(a); st.add_index(b); st.add_index(a + 1)          # clockwise seen from above
				st.add_index(a + 1); st.add_index(b); st.add_index(b + 1)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "Sand_%d" % int(z0)
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	chunks.append(mi)


func _on_step(surf: String, at: Vector3, fwd: Vector3) -> void:
	if not surf in ["sand", "wetsand"]:
		return
	_side = -_side
	var f := Vector2(fwd.x, fwd.z)
	if f.length() < 0.1:
		f = Vector2(0, 1)
	f = f.normalized()
	var side := Vector2(f.y, -f.x) * 0.075 * _side
	var yaw := atan2(f.x, f.y)
	_prints[_pi] = Vector4(at.x + side.x, at.z + side.y, yaw, _now)
	_pi = (_pi + 1) % PRINTS
	prints_made += 1
	mat.set_shader_parameter("prints", _prints)


func _process(delta: float) -> void:
	_now += delta
	if not _todo.is_empty() and Settings.beach_sand:
		_build(_todo.pop_front())
	mat.set_shader_parameter("now", _now)
	if player:
		mat.set_shader_parameter("print_center", Vector2(player.global_position.x, player.global_position.z))
