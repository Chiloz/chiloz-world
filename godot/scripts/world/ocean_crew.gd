extends Node3D
## THE PEOPLE OF THE OCEANARIUM (2026-12-24, Josaphat: "and what's worse I didn't find any characters"). Staff at their posts and visitors
## who stroll from tank to tank, upstairs and under the sea. A child of the hall they belong to, so they come and go with it.
## A route is worked out from where things stand (rings round the great tank and the middle of the dome, lanes in the tunnels): no physics.
## E = Talk, Shift+E = what they do for you. The guide of each hall stamps your card: four stamps in a day pay K60.

const STAFF := {
	"hall": [
		{"id": "bunny-f-12", "job": "Tickets", "post": "tickets", "stamp": "hall", "lines": ["Mwaiseni! Welcome to the Kopala Oceanarium. Entry is free, the sharks insisted.", "Stamp one is yours. The other three are under the sea: take the lift beside the doors.",
			"A man asked me for a window seat. I said, sir, it is an ocean."]},
		{"id": "bunny-m-12", "job": "Lift", "post": "lift", "do": "ride", "label": "Take me down", "lines": ["Going down? 46 metres. Your ears may complain. Ignore them.", "Everybody walks past this lift and says there is nothing downstairs. NOTHING! Only the whole sea.", "Up is boring. Up has pigeons."]},
		{"id": "penguin-f-12", "job": "Gift shop", "post": "gift", "do": "gift", "label": "Carved fish · K50", "lines": ["Everything here is fish-shaped. Even the round things, if you believe.", "Buy a carved fish. It never needs feeding and it never dies on you.", "No, the big whale is not for sale. A man tried."]},
		{"id": "penguin-m-12", "job": "Touch pool", "post": "pool", "do": "touch", "label": "Touch a starfish", "lines": ["Two fingers, gently. Like you are touching your boss's car.", "Starfish have no brain and still manage five arms. I have two and drop everything.", "Wash your hands after. Wash them before too. Just wash them."]},
	],
	"sea": [
		{"id": "penguin-m-14", "job": "Shark keeper", "post": "shark", "stamp": "shark", "do": "feed", "label": "Feed the sharks · K15", "lines": ["Welcome to the Shark Theatre. Tonight's show: the same as yesterday, but hungry.", "That big one is called Bwana Mkubwa. He owes me a bucket.", "Do not tap the glass. He taps back."]},
		{"id": "bunny-f-09", "job": "Jellyfish keeper", "post": "jelly", "stamp": "jelly", "do": "fact", "label": "Tell me something strange", "lines": ["Shhh. They are not sleeping, they are just like that.", "I talk to them all day. Best listeners in Kopala.", "Stay as long as you like. Time is soft in here."]},
		{"id": "penguin-f-08", "job": "Deep Cafe", "post": "cafe", "stamp": "cafe", "do": "eat", "label": "Nshima and bream · K35", "lines": ["Sit, sit! Best view in Zambia and nobody can phone you down here.", "The fish on the plate is from the lake. The fish outside are only watching. Do not make eye contact.", "You look hungry. Everyone looks hungry at 46 metres."]},
	]}
const CHAT := {
	"hall": ["That tank is bigger than my whole flat.", "I counted the fish. Then they moved.", "Is the whale real? It looks tired.", "My cousin said he can hold his breath for ten minutes. He is in the clinic.", "Have you been DOWN yet? Take the lift!", "Ichalo cisuma. Even the fish are well dressed.",
		"I came for the food. Nobody told me about the fish.", "The blue one looked at me first."],
	"sea": ["We are UNDER the sea. Under it! Who allowed this?", "If I hear one drip, I am gone.", "That shark has passed three times. He knows my name now.", "Awe mwe, look up! LOOK UP!", "My phone has no signal. My boss has no power here.", "The jellyfish room is so calm I nearly paid rent there.",
		"I told my wife I am at the bottom of the sea. She said 'again?'", "Somebody cleans this glass from outside. Think about that."]}
