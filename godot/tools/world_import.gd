@tool
extends EditorScenePostImport
## Runs when Godot imports a baked world chunk (world/world_*.glb). Three jobs:
##
## 1. MERGE. The web world arrives as thousands of small pieces (5,000+ draw calls a frame, which
##    is what made weak laptops crawl). Pieces in the same 64 m cell that share a material, a vertex
##    format and a size class are merged into one mesh. Same look, a fraction of the draw calls.
## 2. COLLIDE. Every solid merged mesh gets one trimesh collision body (floors, stairs, walls).
## 3. WATER. Meshes tagged WATER_* keep their own node and get the Chiloz water shader.
##
## Small props (benches, signs, lamps, cars) are kept apart from big ones (buildings, terrain,
## roads) and put in the "world_small" group, so the quality setting can hide them at a distance.
## All of this happens once at import and is cached; the game does no work for it at start.

const WATER_SHADER := preload("res://shaders/water.gdshader")
const CELL := 64.0          # merge cell for small props
const BIG_CELL := 192.0     # merge cell for buildings, terrain and roads (bigger = fewer draw calls)
const SMALL := 14.0          # a piece whose bounding box is smaller than this (m) is a "small prop"
const SMALL_RANGE := 220.0   # default view range of small props (settings.gd changes it at runtime)

## Meshes whose names contain one of these never block the player.
const NO_COLLIDE := ["WATER_", "leaf", "Leaf", "foliage", "glass_light", "beam", "halo", "glow", "sky"]
## G6: the ground sheet is baked flat right over three bodies of water (the web hides it there with its shader), so it
## covered the hotel pool, the Villa pool and the mountain lake and you stood on top of them. Ground triangles inside
## these outlines and not higher than "top" are dropped at import. [kind, x0/cx, x1/cz, z0/a, z1/b, top]
const HOLES := [
	["box", 228.0, 240.0, -126.0, -96.0, 0.9],         # JOKACHI Grand Samfya pool (config.js HOTEL_POOL)
	["box", 179.8, 192.6, 329.2, 333.4, 0.5],          # the Villa pool (villaplan.js POOL)
	["ellipse", 28.0, -321.0, 30.0, 18.0, 1.2],        # the mountain lake (config.js LAKE_F)
]
## G11 deep water: the old shallow floors under the water are cut away (from every chunk) so that
## scripts/atmos/deepwater.gd can put real depth there: the sea floor more than 5 m out from the shore, the park lake's
## bed, and the floors of the hotel pool and the Villa pool. Only triangles lying wholly under the water go.
## [kind, ..., top]: "sea" = [min metres from the shoreline, top], "lake" = [max lake radius q, top], "box" = [x0, x1, z0, z1, top]
const DEEP_CUTS := [
	["sea", 5.0, -0.37],
	["lake", 1.15, -3.29],
	["box", 228.0, 240.0, -126.0, -96.0, 0.5],
	["box", 179.8, 192.6, 329.2, 333.4, 0.2],
]
## 2026-12-22 KOPALA STADIUM (scripts/world/stadium.gd) stands where the town football pitch was. Everything baked inside its
## footprint in the town chunk (the old pitch, its small stand, the floodlight tower, the gate, lamp posts, murram paths) is
## dropped at import, mesh and collision alike. [x0, x1, z0, z1] = stadium.gd BOUNDS_MIN/BOUNDS_MAX.
const STADIUM_CUT := [-271.0, -131.0, -169.0, -51.0]
var _cut_stadium := false

const FORMAT_MASK := Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2


