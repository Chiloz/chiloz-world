extends Node3D
## 2026-12-19 (UI update): LIFE ON A SKY ISLE. Made by skyisles.gd when an island has streamed in, freed with it.
##
## * RESIDENTS: Kenney Mini Characters (CC0, res://kenney/characters/) live up here and stroll between spots on the
##   island's ground, each with a name tag and a few things to say (E "Talk to ..."). The Sky Keeper runs the course.
## * PETS: Kenney Cube Pets (CC0, res://kenney/pets/): Bunny with Penguin always waddling after her, a dog that
##   follows you around for a bit, a cat, a parrot and a chick. E "Pet ..." makes them happy (a heart pops up).
## * CLOUD STEPS: a jump course of Kenney Platformer Kit blocks (CC0) floating off the island's edge, a coin on each
##   block, two moving blocks, up to a Kenney Mini Arena platform (CC0) with columns, banners, a statue, a trophy with
##   your best time and the SKY CHEST (kwacha once a day, more for every coin). Fall and the Sky Keeper's net puts you
##   back at the start. A spring on the arena bounces you home.
## Nothing here is loaded before the island itself streams in (skyisles.gd asks for these files at the same time).
## Settings "People and pets on sky isles" (isle_life) switches residents and pets off; the course always stays.

const CH := "res://kenney/characters/"
const PT := "res://kenney/pets/"
const PF := "res://kenney/platformer/"
const AR := "res://kenney/arena/"

const PEOPLE := [
	{"f": "character-worker", "name": "Sky Keeper Bwalya", "keeper": true, "lines": [
		"Mwaiseni! Welcome to the top. I look after the Cloud Steps over there.",
		"Run, then jump. Walking won't get you across the gaps.",
		"Fall off and my net catches you. Probably. Hasn't failed yet... this week.",
		"Every coin you grab on the way makes the sky chest pay more."]},
	{"f": "character-female-a", "name": "Mwila", "lines": [
		"You climbed the rope all the way up? Your arms must be on fire.",
		"Down there the sea looks like a blue blanket. I never get tired of it.",
		"Bunny and Penguin are inseparable. Cutest thing on this rock."]},
	{"f": "character-male-b", "name": "Chanda", "lines": [
		"I came up to fish for clouds. Caught nothing. Staying anyway.",
		"Some say there are more isles further out. You'd need a good ship.",
		"Kopala looks tiny from here. Like a toy town."]},
	{"f": "character-female-c", "name": "Bupe", "lines": [
		"Shh... listen. No cars. No minibuses. Just wind.",
		"Best time on the Cloud Steps I've seen? Under 40 seconds. Beat that.",
		"I'm painting the sunset tonight. Again. It's different every day."]},
	{"f": "character-male-d", "name": "Mutale", "lines": [
		"Don't stand too close to the edge, mwe. It's a long way to the water.",
		"The pirate ship brought you? Ha! Nobody believes me when I say I live in the sky."]},
	{"f": "character-female-e", "name": "Natasha", "lines": [
		"I sell nothing up here. That's the whole point of up here.",
		"The parrot is called Kasuku. He repeats everything. Don't swear."]},
	{"f": "character-robot", "name": "Bolt", "lines": [
		"BEEP. ALTITUDE: VERY HIGH. RECOMMENDATION: DO NOT WALK OFF.",
		"BOOP. I HAVE CALCULATED YOUR JUMP. RESULT: RUN FASTER.",
		"ERROR 404: GROUND NOT FOUND (BELOW THE EDGE)."]},
	{"f": "character-alien", "name": "Zib", "lines": [
		"I came for the view. Your planet is loud, but this rock is nice.",
		"Back home our islands float too. Yours have better snacks."]},
]
const PETS := [
	{"f": "animal-bunny", "name": "Bunny", "h": 0.62, "say": "Bunny wiggles her nose at you."},
	{"f": "animal-penguin", "name": "Penguin", "h": 0.66, "follow": "Bunny", "say": "Penguin flaps happily, then hurries back to Bunny."},
	{"f": "animal-dog", "name": "Bingo", "h": 0.7, "buddy": true, "say": "Bingo's tail goes crazy. He'll follow you for a bit."},
	{"f": "animal-cat", "name": "Shushu", "h": 0.55, "say": "Shushu allows it. Briefly."},
	{"f": "animal-parrot", "name": "Kasuku", "h": 0.5, "say": "Kasuku: \"Mwaiseni! Mwaiseni! Mind the edge!\""},
	{"f": "animal-chick", "name": "Nkoko", "h": 0.38, "say": "Nkoko peeps and runs in a tiny circle."},
]
## the jump course, from the island's edge outward: [kind, width m, forward m, rise m, sideways m, moving]
const STEPS := [      # 2026-12-19 (late): gaps a little shorter and the narrow blocks a little wider (too hard before)
	["large", 3.4, 5.4, 0.3, 0.0, ""], ["large", 3.2, 5.8, 0.5, 1.2, ""], ["medium", 2.6, 5.2, 0.4, 2.2, ""],
	["hex", 2.8, 5.4, 0.5, -2.6, ""], ["moving", 3.2, 6.2, 0.3, 0.0, "side"], ["small", 2.4, 5.2, 0.4, 1.8, ""],
	["small", 2.4, 4.8, 0.5, -1.8, ""], ["large", 3.4, 5.8, 0.2, 0.0, ""], ["moving", 3.2, 6.0, 0.6, 1.0, "up"],
	["medium", 2.6, 5.4, 0.5, 2.6, ""], ["medium", 2.6, 5.2, 0.5, -2.6, ""],
]
const BLOCK := {"large": "block-grass-large", "medium": "block-grass", "small": "block-grass-narrow",
	"hex": "block-grass-hexagon", "moving": "block-moving-large"}
