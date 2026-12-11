extends Node3D
## The residents of Kopala: characters from the 60-strong Cast living their day around the districts.
## Cheap on purpose (weak laptops): no physics bodies, they glide over the ground with a downward ray,
## look ahead with a short ray so they turn away from walls, stroll, stop, look around, chat.
## At night most of them go home (disappear) and come back in the morning.
## Walk up to one and press E (or tap Talk on a phone): they turn, wave and say something.

const DISTRICTS := {   # spot name -> [weight, wander radius m]
	"city": [6, 26.0], "town": [5, 30.0], "park": [4, 28.0], "beach": [4, 22.0],
	"mall": [3, 24.0], "coffee": [2, 14.0], "hotel": [2, 16.0], "villa": [1, 12.0],
}
const TALK_RANGE := 3.2

var main: Node
var player: Node3D
var people: Array = []
var _water: Array = []        # AABBs of water so nobody strolls into the sea
var _tick := 0
var _near = null
var _near_d := 99.0


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	for w in get_tree().get_nodes_in_group("water_body"):
		_water.append((w as MeshInstance3D).global_transform * (w as MeshInstance3D).get_aabb())
	respawn(Settings.residents)
	Settings.changed.connect(func(): if Settings.residents != people.size(): respawn(Settings.residents))


func respawn(count: int) -> void:
	for p in people:
		p.node.queue_free()
	people.clear()
	var roster: Array = ChilozCharacter.roster().values().filter(func(r): return not r.get("main", false))
	roster.shuffle()
	var pool: Array = []
	for d in DISTRICTS:
		if main.spots.has(d):
			for i in DISTRICTS[d][0]:
				pool.append(d)
	if pool.is_empty():
		return
	for i in mini(count, roster.size()):
		var r: Dictionary = roster[i]
		var home: String = pool[i % pool.size()] if i < pool.size() else pool[randi() % pool.size()]
		var n := Node3D.new()
		n.name = r.id
		add_child(n)
		var c := ChilozCharacter.new()
		n.add_child(c)
		c.setup(r.id, false)
		var tag := Label3D.new()
		tag.text = r.name
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 40
		tag.pixel_size = 0.004
		tag.outline_size = 10
		tag.modulate = Color(1, 1, 1, 0.95)
		tag.position.y = c.height + 0.35
		tag.visibility_range_end = 14.0
		tag.no_depth_test = false
		n.add_child(tag)
		var say := Label3D.new()
		say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		say.font_size = 44
		say.pixel_size = 0.0035
		say.outline_size = 12
		say.modulate = Color(1.0, 0.92, 0.6)
		say.position.y = c.height + 0.75
		say.width = 900
		say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		say.visible = false
		n.add_child(say)
		var center := _spot(home)
		var p := {
			"node": n, "char": c, "say": say, "info": r, "home": home, "center": center,
			"radius": DISTRICTS[home][1], "target": center, "speed": randf_range(1.0, 1.45),
			"wait": randf_range(0.0, 4.0), "talk": 0.0, "night_owl": randf() < 0.25, "hidden": false,
			"ground": center.y,
		}
		var start := _random_point(p)
		n.position = start
		p.ground = start.y
		p.target = _random_point(p)
		people.append(p)


func _spot(name: String) -> Vector3:
	var s: Dictionary = main.spots.get(name, {"x": 20, "z": -128})
	var g = _ground(float(s.x), float(s.z))
	return Vector3(float(s.x), g if g != null else 0.0, float(s.z))


func _ground(x: float, z: float, from_y := 300.0, to_y := -60.0):
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, to_y, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else null


func _in_water(v: Vector3) -> bool:
	for a: AABB in _water:
		if v.x > a.position.x and v.x < a.end.x and v.z > a.position.z and v.z < a.end.z and v.y < a.end.y + 0.3:
			return true
	return false


func _random_point(p: Dictionary) -> Vector3:
	for i in 8:
		var a := randf() * TAU
		var r := sqrt(randf()) * float(p.radius)
		var x: float = p.center.x + cos(a) * r
		var z: float = p.center.z + sin(a) * r
		var g = _ground(x, z, p.center.y + 25.0, p.center.y - 25.0)
		if g != null and absf(g - p.center.y) < 1.5:   # street level only (no strolling on canopy roofs)
			var v := Vector3(x, g, z)
			if not _in_water(v) and (player == null or v.distance_to(player.global_position) > 4.0):
				return v
	return p.center


