extends Node3D
## G6: village animals (port of public/wildlife.js) and the SILENT GOLDY tortoise statue.
##
## Cows and a bull by the cabins and the old house, donkeys at the far cabins and by Mini Town, dogs round the homes.
## Same behaviour as the web: they graze, stand, wander near home; cattle and donkeys step away when you come close;
## dogs trot up to say hello (press E to pat one). Only the nearest few are shown and animated (Settings quality).

const KINDS := {
	"cow":    {"height": 1.55, "walk": 0.8, "shy": 3.2, "friendly": false},
	"bull":   {"height": 1.7,  "walk": 0.75, "shy": 3.5, "friendly": false},
	"donkey": {"height": 1.5,  "walk": 0.9, "shy": 2.8, "friendly": false},
	"dog":    {"height": 0.75, "walk": 1.5, "shy": 0.0, "friendly": true},
}
## homes, same as the web's herds (main.js): first cabin, last cabin, the old house, Mini Town, the Villa
const HERDS := {
	"cow": [[-148, -180], [-148, -180], [-148, -180], [143.5, 27.5], [143.5, 27.5], [143.5, 27.5]],
	"bull": [[-142, -188]],
	"donkey": [[202, -356], [202, -356], [-145, 206], [-145, 206]],
	"dog": [[-172, -184], [180, -362], [107.5, 19.5], [-195, 120], [196.6, 336.8]],
}
const STATUE := Vector3(-195, 0, 98)     # civic square, Mini Town
const STATUE_H := 2.8
const CAPS := {"high": [14, 70.0], "medium": [8, 55.0], "low": [4, 40.0]}

var main: Node
var player: Node
var animals: Array = []          # {kind, K, root, anim, home, state, t, goal, lag, shown}
var statue: Node3D
var _rng := RandomNumberGenerator.new()
var _sort_t := 0.0
var _cap := 14
var _reach := 70.0
var _box := BoxShape3D.new()


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	_rng.seed = 7712
	_box.size = Vector3(1.4, 1.0, 1.4)
	for kind in HERDS:
		var scene: PackedScene = load("res://life/%s.glb" % kind)
		if scene == null:
			continue
		for home in HERDS[kind]:
			_spawn(kind, scene, Vector2(home[0], home[1]))
	_build_statue()
	Settings.changed.connect(_quality)
	_quality()


func _quality() -> void:
	var c: Array = CAPS.get(Settings.preset, CAPS.medium)
	_cap = c[0]
	_reach = c[1]
	_sort_t = 0.0