const ARENA_W := 9.0
const CHEST_BASE := 30           # kwacha for opening the chest
const CHEST_COIN := 5            # + per coin grabbed on that run


static func files() -> Array:
	var out: Array = []
	for p in PEOPLE:
		out.append(CH + p.f + ".glb")
	for p in PETS:
		out.append(PT + p.f + ".glb")
	for b in BLOCK.values():
		out.append(PF + b + ".glb")
	for f in ["coin-gold", "chest", "spring", "sign", "flag", "heart", "fence-rope", "flowers", "flowers-tall", "mushrooms", "rocks"]:
		out.append(PF + f + ".glb")
	for f in ["floor", "floor-detail", "column", "banner", "statue", "trophy", "border-straight"]:
		out.append(AR + f + ".glb")
	return out


var sky: Node
var main: Node
var player: Node3D
var isle: Dictionary
var rng := RandomNumberGenerator.new()
var ground: Array = []            # open walkable spots on the island (Vector3)
var centre := Vector3.ZERO
var agents: Array = []            # {node, ap, name, kind, lines, li, home, target, wait, talk, speed, follow, buddy, h}
var start := Vector3.ZERO         # the Cloud Steps start (on the island's edge)
var blocks: Array = []            # {top: Vector3, w, body, mover, base, phase, kind}
var coins: Array = []             # {node, got}
var arena := Vector3.ZERO
var chest: Node3D
var spring: Node3D
var trophy_l: Label3D
var running := false
var run_t := 0.0
var run_coins := 0
var finished := false             # this run reached the arena (chest can be opened)
var _timer_l: Label
var _t := 0.0
var built := false
var social: Node                  # 2026-12-19 (late): isle_social.gd


func _scene(path: String) -> PackedScene:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as PackedScene
	return load(path) as PackedScene


## a model with its feet (or base) at the holder's origin, `size` tall (or wide when by_width)
func _model(path: String, size: float, by_width := false) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	var ps := _scene(path)
	if ps == null:
		return holder
	var inst := ps.instantiate() as Node3D
	holder.add_child(inst)
	var ab := _aabb(inst)
	var s := size / maxf(0.01, ab.size.x if by_width else ab.size.y)
	inst.scale = Vector3.ONE * s
	inst.position = Vector3(-(ab.position.x + ab.size.x * 0.5) * s, -ab.position.y * s, -(ab.position.z + ab.size.z * 0.5) * s)
	holder.set_meta("aabb", AABB(Vector3(-ab.size.x * 0.5, 0, -ab.size.z * 0.5) * s, ab.size * s))
	for g in holder.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = 900.0
	return holder