func _post_import(scene: Node) -> Object:
	_cut_stadium = String(scene.name).begins_with("world_town")
	var groups := {}
	var keep := {}
	var before := 0
	var water := 0
	for mi: MeshInstance3D in _meshes(scene):
		if mi.mesh == null:
			continue
		before += 1
		var conv := _converted_water(mi, scene)
		if conv == "DROP":
			continue                # play-test 1: a shader-only light patch the baker wrote as a grey slab
		if conv != "":
			mi.name = conv          # G6: pools, the mountain lake and the falls were baked grey and solid
		if mi.name.begins_with("WATER_"):
			mi.material_override = _water_material(String(mi.name))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not mi.name.begins_with("WATER_fall"):
				mi.add_to_group("water_body", true)    # a surface you can swim under (falls are only a curtain)
			keep[mi] = true
			water += 1
			continue
		var xf: Transform3D = _to_scene(mi, scene)
		var box: AABB = xf * mi.mesh.get_aabb()
		var small: bool = box.size.length() < SMALL
		var c: Vector3 = box.get_center()
		var cs_: float = CELL if small else BIG_CELL
		var cell: String = "%d,%d" % [floori(c.x / cs_), floori(c.z / cs_)]
		var solid: bool = not _skip(String(mi.name))
		var mergeable := true
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				mergeable = false
		if not mergeable:
			keep[mi] = true
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if String(scene.name).begins_with("world_terrain") and _is_tarmac(mat):
				continue            # N1 2026-12-20: the old web tarmac; scripts/world/roadnet.gd builds the roads now
			var fmt: int = mi.mesh.surface_get_format(s) & FORMAT_MASK
			var s_solid := solid and not _is_decal(mat)
			var key: String = "%s|%d|%d|%s|%d" % [cell, int(small), int(s_solid), _sig(mat), fmt]
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = {"st": st, "mat": mat, "small": small, "solid": s_solid, "n": 0}
			var terrain := String(scene.name).begins_with("world_terrain")
			if terrain and _is_square_tex(mat) and _near_old_bridge(box):
				var nb := _no_old_bridges(mi.mesh, s, xf)      # N1: the old bridges (merged into one mesh in the web)
				if nb.get_surface_count() > 0:
					groups[key].st.append_from(nb, 0, xf)
			elif terrain or _near_cut(box) or _near_stadium(box):
				var holed := _holed(mi.mesh, s, xf, terrain)
				if holed.get_surface_count() > 0:
					groups[key].st.append_from(holed, 0, xf)
			else:
				groups[key].st.append_from(mi.mesh, s, xf)
			groups[key].n += 1

	# build the merged world
	var merged := Node3D.new()
	merged.name = "Merged"
	scene.add_child(merged)
	merged.owner = scene
	var i := 0
	var solids := 0
	for key in groups:
		var g: Dictionary = groups[key]
		var mesh: ArrayMesh = g.st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		if String(scene.name).begins_with("world_hotel"):
			mesh = _lift_band(mesh, 0.5, 0.7, 0.035)    # N1 audit: the hotel grounds lay 2 cm over the terrain (flicker)
		mesh = _with_lods(mesh, g.mat)
		var mi := MeshInstance3D.new()
		mi.name = "m%d_%s" % [i, "small" if g.small else "big"]
		mi.mesh = mesh
		if g.small:
			mi.visibility_range_end = SMALL_RANGE
			mi.visibility_range_end_margin = 15.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mi.add_to_group("world_small", true)
		else:
			mi.add_to_group("world_big", true)
		merged.add_child(mi)
		mi.owner = scene
		if g.solid:
			var shape := mesh.create_trimesh_shape()
			if shape:
				var body := StaticBody3D.new()
				body.name = "col"
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				mi.add_child(body)
				body.owner = scene
				cs.owner = scene
				solids += 1
		i += 1

	# drop the original pieces (keep water and anything that could not be merged)
	for child in scene.get_children():
		if child != merged:
			_prune(child, keep)
	print("[world import] %s: %d pieces -> %d merged meshes (%d solid), %d water, %d kept" % [scene.name, before, i, solids, water, keep.size() - water])
	return scene


