extends Node
class_name Crowd
## N1 (2026-12-20, Josaphat: "characters should never go through each other, add some collision").
##
## Two halves, both cheap:
##  1. BODIES. Every character that walks around (residents, hotel staff, island people and pets, animals, other
##     players) gets a small kinematic capsule on physics layer 4 (LAYER). The player's capsule collides with that
##     layer, so you bump into people instead of walking through them. Nothing else looks at layer 4 (all the ground,
##     wall and water rays use layer 1), so NPCs never stand on each other's heads.
##  2. SEPARATION. NPCs are moved by code, not physics, so every physics frame the ones near you (BUBBLE m) are
##     pushed apart where two of them overlap, and pushed out of the player's way (they step aside for you).
##     A 2 m grid keeps it fast. Two characters doing something together (a hug, a kiss, a fight, a date: see
##     isle_social.gd / social.gd) set meta "crowd_with" = the other node and are allowed to touch each other.
##
## register(node, radius) once when the character is made; it unregisters itself when the node is freed.

const LAYER := 8                 # physics layer 4 (bit value 8)
const BUBBLE := 45.0             # separation only runs this close to the player (sim bubble)
const CELL := 2.0

var main: Node
var player: Node3D
var items: Array = []            # {node: Node3D, r: float, body: AnimatableBody3D}
var pushes := 0                  # tests: how many separations happened
var enabled := true


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Crowd"


func register(n: Node3D, radius := 0.32, height := 1.5, solid := true, movable := true) -> void:
	if n == null:
		return
	for it in items:
		if it.node == n:
			return
	var body: AnimatableBody3D = null
	if solid:
		body = AnimatableBody3D.new()
		body.name = "CrowdBody"
		body.collision_layer = LAYER
		body.collision_mask = 0
		body.sync_to_physics = false
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(height, radius * 2.0 + 0.05)
		cs.shape = cap
		cs.position.y = cap.height * 0.5
		body.add_child(cs)
		n.add_child(body)
	items.append({"node": n, "r": radius, "body": body, "m": movable})
	n.tree_exiting.connect(func(): unregister(n), CONNECT_ONE_SHOT)


func unregister(n: Node3D) -> void:
	for i in range(items.size() - 1, -1, -1):
		if items[i].node == n:
			items.remove_at(i)


static func pair(a: Node, b: Node) -> void:            # these two may touch (hug, kiss, fight, date, walk together)
	a.set_meta("crowd_with", b)
	b.set_meta("crowd_with", a)


static func unpair(a: Node, b: Node = null) -> void:
	for n in [a, b]:
		if n != null and is_instance_valid(n) and n.has_meta("crowd_with"):
			n.remove_meta("crowd_with")


func _allowed(a: Node, b: Node) -> bool:
	return (a.has_meta("crowd_with") and a.get_meta("crowd_with") == b) or (b.has_meta("crowd_with") and b.get_meta("crowd_with") == a)


const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
func _physics_process(dt: float) -> void:
	dt = _beat.due(dt)                 # once per picture is enough (scripts/beat.gd)
	if dt <= 0.0:
		return
	if not enabled or player == null:
		return
	var pp := player.global_position
	var grid := {}
	var near: Array = []
	for it in items:
		var n: Node3D = it.node
		if not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		var p := n.global_position
		if absf(p.x - pp.x) > BUBBLE or absf(p.z - pp.z) > BUBBLE:
			continue
		near.append(it)
		var k := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(it)
	for it in near:
		var a: Node3D = it.node
		var pa := a.global_position
		var k := Vector2i(floori(pa.x / CELL), floori(pa.z / CELL))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var cell = grid.get(k + Vector2i(dx, dz))
				if cell == null:
					continue
				for jt in cell:
					var b: Node3D = jt.node
					if b == a or b.get_instance_id() < a.get_instance_id():
						continue                      # each pair once
					var pb := b.global_position
					if absf(pa.y - pb.y) > 1.4:
						continue                      # different floors
					var d := Vector2(pb.x - pa.x, pb.z - pa.z)
					var need: float = float(it.r) + float(jt.r)
					var l := d.length()
					if l >= need or _allowed(a, b):
						continue
					var push := (d / l) if l > 0.001 else Vector2(randf() - 0.5, randf() - 0.5).normalized()
					if not it.m and not jt.m:
						continue                      # two posts (staff, other players): nobody moves
					var o := need - l
					var wa: float = 0.0 if not it.m else (1.0 if not jt.m else 0.5)
					_nudge(a, -Vector3(push.x, 0, push.y) * o * wa)
					_nudge(b, Vector3(push.x, 0, push.y) * o * (1.0 - wa))
					pa = a.global_position
					pushes += 1
		# step aside for the player (the player is the one with right of way)
		var dp := Vector2(pa.x - pp.x, pa.z - pp.z)
		var needp: float = float(it.r) + 0.34
		if it.m and absf(pa.y - pp.y) < 1.4 and dp.length() < needp and not _allowed(a, player):
			var dirp := dp.normalized() if dp.length() > 0.001 else Vector2(1, 0)
			_nudge(a, Vector3(dirp.x, 0, dirp.y) * (needp - dp.length()))
			pushes += 1


## Moves a character sideways, but never off a ledge, into the water or into a wall: the ground under the new spot
## must be within 0.5 m of the old one (island edges, pier sides, balconies).
func _nudge(n: Node3D, by: Vector3) -> void:
	if by.length_squared() < 1e-8:
		return
	var to := n.global_position + by
	var space := n.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(to + Vector3.UP * 0.8, to + Vector3.DOWN * 0.6, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or absf(float(hit.position.y) - n.global_position.y) > 0.5:
		return
	var w := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 0.6, to + Vector3.UP * 0.6, 1)
	if not space.intersect_ray(w).is_empty():
		return
	n.global_position = to