func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := n.global_transform.affine_inverse()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func setup(s: Node, m: Node, p: Node3D, i: Dictionary) -> void:
	sky = s
	main = m
	player = p
	isle = i
	rng.seed = hash(String(i.name))
	_sample_ground()
	if ground.size() < 8:
		push_warning("isle_life: too little open ground on %s" % i.name)
		return
	_course()                    # first: the Sky Keeper stands at its start
	if Settings.isle_life:
		_people()
		_pets()
		social = preload("res://scripts/sea/isle_social.gd").new()      # dates, play, hugs, kisses, fights, fishing
		add_child(social)
		social.setup(self)
	_decor()
	built = true


## open ground on the island: a grid of downward rays that land on the island's own collision, on flat-ish ground
func _sample_ground() -> void:
	var n: Node3D = isle.node
	var ab := AABB()
	var first := true
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		var b: AABB = (g as GeometryInstance3D).global_transform * (g as VisualInstance3D).get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	var space := get_world_3d().direct_space_state
	var step := maxf(3.0, ab.size.x / 28.0)
	var sum := Vector3.ZERO
	var x := ab.position.x
	while x <= ab.end.x:
		var z := ab.position.z
		while z <= ab.end.z:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, ab.end.y + 5.0, z), Vector3(x, ab.position.y - 1.0, z), 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hit.normal.y > 0.86 and n.is_ancestor_of(hit.collider) \
					and not String((hit.collider as Node).name).to_lower().begins_with("tree"):
				ground.append(hit.position)
				sum += hit.position
			z += step
		x += step
	if ground.size() > 0:
		centre = sum / ground.size()


func _near(p: Vector3, r: float) -> Vector3:
	for _i in 12:
		var g: Vector3 = ground[rng.randi() % ground.size()]
		if Vector2(g.x - p.x, g.z - p.z).length() < r:
			return g
	return p