## Gives a merged mesh simpler versions for distance (Godot switches automatically; the quality
## setting decides how early). Tiny meshes are not worth it.
const LOD_MIN_TRIS := 600
func _with_lods(mesh: ArrayMesh, mat: Material) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var tris := (idx.size() if idx.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	if tris < LOD_MIN_TRIS:
		mesh.surface_set_material(0, mat)
		return mesh
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat)
	im.generate_lods(60.0, 25.0, [])
	var out := im.get_mesh()
	return out if out != null and out.get_surface_count() > 0 else mesh


## Removes every node under n that is not in keep and has nothing in keep below it. Returns true if n stays.
func _prune(n: Node, keep: Dictionary) -> bool:
	var stays := keep.has(n)
	for c in n.get_children():
		if _prune(c, keep):
			stays = true
	if not stays:
		n.get_parent().remove_child(n)
		n.free()
		return false
	if n is MeshInstance3D and not keep.has(n):
		(n as MeshInstance3D).mesh = null   # a holder of kept children, its own piece was merged
	return true


func _to_scene(n: Node3D, scene: Node) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != scene:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _near_stadium(box: AABB) -> bool:
	return _cut_stadium and box.end.x > STADIUM_CUT[0] and box.position.x < STADIUM_CUT[1] and box.end.z > STADIUM_CUT[2] and box.position.z < STADIUM_CUT[3]


## One surface of a ground mesh without the triangles that lie over a HOLE (see HOLES).
func _near_cut(box: AABB) -> bool:
	if box.end.x > 265.0 and box.position.y < -0.3:
		return true
	if box.end.x > -25.0 and box.position.x < 65.0 and box.end.z > 185.0 and box.position.z < 265.0 and box.position.y < -3.2:
		return true
	for c in DEEP_CUTS:
		if c[0] == "box" and box.end.x > c[1] and box.position.x < c[2] and box.end.z > c[3] and box.position.z < c[4] and box.position.y < c[5]:
			return true
	return false


static func _sea_x(z: float) -> float:
	return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0)


static func _lake_q(x: float, z: float) -> float:
	var dx := x - 20.0
	var dz := z - 225.0
	var th := atan2(dz, dx)
	var r := 1.0 + 0.10 * sin(3.0 * th + 0.8) + 0.06 * sin(5.0 * th + 2.0)
	return Vector2(dx / 40.0, dz / 32.0).length() / r


func _in_deep_cut(c: Vector3, top: float, terrain: bool) -> bool:
	for h in DEEP_CUTS:
		match h[0]:
			"sea":
				if terrain and c.x - _sea_x(c.z) > h[1] and top < h[2]:
					return true
			"lake":
				if _lake_q(c.x, c.z) < h[1] and top < h[2]:
					return true
			"box":
				if c.x > h[1] and c.x < h[2] and c.z > h[3] and c.z < h[4] and top < h[5]:
					return true
	return false


func _holed(mesh: Mesh, s: int, xf: Transform3D, terrain := true) -> ArrayMesh:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	var keep := PackedInt32Array()
	var dropped := 0
	for t in range(0, idx.size() - 2, 3):
		var p0: Vector3 = xf * v[idx[t]]
		var p1: Vector3 = xf * v[idx[t + 1]]
		var p2: Vector3 = xf * v[idx[t + 2]]
		var c := (p0 + p1 + p2) / 3.0
		var top := maxf(p0.y, maxf(p1.y, p2.y))
		var inside := _in_deep_cut(c, top, terrain)
		if not inside and _cut_stadium:
			inside = c.x > STADIUM_CUT[0] and c.x < STADIUM_CUT[1] and c.z > STADIUM_CUT[2] and c.z < STADIUM_CUT[3]
		for h in (HOLES if terrain and not inside else []):
			if h[0] == "box":
				inside = c.x > h[1] and c.x < h[2] and c.z > h[3] and c.z < h[4] and top < h[5]
			else:
				var qx: float = (c.x - h[1]) / h[3]
				var qz: float = (c.z - h[2]) / h[4]
				inside = qx * qx + qz * qz < 1.0 and top < h[5]
			if inside:
				break
		if inside:
			dropped += 1
		else:
			keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	a[Mesh.ARRAY_INDEX] = keep
	var out := ArrayMesh.new()
	if keep.size() > 0:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	if dropped > 0:
		print("[world import]   holes: dropped %d triangles (water holes / stadium footprint)" % dropped)
	return out


