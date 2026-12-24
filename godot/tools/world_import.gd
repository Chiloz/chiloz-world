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
## 2026-12-22 THE MASTER PLAN (data/plan.json, data/ground.bin; tools/godot/makeplan.py): the hills, the ground levelled under
## roads and plots, the moved mini houses, and everything that stood in the way. Godot does NOT notice when this script or the
## plan changes: run tools/godot/freshworld.sh, which gives every chunk a new root name so it is imported again.
const Cutter := preload("res://scripts/world/cutter.gd")
const TOWER := Vector3(20, -1.166, -172)
const Plan := preload("res://scripts/world/worldplan.gd")
var _lamp_cells := {}

const FORMAT_MASK := Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2


func _post_import(scene: Node) -> Object:
	_cut_stadium = String(scene.name).begins_with("world_town")
	var groups := {}
	var keep := {}
	var chunk := String(scene.name).trim_prefix("world_").get_slice("_", 0)
	if chunk == "town" or chunk == "terrain":
		# 2026-12-22 (evening): every baked post along a road goes; lamps.gd sets the road kit's lamp there instead
		for l in JSON.parse_string(FileAccess.get_file_as_string("res://world/lamps.json")):
			if Plan.street_dist(float(l[0]), float(l[2])) < 9.0:
				_lamp_cells[Vector2i(floori(float(l[0]) / 4.0), floori(float(l[2]) / 4.0))] = Vector2(float(l[0]), float(l[2]))
		for l in Plan.data().lamp_drops:
			_lamp_cells[Vector2i(floori(float(l[0]) / 4.0), floori(float(l[1]) / 4.0))] = Vector2(float(l[0]), float(l[1]))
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
			var inside := String(mi.name).contains("_int")          # furniture and rooms inside the hotel: no shadows, they sit under its roof
			var key: String = "%s|%d|%d|%s|%d%s" % [cell, int(small), int(s_solid), _sig(mat), fmt, "i" if inside else ""]
			var terrain := String(scene.name).begins_with("world_terrain")
			var src: Mesh = mi.mesh
			var ss := s
			var sx := xf
			if terrain and _is_square_tex(mat) and _near_old_bridge(box):
				src = _no_old_bridges(mi.mesh, s, xf)      # N1: the old bridges (merged into one mesh in the web)
				ss = 0
			elif terrain or _near_cut(box) or _near_stadium(box):
				src = _holed(mi.mesh, s, xf, terrain)
				ss = 0
			if src.get_surface_count() == 0:
				continue
			var parts := _planned(src, ss, sx, String(mi.name), chunk, small)      # the master plan
			for part in parts:
				var k2 := key
				if part[1] != "":                                    # a moved house: merged where it stands now
					k2 = "%s|%s" % [part[1], key.get_slice("|", 1) + "|" + key.get_slice("|", 2) + "|" + key.get_slice("|", 3) + "|" + str(fmt)]
				if not groups.has(k2):
					var st2 := SurfaceTool.new()
					st2.begin(Mesh.PRIMITIVE_TRIANGLES)
					groups[k2] = {"st": st2, "mat": mat, "small": small, "solid": s_solid, "n": 0, "inside": inside}
				groups[k2].st.append_from(part[0], 0, part[2])
				groups[k2].n += 1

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
		var whole := mesh                                          # 2026-12-24 (speed): dense meshes in smaller pieces, see _pieces
		var first: MeshInstance3D = null
		if not g.inside and not g.small and _opaque(g.mat):
		for piece in _pieces(whole):
			var mi := MeshInstance3D.new()
			mi.name = "m%d_%s" % [i, "small" if g.small else "big"] if first == null else "m%d_%s_%d" % [i, "small" if g.small else "big", merged.get_child_count()]
			mi.mesh = _with_lods(piece, g.mat, chunk != "terrain")
			if g.inside:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if g.small:
				mi.visibility_range_end = SMALL_RANGE
				mi.visibility_range_end_margin = 15.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				mi.add_to_group("world_small", true)
			else:
				mi.add_to_group("world_big", true)
			merged.add_child(mi)
			mi.owner = scene
			if first == null:
				first = mi
		if g.solid and first:
			var shape := whole.create_trimesh_shape()
			if shape:
				var body := StaticBody3D.new()
				body.name = "col"
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				first.add_child(body)
				body.owner = scene
				cs.owner = scene
				solids += 1
		i += 1

	# drop the original pieces (keep water and anything that could not be merged)
	for child in scene.get_children():
		if child != merged:
			_prune(child, keep)
	print("[world import] %s: %d pieces -> %d merged meshes (%d solid), %d water, %d kept, %d meshes after cutting" % [scene.name, before, i, solids, water, keep.size() - water, merged.get_child_count()])
	return scene


