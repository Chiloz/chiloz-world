extends Node3D
## The other people online (port of public/remote.js): web players and app players alike.
## Each one is a record fed by Net.presence_changed; a body (the same ChilozCharacter as everyone else) exists only for
## the nearest MAX_BODIES within BODY_R metres. Smoothed between the ~5-10 updates a second the network brings,
## name tag above the head, speech bubble for 7 s after they chat, gone after 90 s of silence.

const BODY_R := 160.0
const MAX_BODIES := 12
const BUBBLE_S := 7.0

var main: Node
var player: Node3D
var R := {}            # uid -> record


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	Net.presence_changed.connect(_on_presence)
	Net.profiles_changed.connect(_on_profiles)
	Net.user_changed.connect(_on_user)


func _on_user() -> void:
	if not Net.signed_in():
		clear()


func _rec(uid: String) -> Dictionary:
	if not R.has(uid):
		R[uid] = {"uid": uid, "pos": Vector3.ZERO, "tpos": Vector3.ZERO, "yaw": 0.0, "tyaw": 0.0, "a": 0, "fresh": false, "node": null,
			"char": null, "tag": null, "bubble": null, "bubble_t": 0.0, "char_id": "", "name": "", "speed": 0.0, "t": 0.0, "last_a": 0}
	return R[uid]


func _on_presence(uid: String, st) -> void:
	if st == null:
		drop(uid)
		return
	var r := _rec(uid)
	r.tpos = Vector3(st.x, st.y, st.z)
	r.tyaw = float(st.yaw) + PI            # wire yaw = web heading (faces +Z at 0); app bodies face -Z at 0
	r.a = int(st.a)
	r.t = float(st.t)
	if not r.fresh:
		r.pos = r.tpos
		r.yaw = r.tyaw
		r.fresh = true


func _on_profiles() -> void:                 # somebody changed name or character: rebuild that body
	for uid in R:
		var r: Dictionary = R[uid]
		var p: Dictionary = Net.profiles.get(uid, {})
		if r.node and (Net.local_id(String(p.get("char", ""))) != r.char_id or String(p.get("name", "Friend")) != r.name):
			_free_body(r)


func drop(uid: String) -> void:
	if R.has(uid):
		_free_body(R[uid])
		R.erase(uid)


func clear() -> void:
	for uid in R.keys():
		drop(uid)


func _free_body(r: Dictionary) -> void:
	if r.node:
		(r.node as Node3D).queue_free()
	r.node = null
	r.char = null
	r.tag = null
	r.bubble = null


func _make_body(r: Dictionary) -> bool:
	var p: Dictionary = Net.profiles.get(r.uid, {})
	var cid := Net.local_id(String(p.get("char", "")))
	if not ChilozCharacter.roster().has(cid):
		return false                         # no profile yet (still choosing a character)
	r.char_id = cid
	r.name = String(p.get("name", "Friend"))
	var n := Node3D.new()
	n.name = "player-" + String(r.uid).left(12)
	add_child(n)
	var c := ChilozCharacter.new()
	n.add_child(c)
	c.setup(cid, false)
	var tag := Label3D.new()
	tag.text = r.name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 46
	tag.pixel_size = 0.004
	tag.outline_size = 12
	tag.modulate = Color(0.55, 0.95, 1.0)     # players are blue-ish, residents white, staff gold
	tag.position.y = c.height + 0.38
	tag.visibility_range_end = 60.0
	n.add_child(tag)
	var b := Label3D.new()
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b.font_size = 48
	b.pixel_size = 0.0036
	b.outline_size = 14
	b.width = 900
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.modulate = Color(1, 1, 1)
	b.position.y = c.height + 0.85
	b.visible = false
	n.add_child(b)
	r.node = n
	r.char = c
	if main and main.crowd:
		main.crowd.register(n, 0.3, c.height, true, false)       # other players: solid, their own position wins
	r.tag = tag
	r.bubble = b
	return true


func say(uid: String, text: String) -> void:
	if not R.has(uid):
		return
	var r: Dictionary = R[uid]
	r.bubble_t = BUBBLE_S
	r.pending_say = text.left(120)


func count_online() -> int:
	var n := 0
	for uid in R:
		if Net.is_fresh({"t": R[uid].t}):
			n += 1
	return n


func names_online() -> Array:
	var out := []
	for uid in R:
		if Net.is_fresh({"t": R[uid].t}):
			var p: Dictionary = Net.profiles.get(uid, {})
			out.append({"uid": uid, "name": String(p.get("name", "Someone")), "pos": R[uid].tpos})
	return out


func _process(dt: float) -> void:
	if R.is_empty() or player == null:
		return
	var ppos := player.global_position
	# who gets a body: the nearest fresh ones
	var order: Array = R.values().filter(func(r): return r.fresh and Net.is_fresh({"t": r.t}))
	order.sort_custom(func(a, b): return (a.tpos as Vector3).distance_squared_to(ppos) < (b.tpos as Vector3).distance_squared_to(ppos))
	var keep := {}
	for i in mini(order.size(), MAX_BODIES):
		if (order[i].tpos as Vector3).distance_to(ppos) < BODY_R:
			keep[order[i].uid] = true
	for uid in R:
		var r: Dictionary = R[uid]
		if not keep.has(uid):
			if r.node:
				_free_body(r)
			continue
		if r.node == null and not _make_body(r):
			continue
		var before: Vector3 = r.pos
		var k := 1.0 - exp(-8.0 * dt)
		r.pos = (r.pos as Vector3).lerp(r.tpos, k)
		if (r.pos as Vector3).distance_to(r.tpos) > 25.0:
			r.pos = r.tpos                      # teleported: no slide across the map
		r.yaw = lerp_angle(float(r.yaw), float(r.tyaw), k)
		var n: Node3D = r.node
		n.global_position = r.pos
		n.rotation.y = r.yaw
		var sp := Vector2(r.pos.x - before.x, r.pos.z - before.z).length() / maxf(dt, 0.001)
		r.speed = lerpf(float(r.speed), sp, 1.0 - exp(-6.0 * dt))
		var c: ChilozCharacter = r.char
		if int(r.a) == 3 and int(r.last_a) != 3:
			c.wave(2.0)
		r.last_a = r.a
		c.animate(dt, float(r.speed) if int(r.a) in [1, 2] else minf(float(r.speed), 0.4), int(r.a) == 2)
		if r.has("pending_say"):
			(r.bubble as Label3D).text = r.pending_say
			(r.bubble as Label3D).visible = true
			r.erase("pending_say")
		if float(r.bubble_t) > 0.0:
			r.bubble_t -= dt
			if r.bubble_t <= 0.0:
				(r.bubble as Label3D).visible = false
