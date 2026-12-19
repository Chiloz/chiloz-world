extends Node3D
## 2026-12-19 (night): REAL 3D CLOUDS (Josaphat: "beautify the sky", "the clouds, make sure they are beautifully set",
## "the floating island should be IN the clouds, surrounded by clouds, we can't make it simple for people").
##
## Airie made 9 cloud models; the cloud fix pack (incoming/clouds, tools/godot/fix_clouds.py) rebuilt them with 3 LODs
## and baked vertex colours. They live in res://world/clouds/ and are drawn with shaders/cloudmesh.gdshader, which is lit
## by the real sun, moon and weather (no separate time of day to keep in step).
##
## Two kinds:
##  * SKY CLOUDS: big cumulus drifting over the whole world at 420-700 m, carried by the same wind as the painted cloud
##    layer (weather.gd). They live on a 600 m grid around the camera, so wherever you go the sky has the same clouds in
##    the same places (the grid moves with the wind, a cloud never pops: it fades in and out at the edge). How many
##    depends on the weather: a few fair-weather clouds on a clear day, a crowded sky when cloudy, a heavy grey deck in
##    a storm. None near a sky isle (those have their own).
##  * SKY ISLE BANKS: every floating island (scripts/sea/skyisles.gd) sits inside its own cloud bank: a ring of towering
##    clouds around it, a sea of flat clouds below it and a few wisps at its height, slowly turning around it. From the
##    sea you see a big cloud mass hanging in the sky with the island hiding in it; you only see it clearly once you are
##    close or up on it. The bank is there from 2.6 km away (before the island model itself is read in).
## Settings -> Atmosphere -> "3D clouds (sky and sky isles)" (cloud_banks; off on Low).

const SHADER := preload("res://shaders/cloudmesh.gdshader")
const DIR := "res://world/clouds/"
const FILES := ["cloud_01_broad_cumulus", "cloud_02_towering_cumulus", "cloud_03_horizontal_stratocumulus",
	"cloud_04_compact_cumulus", "cloud_05_flattened_cloud_ring", "cloud_06_layered_cloud_bank", "cloud_07_turret_cumulus",
	"cloud_08_broad_billowing_cumulus", "cloud_09_grand_towering_cumulus"]
const PUFFY := [0, 1, 3, 6, 7, 8]            # cumulus shapes
const FLAT := [2, 4, 5]                      # stratocumulus, ring, layered bank
const CELL := 600.0
const SKY_R := 2800.0                        # at most; really min(this, the camera's view distance): beyond it nothing is drawn
const BANK_R := 2600.0                       # a sky isle's bank is built within this
const ISLE_CLEAR := 520.0                    # no sky clouds this close to a sky isle

var main: Node
var _meshes: Array = []                      # [index] -> [LOD0, LOD1, LOD2]
var _mats: Array = []                        # a few shared materials (seed / dim variants)
var _sky := {}                               # cell key -> Array of cloud nodes
var _banks := {}                             # isle name -> {node, isle, clouds: [[node, radius, angle, speed]]}
var _t := 0.0
var _drift := Vector2.ZERO                   # how far the wind has carried the sky clouds (m)
var _cover := -1.0
var built := 0                               # tests


func setup(m: Node) -> void:
	main = m
	name = "CloudBanks"
	for f in FILES:
		_meshes.append(_load_lods(DIR + f + ".glb"))
	for i in 6:
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("seed", float(i) * 13.7)
		mat.set_shader_parameter("dim", 0.0 if i < 4 else 0.35)
		_mats.append(mat)
	Settings.changed.connect(_on_settings)
	_on_settings()


func _load_lods(path: String) -> Array:
	var out: Array = [null, null, null]
	var ps := load(path) as PackedScene
	if ps == null:
		push_warning("cloudbanks: missing " + path)
		return out
	var root := ps.instantiate()
	for lod in 3:
		var f := root.find_children("CloudMesh_LOD%d*" % lod, "MeshInstance3D", true, false)
		if not f.is_empty():
			out[lod] = (f[0] as MeshInstance3D).mesh
	root.free()
	return out


func _on_settings() -> void:
	visible = Settings.cloud_banks
	if not visible:
		for k in _sky.keys():
			_free_cell(k)
		for k in _banks.keys():
			(_banks[k].node as Node).queue_free()
		_banks.clear()
	_t = 0.0


## one cloud: its three LOD meshes with distance ranges scaled to its size
func _cloud(parent: Node3D, kind: int, at: Vector3, s: float, yaw: float, mat: ShaderMaterial, fat := 2.0) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	n.rotation.y = yaw
	n.scale = Vector3(s, s * randf_range(0.8, 1.1), s * fat)       # the models are thin front to back: fatten them
	var lods: Array = _meshes[kind]
	var r0 := 90.0 + s * 9.0
	var r1 := 320.0 + s * 26.0
	var ranges := [Vector2(0.0, r0), Vector2(r0, r1), Vector2(r1, 3400.0)]
	for lod in 3:
		if lods[lod] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = lods[lod]
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visibility_range_begin = ranges[lod].x
		mi.visibility_range_end = ranges[lod].y
		mi.visibility_range_begin_margin = 0.0 if lod == 0 else 25.0
		mi.visibility_range_end_margin = 25.0 if lod < 2 else 300.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		n.add_child(mi)
	built += 1
	return n


