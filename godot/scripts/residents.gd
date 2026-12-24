extends Node3D
## The residents of Kopala: characters from the 60-strong Cast living their day around the districts.
## Cheap on purpose (weak laptops): no physics bodies, they glide over the ground with a downward ray,
## look ahead with a short ray so they turn away from walls, stroll, stop, look around, chat.
## At night most of them go home (disappear) and come back in the morning.
## Walk up to one: E (or tap) = Talk (the conversation sheet, gameplay.gd), Shift+E = Greet.
## G4: the 13 hotel staff of the web (hoteljobs.js) are on shift at their posts, every resident has the web's id
## (name slug) so relationships and quests match, and a friend can walk with you ("Walk with me").

const DISTRICTS := {   # spot name -> [weight, wander radius m]
	"city": [6, 26.0], "town": [5, 30.0], "park": [4, 28.0], "beach": [4, 22.0],
	"mall": [3, 24.0], "coffee": [2, 14.0], "hotel": [2, 16.0], "villa": [1, 12.0],
}
const TALK_RANGE := 3.2
const Plan := preload("res://scripts/world/worldplan.gd")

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
	for p in people + staff:
		p.node.queue_free()
	people.clear()
	staff.clear()
	var all_roster: Array = ChilozCharacter.roster().values()
	var staff_ids := {}
	for sh in GameData.D.get("shifts", []):
		if int(sh.roster) < all_roster.size():
			staff_ids[all_roster[int(sh.roster)].id] = sh
	var roster: Array = all_roster.filter(func(r): return not r.get("main", false) and not staff_ids.has(r.id))
	roster.shuffle()
	var pool: Array = []
	for d in DISTRICTS:
		if main.spots.has(d):
			for i in DISTRICTS[d][0]:
				pool.append(d)
	if pool.is_empty():
		return
	for sid in staff_ids:
		_spawn_staff(ChilozCharacter.roster()[sid], staff_ids[sid])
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
			"ground": center.y, "npc": _npc(r, {}), "follow": 0.0, "say_t": 0.0,
		}
		var start := _random_point(p)
		n.position = start
		p.ground = start.y
		p.target = _random_point(p)
		people.append(p)
		if main.crowd:
			main.crowd.register(n, 0.3, c.height)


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


## is there swimmable water right here (a pool edge, the lake)? The boxes above are too rough for that.
func _in_pool(v: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(v + Vector3.UP * 1.5, v + Vector3.DOWN * 0.6, 16)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _random_point(p: Dictionary) -> Vector3:
	for i in 8:
		var a := randf() * TAU
		var r := sqrt(randf()) * float(p.radius)
		var x: float = p.center.x + cos(a) * r
		var z: float = p.center.z + sin(a) * r
		var g = _ground(x, z, p.center.y + 25.0, p.center.y - 25.0)
		if g != null and absf(g - p.center.y) < 1.5:   # street level only (no strolling on canopy roofs)
			var v := Vector3(x, g, z)
			if not _in_water(v) and (i > 6 or not Plan.on_road(x, z)) and (player == null or v.distance_to(player.global_position) > 4.0):
				return v
	return p.center


const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
func _physics_process(dt: float) -> void:
	dt = _beat.due(dt)                 # once per picture is enough (scripts/beat.gd)
	if dt <= 0.0:
		return
	if (people.is_empty() and staff.is_empty()) or player == null:
		return
	_tick += 1
	var hour: float = main.hour
	var night := hour >= 21.5 or hour < 5.5
	var space := get_world_3d().direct_space_state
	var ppos := player.global_position
	var nearest = null
	var nearest_d := TALK_RANGE
	for p in staff:
		_staff_tick(p, dt, ppos)
		var ds: float = (p.node as Node3D).global_position.distance_to(ppos)
		if ds < nearest_d:
			nearest_d = ds
			nearest = p
	for i in people.size():
		var p: Dictionary = people[i]
		var n: Node3D = p.node
		# night: most go home
		var hide: bool = night and not p.night_owl
		if hide != p.hidden:
			p.hidden = hide
			n.visible = not hide and not (p.get("cover", "") == "in" and p.cover_door)
		if hide:
			continue
		var c: ChilozCharacter = p.char
		var d := n.global_position.distance_to(ppos)
		if d < nearest_d and n.visible:
			nearest_d = d
			nearest = p
		var far := d > 90.0
		# talking: face the player and stand still
		if p.talk > 0.0:
			p.talk -= dt
			var to := ppos - n.global_position
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * dt))
			_say_tick(p, dt)
			c.animate(dt, 0.0)
			continue
		_say_tick(p, dt)
		if main.shelter and main.shelter.tick(p, dt, far, space):
			continue                              # running from the rain, or waiting it out (scripts/life/shelter.gd)
		if p.get("act") != null:
			continue                              # N5: busy with someone (scripts/life/social.gd moves and animates them)
		if p.follow > 0.0:
			_follow_tick(p, dt, ppos, space)
			if not far:
				c.animate(dt, float(p.get("fspeed", 0.0)), float(p.get("fspeed", 0.0)) > 3.0)
			continue
		if p.wait > 0.0:
			p.wait -= dt
			if (_tick + i) % maxi(1, int(0.5 / dt)) == 0 and Plan.on_road(n.global_position.x, n.global_position.z):
				p.wait = 0.0                  # not in the middle of the road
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
		if (_tick + i) % maxi(1, int(0.1 / dt)) == 0:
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