## Identical-looking materials count as one (the web exporter writes a copy per object).
var _sigs := {}
func _sig(m: Material) -> String:
	if m == null:
		return "none"
	if _sigs.has(m):
		return _sigs[m]
	var s := str(m.get_instance_id())
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		var tex := func(t: Texture2D) -> String: return "" if t == null else (t.resource_path if t.resource_path != "" else str(t.get_rid().get_id()))
		s = "|".join([b.albedo_color.to_html(), tex.call(b.albedo_texture), tex.call(b.normal_texture), tex.call(b.emission_texture),
			b.transparency, b.cull_mode, b.shading_mode, int(b.vertex_color_use_as_albedo), snappedf(b.roughness, 0.05), snappedf(b.metallic, 0.05),
			int(b.emission_enabled), b.emission.to_html(), b.uv1_scale, b.uv1_offset, b.alpha_scissor_threshold, int(b.texture_repeat)])
	_sigs[m] = s
	return s


## G6: the web draws pools, fountains, the mountain lake and its falls with its own water shaders, which the baker could
## only write as a plain grey material, so they came in as grey, SOLID slabs (you walked on the hotel pool). They are
## recognised by that exact grey, no texture and no vertex colours: flat ones become swimmable water, the mountain's
## upright ones become the falls (a curtain you can swim through). Returns the new name, or "" for anything else.
var _conv_n := 0
func _converted_water(mi: MeshInstance3D, scene: Node) -> String:
	if mi.mesh.get_surface_count() != 1:
		return ""
	var m: Material = mi.get_surface_override_material(0)
	if m == null:
		m = mi.material_override if mi.material_override else mi.mesh.surface_get_material(0)
	if not m is StandardMaterial3D:
		return ""
	var b := m as StandardMaterial3D
	var c := b.albedo_color
	if b.albedo_texture != null or b.vertex_color_use_as_albedo or absf(c.r - c.g) > 0.01 or absf(c.g - c.b) > 0.01:
		return ""
	if absf(c.r - 0.5333) > 0.02 and absf(c.r - 0.7567) > 0.02:
		return ""
	if mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
		return ""
	var box: AABB = _to_scene(mi, scene) * mi.mesh.get_aabb()
	# play-test 1, bug 3: the Villa aquarium's light on the living-room floor (a 10 x 8 m shader patch at floor level,
	# villa.js / aquarium.js) is not water. The tank's real water is built by scripts/atmos/aquarium.gd.
	var bc := box.get_center()
	if bc.x > 178.0 and bc.x < 201.0 and bc.z > 334.0 and bc.z < 349.0 and box.size.y < 0.12 and bc.y < 1.0:
		return "DROP"
	_conv_n += 1
	if box.size.y < 0.12 and box.size.x * box.size.z > 4.0:
		return ("WATER_lake_mtn%d" if box.size.x > 30.0 else "WATER_pool_%d") % _conv_n
	if String(mi.name).begins_with("peaks") and box.size.y > 3.0:
		return "WATER_fall_%d" % _conv_n
	return ""


## play-test 1, bug 4: see-through light decals (wall washes, light pools: blended, almost fully transparent) were
## solid, and the wash over the Villa's back wall ran across the open back door = an invisible wall.
func _is_decal(m: Material) -> bool:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.albedo_color.a < 0.1
	return false