## 2026-12-24 (speed). The hotel's furniture was ONE mesh of 270,000 triangles: always near, always drawn in full. A mesh with many
## triangles is cut into cells small enough that each has a few thousand; each cell then has its own simpler versions and can be off screen.
const PIECE_TRIS := 9000
func _pieces(mesh: ArrayMesh) -> Array:
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	if idx.size() / 3 <= PIECE_TRIS:
		return [mesh]
	var size := 96.0
	var cells := {}
	while true:
		cells = {}
		var most := 0
		for t in range(0, idx.size() - 2, 3):
			var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
			var k := Vector3i(floori(c.x / size), floori(c.y / maxf(size, 24.0)), floori(c.z / size))
			if not cells.has(k):
				cells[k] = PackedInt32Array()
			cells[k].append_array(PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]))
			most = maxi(most, cells[k].size() / 3)
		if most <= PIECE_TRIS or size <= 13.0:
			break
		size *= 0.5
	var out: Array = []
	for k in cells:
		var use := {}
		var order := PackedInt32Array()
		var ni := PackedInt32Array()
		for q in cells[k]:
			if not use.has(q):
				use[q] = order.size()
				order.append(q)
			ni.append(use[q])
		var b: Array = []
		b.resize(Mesh.ARRAY_MAX)
		for w in Mesh.ARRAY_MAX:
			if a[w] == null or w == Mesh.ARRAY_INDEX:
				continue
			var per: int = a[w].size() / v.size()
			var src = a[w]
			var dst = src.duplicate()
			dst.resize(order.size() * per)
			for j in order.size():
				for u in per:
					dst[j * per + u] = src[order[j] * per + u]
			b[w] = dst
		b[Mesh.ARRAY_INDEX] = ni
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		out.append(m)
	return out


func _opaque(m: Material) -> bool:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and b.albedo_color.a > 0.99
	return false


## Gives a merged mesh simpler versions for distance (Godot switches automatically; the quality
## setting decides how early). Tiny meshes are not worth it.
## small = 16 bit positions and normals (half the memory, and the graphics chip reads less). Not for the ground: its pieces would
## not meet to the last millimetre.
const LOD_MIN_TRIS := 300
func _with_lods(mesh: ArrayMesh, mat: Material, small: bool) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var tris := (idx.size() if idx.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if small and arrays[Mesh.ARRAY_NORMAL] != null else 0
	if tris < LOD_MIN_TRIS:
		var plain := ArrayMesh.new()
		plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		plain.surface_set_material(0, mat)
		return plain
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat, "", flags)
	im.generate_lods(60.0, 25.0, [])
	var out := im.get_mesh()
	if out != null and out.get_surface_count() > 0:
		return out
	mesh.surface_set_material(0, mat)
	return mesh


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


