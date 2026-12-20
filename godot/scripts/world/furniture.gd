class_name Furniture
extends RefCounted
## Furniture from the web's furniture pack (godot/data/furniture.json = public/assets/models/furniture.json, built by
## tools/packfurniture.py; the same 23 pieces the hotel uses): beds, sofas, chairs, tables, closets, bookcases, lamps,
## plants, vases. Each part (Wood, White, Sheets, Sofa...) is a flat triangle list; we give it a colour from a palette
## and cache one ArrayMesh per piece and palette.
## Every model faces +X (its back, headboard or backrest is at -X). place() turns it to face a direction.

const PALETTES := {
	"classic": {"Wood": "7a4a2a", "DarkWood": "4a2c1a", "DarkBrown": "4a2c1a", "White": "fbfaf6", "Sheets": "18305c", "Sofa": "e5d6b8",
		"Top": "f2e7c9", "Metal": "c9a24a", "Red": "8e2438", "Vase": "7fc4d8", "Green": "4da352", "Pages": "efe6d0", "Cover2": "2c6e9b",
		"Cover3": "3f8f45", "Cover4": "8e2438"},
	"navy": {"Sofa": "23426f", "Sheets": "e9dcc0"},
	"wine": {"Sofa": "7c2438", "Sheets": "7c2438"},
	"forest": {"Sofa": "3d6b4a", "Sheets": "efe8d8", "Wood": "a07850"},
	"sun": {"Sofa": "d9a441", "Sheets": "f4f0e6", "Wood": "b88a5a"},
}
static var _data := {}
static var _cache := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/furniture.json", FileAccess.READ)
		if f:
			_data = JSON.parse_string(f.get_as_text())
	return _data


static func mesh(model: String, palette := "classic") -> ArrayMesh:
	var key := model + "|" + palette
	if _cache.has(key):
		return _cache[key]
	var d: Dictionary = data().get(model, {})
	if d.is_empty():
		return null
	var pal: Dictionary = PALETTES.classic.duplicate()
	pal.merge(PALETTES.get(palette, {}), true)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in d.parts:
		var v: Array = d.parts[part]
		var col := Color("#" + String(pal.get(part, "9a8a7a")))
		for t in range(0, v.size() - 8, 9):
			for k in [0, 2, 1]:                                  # three.js counter-clockwise -> Godot clockwise
				st.set_color(col)
				st.add_vertex(Vector3(float(v[t + k * 3]), float(v[t + k * 3 + 1]), float(v[t + k * 3 + 2])))
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	m.surface_set_material(0, mat)
	_cache[key] = m
	return m


## puts a piece in `parent` (local position `at`), its front facing `face` (a direction in the parent's XZ plane)
static func place(parent: Node3D, model: String, at: Vector3, face: Vector3, scale := 1.3, palette := "classic", solid := true) -> MeshInstance3D:
	var m := mesh(model, palette)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.name = model
	mi.scale = Vector3.ONE * scale
	mi.position = at
	mi.rotation.y = atan2(-face.z, face.x)
	parent.add_child(mi)
	if solid:
		var sz: Array = data()[model].size
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2])) * 0.92
		cs.shape = bs
		cs.position.y = float(sz[1]) * 0.5
		b.add_child(cs)
		mi.add_child(b)
	return mi
