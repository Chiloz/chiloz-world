@tool
extends EditorScenePostImport
## Runs when Godot imports a baked character (characters/*.glb, made by tools/godot/exportcharacters.mjs).
## A web character is ~40 little spheres; drawn as-is, 20 residents would cost ~800 draw calls.
## So:
##  * RIG: everything that moves together (the BODY, the HEAD, each ARM, FOOT, EAR and EYE) is merged
##    into one mesh per material, under its moving part. Animation still works, far fewer draw calls.
##  * FAR: the whole character merged into a single mesh (standing pose) for when it is far away.
## character.gd decides when each one shows (visibility ranges), so the switch costs nothing at runtime.

const PARTS := ["BODY", "HEAD", "ARM_L", "ARM_R", "FOOT_L", "FOOT_R", "EAR_L", "EAR_R", "EYE_L", "EYE_R"]


func _post_import(scene: Node) -> Object:
	var rig := {}    # part node -> {sig -> SurfaceTool}, plus materials
	var far := {}    # sig -> SurfaceTool
	var mats := {}   # sig -> Material
	var originals: Array = []
	for mi: MeshInstance3D in _meshes(scene):
		if mi.mesh == null:
			continue
		originals.append(mi)
		var part: Node3D = _part_of(mi, scene)
		var to_part: Transform3D = _relative(mi, part)
		var to_root: Transform3D = _relative(mi, scene)
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat: Material = mi.get_active_material(s)
			var sig: String = _sig(mat) + "|" + str(mi.mesh.surface_get_format(s) & (Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV))
			mats[sig] = mat
			if not rig.has(part):
				rig[part] = {}
			if not rig[part].has(sig):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				rig[part][sig] = st
			rig[part][sig].append_from(mi.mesh, s, to_part)
			if not far.has(sig):
				var st2 := SurfaceTool.new()
				st2.begin(Mesh.PRIMITIVE_TRIANGLES)
				far[sig] = st2
			far[sig].append_from(mi.mesh, s, to_root)
	# drop the little spheres
	for mi in originals:
		mi.mesh = null
	_prune_empty(scene)
	# one mesh (several surfaces) per moving part
	for part in rig:
		var am := ArrayMesh.new()
		for sig in rig[part]:
			var arrays: Array = rig[part][sig].commit_to_arrays()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			am.surface_set_material(am.get_surface_count() - 1, mats[sig])
		var m := MeshInstance3D.new()
		m.name = "rig"
		m.mesh = am
		m.add_to_group("char_rig", true)
		part.add_child(m)
		m.owner = scene
	var fam := ArrayMesh.new()
	for sig in far:
		fam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, far[sig].commit_to_arrays())
		fam.surface_set_material(fam.get_surface_count() - 1, mats[sig])
	var fm := MeshInstance3D.new()
	fm.name = "FAR"
	fm.mesh = fam
	fm.add_to_group("char_far", true)
	scene.add_child(fm)
	fm.owner = scene
	return scene


func _part_of(n: Node, scene: Node) -> Node3D:
	var p := n.get_parent()
	while p != null and p != scene:
		if PARTS.has(String(p.name)):
			return p
		p = p.get_parent()
	return scene as Node3D


func _relative(n: Node3D, to: Node) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != to:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


func _prune_empty(n: Node) -> bool:
	var keep := PARTS.has(String(n.name)) or n.get_parent() == null
	for c in n.get_children():
		if _prune_empty(c):
			keep = true
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		keep = true
	if not keep and n.get_parent() != null and n.get_child_count() == 0:
		n.get_parent().remove_child(n)
		n.free()
		return false
	return true


func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _sig(m: Material) -> String:
	if m == null:
		return "none"
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		var t: String = "" if b.albedo_texture == null else str(b.albedo_texture.get_rid().get_id())
		return "|".join([b.albedo_color.to_html(), t, b.transparency, b.shading_mode, snappedf(b.roughness, 0.05), snappedf(b.metallic, 0.05), int(b.emission_enabled), b.emission.to_html()])
	return str(m.get_instance_id())
