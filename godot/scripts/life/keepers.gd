extends Node3D
## THE PEOPLE BEHIND THE COUNTERS (2026-12-25, Josaphat: "buying coffee from the door looks bad, we need attendants / shop keepers").
## A post = {id, who (roster id), name, role, at, yaw, hello: [..], thanks: [..], h}. A keeper only exists while you are near the post. He looks at you, greets
## you when you come up, and says thank you when you buy (gameui.gd _buy -> sold()).
## mall.gd posts its own; the counters elsewhere (The Daily Cup, the gift shop, the market) are found here with rays: between the counter and the wall behind it.

const NEAR := 34.0
const HELLO := 4.2

var main: Node
var player: Node3D
var posts: Array = []
var market: Array = []                 # [place, yaw] of the sellers on the square: mall.gd puts a stall in front of each
var _t := 0.0
var sales := 0


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Keepers"
	_outside()


func post(d: Dictionary) -> void:
	d.node = null
	d.last = -999.0
	d.said = 0.0
	posts.append(d)


## the shops that are not in the mall
func _outside() -> void:
	for s in main.game.sites:
		match String(s.id):
			"venue:coffee":
				var c := _behind(Vector3(203.5, s.pos.y, 1.5), Vector3(1, 0, 0), [-2.2, -2.4, -1.9, -3.0, -1.0, 0.0])
				if c.is_empty():
					continue
				s.pos = c.front
				s.r = 2.2
				s.name = "Chileshe · The Daily Cup"
				post({"id": s.id, "who": "bunny-f-05", "name": "Chileshe", "role": "Barista", "at": c.at, "yaw": c.yaw,
					"hello": ["Morning! The usual? I don't know you yet, but I will.", "Fresh beans from Kasama today. Smell that!", "Mind the cup, it's hotter than Lusaka traffic."],
					"thanks": ["There you go. Careful, hot!", "Enjoy it! Come back for the second one."]})
			"venue:giftshop":
				post({"id": s.id, "who": "penguin-f-06", "name": "Mutale", "role": "Gift shop", "step": 0.42, "at": s.pos + Vector3(1.5, 0.42, 0), "yaw": PI * 0.5,
					"hello": ["Souvenirs! Proof for the people at home that you really were here.", "The carved fish is made by my uncle. All of them. He never stops."],
					"thanks": ["Good choice. Shall I wrap it? I can't wrap. Good choice.", "They will love it."]})
				s.verb = "Buy from Mutale"
				s.r = 2.6
			"market":
				s.verb = "Buy from the stalls"
				var i := 0
				for q in [["bunny-f-12", "Bana Mwansa", Vector3(-7.0, 0, -3.0)], ["penguin-m-08", "Ba Musonda", Vector3(-4.0, 0, -5.5)], ["penguin-f-14", "Bana Kunda", Vector3(0, 0, -6.5)],
						["bunny-m-06", "Ba Chola", Vector3(4.0, 0, -5.5)], ["bunny-f-10", "Bana Mulenga", Vector3(7.0, 0, -3.0)]]:
					var at: Vector3 = _open(s.pos + q[2])
					var yaw := atan2(-(s.pos.x - at.x), -(s.pos.z - at.z))
					market.append([at, yaw])
					post({"id": s.id + str(i), "who": q[0], "name": q[1], "role": "Market", "at": at, "yaw": yaw,
						"hello": [["Mangoes, mangoes! Sweet like your mother's voice.", "Fresh maize, roasted while you wait.", "Tomatoes! So red they are shy.", "Groundnuts! Shell them yourself, it builds character.", "Boss, boss! Good price for you. Only for you. And for everybody."][i],
							"I buy fish too, if it's fresh. If it blinks, even better."],
						"thanks": ["Twatotela sana!", "Natotela, my friend. Greet them at home."]})
					i += 1
				s.pos += Vector3(0, 0, -2.0)
				s.r = maxf(s.r, 7.0)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, [player.get_rid()]))


## a place near p with nothing standing on it
func _open(p: Vector3) -> Vector3:
	for r in [0.0, 1.2, 2.2, 3.2]:
		for k in 8:
			var q: Vector3 = p + Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * r
			var h := _ray(q + Vector3(0, 6, 0), q - Vector3(0, 4, 0))
			if not h.is_empty() and absf(h.position.y - p.y) < 0.7 and h.normal.y > 0.9:
				var s := CylinderShape3D.new()
				s.radius = 0.45
				s.height = 1.4
				var u := PhysicsShapeQueryParameters3D.new()
				u.shape = s
				u.transform = Transform3D(Basis(), h.position + Vector3(0, 0.85, 0))
				u.collision_mask = 1
				if get_world_3d().direct_space_state.intersect_shape(u, 1).is_empty():
					return h.position
	return p


## from inside a room, looking at the counter: where the seller stands (behind it) and where you stand (before it)
func _behind(from: Vector3, dir: Vector3, sides: Array) -> Dictionary:
	var side := dir.cross(Vector3.UP)
	for s in sides:
		var o: Vector3 = from + side * float(s)
		var f := _ray(o + Vector3(0, 2, 0), o - Vector3(0, 3, 0))
		if f.is_empty():
			continue
		var y: float = f.position.y
		var c := _ray(Vector3(o.x, y + 0.6, o.z), Vector3(o.x, y + 0.6, o.z) + dir * 9.0)
		var w := _ray(Vector3(o.x, y + 2.0, o.z), Vector3(o.x, y + 2.0, o.z) + dir * 14.0)
		if c.is_empty() or w.is_empty():
			continue
		var gap: float = (w.position - c.position).dot(dir)
		if gap < 1.2 or gap > 5.0:
			continue
		for u in [0.55, 0.65, 0.75, 0.45]:                                 # free floor behind it
			var at: Vector3 = c.position + dir * (gap * u)
			var g := _ray(Vector3(at.x, y + 1.9, at.z), Vector3(at.x, y - 0.3, at.z))
			if not g.is_empty() and absf(g.position.y - y) < 0.25:
				at.y = g.position.y
				return {"at": at, "front": Vector3(c.position.x, y, c.position.z) - dir * 0.9, "yaw": atan2(dir.x, dir.z)}
	return {}