func _ground(x: float, z: float, from_y := 200.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -60.0, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else NAN


func _free_at(x: float, z: float) -> bool:
	var g := _ground(x, z)
	if is_nan(g) or g > 30.0:
		return false
	if not is_nan(_ground(x, z, g - 0.15)):
		return false                    # something under this surface: a roof, a deck or a bridge, not the ground
	if main.water and not is_nan(main.water.surface_at(Vector3(x, g, z), 3.0)):
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.collision_mask = 1
	q.transform = Transform3D(Basis(), Vector3(x, g + 0.9, z))
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## nearest open spot to a wanted point (the web's open(): rings of 12 directions, 3 m apart)
func _open(x: float, z: float) -> Vector2:
	for r in range(0, 60, 3):
		for a in 12:
			var px := x + cos(a / 12.0 * TAU) * r
			var pz := z + sin(a / 12.0 * TAU) * r
			if _free_at(px, pz) and _free_at(px + 1.6, pz) and _free_at(px - 1.6, pz) and _free_at(px, pz + 1.6) and _free_at(px, pz - 1.6):
				return Vector2(px, pz)
			if r == 0:
				break
	return Vector2.INF


func _spawn(kind: String, scene: PackedScene, home: Vector2) -> void:
	var spot := _open(home.x + _rng.randf_range(-6, 6), home.y + _rng.randf_range(-6, 6))
	if spot == Vector2.INF:
		return
	var K: Dictionary = KINDS[kind]
	var model: Node3D = scene.instantiate()
	var root := Node3D.new()
	root.name = "%s_%d" % [kind, animals.size()]
	add_child(root)
	root.add_child(model)
	var box := _bounds(model)
	var sc: float = K.height / maxf(0.01, box.size.y) * _rng.randf_range(0.9, 1.1)
	model.scale = Vector3.ONE * sc
	model.position.y = -box.position.y * sc
	root.global_position = Vector3(spot.x, _ground(spot.x, spot.y), spot.y)
	root.rotation.y = _rng.randf() * TAU
	root.visible = false
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for nm in ap.get_animation_list():
			ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		ap.active = false
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a := {"kind": kind, "K": K, "root": root, "anim": ap, "home": spot, "state": "", "t": 0.0, "goal": root.rotation.y, "lag": 0.0, "shown": false, "pat": 0.0}
	animals.append(a)
	if main and main.crowd:
		main.crowd.register(root, clampf(float(K.height) * 0.45, 0.2, 0.7), float(K.height))   # N1: you bump into animals too
	_set_state(a, "idle")
	if ap:
		ap.seek(_rng.randf() * 2.0, true)


func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b: AABB = (n.global_transform.affine_inverse() * m.global_transform) * m.mesh.get_aabb() if m.is_inside_tree() else m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _set_state(a: Dictionary, s: String, seconds := -1.0) -> void:
	a.t = seconds if seconds >= 0.0 else (_rng.randf_range(3.0, 8.0) if s == "walk" else _rng.randf_range(4.0, 12.0))
	if a.state == s:
		return
	a.state = s
	var ap: AnimationPlayer = a.anim
	if ap:
		var nm := s if ap.has_animation(s) else "idle"
		if ap.has_animation(nm):
			ap.play(nm, 0.35)


func _think(a: Dictionary, dt: float) -> void:
	var root: Node3D = a.root
	var p := root.global_position
	var pp: Vector3 = player.global_position
	var dx := pp.x - p.x
	var dz := pp.z - p.z
	var d := Vector2(dx, dz).length()
	a.t -= dt
	a.pat -= dt
	var K: Dictionary = a.K
	if a.pat > 0.0:
		a.goal = atan2(dx, dz)
		_set_state(a, "idle", 0.5)
	elif K.friendly and d < 9.0 and d > 2.2 and not player.swimming:
		a.goal = atan2(dx, dz)
		_set_state(a, "walk", 0.5)                      # dogs come to say hello
	elif K.friendly and d <= 2.2:
		a.goal = atan2(dx, dz)
		_set_state(a, "idle", 1.0)
	elif K.shy > 0.0 and d < K.shy:
		a.goal = atan2(-dx, -dz)
		_set_state(a, "walk", 2.0)                      # cattle and donkeys step away
	elif a.t <= 0.0:
		var r := _rng.randf()
		if r < 0.35:
			var far := Vector2(a.home.x - p.x, a.home.y - p.z).length() > 12.0
			a.goal = atan2(a.home.x - p.x, a.home.y - p.z) if far else _rng.randf() * TAU
			_set_state(a, "walk")
		else:
			_set_state(a, "eating" if r < 0.75 and not K.friendly else "idle")
	var turn := angle_difference(root.rotation.y, float(a.goal))
	root.rotation.y += clampf(turn, -2.2 * dt, 2.2 * dt)
	if a.state == "walk":
		var step: float = K.walk * dt
		var f := Vector3(sin(root.rotation.y), 0.0, cos(root.rotation.y))
		if _blocked(p, f, step + 0.9):
			a.goal = root.rotation.y + PI * _rng.randf_range(0.6, 1.4)
		else:
			var np := p + f * step
			var g := _ground(np.x, np.z, p.y + 1.5)
			if not is_nan(g) and absf(g - p.y) < 0.8:
				np.y = lerpf(p.y, g, 0.5)
				root.global_position = np
			else:
				a.goal = root.rotation.y + PI * _rng.randf_range(0.6, 1.4)


func _blocked(p: Vector3, f: Vector3, reach: float) -> bool:
	var space := get_world_3d().direct_space_state
	var from := p + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + f * reach, 1, [player.get_rid()])
	if not space.intersect_ray(q).is_empty():
		return true
	var ahead := p + f * reach
	return main.water and not is_nan(main.water.surface_at(ahead + Vector3.UP * 0.2, 3.0))