## Interaction provider (main.gd): the resident you are standing next to. Talk = the conversation, Greet = a quick wave.
func best(_p: Vector3) -> Dictionary:
	if _near == null:
		return {}
	var who: Dictionary = _near
	var job: String = who.npc.job
	return {"d": _near_d, "name": String(who.info.name) + ((" · " + job) if job != "" else ""),
		"actions": [{"label": "Talk", "run": func(): main.game.open_talk(who)}, {"label": "Greet", "run": func(): main.game.greet(who)}]}


## the npc record the dialogue sees (dialogue.js npc info): id = web name slug, job, hello, social trait
func _npc(r: Dictionary, shift: Dictionary) -> Dictionary:
	var id := GameData.slug(String(r.name))
	return {"id": id, "name": r.name, "species": r.get("species", "penguin"), "sex": r.get("sex", "m"),
		"job": shift.get("title", ""), "hello": shift.get("hello", ""), "social": float(GameData.fnv(id + ":social") % 100) / 100.0}


func talk(p: Dictionary) -> void:           # quick hello (the --talktest hook)
	hold(p, 4.5)
	(p.char as ChilozCharacter).wave(1.6)
	speak(p, line_for(p))


## stop and face the player for `secs` (a conversation holds them until it closes)
func hold(p: Dictionary, secs: float) -> void:
	p.talk = secs
	p.follow = 0.0


func speak(p: Dictionary, text: String, secs := 5.0, mood := "neutral") -> void:
	var s := p.say as Label3D
	s.text = text.left(140) + ("…" if text.length() > 140 else "")
	s.visible = true
	p.say_t = secs
	if main and main.voices:                   # N4: they say it out loud (babble)
		var info: Dictionary = p.get("info", {})
		main.voices.speak(p.node, text, String(info.get("species", "penguin")), String(info.get("sex", "m")), String(info.get("id", "")), mood)


func _say_tick(p: Dictionary, dt: float) -> void:
	if p.say_t > 0.0:
		p.say_t -= dt
		if p.say_t <= 0.0:
			(p.say as Label3D).visible = false


## "Walk with me": they follow a little behind the player, then go back to their day
func follow(p: Dictionary, secs: float) -> void:
	p.talk = 0.0
	p.follow = secs


func _follow_tick(p: Dictionary, dt: float, ppos: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	p.follow -= dt
	var n: Node3D = p.node
	var to := ppos - n.global_position
	to.y = 0.0
	var d := to.length()
	if d > 45.0 or p.follow <= 0.0:          # you teleported away, or the walk is over
		p.follow = 0.0
		p.fspeed = 0.0
		p.target = _random_point(p)
		if d > 45.0 and not p.get("staff", false):
			p.center = _snap(ppos) if d < 400.0 else p.center
		return
	var want := 0.0 if d < 2.2 else clampf((d - 2.2) * 1.6, 1.2, 6.5)
	p.fspeed = lerpf(float(p.get("fspeed", 0.0)), want, 1.0 - exp(-4.0 * dt))
	if d > 0.01:
		var dir := to / d
		n.global_position += dir * float(p.fspeed) * dt
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * dt))
	var from := n.global_position + Vector3.UP * 1.6
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1))
	if hit:
		p.ground = hit.position.y
	n.global_position.y = lerpf(n.global_position.y, float(p.ground), 1.0 - exp(-12.0 * dt))


