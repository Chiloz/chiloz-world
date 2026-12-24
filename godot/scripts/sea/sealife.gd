extends Node3D
## 2026-12-19 SEA LIFE from the Animated Fish Pack by Quaternius (CC0, godot/life/sea/*.fbx, each with a "Swim" loop).
##
## * Fish schools over the reef (three kinds), mantas gliding over the reef base, two sharks circling the deep,
##   a whale cruising the open sea (it comes up to breathe), and a pod of dolphins that races your ship's bow.
## * 2026-12-19 (night, Josaphat: "in the ocean I need to see some sharks and fish"): the sea is full now, and you can
##   SEE it from the ship, not only down at the reef:
##     - open-sea fish schools near the surface (1-4 m down) on a 150 m grid all over the open sea, so wherever you
##       sail there are schools under and around you (the same schools in the same places every time);
##     - fish that leap out of the water near you every few seconds;
##     - sharks cruising just under the surface with their dorsal fins cutting the water (six patrols across the
##       open sea + two under every sky isle's rope buoy), and two that come to circle your ship once she is far out;
##     - the old reef schools, mantas, deep sharks, the whale and the dolphins stay.
## * Everything is only made when you are near it (and freed when you leave), so it costs nothing on land.
## * Settings -> Atmosphere -> "Sea life" (sea_life) switches it all off.

const KINDS := {               # length of the model after import (m, measured) -> the size we want
	"fish1": [7.98, 0.45], "fish2": [9.87, 0.55], "fish3": [7.88, 0.4],
	"dolphin": [9.27, 2.6], "shark": [9.93, 3.4], "whale": [10.19, 15.0], "manta_ray": [11.73, 4.2],
}
const NEAR := 160.0

var main: Node
var player: Node3D
var sea: Node
var groups: Array = []         # {kind, n, center: Callable -> Vector3, radius, depth, speed, items: [], near: float}
var _scenes := {}
var _t := 0.0
var alive := 0                 # tests


func setup(m: Node, p: Node3D, s: Node) -> void:
	main = m
	player = p
	sea = s
	var deep: Node = main.deep
	# reef fish: six schools along the reef (6-9 m deep, 55-80 m out)
	var kinds := ["fish1", "fish2", "fish3"]
	for i in 6:
		var z := -420.0 + i * 160.0 + 30.0 * sin(i * 2.1)
		var d := 60.0 + 12.0 * sin(i * 1.7)
		var c := Vector3(sea.sea_x(z) + d, 0.0, z)
		c.y = deep.sea_floor(d, z) + 2.5
		groups.append({"kind": kinds[i % 3], "n": 7, "center": c, "radius": 7.0, "speed": 1.6, "near": NEAR, "school": true})
	# mantas over the reef base, sharks in the deep
	var R: Vector3 = deep.REEF
	groups.append({"kind": "manta_ray", "n": 2, "center": R + Vector3(0, 14, 0), "radius": 55.0, "speed": 3.0, "near": 260.0})
	groups.append({"kind": "shark", "n": 2, "center": Vector3(sea.sea_x(-200) + 190.0, -30.0, -200.0), "radius": 40.0, "speed": 4.0, "near": 220.0})
	# a whale out on the open sea
	groups.append({"kind": "whale", "n": 1, "center": Vector3(1500.0, -8.0, 300.0), "radius": 420.0, "speed": 5.0, "near": 900.0, "breathe": true})
	# dolphins: they find your ship once it is under way out at sea
	groups.append({"kind": "dolphin", "n": 4, "center": Vector3.INF, "radius": 0.0, "speed": 0.0, "near": 0.0, "pod": true})
	# sharks cruising at the surface (fins out) across the open sea, and two under every sky isle's rope
	var patrols := [Vector3(700, 0, -380), Vector3(1100, 0, 520), Vector3(1500, 0, -900), Vector3(2300, 0, 300), Vector3(2900, 0, -600), Vector3(1700, 0, 1300)]
	for c in patrols:
		groups.append({"kind": "shark", "n": 2, "center": c + Vector3(0, FIN_Y, 0), "radius": 34.0, "speed": 3.2, "near": 240.0, "fin": true})
	if sea.get("isles") and sea.isles:
		for isle in sea.isles.isles:
			var b: Vector3 = isle.pos
			groups.append({"kind": "shark", "n": 2, "center": Vector3(b.x + 6.0, FIN_Y, b.z + 4.0), "radius": 26.0, "speed": 2.8, "near": 240.0, "fin": true})
	# one that comes to look at your ship far out at sea (it was two, always)
	groups.append({"kind": "shark", "n": 1, "center": Vector3.INF, "radius": 22.0, "speed": 3.0, "near": 0.0, "escort": true})
	for g in groups:
		g.items = []
	Settings.changed.connect(_apply)


