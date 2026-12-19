extends Node3D
## 2026-12-19 SEA LIFE from the Animated Fish Pack by Quaternius (CC0, godot/life/sea/*.fbx, each with a "Swim" loop).
##
## * Fish schools over the reef (three kinds), mantas gliding over the reef base, two sharks circling the deep,
##   a whale cruising the open sea (it comes up to breathe), and a pod of dolphins that races your ship's bow.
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
	for g in groups:
		g.items = []
	Settings.changed.connect(_apply)


func _apply() -> void:
	if not Settings.sea_life:
		for g in groups:
			_clear(g)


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
				var ship: Node3D = sea.ship
				on = ship != null and ship.speed > 3.0 and ship.global_position.x - sea.sea_x(ship.global_position.z) > 120.0 and at.distance_to(ship.global_position) < 200.0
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
	var t := Time.get_ticks_msec() / 1000.0
	for g in groups:
		for it in g.items:
			var n: Node3D = it.node
			var p := _where(g, it, t)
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
		var ship: Node3D = sea.ship
		var f: Vector3 = ship.forward()
		var side := Vector3(f.z, 0, -f.x)
		var lane := (float(it.lag) - 1.0) * 3.2
		var a := fposmod(t * 0.9 + ph, TAU)
		var jump := maxf(0.0, sin(a)) * 2.2 - 1.2           # leap out of the water and dive back in
		var q: Vector3 = ship.global_position + f * (15.0 + float(it.lag) * 2.5 + sin(t * 0.6 + ph) * 2.0) + side * lane
		q.y = -0.323 + jump - 0.8
		return q
	var c: Vector3 = g.center
	var r: float = g.radius
	var w: float = float(g.speed) / maxf(r, 1.0)
	var a := t * w + ph * (0.15 if g.get("school", false) else 1.0)
	var p := c + Vector3(cos(a) * r, 0.0, sin(a) * r * 0.7)
	if g.get("school", false):
		p += Vector3(it.off) * 2.2 + Vector3(sin(t * 1.3 + ph) * 0.6, sin(t * 0.9 + ph) * 0.4, cos(t * 1.1 + ph) * 0.6)
	elif g.get("breathe", false):
		p.y = -9.0 + maxf(0.0, sin(t * 0.08 + ph)) * 8.6      # now and then the whale comes up for air
	else:
		p.y += sin(t * 0.3 + ph) * 3.0
	return p