func _make(d: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "keeper_" + String(d.name).replace(" ", "_")
	add_child(n)
	n.global_position = d.at
	n.rotation.y = d.yaw
	if d.has("step"):                                                     # something to stand on behind a high counter
		var bm := BoxMesh.new()
		bm.size = Vector3(1.3, d.step, 0.75)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.36, 0.26, 0.19)
		bm.material = wood
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.top_level = true
		n.add_child(mi)
		mi.global_transform = Transform3D(Basis(Vector3.UP, d.yaw), d.at - Vector3(0, float(d.step) * 0.5, 0))
	var c := ChilozCharacter.new()
	n.add_child(c)
	c.setup(String(d.who), false)
	d.node = n
	d.char = c
	_apron(c, d.get("col", Color(0.12, 0.35, 0.28)))
	for q in [["%s · %s" % [d.name, d.role], 40, 0.36, Color(1.0, 0.86, 0.5), 11.0], ["", 44, 0.56, Color(1.0, 0.95, 0.75), 16.0]]:
		var l := Label3D.new()
		l.text = q[0]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = q[1]
		l.pixel_size = 0.0036
		l.outline_size = 12
		l.modulate = q[3]
		l.width = 900
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.position.y = c.height + float(q[2])
		l.visibility_range_end = q[4]
		n.add_child(l)
		d.say = l
	if main.crowd:
		main.crowd.register(n, 0.3, c.height, true, false)


## a little shop cap, so you see at once who works here
func _apron(c: ChilozCharacter, col: Color) -> void:
	var head: Node3D = c._parts.get("HEAD")
	if head == null or head.has_node("SantaHat"):
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	for q in [[0.2, 0.19, 0.09, Vector3(0, 0.21, 0)], [0.17, 0.12, 0.07, Vector3(0, 0.285, 0)]]:
		var cy := CylinderMesh.new()
		cy.bottom_radius = q[0]
		cy.top_radius = q[1]
		cy.height = q[2]
		cy.radial_segments = 16
		cy.material = m
		var mi := MeshInstance3D.new()
		mi.name = "Cap"
		mi.mesh = cy
		mi.visibility_range_end = 30.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(mi)
		mi.position = q[3]


func tell(d: Dictionary, t: String) -> void:
	if d.node == null:
		return
	d.say.text = t
	d.said = 4.5
	if main.voices:
		var c: ChilozCharacter = d.char
		main.voices.speak(d.node, t, "bunny" if c.bunny else "penguin", String(c.info.get("sex", "m")), String(d.name), "happy")


func nearest(r := 6.0) -> Dictionary:
	var out := {}
	for d in posts:
		if d.node == null:
			continue
		var l: float = d.node.global_position.distance_to(player.global_position)
		if l < r:
			r = l
			out = d
	return out


## something was bought here
func sold() -> void:
	sales += 1
	var d := nearest()
	if not d.is_empty():
		tell(d, d.thanks[randi() % d.thanks.size()])
		(d.char as ChilozCharacter).gesture("cheer", 1.6)


func drop(prefix: String) -> void:                       # the mall closes behind you
	for d in posts.filter(func(q): return String(q.id).begins_with(prefix)):
		if d.node:
			d.node.queue_free()
	posts = posts.filter(func(q): return not String(q.id).begins_with(prefix))


func _physics_process(dt: float) -> void:
	if main == null:
		return
	var p := player.global_position
	_t -= dt
	var check := _t <= 0.0
	if check:
		_t = 0.3
	var now := Time.get_ticks_msec() / 1000.0
	var made := false
	for d in posts:
		if check:
			var l: Vector3 = d.at - p
			var near := absf(l.y) < 4.0 and l.length() < NEAR
			if near and d.node == null and not made:
				_make(d)
				made = true                                                # one at a time: no hitch when you come in
			elif d.node != null and (absf(l.y) > 7.0 or l.length() > NEAR + 10.0):
				d.node.queue_free()
				d.node = null
		if d.node == null:
			continue
		var n: Node3D = d.node
		var c: ChilozCharacter = d.char
		var to := p - n.global_position
		var dist := to.length()
		if dist < 26.0:
			c.animate(dt, 0.0)
		var want: float = d.yaw
		if dist < 7.0:
			want = d.yaw + clampf(angle_difference(d.yaw, atan2(-to.x, -to.z)), -1.1, 1.1)
		n.rotation.y = lerp_angle(n.rotation.y, want, 1.0 - exp(-5.0 * dt))
		if d.said > 0.0:
			d.said -= dt
			if d.said <= 0.0:
				d.say.text = ""
		if dist < HELLO and now - d.last > 75.0 and absf(to.y) < 1.5:
			d.last = now
			tell(d, d.hello[randi() % d.hello.size()])
			c.wave(2.0)
