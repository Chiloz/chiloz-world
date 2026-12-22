extends RefCounted
## THE MASTER PLAN (2026-12-22): where the roads, villa plots, moved houses and hills are (data/plan.json) and how much the
## ground was raised or lowered (data/ground.bin). Both come from tools/godot/makeplan.py. The world importer
## (tools/world_import.gd) bakes them into the world; the game reads the same file for road building, homes, trees and lamps.

static var _d := {}
static var _ground := PackedInt32Array()
static var _road_cells := {}

const N := 501
const S0 := -500.0
const STEP := 2.0


static func data() -> Dictionary:
	if _d.is_empty():
		var f := FileAccess.open("res://data/plan.json", FileAccess.READ)
		_d = JSON.parse_string(f.get_as_text()) if f else {"roads": {}, "junctions": [], "lots": [], "moves": [], "drops": [], "lamps": [], "lamp_drops": []}
	return _d


## metres the ground went up here (0 almost everywhere)
static func delta(x: float, z: float) -> float:
	if _ground.is_empty():
		var b := FileAccess.get_file_as_bytes("res://data/ground.bin")
		_ground.resize(N * N)
		if b.size() >= N * N * 2:
			for i in N * N:
				_ground[i] = b.decode_s16(i * 2)
	var fx := clampf((x - S0) / STEP, 0.0, N - 1.001)
	var fz := clampf((z - S0) / STEP, 0.0, N - 1.001)
	var i := int(fx)
	var k := int(fz)
	var a := fx - i
	var c := fz - k
	var o := k * N + i
	return ((_ground[o] * (1.0 - a) + _ground[o + 1] * a) * (1.0 - c) + (_ground[o + N] * (1.0 - a) + _ground[o + N + 1] * a) * c) * 0.01


## distance to the nearest road centre line (99 when none is within ~8 m)
static func road_dist(x: float, z: float) -> float:
	if _road_cells.is_empty():
		for nm in data().roads:
			for p in data().roads[nm].pts:
				var c := Vector2i(floori(float(p[0]) / 8.0), floori(float(p[1]) / 8.0))
				if not _road_cells.has(c):
					_road_cells[c] = PackedVector2Array()
				_road_cells[c].append(Vector2(float(p[0]), float(p[1])))
	var at := Vector2(x, z)
	var best := 99.0
	var q := Vector2i(floori(x / 8.0), floori(z / 8.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for p in _road_cells.get(q + Vector2i(dx, dz), PackedVector2Array()):
				best = minf(best, at.distance_to(p))
	return best


## distance to the nearest road or Mini Town street centre line (99 = none within ~8 m of a road, exact for streets)
static func street_dist(x: float, z: float) -> float:
	var best := road_dist(x, z)
	for nm in data().get("streets", {}):
		var s: Array = data().streets[nm]
		var q := Vector2(x, z)
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, Vector2(float(s[0][0]), float(s[0][1])), Vector2(float(s[1][0]), float(s[1][1])))))
	return best


## on the asphalt itself (roads are 6 m wide), or inside a roundabout's ring
static func on_tarmac(x: float, z: float) -> bool:
	if road_dist(x, z) < 3.3:
		return true
	for r in data().get("rounds", []):
		if Vector2(x, z).distance_to(Vector2(float(r[0]), float(r[1]))) < 10.2:
			return true
	return false


## on the tarmac of any road or Mini Town street (people do not stop to chat there)
static func on_road(x: float, z: float, m := 0.6) -> bool:
	if road_dist(x, z) < 2.6 + m:
		return true
	for nm in data().get("streets", {}):
		var s: Array = data().streets[nm]
		var a := Vector2(float(s[0][0]), float(s[0][1]))
		var b := Vector2(float(s[1][0]), float(s[1][1]))
		if Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b).distance_to(Vector2(x, z)) < 3.6 + m:
			return true
	return false


## True where trees and loose things must not stand: roads, villa plots and their drives, the moved houses, the stadium forecourt.
static func blocked(x: float, z: float, m := 0.0) -> bool:
	if road_dist(x, z) < 3.6 + m:
		return true
	var d := data()
	for l in d.lots:
		var yaw := float(l.yaw)
		var q := Vector2(x - float(l.x), z - float(l.z))
		var f := q.dot(Vector2(sin(yaw), cos(yaw)))
		if absf(q.dot(Vector2(cos(yaw), -sin(yaw)))) < 15.6 + m and f > -15.6 - m and f < 23.0 + m:
			return true
	for h in d.moves:
		if absf(x - float(h.x)) < 7.5 + m and absf(z - float(h.z)) < 7.5 + m:
			return true
	var c: Dictionary = d.get("forecourt", {})
	return not c.is_empty() and absf(x - float(c.x)) < float(c.hx) + m and absf(z - float(c.z)) < float(c.hz) + m


static func lamp_dropped(x: float, z: float) -> bool:
	for l in data().lamp_drops:
		if absf(x - float(l[0])) < 0.3 and absf(z - float(l[1])) < 0.3:
			return true
	return false
