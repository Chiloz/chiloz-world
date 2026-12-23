extends RefCounted
## Cuts a doorway (a box) out of a mesh: triangles that reach into it are clipped at its sides, the rest is left alone. 2026-12-24.


## box is in the space `xf` takes the mesh to. Returns the same mesh when nothing was in the way, null when nothing is left.
static func surface(mesh: Mesh, s: int, xf: Transform3D, box: AABB) -> Mesh:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var hit := []
	var keep := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var q := AABB(xf * v[idx[t]], Vector3.ZERO).expand(xf * v[idx[t + 1]]).expand(xf * v[idx[t + 2]])
		if q.end.x > box.position.x and q.position.x < box.end.x and q.end.y > box.position.y and q.position.y < box.end.y and q.end.z > box.position.z and q.position.z < box.end.z:
			hit.append(t)
		else:
			keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	if hit.is_empty():
		return mesh if mesh.get_surface_count() == 1 else _build(a, idx)
	var n = a[Mesh.ARRAY_NORMAL]
	var uv = a[Mesh.ARRAY_TEX_UV]
	var col = a[Mesh.ARRAY_COLOR]
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	b[Mesh.ARRAY_VERTEX] = v
	b[Mesh.ARRAY_NORMAL] = n
	b[Mesh.ARRAY_TEX_UV] = uv
	b[Mesh.ARRAY_COLOR] = col
	# the planes of the box, in order; what is outside one is kept, the inside goes on to the next
	var planes := [[0, box.position.x, -1.0], [0, box.end.x, 1.0], [1, box.position.y, -1.0], [1, box.end.y, 1.0], [2, box.position.z, -1.0], [2, box.end.z, 1.0]]
	for t in hit:
		var poly := []
		for k in 3:
			var i := idx[t + k]
			poly.append([v[i], n[i] if n != null else Vector3.UP, uv[i] if uv != null else Vector2.ZERO, col[i] if col != null else Color.WHITE])
		for p in planes:
			var res := _split(poly, xf, p)
			for k in range(1, (res[0] as Array).size() - 1):
				for c in [res[0][0], res[0][k], res[0][k + 1]]:
					keep.append(v.size())
					v.append(c[0])
					if n != null:
						n.append(c[1])
					if uv != null:
						uv.append(c[2])
					if col != null:
						col.append(c[3])
			poly = res[1]
			if poly.size() < 3:
				break
	b[Mesh.ARRAY_VERTEX] = v
	b[Mesh.ARRAY_NORMAL] = n
	b[Mesh.ARRAY_TEX_UV] = uv
	b[Mesh.ARRAY_COLOR] = col
	return null if keep.is_empty() else _build(b, keep)


static func _build(a: Array, idx: PackedInt32Array) -> ArrayMesh:
	a[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


## [what lies outside the plane, what lies inside]
static func _split(poly: Array, xf: Transform3D, p: Array) -> Array:
	var outside := []
	var inside := []
	for i in poly.size():
		var A: Array = poly[i]
		var B: Array = poly[(i + 1) % poly.size()]
		var da: float = ((xf * (A[0] as Vector3))[p[0]] - float(p[1])) * float(p[2])
		var db: float = ((xf * (B[0] as Vector3))[p[0]] - float(p[1])) * float(p[2])
		if da >= 0.0:
			outside.append(A)
		if da <= 0.0:
			inside.append(A)
		if da * db < 0.0:
			var k := da / (da - db)
			var m := [(A[0] as Vector3).lerp(B[0], k), (A[1] as Vector3).lerp(B[1], k).normalized(), (A[2] as Vector2).lerp(B[2], k), (A[3] as Color).lerp(B[3], k)]
			outside.append(m)
			inside.append(m)
	return [outside if outside.size() > 2 else [], inside]


## Cuts every mesh under root (and its collision). box in root's own space. 
static func tree(root: Node3D, box: AABB) -> int:
	var done := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var x := Transform3D()
		var p: Node = m
		while p != root and p is Node3D:
			x = (p as Node3D).transform * x
			p = p.get_parent()
		if m.mesh == null or m.mesh.get_surface_count() != 1 or not (x * m.mesh.get_aabb()).intersects(box):
			continue
		var mat := m.get_active_material(0)
		var out := surface(m.mesh, 0, x, box)
		if out == m.mesh:
			continue
		done += 1
		for cs in m.find_children("*", "CollisionShape3D", true, false):
			var sh := (cs as CollisionShape3D).shape as ConcavePolygonShape3D
			if sh and out:
				var ns := ConcavePolygonShape3D.new()
				ns.set_faces(out.get_faces())
				ns.backface_collision = sh.backface_collision
				(cs as CollisionShape3D).shape = ns
			elif sh:
				(cs as CollisionShape3D).disabled = true
		m.mesh = out
		if out:
			m.set_surface_override_material(0, mat)
	return done