## where the ground is under (x, z) right now; NAN when there is none (off the edge)
func _floor_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.5, 0), p + Vector3(0, -4.0, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return NAN if hit.is_empty() else hit.position.y


func _anim(holder: Node3D) -> AnimationPlayer:
	var ap := holder.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for nm in ["idle", "walk", "sprint", "run", "dance", "eat"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		if ap.has_animation("idle"):
			ap.play("idle")
			ap.seek(rng.randf() * 1.5, true)
	return ap


func _tag(holder: Node3D, text: String, y: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.006
	l.outline_size = 10
	l.modulate = Color(1, 0.95, 0.8)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = y
	l.visibility_range_end = 16.0
	l.no_depth_test = false
	holder.add_child(l)


func _people() -> void:
	var picked: Array = ground.duplicate()
	for p in PEOPLE:
		var h := _model(CH + p.f + ".glb", 1.55)
		var home: Vector3 = picked[rng.randi() % picked.size()]
		if p.get("keeper", false):
			home = start if start != Vector3.ZERO else home
		h.global_position = home
		_tag(h, p.name, 1.95)
		agents.append({"node": h, "ap": _anim(h), "name": p.name, "kind": "person", "lines": p.lines, "li": 0,
			"home": home, "target": home, "wait": rng.randf_range(0.5, 4.0), "talk": 0.0, "speed": rng.randf_range(0.9, 1.3),
			"keeper": p.get("keeper", false), "follow": "", "buddy": false, "h": 1.55, "act": null, "f": String(p.f)})
		if main.crowd:
			main.crowd.register(h, 0.28, 1.5, true, not p.get("keeper", false))


func _pets() -> void:
	var homes := {}
	for p in PETS:
		var h := _model(PT + p.f + ".glb", p.h)
		var home: Vector3 = ground[rng.randi() % ground.size()]
		if p.has("follow") and homes.has(p.follow):
			home = _near(homes[p.follow], 4.0)          # Penguin lives right next to Bunny
		homes[p.name] = home
		h.global_position = home
		_tag(h, p.name, p.h + 0.35)
		agents.append({"node": h, "ap": _anim(h), "name": p.name, "kind": "pet", "say": p.say, "li": 0,
			"home": home, "target": home, "wait": rng.randf_range(0.5, 3.0), "talk": 0.0, "speed": rng.randf_range(1.2, 1.8),
			"keeper": false, "follow": p.get("follow", ""), "buddy": p.get("buddy", false), "buddy_t": 0.0, "h": p.h})
		if main.crowd:
			main.crowd.register(h, clampf(float(p.h) * 0.3, 0.12, 0.3), float(p.h))


# ------------------------------------------------------------------ the Cloud Steps
func _course() -> void:
	# start: the open ground farthest from the middle that is not right by the rope
	var landing: Vector3 = isle.landing
	var best := -1.0
	for g in ground:
		var d := Vector2(g.x - centre.x, g.z - centre.z).length()
		if landing != Vector3.INF and Vector2(g.x - landing.x, g.z - landing.z).length() < 12.0:
			continue
		if d > best:
			best = d
			start = g
	var dir := Vector3(start.x - centre.x, 0, start.z - centre.z).normalized()
	if dir.length() < 0.5:
		dir = Vector3.RIGHT
	var side := Vector3(-dir.z, 0, dir.x)
	var cur := start
	var prev_w := 2.0
	for i in STEPS.size():
		var st: Array = STEPS[i]
		cur += dir * float(st[2]) + side * float(st[4])
		cur.y += float(st[3])
		_block(String(st[0]), float(st[1]), cur, String(st[5]), side, i)
		prev_w = float(st[1])
	arena = cur + dir * (ARENA_W * 0.5 + 4.2)
	arena.y = cur.y + 0.4
	_arena(arena, dir, side)


func _block(kind: String, w: float, top: Vector3, moving: String, side: Vector3, i: int) -> void:
	var h := _model(PF + BLOCK[kind] + ".glb", w, true)
	var ab: AABB = h.get_meta("aabb", AABB(Vector3(-w * 0.5, 0, -w * 0.5), Vector3(w, w * 0.5, w)))
	var body: CollisionObject3D
	if moving != "":
		var ab3 := AnimatableBody3D.new()
		ab3.sync_to_physics = false       # moved from _physics_process; true snapped it back to the origin when made outside physics
		body = ab3
	else:
		body = StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	body.global_position = top - Vector3(0, ab.size.y, 0)
	var cs := CollisionShape3D.new()
	if kind == "hex":
		var cy := CylinderShape3D.new()
		cy.radius = w * 0.47
		cy.height = ab.size.y
		cs.shape = cy
	else:
		var bx := BoxShape3D.new()
		bx.size = Vector3(ab.size.x, ab.size.y, ab.size.z)
		cs.shape = bx
	cs.position.y = ab.size.y * 0.5
	body.add_child(cs)
	h.reparent(body, false)
	h.position = Vector3.ZERO
	var coin := _model(PF + "coin-gold.glb", 0.7)
	coin.reparent(body, false)
	coin.position = Vector3(0, ab.size.y + 0.9, 0)
	coins.append({"node": coin, "got": false})
	blocks.append({"top": top, "w": w, "body": body, "mover": moving, "base": body.global_position, "phase": float(i) * 0.9,
		"side": side, "kind": kind})


func _arena(c: Vector3, dir: Vector3, side: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	body.global_position = c
	body.rotation.y = atan2(dir.x, dir.z)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(ARENA_W, 1.2, ARENA_W)
	cs.shape = bx
	cs.position.y = -0.6
	body.add_child(cs)
	# floor: 3 x 3 arena tiles on a grass block base
	var base := _model(PF + "block-grass-large.glb", ARENA_W + 0.6, true)
	base.reparent(body, false)
	var bab: AABB = base.get_meta("aabb")
	base.position = Vector3(0, -bab.size.y - 0.02, 0)
	var tile := ARENA_W / 3.0
	for ix in 3:
		for iz in 3:
			var t := _model(AR + ("floor-detail" if (ix + iz) % 2 == 0 else "floor") + ".glb", tile, true)
			t.reparent(body, false)
			var tab: AABB = t.get_meta("aabb")
			t.position = Vector3((ix - 1) * tile, -tab.size.y + 0.01, (iz - 1) * tile)
	# columns in the corners, banners on the two at the back
	for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var col := _model(AR + "column.glb", 3.4)
		col.reparent(body, false)
		col.position = Vector3(k.x * (ARENA_W * 0.5 - 0.6), 0, k.y * (ARENA_W * 0.5 - 0.6))
		if k.y > 0:
			var ban := _model(AR + "banner.glb", 2.4)
			ban.reparent(body, false)
			ban.position = col.position + Vector3(0, 0.6, -0.55)
			ban.rotation.y = PI
	var statue := _model(AR + "statue.glb", 2.8)
	statue.reparent(body, false)
	statue.position = Vector3(0, 0, ARENA_W * 0.5 - 1.0)
	statue.rotation.y = PI
	var trophy := _model(AR + "trophy.glb", 1.0)
	trophy.reparent(body, false)
	trophy.position = Vector3(-2.4, 0, ARENA_W * 0.5 - 1.4)
	trophy_l = Label3D.new()
	trophy_l.font_size = 44
	trophy_l.pixel_size = 0.007
	trophy_l.outline_size = 10
	trophy_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	trophy_l.modulate = Color(1, 0.85, 0.35)
	trophy_l.position = Vector3(-2.4, 1.6, ARENA_W * 0.5 - 1.4)
	body.add_child(trophy_l)
	_show_best()
	chest = _model(PF + "chest.glb", 1.0)
	chest.reparent(body, false)
	chest.position = Vector3(2.4, 0, ARENA_W * 0.5 - 1.4)
	chest.rotation.y = PI
	var cl := Label3D.new()
	cl.text = "SKY CHEST"
	cl.font_size = 40
	cl.pixel_size = 0.007
	cl.outline_size = 10
	cl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cl.position = Vector3(2.4, 1.5, ARENA_W * 0.5 - 1.4)
	body.add_child(cl)
	spring = _model(PF + "spring.glb", 0.9, true)
	spring.reparent(body, false)
	spring.position = Vector3(0, 0, -ARENA_W * 0.5 + 1.4)
	var sl := Label3D.new()
	sl.text = "Spring home"
	sl.font_size = 36
	sl.pixel_size = 0.007
	sl.outline_size = 10
	sl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sl.position = Vector3(0, 1.3, -ARENA_W * 0.5 + 1.4)
	body.add_child(sl)


## a sign and flags at the start, some flowers and rocks around the island
func _decor() -> void:
	var dir := Vector3(start.x - centre.x, 0, start.z - centre.z).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var sign := _model(PF + "sign.glb", 1.4)
	sign.global_position = start - dir * 2.0 + side * 2.2
	sign.rotation.y = atan2(-dir.x, -dir.z)
	var l := Label3D.new()
	l.text = "CLOUD STEPS\nRun, jump, grab the coins\nand open the sky chest!"
	l.font_size = 42
	l.pixel_size = 0.007
	l.outline_size = 12
	l.modulate = Color(1, 0.9, 0.55)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.position.y = 2.6
	sign.add_child(l)
	for k in [-1.0, 1.0]:
		var f := _model(PF + "flag.glb", 2.2)
		f.global_position = start - dir * 0.5 + side * k * 2.2
	for _i in 14:
		var g: Vector3 = ground[rng.randi() % ground.size()]
		if g.distance_to(start) < 5.0 or (isle.landing != Vector3.INF and g.distance_to(isle.landing) < 4.0):
			continue
		var what: String = ["flowers", "flowers-tall", "mushrooms", "rocks"][rng.randi() % 4]
		var d := _model(PF + what + ".glb", 0.45 if what != "flowers-tall" else 0.8)
		d.global_position = g
		d.rotation.y = rng.randf() * TAU


# ------------------------------------------------------------------ every frame
func _physics_process(delta: float) -> void:
	if not built or player == null:
		return
	var pp := player.global_position
	var near := Vector2(pp.x - centre.x, pp.z - centre.z).length() < 420.0 and pp.y > centre.y - 160.0
	_move_blocks(delta)
	if not near:
		return
	_course_tick(delta, pp)
	_t -= delta
	if social:
		social.tick(delta)
	for a in agents:
		if a.get("act") != null and float(a.talk) <= 0.0:
			continue                      # busy with someone (isle_social.gd moves them)
		_agent(a, delta, pp)


var _clock := 0.0


func _move_blocks(delta: float) -> void:
	_clock += delta
	var t := _clock
	for b in blocks:
		if b.mover == "":
			continue
		var body: Node3D = b.body
		var ph: float = t * TAU / 4.5 + float(b.phase)
		if b.mover == "side":
			body.global_position = b.base + (b.side as Vector3) * sin(ph) * 2.6
		else:
			body.global_position = b.base + Vector3(0, sin(ph) * 1.1, 0)


func _agent(a: Dictionary, delta: float, pp: Vector3) -> void:
	var n: Node3D = a.node
	var ap: AnimationPlayer = a.ap
	var p := n.global_position
	if float(a.talk) > 0.0:
		a.talk = float(a.talk) - delta
		var to := Vector3(pp.x - p.x, 0, pp.z - p.z)
		if to.length() > 0.1:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 8.0))
		return
	# who to walk to
	if String(a.follow) != "":
		for o in agents:
			if o.name == a.follow:
				# a step behind and to the side of the one it follows, never on top of her
				var ln: Node3D = o.node
				var lead: Vector3 = ln.global_position + ln.global_transform.basis.z * -0.9 + ln.global_transform.basis.x * 0.7
				if Vector2(p.x - lead.x, p.z - lead.z).length() > 0.7:
					a.target = lead
					a.wait = 0.0
				break
	if a.buddy and float(a.buddy_t) > 0.0:
		a.buddy_t = float(a.buddy_t) - delta
		if Vector2(pp.x - p.x, pp.z - p.z).length() > 2.2 and absf(pp.y - p.y) < 4.0:
			a.target = pp
			a.wait = 0.0
	if float(a.wait) > 0.0:
		a.wait = float(a.wait) - delta
		_play(ap, "idle")
		if float(a.wait) <= 0.0:
			a.target = _near(a.home, 14.0)
		return
	var to := Vector3(a.target.x - p.x, 0, a.target.z - p.z)
	var dist := to.length()
	if dist < 0.5:
		a.wait = rng.randf_range(2.0, 7.0) if a.kind == "person" else rng.randf_range(1.0, 4.0)
		return
	var fast: bool = (String(a.follow) != "" or a.buddy) and dist > 3.0
	var sp: float = float(a.speed) * (2.2 if fast else 1.0)
	var np := p + to / dist * minf(dist, sp * delta)
	var fy := _floor_y(np)
	if is_nan(fy) or absf(fy - p.y) > 0.9:
		a.target = a.home                 # the edge or a wall: turn back home
		a.wait = 0.6
		return
	np.y = fy
	n.global_position = np
	n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 6.0))
	_play(ap, ("run" if a.kind == "pet" else "sprint") if fast else "walk")