const FIN_Y := -0.95             # a shark's body this deep: its dorsal fin cuts the surface (sea at -0.32)
const SCHOOL_CELL := 150.0
const SCHOOL_R := 260.0
var _schools := {}               # open-sea grid cell -> group
var _leap: Array = []            # [{node, from, to, t, dur}]
var _leap_t := 2.0
var leaps := 0                   # tests


func _hash(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


## open water (deep enough, past the surf) at p?
func _open_sea(p: Vector3) -> bool:
	return p.x - sea.sea_x(p.z) > 140.0 and p.x < 4300.0 and absf(p.z) < 3000.0


## open-sea fish schools: a grid of schools near the surface around the camera (made and freed as you move)
func _update_schools(at: Vector3) -> void:
	var ci := int(floor(at.x / SCHOOL_CELL))
	var cj := int(floor(at.z / SCHOOL_CELL))
	var reach := int(ceil(SCHOOL_R / SCHOOL_CELL))
	var want := {}
	if at.y < 60.0:                       # not from up on a sky isle
		for i in range(ci - reach, ci + reach + 1):
			for j in range(cj - reach, cj + reach + 1):
				if _hash(i, j, 1) > 0.62:      # ~4 in 10 cells have a school
					continue
				var c := Vector3((i + _hash(i, j, 2)) * SCHOOL_CELL, 0.0, (j + _hash(i, j, 3)) * SCHOOL_CELL)
				if not _open_sea(c) or Vector2(c.x - at.x, c.z - at.z).length() > SCHOOL_R:
					continue
				want["%d,%d" % [i, j]] = c
	for k in _schools.keys():
		if not want.has(k):
			_clear(_schools[k])
			_schools.erase(k)
	for k in want:
		if _schools.has(k):
			continue
		var c: Vector3 = want[k]
		var h := _hash(int(c.x), int(c.z), 4)
		c.y = -1.6 - h * 2.6
		var g := {"kind": ["fish1", "fish2", "fish3"][int(h * 3.0) % 3], "n": 8 + int(h * 6.0), "center": c,
			"radius": 6.0 + h * 8.0, "speed": 1.8 + h, "near": 0.0, "school": true, "items": []}
		for i in int(g.n):
			var n := _spawn(String(g.kind))
			g.items.append({"node": n, "ph": randf() * TAU, "off": Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)), "y": 0.0, "lag": 0.0})
			n.global_position = _where(g, g.items[-1], Time.get_ticks_msec() / 1000.0)
		_schools[k] = g


## now and then a fish leaps out of the water near you (only on the open sea, in daylight and moonlight alike)
func _update_leaps(delta: float, at: Vector3) -> void:
	for e in _leap.duplicate():
		e.t += delta
		var k: float = e.t / e.dur
		var n: Node3D = e.node
		if k >= 1.0:
			n.queue_free()
			alive -= 1
			_leap.erase(e)
			continue
		var p: Vector3 = (e.from as Vector3).lerp(e.to, k)
		p.y = -0.6 + sin(k * PI) * float(e.h)
		var nxt: Vector3 = (e.from as Vector3).lerp(e.to, minf(k + 0.03, 1.0))
		nxt.y = -0.6 + sin(minf(k + 0.03, 1.0) * PI) * float(e.h)
		n.global_position = p
		if p.distance_to(nxt) > 0.001:
			n.look_at(nxt, Vector3.UP, true)
	_leap_t -= delta
	if _leap_t > 0.0 or at.y > 40.0 or not _open_sea(at) or _leap.size() >= 3:
		return
	_leap_t = randf_range(1.5, 4.5)
	var a := randf() * TAU
	var r := randf_range(9.0, 38.0)
	var from := Vector3(at.x + cos(a) * r, -0.6, at.z + sin(a) * r)
	var dir := Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)) * (1.0 if randf() < 0.5 else -1.0)
	var n := _spawn(["fish1", "fish2", "fish3"][randi() % 3])
	n.scale = Vector3.ONE * 1.6
	_leap.append({"node": n, "from": from, "to": from + dir * randf_range(2.5, 5.0), "t": 0.0, "dur": randf_range(0.7, 1.1), "h": randf_range(0.8, 1.7)})
	leaps += 1


func _apply() -> void:
	if not Settings.sea_life:
		for g in groups:
			_clear(g)
		for k in _schools:
			_clear(_schools[k])
		_schools.clear()
		for e in _leap:                                    # 2026-12-24: a fish in the middle of its leap used to hang in the air
			(e.node as Node).queue_free()
			alive -= 1
		_leap.clear()


