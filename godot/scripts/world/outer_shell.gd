extends RefCounted
## 2026-12-23: the towers' rooms stand inside the city's own baked building, so two walls lay a few centimetres apart and the
## player's capsule got pinched between them ("stuck in the window"). While you are inside, the outer building is not solid.

var _off: Array = []


## at = the middle of the floor you are on, r = its radius
func open(main: Node, at: Vector3, r: float) -> void:
	close()
	var city := main.get_node_or_null("World/City")
	if city == null:
		return
	var c := CylinderShape3D.new()
	c.radius = r + 1.0
	c.height = 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = c
	q.transform = Transform3D(Basis(), at + Vector3(0, 1.8, 0))
	q.collision_mask = 1
	for h in (main as Node3D).get_world_3d().direct_space_state.intersect_shape(q, 24):
		var b := h.collider as CollisionObject3D
		if b and city.is_ancestor_of(b) and not _off.has(b):
			b.collision_layer &= ~1
			_off.append(b)


func close() -> void:
	for b in _off:
		if is_instance_valid(b):
			(b as CollisionObject3D).collision_layer |= 1
	_off.clear()
