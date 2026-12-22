extends Node3D
## KOPALA HEIGHTS (N8, 2026-12-20, Josaphat: "we need more real expensive villas and houses").
##
## 2026-12-22 moved next to Josaphat's own Villa: a curving drive climbs two round hills (master plan, data/plan.json) and SIX
## villas stand along it, neighbours close together, each on its own walled plot facing the drive. All six are put together
## from the villa kit (villakit.gd) and share villa_base.gd; each has its own design, from Josaphat's pictures:
##   No. 1 Mwaiseni  the sundeck lodge   villa_lodge.gd          No. 4 Tiyende  the white villa   villa_white.gd
##   No. 2 Kalulu    the courtyard house villa_courtyard.gd      No. 5 Zikomo   the grand lodge   villa_lodge.gd (grand, mirrored)
##   No. 3 Chisomo   Mansion 01          villa_mansion.gd        No. 6 Bwino    the bridge house  villa_cross.gd
## No loading and no pocket rooms: you walk straight in, and every pool is a real one. A FOR SALE board shows a price in
## kwacha (buying comes with the economy update). The box villas that stood here first are in suggested_to_delete/.

const NAMES := ["Villa Mwaiseni", "Villa Kalulu", "Villa Chisomo", "Villa Tiyende", "Villa Zikomo", "Villa Bwino"]
const PRICES := [250000, 320000, 280000, 410000, 360000, 295000]
const DESIGNS := ["lodge", "courtyard", "mansion", "white", "lodge", "cross"]
const MIRROR := [false, false, true, false, true, true]     # keep in step with DRIVE in tools/godot/makeplan.py

var main: Node
var center := Vector2(150, 385)
const Plan := preload("res://scripts/world/worldplan.gd")
var villas: Array = []           # {name, at: Vector3, yaw, door, step, pool}
var houses: Array = []           # the villas themselves (villa_base.gd)
var white: Node3D                # No. 4, the first one


func setup(m: Node) -> void:
	main = m
	name = "KopalaHeights"
	var lots: Array = Plan.data().lots                          # master plan: along the drive, on the hills
	center = Vector2.ZERO
	for i in mini(6, lots.size()):
		var l: Dictionary = lots[i]
		var p := Vector2(float(l.x), float(l.z))
		center += p / minf(6.0, lots.size())
		var face := Vector2(sin(float(l.yaw)), cos(float(l.yaw)))   # the front looks at the drive
		_kit_villa(i, Vector3(p.x, float(l.y), p.y), face)
	if main.spots is Dictionary:
		var P: Array = Plan.data().roads.heights.pts
		var a := Vector2(float(P[14][0]), float(P[14][1]))
		var b := Vector2(float(P[20][0]), float(P[20][1]))
		main.spots["heights"] = {"x": a.x, "y": float(Plan.data().roads.heights.h[14]) + 0.1, "z": a.y, "yaw": atan2(-(b - a).x, -(b - a).y)}


func _ground(p: Vector2) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 150, p.y), Vector3(p.x, -40, p.y), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return float(h.position.y) if not h.is_empty() else 0.0


## A drive from the plot's edge down to the road, whatever the hill does: it measures the ground where it lands.
func _drive(v: Node3D, m: Material, top: Vector3, dir: float) -> void:
	var from := v.to_global(top)
	var to := v.to_global(top + Vector3(0, 0, dir * 7.6))
	to.y = maxf(_ground(Vector2(to.x, to.z)), from.y - 4.0)
	var d := from.distance_to(to) + 0.3
	var r := _box(v, m, Vector3.ZERO, Vector3(5.0, 0.4, d))
	r.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), (from + to) * 0.5)
	r.global_position -= r.global_basis.y * 0.19


func _mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, m: Material, at: Vector3, size: Vector3, solid := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		b.add_child(cs)
		mi.add_child(b)
	return mi


func _kit_villa(i: int, at: Vector3, face: Vector2) -> void:
	var v: Node3D = load("res://scripts/world/villa_%s.gd" % DESIGNS[i]).new()
	v.mirror = MIRROR[i]
	if i == 4:
		v.grand = true
	add_child(v)
	v.global_position = at + Vector3(0, v.B, 0)
	v.rotation.y = atan2(face.x, face.y) + PI                  # the kit's front is -Z
	v.setup(main, _pool_material())
	houses.append(v)
	if DESIGNS[i] == "white":
		white = v
		v.cars = [["NormalCar2", Color("15161a"), Vector3(11.5, 0.0, 3.5), 0.0]]
	# the drive up from the road, beside the pool
	_drive(v, _mat(Color("6d6a67"), 0.95), v.P(Vector3(11.5, 0.0, -15.0)), -1.0)
	for c in v.cars:
		if main.traffic and main.traffic.get("_models") and main.traffic._models.has(c[0]):
			var car: Node3D = main.traffic._make_car(c[0], c[1])
			v.add_child(car)
			car.position = v.P(c[2])
			car.rotation.y = c[3]
	for t in [["%s\nKOPALA HEIGHTS · No. %d" % [NAMES[i], i + 1], 44, Color(0.95, 0.85, 0.6), Vector3(8.6, 2.85, -14.75)],
			["FOR SALE\nK %s" % _money(PRICES[i]), 40, Color(1.0, 0.45, 0.35), Vector3(14.3, 2.85, -14.75)]]:
		var l := Label3D.new()
		l.text = t[0]
		l.font_size = t[1]
		l.pixel_size = 0.006
		l.outline_size = 8
		l.modulate = t[2]
		l.position = v.P(t[3])
		l.rotation.y = PI
		l.visibility_range_end = 40.0
		v.add_child(l)
	var door: Vector3 = v.P(v.entry[0]) if v.entry else v.doors[0].at
	var out: Vector3 = v.P(v.entry[1]) if v.entry else Vector3(door.x, 0.05, door.z - 2.8)
	villas.append({"name": NAMES[i], "at": at, "door": v.to_global(door), "step": v.to_global(out), "pool": v.pool.global_position, "kit": true})


func _pool_material() -> Material:
	for w in get_tree().get_nodes_in_group("water_body"):
		var mi := w as MeshInstance3D
		if mi and String(mi.name).contains("pool") and mi.material_override:
			return mi.material_override.duplicate()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.65, 0.85, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _money(n: int) -> String:
	var s := str(n)
	var out := ""
	for k in s.length():
		if k > 0 and (s.length() - k) % 3 == 0:
			out += ","
		out += s[k]
	return out


func _process(dt: float) -> void:
	if main.player == null:
		return
	var night: float = float(main.get("night")) if main.get("night") != null else 0.0
	for v in houses:
		v.update(dt, night, main.player.global_position)
