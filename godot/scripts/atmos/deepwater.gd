extends Node3D
## G11 deep water: real depth under the water you can swim in.
##
## The baked world had shallow floors everywhere (the sea 1.3 m, the park lake 1.6 m, the hotel pool 0.2-1.1 m).
## tools/world_import.gd now cuts those old floors away (DEEP_CUTS) and this builds new ones, with collision:
## * THE SEA off Samfya Beach: the beach slopes gently into the water (the same slope as the web for the first 15 m),
##   then sand and seagrass down to ~6 m, a rocky reef with coral at 6-9 m, a DROP-OFF from 80 m out that falls to
##   ~42 m, and the dark deep zone at ~55 m. The deep part is only drawn while you are under the sea (from the surface
##   the water's depth colour hides it anyway), the middle part only within 260 m.
## * THE PARK LAKE: a bowl that goes down to ~7.5 m in the middle, the same outline as the web's lake.
## * THE HOTEL POOL (1.2 m shallow end -> 3.2 m deep end) and THE VILLA POOL (1.3 -> 2.7 m), tiled.
## Floors use shaders/seabed.gdshader (sand / mud / tiles by depth, caustics in shallow water).

const SEA_Y := -0.323
const PARK_Y := -1.422555
const WL := -3.272555             # the park lake's surface
const BED_Y := -4.872555          # the web's (shallow) lake bed in the middle
const LC := Vector2(20.0, 225.0)
const LAKE_AX := 40.0
const LAKE_AZ := 32.0
const SHADER := preload("res://shaders/seabed.gdshader")
## 2026-12-19: the underwater reef base (scripts/sea/opensea.gd) stands on a flat square of seabed here
const REEF := Vector3(572.0, -54.0, 200.0)
const REEF_FLAT := 100.0          # half-size of the flat square (the base is 200 x 200 m)
const REEF_BLEND := 28.0
const Z0 := -600.0
const Z1 := 600.0
const BLOCK := 60.0
## [x0, x1, z0, z1, surface, shallow depth, deep depth, along x?, entry ramp length (m, 0 = none)]
## The hotel pool keeps the web's "beach entry" (hotel.js: a 4 m ramp down to 1.15 m along its west side), then deepens
## to 3 m toward the east end. The Villa pool: 1.3 m at its steps end, 2.7 m at the far end.
const POOLS := {
	"hotel": [228.0, 240.0, -126.0, -96.0, 0.54, 1.15, 3.0, true, 4.0],
	"villa": [179.8, 192.6, 329.2, 333.4, 0.25, 1.3, 2.7, true, 0.0],
}


## how deep a pool is at fraction u along it (0 = the x0 / z0 end)
static func pool_depth(p: Array, u: float) -> float:
	var length: float = (float(p[1]) - float(p[0])) if p[7] else (float(p[3]) - float(p[2]))
	var ramp: float = p[8]
	var d: float = float(p[5]) * (clampf(u * length / ramp, 0.0, 1.0) if ramp > 0.0 else 1.0)
	return maxf(d + (float(p[6]) - float(p[5])) * smoothstep(0.45, 0.72, u), 0.05)

var main: Node
var deep_meshes: Array = []       # drawn only while under the sea
var mats := {}
var noise := FastNoiseLite.new()
var built := {}                   # name -> triangles (tests)
var ladders: Array = []           # {pool, at (in the water at the ladder), out (direction onto the deck)}


func setup(m: Node) -> void:
	main = m
	noise.seed = 1212
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	for k in [0, 1, 2]:
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("mode", float(k))
		mats[k] = mat
	mats[1].set_shader_parameter("surface_y", WL)
	_build_sea()
	_build_lake()
	for p in POOLS:
		_build_pool(p, POOLS[p])
	Settings.changed.connect(_on_settings)
	_on_settings()


func _on_settings() -> void:
	for k in mats:
		(mats[k] as ShaderMaterial).set_shader_parameter("caustics", 1.0 if Settings.under_fx else 0.0)


func _process(_delta: float) -> void:
	if main == null or main.water == null:
		return
	var on: bool = main.water.underwater and main.water.under_depth > 0.5
	if on:
		var cam := get_viewport().get_camera_3d()
		on = cam != null and cam.global_position.x > 250.0
	for mi in deep_meshes:
		(mi as MeshInstance3D).visible = on