const FACTS := ["An octopus has three hearts, and two of them stop when it swims. That is why it prefers to walk.", "A shrimp's heart is in its head. Some people I know have neither there.", "Sharks were here before trees. Before TREES.", "One kind of jellyfish can turn itself young again when life gets hard. I tried. Nothing.",
	"Clownfish are all born boys. The boss of the house becomes the girl.", "The blue whale's tongue weighs as much as an elephant. Imagine the gossip."]
const TOUCH := ["It waved. With which arm, we may never know.", "Cold, bumpy, polite. Seven out of ten.", "The starfish has decided you are a rock. Congratulations.", "It is holding your finger. You live here now."]
const SAVE := "oceanarium"

var O: Node3D
var main: Node
var where := "hall"
var team: Array = []
var talks := 0                         # tests
var _rng := RandomNumberGenerator.new()


func setup(o: Node3D, place: String) -> void:
	O = o
	main = o.main
	where = place
	name = "Crew"
	_rng.randomize()
	var used := ["penguin", "bunny", String(Settings.character)]
	for w in STAFF.sea + STAFF.hall:
		used.append(w.id)
	for s in STAFF[where]:
		var p := _post(s.post)
		_add(s.id, String(s.job), p[0], p[1], s)
	var ids: Array = ChilozCharacter.roster().keys().filter(func(i): return not used.has(i))
	ids.sort()
	for i in ids.size():                                            # the same place shuffles its visitors every visit
		var j := _rng.randi_range(i, ids.size() - 1)
		var t = ids[i]
		ids[i] = ids[j]
		ids[j] = t
	var n := 9 if int(Settings.residents) >= 20 else 5
	for i in n:
		var a := 360.0 * i / n + 8.0
		if where == "sea" and absf(angle_difference(deg_to_rad(a), PI)) < 0.5:
			a += 45.0                                               # not in front of the lift
		var w := _add(ids[i], "", _ring(a), 0.0, {})
		w.a = a
		w.wait = _rng.randf_range(0.0, 5.0)
		w.tall = _rng.randf_range(0.85, 1.25)
		if i % 3 != 0:                                              # most are already looking at something when you come in
			_plan(w)
			if not w.path.is_empty():
				(w.node as Node3D).position = w.path.back()
				w.path = []
				w.wait = _rng.randf_range(2.0, 14.0)


func _add(id: String, job: String, at: Vector3, yaw: float, def: Dictionary) -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	n.position = at
	n.rotation.y = yaw
	var c := ChilozCharacter.new()
	n.add_child(c)
	c.setup(id, false, 22.0, 70.0)
	var info: Dictionary = c.info
	var mk := func(size: int, y: float, col: Color) -> Label3D:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = size
		l.pixel_size = 0.0037
		l.outline_size = 11
		l.modulate = col
		l.position.y = c.height + y
		n.add_child(l)
		return l
	var tag: Label3D = mk.call(40, 0.3, Color(1.0, 0.86, 0.5) if job != "" else Color(1, 1, 1, 0.9))
	tag.text = String(info.name) + ((" · " + job) if job != "" else "")
	tag.visibility_range_end = 13.0
	var say: Label3D = mk.call(44, 0.5, Color(1.0, 0.95, 0.72))
	say.width = 900
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	say.offset = Vector2(0, 30)
	say.visible = false
	var w := {"node": n, "char": c, "say": say, "say_t": 0.0, "info": info, "def": def, "job": job, "face": yaw, "a": 0.0, "wait": 0.0, "path": [], "look": null,
		"spot": "", "talk": 0.0, "i": _rng.randi() % 8, "greeted": false, "speed": 0.0, "tall": 1.0, "back": []}
	team.append(w)
	if main.crowd:
		main.crowd.register(n, 0.3, c.height, true, job == "")
	return w


