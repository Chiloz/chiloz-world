extends RefCounted
## THE VILLA KIT (2026-12-22): puts buildings together from the shared modular parts in world/villakit/villa_kit.glb
## (parts list: world/villakit/PARTS.md; generator: tools/villakit/build_villa_kit.py, built by Sonnet from
## Josaphat's villa pictures, checked and fixed by cloud Claude).
##
##   var k := VillaKit.new()
##   k.put("wall_plaster_4m", Vector3(0, 0, 0))            # rotation in degrees and scale are optional
##   k.build(parent)                                        # one mesh per material + one collision body
##
## Kit frame: metres, 2 m grid, floors 3.6 m apart, the FRONT of the house looks to -Z. Hundreds of parts end up as about
## a dozen draw calls, because everything with the same material is baked into one mesh.

const FILE := "res://world/villakit/villa_kit.glb"

static var _parts := {}          # name -> {mesh, faces: PackedVector3Array, empties: [[name, Transform3D]]}

var led: StandardMaterial3D      # the LED strips of this building (villas.gd dims them by day)
var lights: Array = []           # [part name, Transform3D] of every LIGHT_ marker
var count := 0
var mirror := false              # build the whole thing the other way round (x -> -x)
var _st := {"shell": {}, "inside": {}}
var _mats := {}
var _faces := PackedVector3Array()


static func parts() -> Dictionary:
	if not _parts.is_empty():
		return _parts
	var root: Node = (load(FILE) as PackedScene).instantiate()
	for n in root.get_children():
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		var faces := PackedVector3Array()
		var empties := []
		for c in mi.get_children():
			if c is StaticBody3D:
				for s in c.find_children("*", "CollisionShape3D", true, false):
					var sh := (s as CollisionShape3D).shape as ConcavePolygonShape3D
					if sh:
						faces.append_array((c as Node3D).transform * (s as Node3D).transform * sh.get_faces())
			else:
				empties.append([String(c.name), (c as Node3D).transform])
		_parts[String(mi.name)] = {"mesh": mi.mesh, "faces": faces, "empties": empties}
	root.free()
	return _parts


func put(part: String, at: Vector3, yaw := 0.0, scale := Vector3.ONE, inside := false, solid := true) -> void:
	var p = parts().get(part)
	if p == null:
		push_error("[villakit] no part called " + part)
		return
	var x := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)) * Basis.from_scale(scale), at)
	var mesh: Mesh = p.mesh
	var group: Dictionary = _st["inside" if inside else "shell"]
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		var key := m.resource_name
		if not group.has(key):
			group[key] = SurfaceTool.new()
			_mats[key] = m
		(group[key] as SurfaceTool).append_from(mesh, s, x)
	if solid:
		_faces.append_array(x * (p.faces as PackedVector3Array))
	for e in p.empties:
		if String(e[0]).begins_with("LIGHT"):
			lights.append([part, x * (e[1] as Transform3D)])
	count += 1


## A plain box in one of the kit's materials (terraces, garden walls, lawns).
func box(mat: String, a: Vector3, b: Vector3, solid := true) -> void:
	var bm := BoxMesh.new()
	bm.size = b - a
	var x := Transform3D(Basis(), (a + b) * 0.5)
	var arr := bm.get_mesh_arrays()
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	for i in pos.size():                                       # same 2 m texture tiles as the kit
		var q := (pos[i] + x.origin) / 2.0
		var n := nor[i].abs()
		uv.append(Vector2(q.x, q.z) if n.y > 0.5 else (Vector2(q.x, -q.y) if n.z > 0.5 else Vector2(q.z, -q.y)))
		col.append(Color.WHITE)
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var group: Dictionary = _st.shell
	if not group.has(mat):
		group[mat] = SurfaceTool.new()
	(group[mat] as SurfaceTool).append_from(am, 0, x)
	if solid:
		_faces.append_array(x * bm.get_faces())