## ---------------------------------------------------------------- the sea
static func sea_x(z: float) -> float:
	return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0)


## the seabed's height d metres out from the shoreline at z
func sea_floor(d: float, z: float) -> float:
	var x := sea_x(z) + d
	var y: float
	if d < 15.0:
		y = SEA_Y + 0.12 - maxf(d, -3.0) * 0.09 - 0.06                     # under the web's beach slope (hidden near shore)
	elif d < 55.0:
		y = lerpf(SEA_Y + 0.12 - 1.35 - 0.06, -6.0, smoothstep(15.0, 55.0, d))
	elif d < 80.0:
		y = lerpf(-6.0, -9.0, smoothstep(55.0, 80.0, d))
	elif d < 118.0:
		var k := (d - 80.0) / 38.0
		y = lerpf(-9.0, -42.0, k * k * (3.0 - 2.0 * k))                     # the drop-off
	else:
		y = lerpf(-42.0, -55.0, clampf((d - 118.0) / 140.0, 0.0, 1.0))
	# texture of the ground: sand ripples and dunes near shore, lumpy reef, big swells in the deep
	var n := noise.get_noise_2d(x, z)
	var amp := 0.0
	if d > 6.0:
		amp = lerpf(0.25, 0.9, smoothstep(15.0, 60.0, d)) * (1.0 - smoothstep(76.0, 84.0, d) * 0.7)
		amp += smoothstep(110.0, 160.0, d) * 3.0
	y += n * amp
	# the reef base's flat square, blended into the seabed around it
	var rd := maxf(absf(x - REEF.x), absf(z - REEF.z))
	if rd < REEF_FLAT + REEF_BLEND:
		y = lerpf(REEF.y, y, smoothstep(REEF_FLAT - 4.0, REEF_FLAT + REEF_BLEND, rd))
	return y


func _build_sea() -> void:
	var bands := [
		["near", -3.0, 40.0, 1.5, 2.5, 600.0],
		["mid", 40.0, 120.0, 4.0, 2.5, 260.0],
		["deep", 120.0, 260.0, 10.0, 5.0, 0.0],
		["far", 260.0, 440.0, 20.0, 10.0, 0.0],            # past the boundary current, so there is never an edge to fall off
	]
	var holder := Node3D.new()
	holder.name = "Seabed"
	add_child(holder)
	var tris := 0
	for b in bands:
		var z := Z0
		while z < Z1 - 0.01:
			var z_end := minf(z + BLOCK, Z1)
			var ds: Array = []
			var d: float = b[1]
			while d < float(b[2]) - 0.001:
				ds.append(d)
				d += float(b[3])
			ds.append(float(b[2]))
			var zs: Array = []
			var zz := z
			while zz < z_end - 0.001:
				zs.append(zz)
				zz += float(b[4])
			zs.append(z_end)
			var mesh := _grid(ds, zs, func(dd: float, zv: float) -> Vector3: return Vector3(sea_x(zv) + dd, sea_floor(dd, zv), zv))
			var mi := _add(holder, mesh, mats[0], "sea_%s_%d" % [b[0], int(z)])
			tris += floori(mesh.get_faces().size() / 3.0)
			if b[0] == "deep":
				deep_meshes.append(mi)
				mi.visible = false
			elif float(b[5]) > 0.0:
				mi.visibility_range_end = float(b[5])
			z = z_end
	_rocks(holder)
	built["sea"] = tris
	# the last safety net: a solid floor under the whole world at -72 m (nothing is meant to be that low)
	var net := StaticBody3D.new()
	net.name = "WorldFloor"
	var cs := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	wb.plane = Plane(Vector3.UP, -72.0)
	cs.shape = wb
	net.add_child(cs)
	add_child(net)


## a grid mesh over u (columns) x v (rows) with world positions from f(u, v), shaded smooth, plus its collision
func _grid(us: Array, vs: Array, f: Callable) -> ArrayMesh:
	var nu := us.size()
	var nv := vs.size()
	var verts := PackedVector3Array()
	verts.resize(nu * nv)
	for j in nv:
		for i in nu:
			verts[j * nu + i] = f.call(float(us[i]), float(vs[j]))
	var idx := PackedInt32Array()
	for j in nv - 1:
		for i in nu - 1:
			var a := j * nu + i
			var b2 := a + 1
			var c := a + nu
			var d2 := c + 1
			idx.append_array([a, b2, c, b2, d2, c])
	return _mesh(verts, idx)


