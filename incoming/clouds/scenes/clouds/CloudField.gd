class_name CloudField
extends Node3D
## Spawns a seeded sky of clouds around the floating island.
##
## Placement rules
##   * heights: island_top - 20 .. island_top + 60 (stratocumulus 03/06 sit lower: -20 .. +10, "sea of clouds")
##   * towering clouds (02, 09): only in the far ring (> far_ring_distance from the island centre)
##   * ring cloud (05): at most `ring_max` (default 1), and only BELOW the island so the player looks down on it
##   * every cloud's (conservative) world bounds stays >= min_clearance from the island's collision bounds
##
## Hook up the island with `island_path` (any Node3D that has CollisionShape3D children). Without it the
## fallback box (island_center / island_top_y / fallback_island_size) is used.

const CLOUD_SCENE: PackedScene = preload("res://scenes/clouds/Cloud.tscn")

const TOWERING: Array[int] = [2, 9]
const STRATO: Array[int] = [3, 6]
const RING: int = 5
## Relative spawn weight per cloud type (ring is handled separately via ring_max).
const WEIGHTS: Dictionary = {1: 1.0, 4: 1.0, 7: 1.0, 8: 1.0, 3: 0.7, 6: 0.7, 2: 0.5, 9: 0.5, 5: 0.6}

@export_group("Field")
@export var count: int = 24
@export var seed: int = 1337
@export var auto_generate: bool = true
@export var field_radius: float = 280.0           ## outermost spawn radius; keep < drift_box_size / 2
@export var min_scale: float = 2.5
@export var max_scale: float = 6.0
@export var far_ring_distance: float = 150.0
@export var ring_max: int = 1
@export var min_clearance: float = 25.0

@export_group("Island")
@export var island_path: NodePath
@export var island_center: Vector3 = Vector3.ZERO     ## fallback only
@export var island_top_y: float = 0.0                 ## fallback only
@export var fallback_island_size: Vector3 = Vector3(140.0, 60.0, 140.0)

@export_group("Drift")
@export var drift_speed: float = 0.4
@export var ring_drift_factor: float = 0.15           ## the ring cloud drifts slower so it stays under the island longer
@export var drift_box_size: float = 600.0
@export var wind_direction: Vector3 = Vector3(1.0, 0.0, 0.25):
	set(value):
		wind_direction = value
		var flat := Vector3(value.x, 0.0, value.z)
		Cloud.wind_direction = flat.normalized() if flat.length() > 0.001 else Vector3.RIGHT

@export_group("Debug")
@export var print_stats: bool = true
@export var triangle_budget: int = 150000

var clouds: Array[Cloud] = []
var _island_aabb: AABB


func _ready() -> void:
	wind_direction = wind_direction   # push into Cloud.wind_direction
	if auto_generate:
		generate()


## Rebuilds the whole sky (call after changing `seed` or `count`).
func generate() -> void:
	for c in clouds:
		if is_instance_valid(c):
			c.queue_free()
	clouds.clear()

	_island_aabb = _compute_island_aabb()
	var center := _island_aabb.get_center()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rings_spawned := 0
	var skipped := 0

	for i in count:
		var kind := _pick_kind(rng, rings_spawned)
		var s := rng.randf_range(min_scale, max_scale)
		var pos := _find_position(kind, s, center, rng)
		if pos.x == INF:
			skipped += 1
			continue
		if kind == RING:
			rings_spawned += 1

		var cloud := CLOUD_SCENE.instantiate() as Cloud
		cloud.cloud_index = kind
		cloud.drift_center = Vector3(center.x, 0.0, center.z)
		cloud.drift_box_size = drift_box_size
		cloud.drift_speed = drift_speed * (ring_drift_factor if kind == RING else 1.0)
		cloud.set_cloud_scale(s)
		add_child(cloud)
		cloud.global_position = pos
		cloud.rotation.y = rng.randf() * TAU
		clouds.append(cloud)

	if skipped > 0:
		push_warning("CloudField: skipped %d cloud(s) - no spot with %.0f m clearance (raise field_radius or lower count)." % [skipped, min_clearance])
	if print_stats:
		_report.call_deferred()


## Triangles the GPU will draw from `from`, using the same distance bands as the visibility ranges.
func estimate_visible_triangles(from: Vector3) -> int:
	var total := 0
	for c in clouds:
		if not is_instance_valid(c):
			continue
		var d := from.distance_to(c.global_position)
		for lod in 3:
			if d >= Cloud.LOD_RANGES[lod].x and d < Cloud.LOD_RANGES[lod].y:
				total += c.lod_triangles[lod]
				break
	return total


