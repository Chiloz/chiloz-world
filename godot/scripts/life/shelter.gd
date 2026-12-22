extends Node
## RAIN SHELTER (2026-12-22, Josaphat: "when it's raining heavily the characters need to take shelter: buildings, shops, the
## mall or houses. We need the game to be real").
##
##   light rain   about half the people open an umbrella and carry on; the others hurry a little
##   heavy rain   everybody outside runs to the nearest dry place: under a real roof (canopies, porches, the picnic shelters,
##                the mall entrance: found by looking which spots have something over them) or through the nearest door, where
##                they wait inside. They grumble about it on the way. Dates and arguments break up.
##   it eases     they wait a moment, step out one by one and go on with their day
##
## residents.gd asks tick() for every person every frame; true = shelter.gd moved them.

const HEAVY := 0.6                    # weather.rain: storms, and the hard part of a rainy spell
const LIGHT := 0.12
const CELL := 3.0
const RUN := 3.6
const OUT := ["Imfula! Run!", "My hair! My HAIR!", "Quick, inside!", "Ah, not today, rain.", "I just washed these clothes!", "Leave the phone, save yourself!"]
const IN := ["This rain is not joking.", "Mwe, look at it come down.", "Five minutes, then I go.", "At least the maize is happy.", "Lucky there was a roof here."]

var main: Node
var res: Node
var doors: Array = []                # Vector3: doors you can go in through
var dry := {}                        # district -> [Vector3]: spots under a roof
var ran := 0                         # tests: people who reached a dry place
var _said := false
var _umb: ArrayMesh


func setup(m: Node) -> void:
	main = m
	res = m.residents
	name = "Shelter"
	for h in main.homes.homes:
		doors.append(h.door)
	if main.traffic:
		for p in main.traffic.places:
			if p.kind in ["work", "shop"]:
				var s = p.spots[0].at
				doors.append(Vector3(p.door.x, s.y, p.door.y))
	for v in [Vector3(20, -1.1, -149.5), Vector3(222, 0.8, -90), Vector3(191.5, 2.7, 1.5)]:        # JOKACHI Tower, the hotel terrace, Daily Cup
		doors.append(v)


func raining() -> float:
	return float(main.weather.rain) if main.weather else 0.0


func _process(_dt: float) -> void:
	var heavy := raining() > HEAVY
	if heavy and not _said:
		_said = true
		if main.hud and main.player and main.player.global_position.y < 200.0 and main.homes.inside == null:
			main.hud.toast("It's pouring! Everyone is running for cover.", 3.0)
	elif raining() < LIGHT:
		_said = false


## spots with a real roof over them near a district's middle (worked out the first time it pours there)
func _dry_spots(p: Dictionary) -> Array:
	var key: String = "%s" % p.home
	if dry.has(key):
		return dry[key]
	var out: Array = []
	var space: PhysicsDirectSpaceState3D = (p.node as Node3D).get_world_3d().direct_space_state
	var c: Vector3 = p.center
	var R := int(48.0 / CELL)
	for a in range(-R, R + 1):
		for b in range(-R, R + 1):
			var x := c.x + a * CELL
			var z := c.z + b * CELL
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, c.y + 2.0, z), Vector3(x, c.y - 2.0, z), 1)
			var g := space.intersect_ray(q)
			if g.is_empty() or (g.normal as Vector3).y < 0.8:
				continue
			var at: Vector3 = g.position
			var up := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.UP * 40.0, 1)
			up.hit_back_faces = true
			var roof := space.intersect_ray(up)
			if roof.is_empty() or roof.position.y - at.y < 2.1:
				continue
			var clear := true                                    # room to stand, and open to at least one side
			var open := false
			for k in 6:
				var d := Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0))
				var w := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.UP + d * 6.0, 1))
				if w.is_empty():
					open = true
				elif at.distance_to(w.position - Vector3.UP) < 0.5:
					clear = false
			if clear and open:
				out.append(at)
	dry[key] = out
	return out