func _process(delta: float) -> void:
	if main == null:
		return
	var pp: Vector3 = player.global_position
	_sort_t -= delta
	if _sort_t <= 0.0:
		_sort_t = 0.5
		var order := animals.map(func(a): return [a.root.global_position.distance_to(pp), a])
		order.sort_custom(func(x, y): return x[0] < y[0])
		var shown := 0
		for e in order:
			var a: Dictionary = e[1]
			var vis: bool = e[0] < _reach and shown < _cap
			if vis:
				shown += 1
			if vis != a.shown:
				a.shown = vis
				a.root.visible = vis
				if a.anim:
					(a.anim as AnimationPlayer).active = vis
			a.near = e[0] < 20.0
	for a in animals:
		if not a.shown:
			continue
		_think(a, delta)
		var ap: AnimationPlayer = a.anim
		if ap and not a.get("near", false):              # far animals animate at about 12 fps
			a.lag += delta
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			if a.lag > 0.08:
				ap.advance(a.lag)
				a.lag = 0.0
		elif ap:
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE


## "press E" provider: pat a dog that came to say hello
func best(p: Vector3) -> Dictionary:
	var out := {}
	for a in animals:
		if not a.shown or not a.K.friendly:
			continue
		var d: float = a.root.global_position.distance_to(p)
		if d < 2.6 and (out.is_empty() or d < out.d):
			out = {"d": d, "name": "Dog", "actions": [{"label": "Pat the dog", "run": _pat.bind(a)}]}
	return out


func _pat(a: Dictionary) -> void:
	a.pat = 2.5
	_set_state(a, "eating" if a.anim and (a.anim as AnimationPlayer).has_animation("eating") else "idle", 2.5)
	if player.character:
		player.character.wave(1.2)
	main.hud.toast(["Good dog! It wags its tail.", "The dog leans into your hand.", "Happy dog. Tail going like a fan."][_rng.randi() % 3], 2.2)


func _build_statue() -> void:
	var scene: PackedScene = load("res://life/goldy.glb")
	if scene == null:
		return
	statue = scene.instantiate()
	statue.name = "Goldy"
	add_child(statue)
	var box := _bounds(statue)
	var sc := STATUE_H / maxf(0.01, box.size.y)
	var g := _ground(STATUE.x, STATUE.z)
	statue.scale = Vector3.ONE * sc
	statue.global_position = Vector3(STATUE.x, (g if not is_nan(g) else 1.0) - box.position.y * sc, STATUE.z)
	for mi in statue.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s) as StandardMaterial3D
			if src == null:
				continue
			var mat := src.duplicate() as StandardMaterial3D        # no reflection map here either: paint the gold warm
			var dark := String(src.resource_name).to_lower().contains("obsidian")
			if not dark:
				mat.albedo_color = src.albedo_color * Color(0.95, 0.78, 0.42)
				mat.emission_enabled = true
				mat.emission = mat.albedo_color * 0.08
			mat.metallic = 0.35 if not dark else 0.1
			mat.roughness = 0.38 if not dark else 0.25
			m.set_surface_override_material(s, mat)
	var half := box.size.x * sc * 0.4
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(half * 2.0, STATUE_H, half * 2.0)
	cs.shape = bs
	cs.position = Vector3(0, STATUE_H * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	body.global_position = Vector3(STATUE.x, statue.global_position.y + box.position.y * sc, STATUE.z)
