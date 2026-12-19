class_name Cloud
extends Node3D
## One drifting cloud: loads one of the 9 fixed GLBs, applies the shared cloud shader to
## its three LOD meshes, sets visibility ranges, and drifts along a shared wind direction.
##
## All clouds share ONE ShaderMaterial, so a day/night script only has to call
## Cloud.set_time_of_day(t) (or set any other parameter via Cloud.get_shared_material()).

const CLOUD_SHADER: Shader = preload("res://shaders/cloud.gdshader")
const CLOUD_PATHS: PackedStringArray = [
	"res://assets/clouds/cloud_01_broad_cumulus.glb",
	"res://assets/clouds/cloud_02_towering_cumulus.glb",
	"res://assets/clouds/cloud_03_horizontal_stratocumulus.glb",
	"res://assets/clouds/cloud_04_compact_cumulus.glb",
	"res://assets/clouds/cloud_05_flattened_cloud_ring.glb",
	"res://assets/clouds/cloud_06_layered_cloud_bank.glb",
	"res://assets/clouds/cloud_07_turret_cumulus.glb",
	"res://assets/clouds/cloud_08_broad_billowing_cumulus.glb",
	"res://assets/clouds/cloud_09_grand_towering_cumulus.glb",
]
## [begin, end] in metres for LOD0, LOD1, LOD2. Beyond 400 m everything is hidden.
const LOD_RANGES: Array[Vector2] = [Vector2(0.0, 60.0), Vector2(60.0, 160.0), Vector2(160.0, 400.0)]
const FADE_MARGIN: float = 10.0

## Shared by every cloud (static), so the whole sky moves together. Horizontal only.
static var wind_direction: Vector3 = Vector3(1.0, 0.0, 0.25).normalized()

static var _material: ShaderMaterial
static var _mesh_cache: Dictionary = {}   # index -> Array[Mesh] (LOD0..2)
static var _tri_cache: Dictionary = {}    # index -> PackedInt32Array (LOD0..2 triangle counts)
static var _aabb_cache: Dictionary = {}   # index -> AABB (LOD0, local space, base pivot)

@export_range(1, 9) var cloud_index: int = 1:
	set(value):
		cloud_index = clampi(value, 1, 9)
		if _built:
			_build()
@export var drift_speed: float = 0.4          ## metres / second along wind_direction
@export var drift_box_size: float = 600.0     ## clouds wrap around a box this wide, centred on drift_center
@export var drift_center: Vector3 = Vector3.ZERO
@export var edge_fade: float = 40.0           ## clouds shrink to nothing over the last N metres before wrapping, so they never pop

var base_scale: float = -1.0
var lod_triangles: PackedInt32Array = PackedInt32Array([0, 0, 0])

var _lods: Array[MeshInstance3D] = []
var _built: bool = false


# ----------------------------------------------------------------------- static API
static func get_shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = CLOUD_SHADER
	return _material


## Day/night hook: 0 = midnight, 0.25 = dawn, 0.5 = noon, 0.75 = sunset.
static func set_time_of_day(t: float) -> void:
	get_shared_material().set_shader_parameter("time_of_day", clampf(t, 0.0, 1.0))


static func get_lod_meshes(index: int) -> Array:
	index = clampi(index, 1, 9)
	if _mesh_cache.has(index):
		return _mesh_cache[index]
	var path: String = CLOUD_PATHS[index - 1]
	var meshes: Array = [null, null, null]
	if not ResourceLoader.exists(path):
		push_error("Cloud: missing %s (did you run tools/fix_clouds.py and let Godot import the GLBs?)" % path)
		return meshes
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Cloud: could not load %s" % path)
		return meshes
	var root: Node = packed.instantiate()
	for lod in 3:
		var found := root.find_children("CloudMesh_LOD%d*" % lod, "MeshInstance3D", true, false)
		if found.size() > 0:
			meshes[lod] = (found[0] as MeshInstance3D).mesh
		else:
			push_error("Cloud: %s has no CloudMesh_LOD%d node" % [path, lod])
	root.free()
	_mesh_cache[index] = meshes
	return meshes


static func get_lod_triangles(index: int) -> PackedInt32Array:
	index = clampi(index, 1, 9)
	if _tri_cache.has(index):
		return _tri_cache[index]
	var counts := PackedInt32Array([0, 0, 0])
	var meshes := get_lod_meshes(index)
	for lod in 3:
		var mesh := meshes[lod] as Mesh
		if mesh == null:
			continue
		var total := 0
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			if idx != null and (idx as PackedInt32Array).size() > 0:
				total += (idx as PackedInt32Array).size() / 3
			else:
				total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		counts[lod] = total
	_tri_cache[index] = counts
	return counts


## LOD0 bounds in local space (pivot at the cloud's base, so aabb.position.y is ~0).
static func get_local_aabb(index: int) -> AABB:
	index = clampi(index, 1, 9)
	if _aabb_cache.has(index):
		return _aabb_cache[index]
	var mesh := get_lod_meshes(index)[0] as Mesh
	var box := mesh.get_aabb() if mesh != null else AABB(Vector3(-4, 0, -2), Vector3(8, 3, 4))
	_aabb_cache[index] = box
	return box


# --------------------------------------------------------------------------- node
func _ready() -> void:
	if base_scale <= 0.0:
		base_scale = maxf(scale.x, 0.001)
	_build()
	_built = true


func set_cloud_scale(value: float) -> void:
	base_scale = maxf(value, 0.001)
	scale = Vector3.ONE * base_scale


func _build() -> void:
	for mi in _lods:
		if is_instance_valid(mi):
			mi.queue_free()
	_lods.clear()

	var meshes := get_lod_meshes(cloud_index)
	lod_triangles = get_lod_triangles(cloud_index)
	var material := get_shared_material()

	for lod in 3:
		var mesh := meshes[lod] as Mesh
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "LOD%d" % lod
		mi.mesh = mesh
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # clouds never cast shadows - fake it instead
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visibility_range_begin = LOD_RANGES[lod].x
		mi.visibility_range_end = LOD_RANGES[lod].y
		# LOD0 starts at 0 m so it has nothing to fade in from; LOD2 ends at 400 m and fades out there.
		mi.visibility_range_begin_margin = FADE_MARGIN if lod > 0 else 0.0
		mi.visibility_range_end_margin = FADE_MARGIN
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mi)
		_lods.append(mi)


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	var half := drift_box_size * 0.5
	var p := global_position + wind_direction * drift_speed * delta
	var rel := Vector2(p.x - drift_center.x, p.z - drift_center.z)
	if rel.x > half:
		rel.x -= drift_box_size
	elif rel.x < -half:
		rel.x += drift_box_size
	if rel.y > half:
		rel.y -= drift_box_size
	elif rel.y < -half:
		rel.y += drift_box_size
	global_position = Vector3(drift_center.x + rel.x, p.y, drift_center.z + rel.y)

	# Shrink to nothing right at the wrap seam so a cloud never visibly teleports.
	var to_edge := half - maxf(absf(rel.x), absf(rel.y))
	var k := smoothstep(0.0, 1.0, clampf(to_edge / maxf(edge_fade, 0.001), 0.0, 1.0))
	scale = Vector3.ONE * base_scale * maxf(k, 0.001)