func _physics_process(dt: float) -> void:
	if people.is_empty() or player == null:
		return
	_tick += 1
	var hour: float = main.hour
	var night := hour >= 21.5 or hour < 5.5
	var space := get_world_3d().direct_space_state
	var ppos := player.global_position
	var nearest = null
	var nearest_d := TALK_RANGE
	for i in people.size():
		var p: Dictionary = people[i]
		var n: Node3D = p.node
		# night: most go home
		var hide: bool = night and not p.night_owl
		if hide != p.hidden:
			p.hidden = hide
			n.visible = not hide
		if hide:
			continue
		var c: ChilozCharacter = p.char
		var d := n.global_position.distance_to(ppos)
		if d < nearest_d:
			nearest_d = d
			nearest = p
		var far := d > 90.0
		# talking: face the player and stand still
		if p.talk > 0.0:
			p.talk -= dt
			var to := ppos - n.global_position
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * dt))
			if p.talk <= 0.0:
				(p.say as Label3D).visible = false
			c.animate(dt, 0.0)
			continue
		if p.wait > 0.0:
			p.wait -= dt
			if not far:
				c.animate(dt, 0.0)
			continue
		var to_t: Vector3 = p.target - n.global_position
		to_t.y = 0.0
		if to_t.length() < 0.6:
			p.wait = randf_range(2.0, 9.0)
			p.target = _random_point(p)
			continue
		var dir := to_t.normalized()
		n.global_position += dir * float(p.speed) * dt
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-6.0 * dt))
		# each person checks the ground and what is ahead a few times a second (staggered)
		if (_tick + i) % 6 == 0:
			var from := n.global_position + Vector3.UP * 1.6
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1))
			if hit:
				p.ground = hit.position.y
			var chest := n.global_position + Vector3.UP * 0.8
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + dir * 1.1, 1))
			if wall or _in_water(n.global_position + dir):
				p.target = _random_point(p)
				p.wait = randf_range(0.5, 2.0)
		n.global_position.y = lerpf(n.global_position.y, float(p.ground), 1.0 - exp(-12.0 * dt))
		if not far:
			c.animate(dt, float(p.speed))
	_near = nearest
	_near_d = nearest_d


## Interaction provider (main.gd): the resident you are standing next to.
func best(_p: Vector3) -> Dictionary:
	if _near == null:
		return {}
	var who: Dictionary = _near
	return {"d": _near_d, "text": "Say hi to " + String(who.info.name), "action": func(): talk(who)}


func talk(p: Dictionary) -> void:
	p.talk = 4.5
	(p.char as ChilozCharacter).wave(1.6)
	var s := p.say as Label3D
	s.text = _line(p)
	s.visible = true


func _line(p: Dictionary) -> String:
	var h: float = main.hour
	var part := "morning" if h < 12.0 else ("afternoon" if h < 17.0 else "evening")
	var who: String = String(ChilozCharacter.roster().get(Settings.character, {}).get("name", "friend"))
	var place: String = {"city": "the city", "town": "Mini Town", "park": "the park", "beach": "Samfya Beach", "mall": "the mall",
		"coffee": "Daily Cup", "hotel": "Samfya Grand", "villa": "the Villa"}.get(p.home, "Kopala")
	var lines := [
		"Muli shani, %s!" % who,
		"Good %s, %s! Lovely day in Kopala." % [part, who],
		"Bwino bwino! I come to %s every day." % place,
		"Have you been up JOKACHI Tower? The view is something else.",
		"Natotela for saying hi!",
		"The coffee at Daily Cup is the best in town.",
		"They say something lives in the Hollow... I don't go there after dark.",
		"I'm off to Riverdale Mall later. Need anything?",
		"Have you swum in the lake by the mountain? Cold, but worth it.",
		"Tukamonana, %s!" % who,
	]
	if h >= 19.0 or h < 6.0:
		lines.append("Late walk, %s? The city lights are beautiful at night." % who)
	if p.info.get("species", "") == "bunny":
		lines.append("Hop by the park sometime, the flowers are out.")
	else:
		lines.append("Waddling is faster than it looks, you know.")
	return lines[randi() % lines.size()]