# ------------------------------------------------------------------ where things are
func _polar(a: float, r: float) -> Vector3:
	return (O.HALL if where == "hall" else Vector3.ZERO) + Vector3(sin(deg_to_rad(a)), 0, -cos(deg_to_rad(a))) * r


func _ring(a: float, lane := 0.0) -> Vector3:
	return _polar(a, (6.9 if where == "hall" else 4.7) + lane)


## a post: [place, yaw]; yaw -a looks outwards, PI - a to the middle
func _post(p: String) -> Array:
	var B = O.Below
	match p:
		"tickets":
			return [_polar(322.0, 12.6), PI - deg_to_rad(322.0)]
		"lift":
			return [_polar(13.5, 14.9), PI - deg_to_rad(13.5)]
		"gift":
			return [_polar(50.0, 12.4), PI - deg_to_rad(50.0)]
		"pool":
			return [_polar(97.0, 9.6), PI - deg_to_rad(97.0)]
		"shark":
			return [B.dir(108.0) * B.OUT + B.dir(215.0) * 3.4, -deg_to_rad(35.0)]
		"jelly":
			return [B.dir(252.0) * B.OUT + B.dir(150.0) * 3.6, -deg_to_rad(330.0)]
		"cafe":
			return [B.dir(0.0) * B.OUT + B.dir(262.0) * 4.5, PI - deg_to_rad(262.0)]
	return [Vector3.ZERO, 0.0]


## somewhere to look at: {name, a = where to leave the ring, path = points from the ring, look = what at}
func _spots() -> Array:
	var L := []
	if where == "hall":
		for d in [110.0, 145.0, 180.0, 215.0, 250.0]:                # between the benches, then along the glass
			var side := -17.5 if d > 180.0 else 17.5
			L.append({"name": "w%d" % int(d), "a": d + side, "path": [_polar(d + side, 14.0), _polar(d + side * 0.35, 14.0)], "look": _polar(d, 17.4)})
		L.append({"name": "pool", "a": 278.0, "path": [_polar(278.0, 7.8)], "look": _polar(278.0, 10.4)})
		L.append({"name": "gift", "a": 34.0, "path": [_polar(36.0, 11.4)], "look": _polar(40.0, 13.4)})
		L.append({"name": "tickets", "a": 326.0, "path": [_polar(326.0, 8.9)], "look": _polar(322.0, 12.6)})
		for d in [60.0, 165.0, 300.0]:
			L.append({"name": "tank%d" % int(d), "a": d, "path": [_polar(d, 6.0)], "look": HALL_TANK})
		return L
	var B = O.Below
	for q in [["shark", 108.0, [[108.0, 5.4, 108.0], [200.0, 4.6, 200.0], [30.0, 3.0, 60.0]]], ["jelly", 252.0, [[20.0, 3.4, 314.0], [110.0, 3.4, 230.0], [165.0, 3.0, 190.0]]], ["cafe", 0.0, [[245.0, 1.7, 262.0], [120.0, 3.6, 120.0], [180.0, 1.2, 0.0]]]]:
		var c: Vector3 = B.dir(q[1]) * B.OUT
		var v: Vector3 = B.dir(q[1])
		var right := Vector3(-v.z, 0, v.x) * 0.95                    # keep to one side in the tunnel
		for i in 3:
			var s: Array = q[2][i]
			L.append({"name": "%s%d" % [q[0], i], "a": q[1], "path": [v * 9.5 + right, v * (B.OUT - 7.5) + right, c - v * 3.0, c + B.dir(s[0]) * float(s[1])], "look": c + B.dir(s[2]) * 9.0, "home": -right * 2.0})
	for d in [60.0, 150.0, 210.0, 300.0]:
		L.append({"name": "dome%d" % int(d), "a": d, "path": [B.dir(d) * 5.6], "look": B.dir(d) * 20.0})
	return L


var HALL_TANK: Vector3:
	get:
		return O.HALL