## N1: the web's wooden bridges stood where public/parkfield.js says the stream is, but the stream mesh moved, so
## they stood on the grass beside it. Their wood and stone (256 x 256 textures) near those spots are dropped;
## roadnet.gd lays new bridges wherever a road really crosses water.
var _bridge_mids: Array = []
func _near_old_bridge(box: AABB) -> bool:
	if _bridge_mids.is_empty():
		var f := FileAccess.open("res://data/roads.json", FileAccess.READ)
		if f == null:
			return false
		var d: Dictionary = JSON.parse_string(f.get_as_text())
		for nm in d.roads:
			var r: Dictionary = d.roads[nm]
			for b in r.bridges:
				var a: Array = r.pts[int(b[0])]
				var c: Array = r.pts[int(b[1])]
				_bridge_mids.append(Vector2((float(a[0]) + float(c[0])) * 0.5, (float(a[1]) + float(c[1])) * 0.5))
	for m in _bridge_mids:
		if box.grow(16.0).has_point(Vector3(m.x, box.get_center().y, m.y)):
			return true
	return false


func _no_old_bridges(mesh: Mesh, s: int, xf: Transform3D) -> ArrayMesh:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	var keep := PackedInt32Array()
	var dropped := 0
	for t in range(0, idx.size() - 2, 3):
		var c: Vector3 = (xf * v[idx[t]] + xf * v[idx[t + 1]] + xf * v[idx[t + 2]]) / 3.0
		var near := false
		for m in _bridge_mids:
			if Vector2(c.x, c.z).distance_to(m) < 16.0:
				near = true
				break
		if near:
			dropped += 1
		else:
			keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	a[Mesh.ARRAY_INDEX] = keep
	var out := ArrayMesh.new()
	if keep.size() > 0:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	print("[world import]   N1: dropped %d triangles of the old bridges" % dropped)
	return out


## moves every vertex whose height is in [lo, hi] up by `by` (the hotel's paving: 2 cm over the ground sheet made
## them z-fight; 277 spots in tools/audit.gd)
func _lift_band(mesh: ArrayMesh, lo: float, hi: float, by: float) -> ArrayMesh:
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n := 0
	for i in v.size():
		if v[i].y >= lo and v[i].y <= hi:
			v[i].y += by
			n += 1
	if n == 0:
		return mesh
	a[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	out.surface_set_material(0, mesh.surface_get_material(0))
	return out


func _is_square_tex(m: Material) -> bool:
	if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture:
		var t: Texture2D = (m as BaseMaterial3D).albedo_texture
		return t.get_width() == 256 and t.get_height() == 256
	return false


## N1: the web's asphalt (public/roads.js roadTexture(): a 256 x 512 canvas, with or without lane lines)
func _is_tarmac(m: Material) -> bool:
	if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture:
		var t: Texture2D = (m as BaseMaterial3D).albedo_texture
		return t.get_width() == 256 and t.get_height() == 512
	return false


func _skip(n: String) -> bool:
	for k in NO_COLLIDE:
		if n.contains(k):
			return true
	return false


func _water_material(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	if n.contains("fall"):
		m.set_shader_parameter("fall", 1.0)
	elif n.contains("sea"):
		m.set_shader_parameter("shallow", Color(0.16, 0.62, 0.66))
		m.set_shader_parameter("deep", Color(0.03, 0.2, 0.36))
		m.set_shader_parameter("wave_height", 0.18)
		m.set_shader_parameter("wave_scale", 0.06)
	elif n.contains("lake") or n.contains("stream"):
		m.set_shader_parameter("shallow", Color(0.22, 0.5, 0.42))
		m.set_shader_parameter("deep", Color(0.05, 0.22, 0.24))
		m.set_shader_parameter("wave_height", 0.03)
		m.set_shader_parameter("wave_scale", 0.2)
	else:  # pools
		m.set_shader_parameter("shallow", Color(0.35, 0.82, 0.92))
		m.set_shader_parameter("deep", Color(0.1, 0.48, 0.72))
		m.set_shader_parameter("wave_height", 0.01)
		m.set_shader_parameter("wave_scale", 0.5)
	return m