func _hash(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


func _process(delta: float) -> void:
	if main == null or not visible:
		return
	var w: Node = main.get("weather")
	var wd := Vector2(1, 0)
	var wind := 0.2
	var cover := 0.3
	if w:
		wd = w.wind_dir
		wind = w.wind
		cover = clampf(float(w.cloud) + float(w.storm) * 0.3, 0.0, 1.0)
	_drift += wd * (3.0 + wind * 14.0) * delta
	for c in get_children():
		if c.has_meta("cell"):
			(c as Node3D).position = c.get_meta("home") + Vector3(_drift.x, 0, _drift.y)
	for k in _banks:
		var b: Dictionary = _banks[k]
		for e in b.clouds:
			e[2] += float(e[3]) * delta
			(e[0] as Node3D).position = Vector3(cos(e[2]) * e[1], (e[0] as Node3D).position.y, sin(e[2]) * e[1])
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.6
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	if absf(cover - _cover) > 0.18:            # the weather changed a lot: rebuild the sky with the new count
		_cover = cover
		for k in _sky.keys():
			_free_cell(k)
	_update_sky(at, cover)
	_update_banks(at, cover)


# ------------------------------------------------------------------ sky clouds
func _isles() -> Array:
	var s: Node = main.get("sea")
	if s and s.get("isles") and s.isles:
		return s.isles.isles
	return []


func _update_sky(at: Vector3, cover: float) -> void:
	var rel := Vector2(at.x - _drift.x, at.z - _drift.y)          # the grid moves with the wind
	var ci := int(floor(rel.x / CELL))
	var cj := int(floor(rel.y / CELL))
	var R := minf(SKY_R, maxf(Settings.view, 900.0))
	var reach := int(ceil(R / CELL))
	var want := {}
	for i in range(ci - reach, ci + reach + 1):
		for j in range(cj - reach, cj + reach + 1):
			var cx := (float(i) + 0.5) * CELL
			var cz := (float(j) + 0.5) * CELL
			if Vector2(cx - rel.x, cz - rel.y).length() > R:
				continue
			want["%d,%d" % [i, j]] = [i, j]
	for k in _sky.keys():
		if not want.has(k):
			_free_cell(k)
	var isles := _isles()
	var storm := cover > 0.85
	for k in want:
		if _sky.has(k):
			continue
		var i: int = want[k][0]
		var j: int = want[k][1]
		var list: Array = []
		# N2 (2026-12-20, Josaphat: "the clouds look crazy, one one one one, like they were thrown in the sky ... make the
		# new clouds blend in, reuse them to make a proper cloud family when it's cloudy"): clouds come in FAMILIES. A cell
		# holds at most one family: a big anchor cloud with smaller ones gathered round it, bellies at about the same
		# height (real cumulus share a cloud base), the small ones a little lower at the edges. Clear: a few small families
		# far apart. Cloudy: most cells have one and they are big. Overcast and storms: a flat grey deck under them.
		var p_family := 0.12 + cover * 0.85
		if _hash(i, j, 7) > p_family:
			_sky[k] = list
			continue
		var cx := (float(i) + 0.2 + _hash(i, j, 1) * 0.6) * CELL
		var cz := (float(j) + 0.2 + _hash(i, j, 2) * 0.6) * CELL
		var wpos := Vector3(cx + _drift.x, 0, cz + _drift.y)
		var near_isle := false
		for isle in isles:
			if Vector2(wpos.x - isle.pos.x, wpos.z - isle.pos.z).length() < ISLE_CLEAR:
				near_isle = true
		if near_isle:
			_sky[k] = list
			continue
		var base_y := lerpf(520.0, 680.0, _hash(i, j, 3)) - (140.0 if storm else 0.0)
		var size := lerpf(0.55, 1.0, cover) * lerpf(0.8, 1.15, _hash(i, j, 4))
		var members := 2 + int(round(cover * 5.0 + _hash(i, j, 5) * 2.0))
		var mat_i := (i * 7 + j * 3) % 6
		var yaw0 := _hash(i, j, 6) * TAU
		for c in members + 1:
			var anchor := c == 0
			var ang := yaw0 + float(c) * 2.39996 + _hash(i, j, c + 20) * 0.8      # golden angle: evenly round the anchor
			var rad := 0.0 if anchor else lerpf(70.0, 230.0, _hash(i, j, c + 30)) * size
			var s := (lerpf(30.0, 40.0, _hash(i, j, c + 40)) if anchor else lerpf(12.0, 24.0, _hash(i, j, c + 40))) * size * (1.2 if storm else 1.0)
			var kind: int = ([8, 1, 6][int(_hash(i, j, c + 50) * 3.0) % 3] if anchor else PUFFY[int(_hash(i, j, c + 50) * 6.0) % 6])
			if storm:
				kind = FLAT[c % 3] if c % 2 == 0 else kind
			# stretched along the wind like a real cloud street (x 1.7 along, x 0.7 across)
			var off := Vector2(cos(ang) * rad * 1.7, sin(ang) * rad * 0.7).rotated(_wind_angle())
			var home := Vector3(cx + off.x, base_y - (rad / 230.0) * 30.0 + _hash(i, j, c + 60) * 10.0, cz + off.y)
			var node := _cloud(self, kind, home + Vector3(_drift.x, 0, _drift.y), s, yaw0 + _hash(i, j, c + 70) * 1.2, _mats[(mat_i + c) % 6], 2.4)
			node.set_meta("cell", k)
			node.set_meta("home", home)
			list.append(node)
		# the deck: wide flat clouds just under the family when it is overcast
		if cover > 0.55:
			for c in int(2 + cover * 3.0):
				var ang := _hash(i, j, c + 80) * TAU
				var rad := _hash(i, j, c + 90) * 150.0 * size
				var home := Vector3(cx + cos(ang) * rad, base_y - 35.0, cz + sin(ang) * rad)
				var node := _cloud(self, FLAT[c % 3], home + Vector3(_drift.x, 0, _drift.y), lerpf(26.0, 40.0, _hash(i, j, c + 95)), ang, _mats[4 + c % 2], 3.0)
				node.set_meta("cell", k)
				node.set_meta("home", home)
				list.append(node)
		_sky[k] = list


func _wind_angle() -> float:
	var w: Node = main.get("weather") if main else null
	return (w.wind_dir as Vector2).angle() if w else 0.0


func _free_cell(k: String) -> void:
	for n in _sky.get(k, []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	_sky.erase(k)


func sky_count() -> int:
	var n := 0
	for k in _sky:
		n += (_sky[k] as Array).size()
	return n


# ------------------------------------------------------------------ the banks around the sky isles
func _update_banks(at: Vector3, cover: float) -> void:
	for isle in _isles():
		var key := String(isle.name)
		var d := Vector2(at.x - isle.pos.x, at.z - isle.pos.z).length()
		if d < BANK_R and not _banks.has(key):
			_banks[key] = _build_bank(isle)
		elif d > BANK_R + 300.0 and _banks.has(key):
			(_banks[key].node as Node).queue_free()
			_banks.erase(key)


func _build_bank(isle: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "Bank_" + String(isle.name).replace(" ", "")
	add_child(root)
	var c: Vector3 = isle.pos
	root.global_position = c
	var s: float = float(isle.get("scale", 2.0))
	var r0 := 34.0 * s               # the island's half width (sky_isle_01 is ~62 x 43 units)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(isle.name))
	var clouds: Array = []
	# 1. the ring: towering clouds all around, at and above the island's height (you sail INTO the bank to see it)
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.15, 0.15)
		var r := r0 + rng.randf_range(40.0, 150.0)
		var y := rng.randf_range(-45.0, 10.0) * s * 0.5
		var kind: int = PUFFY[rng.randi() % PUFFY.size()]
		var n := _cloud(root, kind, Vector3(cos(a) * r, y, sin(a) * r), rng.randf_range(9.0, 16.0), a + PI * 0.5, _mats[i % 4], 2.6)
		clouds.append([n, r, a, rng.randf_range(0.006, 0.014) * (1.0 if i % 2 == 0 else 0.8)])
	# 2. the sea of clouds below it: flat banks the island floats on
	for i in 14:
		var a := TAU * float(i) / 14.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.0, r0 + 170.0)
		var y := -32.0 * s - rng.randf_range(5.0, 35.0)
		var kind: int = FLAT[rng.randi() % FLAT.size()]
		var n := _cloud(root, kind, Vector3(cos(a) * r, y, sin(a) * r), rng.randf_range(14.0, 24.0), rng.randf() * TAU, _mats[4 + i % 2], 3.0)
		clouds.append([n, r, a, rng.randf_range(0.004, 0.009)])
	# 3. wisps drifting past at the island's own height, just off its edge (so the top always has clouds beside it)
	for i in 7:
		var a := TAU * float(i) / 7.0 + rng.randf_range(-0.3, 0.3)
		var r := r0 + rng.randf_range(12.0, 40.0)
		var y := rng.randf_range(-12.0, 6.0) * s
		var n := _cloud(root, FLAT[rng.randi() % FLAT.size()], Vector3(cos(a) * r, y, sin(a) * r), rng.randf_range(5.0, 9.0), a, _mats[i % 4], 2.0)
		clouds.append([n, r, a, rng.randf_range(0.012, 0.022)])
	return {"node": root, "isle": isle, "clouds": clouds}


func bank_count(isle_name: String) -> int:
	return (_banks[isle_name].clouds as Array).size() if _banks.has(isle_name) else 0