# ---------------------------------------------------------------------- internals
func _report() -> void:
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	var from: Vector3 = cam.global_position if cam != null else _island_aabb.get_center()
	var visible_tris := estimate_visible_triangles(from)
	var worst := 0
	for c in clouds:
		worst += c.lod_triangles[0]
	var verdict := "OK" if visible_tris <= triangle_budget else "OVER BUDGET"
	print("[CloudField] %d clouds | ~%d visible triangles from %s (budget %d: %s) | all-LOD0 worst case %d"
		% [clouds.size(), visible_tris, "camera" if cam != null else "island centre", triangle_budget, verdict, worst])


func _pick_kind(rng: RandomNumberGenerator, rings_spawned: int) -> int:
	var total := 0.0
	for k in WEIGHTS:
		if k == RING and rings_spawned >= ring_max:
			continue
		total += float(WEIGHTS[k])
	var roll := rng.randf() * total
	for k in WEIGHTS:
		if k == RING and rings_spawned >= ring_max:
			continue
		roll -= float(WEIGHTS[k])
		if roll <= 0.0:
			return k
	return 1


func _cloud_bounds(pos: Vector3, kind: int, s: float) -> AABB:
	# Conservative: the footprint is a square that contains the cloud at any Y rotation.
	var a := Cloud.get_local_aabb(kind)
	var r := Vector2(a.size.x, a.size.z).length() * 0.5 * s
	return AABB(Vector3(pos.x - r, pos.y + a.position.y * s, pos.z - r), Vector3(2.0 * r, a.size.y * s, 2.0 * r))


func _is_clear(bounds: AABB) -> bool:
	return not bounds.grow(min_clearance).intersects(_island_aabb)


func _candidate(kind: int, s: float, center: Vector3, rng: RandomNumberGenerator, radius_scale: float = 1.0) -> Vector3:
	var a := Cloud.get_local_aabb(kind)
	var min_r := 30.0
	var max_r := field_radius
	if kind in TOWERING:
		min_r = far_ring_distance + 5.0
	elif kind == RING:
		min_r = 0.0
		max_r = 50.0
	var r := sqrt(rng.randf_range(min_r * min_r, max_r * max_r)) * radius_scale
	var ang := rng.randf() * TAU
	var y: float
	if kind == RING:
		# Entire cloud below the island (+ clearance) so the player sees it from above.
		y = _island_aabb.position.y - min_clearance - a.size.y * s - rng.randf_range(0.0, 15.0)
	elif kind in STRATO:
		y = island_top() + rng.randf_range(-20.0, 10.0)
	else:
		y = island_top() + rng.randf_range(-20.0, 60.0)
	return Vector3(center.x + cos(ang) * r, y, center.z + sin(ang) * r)


func _find_position(kind: int, s: float, center: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var last := Vector3.ZERO
	for attempt in 60:
		last = _candidate(kind, s, center, rng)
		if _is_clear(_cloud_bounds(last, kind, s)):
			return last
	if kind == RING:
		return Vector3(INF, 0.0, 0.0)
	# Fallback: slide the last candidate straight outward until the clearance rule holds.
	var dir := Vector3(last.x - center.x, 0.0, last.z - center.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.RIGHT
	var min_r := far_ring_distance + 5.0 if kind in TOWERING else 30.0
	var radius := maxf(Vector2(last.x - center.x, last.z - center.z).length(), min_r)
	while radius <= field_radius:
		var p := Vector3(center.x + dir.x * radius, last.y, center.z + dir.z * radius)
		if _is_clear(_cloud_bounds(p, kind, s)):
			return p
		radius += 10.0
	return Vector3(INF, 0.0, 0.0)


func island_top() -> float:
	return _island_aabb.end.y


func _compute_island_aabb() -> AABB:
	var node: Node3D = null
	if not island_path.is_empty():
		node = get_node_or_null(island_path) as Node3D
		if node == null:
			push_warning("CloudField: island_path %s not found - using the fallback box." % island_path)
	if node != null:
		var have := false
		var box := AABB()
		for n in node.find_children("*", "CollisionShape3D", true, false):
			var cs := n as CollisionShape3D
			if cs == null or cs.shape == null or cs.disabled:
				continue
			var dbg := cs.shape.get_debug_mesh()
			if dbg == null:
				continue
			var bb: AABB = cs.global_transform * dbg.get_aabb()
			box = bb if not have else box.merge(bb)
			have = true
		if not have:   # no collision shapes: fall back to the visuals
			for n in node.find_children("*", "VisualInstance3D", true, false):
				var vi := n as VisualInstance3D
				var bb: AABB = vi.global_transform * vi.get_aabb()
				box = bb if not have else box.merge(bb)
				have = true
		if have:
			return box
		push_warning("CloudField: island has no collision shapes or visuals - using the fallback box.")
	var size := fallback_island_size
	return AABB(Vector3(island_center.x - size.x * 0.5, island_top_y - size.y, island_center.z - size.z * 0.5), size)