func _play(ap: AnimationPlayer, nm: String) -> void:
	if ap and ap.has_animation(nm) and ap.current_animation != nm:
		ap.play(nm, 0.2)


func _course_tick(delta: float, pp: Vector3) -> void:
	# coins on the blocks spin; grab them as you pass
	var spin := Time.get_ticks_msec() / 1000.0 * 2.4
	for c in coins:
		if c.got:
			continue
		var cn: Node3D = c.node
		cn.rotation.y = spin
		if cn.global_position.distance_to(pp + Vector3(0, 0.9, 0)) < 1.3:
			c.got = true
			cn.visible = false
			if running:
				run_coins += 1
			if main.sound:
				main.sound.ui("coin")
	# start: stepping onto the first block starts the clock
	if not running and blocks.size() > 0:
		var b0: Dictionary = blocks[0]
		if _on_block(b0, pp):
			_begin()
	if running:
		run_t += delta
		_timer_text()
		if pp.y < start.y - 14.0:
			_caught()
		elif Vector2(pp.x - arena.x, pp.z - arena.z).length() < ARENA_W * 0.5 and pp.y > arena.y - 0.8:
			_finish()


func _on_block(b: Dictionary, pp: Vector3) -> bool:
	var top: Vector3 = (b.body as Node3D).global_position
	return Vector2(pp.x - top.x, pp.z - top.z).length() < float(b.w) * 0.6 and absf(pp.y - b.top.y) < 0.8