func _mesh(verts: PackedVector3Array, idx: PackedInt32Array) -> ArrayMesh:
	# normals by accumulating face normals; flip each face so it looks up (floors) or inward (walls handled by caller)
	var nrm := PackedVector3Array()
	nrm.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var fn := (verts[idx[t + 2]] - verts[idx[t]]).cross(verts[idx[t + 1]] - verts[idx[t]])
		if fn.y < 0.0 and absf(fn.y) > absf(fn.x) * 0.2 + absf(fn.z) * 0.2:
			fn = -fn
			var tmp := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = tmp
		for k in 3:
			nrm[idx[t + k]] += fn
	for i in nrm.size():
		nrm[i] = nrm[i].normalized() if nrm[i].length() > 0.0 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _add(parent: Node, mesh: ArrayMesh, mat: Material, nm: String, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if collide:
		var shape := mesh.create_trimesh_shape()
		shape.backface_collision = true
		var body := StaticBody3D.new()
		body.name = "col"
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	return mi


## boulders and reef rocks on the sea floor (no collision: you can brush through them)
func _rocks(parent: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var sm := SphereMesh.new()
	sm.radial_segments = 8
	sm.rings = 5
	sm.radius = 1.0
	sm.height = 1.4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sm
	var n := 700
	mm.instance_count = n
	for i in n:
		var z := rng.randf_range(-520.0, 520.0)
		var d := rng.randf_range(48.0, 118.0) if rng.randf() < 0.8 else rng.randf_range(20.0, 48.0)
		var s := rng.randf_range(0.4, 2.6) * (1.6 if d > 80.0 else 1.0)
		var y := sea_floor(d, z)
		var b := Basis.from_euler(Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6)).scaled(Vector3(s * rng.randf_range(0.8, 1.6), s * rng.randf_range(0.5, 1.0), s * rng.randf_range(0.8, 1.5)))
		mm.set_instance_transform(i, Transform3D(b, Vector3(sea_x(z) + d, y + s * 0.15, z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "reef_rocks"
	mmi.multimesh = mm
	mmi.material_override = mats[0]
	mmi.visibility_range_end = 160.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


## ---------------------------------------------------------------- the park lake (web parkfield.js shape)
static func lake_r(th: float) -> float:
	return 1.0 + 0.10 * sin(3.0 * th + 0.8) + 0.06 * sin(5.0 * th + 2.0)


static func lake_q(x: float, z: float) -> float:
	var dx := x - LC.x
	var dz := z - LC.y
	return Vector2(dx / LAKE_AX, dz / LAKE_AZ).length() / lake_r(atan2(dz, dx))


static func lake_point(th: float, q: float) -> Vector2:
	var c := cos(th)
	var s := sin(th)
	var t := q * lake_r(th) / Vector2(c / LAKE_AX, s / LAKE_AZ).length()
	return Vector2(LC.x + c * t, LC.y + s * t)


static func web_bed(q: float) -> float:
	return PARK_Y + (BED_Y - PARK_Y) * (1.0 - smoothstep(0.7, 1.25, q))


func lake_floor(q: float, x: float, z: float) -> float:
	var extra := 6.0 * (1.0 - smoothstep(0.25, 0.97, q))
	return web_bed(q) - extra - 0.04 + noise.get_noise_2d(x * 2.0, z * 2.0) * 0.35 * (1.0 - smoothstep(0.85, 1.0, q))


func _build_lake() -> void:
	var ths: Array = []
	for i in 97:
		ths.append(TAU * i / 96.0)
	var qs: Array = []
	for i in 27:
		qs.append(1.25 * i / 26.0)
	var mesh := _grid(qs, ths, func(q: float, th: float) -> Vector3:
		var p := lake_point(th, q)
		return Vector3(p.x, lake_floor(q, p.x, p.y), p.y))
	_add(self, mesh, mats[1], "park_lake_bed")
	built["lake"] = floori(mesh.get_faces().size() / 3.0)


## ---------------------------------------------------------------- pools
func _build_pool(nm: String, p: Array) -> void:
	var x0: float = p[0] + 0.03
	var x1: float = p[1] - 0.03
	var z0: float = p[2] + 0.03
	var z1: float = p[3] - 0.03
	var top: float = p[4] - 0.25
	var along_x: bool = p[7]
	var depth_at := func(u: float) -> float:          # u 0..1 along the pool: shallow end (or ramp), a slope, the deep end
		return pool_depth(p, u)
	var pm: ShaderMaterial = (mats[2] as ShaderMaterial).duplicate()
	pm.set_shader_parameter("surface_y", p[4])
	mats["pool_" + nm] = pm
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := 48
	# floor
	for j in n + 1:
		var u := float(j) / n
		var y: float = p[4] - depth_at.call(u)
		if along_x:
			verts.append(Vector3(lerpf(x0, x1, u), y, z0))
			verts.append(Vector3(lerpf(x0, x1, u), y, z1))
		else:
			verts.append(Vector3(x0, y, lerpf(z0, z1, u)))
			verts.append(Vector3(x1, y, lerpf(z0, z1, u)))
	for j in n:
		var a := j * 2
		idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var fmesh := _mesh(verts, idx)
	_add(self, fmesh, pm, "pool_%s_floor" % nm)
	# walls: the two long sides follow the floor, the two ends are flat
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inward: Vector3) -> void:
		st.set_normal(inward)
		var fn := (b - a).cross(c - a)
		if fn.dot(inward) < 0.0:
			for v in [a, c, b, a, d, c]:
				st.add_vertex(v)
		else:
			for v in [a, b, c, a, c, d]:
				st.add_vertex(v)
	for j in n:
		var u0 := float(j) / n
		var u1 := float(j + 1) / n
		var y0: float = p[4] - depth_at.call(u0)
		var y1: float = p[4] - depth_at.call(u1)
		if along_x:
			var xa := lerpf(x0, x1, u0)
			var xb := lerpf(x0, x1, u1)
			quad.call(Vector3(xa, top, z0), Vector3(xb, top, z0), Vector3(xb, y1, z0), Vector3(xa, y0, z0), Vector3(0, 0, 1))
			quad.call(Vector3(xa, top, z1), Vector3(xb, top, z1), Vector3(xb, y1, z1), Vector3(xa, y0, z1), Vector3(0, 0, -1))
		else:
			var za := lerpf(z0, z1, u0)
			var zb := lerpf(z0, z1, u1)
			quad.call(Vector3(x0, top, za), Vector3(x0, top, zb), Vector3(x0, y1, zb), Vector3(x0, y0, za), Vector3(1, 0, 0))
			quad.call(Vector3(x1, top, za), Vector3(x1, top, zb), Vector3(x1, y1, zb), Vector3(x1, y0, za), Vector3(-1, 0, 0))
	var ys: float = p[4] - pool_depth(p, 0.0)
	var yd: float = p[4] - pool_depth(p, 1.0)
	if along_x:
		quad.call(Vector3(x0, top, z0), Vector3(x0, top, z1), Vector3(x0, ys, z1), Vector3(x0, ys, z0), Vector3(1, 0, 0))
		quad.call(Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x1, yd, z1), Vector3(x1, yd, z0), Vector3(-1, 0, 0))
	else:
		quad.call(Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, ys, z0), Vector3(x0, ys, z0), Vector3(0, 0, 1))
		quad.call(Vector3(x0, top, z1), Vector3(x1, top, z1), Vector3(x1, yd, z1), Vector3(x0, yd, z1), Vector3(0, 0, -1))
	var wmesh := st.commit()
	_add(self, wmesh, pm, "pool_%s_walls" % nm, false)
	# play-test 1, bug 2: the walls block with thick boxes OUTSIDE the pool (thin one-sided sheets let a swimmer sink
	# a few cm into them and stick there)
	var body := StaticBody3D.new()
	body.name = "pool_%s_wallboxes" % nm
	add_child(body)
	var ybot: float = p[4] - float(p[6]) - 0.6
	var h := top - ybot
	var T := 0.6
	for b in [[x0 - T * 0.5, (z0 + z1) * 0.5, T, z1 - z0 + 2 * T], [x1 + T * 0.5, (z0 + z1) * 0.5, T, z1 - z0 + 2 * T],
			[(x0 + x1) * 0.5, z0 - T * 0.5, x1 - x0 + 2 * T, T], [(x0 + x1) * 0.5, z1 + T * 0.5, x1 - x0 + 2 * T, T]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(b[2], h, b[3])
		cs.shape = bs
		cs.position = Vector3(b[0], ybot + h * 0.5, b[1])
		body.add_child(cs)
	_pool_extras(nm, p, x0, x1, z0, z1, pm)
	built["pool_" + nm] = floori((fmesh.get_faces().size() + wmesh.get_faces().size()) / 3.0)


## play-test 1, bug 2: the Villa pool's three corner steps (web pool.js, lost when the floor was deepened) and a
## stainless ladder at the deep end of each pool. You can climb out anywhere at an edge; these make it obvious.
func _pool_extras(nm: String, p: Array, x0: float, x1: float, z0: float, z1: float, pm: Material) -> void:
	var surf: float = p[4]
	if nm == "villa":
		var fl: float = surf - pool_depth(p, 0.0)
		for k in [1, 2, 3]:
			var top: float = fl + (surf - 0.18 - fl) * k / 3.0
			var w: float = 0.45 * (4 - k)
			_solid_box(Vector3(x0 + w * 0.5, (fl + top) * 0.5, z0 + 0.9), Vector3(w, top - fl, 1.8), pm, "villa_pool_step_%d" % k)
	# the ladder: two rails bent over the coping and four rungs, on the deep-end wall
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.86, 0.88, 0.9)
	steel.metallic = 0.9
	steel.roughness = 0.2
	var along_x: bool = p[7]
	var at: Vector3
	var side: Vector3          # across the wall (between the rails)
	var into: Vector3          # from the wall into the pool
	if along_x:
		at = Vector3(x1, 0, (z0 + z1) * 0.5)
		side = Vector3(0, 0, 1)
		into = Vector3(-1, 0, 0)
	else:
		at = Vector3((x0 + x1) * 0.5, 0, z1)
		side = Vector3(1, 0, 0)
		into = Vector3(0, 0, -1)
	var ladder := Node3D.new()
	ladder.name = "pool_%s_ladder" % nm
	add_child(ladder)
	for sgn in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.025
		cm.bottom_radius = 0.025
		cm.height = 2.0
		cm.material = steel
		rail.mesh = cm
		rail.position = at + side * 0.25 * sgn + into * 0.12 + Vector3(0, surf - 0.35, 0)
		ladder.add_child(rail)
		var bend := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = 0.025
		cm2.bottom_radius = 0.025
		cm2.height = 0.42
		cm2.material = steel
		bend.mesh = cm2
		bend.position = at + side * 0.25 * sgn - into * 0.08 + Vector3(0, surf + 0.68, 0)
		bend.rotation = Vector3(PI * 0.5, 0, 0) if not along_x else Vector3(0, 0, PI * 0.5)
		ladder.add_child(bend)
	for r in 4:
		var rung := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.03, 0.08) if not along_x else Vector3(0.08, 0.03, 0.5)
		bm.material = steel
		rung.mesh = bm
		rung.position = at + into * 0.14 + Vector3(0, surf + 0.25 - 0.3 * r, 0)
		ladder.add_child(rung)
	ladders.append({"pool": nm, "at": at + into * 0.4 + Vector3(0, surf, 0), "out": -into})