func _scene(kind: String) -> PackedScene:
	if not _scenes.has(kind):
		_scenes[kind] = load("res://life/sea/%s.fbx" % kind)
	return _scenes[kind]


func _spawn(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind
	var inst := _scene(kind).instantiate() as Node3D
	var k: Array = KINDS[kind]
	inst.scale = Vector3.ONE * (float(k[1]) / float(k[0])) * randf_range(0.85, 1.15)
	root.add_child(inst)
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		var a := ap as AnimationPlayer
		var names := a.get_animation_list()
		if names.size() > 0:
			a.get_animation(names[0]).loop_mode = Animation.LOOP_LINEAR
			a.play(names[0])
			a.speed_scale = randf_range(0.8, 1.2)
			a.seek(randf() * 1.0, true)
	for g in inst.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(root)
	alive += 1
	return root


func _clear(g: Dictionary) -> void:
	for it in g.items:
		(it.node as Node).queue_free()
		alive -= 1
	g.items = []


func _process(delta: float) -> void:
	if main == null or not Settings.sea_life:
		return
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam else player.global_position
	_t -= delta
	if _t <= 0.0:
		_t = 1.0
		for g in groups:
			var on := false
			if g.get("pod", false):
				var ship: Node3D = sea.cur
				on = ship != null and ship.speed > 3.0 and ship.global_position.x - sea.sea_x(ship.global_position.z) > 120.0 and at.distance_to(ship.global_position) < 200.0
			elif g.get("escort", false):
				var ship2: Node3D = sea.cur
				on = ship2 != null and ship2.global_position.x - sea.sea_x(ship2.global_position.z) > 450.0 and at.distance_to(ship2.global_position) < 200.0
			else:
				on = Vector2(at.x - g.center.x, at.z - g.center.z).length() < float(g.near) + float(g.radius)
			if on and g.items.is_empty():
				for i in int(g.n):
					var n := _spawn(String(g.kind))
					var ph := randf() * TAU
					g.items.append({"node": n, "ph": ph, "off": Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)), "y": 0.0, "lag": i * 0.7})
					n.global_position = _where(g, g.items[-1], 0.0)
			elif not on and not g.items.is_empty():
				if not g.get("pod", false) or randf() < 0.5:      # dolphins linger a moment after the ship stops
					_clear(g)
	if _t >= 0.99:
		_update_schools(at)
	_update_leaps(delta, at)
	var t := Time.get_ticks_msec() / 1000.0
	var prey := _prey()
	for g in groups + _schools.values():
		for it in g.items:
			var n: Node3D = it.node
			var p := _where(g, it, t)
			if g.kind == "shark":
				p = _hunt(it, n, p, prey, delta)
			var step := p - n.global_position
			if step.length() > 0.001:
				var look := n.global_position + step.normalized()
				if absf(step.normalized().y) < 0.98:
					n.look_at(look, Vector3.UP, true)      # the models' heads point to +Z
			n.global_position = p


## where a creature is at time t
func _where(g: Dictionary, it: Dictionary, t: float) -> Vector3:
	var ph: float = it.ph
	if g.get("pod", false):
		var ship: Node3D = sea.cur
		var f: Vector3 = ship.forward()
		var side := Vector3(f.z, 0, -f.x)
		var lane := (float(it.lag) - 1.0) * 3.2
		var a := fposmod(t * 0.9 + ph, TAU)
		var jump := maxf(0.0, sin(a)) * 2.2 - 1.2           # leap out of the water and dive back in
		var q: Vector3 = ship.global_position + f * (15.0 + float(it.lag) * 2.5 + sin(t * 0.6 + ph) * 2.0) + side * lane
		q.y = -0.323 + jump - 0.8
		return q
	if g.get("escort", false):
		var sh: Node3D = sea.cur
		var a2 := t * float(g.speed) / float(g.radius) + ph
		var q2: Vector3 = sh.global_position + Vector3(cos(a2) * g.radius, 0.0, sin(a2) * g.radius)
		q2.y = FIN_Y + sin(t * 0.4 + ph) * 0.15
		return q2
	var c: Vector3 = g.center
	var r: float = g.radius
	var w: float = float(g.speed) / maxf(r, 1.0)
	var a := t * w + ph * (0.15 if g.get("school", false) else 1.0)
	var p := c + Vector3(cos(a) * r, 0.0, sin(a) * r * 0.7)
	if g.get("school", false):
		p += Vector3(it.off) * 2.2 + Vector3(sin(t * 1.3 + ph) * 0.6, sin(t * 0.9 + ph) * 0.4, cos(t * 1.1 + ph) * 0.6)
	elif g.get("breathe", false):
		p.y = -9.0 + maxf(0.0, sin(t * 0.08 + ph)) * 8.6      # now and then the whale comes up for air
	elif g.get("fin", false):
		p.y = FIN_Y + sin(t * 0.4 + ph) * 0.15           # the fin stays just out of the water
	else:
		p.y += sin(t * 0.3 + ph) * 3.0
	return p