func _plan(w: Dictionary) -> void:
	var taken := team.map(func(x): return x.spot)
	var L := _spots().filter(func(s): return not taken.has(s.name))
	if L.is_empty():
		w.wait = 4.0
		return
	var s: Dictionary = L[_rng.randi() % L.size()]
	var path: Array = w.back.duplicate()                            # first back to the ring, the way he came
	var turn := rad_to_deg(angle_difference(deg_to_rad(float(w.a)), deg_to_rad(float(s.a))))
	var lane := 0.45 if turn > 0.0 else -0.35                       # those who go the other way round keep apart
	var steps := maxi(1, ceili(absf(turn) / 12.0))
	for i in range(0, steps + 1):
		path.append(_ring(float(w.a) + turn * i / steps, lane))
	path.append_array(s.path)
	w.path = path
	w.a = float(s.a)
	w.spot = s.name
	w.look = s.look
	w.back = (s.path as Array).duplicate()
	w.back.reverse()
	if s.has("home"):                                               # on the other side of the tunnel
		w.back[2] += s.home
		w.back[3] += s.home


# ------------------------------------------------------------------ living
func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	var pl := to_local(main.player.global_position)
	for w in team:
		var n: Node3D = w.node
		var c: ChilozCharacter = w.char
		if w.say_t > 0.0:
			w.say_t -= dt
			if w.say_t <= 0.0:
				(w.say as Label3D).visible = false
		var d := n.position.distance_to(pl)
		var sp := 0.0
		if w.talk > 0.0:
			w.talk -= dt
			_face(n, pl, dt)
		elif w.job != "":
			if d < 6.5:
				_face(n, pl, dt)
				if not w.greeted:
					w.greeted = true
					c.wave(1.8)
					if d > 2.0:
						_say(w, ["Muli shani!", "Mwaiseni!", "Over here, my friend!", "Welcome, welcome!"][_rng.randi() % 4], 2.6)
			else:
				n.rotation.y = lerp_angle(n.rotation.y, float(w.face), 1.0 - exp(-3.0 * dt))
				if d > 16.0:
					w.greeted = false
		elif w.path.is_empty():
			w.wait -= dt
			if w.look != null:
				_face(n, w.look, dt)
			if w.wait <= 0.0:
				_plan(w)
			elif d < 9.0 and w.say_t <= 0.0 and _rng.randf() < dt * 0.045:
				_say(w, CHAT[where][_rng.randi() % CHAT[where].size()], 4.0)
				c.gesture("cheer" if _rng.randf() < 0.3 else "", 1.4)
		else:
			var to: Vector3 = w.path[0] - n.position
			to.y = 0.0
			if to.length() < 0.25:
				w.path.pop_front()
				if w.path.is_empty():
					w.wait = _rng.randf_range(6.0, 16.0)
			else:
				sp = 1.05 * float(w.tall)
				if to.normalized().dot((pl - n.position).normalized()) > 0.7 and d < 1.1:
					sp = 0.0                                        # you stand in the way: they wait
				n.position += to.normalized() * minf(sp * dt, to.length())
				_face(n, w.path[0], dt)
		n.position.y = 1.6 if where == "hall" else 0.0
		w.speed = lerpf(w.speed, sp, 1.0 - exp(-8.0 * dt))
		if d < 55.0:
			c.animate(dt, w.speed)


func _face(n: Node3D, at: Vector3, dt: float) -> void:
	var t := at - n.position
	if Vector2(t.x, t.z).length() > 0.05:
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-t.x, -t.z), 1.0 - exp(-7.0 * dt))


func _say(w: Dictionary, text: String, secs := 5.0, mood := "neutral") -> void:
	main.residents.speak(w, text, secs, mood)