## The master plan applied to one surface. Returns [[mesh, new cell or "", transform], ...] (empty = all of it went).
func _planned(mesh: Mesh, s: int, xf: Transform3D, nm: String, chunk: String, _small: bool) -> Array:
	if chunk == "city":
		var box := AABB(TOWER + Vector3(-2.15, 0.08, 25.7), Vector3(4.3, 3.27, 2.9))      # JOKACHI TOWER's doorway (tower.gd DOOR_BOX)
		if (xf * mesh.get_aabb()).intersects(box):
			var cut: Mesh = Cutter.surface(mesh, s, xf, box)
			return [] if cut == null else [[cut, "", xf]]
		return _fin_front(mesh, s, xf)
	if chunk != "town" and chunk != "terrain" and chunk != "park":
		return [[_one(mesh, s), "", xf]]
	if chunk == "town" and (nm.contains("murram") or nm == "town_tar" or nm == "town_tarPlain" or nm == "town_market" or nm.contains("streetlights")):
		return []                                                  # the dirt lanes are real streets now (roadnet.gd)
	if chunk == "terrain" and nm.begins_with("terrain"):
		return [[_shaped_ground(mesh, s, xf), "", Transform3D()]]
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	for i in v.size():
		v[i] = xf * v[i]
	var nb := xf.basis.inverse().transposed()
	for i in nr.size():
		nr[i] = (nb * nr[i]).normalized()
	var houses := chunk == "town" and (nm.contains("houseKit") or nm.contains("trim"))
	var lampy := nm.contains("streetlights") or (chunk == "terrain" and nm.begins_with("roads"))
	var movers: Array = []
	if houses:
		var box := AABB(v[0], Vector3.ZERO)
		for p in v:
			box = box.expand(p)
		for h in Plan.data().moves:
			if box.grow(9.0).has_point(Vector3(float(h.ox), box.get_center().y, float(h.oz))):
				movers.append(h)
	var stay := PackedInt32Array()
	var moved := {}
	for t in range(0, idx.size() - 2, 3):
		var c: Vector3 = (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
		var tri := [idx[t], idx[t + 1], idx[t + 2]]
		var gone := false
		for h in movers:
			var rot := float(h.orot)
			var q := Vector2(c.x - float(h.ox), c.z - float(h.oz))
			var lx := q.x * cos(rot) - q.y * sin(rot)
			var lz := q.x * sin(rot) + q.y * cos(rot)
			if absf(lx) < 8.5 and lz > -7.5 and lz < 8.7:
				if not moved.has(h.id):
					moved[h.id] = [h, PackedInt32Array()]
				moved[h.id][1].append_array(tri)
				gone = true
				break
		if gone:
			continue
		if lampy:
			var cc := Vector2i(floori(c.x / 4.0), floori(c.z / 4.0))
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var lp = _lamp_cells.get(cc + Vector2i(dx, dz))
					if lp != null and (lp as Vector2).distance_to(Vector2(c.x, c.z)) < 2.4:
						gone = true
			if not gone and chunk == "terrain" and Plan.road_dist(c.x, c.z) > 9.0 and not _by_old_road(c.x, c.z):
				gone = true                                          # a sign or post of a road that is not there any more
			if not gone and chunk == "terrain" and Plan.on_tarmac(c.x, c.z):
				gone = true                                          # it would stand in the wider road or on a roundabout
		else:
			for d in Plan.data().drops:
				if c.x > float(d[0]) and c.x < float(d[1]) and c.z > float(d[2]) and c.z < float(d[3]):
					gone = true
					break
		if not gone:
			stay.append_array(tri)
	var out: Array = []
	for id in moved:
		var h: Dictionary = moved[id][0]
		var from := Transform3D(Basis(Vector3.UP, float(h.orot)), Vector3(float(h.ox), float(h.ofy), float(h.oz)))
		var to := Transform3D(Basis(Vector3.UP, float(h.rot)), Vector3(float(h.x), float(h.y) + float(h.up), float(h.z)))
		out.append([_pick(a, v, nr, moved[id][1], false), "%d,%d" % [floori(float(h.x) / CELL), floori(float(h.z) / CELL)], to * from.affine_inverse()])
	if stay.size() > 0:
		out.append([_pick(a, v, nr, stay, true), "", Transform3D()])
	return out


## FIN TOWER's front (painted glass, painted door, the blind wall behind them) goes: scripts/world/fin_tower.gd builds a real one.
## Its columns, bronze door frame, canopy and sign stay.
func _fin_front(mesh: Mesh, s: int, xf: Transform3D) -> Array:
	var box: AABB = xf * mesh.get_aabb()
	if box.position.x > 48.1 or box.end.x < -8.1 or box.position.z > -109.9 or box.end.z < -110.3 or box.position.z < -112.0:
		return [[_one(mesh, s), "", xf]]
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var keep := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var q := AABB(xf * v[idx[t]], Vector3.ZERO).expand(xf * v[idx[t + 1]]).expand(xf * v[idx[t + 2]])
		var sign: bool = q.position.y > 3.7 and q.position.x > 13.9 and q.end.x < 26.1
		if q.position.x > 19.9 and q.end.x < 20.1 and q.position.z > -110.4 and q.end.y < 2.1:
			continue                                             # the post in the middle of the doorway
		if q.size.z < 0.02 and q.position.z > -110.2 and q.position.z < -109.98 and q.end.y < 6.1 and q.size.x > 1.0 and q.size.y > 0.4 and q.position.x > -8.1 and q.end.x < 48.1 and not sign:
			continue
		keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	if keep.is_empty():
		return []
	a[Mesh.ARRAY_INDEX] = keep
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return [[out, "", xf]]


## signs and posts of the web's own network stay where they are, unless that road is gone (then _planned drops them)
func _by_old_road(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(Vector2(112, 5.5)) < 14.0      # the old house's front path


func _one(mesh: Mesh, s: int) -> Mesh:
	if s == 0 and mesh.get_surface_count() == 1:
		return mesh
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
	return out


## the triangles `idx` of a surface already in world space; ground = things standing on the ground follow it up or down
func _pick(a: Array, v: PackedVector3Array, nr: PackedVector3Array, idx: PackedInt32Array, ground: bool) -> ArrayMesh:
	var b := a.duplicate()
	var w := v.duplicate()
	if ground:
		for i in w.size():
			w[i].y += Plan.delta(w[i].x, w[i].z)
			for k in (Plan.data().get("round_top", []) as Array).size():       # the city's paving stays under the roundabout too
				var c: Array = Plan.data().rounds[k]
				if Vector2(w[i].x - float(c[0]), w[i].z - float(c[1])).length() < 16.0 and absf(w[i].y - float(Plan.data().round_top[k])) < 0.2:
					w[i].y = minf(w[i].y, float(Plan.data().round_top[k]) - 0.02)
	b[Mesh.ARRAY_VERTEX] = w
	if nr.size() > 0:
		b[Mesh.ARRAY_NORMAL] = nr
	b[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	return out


## The ground with its hills and level road beds: 4 m triangles are split to 2 m where the plan changes something (an edge is
## split or not by its own ends only, so neighbours always agree and no cracks open), then every point moves by delta().
func _shaped_ground(mesh: Mesh, s: int, xf: Transform3D) -> ArrayMesh:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var tg := a[Mesh.ARRAY_TANGENT] != null
	for i in v.size():
		v[i] = xf * v[i]
	var mids := {}
	var split := func(i: int, j: int) -> int:
		var key := Vector2i(mini(i, j), maxi(i, j))
		if mids.has(key):
			return mids[key]
		var p := v[i]
		var q := v[j]
		var r := -1
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if d > 3.0 and d < 6.5:
			var m := (p + q) * 0.5
			var touched := false
			for o in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
				if absf(Plan.delta(m.x + o.x, m.z + o.y)) > 0.01:
					touched = true
			if touched:
				r = v.size()
				v.append(m)
				nr.append((nr[i] + nr[j]).normalized())
				if uv.size() > 0:
					uv.append((uv[i] + uv[j]) * 0.5)
		mids[key] = r
		return r
	var out := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var A := idx[t]
		var B := idx[t + 1]
		var C := idx[t + 2]
		var ab: int = split.call(A, B)
		var bc: int = split.call(B, C)
		var ca: int = split.call(C, A)
		var n := int(ab >= 0) + int(bc >= 0) + int(ca >= 0)
		if n == 0:
			out.append_array([A, B, C])
		elif n == 3:
			out.append_array([A, ab, ca, ab, B, bc, ca, bc, C, ab, bc, ca])
		else:
			# turn the triangle so the odd edge is first
			for k in 3:
				if (n == 1 and ab >= 0) or (n == 2 and ab < 0):
					break
				var T := A
				A = B
				B = C
				C = T
				var E := ab
				ab = bc
				bc = ca
				ca = E
			if n == 1:
				out.append_array([A, ab, C, ab, B, C])
			else:
				out.append_array([A, B, bc, A, bc, ca, ca, bc, C])
	for i in v.size():
		var p := v[i]
		var d0 := Plan.delta(p.x, p.z)
		v[i].y += d0
		for k in (Plan.data().get("round_top", []) as Array).size():       # little bumps came up through the roundabouts as tufts of grass
			var c: Array = Plan.data().rounds[k]
			if Vector2(p.x - float(c[0]), p.z - float(c[1])).length() < 16.0 and Plan.road_dist(p.x, p.z) < 11.0:
				v[i].y = minf(v[i].y, float(Plan.data().round_top[k]))
		var gx := (Plan.delta(p.x + 1.0, p.z) - Plan.delta(p.x - 1.0, p.z)) * 0.5
		var gz := (Plan.delta(p.x, p.z + 1.0) - Plan.delta(p.x, p.z - 1.0)) * 0.5
		if gx != 0.0 or gz != 0.0:
			var n0 := nr[i]
			var ny := maxf(0.2, n0.y)
			nr[i] = Vector3(n0.x / ny - gx, 1.0, n0.z / ny - gz).normalized()
	var b: Array = []
	b.resize(Mesh.ARRAY_MAX)
	b[Mesh.ARRAY_VERTEX] = v
	b[Mesh.ARRAY_NORMAL] = nr
	if uv.size() > 0:
		b[Mesh.ARRAY_TEX_UV] = uv
	if tg:
		var tan := PackedFloat32Array()
		tan.resize(v.size() * 4)
		for i in v.size():
			var tv := Vector3(1, 0, 0).slide(nr[i]).normalized()
			tan[i * 4] = tv.x
			tan[i * 4 + 1] = tv.y
			tan[i * 4 + 2] = tv.z
			tan[i * 4 + 3] = 1.0
		b[Mesh.ARRAY_TANGENT] = tan
	b[Mesh.ARRAY_INDEX] = out
	var m2 := ArrayMesh.new()
	m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	return m2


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