func _snap(v: Vector3) -> Vector3:
	var g = _ground(v.x, v.z, v.y + 3.0, v.y - 6.0)
	return Vector3(v.x, g if g != null else v.y, v.z)


func find_id(id: String):
	for p in people + staff:
		if p.npc.id == id and not p.hidden:
			return (p.node as Node3D).global_position
	return null


func find_job(job: String):
	for p in staff:
		if p.npc.job == job:
			return (p.node as Node3D).global_position
	return null


# ------------------------------------------------------------------ hotel staff on shift (web hoteljobs.js)
var staff: Array = []


func _spawn_staff(r: Dictionary, sh: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "staff-" + String(r.id)
	add_child(n)
	var c := ChilozCharacter.new()
	n.add_child(c)
	c.setup(r.id, false)
	var tag := Label3D.new()
	tag.text = "%s · %s" % [r.name, sh.title]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.004
	tag.outline_size = 10
	tag.modulate = Color(1.0, 0.86, 0.5, 0.95)
	tag.position.y = c.height + 0.35
	tag.visibility_range_end = 14.0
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
	var pts: Array = []
	for q in sh.pts:
		pts.append(Vector3(float(q[0]), float(sh.y), float(q[1])))
	if not sh.indoor:
		for k in pts.size():
			pts[k] = _snap(pts[k] + Vector3.UP * 2.0)
	n.position = pts[0]
	n.rotation.y = float(sh.face)
	staff.append({"node": n, "char": c, "say": say, "info": r, "npc": _npc(r, sh), "pts": pts, "i": 0, "wait": randf_range(1.0, 5.0),
		"face": float(sh.face), "indoor": sh.indoor, "talk": 0.0, "follow": 0.0, "say_t": 0.0, "hidden": false, "staff": true,
		"ground": pts[0].y, "center": pts[0], "radius": 6.0, "target": pts[0], "speed": 1.0})
	if main.crowd:
		main.crowd.register(n, 0.3, c.height, true, false)      # solid, but stays at the post


func _staff_tick(p: Dictionary, dt: float, ppos: Vector3) -> void:
	var n: Node3D = p.node
	var c: ChilozCharacter = p.char
	_say_tick(p, dt)
	var far := n.global_position.distance_to(ppos) > 90.0
	if p.talk > 0.0:
		p.talk -= dt
		var to := ppos - n.global_position
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * dt))
		c.animate(dt, 0.0)
		return
	if p.follow > 0.0:
		_follow_tick(p, dt, ppos, get_world_3d().direct_space_state)
		c.animate(dt, float(p.get("fspeed", 0.0)), float(p.get("fspeed", 0.0)) > 3.0)
		if p.follow <= 0.0:              # back to the post
			n.global_position = p.pts[0]
			p.i = 0
		return
	var pts: Array = p.pts
	if pts.size() < 2 or p.wait > 0.0:
		p.wait -= dt
		n.rotation.y = lerp_angle(n.rotation.y, float(p.face), 1.0 - exp(-3.0 * dt))
		if not far:
			c.animate(dt, 0.0)
		if p.wait <= 0.0 and pts.size() >= 2:
			p.i = (int(p.i) + 1) % pts.size()
		return
	var tgt: Vector3 = pts[p.i]
	var to_t := tgt - n.global_position
	to_t.y = 0.0
	if to_t.length() < 0.15:
		p.wait = randf_range(3.0, 9.0)
		return
	var dir := to_t.normalized()
	n.global_position += dir * minf(1.0 * dt, to_t.length())
	n.global_position.y = lerpf(n.global_position.y, tgt.y, 1.0 - exp(-10.0 * dt))
	n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-6.0 * dt))
	if not far:
		c.animate(dt, 1.0)


func line_for(p: Dictionary) -> String:
	if p.npc.job != "":
		return p.npc.hello
	return _line(p)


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