func _solid_box(c: Vector3, size: Vector3, mat: Material, nm: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = c
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	mi.add_child(body)


## the floor of the sea / park lake / pool that p is over (from the shapes, no physics), or NAN if p is not over one
func floor_below(p: Vector3) -> float:
	var d := p.x - sea_x(p.z)
	if d > -3.0 and d < 440.0 and absf(p.z) < 600.0:
		return sea_floor(d, p.z)
	if main and main.get("sea") and main.sea != null and d >= 440.0:      # 2026-12-19: the open sea (scripts/sea/opensea.gd)
		return main.sea.far_floor_at(p.x, p.z)
	var q := lake_q(p.x, p.z)
	if q < 1.15:
		return lake_floor(q, p.x, p.z)
	for nm in POOLS:
		var b: Array = POOLS[nm]
		if p.x > b[0] and p.x < b[1] and p.z > b[2] and p.z < b[3]:
			var u: float = ((p.x - b[0]) / (b[1] - b[0])) if b[7] else ((p.z - b[2]) / (b[3] - b[2]))
			return float(b[4]) - pool_depth(b, u)
	return NAN


## the floor under a point (tests): the highest of the new floors there, or NAN
func floor_at(x: float, z: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, z), Vector3(x, -80.0, z), 1)
	var hit := space.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else NAN
