extends Node3D
## G6 water: where the water is, for swimming, sounds and the view under water.
##
## Every swimmable surface of the baked world (group "water_body": the sea, the park lake, the stream, the mountain lake,
## the hotel and Villa pools, the fountains) gets an invisible collision copy on its own physics layer, so a ray can ask
## "is there water above me, and at what height?" without the player ever bumping into it. The edges of each surface are
## kept as shore points, so the sounds of surf, lapping and babbling can sit on the nearest bit of shore.
## Under water the screen turns green-blue, the fog closes in and sound is muffled (sound.gd reads `underwater`).

const LAYER := 16            # physics layer 5: water surfaces only (the player collides with layer 1)
const SHORE_STEP := 3.0      # keep a shore point every ~3 m

var main: Node
var bodies: Array = []       # {mi, kind, y, box}
var shore := {}              # kind -> PackedVector3Array
var underwater := false      # the camera is under a water surface
var under_depth := 0.0       # how deep the camera is (m)
var _tint: ColorRect
var _fog_was := -1.0
var _fog_col := Color()


func setup(m: Node) -> void:
	main = m
	for n in get_tree().get_nodes_in_group("water_body"):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name)
		var kind := "sea" if nm.contains("sea") else ("stream" if nm.contains("stream") else ("lake" if nm.contains("lake") else "pool"))
		var shape := mi.mesh.create_trimesh_shape() as ConcavePolygonShape3D
		if shape == null:
			continue
		shape.backface_collision = true
		var body := StaticBody3D.new()
		body.name = "swim_" + nm
		body.collision_layer = LAYER
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		bodies.append({"mi": mi, "kind": kind, "y": box.position.y + box.size.y * 0.5, "box": box})
		var pts: PackedVector3Array = shore.get(kind, PackedVector3Array())
		pts.append_array(_edges(mi))
		shore[kind] = pts
	# the screen tint under water
	var layer := CanvasLayer.new()
	layer.layer = -1                       # under the HUD
	add_child(layer)
	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.color = Color(0.05, 0.32, 0.36, 0.0)
	layer.add_child(_tint)


## The height of the water surface at p if p is in (or just above) water, else NAN.
## A floor or roof between the surface and p means p is not in that water (a pool upstairs, a fountain on a roof).
func surface_at(p: Vector3, reach := 30.0) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + reach, p.z), Vector3(p.x, p.y - 0.6, p.z), LAYER)
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var s: float = hit.position.y
	if s > p.y + 0.3:
		var q2 := PhysicsRayQueryParameters3D.create(Vector3(p.x, s - 0.02, p.z), Vector3(p.x, p.y + 0.25, p.z), 1)
		if not space.intersect_ray(q2).is_empty():
			return NAN
	return s


## The nearest shore point of a kind of water ("sea", "lake", "stream", "pool"), or Vector3.INF if there is none.
func nearest(kind: String, p: Vector3) -> Vector3:
	var pts: PackedVector3Array = shore.get(kind, PackedVector3Array())
	var best := Vector3.INF
	var bd := INF
	for v in pts:
		var d := (v.x - p.x) * (v.x - p.x) + (v.z - p.z) * (v.z - p.z)
		if d < bd:
			bd = d
			best = v
	return best


func _process(delta: float) -> void:
	if main == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var s := surface_at(cp, 25.0)
	var was := underwater
	underwater = not is_nan(s) and cp.y < s - 0.05
	under_depth = (s - cp.y) if underwater else 0.0
	var k := 1.0 - exp(-delta * 8.0)
	_tint.color.a = lerpf(_tint.color.a, clampf(0.28 + under_depth * 0.025, 0.0, 0.55) if underwater else 0.0, k)
	var env: Environment = main.env
	if underwater and not was:
		_fog_was = env.fog_density
		_fog_col = env.fog_light_color
	if underwater:
		env.fog_density = 0.06 + minf(under_depth, 12.0) * 0.006
		env.fog_light_color = Color(0.04, 0.26, 0.3).lerp(Color(0.01, 0.06, 0.09), clampf(under_depth / 12.0, 0.0, 1.0)) * (0.35 + 0.65 * clampf(main.sun.light_energy, 0.0, 1.0))
	elif was and _fog_was >= 0.0:
		env.fog_density = Settings.density
		env.fog_light_color = _fog_col


## Shore points of one water mesh: the edges that belong to only one triangle are its outline.
func _edges(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	var key := func(p: Vector3) -> Vector3i: return Vector3i(roundi(p.x * 50.0), roundi(p.y * 50.0), roundi(p.z * 50.0))
	var count := {}
	var ends := {}
	for t in range(0, idx.size() - 2, 3):
		for e in 3:
			var p0: Vector3 = v[idx[t + e]]
			var p1: Vector3 = v[idx[t + (e + 1) % 3]]
			var k0: Vector3i = key.call(p0)
			var k1: Vector3i = key.call(p1)
			var ek := [k0, k1] if str(k0) < str(k1) else [k1, k0]
			var s := str(ek)
			count[s] = count.get(s, 0) + 1
			ends[s] = [p0, p1]
	var xf := mi.global_transform
	var seen := {}
	for s in count:
		if count[s] != 1:
			continue
		var pe: Array = ends[s]
		var p0w: Vector3 = xf * (pe[0] as Vector3)
		var p1w: Vector3 = xf * (pe[1] as Vector3)
		var n := maxi(1, ceili(p0w.distance_to(p1w) / SHORE_STEP))
		for i in n + 1:
			var p := p0w.lerp(p1w, float(i) / n)
			var cell := Vector2i(floori(p.x / SHORE_STEP), floori(p.z / SHORE_STEP))
			if seen.has(cell):
				continue
			seen[cell] = true
			out.append(p)
	return out