## A box standing on `at` (its bottom middle), turned by yaw. Any material name; build() gets the ones that are not in the kit.
func block(mat: String, at: Vector3, size: Vector3, yaw := 0.0, inside := false, solid := true) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	shape(mat, bm, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at + Vector3(0, size.y * 0.5, 0)), inside, solid)


## Any simple mesh (cylinder, sphere, box).
func shape(mat: String, m: PrimitiveMesh, x: Transform3D, inside := false, solid := false) -> void:
	var group: Dictionary = _st["inside" if inside else "shell"]
	var arr := m.get_mesh_arrays()
	var col := PackedColorArray()
	col.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	col.fill(Color.WHITE)
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if not group.has(mat):
		group[mat] = SurfaceTool.new()
	(group[mat] as SurfaceTool).append_from(am, 0, x)
	if solid:
		_faces.append_array(x * m.get_faces())


## 2026-12-24 (speed): parts that differ only in a plain colour become ONE mesh with the colour in its corners (a draw call each, before).
## quiet = the materials whose parts throw no shadow (they end up in "plainq").
var merge_plain := false
var quiet: Array = []
func _merge(extra: Dictionary) -> void:
	var group: Dictionary = _st.shell
	for key in group.keys():
		var m := extra.get(key) as StandardMaterial3D
		if m == null or m.albedo_texture or m.emission_enabled or m.metallic > 0.1 or m.albedo_color.a < 1.0:
			continue
		var arr: Array = (group[key] as SurfaceTool).commit_to_arrays()
		var col := PackedColorArray()
		col.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		col.fill(m.albedo_color)
		arr[Mesh.ARRAY_COLOR] = col
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var to := "plainq" if key in quiet else "plain"
		if not group.has(to):
			group[to] = SurfaceTool.new()
		(group[to] as SurfaceTool).append_from(am, 0, Transform3D())
		group.erase(key)
	var pm := StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.vertex_color_is_srgb = true
	pm.roughness = 0.95
	_mats["plain"] = pm
	_mats["plainq"] = pm


## 2026-12-24 (speed): with simpler versions for a distance, Godot picks them by itself
static func _lodded(st: SurfaceTool) -> Mesh:
	st.index()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0 or mesh.surface_get_array_index_len(0) < 900:
		return mesh
	var im := ImporterMesh.from_mesh(mesh)
	im.generate_lods(60.0, 25.0, [])
	var out := im.get_mesh()
	return out if out != null and out.get_surface_count() == mesh.get_surface_count() else mesh


## extra: materials that are not in the kit, by name (e.g. {"lawn": ...})
func build(parent: Node3D, extra := {}, inside_range := 70.0) -> void:
	for p in parts().values():                                 # box() may use a material no placed part brought along
		for s in (p.mesh as Mesh).get_surface_count():
			var m: Material = (p.mesh as Mesh).surface_get_material(s)
			if not _mats.has(m.resource_name):
				_mats[m.resource_name] = m
	led = (_mats["led_warm"] as StandardMaterial3D).duplicate()
	_mats["led_warm"] = led
	_mats.merge(extra, true)
	if merge_plain:
		_merge(extra)
	var holder := parent
	if mirror:
		holder = Node3D.new()
		holder.name = "Mirrored"
		holder.scale = Vector3(-1, 1, 1)
		parent.add_child(holder)
		for i in _faces.size():
			_faces[i].x = -_faces[i].x
	for g in _st:
		for key in _st[g]:
			var mi := MeshInstance3D.new()
			mi.name = "%s_%s" % [g, key]
			mi.mesh = _lodded(_st[g][key])
			mi.material_override = _mats[key]
			if key == "glass" or key == "led_warm":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if g == "inside":                                   # furniture: only drawn when you are near
				mi.visibility_range_end = inside_range
			holder.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_faces)
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	_st = {"shell": {}, "inside": {}}