# ------------------------------------------------------------------ press E
func best(p: Vector3) -> Dictionary:
	var q := to_local(p)
	var who := {}
	var bd := 3.1
	for w in team:
		var d: float = (w.node as Node3D).position.distance_to(q)
		if w.def.get("post", "") in ["tickets", "cafe"]:
			d -= 1.7                                                # across the counter
		if d < bd:
			bd = d
			who = w
	if who.is_empty():
		return {}
	var acts := [{"label": "Talk", "run": talk.bind(who)}]
	if who.def.has("do"):
		acts.append({"label": who.def.label, "run": serve.bind(who)})
	else:
		acts.append({"label": "Wave", "run": func():
			who.talk = 2.5
			(who.char as ChilozCharacter).wave(2.0)
			main.player.character.wave(1.6)})
	return {"d": maxf(bd, 0.3), "name": String(who.info.name) + ((" · " + String(who.job)) if who.job != "" else ""), "actions": acts}


func talk(w: Dictionary) -> void:
	talks += 1
	w.talk = 6.0
	(w.char as ChilozCharacter).wave(1.2)
	var L: Array = w.def.get("lines", CHAT[where])
	_say(w, L[int(w.i) % L.size()] if w.def.is_empty() or w.has("met") else L[0], 6.0)
	w.i = 1 if w.def.has("lines") and not w.has("met") else int(w.i) + 1
	w.met = true
	if w.def.has("stamp"):
		_stamp(w.def.stamp)


func stamps() -> Array:
	var sv = GameData.load_save(SAVE)
	return sv.get("stamps", []) if sv is Dictionary and int(sv.get("day", 0)) == GameData.today() else []


func _stamp(id: String) -> void:
	var L := stamps().duplicate()
	if L.has(id):
		return
	L.append(id)
	var sv = GameData.load_save(SAVE)
	var o: Dictionary = sv if sv is Dictionary else {}
	o.found = true
	o.day = GameData.today()
	o.stamps = L
	GameData.write_save(SAVE, o)
	if L.size() >= 4:
		main.game.inv.add_money(60, "Oceanarium stamps")
		main.hud.toast("Sea stamps 4 of 4! The Oceanarium pays you K60.", 4.5)
	else:
		main.hud.toast("Sea stamp %d of 4. All four in a day pay K60." % L.size(), 3.5)


func _pay(w: Dictionary, k: int, why: String) -> bool:
	if main.game.inv.spend(k, why):
		return true
	_say(w, "That's K%d, my friend, and your pocket is singing a sad song." % k, 5.0, "sad")
	return false


func serve(w: Dictionary) -> void:
	w.talk = 6.0
	match String(w.def.do):
		"ride":
			_say(w, "Mind the doors. Mind your ears. Mind the shark.", 4.0)
			O.lift.board(1)
		"gift":
			if main.game.inv.room("carved_fish") < 1:
				_say(w, "Your bag is full. Eat something and come back.")
			elif _pay(w, 50, "Carved fish"):
				main.game.inv.add("carved_fish")
				_say(w, "Good choice. His name is Mulenga. Look after him.", 5.0, "happy")
				main.hud.toast("Carved fish · K50", 2.6)
		"touch":
			_say(w, TOUCH[_rng.randi() % TOUCH.size()], 5.0, "happy")
		"fact":
			_say(w, FACTS[_rng.randi() % FACTS.size()], 7.0)
		"eat":
			if _pay(w, 35, "Nshima and bream"):
				if main.get("vitals") and main.vitals:
					main.vitals.eat(80.0, 15.0)
				_say(w, "Eat with your hands, like a person. Mind the audience outside.", 5.0, "happy")
				main.hud.toast("Nshima and bream · K35", 2.6)
		"feed":
			if O.below and O.below.feeding > 0.0:
				_say(w, "One bucket at a time! Look at the glass!")
			elif _pay(w, 15, "Shark food"):
				O.below.feeding = 22.0
				(w.char as ChilozCharacter).gesture("cheer", 2.5)
				_say(w, "DINNER TIME! Look at the glass. Do not run, they can smell running.", 6.0, "happy")
