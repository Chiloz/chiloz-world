extends Node3D
## The 560 trees of Kopala, standing exactly where they stand in the web game (world/trees.json).
## Each 120 m cell gets one MultiMesh per tree model, so a whole grove is a single draw call
## and cells far from the camera switch off (visibility range).

const MODELS := preload("res://world/trees_v1.glb")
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
const JACARANDA := Color(0.56, 0.36, 0.79)

@export var view_distance := 320.0
var count := 0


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
	for t in list:
		var sp: Array = SPECIES.get(t.id, ["CommonTree_1", 0.0])
		var model: String = sp[0]
		if not meshes.has(model):
			var mi := lib.find_child(model, true, false) as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			meshes[model] = {"mesh": _fix_leaves(mi.mesh, false), "tint": null, "top": mi.mesh.get_aabb().end.y}
		var h: float = sp[1] if sp[1] > 0.0 else max(6.0, float(t.h))
		var s: float = h / meshes[model].top * float(t.sc)
		var xf := Transform3D(Basis(Vector3.UP, float(t.yaw)).scaled(Vector3(s, s, s)), Vector3(t.x, t.y, t.z))
		var tint := "j" if t.id == "jacaranda" else ""
		var key := "%d,%d|%s|%s" % [floori(t.x / CELL), floori(t.z / CELL), model, tint]
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
		# trunk you bump into
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.28 * float(t.sc)
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = Vector3(t.x, t.y + 2.0, t.z)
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
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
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
			if purple:
				leaf.albedo_color = JACARANDA
			m.surface_set_material(i, leaf)
	return m
