extends Node3D
## The 560 trees of Kopala, standing exactly where they stand in the web game (world/trees.json).
## Each 120 m cell gets one MultiMesh per tree model, so a whole grove is a single draw call
## and cells far from the camera switch off (visibility range).

const MODELS := preload("res://world/trees_v1.glb")
const STADIUM := preload("res://scripts/world/stadium.gd")
const PLAN := preload("res://scripts/world/worldplan.gd")
const CELL := 80.0     # small cells so far groves switch to simpler models and switch off sooner

## web species -> model in trees_v1.glb, and its height in metres (manifest.json uses the same numbers)
const SPECIES := {
	"oak": ["CommonTree_1", 12.0], "maple": ["CommonTree_3", 12.5], "birch": ["CommonTree_5", 10.0],
	"jacaranda": ["CommonTree_1", 11.0], "scotspine": ["Pine_1", 15.0], "spruce": ["Pine_3", 13.5],
	"mango": ["CommonTree_3", 0.0], "poplar": ["CommonTree_5", 0.0], "eucalyptus": ["CommonTree_5", 0.0],
	"cedar": ["Pine_3", 0.0], "corkoak": ["CommonTree_1", 0.0], "olive": ["CommonTree_1", 0.0],
	"willow": ["CommonTree_3", 0.0], "cypress": ["Pine_1", 0.0], "acacia": ["CommonTree_5", 0.0],
	"palm": ["TwistedTree_1", 0.0], "baobab": ["TwistedTree_1", 0.0],
}
const BLOSSOM := preload("res://world/leaves_jacaranda.png")

@export var view_distance := 320.0
var count := 0
var _sets: Array = []      # G11: [MultiMesh, still mesh, wind mesh] (Settings -> Wind sway swaps them)
var _wind_cache := {}
const FOLIAGE := preload("res://shaders/foliage.gdshader")


func _ready() -> void:
	var f := FileAccess.open("res://world/trees.json", FileAccess.READ)
	if f == null:
		push_warning("trees.json missing")
		return
	var list: Array = JSON.parse_string(f.get_as_text())
	var lib := MODELS.instantiate()
	var meshes := {}   # model name -> {mesh, top}
	var cells := {}    # "cx,cz|model|tint" -> Array[Transform3D]
	var bodies := StaticBody3D.new()
	bodies.name = "Trunks"
	add_child(bodies)
	for s in PLAN.data().get("street_trees", []):       # jacarandas along the town roads (makeplan.py): x, z, y, size
		list.append({"id": "jacaranda", "x": s[0], "z": s[1], "y": float(s[2]) - PLAN.delta(float(s[0]), float(s[1])), "sc": s[3], "yaw": fmod(float(s[0]) * 7.3 + float(s[1]), TAU), "h": 9, "street": true})
	for t in list:
		if STADIUM.covers(float(t.x), float(t.z)):
			continue                       # 2026-12-22: Kopala Stadium stands where the trees round the old pitch were
		if not t.has("street") and PLAN.blocked(float(t.x), float(t.z), 2.2):
			continue                       # 2026-12-22: the master plan's roads, villa plots, moved houses, stadium forecourt
		var sp: Array = SPECIES.get(t.id, ["CommonTree_1", 0.0]) if not t.has("street") else ["CommonTree_3", 9.5]
		var model: String = sp[0]
		if not meshes.has(model):
			var mi := lib.find_child(model, true, false) as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			meshes[model] = {"mesh": _fix_leaves(mi.mesh, false), "tint": null, "top": mi.mesh.get_aabb().end.y}
		var h: float = sp[1] if sp[1] > 0.0 else max(6.0, float(t.h))
		var s: float = h / meshes[model].top * float(t.sc)
		var xf := Transform3D(Basis(Vector3.UP, float(t.yaw)).scaled(Vector3(s, s, s)), Vector3(t.x, float(t.y) + PLAN.delta(float(t.x), float(t.z)), t.z))
		var tint := "j" if t.id == "jacaranda" else ""
		if t.has("street"):
			tint = "s"                         # slim trunk, wide crown: it stands in a 1 m square of the footpath
		var key := "%d,%d|%s|%s" % [floori(t.x / CELL), floori(t.z / CELL), model, tint]
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
		# trunk you bump into
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = (0.28 if not t.has("street") else 0.22) * float(t.sc)
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = Vector3(t.x, float(t.y) + 2.0 + PLAN.delta(float(t.x), float(t.z)), t.z)
		bodies.add_child(cs)
		count += 1
	var tinted := {}
	for key in cells:
		var parts: PackedStringArray = key.split("|")
		var model := parts[1]
		var mesh: Mesh = meshes[model].mesh
		if parts[2] == "j":
			if not tinted.has(model):
				tinted[model] = _fix_leaves(meshes[model].mesh, true)
			mesh = tinted[model]
		elif parts[2] == "s":
			if not tinted.has("street"):
				tinted["street"] = _street_tree(_fix_leaves(meshes[model].mesh, true))
			mesh = tinted["street"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		_sets.append([mm, mesh, _wind_mesh(mesh, float(meshes[model].top))])
		var xfs: Array = cells[key]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "trees_" + key.replace("|", "_").replace(",", "_")
		mmi.multimesh = mm
		mmi.visibility_range_end = view_distance
		mmi.visibility_range_end_margin = 20.0
		mmi.add_to_group("trees")
		add_child(mmi)
	lib.queue_free()
	print("[trees] %d trees in %d groups" % [count, cells.size()])
	Settings.changed.connect(_apply_wind)
	_apply_wind()


## The street jacaranda: the same model with a slim trunk and a crown spread like an umbrella over the road.
func _street_tree(src: Mesh) -> Mesh:
	var out := ImporterMesh.new()                              # makes the simpler versions for a distance too
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var k := lerpf(0.42, 1.3, smoothstep(1.2, 4.6, v[i].y))
			v[i] = Vector3(v[i].x * k, v[i].y, v[i].z * k)
		a[Mesh.ARRAY_VERTEX] = v
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, src.surface_get_material(s))
	out.generate_lods(60.0, 25.0, [])
	return out.get_mesh()