func _begin() -> void:
	running = true
	finished = false
	run_t = 0.0
	run_coins = 0
	for c in coins:
		c.got = false
		(c.node as Node3D).visible = true
	if _timer_l == null and main.hud:
		_timer_l = Label.new()
		_timer_l.add_theme_font_override("font", UIKit.title_font())
		_timer_l.add_theme_font_size_override("font_size", 22)
		_timer_l.add_theme_color_override("font_color", UIKit.GOLD)
		_timer_l.add_theme_stylebox_override("normal", UIKit.box(Color(0.04, 0.07, 0.14, 0.82), 12))
		_timer_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_timer_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_timer_l.offset_top = 104
		main.hud.add_child(_timer_l)
	if _timer_l:
		_timer_l.visible = true
	if main.hud:
		main.hud.toast("Cloud Steps: GO! Run and jump!", 2.0)


func _timer_text() -> void:
	if _timer_l:
		_timer_l.text = "  CLOUD STEPS  %.1f s   ·   COINS %d / %d  " % [run_t, run_coins, coins.size()]


func _caught() -> void:
	running = false
	if _timer_l:
		_timer_l.visible = false
	var go := func():
		player.teleport(start - Vector3(start.x - centre.x, 0, start.z - centre.z).normalized() * 2.0 + Vector3(0, 0.3, 0), player.yaw, true)
		main.hud.toast("Whoosh! Sky Keeper Bwalya's net caught you. Try again!", 3.5)
	sky._fade(go)