# ------------------------------------------------------------------ N3 (2026-12-20): sharks attack
## Josaphat: "sharks need to attack and hurt the characters". A shark that sees you in the water (swimming or wading,
## not on a ship or the pier) within HUNT_R turns off its round and comes for you: it closes in, circles once, then
## lunges. A bite takes BITE health (scripts/game/vitals.gd), then it backs off for a few seconds before the next pass.
## Get out of the water (or onto the ship) and it loses interest and slides back to its patrol.
const HUNT_R := 26.0
const BITE := 24.0
var attacks := 0


func _prey() -> Vector3:
	if player == null or not (bool(player.get("swimming")) or bool(player.get("wading"))) or bool(player.get("piloting")):
		return Vector3.INF
	var v: Node = main.get("vitals")
	if v and v.dead:
		return Vector3.INF
	return player.global_position + Vector3(0, 0.6, 0)


## 2026-12-23 (Josaphat: "they are everywhere I go"). A shark used to follow you for as long as you were within 52 m of IT, so it
## came along to the beach and never left. Now it keeps to its own water: it turns back LEASH m from its round, never comes
## closer to the sand than BEACH_SAFE, and after a bite or CHASE_MAX seconds it loses interest for CALM seconds.
const LEASH := 45.0
const BEACH_SAFE := 60.0
const CHASE_MAX := 22.0
const CALM := 40.0


func beach_safe(p: Vector3) -> bool:
	return p.x - float(sea.sea_x(p.z)) < BEACH_SAFE


func _hunt(it: Dictionary, n: Node3D, path_p: Vector3, prey: Vector3, delta: float) -> Vector3:
	var cur := n.global_position
	var mode := String(it.get("mode", ""))
	it.calm = maxf(0.0, float(it.get("calm", 0.0)) - delta)
	if mode != "":
		it.chase = float(it.get("chase", 0.0)) + delta
		if float(it.chase) > CHASE_MAX and mode != "lunge":
			it.calm = CALM
	if float(it.calm) > 0.0 and mode != "back" or prey != Vector3.INF and (beach_safe(prey) or prey.distance_to(path_p) > LEASH + HUNT_R):
		prey = Vector3.INF
	if prey == Vector3.INF or (mode == "" and cur.distance_to(prey) > HUNT_R) or cur.distance_to(prey) > HUNT_R * 2.0:
		if mode != "":
			it.mode = ""
			it.back = 1.0
			it.chase = 0.0
		if float(it.get("back", 0.0)) > 0.0:               # glide back to the patrol instead of jumping there
			it.back = maxf(0.0, float(it.back) - delta * 0.25)
			return cur.lerp(path_p, clampf(delta * 1.5, 0.0, 1.0))
		return path_p
	if mode == "":
		it.mode = "close"
		it.t = 0.0
		it.cd = 0.0
		attacks += 1
	it.t = float(it.t) + delta
	it.cd = maxf(0.0, float(it.cd) - delta)
	var to := prey - cur
	var d := to.length()
	var speed := 5.5
	var aim := prey
	if it.mode == "close":
		var side := Vector3(-to.z, 0, to.x).normalized()
		aim = prey - to.normalized() * 6.0 + side * 5.0          # come in on a curve
		if d < 8.0:
			it.mode = "circle"
			it.t = 0.0
	elif it.mode == "circle":
		var a := float(it.t) * 1.1 + float(it.ph)
		aim = prey + Vector3(cos(a) * 6.0, -0.4, sin(a) * 6.0)
		speed = 6.5
		if float(it.t) > 3.0 and it.cd <= 0.0:
			it.mode = "lunge"
	elif it.mode == "lunge":
		speed = 11.0
		aim = prey
		if d < 1.7:
			var v: Node = main.get("vitals")
			if v:
				v.hurt(BITE, "shark")
			if main.hud:
				main.hud.toast("A shark bit you! Get out of the water!", 2.5)
			it.mode = "back"
			it.t = 0.0
			it.cd = 4.0
			it.calm = CALM                                    # one bite and it has had enough of you for a while
	elif it.mode == "back":
		aim = cur - to.normalized() * 10.0
		speed = 7.0
		if float(it.t) > 2.5:
			it.mode = "circle"
			it.t = 0.0
	var step := aim - cur
	var mv := minf(step.length(), speed * delta)
	var np := cur + step.normalized() * mv if step.length() > 0.001 else cur
	np.y = minf(np.y, -0.7)                                   # never out of the water
	return np