## G11: trees sway with the wind (shaders/foliage.gdshader) unless Settings -> Wind sway is off
func _apply_wind() -> void:
	for e in _sets:
		(e[0] as MultiMesh).mesh = e[2] if Settings.wind_fx else e[1]


func _wind_mesh(src: Mesh, top: float) -> Mesh:
	if _wind_cache.has(src):
		return _wind_cache[src]
	var m: Mesh = src.duplicate()
	for i in m.get_surface_count():
		var b := m.surface_get_material(i) as BaseMaterial3D
		if b == null:
			continue
		var sm := ShaderMaterial.new()
		sm.shader = FOLIAGE
		sm.set_shader_parameter("albedo", b.albedo_color)
		sm.set_shader_parameter("has_tex", b.albedo_texture != null)
		if b.albedo_texture:
			sm.set_shader_parameter("albedo_tex", b.albedo_texture)
		sm.set_shader_parameter("use_vcol", b.vertex_color_use_as_albedo)
		sm.set_shader_parameter("leaf", b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
		sm.set_shader_parameter("scissor", b.alpha_scissor_threshold)
		sm.set_shader_parameter("top", maxf(top, 0.1))
		sm.set_shader_parameter("uv_scale", Vector2(b.uv1_scale.x, b.uv1_scale.y))
		sm.set_shader_parameter("uv_offset", Vector2(b.uv1_offset.x, b.uv1_offset.y))
		sm.set_shader_parameter("roughness_v", b.roughness)
		m.surface_set_material(i, sm)
	_wind_cache[src] = m
	return m


## Leaves need cut-out transparency and both faces drawn; jacaranda gets its purple bloom.
func _fix_leaves(src: Mesh, purple: bool) -> Mesh:
	var m: Mesh = src.duplicate()
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i)
		if mat is BaseMaterial3D and String(mat.resource_name).to_lower().contains("lea"):
			var leaf: BaseMaterial3D = mat.duplicate()
			leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			leaf.alpha_scissor_threshold = 0.4
			leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
			if purple:                             # tinting the green leaves made them black: real purple blossom now
				leaf.albedo_texture = BLOSSOM
				leaf.albedo_color = Color.WHITE
			m.surface_set_material(i, leaf)
	return m