func _finish() -> void:
	running = false
	finished = true
	_timer_text()
	var d := _save()
	var best: Dictionary = d.get("best", {})
	var old := float(best.get(isle.name, 0.0))
	var record := old <= 0.0 or run_t < old
	if record:
		best[isle.name] = snappedf(run_t, 0.1)
		d.best = best
		_write(d)
	_show_best()
	if main.hud:
		main.hud.toast(("NEW RECORD! " if record else "Made it! ") + "%.1f s with %d of %d coins. Open the sky chest!" % [run_t, run_coins, coins.size()], 5.0)
	if main.sound:
		main.sound.ui("ding")
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_callback(func(): if _timer_l and not running: _timer_l.visible = false)


func _show_best() -> void:
	if trophy_l:
		var b := float((_save().get("best", {}) as Dictionary).get(isle.name, 0.0))
		trophy_l.text = "BEST\n%.1f s" % b if b > 0.0 else "BEST\n--"


func _save() -> Dictionary:
	var d = GameData.load_save("skyisles")
	return d if d is Dictionary else {}


func _write(d: Dictionary) -> void:
	GameData.write_save("skyisles", d)


func _today() -> String:
	return Time.get_date_string_from_system()


func open_chest() -> void:
	var d := _save()
	var opened: Dictionary = d.get("chest", {})
	if String(opened.get(isle.name, "")) == _today():
		main.hud.toast("The chest is empty. It fills up again tomorrow.", 3.0)
		return
	var k := CHEST_BASE + CHEST_COIN * (run_coins if finished else 0)
	opened[isle.name] = _today()
	d.chest = opened
	_write(d)
	var got := k
	if main.game and main.game.get("inv"):
		got = main.game.inv.add_money(k, "cloudsteps")
	if main.sound:
		main.sound.ui("coin")
	main.hud.toast("The sky chest creaks open: K%d!%s" % [got, "" if finished else " (Run the Cloud Steps for a coin bonus.)"], 4.5)
	_burst(chest.global_position + Vector3(0, 1.0, 0), "coin-gold", 8)