func tick(p: Dictionary, dt: float, far: bool, space: PhysicsDirectSpaceState3D) -> bool:
	var r := raining()
	var st: String = p.get("cover", "")
	if r <= LIGHT and st == "":
		_umbrella(p, false)
		return false
	if st == "" and r > HEAVY and not p.hidden and float(p.follow) <= 0.0 and float(p.talk) <= 0.0:
		if p.get("act") != null and main.social:
			for act in main.social.acts.duplicate():
				if act.a == p or act.b == p:
					main.social._end(act)
		_choose(p)
		st = p.cover
	if st == "":
		_umbrella(p, r > LIGHT and int(p.npc.social * 100.0) % 2 == 0)
		return false
	var n: Node3D = p.node
	var c: ChilozCharacter = p.char
	match st:
		"run":
			p.cover_t = float(p.cover_t) + dt
			var goal: Vector3 = p.cover_at
			var d := goal - n.global_position
			d.y = 0.0
			if d.length() < 0.7 or float(p.cover_t) > 45.0:
				ran += 1
				p.cover = "in"
				p.cover_t = randf_range(1.0, 7.0)               # how long after the rain they stay
				if p.cover_door:
					n.visible = false
				else:
					n.global_position = Vector3(goal.x, n.global_position.y, goal.z)
					if randf() < 0.4 and not far:
						res.speak(p, IN[randi() % IN.size()], 3.5)
				return true
			var dir := _steer(n, d.normalized(), space)
			var sp := RUN * (1.0 if r > HEAVY else 0.6)
			n.global_position += dir * sp * dt
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-9.0 * dt))
			if (Engine.get_physics_frames() + int(p.cover_i)) % 5 == 0:
				var from := n.global_position + Vector3.UP * 1.6
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1))
				if hit:
					p.ground = hit.position.y
			n.global_position.y = lerpf(n.global_position.y, float(p.ground), 1.0 - exp(-12.0 * dt))
			if not far:
				c.animate(dt, sp, sp > 3.0)
		"in":
			if r < HEAVY * 0.7:
				p.cover_t = float(p.cover_t) - dt
				if float(p.cover_t) <= 0.0:
					p.cover = ""
					n.visible = not p.hidden
					p.target = res._random_point(p)
					p.wait = randf_range(0.2, 1.5)
					return false
			if not far and not p.cover_door:
				c.animate(dt, 0.0)
	return true


func _choose(p: Dictionary) -> void:
	var at: Vector3 = (p.node as Node3D).global_position
	var best := 1e9
	var goal := at
	var door := false
	for q in _dry_spots(p):
		var free := true
		for o in res.people:                                    # one person per spot
			if o != p and o.get("cover", "") != "" and (o.cover_at as Vector3).distance_to(q) < 1.4:
				free = false
				break
		var d: float = at.distance_to(q)
		if free and d < best:
			best = d
			goal = q
	for q in doors:
		var d2: float = at.distance_to(q) * 1.15                 # a roof you can stand under wins a tie: you see them there
		if d2 < best:
			best = d2
			goal = q
			door = true
	p.cover = "run"
	p.cover_at = goal
	p.cover_door = door
	p.cover_t = 0.0
	p.cover_i = randi() % 5
	p.steer = 0.0
	_umbrella(p, false)
	if randf() < 0.45:
		res.speak(p, OUT[randi() % OUT.size()], 2.5)


## straight at the goal, sliding round whatever is in the way
func _steer(n: Node3D, dir: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var chest := n.global_position + Vector3.UP * 0.8
	for a in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
		var d: Vector3 = dir.rotated(Vector3.UP, a)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + d * 1.3, 1)).is_empty() and not res._in_pool(n.global_position + d * 1.2):
			return d
	return dir


func _umbrella(p: Dictionary, on: bool) -> void:
	var u: MeshInstance3D = p.get("umb")
	if u == null:
		if not on:
			return
		u = MeshInstance3D.new()
		u.mesh = _umbrella_mesh()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.from_hsv(randf(), 0.65, 0.8)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		u.material_override = m
		(p.node as Node3D).add_child(u)
		u.position = Vector3(0.12, float((p.char as ChilozCharacter).height) + 0.25, -0.05)
		p.umb = u
	u.visible = on


func _umbrella_mesh() -> ArrayMesh:
	if _umb == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.72
		cone.height = 0.26
		cone.radial_segments = 8
		cone.rings = 1
		cone.cap_bottom = false
		st.append_from(cone, 0, Transform3D())
		var pole := CylinderMesh.new()
		pole.top_radius = 0.014
		pole.bottom_radius = 0.014
		pole.height = 0.95
		pole.radial_segments = 5
		st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, -0.4, 0)))
		_umb = st.commit()
	return _umb