## little things that pop up and fade (hearts over pets, coins out of the chest)
func _burst(at: Vector3, what: String, n: int) -> void:
	for i in n:
		var m := _model(PF + what + ".glb", 0.4)
		m.global_position = at + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var to := at + Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(1.2, 2.4), rng.randf_range(-1.2, 1.2))
		var tw := create_tween().set_parallel(true)
		tw.tween_property(m, "global_position", to, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "rotation:y", TAU * 2.0, 0.9)
		tw.tween_property(m, "scale", Vector3.ONE * 0.01, 0.4).set_delay(0.7)
		tw.chain().tween_callback(m.queue_free)


func bounce_home() -> void:
	var go := func():
		player.teleport(start - Vector3(start.x - centre.x, 0, start.z - centre.z).normalized() * 2.0 + Vector3(0, 0.3, 0), player.yaw, true)
		main.hud.toast("BOING! Back on the island.", 2.0)
	if main.sound:
		main.sound.ui("tap")
	sky._fade(go)


func talk(a: Dictionary) -> void:
	a.talk = 5.0
	if a.kind == "pet":
		_play(a.ap, "gesture-positive" if (a.ap as AnimationPlayer).has_animation("gesture-positive") else "dance")
		main.hud.toast(String(a.say), 3.5)
		if main.voices:
			main.voices.speak(a.node, String(a.say), "pet", "f", String(a.name), "happy")
		_burst((a.node as Node3D).global_position + Vector3(0, float(a.h) + 0.2, 0), "heart", 3)
		if a.buddy:
			a.buddy_t = 25.0
		return
	var lines: Array = a.lines
	var line: String = lines[int(a.li) % lines.size()]
	a.li = int(a.li) + 1
	_play(a.ap, "emote-yes")
	main.hud.toast("%s: \"%s\"" % [a.name, line], 5.0)
	if main.voices:
		main.voices.speak(a.node, line, "human", voice_sex(a), String(a.name))


## N4: the Kenney mini people: female models have "female" in their file name
func voice_sex(a: Dictionary) -> String:
	return "f" if String(a.get("f", "")).contains("female") else "m"


func to_start() -> void:
	var go := func():
		player.teleport(start - Vector3(start.x - centre.x, 0, start.z - centre.z).normalized() * 2.0 + Vector3(0, 0.3, 0), player.yaw, true)
		main.hud.toast("Here's the start. Step on the first block and the clock runs.", 3.5)
	sky._fade(go)


## "press E" offers on this isle: people, pets, the chest, the spring
func best(p: Vector3) -> Dictionary:
	if not built:
		return {}
	var out := {}
	for a in agents:
		var d: float = (a.node as Node3D).global_position.distance_to(p)
		if d < 2.4 and (out.is_empty() or d < out.d):
			var acts: Array
			if a.kind == "pet":
				acts = [{"label": "Pet " + String(a.name), "run": talk.bind(a)}]
			else:
				acts = [{"label": "Talk to " + String(a.name), "run": talk.bind(a)}]
				if a.keeper:
					acts.append({"label": "Take me to the Cloud Steps", "run": to_start})
			out = {"d": d, "name": a.name, "actions": acts}
	if chest and chest.global_position.distance_to(p) < 2.2:
		out = {"d": 0.5, "name": "Sky chest", "actions": [{"label": "Open the sky chest", "run": open_chest}]}
	elif spring and spring.global_position.distance_to(p) < 1.8:
		out = {"d": 0.5, "name": "Spring", "actions": [{"label": "Bounce back to the isle", "run": bounce_home}]}
	return out


func _exit_tree() -> void:
	if _timer_l and is_instance_valid(_timer_l):
		_timer_l.queue_free()
